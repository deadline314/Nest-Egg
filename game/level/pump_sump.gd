class_name PumpSump
extends Node2D
## 泵室的集水槽（NE-638）：牆上的大葉輪與槽裡的水。平常就在關卡裡：水是滿的，轉過排水輪（flag）之後葉輪轉起來、水降到低線。
## 進場短片照秒數推它（show_at），演完回到平常的樣子（rest）。
## 資料：{rotor [格, 格] 葉輪中心, pit [格, 格] 槽的左右, floor 槽底在第幾列, brim 地面在第幾列, full 與 low 水面在第幾列, flag,
##   ride [[秒, 水面第幾列, 葉輪前抬高多少, 水多亂, 每秒轉幾圈, 燈多亮], …], trip 第幾秒漏電跳掉, panel [格, 格] 電從哪裡下來,
##   back [秒, 秒] 倒灌的浪從左邊推到右邊,
##   bank 兩邊的斜坡各幾格寬,
##   surge {channel, conduct, warn, warn_full, live, rest, damage, enemy_damage}} 把葉輪的電源推上去（NE-706）：電從開關箱沿著電纜跑到輪軸、往下跑進水裡（conduct 秒），
##   水面閃 warn 秒（滿水時 warn_full 秒：水深，走得慢；從池子正中間跑得到岸上，NE-706 實際操作量的），整池通電 live 秒（不分敵我，離開水面就沒事），跳掉，再等 rest 秒才能推第二次。開關箱是地圖上同頻道的 ChannelSwitch。

const WATER := preload("res://game/level/pump_sump_water.gd")
const ART := "res://art/environment/scene_props/film/pump_%s.png"
const TILE := 16.0
const SIZE := 148.0
const LAMP := Vector2(0.0, -58.0)          ## 照著葉輪的那盞燈
const WARM := Color(1.0, 0.86, 0.66)
const REST_LIGHT := 0.4
const DRAIN_TIME := 3.6                    ## 玩家轉開排水輪，水幾秒降到低線
const SPIN := 1.1
const ARC := Color(0.55, 0.9, 1.0)
const ARC_TIME := 1.15                     ## 電在水面上跑多久
const ARC_EVERY := 0.05
const SOURCE_SURGE := &"live_sump"
const SURGE_KEYS: Array[String] = ["conduct", "warn", "warn_full", "live", "rest", "damage", "enemy_damage"]
## 電纜掛在牆上：離上橋底下多遠、多遠一個固定夾、兩個夾子中間垂下多少。
const CABLE_DROP := 26.0
const CABLE_CLIP := 56.0
const CABLE_SAG := 5.0
## 走近集水槽時鏡頭拉遠到整池水都看得到：離池邊這麼近開始拉、這麼近拉滿，四周留的邊，拉一趟幾秒。
const VIEW_NEAR := Vector2(192.0, 112.0)
const VIEW_MARGIN := Vector2(56.0, 14.0)
const VIEW_SECONDS := 1.1
## 水面反光照在水裡的敵人身上：平常、預警、通電各多亮。
const RIM: Array[float] = [0.3, 0.5, 0.8]

var _spec: Dictionary
var _water: WATER
var _turn := 0.4
var _speed := 0.0
var _row := 0.0
var _filming := false
var _arc_in := 0.0
var _pit := Vector2.ZERO
var _middle := Vector2.ZERO
var _rotor: Sprite2D
var _light: PointLight2D
var _bulb: Node2D
var _screen: VisibleOnScreenNotifier2D
var _hum: AudioStreamPlayer2D
## 池子會電人的部分；從推上開關起算幾秒（-1＝沒有在通電）；每一個開關箱到輪軸的電纜。
var _pool: LiveWater
var _surge := -1.0
var _warning := 0.0
var _charge: Node2D
var _cables: Array[PackedVector2Array] = []
var _from: PackedVector2Array
var _view := 0.0
## 正被水面的光照著的敵人。
var _wet: Array[Enemy] = []


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "pump 要是物件"
	for key: String in ["rotor", "pit", "panel", "back"]:
		if not raw.get(key) is Array or not AreaFilm._numbers(raw[key], 2):
			return "pump 的 %s 要是兩個數字" % key
	for key: String in ["floor", "brim", "full", "low", "trip"]:
		if not raw.get(key) is float:
			return "pump 要有 %s（數字）" % key
	if not raw.get("flag") is String:
		return "pump 要有 flag"
	if raw.has("surge"):
		var surge: Variant = raw["surge"]
		if not surge is Dictionary or not surge.get("channel") is String or not SURGE_KEYS.all(func(key: String) -> bool: return surge.get(key) is float and surge[key] > 0.0):
			return "pump 的 surge 要有 channel，以及大於 0 的 %s" % "、".join(SURGE_KEYS)
	var wrong := AreaFilm._rows_problem(raw.get("ride"), 6, AreaFilm.LENGTH_MAX)
	return "pump 的 ride %s" % wrong if wrong != "" else "" if not (raw["ride"] as Array).is_empty() else "pump 的 ride 不能是空的"


## 這一關只有一個；短片和平常用的是同一個。
static func install(level: Level, spec: Dictionary) -> PumpSump:
	var there := level.get_node_or_null(^"PumpSump") as PumpSump
	if there != null:
		return there
	var sump := PumpSump.new()
	sump.name = "PumpSump"
	sump._spec = spec
	level.add_child(sump)
	return sump


func _ready() -> void:
	_pit = Vector2(_spec["pit"][0], _spec["pit"][1]) * TILE
	_middle = Vector2(_spec["rotor"][0], _spec["rotor"][1]) * TILE
	var wheel := _layer(WorldLayers.DECOR)
	_picture(wheel, "throat")
	_rotor = _picture(wheel, "rotor")
	_picture(wheel, "ring")
	_bulb = Node2D.new()
	_bulb.position = _middle
	_bulb.material = LightKit.additive_emissive_material()
	_bulb.draw.connect(_draw_bulb)
	wheel.add_child(_bulb)
	_light = LightKit.create_point_light(WARM, 190.0, REST_LIGHT, false, false)
	_light.position = _middle + LAMP
	add_child(_light)
	_water = WATER.new()
	_water.view = _pit
	_water.middle = _middle.x
	_water.floor_y = float(_spec["floor"]) * TILE
	_water.brim = float(_spec["brim"]) * TILE
	_water.pit = _pit
	_water.bank = float(_spec.get("bank", 0.0)) * TILE
	_water.above = 14.0
	_water.surface = 6.0
	_water.swell = 0.6
	_water.sight = 2.4
	_water.daylight = 0.95
	add_child(_water)
	_water.setup(_layer(WorldLayers.TERRAIN + 1), _layer(WorldLayers.ABOVE_CHARACTERS))
	_screen = VisibleOnScreenNotifier2D.new()
	_screen.rect = Rect2(_pit.x, _water.brim - SIZE, _pit.y - _pit.x, SIZE + 60.0)
	add_child(_screen)
	_hum = AudioStreamPlayer2D.new()
	_hum.bus = Ambience.BUS
	_hum.stream = Sfx.bank().variants(&"amb_generator")[0] as AudioStream
	_hum.position = _middle
	_hum.max_distance = 700.0
	_hum.volume_db = -60.0
	add_child(_hum)
	Settings.display_changed.connect(_refresh_quality)
	_refresh_quality()
	GameState.flag_changed.connect(_on_flag)
	_pool = LiveWater.new()
	add_child(_pool)
	var surge: Dictionary = _spec.get("surge", {})
	_pool.depth = 1.0
	_pool.setup(1.0, int(surge.get("damage", 1.0)), SOURCE_SURGE)
	_pool.hit_enemies.damage = int(surge.get("enemy_damage", 3.0))
	if not surge.is_empty():
		_pool.short_circuit = _shorted
		_charge = _layer(WorldLayers.ABOVE_CHARACTERS)
		_charge.material = LightKit.additive_emissive_material()
		_charge.draw.connect(_draw_charge)
		EventBus.mechanism_toggled.connect(_on_channel)
		_hang_cables.call_deferred()
	rest()


func _layer(z: int) -> Node2D:
	var layer := Node2D.new()
	layer.z_as_relative = false
	layer.z_index = z
	add_child(layer)
	return layer


func _picture(under: Node2D, part: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = LitTextures.load_texture(ART % part)
	sprite.position = _middle
	sprite.scale = Vector2.ONE * SIZE / maxf(1.0, sprite.texture.get_width() if sprite.texture != null else SIZE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	under.add_child(sprite)
	return sprite


func _refresh_quality() -> void:
	_water.set_plain(LightQuality.tier() == LightQuality.Tier.LOW)


func _is_low() -> bool:
	return GameState.has_flag(StringName(_spec["flag"]))


func _on_flag(flag: StringName, _value: Variant) -> void:
	if flag == StringName(_spec["flag"]) and not _filming and _is_low():
		Sfx.play(&"power_up", -6.0)


## 有水的左右範圍：水位低的時候兩邊的斜坡露出來。
func water_span() -> Vector2:
	var into := _water.bank * clampf((surface_y() - _water.brim) / (_water.floor_y - _water.brim), 0.0, 1.0)
	return Vector2(_pit.x + into, _pit.y - into)


func surface_y() -> float:
	return _row * TILE


## 平常的樣子：水面在該在的高度，葉輪停著。
func rest() -> void:
	_filming = false
	_row = float(_spec["low"] if _is_low() else _spec["full"])
	_speed = 0.0
	_water.heave = 0.0
	_water.rough = 0.0
	_water.crest_x = INF
	_light.energy = REST_LIGHT
	_hum.stop()
	_fit_pool()


func show_at(time: float, delta: float) -> void:
	_filming = true
	var ride: Array = _spec["ride"]
	_row = AreaFilm.sample(ride, 1, time)
	_water.heave = AreaFilm.sample(ride, 2, time)
	_water.rough = AreaFilm.sample(ride, 3, time)
	_speed = AreaFilm.sample(ride, 4, time)
	_light.energy = REST_LIGHT + AreaFilm.sample(ride, 5, time)
	var back: Array = _spec["back"]
	var pushed := inverse_lerp(float(back[0]), float(back[1]), time)
	_water.crest_x = lerpf(_pit.x + 10.0, _pit.y + 30.0, pushed) if pushed > 0.0 and pushed < 1.0 else INF
	_water.crest_power = sin(clampf(pushed, 0.0, 1.0) * PI) * 0.9
	_discharge(time - float(_spec["trip"]), delta)
	if _water.rough > 0.45 and not _water._calm and randf() < delta * 26.0:   # 葉輪打起來的水花
		var x := _middle.x + randf_range(-60.0, 60.0)
		_water.splash(Vector2(x, _water.surface_at(x)), randf_range(-60.0, 60.0), 1)
	_move(delta)


## 電從配電盤下來，沿著水面一路竄到葉輪。
func _discharge(since: float, delta: float) -> void:
	if since < 0.0 or since > ARC_TIME:
		return
	_arc_in -= delta
	if _arc_in > 0.0:
		return
	var soft := Settings.get_reduce_flashes()
	_arc_in = ARC_EVERY * (2.5 if soft else 1.0)
	var panel := Vector2(_spec["panel"][0], _spec["panel"][1]) * TILE
	var edge := _pit.y - 6.0
	var into := Vector2(edge, _water.surface_at(edge))
	var front := lerpf(edge, _pit.x + 10.0, minf(1.0, since / 0.45))
	if since < ARC_TIME * 0.6:
		Fx.arc(panel, into, ARC, 0.1, 1.8, 0.16, 1)
	for i in 3:
		var x := randf_range(front, edge)
		var to := maxf(front, x - randf_range(18.0, 46.0))
		Fx.arc(Vector2(x, _water.surface_at(x) - 1.0), Vector2(to, _water.surface_at(to) - 1.0), ARC, 0.11, 1.3, 0.3, 0)
	if front < _middle.x and randf() < 0.5:
		Fx.arc(Vector2(_middle.x + randf_range(-30.0, 30.0), _water.surface_at(_middle.x)), _middle + Vector2(randf_range(-30.0, 30.0), randf_range(-40.0, 20.0)), ARC, 0.1, 1.4, 0.25, 1)
	Fx.flash_light(Vector2(lerpf(front, edge, 0.5), into.y - 10.0), ARC, 190.0, 0.25 if soft else 0.7, 0.12, 0.05)


## 預警和人走同一個鐘：電腦卡一下時，她能跑的時間不會比水閃的時間短。
func _physics_process(delta: float) -> void:
	if not _filming:
		_run_surge(delta)


func _process(delta: float) -> void:
	if _filming:
		return
	var goal := float(_spec["low"] if _is_low() else _spec["full"])
	var gap := goal - _row
	_widen_view(delta)
	_speed = move_toward(_speed, SPIN if absf(gap) > 0.02 or is_live() else 0.0, delta * 0.9)
	_row = move_toward(_row, goal, delta * absf(float(_spec["low"]) - float(_spec["full"])) / DRAIN_TIME * clampf(_speed / SPIN, 0.0, 1.0))
	_water.rough = clampf(_speed / SPIN, 0.0, 1.0) * 0.5
	_water.heave = -7.0 * _water.rough
	_light.energy = REST_LIGHT + 0.5 * clampf(_speed / SPIN, 0.0, 1.0)
	if _screen.is_on_screen():
		_move(delta)
		_light_wet()


func _move(delta: float) -> void:
	_turn = fposmod(_turn + _speed * delta * TAU, TAU)
	_rotor.rotation = _turn
	_water.line_y = _row * TILE
	_water.view = water_span()
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var wading := player != null and player.global_position.x > _pit.x and player.global_position.x < _pit.y and player.global_position.y > surface_y()
	_water.body_x = player.global_position.x if wading else -9999.0   # 遠到畫不出來
	_water.advance(delta, get_viewport().get_canvas_transform().get_scale().y / get_viewport_rect().size.y)
	_bulb.queue_redraw()
	if _speed > 0.02:
		if not _hum.playing:
			_hum.play()
		_hum.pitch_scale = clampf(0.45 + _speed * 0.4, 0.45, 1.2)
		_hum.volume_db = linear_to_db(clampf(_speed * 0.8, 0.001, 1.0))
	elif _hum.playing:
		_hum.stop()


func _fit_pool() -> void:
	var span := water_span()
	var deep := maxf(1.0, _water.floor_y - surface_y())
	if is_equal_approx(_pool.width, span.y - span.x) and is_equal_approx(_pool.depth, deep):
		return
	_pool.position = Vector2((span.x + span.y) * 0.5, surface_y())
	_pool.reshape(span.y - span.x, deep)


## 水有沒有電。
func is_live() -> bool:
	return _pool.is_live()


func pool() -> LiveWater:
	return _pool


## 池子比畫面寬，水又在腳下：不拉遠的話，推了電源看不到電到誰。
func _widen_view(delta: float) -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if camera == null or player == null or not _spec.has("surge"):
		return
	var top := _middle.y - SIZE * 0.5
	var feet := player.global_position
	var away := maxf(_pit.x - feet.x, feet.x - _pit.y)
	var goal := smoothstep(VIEW_NEAR.x, VIEW_NEAR.y, away) if feet.y > top else 0.0
	if goal <= 0.0 and _view <= 0.0:
		return
	_view = move_toward(_view, goal, delta / VIEW_SECONDS)
	var left := minf(_pit.x, feet.x) - VIEW_MARGIN.x
	var right := maxf(_pit.y, feet.x) + VIEW_MARGIN.x
	camera.glance_at(Rect2(left, top, right - left, _water.floor_y + VIEW_MARGIN.y - top), smoothstep(0.0, 1.0, _view))


func _on_channel(channel: StringName, active: bool) -> void:
	if active and channel == StringName(_spec["surge"]["channel"]):
		surge()


## 推一次到能推下一次要幾秒（和開關箱的 resets_after 一樣）。
func cycle() -> float:
	var surge: Dictionary = _spec["surge"]
	return float(surge["conduct"]) + float(surge["warn_full"]) + float(surge["live"]) + float(surge["rest"])


## 推上葉輪的電源。還在通電或還沒復歸就沒有反應。
func surge() -> void:
	if _filming or _surge >= 0.0 or not _spec.has("surge"):
		return
	_surge = 0.0
	_warning = float(_spec["surge"]["warn" if surface_y() > lerpf(_water.brim, _water.floor_y, 0.5) else "warn_full"])
	_arc_in = 0.0
	_from = _nearest_cable()
	Sfx.play(&"arc_discharge", -6.0)


## 帶電的東西掉進水裡（巡檢器拖著的探頭）：不走電纜，水面直接開始閃；兩邊的開關箱一起跳掉。
func _shorted() -> void:
	if _surge >= 0.0 or _filming:
		return
	EventBus.mechanism_toggled.emit(StringName(_spec["surge"]["channel"]), true)
	_surge = maxf(_surge, float(_spec["surge"]["conduct"]) - 0.001)


## 站在水裡的機器只露出上半截，又在暗處：讓水面的反光描出上緣。
func _light_wet() -> void:
	for enemy: Variant in _wet:
		if is_instance_valid(enemy) and enemy.creature != null and not _wades(enemy):
			enemy.creature.rim(Vector2.ZERO, 0.0)
	_wet.clear()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.creature != null and _wades(enemy):
			enemy.creature.rim(Vector2(0.0, -1.0), RIM[_pool.state])
			_wet.append(enemy)


func _wades(enemy: Enemy) -> bool:
	return _pool.rect().grow(2.0).has_point(enemy.global_position)


func _run_surge(delta: float) -> void:
	_fit_pool()
	if _surge < 0.0:
		return
	var spec: Dictionary = _spec["surge"]
	var before := _surge
	_surge += delta
	var warn := float(spec["conduct"])
	var live := warn + _warning
	var trip := live + float(spec["live"])
	if before < warn and _surge >= warn:
		_pool.warn()
		Sfx.play(&"zap", -10.0, 0.1)
	if before < live and _surge >= live:
		_pool.go_live(float(spec["live"]))
		Sfx.play(&"short_circuit", -4.0)
	if before < trip and _surge >= trip:
		Sfx.play(&"power_down", -6.0)
	if _surge >= cycle():
		_surge = -1.0
	_charge.queue_redraw()
	if _surge < 0.0 or _surge >= trip:
		return
	_arc_in -= delta
	if _arc_in > 0.0:
		return
	var soft := Settings.get_reduce_flashes()
	_arc_in = ARC_EVERY * (3.0 if soft else 1.4)
	var into := Vector2(_middle.x, _water.surface_at(_middle.x))
	if _surge < warn:   # 沿著電纜跑到輪軸，再往下跑進水裡
		var way := _from.duplicate()
		way.append_array([_middle, into])
		var at := _along(way, _surge / warn)
		Fx.arc(_along(way, maxf(0.0, _surge / warn - 0.12)), at, ARC, 0.12, 1.6, 0.2, 1)
		Fx.sparks(at, ARC, 2, 80.0, 0.25, Vector2.DOWN, 1.4)
		return
	Fx.arc(_middle + Vector2(randf_range(-6.0, 6.0), 0.0), into + Vector2(randf_range(-26.0, 26.0), 0.0), ARC, 0.1, 1.6, 0.22, 1)
	if _pool.is_live():
		var span := water_span()
		for i in 2:
			var x := randf_range(span.x, span.y - 30.0)
			var to := x + randf_range(16.0, 44.0)
			Fx.arc(Vector2(x, _water.surface_at(x) - 1.0), Vector2(to, _water.surface_at(to) - 1.0), ARC, 0.1, 1.2, 0.3, 0)
		Fx.flash_light(Vector2(randf_range(span.x, span.y), into.y - 8.0), ARC, 150.0, 0.2 if soft else 0.55, 0.12, 0.06)


## 水面閃（預警）與通電時水裡的光：越靠近水面越亮，斜坡那邊跟著水底收。
func _draw_charge() -> void:
	if _pool.state == LiveWater.State.CALM:
		return
	var soft := Settings.get_reduce_flashes()
	var glow := 0.16 + 0.16 * sin(_surge * (8.0 if soft else 24.0))
	if _pool.is_live():
		glow = 0.42 if soft else 0.36 + 0.1 * sin(_surge * 40.0)
	var span := water_span()
	var last := Vector2.INF
	for i in 25:
		var x := lerpf(span.x, span.y, i / 24.0)
		var here := Vector2(x, _water.surface_at(x))
		if last != Vector2.INF:
			var lit := Color(ARC, glow * 0.45)   # 水面最亮，水裡只微微發光：誰在裡面要看得到
			var clear := Color(ARC, glow * 0.04)
			_charge.draw_polygon(PackedVector2Array([last, here, Vector2(x, maxf(here.y + 0.6, _water.floor_at(x))), Vector2(last.x, maxf(last.y + 0.6, _water.floor_at(last.x)))]),
					PackedColorArray([lit, lit, clear, clear]))
			_charge.draw_line(last, here, Color(ARC, minf(1.0, glow * 2.2)), 1.2)
		last = here


## 每一個同頻道的開關箱都有一條電纜沿著上橋底下拉到輪軸。
func _hang_cables() -> void:
	var line := _layer(WorldLayers.DECOR)
	for node in get_tree().get_nodes_in_group(MechanismSwitch.GROUP):
		var box := node as ChannelSwitch
		if box == null or not is_ancestor_of(box) and not get_parent().is_ancestor_of(box) or box.data.channel != StringName(_spec["surge"]["channel"]):
			continue
		var start := box.global_position + Vector2(0.0, box._art_rect().position.y)
		var high := _middle.y - SIZE * 0.5 + CABLE_DROP
		var way := PackedVector2Array([start, Vector2(start.x, high)])
		var run := _middle.x - start.x
		var clips := maxi(1, roundi(absf(run) / CABLE_CLIP))
		for i in clips * 6:
			var t := (i + 1.0) / (clips * 6)
			way.append(Vector2(start.x + run * t, high + CABLE_SAG * absf(sin(t * clips * PI))))
		way.append(_middle + LAMP * 0.5)
		_cables.append(way)
		for look: Array in [[4.0, Color(0.05, 0.055, 0.07)], [1.4, Color(0.3, 0.33, 0.36)]]:
			var cable := Line2D.new()
			cable.points = way
			cable.width = look[0]
			cable.default_color = look[1]
			cable.joint_mode = Line2D.LINE_JOINT_ROUND
			line.add_child(cable)
	if _cables.is_empty():
		push_error("[PumpSump] 地圖上沒有頻道 %s 的開關箱" % _spec["surge"]["channel"])


## 主角旁邊那個開關箱的電纜（推的多半就是那一個）。
func _nearest_cable() -> PackedVector2Array:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var best := PackedVector2Array([_middle])
	var gap := INF
	for way in _cables:
		var away := absf(way[0].x - player.global_position.x) if player != null else 0.0
		if away < gap:
			gap = away
			best = way
	return best


static func _along(way: PackedVector2Array, share: float) -> Vector2:
	var total := 0.0
	for i in way.size() - 1:
		total += way[i].distance_to(way[i + 1])
	var left := total * clampf(share, 0.0, 1.0)
	for i in way.size() - 1:
		var leg := way[i].distance_to(way[i + 1])
		if left <= leg and leg > 0.0:
			return way[i].lerp(way[i + 1], left / leg)
		left -= leg
	return way[-1]


## 軸承蓋上的燈：水滿著是紅的，轉的時候是琥珀色，降到低線是綠的。
func _draw_bulb() -> void:
	var color := Color(1.0, 0.62, 0.2) if _speed > 0.05 else Color(0.35, 0.95, 0.6) if _is_low() else Color(1.0, 0.22, 0.14)
	_bulb.draw_texture_rect(LightKit.soft_texture(), Rect2(-9.0, -9.0, 18.0, 18.0), false, Color(color, 0.35))
	_bulb.draw_texture_rect(LightKit.soft_texture(), Rect2(-3.0, -3.0, 6.0, 6.0), false, color)
