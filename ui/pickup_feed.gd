class_name PickupFeed
extends VBoxContainer
## 拾取紀錄：撿到東西時在右上角信用點下方疊一行，幾秒後淡出；同一句在顯示中再出現就刷新並計次，不洗版。
## 取代畫面中央的「取得」橫幅，戰鬥時不擋住角色與敵人；通訊出現時先讓位（計時暫停），通訊結束再回來。
## 列數固定、物件池重用，閒置時不跑 _process。

const MAX_ROWS := 4
const HOLD := 2.6
## 長一點的說明照字數多留一會兒。
const HOLD_PER_CHAR := 0.14
## 一行最寬多少（畫面像素）；更長的說明換行，不把整欄撐出畫面右邊。
const LINE_MAX := 270.0
const FADE := 0.45
const FADE_IN := 0.12

var _rows: Array[_Row] = []
var _serial := 0


class _Row extends PanelContainer:
	var label: Label
	var base_text := ""
	var repeats := 1
	var left := 0.0
	var age := 0.0
	## 加入順序；同一影格加入多行時用它分辨誰最舊。
	var serial := 0


func _init() -> void:
	name = &"PickupFeed"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 2)
	for i in MAX_ROWS:
		var row := _Row.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 每行只和文字一樣寬，靠右對齊信用點。
		row.size_flags_horizontal = Control.SIZE_SHRINK_END
		# 儀表框（NE-511）：新取得的東西是「價值」，左緣重點邊用金色；字維持一般文字色（整行金字在泛光下偏橘，像警告，NE-433）。
		var style := UiTheme.surface(UiStyle.color(&"objective"), Color(UiStyle.color(&"panel"), UiStyle.value("frame", "panel_alpha")), 4)
		style.rail_drop = 12.0
		style.margins(7, 1, 7, 1)
		row.add_theme_stylebox_override(&"panel", style)
		row.label = UiKit.label("", UiKit.FS_BODY, Palette.UI_TEXT)
		row.add_child(row.label)
		row.hide()
		add_child(row)
		_rows.append(row)
	set_process(false)


func _ready() -> void:
	PromptLayout.add_obstacle(self, prompt_obstacle_rect)


## A fresh row reserves its whole allotted slot before its first fade-in/layout.
## Empty, radio-covered and expired feeds release the space immediately.
func prompt_obstacle_rect() -> Rect2:
	if not is_visible_in_tree() or DialogueLayer.radio_visible():
		return Rect2()
	var occupied := false
	for row in _rows:
		if row.visible:
			occupied = true
			break
	if not occupied:
		return Rect2()
	return (get_viewport().get_canvas_transform().affine_inverse() * get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, size.max(get_minimum_size()))


static func _write(row: _Row, text: String) -> void:
	row.label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.label.custom_minimum_size.x = 0.0
	row.label.text = text
	if row.label.get_minimum_size().x > LINE_MAX:
		row.label.custom_minimum_size.x = LINE_MAX
		row.label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func hold_for(text: String) -> float:
	return maxf(HOLD, text.length() * HOLD_PER_CHAR)


## 加一行；顯示中已有同一句就刷新時間並顯示次數。
func push(text: String) -> void:
	text = text.strip_edges()
	if text.is_empty():
		return
	UiCue.fire(&"ui_pickup", self)
	for row in _rows:
		if row.visible and row.base_text == text:
			row.repeats += 1
			_write(row, "%s ×%d" % [text, row.repeats])
			row.left = hold_for(text)
			_serial += 1
			row.serial = _serial
			move_child(row, get_child_count() - 1)
			set_process(true)
			PromptLayout.invalidate()
			return
	var row := _free_row()
	row.base_text = text
	row.repeats = 1
	_write(row, text)
	row.left = hold_for(text)
	row.age = 0.0
	_serial += 1
	row.serial = _serial
	row.modulate.a = 1.0 if Settings.get_reduce_ui_motion() else 0.0
	row.show()
	move_child(row, get_child_count() - 1)
	set_process(true)
	PromptLayout.invalidate()


## 目前顯示中的文字（由舊到新；測試與除錯用）。
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for child in get_children():
		var row := child as _Row
		if row != null and row.visible:
			out.append(row.label.text)
	return out


## 同時顯示的行數上限跟著介面資訊量（精簡 2 行、完整 4 行，NE-510）；滿了就換掉最舊的一行。
func _free_row() -> _Row:
	var oldest: _Row = null
	var free: _Row = null
	var shown := 0
	for row in _rows:
		if not row.visible:
			if free == null:
				free = row
			continue
		shown += 1
		if oldest == null or row.serial < oldest.serial:
			oldest = row
	return free if free != null and shown < clampi(int(HudRules.value("pickup_rows")), 1, MAX_ROWS) else oldest


func _process(delta: float) -> void:
	# 通訊佔用畫面上方時先收起，計時也暫停，通訊結束後照原本剩下的時間顯示。
	visible = not DialogueLayer.radio_visible()
	if not visible:
		return
	var still_showing := false
	var reduce := Settings.get_reduce_ui_motion()
	# 畫面上同時要讀的字有上限（NE-510）：有人在講話又有互動提示時只留最新的一行，其餘提早淡出。
	var cap := clampi(int(HudRules.value("pickup_rows")), 1, MAX_ROWS)
	if TextTraffic.speaker() != 0 and PromptLayout.any_showing():
		cap = 1
	var newer := 0
	for row in _rows:
		if row.visible:
			newer = 0
			for other in _rows:
				if other.visible and other.serial > row.serial:
					newer += 1
			if newer >= cap:
				row.left = minf(row.left, FADE)
	for row in _rows:
		if not row.visible:
			continue
		row.age += delta
		row.left -= delta
		if row.left <= 0.0:
			row.hide()
			continue
		still_showing = true
		# 新的一行短暫淡入（減少動態時直接出現），最後幾分之一秒淡出。
		var fade_in := 1.0 if reduce else clampf(row.age / FADE_IN, 0.0, 1.0)
		row.modulate.a = minf(fade_in, clampf(row.left / FADE, 0.0, 1.0))
	if not still_showing:
		set_process(false)
