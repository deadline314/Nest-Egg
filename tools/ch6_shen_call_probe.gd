extends "res://tools/ch6_broadcast_result_probe.gd"
## NE-569: the call from Shen Wang through Main, one test save per broadcast outcome.
## Prepares its own save on the plaza with the announcement already heard. --keep-line picks the full broadcast.
## --mode=write, then --mode=continue in a second process with the same --save-dir.

const ANSWERED := &"ch6_shen_call_answered"
const NIGHT_SHOP := "res://data/levels/ch6_pawnshop.tres"
const OFFER := "ch6_t_shen_call_offer"
const SHEN_CALL := &"ch6_t_shen_call"
const REVISIT := "ch6_t_shen_call_revisit"
const BOOTH_OFFSET := Vector2(-22, 0)


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF, SETTLED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(COMPLETE, _keep)
	_finish_chapter_five()
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(PLAZA, {"position": [START.x, START.y], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save on the plaza with the result heard")
	if not await _resume_to(PLAZA):
		return
	_check(not (_level._portals[&"plaza_pawnshop"] as Portal).is_open(), "the way home stays shut until the call is answered")
	_check_goals("active", "hidden")
	if not await _portal(&"plaza_phone", PHONE):
		return
	_check_ringing(true, "the booth rings after the result")
	_check_goals("active", "hidden")
	await _shoot("ringing")
	await _service(BOOTH, ["leave"], &"", BOOTH_OFFSET)
	await _service(BOOTH, ["answer"], SHEN_CALL, BOOTH_OFFSET)
	_check(not GameState.has_flag(ANSWERED), "putting the handset back or hanging up early writes nothing")
	if not await _portal(&"phone_plaza", PLAZA) or not await _portal(&"plaza_phone", PHONE):
		return
	_check_ringing(true, "it still rings after walking away and coming back")
	if not await _refuse_call(store):
		return
	_check(store.read()["story"]["flags"].get(String(ANSWERED)) == true, "the answered call is saved")
	_check(_played.count(String(SHEN_CALL)) == 2, "one abandoned call and one finished call")
	await _after_call()
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	_check_audit()


func _continue() -> void:
	if not await _resume_to(PHONE):
		return
	_check(GameState.has_flag(ANSWERED) and GameState.has_flag(SETTLED) and GameState.has_flag(COMPLETE) == _keep,
			"a cold load keeps the call and the broadcast result")
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])
	await _after_call()
	if not await _portal(&"phone_plaza", PLAZA):
		return
	_check_goals("completed", "active")
	await _portal(&"plaza_pawnshop", NIGHT_SHOP)


## 接過之後：不再響，拿起話筒只有回讀，存檔裡什麼都不變。
func _after_call() -> void:
	var before := _result_snapshot((_main.get("_run_store") as RunSaveStore).read())
	var offers := _played.count(OFFER)
	_check_ringing(false, "the booth is quiet after the call")
	_check_goals("completed", "active")
	await _shoot("answered")
	await _service(BOOTH, [], &"", BOOTH_OFFSET)
	_check(_played.has(REVISIT) and _played.count(OFFER) == offers, "the handset only reads back the call")
	_check(_result_snapshot((_main.get("_run_store") as RunSaveStore).read()) == before, "reading it back changes nothing that is saved")


func _check_ringing(expected: bool, message: String) -> void:
	_check(Ambience.prop_loops.emitter_count(&"phone") == int(expected), message)


## 走到這裡的存檔，第五章原本的主線都做完了；目標欄才會輪到這通電話。
func _finish_chapter_five() -> void:
	var index := QuestMapIndex.for_chapter(&"ch5_paymaster")
	for quest in QuestMapState.for_run().catalog_for_chapter(&"ch5_paymaster", index).quests:
		if quest["kind"] != "main" or String(quest["id"]) in ["ch5_booth_call", "ch5_go_home"]:
			continue
		GameState.set_flag(StringName(str(quest["complete_flag"])))
		for step: Dictionary in quest["steps"]:
			GameState.set_flag(StringName(str(step["complete_flag"])))


## 兩章的任務資料都要是同一個狀態：電話亭巷看第五章的，廣場看第六章的。
func _check_goals(call_state: String, home_state: String) -> void:
	for pair: Array in [["ch5", &"ch5_paymaster"], ["ch6", &"ch6_unmooring"]]:
		var index := QuestMapIndex.for_chapter(pair[1])
		var catalog := QuestMapState.for_run().catalog_for_chapter(pair[1], index)
		var states: Array[String] = []
		for name: String in ["booth_call", "go_home"]:
			var ident := "%s_%s" % [pair[0], name]
			var state := "hidden"
			for done: bool in [true, false]:
				for quest in catalog.list_for(String(pair[1]), "all", done, GameState.world_flags):
					if quest["id"] == ident:
						state = QuestCatalog.status(quest, GameState.world_flags)
			states.append(state)
		_check(catalog.issues.is_empty() and states == [call_state, home_state], "%s goals: %s %s" % [pair[0], states, catalog.issues])


func _refuse_call(store: RunSaveStore) -> bool:
	var station := _object(BOOTH)
	_level.player.global_position = station.global_position + BOOTH_OFFSET
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		done[0] = await station._talk()
	talk.call()
	await _drive(["answer"], func() -> bool: return Story._current_cinematic == SHEN_CALL)
	var retained := FileAccess.get_file_as_bytes(store.path)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return false
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not done[0] and not GameState.has_flag(ANSWERED) and FileAccess.get_file_as_bytes(store.path) == retained,
			"a refused write publishes no answer and keeps the previous save")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	_check(done[0] and GameState.has_flag(ANSWERED), "retry answers it once")
	return done[0]


func _shoot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var booth := _object(BOOTH).global_position
	_level.player.global_position = booth + Vector2(-70, 0)
	# 遊戲鏡頭跟著滑鼠看，拍照時改用對準亭子的鏡頭
	var playing := get_viewport().get_camera_2d()
	var camera := Camera2D.new()
	camera.zoom = playing.zoom
	camera.position = booth + Vector2(0, -80)
	_level.add_child(camera)
	camera.make_current()
	await get_tree().create_timer(5.4, true, false, true).timeout
	for shot in 3:
		var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
		_check(image.save_png(_out_dir.path_join("booth-%s-%s-%d.png" % [_outcome, name, shot])) == OK, "captured the booth: " + name)
		await get_tree().create_timer(0.3, true, false, true).timeout
	camera.queue_free()
	playing.make_current()
