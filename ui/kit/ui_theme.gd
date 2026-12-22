class_name UiTheme
extends RefCounted
## 建立全專案共用的 Theme：按鈕、面板、頁籤、提示框、滑桿、勾選、捲軸。
## 只在 UiKit 第一次要主題時呼叫一次。

const SLIDER_H := 14
const PANEL_BODY := Color("111920f7")
const PANEL_EDGE := Color("3c4c59")
const BUTTON_IDLE := Color("18222c")
const BUTTON_HOVER := Color("293a45")
const BUTTON_SELECTED := Color("244550")
const BUTTON_EDGE := Color("374956")
## 面板的形狀語言（NE-392）：底部比頂部深多少、邊線到右下角淡掉多少、重點邊沿左緣往下幾像素。
const SURFACE_DEPTH := 0.42
const SURFACE_BORDER_FADE := 0.85
const SURFACE_RAIL_DROP := 18.0
## 按鈕：底色到右端淡掉多少、邊線到右下角淡掉多少。
const BUTTON_FILL_FADE := 0.85
const BUTTON_BORDER_FADE := 1.0


static func build(font: Font, base_size: int) -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = base_size

	# 按鈕
	t.set_stylebox(&"normal", &"Button", _button_box(BUTTON_IDLE, BUTTON_EDGE))
	t.set_stylebox(&"hover", &"Button", _button_box(BUTTON_HOVER, Palette.CYAN_DIM))
	var pressed := _button_box(BUTTON_SELECTED, Palette.CYAN)
	pressed.bevel = false
	t.set_stylebox(&"pressed", &"Button", pressed)
	# 焦點（NE-512）：細的青色框整圈清楚，底色留給按鈕本身的狀態（停留、按下）；不畫角標。
	var focus := _button_box(Color(0, 0, 0, 0), Palette.CYAN)
	focus.fill_fade = 0.0
	focus.border_fade = 0.0
	t.set_stylebox(&"focus", &"Button", focus)
	var disabled := _button_box(Color(0.04, 0.06, 0.08, 0.8), Palette.UI_LINE_OFF)
	disabled.dashed = true
	t.set_stylebox(&"disabled", &"Button", disabled)
	t.set_color(&"font_color", &"Button", Palette.UI_TEXT)
	t.set_color(&"font_hover_color", &"Button", Palette.CYAN)
	t.set_color(&"font_focus_color", &"Button", Palette.CYAN)
	t.set_color(&"font_pressed_color", &"Button", Palette.WHITE)
	t.set_color(&"font_disabled_color", &"Button", Palette.UI_MUTED)
	t.set_constant(&"h_separation", &"Button", 6)

	# 面板與提示框
	var panel := surface(Palette.CYAN)
	panel.margins(14, 10, 14, 10)
	t.set_stylebox(&"panel", &"PanelContainer", panel)
	var tip := surface(Palette.CYAN_DIM, Color("18222b"), 4)
	tip.margins(8, 4, 8, 4)
	t.set_stylebox(&"panel", &"TooltipPanel", tip)
	t.set_color(&"font_color", &"TooltipLabel", Palette.UI_TEXT)
	t.set_font_size(&"font_size", &"TooltipLabel", base_size)
	t.set_color(&"font_color", &"Label", Palette.UI_TEXT)
	# 行高已含備援字型的留白（字級的 1.45 倍），不再加引擎預設的 3 像素，換行才像同一句話。
	t.set_constant(&"line_spacing", &"Label", 0)

	_menu_actions(t)
	_row_cards(t)
	_tab_buttons(t)
	_tabs(t)
	_sliders(t)
	_toggles(t)
	_scrollbars(t)
	return t


static func surface(accent: Color, body := PANEL_BODY, cut := 6) -> ChamferBox:
	var box := ChamferBox.make(body, PANEL_EDGE, cut)
	box.corners = ChamferBox.Corner.TR | ChamferBox.Corner.BL
	box.bevel = false
	box.rail = Color(accent, accent.a * 0.74)
	# 形狀語言（NE-392）：底色往下漸深、邊線往右下淡出、左上角的重點邊沿左緣往下延伸，不是四邊等亮的方框。
	box.fill_bottom = Color(body.darkened(SURFACE_DEPTH), body.a)
	box.border_fade = SURFACE_BORDER_FADE
	box.rail_drop = SURFACE_RAIL_DROP
	return box


static func _menu_actions(theme: Theme) -> void:
	var kind := &"MenuAction"
	theme.set_type_variation(kind, &"Button")
	var quiet := _button_box(Color.TRANSPARENT, Color.TRANSPARENT)
	var active := surface(Palette.CYAN, Color("223440f5"), 4)
	active.margins(16, 5, 12, 5)
	var focus := surface(Palette.CYAN, Color("223440f5"), 4)
	focus.rail = Palette.WHITE
	focus.margins(16, 5, 12, 5)
	theme.set_stylebox(&"normal", kind, quiet)
	theme.set_stylebox(&"hover", kind, active)
	theme.set_stylebox(&"pressed", kind, active)
	theme.set_stylebox(&"focus", kind, focus)
	theme.set_color(&"font_focus_color", kind, Palette.WHITE)


## 清單格（圖鑑）：平常只有下緣一條細線，一整牆不會變成一整牆的盒子；停留、按下與焦點沿用按鈕的樣子。
static func _row_cards(theme: Theme) -> void:
	var kind := &"RowCard"
	theme.set_type_variation(kind, &"Button")
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_width_bottom = 1
	line.border_color = PANEL_EDGE
	theme.set_stylebox(&"normal", kind, line)


static func _button_box(bg: Color, line: Color, wide_line := false) -> ChamferBox:
	var box := ChamferBox.make(bg, line, 4, 2 if wide_line else 1)
	box.corners = ChamferBox.Corner.TR | ChamferBox.Corner.BL
	box.bevel = false
	box.margins(16, 5, 12, 5)
	# 按鈕像清單裡的一列：底色往右淡出、邊線往右下淡出；焦點框（粗線）維持整圈清楚。
	if not wide_line:
		box.fill_fade = BUTTON_FILL_FADE
		box.border_fade = BUTTON_BORDER_FADE
	return box


## 頁籤（和背包分頁同一種）：平常只有字；目前這一頁是實色斜切色塊、字反白。
static func tab_box(fill: Color) -> ChamferBox:
	var box := ChamferBox.make(fill, Color.TRANSPARENT, 5, 0)
	box.corners = ChamferBox.Corner.TR | ChamferBox.Corner.BL
	box.margins(12, 4, 12, 4)
	return box


## 用按鈕做的頁籤（圖鑑）：和 TabContainer 的頁籤同一種樣子。
static func _tab_buttons(theme: Theme) -> void:
	var kind := &"TabButton"
	theme.set_type_variation(kind, &"Button")
	theme.set_stylebox(&"normal", kind, tab_box(Color.TRANSPARENT))
	theme.set_stylebox(&"hover", kind, tab_box(BUTTON_HOVER))
	theme.set_stylebox(&"pressed", kind, tab_box(Palette.CYAN))
	theme.set_color(&"font_color", kind, Palette.UI_MUTED)
	theme.set_color(&"font_pressed_color", kind, UiStyle.color(&"panel"))


static func _tabs(t: Theme) -> void:
	t.set_stylebox(&"tab_selected", &"TabContainer", tab_box(Palette.CYAN))
	t.set_stylebox(&"tab_unselected", &"TabContainer", tab_box(Color.TRANSPARENT))
	t.set_stylebox(&"tab_hovered", &"TabContainer", tab_box(BUTTON_HOVER))
	var focus := ChamferBox.make(Color(0, 0, 0, 0), Palette.WHITE, 4, 2)
	focus.bevel = false
	focus.corners = ChamferBox.Corner.TR | ChamferBox.Corner.BL
	t.set_stylebox(&"tab_focus", &"TabContainer", focus)
	# 內容不加框，上緣一條細線和頁籤分開。
	var content := StyleBoxFlat.new()
	content.draw_center = false
	content.border_width_top = 1
	content.border_color = PANEL_EDGE
	for side: Side in [SIDE_LEFT, SIDE_RIGHT]:
		content.set_content_margin(side, 12)
	for side: Side in [SIDE_TOP, SIDE_BOTTOM]:
		content.set_content_margin(side, 10)
	t.set_stylebox(&"panel", &"TabContainer", content)
	t.set_color(&"font_selected_color", &"TabContainer", UiStyle.color(&"panel"))
	t.set_color(&"font_unselected_color", &"TabContainer", Palette.UI_MUTED)
	t.set_color(&"font_hovered_color", &"TabContainer", Palette.UI_TEXT)


static func _sliders(t: Theme) -> void:
	var track := _plain(Color(Palette.CYAN_DIM, 0.35), 3)
	var fill := _plain(Palette.CYAN, 3)
	t.set_stylebox(&"slider", &"HSlider", track)
	t.set_stylebox(&"grabber_area", &"HSlider", fill)
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", fill)
	var grabber := _diamond(Palette.CYAN, 9)
	t.set_icon(&"grabber", &"HSlider", grabber)
	t.set_icon(&"grabber_highlight", &"HSlider", _diamond(Palette.WHITE, 9))
	t.set_icon(&"grabber_disabled", &"HSlider", _diamond(Palette.UI_LINE_OFF, 9))
	t.set_constant(&"center_grabber", &"HSlider", 1)


static func _toggles(t: Theme) -> void:
	for kind: StringName in [&"CheckButton", &"CheckBox"]:
		t.set_icon(&"checked", kind, _check_icon(true))
		t.set_icon(&"unchecked", kind, _check_icon(false))
		t.set_icon(&"checked_disabled", kind, _check_icon(true, Palette.UI_LINE_OFF))
		t.set_icon(&"unchecked_disabled", kind, _check_icon(false, Palette.UI_LINE_OFF))
		t.set_color(&"font_color", kind, Palette.UI_TEXT)
		t.set_color(&"font_hover_color", kind, Palette.CYAN)
		t.set_color(&"font_focus_color", kind, Palette.CYAN)
		t.set_color(&"font_pressed_color", kind, Palette.UI_TEXT)
		t.set_color(&"font_hover_pressed_color", kind, Palette.CYAN)
		# 透明底但留內距：焦點框圍住文字，而不是壓在第一個字上。
		var empty := StyleBoxEmpty.new()
		empty.set_content_margin_all(2.0)
		empty.content_margin_left = 6.0
		empty.content_margin_right = 6.0
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			t.set_stylebox(state, kind, empty)
		var focus := ChamferBox.make(Color(0, 0, 0, 0), Palette.WHITE, 2, 2)
		focus.bevel = false
		focus.margins(2, 2, 2, 2)
		t.set_stylebox(&"focus", kind, focus)
		t.set_constant(&"h_separation", kind, 8)
	# 下拉選單沿用按鈕外觀。
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		t.set_stylebox(state, &"OptionButton", t.get_stylebox(state, &"Button"))
	t.set_color(&"font_color", &"OptionButton", Palette.UI_TEXT)
	t.set_color(&"font_hover_color", &"OptionButton", Palette.CYAN)
	t.set_color(&"font_focus_color", &"OptionButton", Palette.CYAN)
	var popup := ChamferBox.make(Palette.UI_PANEL_DEEP, Palette.CYAN_DIM, 3)
	popup.margins(4, 4, 4, 4)
	t.set_stylebox(&"panel", &"PopupMenu", popup)
	t.set_stylebox(&"hover", &"PopupMenu", _plain(Palette.UI_PANEL_SEL, 0))
	t.set_color(&"font_color", &"PopupMenu", Palette.UI_TEXT)
	t.set_color(&"font_hover_color", &"PopupMenu", Palette.CYAN)


static func _scrollbars(t: Theme) -> void:
	for kind: StringName in [&"VScrollBar", &"HScrollBar"]:
		var track := _plain(Color(Palette.CYAN_DIM, 0.15), 0)
		# Style-box minimum size gives a real thickness to automatic scrollbars.
		if kind == &"VScrollBar":
			track.content_margin_left = 2
			track.content_margin_right = 2
		else:
			track.content_margin_top = 2
			track.content_margin_bottom = 2
		t.set_stylebox(&"scroll", kind, track)
		t.set_stylebox(&"scroll_focus", kind, track.duplicate() as StyleBox)
		t.set_stylebox(&"grabber", kind, _plain(Palette.CYAN_DIM, 0))
		t.set_stylebox(&"grabber_highlight", kind, _plain(Palette.CYAN, 0))
		t.set_stylebox(&"grabber_pressed", kind, _plain(Palette.WHITE, 0))


static func _plain(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.content_margin_top = margin
	box.content_margin_bottom = margin
	box.content_margin_left = margin
	box.content_margin_right = margin
	return box


## 像素菱形圖示（滑桿把手）。
static func _diamond(color: Color, px: int) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := float(px - 1) * 0.5
	for y in px:
		for x in px:
			if absf(float(x) - c) + absf(float(y) - c) <= c:
				img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)


## 勾選框的勾形由像素組成，不只以顏色區分開關。
static func _check_icon(checked: bool, color: Color = Palette.CYAN) -> ImageTexture:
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
