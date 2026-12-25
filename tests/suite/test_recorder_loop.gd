class_name RecorderLoopSuite
extends TestSuite
## 紅色錄音機的一圈（NE-612）：街上掉下來、撿起來、櫃台上看清楚、三種決定、倉庫與看門狗聽得到。

const STREET := "res://data/levels/ch1_street.tres"
const SHOP := "res://data/levels/ch1_pawnshop.tres"
const WAREHOUSE := "res://data/levels/ch1_warehouse.tres"


func run() -> void:
	_test_data()
	await _test_street()
	await _test_counter_choice(&"keep")
	await _test_counter_choice(&"pawn")
	await _test_returned_street()
	await _test_warehouse_guard()
	await _test_warehouse_bowl()
	await _test_supper_guard()
	await _test_watchdog_hears()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RecorderLoop.PATH))


func _open(path: String, flags: Array[StringName] = [], carrying := false) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch1_dinner_done", true)
	for flag in flags:
		GameState.set_flag(flag, true)
	if carrying:
		StoryItems.acquire(RecorderLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


## 同一輪再走進同一關（旗標與東西都留著）。
func _spawn_again(path: String) -> Level:
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	var level := await spawn_level(data)
	await physics_frames(3)
	return level


func _loop(level: Level) -> RecorderLoop:
	return level.get_node_or_null("RecorderLoop") as RecorderLoop


func _test_data() -> void:
	var spec := _spec()
	check(RecorderLoop.check(spec) == "", "the recorder's data is complete")
	for text: Dictionary in [spec["cover"]] + (spec["prompts"] as Dictionary).values():
		check(text.has("zh") and text.has("en") and text.has("ja"), "every recorder text has three languages")
	var broken := spec.duplicate(true)
	broken["street"].erase("shelf")
	check(RecorderLoop.check(broken).begins_with("street/shelf"), "a missing place is named")
	for id in RecorderLoop.scene_ids():
		check(Story.has_scene(id), "the recorder scene exists: %s" % id)
	check(str(Story.scene_lines(&"ch1_t_rec_ledger_pawn")).contains(str(int(spec["pawn_credits"]))), "the ledger says what he really paid")


func _test_street() -> void:
	var level := await _open(STREET)
	var loop := _loop(level)
	check(loop != null and loop._on_shelf != null, "the recorder waits on the stall")
	var at: Vector2 = loop._on_shelf.global_position
	loop._knock_off(at)
	await physics_frames(90)
	check(is_instance_valid(loop._out) and loop._out.state == Throwable.State.REST, "it falls and stays on the ground")
	check(loop._out.is_playing(), "it is still running when it lands")
	loop._out.stow()
	await physics_frames(2)
	check(StoryItems.holds(RecorderLoop.ITEM), "picking it up puts it in the bag")
	await end_level(level)


func _test_counter_choice(choice: StringName) -> void:
	var level := await _open(SHOP, [], true)
	var loop := _loop(level)
	check(loop._spot != null, "Old K can be shown the recorder")
	var before := Progression.credits
	loop._on_decided(choice)
	await physics_frames(2)
	check(GameState.has_flag(RecorderLoop.DECISIONS[choice]) and RecorderLoop.decided(), "the choice is remembered: %s" % choice)
	check(StoryItems.holds(RecorderLoop.ITEM) == (choice != &"pawn"), "only a pawned recorder stays at the shop")
	check((Progression.credits > before) == (choice == &"pawn"), "only pawning pays")
	await end_level(level)
	var saved: Variant = JSON.parse_string(JSON.stringify(GameState.story_progress_snapshot()))
	GameState.start_new_run(GameState.difficulties[1])
	check(not RecorderLoop.decided(), "a new run starts without a decision")
	GameState.restore_story_progress(saved)
	check(GameState.has_flag(RecorderLoop.DECISIONS[choice]) and StoryItems.holds(RecorderLoop.ITEM) == (choice != &"pawn"), "the choice and the recorder survive saving and loading: %s" % choice)


func _test_returned_street() -> void:
	var level := await _open(STREET, [RecorderLoop.RETURNING], true)
	var loop := _loop(level)
	var her: NpcActor = runner.get_tree().get_nodes_in_group(NpcActor.GROUP).filter(func(npc: NpcActor) -> bool: return npc.data.id == &"ch1_street_flyer")[0]
	level.player.global_position = her.global_position + Vector2(-40.0, 0.0)
	await physics_frames(4)
	loop._on_scene_started(RecorderLoop.HANDED_OVER, &"dialogue")
	await physics_frames(4)
	var hands := loop._handover
	check(hands != null and hands._body.visible and hands._body.global_position.x < her.global_position.x - 10.0, "Rin holds it out while they talk")
	loop._on_scene_finished(RecorderLoop.HANDED_OVER)
	check(level.player.is_noncombat_room() and loop._shown == null, "she keeps her gun away while handing it over, and the stall is still dark")
	await physics_frames(90)
	check(absf(hands._body.global_position.x - her.global_position.x) < 14.0, "it ends up in the other woman's hand")
	check(not level.player.is_noncombat_room(), "then Rin has her hands back")
	level.player.global_position.x = her.global_position.x + RecorderHandover.OUT_OF_SIGHT + 40.0
	for i in 3:
		await runner.get_tree().process_frame
	check(StoryItems.was_transferred(RecorderLoop.ITEM) and GameState.has_flag(RecorderLoop.RETURNED), "she has it back")
	check(loop._shown != null and loop._shown.fixed_antenna, "the stall is lit and plays")
	await end_level(level)
	level = await _open(STREET, [RecorderLoop.RETURNED])
	StoryItems.acquire(RecorderLoop.ITEM, false)
	await end_level(level)
	level = await _spawn_again(STREET)
	loop = _loop(level)
	check(loop._shown != null, "the stall is still lit when she comes back")
	var near := runner.get_tree().get_nodes_in_group(&"enemies").filter(func(e: Enemy) -> bool:
		return absf(e.global_position.x - loop._shown.global_position.x) < 150.0 and absf(e.global_position.y - 512.0) < 60.0)
	check(near.is_empty(), "nobody stands guard at the lit stall")
	await end_level(level)


func _test_warehouse_guard() -> void:
	var level := await _open(WAREHOUSE, [RecorderLoop.PAWNED])
	await physics_frames(4)
	var loop := _loop(level)
	var guard := loop._guard
	check(guard != null and guard.is_lured() and guard.facing == 1, "the guard listens with his back to the door")
	guard.health.take_damage(DamageInfo.create(999, Combat.Team.PLAYER, &"test"))
	await physics_frames(4)
	check(is_instance_valid(loop._out) and loop._out.borrowed, "the recorder is free to use once he is down")
	check(not loop._out.stow(), "a borrowed recorder does not go into the bag")
	check(not loop._out.is_playing(), "it stays quiet until someone moves it")
	await end_level(level)


func _test_warehouse_bowl() -> void:
	var level := await _open(WAREHOUSE, [RecorderLoop.RETURNED])
	await physics_frames(30)
	var bowl: RingingBowl = null
	for child in level.get_children():
		if child is RingingBowl:
			bowl = child
	check(bowl != null and not bowl.touched, "the noodle bowl lies there without ringing")
	bowl.ring()
	var waiting: Array = runner.get_tree().get_nodes_in_group(&"enemies").filter(func(e: Enemy) -> bool: return e.is_lured())
	check(waiting.size() >= 1, "the hungry guard hears it from his post")
	await end_level(level)


func _test_watchdog_hears() -> void:
	var level := await _open(WAREHOUSE)
	var dog: Enemy = null
	for enemy: Enemy in runner.get_tree().get_nodes_in_group(&"enemies"):
		if enemy.data.id == &"watchdog":
			dog = enemy
	check(not dog.lure_to(dog.global_position + Vector2(60, 0), 3.0), "asleep, it hears nothing")
	dog.fsm.transition(&"idle")
	check(dog.lure_to(dog.global_position + Vector2(60, 0), 30.0), "awake, it goes for the sound")
	check(dog._target_point().x > dog.global_position.x, "it aims at the sound, not at her")
	check(dog.choose_move() == &"lunge", "it bites at the sound, so the chain catches it")
	check(not dog.lure_to(dog.global_position, 3.0), "it does not fall for it twice in a row")
	dog._physics_process(4.0)
	check(not dog.is_lured() and dog._target() == level.player, "after a moment it turns back to her")
	dog._deaf_left = 0.0
	dog.fsm.transition(&"windup")
	dog.lure_to(dog.global_position + Vector2(60, 0), 3.0)
	dog._physics_process(0.016)
	dog.fsm.transition(&"idle")
	dog._physics_process(0.016)
	check(dog.is_lured(), "a bite it had already started does not use up the sound")
	var tape := TapeRecorder.new()
	level.add_child(tape)
	tape.global_position = dog.global_position + Vector2(-90, -40)
	tape.launch(tape.global_position, Vector2(420, -60), Combat.Team.PLAYER)
	await physics_frames(40)
	check(tape.global_position.x > dog.global_position.x, "a thrown recorder flies past the watchdog instead of bouncing off")
	tape.queue_free()
	await end_level(level)


## 後門吃麵的守衛（NE-682）：坐在凳子上吃、從背後走近不理人，槍聲與碰撞會讓他站起來；他倒了，倉庫的碗就沒人來。
func _test_supper_guard() -> void:
	var level := await _open(STREET)
	var guard: Enemy = null
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		if level.is_ancestor_of(node) and node.has_method(&"is_eating"):
			guard = node
		elif level.is_ancestor_of(node):
			node.queue_free()
	var table := PropNode.find(level.get_tree(), &"dawn_noodle_stall__noodle_bowls_table")
	check(guard != null and table != null, "the supper guard and his table are on the street")
	if guard == null or table == null:
		await end_level(level)
		return
	level.player.global_position = guard.global_position - Vector2(300.0, 0.0)
	await physics_frames(20)
	check(guard.is_eating() and guard.facing == 1 and absf(guard.global_position.x - table.global_position.x - guard.SEAT) < 0.5, "he sits on the stool with his back to the street")
	level.player.global_position.x = guard.global_position.x - 40.0
	await physics_frames(30)
	check(guard.is_eating(), "someone behind him does not disturb the meal")
	check(guard._rig_input.ready_profile == Enemy.BARE_FACED and guard._table.has_node(^"SupperHelmet") and not guard.takes_entrance(), "he eats with his helmet off, so his warning light is on the gun")
	EventBus.world_noise.emit(guard.global_position + Vector2(-600.0, 0.0), 1.0)
	await physics_frames(3)
	check(guard.is_eating(), "a shot far away does not either")
	var said: Array[StringName] = []
	var hear := func(id: StringName, _mode: StringName) -> void: said.append(id)
	Story.scene_started.connect(hear)
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	EventBus.world_noise.emit(guard.global_position + Vector2(-120.0, 0.0), 1.0)
	await physics_frames(3)
	check(guard.fsm.is_in(&"rise") and not guard.contact.active, "a shot nearby gets him up")
	check(said.has(guard.LINE), "he complains about his noodles")
	Story.scene_started.disconnect(hear)
	await physics_frames(50)
	Sfx.sound_played.disconnect(listen)
	check(heard.filter(func(id: StringName) -> bool: return String(id).begins_with("guard_")) == guard.RISE_SOUNDS.keys(), "the bowl, the stool and the pistol are heard once each, in order: %s" % [heard])
	check(not guard.is_eating() and guard.contact.active and guard.held_weapon == guard.data.rig_weapon, "standing, he is an ordinary sweeper with his pistol")
	guard.health.take_damage(DamageInfo.create(999, Combat.Team.PLAYER, &"test"))
	await physics_frames(2)
	check(GameState.has_flag(guard.DOWN), "the street remembers he is down")
	await end_level(level)
	level = await _open(WAREHOUSE, [&"ch1_recorder_returned", guard_down_flag()])
	for child in level.get_children():
		if child is RingingBowl:
			(child as RingingBowl).ring()
	await physics_frames(3)
	check(level.get_tree().get_nodes_in_group(&"enemies").all(func(node: Node) -> bool: return not (node is Enemy) or (node as Enemy)._lure_left <= RingingBowl.LISTEN_SECONDS), "nobody stays for the bowl once he is down")
	await end_level(level)


func guard_down_flag() -> StringName:
	return preload("res://game/enemies/supper_guard.gd").DOWN
