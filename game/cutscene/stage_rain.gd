class_name StageRain
extends Node2D
## 過場舞台的雨（BG-107，設計見 design/22-living-scenes/WEATHER.md 第 3.7 節）：和關卡同一套雨（rain_drops.gdshader、
## RainLayer 的層次、每滴的速度與長度變化、陣風），只是座標換成舞台座標（640×360，鏡頭推拉時跟著舞台）。
## 舞台多半是另外畫的插畫背景，所以雨的密度、亮度、風向都由舞台資料各自指定，不直接套關卡的數值：
##   rain     雨勢 0～1（沒寫時由舊欄位 count 換算：140 滴＝中雨 0.55）
##   opacity  整體亮度（舊欄位，0.38＝和關卡的雨一樣亮；插畫偏亮或偏暗的舞台調這個）
##   wind     基準風（舊欄位，負＝往左）；gust 陣風比例（預設 0.5）
##   floor    雨落到這個舞台 y 就停下並在近層畫漣漪（沒寫就一路落出畫面）
##   shelters 畫在插畫裡的傘、雨棚：[{"x": [左, 右], "top": 頂邊 y, "drip": "rim"／"edge"／null}]（舞台座標）；
##            範圍以下不落雨，rim＝只在兩端滴水（傘）、edge＝沿前緣一排（雨棚）
##   color    雨絲的顏色（舊欄位；預設和關卡一樣的淡藍。淺色的插畫背景上用深一點的藍灰，雨絲才看得出來）
## 遠、中兩層畫在演員後面（舞台前景組裡往下退到所有演員之下），近層與最近的長雨絲在演員前面。
## 時鐘是自己的：過場播放時遊戲樹是暫停的，舞台照常處理（Stage 是 PROCESS_MODE_ALWAYS），雨照常下。
## 舞台上掛了擋雨面（RainShelter：傘、棚子）時，擋雨面以下不落雨。
## 演員的臉：在演員前面的近層雨絲畫到臉上時淡掉（最多 MAX_FACES 個演員，依頭的骨頭每影格更新），雨不從臉上劃過。
## 「減少介面動態」：沒有陣風、數量 60%、沒有最近的長雨絲。

const SHADER := preload("res://game/level/environment/rain_drops.gdshader")
const LEGACY_COUNT := 140.0
const LEGACY_OPACITY := 0.38
## 雨循環的範圍（舞台座標）：比畫面（640×360）多一圈，和關卡的雨（畫面加邊）一樣的密度；鏡頭推近、小幅平移時邊緣不會空。
const AREA := Rect2(-60.0, -60.0, 760.0, 480.0)
## 遠、中層的相對 z：舞台前景組在 +100，這兩層退到 -50，在背景（-100）之前、所有演員（0 起）之後。
const BEHIND_ACTORS_Z := -150
const CLOCK_WRAP := 600.0
## 插畫裡的傘：滴水點在頂邊以下多少（傘緣比傘頂低）。
const PAINTED_DRIP_DROP := 6.0
const MAX_FACES := 6
## 臉的圓：頭的骨頭往頭頂移頭圖釘點高度的這個比例當圓心，半徑是頭圖釘點高度的這個比例（含頭髮）。
const FACE_LIFT := 0.5
const FACE_RADIUS := 0.72

var amount := RainLayer.REFERENCE_RAIN
var wind := -0.18
var gust := 0.5
var opacity := LEGACY_OPACITY
var floor_y := INF
var color := Color(Palette.RAIN, 1.0)
## 插畫裡的擋雨面（舞台座標）：x＝左、y＝右、z＝頂邊、w＝滴水方式（RainShelter.DripMode）。
var painted_shelters := PackedVector4Array()
var _droplets: WeatherDroplets
var _drip_clock := 0.0

var _time := 0.0
var _drift := 0.0
var _layers: Array[MultiMeshInstance2D] = []
var _materials: Array[ShaderMaterial] = []
var _stops := PackedVector4Array()
var _stop_count := 0
var _stop_modes := PackedFloat32Array()
var _drip_drops := PackedFloat32Array()
var _reduce_motion := false
var _faces := PackedVector4Array()
var _face_count := 0
## 角色外觀 id → 頭圖釘點的高度（骨架座標）；第一次遇到時算一次。
var _head_sizes := {}


func _init(def: Dictionary = {}) -> void:
	var count: Variant = def.get("count", LEGACY_COUNT)
	amount = _number(def.get("rain"), clampf(float(count) / LEGACY_COUNT * RainLayer.REFERENCE_RAIN, 0.0, 1.0) if count is float or count is int else RainLayer.REFERENCE_RAIN, 0.0, 1.0)
	opacity = _number(def.get("opacity"), LEGACY_OPACITY, 0.0, 1.0)
	wind = _number(def.get("wind"), -0.18, -1.0, 1.0)
	gust = _number(def.get("gust"), 0.5, 0.0, 1.0)
	floor_y = _number(def.get("floor"), INF, -4096.0, 4096.0)
	painted_shelters = parse_shelters(def.get("shelters", []))
	if def.get("color") is String and Color.html_is_valid(def["color"]):
		color = Color(StageLayers.color_of(def["color"]), 1.0)
	_stops.resize(RainLayer.MAX_STOPS)
	_stop_modes.resize(RainLayer.MAX_STOPS)
	_drip_drops.resize(RainLayer.MAX_STOPS)


## 舞台資料的 shelters；寫錯的項目記錄並略過（那一把傘照舊不擋雨）。
static func parse_shelters(raw: Variant) -> PackedVector4Array:
	var result := PackedVector4Array()
	if not raw is Array:
		push_error("[StageRain] shelters 要是陣列（%s），這一層雨沒有擋雨面" % [raw])
		return result
	for entry: Variant in raw:
		var e: Dictionary = entry if entry is Dictionary else {}
		var x: Variant = e.get("x")
		var top: Variant = e.get("top")
		if not x is Array or (x as Array).size() != 2 or not (x[0] is float or x[0] is int) or not (x[1] is float or x[1] is int) 				or float(x[0]) >= float(x[1]) or not (top is float or top is int):
			push_error("[StageRain] 擋雨面 %s 要寫成 {\"x\": [左, 右], \"top\": 頂邊}，左邊要小於右邊，這一筆略過" % [entry])
			continue
		var drip: Variant = e.get("drip", null)
		var mode := RainShelter.DripMode.RIM if drip == "rim" else (RainShelter.DripMode.EDGE if drip == "edge" else RainShelter.DripMode.NONE)
		result.append(Vector4(float(x[0]), float(x[1]), float(top), float(mode)))
	return result


static func _number(value: Variant, fallback: float, low: float, high: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), low, high)
	return fallback


func _ready() -> void:
	_faces.resize(MAX_FACES)
	var surfaces: ImageTexture = null
	if is_finite(floor_y):
		var image := Image.create(1, 1, false, Image.FORMAT_RF)
		image.set_pixel(0, 0, Color(floor_y, 0.0, 0.0))
		surfaces = ImageTexture.create_from_image(image)
	var quad := RainLayer.unit_quad()
	for index in RainLayer.LAYERS.size():
		var layer: Dictionary = RainLayer.LAYERS[index]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_2D
		multimesh.use_custom_data = true
		multimesh.mesh = quad
		multimesh.instance_count = ceili(float(layer["count"]) * amount / RainLayer.REFERENCE_RAIN - 0.001)
		for i in multimesh.instance_count:
			var variation := RainLayer.drop_variation(index, i)
			multimesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
			multimesh.set_instance_custom_data(i, Color(RainLayer._hash01(i * 7 + index * 1013 + 51), RainLayer._hash01(i * 13 + index * 7919 + 77), variation.x, variation.y))
		var node := MultiMeshInstance2D.new()
		node.name = "StageRain%s" % String(layer["name"]).capitalize()
		node.multimesh = multimesh
		if not bool(layer.get("near", false)):
			node.z_index = BEHIND_ACTORS_Z
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"speed", float(layer["speed"]))
		material.set_shader_parameter(&"length_px", float(layer["length"]))
		material.set_shader_parameter(&"width_px", float(layer["width"]))
		material.set_shader_parameter(&"rain_color", color)
		material.set_shader_parameter(&"head_boost", float(layer.get("head", 0.0)))
		material.set_shader_parameter(&"view_origin", AREA.position)
		material.set_shader_parameter(&"tile", AREA.size)
		if surfaces != null:
			material.set_shader_parameter(&"surfaces", surfaces)
			material.set_shader_parameter(&"columns", 1)
			material.set_shader_parameter(&"column_width", 1.0e6)
			if bool(layer.get("ripples", false)):
				material.set_shader_parameter(&"ripple_time", RainLayer.RIPPLE_TIME)
				material.set_shader_parameter(&"ripple_radius", RainLayer.RIPPLE_RADIUS)
				material.set_shader_parameter(&"ripple_alpha", RainLayer.RIPPLE_ALPHA * opacity / LEGACY_OPACITY)
		node.material = material
		add_child(node)
		RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(), true, Rect2(-1.0e5, -1.0e5, 2.0e5, 2.0e5))
		_layers.append(node)
		_materials.append(material)
	_droplets = WeatherDroplets.new()
	_droplets.z_as_relative = true
	_droplets.z_index = 0
	add_child(_droplets)
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()
	_update(0.0)


func _on_display_changed() -> void:
	_reduce_motion = Settings.get_reduce_ui_motion()
	for index in _layers.size():
		var layer: Dictionary = RainLayer.LAYERS[index]
		var capacity := _layers[index].multimesh.instance_count
		var shown := roundi(capacity * (RainLayer.REDUCED_MOTION_SCALE if _reduce_motion else 1.0))
		if bool(layer.get("veil", false)) and (_reduce_motion or not LightQuality.volumetrics()):
			shown = 0
		if bool(layer.get("far", false)) and not LightQuality.volumetrics():
			shown = 0
		_layers[index].multimesh.visible_instance_count = shown
		_layers[index].visible = shown > 0


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_time += delta
	var wind_now := wind if _reduce_motion else wind * (1.0 + gust * RainLayer.gust_level(_time))
	_drift = fposmod(_drift + wind_now * delta, CLOCK_WRAP)
	var clock := fposmod(_time, CLOCK_WRAP)
	var brightness := opacity / LEGACY_OPACITY * clampf(RainLayer.LIGHT_ALPHA_MIN + (1.0 - RainLayer.LIGHT_ALPHA_MIN) * amount / RainLayer.REFERENCE_RAIN, RainLayer.LIGHT_ALPHA_MIN, 1.0)
	_update_stops()
	_update_faces()
	for index in _layers.size():
		var layer: Dictionary = RainLayer.LAYERS[index]
		var slant := float(layer["slant"])
		var material := _materials[index]
		material.set_shader_parameter(&"clock", clock)
		material.set_shader_parameter(&"drift", _drift * slant)
		material.set_shader_parameter(&"direction", Vector2(wind_now * slant, 1.0).normalized())
		material.set_shader_parameter(&"alpha", float(layer["alpha"]) * brightness)
		material.set_shader_parameter(&"stops", _stops)
		material.set_shader_parameter(&"stop_count", _stop_count)
		if bool(layer.get("near", false)):
			material.set_shader_parameter(&"faces", _faces)
			material.set_shader_parameter(&"face_count", _face_count)
	_update_drips(delta)


## 傘緣與棚緣滴水：插畫裡的擋雨面與舞台上的 RainShelter 都算；用累積的滴水時鐘判斷，不保存每個點的狀態。
func _update_drips(delta: float) -> void:
	if _droplets == null:
		return
	var before := _drip_clock
	_drip_clock += delta * clampf(amount / RainLayer.REFERENCE_RAIN, 0.25, 1.8)
	for i in _stop_count:
		var stop := _stops[i]
		var mode := int(_stop_modes[i])
		if mode == RainShelter.DripMode.NONE:
			continue
		var rim := mode == RainShelter.DripMode.RIM
		var points := 2 if rim else maxi(2, int((stop.y - stop.x) / RainLayer.DRIP_SPACING))
		for k in points:
			var u := (float(k) + 0.5 + (RainLayer._hash01(i * 31 + k * 7) - 0.5) * 0.6) / float(points)
			var x := (stop.x + 1.0 if k == 0 else stop.y - 1.0) if rim else lerpf(stop.x, stop.y, u)
			var period := lerpf(RainLayer.RIM_PERIOD.x, RainLayer.RIM_PERIOD.y, RainLayer._hash01(i + k * 13)) if rim else lerpf(RainLayer.DRIP_PERIOD.x, RainLayer.DRIP_PERIOD.y, RainLayer._hash01(i + k * 13))
			var phase := RainLayer._hash01(i * 7 + k * 29)
			var cycle := floorf(_drip_clock / period + phase)
			if cycle != floorf(before / period + phase):
				var jitter := RainLayer._hash01(int(cycle) * 17 + k * 3 + i)
				var at := Vector2(x + (jitter - 0.5) * 3.0, stop.z + _drip_drops[i] + RainLayer._hash01(int(cycle) * 5 + k) * 1.5)
				_droplets.drip(at, floor_y if is_finite(floor_y) and floor_y > at.y else at.y + 90.0)


## 插畫裡的擋雨面，加上掛在同一個舞台上的擋雨面（演員手上的傘、棚子）換算成這一層雨的座標。
func _update_stops() -> void:
	_stop_count = 0
	for painted in painted_shelters:
		if _stop_count >= RainLayer.MAX_STOPS:
			break
		_stops[_stop_count] = Vector4(painted.x, painted.y, painted.z, 0.0)
		_stop_modes[_stop_count] = painted.w
		_drip_drops[_stop_count] = PAINTED_DRIP_DROP
		_stop_count += 1
	var stage := get_parent().get_parent() if get_parent() != null else null
	if stage == null:
		return
	var inverse := global_transform.affine_inverse()
	for shelter in RainShelter.active():
		if _stop_count >= RainLayer.MAX_STOPS or not stage.is_ancestor_of(shelter):
			continue
		var s := shelter.span()
		var left := inverse * Vector2(s.x, s.z)
		var right := inverse * Vector2(s.y, s.z)
		_stops[_stop_count] = Vector4(minf(left.x, right.x), maxf(left.x, right.x), left.y, 0.0)
		_stop_modes[_stop_count] = float(shelter.drip_mode)
		_drip_drops[_stop_count] = shelter.drip_drop
		_stop_count += 1


## 舞台上看得到的演員的臉（這一層雨的座標）：頭的骨頭往頭頂移一點當圓心；沒有骨架（剪影頭像）的不算。
func _update_faces() -> void:
	_face_count = 0
	var stage := get_parent().get_parent() if get_parent() != null else null
	var actors: Variant = stage.get(&"actors") if stage != null else null
	if not actors is Node:
		return
	var inverse := global_transform.affine_inverse()
	for actor: Node in (actors as Node).get_children():
		if _face_count >= MAX_FACES:
			break
		if not actor is CutsceneActor or not (actor as CanvasItem).is_visible_in_tree():
			continue
		var rig: CharacterRig = (actor as CutsceneActor).rig
		if rig == null or not rig.has_bone(&"head"):
			continue
		var size := _head_size(rig.skin_id)
		if size <= 0.0:
			continue
		var head := rig.bone(&"head").global_transform
		var center := inverse * (head * Vector2(0.0, -size * FACE_LIFT))
		var radius := (inverse.basis_xform(head.basis_xform(Vector2(0.0, size * FACE_RADIUS)))).length()
		_faces[_face_count] = Vector4(center.x, center.y, radius, 0.0)
		_face_count += 1


func _head_size(skin_id: String) -> float:
	if not _head_sizes.has(skin_id):
		var skin := RigLibrary.character(skin_id)
		var head: Variant = (skin.get("textures", {}) as Dictionary).get("head", {})
		var pivot: Variant = (head as Dictionary).get("pivot") if head is Dictionary else null
		_head_sizes[skin_id] = RigLibrary.vec2(pivot).y * float(skin.get("texture_scale", 0.25)) if pivot != null else 0.0
	return float(_head_sizes[skin_id])


## 臉的圓（測試用）：(x, y, 半徑) 的前 face_count() 個。
func faces() -> PackedVector4Array:
	return _faces.slice(0, _face_count)


## 某一層目前畫幾滴（測試用）。
func shown_drops(index: int) -> int:
	return _layers[index].multimesh.visible_instance_count if index < _layers.size() else 0


func layer_node(index: int) -> MultiMeshInstance2D:
	return _layers[index]


func clock() -> float:
	return _time
