class_name WardListScenario
extends ScenarioBase
## 病房的寄放清單（NE-614 第四章）：在安全臺的工作檯上塗出字、投進回收櫃、病房外的傘架與員工梯、晚上的帳本。
## --only=bench,box,ward,rack,lane,book 只跑這幾段；--choice=return|sell|keep；--pad 用真的搖桿和 A 鈕塗。

var _want := "keep"
var _pad := "--pad" in OS.get_cmdline_user_args()
var _screen: WardListCounter


func run() -> void:
	Story.auto_skip = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--choice="):
			_want = argument.get_slice("=", 1)
	if await _at("bench", "ch4_factory_safety", 10.6, {}):
		await _walk_to(13.0)
		await capture("bench_prompt")
		await _tap(&"interact")
		await _rub()
		if _want == "sell":
			await _post()
	if await _at("box", "ch4_factory_safety", 14.4, {WardListLoop.CHOICE: "sell"}):
		await _walk_to(15.6)
		await _post()
	if await _at("ward", "ch4_ward_reception", 26.0, {WardListLoop.CHOICE: "return", &"ch4_ward_list_returning": true, &"ch4_visit_signed": true, WardListLoop.BRIEFED: true}):
		await _tap(&"interact")
		await _talk_through("ward")
	if await _at("rack", "ch4_ward_reception", 36.4, {WardListLoop.EGRET_GONE: true, &"ch4_visit_signed": true}):
		await wait(0.6)
		await _tap(&"interact")
		await _talk_through("rack")
	if await _at("lane", "ch4_factory_work", 27.0, {WardListLoop.CHOICE: "keep"}):
		for i in 8:
			await capture("lane_%d" % i)
			await wait(0.35)
	if await _at("stairs", "ch4_factory_work", 69.5, {WardListLoop.STAIRS: true}):
		pass
	if await _at("book", "ch4_pawnshop", 53.5, {&"ch4_pawnshop_homecoming_seen": true}):
		await wait(12.0)   # 章末畫面
		await _tap(&"interact")
		await wait(1.8)
		await capture("book_open")
		await _tap(&"ui_accept")
		await wait(1.2)
	await finish()


func _at(name_of: String, id: String, tile: float, flags: Dictionary) -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only=") and not name_of in argument.get_slice("=", 1).split(","):
			return false
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	StoryItems.acquire(WardListLoop.ITEM, false)
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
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


func _walk_to(tile: float) -> void:
	Input.action_press(&"move_right", 0.6)
	while player.global_position.x < tile * 16.0:
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	await wait(0.5)


## 像人在塗：先上下短短地來回，慢慢往右帶；一格塗完提起來換下一格。
func _rub() -> void:
	_screen = (level.get_node("WardListLoop") as WardListLoop)._screen as WardListCounter
	if _screen == null:
		print("[ward_list] the bench did not open")
		return
	while not _screen.pressing:
		await get_tree().process_frame
	await capture("rub_00_start")
	await wait(0.3)
	var corner := _screen._board.position + _screen._paper.position
	var tall := _screen._paper.size.y / 4.0
	var shot := 0
	for row in [3, 0, 1, 2]:
		var from := corner + Vector2(12.0, (row + 0.5) * tall)
		await _glide(from, 0.35)
		_press(true)
		var stroke := 0
		while is_instance_valid(_screen) and _screen.pressing and _screen.read_rows[row] == 0 and stroke < 60:
			var x := 10.0 + stroke * 6.2
			if x > _screen._paper.size.x - 4.0:
				x = fposmod(x, _screen._paper.size.x)
			var up := -1.0 if stroke % 2 == 0 else 1.0
			await _glide(corner + Vector2(x + up * 3.0, (row + 0.5 + up * (0.6 + 0.04 * sin(stroke * 1.7))) * tall), 0.13)
			if stroke % 12 == 5:
				shot += 1
				await capture("rub_%02d" % shot)
			stroke += 1
		_press(false)
	await wait(0.2)
	await capture("rub_98_done")
	await wait(1.4)
	await capture("rub_99_raised")
	await _talk_through("talk")
	while is_instance_valid(_screen):
		await get_tree().process_frame
	await wait(0.6)
	await capture("rub_back")


func _post() -> void:
	await _walk_to(15.6)
	await capture("box_prompt")
	await _tap(&"interact")
	for i in 16:
		await capture("post_%02d" % i)
		await wait(0.1)
	await _talk_through("box_after")


func _press(down: bool) -> void:
	if not _pad:
		if down:
			Input.action_press(&"ui_accept")
		else:
			Input.action_release(&"ui_accept")
		return
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = down
	button.pressure = float(down)
	Input.parse_input_event(button)


func _stick(push: Vector2) -> void:
	for axis: int in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis as JoyAxis
		motion.axis_value = push[axis]
		Input.parse_input_event(motion)


func _glide(to: Vector2, seconds: float) -> void:
	if _pad:
		for i in 240:
			if not is_instance_valid(_screen) or _screen.reach.distance_to(to) < 5.0:
				break
			_stick((to - _screen.reach).normalized())
			await get_tree().process_frame
		_stick(Vector2.ZERO)
		return
	var from := _screen.reach
	var time := 0.0
	while time < seconds and is_instance_valid(_screen):
		await get_tree().process_frame
		time += get_process_delta_time()
		_screen.reach = from.lerp(to, smoothstep(0.0, 1.0, time / seconds))


## 一句一句按過去；選項出來挑要的那一個。
func _talk_through(name_of: String) -> void:
	for i in 24:
		await wait(1.5)
		if not Story.is_cinematic_active():
			if i > 0:
				return
			continue
		var buttons := get_tree().root.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).is_visible_in_tree() and (b as Button).text != "")
		await capture("%s_%02d" % [name_of, i])
		if buttons.size() >= 3:
			for step in ["return", "sell", "keep"].find(_want):
				await _tap(&"ui_down")
				await wait(0.2)
		await _tap(&"ui_accept")


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
