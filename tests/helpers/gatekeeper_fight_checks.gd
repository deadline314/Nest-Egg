class_name GatekeeperFightChecks
extends RefCounted
## 守門人在正式門禁大廳裡的三段（NE-608）：照規矩站好才露出螺栓、同一步打斷兩次才卡住、頂住夾臂讓他自己出來、舊存檔接得上。

const HALL := "res://data/levels/ch3_gate_hall.tres"
const FLAGS: Array[StringName] = [&"ch3_janus_intro_seen", &"ch3_janus_disabled", &"ch3_janus_shield_misses",
		&"ch3_janus_comm_broken", &"ch3_janus_device_stability", &"ch3_janus_lost_once", &"ch3_janus_lunch_break"]


static var _joints: JanusJointChecks


static func run(suite: EnemySuiteBase) -> void:
	_joints = JanusJointChecks.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_joints)
	await _queue(suite)
	await _forget(suite)
	await _stuck_call(suite)
	await _lunch(suite)
	await _closing(suite)
	await _turning(suite)
	await _chain(suite)
	await _beats(suite)
	await _old_saves(suite)
	var boss := await open(suite)
	boss.set_physics_process(false)
	_joints.report(suite)
	_joints.queue_free()
	_joints = null
	JanusJointChecks.sweep(suite, boss.gantry)
	await close(suite)


static func clear_flags() -> void:
	for flag in FLAGS:
		GameState.world_flags.erase(String(flag))


static func open(suite: EnemySuiteBase, flags := {}) -> JanusBoss:
	clear_flags()
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag], false)
	suite.level = await suite.spawn_level(load(HALL) as LevelData)
	suite.level.player.health.setup(999, 0.0)
	await suite.physics_frames(3)
	for node in suite.level.get_tree().get_nodes_in_group(&"enemies"):
		if node is JanusBoss:
			if _joints != null:
				_joints.watch(node)
			return node
	return null


static func close(suite: EnemySuiteBase) -> void:
	PadInput.release(&"interact")
	clear_flags()
	await suite.end_level(suite.level)


static func _stand(suite: EnemySuiteBase, boss: JanusBoss, dx: float) -> void:
	var player := suite.level.player
	player.set_physics_process(false)
	player.global_position = boss.anchor() + Vector2(dx, 0.0)
	player.velocity = Vector2.ZERO


static func _until(suite: EnemySuiteBase, done: Callable, frames: int) -> bool:
	for i in frames:
		if done.call():
			return true
		await suite.physics_frames(1)
	return done.call()


static func _doing(boss: JanusBoss, step: StringName) -> bool:
	return boss._kind_of(boss.current_move()) == step and (boss.fsm.is_in(&"windup") or boss.fsm.is_in(&"act"))


static func _hit(boss: JanusBoss, part: StringName, amount: int) -> void:
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"test")
	info.ignore_invulnerability = true
	info.is_projectile = true
	(boss._parts_by_id[part] as Hurtbox).receive(info)


## 站在線內：被推回去，螺栓不露出來。站在線後：橫桿抬起來、底下走得過去、螺栓打得到，一次一根。
static func _queue(suite: EnemySuiteBase) -> void:
	var boss := await open(suite)
	suite.check(boss != null and boss.gantry != null and boss.rig != null, "the gate hall has the gatekeeper in his gantry")
	if boss == null:
		await close(suite)
		return
	_stand(suite, boss, -100.0)
	suite.check(await _until(suite, func() -> bool: return _doing(boss, &"shove"), 600), "standing inside the line gets her pushed back (%s %s)" % [boss.fsm.current, boss.current_move()])
	suite.check(boss.gantry.lift < 0.1 and not boss.is_part_open(&"bolt_low"), "the bolts stay covered meanwhile")
	for along: float in [0.1, 0.5, 0.9]:
		var on_bar := JanusGantry.BAR_PIVOT + Vector2.from_angle(boss.gantry.bar_angle()) * JanusGantry.BAR_LENGTH * 0.94 * along
		suite.check((boss._parts_by_id[JanusBoss.BAR] as Hurtbox).contains_point(boss.gantry.to_global(boss.gantry.mirror(on_bar)), 3.0), "a shot stops on the bar %.0f%% of the way out" % (along * 100.0))
	_stand(suite, boss, -170.0)
	var health := suite.level.player.health.current
	for i in 2:
		var bolt: StringName = JanusBoss.BOLTS[i]
		suite.check(await _until(suite, func() -> bool: return boss.is_part_open(bolt), 900), "waiting behind the line opens the hatch over %s" % bolt)
		suite.check(not boss.gantry.is_blocking(), "the raised bar lets her pass underneath")
		var pulled := await _until(suite, func() -> bool: return boss.gantry.lift >= 1.0 and boss.gantry.lever < -0.3, 60)
		suite.check(pulled and boss.gantry.holds_lever(), "he is the one pulling the lever (tilt %.2f, hand %s)" % [boss.gantry.lever, boss.gantry._hand_from_lever()])
		_hit(boss, bolt, 99)
		await suite.physics_frames(2)
		suite.check(boss.bolts_left == 1 - i and int(GameState.get_flag(&"ch3_janus_shield_misses", 0)) == 2 + i, "the bolt is gone and kept (%d left)" % boss.bolts_left)
		suite.check(i == 1 or not boss.is_part_open(JanusBoss.BOLTS[1]), "one bolt per pass")
	suite.check(suite.level.player.health.current == health, "the scan stops at the line, so a polite visitor is not hurt")
	suite.check(boss.phase == JanusBoss.FORGET and boss.gantry.shield_down, "without its bolts the shield falls and the next stage begins")
	await close(suite)


## 不同步各打斷一次不會卡住；同一步兩次才會。卡住時頂上的通訊器搆得到，扯掉就進第三段。
static func _forget(suite: EnemySuiteBase) -> void:
	var boss := await open(suite, {&"ch3_janus_shield_misses": 3})
	suite.check(boss.phase == JanusBoss.FORGET, "an old save with the cracked shield starts at the second stage")
	_stand(suite, boss, -150.0)
	for step: Array in [[&"call", &"comm"], [&"scan", &"scanner"], [&"scan", &"scanner"]]:
		var again: bool = boss._broken_count > 0 and boss._broken_step == step[0]
		suite.check(await _until(suite, func() -> bool: return _doing(boss, step[0]) and boss.fsm.is_in(&"windup") and boss.is_part_open(step[1]), 900), "%s can be interrupted" % step[0])
		suite.check(boss.stuck_on == &"", "he is not stuck yet")
		suite.check((boss._hesitate > 0.0) == again, "he falters only at the step that was interrupted before")
		for i in 3:
			_hit(boss, step[1], 1)
		await suite.physics_frames(3)
	suite.check(await _until(suite, func() -> bool: return boss.stuck_on == &"scan", 60), "two interruptions of the same step make him repeat it")
	var steps := boss._steps
	suite.check(steps._decks[&"arm"].collision_layer != 0 and steps._decks[&"bar"].collision_layer == 0, "stuck on the scan, only the arm can be climbed")
	var player := suite.level.player
	player.global_position = boss.gantry.comm_point() + Vector2(-boss.facing * 14.0, -20.0)  # 還在空中，沒有踩著哪一階
	PadInput.press(&"interact")
	suite.check(await _until(suite, func() -> bool: return boss.gantry.comm_gone, 180), "holding on at the top tears the comms off")
	PadInput.release(&"interact")
	suite.check(boss.phase == JanusBoss.CLOSING and GameState.has_flag(&"ch3_janus_comm_broken"), "that starts the last stage and is kept")
	var front := boss.facing
	player.set_physics_process(true)  # 前面為了站定停掉的
	await _until(suite, func() -> bool: return not player.is_on_floor(), 1200)  # 頓幀照真實時間算，無頭測試的影格跑得比較快
	await _until(suite, func() -> bool: return player.is_on_floor(), 120)
	var aside := (player.global_position.x - boss.global_position.x) * front
	suite.check(aside > 70.0, "the jerk throws her down in front of the gate, not between the viewer and the man in the clamps (%.0f)" % aside)
	await close(suite)


## 卡在叫號時沒有東西可以踩：他滑回櫃檯那一頭，從旁邊的高台跳得到門架頂；增援整場有上限。
static func _stuck_call(suite: EnemySuiteBase) -> void:
	var boss := await open(suite, {&"ch3_janus_shield_misses": 3})
	_stand(suite, boss, -260.0)
	await _until(suite, func() -> bool: return boss.is_awake() and not boss.fsm.is_in(&"intro"), 300)
	var rail: Array = boss.config["rail"]
	boss.global_position.x = boss.anchor().x + float(rail[0])
	boss._broken_step = &"call"
	boss.fsm.transition(&"stuck")
	await suite.physics_frames(60 * 5)
	suite.check(boss.stuck_on == &"call" and absf(boss.global_position.x - boss.anchor().x - float(rail[1])) < 2.0, "stuck on the call he slides back to the desk end")
	# 高台：門禁大廳第 43 欄、離地 64 像素。
	var player := suite.level.player
	var ledge := Vector2(43 * 16.0, boss.anchor().y - 64.0)
	var rise := JanusGantry.TOP - 64.0
	var gap := ledge.x - (boss.global_position.x + JanusGantry.HALF)
	var speed := player.tuning.jump_velocity
	var g := player.tuning.gravity
	var top := speed * speed / (2.0 * g)
	var air := speed / g + sqrt(maxf(0.0, 2.0 * (top - rise) / g))
	suite.check(top > rise + 8.0 and player.tuning.run_speed * air > gap + 16.0, "the jump from the ledge has room to spare (rise %.0f of %.0f, gap %.0f of %.0f)" % [rise, top, gap, player.tuning.run_speed * air])
	for i in 20:
		for ref in boss._backups:
			var enemy := ref.get_ref() as Enemy
			if enemy != null:
				enemy.queue_free()
		await suite.physics_frames(2)
		boss._call_backup()
	suite.check(boss._backups.size() == int(boss.config["backup_total"]), "only so many inspectors ever come (%d)" % boss._backups.size())
	await close(suite)


## 大鐘打三下就十二點：他去吃飯，螺栓不用等放行就打得到；整場只有一次，死掉重來也不會再有。
static func _lunch(suite: EnemySuiteBase) -> void:
	var boss := await open(suite)
	_stand(suite, boss, -170.0)
	await _until(suite, func() -> bool: return boss.is_awake() and not boss.fsm.is_in(&"intro"), 300)
	for i in JanusHall.HITS:
		var info := DamageInfo.create(1, Combat.Team.PLAYER, &"test")
		boss.hall._clock.receive(info)
		await suite.physics_frames(12)
	suite.check(await _until(suite, func() -> bool: return boss.is_resting(), 900), "at twelve he goes to lunch (%s)" % boss.fsm.current)
	await suite.physics_frames(30)
	suite.check(boss.is_part_open(&"bolt_low") and not boss.gantry.is_blocking(), "while he eats the bolts are bare and nothing stops her")
	suite.check(await _until(suite, func() -> bool: return not boss.fsm.is_in(&"lunch"), 60 * 12) and boss.gantry.powered, "after lunch he carries on")
	suite.check(bool((boss.capture_state() as Dictionary)["lunched"]) and boss.hall.clock_hits == JanusHall.HITS, "there is only one lunch, and it is kept")
	await close(suite)


## 沒人頂著夾臂就收起來、彈開、少掉這一條的進度，但不會結束；頂住三條的時間他就出來了。
static func _closing(suite: EnemySuiteBase) -> void:
	var boss := await open(suite, {&"ch3_janus_shield_misses": 3, &"ch3_janus_comm_broken": true})
	var opened: Array[StringName] = []
	var on_toggle := func(channel: StringName, active: bool) -> void:
		if active:
			opened.append(channel)
	EventBus.mechanism_toggled.connect(on_toggle)
	boss.gantry.scanner_gone = true
	_stand(suite, boss, -150.0)
	suite.check(await _until(suite, func() -> bool: return boss.closing.active, 600), "without the comms the gantry starts to close")
	await suite.physics_frames(60)
	suite.check(boss.closing.closed[0] > 0.05 and boss.straps_left == 3, "left alone the arm closes and nothing is undone")
	_stand(suite, boss, boss.global_position.x - boss.anchor().x - JanusClosing.SIDE_AT)  # 他把機器倒退到窗口前了
	suite.level.player.set_physics_process(true)
	await suite.physics_frames(4)
	PadInput.press(&"interact")
	await suite.physics_frames(20)
	suite.check(suite.level.player.carry.pose() == PlayerCarry.POSE_BRACE and suite.level.player.facing == -1, "she has both hands on the arm, pushing it outward")
	suite.check(await _until(suite, func() -> bool: return boss.closing.pushing == 1, 60 * 5) and boss.straps_left == 3, "halfway through a strap the other arm takes over")
	await suite.physics_frames(60)
	suite.check(boss.straps_left == 3 and not boss.closing.is_propping() and boss.closing.closed[1] > 0.05, "holding on at the old side does nothing any more")
	suite.check(not suite.level.player.carry.is_bracing(), "her hands are free as soon as the arm lets go")
	var follow := func() -> bool:
		if is_instance_valid(boss) and boss.closing.active:
			suite.level.player.global_position.x = boss.global_position.x + (JanusClosing.SIDE_AT if boss.closing.pushing == 1 else -JanusClosing.SIDE_AT)
		return boss.straps_left == 2
	suite.check(await _until(suite, follow, 60 * 7), "changing sides gives him time for one strap")
	suite.check(opened.is_empty() and not boss.halted, "the gate stays shut until he is out")
	var out := func() -> bool:
		if not is_instance_valid(boss) or boss.pin_pulled:
			return true
		follow.call()
		return false
	suite.check(await _until(suite, out, 60 * 16), "three straps, he climbs down and walks back to his desk")
	PadInput.release(&"interact")
	suite.check(opened.has(&"ch3_janus_down"), "the gate opens")
	await suite.physics_frames(4)
	suite.check(GameState.has_flag(&"ch3_janus_disabled"), "the hall records that the gantry stopped")
	EventBus.mechanism_toggled.disconnect(on_toggle)
	if Story.is_cinematic_active():
		Story.skip_cinematic()
	var parked := suite.level.find_children("ParkedGantry", "", true, false)[0] as Node2D
	suite.check(parked.z_index < WorldLayers.CHARACTERS_BOTTOM, "people walk past in front of the dead machine")
	var stopped_at := parked.position.x
	suite.check(await _until(suite, func() -> bool: return absf(parked.position.x - stopped_at) > 4.0, 60 * 6), "the dead machine rolls back to its place")
	await suite.physics_frames(60)
	await close(suite)


## 夾臂伸著的時候她跑到另一邊：機器轉過來，夾臂留在原地，掃描砲朝她。
static func _turning(suite: EnemySuiteBase) -> void:
	var boss := await open(suite, {&"ch3_janus_shield_misses": 3, &"ch3_janus_comm_broken": true})
	for side: float in [-1.0, 1.0, -1.0]:
		_stand(suite, boss, boss.global_position.x - boss.anchor().x + side * 90.0)
		suite.check(await _until(suite, func() -> bool: return boss.closing.active and boss.facing == int(side) and boss.gantry.arms.front.fold <= 0.0, 900), "with the arms out the machine turns to side %.0f" % side)
		await suite.physics_frames(40)
	await close(suite)


## 換階段兩段（ST-98）：叫號、寫名字、鈴一響又忘；夾臂夾住他，說完話才放開，接著照常打。
static func _beats(suite: EnemySuiteBase) -> void:
	var boss := await open(suite)
	EnemyEntrance.enabled = false
	_stand(suite, boss, -170.0)
	await _until(suite, func() -> bool: return boss.is_awake() and boss.fsm.is_in(&"idle"), 300)
	EnemyEntrance.enabled = true
	suite.check(boss._eye_point().distance_to(boss.rig.bone(&"head").global_position) > 15.0, "the light before an attack is on the machine, not on his eyes")
	Story.auto_skip = false
	for id in JanusBoss.BOLTS:
		boss._lose_part(id)
		boss._on_part_broken(id)
	suite.check(await _until(suite, func() -> bool: return boss.beat() != null and boss.gantry.sheet, 120), "he picks up the sheet before he calls anyone")
	suite.check(not Story.bubbles_showing(), "nobody talks before that")
	suite.check(await _until(suite, func() -> bool: return boss.gantry.sheet_signed, 900) and Story.bubbles_showing(), "he writes her name down while they talk")
	suite.check(await _until(suite, func() -> bool: return boss.beat() == null, 1300) and not Story.bubbles_showing(), "nobody is still talking when the fight goes on")
	suite.check(not boss.gantry.sheet and not boss.gantry.sheet_signed and boss.gantry.powered and boss._opening in [&"call", &"call_again"], "then he calls again as if nothing was written (%s, sheet %s %s, power %s)" % [boss._opening, boss.gantry.sheet, boss.gantry.sheet_signed, boss.gantry.powered])
	boss._tear_comm()
	var front := 1 if boss.facing > 0 else 0
	suite.check(await _until(suite, func() -> bool: return boss.beat() != null and boss.closing.closed[front] >= JanusClosing.GRIP_FRONT, 400), "the arms close on his chair")
	suite.check(boss.closing._clamp_at(front).y >= JanusClosing.CLAMP_Y + JanusClosing.GRIP_DROP - 0.1, "down at the seat, not on his chest")
	suite.level.player.set_physics_process(true)
	var stood: float = suite.level.player.global_position.x
	var parked := boss.global_position.x
	suite.check(await _until(suite, func() -> bool: return boss.gantry.sheet and absf(boss.global_position.x - parked) > 5.0, 900) and boss.closing.gripping, "the machine drags him along and he still reads out his slip")
	suite.check(absf(suite.level.player.global_position.x - boss.global_position.x) > 0.0 and suite.level.player.global_position.x < stood - 10.0 and not suite.level.player.gun_lowered, "she steps back with her gun up (%.1f)" % (suite.level.player.global_position.x - stood))
	suite.check(await _until(suite, func() -> bool: return boss.closing.warning >= 1.0, 1500) and not Story.bubbles_showing(), "they finish talking before the arms snap shut and the floor lights up")
	suite.check(await _until(suite, func() -> bool: return boss.beat() == null, 200) and await _until(suite, func() -> bool: return boss.closing.active, 200), "then the gate starts to close")
	await _until(suite, func() -> bool: return boss.closing._rebound <= 0.0, 60)
	suite.check(boss.closing.closed[front] < 0.1 and boss.closing.warning <= 0.0, "the arms are open again before she has to hold them (%.2f)" % boss.closing.closed[front])
	await close(suite)
	boss = await open(suite)
	EnemyEntrance.enabled = false
	_stand(suite, boss, -170.0)
	await _until(suite, func() -> bool: return boss.is_awake() and boss.fsm.is_in(&"idle"), 300)
	for id in JanusBoss.BOLTS:
		boss._lose_part(id)
		boss._on_part_broken(id)
	await _until(suite, func() -> bool: return boss.phase == 1 and boss.fsm.is_in(&"idle"), 300)
	EnemyEntrance.enabled = true
	GameState.set_flag(&"saw_beat_janus_default_2", false)
	boss._tear_comm()
	suite.check(await _until(suite, func() -> bool: return boss.closing.gripping and Story.bubbles_showing(), 400), "the arms hold him and he speaks (phase %d, beat %s, grip %s, talk %s)" % [boss.phase, boss.beat(), boss.closing.gripping, Story.bubbles_showing()])
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	if boss.beat() != null:
		boss.beat()._input(cancel)
	await suite.physics_frames(3)
	suite.check(boss.beat() == null and not Story.bubbles_showing() and not boss.closing.gripping and not suite.level.player.is_watching(), "skipping lets go of him, stops the talk and gives control back")
	Story.auto_skip = true
	EnemyEntrance.enabled = false
	await close(suite)


## 中間沒有玻璃了（NE-692）：從兩邊打進來的先打到柱子，打不到他；配重跟橫桿一上一下，橫桿斷了就掉到底盤上。
static func _chain(suite: EnemySuiteBase) -> void:
	var entrances := EnemyEntrance.enabled
	EnemyEntrance.enabled = false
	var boss := await open(suite)
	_stand(suite, boss, -170.0)
	await _until(suite, func() -> bool: return boss.is_awake() and boss.fsm.is_in(&"idle"), 300)
	var gantry := boss.gantry
	for side: float in [-1.0, 1.0]:
		for height: float in [36.0, 60.0, 90.0]:
			var from := boss.global_position + Vector2(side * 60.0, -height)
			var first: Hurtbox = null
			for step in 60:  # 子彈一路往裡面飛，先碰到誰
				var at := from - Vector2(side * step, 0.0)
				for box: Hurtbox in boss.hurtbox.parts + [boss.hurtbox]:
					if first == null and box.enabled and box.contains_point(at, 0.0):
						first = box
			suite.check(first != null and (first.part_id in JanusBoss.POSTS or first.part_id in [JanusBoss.SCANNER, JanusBoss.BAR]), "shots at him from side %.0f, %.0f up, land on the steel you can see (%s)" % [side, height, first.part_id if first != null else &"nothing"])
	var before := boss.health.current
	for i in JanusBoss.POST_HITS:
		var info := suite.hit(1, false, boss.global_position + Vector2(-60.0, -60.0))
		for box: Hurtbox in boss.hurtbox.parts:
			if box.part_id == &"post_front":
				box.receive(info)
		await suite.physics_frames(2)
	suite.check(boss.health.current == before and boss._hurry_left > 0.0, "the post takes them; after a few he gets frightened and the machine hurries")
	gantry.lift = 0.0
	gantry._move_weight(0.0)
	var high := gantry.weight_y
	gantry.lift = 1.0
	gantry._move_weight(0.0)
	suite.check(gantry.weight_y > high + 30.0, "the weight comes down as the bar goes up (%.0f > %.0f)" % [gantry.weight_y, high])
	boss._lose_part(JanusBoss.BAR)
	boss._on_part_broken(JanusBoss.BAR)
	await suite.physics_frames(60)
	suite.check(is_equal_approx(gantry.weight_y, JanusGantry.WEIGHT_REST), "with the bar gone the weight lies on the chassis (%.0f)" % gantry.weight_y)
	EnemyEntrance.enabled = entrances
	await close(suite)


static func _old_saves(suite: EnemySuiteBase) -> void:
	var boss := await open(suite, {&"ch3_janus_shield_misses": 2, &"ch3_janus_device_stability": 60})
	suite.check(boss.bolts_left == 1 and boss.phase == JanusBoss.QUEUE, "two old misses count as one bolt")
	boss.restore_state({"scanner": true, "bar": false, "glass": true})
	suite.check(boss.gantry.scanner_gone and boss.is_part_broken(&"scanner") and not boss.gantry.bar_gone, "broken parts come back broken")
	await close(suite)
	boss = await open(suite, {&"ch3_janus_device_stability": 0})
	suite.check(boss.phase == JanusBoss.CLOSING and not boss.halted, "an old save that only had the pin left resumes at the last stage")
	await close(suite)
	boss = await open(suite, {&"ch3_janus_disabled": true})
	suite.check(boss == null or boss.is_queued_for_deletion(), "once stopped he never fights again")
	suite.check(suite.level.find_children("Hall", "JanusHall", true, false).size() == 1, "the clock stays on the wall")
	suite.check(suite.level.find_children("ParkedGantry", "", true, false).size() == 1, "the dead gantry stays where it stopped")
	await close(suite)
