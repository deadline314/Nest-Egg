extends RefCounted
## 每個畫面上能點、能拖、能切換的控制項都要有一句說明（自己的或所在列的 Hover）。
## 失敗訊息列出沒有說明的控制項路徑，直接指出要補哪一個。

const InteractiveTypes := [&"BaseButton", &"Range", &"TabBar", &"LineEdit"]


static func run(suite) -> void:
	var menu := MainMenu.new()
	suite.runner.add_child(menu)
	await suite.frames(4)
	_check(suite, menu, "主選單")
	menu.queue_free()

	var pause := PauseMenu.new()
	suite.runner.add_child(pause)
	pause.open()
	await suite.frames(4)
	_check(suite, pause, "暫停")
	pause.close()
	pause.queue_free()
	await suite.frames(2)

	var settings := SettingsScreen.new()
	suite.runner.add_child(settings)
	await suite.frames(4)
	_check(suite, settings, "設定")
	settings.queue_free()

	var codex := CodexScreen.new()
	suite.runner.add_child(codex)
	await suite.frames(4)
	_check(suite, codex, "圖鑑")
	codex.queue_free()

	var death := DeathScreen.new()
	death.setup({"number": 1, "title": "測試", "text": "文字", "hint": "提示", "is_new": true}, true)
	suite.runner.add_child(death)
	await suite.frames(4)
	_check(suite, death, "死亡")
	death.queue_free()

	var victory := VictoryScreen.new()
	victory.chapter = &"chapter_01"
	suite.runner.add_child(victory)
	await suite.frames(4)
	_check(suite, victory, "結算")
	victory.queue_free()

	var level: Level = await suite.start_level(PropsSuite.level_data())
	var bag: InventoryScreen = level._inventory
	bag.open()
	await suite.frames(4)
	_check(suite, bag, "背包")
	bag.close()
	await suite.frames(2)
	var shop := ShopScreen.new()
	shop.configure_shop(level.player, load("res://data/shops/ch1_pawn.tres") as ShopData)
	suite.runner.add_child(shop)
	shop.open()
	await suite.frames(4)
	for page in shop._pages.size():
		shop.select_tab(page)
		await suite.frames(2)
		_check(suite, shop, "當舖第 %d 頁" % (page + 1))
	shop.close()
	shop.queue_free()
	await suite.frames(2)
	await suite.end_level(level)


static func _check(suite, root: Node, screen: String) -> void:
	var missing: Array[String] = []
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if not _interactive(control) or not control.is_visible_in_tree():
			continue
		if _explained(control):
			continue
		missing.append("%s「%s」" % [root.get_path_to(control), _caption(control)])
	suite.check(missing.is_empty(), "%s的每個控制項都有 Hover 說明%s" % [screen, "" if missing.is_empty() else "；缺：" + ", ".join(missing)])


static func _interactive(control: Control) -> bool:
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE and control.focus_mode == Control.FOCUS_NONE:
		return false
	for type in InteractiveTypes:
		if control.is_class(type):
			# 捲軸是容器的一部分，不需要說明。
			return not control is ScrollBar
	return false


## 自己有說明，或所在的設定列（往上兩層內）有說明；分頁列要每個分頁都有說明。
static func _explained(control: Control) -> bool:
	if control is TabBar:
		var bar := control as TabBar
		for i in bar.tab_count:
			if bar.get_tab_tooltip(i).strip_edges().is_empty():
				return false
		return true
	var node: Node = control
	for _i in 3:
		if node is Control and not (node as Control).tooltip_text.strip_edges().is_empty():
			return true
		node = node.get_parent()
		if node == null:
			return false
	return false


static func _caption(control: Control) -> String:
	if control is Button:
		return (control as Button).text
	return control.get_class()
