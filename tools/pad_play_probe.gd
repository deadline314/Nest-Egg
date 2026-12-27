extends Node
## 只用手把從主選單玩完序章和第一章（NE-229）。送出去的只有手把按鈕與搖桿事件（虛擬裝置 999），不呼叫按鈕、不瞬移、不改旗標。
## 走法：照遊戲自己的目標（任務指引的那一步）找路，擋路的敵人用右搖桿瞄準、扳機打掉，到了就按互動。
## 用法：godot --headless --fixed-fps 60 --path . res://tools/pad_play_probe.tscn -- [--until=<旗標>] [--minutes=40] [--save-dir=<絕對路徑>] [--continue]
##   存檔與設定都在自己的資料夾，不碰玩家的。結束印出走過的區域、完成的步驟、用過的按鍵；走不完以代碼 1 結束。
## 合成事件不代替實體手把。

const DEVICE := 999
const TILE := 16.0
const HOME := "user://pad-play"

var _main: Node
var _until := &"ch1_complete"
var _minutes := 40.0
var _continue := false
var _save_dir := ""
var _frame := 0
var _held: Dictionary[int, bool] = {}
var _axes: Dictionary[int, float] = {}
var _release_at: Dictionary[int, int] = {}
var _next_tap := 0
var _used: Dictionary[String, int] = {}
var _log := PackedStringArray()
var _failures := PackedStringArray()
var _path: Array[Vector2i] = []
var _path_goal := Vector2i(-1, -1)
var _path_frame := -999
var _jump_hold := 0
var _where := ""
var _step_flag := ""
var _progress_frame := 0
var _best := INF
var _strafe := 0
var _tries := 0
var _blocked := false
var _errand := Vector2i(-1, -1)
var _switched: Dictionary[int, int] = {}
var _holding := false
var _foe := 0
var _foe_health := 0
var _foe_frame := 0
var _ignored: Dictionary[int, int] = {}
var _path_left := 999
var _trace := false
var _shoving := 0
var _rise := 4
var _picked: Dictionary[String, int] = {}
var _menu_frames := 0
var _apex := 0.0
var _second := false
var _ways_key: Array = []
var _ways_from: Dictionary[Vector2i, Array] = {}
var _touring := false
var _checks := 0
var _tour_at: Dictionary[StringName, StringName] = {&"ch1_rooftop": &"menus", &"ch1_street": &"save", &"ch1_pawnshop": &"shop"}
var _keyboard_seen := PackedStringArray()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--until="):
			_until = StringName(arg.trim_prefix("--until="))
		elif arg.begins_with("--minutes="):
			_minutes = float(arg.trim_prefix("--minutes="))
		elif arg.begins_with("--save-dir="):
			_save_dir = arg.trim_prefix("--save-dir=")
		elif arg == "--trace":
			_trace = true
		elif arg == "--continue":
			_continue = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000
	_run.call_deferred()


func _run() -> void:
	if _save_dir.is_empty():
		_save_dir = ProjectSettings.globalize_path(HOME)
	DirAccess.make_dir_recursive_absolute(_save_dir)
	if not _continue:
		for file in DirAccess.get_files_at(_save_dir):
			DirAccess.remove_absolute(_save_dir.path_join(file))
	Settings.use_storage(_save_dir.path_join("settings.cfg"))
	InputBindings.reload_from_settings()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.set("_run_store", RunSaveStore.new(_save_dir.path_join("slot.json")))
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)
	GameState.flag_changed.connect(func(flag: StringName, value: Variant) -> void:
		if value and not String(flag).begins_with("seen_"):
			_note("旗標 %s = %s" % [flag, value])
		_progress_frame = _frame)
	await _start_from_menu()
	var limit := int(_minutes * 3600.0)
	while _frame < limit and not GameState.has_flag(_until):
		await _step()
		if _frame - _progress_frame > 60 * 90:
			_fail("90 秒沒有進展：%s" % _situation())
			break
	_let_go()
	if not GameState.has_flag(_until) and _failures.is_empty():
		_fail("時間到還沒完成：%s" % _situation())
	print("PAD_PLAY until=%s done=%s minutes=%.1f checks=%d deaths=%d failures=%d" % [_until, GameState.has_flag(_until), _frame / 3600.0, _checks, GameState.deaths, _failures.size()])
	print("PAD_PLAY used=%s" % _used)
	await AudioRelease.settle(get_tree())
	get_tree().quit(0 if _failures.is_empty() else 1)


func _note(text: String) -> void:
	print("[%5.1f 分] %s" % [_frame / 3600.0, text])


func _fail(text: String) -> void:
	_failures.append(text)
	print("FAIL %s" % text)


# --- 手把 -------------------------------------------------------------------

func _button(button: JoyButton, pressed: bool) -> void:
	if _held.get(button, false) == pressed:
		return
	_held[button] = pressed
	var event := InputEventJoypadButton.new()
	event.device = DEVICE
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	if pressed:
		var name := "button %d" % button
		_used[name] = _used.get(name, 0) + 1


func _axis(axis: JoyAxis, value: float) -> void:
	if is_equal_approx(_axes.get(axis, 0.0), value):
		return
	if is_zero_approx(_axes.get(axis, 0.0)):
		var name := "axis %d" % axis
		_used[name] = _used.get(name, 0) + 1
	_axes[axis] = value
	var event := InputEventJoypadMotion.new()
	event.device = DEVICE
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


## 短按一下；every 是兩下之間至少隔幾格。
func _tap(button: JoyButton, every := 12) -> void:
	if _frame < _next_tap or _held.get(button, false):
		return
	_next_tap = _frame + every
	_button(button, true)
	_release_at[button] = _frame + 3


func _let_go() -> void:
	for axis: int in _axes.keys():
		_axis(axis, 0.0)
	for button: int in _held.keys():
		_button(button, false)


func _step() -> void:
	await get_tree().physics_frame
	_frame += 1
	for button: int in _release_at.keys():
		if _frame >= _release_at[button]:
			_release_at.erase(button)
			_button(button, false)
	_play()


# --- 選單 -------------------------------------------------------------------

func _start_from_menu() -> void:
	while not (_main.get("_screen") is MainMenu) or GameplayLock.is_locked():
		await _step()
	for i in 30:
		await _step()
	_note("主選單，焦點在「%s」" % _focus_text())


func _focus_text() -> String:
	var focus := get_viewport().gui_get_focus_owner()
	return "—" if focus == null else str(focus.get(&"text")) if focus.get(&"text") != null else str(focus.name)


func _level() -> Level:
	return _main.get("_screen") as Level


func _situation() -> String:
	var level := _level()
	if level != null and is_instance_valid(level.player):
		var at := _cell(level.player.global_position)
		var walls := _closed_cells(level)
		for y in range(at.y - 10, at.y + 12):
			var row := ""
			for x in range(at.x - 34, at.x + 35):
				var cell := Vector2i(x, y)
				row += "P" if cell == at else "G" if cell == _path_goal else "o" if _path.has(cell) else "D" if walls.has(cell) else level._layout.cell(x, y)
			print("  %3d %s" % [y, row])
	if level == null or not is_instance_valid(level.player):
		return "畫面 %s，焦點「%s」" % [_main.get("_screen"), _focus_text()]
	if _trace:
		var at := _cell(level.player.global_position)
		var walls := _closed_cells(level)
		_find_path(level, _cell(level.player.global_position), Vector2i(-50, -50))
		for y in level._layout.height:
			var row := ""
			for x in level._layout.width:
				var cell := Vector2i(x, y)
				row += "P" if cell == at else "o" if _ways_from.has(cell) else "D" if walls.has(cell) else level._layout.cell(x, y)
			print("MAP %3d %s" % [y, row])
	for node in _levers(level):
		var way := _find_path(level, _cell(level.player.global_position), _cell(node.global_position))
		print("  開關 %s 開 %s 走法 %s" % [_cell(node.global_position), node.get(&"active"), way])
	for node in level.find_children("*", "Gate", true, false):
		var gate := node as Gate
		if gate.global_position.distance_to(level.player.global_position) < 500.0:
			print("  閘門 %s 大小 %s 開 %s 門閂 %s" % [_cell(gate.global_position), gate._size, gate.is_open, gate.data.latch_side])
	print("  血 %d/%d 武器 %s 彈 %d 舉盾 %s 近戰鎖 %s 閒置區 %s 輸入動作 射%s" % [level.player.health.current, level.player.health.max_health, level.player.loadout.active_weapon().id, level.player.loadout.mag_in(level.player.loadout.active_slot), level.player.is_blocking, level.player.is_melee_locked(), level.player._noncombat_room, Input.is_action_pressed(&"shoot")])
	print("  輸入 %s 跳 %d 速度 %s 狀態 %s 看 %s 地上 %s 牆 %s 動作右 %s" % [_axes, _jump_hold, level.player.velocity, level.player.state, level.player.is_watching(), level.player.is_on_floor(), level.player.is_on_wall(), Input.get_axis(&"move_left", &"move_right")])
	return "%s 格 %s，目標 %s %s，過場 %s，鎖住 %s，暫停 %s，焦點「%s」，附近敵人 %s，路 %s，擋住 %s 差事 %s" % [level.data.id, _cell(level.player.global_position), _step_flag, _path_goal,
			Story._current_cinematic if Story.is_cinematic_active() else &"無", GameplayLock.is_locked(), get_tree().paused, _focus_text(),
			_enemies(level).filter(func(e: Enemy) -> bool: return e.global_position.distance_to(level.player.global_position) < 400.0).map(func(e: Enemy) -> String: return "%s%s 血%d" % [e.data.id, _cell(e.global_position), e.health.current]), _path.slice(0, 4), _blocked, _errand]


# --- 每一格決定按什麼 ---------------------------------------------------------

func _play() -> void:
	if _touring:
		_progress_frame = _frame
		return
	var screen: Variant = _main.get("_screen")
	if screen is MainMenu:
		_stand()
		_tap(JOY_BUTTON_A, 40)
		return
	var level := _level()
	if level == null or not is_instance_valid(level.player):
		_stand()
		_tap(JOY_BUTTON_A, 40)
		return
	if _frame % 6 == 0:
		wake_on_screen(level)
	if level.data.id != _where:
		_where = level.data.id
		_path.clear()
		_path_left = 999
		_progress_frame = _frame
		_note("進入 %s" % _where)
	if level.player.is_dead() or get_tree().paused or GameplayLock.is_locked() or Story.is_cinematic_active():
		_stand()
		if not _choose():
			_tap(JOY_BUTTON_A, 14)
		return
	if not _touring and _tour_at.has(level.data.id) and player_ready(level):
		_touring = true
		_tour(level, _tour_at[level.data.id])
		_tour_at.erase(level.data.id)
	if _touring:
		return
	_drive(level)


## 對話選項：用十字鍵移到最少選過的那一項再按 A。選單開著超過半秒焦點還不在選項上，算焦點跑丟。
func _choose() -> bool:
	var panel := get_tree().get_first_node_in_group(CutsceneChoicePanel.GROUP) as CutsceneChoicePanel
	if panel == null or not panel.is_visible_in_tree():
		_menu_frames = 0
		return false
	_menu_frames += 1
	var focus := get_viewport().gui_get_focus_owner() as Button
	var buttons := panel._notes.keys()
	if focus == null or not buttons.has(focus):
		if _menu_frames == 30:
			_fail("對話選單開著，焦點不在選項上（%s）" % _focus_text())
		return true
	if _menu_frames < 30:
		return true
	var want: Button = buttons[0]
	for button: Button in buttons:
		if _picked.get(button.text, 0) < _picked.get(want.text, 0):
			want = button
	if focus == want and _frame >= _next_tap:
		_picked[want.text] = _picked.get(want.text, 0) + 1
		_note("選「%s」" % want.text)
		_tap(JOY_BUTTON_A, 30)
	else:
		_tap(JOY_BUTTON_DPAD_DOWN if buttons.find(want) > buttons.find(focus) else JOY_BUTTON_DPAD_UP, 14)
	return true


## 無頭執行沒有畫面，引擎不會通知「進了鏡頭」，敵人與機關會一直停著；照鏡頭範圍補上同一個通知（只有看不看得到，不改別的）。
static func wake_on_screen(level: Level) -> void:
	if DisplayServer.get_name() != "headless":
		return
	var view := level.player.get_canvas_transform().affine_inverse() * level.player.get_viewport_rect()
	for node in level.find_children("*", "VisibleOnScreenNotifier2D", true, false):
		var gate := node as VisibleOnScreenNotifier2D
		var seen := view.intersects(gate.get_global_transform() * gate.rect)
		if seen == bool(gate.get_meta(&"seen", false)):
			continue
		gate.set_meta(&"seen", seen)
		if gate is VisibleOnScreenEnabler2D:
			var owner_node := gate.get_node_or_null((gate as VisibleOnScreenEnabler2D).enable_node_path)
			if owner_node != null:
				owner_node.process_mode = Node.PROCESS_MODE_INHERIT if seen else Node.PROCESS_MODE_DISABLED
		(gate.screen_entered if seen else gate.screen_exited).emit()


func player_ready(level: Level) -> bool:
	return level.player.is_on_floor() and level.player.state == Player.State.NORMAL and not Transition.is_active()


# --- 順路檢查選單、商店、存讀檔與換裝置 -----------------------------------------

func _tour(level: Level, what: StringName) -> void:
	_stand()
	await _wait_frames(30)
	match what:
		&"menus":
			await _tour_menus(level)
		&"shop":
			await _tour_shop(level)
		&"save":
			await _tour_save(level)
			return
	_touring = false


func _expect(ok: bool, text: String) -> void:
	_checks += 1
	if ok:
		_note("✓ " + text)
	else:
		_fail(text + "（焦點「%s」）" % _focus_text())


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _hit(button: JoyButton, settle := 20) -> void:
	_button(button, true)
	await _wait_frames(3)
	_button(button, false)
	await _wait_frames(settle)


func _focused() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus != null and focus.is_visible_in_tree()


## 往下按到指定的按鈕；按不到就算失敗。
func _seek(target: Control) -> bool:
	for i in 20:
		if target != null and target.has_focus():
			return true
		await _hit(JOY_BUTTON_DPAD_DOWN, 6)
	return target != null and target.has_focus()


func _tour_menus(level: Level) -> void:
	await _hit(JOY_BUTTON_BACK)
	_expect(level._inventory.is_open(), "View 打開背包")
	var pages: Dictionary[int, bool] = {}
	for i in level._inventory._pages.size():
		pages[level._inventory._current] = true
		await _hit(JOY_BUTTON_DPAD_DOWN, 6)
		await _hit(JOY_BUTTON_RIGHT_SHOULDER)
	var opened := level._inventory._pages.filter(func(page: InventoryPage) -> bool: return page.is_open()).size()  # 還沒開放的分頁是藏起來的
	_expect(pages.size() == opened, "RB 走完背包 %d 頁（開放 %d 頁）" % [pages.size(), opened])
	_expect(_keys_are_pad(level._inventory), "背包的按鍵都是手把的")
	await _hit(JOY_BUTTON_B)
	_expect(not level._inventory.is_open() and not get_tree().paused, "B 關上背包")
	await _hit(JOY_BUTTON_START)
	var pause := level._pause_menu
	_expect(pause._root.visible and _focused(), "Menu 打開暫停頁，焦點看得到")
	_expect(_keys_are_pad(pause._root), "暫停頁的按鍵都是手把的")
	_expect(await _seek(pause._map_button), "往下移到「地圖」")
	await _hit(JOY_BUTTON_A, 40)
	_expect(is_instance_valid(pause._navigation) and _focused(), "A 打開地圖，焦點看得到")
	for i in 3:
		await _hit(JOY_BUTTON_RIGHT_SHOULDER, 30)
		_expect(is_instance_valid(pause._navigation) and _focused(), "RB 換到地圖的下一頁，焦點還在")
		_expect(_keys_are_pad(pause._navigation), "這一頁的按鍵都是手把的")
	for i in 6:
		if pause._root.visible:
			await _hit(JOY_BUTTON_B, 30)
	_expect(not pause._root.visible and not get_tree().paused, "B 一路退回遊戲")
	# 換裝置：碰一下鍵盤、滑鼠、再回手把，提示要跟著換。
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F9
	for turn in 2:
		key = key.duplicate()
		key.pressed = turn == 0
		Input.parse_input_event(key)
		await _wait_frames(3)
	_expect(not InputBindings.using_gamepad and InputBindings.primary_label(&"interact") == InputBindings.code_label(InputBindings.get_code(&"interact", 0)), "按鍵盤後提示換成鍵盤")
	_axis(JOY_AXIS_RIGHT_X, 0.9)
	await _wait_frames(3)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_expect(InputBindings.using_gamepad and InputBindings.primary_label(&"interact") == InputBindings.joy_label(&"interact", false), "推搖桿後提示換回手把")
	# 拔掉再插上：遊戲停住、搖桿不能動人，插回按 A 才繼續。
	InputBindings._connected_joypads[DEVICE] = true
	Input.joy_connection_changed.emit(DEVICE, false)
	await _wait_frames(10)
	_expect(InputBindings.is_controller_interrupted() and get_tree().paused, "拔掉手把時遊戲停住並出現提示")
	Input.joy_connection_changed.emit(DEVICE, true)
	await _wait_frames(10)
	_expect(InputBindings.is_controller_interrupted(), "插回去不會自己開跑")
	await _hit(JOY_BUTTON_A)
	_expect(not InputBindings.is_controller_interrupted() and not get_tree().paused and level.player.is_on_floor(), "按 A 繼續，而且沒有跳起來")


func _tour_shop(level: Level) -> void:
	var stations := level.find_children("*", "ShopStation", true, false)
	_expect(not stations.is_empty(), "這一區有商店")
	if stations.is_empty():
		return
	var station := stations[0] as ShopStation
	for i in 60 * 40:
		var offset := station.global_position.x - level.player.global_position.x
		if absf(offset) < 6.0:
			break
		if GameplayLock.is_locked():
			_stand()
			_tap(JOY_BUTTON_A, 14)
		else:
			_follow(level, level.player, _cell(station.global_position))
		await get_tree().physics_frame
	_stand()
	await _wait_frames(20)
	await _hit(JOY_BUTTON_X, 40)
	var screen: Node = station._counter if is_instance_valid(station._counter) else station._screen
	_expect(is_instance_valid(screen), "X 打開商店")
	if not is_instance_valid(screen):
		return
	_expect(_keys_are_pad(screen), "商店的按鍵都是手把的")
	var before := Progression.credits
	await _hit(JOY_BUTTON_A, 40)
	_note("A 買東西：信用點 %d → %d" % [before, Progression.credits])
	for i in 3:
		await _hit(JOY_BUTTON_RIGHT_SHOULDER, 30)
	await _hit(JOY_BUTTON_B, 60)
	_expect(not get_tree().paused and not is_instance_valid(station._counter), "B 離開商店")
	_path.clear()


func _tour_save(level: Level) -> void:
	var id := level.data.id
	var credits := Progression.credits
	await _hit(JOY_BUTTON_START)
	var pause := level._pause_menu
	var back: Button = null
	for button in pause._menu_panel.find_children("*", "Button", true, false):
		if (button as Button).text == pause._text("menu"):
			back = button
	_expect(await _seek(back), "往下移到「回主選單」")
	await _hit(JOY_BUTTON_A)
	for i in 1200:
		if _main.get("_screen") is MainMenu and not GameplayLock.is_locked() and not Transition.is_active():
			break
		await _wait_frames(1)
	await _wait_frames(40)
	var menu := _main.get("_screen") as MainMenu
	_expect(menu != null and menu._continue_button != null and menu._continue_button.has_focus(), "回到主選單，焦點在「繼續」")
	await _hit(JOY_BUTTON_A)
	for i in 1200:
		if _level() != null and not GameplayLock.is_locked() and not Transition.is_active():
			break
		await _wait_frames(1)
	_expect(_level() != null and _level().data.id == id and Progression.credits == credits, "A 讀檔，回到同一區、信用點一樣")
	_touring = false


## 畫面上的按鍵塊在手把模式下只能是手把的按鍵。
func _keys_are_pad(root: Node) -> bool:
	var keyboard := {"Enter": true, "Esc": true, "Escape": true, "Tab": true}
	for entry: Dictionary in InputBindings.ACTIONS:
		for slot in InputBindings.KEY_SLOTS:
			keyboard[InputBindings.code_label(InputBindings.get_code(entry["id"], slot))] = true
	var wrong := PackedStringArray()
	for node in root.find_children("*", "Control", true, false):
		if node.has_meta(Keycap.KEY_META) and (node as Control).is_visible_in_tree() and Keycap.glyph_count(Keycap.text_of(node)) == 0 and keyboard.has(Keycap.text_of(node)):
			wrong.append(Keycap.text_of(node))
	if not wrong.is_empty():
		print("  鍵盤的鍵還在：%s" % wrong)
	return wrong.is_empty()


func _stand() -> void:
	for axis: int in _axes.keys():
		_axis(axis, 0.0)
	_button(JOY_BUTTON_A, _held.get(JOY_BUTTON_A, false) and _release_at.has(JOY_BUTTON_A))
	_jump_hold = 0


func _drive(level: Level) -> void:
	var player: Player = level.player
	if _trace and _frame % 60 == 0:
		_note("人 %s 高 %.0f 速 %s 按A %s 二 %s 血%d 面 %d 瞄 %s 彈 %d %s｜敵 %s" % [_cell(player.global_position), player.global_position.y, player.velocity.round(), _held.get(JOY_BUTTON_A, false), _second, player.health.current, player.facing, player.aim_dir.snapped(Vector2(0.01, 0.01)), player.loadout.mag_in(player.loadout.active_slot), player.loadout.active_weapon().id,
				_enemies(level).filter(func(e: Enemy) -> bool: return e.global_position.distance_to(player.global_position) < 300.0).map(func(e: Enemy) -> String: return "%s%s 血%d %s" % [e.data.id, _cell(e.global_position), e.health.current, e.fsm.current if e.fsm != null else &"—"])])
	_heal(player)
	if _hold(player):
		return
	var fighting := _fight(level, player)
	var goal := _goal(level)
	if goal.is_empty():
		_walk(0.0)
		return
	var cell := _detour(level, player, goal["cell"])
	if _tries > 0:
		cell.x += [0, -2, 2, -1, 1, -3, 3][_tries / 2 % 7]  # 旁邊的東西搶走互動時，像真人一樣挪一步再按
	var feet := Vector2((cell.x + 0.5) * TILE, (cell.y + 1) * TILE)
	var offset := feet - player.global_position
	if _practise(player, offset):
		return
	if absf(offset.x) <= 10.0 and absf(offset.y) <= 20.0 and player.is_on_floor():
		_walk(0.0)
		if _frame >= _next_tap:
			_tries += 1
		_tap(JOY_BUTTON_X, 40)
		return
	if fighting:
		return
	_follow(level, player, cell)


## 序章的練習：站到位置上做那個動作（射擊、近戰、格擋、衝刺），不是按互動。
func _practise(player: Player, offset: Vector2) -> bool:
	var side := 1.0 if offset.x >= 0.0 else -1.0
	var away := absf(offset.x)
	match _step_flag:
		"ch1_prologue_shot_done":
			if away > 130.0:
				return false
			_walk(0.0)
			_axis(JOY_AXIS_RIGHT_X, side)
			_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if _frame % 24 < 4 else 0.0)
		"ch1_prologue_melee_done":
			_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
			if away > 24.0:
				return false
			_walk(0.0)
			_axis(JOY_AXIS_RIGHT_X, side)
			_tap(JOY_BUTTON_Y, 24)
		"ch1_prologue_guard_done":
			if away > 36.0:
				_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
				return false
			_walk(0.0)
			_axis(JOY_AXIS_RIGHT_X, side)
			_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		"ch1_prologue_dash_done":
			_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
			if away > 40.0:
				return false
			_walk(side)
			_tap(JOY_BUTTON_B, 60)
		_:
			return false
	return true


## 目標被閘門擋住時，先去扳走得到的開關、拉走得到的門閂（一個扳過就先試別的）。
func _detour(level: Level, player: Player, goal: Vector2i) -> Vector2i:
	if not _blocked:
		_errand = Vector2i(-1, -1)
		return goal
	if _errand.x >= 0:
		for node in _levers(level):
			if _cell(node.global_position) == _errand and absf(player.global_position.x - node.global_position.x) < 8.0 and player.is_on_floor() \
					and absf(player.global_position.y - node.global_position.y) < 20.0:
				_tap(JOY_BUTTON_X, 40)
				_switched[node.get_instance_id()] = _switched.get(node.get_instance_id(), 0) + 1
				_note("扳 %s %s" % [node.get_script().get_global_name(), _errand])
				_errand = Vector2i(-1, -1)
				_blocked = false
				_path.clear()
				_path_frame = -999
				return goal
		return _errand
	if _frame % 30 != 0:
		return goal
	var least := 999
	for node in _levers(level):
		var used: int = _switched.get(node.get_instance_id(), 0)
		var cell := _cell(node.global_position)
		var path := _find_path(level, _cell(player.global_position), cell)
		if used < least and not path.is_empty() and Vector2(path[-1] - cell).length() <= 1.0:
			least = used
			_errand = cell
	return goal if _errand.x < 0 else _errand


func _levers(level: Level) -> Array[Node2D]:
	var found: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group(MechanismSwitch.GROUP):
		if level.is_ancestor_of(node):
			found.append(node as Node2D)
	return found


## 頭目身上與場上「按住互動」的點（夾臂、儲能匣、鐵鍊、哨子）：走過去按住到完成。
func _hold(player: Player) -> bool:
	var point: BossHoldPoint = null
	for node in _level().find_children("*", "BossHoldPoint", true, false):
		var each := node as BossHoldPoint
		if each.enabled and not each.done and (point == null or player.global_position.distance_to(each.global_position) < player.global_position.distance_to(point.global_position)):
			point = each
	if point == null or player.global_position.distance_to(point.global_position) > 400.0:
		if _holding:
			_button(JOY_BUTTON_X, false)
			_holding = false
		return false
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	if point._in_reach():
		_walk(0.0)
		_button(JOY_BUTTON_X, true)
		if not _holding:
			_note("按住互動：%s %s" % [point.get_parent().name, point.name])
		_holding = true
	else:
		_button(JOY_BUTTON_X, false)
		_holding = false
		_follow(_level(), player, _cell(point.global_position))
	return true


func _heal(player: Player) -> void:
	if player.health.current * 2 <= player.health.max_health and _frame % 90 == 0:
		_tap(JOY_BUTTON_DPAD_UP)


## 遊戲現在指的那一步：在這一區就是那一格，在別區就是要走的那個出口。
func _goal(level: Level) -> Dictionary:
	var guides := level.find_children("*", "QuestGuidance", true, false)
	if guides.is_empty():
		return {}
	var guide := guides[0] as QuestGuidance
	var step := QuestCatalog.current_step(guide._target, GameState.world_flags)
	var location: Dictionary = step.get("location", {})
	var flag := str(step.get("complete_flag", ""))
	if flag != _step_flag:
		_step_flag = flag
		_tries = 0
		_path_left = 999
		_path.clear()
		_note("目標：%s（%s）" % [QuestCatalog.display_text(step, "title") if not step.is_empty() else "—", flag])
	if location.is_empty():
		return {}
	if location["level"] == level.data.resource_path:
		return {"cell": Vector2i(int(location["cell"][0]), int(location["cell"][1]))}
	var exit := guide._first_exit(location["level"])
	if exit.is_empty():
		return {}
	var position: Vector2 = exit["position"]
	return {"cell": Vector2i(int(position.x / TILE), int(position.y / TILE) - 1), "exit": true}


# --- 戰鬥 -------------------------------------------------------------------

func _enemies(level: Level) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and level.is_ancestor_of(enemy) and not enemy._dying and enemy.is_visible_in_tree():
			found.append(enemy)
	return found


## 手上是刀或空槍就按 RB 換下一把；子彈剩不到三成而且還有備彈就按 R3 換彈。
func _ready_gun(player: Player) -> void:
	var loadout := player.loadout
	if loadout.is_reloading():
		return
	if player.holds_melee_weapon() or (loadout.is_dry() and loadout.reserve_in(loadout.active_slot) == 0):
		_tap(JOY_BUTTON_RIGHT_SHOULDER, 30)
	elif loadout.reserve_in(loadout.active_slot) != 0 and loadout.mag_in(loadout.active_slot) * 10 < loadout.active_weapon().magazine_size * 3:
		_tap(JOY_BUTTON_RIGHT_STICK, 30)


## 看得到又夠近的敵人：右搖桿指過去、扳機按住。回傳 true 表示先站著打。
func _fight(level: Level, player: Player) -> bool:
	var from := player.global_position + Vector2(0, -26)
	var target: Enemy = null
	var near := 300.0
	for enemy in _enemies(level):
		var at := enemy.global_position + Vector2(0, -enemy.data.body_size.y * 0.5)
		var distance := from.distance_to(at)
		if _frame < _ignored.get(enemy.get_instance_id(), 0):
			continue
		if distance < near and _clear(player, from, at):
			near = distance
			target = enemy
	if target == null:
		_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_axis(JOY_AXIS_RIGHT_X, 0.0)
		_axis(JOY_AXIS_RIGHT_Y, 0.0)
		return false
	if target.get_instance_id() != _foe or target.health.current < _foe_health:
		if target.get_instance_id() == _foe:
			_progress_frame = _frame
		_foe = target.get_instance_id()
		_foe_health = target.health.current
		_foe_frame = _frame
	elif _frame - _foe_frame > 60 * 6:
		_note("打不到 %s %s：我在 %s，武器 %s，瞄準 %s" % [target.data.id, _cell(target.global_position), _cell(player.global_position), "%s %d/%d" % [player.loadout.active_weapon().id, player.loadout.mag_in(player.loadout.active_slot), player.loadout.reserve_in(player.loadout.active_slot)], Vector2(_axes.get(JOY_AXIS_RIGHT_X, 0.0), _axes.get(JOY_AXIS_RIGHT_Y, 0.0))])
		_ignored[_foe] = _frame + 60 * 60  # 打了六秒都沒傷到：先走，之後再說
		_foe = 0
	var aim := (target.global_position + Vector2(0, -target.data.body_size.y * 0.5) - from).normalized()
	_axis(JOY_AXIS_RIGHT_X, snappedf(aim.x, 0.02))
	_axis(JOY_AXIS_RIGHT_Y, snappedf(aim.y, 0.02))
	_ready_gun(player)
	# 一下一下扣：半自動的槍按住不會連發。
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if _frame % 10 < 6 else 0.0)
	if near < 60.0:
		if _frame % 30 == 0:
			_tap(JOY_BUTTON_Y)
	if near > 170.0 or absf(aim.y) > 0.6:
		return false  # 遠的、上下差很多的邊走邊打，不停下來
	# 拉開距離、偶爾閃一下，不站著挨打。
	if _frame % 50 == 0:
		_strafe = -signi(int(aim.x * 100.0)) if near < 110.0 else signi(int(aim.x * 100.0)) if near > 220.0 else (1 if randf() < 0.5 else -1)
		if near < 130.0:
			_tap(JOY_BUTTON_B)
	_walk(float(_strafe) if player.is_on_floor() and _ground_ahead(level, player, _strafe) else 0.0)
	return true


func _ground_ahead(level: Level, player: Player, side: int) -> bool:
	var at := _cell(player.global_position)
	return side == 0 or (_stands(level, at + Vector2i(side, 0)) and _stands(level, at + Vector2i(side * 2, 0)))


func _clear(player: Player, from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, Layers.WORLD)
	return player.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# --- 走路 -------------------------------------------------------------------

func _walk(direction: float) -> void:
	_axis(JOY_AXIS_LEFT_X, direction)


func _cell(position: Vector2) -> Vector2i:
	return Vector2i(int(floorf(position.x / TILE)), int(roundf(position.y / TILE)) - 1)


func _follow(level: Level, player: Player, goal: Vector2i) -> void:
	var at := _cell(player.global_position)
	if player.is_on_floor() and (_path.is_empty() and _frame - _path_frame > 30 or _path_goal != goal or _frame - _path_frame > 240 or not _path.has(at) and _frame - _path_frame > 30):
		_path = _find_path(level, at, goal)
		_path_goal = goal
		_path_frame = _frame
		if _path.is_empty() and Vector2(at - goal).length() <= 1.0:
			_path = [goal]
		var end := at if _path.is_empty() else _path[-1]
		if _errand.x < 0 and Vector2(end - goal).length() > 1.5:
			_blocked = true
	if _path.is_empty():
		_walk(0.0)
		return
	if _path.size() < _path_left:
		_path_left = _path.size()
		_progress_frame = _frame
	var here := _path.find(at)
	if here >= 0 and player.is_on_floor():
		_path = _path.slice(here + 1)
		_path_frame = _frame
		if _path.is_empty():
			_path = [goal]
	# 平地連著走的那幾格併成一段，搖桿一直推著；要跳、要落下的才一格一格來。
	var next := _path[0]
	var target := Vector2((next.x + 0.5) * TILE, (next.y + 1) * TILE)
	var offset := target - player.global_position
	var up := offset.y < -4.0
	var gap := absi(next.x - at.x) > 1
	_walk(signf(offset.x) if absf(offset.x) > (5.0 if up or gap or absf(offset.y) > 4.0 else 1.0) else 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_shoving = _shoving + 1 if player.is_on_floor() and player.is_on_wall() and absf(player.velocity.x) < 1.0 else 0
	if _shoving == 12:
		var bump := player.get_last_slide_collision()
		_note("被 %s 擋住，跳過去" % [bump.get_collider() if bump != null else null])
	if _shoving > 12 and _shoving % 40 == 13:
		_jump_hold = 0
	if (up or gap or _shoving % 40 == 13) and player.is_on_floor() and _jump_hold == 0:
		_jump_hold = 1
		var top := _crossing(level._layout, _closed_cells(level), at, next)
		_apex = minf(target.y - 14.0, (top + 1) * TILE - 4.0) if (up or gap) and top >= 0 else target.y - 60.0
		_button(JOY_BUTTON_A, true)
	elif _jump_hold > 0:
		_jump_hold += 1
		if _jump_hold > 3 and (player.velocity.y >= 0.0 or player.global_position.y < _apex):
			if _rise > 4 and not _second and player.velocity.y >= 0.0 and not player.is_on_floor() and player.global_position.y > _apex + 8.0:
				_second = not _held.get(JOY_BUTTON_A, false)  # 二段跳：先放開一格，再按一次
				_button(JOY_BUTTON_A, _second)
				_jump_hold = 0 if _second else 4  # 按下後先等幾格再看要不要放
				_jump_hold += 1
			elif not _second or player.velocity.y >= 0.0:
				_button(JOY_BUTTON_A, false)
			if player.is_on_floor():
				_jump_hold = 0
				_second = false
	elif next.y > at.y and next.x == at.x and player.is_on_floor():
		# 從單向平台往下：下＋跳。
		_axis(JOY_AXIS_LEFT_Y, 1.0)
		if _frame % 16 == 0:
			_tap(JOY_BUTTON_A)


## 走得到的下一格：左右走、往下掉、往上或往前跳；關著的門與裂縫牆當成牆。
func _find_path(level: Level, from: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var layout := level._layout
	var walls := _closed_cells(level)
	var extra: Dictionary[Vector2i, bool] = {}
	for cell in SceneAudit._mechanism_platforms(layout):
		extra[cell] = true
	_rise = 8 if level.player.has_air_jump() else 4
	var key := [level.get_instance_id(), walls.hash(), _rise]
	if key != _ways_key:
		_ways_key = key
		_ways_from.clear()
	var cost: Dictionary[Vector2i, float] = {from: 0.0}
	var back: Dictionary[Vector2i, Vector2i] = {}
	var open: Array = [[0.0, from]]
	var settled: Dictionary[Vector2i, bool] = {}
	var closest := from
	var nearest := INF
	while not open.is_empty():
		var next: Array = open.pop_back()
		var at: Vector2i = next[1]
		if settled.has(at):
			continue
		settled[at] = true
		var left := Vector2(at - goal).length()
		if left < nearest:
			nearest = left
			closest = at
		if left <= 1.0:
			break
		for way: Array in _ways(layout, walls, extra, at):
			_relax(open, cost, back, at, way[0], way[1], goal)
	var path: Array[Vector2i] = []
	var step := closest
	while step != from:
		path.push_front(step)
		step = back[step]
	return path


## 從一格一步到得了哪些格與代價；同一張圖、同一組閘門只算一次。
func _ways(layout: LevelLayout, walls: Dictionary[Vector2i, bool], extra: Dictionary[Vector2i, bool], at: Vector2i) -> Array:
	if _ways_from.has(at):
		return _ways_from[at]
	var ways: Array = []
	for dx in range(-6, 7):
		for dy in range(-_rise, 1):
			if dx == 0 and dy == 0:
				continue
			var x := at.x + dx
			var y := at.y + dy
			if x < 1 or x >= layout.width - 1 or y < 3:
				continue
			if absi(dx) > 1 or dy < 0:
				if absi(dx) + maxi(0, -dy - _rise / 2) > 6 or _crossing(layout, walls, at, Vector2i(x, y)) < 0:
					continue
			if not _free(layout, walls, x, y):
				continue
			var land := SceneAudit._land(layout, extra, Vector2i(x, y), 3)
			if land.x < 0 or (dy < 0 and land.y != y) or (absi(dx) > 1 and land.y != y):
				continue
			ways.append([land, absf(dx) + (3.0 if dy < 0 or absi(dx) > 1 else 0.0) + (6.0 if dy < -4 else 0.0) + (land.y - y) * 0.3])
	if layout.cell(at.x, at.y + 1) != SceneAudit.SOLID:
		var below := SceneAudit._land(layout, extra, at + Vector2i(0, 1), 3)
		if below.x >= 0 and below != at:
			ways.append([below, 4.0 + (below.y - at.y) * 0.3])
	_ways_from[at] = ways
	return ways


func _free(layout: LevelLayout, walls: Dictionary[Vector2i, bool], x: int, y: int) -> bool:
	for k in 3:
		if walls.has(Vector2i(x, y - k)) or layout.cell(x, y - k) == SceneAudit.SOLID:
			return false
	return true


## 從 at 跳到 to 時，腳要升到哪一列才翻得過中間的東西（直上、平移、落下）；跳不過回傳 -1。
func _crossing(layout: LevelLayout, walls: Dictionary[Vector2i, bool], at: Vector2i, to: Vector2i) -> int:
	var top := mini(at.y, to.y) - (1 if absi(to.x - at.x) > 1 else 0)
	while at.y - top <= _rise + 1 and top >= 3:
		if not _free(layout, walls, at.x, top):
			return -1
		var clear := true
		for x in range(mini(at.x, to.x), maxi(at.x, to.x) + 1):
			clear = clear and _free(layout, walls, x, top)
		if clear:
			return top
		top -= 1
	return -1


func _relax(open: Array, cost: Dictionary[Vector2i, float], back: Dictionary[Vector2i, Vector2i], at: Vector2i, to: Vector2i, price: float, goal: Vector2i) -> void:
	var total := cost[at] + price
	if cost.has(to) and cost[to] <= total:
		return
	cost[to] = total
	back[to] = at
	var item := [total + Vector2(to - goal).length(), to]
	open.insert(open.bsearch_custom(item, func(a: Array, b: Array) -> bool: return a[0] > b[0]), item)


func _stands(level: Level, cell: Vector2i) -> bool:
	return SceneAudit._supported(level._layout, {}, cell.x, cell.y) and SceneAudit._free_body(level._layout, cell.x, cell.y, 3)


func _closed_cells(level: Level) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for node in level.find_children("*", "Gate", true, false):
		var gate := node as Gate
		if gate.is_open:
			continue
		var top := Vector2i((gate.global_position + Vector2(-gate._size.x * 0.5, -gate._size.y)) / TILE)
		for x in maxi(1, roundi(gate._size.x / TILE)):
			for y in maxi(1, roundi(gate._size.y / TILE)):
				cells[top + Vector2i(x, y)] = true
	return cells
