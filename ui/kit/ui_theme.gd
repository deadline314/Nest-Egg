class_name UiTheme
extends RefCounted
## 建立全專案共用的 Theme（NE-592）：按鈕與清單沒有框，選到時整列反白；提示與面板是暗暈；分隔是一條細線。
## 只在 UiKit 第一次要主題時呼叫一次。

const ROW_PADDING := Vector4(12, 4, 12, 4)


static func build(font: Font, base_size: int) -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = base_size
	_buttons(t)
	t.set_stylebox(&"panel", &"PanelContainer", UiStyle.shade_box(-1.0, Vector4(14, 10, 14, 10)))
	t.set_stylebox(&"panel", &"TooltipPanel", UiStyle.shade_box(0.94, Vector4(8, 4, 8, 4)))
	t.set_color(&"font_color", &"TooltipLabel", UiStyle.color(&"ink"))
	t.set_font_size(&"font_size", &"TooltipLabel", base_size)
	t.set_color(&"font_color", &"Label", UiStyle.color(&"ink"))
	# 行高已含備援字型的留白（字級的 1.45 倍），不再加引擎預設的 3 像素，換行才像同一句話。
	t.set_constant(&"line_spacing", &"Label", 0)
	_tabs(t)
	_sliders(t)
	_toggles(t)
	_scrollbars(t)
	return t


## 平常只有字；停留與焦點是整列反白；按住（或切換鈕開著）是暗一階的反白，焦點疊上去仍分得出來。
static func _buttons(t: Theme) -> void:
	var accent := UiStyle.color(&"accent")
	var dark := UiStyle.color(&"on")
	var on := UiStyle.select_box(ROW_PADDING)
	t.set_stylebox(&"normal", &"Button", UiStyle.empty_box(ROW_PADDING))
	t.set_stylebox(&"disabled", &"Button", UiStyle.empty_box(ROW_PADDING))
	t.set_stylebox(&"hover", &"Button", on)
	t.set_stylebox(&"focus", &"Button", on)
	t.set_stylebox(&"hover_pressed", &"Button", on)
	t.set_stylebox(&"pressed", &"Button", UiStyle.block(Color(UiStyle.color(&"glow_b"), 0.45) if UiFx.on() else accent.darkened(0.35), ROW_PADDING))
	t.set_color(&"font_color", &"Button", UiStyle.color(&"ink"))
	for state: StringName in [&"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		t.set_color(state, &"Button", dark)
	t.set_color(&"font_disabled_color", &"Button", Color(UiStyle.color(&"muted"), 0.6))
	t.set_constant(&"h_separation", &"Button", 6)
	# 清單的一列（圖鑑、選單）：平常下緣一條細線。
	t.set_type_variation(&"RowCard", &"Button")
	t.set_stylebox(&"normal", &"RowCard", UiStyle.line_box(ROW_PADDING, SIDE_BOTTOM))
	# 下拉選單沿用按鈕外觀。
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		t.set_stylebox(state, &"OptionButton", t.get_stylebox(state, &"Button"))
	t.set_stylebox(&"panel", &"PopupMenu", UiStyle.block(UiStyle.color(&"panel"), Vector4(4, 4, 4, 4)))
	t.set_stylebox(&"hover", &"PopupMenu", UiStyle.select_box(Vector4()))
	t.set_color(&"font_color", &"PopupMenu", UiStyle.color(&"ink"))
	t.set_color(&"font_hover_color", &"PopupMenu", dark)


static func _tabs(t: Theme) -> void:
	var accent := UiStyle.color(&"accent")
	# 和任務、地圖、圖鑑的分頁同一種：目前這一頁是亮綠字加底線，反白只留給焦點。
	t.set_stylebox(&"tab_selected", &"TabContainer", UiStyle.line_box(ROW_PADDING, SIDE_BOTTOM, 1.0))
	t.set_stylebox(&"tab_unselected", &"TabContainer", UiStyle.empty_box(ROW_PADDING))
	t.set_stylebox(&"tab_hovered", &"TabContainer", UiStyle.line_box(ROW_PADDING, SIDE_BOTTOM, 1.0))
	t.set_stylebox(&"tab_focus", &"TabContainer", UiStyle.empty_box(ROW_PADDING))
	t.set_stylebox(&"panel", &"TabContainer", UiStyle.line_box(Vector4(12, 10, 12, 10)))
	t.set_font(&"font", &"TabContainer", UiStyle.inverse_font())  # 分頁只有一種字型，跟著反白的那一個
	t.set_color(&"font_selected_color", &"TabContainer", accent)
	t.set_color(&"font_unselected_color", &"TabContainer", UiStyle.color(&"muted"))
	t.set_color(&"font_hovered_color", &"TabContainer", UiStyle.color(&"ink"))


static func _sliders(t: Theme) -> void:
	var pad := Vector4(3, 1, 3, 1)
	t.set_stylebox(&"slider", &"HSlider", UiStyle.block(Color(UiStyle.color(&"line"), 0.5), pad))
	for state: StringName in [&"grabber_area", &"grabber_area_highlight"]:
		t.set_stylebox(state, &"HSlider", UiStyle.block(UiStyle.color(&"accent"), pad))
	t.set_icon(&"grabber", &"HSlider", _grabber(UiStyle.color(&"accent")))
	t.set_icon(&"grabber_highlight", &"HSlider", _grabber(UiStyle.color(&"ink"), 14))  # 選到的滑桿把手比較高，不只靠顏色
	t.set_icon(&"grabber_disabled", &"HSlider", _grabber(UiStyle.color(&"line")))
	t.set_constant(&"center_grabber", &"HSlider", 1)


static func _toggles(t: Theme) -> void:
	var accent := UiStyle.color(&"accent")
	var line := UiStyle.color(&"line")
	var pad := Vector4(6, 2, 6, 2)
	for kind: StringName in [&"CheckButton", &"CheckBox"]:
		t.set_icon(&"checked", kind, _check_icon(true, accent))
		t.set_icon(&"unchecked", kind, _check_icon(false, accent))
		t.set_icon(&"checked_disabled", kind, _check_icon(true, line))
		t.set_icon(&"unchecked_disabled", kind, _check_icon(false, line))
		for state: StringName in [&"font_color", &"font_pressed_color"]:
			t.set_color(state, kind, UiStyle.color(&"ink"))
		for state: StringName in [&"font_hover_color", &"font_focus_color", &"font_hover_pressed_color"]:
			t.set_color(state, kind, accent)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			t.set_stylebox(state, kind, UiStyle.empty_box(pad))
		# 勾選框的圖示是亮色，反白會看不見；焦點改成下緣一條亮線。
		t.set_stylebox(&"focus", kind, UiStyle.line_box(pad, SIDE_BOTTOM, 1.0))
		t.set_constant(&"h_separation", kind, 8)


static func _scrollbars(t: Theme) -> void:
	for kind: StringName in [&"VScrollBar", &"HScrollBar"]:
		# 自動出現的捲軸靠底盒的最小尺寸撐出粗細。
		var pad := Vector4(1, 0, 1, 0) if kind == &"VScrollBar" else Vector4(0, 1, 0, 1)
		for state: StringName in [&"scroll", &"scroll_focus"]:
			t.set_stylebox(state, kind, UiStyle.block(Color(UiStyle.color(&"line"), 0.25), pad))
		t.set_stylebox(&"grabber", kind, UiStyle.block(UiStyle.color(&"line"), Vector4()))
		t.set_stylebox(&"grabber_highlight", kind, UiStyle.block(UiStyle.color(&"accent"), Vector4()))
		t.set_stylebox(&"grabber_pressed", kind, UiStyle.block(UiStyle.color(&"ink"), Vector4()))


static func _grabber(color: Color, height := 10) -> ImageTexture:
	var img := Image.create(4, height, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)


## 勾選框的勾形由像素組成，不只以顏色區分開關。
static func _check_icon(checked: bool, color: Color) -> ImageTexture:
	var px := 11
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for i in px:
		for edge in [0, px - 1]:
			img.set_pixel(i, edge, color)
			img.set_pixel(edge, i, color)
	if checked:
		for point in [Vector2i(2, 5), Vector2i(3, 6), Vector2i(4, 7), Vector2i(5, 6), Vector2i(6, 5), Vector2i(7, 4), Vector2i(8, 3)]:
			img.set_pixelv(point, color)
			img.set_pixelv(point + Vector2i(0, 1), color)
	return ImageTexture.create_from_image(img)
