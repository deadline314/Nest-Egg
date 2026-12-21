extends "res://tools/ch6_shen_call_probe.gd"
## NE-570: coming home after the call and helping Old K in the bathroom, through Main, one test save per broadcast outcome.
## Prepares its own save in the back alley before the call. The interrupted run asks Old K first; --keep-line prepares the
## bathroom first and lets him rest. --mode=write, then --mode=continue in a second process with the same --save-dir.

const ALLEY := "res://data/levels/ch5_back_alley.tres"
const BATH := "res://data/levels/ch6_pawnshop_bath.tres"
const CARED := &"ch6_bath_care_done"
const STOOL_SET := &"ch6_bath_stool_set"
const CLOTHES_SET := &"ch6_bath_clothes_set"
const CARE := &"ch6_t_bath_care"
const OLD_K := [&"ch6_old_k_shop", &"ch6_old_k_after", &"ch6_old_k_bath", &"ch6_old_k_rest"]
const DOOR_TEXT := "外面的事還沒做完。"


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF, SETTLED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(COMPLETE, _keep)
	_finish_chapter_five()
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(ALLEY, {"position": [600, 320], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save in the back alley before the call")
	if not await _resume_to(ALLEY):
		return
	_check_door(&"alley_pawnshop", false)
	if not await _portal(&"alley_street", STREET):
		return
	_check_door(&"street_pawn", false)
	GameState.set_flag(ANSWERED)
	_check_door(&"street_pawn", true)
	_check_goals("completed", "active")
	if not await _portal(&"street_pawn", NIGHT_SHOP) or not await _portal(&"pawnshop_back", ALLEY):
		return
	_check_door(&"alley_pawnshop", true)
	if not await _portal(&"alley_pawnshop", NIGHT_SHOP):
		return
	_check_old_k(&"ch6_old_k_shop")
	_check_goals("completed", "active")
	await _snap(&"ch6_old_k_shop", "shop")
	if _keep:
		await _prepare([&"ch6_bath_rack", &"ch6_bath_stool"])
	else:
		await _service(&"ch6_old_k_shop")
		_check(_played.has("ch6_t_bath_ask"), "Old K says what he needs first")
		_check_goals("completed", "completed")
		await _prepare([&"ch6_bath_stool", &"ch6_bath_rack"])
	_check_goals("completed", "completed")
	_check_home_quests("active", "hidden")
	await _service(&"ch6_old_k_bath", ["leave"])
	await _service(&"ch6_old_k_bath", ["care"], CARE)
	_check(not GameState.has_flag(CARED), "looking around or leaving the care early writes nothing")
	_check_old_k(&"ch6_old_k_bath")
	await _snap(&"ch6_old_k_bath", "rail")
	if _keep and not await _rest():
		return
	if not await _refuse_care(store):
		return
	_check(store.read()["story"]["flags"].get(String(CARED)) == true, "the finished care is saved")
	_check(_played.count(String(CARE)) == 2, "one abandoned and one finished care")
	_check_old_k(&"")
	if not await _portal(&"bath_pawnshop", NIGHT_SHOP):
		return
	await _after_care()
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	_check_audit()


func _continue() -> void:
	if not await _resume_to(NIGHT_SHOP):
		return
	_check(GameState.has_flag(CARED) and GameState.has_flag(ANSWERED) and GameState.has_flag(COMPLETE) == _keep,
			"a cold load keeps the care, the call and the broadcast result")
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])
	await _after_care()
	if not await _portal(&"pawnshop_bath", BATH):
		return
	_check_old_k(&"")
	_check_moved(true, true)


## 兩樣東西各放一次；放好一樣就走開再回來，放好的還在原地。
func _prepare(order: Array) -> void:
	if not await _portal(&"pawnshop_bath", BATH):
		return
	_check_moved(false, false)
	_check_old_k(&"")
	await _service(order[0])
	if not await _portal(&"bath_pawnshop", NIGHT_SHOP):
		return
	_check_old_k(&"ch6_old_k_shop")
	if not await _portal(&"pawnshop_bath", BATH):
		return
	_check_moved(GameState.has_flag(STOOL_SET), GameState.has_flag(CLOTHES_SET))
	_check(GameState.has_flag(STOOL_SET) != GameState.has_flag(CLOTHES_SET) and not _object(order[0]).is_present(),
			"what was put in place stays there after leaving")
	await _service(order[1])
	_check_moved(true, true)
	await _settle(40)
	_check_old_k(&"ch6_old_k_bath")


func _rest() -> bool:
	await _service(&"ch6_old_k_bath", ["rest"])
	await _settle(40)
	_check_old_k(&"ch6_old_k_rest")
	await _snap(&"ch6_old_k_rest", "rest")
	await _service(&"ch6_old_k_rest")
	if not await _portal(&"bath_pawnshop", NIGHT_SHOP):
		return false
	_check_old_k(&"")
	await _service(&"ch6_bath_call")
	if not await _portal(&"pawnshop_bath", BATH):
		return false
	_check_old_k(&"ch6_old_k_bath")
	_check(not GameState.has_flag(CARED), "letting him rest is not counted as care")
	return true


func _after_care() -> void:
	_check_old_k(&"ch6_old_k_after")
	_check(_object(&"ch6_old_k_after").is_silent(), "he has nothing more to say until the next ticket")
	_check_goals("completed", "completed")
	_check_home_quests("completed", "active")
	await _snap(&"ch6_old_k_after", "after")


func _refuse_care(store: RunSaveStore) -> bool:
	var station := _object(&"ch6_old_k_bath")
	_level.player.global_position = station.global_position + Vector2(-7, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		done[0] = await station._talk()
	talk.call()
	await _drive(["care"], func() -> bool: return Story._current_cinematic == CARE)
	var retained := FileAccess.get_file_as_bytes(store.path)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return false
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not done[0] and not GameState.has_flag(CARED) and FileAccess.get_file_as_bytes(store.path) == retained,
			"a refused write publishes no care and keeps the previous save")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	_check(done[0] and GameState.has_flag(CARED), "retry counts it once")
	await _settle(40)
	return done[0]


func _check_door(id: StringName, open: bool) -> void:
	var door := _level._portals[id] as Portal
	_check(door.data.target_level == NIGHT_SHOP and door.is_open() == open and door.data.locked_text_for("zh") == DOOR_TEXT,
			"%s leads to the night shop, open: %s" % [id, open])


## 老 K 同一時間只在一個地方。
func _check_old_k(expected: StringName) -> void:
	var here := OLD_K.filter(func(id: StringName) -> bool: return _object(id) != null and _object(id).is_present())
	_check(here == ([] if expected == &"" else [expected]), "Old K in %s: %s" % [_level.data.id, here])


func _check_moved(stool: bool, rack: bool) -> void:
	_check(GameState.has_flag(STOOL_SET) == stool and GameState.has_flag(CLOTHES_SET) == rack
			and _object(&"ch6_bath_stool").is_present() != stool and _object(&"ch6_bath_rack").is_present() != rack,
			"stool moved: %s, dry clothes moved: %s" % [stool, rack])


func _check_home_quests(care: String, counter: String) -> void:
	var catalog := QuestMapState.for_run().catalog_for_chapter(&"ch6_unmooring", QuestMapIndex.for_chapter(&"ch6_unmooring"))
	var states: Array[String] = []
	for ident: String in ["ch6_bath_care", "ch6_counter_care"]:
		var state := "hidden"
		for done: bool in [true, false]:
			for quest in catalog.list_for("ch6_unmooring", "all", done, GameState.world_flags):
				if quest["id"] == ident:
					state = QuestCatalog.status(quest, GameState.world_flags)
		states.append(state)
	_check(states == [care, counter], "home goals: %s" % [states])


## 有畫面時拍下老 K 站或坐的樣子（手有沒有碰到桌角、扶手、凳子）。
func _snap(id: StringName, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var at := _object(id).global_position
	_level.player.global_position = at + Vector2(-70, 0)
	var playing := get_viewport().get_camera_2d()
	var camera := Camera2D.new()
	camera.zoom = playing.zoom
	camera.position = at + Vector2(0, -60)
	_level.add_child(camera)
	camera.make_current()
	await get_tree().create_timer(5.4, true, false, true).timeout
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	_check(image.save_png(_out_dir.path_join("home-%s-%s.png" % [_outcome, name])) == OK, "captured Old K: " + name)
	camera.queue_free()
	playing.make_current()
