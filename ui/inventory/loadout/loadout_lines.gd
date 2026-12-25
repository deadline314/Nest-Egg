class_name LoadoutLines
extends Control
## 名字牽到實物的細線（NE-639）：每條自己一份端點，每格跟著實物更新；選到的那條是紅到紫的漸層。

const WIDTH := 0.5
const WIDTH_ON := 0.9
const DOT := 1.7

var _lines: Dictionary[StringName, PackedVector2Array] = {}
var _on: StringName = &""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func clear() -> void:
	_lines.clear()
	queue_redraw()


func hide_line(id: StringName) -> void:
	if _lines.erase(id):
		queue_redraw()


## points 從名字那一端排到實物那一端。
func put(id: StringName, points: PackedVector2Array, on: bool) -> void:
	_lines[id] = points
	if on:
		_on = id
	elif _on == id:
		_on = &""
	queue_redraw()


func _draw() -> void:
	for id in _lines:
		if id != _on:
			_draw_line(_lines[id], Color(UiStyle.color(&"ink"), 0.36), Color(UiStyle.color(&"ink"), 0.36), WIDTH)
			draw_circle(_lines[id][-1], DOT, UiStyle.color(&"ink"), true, -1.0, true)
	if _lines.has(_on):
		var points := _lines[_on]
		_draw_line(points, UiStyle.color(&"glow_c").lightened(0.15), UiStyle.color(&"glow_a").lightened(0.1), WIDTH_ON)
		draw_circle(points[-1], DOT, UiStyle.color(&"glow_a").lightened(0.1), true, -1.0, true)
		draw_arc(points[-1], DOT * 2.6, 0.0, TAU, 28, UiStyle.color(&"glow_a"), WIDTH, true)


func _draw_line(points: PackedVector2Array, from: Color, to: Color, width: float) -> void:
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	var colors := PackedColorArray()
	var walked := 0.0
	for i in points.size():
		colors.append(from.lerp(to, walked / maxf(total, 0.01)))
		if i < points.size() - 1:
			walked += points[i].distance_to(points[i + 1])
	draw_polyline_colors(points, colors, width, true)
