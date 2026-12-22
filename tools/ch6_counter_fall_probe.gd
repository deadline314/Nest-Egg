extends "res://tools/ch6_bath_care_probe.gd"
## NE-571: Old K slides down at the counter after the care, through Main, one test save per broadcast outcome.
## The interrupted run skips the fall and must still hear the same talk; --keep-line watches it all and has read the carrot note.
## --mode=write, then --mode=continue in a second process with the same --save-dir.

const SEATED := &"ch6_counter_care_done"
const AFTER := &"ch6_old_k_after"
const COUNTER := &"ch6_old_k_counter"
const CARROTS := &"ch6_carrot_board"
const FALL := &"ch6_t_counter_fall"
const TALK := "ch6_t_counter_fall_talk"


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF, SETTLED,
			ANSWERED, ARRIVED, &"ch6_bath_asked", STOOL_SET, CLOTHES_SET, CARED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(COMPLETE, _keep)
	GameState.set_flag(&"ch6_ali_rain_arrival_resolved", not _keep)
	GameState.set_flag(&"ch5_carrot_note_read", _keep)
	_finish_chapter_five()
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(NIGHT_SHOP, {"position": [71 * 16, 320], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save in the shop after the care")
	if not await _resume_to(NIGHT_SHOP):
		return
	_check_old_k(AFTER)
	_check(not _object(CARROTS).is_present(), "the carrots wait until he has sat down")
	_check_home_quests("completed", "active")
	var stool := _reaction("ch6_counter_stool").get_parent() as PropNode
	var home := stool.position.x
	await _snap(AFTER, "standing")
	await _service(AFTER, ["leave"])
	_check(not GameState.has_flag(SEATED) and not _played.has(String(FALL)), "leaving him for later starts nothing")
	if not await _sit_down(store):
		return
	_check(_played.count(String(FALL)) == 1 and _played.count(TALK) == 1, "one fall and one talk: %s" % [_played])
	_check(is_equal_approx(stool.position.x, home + 44.0), "the stool stays where she pushed it: %s" % (stool.position.x - home))
	await _seated()
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	_check_audit()


func _continue() -> void:
	if not await _resume_to(NIGHT_SHOP):
		return
	_check(GameState.has_flag(SEATED) and GameState.has_flag(COMPLETE) == _keep, "a cold load keeps him seated and the broadcast result")
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])
	await _seated()
	_check(not _played.has(String(FALL)) and not _played.has(TALK), "he does not fall again")
	if not await _portal(&"pawnshop_bath", BATH):
		return
	_check_old_k(&"")


## 從頭看或略過跌倒，都會聽到同一段對答；存不進去就什麼都不算，重試成功只算一次。
func _sit_down(store: RunSaveStore) -> bool:
	var station := _object(AFTER)
	_level.player.global_position = station.global_position + Vector2(-7, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		done[0] = await station._talk()
	talk.call()
	await _drive(["look"], func() -> bool: return Story._current_cinematic == FALL)
	_check(Story._current_cinematic == FALL and not GameState.has_flag(SEATED), "nothing is written while he walks to the counter")
	if not _keep:
		await _settle(30)
		Story.skip_cinematic()
		await _drive([], func() -> bool: return Story._current_cinematic == StringName(TALK))
		_check(Story._player != null and Story._player.is_running(), "skipping the fall goes on to the talk")
	var retained := FileAccess.get_file_as_bytes(store.path)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return false
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not done[0] and not GameState.has_flag(SEATED) and FileAccess.get_file_as_bytes(store.path) == retained,
			"a refused write publishes nothing and keeps the previous save")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	_check(done[0] and GameState.has_flag(SEATED) and store.read()["story"]["flags"].get(String(SEATED)) == true, "retry counts and saves it once")
	await _settle(40)
	return done[0]


func _seated() -> void:
	_check_old_k(COUNTER)
	_check(_object(COUNTER)._actor.pose == &"slump" and _object(COUNTER)._actor.rig.skin_id == "old_k_robe", "he sits against the counter in the dry clothes")
	_check_home_quests("completed", "completed")
	await _snap(COUNTER, "seated")
	await _service(COUNTER)
	_check(_played.has("ch6_t_counter_fall_now"), "only how he is now can be looked at")
	await _service(CARROTS)
	_check(_played.has("ch6_t_carrot_known" if _keep else "ch6_t_carrot") and not _played.has("ch6_t_carrot" if _keep else "ch6_t_carrot_known"),
			"the carrots bring back his memory, known from the notes: %s" % _keep)
	await _snap(CARROTS, "carrots")
