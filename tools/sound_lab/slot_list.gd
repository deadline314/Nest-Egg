class_name SoundLabSlotList
extends VBoxContainer
## 位置清單（NE-576）：依類別分組、搜尋、只看某種狀態。每列前面的記號是聽音紀錄（沒聽過、聽過、換過、可以、要再換），
## 後面是還沒套用的挑選或「有舊音可比」。記號改變時只更新那一列，不重排，走到一半不會跳掉；換篩選條件才重新整理。

signal slot_selected(slot_id: String)

enum Show { ALL, UNHEARD, REDO, PENDING }

const SHOW_LABELS: Dictionary[Show, String] = {Show.ALL: "全部", Show.UNHEARD: "沒聽過", Show.REDO: "要再換", Show.PENDING: "沒套用"}
const SHOW_TIPS: Dictionary[Show, String] = {
	Show.ALL: "列出每一個位置", Show.UNHEARD: "只看還沒聽過或聲音換過的位置",
	Show.REDO: "只看標成要再換的位置", Show.PENDING: "只看挑好還沒套用到遊戲的位置"}

var lab: SoundLab
var show := Show.ALL
var shown: Array[String] = []
var _domain: OptionButton
var _search: LineEdit
var _filters: Dictionary[Show, Button] = {}
var _tree: Tree
var _empty: Label
var _items: Dictionary[String, TreeItem] = {}
var _groups: Dictionary[String, TreeItem] = {}
var _signatures: Dictionary[String, String] = {}
var _silent := false


func _init(p_lab: SoundLab) -> void:
	lab = p_lab
	custom_minimum_size = Vector2(280, 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 8)


func _ready() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	_search = LineEdit.new()
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.placeholder_text = "搜尋名稱、編號"
	_search.tooltip_text = "輸入位置的名稱、編號或用途"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: fill())
	row.add_child(_search)
	_domain = OptionButton.new()
	_domain.tooltip_text = "只看某一類位置"
	_domain.fit_to_longest_item = false
	_domain.custom_minimum_size = Vector2(112, 0)
	_domain.clip_text = true
	_domain.add_item("全部類別")
	for domain: String in lab.catalog.domains.keys():
		_domain.add_item(str(lab.catalog.domains[domain]))
		_domain.set_item_metadata(_domain.item_count - 1, domain)
	_domain.item_selected.connect(func(_i: int) -> void: fill())
	row.add_child(_domain)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override(&"separation", 4)
	add_child(filters)
	var group := ButtonGroup.new()
	for kind: Show in SHOW_LABELS:
		var button := SoundLabTheme.button(SHOW_LABELS[kind], set_show.bind(kind), SHOW_TIPS[kind], SoundLabTheme.SEGMENT)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = kind == show
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override(&"font_size", SoundLabTheme.SMALL)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filters.add_child(button)
		_filters[kind] = button
	_empty = SoundLabTheme.paragraph("")
	_empty.visible = false
	add_child(_empty)
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.columns = 2
	_tree.hide_root = true
	_tree.set_column_expand(0, true)
	_tree.set_column_clip_content(0, true)
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 62)
	_tree.select_mode = Tree.SELECT_ROW
	_tree.scroll_horizontal_enabled = false
	_tree.tooltip_text = "點一個位置就播它的聲音"
	_tree.item_selected.connect(_on_item_selected)
	add_child(_tree)


func set_show(kind: Show) -> void:
	show = kind
	for key: Show in _filters:
		_filters[key].set_pressed_no_signal(key == kind)
	fill()


## 依目前的搜尋、類別與狀態重新排出清單。
func fill() -> void:
	_signatures.clear()
	var domain := str(_domain.get_item_metadata(_domain.selected)) if _domain.selected > 0 else ""
	var query := _search.text.to_lower().strip_edges()
	_silent = true
	_tree.clear()
	_items.clear()
	_groups.clear()
	shown.clear()
	var root := _tree.create_item()
	for slot: Dictionary in lab.catalog.slots_in(domain):
		var sid := str(slot["id"])
		if not _matches(slot, query) or not _in_show(sid):
			continue
		var group: TreeItem = _groups.get(slot["domain"])
		if group == null:
			group = _tree.create_item(root)
			group.set_selectable(0, false)
			group.set_selectable(1, false)
			group.set_custom_color(0, SoundLabTheme.accent())
			group.set_custom_color(1, SoundLabTheme.muted())
			group.set_custom_font_size(1, SoundLabTheme.SMALL)
			group.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
			_groups[slot["domain"]] = group
		var item := _tree.create_item(group)
		item.set_metadata(0, sid)
		item.set_text(0, str(slot["name"]))
		item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		item.set_custom_font_size(1, SoundLabTheme.SMALL)
		item.set_icon_max_width(0, SoundLabTheme.MARK_SIZE)
		_items[sid] = item
		shown.append(sid)
		_paint(sid)
	_empty.visible = shown.is_empty()
	_empty.text = _empty_text(query)
	_tree.visible = not shown.is_empty()
	_paint_counts()
	if _items.has(lab.selected_slot()):
		_items[lab.selected_slot()].select(0)
	_silent = false


func _empty_text(query: String) -> String:
	if not query.is_empty():
		return "沒有名稱符合「%s」的位置。" % query
	return {Show.UNHEARD: "每個位置都聽過了。", Show.REDO: "沒有標成要再換的位置。", Show.PENDING: "沒有等著套用的位置。"}.get(show, "沒有位置。")


func _matches(slot: Dictionary, query: String) -> bool:
	return query.is_empty() or ("%s %s %s %s" % [slot["id"], slot["name"], slot["where"], slot["target"]]).to_lower().contains(query)


func _in_show(slot_id: String) -> bool:
	match show:
		Show.UNHEARD:
			return state(slot_id) in [SoundLabReviewLog.State.NEW, SoundLabReviewLog.State.CHANGED]
		Show.REDO:
			return state(slot_id) == SoundLabReviewLog.State.REDO
		Show.PENDING:
			return is_pending(slot_id)
	return true


func state(slot_id: String) -> SoundLabReviewLog.State:
	# 沒有紀錄的不必算指紋：開啟時只讀有紀錄的檔案。
	if not lab.review.has_entry(slot_id):
		return SoundLabReviewLog.State.NEW
	return lab.review.state(slot_id, signature(slot_id))


## 這個位置現在的聲音指紋（整理清單時算一次，之後重用）。
func signature(slot_id: String) -> String:
	if not _signatures.has(slot_id):
		_signatures[slot_id] = lab.sound_signature(slot_id)
	return _signatures[slot_id]


## 挑好的素材和遊戲裡的不同，而且沒勾手動放入。
func is_pending(slot_id: String) -> bool:
	var planned := lab.doc.planned(slot_id)
	return not planned.is_empty() and not lab.doc.is_manual(slot_id) and Array(planned) != (lab.catalog.slot(slot_id).get("current", []) as Array)


## 聽音紀錄或挑選改變後，只更新這一列與數字。
func update_slot(slot_id: String) -> void:
	_signatures.erase(slot_id)
	_paint(slot_id)
	_paint_counts()


func _paint(slot_id: String) -> void:
	var item: TreeItem = _items.get(slot_id)
	if item == null:
		return
	var current := state(slot_id)
	var icon: SoundLabTheme.Mark = {
		SoundLabReviewLog.State.NEW: SoundLabTheme.Mark.NEW, SoundLabReviewLog.State.CHANGED: SoundLabTheme.Mark.CHANGED,
		SoundLabReviewLog.State.HEARD: SoundLabTheme.Mark.HEARD, SoundLabReviewLog.State.OK: SoundLabTheme.Mark.OK,
		SoundLabReviewLog.State.REDO: SoundLabTheme.Mark.REDO}[current]
	var word: String = {
		SoundLabReviewLog.State.NEW: "沒聽過", SoundLabReviewLog.State.CHANGED: "換過了，要再聽", SoundLabReviewLog.State.HEARD: "聽過，還沒標記",
		SoundLabReviewLog.State.OK: "可以", SoundLabReviewLog.State.REDO: "要再換"}[current]
	item.set_icon(0, SoundLabTheme.mark(icon))
	var slot := lab.catalog.slot(slot_id)
	var pending := is_pending(slot_id)
	var note := lab.review.note(slot_id)
	item.set_tooltip_text(0, "%s　%s\n%s%s" % [slot_id, word, slot["where"], "\n備註：" + note if not note.is_empty() else ""])
	item.set_text(1, "沒套用" if pending else ("有舊音" if lab.old_sounds.has(str(slot["target"])) else ""))
	item.set_custom_color(1, UiStyle.color(&"objective") if pending else SoundLabTheme.muted())
	item.set_tooltip_text(1, "挑好的素材還沒套用到遊戲" if pending else ("可以和換掉之前的聲音比" if not item.get_text(1).is_empty() else ""))


func _paint_counts() -> void:
	var counts := {Show.UNHEARD: 0, Show.REDO: 0, Show.PENDING: 0}
	var heard: Dictionary = {}
	var total: Dictionary = {}
	for slot: Dictionary in lab.catalog.slots:
		var sid := str(slot["id"])
		var current := state(sid)
		var fresh := current in [SoundLabReviewLog.State.NEW, SoundLabReviewLog.State.CHANGED]
		counts[Show.UNHEARD] += 1 if fresh else 0
		counts[Show.REDO] += 1 if current == SoundLabReviewLog.State.REDO else 0
		counts[Show.PENDING] += 1 if is_pending(sid) else 0
		total[slot["domain"]] = int(total.get(slot["domain"], 0)) + 1
		heard[slot["domain"]] = int(heard.get(slot["domain"], 0)) + (0 if fresh else 1)
	for kind: Show in counts:
		_filters[kind].text = "%s %d" % [SHOW_LABELS[kind], counts[kind]]
	for domain: String in _groups:
		_groups[domain].set_text(0, str(lab.catalog.domains[domain]))
		_groups[domain].set_text(1, "%d／%d" % [heard[domain], total[domain]])
		_groups[domain].set_tooltip_text(1, "聽過的位置數")


func row_text(slot_id: String) -> String:
	var item: TreeItem = _items.get(slot_id)
	return "%s %s" % [item.get_text(0), item.get_text(1)] if item != null else ""


## 選到某個位置（不送出訊號）；收合的類別會打開。
func reveal(slot_id: String) -> void:
	var item: TreeItem = _items.get(slot_id)
	if item == null:
		return
	_silent = true
	item.get_parent().collapsed = false
	item.select(0)
	_silent = false
	_scroll_to.call_deferred(slot_id)


## 等清單排好版再捲；已經看得到就不捲，清單才不會每按一次就跳動。
func _scroll_to(slot_id: String) -> void:
	var item: TreeItem = _items.get(slot_id)
	if item == null or _tree.size.y <= 0.0:
		return
	var row := _tree.get_item_area_rect(item)
	var top := row.position.y - _tree.get_scroll().y
	if top < 0.0 or top + row.size.y > _tree.size.y:
		_tree.scroll_to_item(item)


## 往上或往下一個；沒有選中時從頭開始，到底就停住。回傳要切過去的位置，沒有就是空字串。
func neighbour(step: int) -> String:
	if shown.is_empty():
		return ""
	var at := shown.find(lab.selected_slot())
	if at < 0:
		return shown[0]
	var next := clampi(at + step, 0, shown.size() - 1)
	return shown[next] if next != at else ""


func focus_search() -> void:
	_search.grab_focus()
	_search.select_all()


func _on_item_selected() -> void:
	var item := _tree.get_selected()
	if _silent or item == null or item.get_metadata(0) == null:
		return
	slot_selected.emit(str(item.get_metadata(0)))
