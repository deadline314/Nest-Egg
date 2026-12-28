class_name LanternScenario
extends ScenarioBase
## 第五章的燈籠（NE-614）：後巷近看、追逐的兩種選擇、掛回去、第六章必安送毛巾。
## --only=look,hang,take,back,again,visit,dry 只跑這幾段；--choice=hang|take。

var _want := "hang"
var _screen: LanternCounter


func run() -> void:
	Story.auto_skip = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--choice="):
			_want = argument.get_slice("=", 1)
	if await _at("look", "ch5_back_alley", 34.5, {}):
		await _walk_to(32.6)
		await capture("look_prompt")
		await _tap(&"interact")
		await _turn()
	if await _at("again", "ch5_back_alley", 32.8, {LanternLoop.CHOICE: "hang", LanternLoop.RETURNED: true, LanternLoop.WITH_HIM: true, LanternLoop.SINCE: true}):
		await _tap(&"interact")
		while not Story.is_cinematic_active():
			await wait(0.7)
			await capture("again")
		await _talk_through("again_talk")
	if await _at("back", "ch5_back_alley", 34.5, {LanternLoop.CHOICE: "take", LanternLoop.WITH_HIM: true, LanternLoop.SINCE: true}, true):
		await _walk_to(32.8)
		await _tap(&"interact")
		await wait(0.8)
		await _talk_through("back_talk")
		for i in 9:
			await capture("back_%02d" % i)
			await wait(0.22)
	if await _at("chase", "ch5_basement_stair", 20.0, {LanternLoop.CHOICE: _want, LanternLoop.RETURNED: _want == "hang"}, _want == "take"):
		await _chase()
	if await _at("visit", "ch6_pawnshop", 56.0, {LanternLoop.RETURNED: true, &"ch6_bath_stool_set": true, &"ch6_bath_clothes_set": true, &"ch6_counter_care_done": true}):
		Story._seen[SongBookLoop.LEDGER] = true
		await _visit()
	if await _at("dry", "ch6_pawnshop", 56.0, {LanternLoop.RETURNED: true, &"ch6_bath_stool_set": true, &"ch6_bath_clothes_set": true, &"ch6_counter_care_done": true, &"ch6_act_visit_bian": true}):
		await _dry()
	await finish()


func _dry() -> void:
	while not is_instance_valid(player) or GameplayLock.is_locked():
		await wait(0.2)
	await wait(0.5)
	await capture("dry_folded")
	await _tap(&"interact")
	for i in 30:
		await wait(0.2)
		if not _movie():
			await capture("dry_%02d" % i)


func _visit() -> void:
	var visitors := level.get_node("LedgerVisitors") as LedgerVisitors
	var shot := 0
	while shot < 60 and not (is_instance_valid(visitors._guest) and visitors._guest.done):
		await wait(0.5)
		if not _movie():
			await capture("visit_%02d" % shot)
		shot += 1
	print("[lantern] misses: ", visitors._guest.misses if is_instance_valid(visitors._guest) else PackedStringArray())
	await wait(0.6)
	await _dry()


func _movie() -> bool:
	return OS.has_feature("movie")


## 往前跑一小段，等他出來：帶著燈籠的話吹熄一次。
func _chase() -> void:
	var haul := level.get_node("Haul") as HaulEncounter
	player.global_position.x = 24.0 * 16.0
	var time := 0.0
	var shot := 0
	Input.action_press(&"move_right")
	var loop := level.get_node("LanternLoop") as LanternLoop
	while time < 24.0:
		await wait(0.2)
		time += 0.2
		var gap := absf(haul.porter.actor.position.x - player.global_position.x)
		if loop.can_blow() and gap < 130.0:
			Input.action_release(&"move_right")   # 他進了燈光才停下來吹
			if gap < 100.0:
				await _tap(&"interact")
		elif player.global_position.x > 60.0 * 16.0:
			Input.action_release(&"move_right")
		else:
			Input.action_press(&"move_right")
			if player.is_on_floor() and absf(player.velocity.x) < 10.0:
				Input.action_press(&"jump")
				await wait(0.3)
				time += 0.3
				Input.action_release(&"jump")
		if not _movie() and haul.porter.visible:
			await capture("chase_%02d" % shot)
			shot += 1
	Input.action_release(&"move_right")


func _turn() -> void:
	_screen = (level.get_node("LanternLoop") as LanternLoop)._screen as LanternCounter
	await wait(2.2)
	await capture("turn_found")
	while not Story.is_cinematic_active():
		await get_tree().process_frame
	await _talk_through("found")
	while not _screen.pressing:
		await get_tree().process_frame
	await wait(0.7)
	await capture("turn_00")
	var shot := 1
	while is_instance_valid(_screen) and _screen.pressing and shot < 60:
		Input.action_press(&"ui_accept")
		Input.action_press(&"ui_right")
		await wait(0.4)
		await capture("turn_%02d" % shot)
		await wait(0.5)
		Input.action_release(&"ui_right")
		Input.action_release(&"ui_accept")
		await wait(0.75)
		await capture("turn_%02d" % (shot + 1))
		shot += 2
		if not _screen.pressing:
			break
		Input.action_press(&"ui_left")
		await wait(0.85)
		Input.action_release(&"ui_left")
	print("[lantern] strokes: ", shot / 2)
	while not Story.is_cinematic_active():
		await get_tree().process_frame
	for i in 14:
		await wait(1.2)
		if _screen._choice != &"" and not Story.is_cinematic_active():
			break
		await capture("talk_%02d" % i)
		var buttons := get_tree().root.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).is_visible_in_tree() and (b as Button).text != "")
		if buttons.size() >= 2 and _want == "take":
			await _tap(&"ui_down")
			await wait(0.3)
		await _tap(&"ui_accept")
	for i in 10:
		await wait(0.18)
		await capture("after_%02d" % i)
	await wait(1.5)
	await capture("after_world")


func _talk_through(name_of: String) -> void:
	for i in 20:
		if not Story.is_cinematic_active():
			break
		await wait(1.2)
		await capture("%s_%d" % [name_of, i])
		await _tap(&"ui_accept")
		await wait(0.35)


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().physics_frame
		await get_tree().physics_frame


func _walk_to(tile: float) -> void:
	var action := &"move_right" if player.global_position.x < tile * 16.0 else &"move_left"
	var side := signf(tile * 16.0 - player.global_position.x)
	Input.action_press(action, 0.6)
	while (tile * 16.0 - player.global_position.x) * side > 0.0:
		await get_tree().physics_frame
	Input.action_release(action)
	await wait(0.5)


func _at(name_of: String, id: String, tile: float, flags: Dictionary, holding := false) -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only=") and not name_of in argument.get_slice("=", 1).split(","):
			return false
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if holding:
		StoryItems.acquire(LanternLoop.ITEM, false)
	Story.outcomes.refresh_derived()
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.outro_scene = &""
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
