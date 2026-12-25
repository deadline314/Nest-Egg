class_name StatusPage
extends InventoryPage
## 角色狀態：凜站在中間（和「身上」那一頁同一個舞台），生命、護盾牽到她身上，其他數字放在兩邊。
## 切到此頁時數字由 0 跳動到目前的值。

const VALUE_SIZE := 24
## 數值是一串字的列，用小字才放得下。
const WORD_ROWS: Array[StringName] = [&"difficulty", &"kills"]
const LEFT := 32.0
const RIGHT := 448.0
## 每一項放在哪；牽到身上的多寫骨頭與骨頭座標。
const ROWS := {
	&"health": {"at": Vector2(LEFT, 92), "bone": &"chest", "point": Vector2(1.6, -5.0)},
	&"guard": {"at": Vector2(LEFT, 146), "bone": &"arm_front_lower", "point": Vector2(0.0, 3.0)},
	&"lives": {"at": Vector2(LEFT, 200)},
	&"difficulty": {"at": Vector2(RIGHT, 92)},
	&"time": {"at": Vector2(RIGHT, 146)},
	&"kills": {"at": Vector2(RIGHT, 200)},
}

## 角色的位置；角色本身只在這一頁看得見時才有。
var _stage: LoadoutStage
var _portrait: HdPortrait
var _lines := LoadoutLines.new()
var _name_label: Label
var _identity_label: Label
var _row_titles: Dictionary[StringName, Label] = {}
var _values: Dictionary[StringName, CountUpLabel] = {}


func full_screen() -> bool:
	return true


func tab_title() -> String:
	return Labels.get_text(&"status")


func tab_tooltip() -> String:
	return Labels.get_text(&"status_help")


func _ready() -> void:
	process_priority = 1  # 舞台先動，連線才跟得上
	add_child(_lines)
	_name_label = UiKit.label("", 16)
	_name_label.position = Vector2(LEFT, 46)
	add_child(_name_label)
	_identity_label = UiKit.caption("")
	_identity_label.position = Vector2(LEFT, 68)
	add_child(_identity_label)
	for id: StringName in ROWS:
		add_child(_make_row(id))
	visibility_changed.connect(_refresh_portrait)
	_refresh_labels()


## 一項：上面小字名稱、下面大數字。
func _make_row(id: StringName) -> Control:
	var row := VBoxContainer.new()
	row.position = ROWS[id]["at"]
	row.add_theme_constant_override(&"separation", -1)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var title := UiKit.caption("")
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
	return row


func _refresh_labels() -> void:
	_name_label.text = str(Story.speaker("rin").get("name", "凜"))
	_identity_label.text = Labels.get_text(&"status_identity")
	for id: StringName in ROWS:
		var title := _row_titles[id]
		var key := "status_" + str(id)
		title.text = Labels.get_text(StringName(key))
		(title.get_parent() as Control).tooltip_text = Labels.get_text(StringName(key + "_help"))


func page_shown(_animate: bool) -> void:
	_refresh_labels()
	_update(true)
	hint_changed.emit(current_hint())


func refresh() -> void:
	if _name_label != null:
		_update(false)


## 換到別頁或背包收起來之後放掉角色與它的子視窗，再看到這一頁時重建。
func _refresh_portrait() -> void:
	if is_visible_in_tree() == (_stage != null):
		return
	if _stage != null:
		_stage.queue_free()
		_stage = null
		_portrait = null
		return
	_stage = LoadoutStage.new()
	_stage.gun.visible = false
	add_child(_stage)
	move_child(_stage, 0)
	_portrait = _stage.portrait()
	_stage.whole(true)


func _process(_delta: float) -> void:
	if _stage == null:
		return
	for id: StringName in ROWS:
		if ROWS[id].has("bone"):
			var row := _values[id].get_parent() as Control
			var from := row.position + Vector2(_values[id].size.x + LoadoutLabel.GAP, _values[id].position.y + _values[id].size.y * 0.5)
			var to := _portrait.position + _portrait.bone_point(ROWS[id]["bone"], ROWS[id]["point"])
			_lines.put(id, PackedVector2Array([from, Vector2(maxf(from.x, 190.0), from.y), Vector2(maxf(from.x, 190.0), to.y), to]), false)


func current_hint() -> String:
	return Labels.get_text(&"status_overview")


func _update(from_zero: bool) -> void:
	if context == null or not context.is_valid():
		return
	var player := context.player
	if _portrait != null:
		_portrait.set_health_ratio(player.health.ratio())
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
