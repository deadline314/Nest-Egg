extends "res://tools/ch6_b10_line_probe.gd"
## NE-573: the bed of Lamp's mother, through Main. Default: the line was diverted and her bed was taken back; --keep-line: the bed is still hers.
## The diverted run carried the receiver in chapter 4, the kept run did not, so both first lines are heard.
## --mode=write, then --mode=continue in a second process with the same --save-dir.

const NIGHT_WARD := "res://data/levels/ch6_ward_reception.tres"
const ASKED := &"ch6_lamp_bed_asked"
const AGREED := &"ch6_lamp_bed_care_agreed"
const FOUND := &"ch6_lamp_bed_found"
const MOVED := &"ch6_lamp_bed_moved"
const BED_PHONE := &"ch6_bed_phone"
const CAREGIVER := &"ch6_bed_caregiver"
const BED_OFFER := &"ch6_t_bed_offer"
const BED_PAY := &"ch6_t_bed_pay"
const BED_RECEIPT := &"ch6_bed_transfer_receipt"
const PRICE := 600
const TO_WARD := &"alley_ward"
const TO_ALLEY := &"ward_alley"


func _write() -> void:
	if DisplayServer.get_name() != "headless":
		_shots = {"%s:choice" % BED_OFFER: "ward-offer-%s" % _outcome, "ch6_t_bed_ask_taken_sent": "ward-ask-%s" % _outcome,
				"ch6_t_bed_ask_kept": "ward-ask-%s" % _outcome, "ch6_t_bed_caregiver": "ward-caregiver-%s" % _outcome}
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF, SETTLED,
			ANSWERED, ARRIVED, &"ch6_bath_asked", STOOL_SET, CLOTHES_SET, CARED]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	GameState.set_flag(COMPLETE, _keep)
	GameState.set_flag(&"ch6_ali_rain_arrival_resolved", not _keep)
	GameState.set_flag(&"ch4_lamp_message_recorded", not _keep)
	_finish_chapter_five()
	StoryItems.acquire(ORIGINAL)
	Progression.credits = PRICE - 1
	var store := _main.get("_run_store") as RunSaveStore
	_check(store.write(RunSnapshot.capture(PHONE_ALLEY, {"position": [8 * 16, 320], "health": 4, "world": {}, "loadout": {}}), true),
			"prepared a test save in the alley before the counter scene")
	if not await _resume_to(PHONE_ALLEY):
		return
	_check(not (_level._portals[TO_WARD] as Portal).interaction_available() and not _marked(TO_WARD), "no line to the ward yet")
	_check_goal("ch6_lamp_bed_ask", "hidden")
	GameState.set_flag(SEATED)
	_check((_level._portals[TO_WARD] as Portal).is_open() and _marked(TO_WARD), "the line to the ward opens after the counter scene")
	_check_goal("ch6_lamp_bed_ask", "active")
	await _stand_at(_level._portals[TO_WARD] as Portal)
	_capture("line-ward-%s" % _outcome)
	if not await _travel_to(NIGHT_WARD, TO_WARD):
		return
	_check_bed(not _keep)
	for id: StringName in [&"night_ward", &"night_staff", &"night_lounge", &"night_entry"]:
		var door := _level._portals[id] as Portal
		_check(not door.is_open() and door.data.locked_text_for("zh") == "夜裡不開放探訪。", "%s stays shut at night" % id)
	await _snap(CAREGIVER, "ward")
	await _bed_shot("before")
	await _service(BED_PHONE)
	_check(GameState.has_flag(ASKED) and _played.has("ch6_t_bed_ask_%s" % ("kept" if _keep else "taken_sent")), "Lamp says where she sleeps: %s" % [_played])
	_check_goal("ch6_lamp_bed_ask", "completed")
	_check_goal("ch6_lamp_bed_find", "hidden" if _keep else "active")
	if _keep:
		await _service(CAREGIVER)
		await _service(BED_PHONE)
		_check(_played.has("ch6_t_bed_caregiver_kept") and _played.has("ch6_t_bed_kept_revisit") and not GameState.has_flag(AGREED), "her bed is only read out")
	else:
		await _find_and_move(store)
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	await _travel_to(PHONE_ALLEY, TO_ALLEY)
	_check_audit()


func _find_and_move(store: RunSaveStore) -> void:
	await _service(BED_PHONE)
	_check(GameState.has_flag(FOUND) and Progression.credits == PRICE - 1, "a bed is found, nothing is paid")
	await _service(BED_PHONE)
	_check(_played.has("ch6_t_bed_ask_caregiver") and not GameState.has_flag(MOVED), "the caregiver has to agree first")
	await _service(CAREGIVER)
	_check(GameState.has_flag(AGREED), "the caregiver agrees")
	_check_goal("ch6_lamp_bed_find", "completed")
	await _service(BED_PHONE, ["later"])
	_check(not GameState.has_flag(MOVED) and Progression.credits == PRICE - 1, "putting it off changes nothing")
	_check(Story.price_of(BED_PAY) == PRICE and Story.price_of(BED_OFFER) == 0, "the choice knows the price it lists")
	await _service(BED_PHONE, ["pay"])
	_check(_played.has("ch6_t_bed_insufficient") and not _played.has("ch6_t_bed_moved") and not GameState.has_flag(MOVED) and Progression.credits == PRICE - 1 and not StoryItems.owns(BED_RECEIPT),
			"without enough credits she stays where she is")
	_check_bed(true)
	Progression.credits = PRICE + 250
	await _refused_pay(store)
	_check(GameState.has_flag(MOVED) and Progression.credits == 250 and StoryItems.owns(BED_RECEIPT), "the price and the new bed are written together: %d" % Progression.credits)
	var saved := store.read()
	_check(saved["story"]["flags"].get(String(MOVED)) == true, "the transfer is saved")
	_check_bed(false)
	await _bed_shot("moved")
	await _service(CAREGIVER)
	await _service(BED_PHONE)
	_check(_played.has("ch6_t_bed_caregiver_moved") and _played.has("ch6_t_bed_moved") and Progression.credits == 250, "afterwards it is only read out")


func _continue() -> void:
	if not await _resume_to(PHONE_ALLEY):
		return
	_check(GameState.has_flag(ASKED) and GameState.has_flag(MOVED) != _keep and Progression.credits == (PRICE - 1 if _keep else 250), "a cold load keeps the bed and the credits")
	if not await _travel_to(NIGHT_WARD, TO_WARD):
		return
	_check_bed(false)
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])


func _check_bed(outside: bool) -> void:
	var beds := _level.find_children("*", "PropReaction", true, false).filter(func(node: PropReaction) -> bool: return node.reaction_id == "ch6_lamp_bed")
	_check(beds.size() == 3 and beds.all(func(node: PropReaction) -> bool: return (node.get_parent() as CanvasItem).visible == outside), "her bed outside the ward: %s" % outside)


func _check_goal(ident: String, expected: String) -> void:
	var catalog := QuestMapState.for_run().catalog_for_chapter(&"ch6_unmooring", QuestMapIndex.for_chapter(&"ch6_unmooring"))
	var state := "hidden"
	for done: bool in [true, false]:
		for quest in catalog.list_for("ch6_unmooring", "all", done, GameState.world_flags):
			if quest["id"] == ident:
				state = QuestCatalog.status(quest, GameState.world_flags)
	_check(state == expected, "goal %s: %s" % [ident, state])


## 存不進去就不扣款也不轉床；重試成功只算一次。
func _refused_pay(store: RunSaveStore) -> void:
	var station := _object(BED_PHONE)
	_level.player.global_position = station.global_position + Vector2(-7, 0)
	await _settle(12)
	var done := [false]
	var talk := func() -> void:
		done[0] = await station._talk()
	talk.call()
	await _drive(["pay"], func() -> bool: return Story._current_cinematic == BED_PAY)
	if DirAccess.make_dir_absolute(store.path + ".tmp") != OK:
		_check(false, "cannot create the isolated save obstruction")
		return
	await _drive([], func() -> bool: return is_instance_valid(Story.result_completion.get("_prompt")))
	_check(not GameState.has_flag(MOVED) and Progression.credits == PRICE + 250 and not StoryItems.owns(BED_RECEIPT), "a refused write takes no money and moves nobody")
	_check(DirAccess.remove_absolute(store.path + ".tmp") == OK, "removed the obstruction")
	Story.result_completion.call("_retry")
	await _drive([], func() -> bool: return done[0])
	await _settle(40)


func _bed_shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_level.player.global_position = Vector2(31 * 16, 319)
	var playing := get_viewport().get_camera_2d()
	var camera := Camera2D.new()
	camera.zoom = playing.zoom
	camera.position = Vector2(37 * 16, 250)
	_level.add_child(camera)
	camera.make_current()
	await _settle(90)
	_capture("bed-%s-%s" % [name, _outcome])
	camera.queue_free()
	playing.make_current()
