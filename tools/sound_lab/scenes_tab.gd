class_name SoundLabScenesTab
extends SoundLabRatioSplit
## 實驗室分頁：情境清單。列出所有畫面情境（依類別分組），點一個就在右側的畫面舞台執行，
## 顯示它做了什麼、對應哪些聲音位置、上次實際響了哪些音效。

var lab: SoundLab
var _group: OptionButton
var _search: LineEdit
var _list: ItemList
var _title: Label
var _tip: Label
var _slots: ItemList
var _shown: Array[String] = []
var _selected := ""


func _init(p_lab: SoundLab) -> void:
	lab = p_lab


func _ready() -> void:
	super()
	setup(lab.layout, "scene_list_column", 0.38, "拖動調整清單的寬度")
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(280, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	var row := HBoxContainer.new()
	left.add_child(row)
	_search = LineEdit.new()
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.placeholder_text = "搜尋情境"
	_search.tooltip_text = "輸入情境的名稱或說明"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	row.add_child(_search)
	_group = OptionButton.new()
	_group.tooltip_text = "只看某一類情境"
	_group.add_item("全部類別")
	for group: String in StageScenes.shared().groups().keys():
		_group.add_item(group)
		_group.set_item_metadata(_group.item_count - 1, group)
		_group.set_item_tooltip(_group.item_count - 1, str(StageScenes.shared().groups()[group]))
	_group.item_selected.connect(func(_i: int) -> void: _fill())
	row.add_child(_group)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.tooltip_text = "雙擊在畫面裡演一次"
	_list.item_selected.connect(_on_selected)
	_list.item_activated.connect(func(_i: int) -> void: play_selected())
	left.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size = Vector2(380, 0)
	add_child(right)
	_title = SoundLabTheme.heading("")
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.mouse_filter = Control.MOUSE_FILTER_STOP
	right.add_child(_title)
	_tip = SoundLabTheme.paragraph("")
	right.add_child(_tip)
	var play := SoundLabTheme.button("▶ 演一次", play_selected, "在右邊的畫面演這個情境", SoundLabTheme.PRIMARY)
	play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	right.add_child(play)
	right.add_child(SoundLabTheme.rule())
	right.add_child(SoundLabTheme.section("會響的位置"))
	_slots = ItemList.new()
	_slots.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slots.tooltip_text = "雙擊打開這個位置"
	_slots.item_activated.connect(_on_slot_activated)
	right.add_child(_slots)
	_fill()
	if not _shown.is_empty():
		select_scene(_shown[0])


func _fill() -> void:
	var scenes := StageScenes.shared()
	var group := ""
	if _group.selected > 0:
		group = str(_group.get_item_metadata(_group.selected))
	var query := _search.text.strip_edges().to_lower()
	_list.clear()
	_shown.clear()
	for id: String in scenes.ids():
		var scene := scenes.scene(id)
		if not group.is_empty() and str(scene.get("group", "")) != group:
			continue
		if not query.is_empty() and not (str(scene.get("name", "")) + str(scene.get("tip", "")) + id).to_lower().contains(query):
			continue
		_list.add_item("%s　%s" % [scene.get("group", ""), scene.get("name", id)])
		_shown.append(id)
	if not _selected.is_empty() and _shown.has(_selected):
		_list.select(_shown.find(_selected))


func select_scene(scene_id: String) -> void:
	_selected = scene_id
	var scenes := StageScenes.shared()
	var scene := scenes.scene(scene_id)
	_title.text = str(scene.get("name", scene_id))
	_tip.text = str(scene.get("tip", ""))
	_title.tooltip_text = "%s %s" % [scene.get("action", ""), JSON.stringify(scene.get("params", {}))]
	_slots.clear()
	for slot_id in scenes.slots_for_scene(scene_id):
		var slot := lab.catalog.slot(slot_id)
		_slots.add_item("%s　%s" % [slot_id, slot.get("name", "")])
		_slots.set_item_metadata(_slots.item_count - 1, slot_id)
	if _shown.has(scene_id):
		_list.select(_shown.find(scene_id))


func selected_scene() -> String:
	return _selected


func _on_selected(index: int) -> void:
	if index >= 0 and index < _shown.size():
		select_scene(_shown[index])


func play_selected() -> void:
	if _selected.is_empty():
		lab.notify("先選一個情境。")
		return
	if lab.dock == null:
		lab.notify("畫面沒有開啟。")
		return
	await lab.dock.play_scene(_selected)


func _on_slot_activated(index: int) -> void:
	var slot_id := str(_slots.get_item_metadata(index))
	lab.tabs.current_tab = lab.tabs.get_tab_idx_from_control(lab.slots_tab)
	lab.slots_tab.select_slot(slot_id)
