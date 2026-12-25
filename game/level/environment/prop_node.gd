class_name PropNode
extends Node2D
## 場景道具實體：貼圖（受光、有法線）、自發光層、光源、單向平台與牆上的影子。
## 位置是道具左上角（世界座標）。貼圖缺失時顯示替代圖並記錄具體路徑（由 LitTextures 負責）。
## 有光源的道具跟招牌一樣受電力影響：停電時熄滅。

const SWAY_SHADER := preload("res://game/level/environment/sway.gdshader")
const SWAY_EMISSIVE_SHADER := preload("res://game/level/environment/sway_emissive.gdshader")
const SWAY_ADD_SHADER := preload("res://game/level/environment/sway_add.gdshader")
const GLOW_SCAN_SHADER := preload("res://game/level/environment/glow_scan.gdshader")
const RIPPLE_SHADER := preload("res://game/level/environment/puddle_ripple.gdshader")
## 木頭被打壞的樣子（tools/assets/wood_marks.py）。
const WOOD_MARKS := preload("res://art/environment/fixtures/wood_marks.png")
## 往下流的鏽水與水痕：全部擺設共用一張，每種擺設取不同的位置（BG-156）。
const GRIME := preload("res://art/environment/walls/prop_grime.png")
const BLEND_SHADER := preload("res://game/level/environment/prop_blend.gdshader")
const SCREEN_SHADER := preload("res://game/level/environment/screen.gdshader")
## 外框寬（世界像素）：角色的描線在遊戲裡約一個像素。
const ARC_LIT := Color(2.2, 2.5, 3.0)
const OUT_GLOW := Color(0.2, 0.2, 0.2) # 打壞的燈，發光層變成暗的蓋在底圖上
const RIM := 1.1
## 鮮豔的顏色往這一區的空氣色收多少。
const SETTLE := 0.3
const STEAM_INTERVAL := 0.3
const GROUP := &"world_props"
const MARK_PARAMS: Array[StringName] = [&"mark_a", &"mark_b", &"mark_c", &"mark_d", &"mark_e", &"mark_f"]
const LOCAL_FLOW := preload("res://game/level/environment/local_water_flow.gd")

## 搖動（幅度、是否懸掛、是否自發光）→ 共用材質（同設定的道具共用同一份，數量再多也只有幾份）。
static var _sway_materials: Dictionary[Vector3, ShaderMaterial] = {}
## 螢幕掃描強度 → 共用材質；有一台一台螢幕的每種擺設各一份。
static var _scan_materials: Dictionary[String, ShaderMaterial] = {}
static var _ripple_material: ShaderMaterial
## 「減少動態」要停住的材質（呼吸、局部擺動），每種擺設各一份：鍵是擺設 id 加用途。
static var _motion_materials: Dictionary[String, ShaderMaterial] = {}
## 水窪漣漪跟著雨勢（BG-104，RainLayer 每影格設定；0＝不下雨，水面靜止）。
static var _puddle_rain := 0.0
## 這一區空氣的顏色（關卡進場時給，見 set_air）。
static var _air := Color(0.5, 0.55, 0.62)
## 這一關的牆整張重畫過時，擺設要調成的樣子（見 set_tone）。
static var _tone := {}

var data: PropData
var flip := false
## 站在地上（不是掛著）：底部有髒污。關卡擺放時給。
var standing := false
## 關卡擺放的位置（被射斷掉下去之後，存檔仍認得是哪一件）。
var home := Vector2.ZERO

var _sprite: Sprite2D
var _glow_sprite: Sprite2D
var _caption: PropCaption
var _light: PointLight2D
## 供電倍率：別的東西搶電時調低（NE-560：線圈召雷時，屋頂的探照燈慢慢暗到四成）；1＝平常。燈光與發光層一起變。
var supply := 1.0
## 被打到、訊號不良時暗一下（flutter），壞掉幾台螢幕就少幾分光；1＝平常。
var _surge := 1.0
var lit_share := 1.0
var _out := false
var _surge_tween: Tween
var _arc_tween: Tween
var _time := 0.0
var _steam_timer := 0.0
var _steam_spread := 2.0
var _on_screen := false
var _power_threshold := randf_range(0.1, 0.95)


## 場景裡第一個這種道具；沒有就是 null。
static func find(tree: SceneTree, id: StringName) -> PropNode:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var prop := node as PropNode
		if prop != null and prop.data != null and prop.data.id == id:
			return prop
	return null


func setup(p_data: PropData, top_left: Vector2, p_flip := false, p_standing := false) -> void:
	data = p_data
	standing = p_standing
	flip = p_flip
	position = top_left
	home = top_left
	name = String(data.id)


func _ready() -> void:
	if data == null:
		return
	add_to_group(GROUP)
	var size := data.size
	var tex := LitTextures.load_texture(data.texture, Vector2i(size) * PropData.TEXTURE_SCALE)
	var sprite := Sprite2D.new()
	_sprite = sprite
	sprite.texture = tex
	sprite.centered = false
	sprite.scale = _scale_for(tex)
	_apply_flip(sprite)
	sprite.material = body_material(data, tex)
	if standing and not _in_atlas(tex) and PropGrounding.wants_shadow(data, Rect2(Vector2.ZERO, size)):
		sprite.set_instance_shader_parameter(&"stand_px", size.y)
	add_child(sprite)
	if data.layer == PropData.Layer.FRONT:
		z_index = WorldLayers.FRONT_PROPS
	elif data.layer == PropData.Layer.FLOOR:
		z_index = WorldLayers.TERRAIN + 1
	if data.has_glow:
		_add_glow()
	if data.keep_clear:
		PromptLayout.add_obstacle(self, func() -> Rect2: return Rect2(global_position, size))
	if not data.caption.is_empty():
		_caption = PropCaption.attach(self, data, flip)
	if data.light_radius > 0.0:
		_add_light()
	if data.platform.size.x > 0.0:
		_add_body(data.platform, Layers.PLATFORM, true)
	if data.backstop.size.x > 0.0:
		_add_body(data.backstop, Layers.BACKSTOP, false)
	# 自己會發光的擺設不投影：光就在它身上，會把自己投成一大片影子。
	if data.wall_shadow and data.light_radius <= 0.0:
		add_to_group(WallShadows.CASTER_GROUP)
	if not data.steam_wisps.is_empty():
		SteamWisp.attach(sprite, data)
	if not data.flames.is_empty():
		PropFlame.attach(self)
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
	if (sprite.material as ShaderMaterial).shader != BLEND_SHADER:  # 資料寫錯時沒有動態，維持靜止
		kicked = data.sway if data.sway > 0.0 else data.nudge if data.nudge > 0.0 else data.part_sway if not data.sway_parts.is_empty() else 0.0
	if kicked > 0.0:
		# 被角色穿過或被爆炸震到時多擺一下（BG-64）；自發光層跟著本體一起。
		var swaying: Array[CanvasItem] = [sprite]
		if _glow_sprite != null:
			swaying.append(_glow_sprite)
		var kick := SwayKick.attach(self, swaying, Rect2(Vector2.ZERO, data.size), kicked, data.id)
		if kick != null and data.impacts.has("swing"):
			kick.swing_from(self, Vector2(data.size.x * 0.5, 0.0), data.size.y)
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


static func _scan_material(prop: PropData) -> ShaderMaterial:
	var strength := prop.glow_scan
	var key := str(strength) if prop.screens.is_empty() else String(prop.id)
	if not _scan_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = GLOW_SCAN_SHADER
		material.set_shader_parameter(&"strength", strength)
		_scan_materials[key] = material
		_set_screens(material, prop)
	return _scan_materials[key]


static func _set_screens(material: ShaderMaterial, prop: PropData) -> void:
	var rects := PackedVector4Array()
	for r in prop.screens:
		rects.append(Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	material.set_shader_parameter(&"screen_count", rects.size())
	rects.resize(8)
	material.set_shader_parameter(&"screens", rects)


## 本體的材質（BG-124）：每種擺設一份，會動的用自己的著色器，不會動的用 prop_blend；全部都有同一套融入場景的處理
## （外框、底部髒污、鮮豔度，見 prop_blend.gdshaderinc），所以新的擺設放進來就有，不用另外設定。
static func body_material(prop: PropData, tex: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = null
	if prop.sway > 0.0 or (prop.nudge > 0.0 and prop.sway_parts.is_empty()):  # 只有 nudge：沒有風，只有被擦過的位移
		# 吊著整個晃的（swing）由 SwayKick 轉整件，圖本身不歪；燈才會跟著走。
		var wind := 0.0 if prop.impacts.has("swing") else prop.sway
		material = motion_material("%s:sway:%s:%s" % [prop.id, wind, prop.sway_hang], SWAY_SHADER, {&"amplitude": wind, &"hang": prop.sway_hang})
	elif not prop.sway_parts.is_empty():
		material = part_sway_material(prop)
	elif prop.breathe_region.size.x > 0.0:
		material = breathe_material(prop)
	elif prop.spin_region.size.x > 0.0:
		material = spin_material(prop)
	elif not prop.screens.is_empty():
		material = motion_material("%s:screen" % prop.id, SCREEN_SHADER, {})
		_set_screens(material, prop)
	if material == null:
		material = motion_material("%s:still" % prop.id, BLEND_SHADER, {})
	if prop.impacts.has("glass"):
		material.set_shader_parameter(&"glass", Vector4(prop.glass_region.position.x, prop.glass_region.position.y, prop.glass_region.size.x, prop.glass_region.size.y))
	material.set_shader_parameter(&"density", tex.get_width() / maxf(prop.size.x, 1.0))
	material.set_shader_parameter(&"foot", 1.0 - ScenerySupport.ground_offset(prop.id, prop.size.y) / maxf(prop.size.y, 1.0))
	material.set_shader_parameter(&"settle", SETTLE)
	material.set_shader_parameter(&"air", _air)
	material.set_meta(&"prop", prop.id)
	_match_wall(material)
	# 圖集裡的一格（告示的單頁）往外讀會讀到隔壁那一格：只收顏色，不處理外框與底部。
	material.set_meta(&"rim", 0.0 if prop.inked or _in_atlas(tex) else RIM)
	_sync_material(material)
	return material


static func _in_atlas(tex: Texture2D) -> bool:
	return tex is AtlasTexture or (tex is CanvasTexture and (tex as CanvasTexture).diffuse_texture is AtlasTexture)


## 牆整張重畫過的關卡：擺設調到和牆同一個亮度、濃淡與髒污（WallPlate.tone，一張地圖一組數字）；空的＝照原圖。
static func set_tone(tone: Dictionary) -> void:
	_tone = tone
	for material: ShaderMaterial in _motion_materials.values():
		_match_wall(material)


static func _match_wall(material: ShaderMaterial) -> void:
	var id := String(material.get_meta(&"prop", &""))
	if id.is_empty():
		return  # 不是擺設（過場的零件也用同一套著色器）
	material.set_shader_parameter(&"wall_tone", Vector4(float(_tone.get("top", 0.0)), float(_tone.get("colour", 1.0)), float(_tone.get("dirt", 0.0)), float(_tone.get("keep", {}).get(id, 0.0))))
	material.set_shader_parameter(&"grime_at", Vector2(id.hash() % 61, id.hash() % 53))


## 這一區空氣的顏色：擺設特別鮮豔的顏色往它收。只取色相，亮度固定，暗的區域不會因此更暗。
static func set_air(color: Color) -> void:
	var peak := maxf(maxf(color.r, color.g), color.b)
	_air = Color(color.r / peak, color.g / peak, color.b / peak).lerp(Color.WHITE, 0.35) if peak > 0.001 else Color(0.8, 0.85, 0.9)
	for material: ShaderMaterial in _motion_materials.values():
		material.set_shader_parameter(&"air", _air)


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
	var material := ArtMotion.parts_material(String(prop.id), parts, prop.part_sway, prop.size.x, draw)
	if material != null:
		material.set_shader_parameter(&"tall", prop.size.y / maxf(prop.size.x, 1.0))
		material.set_shader_parameter(&"loose", 1.0 if prop.sway_loose else 0.0)
	return material


static func motion_material(key: String, shader: Shader, parameters: Dictionary) -> ShaderMaterial:
	if not Settings.display_changed.is_connected(_sync_motion):
		Settings.display_changed.connect(_sync_motion)
	if not _motion_materials.has(key):
		_motion_materials[key] = ShaderMaterial.new()
		_motion_materials[key].set_shader_parameter(&"wood_marks", WOOD_MARKS)
		_motion_materials[key].set_shader_parameter(&"grime_map", GRIME)
	var material := _motion_materials[key]
	material.shader = shader
	for name: StringName in parameters:
		material.set_shader_parameter(name, parameters[name])
	_sync_material(material)
	return material


static func _sync_motion() -> void:
	for material: ShaderMaterial in _motion_materials.values():
		_sync_material(material)


## 跟著設定走的參數：減少動態，與最低光影品質不處理外框（省下多讀的五次貼圖）。
static func _sync_material(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"motion", 0.0 if Settings.get_reduce_ui_motion() else 1.0)
	material.set_shader_parameter(&"rim", float(material.get_meta(&"rim", 0.0)) if LightQuality.tier() > LightQuality.Tier.LOW else 0.0)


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
		_glow_sprite.material = sway_material(0.0 if data.impacts.has("swing") else data.sway, data.sway_hang, true)
	elif not data.sway_parts.is_empty() and data.sway_parts_problem().is_empty():
		_glow_sprite.material = part_sway_material(data, ArtMotion.Draw.UNSHADED)
	elif data.nudge > 0.0:
		_glow_sprite.material = sway_material(0.0, data.sway_hang, true)
	elif data.ripple and not data.has_local_flow():
		_glow_sprite.material = ripple_material()
	elif data.glow_life:
		_glow_sprite.material = LightKit.window_life_material()
	elif data.glow_scan > 0.0:
		_glow_sprite.material = _scan_material(data)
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


func _add_body(rect: Rect2, layer: int, one_way: bool) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	if flip:
		rect.position.x = data.size.x - rect.position.x - rect.size.x
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = rect.position + rect.size * 0.5
	collision.one_way_collision = one_way
	body.add_child(collision)
	add_child(body)


## 燈被打壞（PropImpact）：光熄掉，不再亮。底圖畫的是亮著的樣子，所以發光層不能只是藏起來：留著蓋一層暗的，底圖最亮的地方也一起壓暗。
func put_out() -> void:
	supply = 0.0
	_out = true
	if _sprite != null:
		_sprite.set_instance_shader_parameter(&"unlit", 1.0)
	if _light != null:
		_light.enabled = false
	if _glow_sprite != null:
		_glow_sprite.self_modulate = OUT_GLOW
	if _caption != null:
		_caption.modulate.a = 0.25  # 字還在板子上，只是不亮了
	set_process(data.steam and data.steam_wisps.is_empty())


## 燈已經熄了、不會再亮。
func is_out() -> bool:
	return _out


## 照原圖改幾個地方（販賣機賣掉的罐子）：本體、法線與發光層用同一個 edit 改；key 一樣的共用同一份。
## 貼上去的是有顏色的圖時，法線要另外給 edit_normal，不然那一塊會照顏色打光、浮出一個方塊。
func redraw_art(key: String, edit: Callable, edit_normal := edit) -> void:
	for sprite: Sprite2D in [_sprite, _glow_sprite]:
		if sprite == null:
			continue
		var path := data.texture if sprite == _sprite else data.glow_path()
		var art := LitTextures.cached(path + key)
		if art == null:
			var original := RigLibrary.optional_texture(path)
			if original == null:
				continue   # 缺圖已經在別處回報
			var normal := RigLibrary.optional_texture(RigLibrary.companion_normal_path(path)) if sprite == _sprite else null
			if normal != null and normal.get_size() == original.get_size():
				normal = _edited(normal, edit_normal)   # 法線不跟著改，拿走的東西還會留下打光的輪廓
			art = LitTextures.add(path + key, _edited(original, edit), normal)
		sprite.texture = art


static func _edited(original: Texture2D, edit: Callable) -> Texture2D:
	var image := original.get_image()
	if image.is_compressed():
		image.decompress()
	edit.call(image)
	return ImageTexture.create_from_image(image)


## 整件換成壞掉的樣子（尺寸不變）；找不到圖就照原樣。
func show_broken(path: String) -> void:
	if _sprite == null or not ResourceLoader.exists(path):
		push_warning("[PropNode] %s 找不到壞掉的圖 %s，照原樣" % [data.id if data != null else &"?", path])
		return
	_sprite.texture = LitTextures.load_texture(path)
	_sprite.scale = _scale_for(_sprite.texture)


## 留下的痕跡（PropImpact，最多六個）：xy 是在貼圖上的位置（0～1），z 是大小（世界像素），w 是哪一種。
func show_marks(marks: Array[Vector4]) -> void:
	paint_marks(_sprite, marks)


## 任何用 prop_blend 的圖都可以留痕跡（打得破的木箱也用這個）。
static func paint_marks(sprite: Sprite2D, marks: Array[Vector4]) -> void:
	if sprite != null:
		for i in mini(marks.size(), MARK_PARAMS.size()):
			sprite.set_instance_shader_parameter(MARK_PARAMS[i], marks[i])


## 布被打到的地方凹下去：at 是貼圖上的位置，push 是往哪裡凹（世界像素）；0 就是平的。只有局部擺動的擺設看得到。
func dent(at: Vector2, push: Vector2) -> void:
	for sprite: Sprite2D in [_sprite, _glow_sprite]:
		if sprite != null:
			sprite.set_instance_shader_parameter(&"dent", Vector4(at.x, at.y, push.x, push.y))


## 電弧從自己身上跳出去的那一瞬間，黑漆漆的鋼架也看得到（光只加在旁邊，深色的東西照了等於沒照）。
func lit_by_arc(strength: float) -> void:
	if _sprite == null or Settings.get_reduce_flashes():
		return
	if _arc_tween != null:
		_arc_tween.kill()
	_sprite.self_modulate = Color.WHITE.lerp(ARC_LIT, strength)
	_arc_tween = create_tween()
	_arc_tween.tween_property(_sprite, ^"self_modulate", Color.WHITE, 0.26).set_ease(Tween.EASE_OUT)


## 第幾台螢幕花掉多少（0～1，負的＝黑掉），以及哪幾台已經壞了（位元）。
func show_screens(index: int, amount: float, dead: int) -> void:
	for sprite: Sprite2D in [_sprite, _glow_sprite]:
		if sprite != null:
			sprite.set_instance_shader_parameter(&"glitch", Vector2(index, amount))
			sprite.set_instance_shader_parameter(&"dead_screens", dead)


## 電不穩：光與發光層暗一下、再亮、再暗一點點，然後恢復。depth 是最暗時少掉幾成。
func flutter(depth: float, seconds: float) -> void:
	if _surge_tween != null:
		_surge_tween.kill()
	_surge_tween = create_tween()
	for step: Array in [[1.0 - depth, 0.12], [0.9, 0.2], [1.0 - depth * 0.6, 0.18], [1.0, 0.5]]:
		_surge_tween.tween_property(self, ^"_surge", step[0], seconds * float(step[1]))


## 電被打掉了：全暗 hold 秒，再花 back 秒慢慢亮回來。
func go_dark(hold: float, back: float) -> void:
	if _surge_tween != null:
		_surge_tween.kill()
	_surge = 0.0
	_surge_tween = create_tween()
	_surge_tween.tween_property(self, ^"_surge", 1.0, back).set_delay(hold)


## 吊繩斷了（PropImpact）：不再隨風擺動。
func hang_loose() -> void:
	if _sprite == null:
		return
	var still := motion_material("%s:fallen" % data.id, BLEND_SHADER, {})
	var before := _sprite.material as ShaderMaterial
	for parameter: StringName in [&"density", &"foot", &"settle", &"air", &"wall_tone", &"grime_at"]:
		still.set_shader_parameter(parameter, before.get_shader_parameter(parameter))
	still.set_meta(&"rim", before.get_meta(&"rim", 0.0))
	still.set_meta(&"prop", data.id)
	_sync_material(still)
	_sprite.material = still
	if _glow_sprite != null:
		_glow_sprite.hide()


## 只在畫面內才冒蒸汽（離開畫面就不再發射粒子）。
func _add_steam_gate() -> void:
	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(-24, -64, data.size.x + 48, data.size.y + 96)
	notifier.screen_entered.connect(func() -> void: _on_screen = true)
	notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(notifier)


func _process(delta: float) -> void:
	_time += delta
	if data.steam and data.steam_wisps.is_empty() and _on_screen:
		_steam_timer -= delta
		if _steam_timer <= 0.0:
			_steam_timer = STEAM_INTERVAL * randf_range(0.7, 1.4)
			Fx.steam(steam_world_position(Vector2(randf_range(-_steam_spread, _steam_spread), 0.0)))
	var gate := 1.0
	if data.light_radius > 0.0:
		gate = LightKit.emissive_scale * (1.0 if data.own_power else LightKit.power_gate(LightKit.lamp_power, _power_threshold))
	var flick := supply * _surge * lit_share
	if data.flicker > 0.0:
		flick *= 1.0 - data.flicker * (0.5 + 0.5 * sin(_time * 29.0) * sin(_time * 6.7))
	if _light != null:
		_light.enabled = gate > 0.0
		_light.energy = data.light_energy * flick * gate
	if _glow_sprite != null and not _out:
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
