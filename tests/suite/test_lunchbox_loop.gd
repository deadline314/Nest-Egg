class_name LunchboxLoopSuite
extends TestSuite
## 老賈的鐵便當盒（NE-614 第三章）：沿著蓋子敲開才看得到名字；還、當、留各自改變一件事。

const CLINIC := "res://data/levels/ch3_clinic.tres"
const HALL := "res://data/levels/ch3_gate_hall.tres"
const SHOP := "res://data/levels/ch3_pawnshop.tres"


func run() -> void:
	_test_data()
	await _test_lid()
	await _test_reception()
	await _test_desk()
	await _test_fight()
	await _test_shop()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(LunchboxLoop.PATH))


func _open(path: String, flags := {}, holding := true) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if holding:
		StoryItems.acquire(LunchboxLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _loop(level: Level) -> LunchboxLoop:
	return level.get_node_or_null("LunchboxLoop") as LunchboxLoop


func _stand(level: Level, place: String) -> void:
	var stand: Array = _spec()[place]["stand"]
	level.player.global_position.x = (float(stand[0]) + float(stand[1])) * 0.5
	await physics_frames(20)


func _test_data() -> void:
	var spec := _spec()
	check(LunchboxLoop.check(spec) == "", "the lunch box's data is complete")
	for text: Dictionary in (spec["prompts"] as Dictionary).values() + (spec["ledger"] as Dictionary).values() + spec["names"] + [spec["label"]]:
		check(text.has("zh") and text.has("en") and text.has("ja"), "every lunch box text has three languages")
	var broken := spec.duplicate(true)
	broken["rust"] = [0, 0]
	check(LunchboxLoop.check(broken).begins_with("rust"), "a lid with the wrong number of spots is named")
	for id in LunchboxLoop.scene_ids() + PackedStringArray([LunchboxLoop.SHELF, LunchboxLoop.PAWN]):
		check(Story.has_scene(id), "the lunch box scene exists: %s" % id)


## 鏽住的地方要多敲幾下；整圈都鬆了才開，中間怎麼敲都沒用。
func _test_lid() -> void:
	var screen := LunchboxCounter.new()
	screen.configure(_spec(), null)
	runner.add_child(screen)
	screen.set_process(false)
	var opened: Array[bool] = [false]
	screen._loosened.connect(func() -> void: opened[0] = true)
	var hit := func(at: Vector2) -> void:
		screen.reach = at
		screen._rest = 0.0
		screen.knock()
	hit.call(LunchboxCounter.BOX_AT)
	check(Array(screen.stuck) == Array(PackedInt32Array(_spec()["rust"])), "knocking on the middle of the lid loosens nothing")
	for i in LunchboxCounter.SPOTS.size():
		var at := LunchboxCounter.BOX_AT + LunchboxCounter.SPOTS[i] * LunchboxCounter.RIM
		screen.reach = at
		check(screen.spot() == i, "knuckles on spot %d reach spot %d" % [i, i])
		while screen.stuck[i] > 0:
			check(not opened[0], "the lid holds while something is still rusted")
			hit.call(at)
	check(opened[0], "once the whole rim is loose the lid comes off")
	screen.queue_free()
	await physics_frames(2)


func _test_reception() -> void:
	var level := await _open(CLINIC)
	var loop := _loop(level)
	await _stand(level, "reception")
	check(not loop._can_look(), "she cannot ask someone she has not met yet")
	GameState.set_flag(&"ch3_clinic_access", true)
	check(loop._can_look(), "with Zhi at the window the box can go on the counter")
	loop._on_decided(&"keep")
	check(not loop._can_look() and StoryItems.holds(LunchboxLoop.ITEM), "it is decided once and the box stays with her")
	await end_level(level)
	# 送完飯她在走廊那一頭：拿到便當盒，她會走回櫃台。
	level = await _open(CLINIC, {&"ch3_clinic_access": true, &"ch3_meal_cart": true, MealRound.DONE: true}, false)
	loop = _loop(level)
	level.player.global_position.x = 220.0
	await physics_frames(20)
	StoryItems.acquire(LunchboxLoop.ITEM, false)
	loop._on_scene_finished(LunchboxLoop.SHELF)
	var nurse := loop._nurse()
	check(nurse != null and nurse.is_strolling() and nurse.global_position.x > level.player.global_position.x + 300.0, "she starts walking from outside the view")
	for i in 60:
		await physics_frames(20)
		if not nurse.is_strolling():
			break
	await _stand(level, "reception")
	check(loop._can_look(), "and ends up at the reception window")
	await end_level(level)


func _test_desk() -> void:
	var level := await _open(HALL, {LunchboxLoop.CHOICE: "return"})
	var loop := _loop(level)
	await _stand(level, "desk")
	check(loop._can_put(), "the box can go back on his desk")
	loop._put()
	var desk := loop._desk_at()
	var closest := INF
	for i in 150:
		await physics_frames(1)
		if is_instance_valid(loop._hands) and loop._hands._box.visible:
			closest = loop._hands._box.global_position.distance_to(desk)
	check(closest < 2.0, "her hand brings it all the way down to the desk (%.1f)" % closest)
	check(GameState.has_flag(LunchboxLoop.RETURNED) and StoryItems.was_transferred(LunchboxLoop.ITEM), "it is his again")
	check(is_instance_valid(loop._on_desk) and loop._boss.has_lunchbox, "it stands on the desk where he finds it")
	check(not level.player.is_noncombat_room() or level.player.unarmed_here, "she has her hands back")
	await end_level(level)


func _test_fight() -> void:
	var level := await _open(HALL, {LunchboxLoop.CHOICE: "keep"})
	var loop := _loop(level)
	await physics_frames(20)
	var boss := loop._boss
	check(boss != null and not boss.has_lunchbox, "without the box his sill stays empty")
	check(not boss.hear_lunchbox(), "knocking does nothing while he is not in the middle of something")
	boss._move_id = boss.pattern.moves.keys()[0]
	boss.fsm.transition(&"windup")
	loop.knock()
	await physics_frames(30)
	check(boss.fsm.is_in(&"yanked"), "knocking on it makes him stop what he was doing")
	check(loop._rest > 0.0 and StoryItems.holds(LunchboxLoop.ITEM), "she keeps it and cannot do it again at once")
	await physics_frames(60)
	check(not is_instance_valid(loop._hands), "then she puts it away")
	await end_level(level)


func _test_shop() -> void:
	var level := await _open(SHOP, {LunchboxLoop.CHOICE: "keep", &"ch3_trade_overheard": true})
	var loop := _loop(level)
	check(LunchboxLoop.ledger_key() == "keep", "the ledger says it is with Rin")
	var before := Progression.credits
	loop._on_scene_finished(LunchboxLoop.PAWN)
	loop._on_scene_finished(LunchboxLoop.PAWN)
	check(Progression.credits == before + int(_spec()["pawn_credits"]), "Old K pays once")
	check(LunchboxLoop.ledger_key() == "pawn" and not StoryItems.holds(LunchboxLoop.ITEM), "then the ledger says he is holding it")
	await _stand(level, "book")
	check(loop._can_read(), "the ledger can be read at the counter that evening")
	await end_level(level)
