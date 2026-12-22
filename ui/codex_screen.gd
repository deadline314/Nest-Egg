class_name CodexScreen
extends Control
## 圖鑑：敗北卡片與本輪已看過的故事。回看使用 Story 的唯讀播放接點。
## 滑鼠、鍵盤、手把都用焦點導覽。

signal closed

const COLUMNS := 3
const CARD_SIZE := Vector2(116, 44)
const DETAIL_WIDTH := 214.0
const ReplayPage := preload("res://ui/codex_replay_page.gd")

var _detail_title: Label
var _detail_number: Label
var _detail_text: Label
var _detail_hint: Label
var _detail_scroll: ScrollContainer
var _wall_view_size := Vector2.ZERO
var _wall_content_minimum := Vector2.ZERO
var _first_card: Button
var _defeat_body: HBoxContainer
var _replay_page: ReplayPage
var _tabs: Array[Button] = []
var _progress: Label
var _legend: KeyLegend
var _current_tab := 0
var _replay_id: StringName = &""
var _replay_focus: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 本頁已有詳情與操作列，父選單的聚焦說明不得越過圖鑑蓋住回看。
	add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	UiKit.fill_parent(self)
	if not get_parent() is Control:
		UiKit.fit_to_viewport(self)
	theme = UiKit.theme()
	var shade := SceneBackdrop.new()
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)

	var layout := VBoxContainer.new()
	layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 24
	layout.offset_right = -24
	layout.offset_top = 16
	layout.offset_bottom = -14
	layout.add_theme_constant_override(&"separation", 6)
	add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)
	header.add_child(UiKit.screen_title(ReplayPage.copy("圖鑑", "記録", "Archives")))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var progress := UiKit.label("%d / %d" % [DefeatCodex.unlocked_count(), DefeatCodex.total_count()], UiKit.FS_TITLE, Palette.WARNING)
	header.add_child(progress)
	_progress = progress
	layout.add_child(UiDivider.new())
	var tabs := HBoxContainer.new()
	layout.add_child(tabs)
	var group := ButtonGroup.new()
	var tab_copy := [
		[ReplayPage.copy("敗北紀錄", "敗北の記録", "Defeats"), ReplayPage.copy("每種倒下的方式和躲開它的辦法。", "やられ方ごとの対策。", "Each way you went down, and how to avoid it.")],
		[ReplayPage.copy("回顧", "回想", "Memories"), ReplayPage.copy("重看看過的過場。", "見たムービーをもう一度見る。", "Rewatch cutscenes you have seen.")],
	]
	for entry: Array in tab_copy:
		var button := UiKit.button(entry[0], select_tab.bind(_tabs.size()), entry[1])
		button.toggle_mode = true
		button.button_group = group
		button.theme_type_variation = &"TabButton"
		(button as UiButton).show_marker = false
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.custom_minimum_size.x = 110
		tabs.add_child(button)
		_tabs.append(button)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 10)
	layout.add_child(body)
	_defeat_body = body
	var cards := DefeatCodex.get_all_cards(Story.language)
	body.add_child(_build_wall(cards))
	body.add_child(_build_detail())
	_replay_page = ReplayPage.new()
	_replay_page.replay_requested.connect(_start_replay)
	layout.add_child(_replay_page)
	_replay_page.hide()

	# 按鍵列在右下（和暫停頁一樣）；「{ui_cancel} 返回」可以點，不再另放返回按鈕。
	_legend = KeyLegend.new()
	_legend.size_flags_horizontal = Control.SIZE_SHRINK_END
	layout.add_child(_legend)
	InputBindings.bindings_changed.connect(_refresh_legend)
	_refresh_legend()
	Story.replay_finished.connect(_on_replay_finished)
	if not cards.is_empty():
		_show_detail(cards[0])
	var focus_target: Control = _first_card if _first_card != null else _tabs[0]
	focus_target.grab_focus.call_deferred()
	_tabs[0].button_pressed = true


func select_tab(index: int) -> void:
	if _replay_id != &"":
		return
	_current_tab = posmod(index, _tabs.size())
	_defeat_body.visible = _current_tab == 0
	_replay_page.visible = _current_tab == 1
	_progress.text = "%d / %d" % [DefeatCodex.unlocked_count(), DefeatCodex.total_count()] if _current_tab == 0 else ReplayPage.copy("已收錄 %d 段", "%d 件の記録", "%d memories") % _replay_page.entries.size()
	_tabs[_current_tab].button_pressed = true
	if _current_tab == 1 and not _replay_page.buttons.is_empty():
		_replay_page.focus_selected()
	elif _current_tab == 0 and _first_card != null:
		_first_card.grab_focus.call_deferred()
	else:
		_tabs[_current_tab].grab_focus.call_deferred()
	_refresh_legend()


func _refresh_legend() -> void:
	var template := ReplayPage.copy("{inventory_prev_tab}/{inventory_next_tab} 分頁　{ui_accept} 確認　{ui_cancel} 返回", "{inventory_prev_tab}/{inventory_next_tab} タブ　{ui_accept} 決定　{ui_cancel} 戻る", "{inventory_prev_tab}/{inventory_next_tab} Tabs   {ui_accept} Confirm   {ui_cancel} Back")
	if _current_tab == 0 and _detail_overflows():
		var keys := "{aim_up}/{aim_down}" if InputBindings.using_gamepad else "PgUp/PgDn"
		# 放在最左：出現或消失時，右邊固定的按鍵不移動。
		template = ReplayPage.copy("%s 捲動說明", "%s 説明をスクロール", "%s Scroll details") % keys + "　" + template
	if _legend != null:
		_legend.template = template


func _detail_overflows() -> bool:
	if _detail_scroll == null:
		return false
	var bar := _detail_scroll.get_v_scroll_bar()
	return bar.max_value > bar.page + 0.5


func _start_replay(id: StringName) -> void:
	if _replay_id != &"":
		return
	# 重要通訊允許開暫停頁，但它仍擁有閱讀鎖與對話層；先讀完，避免兩套演出疊在一起。
	if GameplayLock.is_locked():
		_replay_page.show_failure(true)
		return
	_replay_focus = get_viewport().gui_get_focus_owner()
	if not Story.replay(id):
		_replay_page.show_failure()
		return
	_replay_id = id
	# 暫停頁的層高於過場；藏起覆蓋頁，保留原清單、選取和捲動位置。
	hide()


func _on_replay_finished(id: StringName) -> void:
	if id != _replay_id:
		return
	_replay_id = &""
	if not is_inside_tree() or is_queued_for_deletion():
		return
	show()
	if is_instance_valid(_replay_focus) and _replay_focus.is_visible_in_tree():
		_replay_focus.grab_focus.call_deferred()
	else:
		_replay_page.focus_selected()


func _exit_tree() -> void:
	if _replay_id != &"":
		Story.stop_replay()


func _build_wall(cards: Array[Dictionary]) -> Control:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	# Layout changes keep focus visible; user scrolling must retain its chosen position.
	scroll.sort_children.connect(_keep_wall_focus_visible.bind(scroll))
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.sort_children.connect(_keep_wall_focus_visible.bind(scroll))
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 6)
	scroll.add_child(grid)
	for card: Dictionary in cards:
		var node := _make_card(card)
		grid.add_child(node)
		if _first_card == null:
			_first_card = node
	return scroll


func _keep_wall_focus_visible(scroll: ScrollContainer) -> void:
	if not is_instance_valid(scroll) or not scroll.is_inside_tree() or not scroll.is_visible_in_tree() or not scroll.follow_focus:
		return
	var content := scroll.get_child(0) as Container if scroll.get_child_count() > 0 else null
	var minimum := content.get_combined_minimum_size() if content != null else Vector2.ZERO
	if scroll.size == _wall_view_size and minimum == _wall_content_minimum:
		return
	# Capture the geometry at signal emission; a deferred signal can observe a newer
	# minimum before the corresponding child rectangles have actually been sorted.
	_apply_wall_focus_layout.call_deferred(scroll, scroll.size, minimum)


func _apply_wall_focus_layout(scroll: ScrollContainer, view_size: Vector2, minimum: Vector2) -> void:
	if not is_instance_valid(scroll) or not scroll.is_inside_tree() or not scroll.is_visible_in_tree() or not scroll.follow_focus:
		return
	var content := scroll.get_child(0) as Control if scroll.get_child_count() > 0 else null
	if content == null or scroll.size != view_size or content.get_combined_minimum_size() != minimum:
		return
	if view_size == _wall_view_size and minimum == _wall_content_minimum:
		return
	_wall_view_size = view_size
	_wall_content_minimum = minimum
	var focused := scroll.get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and scroll.is_ancestor_of(focused):
		scroll.ensure_control_visible(focused)


func _build_detail() -> Control:
	# 卡片編號與名稱就在面板裡，不另放「詳情」標題（沒有資訊的小標）。
	var panel := UiPanel.new("", Palette.WARNING, "", UiPanel.LOOK_OPEN)
	panel.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
	panel.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.focus_mode = Control.FOCUS_ALL
	panel.body.add_child(_detail_scroll)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override(&"separation", 6)
	_detail_scroll.add_child(text)
	ScrollCue.attach(_detail_scroll)
	# 說明放得下時不顯示「捲動說明」；內容長度一變就重排按鍵列。
	_detail_scroll.get_v_scroll_bar().changed.connect(_refresh_legend)
	_detail_number = UiKit.label("", UiKit.FS_BODY, Palette.UI_MUTED)
	text.add_child(_detail_number)
	_detail_title = UiKit.heavy(UiKit.label("", UiKit.FS_TITLE, Palette.UI_TEXT)) as Label
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_detail_title)
	_detail_text = UiKit.label("", UiKit.FS_BODY, Palette.UI_MUTED)
	_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_detail_text)
	text.add_child(UiDivider.new())
	_detail_hint = UiKit.label("", UiKit.FS_BODY, Palette.CYAN)
	_detail_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_detail_hint)
	return panel


func _make_card(card: Dictionary) -> UiCard:
	var unlocked := bool(card.get("unlocked", false))
	var number := "No.%02d" % int(card.get("number", 0))
	var node := UiCard.new(CARD_SIZE)
	node.theme_type_variation = &"RowCard"
	node.content.add_theme_constant_override(&"separation", 1)
	node.add_text(number, UiKit.FS_BODY, Palette.WARNING if unlocked else Palette.UI_MUTED)
	var title := str(card.get("title", "")) if unlocked else "？？？"
	var caption := node.add_text(title, UiKit.FS_BODY, Palette.UI_TEXT if unlocked else Palette.TERRAIN_TOP)
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not unlocked:
		node.modulate = Color(1, 1, 1, 0.55)
	node.focus_entered.connect(_show_detail.bind(card))
	node.mouse_entered.connect(_show_detail.bind(card))
	node.tooltip_text = str(card.get("hint", "")) if unlocked else _unlock_hint()
	return node


func _show_detail(card: Dictionary) -> void:
	_detail_scroll.scroll_vertical = 0
	var unlocked := bool(card.get("unlocked", false))
	_detail_number.text = "No.%02d" % int(card.get("number", 0))
	if unlocked:
		_detail_title.text = str(card.get("title", ""))
		_detail_text.text = UiKit.keep_tail(str(card.get("text", "")))
		var hint := str(card.get("hint", ""))
		_detail_hint.text = ReplayPage.copy("攻略　%s", "攻略　%s", "Tip   %s") % hint if not hint.is_empty() else ""
	else:
		_detail_title.text = "？？？"
		_detail_text.text = ReplayPage.copy("尚未解鎖。", "未解放。", "Locked.")
		_detail_hint.text = _unlock_hint()


func _unlock_hint() -> String:
	return ReplayPage.copy("被這招打倒一次後解鎖。", "この敗因で一度倒れると解放されます。", "Unlocks the first time this defeats you.")


func _unhandled_input(event: InputEvent) -> void:
	if _replay_id != &"" or not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"inventory_prev_tab") or event.is_action_pressed(&"inventory_next_tab"):
		select_tab(_current_tab + (1 if event.is_action_pressed(&"inventory_next_tab") else -1))
		get_viewport().set_input_as_handled()
	elif _current_tab == 0:
		var direction := 1 if event.is_action_pressed(&"aim_down") or event.is_action_pressed(&"ui_page_down") else -1 if event.is_action_pressed(&"aim_up") or event.is_action_pressed(&"ui_page_up") else 0
		if direction != 0 and ScrollCue.step(_detail_scroll, direction):
			get_viewport().set_input_as_handled()


func _close() -> void:
	closed.emit()
	queue_free()
