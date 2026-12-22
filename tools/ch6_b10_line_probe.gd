extends "res://tools/ch6_counter_fall_probe.gd"
## NE-572: the booth outside the broadcast station, from the notice on the plaza to the first use of the line, through Main.
## One test save per broadcast outcome; --keep-line is the run whose monitoring line was kept.
## --mode=write, then --mode=continue in a second process with the same --save-dir.

const PHONE_ALLEY := "res://data/levels/ch5_phone_alley.tres"
const CONNECTED := &"ch6_b10_connected"
const REGISTERED := &"ch6_b10_registered"
const BOOTH_PHONE := &"ch6_b10_phone"
const BOARD_NOTICE := &"ch6_b10_notice"
const NOTICES := ["ch6_t_b10_notice_kept", "ch6_t_b10_notice_forwarded"]
const TEST_CALL := &"ch6_t_b10_test"
const HERE := &"b10_alley"
const THERE := &"alley_b10"


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF, SETTLED,
			ANSWERED, ARRIVED, &"ch6_bath_asked", STOOL_SET, CLOTHES_SET, CARED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(COMPLETE, _keep)
	GameState.set_flag(&"ch6_ali_rain_arrival_resolved", not _keep)
	_finish_chapter_five()
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(YARD, {"position": [8 * 16, 320], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save in the yard before the counter scene")
	# 還沒接線：話筒沒有聲音，用文字說哪一座可以打；沒有檢查點、沒有出入口
	if not await _resume_to(YARD):
		return
	_check_booth(false, false)
	await _snap(BOOTH_PHONE, "yard-before")
	await _service(BOOTH_PHONE)
	_check(_played.has("ch6_t_b10_not_connected"), "the dead phone says which booth works")
	if not await _to_plaza():
		return
	_check(not GameState.has_flag(CONNECTED) and not _notified(), "no notice before he has been seated")
	GameState.set_flag(SEATED)
	if not await _travel_to(PHONE_ALLEY, &"plaza_phone"):
		return
	_check(not (_level._portals[THERE] as Portal).interaction_available() and _marked(THERE) == false, "the alley shows no line yet")
	# 接通：再進廣場就收到送達確認
	if not await _travel_to(PLAZA, &"phone_plaza"):
		return
	await _settle(30)
	_capture("notice-%s" % _outcome)
	await _drive([], func() -> bool: return GameState.has_flag(CONNECTED))
	_check(GameState.has_flag(CONNECTED) and not GameState.has_flag(REGISTERED), "the line is connected, not registered")
	_check(_played.count(NOTICES[0 if _keep else 1]) == 1 and not _played.has(NOTICES[1 if _keep else 0]), "the right person passes the notice on: %s" % [_played])
	_check_booth_goal("active")
	if not await _to_yard():
		return
	_check(_played.filter(func(id: String) -> bool: return id in NOTICES).size() == 1, "the notice comes once")
	_check_booth(true, false)
	await _snap(BOARD_NOTICE, "board")
	await _service(BOARD_NOTICE)
	_check(_played.has("ch6_t_b10_board_connected"), "the connection can be read again")
	await _refused_test(store)
	_check(GameState.has_flag(REGISTERED) and store.read()["story"]["flags"].get(String(REGISTERED)) == true, "the test call registers and saves")
	_check_booth(true, true)
	_check_booth_goal("completed")
	await _service(BOARD_NOTICE)
	_check(_played.has("ch6_t_b10_board_registered"), "the registration can be read again")
	await _dial()
	await _round_trip()
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	_check_audit()


func _continue() -> void:
	if not await _resume_to(YARD):
		return
	_check(GameState.has_flag(REGISTERED) and GameState.has_flag(COMPLETE) == _keep, "a cold load keeps the registration and the broadcast result")
	_check(GameState.checkpoint_applies(YARD) and _booth().activated, "the booth is still her checkpoint: %s" % GameState.checkpoint_position)
	_check_booth(true, true)
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])
	await _round_trip()
	if not await _to_plaza():
		return
	await _settle(60)
	_check(not _notified(), "the notice does not come again")


func _notified() -> bool:
	return _played.any(func(id: String) -> bool: return id in NOTICES)


func _booth() -> Checkpoint:
	for node: Node in _level.find_children("*", "Checkpoint", true, false):
		return node
	return null


func _marked(id: StringName) -> bool:
	for marker: Dictionary in QuestMapIndex.for_chapter(_chapter()).areas[_level.data.resource_path]["markers"]:
		if marker.get("resource") is PortalData and (marker["resource"] as PortalData).id == id:
			return not QuestMapIndex.hides_marker(marker, GameState.world_flags)
	return false


func _chapter() -> StringName:
	return &"ch6_unmooring" if _level.data.id.begins_with("ch6_") else &"ch5_paymaster"


func _check_booth(connected: bool, registered: bool) -> void:
	_check(_object(BOOTH_PHONE).is_present() != registered and _object(BOARD_NOTICE).is_present() == connected, "phone and board, connected %s registered %s" % [connected, registered])
	_check(_booth().is_powered() == registered and _booth().drawn_by_scenery, "the booth can be dialled: %s" % registered)
	_check((_level._portals[HERE] as Portal).is_open() == registered and _marked(HERE) == registered, "the line to the alley: %s" % registered)


func _check_booth_goal(expected: String) -> void:
	var catalog := QuestMapState.for_run().catalog_for_chapter(&"ch6_unmooring", QuestMapIndex.for_chapter(&"ch6_unmooring"))
	var state := "hidden"
	for done: bool in [true, false]:
		for quest in catalog.list_for("ch6_unmooring", "all", done, GameState.world_flags):
			if quest["id"] == "ch6_b10_register":
				state = QuestCatalog.status(quest, GameState.world_flags)
	_check(state == expected, "the goal at the booth: %s" % state)


func _to_plaza() -> bool:
	return await _travel_to("res://data/levels/ch6_broadcast_overpass.tres", &"relay_overpass") and await _travel_to(PLAZA, &"overpass_plaza")


func _to_yard() -> bool:
	return await _travel_to("res://data/levels/ch6_broadcast_overpass.tres", &"plaza_overpass") and await _travel_to(YARD, &"overpass_relay")


func _travel_to(level: String, portal: StringName) -> bool:
	return await _portal(portal, level)


## 存不進去就不算登記；重試成功只算一次。
func _refused_test(store: RunSaveStore) -> void:
	var station := _object(BOOTH_PHONE)
	_level.player.global_position = station.global_position + Vector2(-7, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		done[0] = await station._talk()
	talk.call()
	await _drive([], func() -> bool: return Story._current_cinematic == TEST_CALL)
	var retained := FileAccess.get_file_as_bytes(store.path)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not done[0] and not GameState.has_flag(REGISTERED) and FileAccess.get_file_as_bytes(store.path) == retained, "a refused write registers nothing")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	await _settle(40)


## 登記以後是檢查點：撥一次，備份在這裡。
func _dial() -> void:
	var booth := _booth()
	_level.player.global_position = booth.global_position + Vector2(-23, 0)
	await _settle(20)
	_capture("yard-registered-%s" % _outcome)
	_check(booth.interaction_available() and booth.start_call(_level.player), "she can dial at the booth")
	for i in 600:
		if booth.activated and not booth.is_calling():
			break
		if i == 60:
			_capture("dial-%s" % _outcome)
		await get_tree().physics_frame
	_check(booth.activated and GameState.checkpoint_position.distance_to(booth.global_position) < 1.0, "the booth is her checkpoint now")
	_capture("dialled-%s" % _outcome)


func _round_trip() -> void:
	await _stand_at(_level._portals[HERE] as Portal)
	_capture("line-yard-%s" % _outcome)
	if not await _travel_to(PHONE_ALLEY, HERE):
		return
	await _stand_at(_level._portals[THERE] as Portal)
	_check(_marked(THERE), "the alley marks the line on the map")
	_capture("line-alley-%s" % _outcome)
	await _travel_to(YARD, THERE)
