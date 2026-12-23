class_name PropNode
extends Node2D
## 場景道具實體：貼圖（受光、有法線）、自發光層、光源、單向平台與遮光。
## 位置是道具左上角（世界座標）。貼圖缺失時顯示替代圖並記錄具體路徑（由 LitTextures 負責）。
## 有光源的道具跟招牌一樣受電力影響：停電時熄滅。

const SWAY_SHADER := preload("res://game/level/environment/sway.gdshader")
const SWAY_EMISSIVE_SHADER := preload("res://game/level/environment/sway_emissive.gdshader")
const SWAY_ADD_SHADER := preload("res://game/level/environment/sway_add.gdshader")
const GLOW_SCAN_SHADER := preload("res://game/level/environment/glow_scan.gdshader")
const RIPPLE_SHADER := preload("res://game/level/environment/puddle_ripple.gdshader")
const STEAM_INTERVAL := 0.3
const GROUP := &"world_props"
const LOCAL_FLOW := preload("res://game/level/environment/local_water_flow.gd")

## 搖動（幅度、是否懸掛、是否自發光）→ 共用材質（同設定的道具共用同一份，數量再多也只有幾份）。
static var _sway_materials: Dictionary[Vector3, ShaderMaterial] = {}
## 螢幕掃描強度 → 共用材質。
static var _scan_materials: Dictionary[float, ShaderMaterial] = {}
static var _ripple_material: ShaderMaterial
## 「減少動態」要停住的材質（呼吸、局部擺動），每種擺設各一份：鍵是擺設 id 加用途。
static var _motion_materials: Dictionary[String, ShaderMaterial] = {}
## 水窪漣漪跟著雨勢（BG-104，RainLayer 每影格設定；0＝不下雨，水面靜止）。
static var _puddle_rain := 0.0

var data: PropData
var flip := false

var _glow_sprite: Sprite2D
var _caption: PropCaption
var _light: PointLight2D
## 供電倍率：別的東西搶電時調低（NE-560：線圈召雷時，屋頂的探照燈慢慢暗到四成）；1＝平常。燈光與發光層一起變。
var supply := 1.0
var _time := 0.0
var _steam_timer := 0.0
var _steam_spread := 2.0
var _on_screen := false
var _power_threshold := randf_range(0.1, 0.95)


func setup(p_data: PropData, top_left: Vector2, p_flip := false) -> void:
	data = p_data
	flip = p_flip
	position = top_left
	name = String(data.id)


func _ready() -> void:
	if data == null:
		return
	add_to_group(GROUP)
	var size := data.size
	var tex := LitTextures.load_texture(data.texture, Vector2i(size) * PropData.TEXTURE_SCALE)
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.scale = _scale_for(tex)
	_apply_flip(sprite)
	if data.sway > 0.0:
		sprite.material = sway_material(data.sway, data.sway_hang)
	elif not data.sway_parts.is_empty():
		sprite.material = part_sway_material(data)
	elif data.nudge > 0.0:
		sprite.material = sway_material(0.0, data.sway_hang)  # 沒有風，只有被擦過的位移
	elif data.breathe_region.size.x > 0.0:
		sprite.material = breathe_material(data)
	elif data.spin_region.size.x > 0.0:
		sprite.material = spin_material(data)
	add_child(sprite)
	if data.layer == PropData.Layer.FRONT:
		z_index = WorldLayers.FRONT_PROPS
	if data.has_glow:
		_add_glow()
	if data.keep_clear:
		PromptLayout.add_obstacle(self, func() -> Rect2: return Rect2(global_position, size))
	if not data.caption.is_empty():
		_caption = PropCaption.attach(self, data, flip)
	if data.light_radius > 0.0:
		_add_light()
	if data.platform.size.x > 0.0:
		_add_platform()
	if data.casts_shadow:
		_add_occluder()
	# 自己會發光的擺設不投影：光就在它身上，會把自己投成一大片影子。
	if data.wall_shadow and data.light_radius <= 0.0:
		add_to_group(WallShadows.CASTER_GROUP)
	if not data.steam_wisps.is_empty():
		SteamWisp.attach(sprite, data)
	if data.steam and data.steam_wisps.is_empty():
		if data.steam_spread_valid():
			_steam_spread = data.steam_spread
		else:
			push_warning("[PropNode] %s 蒸汽散布無效，使用預設 2" % data.id)
		_add_steam_gate()
	RainShelter.attach_to_prop(self, data.id, size, flip)
	WindowRain.attach_to_prop(self, data.id, size, flip, tex)
	if data.has_local_flow():
		if data.local_flow_valid() and ResourceLoader.exists(data.texture):
			var flow := LOCAL_FLOW.new()
			flow.name = "LocalWaterFlow"
			add_child(flow)
			flow.setup(data, sprite, _glow_sprite)
		else:
			push_warning("[PropNode] %s 局部水流 UV 無效，保留靜態圖" % data.id)
	if data.has_drip():
		if data.drip_valid():
			var drip := LocalDrip.new()
			drip.name = "LocalDrip"
			add_child(drip)
			drip.setup(data, flip)
		else:
			push_warning("[PropNode] %s 滴水資料無效（出水口要在承接面上方、都在貼圖範圍內），保留靜態圖" % data.id)
	if data.critter_range > 0.0:
		PropCritter.attach(self, sprite, data)
	_register_loop()
	var kicked := 0.0
	if sprite.material != null:  # 資料寫錯時沒有材質，維持靜止
		kicked = data.sway if data.sway > 0.0 else data.nudge if data.nudge > 0.0 else data.part_sway if not data.sway_parts.is_empty() else 0.0
	if kicked > 0.0:
		# 被角色穿過或被爆炸震到時多擺一下（BG-64）；自發光層跟著本體一起。
		var swaying: Array[CanvasItem] = [sprite]
		if _glow_sprite != null:
			swaying.append(_glow_sprite)
		SwayKick.attach(self, swaying, Rect2(Vector2.ZERO, data.size), kicked, data.id)
	set_process(data.has_glow or data.light_radius > 0.0 or (data.steam and data.steam_wisps.is_empty()))
	_time = randf() * 10.0


static func sway_material(amplitude: float, hang: bool, emissive := false) -> ShaderMaterial:
	return sway_material_for(amplitude, hang, ArtMotion.Draw.UNSHADED if emissive else ArtMotion.Draw.LIT)


static func sway_material_for(amplitude: float, hang: bool, draw: ArtMotion.Draw) -> ShaderMaterial:
	var key := Vector3(amplitude, 1.0 if hang else 0.0, float(draw))
	if not _sway_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = [SWAY_SHADER, SWAY_EMISSIVE_SHADER, SWAY_ADD_SHADER][draw]
		material.set_shader_parameter(&"amplitude", amplitude)
		material.set_shader_parameter(&"hang", hang)
		_sway_materials[key] = material
	return _sway_materials[key]


## 水窪漣漪材質（全部水窪共用同一份）。
static func ripple_material() -> ShaderMaterial:
	if _ripple_material == null:
		_ripple_material = ShaderMaterial.new()
		_ripple_material.shader = RIPPLE_SHADER
		_ripple_material.set_shader_parameter(&"rain", _puddle_rain)
	return _ripple_material


## 水窪漣漪的雨勢（相對中雨，0＝靜止）。只有值變了才更新共用材質。
static func set_puddle_rain(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.6) if is_finite(amount) else 0.0
	if is_equal_approx(amount, _puddle_rain):
		return
	_puddle_rain = amount
	if _ripple_material != null:
		_ripple_material.set_shader_parameter(&"rain", amount)


static func puddle_rain() -> float:
	return _puddle_rain


static func _scan_material(strength: float) -> ShaderMaterial:
	if not _scan_materials.has(strength):
		var material := ShaderMaterial.new()
		material.shader = GLOW_SCAN_SHADER
		material.set_shader_parameter(&"strength", strength)
		_scan_materials[strength] = material
	return _scan_materials[strength]


## 呼吸的材質（NE-462）：每種擺設一份。資料不對就記錄並保持靜止。
static func breathe_material(prop: PropData) -> ShaderMaterial:
	var problem := prop.breathe_problem()
	if not problem.is_empty():
		push_error("[PropNode] %s 的呼吸資料有問題，保持靜止：%s" % [prop.id, problem])
		return null
	# 翻轉的擺設：貼圖 UV 是原圖的，不用另外鏡像（Sprite2D 的 flip 只翻畫的位置）。
	var r := prop.breathe_region
	return motion_material("%s:breathe" % prop.id, preload("res://game/level/environment/breathe.gdshader"), {
		&"region": Vector4(r.position.x, r.position.y, r.size.x, r.size.y), &"amount": prop.breathe_amount,
		&"period": prop.breathe_period, &"phase": float(hash(prop.id) % 628) / 100.0})


## 轉動的材質（BG-124）：每種擺設一份。資料不對就記錄並保持靜止。
static func spin_material(prop: PropData) -> ShaderMaterial:
	var problem := prop.spin_problem()
	if not problem.is_empty():
		push_error("[PropNode] %s 的轉動有問題，保持靜止：%s" % [prop.id, problem])
		return null
	var r := prop.spin_region
	return motion_material("%s:spin" % prop.id, preload("res://game/level/environment/spin.gdshader"), {
		&"region": Vector4(r.position.x, r.position.y, r.size.x, r.size.y), &"blades": float(prop.spin_blades),
		&"speed": prop.spin_speed, &"phase": float(hash(prop.id) % 628) / 100.0})


## 局部擺動的材質（BG-113）：每種擺設一份，自發光層另一份（同樣的位移、不受光）。資料不對就記錄並保持靜止。
static func part_sway_material(prop: PropData, draw := ArtMotion.Draw.LIT) -> ShaderMaterial:
	var problem := prop.sway_parts_problem()
	if not problem.is_empty():
		if draw == ArtMotion.Draw.LIT:
			push_error("[PropNode] %s 的局部擺動有問題，保持靜止：%s" % [prop.id, problem])
		return null
	var parts := PackedVector4Array()
	for r in prop.sway_parts:
		parts.append(Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	return ArtMotion.parts_material(String(prop.id), parts, prop.part_sway, prop.size.x, draw)


static func motion_material(key: String, shader: Shader, parameters: Dictionary) -> ShaderMaterial:
	if not Settings.display_changed.is_connected(_sync_motion):
		Settings.display_changed.connect(_sync_motion)
	if not _motion_materials.has(key):
		_motion_materials[key] = ShaderMaterial.new()
	var material := _motion_materials[key]
	material.shader = shader
	for name: StringName in parameters:
		material.set_shader_parameter(name, parameters[name])
	material.set_shader_parameter(&"motion", 0.0 if Settings.get_reduce_ui_motion() else 1.0)
	return material


static func _sync_motion() -> void:
	for material: ShaderMaterial in _motion_materials.values():
		material.set_shader_parameter(&"motion", 0.0 if Settings.get_reduce_ui_motion() else 1.0)


## 會動的部件（落水管、蒸氣、冷氣外機、通風扇、霓虹、滴水）登記定點迴圈；哪個部件用哪一種見 data/audio/prop_loops.json（BG-131）。
func _register_loop() -> void:
	var features := PackedStringArray()
	if data.has_local_flow():
		features.append("flow")
	if data.has_drip():
		features.append("drip")
	Ambience.prop_loops.add(self, PropLoops.kind_for(data.id, features), data.size * 0.5)


func _scale_for(tex: Texture2D) -> Vector2:
	var tex_size := Vector2(tex.get_size())
	return Vector2(data.size.x / maxf(tex_size.x, 1.0), data.size.y / maxf(tex_size.y, 1.0))


func _apply_flip(sprite: Sprite2D) -> void:
	if flip:
		sprite.flip_h = true


func _add_glow() -> void:
	var glow := RigLibrary.optional_texture(data.glow_path())
	if glow == null:
		push_error("[PropNode] 找不到自發光層：%s" % data.glow_path())
		return
	_glow_sprite = Sprite2D.new()
	_glow_sprite.texture = glow
	_glow_sprite.centered = false
	_glow_sprite.scale = _scale_for(glow)
	_apply_flip(_glow_sprite)
	if data.sway > 0.0:
		# 自發光層跟著本體一起搖（窗光生命與螢幕掃描在搖動的道具上不使用）
		_glow_sprite.material = sway_material(data.sway, data.sway_hang, true)
	elif not data.sway_parts.is_empty() and data.sway_parts_problem().is_empty():
		_glow_sprite.material = part_sway_material(data, ArtMotion.Draw.UNSHADED)
	elif data.nudge > 0.0:
		_glow_sprite.material = sway_material(0.0, data.sway_hang, true)
	elif data.ripple and not data.has_local_flow():
		_glow_sprite.material = ripple_material()
	elif data.glow_life:
		_glow_sprite.material = LightKit.window_life_material()
	elif data.glow_scan > 0.0:
		_glow_sprite.material = _scan_material(data.glow_scan)
	else:
		LightKit.mark_emissive(_glow_sprite)
	_glow_sprite.self_modulate = LightKit.glow(Color.WHITE, data.glow_intensity)
	add_child(_glow_sprite)


func _add_light() -> void:
	_light = LightKit.create_point_light(data.light_color, data.light_radius, data.light_energy)
	var offset := data.light_offset
	if flip:
		offset.x = data.size.x - offset.x
	_light.position = offset
	add_child(_light)


func _add_platform() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Layers.PLATFORM
	body.collision_mask = 0
	var rect := data.platform
	if flip:
		rect.position.x = data.size.x - rect.position.x - rect.size.x
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = rect.position + rect.size * 0.5
	collision.one_way_collision = true
	body.add_child(collision)
	add_child(body)


## 只在畫面內才冒蒸汽（離開畫面就不再發射粒子）。
func _add_steam_gate() -> void:
	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(-24, -64, data.size.x + 48, data.size.y + 96)
	notifier.screen_entered.connect(func() -> void: _on_screen = true)
	notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(notifier)


func _add_occluder() -> void:
	var inset := data.size * 0.12
	var rect := Rect2(inset, data.size - inset * 2.0)
	var polygon := OccluderPolygon2D.new()
	polygon.polygon = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var occluder := LightOccluder2D.new()
	occluder.occluder = polygon
	LightKit.mark_shadow_occluder(occluder)
	add_child(occluder)


func _process(delta: float) -> void:
	_time += delta
	if data.steam and data.steam_wisps.is_empty() and _on_screen:
		_steam_timer -= delta
		if _steam_timer <= 0.0:
			_steam_timer = STEAM_INTERVAL * randf_range(0.7, 1.4)
			Fx.steam(steam_world_position(Vector2(randf_range(-_steam_spread, _steam_spread), 0.0)))
	var gate := LightKit.power_gate(LightKit.lamp_power, _power_threshold) * LightKit.emissive_scale if data.light_radius > 0.0 else 1.0
	var flick := supply
	if data.flicker > 0.0:
		flick *= 1.0 - data.flicker * (0.5 + 0.5 * sin(_time * 29.0) * sin(_time * 6.7))
	if _light != null:
		_light.enabled = gate > 0.0
		_light.energy = data.light_energy * flick * gate
	if _glow_sprite != null:
		var k := flick * gate if data.light_radius > 0.0 else flick
		_glow_sprite.self_modulate = LightKit.glow(Color(1, 1, 1, clampf(k, 0.0, 1.0)), data.glow_intensity)
		if _caption != null:  # 字和畫面用同一路電：停電一起暗，閃的時候一起閃
			_caption.modulate.a = clampf(k, 0.0, 1.0)


## 噴口與本體同一座標契約：支援鏡像與父節點縮放，避免蒸汽離開真正噴口。
func steam_world_position(jitter := Vector2.ZERO) -> Vector2:
	var offset := data.steam_offset if data.steam_offset.is_finite() else Vector2.ZERO
	if flip:
		offset.x = data.size.x - offset.x
	return to_global(offset + jitter)
