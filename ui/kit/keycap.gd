class_name Keycap
extends RefCounted
## 按鍵帽（NE-511）：所有「按哪個鍵」共用一個畫法——深底、1 像素框、右下切角、按鍵名稱。
## 鍵鼠顯示目前綁定的按鍵名，手把顯示按鈕名，名稱由 InputBindings.primary_label 決定，切換裝置時跟著換。
## 世界提示、HUD 情境提示、對話與選單的按鍵提示都用它，外觀才會一致。


## 按鍵帽的大小（不含外距）。
static func size_of(label: String, font: Font, font_size: int) -> Vector2:
	var text := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad := Vector2(UiStyle.value("keycap", "pad_x"), UiStyle.value("keycap", "pad_y"))
	return Vector2(maxf(text.x + pad.x * 2.0, font.get_height(font_size) + pad.y * 2.0), font.get_height(font_size) + pad.y * 2.0)


## 在 rect 畫一個按鍵帽，字置中。alpha 是整體透明度。
static func draw(canvas: CanvasItem, rect: Rect2, label: String, font: Font, font_size: int, alpha := 1.0, tint := Color.TRANSPARENT) -> void:
	var cut := minf(UiStyle.value("keycap", "cut"), rect.size.y * 0.4)
	var points := PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.end.y - cut),
		Vector2(rect.end.x - cut, rect.end.y), Vector2(rect.position.x, rect.end.y),
	])
	canvas.draw_colored_polygon(points, Color(UiStyle.keycap_color("fill"), alpha))
	var edge := UiStyle.keycap_color("edge") if tint.a <= 0.0 else tint
	var closed := points.duplicate()
	closed.append(points[0])
	canvas.draw_polyline(closed, Color(edge, alpha), 1.0)
	var text_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := rect.position.y + (rect.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	canvas.draw_string(font, Vector2(rect.position.x + (rect.size.x - text_w) * 0.5, baseline), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(UiStyle.color(&"ink"), alpha))
