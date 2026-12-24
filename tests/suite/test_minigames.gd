class_name MinigameSuite
extends TestSuite
## 早上的櫃台（NE-562）：資料檢查會指出客人與欄位、櫃台什麼時候開放、三位都決定完才寫結果、中途離開什麼都不寫、
## 細看次數用完就不能再看新部位、圖不見時不開而且不崩潰、三種語言都有字、小遊戲直達的清單指得到東西。

const DATA := "res://data/minigames/ch2_pawnshop_appraisal.tres"


func run() -> void:
	_test_shipped_data()
	_test_validation_names_the_field()
	await _test_offered()
	await _test_full_round()
	await _test_gamepad_round()
	await _test_leave_writes_nothing()
	await _test_missing_texture()
	_test_dev_jump_list()


func _data() -> MinigameData:
	return load(DATA) as MinigameData


func _written(flag: StringName) -> bool:
	return GameState.get_flag(flag) in ["taken", "returned"]


func _test_shipped_data() -> void:
	var data := _data()
	check(data != null and data.validate().is_empty(), "the morning counter data is valid: %s" % ("" if data == null else "；".join(data.validate())))
	if data == null:
		return
	check(data.rounds.size() == 3, "three customers (%d)" % data.rounds.size())
	var flags := {}
	for round in data.rounds:
		flags[round["flag"]] = true
		for language in ["zh", "ja", "en"]:
			check(not MinigameData.text(round["opening"], language).is_empty(), "%s opening has %s text" % [round["flag"], language])
	check(flags.size() == 3, "each customer writes its own result flag")
	check(not data.rounds[2].has("ticket"), "the third customer brings no ticket")


func _test_validation_names_the_field() -> void:
	var bad := {"name": {"zh": "某人"}, "portrait": "res://nope.png", "looks": 3,
			"parts": [{"name": {"zh": "a", "ja": "a", "en": "a"}, "note": {"zh": "a", "ja": "a", "en": "a"}, "rect": [0, 0, 2, 1]}]}
	var problems := " ".join(AppraisalScreen.validate_round(bad))
	for needle in ["name", "portrait", "item", "parts", "flag", "outcomes"]:
		check(problems.contains(needle), "a broken customer names the field %s" % needle)


func _test_offered() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var station := MinigameStation.new()
	station.configure(_data(), Vector2i(4, 4))
	check(not station.is_offered(), "the counter is closed before the morning settlement")
	GameState.set_flag(&"ch2_morning_settled", true, false)
	check(station.is_offered(), "the counter opens after the settlement")
	runner.add_child(station)
	var bubbles := _OpenBubbles.new()
	var skipping := Story.auto_skip
	Story.auto_skip = false
	runner.add_child(bubbles)
	Story.set_bubble_host(bubbles)
	station.start()
	await runner.get_tree().process_frame
	check(bubbles.is_busy() and station._starting, "Old K's hand-over plays before the counter opens")
	station.start()
	await runner.get_tree().process_frame
	check(not bubbles.is_busy() and not station._starting, "pressing again cuts the hand-over short")
	check(not is_instance_valid(station._screen), "the counter does not open by itself when nobody stands at it")
	bubbles.free()
	Story.auto_skip = skipping
	GameState.set_flag(&"ch2_gate_checked", true, false)
	check(not station.is_offered(), "the counter closes once the story moves on to the gate")
	GameState.set_flag(&"ch2_gate_checked", false, false)
	GameState.set_flag(_data().done_flag(), true, false)
	check(not station.is_offered(), "the counter is not offered again after it is done")
	station.free()


func _open() -> Array:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch2_morning_settled", true, false)
	var station := MinigameStation.new()
	station.configure(_data(), Vector2i(4, 4))
	runner.add_child(station)
	var screen := station.open() as AppraisalScreen
	await runner.get_tree().process_frame
	return [station, screen]


func _test_full_round() -> void:
	var opened := await _open()
	var station: MinigameStation = opened[0]
	var screen: AppraisalScreen = opened[1]
	check(GameplayLock.is_locked(), "the world is locked while the counter is open")
	var choices := [&"taken", &"returned", &"returned"]
	for i in 3:
		screen._enter(AppraisalScreen.Phase.BROWSE)
		var looks := screen.looks_left
		screen.look(0)
		check(screen.looks_left == looks - 1 and screen.phase == AppraisalScreen.Phase.ZOOM, "customer %d: looking at a new part uses one look" % (i + 1))
		screen.put_down()
		screen.look(0)
		check(screen.looks_left == looks - 1, "customer %d: looking at the same part again is free" % (i + 1))
		screen.put_down()
		while screen.looks_left > 0:
			screen.look(screen.parts().size() - screen.looks_left)
			screen.put_down()
		var unseen := -1
		for part in screen.parts().size():
			if not screen.has_looked(part):
				unseen = part
		screen.look(unseen)
		check(screen.phase == AppraisalScreen.Phase.BROWSE, "customer %d: with no looks left an unseen part stays closed" % (i + 1))
		check(not _written(&"appraisal_watch"), "customer %d: nothing is written before the last decision" % (i + 1))
		screen.decide(choices[i])
		screen._enter(AppraisalScreen.Phase.LEAVE)
		screen._phase_time = AppraisalScreen.LEAVE_SECONDS
		screen._process(0.0)
	check(screen.phase == AppraisalScreen.Phase.LEDGER, "after the third customer the ledger opens")
	check(screen.ledger_lines.size() == 3, "the ledger has three lines (%d)" % screen.ledger_lines.size())
	check(GameState.get_flag(&"appraisal_watch") == "taken" and GameState.get_flag(&"appraisal_camera") == "returned" \
			and GameState.get_flag(&"appraisal_ring") == "returned", "each customer's choice is written")
	check(GameState.has_flag(_data().done_flag()), "the counter is marked done")
	screen._close()
	await runner.get_tree().process_frame
	check(not GameplayLock.is_locked(), "closing the ledger releases the world")
	station.queue_free()


## 整場只送手把事件（NE-229）：十字鍵與左搖桿選東西、A 細看與放下、蓋章、推回、闔上帳本。
func _test_gamepad_round() -> void:
	var was_gamepad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	var opened := await _open()
	var screen: AppraisalScreen = opened[1]
	await _until(screen, AppraisalScreen.Phase.BROWSE)
	var first := screen.selection
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	check(screen.selection != first, "the d-pad moves to the next thing on the counter")
	await _pad(JOY_BUTTON_DPAD_LEFT)
	for value in [1.0, 0.0]:
		var stick := InputEventJoypadMotion.new()
		stick.device = PadInput.DEVICE
		stick.axis = JOY_AXIS_LEFT_X
		stick.axis_value = value
		Input.parse_input_event(stick)
		await _settle_input()
	check(screen.selection != first, "the left stick moves to the next thing too")
	for customer in 3:
		await _until(screen, AppraisalScreen.Phase.BROWSE)
		await _pad_to(screen, AppraisalScreen.Pick.PART)
		await _pad(JOY_BUTTON_A)
		check(screen.phase == AppraisalScreen.Phase.ZOOM, "customer %d: A looks closer" % (customer + 1))
		await runner.get_tree().create_timer(AppraisalScreen.ZOOM_SECONDS + 0.1).timeout
		await _pad(JOY_BUTTON_B)
		check(screen.phase == AppraisalScreen.Phase.BROWSE, "customer %d: B puts it down and stays at the counter" % (customer + 1))
		await _pad_to(screen, AppraisalScreen.Pick.STAMP if customer == 0 else AppraisalScreen.Pick.PUSH)
		await _pad(JOY_BUTTON_A)
	await _until(screen, AppraisalScreen.Phase.LEDGER)
	check(GameState.get_flag(&"appraisal_watch") == "taken" and GameState.get_flag(&"appraisal_ring") == "returned", "the choices made with the pad are written")
	await runner.get_tree().create_timer(AppraisalScreen.LEDGER_LINE_SECONDS * 3.0 + 0.1).timeout
	await _pad(JOY_BUTTON_A)
	await frames(2)
	check(not GameplayLock.is_locked(), "A closes the ledger and gives the world back")
	(opened[0] as MinigameStation).queue_free()
	InputBindings._set_device(was_gamepad, device)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = PadInput.DEVICE
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await _settle_input()


## 等按鍵真的被處理：frames() 等的是物理影格，電腦忙時幾格會擠在同一次更新，畫面還沒收到按鍵。
func _settle_input() -> void:
	for i in 3:
		await runner.get_tree().process_frame


func _pad_to(screen: AppraisalScreen, kind: AppraisalScreen.Pick) -> void:
	for step in screen._picks.size():
		if screen.selected_kind() == kind:
			return
		await _pad(JOY_BUTTON_DPAD_RIGHT)
	check(screen.selected_kind() == kind, "the d-pad reaches every kind of thing on the counter")


func _until(screen: AppraisalScreen, phase: AppraisalScreen.Phase) -> void:
	for i in 600:
		if not is_instance_valid(screen) or screen.phase == phase:
			return
		await frames(1)
	check(false, "the counter reaches phase %d" % phase)


func _test_leave_writes_nothing() -> void:
	var opened := await _open()
	var screen: AppraisalScreen = opened[1]
	screen._enter(AppraisalScreen.Phase.BROWSE)
	screen.decide(&"taken")
	screen.leave()
	await runner.get_tree().process_frame
	check(not _written(&"appraisal_watch") and not GameState.has_flag(_data().done_flag()),
			"leaving halfway writes no result and the counter stays open")
	check(not GameplayLock.is_locked(), "leaving releases the world")
	(opened[0] as Node).queue_free()


func _test_missing_texture() -> void:
	var data := _data().duplicate() as MinigameData
	data.rounds = _data().rounds.duplicate(true)
	data.rounds[0]["item"]["image"] = "res://art/minigames/appraisal/missing.png"
	var screen := AppraisalScreen.new()
	screen.configure(data, null)
	runner.add_child(screen)
	await runner.get_tree().process_frame
	check(not is_instance_valid(screen) or screen.phase == AppraisalScreen.Phase.CLOSING,
			"bad data closes the counter without crashing")
	await runner.get_tree().process_frame
	check(not GameplayLock.is_locked(), "a refused counter leaves the world unlocked")


func _test_dev_jump_list() -> void:
	var entries := BossJump.load_fights("res://tools/dev_jump/minigames.json", "minigame")
	check(entries.size() >= 1, "the minigame shortcut lists the morning counter")
	for entry in entries:
		var level := load(str(entry["level"])) as LevelData
		check(level != null, "minigame shortcut %s points to a level" % entry["id"])
	# 頭目戰直達：每場都把玩家放到頭目前面（兩人在同一個畫面裡），看門狗要站在鏈子搆不到的地方。
	for fight in BossJump.load_fights():
		check(float(fight.get("approach_tiles", 0)) > 0.0, "boss shortcut %s places the player in front of the boss" % fight["id"])
		if fight["id"] == "watchdog":
			var pattern := BossPattern.load_for(&"watchdog")
			check(float(fight["approach_tiles"]) * BossJump.TILE > pattern.leash_length + pattern.leash_front,
					"the watchdog shortcut starts outside the chain's reach")


## 這裡沒有地圖上的人物：氣泡照樣排進來，不改走通訊。
class _OpenBubbles:
	extends MapBubbles

	func can_show_all(_lines: Array[Dictionary]) -> bool:
		return true
