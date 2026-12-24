class_name StillFigure
extends Node2D
## 專門畫的一張姿勢（坐在地上睡著、癱坐這類站姿零件彎不出來的），分幾片疊起來，只做呼吸與點頭（NE-530）。
## 內容在 art/figures/<id>/figure.json：單位是世界像素，原點在地面上，圖面向右；
## 由各自 art_src 底下的 build.py 產生。新增一個人只要一份資料夾，並在 NpcData.figure 寫 id。

const PATH := "res://art/figures/%s/"
## 身體那片切成幾格的網格：呼吸時只有胸口往上，臀部和腿不動。
const GRID := Vector2i(6, 8)
const LIGHT_REFRESH := 0.25
## 打瞌睡的點頭：慢慢沉下去、停一下、猛然抬回來（秒）。
const SINK := 1.7
const REST := 0.5
const JERK := 0.32

## 頭頂離地多高、身體最後面與最前面的 x（世界像素，面向右時）。
var top := 0.0
var back := 0.0
var front := 0.0

var _breath: Dictionary = {}
var _nod: Dictionary = {}
var _body: Polygon2D
var _body_rest := PackedVector2Array()
var _lifts := PackedFloat32Array()
var _riding: Array[Node2D] = []
var _rest_y := PackedFloat32Array()
var _head: Node2D
var _material: ShaderMaterial
var _time := 0.0
var _next_nod := 0.0
var _light_wait := 0.0


## 讀進來；缺檔或格式不對時記錄錯誤並回傳 false，呼叫的人改用骨架外觀。
func setup(id: String) -> bool:
	var folder := PATH % id
	var file := folder + "figure.json"
	var spec: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if not spec is Dictionary or not spec.get("parts") is Array or (spec["parts"] as Array).is_empty():
		push_error("[StillFigure] 讀不到姿勢圖：%s" % file)
		return false
	top = float(spec.get("top", 0.0))
	back = float(spec.get("back", 0.0))
	front = float(spec.get("front", 0.0))
	_breath = spec.get("breath", {})
	_nod = spec.get("nod", {})
	_material = ShaderMaterial.new()
	_material.shader = CharacterRig.LIGHT_SHADER
	for part: Dictionary in spec["parts"]:
		_add_part(folder, part)
	_next_nod = _wait_for_nod()
	var pause := VisibleOnScreenEnabler2D.new()   # 畫面外不動
	pause.rect = Rect2(back, -top, front - back, top)
	add_child(pause)
	_follow_light()
	return true


func _add_part(folder: String, part: Dictionary) -> void:
	var size := RigLibrary.vec2(part.get("size"))
	var picture := LitTextures.load_texture(folder + str(part.get("file")) + ".png")
	var pixels := picture.get_size()
	var shape := Polygon2D.new()
	shape.texture = picture
	shape.material = _material
	shape.position = RigLibrary.vec2(part.get("at"))
	var breathes: bool = part.get("breathes", false)
	var cells := GRID if breathes else Vector2i.ONE
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var faces: Array = []
	for y in cells.y + 1:
		for x in cells.x + 1:
			var at := Vector2(float(x) / cells.x, float(y) / cells.y)
			points.append(at * size)
			uvs.append(at * pixels)
			if x < cells.x and y < cells.y:
				var i := y * (cells.x + 1) + x
				faces.append(PackedInt32Array([i, i + 1, i + cells.x + 2, i + cells.x + 1]))
	shape.polygon = points
	shape.uv = uvs
	shape.polygons = faces
	add_child(shape)
	shape.set_instance_shader_parameter(&"mesh_normal_basis", true)
	if breathes:
		_body = shape
		_body_rest = points
		for point in points:
			_lifts.append(_lift_at(shape.position + point))
	elif not part.get("still", false):
		var turns_at := RigLibrary.vec2(part.get("turns_at", part.get("at")))
		shape.offset = shape.position - turns_at
		shape.position = turns_at
		_riding.append(shape)
		_rest_y.append(turns_at.y)
		if part.has("turns_at"):
			_head = shape


## 這一點跟著呼吸往上幾成：肩膀是 1，臀部以下和腿是 0。
func _lift_at(at: Vector2) -> float:
	return smoothstep(float(_breath.get("from_y", 0.0)), float(_breath.get("to_y", -1.0)), at.y) \
			* smoothstep(float(_breath.get("from_x", 1.0)), float(_breath.get("to_x", 0.0)), at.x)


func _process(delta: float) -> void:
	_time += delta
	var share := fmod(_time / maxf(0.5, float(_breath.get("seconds", 4.5))), 1.0)
	# 吸氣短、呼氣長
	var full := smoothstep(0.0, 0.38, share) * (1.0 - smoothstep(0.42, 0.95, share))
	var rise := -float(_breath.get("rise", 0.0)) * full
	if _body != null:
		var moved := _body_rest.duplicate()
		for i in moved.size():
			moved[i].y += rise * _lifts[i]
		_body.polygon = moved
	for i in _riding.size():
		_riding[i].position.y = _rest_y[i] + rise
	if _head != null:
		_head.rotation = deg_to_rad(float(_nod.get("degrees", 0.0))) * _nod_share()
	_light_wait -= delta
	if _light_wait <= 0.0:
		_light_wait = LIGHT_REFRESH
		_follow_light()


## 頭沉下去幾成；抬回來時稍微過頭一點再落定。
func _nod_share() -> float:
	var since := _time - _next_nod
	if since < 0.0:
		return 0.0
	if since < SINK + REST:
		return smoothstep(0.0, SINK, since)
	since -= SINK + REST
	if since < JERK:
		return lerpf(1.0, -0.18, smoothstep(0.0, JERK, since))
	if since < JERK * 4.0:
		return lerpf(-0.18, 0.0, smoothstep(JERK, JERK * 4.0, since))
	_next_nod = _time + _wait_for_nod()
	return 0.0


func _wait_for_nod() -> float:
	var every := RigLibrary.vec2(_nod.get("every", [8.0, 12.0]))
	return randf_range(every.x, every.y)


## 和骨架人物用同一套補光與單盞光上限（CharacterRig._follow_lighting）。
func _follow_light() -> void:
	var fill := LightKit.character_fill
	_material.set_shader_parameter(&"fill", fill)
	for child in get_children():
		if child is Polygon2D:
			(child as Polygon2D).self_modulate = Color(fill, fill, fill)
	if is_inside_tree():
		_material.set_shader_parameter(&"light_cap", LightKit.shared_light_cap(get_tree(), global_position + Vector2(0.0, -top * 0.5), LightKit.character_light_cap, LightKit.ambient_luma * fill))
