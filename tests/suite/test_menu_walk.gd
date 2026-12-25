class_name MenuWalkSuite
extends TestSuite
## NE-611：每個選單只用鍵盤、再只用手把走一遍。從打開時的焦點出發，把到得了的每一項的四個方向都按過：
## - 焦點一直在這一頁裡、看得到（沒捲出畫面，也不是沒有樣子的容器）；
## - 每一個能按的項目都到得了、都離得開；
## - 返回鍵回到上一層（死亡與結算沒有上一層，焦點留在原地）。
## 送的是合成事件，不代替實體手把。

const STREET := "res://data/levels/ch1_street.tres"
const KEYS := {&"up": KEY_UP, &"down": KEY_DOWN, &"left": KEY_LEFT, &"right": KEY_RIGHT, &"accept": KEY_ENTER, &"back": KEY_ESCAPE, &"next": KEY_E}
const PAD := {&"up": JOY_BUTTON_DPAD_UP, &"down": JOY_BUTTON_DPAD_DOWN, &"left": JOY_BUTTON_DPAD_LEFT, &"right": JOY_BUTTON_DPAD_RIGHT,
	&"accept": JOY_BUTTON_A, &"back": JOY_BUTTON_B, &"next": JOY_BUTTON_RIGHT_SHOULDER}
const SIDES: Array[StringName] = [&"up", &"down", &"left", &"right"]

var _pad := false


func run() -> void:
	var was_gamepad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	# 方向鍵會改到設定頁的滑桿，走完整份還原。
	var original := Settings.storage_path()
	Settings.use_storage("user://menu-walk-settings.cfg")
	for pad: bool in [false, true]:
		_pad = pad
		await _walk_title()
		await _walk_prompts()
		await _walk_level()
	Settings.use_storage(original)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://menu-walk-settings.cfg"))
	InputBindings._set_device(was_gamepad, device)
	await frames(1)


func _walk_title() -> void:
	var menu := MainMenu.new()
	runner.add_child(menu)
	await frames(4)
	await _walk("主選單", menu)
	menu._show_page(menu._difficulty_page)
	menu._cards[1].grab_focus()
	await frames(2)
	await _walk("選擇難度", menu._difficulty_page)
	await _press(&"back")
	check(menu._main_page.visible and _focus() != null and menu._main_page.is_ancestor_of(_focus()), _name("選擇難度返回主選單"))
	menu.queue_free()
	await frames(2)


func _walk_prompts() -> void:
	for entry: Array in [["蓋掉存檔", "run_overwrite_prompt", &"canceled"], ["通訊沒存到", "radio_save_prompt", &"cancel_requested"],
			["進度沒存到", "destination_save_prompt", &"cancel_requested"], ["手把斷線", "controller_recovery_prompt", &""]]:
		var prompt := (load("res://ui/%s.gd" % entry[1]) as GDScript).new() as Control
		runner.add_child(prompt)
		await frames(3)
		await _walk(entry[0], prompt)
		if entry[2] != &"":
			var left := [false]
			prompt.connect(entry[2], func() -> void: left[0] = true)
			await _press(&"back")
			check(left[0], _name("%s：返回鍵等於取消" % entry[0]))
		if is_instance_valid(prompt):
			prompt.queue_free()
		await frames(2)
	var death := DeathScreen.new()
	death.setup({"number": 1, "title": "測試", "text": "文字", "hint": "提示", "is_new": false}, true)
	var victory := VictoryScreen.new()
	victory.chapter = &"ch1_kasa"
	victory._skip_requested = true
	for entry: Array in [["死亡", death], ["結算", victory]]:
		runner.add_child(entry[1])
		await runner.get_tree().create_timer(0.4).timeout
		await _walk(entry[0], entry[1])
		var before := _focus()
		await _press(&"back")
		check(_focus() == before, _name("%s：按返回鍵焦點還在" % entry[0]))
		entry[1].queue_free()
		await frames(2)


func _walk_level() -> void:
	var data := load(STREET) as LevelData
	var intro := data.intro_scene
	data.intro_scene = &""
	var level := await start_level(data)
	Progression.add_credits(500)
	var pause: PauseMenu = level._pause_menu
	pause.open()
	await frames(4)
	await _walk("暫停", pause._root)
	for page: Array in [["任務", pause._quest_button, 1], ["地圖", pause._map_button, 2], ["設定", _button(pause._root, "設定"), 4], ["圖鑑", _button(pause._root, "圖鑑"), 2]]:
		var from: Button = page[1]
		from.grab_focus()
		await _press(&"accept")
		await frames(4)
		for i: int in page[2]:
			var top := _top(pause._root)
			var where := "%s第 %d 頁" % [page[0], i + 1]
			await _walk(where, top)
			await _press(&"next")
			await frames(3)
		for i in 3:
			if from.has_focus():
				break
			await _press(&"back")
			await frames(3)
		check(from.has_focus(), _name("「%s」按返回鍵回到暫停，焦點在原本那一項" % page[0]))
	await _press(&"back")
	check(not pause._root.visible and not runner.get_tree().paused, _name("暫停按返回鍵回到遊戲"))
	await _walk_bag("背包", level._inventory)
	var station := ShopStation.new()
	station.configure(load("res://data/shops/supply.tres"), Vector2i(14, 19))
	station.position = level.player.global_position + Vector2(24, 0)
	level._entities.add_child(station)
	await frames(3)
	station._open()
	await _walk_bag("商店", station._screen)
	await end_level(level)
	data.intro_scene = intro


## 背包與商店不用焦點，自己記選到哪一格：每一頁由上往下走到底再走回來，選到的那一格都要看得到。
func _walk_bag(what: String, bag: InventoryScreen) -> void:
	if not bag.is_open():
		bag.open()
	await frames(4)
	for i in bag._pages.size():
		var page := bag._pages[bag._current]
		var seen: Dictionary[Control, bool] = {}
		for side: StringName in [&"down", &"up", &"right", &"left"]:
			for step in 14:
				var at := page.selected_control()
				if at != null:
					seen[at] = true
					if not at.is_visible_in_tree() or not _on_screen(at):
						check(false, _name("%s「%s」選到的那一格看得到" % [what, page.tab_title()]))
				await _press(side)
		var cards := (page.find_children("*", "ItemCard", true, false) + page.find_children("*", "LoadoutLabel", true, false)).filter(func(card: Control) -> bool: return card.is_visible_in_tree())
		check(cards.all(func(card: Control) -> bool: return seen.has(card)), _name("%s「%s」每一格都選得到（%d／%d）" % [what, page.tab_title(), seen.size(), cards.size()]))
		await _press(&"next")
		await frames(2)
	for i in 3:
		if bag.is_open():
			await _press(&"back")
			await frames(3)
	check(not bag.is_open() and not runner.get_tree().paused, _name("%s按返回鍵回到遊戲" % what))


func _walk(what: String, root: Node) -> void:
	var start := _focus()
	check(start != null and root.is_ancestor_of(start), _name("%s：打開時焦點在頁面裡" % what))
	if start == null:
		return
	var seen: Dictionary[Control, bool] = {start: true}
	var queue: Array[Control] = [start]
	var wrong := PackedStringArray()
	while not queue.is_empty():
		var from: Control = queue.pop_back()
		var moved := false
		# 分頁列上的左右是換頁，換頁另外用 E／RB 走。
		for side: StringName in SIDES.slice(0, 2) if from is TabBar else SIDES:
			if not is_instance_valid(from) or not from.is_visible_in_tree():
				break
			from.grab_focus()
			await _press(side)
			var now := _focus()
			if now == null or not root.is_ancestor_of(now):
				wrong.append("%s 按 %s 焦點不見" % [_label(from), side])
			elif now != from:
				moved = true
				if not _on_screen(now) or now is ScrollContainer:
					wrong.append("%s 按 %s 到了看不到的 %s" % [_label(from), side, _label(now)])
				if not seen.has(now):
					seen[now] = true
					queue.append(now)
		if not moved and seen.size() > 1:
			wrong.append("%s 離不開" % _label(from))
	for control: Control in root.find_children("*", "Control", true, false):
		if (control is BaseButton or control is Range) and control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree() \
				and not (control is BaseButton and control.disabled) and not seen.has(control):
			wrong.append("到不了 %s" % _label(control))
	check(wrong.is_empty(), _name("%s：%d 項都到得了、看得到、離得開 %s" % [what, seen.size(), wrong]))
	if is_instance_valid(start) and start.is_visible_in_tree():
		start.grab_focus()
		await frames(1)


func _on_screen(control: Control) -> bool:
	var area := control.get_viewport_rect()
	var above := control.get_parent()
	while above is Control:
		if above is ScrollContainer:
			area = area.intersection((above as Control).get_global_rect())
		above = above.get_parent()
	var visible := area.intersection(control.get_global_rect())
	return visible.size.y >= minf(control.size.y, area.size.y) * 0.6 and visible.size.x > 0.0


## 疊在最上面的那一頁（設定、圖鑑、地圖是暫停頁的子節點）。
func _top(root: Control) -> Node:
	var top := _focus()
	while top != null and top.get_parent() != root:
		top = top.get_parent() as Control
	return top if top != null else root


func _focus() -> Control:
	return runner.get_viewport().gui_get_focus_owner()


func _name(text: String) -> String:
	return "%s（只用%s）" % [text, "手把" if _pad else "鍵盤"]


static func _label(control: Control) -> String:
	return "「%s」" % (control.text if control is Button and not control.text.is_empty() else str(control.name) + ":" + control.get_class())


static func _button(root: Node, text: String) -> Button:
	for button: Button in root.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	return null


func _press(what: StringName) -> void:
	for pressed: bool in [true, false]:
		var event: InputEvent
		if _pad:
			event = InputEventJoypadButton.new()
			event.button_index = PAD[what]
		else:
			event = InputEventKey.new()
			event.keycode = KEYS[what]
			event.physical_keycode = KEYS[what]
		event.pressed = pressed
		runner.get_viewport().push_input(event)
	# 焦點當場就換好；等一格畫面讓捲動與重排跟上（不等物理格，整份走查才不會太久）。
	await runner.get_tree().process_frame
