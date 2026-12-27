extends "res://tools/ch6_broadcast_result_probe.gd"
## NE-567: the roof through Main, one test save per ending: the way in, the fight's end, the ladder that saves it all, and the way back.
## Then the overpass and the plaza announcement (NE-568).
## --end=cut_before|cut_after|refused, --keep-line for the branch that kept the line (otherwise the call was passed to Rin).
## --mode=write, then --mode=continue in a second process with the same --save-dir. The fight itself is covered by the Thorn suites.

const ROOF_LEVEL := "res://data/levels/ch6_broadcast_roof.tres"
const READY := &"ch6_roof_ready"
const LADDER := &"ch6_roof_ladder_open"
const LATCH := &"ch6_roof_latch"
const OPENING := "ch6_t_roof_open"

var _end := "refused"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--end="):
			_end = arg.trim_prefix("--end=")
	super._ready()


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(YARD, {"position": [700.0, 320.0], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save in the relay yard")
	if not await _resume_to(YARD):
		return
	var stairs := _level._portals[&"relay_roof"] as Portal
	_check(stairs.is_open() == _keep, "the stairs open at once only when the line was kept")
	_check(not (_level._portals[&"relay_ladder"] as Portal).is_open(), "the ladder is locked from above")
	if not _keep:
		GameState.set_flag(&"ch6_ali_rain_arrival_resolved")
		Story.outcomes.refresh_derived()  # the real scene does this when it is saved
		await _settle(4)
		_check(stairs.is_open(), "after the rain alley the stairs open")
	if not await _portal(&"relay_roof", ROOF_LEVEL):
		return
	var boss := _thorn()
	_check(boss != null and not _latch_waits(), "Thorn stands on the roof and nobody can open the ladder yet")
	_level.player.teleport_to(Vector2(24 * 16, 320))
	await _drive([], func() -> bool: return _played.has(OPENING))
	await _look("opening")
	await _drive([], func() -> bool: return boss.is_awake())
	await _look("fight")
	_check(_played.count(OPENING) == 1 and not (_level._portals[&"roof_relay"] as Portal).is_open(), "he speaks once, then the fight starts behind a locked door")
	if _end != "cut_before":
		boss.reads = 1
		boss.chair.lit -= 1
	if _end == "refused":
		boss.fsm.transition(&"refuse")
		await _drive([], func() -> bool: return boss.fsm.is_in(&"released"))
	else:
		boss._on_cut()
	await _settle(8)
	_check(GameState.get_flag(&"ch6_roof_end") == _end and not GameState.has_flag(ROOF), "the ending is known, the result is not saved yet")
	_check((_level._portals[&"roof_relay"] as Portal).is_open() and not (_level._portals[&"roof_ladder"] as Portal).is_open(), "the door is open again, the ladder waits for her")
	var scene := StringName("ch6_t_roof_ladder_" + _end)
	if not await _refuse_at_ladder(store, scene):
		return
	_check(_saved_result(store), "one save holds the whole result")
	await _back_on_the_ladder()
	await _hear_it_in_the_plaza()
	_check_audit()


func _continue() -> void:
	if not await _resume_to(PLAZA):
		return
	_check(_saved_result(_main.get("_run_store") as RunSaveStore) and _played.is_empty(), "a cold load keeps the result and replays nothing")
	for leg: Array in [[&"plaza_overpass", OVERPASS], [&"overpass_relay", YARD], [&"relay_ladder", ROOF_LEVEL]]:
		if not await _portal(leg[0], leg[1]):
			return
	await _settle(8)
	var boss := _thorn()
	_check(boss != null and boss.fsm.is_in(&"released") and boss.chair.lit == (3 if _end == "cut_before" else 2), "Thorn is still up there, the lamps show what was read")
	_level.player.teleport_to(Vector2(62 * 16, 320))
	await _look("after")
	_level.player.teleport_to(Vector2(30 * 16, 320))
	await _settle(120)
	_check(not boss.is_awake() and _played.is_empty() and not _latch_waits(), "nothing starts again")


func _saved_result(store: RunSaveStore) -> bool:
	var flags: Dictionary = store.read()["story"]["flags"]
	return flags.get("ch6_roof_end") == _end and flags.get("ch6_thorn_present") == true and flags.get("ch6_mother_read") == (_end != "cut_before") \
			and flags.get(String(LADDER)) == true and flags.get(String(ROOF)) == true


func _back_on_the_ladder() -> void:
	await _settle(8)
	_check(not _latch_waits() and (_level._portals[&"roof_ladder"] as Portal).is_open(), "the latch is gone and the ladder works")
	await _portal(&"roof_ladder", YARD)


## ST-99: coming down the ladder the names film plays by itself and settles the broadcast; the plaza speaker then only repeats it.
func _hear_it_in_the_plaza() -> void:
	await _drive([], func() -> bool: return GameState.has_flag(SETTLED))
	_check(_played.has("ch6_t_names" if _keep else "ch6_t_names_cut") and GameState.has_flag(COMPLETE) == _keep, "the yard shows the outcome of the call")
	if not await _portal(&"relay_overpass", OVERPASS):
		return
	await _look("overpass")
	if not await _portal(&"overpass_plaza", PLAZA):
		return
	await _service(INTERCOM)
	_check(_played.has("ch6_t_broadcast_result_%s_again" % _outcome), "the plaza repeats the outcome of the call")


func _refuse_at_ladder(store: RunSaveStore, scene: StringName) -> bool:
	var latch := _object(LATCH)
	_check(_latch_waits(), "the latch can be reached after the fight")
	if latch == null:
		return false
	_level.player.global_position = latch.global_position + Vector2(-7, 0)
	await _settle(12)
	await _look("latch")
	_check(Story.framing.is_interaction_target(latch), "the latch wins over the locked ladder beside it")
	var done := [false]
	var talk := func() -> void:
		done[0] = await latch._talk()
	talk.call()
	await _drive([], func() -> bool: return Story._current_cinematic == scene)
	var retained := FileAccess.get_file_as_bytes(store.path)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return false
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not done[0] and not GameState.has_flag(ROOF) and FileAccess.get_file_as_bytes(store.path) == retained, "a refused write publishes nothing and keeps the previous save")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	_check(done[0] and GameState.has_flag(ROOF), "retry saves it once")
	return done[0]


func _latch_waits() -> bool:
	var latch := _object(LATCH)
	return latch != null and latch.is_present()


func _thorn() -> ThornBoss:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is ThornBoss and _level.is_ancestor_of(node):
			return node
	return null


## 有畫面時拍下玩家現在看到的屋頂。
func _look(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(1.6, true, false, true).timeout
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	_check(image.save_png(_out_dir.path_join("roof-%s-%s.png" % [_end, name])) == OK, "captured the roof: " + name)
