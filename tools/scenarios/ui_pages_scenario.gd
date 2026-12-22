extends ScenarioBase
## 用鍵盤與滑鼠走完全部頁面，每一頁拍一張並檢查真的開到、真的回得去（NE-228）。
## 事件從輸入系統送進去，走和玩家一樣的路；合成的事件不代替實體手把。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=ui_pages [--size=1920x1080 --text-scale=1.2] [--quick]
## 加 --headless 時不拍圖，只檢查流程。
## --quick 只拍 HUD、地圖與商店（修改前後對照用），不走完整流程。

const STREET := "res://data/levels/ch1_street.tres"
const SHOP := "res://data/shops/supply.tres"
const RIFLE := "res://data/weapons/rifle.tres"
const GRUNT := "res://data/enemies/grunt.tres"

var _checks := 0


func run() -> void:
	if "--text-scale=" not in " ".join(OS.get_cmdline_user_args()):
		Settings.use_storage("user://screenshot-probe-settings.cfg")
		Settings.set_ui_text_scale(1.0)
	GameState.story_autosave = false
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	GameState.pending_portal = &"street_home"
	# 聽完簡報、第一次上街：目標在碼頭倉庫，跨區的方向提示才會出現。
	for flag: StringName in [&"ch1_prologue_exit", &"ch1_dinner_done", &"ch1_heard_brief"]:
		GameState.set_flag(flag)
	level = Level.new()
	# 只看介面：拿掉走路觸發的劇情，不然移動主角會播通訊、擋住按鍵。只改記憶體裡這一份，不存檔；
	# 不用副本，副本沒有路徑，地圖會認不出是哪一區。
	var data := load(STREET) as LevelData
	data.intro_scene = &""
	for i in data.story_triggers.size():
		data.story_triggers[i] = ""
	level.configure(data)
	add_child(level)
	await settle(4)
	player = level.player
	await wait(5.5)
	await clear_enemies()
	Progression.credits = 420
	player.loadout.equip(load(RIFLE))
	await _hud()
	await _maps()
	await _shop()
	await _direction_hint()
	await _walked_maps()
	if "--quick" not in OS.get_cmdline_user_args():
		await _pause_pages()
		await _bag()
		await _threat()
		await _death()
	print("UI_PAGES checks=%d failures=%d" % [_checks, failures])
	await finish()


func capture(file_name: String) -> void:
	if DisplayServer.get_name() != "headless":
		super(file_name)


func _hud() -> void:
	capture("hud")
	player.global_position.x += 140.0  # 離開門口，之後按 E 才不會進門
	snap_camera()
	player.loadout.set_ammo(1, 3, 12)
	await wait(0.6)
	capture("hud_low_ammo")
	player.loadout.set_ammo(1, 0, 12)
	await wait(0.3)
	capture("hud_empty_ammo")
	player.loadout.set_ammo(1, 30, 90)


## 往前走一段再拍：地名提示已經收起，只剩跨區的方向提示。
func _direction_hint() -> void:
	var start := player.global_position
	player.global_position.x += 500.0
	snap_camera()
	# 精簡 HUD 站著不動幾秒才浮出目標與方向；先站滿，免得拍到剛換目標那次提示正在淡出。
	await wait(HudRules.timing("idle_reveal_seconds") + 0.5)
	for i in 16:
		await wait(0.5)
		if level.hud.quest_guidance.direction_shown():
			break
	await wait(0.6)
	_check(level.hud.quest_guidance.direction_shown(), "方向提示出現：%s（說話中：%s，有提示：%s，交戰：%s）" % [level.hud.quest_guidance.direction_text(), TextTraffic.speaker(), PromptLayout.any_showing(), HudRules.hud_combat()])
	capture("hud_direction")
	player.global_position = start
	snap_camera()
	await wait(0.5)


func _maps() -> void:
	await key(KEY_O)
	_check(_page() == "quests", "O 打開任務")
	capture("quests")
	await key(KEY_E)
	_check(_page() == "region", "E 換到區域地圖")
	capture("region")
	await key(KEY_E)
	_check(_page() == "world", "E 換到世界地圖")
	capture("world")
	await key(KEY_Q)
	_check(_page() == "region", "Q 換回區域地圖")
	await _leave_all()
	await key(KEY_M)
	_check(_page() == "region", "M 直接打開地圖")
	await _leave_all()


## 走過一大段之後的區域地圖：從每個站得到的位置看一次，和真的走過一樣記錄。
func _walked_maps() -> void:
	const WAREHOUSE := "res://data/levels/ch1_warehouse.tres"
	var guidance := level.hud.quest_guidance
	for area: String in [STREET, WAREHOUSE]:
		var layout: LevelLayout = guidance.maps.areas[area]["layout"]
		for x in range(2, layout.width / 2, 4):
			for y in range(1, layout.height - 1):
				if layout.cell(x, y) not in "#=" and layout.cell(x, y + 1) in "#=":
					guidance.state.reveal(area, guidance.maps.visible_cells(area, (Vector2(x, y) + Vector2.ONE * 0.5) * layout.tile_size, GameState.world_flags))
	await key(KEY_M)
	capture("region_walked")
	var screen := get_tree().root.find_children("*", "QuestMapScreen", true, false)[0] as QuestMapScreen
	screen._jump_to_map(WAREHOUSE)
	await get_tree().create_timer(0.5, true, false, true).timeout
	capture("region_walked_warehouse")
	await _leave_all()


func _shop() -> void:
	var station := ShopStation.new()
	station.configure(load(SHOP), Vector2i(player.global_position / 16.0))
	station.position = player.global_position
	level._entities.add_child(station)
	await wait(0.5)
	await key(KEY_E)
	_check(is_instance_valid(station._screen) and station._screen._is_open, "E 打開商店")
	if not is_instance_valid(station._screen) or not station._screen._is_open:
		station._open()
	await wait(0.6)
	capture("shop")
	await key(KEY_DOWN)
	var before := Progression.credits
	await key(KEY_ENTER)
	_check(Progression.credits < before, "↓ 選下一項、Enter 購買")
	capture("shop_bought")
	await key(KEY_ESCAPE)
	_check(not station._screen._is_open and not get_tree().paused, "Esc 離開商店")
	station.queue_free()
	await wait(0.3)


func _pause_pages() -> void:
	await key(KEY_ESCAPE)
	var menu := level._pause_menu
	_check(menu._root.visible, "Esc 打開暫停")
	capture("pause")
	for page: Array in [["任務", "quests"], ["地圖", "region"]]:
		await _pick(page[0])
		_check(_page() == page[1], "鍵盤選「%s」" % page[0])
		await key(KEY_ESCAPE)
		_check(_page().is_empty() and menu._root.visible, "Esc 從「%s」回到暫停" % page[0])
		_check(_focus_text() == page[0], "焦點回到「%s」" % page[0])
	for title: String in ["設定", "圖鑑"]:
		await _pick(title)
		capture("pause_" + ("settings" if title == "設定" else "codex"))
		if title == "設定":
			for i in 3:
				await key(KEY_E)
				capture("settings_%d" % (i + 1))
		await key(KEY_ESCAPE)
		_check(menu._root.visible and _focus_text() == title, "Esc 從「%s」回到暫停，焦點還在" % title)
	# 滑鼠：點「地圖」進去、Esc 回來，再點「繼續」。
	await _click("地圖")
	_check(_page() == "region", "滑鼠點「地圖」")
	await key(KEY_ESCAPE)
	await _click("繼續")
	_check(not get_tree().paused, "滑鼠點「繼續」回到遊戲")


func _bag() -> void:
	await key(KEY_TAB)
	var bag := level._inventory
	_check(bag._is_open, "Tab 打開背包")
	for i in bag._pages.size():
		_check(bag._current == i, "E 換到背包第 %d 頁" % (i + 1))
		capture("bag_%d" % i)
		await key(KEY_DOWN)
		await key(KEY_E)
	_check(bag._current == 0, "最後一頁再按 E 回到第一頁")
	await key(KEY_TAB)
	_check(not bag._is_open and not get_tree().paused, "Tab 關上背包")


## 通訊說話時敵人正在瞄準：看得到人物、敵人、預告與通訊卡，彼此不蓋住。
func _threat() -> void:
	var enemy := spawn_enemy(GRUNT, player.global_position.x / 16.0 + 8.0, player.global_position.y)
	Story._scenes["shot_radio"] = {"mode": "radio", "lines": [{"speaker": "mei", "text": "巷口一個。你先蹲下，等他打完再過去。"}]}
	Story.play(&"shot_radio", false)
	for i in 8:
		if i == 3:
			Input.action_press(&"move_down")
		if i == 5:
			Input.action_release(&"move_down")
			# 敵人在通訊卡原本的位置出現（例如站在平台上）：卡片要自己讓開。
			enemy.set_physics_process(false)
			enemy.global_position.y -= 95.0
		if player.health.current < 3:
			player.health.heal(player.health.max_health)
		_point_at(enemy.global_position)
		await wait(0.5)
		var card: Rect2 = Story._layer._radio_root.get_global_rect()
		if Story._layer._radio_root.visible and is_instance_valid(enemy):
			var body: Rect2 = get_viewport().get_canvas_transform() * enemy.prompt_obstacle_rect()
			_check(not card.intersects(body), "通訊卡不蓋住敵人（第 %d 張）" % i)
			var rin: Rect2 = get_viewport().get_canvas_transform() * player._visual.rig.visual_bounds()
			_check(not card.intersects(rin), "通訊卡不蓋住凜（第 %d 張，蹲下：%s）" % [i, player.is_crouching])
		capture("threat_%d" % i)
	enemy.queue_free()
	Story.reset_active_presentation(&"leave")


func _death() -> void:
	Story._death_scenes.clear()  # 第一次倒下會改播診所的劇情；這裡要看的是一般死亡畫面
	player.health.setup(1, 0.0)
	player.health.kill(DamageInfo.create(99, Combat.Team.ENEMY, &"grunt_shot"))
	await wait(Level.DEATH_SCREEN_DELAY + 2.5)
	capture("death")
	await key(KEY_RIGHT)
	_check(_focus_text() == "回主選單", "→ 選到「回主選單」（目前是「%s」）" % _focus_text())
	await key(KEY_LEFT)


# ---------------------------------------------------------------------------
# 送事件與讀狀態
# ---------------------------------------------------------------------------

func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().create_timer(0.08, true, false, true).timeout
	await get_tree().create_timer(0.45, true, false, true).timeout


## 滑鼠指到場景裡的一點：凜會朝那邊瞄準。
func _point_at(world: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = get_viewport().get_screen_transform() * get_viewport().get_canvas_transform() * world
	Input.parse_input_event(move)


func _click(text: String) -> void:
	var button := _button_named(get_tree().root, text)
	_check(button != null, "畫面上有「%s」" % text)
	if button == null:
		return
	var at := button.get_viewport().get_screen_transform() * button.get_global_transform_with_canvas() * (button.size * 0.5)
	var move := InputEventMouseMotion.new()
	move.position = at
	Input.parse_input_event(move)
	await settle(2)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		Input.parse_input_event(event)
		await settle(2)
	await get_tree().create_timer(0.5, true, false, true).timeout


## 用 ↓ 一格一格移到指定的項目再按 Enter。
func _pick(text: String) -> void:
	for i in 12:
		if _focus_text() == text:
			await key(KEY_ENTER)
			return
		await key(KEY_DOWN)
	_check(false, "用 ↓ 移得到「%s」" % text)


func _leave_all() -> void:
	for i in 4:
		if not get_tree().paused:
			return
		await key(KEY_ESCAPE)
	_check(not get_tree().paused, "Esc 一路回到遊戲")


func _page() -> String:
	var screen := level._pause_menu._navigation
	return screen._page if is_instance_valid(screen) else ""


func _focus_text() -> String:
	var owner := get_viewport().gui_get_focus_owner() as Button
	return owner.text.strip_edges() if owner != null else ""


func _button_named(node: Node, text: String) -> Button:
	var button := node as Button
	if button != null and button.is_visible_in_tree() and button.text.strip_edges() == text:
		return button
	for child in node.get_children():
		var found := _button_named(child, text)
		if found != null:
			return found
	return null


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		failures += 1
	print("UI_PAGES %s %s" % ["ok  " if ok else "FAIL", what])
