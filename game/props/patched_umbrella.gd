class_name PatchedUmbrella
extends Node2D
## 必安那把補過的黑傘（NE-559）：撐開、收起、打壞三種樣子。原點在木柄直段正中（手握的地方），角度 0 是撐在頭上，單位是世界像素。
## 布和傘骨分開畫：濕了的布在傘骨之間往下垂，被雨打會抖，傘一動布會跟著晃，傘骨尾端滴水。判定與聲音由拿傘的人管。

const FOLDER := "res://art/props/bian_umbrella/%s.png"
## 每種樣子由後往前疊哪幾張、貼圖上的握點、一世界像素幾個貼圖像素。
const LOOKS := {
	&"open": [["open_inside", "open_frame", "open_cloth"], Vector2(309.7, 412.0), 10.5],
	&"broken": [["broken_inside", "broken_frame", "broken_cloth"], Vector2(309.7, 412.0), 10.5],
	&"closed": [["closed"], Vector2(36.9, 325.5), 10.68],
	&"hung": [["closed", "closed_over"], Vector2(36.9, 325.5), 10.68],   # 彎鉤勾在手臂上：前一層在手臂前面，鉤尖留在手臂後面
}
const CLOTH := preload("res://art/shaders/umbrella_cloth.gdshader")
## 傘面中央、傘頂離握點多遠。
const CANOPY := Vector2(0.0, -29.0)
const TIP := Vector2(0.0, -38.5)
const CLOSED_TIP := Vector2(0.0, -30.0)
## 彎鉤內側的頂點，勾在東西上的地方。
const CROOK := Vector2(2.08, 4.27)
## 傘骨尾端：水從這裡滴下來。打壞的傘只剩左邊三根。
const RIB_ENDS: Array[Vector2] = [Vector2(-28.5, -20.7), Vector2(-19.8, -20.9), Vector2(-7.0, -21.9), Vector2(6.9, -21.9), Vector2(19.6, -20.9), Vector2(28.7, -20.4)]
const SAG := 9.0
const TAP := 5.0
const DROP_FALL := 420.0
const DROP_REACH := 60.0
const DROP_COLOR := Color(0.62, 0.7, 0.78, 0.75)

## 樣子：open、closed、broken。
var state: StringName = &"open":
	set = set_state
## 布濕了幾成、現在淋到多大的雨（0～1）；走到屋簷下把 rain 設成 0，布還是濕的。
var wet := 1.0
var rain := 1.0
## 水滴落到哪個高度（世界座標）為止；沒設就落一段後消失。
var ground_y := INF
## 每一層的 z，由後往前（傘裡、骨架、傘布）；有人拿著時前兩層放到他身後，手指才包得住木柄。空的就全部 0。
var depths: Array[int] = []:
	set(value):
		if value != depths:
			depths = value
			if is_node_ready():
				_build()
## 勾在手臂上時，手臂後面與前面那兩層的 z。
var hung_depths: Array[int] = [0, 0]

var _parts: Array[Sprite2D] = []
var _materials: Array[ShaderMaterial] = []
var _clock := 0.0
var _shake := 0.0
var _last_angle := 0.0
var _last_at := Vector2.ZERO
var _drop_from := PackedVector2Array()
var _drop_age := PackedFloat32Array()


func _ready() -> void:
	_clock = fmod(absf(float(get_instance_id() % 997)), 60.0)
	_last_angle = global_rotation
	_last_at = global_position
	for i in RIB_ENDS.size():
		_drop_from.append(Vector2.ZERO)
		_drop_age.append(-0.35 * i - 0.2)   # 負的是還要等多久
	_build()


func set_state(value: StringName) -> void:
	if not LOOKS.has(value):
		push_error("[PatchedUmbrella] 沒有「%s」這種樣子，改用收起來的" % value)
		value = &"closed"
	if value == state and not _parts.is_empty():
		return
	state = value
	_shake = 1.0
	if is_node_ready():
		_build()


## 傘面中央（世界座標）；收起來時是傘身中間。
func canopy() -> Vector2:
	return to_global(CLOSED_TIP * 0.5 if _is_closed() else CANOPY)


## 被打到：布用力抖一下。
func jolt() -> void:
	_shake = 1.0


func tip() -> Vector2:
	return to_global(CLOSED_TIP if _is_closed() else TIP)


func _is_closed() -> bool:
	return state in [&"closed", &"hung"]


func _build() -> void:
	for part in _parts:
		part.queue_free()
	_parts.clear()
	_materials.clear()
	var look: Array = LOOKS[state]
	for id: String in look[0]:
		var sprite := Sprite2D.new()
		sprite.texture = LitTextures.load_texture(FOLDER % id)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.centered = false
		sprite.offset = -(look[1] as Vector2)
		sprite.scale = Vector2.ONE / float(look[2])
		if id.ends_with("cloth") or id.ends_with("inside"):
			var cloth := ShaderMaterial.new()
			cloth.shader = CLOTH
			cloth.set_shader_parameter(&"texture_px", sprite.texture.get_size())
			cloth.set_shader_parameter(&"torn", 1.0 if state == &"broken" and id.ends_with("cloth") else 0.0)
			sprite.material = cloth
			_materials.append(cloth)
		if state == &"hung":
			sprite.z_index = hung_depths[_parts.size()]
		elif depths.size() == 3:
			sprite.z_index = depths[["inside", "frame", "cloth"].find(id.get_slice("_", 1))]   # 收起來只有一張，find 是 -1：最前面那層
		add_child(sprite)
		_parts.append(sprite)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or delta <= 0.0:
		return
	_clock += delta
	var moved := absf(angle_difference(_last_angle, global_rotation)) / delta * 0.12 + _last_at.distance_to(global_position) / delta * 0.0025
	_last_angle = global_rotation
	_last_at = global_position
	_shake = maxf(minf(moved, 1.0), _shake * exp(-3.5 * delta))
	for cloth in _materials:
		cloth.set_shader_parameter(&"clock", _clock)
		cloth.set_shader_parameter(&"sag", SAG * wet)
		cloth.set_shader_parameter(&"rain", TAP * rain)
		cloth.set_shader_parameter(&"shake", 5.0 * _shake)
	for i in _drop_age.size():
		var before := _drop_age[i]
		_drop_age[i] = before + delta
		if before < 0.0 and _drop_age[i] >= 0.0:
			_drop_from[i] = to_global(RIB_ENDS[i])
		elif before >= 0.0 and _drop_from[i].y + _fallen(before) > minf(ground_y, _drop_from[i].y + DROP_REACH):
			_drop_age[i] = -randf_range(0.4, 1.6) / clampf(maxf(rain, wet * 0.4), 0.1, 1.0)
	queue_redraw()


func _fallen(age: float) -> float:
	return DROP_FALL * age * age


func _draw() -> void:
	if _is_closed() or wet <= 0.0:
		return
	for i in _drop_age.size():
		if _drop_age[i] < 0.0 or (state == &"broken" and i > 2):
			continue
		var at := _drop_from[i] + Vector2(0.0, _fallen(_drop_age[i]))
		draw_line(to_local(at - Vector2(0.0, 0.5 + _drop_age[i] * 5.0)), to_local(at), DROP_COLOR, 0.5)
