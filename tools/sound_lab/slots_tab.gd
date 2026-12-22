class_name SoundLabSlotsTab
extends SoundLabRatioSplit
## 實驗室首頁：聲音（NE-576）。左欄是位置清單，右欄是選中位置的新舊對照、標記與換素材。
## 主流程：找位置 → 聽現在的 → 聽新舊差別 → 換掉或標記 → 下一個；只用鍵盤也走得完（按鍵見 _input 與 LEGEND）。
## 「細節」分頁收少用的功能：聲音來源、音量微調、直接輸入素材編號、手動放入。
## 所有挑選都立刻寫回位置清單文件（只改那一格）；標記與備註寫進聽音紀錄。

const SEARCH_MATCH_LIMIT := 100000  ## 搜尋先取全部符合的，才能算出被隱藏的個數
const SEARCH_SHOW_LIMIT := 300  ## 搜尋結果最多列出幾個
const LEGEND := [["↑ ↓", "換位置"], ["空白鍵", "播放"], ["← →", "換版本"], ["Enter", "看畫面"], ["1", "可以"], ["2", "要再換"], ["C", "備選"], ["/", "搜尋"]]
const OLD := "old"
const NOW := "now"
const TRY := "try"

var lab: SoundLab
var list: SoundLabSlotList
var deck: SoundLabCompareDeck
var _title: Label
var _slot_id: Label
var _where: Label
var _source: Label
var _play_button: Button
var _verdict_ok: Button
var _verdict_redo: Button
var _note: LineEdit
var _volume_slider: HSlider
var _volume_value: Label
var _current_list: ItemList
var _planned_edit: LineEdit
var _planned_list: ItemList
var _planned_row: HBoxContainer
var _planned_label: Label
var _manual_check: CheckBox
var _scene_option: OptionButton
var _scene_button: Button
var _scene_note: Label
var _auto_play: CheckBox
var _result_tabs: TabContainer
var _candidate_list: ItemList
var _candidate_hidden: Label
var _picks: HBoxContainer
var _category: OptionButton
var _search_edit: LineEdit
var _search_list: ItemList
var _search_hidden: Label
var _selected_slot := ""
## 對照台「備選」那一列在試的素材；空字串＝用已經挑好的整組。
var _trying := ""


func _init(p_lab: SoundLab) -> void:
	lab = p_lab


func _ready() -> void:
	super()
	setup(lab.layout, "list_column", 0.38, "拖動調整清單的寬度")
	list = SoundLabSlotList.new(lab)
	list.slot_selected.connect(open_slot)
	add_child(list)
	_auto_play = CheckBox.new()
	_auto_play.text = "換位置就播"
	_auto_play.button_pressed = true
	_auto_play.focus_mode = Control.FOCUS_NONE
	_auto_play.tooltip_text = "換到另一個位置時自動播放"
	list.add_child(_auto_play)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size = Vector2(430, 0)
	right.add_theme_constant_override(&"separation", 8)
	add_child(right)
	_build_header(right)
	_build_verdict(right)
	right.add_child(SoundLabTheme.rule())
	_build_replace_pane(right)
	refresh()
	if not list.shown.is_empty():
		select_slot(list.shown[0])


func _build_header(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_title = SoundLabTheme.heading("")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_title)
	_slot_id = SoundLabTheme.label("", SoundLabTheme.muted(), SoundLabTheme.SMALL)
	_slot_id.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_slot_id)
	_where = SoundLabTheme.paragraph("")
	parent.add_child(_where)
	deck = SoundLabCompareDeck.new()
	deck.played.connect(_on_deck_played)
	parent.add_child(deck)
	var actions := HBoxContainer.new()
	parent.add_child(actions)
	_play_button = SoundLabTheme.button("▶ 播放", func() -> void: deck.toggle(), "播放或停止選中的版本", SoundLabTheme.PRIMARY)
	_play_button.custom_minimum_size = Vector2(96, 0)
	actions.add_child(_play_button)
	actions.add_child(SoundLabTheme.button("連播六次", func() -> void: deck.play_repeat(), "連續播六次，聽重複時膩不膩"))
	_scene_option = OptionButton.new()
	_scene_option.fit_to_longest_item = false
	_scene_option.clip_text = true
	_scene_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_scene_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene_option.custom_minimum_size = Vector2(120, 0)
	_scene_option.tooltip_text = "選這個聲音在遊戲裡出現的情境"
	actions.add_child(_scene_option)
	_scene_button = SoundLabTheme.button("看畫面", func() -> void: play_active_in_stage(), "用選中的版本在右邊的畫面演一次")
	actions.add_child(_scene_button)
	_scene_note = SoundLabTheme.paragraph("")
	parent.add_child(_scene_note)


func _build_verdict(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_verdict_ok = SoundLabTheme.button("可以", func() -> void: set_verdict(SoundLabReviewLog.VERDICT_OK), "標成可以，換到下一個", SoundLabTheme.SEGMENT)
	_verdict_ok.icon = SoundLabTheme.mark(SoundLabTheme.Mark.OK)
	_verdict_redo = SoundLabTheme.button("要再換", func() -> void: set_verdict(SoundLabReviewLog.VERDICT_REDO), "標成要再換，接著寫備註", SoundLabTheme.SEGMENT)
	_verdict_redo.icon = SoundLabTheme.mark(SoundLabTheme.Mark.REDO)
	for button in [_verdict_ok, _verdict_redo]:
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(92, 0)
		row.add_child(button)
	_note = LineEdit.new()
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.placeholder_text = "備註：哪裡不對"
	_note.tooltip_text = "寫一句備註，按 Enter 存檔並換到下一個"
	_note.text_submitted.connect(func(_t: String) -> void: _submit_note())
	_note.focus_exited.connect(func() -> void: save_note())
	row.add_child(_note)


## 換素材：備選、搜尋全部、細節三個分頁，加上對選中素材的動作。
func _build_replace_pane(parent: Control) -> void:
	_result_tabs = TabContainer.new()
	_result_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_tabs.custom_minimum_size = Vector2(0, 150)
	parent.add_child(_result_tabs)
	var candidates := VBoxContainer.new()
	candidates.name = "備選"
	_result_tabs.add_child(candidates)
	_candidate_hidden = SoundLabTheme.paragraph("")
	candidates.add_child(_candidate_hidden)
	_candidate_list = _asset_list("點一個備選就試聽，雙擊選用")
	candidates.add_child(_candidate_list)
	var search := VBoxContainer.new()
	search.name = "搜尋全部素材"
	_result_tabs.add_child(search)
	var row := HBoxContainer.new()
	search.add_child(row)
	_search_edit = LineEdit.new()
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.placeholder_text = "例如 shotgun、rain loop、GUN-0031"
	_search_edit.tooltip_text = "輸入素材的名稱、說明或編號"
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(_t: String) -> void: _fill_search())
	row.add_child(_search_edit)
	_category = OptionButton.new()
	_category.tooltip_text = "只看某一類素材"
	_category.add_item("全部類別")
	for code: String in lab.catalog.categories.keys():
		_category.add_item(str(lab.catalog.categories[code]))
		_category.set_item_metadata(_category.item_count - 1, code)
	_category.item_selected.connect(func(_i: int) -> void: _fill_search())
	row.add_child(_category)
	_search_hidden = SoundLabTheme.paragraph("")
	search.add_child(_search_hidden)
	_search_list = _asset_list("點一個素材就試聽，雙擊選用")
	search.add_child(_search_list)
	_build_details()
	_planned_row = HBoxContainer.new()
	parent.add_child(_planned_row)
	_planned_label = SoundLabTheme.paragraph("", UiStyle.color(&"objective"))
	_planned_row.add_child(_planned_label)
	_planned_row.add_child(SoundLabTheme.button("取消挑選", func() -> void: _write_planned(PackedStringArray()), "清掉這個位置挑好的素材", SoundLabTheme.QUIET))
	_picks = HBoxContainer.new()
	parent.add_child(_picks)
	_picks.add_child(SoundLabTheme.button("選用", func() -> void: _pick(false), "把這個位置換成選中的素材"))
	_picks.add_child(SoundLabTheme.button("加進輪播", func() -> void: _pick(true), "和已挑的素材輪流播放"))
	_picks.add_child(SoundLabTheme.button("擷取片段", _open_clip_editor, "從選中的素材剪出一段", SoundLabTheme.QUIET))
	_result_tabs.tab_changed.connect(func(tab: int) -> void: _picks.visible = tab < 2)
	_fill_search()


func _build_details() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "細節"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_result_tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 8)
	scroll.add_child(box)
	_source = SoundLabTheme.paragraph("")
	_source.mouse_filter = Control.MOUSE_FILTER_STOP
	_source.tooltip_text = "聲音檔的來源與授權"
	box.add_child(_source)
	var volume := HBoxContainer.new()
	box.add_child(volume)
	volume.add_child(SoundLabTheme.label("音量"))
	_volume_slider = SoundLabTheme.slider(-24.0, 12.0, 0.1, "拖動立刻改變音量")
	_volume_slider.value_changed.connect(_on_volume_changed)
	volume.add_child(_volume_slider)
	_volume_value = SoundLabTheme.label("")
	_volume_value.custom_minimum_size = Vector2(76, 0)
	volume.add_child(_volume_value)
	volume.add_child(SoundLabTheme.button("看差異", func() -> void: save_volume(true), "列出和資料檔不同的音量"))
	volume.add_child(SoundLabTheme.button("存音量", func() -> void: save_volume(false), "把音量寫進音效庫"))
	box.add_child(SoundLabTheme.label("現在用的素材", SoundLabTheme.accent()))
	_current_list = _detail_list("點一個素材就試聽")
	box.add_child(_current_list)
	box.add_child(SoundLabTheme.label("挑好的素材", SoundLabTheme.accent()))
	_planned_list = _detail_list("點一個素材就試聽")
	box.add_child(_planned_list)
	var edit := HBoxContainer.new()
	box.add_child(edit)
	_planned_edit = LineEdit.new()
	_planned_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planned_edit.placeholder_text = "直接輸入素材編號"
	_planned_edit.tooltip_text = "輸入素材編號，按 Enter 寫入"
	_planned_edit.text_submitted.connect(_on_planned_submitted)
	edit.add_child(_planned_edit)
	_manual_check = CheckBox.new()
	_manual_check.text = "手動放入"
	_manual_check.tooltip_text = "打勾後，套用時略過這個位置"
	_manual_check.toggled.connect(_on_manual_toggled)
	edit.add_child(_manual_check)


func _asset_list(tip: String) -> ItemList:
	var out := ItemList.new()
	out.select_mode = ItemList.SELECT_MULTI
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out.allow_search = false
	out.tooltip_text = tip
	# 多選模式的清單用 multi_selected 通知；只有新選到的才試聽。
	out.multi_selected.connect(func(index: int, on: bool) -> void:
		if on:
			_try(out, index))
	out.item_activated.connect(func(index: int) -> void:
		out.select(index, true)
		_pick(false))
	return out


func _detail_list(tip: String) -> ItemList:
	var out := ItemList.new()
	out.auto_height = true
	out.allow_search = false
	out.tooltip_text = tip
	out.item_selected.connect(func(index: int) -> void: _try(out, index))
	return out


# ---------------------------------------------------------------------------
# 鍵盤
# ---------------------------------------------------------------------------

## 打字、拉滑桿、彈出視窗或自己操作舞台時不攔按鍵，交給原本的控制項。
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree() or lab.is_busy() or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if key.keycode == KEY_ESCAPE:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	if handle_key(key.keycode, focus, key.echo):
		get_viewport().set_input_as_handled()


## 處理一個按鍵；回傳有沒有用到（沒用到的交給原本的控制項）。
func handle_key(keycode: Key, focus: Control = null, echo := false) -> bool:
	var in_assets := focus == _candidate_list or focus == _search_list
	match keycode:
		KEY_UP, KEY_DOWN:
			if in_assets or focus is Range:
				return false
			_step(-1 if keycode == KEY_UP else 1, not echo)
			return true
		KEY_LEFT, KEY_RIGHT:
			if focus is Range:
				return false
			if not echo:
				deck.cycle(-1 if keycode == KEY_LEFT else 1)
			return true
		KEY_ENTER, KEY_KP_ENTER:
			if in_assets:
				return false
			if not echo:
				play_active_in_stage()
			return true
		KEY_ESCAPE:
			if focus == null:
				return false
			focus.release_focus()
			return true
	if echo:
		return keycode in [KEY_SPACE, KEY_1, KEY_2, KEY_KP_1, KEY_KP_2]
	match keycode:
		KEY_SPACE:
			deck.toggle()
		KEY_1, KEY_KP_1:
			set_verdict(SoundLabReviewLog.VERDICT_OK)
		KEY_2, KEY_KP_2:
			set_verdict(SoundLabReviewLog.VERDICT_REDO)
		KEY_C:
			_focus_candidates()
		KEY_SLASH, KEY_KP_DIVIDE:
			list.focus_search()
		_:
			return false
	return true


func _step(step: int, play := true) -> void:
	var next := list.neighbour(step)
	if next.is_empty():
		return
	open_slot(next, play)
	list.reveal(next)


func _focus_candidates() -> void:
	if _result_tabs.current_tab > 1:
		_result_tabs.current_tab = 0
	var assets := _active_list()
	assets.grab_focus()
	if assets.get_selected_items().is_empty() and assets.item_count > 0:
		assets.select(0)
		_try(assets, 0)


# ---------------------------------------------------------------------------
# 位置
# ---------------------------------------------------------------------------

## 文件被外部改過、或我們寫入後重新整理畫面（保留選中的位置）。
func refresh() -> void:
	list.fill()
	if _selected_slot != "":
		_show_slot(_selected_slot)


## 使用者換到這個位置：顯示它，開著「換位置就播」時順便播。
func open_slot(slot_id: String, play := true) -> void:
	select_slot(slot_id)
	if play and _auto_play.button_pressed:
		deck.play(NOW)


func select_slot(slot_id: String) -> void:
	if slot_id != _selected_slot:
		save_note()
		_trying = ""
		if not _selected_slot.is_empty() and lab.dock != null:
			lab.dock.leave_scene()
	_show_slot(slot_id)
	list.reveal(slot_id)


func selected_slot() -> String:
	return _selected_slot


func _show_slot(slot_id: String) -> void:
	var slot := lab.catalog.slot(slot_id)
	if slot.is_empty():
		return
	_selected_slot = slot_id
	_title.text = str(slot["name"])
	_title.tooltip_text = str(slot["target"])
	_slot_id.text = slot_id
	_where.text = str(slot["where"])
	_show_source(slot)
	_fill_scenes(slot_id)
	var planned := lab.doc.planned(slot_id)
	_fill_current_list(slot["current"])
	_planned_edit.text = "、".join(planned)
	_fill_planned_list(planned)
	_planned_row.visible = list.is_pending(slot_id)
	_planned_label.text = "挑了 %s，還沒套用" % "、".join(planned)
	_manual_check.set_pressed_no_signal(lab.doc.is_manual(slot_id))
	_fill_list(_candidate_list, _candidate_hidden, slot["candidates"], planned)
	_show_review()
	_show_versions(deck.active_id if deck.has_version(deck.active_id) and deck.active_id == TRY and not _trying.is_empty() else NOW)


# ---------------------------------------------------------------------------
# 新舊對照
# ---------------------------------------------------------------------------

## 目前位置的版本：舊的（有存舊檔才有）、現在、備選（正在試的素材，或挑好的整組）。
func _show_versions(preferred := NOW) -> void:
	var slot := lab.catalog.slot(_selected_slot)
	var target := str(slot["target"])
	var level := lab.slot_volume_db(slot)
	var bus := lab.slot_bus(slot)
	var versions: Array[Dictionary] = []
	if lab.old_sounds.has(target):
		var old_assets := lab.old_sounds.assets(target)
		versions.append({"id": OLD, "title": "舊的", "role": &"muted", "note": _assets_note(old_assets), "tip": _assets_tip(old_assets),
			"streams": lab.old_sounds.streams(target), "volume_db": level + lab.old_sounds.match_db(target), "bus": bus})
	var current: Array = slot["current"]
	versions.append({"id": NOW, "title": "現在", "role": &"accent", "note": _assets_note(current) if not current.is_empty() else "程式合成的退路音", "tip": _assets_tip(current),
		"streams": lab.slot_streams(slot), "volume_db": level, "bus": bus})
	var tried := PackedStringArray([_trying]) if not _trying.is_empty() else (lab.doc.planned(_selected_slot) if list.is_pending(_selected_slot) else PackedStringArray())
	versions.append({"id": TRY, "title": "備選", "role": &"objective", "note": _assets_note(tried), "tip": _assets_tip(tried),
		"streams": _previews(tried), "volume_db": level, "bus": bus})
	deck.set_versions(versions, preferred)


func _previews(ids: PackedStringArray) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for id in ids:
		var stream := lab.catalog.load_preview(id) if lab.catalog.has_preview(id) else null
		if stream != null and stream.get_length() > 0.0:
			out.append(stream)
	return out


func _assets_note(ids: Array) -> String:
	return "" if ids.is_empty() else lab.asset_title(str(ids[0])) + ("，共 %d 個素材" % ids.size() if ids.size() > 1 else "")


func _assets_tip(ids: Array) -> String:
	return "\n".join(ids.map(func(id: Variant) -> String: return "%s　%s" % [id, lab.asset_title(str(id))]))


func _on_deck_played(version: String) -> void:
	if version == NOW and lab.review.mark_heard(_selected_slot, list.signature(_selected_slot)):
		list.update_slot(_selected_slot)
		lab.update_progress()


## 試聽清單裡的一個素材：放進對照台的「備選」並播出來。
func _try(assets: ItemList, index: int) -> void:
	var id: Variant = assets.get_item_metadata(index)
	if id == null:
		return
	_trying = str(id)
	_show_versions(TRY)
	if not deck.has_version(TRY):
		lab.notify("%s 沒有預聽檔。%s" % [id, SoundLab.PREVIEW_HINT])
		_trying = ""
		return
	deck.play(TRY)


## 播放遊戲裡現在的聲音（工具錄音也用這個）。
func _play_in_game() -> bool:
	return deck.play(NOW)


# ---------------------------------------------------------------------------
# 標記與備註
# ---------------------------------------------------------------------------

func _show_review() -> void:
	var current := list.state(_selected_slot)
	_verdict_ok.set_pressed_no_signal(current == SoundLabReviewLog.State.OK)
	_verdict_redo.set_pressed_no_signal(current == SoundLabReviewLog.State.REDO)
	_note.text = lab.review.note(_selected_slot)
	_note.placeholder_text = "備註：哪裡不對"


## 標記：「可以」存好就換下一個；「要再換」存好後游標跳到備註，按 Enter 才換下一個。已經是同一個標記就取消。
func set_verdict(value: String) -> void:
	if _selected_slot.is_empty():
		return
	var current := list.state(_selected_slot)
	var same := (value == SoundLabReviewLog.VERDICT_OK and current == SoundLabReviewLog.State.OK) or (value == SoundLabReviewLog.VERDICT_REDO and current == SoundLabReviewLog.State.REDO)
	if not lab.review.set_verdict(_selected_slot, "" if same else value, list.signature(_selected_slot)):
		lab.notify("標記沒有存成功，原因在執行紀錄裡。")
	list.update_slot(_selected_slot)
	lab.update_progress()
	_show_review()
	if same:
		return
	if value == SoundLabReviewLog.VERDICT_REDO:
		_note.grab_focus()
	else:
		_step(1)


func save_note() -> void:
	if _selected_slot.is_empty() or _note == null:
		return
	if _note.text.strip_edges() != lab.review.note(_selected_slot):
		lab.review.set_note(_selected_slot, _note.text.strip_edges(), list.signature(_selected_slot))
		list.update_slot(_selected_slot)


func _submit_note() -> void:
	save_note()
	_note.release_focus()
	_step(1)


# ---------------------------------------------------------------------------
# 畫面舞台
# ---------------------------------------------------------------------------

func _fill_scenes(slot_id: String) -> void:
	var scenes := StageScenes.shared()
	_scene_option.clear()
	for id in scenes.scenes_for_slot(slot_id):
		_scene_option.add_item(str(scenes.scene(id).get("name", id)))
		_scene_option.set_item_metadata(_scene_option.item_count - 1, id)
	var has_scene := _scene_option.item_count > 0
	_scene_option.visible = has_scene
	_scene_option.disabled = not has_scene
	_scene_button.disabled = not has_scene
	_scene_note.visible = not has_scene
	var reason := scenes.slot_reason(slot_id)
	_scene_note.text = "" if has_scene else "沒有畫面：%s" % (reason if not reason.is_empty() else "尚未登記情境")


## 用對照台選中的版本在舞台上演一次。
func play_active_in_stage() -> bool:
	deck.stop()
	match deck.active_id:
		OLD:
			return await play_in_stage_with_old()
		TRY:
			return await play_in_stage(_trying) if not _trying.is_empty() else await play_in_stage_with_planned()
	return await play_in_stage("")


func play_in_stage_with_old() -> bool:
	if not _stage_ready():
		return false
	var slot := lab.catalog.slot(_selected_slot)
	var target := str(slot["target"])
	var streams := lab.old_sounds.streams(target)
	if streams.is_empty():
		lab.notify("這個位置沒有舊音。")
		return false
	return await _run_stage({StringName(target): {"streams": streams, "volume_db": lab.slot_volume_db(slot) + lab.old_sounds.match_db(target)}})


## 在畫面舞台執行這個位置的情境。candidate 是素材編號時，這個位置的聲音暫時換成它的預聽檔。回傳是否完整跑完。
func play_in_stage(candidate: String) -> bool:
	if not _stage_ready():
		return false
	var preview := {}
	if not candidate.is_empty():
		var slot := lab.catalog.slot(_selected_slot)
		if str(slot["kind"]) == "music":
			lab.notify("音樂在「音樂與環境音」分頁試。")
			return false
		var stream := lab.catalog.load_preview(candidate)
		if stream == null:
			lab.notify("%s 沒有預聽檔。%s" % [candidate, SoundLab.PREVIEW_HINT])
			return false
		preview[StringName(str(slot["target"]))] = stream
		lab.notify("用 %s 試聽，沒有寫入。" % candidate)
	return await _run_stage(preview)


## 在畫面舞台執行這個位置的情境，聲音換成「預計換成」的整組素材（每次輪流用）；沒有可試聽的素材時只提示。回傳是否完整跑完。
func play_in_stage_with_planned() -> bool:
	if not _stage_ready():
		return false
	var slot := lab.catalog.slot(_selected_slot)
	if str(slot["kind"]) == "music":
		lab.notify("音樂在「音樂與環境音」分頁試。")
		return false
	var planned := lab.doc.planned(_selected_slot)
	var streams: Array[AudioStream] = []
	for aid in planned:
		var stream := lab.catalog.load_preview(aid) if lab.catalog.has_preview(aid) else null
		if stream != null:
			streams.append(stream)
	if streams.is_empty():
		lab.notify("挑好的素材都沒有預聽檔。" + SoundLab.PREVIEW_HINT if not planned.is_empty() else "還沒挑素材。先在備選或搜尋裡挑一個。")
		return false
	lab.notify("用挑好的 %d 個素材試聽，沒有寫入。" % streams.size())
	return await _run_stage({StringName(str(slot["target"])): streams})


func _stage_ready() -> bool:
	if _selected_slot.is_empty() or _scene_option.item_count == 0:
		lab.notify("這個位置沒有畫面情境。")
		return false
	if lab.dock == null:
		lab.notify("畫面舞台沒有開啟。")
		return false
	return true


func _run_stage(preview: Dictionary) -> bool:
	return await lab.dock.play_scene(str(_scene_option.get_item_metadata(_scene_option.selected)), preview)


func play_in_stage_with_candidate() -> bool:
	var picked := selected_assets()
	if picked.is_empty():
		lab.notify("先選一個備選素材。")
		return false
	return await play_in_stage(picked[0])


# ---------------------------------------------------------------------------
# 素材清單
# ---------------------------------------------------------------------------

## 只列出有預聽檔的素材（最多 max_shown 個，0 = 不限）；被隱藏的個數寫在清單上方。
func _fill_list(assets: ItemList, hidden: Label, ids: Array, planned: PackedStringArray, max_shown := 0) -> void:
	assets.clear()
	var split := lab.catalog.split_by_preview(ids)
	hidden.visible = int(split["hidden"]) > 0
	hidden.text = lab.hidden_assets_note(int(split["hidden"]))
	for aid: String in split["shown"]:
		if max_shown > 0 and assets.item_count >= max_shown:
			break
		_add_asset(assets, aid, lab.asset_line(aid))
		if planned.has(aid):
			assets.set_item_icon(assets.item_count - 1, SoundLabTheme.mark(SoundLabTheme.Mark.PENDING))


func _add_asset(assets: ItemList, aid: String, text: String) -> void:
	assets.add_item(text)
	var index := assets.item_count - 1
	assets.set_item_metadata(index, aid)
	var a := lab.catalog.asset(aid)
	assets.set_item_tooltip(index, "%s\n%s／%s\n%s" % [aid, a.get("pack", ""), a.get("file", ""), a.get("desc", "")])


func _add_placeholder(assets: ItemList, text: String) -> void:
	assets.add_item(text)
	assets.set_item_disabled(assets.item_count - 1, true)
	assets.set_item_selectable(assets.item_count - 1, false)
	assets.set_item_custom_fg_color(assets.item_count - 1, SoundLabTheme.muted())


## 遊戲現在用的素材；沒有預聽檔的也列出（原始檔不一定在這台電腦上）。
func _fill_current_list(ids: Array) -> void:
	_current_list.clear()
	for aid: String in ids:
		_add_asset(_current_list, aid, lab.asset_detail(aid))
	if ids.is_empty():
		_add_placeholder(_current_list, "程式合成的退路音，沒有素材檔")


## 挑好的素材全部列出；沒有預聽檔或目錄找不到的也列出並標明（不隱藏使用者自己的挑選）。
func _fill_planned_list(ids: PackedStringArray) -> void:
	_planned_list.clear()
	if ids.is_empty():
		_add_placeholder(_planned_list, "還沒挑")
	for aid in ids:
		var missing := lab.catalog.assets.has(aid) and not lab.catalog.has_preview(aid)
		_add_asset(_planned_list, aid, lab.asset_detail(aid) + ("　沒有預聽檔" if missing else ""))


func _fill_search() -> void:
	var code := str(_category.get_item_metadata(_category.selected)) if _category.selected > 0 else ""
	_fill_list(_search_list, _search_hidden, lab.catalog.search(_search_edit.text, code, SEARCH_MATCH_LIMIT), lab.doc.planned(_selected_slot), SEARCH_SHOW_LIMIT)


func _active_list() -> ItemList:
	return _candidate_list if _result_tabs.current_tab == 0 else _search_list


func selected_assets() -> PackedStringArray:
	var result := PackedStringArray()
	for index in _active_list().get_selected_items():
		if _active_list().get_item_metadata(index) != null:
			result.append(str(_active_list().get_item_metadata(index)))
	return result


func _open_clip_editor() -> void:
	var ids := selected_assets()
	if ids.is_empty():
		lab.notify("先選要擷取的素材。")
		return
	deck.stop()
	lab.open_clip_editor(ids[ids.size() - 1])


## 切到「搜尋全部素材」並搜尋這個編號（新擷取的素材立刻看得到）。
func show_in_search(asset_id: String) -> void:
	_result_tabs.current_tab = 1
	_category.select(0)
	_search_edit.text = asset_id
	_fill_search()


## 把這個素材設成目前選中位置的預計使用（取代原有的）；沒選位置或寫入失敗回傳 false。
func plan_asset(asset_id: String) -> bool:
	if _selected_slot == "":
		return false
	var ok := lab.doc.set_planned(_selected_slot, PackedStringArray([asset_id]))
	refresh()
	return ok


## 把選中的素材設成（或加到）這個位置的預計使用，立刻寫回位置清單文件。
func _pick(append: bool) -> void:
	if _selected_slot == "":
		lab.notify("先選一個位置。")
		return
	var ids := selected_assets()
	if ids.is_empty():
		lab.notify("先選要用的素材。")
		return
	var result := PackedStringArray()
	if append:
		result.append_array(lab.doc.planned(_selected_slot))
	for aid in ids:
		if not result.has(aid):
			result.append(aid)
	_write_planned(result)


func _on_planned_submitted(text: String) -> void:
	var ids := PackedStringArray()
	for match in RegEx.create_from_string(PlacementDoc.ASSET_PATTERN).search_all(text):
		var aid := match.get_string()
		if lab.catalog.assets.has(aid):
			ids.append(aid)
		else:
			lab.notify("素材目錄沒有 %s，已略過" % aid)
	_write_planned(ids)


func _write_planned(ids: PackedStringArray) -> void:
	if _selected_slot == "":
		return
	if lab.doc.set_planned(_selected_slot, ids):
		lab.notify("%s：%s" % [_title.text, "挑了 " + "、".join(ids) if not ids.is_empty() else "已取消挑選"])
	else:
		lab.notify("沒有寫進位置清單文件（%s），原因在執行紀錄裡。" % _selected_slot)
	_show_slot(_selected_slot)
	list.update_slot(_selected_slot)
	lab.update_progress()


func _on_manual_toggled(pressed: bool) -> void:
	if _selected_slot == "":
		return
	if lab.doc.set_manual(_selected_slot, pressed):
		lab.notify("%s：%s" % [_title.text, "套用時會略過" if pressed else "套用時不再略過"])
	_show_slot(_selected_slot)
	list.update_slot(_selected_slot)
	lab.update_progress()


# ---------------------------------------------------------------------------
# 來源與音量微調
# ---------------------------------------------------------------------------

func _show_source(slot: Dictionary) -> void:
	var target := StringName(str(slot["target"]))
	var licenses := _license_packs()
	if slot["kind"] == "music":
		var track := Music.track_def(target)
		_source.text = "音樂檔 %s，來自 %s（%s）" % [track.get("file", "（無）"), track.get("pack", "（未登記）"), licenses.get(str(track.get("pack", "")), "授權未登記")]
		_volume_slider.editable = false
		_volume_value.text = "—"
		_volume_slider.tooltip_text = "音樂的音量在「音樂與環境音」分頁調"
		return
	var source := Sfx.source_of(target)
	var failed: PackedStringArray = Sfx.bank().failed_files().get(target, PackedStringArray())
	var packs := PackedStringArray()
	for pack in Sfx.bank().packs_of(target):
		packs.append("%s（%s）" % [pack, licenses.get(pack, "授權未登記")])
	var seconds := 0.0
	for stream: AudioStream in Sfx.bank().variants(target):
		seconds = maxf(seconds, stream.get_length())
	match source:
		&"file":
			_source.text = "%d 個音效檔，最長 %.2f 秒，來自 %s" % [Sfx.bank().variants(target).size(), seconds, "、".join(packs)]
		&"synth":
			_source.text = "程式合成音，沒有音效檔"
		_:
			_source.text = "音效庫沒有這個聲音"
	if not failed.is_empty():
		_source.text += "　讀不到：" + "、".join(failed)
	_volume_slider.editable = Sfx.bank().has_files(target)
	_volume_slider.tooltip_text = "拖動立刻改變音量"
	_volume_slider.set_value_no_signal(Sfx.bank().volume_db(target))
	_volume_value.text = "%+.1f dB" % Sfx.bank().volume_db(target)


## 授權包 id → 授權名稱（從授權登記讀；開發機才有）。
func _license_packs() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets_src/audio/LICENSES.json")) if FileAccess.file_exists("res://assets_src/audio/LICENSES.json") else {}
	var result := {}
	if typeof(parsed) == TYPE_DICTIONARY:
		for pack: String in (parsed as Dictionary).keys():
			result[pack] = str((parsed[pack] as Dictionary).get("license", ""))
	return result


func _on_volume_changed(value: float) -> void:
	var slot := lab.catalog.slot(_selected_slot)
	if slot.is_empty() or slot["kind"] == "music":
		return
	var def: Variant = Sfx.bank().all_defs().get(str(slot["target"]))
	if typeof(def) == TYPE_DICTIONARY:
		(def as Dictionary)["volume_db"] = value
		_volume_value.text = "%+.1f dB" % value
		_show_versions(deck.active_id)
		lab.notify("%s 的音量改成 %+.1f dB，還沒存。" % [slot["name"], value])


## 預覽或儲存這個位置的音量微調到 data/audio/sound_bank.json（先備份成 .bak）。
func save_volume(dry_run: bool) -> Dictionary:
	var slot := lab.catalog.slot(_selected_slot)
	if slot.is_empty() or slot["kind"] == "music":
		lab.notify("先選一個音效位置")
		return {}
	var value := _volume_slider.value
	var result := AudioDataWriter.apply(SoundBank.PATH, [{"path": ["sounds", str(slot["target"]), "volume_db"], "value": value}], dry_run)
	if not (result["errors"] as PackedStringArray).is_empty():
		lab.notify("沒有寫入：" + "；".join(result["errors"]))
	elif (result["diff"] as PackedStringArray).is_empty():
		lab.notify("和資料檔一樣，沒有差異")
	else:
		lab.notify(("（預覽）" if dry_run else "已儲存，備份在 %s：" % result["backup"]) + "；".join(result["diff"]))
	return result
