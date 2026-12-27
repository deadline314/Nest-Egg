class_name WardListLoopSuite
extends TestSuite
## 病房的寄放清單（NE-614 第四章）：筆有在動才塗得出字；還、交出去、留著各自改變一件事。

const SAFETY := "res://data/levels/ch4_factory_safety.tres"
const WORK := "res://data/levels/ch4_factory_work.tres"
const WARD := "res://data/levels/ch4_ward_reception.tres"
const SHOP := "res://data/levels/ch4_pawnshop.tres"


func run() -> void:
	_test_data()
	await _test_rubbing()
	await _test_bench()
	await _test_box()
	await _test_ward()
	await _test_lanes()
	await _test_shop()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(WardListLoop.PATH))


func _open(path: String, flags := {}, holding := true) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if holding:
		StoryItems.acquire(WardListLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _loop(level: Level) -> WardListLoop:
	return level.get_node_or_null("WardListLoop") as WardListLoop


func _stand(level: Level, place: String) -> void:
	var stand: Array = _spec()[place]["stand"]
	level.player.global_position.x = (float(stand[0]) + float(stand[1])) * 0.5
	await physics_frames(20)


func _test_data() -> void:
	var spec := _spec()
	check(WardListLoop.check(spec) == "", "the ward list's data is complete")
	var texts: Array = (spec["prompts"] as Dictionary).values() + (spec["ledger"] as Dictionary).values()
	for row: Dictionary in spec["rows"]:
		texts.append(row["text"])
	for text: Dictionary in texts:
		check(text.has("zh") and text.has("en") and text.has("ja"), "every ward list text has three languages")
	var broken := spec.duplicate(true)
	broken["rows"].pop_back()
	check(WardListLoop.check(broken).begins_with("rows"), "a list with a missing row is named")
	for id in WardListLoop.scene_ids() + PackedStringArray([WardListLoop.NURSE]):
		check(Story.has_scene(id), "the ward list scene exists: %s" % id)


## 停在原地按著什麼都不會出現；只塗一格就只讀得到那一格；四格都塗過才放下筆。
func _test_rubbing() -> void:
	var screen := WardListCounter.new()
	screen.configure(_spec(), null)
	runner.add_child(screen)
	screen.set_process(false)
	var done: Array[bool] = [false]
	screen._uncovered.connect(func() -> void: done[0] = true)
	var corner := screen._board.position + screen._paper.position
	for i in 200:
		screen.rub_to(corner + Vector2(40, 30))
	check(screen._cells.is_empty(), "holding the pencil still leaves nothing on the paper")
	screen._tip = Vector2.INF
	var tall := screen._paper.size.y / 4.0
	for row in 4:
		check(not done[0], "the list is not finished while row %d is blank" % row)
		check(screen.read_rows[row] == 0, "row %d cannot be read before it is rubbed" % row)
		var y := row * tall
		var x := 0.0
		while y <= (row + 1) * tall:
			screen.rub_to(corner + Vector2(x, y))
			x = screen._paper.size.x - x
			screen.rub_to(corner + Vector2(x, y))
			y += 3.0
		check(screen.read_rows[row] == 1, "row %d can be read once it is rubbed" % row)
	check(done[0], "all four rows can be read and the pencil goes down")
	screen._travel = 0.0
	_scratch_for(screen, 60.0)
	var slow := Vector2(screen._scratch.volume_db, screen._scratch.pitch_scale)
	check(screen._scratch.playing, "a pencil on paper can be heard")
	_scratch_for(screen, 600.0)
	check(screen._scratch.volume_db > slow.x + 3.0 and screen._scratch.pitch_scale > slow.y, "rubbing faster is louder and brighter")
	_scratch_for(screen, 0.0)
	check(not screen._scratch.playing, "a pencil that stops makes no sound")
	screen.queue_free()
	await physics_frames(2)


## 用這個速度（每秒幾像素）塗半秒。
func _scratch_for(screen: WardListCounter, speed: float) -> void:
	for i in 30:
		screen._travel = speed / 60.0
		screen._hear_rubbing(1.0 / 60.0)


func _test_bench() -> void:
	var level := await _open(SAFETY, {}, false)
	var loop := _loop(level)
	await _stand(level, "bench")
	check(not loop._can_look(), "there is nothing to look at without the list")
	StoryItems.acquire(WardListLoop.ITEM, false)
	check(loop._can_look(), "the list can go on the bench under the lamp")
	GameState.set_flag(WardListLoop.EGRET_GONE, true)
	check(not loop._can_look(), "nobody asks about it once Egret is gone")
	GameState.set_flag(WardListLoop.EGRET_GONE, false)
	loop._on_decided(&"keep")
	check(not loop._can_look() and StoryItems.holds(WardListLoop.ITEM), "it is decided once and the list stays with her")
	await end_level(level)


func _test_box() -> void:
	var level := await _open(SAFETY, {WardListLoop.CHOICE: "sell"})
	var loop := _loop(level)
	await _stand(level, "box")
	check(loop._can_post(), "the list can go in the return box")
	check(WardListLoop.ledger_key() == "keep", "it is still with her until she posts it")
	var before := Progression.credits
	loop._post()
	var slot := Vector2(_spec()["box"]["at"][0], _spec()["box"]["at"][1])
	var closest := INF
	var inside := INF
	for i in 150:
		await physics_frames(1)
		if is_instance_valid(loop._hands) and loop._hands._box.visible:
			var sheet := loop._hands._box
			closest = minf(closest, sheet.global_position.distance_to(slot))
			if sheet.region_rect.size.y < sheet.texture.get_height() - 1.0:
				inside = minf(inside, slot.y - (sheet.to_global(Vector2(0.0, sheet.region_rect.size.y))).y)
	check(closest < 2.0, "her hand brings it all the way to the slot (%.1f)" % closest)
	check(inside > -0.6 and inside < 5.0, "the sheet goes in from its lower edge and is never drawn below the slot (%.1f)" % inside)
	check(Progression.credits == before + int(_spec()["sell_credits"]) and not StoryItems.holds(WardListLoop.ITEM), "the box keeps the list and pays once")
	check(WardListLoop.ledger_key() == "sell" and not loop._can_post(), "the ledger says so")
	await end_level(level)


func _test_ward() -> void:
	var level := await _open(WARD, {WardListLoop.CHOICE: "return", &"ch4_ward_list_returning": true, &"ch4_visit_signed": true, WardListLoop.BRIEFED: true})
	var loop := _loop(level)
	var nurse: NpcActor
	for npc: NpcActor in level.get_tree().get_nodes_in_group(NpcActor.GROUP):
		if npc.data.id == &"ch4_shift_nurse":
			nurse = npc
	check(nurse != null and nurse.data.talks[nurse.current_talk_index()].scene == WardListLoop.NURSE, "the nurse gets her list back first")
	check(not GameState.has_flag(WardListLoop.STAIRS), "the staff stairs are locked until then")
	loop._on_scene_finished(WardListLoop.NURSE)
	check(WardListLoop.ledger_key() == "return" and GameState.has_flag(WardListLoop.STAIRS), "then she has the key to the staff stairs")
	await end_level(level)
	level = await _open(WARD, {WardListLoop.EGRET_GONE: true})
	loop = _loop(level)
	await _stand(level, "rack")
	check(loop._can_see_rack(), "afterwards she can look at the umbrella that is still there")
	loop._see_rack()
	check(not loop._can_see_rack(), "once")
	await end_level(level)


func _test_lanes() -> void:
	var early := float(_spec()["early"])
	for holding: bool in [true, false]:
		var level := await _open(WORK, {}, holding)
		await physics_frames(3)
		var lanes := level.find_children("*", "FactorySweepLane", true, false)
		check(lanes.size() >= 2, "the work lane has its sweeps")
		for lane: FactorySweepLane in lanes:
			lane._warn()
			check(is_equal_approx(lane._time_left, lane._profile.sweep_warning_seconds * (early if holding else 1.0)), "the list shows the next sweep sooner: %s" % holding)
		await end_level(level)


func _test_shop() -> void:
	var level := await _open(SHOP, {&"ch4_pawnshop_homecoming_seen": true})
	await _stand(level, "book")
	check(_loop(level)._can_read(), "the ledger can be read at the counter that evening")
	await end_level(level)
