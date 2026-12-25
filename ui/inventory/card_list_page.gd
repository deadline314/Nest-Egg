@abstract
class_name CardListPage
extends InventoryPage
## 「左邊是選到的那一項、右邊一排名字」的分頁基底（消耗品、劇情道具、買補給、典當共用），和武器靠近看那一層同一種排法。
## 子類別只需提供項目資料（_build_entries）與確認時的動作（_activate_entry）。
## 方向鍵上下選擇、Enter／左鍵執行；滑鼠移到那一列即選取；項目多時清單自動捲動。

const LIST_WIDTH := 226.0
const GAP := 20

var _entries: Array[InventoryEntry] = []
var _selected := 0
var _cards: Array[ItemCard] = []
var _columns: HBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _detail: DetailPanel


func _ready() -> void:
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override(&"separation", GAP)
	_columns.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_columns)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 0)
	_scroll.add_child(_list)
	_detail = DetailPanel.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.scroll_needed_changed.connect(func() -> void: legend_changed.emit())
	_columns.add_child(_detail)
	_scroll.custom_minimum_size.x = LIST_WIDTH
	_columns.add_child(_scroll)


## 這一頁沒有任何項目時顯示的文字。
func _empty_text() -> String:
	return "這裡還沒有東西。"


@abstract func _build_entries() -> Array[InventoryEntry]


## 確認某項目。回傳 true 代表資料有變動（會重新整理並讓該卡片閃一下）。
func _activate_entry(_index: int) -> bool:
	return false


## 選取項目改變時（含第一次）。previous = -1 代表之前沒有選取。
func _on_selection_changed(_previous: int, _current: int) -> void:
	pass


## 開啟背包時預設選取哪一個。
func _initial_selection() -> int:
	return 0


func page_shown(animate: bool) -> void:
	_entries = _build_entries()
	_selected = clampi(_initial_selection(), 0, maxi(0, _entries.size() - 1))
	_rebuild_cards()
	_apply_selection(-1, animate)


func page_hidden() -> void:
	_on_selection_changed(_selected, -1)


func refresh() -> void:
	if _list == null:
		return
	_entries = _build_entries()
	_selected = clampi(_selected, 0, maxi(0, _entries.size() - 1))
	_rebuild_cards()
	_apply_selection(_selected, false)


func navigate(direction: Vector2i) -> void:
	if _entries.size() <= 1 or direction.y == 0:
		return
	_select(posmod(_selected + direction.y, _entries.size()))


func activate() -> void:
	if _entries.is_empty():
		return
	_run_action(_selected)


## 按鍵列的確認動詞（「改裝（¥120）」→「改裝」，價格已在那一列）；不能做時變暗，沒有動作時不顯示。
func confirm_item() -> Variant:
	var entry: InventoryEntry = _entries[_selected] if _selected >= 0 and _selected < _entries.size() else null
	if entry == null or entry.action_label.is_empty():
		return ""
	var verb := entry.action_label
	for mark in ["（", " ("]:
		var cut := verb.find(mark)
		if cut > 0:
			verb = verb.substr(0, cut)
	return ("" if entry.action_enabled else KeyLegend.DIM_MARK) + "{ui_accept} " + verb.strip_edges()


func selected_control() -> Control:
	return _cards[_selected] if _selected < _cards.size() else null


func legend_extra() -> String:
	return _detail.scroll_legend() if _detail != null else ""


func current_hint() -> String:
	if _selected >= _entries.size():
		return ""
	var entry := _entries[_selected]
	var text := entry.action_hint if not entry.action_enabled and not entry.action_hint.is_empty() else entry.hint
	# 上面已經寫了的句子，底部不再寫一次（同一件資訊只出現一次）。
	return "" if _shown_in_detail(entry, text) else text


static func _shown_in_detail(entry: InventoryEntry, text: String) -> bool:
	var key := _squash(text)
	if key.is_empty() or key == _squash(entry.detail_body):
		return true
	for line in entry.detail_stats:
		if key == _squash(line):
			return true
	return false


static func _squash(text: String) -> String:
	return text.replace(" ", "").replace("\u3000", "").replace("\t", "").strip_edges()


func _select(index: int) -> void:
	if index == _selected or index < 0 or index >= _entries.size():
		return
	var previous := _selected
	_selected = index
	UiCue.fire(&"ui_cursor")
	_apply_selection(previous, true)


func _run_action(index: int) -> void:
	if index < 0 or index >= _entries.size():
		return
	if _activate_entry(index):
		var flashed := index
		refresh()
		if flashed < _cards.size():
			_cards[flashed].flash()


func _rebuild_cards() -> void:
	# 數量沒變就原地更新卡片，避免重建節點。
	if _cards.size() != _entries.size():
		for card in _cards:
			card.queue_free()
		_cards.clear()
		for i in _entries.size():
			var card := ItemCard.new()
			card.hovered.connect(func(c: ItemCard) -> void: _select(c.index))
			card.activated.connect(func(c: ItemCard) -> void:
				_select(c.index)
				_run_action(c.index))
			_list.add_child(card)
			_cards.append(card)
	for i in _entries.size():
		_cards[i].setup(_entries[i], i)


func _apply_selection(previous: int, animate: bool) -> void:
	for i in _cards.size():
		_cards[i].selected = i == _selected
	var entry: InventoryEntry = _entries[_selected] if _selected < _entries.size() else null
	_detail.show_entry(entry, _empty_text(), animate)
	if _selected < _cards.size():
		_scroll.ensure_control_visible.call_deferred(_cards[_selected])
	if previous != _selected or previous < 0:
		_on_selection_changed(previous, _selected)
	hint_changed.emit(current_hint())
	legend_changed.emit()  # 確認的動詞跟著選中的項目
