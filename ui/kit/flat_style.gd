class_name FlatStyle
extends RefCounted
## 資訊頁（任務、地圖）的共用元件：分頁、分段切換、清單列、按鍵提示、分隔線。
## 沒有框也沒有底：焦點那一個整塊反白（主題的樣式），「目前這一個」是亮綠字加一條細線。樣式物件全部共用。

const TAB_PADDING := Vector4(4, 1, 4, 3)
const CHIP_PADDING := Vector4(5, 1, 5, 1)
const ROW_LEFT := 14.0

static var _boxes: Dictionary[String, StyleBox] = {}


static func tab(button: Button, selected: bool) -> void:
	_apply(button, selected, "tab", TAB_PADDING, UiStyle.color(&"muted"))


## 分段切換與小按鈕（說明小字）：on 為選中的分段。
static func chip(button: Button, on := false) -> void:
	_apply(button, on, "chip", CHIP_PADDING, UiStyle.color(&"muted"))
	UiKit.set_text_role(button, &"caption")
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER


## 清單列：下面留一行說明小字的高度（跟著文字大小設定）。
static func row(button: Button, selected := false) -> void:
	_apply(button, selected, "row%d" % row_caption_space(), Vector4(ROW_LEFT, 2, 6, row_caption_space()), UiStyle.color(&"ink"))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT


static func row_caption_space() -> int:
	return UiKit.caption_size() + 4


## 列裡的小字跟著反白換成深色，否則淺字落在淺底上看不見。
static func follow_row_focus(button: Button) -> void:
	button.focus_entered.connect(UiCard.invert_labels.bind(button, true))
	button.focus_exited.connect(UiCard.invert_labels.bind(button, false))


static func _apply(button: Button, current: bool, kind: String, padding: Vector4, idle: Color) -> void:
	button.custom_minimum_size.x = 0
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_color_override(&"font_color", UiStyle.color(&"accent") if current else idle)
	var rest := _box(kind + ("_on" if current else "_off"), func() -> StyleBox:
		return UiStyle.line_box(padding, SIDE_BOTTOM, 1.0) if current else UiStyle.empty_box(padding))
	var active := _box(kind + "_active", func() -> StyleBox: return UiStyle.empty_box(padding) if UiFx.on() else UiStyle.block(UiStyle.color(&"accent"), padding))  # 有漸層的樣式由 UiSelector 畫底
	for state: StringName in [&"normal", &"disabled"]:
		button.add_theme_stylebox_override(state, rest)
	for state: StringName in [&"hover", &"hover_pressed", &"focus"]:
		button.add_theme_stylebox_override(state, active)
	# 開著的切換鈕：亮綠字加細線，不反白；焦點在上面時才反白，字跟著換深色。
	button.add_theme_stylebox_override(&"pressed", _box(kind + "_on", UiStyle.line_box.bind(padding, SIDE_BOTTOM, 1.0)))
	_follow_focus(button)
	if not button.has_meta(&"flat_style"):
		button.set_meta(&"flat_style", true)
		button.focus_entered.connect(_follow_focus.bind(button))
		button.focus_exited.connect(_follow_focus.bind(button))


static func _follow_focus(button: Button) -> void:
	button.add_theme_color_override(&"font_pressed_color", UiStyle.color(&"on" if button.has_focus() else &"accent"))


static func forget() -> void:
	_boxes.clear()


static func _box(key: String, build: Callable) -> StyleBox:
	if not _boxes.has(key):
		_boxes[key] = build.call()
	return _boxes[key]


static func keycap(text: String) -> Control:
	return Keycap.node(text)


## 按鍵提示（底部提示列）：按鍵＋動詞（滑鼠可點，不搶手把焦點）。action 為空時只有動詞。
static func prompt(action: StringName, verb: String, on_pressed: Callable, tooltip: String) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override(&"separation", 3)
	box.custom_minimum_size.y = Keycap.GLYPH  # 換裝置時這一列不變高，整頁才不會重排、吃掉剛按下去的那一下
	if not action.is_empty():
		var cap := keycap(InputBindings.primary_label(action))
		cap.set_meta(&"prompt_action", action)
		box.add_child(cap)
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tooltip
	button.text = verb
	UiKit.set_text_role(button, &"caption")
	for state: StringName in [&"font_hover_color", &"font_pressed_color"]:
		button.add_theme_color_override(state, UiStyle.color(&"accent"))
	for state: StringName in [&"normal", &"pressed", &"disabled", &"hover"]:
		button.add_theme_stylebox_override(state, _box("prompt", UiStyle.empty_box.bind(Vector4(0, 0, 2, 0))))
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	box.add_child(button)
	return box


## 依目前裝置更新某個節點底下所有按鍵提示的按鍵名稱（裝置或改鍵變更時呼叫）。
static func refresh_prompts(root: Node) -> void:
	for cap: Control in root.find_children("*", "Control", true, false):
		if cap.has_meta(&"prompt_action"):
			Keycap.renew(cap, InputBindings.primary_label(cap.get_meta(&"prompt_action")))


## 一條細分隔線（橫向）。
static func rule(strength := 0.6) -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(UiStyle.color(&"line"), strength)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## 段落小標：「目標　1／3」＋延伸到右側的細線。
static func section(text: String) -> HBoxContainer:
	var row_box := HBoxContainer.new()
	row_box.add_theme_constant_override(&"separation", 6)
	row_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.add_child(UiKit.caption(text))
	var line := rule()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row_box.add_child(line)
	return row_box
