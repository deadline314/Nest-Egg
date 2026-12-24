extends RefCounted
## NE-229：只用手把按鍵走暫停、死亡、結算與人物交談，並確認聚焦說明不依賴滑鼠 Hover。
## 送的是合成的手把事件（走引擎的焦點與動作對應），不代替實體手把驗收。


static func run(suite: TestSuite) -> void:
	# 合成的手把事件會把輸入裝置切成手把；結束時還原，後面的套件才不會沿用手把的按鍵圖示與版面。
	var was_gamepad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	await _check_held_stick(suite)
	await _check_pause(suite)
	await _check_death(suite)
	await _check_victory(suite)
	await _check_dialogue(suite)
	await _check_shop(suite)
	await _check_bag(suite)
	await _check_codex(suite)
	await _check_hold_rules(suite)
	await _check_input_copy_languages(suite)
	InputBindings._set_device(was_gamepad, device)
	await suite.frames(1)


## 搖桿一直推到底不會再送新事件：對話、選單結束後要接著走，扳機與按鈕則要重按。
static func _check_held_stick(suite: TestSuite) -> void:
	var level := await suite.start_level(PropsSuite.level_data())
	for pair: Array in [[JOY_AXIS_LEFT_X, 1.0], [JOY_AXIS_TRIGGER_RIGHT, 1.0]]:
		_push_axis(pair[0], pair[1])
	await suite.frames(1)
	var token := GameplayLock.acquire(level)
	await suite.frames(2)
	GameplayLock.release(token)
	await suite.frames(2)
	suite.check(is_equal_approx(Input.get_axis(&"move_left", &"move_right"), 1.0), "a stick held through a locked scene keeps walking afterwards")
	suite.check(not Input.is_action_pressed(&"shoot"), "a trigger held through a locked scene does not fire afterwards")
	level._pause_menu.open()
	await suite.frames(3)
	suite.check(level._pause_menu._resume_button.has_focus(), "a held stick does not move the focus when the menu opens")
	level._pause_menu.close()
	await suite.frames(2)
	suite.check(is_equal_approx(Input.get_axis(&"move_left", &"move_right"), 1.0), "a stick held through the pause menu keeps walking afterwards")
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_TRIGGER_RIGHT]:
		_push_axis(axis, 0.0)
	await suite.frames(1)
	suite.check(is_zero_approx(Input.get_axis(&"move_left", &"move_right")), "letting go of the stick stops the walk")
	await suite.end_level(level)


static func _push_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 999
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


static func _check_pause(suite: TestSuite) -> void:
	var level := await suite.start_level(PropsSuite.level_data())
	var pause: PauseMenu = level._pause_menu
	pause.open()
	await suite.frames(3)
	var bar := pause._root.get_node("FocusHintBar") as FocusHintBar
	suite.check(bar != null and bar.text() == pause._resume_button.tooltip_text, "暫停頁聚焦「繼續」時底部顯示同一句說明")
	await _joy(suite, JOY_BUTTON_DPAD_DOWN)
	suite.check(pause._quest_button.has_focus(), "手把方向鍵往下移到「任務」")
	suite.check(bar.text() == pause._quest_button.tooltip_text and not bar.text().is_empty(), "說明跟著焦點換成「任務」的說明")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(4, 4)
	motion.relative = Vector2(4, 0)
	suite.runner.get_viewport().push_input(motion, true)
	await suite.frames(1)
	suite.check(bar.text().is_empty(), "改用滑鼠時收起底部說明（滑鼠有原生說明）")
	var keyboard := InputEventKey.new()
	keyboard.keycode = KEY_SHIFT
	keyboard.pressed = true
	suite.runner.get_viewport().push_input(keyboard, true)
	await suite.frames(2)
	suite.check(pause._quest_button.has_focus() and bar.text() == pause._quest_button.tooltip_text,
			"keyboard input restores the same focused hint without moving focus")
	keyboard = keyboard.duplicate()
	keyboard.pressed = false
	suite.runner.get_viewport().push_input(keyboard, true)
	suite.runner.get_viewport().push_input(motion, true)
	await suite.frames(2)
	var stick := InputEventJoypadMotion.new()
	stick.device = 999
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = 0.8
	suite.runner.get_viewport().push_input(stick, true)
	await suite.frames(2)
	suite.check(pause._quest_button.has_focus() and bar.text() == pause._quest_button.tooltip_text and InputBindings.using_gamepad,
			"meaningful controller input restores the focused hint on the same button")
	stick = stick.duplicate()
	stick.axis_value = 0.0
	suite.runner.get_viewport().push_input(stick, true)
	suite.runner.get_viewport().push_input(motion, true)
	await suite.frames(2)
	stick = stick.duplicate()
	stick.axis_value = 0.8
	suite.runner.get_viewport().push_input(stick, true)
	suite.runner.get_viewport().push_input(motion, true)
	await suite.frames(2)
	suite.check(bar.text().is_empty() and not InputBindings.using_gamepad,
			"the latest pointer event keeps the hint hidden despite a queued pad update")
	stick = stick.duplicate()
	stick.axis_value = 0.0
	suite.runner.get_viewport().push_input(stick, true)
	await _joy(suite, JOY_BUTTON_DPAD_UP)
	suite.check(bar.text() == pause._resume_button.tooltip_text, "再用手把移動焦點時說明重新出現")
	pause._open_settings()
	await suite.frames(4)
	var in_settings := suite.runner.get_viewport().gui_get_focus_owner()
	suite.check(in_settings != null and pause._settings.is_ancestor_of(in_settings) and bar.text().is_empty(), "從暫停頁開設定時不重複顯示說明（設定頁有自己的說明列）")
	pause._settings.close()
	await suite.frames(3)
	pause._quest_button.grab_focus()
	await suite.frames(1)
	pause._open_navigation("quests")
	await suite.frames(4)
	var in_journal := suite.runner.get_viewport().gui_get_focus_owner()
	suite.check(is_instance_valid(pause._navigation) and in_journal != null and pause._navigation.is_ancestor_of(in_journal) and bar.text().is_empty(), "從暫停頁開任務頁時不重複顯示說明（任務頁有自己的說明列）")
	await _joy(suite, JOY_BUTTON_B)
	await suite.frames(2)
	suite.check(not is_instance_valid(pause._navigation) and pause._quest_button.has_focus(), "手把 B 從任務頁回到暫停頁並恢復「任務」的焦點")
	pause.close()
	await suite.frames(2)
	suite.check(not bar.is_visible_in_tree(), "關閉暫停頁後說明跟著收起")
	await suite.end_level(level)


static func _check_death(suite: TestSuite) -> void:
	var screen := DeathScreen.new()
	screen.setup({"number": 1, "title": "手把測試", "text": "文字", "hint": "提示", "is_new": false}, true)
	suite.runner.add_child(screen)
	await suite.frames(6)
	var bar := screen.find_child("FocusHintBar", true, false) as FocusHintBar
	var focused := suite.runner.get_viewport().gui_get_focus_owner()
	suite.check(focused is Button and screen.is_ancestor_of(focused), "死亡畫面打開時焦點在按鈕上")
	suite.check(bar != null and not bar.text().is_empty(), "死亡畫面聚焦按鈕時底部顯示說明")
	_check_hint_clear_of_buttons(suite, screen, bar, "100%")
	var retried := [false]
	screen.retry_requested.connect(func() -> void: retried[0] = true)
	await _joy(suite, JOY_BUTTON_A)
	suite.check(retried[0], "手把 A 從死亡畫面重來")
	screen.queue_free()
	await suite.frames(2)
	# 文字放大時卡片變高，說明仍在按鈕下方自己的一列，不蓋到「回主選單」。
	var old_scale := Settings.get_ui_text_scale()
	Settings.set_ui_text_scale(1.2)
	var large := DeathScreen.new()
	# 用真實的敗北圖鑑卡（有說明與攻略兩段），卡片高度和玩家看到的一樣。
	var card := DefeatCodex.unlock(&"grunt_shot")
	card["is_new"] = true
	large.setup(card, true)
	suite.runner.add_child(large)
	await suite.frames(6)
	_check_hint_clear_of_buttons(suite, large, large.find_child("FocusHintBar", true, false) as FocusHintBar, "120%")
	large.queue_free()
	Settings.set_ui_text_scale(old_scale)
	await suite.frames(2)


static func _check_hint_clear_of_buttons(suite: TestSuite, screen: Node, bar: FocusHintBar, label: String) -> void:
	if bar == null or not bar.is_visible_in_tree():
		suite.check(false, "死亡畫面（%s）有顯示按鈕說明" % label)
		return
	var hint := bar.get_global_rect()
	var clear := true
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.get_global_rect().grow(-1).intersects(hint):
			clear = false
	suite.check(clear, "死亡畫面（%s）的按鈕說明不蓋到任何按鈕" % label)


static func _check_victory(suite: TestSuite) -> void:
	var screen := VictoryScreen.new()
	screen.chapter = &"chapter_01"
	suite.runner.add_child(screen)
	await suite.frames(3)
	await _joy(suite, JOY_BUTTON_A)
	for i in 120:
		await suite.runner.get_tree().physics_frame
		if not screen._buttons[0].disabled:
			break
	await suite.frames(2)
	suite.check(screen._buttons[0].has_focus(), "手把 A 略過結算逐項顯示，焦點落在「再玩一次」")
	var bar := screen.find_child("FocusHintBar", true, false) as FocusHintBar
	suite.check(bar != null and bar.text() == screen._buttons[0].tooltip_text, "結算畫面聚焦按鈕時在按鈕旁顯示說明")
	await _joy(suite, JOY_BUTTON_DPAD_RIGHT)
	suite.check(screen._buttons[1].has_focus() and bar.text() == screen._buttons[1].tooltip_text, "方向鍵移到「回主選單」並換說明")
	var to_menu := [false]
	screen.menu_requested.connect(func() -> void: to_menu[0] = true)
	await _joy(suite, JOY_BUTTON_A)
	suite.check(to_menu[0], "手把 A 從結算回主選單")
	screen.queue_free()
	await suite.frames(2)


static func _check_dialogue(suite: TestSuite) -> void:
	var level := await suite.start_level(PropsSuite.level_data())
	var auto_skip := Story.auto_skip
	Story.auto_skip = false
	Story._scenes["ne229_pad_dialogue"] = {"mode": "dialogue", "lines": [
		{"speaker": "mei", "text": "第一句要先完整顯示，再換下一句。"},
		{"speaker": "mei", "text": "第二句。"},
		{"speaker": "mei", "text": "第三句不用看完，可以跳過。"}]}
	suite.check(Story.play(&"ne229_pad_dialogue", false), "可以播放人物交談")
	await suite.frames(2)
	var layer: DialogueLayer = Story._layer
	suite.check(layer.is_cinematic_active(), "人物交談開始")
	await _joy(suite, JOY_BUTTON_A)
	suite.check(layer._cinematic_index == 0 and layer._text.visible_ratio >= 1.0, "第一次按 A 先顯示整句，不跳句")
	await _joy(suite, JOY_BUTTON_A)
	suite.check(layer._cinematic_index == 1, "再按 A 換下一句")
	await _joy(suite, JOY_BUTTON_B)
	suite.check(not layer.is_cinematic_active(), "手把 B 跳過交談")
	Story._scenes.erase("ne229_pad_dialogue")
	Story.auto_skip = auto_skip
	await suite.end_level(level)


## 補給商店：手把 A 購買（扣款、背包數量增加），B 關閉。
static func _check_shop(suite: TestSuite) -> void:
	var level := await suite.start_level(PropsSuite.level_data())
	Progression.add_credits(500)
	var station := ShopStation.new()
	station.configure(load("res://data/shops/supply.tres"), Vector2i(14, 19))
	station.position = level.player.global_position + Vector2(24, 0)
	level._entities.add_child(station)
	await suite.frames(3)
	station._open()
	await suite.frames(6)
	var screen := station._screen
	suite.check(is_instance_valid(screen) and screen.is_open(), "補給商店打開")
	var shop: ShopData = load("res://data/shops/supply.tres")
	var item: ConsumableData = shop.stock[0]
	var before_credits := Progression.credits
	var before_count := level.player.consumables.count(item.id)
	await _joy(suite, JOY_BUTTON_A)
	suite.check(Progression.credits == before_credits - item.price and level.player.consumables.count(item.id) == before_count + 1, "手把 A 在補給商店買下選中的商品")
	await _joy(suite, JOY_BUTTON_B)
	await suite.frames(6)
	suite.check(not screen.is_open(), "手把 B 關閉補給商店")
	await suite.end_level(level)


## 背包（NE-244 的新版面）：手把 LB／RB 換頁、方向鍵選物、A 確認、B 返回；底部提示跟著手把與改鍵。
static func _check_bag(suite: TestSuite) -> void:
	var level := await suite.start_level(PropsSuite.level_data())
	Progression.add_credits(500)
	var bag: InventoryScreen = level._inventory
	await _joy(suite, JOY_BUTTON_BACK)
	await suite.frames(4)
	suite.check(bag.is_open() and bag._current == 0, "手把 Back 打開背包，停在第一頁")
	suite.check(bag._legend_label.text.contains(InputBindings.primary_label(&"ui_cancel")) and not bag._legend_label.text.contains("Tab"), "用手把時底部提示改成手把按鍵")
	var upgrades := bag.page_index(UpgradesPage)
	for i in upgrades:
		await _joy(suite, JOY_BUTTON_RIGHT_SHOULDER)
	suite.check(bag._current == upgrades, "手把 RB 換到改裝頁")
	var page: UpgradesPage = bag._pages[upgrades]
	await _joy(suite, JOY_BUTTON_DPAD_DOWN)
	suite.check(page._selected == mini(1, page._entries.size() - 1), "手把方向鍵在清單裡移動選取")
	var entry: InventoryEntry = page._entries[page._selected]
	var before := Progression.credits
	await _joy(suite, JOY_BUTTON_A)
	suite.check(not entry.action_enabled or Progression.credits < before, "手把 A 執行選中項目的動作（改裝扣款）")
	# 信用點會滾動到新的值（NE-403），等滾完再看。
	await suite.runner.get_tree().create_timer(InventoryScreen.CREDITS_ROLL + 0.05).timeout
	suite.check(bag._credits.text.contains(str(Progression.credits)), "右側信用點跟著扣款更新")
	await _joy(suite, JOY_BUTTON_LEFT_SHOULDER)
	suite.check(bag._current == upgrades - 1, "手把 LB 換回上一頁")
	await _joy(suite, JOY_BUTTON_B)
	await suite.frames(6)
	suite.check(not bag.is_open() and not suite.runner.get_tree().paused, "手把 B 關閉背包回到遊戲")
	# 改鍵：鍵盤的背包鍵改成 O，提示立刻跟著改；換回 Tab 後也還原（分頁的 Q／E 是固定按鍵，不能改）。
	InputBindings._set_device(false, -1)
	var original := InputBindings.get_code(&"inventory", 0)
	InputBindings.set_code(&"inventory", 0, KEY_O)
	bag.open()
	await suite.frames(3)
	suite.check(bag._legend_label.text.contains("　O "), "改鍵後背包提示顯示新的按鍵（%s）" % bag._legend_label.text)
	bag.close()
	InputBindings.set_code(&"inventory", 0, original)
	await suite.frames(3)
	await suite.end_level(level)


## 設定的「按鍵」與「手把」分頁寫出按住／連按規則，按鍵名稱跟著目前裝置與改鍵（NE-229）。
static func _check_hold_rules(suite: TestSuite) -> void:
	var settings := SettingsScreen.new()
	suite.runner.add_child(settings)
	await suite.frames(3)
	var labels: Array[Label] = settings._hold_rule_labels
	suite.check(labels.size() == 2 and labels.all(func(label: Label) -> bool: return label.text.split("\n").size() == Hud.HOLD_RULES.size()), "按鍵與手把分頁都有按住與連按的規則")
	await _joy(suite, JOY_BUTTON_DPAD_DOWN)
	suite.check(labels[0].text.contains(InputBindings.primary_label(&"jump")) and labels[0].text.contains(InputBindings.primary_label(&"block")), "用手把時規則顯示手把按鍵（%s）" % labels[0].text.get_slice("\n", 0))
	settings._tabs.current_tab = settings._tabs.get_tab_idx_from_control(settings._tabs.get_node("顯示") as Control)
	await suite.frames(2)
	settings._fullscreen.grab_focus()
	suite.check(not settings._status.text.contains("F11"), "用手把時全螢幕的說明不提鍵盤的 F11（%s）" % settings._status.text)
	InputBindings._set_device(false, -1)
	await suite.frames(1)
	suite.check(settings._status.text.contains("F11"), "換回鍵盤，焦點還在同一項，說明跟著換回來（%s）" % settings._status.text)
	var original := InputBindings.get_code(&"jump", 0)
	InputBindings.set_code(&"jump", 0, KEY_K)
	await suite.frames(1)
	suite.check(labels[1].text.begins_with("按住 K "), "改鍵後規則跟著換成新按鍵（%s）" % labels[1].text.get_slice("\n", 0))
	InputBindings.set_code(&"jump", 0, original)
	settings.queue_free()
	await suite.frames(2)


static func _check_input_copy_languages(suite: TestSuite) -> void:
	var previous_language := Story.language
	var previous_key := InputBindings.get_code(&"jump", 0)
	InputBindings._set_device(false, -1)
	InputBindings.set_code(&"jump", 0, KEY_K)
	for locale in ["en", "ja"]:
		Story.set_language(locale)
		var settings := SettingsScreen.new()
		suite.runner.add_child(settings)
		await suite.frames(3)
		var judge := "Hold K" if locale == "en" else "K を長く"
		suite.check(settings._hold_rule_labels.all(func(label: Label) -> bool: return label.text.begins_with(judge)),
			"%s controls help shows the rebound key in both places" % locale)
		suite.check(settings._controller_invert.text == ("Invert vertical aim" if locale == "en" else "上下の照準を反転"),
			"%s labels the original controller setting" % locale)
		settings._begin_capture(&"jump", SettingsScreen.JOY_SLOT)
		suite.check(settings._status.text.contains(InputBindings.joy_label(&"ui_cancel")) and settings._status.text.contains("0.6"),
			"%s controller capture explains the same hold threshold and cancel button" % locale)
		settings.queue_free()
		await suite.frames(3)
	InputBindings.set_code(&"jump", 0, previous_key)
	Story.set_language(previous_language)


## 圖鑑：手把方向鍵移動焦點，B 關閉。
static func _check_codex(suite: TestSuite) -> void:
	var codex := CodexScreen.new()
	var closed := [false]
	codex.closed.connect(func() -> void: closed[0] = true)
	suite.runner.add_child(codex)
	await suite.frames(4)
	var first := suite.runner.get_viewport().gui_get_focus_owner()
	suite.check(first != null and codex.is_ancestor_of(first), "圖鑑打開時焦點在圖鑑裡")
	await _joy(suite, JOY_BUTTON_DPAD_DOWN)
	var moved := suite.runner.get_viewport().gui_get_focus_owner()
	suite.check(moved != null and codex.is_ancestor_of(moved), "手把方向鍵在圖鑑裡移動焦點")
	await _joy(suite, JOY_BUTTON_B)
	await suite.frames(2)
	suite.check(closed[0], "手把 B 關閉圖鑑")
	if is_instance_valid(codex):
		codex.queue_free()
	await suite.frames(2)


static func _joy(suite: TestSuite, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	suite.runner.get_viewport().push_input(event)
	await suite.frames(2)
	event = event.duplicate()
	event.pressed = false
	suite.runner.get_viewport().push_input(event)
	await suite.frames(1)
