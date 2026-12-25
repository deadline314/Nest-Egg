class_name DetailPanel
extends VBoxContainer
## 選到的項目：大圖、一排數值（名稱小、數字大、單位小）、說明。沒有框（NE-592）。名稱已經在反白的那一列，這裡不重複。
## 只認 InventoryEntry，所有分頁共用。

## 說明是否超出（要不要提示可以捲動）改變了。
signal scroll_needed_changed

const FADE_FROM := 0.35
const PADDING := 8.0
const VALUE_SIZE := 24
const STAT_WIDTH := 90.0
## 說明最少留幾像素高；有圖時多的空間給圖，沒有圖時全部給說明。
const BODY_HEIGHT := 46.0

var show_picture := true
var _picture: TextureRect
var _tag: Label
var _stats: HFlowContainer
var _body: Label
var _empty: Label
var _scroll: ScrollContainer
var _scroll_needed := false
var _tween: Tween
static var _number: RegEx


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 4)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_stats = HFlowContainer.new()
	_stats.add_theme_constant_override(&"v_separation", 0)
	add_child(_indent(_stats))
	_tag = UiKit.caption("")
	add_child(_indent(_tag))
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.y = BODY_HEIGHT
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_indent(_scroll))
	_body = UiKit.label("")
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	# 說明超出時，「捲動說明」加進畫面底部的按鍵列（不在這裡另占一列）。
	ScrollCue.attach(_scroll).overflow_changed.connect(_on_overflow_changed)
	_empty = UiKit.label("", UiKit.FS_BODY, UiStyle.color(&"muted"))
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_empty)
	show_entry(null)


## 和清單列裡的名稱對齊。
static func _indent(control: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", int(PADDING))
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(control)
	return margin


## 顯示一個項目；animate = true 時內容淡入。entry 為 null 時顯示 empty_text。
func show_entry(entry: InventoryEntry, empty_text := "", animate := true) -> void:
	_empty.text = empty_text
	for child: Control in get_children():
		child.visible = (child == _empty) == (entry == null)
	if entry == null:
		return
	_show_picture(entry, animate)
	set_tag(entry.detail_tag)
	for child in _stats.get_children():
		_stats.remove_child(child)
		child.queue_free()
	for line in entry.detail_stats:
		_stats.add_child(_stat(line))
	_stats.get_parent().visible = _stats.get_child_count() > 0
	_scroll.scroll_vertical = 0
	_scroll.get_parent().size_flags_vertical = Control.SIZE_FILL if _picture.visible else Control.SIZE_EXPAND_FILL
	_body.text = UiKit.keep_tail(entry.detail_body)
	if animate:
		_fade_in()
		for value: Label in _stats.find_children("*", "Label", true, false):
			if value.has_meta(PixelText.META):
				UiFx.roll(value)


## 更新標籤，同時保留選取項目的詳情與捲動位置。
func set_tag(text: String) -> void:
	_tag.text = text
	_tag.get_parent().visible = not text.is_empty()


## 高清圖等比縮放填滿；像素圖示只放大整數倍，邊緣不糊。
func _show_picture(entry: InventoryEntry, animate: bool) -> void:
	var large := ItemIcons.item_hd(entry.detail_key)
	var sharp := large == null
	_picture.texture = entry.icon if sharp else large
	_picture.visible = show_picture and _picture.texture != null
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if sharp else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.modulate.a = 0.4 if entry.dimmed else 1.0
	UiFx.show_picture(_picture, animate)


## 「名稱　數值單位」拆成三段：名稱小字在上，數字用像素大字，單位小字跟在後面。
static func _stat(line: String) -> Control:
	var parts := split_stat(line)
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override(&"separation", -2)
	cell.custom_minimum_size.x = STAT_WIDTH
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(UiKit.caption(parts[0]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(row)
	if parts[1].is_empty():
		row.add_child(UiKit.label(parts[2]))
		return cell
	row.add_child(UiKit.pixel(parts[1], VALUE_SIZE, UiStyle.color(&"data")))
	var unit := UiKit.caption(parts[2])
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(unit)
	return cell


## [名稱, 數值, 單位]。沒有數字時數值是空的，整句留在單位。
static func split_stat(line: String) -> PackedStringArray:
	if _number == null:
		_number = RegEx.create_from_string("^(.*?)[\\s　]*([¥+−-]*[\\d∞][\\d.,]*°?(?:\\s*[/／]\\s*[\\d∞]+)?)[\\s　\\x{2060}]*(.*)$")
	var cut := line.find("　")
	var label := line.left(cut) if cut > 0 else ""
	var rest := line.substr(cut + 1).strip_edges() if cut > 0 else line
	# 「0.45 秒 → 0.30 秒」：單位寫一次就好。
	var sides := rest.split(" → ")
	if sides.size() == 2:
		var before := split_stat(sides[0])
		var after := split_stat(sides[1])
		if not before[1].is_empty() and before[2] == after[2]:
			return PackedStringArray([label + before[0], "%s→%s" % [before[1], after[1]], after[2]])
		return PackedStringArray([label, "", rest])
	var found := _number.search(rest)
	if found == null:
		return PackedStringArray([label, "", rest])
	return PackedStringArray([(label + " " + found.get_string(1)).strip_edges(),
			found.get_string(2).replace(" ", "").replace("／", "/"), found.get_string(3).strip_edges()])


func _fade_in() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate.a = 1.0
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		return
	modulate.a = FADE_FROM
	_tween = create_tween()
	UiStyle.ease_tween(_tween.tween_property(self, "modulate:a", 1.0, UiStyle.duration("enter")), &"out")


func _on_overflow_changed(below: bool, above: bool) -> void:
	if _scroll_needed == (below or above):
		return
	_scroll_needed = below or above
	scroll_needed_changed.emit()


## 說明超出時底部按鍵列要加的一項；放得下時是空字串。
func scroll_legend() -> String:
	if not _scroll_needed:
		return ""
	var keys := "{aim_up}/{aim_down}" if InputBindings.using_gamepad else "PgUp/PgDn"
	return ("%s 説明をスクロール" if Story.language == "ja" else "%s Scroll details" if Story.language == "en" else "%s 捲動說明") % keys


func _unhandled_input(event: InputEvent) -> void:
	if not _scroll.is_visible_in_tree() or GameplayLock.is_locked():
		return
	# A focused sibling reader/modal owns its input; never scroll behind it.
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not is_ancestor_of(focus):
		return
	var direction := 1 if event.is_action_pressed(&"ui_page_down") or event.is_action_pressed(&"aim_down") else -1 if event.is_action_pressed(&"ui_page_up") or event.is_action_pressed(&"aim_up") else 0
	if direction != 0 and ScrollCue.step(_scroll, direction):
		get_viewport().set_input_as_handled()
