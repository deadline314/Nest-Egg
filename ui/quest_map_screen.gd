class_name QuestMapScreen
extends Control
## 任務與地圖共用單一覆蓋畫面；返回路徑保存頁面與焦點。
## 版面（design/18-quest-map-ux/VISUAL_RESEARCH.md 範本 A＋B）：模糊壓暗的遊戲畫面當底，
## 頁首一條分頁列（兩側標切換鍵）、頁尾一條按鍵提示列；任務頁左清單右細節，地圖頁左資訊右地圖。

signal closed
const LIST_WIDTH := 200.0
const INFO_WIDTH := 116.0
const LEGEND_UNFOUND_ALPHA := 0.38
## 篩選標籤的名稱本身就是說明，不另配一句「顯示進行中的任務。」。
const FILTERS := {
	"active": [["進行中", "進行中", "Active"]],
	"completed": [["已完成", "完了", "Done"]],
	"all": [["全部", "すべて", "All"]],
	"main": [["主線", "メイン", "Main"]],
	"side": [["支線", "サブ", "Side"]],
}
const PAGES := ["quests", "region", "world"]
const PAGE_NAMES := {"quests": ["任務", "クエスト", "Quests"], "region": ["區域地圖", "エリアの地図", "Area map"], "world": ["世界地圖", "全体の地図", "World map"]}
const PAGE_TIPS := {
	"quests": ["查看任務步驟與釘選目標。", "クエストの手順を見て、目標をピン留めします。", "See the steps of a quest and pin one."],
	"region": ["查看目前區域及已探索的地點。", "このエリアと、行った場所を見ます。", "See this area and the places you've been."],
	"world": ["查看區域之間的通路。", "エリアのつながりを見ます。", "See how the areas connect."],
}
const LEGEND := [
	["player", ["你的位置", "現在地", "You"], ["你在這裡。", "あなたはここにいます。", "You're here."]],
	["goal", ["追蹤目標", "今の目標", "Goal"], ["現在要去這裡。", "次に行く所です。", "This is where to go next."]],
	["exit", ["出入口", "出入口", "Exit"], ["從出入口前往其他區域。", "ここから別のエリアへ行けます。", "This leads to another area."]],
	["checkpoint", ["復原點", "チェックポイント", "Checkpoint"], ["實心的是你備份過的地方。", "塗ってある所は、バックアップした場所です。", "The filled ones are where you've backed up."]],
	["shop", ["商店", "店", "Shop"], ["在商店查看補給與服務。", "店で補給品とサービスを見られます。", "See supplies and services at the shop."]],
	["pickup", ["拾取點", "拾える物", "Pickup"], ["可以拾取的物品。", "拾える物です。", "Items you can pick up."]],
	["gate", ["閘門", "ゲート", "Gate"], ["選取閘門，查看開啟方法。", "ゲートを選ぶと、開け方が見られます。", "Pick a gate to see how to open it."]],
]
static var WORLD_LEGEND := [
	["player", "▲", QuestMapCanvas.COLORS["player"], ["你的位置", "現在地", "You"]],
	["goal", "◎", QuestMapCanvas.COLORS["goal"], ["追蹤目標", "今の目標", "Goal"]],
	["open", "━", QuestMapCanvas.WORLD_OPEN, ["過得去", "通れる", "Open"]],
	["blocked", "┉", QuestMapCanvas.WORLD_BLOCKED, ["過不去", "通れない", "Closed"]],
	["unknown", "…", QuestMapCanvas.WORLD_UNKNOWN, ["還不知道", "まだわからない", "Not known yet"]],
	["booth", "◆", QuestMapCanvas.COLORS["goal"], ["電話亭", "電話ボックス", "Phone booth"]],
]
const SOURCE_MAP_COPY := {
	"zh": {"center": "回到來源", "marker": "文件來源", "hint": "你在這裡拿到這份文件。", "zoom": "放大那附近的地圖。"},
	"ja": {"center": "手に入れた場所に戻る", "marker": "入手先", "hint": "この書類はここで手に入れました。", "zoom": "その辺りの地図を大きくします。"},
	"en": {"center": "Back to where you found it", "marker": "Found here", "hint": "This is where you found this paper.", "zoom": "Zoom in around here."},
}

var catalog: QuestCatalog
var maps: QuestMapIndex
var state: QuestMapState
var chapter := ""
var player_path := ""
var player_position := Vector2.ZERO
var world: Dictionary = {}
var start_page := "quests"
var reference_location: Dictionary = {}
var reference_label := ""
var _page := ""
var _kind := "all"
var _completed := false
var _selected := ""
var _display_language := ""
var _map_path := ""
var _hidden_marker_kinds: Dictionary[String, bool] = {}
## 區域地圖的圖例按鈕（種類 → 按鈕），找到那種標記之前先變暗。
var _legend_rows: Dictionary[String, Button] = {}
var _history: Array[Dictionary] = []
var _body: Control
var _footer: HBoxContainer
var _status: Label
## 世界地圖的圖例：只留這張圖上找得到的。
var _world_legend_rows: Dictionary[String, Button] = {}
var _canvas: QuestMapCanvas
var _pan_button: Button
var _list: VBoxContainer
var _details: VBoxContainer
## 任務細節的操作（釘選、前往地圖）固定在細節下方，不跟著內文捲走或被裁掉一半。
var _actions: HFlowContainer
## 獎勵接在目標清單後面；內文比畫面長時，捲動提示會告訴玩家下面還有內容。
var _reward: Label
var _detail_scroll: ScrollContainer
## 細節較長時，操作列尾端說明怎麼往下讀（手把聚焦在按鈕上，內文本身沒有焦點）。
var _scroll_note: HBoxContainer
var _scroll_keys: Control
var _details_overflow := false
var _detail_head: VBoxContainer
var _area_info: VBoxContainer
var _world_focus_pending := false
var _title: Label
var _area_caption: Label
var _tabs: HBoxContainer
var _buttons: Array[Button] = []


static func for_level(level: Level) -> QuestMapScreen:
	if not is_instance_valid(level) or not is_instance_valid(level.player) \
			or not is_instance_valid(level.hud) or level.hud.quest_guidance == null:
		return null
	var guidance := level.hud.quest_guidance
	var screen := QuestMapScreen.new()
	screen.catalog = guidance.catalog
	screen.maps = guidance.maps
	screen.state = guidance.state
	screen.chapter = String(level.data.chapter)
	screen.player_path = level.data.resource_path
	screen.player_position = level.player.global_position
	screen.world = WorldState.capture(level.get_tree())
	return screen


func _ready() -> void:
	_display_language = Story.language
	# 本頁底部已有聚焦說明，疊在暫停頁裡時不讓暫停頁的說明列重複顯示。
	add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	UiKit.fill_parent(self)
	theme = UiKit.theme()
	# 模糊壓暗的遊戲畫面：背景 HUD 讀不出字，不會在分頁列後面透出。
	var shade := SceneBackdrop.new()
	add_child(shade)
	UiFx.dress(self, shade)
	var layout := VBoxContainer.new()
	UiKit.fill_parent(layout)
	layout.offset_left = 16
	layout.offset_top = 6
	layout.offset_right = -16
	layout.offset_bottom = -5
	layout.add_theme_constant_override(&"separation", 5)
	add_child(layout)
	layout.add_child(_build_header())
	layout.add_child(FlatStyle.rule())
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(_body)
	layout.add_child(FlatStyle.rule())
	layout.add_child(_build_footer())
	_map_path = str(reference_location.get("level", player_path))
	InputBindings.bindings_changed.connect(_refresh_prompts)
	show_page(start_page, false)


func _process(_delta: float) -> void:
	if _display_language == Story.language:
		return
	_display_language = Story.language
	_area_caption.text = _area_name(player_path)
	var owner := get_viewport().gui_get_focus_owner()
	var owned_focus := owner != null and is_ancestor_of(owner)
	var focus_key := _focus_text() if owned_focus else ""
	var scroll := _detail_scroll.scroll_vertical if is_instance_valid(_detail_scroll) else 0
	var map_zoom := _canvas.zoom if is_instance_valid(_canvas) else QuestMapCanvas.AUTO_ZOOM
	_refresh_footer()
	_build(owned_focus, map_zoom, _canvas.pan_center if is_instance_valid(_canvas) else Vector2.INF)
	if owned_focus:
		_restore_focus.call_deferred(focus_key)
	if is_instance_valid(_detail_scroll):
		_detail_scroll.set_deferred(&"scroll_vertical", scroll)


func _exit_tree() -> void:
	if InputBindings.bindings_changed.is_connected(_refresh_prompts):
		InputBindings.bindings_changed.disconnect(_refresh_prompts)


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 20
	_title = UiKit.caption("", UiStyle.color(&"accent"))
	_title.custom_minimum_size.x = 150
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_title)
	_tabs = HBoxContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override(&"separation", 8)
	header.add_child(_tabs)
	_area_caption = UiKit.caption(_area_name(player_path), UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
	_area_caption.custom_minimum_size.x = 150
	_area_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_area_caption)
	return header


func _build_footer() -> Control:
	_footer = HBoxContainer.new()
	_footer.custom_minimum_size.y = 14
	_footer.add_theme_constant_override(&"separation", 10)
	_status = UiKit.caption("")
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_footer.add_child(_status)
	_refresh_footer()
	return _footer


func _refresh_footer() -> void:
	for index in range(_footer.get_child_count() - 1, 0, -1):
		var prompt := _footer.get_child(index)
		_footer.remove_child(prompt)
		prompt.queue_free()
	# 說明超出時，「捲動說明」和其他按鍵提示放在同一列。
	_scroll_note = FlatStyle.prompt(&"", _text(["捲動說明", "説明をスクロール", "Scroll details"]), Callable(),
		_text(["往下還有。", "下に続きがあります。", "There's more below."]))
	_scroll_keys = FlatStyle.keycap(_scroll_key_text())
	_scroll_note.add_child(_scroll_keys)
	_scroll_note.move_child(_scroll_keys, 0)
	_scroll_note.visible = _details_overflow and _page == "quests"
	_footer.add_child(_scroll_note)
	_footer.add_child(FlatStyle.prompt(&"ui_accept", _text(["選擇", "選択", "Select"]), Callable(),
		_text(["確認目前選取的項目。", "選んだ項目を決定します。", "Choose the selected item."])))
	_footer.add_child(FlatStyle.prompt(&"ui_cancel", _text(["返回", "戻る", "Back"]), go_back,
		_text(["返回上一層畫面。", "前の画面に戻ります。", "Go back to the last screen."])))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		if is_instance_valid(_pan_button) and _pan_button.button_pressed:
			_pan_button.set_pressed_no_signal(false)
			_update_pan_hint()
		else:
			go_back()
		get_viewport().set_input_as_handled()
	elif reference_location.is_empty() and (event.is_action_pressed(&"inventory_next_tab") or event.is_action_pressed(&"inventory_prev_tab")):
		var offset := 1 if event.is_action_pressed(&"inventory_next_tab") else -1
		show_page(PAGES[posmod(PAGES.find(_page) + offset, PAGES.size())])
		get_viewport().set_input_as_handled()
	elif _page == "quests" and is_instance_valid(_detail_scroll):
		# 任務細節沒有可聚焦的內文；右搖桿與 PageUp／PageDown 直接捲動它，焦點留在原本的按鈕上。
		var direction := 1 if event.is_action_pressed(&"aim_down") or event.is_action_pressed(&"ui_page_down") else -1 if event.is_action_pressed(&"aim_up") or event.is_action_pressed(&"ui_page_up") else 0
		if direction != 0 and ScrollCue.step(_detail_scroll, direction):
			get_viewport().set_input_as_handled()


func show_page(page: String, remember := true) -> void:
	if _page == page:
		return
	if remember and not _page.is_empty():
		for index in range(_history.size() - 1, -1, -1):
			if _history[index]["page"] == page:
				_history.resize(index + 1)
				go_back()
				return
		_remember_page()
	_page = page
	_build()


func go_back() -> void:
	if not _history.is_empty():
		var previous: Dictionary = _history.pop_back()
		_page = previous["page"]
		_map_path = previous["map_path"]
		_selected = previous["selected"]
		_build(true, previous["map_zoom"], previous["pan_center"])
		_restore_focus.call_deferred(str(previous["focus_text"]))
	else:
		closed.emit()
		queue_free()


func _remember_page() -> void:
	_history.append({"page": _page, "map_path": _map_path, "selected": _selected, "focus_text": _focus_text(),
		"map_zoom": _canvas.zoom if is_instance_valid(_canvas) else QuestMapCanvas.AUTO_ZOOM,
		"pan_center": _canvas.pan_center if is_instance_valid(_canvas) else Vector2.INF})


func _build(focus_first := true, map_zoom := QuestMapCanvas.AUTO_ZOOM, pan_center := Vector2.INF) -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_canvas = null
	_pan_button = null
	_details = null
	_actions = null
	_reward = null
	_detail_scroll = null
	_details_overflow = false  # 新的說明區塊超出時會再通知
	if is_instance_valid(_scroll_note):
		_scroll_note.visible = false
	_detail_head = null
	# 目前是哪一頁由中間亮起的分頁表示，標頭不再重複頁名（同一件資訊只出現一次）。
	_title.text = _text(["導覽終端", "ナビ端末", "Navigation"])
	# 地圖頁的側欄與世界地圖節點已寫出所在區域，右上角只在任務頁顯示。
	_area_caption.visible = _page == "quests"
	_build_tabs()
	if _page == "quests":
		_build_quests()
	else:
		_build_map(map_zoom, pan_center)
	_bind_hints(self)
	_world_focus_pending = focus_first and _page == "world"
	if focus_first and _page != "world" and not _buttons.is_empty():
		_focus_first.call_deferred()


func _build_tabs() -> void:
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	if not reference_location.is_empty():
		var label := UiKit.caption(reference_label, UiStyle.color(&"ink"), HORIZONTAL_ALIGNMENT_CENTER)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.add_child(label)
		return
	var prev := FlatStyle.keycap(InputBindings.primary_label(&"inventory_prev_tab"))
	prev.set_meta(&"prompt_action", &"inventory_prev_tab")
	_tabs.add_child(prev)
	for page: String in PAGES:
		var tab := UiKit.button(_text(PAGE_NAMES[page]), show_page.bind(page), _text(PAGE_TIPS[page]))
		tab.set_meta(&"nav_key", "page:" + page)
		FlatStyle.tab(tab, page == _page)
		_tabs.add_child(tab)
	var next := FlatStyle.keycap(InputBindings.primary_label(&"inventory_next_tab"))
	next.set_meta(&"prompt_action", &"inventory_next_tab")
	_tabs.add_child(next)


# ---------------------------------------------------------------------------
# 任務頁
# ---------------------------------------------------------------------------

func _build_quests() -> void:
	var columns := HBoxContainer.new()
	UiKit.fill_parent(columns)
	columns.add_theme_constant_override(&"separation", 14)
	_body.add_child(columns)
	columns.add_child(_build_list_column())
	var divider := ColorRect.new()
	divider.color = Color(UiStyle.color(&"line"), 0.6)
	divider.custom_minimum_size.x = 1
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(divider)
	columns.add_child(_build_detail_column())
	var quests := catalog.list_for(chapter, _kind, _completed, GameState.world_flags)
	if quests.is_empty():
		var empty_text := _text(["還沒有完成的任務。", "まだ終わったクエストはありません。", "You haven't finished any quests yet."]) if _completed \
			else _text(["現在沒有任務。", "今はクエストがありません。", "You don't have any quests right now."])
		var onward := {} if _completed or _kind == "side" else state.target(catalog, chapter, GameState.world_flags, maps)
		if not onward.is_empty():
			empty_text = "◎ " + QuestCatalog.display_text(onward, "title")
		_wrapped(_list, empty_text, UiStyle.color(&"muted"))
		_wrapped(_details, _text(["查看這一區的地圖。", "このエリアの地図を見ます。", "View the map of this area."]))
		_status.text = ""
		return
	if not quests.any(func(q: Dictionary) -> bool: return q["id"] == _selected):
		_selected = quests[0]["id"]
	var group := ""
	for quest in quests:
		if _kind == "all" and quest["kind"] != group:
			group = quest["kind"]
			_list.add_child(FlatStyle.section(_text(FILTERS["main" if group == "main" else "side"][0])))
		_list.add_child(_quest_row(quest))
	_select(_selected)


func _build_list_column() -> Control:
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = LIST_WIDTH
	left.add_theme_constant_override(&"separation", 6)
	# 狀態（進行中／已完成）與種類（全部／主線／支線）各是一組；放不下時整組換行，不把一顆按鈕單獨擠到下一行。
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override(&"h_separation", 8)
	filters.add_theme_constant_override(&"v_separation", 2)
	left.add_child(filters)
	var counts := _counts()
	var group: HBoxContainer = null
	for key: String in FILTERS:
		var entry: Array = FILTERS[key]
		if group == null or key == "all":
			group = HBoxContainer.new()
			group.add_theme_constant_override(&"separation", 2)
			filters.add_child(group)
		var on := (_completed if key == "completed" else not _completed if key == "active" else _kind == key)
		var text := _text(entry[0])
		if key in ["active", "completed"]:
			text = "%s %d" % [text, counts[key]]
		var button := UiKit.button(text, _filter.bind(key), "")
		button.focus_entered.connect(func() -> void: _status.text = "")
		button.toggle_mode = true
		button.button_pressed = on
		FlatStyle.chip(button, on)
		button.set_meta(&"nav_key", "filter:" + key)
		group.add_child(button)
		_buttons.append(button)
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus = true
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 2)
	list_scroll.add_child(_list)
	ScrollCue.attach(list_scroll)
	return left


func _build_detail_column() -> Control:
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 4)
	_detail_head = VBoxContainer.new()
	_detail_head.add_theme_constant_override(&"separation", 1)
	right.add_child(_detail_head)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.follow_focus = true
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(detail_scroll)
	_detail_scroll = detail_scroll
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override(&"separation", 3)
	detail_scroll.add_child(_details)
	ScrollCue.attach(detail_scroll).overflow_changed.connect(_on_details_overflow)
	_actions = HFlowContainer.new()
	_actions.add_theme_constant_override(&"h_separation", 4)
	_actions.add_theme_constant_override(&"v_separation", 3)
	right.add_child(_actions)
	return right


## 清單列：一行標題、下方小字寫地點與進度；追蹤中的任務另標洋紅小字。
func _quest_row(quest: Dictionary) -> Button:
	var status := QuestCatalog.status(quest, GameState.world_flags)
	var symbol := "✓" if status == "completed" else "▣" if status == "blocked" else "◆" if quest["kind"] == "main" else "◇"
	var localized_title := QuestCatalog.display_text(quest, "title")
	var tooltip := _text(["查看%s的步驟與地點。", "「%s」の手順と行き先を見ます。", "See the steps and places for “%s”."]) % localized_title
	var button := UiKit.button("%s %s" % [symbol, localized_title], _select.bind(quest["id"], true), tooltip)
	FlatStyle.row(button, quest["id"] == _selected)
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size.y = UiKit.scaled_size(UiKit.FS_BODY) + FlatStyle.row_caption_space() + 6
	button.set_meta(&"quest_id", quest["id"])
	button.set_meta(&"nav_key", "quest:" + str(quest["id"]))
	var meta := UiKit.caption(_progress_text(quest))
	button.add_child(meta)
	# 小字貼在列的下緣，文字放大時跟著列高往下移，不壓到標題。
	var place_meta := func() -> void: meta.position = Vector2(14, button.size.y - meta.get_minimum_size().y - 2)
	button.resized.connect(place_meta)
	meta.resized.connect(place_meta)
	if state.pinned_id == quest["id"] and status != "completed":
		var pinned := UiKit.caption(_text(["追蹤中", "追跡中", "Tracking"]), UiStyle.color(&"accent"), HORIZONTAL_ALIGNMENT_RIGHT)
		button.add_child(pinned)
		pinned.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
		pinned.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		pinned.grow_vertical = Control.GROW_DIRECTION_BEGIN
		pinned.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		pinned.offset_left -= 6
		pinned.offset_right -= 6
		pinned.offset_top -= 2
		pinned.offset_bottom -= 2
	FlatStyle.follow_row_focus(button)
	_buttons.append(button)
	return button


func _progress_text(quest: Dictionary) -> String:
	var steps: Array = quest["steps"]
	var done := 0
	for step: Dictionary in steps:
		if QuestCatalog.flag_set(GameState.world_flags, str(step["complete_flag"])):
			done += 1
	var step := QuestCatalog.current_step(quest, GameState.world_flags)
	if step.is_empty() and not steps.is_empty():
		step = steps.back()
	return "%s　%d／%d" % [_area_name(str(step.get("location", {}).get("level", ""))), done, steps.size()]


func _counts() -> Dictionary:
	return {"active": catalog.list_for(chapter, "all", false, GameState.world_flags).size(), "completed": catalog.list_for(chapter, "all", true, GameState.world_flags).size()}


func _filter(value: String) -> void:
	if value in ["active", "completed"]:
		_completed = value == "completed"
	else:
		_kind = value
	_selected = ""
	_build()
	_restore_focus.call_deferred("filter:" + value)


func _select(id: String, focus_details := false) -> void:
	_selected = id
	_reward = null
	for box: Control in [_detail_head, _details, _actions]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for row in _list.get_children():
		if row is Button and row.has_meta(&"quest_id"):
			FlatStyle.row(row, row.get_meta(&"quest_id") == id)
	var quest := catalog.find(id)
	if quest.is_empty():
		return
	var status := QuestCatalog.status(quest, GameState.world_flags)
	var pinned := state.pinned_id == id and status != "completed"
	# 主線／支線、進行中／已完成已由左邊的篩選與分組標出，追蹤中在清單列上，卡住有自己的橫幅；標題上方不再重複一行。
	var title := UiKit.heavy(UiKit.heading(QuestCatalog.display_text(quest, "title")))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_head.add_child(title)
	var step := QuestCatalog.current_step(quest, GameState.world_flags)
	if step.is_empty():
		step = quest["steps"].back()
	var location: Dictionary = step["location"]
	_detail_head.add_child(UiKit.caption(_text(["◎ 目的地：%s", "◎ 行き先：%s", "◎ Go to: %s"]) % _area_name(location["level"])))
	if status == "blocked":
		_wrapped(_details, QuestCatalog.display_text(quest, "blocked_reason")).add_theme_color_override(&"font_color", UiStyle.color(&"accent"))
		_wrapped(_details, QuestCatalog.display_text(quest, "suggestion"))
	_details.add_child(FlatStyle.section(_text(["背景", "背景", "Background"])))
	_wrapped(_details, QuestCatalog.display_text(quest, "background"), Color(UiStyle.color(&"ink"), 0.85))
	var steps: Array = quest["steps"]
	var done := 0
	for entry: Dictionary in steps:
		if QuestCatalog.flag_set(GameState.world_flags, str(entry["complete_flag"])):
			done += 1
	_details.add_child(FlatStyle.section(_text(["目標　%d／%d", "目標　%d／%d", "Objectives %d/%d"]) % [done, steps.size()]))
	# 只列已完成的與現在這一步；後面的收成一行，不先講還沒發生的事。劇情要預告的任務在資料標 preview_steps。
	var preview: bool = quest.get("preview_steps", false) or status == "completed"
	var hidden := 0
	for entry: Dictionary in steps:
		var complete: bool = QuestCatalog.flag_set(GameState.world_flags, str(entry["complete_flag"]))
		var current := not complete and entry == step
		if not complete and not current and not preview:
			hidden += 1
			continue
		var prefix := "✓ " if complete else "▶ " if current else "○ "
		var color := Color(UiStyle.color(&"muted"), 0.7) if complete else UiStyle.color(&"accent") if current else UiStyle.color(&"muted")
		_wrapped(_details, prefix + QuestCatalog.display_text(entry, "title"), color)
	if hidden > 0:
		_wrapped(_details, _text(["還有 %d 步", "あと %d つ", "%d more steps"]) % hidden if hidden > 1 else _text(["還有 1 步", "あと 1 つ", "1 more step"]), Color(UiStyle.color(&"muted"), 0.7))
	if not QuestCatalog.display_text(quest, "reward").is_empty():
		_details.add_child(FlatStyle.section(_text(["獎勵", "報酬", "Reward"])))
		_reward = _wrapped(_details, QuestCatalog.display_text(quest, "reward"), UiStyle.color(&"accent"))
	_detail_scroll.scroll_vertical = 0
	if status != "completed":
		var pin_text := _text(["取消釘選", "ピン留めを外す", "Unpin"]) if pinned else _text(["釘選這項任務", "ピン留めする", "Pin this quest"])
		var pin_tip := _text(["改回自動追蹤任務。", "クエストを自動で追うように戻します。", "Go back to following quests automatically."]) if pinned \
			else _text(["釘選這項任務。", "このクエストをピン留めします。", "Pin this quest."])
		var pin := UiKit.button(pin_text, _pin.bind(id), pin_tip)
		pin.set_meta(&"nav_key", "action:pin")
		FlatStyle.chip(pin)
		_actions.add_child(pin)
	var data: LevelData = maps.areas.get(location["level"], {}).get("data")
	if data != null:
		var jump_text := _text(["前往%s的地圖" % data.display_name_for(_display_language), "地図を見る", "See map"])
		var jump := UiKit.button(jump_text, _jump_to_map.bind(location["level"]),
			_text(["查看選中任務的目的地。", "選んだクエストの行き先を見ます。", "See where the selected quest goes."]))
		jump.set_meta(&"nav_key", "action:destination")
		FlatStyle.chip(jump)
		_actions.add_child(jump)
	_link_actions()
	_bind_hints(_details)
	_bind_hints(_actions)
	if focus_details:
		_focus_details.call_deferred()


func _on_details_overflow(below: bool, above: bool) -> void:
	_details_overflow = below or above
	if is_instance_valid(_scroll_note):
		_scroll_note.visible = _details_overflow and _page == "quests"


func _pin(id: String) -> void:
	state.pin("" if state.pinned_id == id else id, catalog)
	# 追蹤狀態也顯示在清單列上，重建清單後焦點回到釘選按鈕。
	_build()
	_restore_focus.call_deferred("action:pin")


func _jump_to_map(path: String) -> void:
	_remember_page()
	_map_path = path
	_page = "region"
	_build()


func _jump_to_connection(path: String, landing: StringName) -> void:
	if path == _map_path or not maps.areas.has(path):
		return
	for index in range(_history.size() - 1, -1, -1):
		if _history[index]["page"] == "region" and _history[index]["map_path"] == path:
			_history.resize(index + 1)
			go_back()
			return
	var center := Vector2.INF
	var focus_key := ""
	var markers: Array[Dictionary] = maps.areas[path]["markers"]
	for index in markers.size():
		var marker := markers[index]
		var portal := marker.get("resource") as PortalData
		if portal != null and portal.id == landing and state.knows(path, marker["cell"]):
			center = Vector2(marker["cell"]) + Vector2(0.5, 1.0)
			focus_key = "marker:%d" % index
			break
	_remember_page()
	_map_path = path
	_page = "region"
	_build(true, 1.0, center)
	if not focus_key.is_empty():
		_restore_focus.call_deferred(focus_key)


# ---------------------------------------------------------------------------
# 地圖頁
# ---------------------------------------------------------------------------

func _build_map(map_zoom: float, pan_center: Vector2) -> void:
	var data: LevelData = maps.areas.get(_map_path, {}).get("data")
	var columns := HBoxContainer.new()
	UiKit.fill_parent(columns)
	columns.add_theme_constant_override(&"separation", 10)
	_body.add_child(columns)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = INFO_WIDTH
	info.add_theme_constant_override(&"separation", 3)
	var world_mode := _page == "world"
	if world_mode:
		columns.add_child(info)
	else:
		var sidebar := ScrollContainer.new()
		sidebar.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sidebar.follow_focus = true
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(sidebar)
		sidebar.add_child(info)
		ScrollCue.attach(sidebar)
	var showing_source := not reference_location.is_empty()
	var source_copy: Dictionary = SOURCE_MAP_COPY.get(_display_language, SOURCE_MAP_COPY["zh"])
	var area_caption := _text(["目前區域", "今いるエリア", "You're in"]) if _map_path == player_path else _text(["查看中的區域", "見ているエリア", "Looking at"])
	if world_mode:
		area_caption = _text(["本章區域", "この章のエリア", "Areas in this chapter"])
		if not chapter.is_empty():
			area_caption = str(Story.chapter_info(StringName(chapter)).get("title", area_caption))
	var heading_text := data.display_name_for(_display_language) if data != null else _text(["尚未載入區域", "エリアを読み込んでいません", "Area not loaded"])
	if world_mode:
		heading_text = area_caption  # 分頁已寫「世界地圖」，標題改寫這一章的名字
	else:
		info.add_child(UiKit.caption(area_caption, UiStyle.color(&"accent")))
	var heading := UiKit.heavy(UiKit.heading(heading_text))
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 自動換行的標題先知道欄寬；否則第一次排版以零寬逐字換行，地圖會在同一格多重建一次。
	heading.custom_minimum_size.x = INFO_WIDTH
	info.add_child(heading)
	# 先佔一行高，填入統計時版面不會再變一次（避免地圖在同一格重建兩次）。
	var stats := UiKit.caption(" ")
	info.add_child(stats)
	if world_mode:
		# 焦點所在的區域：名稱、去過沒、有沒有任務。
		_area_info = VBoxContainer.new()
		_area_info.add_theme_constant_override(&"separation", 1)
		info.add_child(_area_info)
	if not world_mode:
		var tools := HFlowContainer.new()
		tools.add_theme_constant_override(&"h_separation", 2)
		tools.add_theme_constant_override(&"v_separation", 2)
		info.add_child(tools)
		var zoom_hint: String = source_copy["zoom"] if showing_source else _text(["放大地圖。", "地図を拡大します。", "Zoom in."])
		var center_label: String = source_copy["center"] if showing_source else _text(["回到所在區域", "今いる所に戻る", "Back to where you are"])
		var center_hint: String = source_copy["hint"] if showing_source else _text(["回到你現在的區域。", "今いるエリアに戻ります。", "Go back to the area you're in."])
		var controls := [
			["zoom_in", _text(["放大", "拡大", "Zoom in"]), _zoom.bind(2.0), zoom_hint],
			["zoom_out", _text(["縮小", "縮小", "Zoom out"]), _zoom.bind(0.5), _text(["縮小地圖。", "地図を縮小します。", "Zoom out."])],
			["center", center_label, _here, center_hint],
			["pan", _text(["平移", "移動", "Pan"]), Callable(),
				_text(["移動地圖。", "地図を動かします。", "Move the map."])],
		]
		for entry: Array in controls:
			var tool := UiKit.button(entry[1], entry[2], entry[3])
			tool.set_meta(&"nav_key", "map:" + str(entry[0]))
			FlatStyle.chip(tool)
			tools.add_child(tool)
			_buttons.append(tool)
			if entry[0] == "pan":
				_pan_button = tool
				tool.toggle_mode = true
				tool.toggled.connect(func(_pressed: bool) -> void: _update_pan_hint())
				tool.gui_input.connect(_on_pan_input)
				tool.focus_exited.connect(func() -> void: tool.set_pressed_no_signal(false))
	_legend_rows.clear()
	_world_legend_rows.clear()
	var filter_markers := not world_mode and not showing_source
	var legend_heading := ["圖例篩選", "印の表示", "Filter markers"] if filter_markers else ["圖例", "凡例", "Legend"]
	info.add_child(FlatStyle.section(_text(legend_heading)))
	if world_mode:
		for item: Array in WORLD_LEGEND:
			_add_map_legend(info, item[0], item[1], item[2], _text(item[3]), "")
	else:
		for item: Array in LEGEND:
			var source_marker: bool = showing_source and item[0] == "goal"
			var text: String = source_copy["marker"] if source_marker else _text(item[1])
			var tip: String = source_copy["hint"] if source_marker else _text(item[2])
			var kind: String = item[0]
			var can_hide := filter_markers and kind != "player" and kind != "goal"
			_add_map_legend(info, kind, QuestMapCanvas.SYMBOLS[kind], QuestMapCanvas.COLORS[kind], text, tip, can_hide)
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override(&"panel", UiStyle.empty_box())
	columns.add_child(frame)
	_canvas = QuestMapCanvas.new()
	_canvas.maps = maps
	_canvas.state = state
	_canvas.path = _map_path
	_canvas.player_path = player_path
	_canvas.player_position = player_position
	_canvas.world_mode = world_mode
	_canvas.allow_portal_links = not showing_source
	if filter_markers:
		_canvas.hidden_marker_kinds = _hidden_marker_kinds
	_canvas.language = _display_language
	_canvas.zoom = map_zoom
	_canvas.pan_center = pan_center
	_canvas.flags = GameState.world_flags
	_canvas.world = _world_for_area(data)
	var backup_area := GameState.checkpoint_level_path if not GameState.checkpoint_level_path.is_empty() else player_path
	if GameState.has_checkpoint and backup_area == _map_path:
		_canvas.latest_checkpoint_position = GameState.checkpoint_position
	var quest := catalog.find(_selected) if not _selected.is_empty() else state.target(catalog, chapter, GameState.world_flags, maps)
	var step := QuestCatalog.current_step(quest, GameState.world_flags)
	if step.is_empty() and not quest.is_empty():
		step = quest["steps"].back()
	_canvas.goal = step.get("location", {}) if reference_location.is_empty() else reference_location
	_canvas.goal_name = reference_label
	if world_mode:
		_canvas.area_focused.connect(_show_area_info)
		_canvas.refreshed.connect(func() -> void:
			if _world_focus_pending:
				_world_focus_pending = false
				_focus_world_node()
			elif is_instance_valid(_area_info) and _area_info.get_child_count() == 0:
				_show_area_info(player_path), CONNECT_ONE_SHOT)
	else:
		_canvas.marker_selected.connect(func(text: String) -> void: _status.text = text)
	_canvas.area_selected.connect(_jump_to_map)
	_canvas.connection_selected.connect(_jump_to_connection)
	_canvas.refreshed.connect(func() -> void:
		stats.text = _map_stats(world_mode)
		_dim_unfound_legend())
	frame.add_child(_canvas)
	_status.text = "" if world_mode else _text(["還沒走過的地方只顯示外框。", "まだ歩いていない所は、輪郭だけ出ます。", "Unexplored places only show an outline."])
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.queue_refresh()


func _add_map_legend(info: Container, id: String, symbol: String, color: Color, title: String, tip: String, can_hide := false) -> void:
	var button := UiKit.button("　 " + title, Callable(), tip)
	button.set_meta(&"nav_key", "legend:" + id)
	FlatStyle.chip(button)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var glyph := UiKit.caption(symbol, color)
	glyph.position = Vector2(2, 1)
	button.add_child(glyph)
	info.add_child(button)
	if _page == "region":
		_legend_rows[id] = button
	else:
		_world_legend_rows[id] = button
	if not can_hide:
		# 圖例是對照用的，不是選單：不能聚焦、不能按，焦點留在地圖上；也不畫成一格一格的按鈕。
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plain := StyleBoxEmpty.new()
		plain.content_margin_left = 8.0  # 留給左邊的符號
		plain.content_margin_top = 1.0
		plain.content_margin_bottom = 1.0
		for state_name in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			button.add_theme_stylebox_override(state_name, plain)
		button.add_theme_color_override(&"font_color", UiStyle.color(&"muted"))
		return
	_buttons.append(button)
	button.toggle_mode = true
	button.set_pressed_no_signal(not _hidden_marker_kinds.has(id))
	var update_display := func(shown: bool) -> void:
		glyph.add_theme_color_override(&"font_color", color if shown else Color(UiStyle.color(&"line"), 0.5))
		var copy := ["隱藏%s標記。", "%sの印を隠します。", "Hide the %s markers."] if shown else ["顯示%s標記。", "%sの印を出します。", "Show the %s markers."]
		button.tooltip_text = _text(copy) % title
	update_display.call(button.button_pressed)
	button.toggled.connect(func(shown: bool) -> void:
		if shown:
			_hidden_marker_kinds.erase(id)
		else:
			_hidden_marker_kinds[id] = true
		update_display.call(shown)
		_status.text = button.tooltip_text
		_canvas.refresh())


## 還沒在這一區找到的標記，圖例先變暗；按得到、也選得到，只是不搶眼。
func _dim_unfound_legend() -> void:
	for kind: String in _world_legend_rows:
		_world_legend_rows[kind].visible = _canvas.world_kinds.get(kind, false)
	for kind: String in _legend_rows:
		_legend_rows[kind].modulate.a = 1.0 if _canvas.found_kinds.get(kind, false) else LEGEND_UNFOUND_ALPHA


func _world_for_area(data: LevelData) -> Dictionary:
	if _map_path == player_path:
		return world
	if data == null or not data.persistent_world:
		return {}
	# Gate keys are local tile coordinates. A remote view uses only that area's state.
	var area: Variant = GameState.area_states.get(String(data.id))
	var saved_world: Variant = area.get("world") if area is Dictionary else null
	return saved_world if saved_world is Dictionary else {}


func _map_stats(world_mode: bool) -> String:
	if world_mode:
		var visited := 0
		var city := _canvas.city_map() if _canvas != null else null
		var places: Array = city.places.map(func(place: Dictionary) -> Array: return Array(place["levels"])) if city != null \
				else maps.areas.keys().map(func(path: String) -> Array: return [path])
		for levels: Array in places:
			if levels.any(func(path: String) -> bool: return state.explored.has(path)):
				visited += 1
		return _text(["去過 %d／%d 個區域", "%d／%d エリアに行った", "%d/%d areas visited"]) % [visited, places.size()]
	return _text(["已探索 %d%%", "探索率 %d%%", "%d%% explored"]) % roundi(_canvas.explored_ratio * 100.0) if _canvas != null else ""


func _on_pan_input(event: InputEvent) -> void:
	if not _pan_button.button_pressed or not _pan_button.has_focus() or not is_instance_valid(_canvas):
		return
	var direction := Vector2(
		int(event.is_action_pressed(&"ui_right", true)) - int(event.is_action_pressed(&"ui_left", true)),
		int(event.is_action_pressed(&"ui_down", true)) - int(event.is_action_pressed(&"ui_up", true)))
	if direction != Vector2.ZERO:
		_canvas.pan(direction)
		_pan_button.accept_event()


func _update_pan_hint() -> void:
	_status.text = InputBindings.format(_text(["↑↓←→ 平移　{ui_accept} 結束", "↑↓←→ 移動　{ui_accept} 終了", "↑↓←→ Pan　{ui_accept} Stop"])) \
		if _pan_button.button_pressed else _pan_button.tooltip_text


func _zoom(factor: float) -> void:
	_canvas.zoom = clampf(_canvas.zoom * factor, 1, QuestMapCanvas.MAX_ZOOM)
	_canvas.refresh()


func _here() -> void:
	var path := str(reference_location.get("level", player_path))
	if _map_path == path:
		_canvas.zoom = QuestMapCanvas.AUTO_ZOOM
		_canvas.pan_center = Vector2.INF
		_canvas.refresh()
		return
	var focus_key := _focus_text()
	_map_path = path
	_build()
	_restore_focus.call_deferred(focus_key)


# ---------------------------------------------------------------------------
# 共用
# ---------------------------------------------------------------------------

func _text(choices: Array) -> String:
	return choices[1] if _display_language == "ja" else choices[2] if _display_language == "en" else choices[0]


func _area_name(path: String) -> String:
	var data: LevelData = maps.areas.get(path, {}).get("data") if maps != null else null
	return data.display_name_for(_display_language) if data != null else ""


static func _wrapped(parent: Control, text: String, color := UiStyle.color(&"ink")) -> Label:
	var label := UiKit.label(UiKit.keep_tail(text), UiKit.FS_BODY, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


func _bind_hints(node: Node) -> void:
	if node is Control and not node.tooltip_text.is_empty():
		var control := node as Control
		if not control.has_meta("quest_hint"):
			control.set_meta("quest_hint", true)
			control.focus_entered.connect(func() -> void: _status.text = control.tooltip_text)
			control.mouse_entered.connect(func() -> void: _status.text = control.tooltip_text)
	for child in node.get_children():
		_bind_hints(child)


func _refresh_prompts() -> void:
	FlatStyle.refresh_prompts(self)
	if is_instance_valid(_scroll_keys):
		_scroll_keys = Keycap.renew(_scroll_keys, _scroll_key_text())


func _scroll_key_text() -> String:
	# 和背包、圖鑑同一種寫法。
	return InputBindings.format("{aim_up}/{aim_down}") if InputBindings.using_gamepad else "PgUp/PgDn"


## 世界地圖：焦點放在所在區域的節點（圖例不拿焦點）。
func _focus_world_node() -> void:
	if not is_instance_valid(_canvas):
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and _canvas.is_ancestor_of(owner):
		return
	for marker: Button in _canvas._markers:
		if is_instance_valid(marker) and marker.get_meta(&"nav_key", "") == "area:" + player_path:
			marker.grab_focus()
			return
	_show_area_info(player_path)


func _show_area_info(level_path: String) -> void:
	if not is_instance_valid(_area_info):
		return
	for child in _area_info.get_children():
		_area_info.remove_child(child)
		child.queue_free()
	var data: LevelData = maps.areas.get(level_path, {}).get("data")
	var here := _canvas.same_place(level_path)
	var visited := level_path == player_path or Array(here).any(func(path: String) -> bool: return state.explored.has(path))
	var marker_text := ""
	for marker: Button in _canvas._markers:
		if is_instance_valid(marker) and marker.get_meta(&"nav_key", "") == "area:" + level_path:
			marker_text = marker.text.trim_prefix("▲ ").trim_prefix("◎ ").trim_suffix(" ◆")
	var name_text := marker_text if not marker_text.is_empty() else data.display_name_for(_display_language) if data != null else ""
	_area_info.add_child(UiKit.label(name_text, UiKit.FS_BODY, UiStyle.color(&"ink")))
	var lines: Array[String] = []
	if level_path == player_path:
		lines.append(_text(["▲ 你在這裡", "▲ 今いる所", "▲ You are here"]))
	elif not visited:
		lines.append(_text(["還沒去過", "まだ行っていない", "Not visited"]))
	var quest := state.target(catalog, chapter, GameState.world_flags, maps)
	var step := QuestCatalog.current_step(quest, GameState.world_flags)
	if not step.is_empty() and str(step.get("location", {}).get("level", "")) in here:
		lines.append("◎ " + QuestCatalog.display_text(quest, "title"))
	for reason in _canvas.blocked_reasons(level_path):
		lines.append("× " + reason)
	for line in lines:
		var label := UiKit.caption(line, UiStyle.color(&"accent") if line.begins_with("◎") else UiStyle.color(&"muted"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = INFO_WIDTH
		_area_info.add_child(label)


func _focus_first() -> void:
	if _page == "world":
		_focus_world_node()
		return
	if not _buttons.is_empty() and is_instance_valid(_buttons[0]) and _buttons[0].is_inside_tree():
		_buttons[0].grab_focus()


## 焦點的識別：有 nav_key 的按鈕（文字含數量的分段）用它，其餘用按鈕文字。
func _focus_text() -> String:
	var owner := get_viewport().gui_get_focus_owner() as Button
	if owner == null:
		return ""
	return str(owner.get_meta(&"nav_key")) if owner.has_meta(&"nav_key") else owner.text


func _restore_focus(text: String) -> void:
	for button: Button in find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and (button.text == text or (button.has_meta(&"nav_key") and button.get_meta(&"nav_key") == text)):
			button.grab_focus()
			return


## 操作按鈕並排顯示，但方向鍵上下也能在它們之間移動，和原本直排時的操作習慣一致。
func _link_actions() -> void:
	var buttons := _actions.get_children().filter(func(node: Node) -> bool: return node is Button)
	for i in range(1, buttons.size()):
		var prev := buttons[i - 1] as Control
		var next := buttons[i] as Control
		prev.focus_neighbor_bottom = prev.get_path_to(next)
		next.focus_neighbor_top = next.get_path_to(prev)
	# 清單只有一兩列時，右下角的按鈕離得太遠，引擎自己找不到；往右一律到第一顆。
	for row in _list.get_children():
		if not buttons.is_empty() and row.has_meta(&"quest_id"):
			(row as Control).focus_neighbor_right = row.get_path_to(buttons[0])


func _focus_details() -> void:
	for box: Control in [_actions, _details]:
		if is_instance_valid(box) and box.is_inside_tree():
			for button: Button in box.find_children("*", "Button", true, false):
				button.grab_focus()
				return
