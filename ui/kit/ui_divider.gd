class_name UiDivider
extends Control
## 分隔線（NE-512）：一條細線，左端一小段重點色短條；不畫裝飾菱形。

const STUB := 24.0

@export var color: Color = Palette.CYAN_DIM


func _init() -> void:
	custom_minimum_size = Vector2(0, 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var cy := roundf(size.y * 0.5)
	draw_line(Vector2(0, cy), Vector2(size.x, cy), Color(color, color.a * 0.6), 1.0)
	# 短條跟著線的顏色（金色標題下是金色）；預設的暗青線配亮的重點色。
	var stub := UiStyle.color(&"accent") if color == Palette.CYAN_DIM else Color(color, 1.0)
	draw_rect(Rect2(0, cy - 1.0, minf(STUB, size.x), 2.0), stub)
