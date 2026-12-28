class_name BossBeatChecks
extends RefCounted
## 頭目換階段的短演出（NE-650）：雙方不受傷、可以跳過、看過的只剩一秒、演完第一招是新招而且慢一倍。
## 規則對每個頭目的資料都查；真的演一次用看門狗。


static func run(suite: EnemySuiteBase) -> void:
	_data(suite)
	var dog := await _blinded(suite)
	if dog == null:
		return
	await _first_time(suite, dog)
	await suite.end_level(suite.level)
	dog = await _blinded(suite, true)
	suite.check(dog.beat() != null and dog.beat().spec["length"] - dog.beat().time < 1.0, "seen before, less than a second is left of it")
	await suite.end_level(suite.level)
	dog = await _blinded(suite, false, true)
	await suite.physics_frames(30)
	var gap := dog.global_position.x - suite.level.player.global_position.x
	suite.check(gap > BossBeat.ROOM - 8.0, "she steps back when it starts on top of her (%.0f)" % gap)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	dog.beat()._input(cancel)
	await suite.physics_frames(3)
	suite.check(dog.beat() == null and dog.fsm.is_in(&"idle") and not suite.level.player.is_watching(), "the skip key ends it at once and gives control back")
	suite.check(dog._can != null and dog._can.state == WatchdogCan.State.FLAT, "what would have happened is there after a skip")
	await suite.end_level(suite.level)


	await _door(suite)


## 第二次換階段（ST-98）：看得到那扇門快掉下來，下面的油桶被砸扁；跳過、死掉重來都是同一個樣子。
static func _door(suite: EnemySuiteBase) -> void:
	var dog := await _tearing(suite)
	if dog == null:
		return
	var player := suite.level.player
	var door := dog.shutter
	var seconds := 0.0
	var lit_first := false
	var looked := false
	var under := INF
	while dog.beat() != null and seconds < 20.0:
		await suite.physics_frames(1)
		seconds += 1.0 / 60.0
		lit_first = lit_first or door._leak != null and not door._sagged
		looked = looked or player.facing == signi(int(door.global_position.x - player.global_position.x)) and player.gun_lowered and door.has_crushed_drum()
		if door._sagged:
			under = minf(under, absf(player.global_position.x - door.global_position.x))
	suite.check(under >= door.half_width() + 4.0, "she has walked out from under the door before its strip falls (%.0f px from its middle)" % under)
	suite.check(seconds > 9.0 and seconds < 11.4, "the second one takes about eleven seconds (%.1f)" % seconds)
	suite.check(lit_first, "light shows the door and its two hooks before anything moves")
	suite.check(looked and not player.gun_lowered, "she lowers her gun and looks back at the door, and raises it again after")
	_check_door(suite, door, "after it")
	dog._door_alone = Watchdog.DOOR_STIRS - 0.05
	door._rock = 0.0
	await suite.physics_frames(8)
	suite.check(door._rock > 0.8, "left alone for half a minute, the door stirs by itself")
	await suite.end_level(suite.level)
	dog = await _tearing(suite)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	dog.beat()._input(cancel)
	await suite.physics_frames(3)
	_check_door(suite, dog.shutter, "after a skip")
	var saved: Dictionary = dog.capture_state()
	await suite.end_level(suite.level)
	EnemyEntrance.enabled = false
	dog = await WatchdogFightChecks._open(suite, saved)
	await suite.physics_frames(3)
	_check_door(suite, dog.shutter, "after she comes back")
	EnemyEntrance.enabled = true
	await suite.end_level(suite.level)


static func _check_door(suite: EnemySuiteBase, door: WatchdogShutter, when: String) -> void:
	suite.check(door.is_hanging() and door._sagged and door._leak != null, "%s the door hangs lower with light on its hooks" % when)
	suite.check(door.has_crushed_drum() and door._bar_place().y > -WatchdogShutter.DRUM_TALL * 0.5, "%s the drum under it is flat and the strip lies on it" % when)


## 倉庫裡，正要把底座拔起來的看門狗。
static func _tearing(suite: EnemySuiteBase) -> Watchdog:
	EnemyEntrance.enabled = false
	var dog := await WatchdogFightChecks._open(suite)
	if dog == null or dog.dock == null:
		await suite.end_level(suite.level)
		return null
	WatchdogFightChecks._stand(suite, dog.chain.beam_x() - 150.0)
	suite.level.player.set_physics_process(true)
	GameState.set_flag(&"saw_beat_watchdog_default_2", false)
	dog._wake()
	dog.restore_state({})
	dog._still_sees = false
	dog._apply_phase(1, false)
	dog.dock.restore(1)
	dog.global_position.x = dog.dock.center().x - 70.0
	await suite.physics_frames(5)
	EnemyEntrance.enabled = true
	dog._ram_dock()
	await suite.physics_frames(2)
	suite.check(dog.beat() != null, "tearing the dock out of the floor is shown")
	return dog


static func _data(suite: EnemySuiteBase) -> void:
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio/sound_bank.json"))["sounds"]
	var flags := BossBeat.flag_defaults()
	suite.check(flags.has("saw_beat_watchdog_default_1") and flags.has("saw_beat_watchdog_default_2"), "both beats of the watchdog have a declared flag: %s" % [flags.keys()])
	for flag: String in flags:
		suite.check(GameState.flag_defaults.get(flag) is bool, "%s is known to the save" % flag)
	for file in DirAccess.get_files_at("res://data/bosses"):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/bosses/" + file))
		if not raw is Dictionary or not raw.get("phases") is Array:
			continue
		for entry: Dictionary in raw["phases"]:
			if not entry.has("beat"):
				continue
			var moves: Array = entry.get("moves", []).map(func(id: String) -> StringName: return StringName(id))
			suite.check(BossBeat.beat_problem(entry["beat"], moves) == "", "%s: %s" % [file, BossBeat.beat_problem(entry["beat"], moves)])
			for row: Array in entry["beat"].get("sounds", []):
				suite.check(bank.has(row[1]), "%s uses a sound that exists: %s" % [file, row[1]])
	var good := {"length": 3.0, "short": 2.2, "first": "bite", "camera": [[0.0, "boss", 1.0], [2.5, "rin", 1.0]]}
	suite.check(BossBeat.beat_problem(good, [&"bite"]) == "", "the smallest beat is a camera and a first move")
	for change: Array in [["length", 16.0], ["talk", ["x", 2.0]], ["rin", [[0.5, "boss"]]], ["gun_low", 1], ["first", "bark"], ["camera", [[0.0, "boss", 1.0]]], ["slow", 0.5], ["cues", [[0.5]]], ["dark", [[0.5, 2.0, 0.2]]]]:
		var bad := good.duplicate(true)
		bad[change[0]] = change[1]
		suite.check(BossBeat.beat_problem(bad, [&"bite"]).contains(change[0]), "a wrong %s is named" % change[0])


## 倉庫裡，頸圈剛被扯掉的看門狗。
static func _blinded(suite: EnemySuiteBase, seen := false, close := false) -> Watchdog:
	EnemyEntrance.enabled = false
	var dog := await WatchdogFightChecks._open(suite)
	suite.check(dog != null and dog.chain != null, "the watchdog is in the warehouse")
	if dog == null or dog.chain == null:
		await suite.end_level(suite.level)
		return null
	WatchdogFightChecks._stand(suite, dog.chain.beam_x() - 150.0)
	GameState.set_flag(&"saw_beat_watchdog_default_1", seen)
	dog._wake()
	dog.global_position.x = dog.chain.beam_x() - 60.0
	dog.chain.half_turns = WatchdogChain.CAUGHT
	dog.chain._turned = PI * WatchdogChain.CAUGHT
	dog.fsm.transition(&"caught")
	await suite.physics_frames(20)
	if close:
		suite.level.player.global_position.x = dog.global_position.x - 12.0
		suite.level.player.set_physics_process(true)
	EnemyEntrance.enabled = true
	dog.break_part(&"collar")
	await suite.physics_frames(2)
	return dog


static func _first_time(suite: EnemySuiteBase, dog: Watchdog) -> void:
	var player := suite.level.player
	suite.check(dog.beat() != null and dog.beat().playing and player.is_watching(), "losing the collar is shown, and the player watches")
	var camera := suite.level.camera
	suite.check(not camera.acquire_presentation_focus(suite, Vector2.ZERO), "the beat holds the camera")
	var bar := BossBar.new()
	suite.runner.add_child(bar)
	EventBus.boss_bar_set_aside.connect(bar.set_aside)
	bar.open("test")
	bar.set_aside(true)
	var before := player.health.current
	player.health.take_damage(DamageInfo.create(1, Combat.Team.ENEMY, &"test_beat"))
	var leg := dog._parts_by_id[&"front_leg"].health
	var leg_before := leg.current
	leg.take_damage(DamageInfo.create(1, Combat.Team.PLAYER, &"test_beat"))
	suite.check(player.health.current == before and leg.current == leg_before, "nobody is hurt while it plays")
	var frames := 0
	while dog.beat() != null and frames < 60 * 16:
		await suite.physics_frames(1)
		frames += 1
	suite.check(frames > 60 * 6 and frames <= 60 * 12, "it takes six to twelve seconds (%.1f)" % (frames / 60.0))
	suite.check(dog._can.state != WatchdogCan.State.STANDING, "the can is bitten flat")
	suite.check(camera.acquire_presentation_focus(suite, camera.global_position), "the camera is free again")
	camera.release_presentation_focus(suite)
	await suite.physics_frames(40)
	suite.check(bar.is_open() and is_equal_approx(bar.modulate.a, 1.0), "the health bar steps aside while it plays and comes back after (%.2f)" % bar.modulate.a)
	bar.queue_free()
	suite.check(not player.is_watching() and dog.is_opening() and not dog.contact.active, "she can move again, and touching it is harmless until it strikes")
	suite.check(absf(dog.global_position.x - player.global_position.x) > dog.data.body_size.x * 0.5 + 10.0, "it does not end up standing on her")
	var waited := dog.global_position.x
	await suite.physics_frames(20)
	suite.check(not dog.fsm.is_in(&"windup"), "a silent player is not attacked (moved %.0f)" % (dog.global_position.x - waited))
	dog.ears.hear(player.global_position, 1.0)
	await suite.physics_frames(2)
	suite.check(dog.fsm.is_in(&"windup") and dog._move_id == &"seek", "the first move is the new one (%s, %s)" % [dog.fsm.current, dog._move_id])
	var slow := dog.telegraph_seconds(&"seek")
	frames = 0
	while dog.fsm.is_in(&"windup") and frames < 300:
		await suite.physics_frames(1)
		frames += 1
	suite.check(dog.fsm.is_in(&"act") and is_equal_approx(dog.telegraph_seconds(&"seek") * 2.0, slow) and frames / 60.0 > slow * 0.85, "its warning takes twice as long, once (%.2f s)" % (frames / 60.0))
