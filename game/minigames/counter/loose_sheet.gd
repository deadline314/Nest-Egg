class_name LooseSheet
extends Node2D
## 櫃台上一張拿得起來的紙（NE-614）：捏著的那一角先離開桌面，紙跟著彎，最後整張才離桌；放下去時反過來。離桌面越高影子越遠越淡。

const ACROSS := 8
const DOWN := 10
## 整張離桌時多高（自己的座標）。
const RISE := 13.0

var picture: Texture2D
var size := Vector2(129, 161)
## 手捏在哪裡（從中心算，整張紙是 1）。
var spot := Vector2(0.37, 0.43)
## 離檯燈多近決定多亮。
var light := Color.WHITE:
	set(value):
		if not value.is_equal_approx(light):
			light = value
			queue_redraw()
var held := false
## 0 平放；0.5 只有捏著的那邊離桌；1 整張離桌。
var up := 0.0:
	set(value):
		up = value
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_TRANSFORM_CHANGED:
		set_notify_transform(true)
		queue_redraw()


## 手捏著的地方（父節點的座標）。
func corner() -> Vector2:
	return transform * _raised(spot)


## 紙上這一點離桌面多高（0～1）。
func _height(at: Vector2) -> float:
	var far := (at - spot).length() / 1.2
	var here := clampf(up * 2.0 - far, 0.0, 1.0)
	return here * here * (3.0 - 2.0 * here)


func _raised(at: Vector2) -> Vector2:
	return at * size + Vector2(-0.25, -1.0) * RISE * _height(at)


func _draw() -> void:
	if picture == null:
		return
	var soft := lerpf(1.0, 0.45, up)
	for step in 4:
		_sheet(func(at: Vector2) -> Vector2: return at * size + (Vector2(0.7, 1.0) + Vector2(3.4, 4.2) * _height(at)) * (step + 1), func(_at: Vector2) -> Color: return Color(0.04, 0.02, 0.01, 0.17 * soft))
	_sheet(_raised, _lit)


## 紙彎起來的那一段迎著燈的亮、背著燈的暗。
func _lit(at: Vector2) -> Color:
	var slope := _height(at + Vector2(0.06, 0.0)) - _height(at - Vector2(0.06, 0.0)) + _height(at + Vector2(0.0, 0.06)) - _height(at - Vector2(0.0, 0.06))
	return (light * (1.0 - 0.5 * slope + 0.05 * _height(at))).clamp(Color.BLACK, Color.WHITE)


func _sheet(place: Callable, tone: Callable) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in DOWN + 1:
		for x in ACROSS + 1:
			var uv := Vector2(x / float(ACROSS), y / float(DOWN))
			uvs.append(uv)
			points.append(place.call(uv - Vector2(0.5, 0.5)))
			colors.append(tone.call(uv - Vector2(0.5, 0.5)))
			if x < ACROSS and y < DOWN:
				var a := y * (ACROSS + 1) + x
				indices.append_array([a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), picture.get_rid())
