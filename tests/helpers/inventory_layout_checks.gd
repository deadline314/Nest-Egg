extends RefCounted
## Real counter data at the supported large text size; no transaction is executed.

static func run(suite: TestSuite) -> void:
	var old_scale := Settings.get_ui_text_scale()
	var old_font := Settings.get_ui_font()
	var old_motion := Settings.get_reduce_ui_motion()
	Settings.set_ui_font("smooth")
	Settings.set_ui_text_scale(1.2)
	# This gate measures settled layout; normal opening/slide motion is verified separately.
	Settings.set_reduce_ui_motion(true)
	var level := await suite.start_level(PropsSuite.level_data())
	await _check_backpack_language(suite, level._inventory)
	level.player.consumables.add(ConsumableBag.find(&"med_injector"))
	Progression.add_credits(500)
	var shop := ShopScreen.new()
	shop.configure_shop(level.player, load("res://data/shops/ch1_pawn.tres") as ShopData)
	suite.runner.add_child(shop)
	shop.open()
	shop.select_tab(shop.page_index(PawnPage))
	await suite.frames(8)
	var title: Label
	for child in shop._frame.get_children():
		if child is Label and child.text == shop._screen_title(): title = child
	suite.check(title != null and not title.get_global_rect().intersects(shop._tabs.get_global_rect()), "large real counter title does not overlap its tab row")
	var page := shop._pages[shop._current] as PawnPage
	var detail := page._detail
	var bounds := shop._page_host.get_global_rect()
	suite.check(bounds.encloses(detail.get_global_rect().grow(-0.5)) and not detail._action.get_global_rect().intersects(shop._legend_label.get_global_rect()), "large real pawn detail and action stay above the inventory footer")
	suite.check(detail._body.text == UiKit.keep_tail(page._entries[page._selected].detail_body) and detail._action.text == page._entries[page._selected].action_label, "bounded pawn details retain original full text, price and action")
	var scrolls := detail.find_children("*", "ScrollContainer", true, false)
	suite.check(scrolls.size() == 1, "long pawn details expose one bounded reading region")
	# 真實的典當說明在 120% 字級也放得下（NE-556 改短後），不顯示捲動提示；捲動改用加長的同一筆說明驗證。
	suite.check(detail.scroll_legend() == "", "real pawn details fit without a scroll hint at large text")
	var long_entry: InventoryEntry = page._entries[page._selected]
	long_entry.detail_body = (long_entry.detail_body + "\n").repeat(12)
	detail.show_entry(long_entry, "", false)
	await suite.frames(4)
	if scrolls.size() == 1:
		var scroll := scrolls[0] as ScrollContainer
		var before := var_to_bytes([Progression.snapshot(), level.player.consumables.snapshot(), page._selected])
		await _key(suite, KEY_PAGEDOWN)
		suite.check(scroll.scroll_vertical > 0, "PageDown scrolls real long pawn details without changing selection")
		await _key(suite, KEY_PAGEUP)
		suite.check(scroll.scroll_vertical == 0, "PageUp returns real pawn details to the beginning")
		var axis := InputEventJoypadMotion.new()
		axis.device = 999
		axis.axis = JOY_AXIS_RIGHT_Y
		axis.axis_value = 0.9
		Input.parse_input_event(axis)
		await suite.frames(2)
		suite.check(scroll.scroll_vertical > 0, "right stick scrolls the same details through public synthetic input")
		axis = axis.duplicate()
		axis.axis_value = 0.0
		Input.parse_input_event(axis)
		suite.check(before == var_to_bytes([Progression.snapshot(), level.player.consumables.snapshot(), page._selected]), "reading details does not pawn, redeem, spend or change the selected item")
		# 說明超出面板時，「捲動說明」在畫面底部的按鍵列（和其他按鍵提示同一列）；換回放得下的說明就拿掉。
		var scroll_hint := InputBindings.format(detail.scroll_legend())
		suite.check(scroll_hint != "" and shop._legend_label.text.contains(scroll_hint),
				"an overflowing entry shows its scroll hint in the key row")
		page.refresh()
		await suite.frames(4)
		suite.check(detail.scroll_legend() == "" and not shop._legend_label.text.contains(scroll_hint),
				"refreshing back to details that fit drops the scroll hint from the key row")
		var reader := preload("res://ui/inventory/document_reader.gd").new()
		page.add_child(reader)
		var document := StoryItems.find(&"ch3_report_p17")
		reader.show_document(document.title_text(), document.body_text(), document.color)
		await suite.frames(3)
		var behind := scroll.scroll_vertical
		await _key(suite, KEY_PAGEDOWN)
		suite.check(reader._back.has_focus() and scroll.scroll_vertical == behind, "a focused full-document reader prevents detail scrolling behind it")
		reader.queue_free()
		await suite.frames(1)
	shop.close()
	shop.queue_free()
	await suite.frames(2)
	await suite.end_level(level)
	Settings.set_ui_text_scale(old_scale)
	Settings.set_ui_font(old_font)
	Settings.set_reduce_ui_motion(old_motion)
	InputBindings.clear_held_inputs()


static func _check_backpack_language(suite: TestSuite, bag: InventoryScreen) -> void:
	var language := Story.language
	var gamepad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	for option: Array in [["en", "Inventory", "Weapons", "Credits", "Tabs"], ["ja", "所持品", "武器", "クレジット", "切替"]]:
		Story.set_language(option[0])
		InputBindings._set_device(true, 999)
		bag.open()
		await suite.frames(3)
		var tab := bag._tab_buttons[bag.page_index(WeaponsPage)]
		suite.check(bag._title.text == option[1] and tab.text == option[2] and not tab.tooltip_text.is_empty(),
				"reopening the backpack refreshes its title, tabs and hover help in " + str(option[0]))
		suite.check(bag._credits.text.begins_with(option[3]) and bag._legend_label.text.contains(option[4])
				and bag._legend_label.get_combined_minimum_size().x <= bag._legend_label.size.x + 1.0,
				"localized credits and controller directions fit at 120% text size in " + str(option[0]))
		suite.check(bag._frame.get_global_rect().grow(0.5).encloses(bag._tab_buttons.back().get_global_rect()),
				"localized tabs stay within the backpack at 120% text size in " + str(option[0]))
		bag.select_tab(bag.page_index(StatusPage))
		await suite.frames(3)
		var status := bag._pages[bag._current] as StatusPage
		var health_title := status._row_titles[&"health"]
		var expected_health := "Health" if option[0] == "en" else "ライフ"
		var expected_unlimited := "Unlimited" if option[0] == "en" else "無制限"
		suite.check(health_title.text == expected_health and not (health_title.get_parent() as Control).tooltip_text.is_empty()
				and status._values[&"lives"].text == expected_unlimited,
				"the status page refreshes its readout and hover in " + str(option[0]))
		suite.check(bag._frame.get_global_rect().grow(0.5).encloses(status._values[&"kills"].get_global_rect()),
				"the localized finisher total remains inside the 120% status page")
		bag.select_tab(bag.page_index(WeaponsPage))
		bag.close()
		await suite.frames(2)
	Story.set_language(language)
	InputBindings._set_device(gamepad, device)


static func _key(suite: TestSuite, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await suite.frames(2)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await suite.frames(1)
