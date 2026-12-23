class_name Keycap
extends RefCounted
## 按鍵（NE-592）：所有「按哪個鍵」共用一個畫法——反白的小塊、深色的像素字，沒有框也沒有角。
## 鍵鼠顯示目前綁定的按鍵名，手把顯示按鈕名，名稱由 InputBindings.primary_label 決定，切換裝置時跟著換。
## 自繪用 size_of／draw；控制項用 node；一行字開頭的按鍵（「Enter 繼續」）見 KeyLegend.attach_key。


static func size_of(label: String, design := 12.0) -> Vector2:
	var pad := Vector2(UiStyle.value("keycap", "pad_x"), UiStyle.value("keycap", "pad_y"))
	var height := PixelText.cap_height(design) + 6.0 + pad.y * 2.0  # 上下各三格，p、g 的尾巴才不會掉出去
	return Vector2(maxf(PixelText.width(label, design) + pad.x * 2.0, height), height)


## 在 rect 畫一個按鍵，字置中。
static func draw(canvas: CanvasItem, rect: Rect2, label: String, alpha := 1.0, design := 12.0, fill := UiStyle.color(&"accent")) -> void:
	canvas.draw_rect(rect, Color(fill, alpha))
	var at := Vector2(rect.get_center().x - PixelText.width(label, design) * 0.5, rect.get_center().y + PixelText.cap_height(design) * 0.5)
	PixelText.draw(canvas, at, label, design, Color(UiStyle.color(&"panel"), alpha))


static func node(label: String) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_theme_stylebox_override(&"panel", UiStyle.block(UiStyle.color(&"accent"), Vector4(UiStyle.value("keycap", "pad_x"), 0, UiStyle.value("keycap", "pad_x"), 0)))
	cap.add_child(UiKit.pixel(label, 12, UiStyle.color(&"panel")))
	return cap
