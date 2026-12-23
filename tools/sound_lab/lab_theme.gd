class_name SoundLabTheme
extends RefCounted
## 音效實驗室的外觀（NE-576）：沿用遊戲介面的主題與色彩角色（UiKit、UiStyle），補上工具才用得到的清單、輸入框與分隔線，
## 字級固定用畫面像素（實驗室不跟著遊戲的 640×360 放大）。
## 按鈕變體：PRIMARY 一頁最多一個（實色）、SEGMENT 二選一的切換、QUIET 次要動作（平常沒有框）。

const BODY := 16
const SMALL := 14
const HEADING := 26
const PRIMARY := &"LabPrimary"
const SEGMENT := &"LabSegment"
const QUIET := &"LabQuiet"
const ROW_HOVER := Color("0c2417")
const ROW_SELECTED := Color("1c4a32")
const FIELD := Color("030d08")
## 分隔線的粗細：夠寬才看得出、抓得到。
const SPLIT_SEPARATION := 14
const MARK_SIZE := 14

## 聽音紀錄的記號：形狀與顏色都不同，不只靠顏色分辨。
enum Mark { NEW, HEARD, CHANGED, OK, REDO, PENDING }

static var _marks: Dictionary = {}


static func build() -> Theme:
	var theme := UiKit.theme().duplicate() as Theme
	theme.default_font_size = BODY
	for type in [&"Button", &"Label", &"LineEdit", &"ItemList", &"Tree", &"OptionButton", &"CheckBox", &"TabContainer", &"TabBar", &"PopupMenu", &"TooltipLabel"]:
		theme.set_font_size(&"font_size", type, BODY)
	theme.set_font_size(&"title_button_font_size", &"Tree", SMALL)
	for type: StringName in [&"HBoxContainer", &"VBoxContainer"]:
		theme.set_constant(&"separation", type, 8)
	theme.set_constant(&"check_v_offset", &"CheckBox", 3)
	theme.set_stylebox(&"panel", &"PanelContainer", _box(UiStyle.color(&"panel").darkened(0.4), UiStyle.color(&"line"), Vector2(20, 16)))
	_buttons(theme)
	_fields(theme)
	_lists(theme)
	_tabs(theme)
	_splits(theme)
	return theme


static func ink() -> Color:
	return UiStyle.color(&"ink")


static func muted() -> Color:
	return UiStyle.color(&"muted")


static func accent() -> Color:
	return UiStyle.color(&"accent")


# ---------------------------------------------------------------------------
# 小元件
# ---------------------------------------------------------------------------

static func label(text: String, color := Color.TRANSPARENT, size := BODY) -> Label:
	var out := Label.new()
	out.text = text
	out.add_theme_font_size_override(&"font_size", size)
	out.add_theme_color_override(&"font_color", color if color.a > 0.0 else ink())
	return out


## 會換行的說明；寬度不夠時往下長，不截斷。
static func paragraph(text: String, color := Color.TRANSPARENT, size := SMALL) -> Label:
	var out := label(text, color if color.a > 0.0 else muted(), size)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func heading(text: String, size := HEADING) -> Label:
	var out := label(text, ink(), size)
	out.add_theme_font_override(&"font", UiStyle.strong_font())
	return out


static func button(text: String, action: Callable, tip: String, variation := &"") -> Button:
	var out := Button.new()
	out.text = text
	out.tooltip_text = tip
	out.theme_type_variation = variation
	if action.is_valid():
		out.pressed.connect(action)
	return out


## 區塊標題。
static func section(text: String) -> Label:
	return label(text, accent())


## 自動換行的一排控制項。
static func flow(parent: Control) -> HFlowContainer:
	var out := HFlowContainer.new()
	out.add_theme_constant_override(&"h_separation", 8)
	out.add_theme_constant_override(&"v_separation", 8)
	parent.add_child(out)
	return out


## 滑桿：和同一排的文字對齊中線。
static func slider(low: float, high: float, step: float, tip: String) -> HSlider:
	var out := HSlider.new()
	out.min_value = low
	out.max_value = high
	out.step = step
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.tooltip_text = tip
	return out


## 一列「按鍵帽＋動詞」；items 是 [[按鍵, 動詞], …]。
static func legend(items: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	for item: Array in items:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override(&"separation", 6)
		var cap := Keycap.node(item[0])
		(cap.get_child(0) as Label).add_theme_font_size_override(&"font_size", SMALL)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(cap)
		pair.add_child(label(item[1], muted(), SMALL))
		row.add_child(pair)
	return row


static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(UiStyle.color(&"line"), 0.6)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## 清單用的記號圖示。
static func mark(kind: Mark) -> Texture2D:
	if not _marks.has(kind):
		_marks[kind] = _draw_mark(kind)
	return _marks[kind]


static func _draw_mark(kind: Mark) -> ImageTexture:
	var scale := 4
	var px := MARK_SIZE * scale
	var image := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var center := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5) - center) / float(scale)
			var color := Color.TRANSPARENT
			match kind:
				Mark.NEW:
					if absf(p.length() - 3.6) < 0.8:
						color = Color(muted(), 0.75)
				Mark.HEARD:
					if p.length() < 2.2:
						color = muted()
				Mark.CHANGED:
					if p.length() < 1.8 or absf(p.length() - 4.6) < 0.8:
						color = accent()
				Mark.OK:
					if _near(p, Vector2(-4.6, 0.4), Vector2(-1.4, 3.6)) or _near(p, Vector2(-1.4, 3.6), Vector2(4.8, -3.4)):
						color = accent()
				Mark.REDO:
					if _near(p, Vector2(-3.8, -3.8), Vector2(3.8, 3.8)) or _near(p, Vector2(-3.8, 3.8), Vector2(3.8, -3.8)):
						color = UiStyle.color(&"danger")
				Mark.PENDING:
					if absf(p.x) + absf(p.y) < 5.0:
						color = UiStyle.color(&"accent")
			if color.a > 0.0:
				image.set_pixel(x, y, color)
	image.resize(MARK_SIZE, MARK_SIZE, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


static func _near(p: Vector2, a: Vector2, b: Vector2) -> bool:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 1.1


# ---------------------------------------------------------------------------
# 主題
# ---------------------------------------------------------------------------

## 工具的按鈕與輸入框需要看得出範圍，留一條細框。
static func _box(fill: Color, line: Color, margin := Vector2(12, 5)) -> StyleBoxFlat:
	var box := UiStyle.block(fill, Vector4(margin.x, margin.y, margin.x, margin.y))
	box.set_border_width_all(1)
	box.border_color = line
	return box


static func _buttons(theme: Theme) -> void:
	var dark := UiStyle.color(&"panel")
	var ring := _box(Color.TRANSPARENT, accent())
	theme.set_stylebox(&"normal", &"Button", _box(ROW_HOVER, UiStyle.color(&"line")))
	theme.set_stylebox(&"hover", &"Button", _box(ROW_SELECTED, accent()))
	theme.set_stylebox(&"pressed", &"Button", _box(ROW_SELECTED, accent()))
	theme.set_stylebox(&"focus", &"Button", ring)
	theme.set_stylebox(&"disabled", &"Button", _box(FIELD, Color(UiStyle.color(&"line"), 0.4)))
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		theme.set_stylebox(state, &"OptionButton", theme.get_stylebox(state, &"Button"))
	for type: StringName in [&"Button", &"OptionButton"]:
		for color: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
			theme.set_color(color, type, ink())
	theme.set_color(&"font_disabled_color", &"Button", Color(muted(), 0.6))
	theme.set_color(&"font_disabled_color", &"OptionButton", Color(muted(), 0.6))

	theme.set_type_variation(PRIMARY, &"Button")
	theme.set_stylebox(&"normal", PRIMARY, _box(accent(), accent(), Vector2(16, 6)))
	theme.set_stylebox(&"hover", PRIMARY, _box(accent().lightened(0.35), accent(), Vector2(16, 6)))
	theme.set_stylebox(&"pressed", PRIMARY, _box(accent().darkened(0.2), accent(), Vector2(16, 6)))
	theme.set_stylebox(&"focus", PRIMARY, _box(Color.TRANSPARENT, ink(), Vector2(16, 6)))
	theme.set_stylebox(&"disabled", PRIMARY, _box(ROW_HOVER, Color(UiStyle.color(&"line"), 0.4), Vector2(16, 6)))
	for color: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		theme.set_color(color, PRIMARY, dark)
	theme.set_font(&"font", PRIMARY, UiStyle.strong_font())

	theme.set_type_variation(SEGMENT, &"Button")
	theme.set_stylebox(&"normal", SEGMENT, _box(Color.TRANSPARENT, Color(UiStyle.color(&"line"), 0.6), Vector2(9, 4)))
	theme.set_stylebox(&"hover", SEGMENT, _box(ROW_HOVER, muted(), Vector2(9, 4)))
	theme.set_stylebox(&"pressed", SEGMENT, _box(ROW_SELECTED, accent(), Vector2(9, 4)))
	theme.set_stylebox(&"hover_pressed", SEGMENT, _box(ROW_SELECTED, accent(), Vector2(9, 4)))
	theme.set_stylebox(&"focus", SEGMENT, _box(Color.TRANSPARENT, accent(), Vector2(9, 4)))
	theme.set_stylebox(&"disabled", SEGMENT, _box(Color.TRANSPARENT, Color(UiStyle.color(&"line"), 0.4), Vector2(9, 4)))
	theme.set_color(&"font_color", SEGMENT, muted())
	theme.set_color(&"font_pressed_color", SEGMENT, ink())
	theme.set_color(&"font_hover_pressed_color", SEGMENT, ink())

	theme.set_type_variation(QUIET, &"Button")
	theme.set_stylebox(&"normal", QUIET, _box(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(8, 4)))
	theme.set_stylebox(&"hover", QUIET, _box(ROW_HOVER, Color.TRANSPARENT, Vector2(8, 4)))
	theme.set_stylebox(&"pressed", QUIET, _box(ROW_SELECTED, Color.TRANSPARENT, Vector2(8, 4)))
	theme.set_stylebox(&"focus", QUIET, _box(Color.TRANSPARENT, accent(), Vector2(8, 4)))
	theme.set_stylebox(&"disabled", QUIET, _box(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(8, 4)))
	theme.set_color(&"font_color", QUIET, muted())


static func _fields(theme: Theme) -> void:
	theme.set_stylebox(&"normal", &"LineEdit", _box(FIELD, Color(UiStyle.color(&"line"), 0.6), Vector2(10, 5)))
	theme.set_stylebox(&"focus", &"LineEdit", _box(Color.TRANSPARENT, accent(), Vector2(10, 5)))
	theme.set_stylebox(&"read_only", &"LineEdit", _box(FIELD, Color(UiStyle.color(&"line"), 0.4), Vector2(10, 5)))
	theme.set_color(&"font_color", &"LineEdit", ink())
	theme.set_color(&"font_placeholder_color", &"LineEdit", muted())
	theme.set_color(&"caret_color", &"LineEdit", accent())
	theme.set_stylebox(&"background", &"ProgressBar", _flat(ROW_HOVER, 0))
	theme.set_stylebox(&"fill", &"ProgressBar", _flat(accent(), 0))


static func _lists(theme: Theme) -> void:
	for type: StringName in [&"ItemList", &"Tree"]:
		theme.set_stylebox(&"panel", type, _flat(Color.TRANSPARENT, 0))
		theme.set_stylebox(&"focus", type, _flat(Color.TRANSPARENT, 0))
		theme.set_stylebox(&"selected", type, _row_box(true))
		theme.set_stylebox(&"selected_focus", type, _row_box(true))
		theme.set_stylebox(&"hovered", type, _row_box(false))
		theme.set_stylebox(&"hovered_selected", type, _row_box(true))
		theme.set_stylebox(&"hovered_selected_focus", type, _row_box(true))
		theme.set_stylebox(&"hovered_dimmed", type, _row_box(false))
		theme.set_stylebox(&"cursor", type, _flat(Color.TRANSPARENT, 0))
		theme.set_stylebox(&"cursor_unfocused", type, _flat(Color.TRANSPARENT, 0))
		theme.set_color(&"font_color", type, ink())
		theme.set_color(&"font_hovered_color", type, ink())
		theme.set_color(&"font_selected_color", type, ink())
		theme.set_color(&"font_hovered_selected_color", type, ink())
		theme.set_color(&"guide_color", type, Color(UiStyle.color(&"line"), 0.28))
	theme.set_color(&"font_disabled_color", &"Tree", muted())
	theme.set_constant(&"v_separation", &"ItemList", 6)
	theme.set_constant(&"v_separation", &"Tree", 5)
	theme.set_constant(&"h_separation", &"Tree", 6)
	theme.set_constant(&"item_margin", &"Tree", 14)
	theme.set_constant(&"draw_relationship_lines", &"Tree", 0)
	theme.set_constant(&"draw_guides", &"Tree", 0)
	theme.set_constant(&"inner_item_margin_left", &"Tree", 4)
	theme.set_constant(&"inner_item_margin_right", &"Tree", 6)


static func _tabs(theme: Theme) -> void:
	for type: StringName in [&"TabContainer", &"TabBar"]:
		theme.set_stylebox(&"tab_selected", type, _tab_box(true))
		theme.set_stylebox(&"tab_unselected", type, _tab_box(false))
		theme.set_stylebox(&"tab_hovered", type, _tab_box(false))
		theme.set_stylebox(&"tab_disabled", type, _tab_box(false))
		theme.set_stylebox(&"tab_focus", type, _flat(Color.TRANSPARENT, 0))
		theme.set_color(&"font_selected_color", type, ink())
		theme.set_color(&"font_unselected_color", type, muted())
		theme.set_color(&"font_hovered_color", type, ink())
	var content := _flat(Color.TRANSPARENT, 0)
	content.content_margin_top = 8
	theme.set_stylebox(&"panel", &"TabContainer", content)
	theme.set_stylebox(&"tabbar_background", &"TabContainer", _flat(Color.TRANSPARENT, 0))


## 分頁：沒有框，選到的那一頁字變亮、底下一條重點色。
static func _tab_box(selected: bool) -> StyleBoxFlat:
	var box := _flat(Color.TRANSPARENT, 4)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_bottom = 7
	if selected:
		box.border_width_bottom = 2
		box.border_color = accent()
	return box


static func _row_box(selected: bool) -> StyleBoxFlat:
	var box := _flat(ROW_SELECTED if selected else ROW_HOVER, 0)
	if selected:
		box.border_width_left = 3
		box.border_color = accent()
	return box


static func _flat(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_content_margin_all(margin)
	return box


## 分隔線：一條細線加三個點，看得出可以拖。
static func _splits(theme: Theme) -> void:
	for type in [&"SplitContainer", &"HSplitContainer", &"VSplitContainer"]:
		theme.set_constant(&"separation", type, SPLIT_SEPARATION)
		theme.set_constant(&"minimum_grab_thickness", type, SPLIT_SEPARATION)
		theme.set_stylebox(&"split_bar_background", type, StyleBoxEmpty.new())
	var tall := _grip_icon(true)
	var wide := _grip_icon(false)
	for type in [&"SplitContainer", &"HSplitContainer"]:
		theme.set_icon(&"grabber", type, tall)
		theme.set_icon(&"h_grabber", type, tall)
	theme.set_icon(&"v_grabber", &"SplitContainer", wide)
	theme.set_icon(&"grabber", &"VSplitContainer", wide)
	theme.set_icon(&"v_grabber", &"VSplitContainer", wide)


## 三個點排成的抓把圖示；vertical 是左右分隔用的直條。
static func _grip_icon(vertical: bool) -> ImageTexture:
	var length := SPLIT_SEPARATION * 3
	var image := Image.create(SPLIT_SEPARATION if vertical else length, length if vertical else SPLIT_SEPARATION, false, Image.FORMAT_RGBA8)
	for i in 3:
		var center := length / 2 + (i - 1) * 8
		var rect := Rect2i(SPLIT_SEPARATION / 2 - 1, center - 1, 3, 3) if vertical else Rect2i(center - 1, SPLIT_SEPARATION / 2 - 1, 3, 3)
		image.fill_rect(rect, muted())
	return ImageTexture.create_from_image(image)
