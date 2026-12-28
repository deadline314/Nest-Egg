class_name LanternLoopSuite
extends TestSuite
## 必安的燈籠（NE-614 第五章）：轉一圈才看得完、兩種選擇、不帶的話追逐不變、帶著可以吹熄一次、掛回去、帳本、毛巾。

const ALLEY := "res://data/levels/ch5_back_alley.tres"
const STAIR := "res://data/levels/ch5_basement_stair.tres"
const SHOP := "res://data/levels/ch6_pawnshop.tres"


func run() -> void:
	_test_data()
	await _test_turning()
	await _test_hook()
	await _test_chase_without()
	await _test_chase_with()
	await _test_hang_back()
	_test_ledger()
	await _test_visit()
	await _test_towel()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(LanternLoop.PATH))


func _open(path: String, flags := {}, holding := false) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if holding:
		StoryItems.acquire(LanternLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _loop(level: Level) -> LanternLoop:
	return level.get_node_or_null("LanternLoop") as LanternLoop


func _stand(level: Level) -> void:
	var stand: Array = _spec()["hook"]["stand"]
	level.player.global_position = Vector2((float(stand[0]) + float(stand[1])) * 0.5, float(_spec()["hook"]["floor"]) - 2.0)
	await physics_frames(20)


func _test_data() -> void:
	var spec := _spec()
	check(LanternLoop.check(spec) == "", "the lantern's data is complete")
	for text: Dictionary in (spec["prompts"] as Dictionary).values() + (spec["ledger"] as Dictionary).values():
		check(text.has("zh") and text.has("en") and text.has("ja"), "every lantern text has three languages")
	var broken := spec.duplicate(true)
	broken["hook"].erase("stand")
	check(LanternLoop.check(broken).begins_with("hook/stand"), "a hook without a place to stand is named")
	for id in LanternLoop.scene_ids() + PackedStringArray([LanternLoop.OLD_K]):
		check(Story.has_scene(id), "the lantern scene exists: %s" % id)


func _test_turning() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var close := LanternCounter.new()
	close.configure(_spec(), null)
	runner.add_child(close)
	close.pressing = false
	close._soft = 1.0
	for i in 40:
		close._read(0.05)
	check(not close.read_groups.has(1), "nothing can be counted while the shadow is still a blur")
	close._soft = 0.0
	for i in 40:
		close._read(0.05)
	check(close.read_groups.count(1) in [2, 3], "holding still shows only the side that faces the wall")
	var steps := 0
	while close.read_groups.has(0) and steps < 12:
		close.turned += LanternCounter.SWING * 2.0 / LanternCounter.PER_RADIAN
		steps += 1
		for i in 10:
			close._read(0.05)
	check(steps in [2, 3, 4], "a few turns of the hand go all the way round (%d)" % steps)
	close.queue_free()
	await physics_frames(2)


func _test_hook() -> void:
	var level := await _open(ALLEY)
	var loop := _loop(level)
	check(loop != null and loop._lamp.visible and not loop._can.visible, "the lantern hangs lit by the back door and there is no oil can yet")
	check(LanternLoop.ledger_key() == "", "nothing is written before it has been looked at")
	await _stand(level)
	check(loop._can_look() and loop._free_hands(), "she can look at it")
	loop._on_decided(&"take")
	check(StoryItems.holds(LanternLoop.ITEM) and not loop._lamp.visible and is_instance_valid(loop._worn), "taking it leaves the hook empty and it hangs at her waist")
	check(not GameState.has_flag(LanternLoop.RETURNED) and not loop._can_look(), "it is hers for now")
	await _drop(level)
	level = await _open(ALLEY)
	loop = _loop(level)
	loop._on_decided(&"hang")
	check(loop._lamp.visible and GameState.has_flag(LanternLoop.RETURNED) and not StoryItems.holds(LanternLoop.ITEM), "hung back, it stays on the hook")
	GameState.set_flag(LanternLoop.WITH_HIM, true)
	loop._refresh_hook()
	check(not loop._lamp.visible and not loop._can_look(), "once he has come for it the hook is empty")
	GameState.set_flag(LanternLoop.SINCE, true)
	loop._refresh_hook()
	check(loop._lamp.visible and loop._can_look() and not loop._can.visible, "after the basement it is back, and can be counted again")
	await _drop(level)


func _drop(level: Level) -> void:
	level.queue_free()
	await physics_frames(3)


func _haul_ready(level: Level) -> HaulEncounter:
	await physics_frames(10)
	var haul := level.get_node_or_null("Haul") as HaulEncounter
	check(haul != null and haul.porter != null, "he is in the alley")
	return haul


func _bring_him(haul: HaulEncounter, level: Level) -> void:
	level.player.global_position = Vector2(24.5 * 16.0, 18.0 * 16.0 - 2.0)
	haul.stretch = 0
	haul._exit = haul._part()["exits"][0]
	haul._move = "grab"
	haul.porter.visible = true
	haul._place(18.0 * 16.0, 18)
	haul._land()
	haul.porter.show_lantern(1.0)
	haul._set_phase(HaulEncounter.Phase.STALK)
	await physics_frames(3)


func _test_chase_without() -> void:
	for picked: String in ["unset", "hang"]:
		var level := await _open(STAIR, {LanternLoop.CHOICE: picked, LanternLoop.RETURNED: picked == "hang"})
		var haul := await _haul_ready(level)
		await _bring_him(haul, level)
		check(haul.porter.has_lantern and haul.porter._lantern.visible, "he carries his lantern (%s)" % picked)
		check(not _loop(level).can_blow() and not haul.is_hushed(), "there is nothing for her to blow out (%s)" % picked)
		check(GameState.has_flag(LanternLoop.WITH_HIM), "the hook will be empty now (%s)" % picked)
		check(Story.was_seen(LanternLoop.LIT_AGAIN) == (picked == "hang") or Story.is_playing(LanternLoop.LIT_AGAIN) == (picked == "hang"), "she only knows the lantern if she has looked at it (%s)" % picked)
		await _drop(level)


func _test_chase_with() -> void:
	var level := await _open(STAIR, {LanternLoop.CHOICE: "take"}, true)
	var haul := await _haul_ready(level)
	await _bring_him(haul, level)
	var loop := _loop(level)
	check(not haul.porter._lantern.visible and is_instance_valid(loop._worn), "she has the lantern and he has none")
	check(haul.can_hush() and loop._worn.lit, "she can blow it out (phase %d, %.0f px, a door or a pole in reach: %s)" % [haul.phase, absf(level.player.global_position.x - haul._x()), haul._blocks.any(func(block: HaulBlock) -> bool: return block.in_reach())])
	loop.blow()
	var x := haul.porter.actor.position.x
	await physics_frames(60)
	check(not loop._worn.lit and haul.is_hushed() and is_equal_approx(haul.porter.actor.position.x, x), "with the light out he stands where he was")
	check(not haul.can_hush(), "only once in a stretch")
	await physics_frames(150)
	check(loop._worn.lit and not haul.is_hushed() and haul.phase != HaulEncounter.Phase.GONE, "it lights itself again and he goes on")
	haul._mend()
	haul._set_phase(HaulEncounter.Phase.STALK)
	haul.hush(3.0)
	haul._slip_aside(null)
	check(not haul.is_hushed() and haul.phase == HaulEncounter.Phase.SLIP, "a blade tells him where she is")
	await _drop(level)


func _test_hang_back() -> void:
	var level := await _open(ALLEY, {LanternLoop.CHOICE: "take", LanternLoop.WITH_HIM: false, LanternLoop.SINCE: true}, true)
	var loop := _loop(level)
	check(not loop._lamp.visible and loop._can.visible, "the hook is empty and somebody has left lamp oil")
	check(LanternLoop.ledger_key() == "take", "the ledger says she is borrowing it")
	await _stand(level)
	Story._seen[LanternLoop.AFTER_TAKE] = true
	loop._hang_back()
	for i in 240:
		await physics_frames(1)
		if GameState.has_flag(LanternLoop.RETURNED):
			break
	check(loop._lamp.visible and not StoryItems.holds(LanternLoop.ITEM) and LanternLoop.ledger_key() == "hang", "she hangs it back up and the ledger says so")
	await physics_frames(60)
	check(loop._can_look(), "and she can look at it once more")
	await _drop(level)


func _test_ledger() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var before := LedgerPeek.new()
	PayerLedger.fill_in(before)
	GameState.set_flag(LanternLoop.CHOICE, "hang")
	GameState.set_flag(LanternLoop.RETURNED, true)
	GameState.set_flag(LanternLoop.SINCE, true)
	var after := LedgerPeek.new()
	PayerLedger.fill_in(after)
	check(after.lines.size() == before.lines.size() + 1 and after.payers[-1] == "" and after.lines[-1] == RecorderLoop.local(_spec()["ledger"]["hang"]), "one more row, and nobody is written under paid by")
	before.free()
	after.free()


## 必安真的拿著毛巾走進來，彎腰放在櫃台上，走了以後毛巾還在。
func _test_visit() -> void:
	var level := await _open(SHOP, {LanternLoop.RETURNED: true, &"ch6_counter_care_done": true})
	Story._seen[SongBookLoop.LEDGER] = true
	level.player.global_position.x = 56.0 * 16.0
	var guest: StreetAct
	var lowest := INF
	var nearest := INF
	var gap := INF
	for i in 3000:
		await physics_frames(1)
		guest = (level.get_node("LedgerVisitors") as LedgerVisitors)._guest
		if not is_instance_valid(guest):
			continue
		if guest.done:
			break
		var bian: NpcActor = guest._cast["bian"]
		if guest.playing and guest._held.has("towel") and bian.visible:
			var palm := bian.palm(&"front") - bian.global_position
			lowest = minf(lowest, -palm.y)
			nearest = minf(nearest, palm.x * bian.facing_now())
			gap = guest._props["towel"].global_position.distance_to(_loop(level)._towel_at())
	check(is_instance_valid(guest) and guest.done and guest.misses.is_empty(), "Bian comes in and goes out again: %s" % [guest.misses if is_instance_valid(guest) else "nobody"])
	check(lowest > 22.0 and nearest > 5.0, "he carries the towel in front of him all the way (%.0f high, %.0f forward)" % [lowest, nearest])
	check(gap < 12.0, "he lets go of it just above the counter (%.0f px)" % gap)
	var towel: Node2D = guest._props["towel"]
	check(towel.is_visible_in_tree() and towel.modulate.a > 0.9 and towel.global_position.distance_to(_loop(level)._towel_at()) < 1.0, "and it stays there (%s %s)" % [towel.visible, towel.global_position])
	await _drop(level)


func _test_towel() -> void:
	var act: String = LedgerVisitors.ACTS[LanternLoop.RETURNED]
	GameState.start_new_run(GameState.difficulties[1])
	check(LedgerVisitors.waiting() == "", "nobody comes if nothing was hung back")
	GameState.set_flag(LanternLoop.RETURNED, true)
	check(LedgerVisitors.waiting() == act, "he comes to the shop if the lantern was hung back")
	var level := await _open(SHOP, {LanternLoop.RETURNED: true, StringName(StreetAct.flag(act)): true})
	var loop := _loop(level)
	var at := loop._towel_at()
	check(at.is_finite(), "the towel has a place on the counter")
	level.player.global_position.x = at.x - 20.0
	await physics_frames(20)
	GameState.set_flag(&"ch6_counter_care_done", true)
	level.player.global_position.x = 900.0
	await physics_frames(20)
	var book := level.get_node("SongBookLoop") as SongBookLoop
	var kept := book._can_read()
	loop.take_towel()
	var over_hair := false
	var missed := 0
	for i in 1200:
		await physics_frames(1)
		if not is_instance_valid(loop._hands) or loop._hands.is_queued_for_deletion():
			break
		var hands := loop._hands as TowelHands
		missed = hands.missed
		var head := (level.player._visual as PlayerVisual).rig.bone(&"head").global_position
		over_hair = over_hair or hands._towel.visible and hands._towel.global_position.distance_to(head) < 14.0
	check(over_hair, "she dries her hair with it")
	check(missed == 0, "her hand reaches everywhere the towel goes (%d frames out of reach)" % missed)
	await physics_frames(20)
	check(not kept and book._can_read(), "the towel comes before the ledger, and the ledger opens once it is used")
	check(GameState.has_flag(LanternLoop.TOWEL_USED) and is_instance_valid(loop._towel), "and leaves it on the counter")
	await _drop(level)
