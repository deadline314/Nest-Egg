class_name UiScreensSuite
extends TestSuite
## 介面畫面（NE-36）：主選單與難度卡片、圖鑑卡片牆、暫停資訊、死亡畫面、結算逐項顯示。


# GUI input, layout and focus are processed on idle frames, independent of physics.
func frames(count: int) -> void:
	for i in count:
		await runner.get_tree().process_frame


func run() -> void:
	_test_volume_names()
	await _test_pause_fits()
	await _test_game_boots_to_menu()
	await _test_main_menu()
	await _test_title_mixed_input()
	await _test_title_language()
	await _test_overwrite_prompt_language()
	await preload("res://tests/helpers/radio_prompt_checks.gd").run(self)
	await preload("res://tests/helpers/destination_prompt_checks.gd").run(self)
	await _test_codex()
	await _test_defeat_card_language()
	await preload("res://tests/helpers/codex_replay_checks.gd").run(self)
	await _test_pause_info()
	await _test_pause_language()
	await _test_pause_retry_copy()
	await _test_pause_settings_overlay()
	await _test_main_menu_overlays()
	await _test_menu_rows()
	await _test_difficulty_cards_never_overlap()
	await _test_chapter_card_under_pause()
	await _test_fullscreen_setting()
	await _test_story_language_preference()
	await _test_death_screen()
	await _test_death_language()
	await _test_victory_screen()
	await _test_release_victory_layout()
	await preload("res://tests/helpers/controller_screen_checks.gd").run(self)
	await preload("res://tests/helpers/navigation_consistency_checks.gd").run(self)
	await preload("res://tests/helpers/inventory_device_checks.gd").run(self)
	await preload("res://tests/helpers/inventory_layout_checks.gd").run(self)
	await preload("res://tests/helpers/settings_device_checks.gd").run(self)
	await _test_hd_portrait()
	await _test_side_portrait()
	await ContextualUiChecks.run(self)
	await ContextualPriorityChecks.run(self)
	await preload("res://tests/helpers/hover_coverage_checks.gd").run(self)
	await preload("res://tests/helpers/title_scene_checks.gd").run(self)
	await preload("res://tests/helpers/speaker_portraits_checks.gd").run(self)


## 進入點啟動後一定要出現主選單（預載或資料出錯曾讓 F5 只剩黑畫面）。
func _test_game_boots_to_menu() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	runner.add_child(main)
	var menu: MainMenu = null
	for i in 240:
		await frames(1)
		for child in main.get_children():
			if child is MainMenu:
				menu = child
		if menu != null:
			break
	check(menu != null, "the entry scene shows the main menu instead of a black screen")
	runner.remove_child(main)
	main.queue_free()
	await frames(2)


func _test_main_menu() -> void:
	var menu := MainMenu.new()
	var started: Array[DifficultyData] = []
	menu.start_requested.connect(func(d: DifficultyData) -> void: started.append(d))
	runner.add_child(menu)
	await frames(4)
	check(menu._main_page.visible and not menu._difficulty_page.visible, "主選單先顯示選單頁")
	check(menu._cards.size() == GameState.difficulties.size(), "每個難度一張卡片")
	check(menu._dev_button != null and menu._dev_button.is_visible_in_tree() and not menu._dev_button.tooltip_text.is_empty(), "除錯版主選單有開發工具按鈕，並有說明")
	menu._dev_button.pressed.emit()
	check(DevMenu.is_open, "按開發工具按鈕開出開發工具選單")
	DevMenu.close()
	menu._open_difficulty()
	await frames(2)
	check(menu._difficulty_page.visible, "開始任務會進入難度選擇")
	var hardcore := GameState.difficulties[GameState.difficulties.size() - 1]
	menu._cards[GameState.difficulties.size() - 1].pressed.emit()
	menu._on_start()
	menu._on_start()
	check(started.is_empty(), "先推鏡頭，不是一按就換畫面")
	await motion(menu._scene.push_seconds() * MainMenu.HAND_OVER + 0.3)
	check(started.size() == 1 and started[0] == hardcore, "選了哪張卡片就以那個難度開始，連按兩下也只開始一次")
	await motion(menu._scene.push_seconds() + MainMenu.RETURN_AFTER)
	check(menu._ui.modulate.a == 1.0 and menu._scene.camera.zoom == Vector2.ONE and menu._confirm_button.has_focus(), "沒有走成的話鏡頭和選項都回來")
	var back_event := InputEventAction.new()
	back_event.action = &"ui_cancel"
	back_event.pressed = true
	menu._unhandled_input(back_event)
	check(menu._main_page.visible, "取消鍵回到選單頁")
	menu.queue_free()
	await frames(2)
	GameState.difficulty = GameState.difficulties[1]


func _test_title_mixed_input() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_pad := InputBindings.using_gamepad
	var previous_device := InputBindings.active_device
	Settings.set_reduce_ui_motion(true)
	var menu := MainMenu.new()
	runner.add_child(menu)
	await frames(4)
	var hovered := menu._menu_list.get_child(1) as Button
	var pointer := InputEventMouseMotion.new()
	pointer.position = hovered.get_global_rect().get_center()
	pointer.global_position = pointer.position
	pointer.relative = Vector2(10, 2)
	runner.get_viewport().push_input(pointer, true)
	await frames(2)
	check(menu._hint.text == hovered.tooltip_text and hovered.has_focus(),
		"the pointer selects the option it is on, so only one row is inverted")
	var keyboard := InputEventKey.new()
	keyboard.keycode = KEY_UP
	keyboard.physical_keycode = KEY_UP
	keyboard.pressed = true
	runner.get_viewport().push_input(keyboard, true)
	await frames(2)
	check(menu._start_button.has_focus() and menu._hint.text == menu._start_button.tooltip_text,
		"the keyboard moves on from the row the pointer selected")
	keyboard = keyboard.duplicate()
	keyboard.pressed = false
	runner.get_viewport().push_input(keyboard, true)
	pointer = pointer.duplicate()
	pointer.position += Vector2.ONE
	pointer.global_position = pointer.position
	runner.get_viewport().push_input(pointer, true)
	await frames(2)
	check(menu._hint.text == hovered.tooltip_text, "moving within the same row selects it again")
	menu._start_button.grab_focus()
	check(menu._hint.text == menu._start_button.tooltip_text, "the description follows the selected row")
	var confirm := InputEventJoypadButton.new()
	confirm.device = 999
	confirm.button_index = JOY_BUTTON_A
	confirm.pressed = true
	runner.get_viewport().push_input(confirm, true)
	await frames(2)
	confirm = confirm.duplicate()
	confirm.pressed = false
	runner.get_viewport().push_input(confirm, true)
	await frames(2)
	check(menu._difficulty_page.visible, "controller confirm launches the focused action")
	menu.queue_free()
	await frames(2)
	Settings.set_reduce_ui_motion(previous_motion)
	InputBindings._set_device(previous_pad, previous_device)


## 主選單背景裡當舖的牆從這裡開始（畫面座標）。
const WALL := 204.0


func _test_title_language() -> void:
	var previous_language := Story.language
	var previous_scale := Settings.get_ui_text_scale()
	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_pad := InputBindings.using_gamepad
	var previous_device := InputBindings.active_device
	Settings.set_ui_text_scale(1.2)
	Settings.set_reduce_ui_motion(true)
	for entry: Array in [["zh", "開始任務", "硬核", "檢查點回復生命　沒有"],
			["ja", "任務を始める", "ハードコア", "チェックポイントで回復　なし"],
			["en", "Start mission", "Hardcore", "Checkpoint healing: No"]]:
		Story.language = entry[0]
		InputBindings._set_device(false)
		var menu := MainMenu.new()
		menu.continue_available = true
		menu.continue_level = "res://data/levels/ch1_street.tres"
		runner.add_child(menu)
		await frames(4)
		check(menu._continue_button.has_focus() and menu._menu_list.get_global_rect().end.x <= WALL and menu._hint.get_global_rect().end.y <= menu._menu_legend.get_global_rect().position.y,
				"the place to continue from wraps instead of pushing the options onto the wall (%s, %.0f)" % [entry[0], menu._menu_list.get_global_rect().end.x])
		menu._start_button.grab_focus()
		check(menu._hint.get_global_rect().end.y <= menu._menu_legend.get_global_rect().position.y,
				"at 120 percent with Continue, focus help has its own row " + entry[0])
		var dev := menu._dev_button
		check(dev == null or not dev.get_global_rect().intersects(menu._scene._sign.get_global_rect()) and dev.get_global_rect().end.x <= menu._ui.size.x + 0.5,
				"at 120 percent the developer button stays on screen and off the shop sign " + entry[0])
		check(menu._menu_list.get_global_rect().end.x <= WALL, "the options stay over the water, clear of the shop (%s, %.0f)" % [entry[0], menu._menu_list.get_global_rect().end.x])
		check(menu._start_button.text == entry[1] and menu._hint.text == menu._start_button.tooltip_text,
				"new game action and focus hint use the title language " + entry[0])
		menu._open_difficulty()
		await frames(6)
		var card := menu._cards.back() as UiCard
		var last := card.content.get_child(card.content.get_child_count() - 1) as Label
		var title := card.content.get_child(0) as Label
		var description := card.content.get_child(1) as Label
		check(title.text == entry[2] and last.text == entry[3] and description.text == card.tooltip_text,
				"visible difficulty and its hover use the same locale and authored settings " + entry[0])
		InputBindings._set_device(true, 999)
		check(menu._difficulty_legend.text.contains(InputBindings.primary_label(&"ui_left"))
				and menu._menu_legend.text.contains(InputBindings.primary_label(&"ui_up")),
				"title legends follow the active device and correctly distinguish horizontal and vertical pages")
		check(card.get_global_rect().end.x <= menu._ui.size.x + 0.5
				and card.get_global_rect().end.y <= menu._confirm_button.get_global_rect().position.y + 0.5
				and last.get_global_rect().end.x <= card.get_global_rect().end.x + 0.5,
				"localized card, stats and action buttons fit at 120 percent " + entry[0])
		menu.queue_free()
		await frames(2)
	InputBindings._set_device(previous_pad, previous_device)
	Settings.set_ui_text_scale(previous_scale)
	Settings.set_reduce_ui_motion(previous_motion)
	Story.language = previous_language


func _test_defeat_card_language() -> void:
	var old_unlocks := DefeatCodex.unlocked_ids()
	var old_persist := DefeatCodex.persist
	var old_language := Story.language
	DefeatCodex.persist = false
	DefeatCodex.restore_unlocked([])
	var definition := JSON.parse_string(FileAccess.get_file_as_string(DefeatCodex.CARDS_PATH)) as Dictionary
	var source_cards := DefeatCodex.get_all_cards()
	check(DefeatCodex.get_all_cards("invalid") == source_cards, "unknown archive language preserves the source cards")
	for language: String in ["en", "ja"]:
		Story.language = language
		var cards := DefeatCodex.get_all_cards(language)
		check(cards.size() == definition["cards"].size(), "every authored defeat remains listed in " + language)
		for index in cards.size():
			var source_card := source_cards[index]
			var expected: Dictionary = definition["cards"][index]
			var card := cards[index]
			check(card["id"] == source_card["id"] and card["number"] == source_card["number"]
					and card["title"] == expected.get("title_" + language, "")
					and card["text"] == expected.get("text_" + language, "")
					and card["hint"] == expected.get("hint_" + language, ""),
					"localized card preserves the identity, text and strategy for %s/%s" % [card["id"], language])
		var unlocked := DefeatCodex.unlock(&"grunt_shot", language)
		var codex := CodexScreen.new()
		runner.add_child(codex)
		await frames(3)
		check(codex._detail_title.text == unlocked["title"] and codex._detail_text.text == UiKit.keep_tail(unlocked["text"])
				and codex._first_card.tooltip_text == unlocked["hint"],
				"the actual archive detail and Hover use the same strategy as the death unlock in " + language)
		check(DefeatCodex.unlocked_ids() == [&"grunt_shot"] and unlocked["number"] == source_cards[0]["number"],
				"translation does not change the real unlock or the saved card ID")
		codex.queue_free()
		await frames(2)
	Story.language = "en"
	# 攻略已經改短（NE-556），捲動要用一段夠長的敘事句測，確認長內容仍可捲到底。
	var long_card := DefeatCodex.unlock(&"yong_baton", "en").duplicate()
	long_card["text"] = (str(long_card["text"]) + " ").repeat(8)
	await _check_localized_recovery_card(long_card)
	DefeatCodex.restore_unlocked(old_unlocks)
	DefeatCodex.persist = old_persist
	Story.language = old_language


func _check_localized_recovery_card(card: Dictionary) -> void:
	var previous_scale := Settings.get_ui_text_scale()
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_ui_text_scale(1.2)
	Settings.set_reduce_ui_motion(true)
	var screen := DeathScreen.new()
	screen.setup(card, true)
	runner.add_child(screen)
	await frames(8)
	var view := screen.get_viewport().get_visible_rect()
	var focused := screen.get_viewport().gui_get_focus_owner() as Button
	check(focused != null and view.encloses(focused.get_global_rect())
			and view.encloses(screen._hint_slot.get_global_rect()),
			"the longer localized card leaves the focused retry and its help on screen")
	var scroll := screen._file_scroll
	var bar := scroll.get_v_scroll_bar()
	check(bar.max_value > bar.page, "the full Yong tactic can be scrolled at 120%")
	var first := scroll.scroll_vertical
	var down := InputEventAction.new()
	down.action = &"ui_page_down"
	down.pressed = true
	screen._unhandled_input(down)
	await frames(2)
	check(scroll.scroll_vertical > first and focused != null and focused.has_focus(),
			"scrolling through the tactic keeps the recovery choice focused")
	screen.queue_free()
	await frames(2)
	Settings.set_ui_text_scale(previous_scale)
	Settings.set_reduce_ui_motion(previous_motion)


func _test_codex() -> void:
	var previous_unlocks := DefeatCodex.unlocked_ids()
	var definitions := DefeatCodex.get_all_cards()
	var longest := 0
	for i in definitions.size():
		if str(definitions[i]["hint"]).length() > str(definitions[longest]["hint"]).length(): longest = i
	# Real unlocked details resize the wall after focus; keep progress changes in memory.
	DefeatCodex.restore_unlocked([definitions.front()["id"], definitions.back()["id"], definitions[longest]["id"]])
	var codex := CodexScreen.new()
	runner.add_child(codex)
	await frames(3)
	check(codex._first_card != null, "圖鑑有卡片可以聚焦")
	check(codex._detail_title.text != "", "圖鑑一開始就顯示第一張卡片的詳情")
	var wall := codex._defeat_body.get_child(0) as ScrollContainer
	var bar := wall.get_v_scroll_bar()
	check(bar.max_value <= bar.page or (bar.is_visible_in_tree() and bar.size.x > 0), "overflowing defeat cards expose a visible scrollbar")
	var grid := wall.get_child(0)
	var last_card := grid.get_child(grid.get_child_count() - 1) as Control
	last_card.grab_focus()
	await frames(3)
	check(wall.get_global_rect().grow(1).encloses(last_card.get_global_rect()), "focusing the last real defeat card scrolls the entire card into view")
	var selected_scroll := wall.scroll_vertical
	codex._tabs[1].grab_focus()
	wall.queue_sort()
	await frames(3)
	check(codex._tabs[1].has_focus() and wall.scroll_vertical == selected_scroll, "relayout does not steal focus or scroll back after focus leaves the card wall")
	var long_card := grid.get_child(longest) as Control
	long_card.grab_focus()
	await frames(3)
	var back := codex._legend.get_parent().get_children().back() as Control
	var view := codex.get_viewport_rect()
	check(view.encloses(codex._legend.get_global_rect()) and view.encloses(back.get_global_rect()), "the longest real unlocked guide keeps the legend (with its clickable back key) inside the page")
	check(codex._detail_hint.text == "攻略　" + str(definitions[longest]["hint"]), "long defeat guidance retains its complete authored text")
	check(codex._legend.text.contains("捲動說明") == codex._detail_overflows(), "the scroll hint appears only when the guide overflows its panel")
	var detail := codex._detail_hint.get_parent().get_parent() as ScrollContainer
	if detail != null:
		for i in 8:
			var down := InputEventAction.new()
			down.action = &"ui_page_down"
			down.pressed = true
			codex._unhandled_input(down)
			await frames(1)
	# 指南放得下就不必捲；放不下時 PageDown 要捲到底。
	var bar_d := detail.get_v_scroll_bar() if detail != null else null
	var at_end := bar_d != null and (bar_d.max_value <= bar_d.page or (detail.scroll_vertical > 0 and bar_d.value + bar_d.page >= bar_d.max_value - 1))
	check(at_end and codex._detail_hint.get_global_rect().end.y <= detail.get_global_rect().end.y + 1, "PageDown reaches the end of the real guide without cropping or shrinking text")
	codex._first_card.grab_focus()
	await frames(3)
	check(detail != null and detail.scroll_vertical == 0, "changing the selected card resets its reading position")
	check(codex._detail_overflows() or not codex._legend.text.contains("捲動說明"), "a guide that fits shows no scroll hint")
	var wheel_point := wall.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = wheel_point
	motion.global_position = wheel_point
	codex.get_viewport().push_input(motion, true)
	await frames(3)
	var before_wheel := wall.scroll_vertical
	var wheel := InputEventMouseButton.new()
	wheel.position = wheel_point
	wheel.global_position = wheel_point
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	codex.get_viewport().push_input(wheel, true)
	var wheel_position := wall.scroll_vertical
	wheel.pressed = false
	codex.get_viewport().push_input(wheel, true)
	await frames(3)
	check(wheel_position > before_wheel and wall.scroll_vertical >= wheel_position, "real wheel scrolling stays where the user moved it instead of following the old focus back")
	var previous_scale := Settings.get_ui_text_scale()
	Settings.set_ui_text_scale(1.0)
	await frames(3)
	last_card.grab_focus()
	await frames(3)
	Settings.set_ui_text_scale(1.2)
	await frames(3)
	check(last_card.has_focus() and wall.get_global_rect().grow(1).encloses(last_card.get_global_rect()), "changing text scale from 1.0 to 1.2 keeps the focused last card fully visible")
	var cards := DefeatCodex.get_all_cards()
	var locked: Dictionary = {}
	for card in cards:
		if not bool(card["unlocked"]):
			locked = card
			break
	if not locked.is_empty():
		codex._show_detail(locked)
		check(codex._detail_title.text == "？？？", "未解鎖的卡片顯示剪影，不洩漏內容")
	var closed := [false]
	codex.closed.connect(func() -> void: closed[0] = true)
	# 沒有另外的返回按鈕：按鍵列的「{ui_cancel} 返回」可以用滑鼠點。
	var back_item: Control = null
	for item: Control in codex._legend.get_children():
		if item.mouse_filter == Control.MOUSE_FILTER_STOP and Keycap.text_of(item.get_child(0)) == InputBindings.primary_label(&"ui_cancel"):
			back_item = item
	check(back_item != null and back_item.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "the codex legend's back key is clickable")
	if back_item != null:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = false
		back_item.gui_input.emit(click)
		await frames(3)
	check(closed[0], "clicking the back key in the legend closes the codex")
	if not closed[0]:
		codex._close()
	DefeatCodex.restore_unlocked(previous_unlocks)
	await frames(2)
	Settings.set_ui_text_scale(previous_scale)


## 每個音量滑桿的名稱與說明都要有三種語言（介面音量曾經漏翻，英文選單裡冒出中文）。
func _test_volume_names() -> void:
	for entry in Settings.AUDIO_BUSES:
		var bus := String(entry["bus"]).to_lower()
		check(SettingsScreen.COPY.has("audio_%s_label" % bus) and SettingsScreen.COPY.has("audio_%s_hint" % bus), "%s 音量有三種語言的名稱與說明" % bus)


## 三種語言、文字放到最大，暫停頁的兩欄都要留在畫面裡（日文放大時信用點曾經被切掉）。
func _test_pause_fits() -> void:
	var language := Story.language
	var scale := Settings.get_ui_text_scale()
	for code: String in ["zh", "ja", "en"]:
		for size: float in [1.0, 1.2]:
			Story.set_language(code)
			Settings.set_ui_text_scale(size)
			var menu := PauseMenu.new()
			menu.chapter = &"ch1_kasa"
			runner.add_child(menu)
			menu.open()
			await frames(4)
			var right := menu._info_panel.get_global_rect().end.x
			check(right <= menu._root.size.x and menu._info_panel.position.x >= menu._menu_panel.get_rect().end.x, "%s ×%.1f：暫停頁的右欄在畫面裡、不壓到選項（%.0f）" % [Story.language, size, right])
			menu.close()
			menu.queue_free()
	Settings.set_ui_text_scale(scale)
	Story.set_language(language)
	await frames(2)


func _test_pause_info() -> void:
	var menu := PauseMenu.new()
	menu.chapter = &"chapter_02"
	runner.add_child(menu)
	GameState.deaths = 4
	menu.open()
	# 數字會先跳動再停。
	await motion(UiFx.seconds("roll"))
	check(menu.status_text().contains("第二章"), "暫停畫面顯示目前章節")
	check(menu.status_text().contains("4"), "暫停畫面顯示回溯次數（%s）" % menu.status_text())
	check(menu._goal_label.text == "現在沒有任務。", "a pause without a quest says so instead of staying empty")
	menu.close()
	menu.queue_free()
	GameState.deaths = 0
	await frames(2)


func _test_pause_language() -> void:
	var original := Story.language
	var menu := PauseMenu.new()
	var training := load("res://data/levels/ch1_opening_roof.tres") as LevelData
	menu.skip_label = training.skip_label
	menu.skip_note = training.skip_note
	menu.skip_label_i18n = training.skip_label_i18n
	menu.skip_note_i18n = training.skip_note_i18n
	runner.add_child(menu)
	menu.open()
	await frames(3)
	var focused := menu._map_button
	focused.grab_focus()
	Story.set_language("en")
	await frames(4)
	check(menu._menu_panel._title_label.text == "Paused" and focused.text == "Map" and focused.has_focus(),
		"English pause labels retain the original map focus")
	check(menu.status_text().contains("Play time") and menu._goal_label.text == "No quest right now.",
		"English pause progress and the missing quest are localized")
	check((focused.tooltip_text.begins_with("See ") or focused.tooltip_text.contains(" See ")) and
		menu._menu_hints.text() == focused.tooltip_text, "English map focus hint follows the active device")
	menu._ask_skip()
	await frames(3)
	check(menu._skip_confirm._title_label.text == "Skip prologue" and menu._skip_keep.has_focus() and
		menu._skip_note_label.text.begins_with("Go straight back to the shop"),
		"English prologue confirmation reads authored facts and prioritizes the safe action")
	Story.set_language("ja")
	await frames(4)
	check(menu._skip_confirm._title_label.text == "序章をスキップ" and menu._skip_keep.has_focus() and
		menu._skip_note_label.text.begins_with("このまま店に戻って") and
		menu._skip_hints.text() == menu._skip_keep.tooltip_text,
		"Japanese updates the open confirmation without losing the safe focus")
	menu._cancel_skip()
	await frames(3)
	check(menu._skip_button.has_focus() and menu._skip_button.text == "序章をスキップ" and menu._map_button.text == "地図",
		"Returning to pause preserves the localized skip focus")
	menu.close()
	menu.queue_free()
	Story.set_language(original)
	await frames(3)

func _test_pause_retry_copy() -> void:
	var original_language := Story.language
	var original_checkpoint := GameState.has_checkpoint
	Story.language = "en"
	GameState.has_checkpoint = false
	var menu := PauseMenu.new()
	runner.add_child(menu)
	menu.open()
	await frames(4)
	var retry := menu._actions["retry"]
	retry.grab_focus()
	await frames(2)
	check(retry.text == "Restart area" and menu._menu_hints.text() == retry.tooltip_text,
			"fresh run pause shows actual area restart with accessible guidance")
	Story.language = "ja"
	await frames(4)
	check(retry.has_focus() and retry.text == "エリアの最初からやり直す" and menu._menu_hints.text() == retry.tooltip_text,
			"changing the language preserves the same area restart focus")
	menu.close()
	GameState.has_checkpoint = true
	menu.open()
	await frames(4)
	check(retry.text == "チェックポイントからやり直す" and retry.tooltip_text.contains("武器"),
			"reopening the same pause menu after a checkpoint names the saved destination")
	retry.grab_focus()
	await frames(2)
	check(menu._menu_hints.text() == retry.tooltip_text
			and menu._menu_hints.get_global_rect().end.x <= menu._info_panel.get_global_rect().position.x,
			"checkpoint help remains clear of the neighboring controls")
	menu.close()
	menu.queue_free()
	Story.language = original_language
	GameState.has_checkpoint = original_checkpoint
	await frames(3)


## 暫停選單開設定（NE-173）：設定蓋滿畫面、底下的選單隱藏且不能聚焦，關閉後焦點回到「設定」按鈕。
func _test_pause_settings_overlay() -> void:
	var menu := PauseMenu.new()
	runner.add_child(menu)
	menu.open()
	await frames(3)
	var settings_button := menu._menu_panel.body.get_children().filter(
		func(child: Node) -> bool: return child is Button and (child as Button).text == "設定")[0] as Button
	settings_button.grab_focus()
	check(menu.get_viewport().gui_get_focus_owner() == settings_button, "開設定前焦點在原本的設定按鈕")
	menu._open_settings()
	await frames(4)
	var settings := menu._settings
	check(settings.size.is_equal_approx(menu._root.size) and settings.size.x > 0.0, "暫停選單開的設定畫面佔滿整個畫面")
	check(not menu._menu_panel.visible and not menu._info_panel.visible, "設定開著時暫停選單的面板隱藏，不會疊在一起")
	var owner := menu.get_viewport().gui_get_focus_owner()
	check(owner != null and settings.is_ancestor_of(owner), "設定開著時焦點在設定裡")
	for key in [&"ui_down", &"ui_up", &"ui_down"]:
		var event := InputEventAction.new()
		event.action = key
		event.pressed = true
		Input.parse_input_event(event)
		await frames(2)
		var release := event.duplicate() as InputEventAction
		release.pressed = false
		Input.parse_input_event(release)
		await frames(1)
		owner = menu.get_viewport().gui_get_focus_owner()
		check(owner == null or settings.is_ancestor_of(owner), "設定開著時按上下只動設定裡的控制項")
	settings.close()
	# Overlay restoration and deferred focus run on idle frames, not physics ticks.
	await settings.tree_exited
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check(menu._menu_panel.visible and menu._info_panel.visible, "設定關閉後暫停選單還原")
	check(menu.get_viewport().gui_get_focus_owner() == settings_button, "設定關閉後焦點回到原本的「設定」按鈕")
	menu.close()
	menu.queue_free()
	await frames(2)


## 主選單開設定與圖鑑：同樣佔滿畫面，底下的主選單隱藏，關閉後還原。
func _test_main_menu_overlays() -> void:
	var menu := MainMenu.new()
	runner.add_child(menu)
	await frames(4)
	for opener in [menu._open_settings, menu._open_codex]:
		opener.call()
		await frames(3)
		var screen: Control = menu._ui.get_child(menu._ui.get_child_count() - 1)
		check(screen.size.is_equal_approx(menu._ui.size) and screen.size.x > 0.0, "主選單開的%s佔滿整個畫面" % screen.get_class())
		check(not menu._main_page.visible, "覆蓋畫面開著時主選單頁隱藏")
		screen.queue_free()
		await frames(3)
		check(menu._main_page.visible, "覆蓋畫面關閉後主選單頁還原")
	menu.queue_free()
	await frames(2)


## 難度卡片每次都並排：反覆進出，且從「影格剛開始」的時機進入（容器還沒排版）也不疊在一起。
func _test_difficulty_cards_never_overlap() -> void:
	var menu := MainMenu.new()
	runner.add_child(menu)
	await frames(4)
	for round in 10:
		await runner.get_tree().process_frame
		menu._open_difficulty()
		await runner.get_tree().create_timer(0.8).timeout
		var overlapping := false
		for i in menu._cards.size():
			for j in range(i + 1, menu._cards.size()):
				if menu._cards[i].get_global_rect().intersects(menu._cards[j].get_global_rect()):
					overlapping = true
		check(not overlapping, "第 %d 次進難度頁，三張卡片並排不重疊" % (round + 1))
		menu._on_back()
		await frames(2)
	menu.queue_free()
	await frames(2)


## 地點標示低於暫停選單，暫停時藏起來並凍結計時。
func _test_chapter_card_under_pause() -> void:
	check(UiLayers.CHAPTER_CARD < UiLayers.PAUSE and UiLayers.DIALOGUE < UiLayers.PAUSE and UiLayers.INVENTORY < UiLayers.PAUSE,
			"暫停選單疊在地點標示與章末畫面、對話、背包之上")
	var card := LocationMarker.new()
	card.place_name = "測試"
	runner.add_child(card)
	await frames(3)
	check(card._root.visible, "沒暫停時地點標示顯示")
	runner.get_tree().paused = true
	await frames(3)
	check(not card._root.visible, "暫停時地點標示不蓋在暫停選單上")
	runner.get_tree().paused = false
	await frames(3)
	check(card._root.visible, "取消暫停後地點標示還原")
	card.queue_free()
	await frames(2)


func _test_story_language_preference() -> void:
	check(Settings._started_from_tool(["--path", ".", "res://tools/screenshot.tscn"]) and not Settings._started_from_tool(["res://tests/smoke_test.tscn"]) and not Settings._started_from_tool([]),
			"tools keep their settings in memory, the game itself uses the player's file")
	var original := Settings.storage_path()
	Settings.use_storage("user://ui_story_language_preference.cfg")
	Settings.reset_display()
	var active := Story.language
	var screen := SettingsScreen.new()
	runner.add_child(screen)
	screen._tabs.current_tab = 2
	await frames(3)
	var menu := screen._story_language_option
	check(menu.item_count == StoryLocale.LANGUAGES.size() and menu.get_item_text(1) == "日本語",
			"display settings offer all supported story languages")
	menu.get_popup().index_pressed.emit(1)
	check(Settings.get_story_language() == "ja" and Story.language == active and screen._status.text.contains("重新啟動"),
			"choosing a language persists it for restart without resetting the current story")
	check(not Settings.set_story_language("unknown") and Settings.get_story_language() == "ja",
			"unsupported preferences cannot overwrite the saved language")
	Settings.save_now()
	Settings.use_storage(Settings.storage_path())
	check(Settings.get_story_language() == "ja", "the saved choice is read from disk")
	# 恢復預設是設定頁唯一的按鈕：鍵盤與手把的焦點往下走得到；按第一次只問，第二次才重設。
	screen._tabs.current_tab = 0
	await frames(2)
	var last_slider := screen._sliders.values().back() as Control
	check(last_slider.find_valid_focus_neighbor(SIDE_BOTTOM) == screen._reset_button, "focus moves down from the last setting to the reset button")
	screen._tabs.current_tab = 2
	await frames(2)
	screen._reset_button.grab_focus()
	screen._reset_button.pressed.emit()
	check(screen._reset_armed and screen._reset_button.text != "恢復預設" and Settings.get_story_language() == "ja",
			"the first reset press only asks and changes nothing")
	screen._reset_button.pressed.emit()
	check(Settings.get_story_language() == str(ProjectSettings.get_setting("nest_egg/story/language", StoryLocale.SOURCE_LANGUAGE)),
			"display reset restores the project's story language preference")
	screen.close()
	await frames(3)
	Settings.use_storage(original)


## 全螢幕（NE-172）：設定存檔與損毀退回、F11 切換、設定畫面勾選框跟著更新、恢復預設回視窗、顯示分頁可捲動。
func _test_fullscreen_setting() -> void:
	var original_path := Settings.storage_path()
	var test_path := "user://test_fullscreen.cfg"
	Settings.use_storage(test_path)
	check(not Settings.get_fullscreen(), "預設是視窗模式")
	Settings.set_value(Settings.DISPLAY_SECTION, "fullscreen", "yes")
	check(not Settings.get_fullscreen(), "設定檔內容損毀時退回視窗模式")

	var screen := SettingsScreen.new()
	runner.add_child(screen)
	await frames(3)
	check(screen._fullscreen != null and not screen._fullscreen.tooltip_text.is_empty(), "顯示分頁有全螢幕選項與說明")
	check(screen._tabs.get_tab_control(2) is ScrollContainer, "顯示分頁項目多時可以捲動")
	var back_bottom := screen.get_global_rect().end.y
	check(screen._tabs.get_global_rect().end.y <= back_bottom, "顯示分頁沒有把底下的按鈕擠出畫面")

	screen._fullscreen.button_pressed = true
	check(Settings.get_fullscreen(), "勾選全螢幕後設定生效")
	var f11 := InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	Settings._input(f11)
	check(not Settings.get_fullscreen() and not screen._fullscreen.button_pressed, "F11 切回視窗，設定畫面的勾選框跟著更新")
	Settings._input(f11)
	check(Settings.get_fullscreen() and screen._fullscreen.button_pressed, "F11 進全螢幕，勾選框跟著更新")
	Settings.save_now()
	Settings.use_storage(test_path)
	check(Settings.get_fullscreen(), "全螢幕設定存檔後重新讀取仍然保留")
	screen._tabs.current_tab = 4
	screen._fight_camera.button_pressed = true
	screen._damage_numbers.button_pressed = true
	check(Settings.get_fight_camera() and Settings.get_damage_numbers(), "遊戲玩法分頁的開關會存起來")
	screen._reset_current_tab()
	check(not Settings.get_fight_camera() and not screen._fight_camera.button_pressed and not screen._damage_numbers.button_pressed and Settings.get_fullscreen(), "恢復預設只重設遊戲玩法這一頁")
	screen._tabs.current_tab = 2
	screen._reset_current_tab()
	check(not Settings.get_fullscreen() and not screen._fullscreen.button_pressed, "恢復預設回到視窗模式")

	var window := runner.get_window()
	DisplayMode.ensure_scaling(window)
	check(window.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP
			and window.content_scale_size == DisplayMode.DESIGN_SIZE, "畫面以設計解析度等比放大填滿視窗")

	screen.close()
	Settings.use_storage(original_path)
	DirAccess.remove_absolute(test_path)
	await frames(2)


func _test_death_screen() -> void:
	GameState.deaths = 2
	var screen := DeathScreen.new()
	screen.setup({"number": 3, "title": "測試", "text": "文字", "hint": "提示", "is_new": true}, true)
	runner.add_child(screen)
	await frames(6)
	check(is_instance_valid(screen), "死亡畫面建立成功")
	var retried := [false]
	screen.retry_requested.connect(func() -> void: retried[0] = true)
	screen.retry_requested.emit()
	check(retried[0], "死亡畫面可以重來")
	# 缺欄位的卡片不應該出錯。
	var broken := DeathScreen.new()
	broken.setup({}, false)
	runner.add_child(broken)
	await frames(3)
	check(is_instance_valid(broken), "卡片資料缺欄位時仍能顯示")
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var reduced := DeathScreen.new()
	reduced.setup({}, true)
	runner.add_child(reduced)
	var card: UiPanel
	var animated_overlay := false
	for node in reduced.find_children("*", "", true, false):
		if node is UiPanel: card = node
		if node is ColorRect and node.material is ShaderMaterial and node.material.shader.resource_path == DeathScreen.NOISE_SHADER: animated_overlay = true
	check(card != null and card.scale == Vector2.ONE and card.modulate.a == 1.0, "減少介面動態時敗北卡片立即完整顯示")
	check(not animated_overlay, "減少介面動態時不播放敗北雜訊遮罩")
	Settings.set_reduce_ui_motion(previous_motion)
	reduced.queue_free()
	screen.queue_free()
	broken.queue_free()
	GameState.deaths = 0
	await frames(2)


func _test_death_language() -> void:
	var previous_lang := Story.language
	var previous_checkpoint := GameState.has_checkpoint
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	for entry: Array in [
			["en", false, true, "Restart area", "Go back to the entrance of this area."],
			["en", true, true, "Retry from checkpoint", "Go back to your last checkpoint."],
			["ja", false, false, "エリアの最初からやり直す", "このエリアの入口に戻ります。"],
			["zh", true, true, "從檢查點重來", "回到最近的檢查點"]]:
		Story.language = entry[0]
		GameState.has_checkpoint = entry[1]
		var screen := DeathScreen.new()
		screen.setup({}, entry[2])
		runner.add_child(screen)
		await frames(4)
		var retry := screen.get_viewport().gui_get_focus_owner() as Button
		var hint := screen.find_child("FocusHintBar", true, false) as FocusHintBar
		check(retry != null and retry.text == entry[3] and retry.tooltip_text == entry[4],
				"the death action names the actual available retry destination in " + entry[0])
		check(hint != null and hint.text() == entry[4], "death focus uses the same explanation as Hover")
		screen.queue_free()
		await frames(2)
	Story.language = previous_lang
	GameState.has_checkpoint = previous_checkpoint
	Settings.set_reduce_ui_motion(previous_motion)


func _test_victory_screen() -> void:
	var screen := VictoryScreen.new()
	screen.chapter = &"chapter_01"
	runner.add_child(screen)
	await frames(3)
	check(screen._rows.size() >= 6, "結算畫面有評價項目")
	check(screen._buttons[0].disabled, "逐項顯示期間按鈕先停用")
	var skip := InputEventAction.new()
	skip.action = &"ui_accept"
	skip.pressed = true
	screen._unhandled_input(skip)
	for i in 120:
		await runner.get_tree().physics_frame
		if not screen._buttons[0].disabled:
			break
	check(not screen._buttons[0].disabled, "按確認鍵可略過逐項顯示並啟用按鈕")
	for row in screen._rows:
		check(row.modulate.a > 0.99, "略過後所有項目都已顯示")
		break
	screen.queue_free()
	await frames(2)


func _test_release_victory_layout() -> void:
	var edition := CampaignEdition.current()
	var language := Story.language
	var scale := Settings.get_ui_text_scale()
	var reduced := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	for locale in ["zh", "en", "ja"]:
		Story.set_language(locale)
		for text_scale in [1.0, 1.2]:
			Settings.set_ui_text_scale(text_scale)
			for chapter_id in [&"ch1_kasa", &"ch2_heron", &"ch3_clearwater"]:
				CampaignEdition.override_current(edition.describe("through-" + String(chapter_id)))
				var screen := VictoryScreen.new()
				screen.chapter = chapter_id
				runner.add_child(screen)
				await frames(4)
				var teaser := screen._rows.back() as Label
				var notices := {"zh": "故事目前只做到這裡，進度已經存好了。", "en": "That's all of the story for now. Your progress is saved.",
					"ja": "物語は今のところここまでです。進行状況は保存しました。"}
				var separator := " " if locale == "en" else "　"
				var expected := str(Story.chapter_info(chapter_id).get("teaser", "")) + separator + str(notices[locale])
				var bounds := screen.get_global_rect()
				check(teaser.text == expected and teaser.get_visible_line_count() == teaser.get_line_count() and bounds.encloses(teaser.get_global_rect()), "release ending retains the complete %s %s teaser and edition notice at %.0f%%" % [chapter_id, locale, text_scale * 100])
				check(screen._buttons.all(func(button: Button) -> bool: return bounds.encloses(button.get_global_rect()) and not button.disabled), "release ending keeps both actions visible and usable for %s %s at %.0f%%" % [chapter_id, locale, text_scale * 100])
				var actions := {"zh": ["再玩一次", "回主選單"], "en": ["Play again", "Main menu"],
					"ja": ["もう一度遊ぶ", "メインメニューに戻る"]}
				check(screen._buttons[0].text == actions[locale][0] and screen._buttons[1].text == actions[locale][1],
					"release ending actions match the chosen language")
				screen.queue_free()
				await frames(2)
	CampaignEdition.override_current(edition)
	Story.set_language(language)
	Settings.set_ui_text_scale(scale)
	Settings.set_reduce_ui_motion(reduced)


## 角色高解析立繪（NE-215）：用骨架在子視窗以 2 倍解析度繪製、平滑濾鏡、只在可見時更新；找不到角色時不崩潰。
func _test_hd_portrait() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var portrait := HdPortrait.new()
	portrait.size = Vector2(192, 256)
	runner.get_tree().root.add_child(portrait)
	await frames(4)
	var viewport: SubViewport = null
	for node in portrait.find_children("*", "SubViewport", true, false):
		viewport = node
	check(viewport != null and viewport.size == Vector2i(384, 512), "the portrait renders at twice its display size (%s)" % [viewport.size if viewport != null else "none"])
	check(viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE, "the portrait only updates while visible")
	check(viewport.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "the portrait is drawn with smooth filtering, not pixel-scaled")
	var rigs := portrait.find_children("*", "CharacterRig", true, false)
	check(rigs.size() == 1 and (rigs[0] as CharacterRig).is_valid(), "the portrait is the real character rig (the same textures as in the game)")
	var scene_fill := LightKit.character_fill
	LightKit.character_fill = 1.75
	await frames(2)
	check(not portrait._rig.use_level_lighting and is_equal_approx(portrait._rig._fill, 1.0),
		"the isolated portrait does not inherit dark-level character fill")
	LightKit.character_fill = scene_fill
	portrait.size = Vector2(96, 128)
	await frames(2)
	check(viewport.size == Vector2i(192, 256), "resizing the portrait resizes the render target")
	portrait.scale = Vector2(4, 3)
	await frames(2)
	var screen_scale := (portrait.get_viewport().get_stretch_transform() * portrait.get_global_transform_with_canvas()).get_scale().abs()
	var physical := Vector2i((portrait.size * screen_scale).ceil())
	check(viewport.size.x >= physical.x and viewport.size.y >= physical.y, "the portrait covers actual screen pixels after parent/stretch scaling, without resizing the Control")
	portrait.scale = Vector2.ONE
	await frames(2)
	check(viewport.size == Vector2i(192, 256), "returning to a small display releases the oversized render target")
	var window := runner.get_tree().root
	var old_factor := window.content_scale_factor
	window.content_scale_factor = 3.0
	await frames(2)
	var stretch_scale := window.get_stretch_transform().get_scale().abs()
	var stretched := Vector2i((portrait.size * stretch_scale).ceil())
	check(viewport.size.x >= stretched.x and viewport.size.y >= stretched.y, "window content scaling also preserves native portrait pixels")
	window.content_scale_factor = old_factor
	Settings.set_reduce_ui_motion(true)
	await frames(2)
	var chest := portrait._rig.bone(&"chest")
	var still := chest.transform
	await frames(12)
	check(chest.transform == still and viewport.render_target_update_mode != SubViewport.UPDATE_WHEN_VISIBLE,
		"reduce motion freezes the visible portrait and stops repeated viewport rendering")
	portrait.size = Vector2(120, 144)
	await frames(2)
	check(viewport.size == Vector2i(240, 288) and chest.transform == still, "the static portrait supports resizing")
	var value := CountUpLabel.new()
	portrait.add_child(value)
	var formatter := func(number: float) -> String: return "%d / 100" % roundi(number)
	value.count_to(78.0, formatter)
	check(value.text == "78 / 100", "reduce motion shows the final status count immediately")
	Settings.set_reduce_ui_motion(false)
	value.count_to(90.0, formatter)
	check(value.text == "0 / 100", "normal motion retains the status count animation")
	await frames(12)
	check(chest.transform != still and viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE,
		"normal motion resumes the portrait animation")
	Settings.set_reduce_ui_motion(previous_motion)
	portrait.queue_free()
	var missing := HdPortrait.new()
	missing.character = "test_no_such_character"
	missing.size = Vector2(96, 128)
	runner.get_tree().root.add_child(missing)
	await frames(3)
	check(is_instance_valid(missing), "a missing character does not crash the page")
	missing.queue_free()


## 背包立繪（NE-393）：就是遊戲內的主角骨架、受損外觀跟著生命比例、有專屬的小動作、關閉後不留資源、找不到角色時留白。
func _test_side_portrait() -> void:
	check(SidePortrait.CHARACTER == PlayerVisual.SKIN_ID, "the bag shows the same character skin the player controls")
	var data := RigLibrary.load_json(NpcAnimator.DATA_PATH)
	var gestures: Dictionary = data.get("gestures", {})
	var motion := RigLibrary.load_json("res://art/motion/%s.json" % SidePortrait.CHARACTER)
	var vocab: Dictionary = ((motion.get("npc", {}) as Dictionary).get("life", {}) as Dictionary).get("fidget", {}).get("vocab", {})
	check(vocab.has("hair_sweep") and vocab.has("think") and vocab.size() >= 3, "the protagonist has her own idle gestures, including a hair sweep and a thinking pose")
	var defined := true
	for gesture_name: String in vocab:
		defined = defined and gestures.has(gesture_name) and (gestures[gesture_name] as Dictionary).has("pose")
	check(defined, "every idle gesture she can pick is defined in the gesture data")

	var portrait := SidePortrait.new()
	portrait.size = Vector2(112, 262)
	runner.get_tree().root.add_child(portrait)
	check(not portrait.has_texture() and not portrait.drawn_rect().has_area(), "nothing is held before the bag opens")
	EventBus.player_health_changed.emit(2, 6)
	portrait.acquire()
	portrait.acquire()
	await frames(4)
	var rigs := portrait.find_children("*", "CharacterRig", true, false)
	check(portrait.has_texture() and rigs.size() == 1 and (rigs[0] as CharacterRig).is_valid() and (rigs[0] as CharacterRig).skin_id == PlayerVisual.SKIN_ID,
			"the bag draws one real character rig, the same one as in the game")
	var drawn := portrait.drawn_rect()
	check(drawn.has_area() and Rect2(Vector2.ZERO, portrait.size).grow(0.5).encloses(drawn) and is_equal_approx(drawn.end.y, portrait.size.y),
			"the figure stands on the bottom edge inside its column")
	if rigs.size() == 1:
		var rig := rigs[0] as CharacterRig
		var total := rig.armor_count()
		check(total == 0 or rig._armor_visible < total, "damage taken in the level shows on the bag portrait too (%d of %d pieces left)" % [rig._armor_visible, total])
		EventBus.player_health_changed.emit(6, 6)
		check(rig._armor_visible == total, "healing restores the portrait's outfit")
	check(portrait.play_gesture(&"hair_sweep") and portrait.play_gesture(&"think"), "both new gestures can be played on the portrait")
	check(not portrait.play_gesture(&"test_no_such_gesture"), "an unknown gesture is refused without breaking the portrait")
	portrait.release()
	await frames(3)
	check(not portrait.has_texture() and portrait.find_children("*", "SubViewport", true, false).is_empty(), "closing the bag frees the figure and its render target")
	check(not portrait.play_gesture(&"think"), "a closed portrait ignores gesture requests")
	portrait.queue_free()
	await frames(1)


func _test_overwrite_prompt_language() -> void:
	var previous_language := Story.language
	for entry: Array in [
		["zh", "留著原本的進度", "蓋掉，重新開始", "回去選難度，存檔不變。"],
		["ja", "前のセーブを残す", "消して始める", "難易度選択に戻ります。セーブはそのままです。"],
		["en", "Keep my progress", "Replace and start over", "Go back to pick a difficulty. Your save won't change."],
	]:
		Story.language = entry[0]
		var prompt := RunOverwritePrompt.new()
		runner.add_child(prompt)
		await frames(3)
		var buttons := prompt.find_children("*", "Button", true, false)
		check(buttons.size() == 2, "save overwrite has a safe action and a separate destructive action")
		var replace := buttons[1] as Button
		check(prompt.cancel_button.text == entry[1] and replace.text == entry[2]
				and prompt.cancel_button.tooltip_text == entry[3], "save consent and focus help are readable in " + entry[0])
		check(runner.get_viewport().gui_get_focus_owner() == prompt.cancel_button
				and not replace.tooltip_text.is_empty(), "the non-destructive action remains the default")
		prompt.queue_free()
		await frames(2)
	Story.language = previous_language


## 選單（NE-592）：第一項字最大；選到的那一列整列反白，滑鼠指到就移過去，畫面上只有一列反白；進場在 300 毫秒內完成。
func _test_menu_rows() -> void:
	var limit := 0.3
	for count in [1, 2, 5, 6, 9]:
		check(UiStyle.stagger_step(count) * (count - 1) + UiStyle.duration("move") <= limit + 0.0001, "a row of %d items finishes coming in within 300 ms" % count)
	check(UiStyle.duration("enter") <= 0.12 and InventoryScreen.CREDITS_ROLL <= limit, "a category name draws itself within 120 ms and number rolls within 300 ms")
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var menu := MainMenu.new()
	runner.add_child(menu)
	await runner.get_tree().create_timer(0.5).timeout
	var rows := menu._tags
	check(rows.size() >= 4 and rows.all(func(row: UiButton) -> bool: return is_equal_approx(row.modulate.a, 1.0)), "every option is fully shown after the intro (%d)" % rows.size())
	for i in rows.size():
		var below := rows[mini(i + 1, rows.size() - 1)]
		check(rows[i].get_node(rows[i].focus_neighbor_bottom) == below and rows[i].get_node(rows[i].focus_next) == below, "focus moves down the list in order (%d)" % i)
		check(i == 0 or rows[0].size.y > rows[i].size.y, "the main action is larger than %s" % rows[i].text)
	rows[1].grab_focus()
	rows[3].mouse_entered.emit()
	check(rows[3].has_focus() and not rows[1].has_focus(), "the pointer moves the one inverted row")
	menu.queue_free()
	await frames(2)
	Settings.set_reduce_ui_motion(true)
	menu = MainMenu.new()
	runner.add_child(menu)
	await frames(3)
	check(is_equal_approx(menu._tags[0].modulate.a, 1.0), "reduced motion shows everything at once")
	menu.queue_free()
	await frames(2)
	var card := ItemCard.new()
	runner.add_child(card)
	var entry := InventoryEntry.new()
	entry.title = "test"
	card.setup(entry, 0)
	await frames(2)
	check(not card.is_processing(), "an item row does not redraw every frame")
	card.queue_free()
	Settings.set_reduce_ui_motion(previous_motion)
	await frames(2)
