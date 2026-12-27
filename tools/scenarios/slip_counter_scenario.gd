class_name SlipCounterScenario
extends ScenarioBase

const LEVEL := "res://data/levels/ch2_pawnshop.tres"
## 手怎麼走：哪一樣放到哪一個角。印章放得太快，會被紙推開一點；鈴第一次放在字上，再拿開。
const MOVES := [[&"stamp", Vector2(92, -116)], [&"teacup", Vector2(-91, 116)], [&"bell", Vector2(2, 70)], [&"bell", Vector2(91, 116)]]

var _screen: SlipCounter
var _shots := false


func run() -> void:
	var want := "keep"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--choice="):
			want = argument.get_slice("=", 1)
		elif argument == "--shots":
			_shots = true
	Story.auto_skip = false
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [&"ch2_brief_done", &"ch2_morning_settled", &"ch2_radio_repaired", &"minigame_ch2_pawnshop_appraisal_done"]:
		GameState.set_flag(flag, true)
	GameState.set_flag(&"appraisal_watch", "taken")
	GameState.set_flag(&"appraisal_camera", "returned")
	GameState.set_flag(&"appraisal_ring", "taken")
	StoryItems.acquire(SlipLoop.ITEM, false)
	var data := (load(LEVEL) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	player.global_position.x = 856.0
	player.facing = -1
	snap_camera()
	await wait(TITLE_CARD_TIME)
	_screen = (level.get_node("SlipLoop") as SlipLoop).look()
	if _shots:
		await wait(0.42)
		await capture("0_bend")
	while not _screen.pressing:
		await get_tree().process_frame
	await wait(0.8)
	await _shot("1_curled")
	for i in MOVES.size():
		await _carry(MOVES[i][0], MOVES[i][1], i)
	var asked := false
	var wrote := false
	while is_instance_valid(_screen) and _screen.scale.x > 0.0:
		await get_tree().process_frame
		if not is_instance_valid(_screen):
			break
		if Story.is_cinematic_active() or GameplayLock.is_locked():
			if not asked:
				asked = true
				await wait(0.7)
				await _shot("6_read")
			await _talk(want)
		elif not wrote and _screen._book.written > 0.5:
			wrote = true
			await _shot("7_write")
		elif _screen._book.written >= 1.0 and _screen._legend.template != "":
			await wait(0.6)
			await _shot("8_ledger")
			await _tap(&"ui_right")
			await wait(1.2)
			await _tap(&"ui_right")
			await wait(1.3)
			await _shot("9_mods")
			await _tap(&"ui_left")
			await wait(1.0)
			await _tap(&"ui_accept")
			await wait(1.2)
	await wait(0.6)
	await _shot("10_back")
	print("[slip] choice=%s holds=%s" % [SlipLoop.choice(), StoryItems.holds(SlipLoop.ITEM)])
	await finish()


## 等字念完，再按下一句；選項出來就挑要的那一個。
func _talk(want: String) -> void:
	await wait(1.5)
	var buttons := get_tree().root.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).is_visible_in_tree() and (b as Button).text != "")
	if buttons.size() >= 3:
		await _shot("7_choice")
		var order := ["return", "sell", "keep"]
		for unused in order.find(want):
			await _tap(&"ui_down")
			await wait(0.2)
	await _tap(&"ui_accept")
	await wait(0.2)


func _carry(id: StringName, to: Vector2, index: int) -> void:
	var weight: CounterWeight = null
	for i in _screen.weights.size():
		if StringName(str(_screen._spec["weights"][i]["id"])) == id:
			weight = _screen.weights[i]
	await _glide(weight.position + Vector2(0, -12), 0.5)
	await _tap(&"ui_accept")
	await wait(0.45)
	var goal := _screen.slip.position + _screen.slip.on_table(to) - _screen._grip
	await _glide(goal, 0.4 if index == 0 else 0.75, index)
	if index > 0:
		await wait(0.1)
	await _tap(&"ui_accept")
	await wait(0.75)
	await _shot("%d_%s_down" % [index + 2, id])


func _glide(to: Vector2, seconds: float, index := -1) -> void:
	var from := _screen.reach
	var time := 0.0
	var half := false
	while time < seconds:
		await get_tree().process_frame
		time += get_process_delta_time()
		var t := smoothstep(0.0, 1.0, time / seconds) if index != 0 else minf(1.0, time / seconds)
		_screen.reach = from.lerp(to, t) + Vector2(0, -16.0 * sin(PI * t))
		if index == 1 and not half and t > 0.5:
			half = true
			await _shot("2b_carrying")


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func _shot(file_name: String) -> void:
	if _shots:
		await capture(file_name)
