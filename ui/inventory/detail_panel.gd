class_name DetailPanel
extends MarginContainer
## 詳情面板：名稱與類型在最上面一整行，下面是圖示與數值、說明與動作按鈕。換項目時圖示彈出、內容淡入。
## 寬度約為畫面三分之一（右側留給立繪，NE-244），所以圖示底板較小、數值與說明都會折行。
## 只認 InventoryEntry，所有分頁共用。
## NE-512：深色斜切面板（右上、左下 45 度）、細邊；名稱壓在項目顏色的實色標題帶上（粗字、深色字、右端斜切）。
## 版面用容器排列（不用錨點）：錨點全滿的子控制項在父層尚未排版時若最小尺寸較大，會把多出的尺寸記成偏移而撐破面板。

signal action_pressed
signal action_hovered(hint: String)
## 說明是否超出面板（要不要提示可以捲動）改變了。
signal scroll_needed_changed

const POP_FROM := 0.9
const POP_TIME := 0.16
const FADE_FROM := 0.35
const BODY_MIN_WIDTH := 180.0
const PLATE := Vector2(92, 76)
## 數值欄折行的最小寬度（避免容器先把它擠成一字寬）。
const STATS_MIN_WIDTH := 72.0

var _plate: IconPlate
var _title: Label
var _title_bar := StyleBoxFlat.new()
var _tag: Label
var _ammo_icon: TextureRect
var _stats: VBoxContainer
var _body: Label
var _empty: Label
var _content: VBoxContainer
var _layout: VBoxContainer
var _scroll: ScrollContainer
var _scroll_needed := false
var _action: Button
var _tween: Tween
var _action_hint := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + side, 12)
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override(&"separation", 8)
	add_child(_layout)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_layout.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override(&"separation", 8)
	_scroll.add_child(_content)
	var column := _content

	var header := VBoxContainer.new()
	header.add_theme_constant_override(&"separation", 1)
	column.add_child(header)
	_title = UiKit.label("", 16, UiStyle.color(&"panel"))
	_title.add_theme_font_override(&"font", UiStyle.heavy_font())
	# 實色標題帶：右上角斜切（corner_detail 1 = 45 度切角），字往內縮一點。
	_title_bar.corner_radius_top_right = 6
	_title_bar.corner_radius_bottom_left = 6
	_title_bar.corner_detail = 1
	_title_bar.content_margin_left = 8.0
	_title_bar.content_margin_right = 10.0
	# 上下留內距、字置中：粗體字頂不貼到標題帶上緣。
	_title_bar.content_margin_top = 2.0
	_title_bar.content_margin_bottom = 2.0
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_stylebox_override(&"normal", _title_bar)
	# 粗體的日文字形比中文高一點；標題帶固定高度，各語言版面一樣高、換語言不跳動。
	_title.custom_minimum_size.y = TITLE_HEIGHT
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_child(_title)
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override(&"separation", 6)
	header.add_child(tag_row)
	_tag = UiKit.label("", 10, Palette.UI_MUTED)
	tag_row.add_child(_tag)
	_ammo_icon = TextureRect.new()
	_ammo_icon.custom_minimum_size = AmmoIcons.CELL * 1.5
	_ammo_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ammo_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ammo_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_row.add_child(_ammo_icon)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 10)
	column.add_child(top)
	_plate = IconPlate.new()
	_plate.plate_size = PLATE
	top.add_child(_plate)
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override(&"separation", 1)
	_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_stats)

	column.add_child(HSeparator.new())
	_body = UiKit.label("", 11, Palette.UI_TEXT)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 折行的標籤必須有最小寬度，否則容器排版時會先把它擠成一字寬、算出超高的最小高度。
	_body.custom_minimum_size = Vector2(BODY_MIN_WIDTH, 0)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)

	_action = UiKit.button("", _on_action, "")
	_action.custom_minimum_size = Vector2(150, 0)
	_action.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_action.focus_mode = Control.FOCUS_NONE
	_action.mouse_entered.connect(func() -> void: action_hovered.emit(_action_hint))
	_layout.add_child(_action)
	# 說明超出面板時，「捲動說明」加進畫面底部的按鍵列（不在面板裡另占一列）。
	ScrollCue.attach(_scroll).overflow_changed.connect(_on_overflow_changed)

	_empty = UiKit.label("", 11, Palette.UI_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.custom_minimum_size = Vector2(BODY_MIN_WIDTH, 0)
	add_child(_empty)
	_content.visible = false
	_layout.visible = false


const CUT := 10.0
## 標題帶的高度（各語言一致）。
const TITLE_HEIGHT := 19.0


func _draw() -> void:
	var sheet := _sheet_points(Rect2(Vector2.ZERO, size))
	CollageShapes.draw_shape(self, sheet, Color(UiStyle.color(&"panel"), float(UiStyle.value("frame", "panel_alpha"))), UiStyle.color(&"line"), 1.0)


func _sheet_points(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x - CUT, rect.position.y), Vector2(rect.end.x, rect.position.y + CUT),
		rect.end, Vector2(rect.position.x + CUT, rect.end.y), Vector2(rect.position.x, rect.end.y - CUT)])


## 顯示一個項目；animate = true 時圖示彈出、內容淡入。entry 為 null 時顯示 empty_text。
func show_entry(entry: InventoryEntry, empty_text := "", animate := true) -> void:
	_empty.text = empty_text
	_empty.visible = entry == null
	_content.visible = entry != null
	_layout.visible = entry != null
	if entry == null:
		return
	_scroll.scroll_vertical = 0
	_plate.show_icon(entry.detail_icon if entry.detail_icon != null else entry.icon, 1 if entry.detail_icon != null else entry.detail_icon_scale, entry.accent, entry.dimmed, entry.detail_icon != null)
	_title.text = entry.title
	_title.tooltip_text = entry.title
	_title_bar.bg_color = entry.accent
	set_tag(entry.detail_tag)
	_ammo_icon.texture = entry.ammo_icon
	_ammo_icon.visible = entry.ammo_icon != null
	for child in _stats.get_children():
		child.queue_free()
	for line in entry.detail_stats:
		var stat := UiKit.label(line, 11, Palette.UI_TEXT)
		stat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stat.custom_minimum_size = Vector2(STATS_MIN_WIDTH, 0)
		_stats.add_child(stat)
	_body.text = entry.detail_body
	_action.visible = not entry.action_label.is_empty()
	_action.text = entry.action_label
	_action.disabled = not entry.action_enabled
	_action_hint = entry.action_hint
	_action.tooltip_text = entry.action_hint
	if animate:
		_pop_in()


## 更新標籤，同時保留選取項目的詳情、捲動位置及焦點。
func set_tag(text: String) -> void:
	_tag.text = text
	_tag.visible = not text.is_empty()  # 沒有種類（例如劇情道具頁的一般道具）就不留空白列


func _pop_in() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if Settings.get_reduce_ui_motion():
		_plate.scale = Vector2.ONE
		_layout.modulate.a = 1.0
		return
	_plate.pivot_offset = PLATE * 0.5
	_plate.scale = Vector2.ONE * POP_FROM
	_layout.modulate.a = FADE_FROM
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_plate, "scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_layout, "modulate:a", 1.0, POP_TIME)


func _on_overflow_changed(below: bool, above: bool) -> void:
	if _scroll_needed == (below or above):
		return
	_scroll_needed = below or above
	scroll_needed_changed.emit()


## 說明超出面板時底部按鍵列要加的一項；放得下時是空字串。
func scroll_legend() -> String:
	if not _scroll_needed:
		return ""
	var keys := "{aim_up}/{aim_down}" if InputBindings.using_gamepad else "PgUp/PgDn"
	return ("%s 説明をスクロール" if Story.language == "ja" else "%s Scroll details" if Story.language == "en" else "%s 捲動說明") % keys


func _unhandled_input(event: InputEvent) -> void:
	if not _content.is_visible_in_tree() or GameplayLock.is_locked():
		return
	# A focused sibling reader/modal owns its input; never scroll behind it.
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not is_ancestor_of(focus):
		return
	var direction := 1 if event.is_action_pressed(&"ui_page_down") or event.is_action_pressed(&"aim_down") else -1 if event.is_action_pressed(&"ui_page_up") or event.is_action_pressed(&"aim_up") else 0
	if direction != 0 and ScrollCue.step(_scroll, direction):
		get_viewport().set_input_as_handled()


func _on_action() -> void:
	action_pressed.emit()
