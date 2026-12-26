class_name LightingController
extends Node
## 區段光影控制：依玩家所在位置，在相鄰區段的光影設定之間平滑插值，
## 套用到環境光（CanvasModulate）、背景、霧與泛光。事件可暫時覆蓋（停電、警報），結束後平滑回復。
## 插值全部就地寫進固定的 LightingProfile 實例，不會每影格配置物件。設計見 design/08-lighting/DESIGN.md。

const MIN_FADE := 0.01
## 角色補光倍率上限（避免環境光趨近全黑時補到過曝）。
const MAX_CHARACTER_FILL := LightKit.CHARACTER_FILL_MAX
## 閃電（BG-102，WEATHER.md 3.5）：任兩次最少隔幾秒、兩次近閃最少隔幾秒、進區或重生後幾秒內不打、閃光顏色。
const LIGHTNING_MIN_GAP := 8.0
const NEAR_LIGHTNING_MIN_GAP := 25.0
const LIGHTNING_QUIET_AFTER_ENTER := 5.0
const LIGHTNING_COLOR := Color(0.72, 0.8, 1.0)
## 近閃照亮場景的上限：環境光最多是原本的這麼多倍，而且亮度不超過 NEAR_AMBIENT_MAX_LUMA；輪廓光（從天空那一側）多出的能量。
const NEAR_AMBIENT_GAIN := 1.8
const NEAR_AMBIENT_MAX_LUMA := 0.35
const NEAR_RIM_ENERGY := 1.6
## 雷聲：近雷的音量；室內聽到近雷時改用悶掉的遠雷再加這麼多（遠雷本身的音量在音效庫）。
const NEAR_THUNDER_DB := -4.0
const INDOOR_THUNDER_DB := 4.0
## 輪廓光：光的範圍、高度（0 = 與畫面平行，只照亮傾斜的法線）、相對鏡頭中心的位置（右上方）。
const RIM_LIGHT_RADIUS := 1500.0
const RIM_LIGHT_HEIGHT := 0.0
const RIM_LIGHT_OFFSET := Vector2(380.0, -300.0)

## 目前實際套用中的光影（唯讀）。
var current := LightingProfile.new()

var _zones: Array[LightingZone] = []
var _tile := 16.0
var _target: Node2D
var _modulate: CanvasModulate
var _background: CanvasItem
var _fog: FogLayer
var _post: PostProcess
var _neutral := LightingProfile.new()
var _zone_state := LightingProfile.new()
var _overrides: Array[_Override] = []
var _flash_color := Color.WHITE
var _flash_level := 0.0
var _flash_decay := 0.0
## 離下一次可以打閃電還有幾秒（工具與測試設成很大的數就不會打）；近閃另有自己的間隔。
var _lightning_gap := 0.0
var _near_gap := 0.0
var _bolt := LightningBolt.new()
var _bolt_reach := 1.0
var _bolt_time := -1.0
var _lightning_rng := RandomNumberGenerator.new()
## 最近一次對外宣告的區段 id（環境音與背景音樂靠 EventBus.zone_changed 切換）。
var _announced_zone: StringName = &""
var _rim_light: PointLight2D
## 區段的主光（BG-67）：有的話輪廓光的顏色與方向跟著它。
var key_light: KeyLight
## 立面的霧色（BG-69）：顏色跟著區段的霧色。
var facade_haze: FacadeHaze
## 天氣決定的遠閃與近閃頻率（每分鐘，Weather）；0＝不打。光影設定的 lightning_rate 不再讀取（BG-102）。
var lightning_rate := 0.0
var near_lightning_rate := 0.0
## 下雨時遠景與地面霧變濃（BG-105，雨霧＝雨勢 × 天氣的 haze）；沒有雨時是 null。
var weather: RainLayer


## zones 會被複製並排序；沒有有效區段時整關使用預設（全亮）光影，霧顏色取 fallback_fog。
func setup(zones: Array[LightingZone], tile_size: int, target: Node2D, canvas_modulate: CanvasModulate,
		background: CanvasItem, fog: FogLayer, fallback_fog: Color, post: PostProcess = null) -> void:
	_tile = float(maxi(1, tile_size))
	_target = target
	_modulate = canvas_modulate
	_background = background
	_fog = fog
	_post = post
	_neutral.id = &"neutral"
	_neutral.fog_color = fallback_fog
	_zones.clear()
	for zone in zones:
		if zone == null:
			push_error("[LightingController] 略過空的光影區段。")
			continue
		if zone.profile == null:
			push_error("[LightingController] 略過沒有光影設定的區段（起點 %d）" % zone.start_tile)
			continue
		for problem in zone.validate():
			push_error("[LightingController] %s" % problem)
		_zones.append(zone)
	_zones.sort_custom(func(a: LightingZone, b: LightingZone) -> bool: return a.start_tile < b.start_tile)
	EventBus.lighting_override_requested.connect(set_override)
	EventBus.lighting_override_cleared.connect(clear_override)
	EventBus.ambient_flash_requested.connect(flash)
	_rim_light = _create_rim_light()
	add_child(_rim_light)
	_lightning_rng.randomize()
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()
	tree_exiting.connect(_on_exiting)
	snap()


func _process(delta: float) -> void:
	_advance_overrides(delta)
	_advance_flash(delta)
	_update_lightning(delta)
	_evaluate()
	_apply()


## 立刻套用目前位置的光影（不插值）。生成關卡與從檢查點重生時使用。
func snap() -> void:
	_lightning_gap = maxf(_lightning_gap, LIGHTNING_QUIET_AFTER_ENTER)
	for override in _overrides:
		override.weight = override.goal
	_evaluate()
	_apply()


## x（世界座標）所在位置的區段光影，寫進 into。公開給測試與其他系統查詢。
func zone_state_at(x: float, into: LightingProfile) -> void:
	if _zones.is_empty():
		LightingProfile.copy_into(into, _neutral)
		return
	var index := _zone_index_at(x)
	if index == 0:
		LightingProfile.copy_into(into, _zones[0].profile)
		return
	var width := _half_blend(index) * 2.0
	if width <= 0.0:
		LightingProfile.copy_into(into, _zones[index].profile)
		return
	var t := clampf((x - (_boundary(index) - width * 0.5)) / width, 0.0, 1.0)
	LightingProfile.blend_into(into, _zones[index - 1].profile, _zones[index].profile, smoothstep(0.0, 1.0, t))


## x 所在的區段索引（進入過渡區就算新的區段）。
func _zone_index_at(x: float) -> int:
	var index := 0
	for i in range(1, _zones.size()):
		if x > _boundary(i) - _half_blend(i):
			index = i
		else:
			break
	return index


## x 所在區段的光影設定 id（沒有區段時是 neutral）。公開給環境音、背景音樂與測試。
func zone_id_at(x: float) -> StringName:
	return _zones[_zone_index_at(x)].profile.id if not _zones.is_empty() else _neutral.id


## 暫時覆蓋光影（停電、警報…）。同 id 的覆蓋會被取代；fade_time 秒內淡入。
func set_override(id: StringName, profile: LightingProfile, fade_time := 0.6) -> void:
	if profile == null:
		push_error("[LightingController] 覆蓋光影「%s」沒有指定設定，已忽略。" % id)
		return
	var override := _find_override(id)
	if override == null:
		override = _Override.new()
		override.id = id
		_overrides.append(override)
	override.profile = profile
	override.goal = 1.0
	override.rate = 1.0 / maxf(MIN_FADE, fade_time)


## 結束覆蓋，fade_time 秒內淡出並回到區段光影。
func clear_override(id: StringName, fade_time := 0.8) -> void:
	var override := _find_override(id)
	if override != null:
		override.goal = 0.0
		override.rate = 1.0 / maxf(MIN_FADE, fade_time)


## 環境光瞬間閃亮（爆炸、閃電）：color 疊加到環境光上，strength 為峰值，duration 秒內線性衰減。
## 更強的閃光取代較弱的；「減少閃光」設定開啟時強度大幅降低。
func flash(color: Color, strength: float, duration: float) -> void:
	var scaled := strength * Settings.flash_scale()
	if scaled > _flash_level:
		_flash_level = scaled
		_flash_color = color
		_flash_decay = scaled / maxf(0.05, duration)


## 目前閃光的強度（0 = 沒有）。
func flash_level() -> float:
	return _flash_level


## 打一次閃電（BG-102）：遠閃只亮天空與遠景（背景的 set_lightning），不改走道與角色；近閃再照亮場景
## （環境光有上限、輪廓光從天空那一側打來）。雷聲依距離延遲，太遠的聽不到。
## 距離上次閃電太近（或近閃距離上次近閃太近）時回傳 false，什麼都不做。「減少閃光」時一律是單峰、較暗的遠閃。
## 第六章屋頂的落雷由頭目戰呼叫 strike(LightningBolt.Kind.NEAR)，間隔與上限照樣適用。
## gap：和上次閃電至少隔幾秒。停電後只剩閃電照得到人的那一段可以比天氣密，但只准遠閃。reach：天空亮的範圍與亮度的倍數。
func strike(kind: LightningBolt.Kind = LightningBolt.Kind.FAR, gap := LIGHTNING_MIN_GAP, reach := 1.0) -> bool:
	var since := LIGHTNING_MIN_GAP - _lightning_gap
	if (_lightning_gap > 0.0 and (kind == LightningBolt.Kind.NEAR or since < gap)) or (kind == LightningBolt.Kind.NEAR and _near_gap > 0.0):
		return false
	_bolt.plan(_lightning_rng, kind, Settings.get_reduce_flashes())
	_bolt_time = 0.0
	_bolt_reach = reach
	_lightning_gap = LIGHTNING_MIN_GAP
	if _bolt.kind == LightningBolt.Kind.NEAR:
		_near_gap = NEAR_LIGHTNING_MIN_GAP
	if _bolt.thunder_delay >= 0.0 and is_inside_tree():
		get_tree().create_timer(_bolt.thunder_delay, false).timeout.connect(_play_thunder.bind(_bolt.kind == LightningBolt.Kind.NEAR))
	return true


## 短片指定時刻的閃電用：下一次可以馬上打。
func clear_lightning_gap() -> void:
	_lightning_gap = 0.0
	_near_gap = 0.0


## 雷聲（BG-106）：近雷先爆裂再隆隆（thunder_near），遠雷低沉、長、小聲、已經低通（thunder_far）；
## 主角在室內時近雷也換成悶掉的遠雷。
func _play_thunder(near: bool) -> void:
	var indoors := is_instance_valid(weather) and weather.audio() != null and weather.audio().indoors()
	if near and not indoors:
		Sfx.play(&"thunder_near", NEAR_THUNDER_DB, 0.04)
	else:
		Sfx.play(&"thunder_far", INDOOR_THUNDER_DB if near else 0.0, 0.04)


## 目前這次閃電的天空亮度（0～1，已乘距離強度）；沒有閃電時是 0。
func lightning_level() -> float:
	return _bolt.level_at(_bolt_time) * _bolt.strength if _bolt_time >= 0.0 else 0.0


## 目前這次閃電照在場景上的亮度（只有近閃）；遠閃與沒有閃電時是 0。
func scene_lightning_level() -> float:
	return lightning_level() if _bolt_time >= 0.0 and _bolt.kind == LightningBolt.Kind.NEAR else 0.0


## 目前（或最近一次）的閃電，測試與量測工具用。
func current_bolt() -> LightningBolt:
	return _bolt


func has_override(id: StringName) -> bool:
	return _find_override(id) != null


func _boundary(index: int) -> float:
	return float(_zones[index].start_tile) * _tile


func _half_blend(index: int) -> float:
	return float(_zones[index].blend_tiles) * _tile * 0.5


func _find_override(id: StringName) -> _Override:
	for override in _overrides:
		if override.id == id:
			return override
	return null


func _advance_overrides(delta: float) -> void:
	var i := _overrides.size() - 1
	while i >= 0:
		var override := _overrides[i]
		override.weight = move_toward(override.weight, override.goal, override.rate * delta)
		if override.goal <= 0.0 and override.weight <= 0.0:
			_overrides.remove_at(i)
		i -= 1


## 輪廓光：一盞很大的「高度 0」點光，放在鏡頭右上方遠處（效果像方向光）。平面（法線朝向鏡頭）幾乎不受影響，
## 只有法線貼圖中朝向光的邊緣會被打亮，勾出角色與地形的輪廓。
## 不用 DirectionalLight2D：它會讓不受光的背景層也被打亮，破壞背景的環境光壓暗。
func _create_rim_light() -> PointLight2D:
	var light := LightKit.create_point_light(Color.WHITE, RIM_LIGHT_RADIUS, 0.0, false, false)
	light.name = "RimLight"
	light.height = RIM_LIGHT_HEIGHT
	return light


## 光影品質改變：法線貼圖與輪廓光跟著開關。
func _on_display_changed() -> void:
	LitTextures.set_enabled(LightQuality.normal_maps())


func _advance_flash(delta: float) -> void:
	if _flash_level > 0.0:
		_flash_level = maxf(0.0, _flash_level - _flash_decay * delta)


## 依天氣的頻率隨機打閃電（間隔是隨機的，沒有規律節奏）。劇情過場期間不打；暫停時控制器不執行，自然也不打。
## 室內不另外判斷：遠閃只亮背景的天空，室內只有窗外看得到天空的地方會亮。
## 戰鬥中（有敵人正在交戰）近閃改成遠閃，不在戰鬥中改變敵人與子彈的亮度。
func _update_lightning(delta: float) -> void:
	if _bolt_time >= 0.0:
		_bolt_time += delta
		if _bolt_time >= _bolt.duration:
			_bolt_time = -1.0
	WindowRain.set_level_flash(lightning_level())  # 室內的窗外跟著天空亮（BG-108）
	_lightning_gap = maxf(0.0, _lightning_gap - delta)
	_near_gap = maxf(0.0, _near_gap - delta)
	var rate := effective_lightning_rate()
	if rate <= 0.0 or _lightning_gap > 0.0 or Story.is_cinematic_active():
		return
	if _lightning_rng.randf() < rate / 60.0 * delta:
		var near := near_lightning_rate > 0.0 and _near_gap <= 0.0 and _lightning_rng.randf() < near_lightning_rate / rate \
				and Music.engaged_enemies() == 0
		strike(LightningBolt.Kind.NEAR if near else LightningBolt.Kind.FAR)


## 目前每分鐘平均幾次閃電（遠閃加近閃）。
func effective_lightning_rate() -> float:
	return maxf(0.0, lightning_rate) + maxf(0.0, near_lightning_rate)


func _evaluate() -> void:
	var x := _target.global_position.x if is_instance_valid(_target) else 0.0
	zone_state_at(x, _zone_state)
	var zone_id := zone_id_at(x)
	if zone_id != _announced_zone:
		_announced_zone = zone_id
		EventBus.zone_changed.emit(zone_id)
	LightingProfile.copy_into(current, _zone_state)
	for override in _overrides:
		if override.weight > 0.0:
			LightingProfile.blend_into(current, current, override.profile, override.weight)
	if _flash_level > 0.0:
		var lift := _flash_color * _flash_level
		# 閃光最亮到全亮為止（不超過 1）。
		current.ambient_color = Color(minf(1.0, current.ambient_color.r + lift.r), minf(1.0, current.ambient_color.g + lift.g), minf(1.0, current.ambient_color.b + lift.b), 1.0)
	var scene_flash := scene_lightning_level()
	if scene_flash > 0.0:
		current.ambient_color = near_flash_ambient(current.ambient_color, scene_flash)


## 近閃時的環境光：往閃電色加亮，最多是原本的 NEAR_AMBIENT_GAIN 倍，亮度不超過 NEAR_AMBIENT_MAX_LUMA（原本就更亮的不再加）。
static func near_flash_ambient(ambient: Color, level: float) -> Color:
	var base := LightKit.luminance(ambient)
	var lifted := ambient.lerp(LIGHTNING_COLOR * maxf(base, 0.01) * NEAR_AMBIENT_GAIN, clampf(level, 0.0, 1.0))
	var cap := maxf(base, minf(base * NEAR_AMBIENT_GAIN, NEAR_AMBIENT_MAX_LUMA))
	var luma := LightKit.luminance(lifted)
	if luma > cap and luma > 0.0:
		lifted = lifted * (cap / luma)
	return Color(lifted, 1.0)


func _apply() -> void:
	if is_instance_valid(_modulate) and _modulate.color != current.ambient_color:
		_modulate.color = current.ambient_color
	if is_instance_valid(_background):
		_background.modulate = current.background_tint
		if _background.has_method(&"set_window_level"):
			_background.call(&"set_window_level", current.lamp_power)
			_background.call(&"set_haze_color", current.fog_color)
		if _background.has_method(&"set_lightning"):
			_background.call(&"set_lightning", lightning_level(), _bolt.sky_x, _bolt_reach)
	if is_instance_valid(facade_haze):
		facade_haze.set_tint(current.fog_color)
	if is_instance_valid(_fog):
		_fog.color = current.fog_color
		_fog.density = current.fog_density * (1.0 + (weather.fog_boost() if is_instance_valid(weather) else 0.0))
	LightKit.set_glow(current.glow_threshold, current.glow_intensity)
	if is_instance_valid(_post):
		_post.apply(current)
	var ambient_luma := maxf(0.01, LightKit.luminance(current.ambient_color))
	LightKit.ambient_luma = ambient_luma
	LightKit.character_fill = clampf(current.character_floor / ambient_luma, 1.0, MAX_CHARACTER_FILL)
	LightKit.enemy_fill = maxf(1.0, LightKit.character_fill * current.enemy_fill_scale)
	LightKit.player_light_energy = LightKit.player_light_for(ambient_luma, LightKit.character_fill)
	LightKit.character_light_cap = LightKit.character_light_cap_for(ambient_luma, LightKit.character_fill) * LightKit.LEVEL_LIGHT_SHARE
	# 敵人的底光比主角亮多少，燈能再加的就少多少。
	LightKit.enemy_light_cap = LightKit.character_light_cap_for(ambient_luma, LightKit.enemy_fill) * LightKit.ENEMY_LEVEL_LIGHT_SHARE * LightKit.ENEMY_LIGHT_GAIN
	var creature_floor := clampf(current.creature_floor, 0.0, 1.0) if is_finite(current.creature_floor) else 0.0
	LightKit.creature_fill = clampf(creature_floor / ambient_luma, 1.0, MAX_CHARACTER_FILL) if creature_floor > 0.0 else 0.0
	LightKit.creature_light_cap = LightKit.character_light_cap_for(ambient_luma, maxf(1.0, LightKit.creature_fill)) * LightKit.ENEMY_LIGHT_GAIN
	LightKit.lamp_power = current.lamp_power
	LightKit.emissive_scale = current.emissive_scale
	var keyed := is_instance_valid(key_light)
	_rim_light.color = key_light.data.color if keyed else current.rim_color
	_rim_light.energy = current.rim_energy
	# 近閃：輪廓光換成閃電色、從天空（正上方偏閃電那一側）打下來，朝天的一面亮起來。
	var scene_flash := scene_lightning_level()
	if scene_flash > 0.0:
		_rim_light.color = _rim_light.color.lerp(LIGHTNING_COLOR, scene_flash)
		_rim_light.energy += NEAR_RIM_ENERGY * scene_flash
	_rim_light.enabled = LightQuality.normal_maps() and _rim_light.energy > 0.0
	var viewport := get_viewport()
	if viewport != null:
		var center := viewport.get_canvas_transform().affine_inverse() * (viewport.get_visible_rect().size * 0.5)
		# 有主光時輪廓光從主光那一側打過來：角色朝主光的一側有同色的亮邊。
		var toward := (key_light.global_position - center) if keyed else RIM_LIGHT_OFFSET
		if scene_flash > 0.0:
			toward = Vector2((_bolt.sky_x - 0.5) * 2.0, -1.0)
		_rim_light.global_position = center + (toward.normalized() * RIM_LIGHT_OFFSET.length() if toward.length_squared() > 1.0 else RIM_LIGHT_OFFSET)


## 離開關卡時還原泛光預設，避免主選單沿用最後一個區段的設定。
func _on_exiting() -> void:
	if _announced_zone != &"":
		_announced_zone = &""
		EventBus.zone_changed.emit(&"")
	LightKit.set_glow(LightKit.DEFAULT_GLOW_THRESHOLD, LightKit.DEFAULT_GLOW_INTENSITY)
	LightKit.character_fill = 1.0
	LightKit.enemy_fill = 1.0
	LightKit.player_light_energy = LightKit.PLAYER_LIGHT_BASE_ENERGY
	LightKit.character_light_cap = LightKit.CHARACTER_LIGHT_CAP_MAX
	LightKit.enemy_light_cap = LightKit.CHARACTER_LIGHT_CAP_MAX * LightKit.ENEMY_LIGHT_GAIN
	LightKit.creature_fill = 0.0
	LightKit.creature_light_cap = LightKit.CHARACTER_LIGHT_CAP_MAX * LightKit.ENEMY_LIGHT_GAIN
	LightKit.lamp_power = 1.0
	LightKit.emissive_scale = 1.0
	if EventBus.lighting_override_requested.is_connected(set_override):
		EventBus.lighting_override_requested.disconnect(set_override)
	if EventBus.lighting_override_cleared.is_connected(clear_override):
		EventBus.lighting_override_cleared.disconnect(clear_override)
	if EventBus.ambient_flash_requested.is_connected(flash):
		EventBus.ambient_flash_requested.disconnect(flash)


## 一個進行中的覆蓋：權重往目標值（1 = 完全覆蓋，0 = 淡出後移除）移動。
class _Override:
	extends RefCounted

	var id: StringName
	var profile: LightingProfile
	var weight := 0.0
	var goal := 1.0
	var rate := 1.0
