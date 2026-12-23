class_name StatusPage
extends InventoryPage
## 角色狀態：凜的高解析立繪（骨架即時繪製，待機動畫）與生命、護盾、殘機、難度、遊玩時間、擊破數。
## 切到此頁時數字由 0 跳動到目前的值。

const PORTRAIT_SIZE := Vector2(156, 208)
const ROW_WIDTH := 228.0
const VALUE_SIZE := 24
## 數值是一串字的列，用小字才放得下。
const WORD_ROWS: Array[StringName] = [&"difficulty", &"kills"]

## Status rows in reading order. The same key supplies each title and its hover help.
const ROWS: Array[StringName] = [&"health", &"guard", &"lives", &"difficulty", &"time", &"kills"]

## 角色的位置；角色本身只在這一頁看得見時才有。
var _portrait_slot: Control
var _portrait: HdPortrait
var _name_label: Label
var _identity_label: Label
var _row_titles: Dictionary[StringName, Label] = {}
var _values: Dictionary[StringName, CountUpLabel] = {}


func tab_title() -> String:
	return Labels.get_text(&"status")


func tab_tooltip() -> String:
	return Labels.get_text(&"status_help")


func _ready() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override(&"separation", 16)
	add_child(row)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 0)
	row.add_child(column)
	_name_label = UiKit.pixel("", VALUE_SIZE, UiStyle.color(&"accent"))
	column.add_child(_name_label)
	_identity_label = UiKit.caption("")
	column.add_child(_identity_label)
	for id in ROWS:
		column.add_child(_make_row(id))
	_portrait_slot = Control.new()
	_portrait_slot.custom_minimum_size = PORTRAIT_SIZE
	_portrait_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_portrait_slot)
	visibility_changed.connect(_refresh_portrait)
	_refresh_labels()


## 一列：左邊小字名稱、右邊大數字，上緣一條細線。
func _make_row(id: StringName) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(ROW_WIDTH, 0)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var title := UiKit.label("", UiKit.FS_BODY, UiStyle.color(&"muted"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(title)
	_row_titles[id] = title
	var value := CountUpLabel.new()
	value.add_theme_color_override(&"font_color", UiStyle.color(&"ink"))
	value.material = UiStyle.scan_material()
	value.mouse_filter = Control.MOUSE_FILTER_PASS
	PixelText.bind(value, VALUE_SIZE if id not in WORD_ROWS else UiKit.FS_BODY)
	row.add_child(value)
	_values[id] = value
	row.mouse_entered.connect(func() -> void: hint_changed.emit(row.tooltip_text))
	row.draw.connect(func() -> void: row.draw_line(Vector2(0, 0.5), Vector2(row.size.x, 0.5), Color(UiStyle.color(&"line"), 0.5), 1.0))
	return row


func _refresh_labels() -> void:
	_name_label.text = str(Story.speaker("rin").get("name", "凜"))
	_identity_label.text = Labels.get_text(&"status_identity")
	for id in ROWS:
		var title := _row_titles[id]
		var key := "status_" + str(id)
		title.text = Labels.get_text(StringName(key))
		(title.get_parent() as Control).tooltip_text = Labels.get_text(StringName(key + "_help"))


func page_shown(_animate: bool) -> void:
	_refresh_labels()
	_update(true)
	hint_changed.emit(current_hint())


func refresh() -> void:
	if _portrait_slot != null:
		_update(false)


## 換到別頁或背包收起來之後放掉角色與它的子視窗，再看到這一頁時重建。
func _refresh_portrait() -> void:
	if is_visible_in_tree() == (_portrait != null):
		return
	if _portrait != null:
		_portrait.queue_free()
		_portrait = null
		return
	_portrait = HdPortrait.new()
	_portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_slot.add_child(_portrait)


func current_hint() -> String:
	return Labels.get_text(&"status_overview")


func _update(from_zero: bool) -> void:
	if context == null or not context.is_valid():
		return
	var player := context.player
	var max_health := player.health.max_health
	var health := player.health.current
	_values[&"health"].add_theme_color_override(&"font_color", UiStyle.color(&"danger" if health * 3 <= max_health else &"ink"))
	_values[&"health"].count_to(health, func(v: float) -> String: return "%d/%d" % [roundi(v), max_health], from_zero)
	var guard_ratio := clampf(player.guard / maxf(1.0, player.guard_max()), 0.0, 1.0)
	var broken_text := Labels.get_text(&"status_broken")
	_values[&"guard"].count_to(guard_ratio * 100.0, func(v: float) -> String:
		return broken_text if player.is_guard_broken() else "%d%%" % roundi(v), from_zero)
	var lives := GameState.lives_left
	var limited := GameState.difficulty.has_limited_lives()
	var unlimited := Labels.get_text(&"status_unlimited")
	_values[&"lives"].count_to(maxf(0.0, lives), func(v: float) -> String:
		return ("× %d" % roundi(v)) if limited else unlimited, from_zero)
	PixelText.bind(_values[&"lives"], VALUE_SIZE if limited else UiKit.FS_BODY)  # 是字不是數字就跟其他的字一樣大
	var difficulty := GameState.difficulty.display_name_for(Story.language)
	_values[&"difficulty"].count_to(0.0, func(_v: float) -> String: return difficulty, false)
	_values[&"time"].count_to(GameState.run_time, func(v: float) -> String: return UiKit.format_time(v), from_zero)
	var finishers_format := Labels.get_text(&"status_finishers")
	_values[&"kills"].count_to(GameState.kills, func(v: float) -> String:
		return finishers_format % [roundi(v), GameState.finishers], from_zero)
