class_name TitleScene
extends Node2D
## 標題畫面的雨夜當舖（NE-674）：底圖、櫥窗裡的老K、靠在門邊的凜、雨、海面與濕地的反光、幾盞很輕地閃的燈。
## 位置、順序、動作幅度與櫥窗裡擺的東西都在 data/ui/title_scene.json；人是整張圖用著色器扭動（title_person.gdshader），沒有接縫。
## 凜和老K不會同時動：同一個時間只做一件小動作，做完隔幾秒再挑下一件。設定「減少介面動態」時人與燈都不動。
## 底圖不見時退回原本的城市背景。

const DATA_PATH := "res://data/ui/title_scene.json"
const BACKDROP := preload("res://ui/title_backdrop.gdshader")
const PERSON := preload("res://ui/title_person.gdshader")
const VIEW := Vector2(640, 360)
const LAMPS := 4
## 小動作：誰、做多深（1＝資料裡的幅度，負的是反方向）、慢慢開始幾秒、停多久（最短、最長）、收回幾秒。
const ACTS: Dictionary[StringName, Dictionary] = {
	&"look": {"who": "rin", "in": 0.8, "hold": Vector2(2.0, 3.0), "out": 0.9},
	&"nod": {"who": "oldk", "in": 0.7, "hold": Vector2(1.6, 3.2), "out": 0.8},
	&"hand": {"who": "oldk", "in": 0.4, "hold": Vector2(1.2, 2.4), "out": 0.5},
}
const REST := Vector2(3.0, 7.0)
## 馬尾比頭慢多少（每秒跟上的比例）。
const HAIR_CATCH_UP := 2.2

## 接續存檔裡的劇情旗標；櫥窗照它擺東西。加進場景之前給。
var flags: Dictionary = {}
var camera: Camera2D

var _data: Dictionary = {}
var _art: Node2D
var _backdrop: ShaderMaterial
var _people: Dictionary[String, Dictionary] = {}
var _sign: Label
var _clock := 0.0
var _act := &""
## 指定下一件小動作；空的就隨機挑。
var _next_act := &""
var _act_time := 0.0
var _act_hold := 0.0
var _rest := 2.0
var _hair := 0.0
var _still := false


func _ready() -> void:
	camera = Camera2D.new()
	camera.position = VIEW * 0.5
	add_child(camera)
	_data = _read()
	_art = Node2D.new()
	add_child(_art)
	if not _build_layers():
		add_child(LevelBackground.new())
		return
	_build_sign()
	var rain := StageRain.new(_dict("rain"))
	# 雨分前後：遠的兩層在凜後面，近的在最前面（StageRain 的遠層比自己低 150）。
	rain.z_index = 160
	add_child(rain)
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()
	_apply()


func _process(delta: float) -> void:
	_clock += delta
	if _backdrop != null:
		_apply_backdrop()
	if _still:
		return
	_advance_act(delta)
	_hair = lerpf(_hair, act_amount(&"look"), minf(1.0, HAIR_CATCH_UP * delta))
	_apply()


## 鏡頭往櫥窗推近：amount 0～1。畫面不會拍到圖外。
func push(amount: float) -> void:
	var spec := _dict("push")
	var zoom := lerpf(1.0, float(spec.get("zoom", 1.4)), amount)
	var half := VIEW * 0.5 / float(spec.get("zoom", 1.4))
	var target := (to_view(_point(spec.get("at"), Vector2(2020, 840)))).clamp(half, VIEW - half)
	camera.zoom = Vector2(zoom, zoom)
	camera.position = (VIEW * 0.5).lerp(target, amount)


func push_seconds() -> float:
	return float(_dict("push").get("seconds", 1.9))


## 底圖的像素換成畫面座標（640×360）。
func to_view(at: Vector2) -> Vector2:
	return _art.position + at * _art.scale


## 這個小動作現在做到幾成（0～1）；沒在做是 0。
func act_amount(id: StringName) -> float:
	if _act != id:
		return 0.0
	var act: Dictionary = ACTS[id]
	return smoothstep(0.0, act["in"], _act_time) - smoothstep(0.0, act["out"], _act_time - float(act["in"]) - _act_hold)


func _advance_act(delta: float) -> void:
	if _act.is_empty():
		_rest -= delta
		if _rest <= 0.0:
			_act = _next_act if ACTS.has(_next_act) else ACTS.keys().pick_random()
			_next_act = &""
			_act_time = 0.0
			var hold: Vector2 = ACTS[_act]["hold"]
			_act_hold = randf_range(hold.x, hold.y)
		return
	_act_time += delta
	if _act_time >= float(ACTS[_act]["in"]) + _act_hold + float(ACTS[_act]["out"]):
		_act = &""
		_rest = randf_range(REST.x, REST.y)


func _apply() -> void:
	for id: String in _people:
		var person := _people[id]
		var material: ShaderMaterial = person["material"]
		var breath := 0.0 if _still else 0.5 + 0.5 * sin(_clock * TAU / float(person["breath"]))
		var turn := -act_amount(&"look") if id == "rin" else act_amount(&"nod")
		var sway := 0.0
		if not _still:
			# 馬尾慢慢擺，頭抬起來時晚一點跟上；老K的手只在做事時動。
			sway = 0.5 * sin(_clock * TAU / 4.0 - 0.75) + 0.3 * _hair if id == "rin" else act_amount(&"hand") * sin(_act_time * TAU * 0.8)
		material.set_shader_parameter(&"turn", deg_to_rad(float(person["head_degrees"])) * turn)
		material.set_shader_parameter(&"rise", float(person["rise"]) * breath)
		material.set_shader_parameter(&"sway", float(person["sway"]) * sway)


func _apply_backdrop() -> void:
	_backdrop.set_shader_parameter(&"clock", 0.0 if _still else _clock)
	var lamps := PackedVector4Array()
	var specs: Array = _data.get("lamps", [])
	for i in LAMPS:
		if i >= specs.size():
			lamps.append(Vector4(0.0, 0.0, 1.0, 1.0))
			continue
		var at := _point(specs[i].get("at"), Vector2.ZERO)
		lamps.append(Vector4(at.x, at.y, float(specs[i].get("radius", 1.0)), lamp_level(i)))
	_backdrop.set_shader_parameter(&"lamps", lamps)
	if _sign != null:
		_sign.modulate.v = lamp_level(int(_dict("sign").get("lamp", 0)))


## 一盞燈現在的亮度：平常是 1，隔一陣子才有一小段輕輕暗下去（每秒不超過兩次）。
func lamp_level(index: int) -> float:
	if _still or Settings.get_reduce_flashes():
		return 1.0
	var dip := float((_data.get("lamps", [])[index] as Dictionary).get("dip", 0.0))
	var spell := smoothstep(0.75, 0.95, sin(_clock * 0.37 + float(index) * 2.1))
	return 1.0 - dip * spell * (0.5 + 0.5 * sin(_clock * TAU * 1.7 + float(index)))


func _on_display_changed() -> void:
	_still = Settings.get_reduce_ui_motion()
	_apply()


# ---------------------------------------------------------------------------
# 建立
# ---------------------------------------------------------------------------

## 照資料由後往前疊；底圖不見回傳 false，其他圖不見只少那一層。
func _build_layers() -> bool:
	var canvas := _point(_data.get("canvas"), Vector2(2752, 1536))
	var fit := maxf(VIEW.x / canvas.x, VIEW.y / canvas.y)
	_art.scale = Vector2(fit, fit)
	_art.position = (VIEW - canvas * fit) * 0.5
	var layers: Array = _data.get("layers", [])
	for i in layers.size():
		var layer: Dictionary = layers[i]
		if layer.get("id") == "window_items":
			for item: Dictionary in _data.get("window_items", []):
				if flags.get(String(item.get("flag", "")), false):
					_add_picture(item, i)
			continue
		var picture := _add_picture(layer, i)
		if layer.get("id") == "base":
			if picture == null:
				return false
			_backdrop = ShaderMaterial.new()
			_backdrop.shader = BACKDROP
			_backdrop.set_shader_parameter(&"art_size", canvas)
			var sea: Array = _data.get("sea", [0, 0, 0, 0])
			_backdrop.set_shader_parameter(&"sea", Vector4(sea[0] / canvas.x, sea[1] / canvas.y, sea[2] / canvas.x, sea[3] / canvas.y))
			_backdrop.set_shader_parameter(&"ground", float(_data.get("ground", canvas.y)) / canvas.y)
			picture.material = _backdrop
		elif picture != null and layer.has("weights"):
			_add_person(picture, layer)
	return _backdrop != null


func _add_picture(layer: Dictionary, order: int) -> Sprite2D:
	var texture := RigLibrary.optional_texture(String(layer.get("art", "")))
	if texture == null:
		push_error("[TitleScene] %s 的「%s」沒有圖（%s），這一層不畫" % [DATA_PATH, layer.get("id", ""), layer.get("art", "")])
		return null
	var picture := Sprite2D.new()
	picture.texture = texture
	picture.centered = false
	picture.position = _point(layer.get("at"), Vector2.ZERO)
	picture.scale = _point(layer.get("size"), texture.get_size()) / texture.get_size()
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.modulate = Color.from_string(String(layer.get("tint", "ffffff")), Color.WHITE)
	# 凜（最後一層）在 0，前面的依序往下；遠處的雨落在它們之間。
	var last: bool = order == (_data["layers"] as Array).size() - 1
	picture.z_index = 100 if last else order - 100
	_art.add_child(picture)
	return picture


func _add_person(picture: Sprite2D, layer: Dictionary) -> void:
	var weights := RigLibrary.optional_texture(String(layer["weights"]))
	if weights == null:
		push_error("[TitleScene] %s 的「%s」沒有權重圖（%s），這個人不動" % [DATA_PATH, layer.get("id", ""), layer["weights"]])
		return
	var material := ShaderMaterial.new()
	material.shader = PERSON
	material.set_shader_parameter(&"weights", weights)
	material.set_shader_parameter(&"art_size", _point(layer.get("size"), picture.texture.get_size()))
	material.set_shader_parameter(&"neck", _point(layer.get("neck"), Vector2.ZERO))
	picture.material = material
	_people[String(layer["id"])] = {"material": material, "head_degrees": float(layer.get("head_degrees", 0.0)), "rise": float(layer.get("rise", 0.0)),
		"sway": float(layer.get("sway", 0.0)), "breath": maxf(1.0, float(layer.get("breath", 4.0)))}


## 招牌的字由遊戲寫：和街上那塊同一句。
func _build_sign() -> void:
	var spec := _dict("sign")
	_sign = UiKit.pixel(String(spec.get("text", "")), int(spec.get("size", 16)), Color.from_string(String(spec.get("color", "")), Color.WHITE), HORIZONTAL_ALIGNMENT_CENTER)
	_sign.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sign.size = Vector2(170, 24)
	_sign.position = to_view(_point(spec.get("center"), Vector2.ZERO)) - _sign.size * 0.5
	_sign.z_index = -1
	add_child(_sign)


func _dict(key: String) -> Dictionary:
	var value: Variant = _data.get(key)
	return value if value is Dictionary else {}


static func _point(value: Variant, fallback: Vector2) -> Vector2:
	return Vector2(value[0], value[1]) if value is Array and (value as Array).size() == 2 else fallback


static func _read() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary:
		return parsed
	push_error("[TitleScene] %s 讀不出來，主選單改用城市背景" % DATA_PATH)
	return {}
