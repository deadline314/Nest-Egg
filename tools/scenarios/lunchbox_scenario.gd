class_name LunchboxScenario
extends ScenarioBase
## 老賈的鐵便當盒（NE-614 第三章）：櫃子上拿下來、在掛號櫃台上敲開、放回桌上、戰鬥中敲、晚上的帳本。
## --only=shelf,counter,desk,fight,book 只跑這幾段；--choice=return|keep。

var _want := "return"
var _screen: LunchboxCounter


func run() -> void:
	Story.auto_skip = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--choice="):
			_want = argument.get_slice("=", 1)
	if await _at("shelf", "res://data/levels/ch3_clinic.tres", 13.4, {&"ch3_clinic_access": true}, false):
		await _tap(&"interact")
		await _talk_through("shelf")
	if await _at("counter", "res://data/levels/ch3_clinic.tres", 27.3, {&"ch3_clinic_access": true, &"ch3_lunchbox_taken": true}):
		await _tap(&"interact")
		await _counter()
	if await _at("desk", "res://data/levels/ch3_gate_hall.tres", 30.7, {&"ch3_lunchbox_choice": "return"}):
		await _tap(&"interact")
		for i in 14:
			await capture("desk_%02d" % i)
			await wait(0.1)
		await _talk_through("desk_after")
	EnemyEntrance.enabled = false
	Enemy.activation_culling_enabled = false
	if await _at("fight", "res://data/levels/ch3_gate_hall.tres", 31.0, {&"ch3_lunchbox_choice": "keep", &"ch3_janus_intro_seen": true}):
		var loop := level.get_node("LunchboxLoop") as LunchboxLoop
		player.health.setup(200, 0.6)
		var waited := 0.0
		while not loop._boss.fsm.is_in(&"windup") and waited < 15.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		print("[lunchbox] %s after %.1f s" % [loop._boss.fsm.current, waited])
		loop.knock()
		for i in 16:
			await capture("knock_%02d" % i)
			await wait(0.1 if i < 9 else 0.4)
	if await _at("book", "res://data/levels/ch3_pawnshop.tres", 53.5, {&"ch3_lunchbox_choice": "return", &"ch3_lunchbox_returned": true, &"ch3_trade_overheard": true}, false):
		await _tap(&"interact")
		await wait(1.6)
		await capture("book_open")
		await _tap(&"ui_accept")
		await wait(1.2)
	await finish()


func _at(name_of: String, path: String, tile: float, flags: Dictionary, holding := true) -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only=") and not name_of in argument.get_slice("=", 1).split(","):
			return false
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if holding:
		StoryItems.acquire(LunchboxLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	if is_instance_valid(level):
		level.queue_free()
		await settle(4)
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	player.global_position.x = tile * 16.0
	player.facing = 1
	snap_camera()
	await wait(TITLE_CARD_TIME)
	await capture(name_of)
	return true


func _counter() -> void:
	_screen = (level.get_node("LunchboxLoop") as LunchboxLoop)._screen
	if _screen == null:
		print("[lunchbox] the counter did not open")
		return
	await wait(1.1)
	await capture("counter_0_band")
	while not _screen.pressing:
		await get_tree().process_frame
	await wait(0.5)
	# 先敲中間、再沿著邊敲一圈；鏽住的地方多敲幾下。
	await _glide(LunchboxCounter.BOX_AT + Vector2(20, 10), 0.6)
	await _knock(2)
	for step in 8:
		var i := (step + 4) % 8
		await _glide(LunchboxCounter.BOX_AT + LunchboxCounter.SPOTS[i] * LunchboxCounter.RIM, 0.42)
		await capture("counter_1_spot%d" % i)
		while is_instance_valid(_screen) and _screen.pressing and _screen.stuck[i] > 0:
			await _knock(1)
			await capture("counter_1_spot%d_%d" % [i, _screen.stuck[i]])
		if _screen.pressing:
			await _knock(1)
	await wait(0.5)
	await capture("counter_2_pop")
	await wait(1.6)
	await capture("counter_3_names")
	await _talk_through("counter_4")
	while is_instance_valid(_screen):
		await get_tree().process_frame
	await wait(0.6)
	await capture("counter_5_back")


func _knock(times: int) -> void:
	for i in times:
		await _tap(&"ui_accept")
		await wait(0.24)


## 一句一句按過去；選項出來挑要的那一個。
func _talk_through(name_of: String) -> void:
	for i in 24:
		await wait(1.4)
		if not Story.is_cinematic_active():
			if i > 0:
				return
			continue
		var buttons := get_tree().root.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).is_visible_in_tree() and (b as Button).text != "")
		await capture("%s_%02d" % [name_of, i])
		if buttons.size() >= 2 and _want == "keep":
			await _tap(&"ui_down")
			await wait(0.2)
		await _tap(&"ui_accept")


func _glide(to: Vector2, seconds: float) -> void:
	var from := _screen.reach
	var time := 0.0
	while time < seconds:
		await get_tree().process_frame
		time += get_process_delta_time()
		_screen.reach = from.lerp(to, smoothstep(0.0, 1.0, time / seconds))


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
