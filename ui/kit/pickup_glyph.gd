class_name PickupGlyph
extends Control
## 拾取紀錄每一行前面的小圖示，七類各一個（PickupKind）。細線畫，和字同一個顏色，不搶過文字。

const SIDE := 11.0
const LINE := 0.9

var kind := &"":
	set(value):
		kind = value
		visible = kind != &""
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kind = &""


func _draw() -> void:
	var ink := UiStyle.color(&"ink")
	draw_set_transform(size * 0.5)
	match kind:
		PickupKind.MONEY:  # 信用晶片：菱形，中間一道刻痕
			_loop([Vector2(0, -5), Vector2(4, 0), Vector2(0, 5), Vector2(-4, 0)], ink)
			_line(Vector2(0, -1.8), Vector2(0, 1.8), ink)
		PickupKind.AMMO:  # 兩發子彈
			for x: float in [-2.4, 2.4]:
				_loop([Vector2(x - 1.5, 4.5), Vector2(x - 1.5, -1.5), Vector2(x, -4.8), Vector2(x + 1.5, -1.5), Vector2(x + 1.5, 4.5)], ink)
				_line(Vector2(x - 1.5, 2.4), Vector2(x + 1.5, 2.4), ink)
		PickupKind.SUPPLY:  # 十字
			_loop([Vector2(-1.6, -4.6), Vector2(1.6, -4.6), Vector2(1.6, -1.6), Vector2(4.6, -1.6), Vector2(4.6, 1.6), Vector2(1.6, 1.6),
					Vector2(1.6, 4.6), Vector2(-1.6, 4.6), Vector2(-1.6, 1.6), Vector2(-4.6, 1.6), Vector2(-4.6, -1.6), Vector2(-1.6, -1.6)], ink)
		PickupKind.IRON:  # 六角螺帽
			_loop([Vector2(-4.8, 0), Vector2(-2.4, -4.2), Vector2(2.4, -4.2), Vector2(4.8, 0), Vector2(2.4, 4.2), Vector2(-2.4, 4.2)], ink)
			draw_arc(Vector2.ZERO, 1.9, 0.0, TAU, 16, ink, LINE, true)
		PickupKind.ELECTRONIC:  # 晶片與接腳
			_loop([Vector2(-2.8, -3.4), Vector2(2.8, -3.4), Vector2(2.8, 3.4), Vector2(-2.8, 3.4)], ink)
			for y: float in [-2.0, 0.0, 2.0]:
				_line(Vector2(-5, y), Vector2(-2.8, y), ink)
				_line(Vector2(2.8, y), Vector2(5, y), ink)
		PickupKind.PAPER:  # 折角的紙
			_loop([Vector2(-3.6, -4.8), Vector2(1.2, -4.8), Vector2(3.6, -2.4), Vector2(3.6, 4.8), Vector2(-3.6, 4.8)], ink)
			_line(Vector2(-1.6, 0.0), Vector2(1.6, 0.0), ink)
			_line(Vector2(-1.6, 2.2), Vector2(1.6, 2.2), ink)
		PickupKind.KEY:  # 鑰匙
			draw_arc(Vector2(-2.7, 0), 2.2, 0.0, TAU, 18, ink, LINE, true)
			draw_polyline(PackedVector2Array([Vector2(-0.5, 0), Vector2(4.8, 0), Vector2(4.8, 2.4)]), ink, LINE, true)
			_line(Vector2(2.6, 0), Vector2(2.6, 1.9), ink)


func _loop(points: Array, ink: Color) -> void:
	draw_polyline(PackedVector2Array(points + [points[0], points[0].lerp(points[1], 0.1)]), ink, LINE, true)


func _line(from: Vector2, to: Vector2, ink: Color) -> void:
	draw_line(from, to, ink, LINE, true)
