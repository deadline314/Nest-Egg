class_name UiDivider
extends Control
## 分隔：一條細線。

@export var color: Color = UiStyle.color(&"line")


func _init() -> void:
	custom_minimum_size = Vector2(0, 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = UiStyle.title_material()


func _draw() -> void:
	var y := floorf(size.y * 0.5) + 0.5
	draw_line(Vector2(0, y), Vector2(size.x, y), Color(color, color.a * 0.6), 1.0)
