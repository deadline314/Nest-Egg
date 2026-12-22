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
const OLD_K := [&"ch6_old_k_shop", &"ch6_old_k_after", &"ch6_old_k_bath", &"ch6_old_k_rest", &"ch6_old_k_counter"]
const ARRIVED := &"ch6_home_visited"
const JACKET := &"ch6_jacket_hung"
const DOOR_TEXT := "事情還沒辦完，先不回當舖。"


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF, SETTLED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(COMPLETE, _keep)
	GameState.set_flag(&"ch6_ali_rain_arrival_resolved", not _keep)   # 轉給阿梨那一路已經走完
	_finish_chapter_five()
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(ALLEY, {"position": [600, 320], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save in the back alley before the call")
	if not await _resume_to(ALLEY):
		return
	await _check_door(&"alley_pawnshop", false)
	if not await _portal(&"alley_street", STREET):
		return
	await _check_door(&"street_pawn", false)
	GameState.set_flag(ANSWERED)
	await _check_door(&"street_pawn", true)
	_check(not GameState.has_flag(ARRIVED), "she is not home yet")
	_check_goals("completed", "active")
	if not await _portal(&"street_pawn", NIGHT_SHOP):
		return
	await _settle(12)
	_check(GameState.has_flag(ARRIVED) and store.read()["story"]["flags"].get(String(ARRIVED)) == true and not Story.is_cinematic_active(),
			"walking in is coming home, saved and without a scene")
	_check_goals("completed", "completed")
	_check_home_quests("active", "hidden")
	await _check_exit(&"pawnshop_plaza", PLAZA, "出門回港區廣場")
	await _check_exit(&"pawnshop_back", ALLEY, "前往當舖後巷")
	if not await _portal(&"pawnshop_back", ALLEY):
		return
	await _check_door(&"alley_pawnshop", true)
	if not await _portal(&"alley_pawnshop", NIGHT_SHOP):
		return
	_check_old_k(&"ch6_old_k_shop")
	await _snap(&"ch6_old_k_shop", "shop")
	_check_jacket(true)
	if _keep:
		await _prepare([&"ch6_bath_rack", &"ch6_bath_stool"])
	else:
		await _service(&"ch6_old_k_shop")
		_check(_played.has("ch6_t_bath_ask"), "Old K says what he needs first")
		await _hang_jacket()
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
	await _haul(order[0])
	if not await _portal(&"bath_pawnshop", NIGHT_SHOP):
		return
	_check_old_k(&"ch6_old_k_shop")
	if not await _portal(&"pawnshop_bath", BATH):
		return
	_check_moved(GameState.has_flag(STOOL_SET), GameState.has_flag(CLOTHES_SET))
	_check(GameState.has_flag(STOOL_SET) != GameState.has_flag(CLOTHES_SET) and not _object(order[0]).is_present(),
			"what was put in place stays there after leaving")
	await _haul(order[1])
	_check_moved(true, true)
	await _walk_in(&"ch6_old_k_bath")
	_check_old_k(&"ch6_old_k_bath")


## 掛外套：沒掛完就走，外套還在身上；掛好以後外套在架子上，她在店裡和浴室都沒穿。
func _hang_jacket() -> void:
	var rack := _reaction("ch6_jacket_rack")
	var seen := {"off": false}
	var give_up := func() -> void:
		var action := _level.player._visual.interaction_action
		if action != null and action.phase == "release" and not seen["off"]:
			seen["off"] = rack._swapped and not _level.player._visual.rig.is_outer_layer_worn()
			Story.skip_cinematic()
	get_tree().process_frame.connect(give_up)
	await _service(&"ch6_jacket_rack", [], &"", Vector2(-7, 0), false)
	get_tree().process_frame.disconnect(give_up)
	await _settle(12)
	_check(seen["off"] and not GameState.has_flag(JACKET) and not rack._swapped, "giving up halfway puts the jacket back on")
	_check_jacket(true)
	await _service(&"ch6_jacket_rack")
	await _settle(12)
	_check(GameState.has_flag(JACKET) and rack._swapped and not _object(&"ch6_jacket_rack").is_present(), "the jacket hangs by the door")
	_check_jacket(false)
	_level.player.global_position.x -= 40.0   # 讓開，拍得到掛著的外套
	await _settle(30)
	_capture("jacket-%s" % _outcome)
	# 穿著外套出門再回來：衣帽架是空的，可以再掛一次。
	if not await _portal(&"pawnshop_back", ALLEY) or not await _portal(&"alley_pawnshop", NIGHT_SHOP):
		return
	rack = _reaction("ch6_jacket_rack")
	_check(not GameState.has_flag(JACKET) and not rack._swapped, "she went out in her jacket, so the rack is empty")
	_check_jacket(true)
	await _service(&"ch6_jacket_rack")
	await _settle(12)
	_check(GameState.has_flag(JACKET) and rack._swapped, "she can hang it up again")
	_check_jacket(false)


func _check_jacket(worn: bool) -> void:
	var rig := _level.player._visual.rig
	_check(rig.is_outer_layer_worn() == worn and rig._armor_visible == rig.armor_count() - int(not worn), "jacket worn in %s: %s" % [_level.data.id, worn])


## 走進來：站定以前不能交談，也不會憑空出現在定位。
## 路很短的（從扶手走到凳子）說完話就已經到了，只看有沒有站定。
func _walk_in(id: StringName, far := true) -> void:
	var person := _object(id)
	await _settle(6)
	_check(not far or person.is_entering() and person.visible and not person.monitoring and absf(person._actor.position.x) > 4.0, "%s walks in" % id)
	for i in 900:
		if not person.is_entering():
			break
		if i in [30, 200]:
			_capture("enter-%s-%s-%d" % [_outcome, id, i])
		await get_tree().physics_frame
	await _settle(6)
	_check(not person.is_entering() and person.monitoring and person._actor.position.x == 0.0, "%s arrives and can be spoken to" % id)


## 搬一件東西：手一直扶著、東西一路跟著人走，到定位才放手；中途放棄就回到原位。
func _haul(id: StringName) -> void:
	var prop := _reaction(String(id)).get_parent() as PropNode
	var home := prop.position.x
	var offset := _reaction(String(id)).carry_offset().x
	var seen := {"moves": 0, "far": 0.0, "back": false, "last": home, "shots": 0}
	var watch := func() -> void:
		var action := _level.player._visual.interaction_action
		if action == null or action.phase != "haul":
			return
		if prop.position.x < seen["last"] - 0.01:
			seen["back"] = true
		if prop.position.x > seen["last"] + 0.01:
			seen["moves"] += 1
		seen["last"] = prop.position.x
		seen["far"] = maxf(seen["far"], action.contact_error)
		if DisplayServer.get_name() != "headless" and (prop.position.x - home) / offset > 0.02 + 0.3 * seen["shots"]:
			seen["shots"] += 1
			_capture("haul-%s-%s-%d" % [_outcome, id, seen["shots"]])
	var give_up := func() -> void:
		var action := _level.player._visual.interaction_action
		if action != null and action.phase == "haul" and prop.position.x > home + offset * 0.4:
			Story.skip_cinematic()
	get_tree().process_frame.connect(give_up)
	await _service(id, [], &"", Vector2(-7, 0), false)
	get_tree().process_frame.disconnect(give_up)
	await _settle(12)
	_check(is_equal_approx(prop.position.x, home) and not GameState.has_flag(_reaction(String(id))._move["flag"]) and _object(id).is_present(),
			"%s goes back when she gives up halfway" % id)
	get_tree().process_frame.connect(watch)
	await _service(id)
	get_tree().process_frame.disconnect(watch)
	_check(seen["moves"] > 10 and not seen["back"] and is_equal_approx(prop.position.x, home + offset),
			"%s travels with her to its place (%d steps): %s" % [id, seen["moves"], prop.position.x - home])
	_check(seen["far"] <= WorldPropAction.CONTACT_TOLERANCE, "her hand stays on %s all the way: %.2f" % [id, seen["far"]])


func _reaction(id: String) -> PropReaction:
	for node: Node in _level.find_children("*", "PropReaction", true, false):
		if (node as PropReaction).reaction_id == id:
			return node
	return null


func _rest() -> bool:
	await _service(&"ch6_old_k_bath", ["rest"])
	await _walk_in(&"ch6_old_k_rest", false)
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
	_check(not _object(&"ch6_old_k_after").is_silent(), "she can check on him at the counter next")
	_check(_object(&"ch6_old_k_after")._actor.rig.skin_id == "old_k_robe", "he keeps the dry clothes on")
	_check_jacket(not GameState.has_flag(JACKET))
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
	var staged := func() -> CutsceneActor:
		for actor: CutsceneActor in get_tree().root.find_children("*", "CutsceneActor", true, false):
			if actor.rig != null and actor.rig.skin_id.begins_with("rin"):
				return actor
		return null
	await _drive([], func() -> bool: return staged.call() != null)
	_check((staged.call() as CutsceneActor).rig.is_outer_layer_worn() != GameState.has_flag(JACKET), "the care scene shows her jacket the way she left it")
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
	_check_map()
	await _stand_at(door)
	if not open:
		_check(not door.try_use(), "%s stays shut and says why" % id)
		await _settle(20)
	_capture("door-%s-%s-%s" % [_outcome, id, "open" if open else "locked"])


## 出門前就看得到會走到哪裡。
func _check_exit(id: StringName, destination: String, prompt: String) -> void:
	var door := _level._portals[id] as Portal
	_check(door.data.target_level == destination and door.data.prompt == "{interact} " + prompt, "%s says where it goes: %s" % [id, door.data.prompt])
	_check_map()
	await _stand_at(door)
	_capture("door-%s-%s-open" % [_outcome, id])


func _stand_at(door: Portal) -> void:
	_level.player.global_position = door.global_position + Vector2(70, 0)   # 剛從這扇門進來的話，要先離開門才會再出現提示
	await _settle(20)
	_level.player.global_position = door.global_position
	await _settle(90)


## 地圖上這一區通往哪裡，和真的門一致。
func _check_map() -> void:
	var path := _level.data.resource_path
	var chapter := &"ch6_unmooring" if path.get_file().begins_with("ch6_") else &"ch5_paymaster"
	var shown := {}
	for marker: Dictionary in QuestMapIndex.for_chapter(chapter).areas[path]["markers"]:
		if marker["resource"] is PortalData:
			var exit := (marker["resource"] as PortalData).current(GameState.world_flags)
			shown[exit.id] = exit.target_level
	var differs := shown.keys().filter(func(id: StringName) -> bool: return (_level._portals[id] as Portal).data.target_level != shown[id])
	_check(not shown.is_empty() and differs.is_empty(), "the map of %s agrees with its %d doors: %s" % [_level.data.id, shown.size(), differs])


## 老K同一時間只在一個地方。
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


## 有畫面時拍下老K站或坐的樣子（手有沒有碰到桌角、扶手、凳子）。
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
