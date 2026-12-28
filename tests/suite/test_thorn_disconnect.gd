class_name ThornDisconnectSuite
extends ThornSuite
## 護欄邊停手、鑰匙與斷線箱（NE-560 第 5 步）。

const BOX := 83.0

var _ended: Array = []


func run() -> void:
	await _open()
	_boss.resolved.connect(func(outcome: StringName, reads: int) -> void: _ended.append([outcome, reads]))
	await _test_porch()
	await _test_truce()
	await _test_box()
	check(GameState.get_flag(ThornBoss.END_FLAG) == "cut_before", "how it ended is written down for the ladder")
	await _test_after()
	await end_level(_level)
	_test_gate()
	await _open()
	await _test_no_box()
	await _test_resume()
	await end_level(_level)


## 開打後樓梯間的門與檢修梯鎖上，不掛提示；退回避雨棚他就停手走回原位，兩邊都打不到，回來再繼續打。
func _test_porch() -> void:
	var door: Portal = _level._portals[&"roof_relay"]
	var ladder: Portal = _level._portals[&"roof_ladder"]
	check(door.is_open(), "the stairwell door is open before the fight")
	check(_boss.facing == 1 and _boss._rig_aim().x > 0.0, "he looks ahead at the chair, not up over his shoulder at her")
	check(not _level.hud.boss_bar.is_open(), "no health bar while she only stands on the porch")
	_place(24.0)
	await physics_frames(4)
	check(Story.was_seen(ThornBoss.OPENING), "he speaks before the fight")
	check(_level.hud.boss_bar.is_open() == _boss.is_awake(), "his health bar waits until he has finished speaking")
	check(await wait_state(_boss, &"idle", 1200), "he wakes when he has finished")
	check(not door.is_open() and not ladder.is_open(), "the door and the ladder lock when the fight starts")
	check(_level.hud.boss_bar.is_open(), "his health bar comes up when the fight starts")
	_place(3.0)
	await physics_frames(4)
	check(door.interaction_available() and not door._prompt.reach_check.call() and not door.try_use(), "the locked door shows no prompt and does not open")
	for language in ["zh", "en", "ja"]:
		check(not PortalData.DEFAULT_LOCKS.values().has(door.data.locked_text_for(language)), "it says what keeps it locked (%s)" % language)
	check(await wait_state(_boss, &"truce", 600), "he stops when she goes back under the shelter")
	var before := _boss.health.current
	_boss.hurtbox.receive(DamageInfo.create(5, Combat.Team.PLAYER, &"test_shot"))
	await physics_frames(90)
	check(_boss.health.current == before and not _boss._escorting, "she cannot shoot him from there and he does not come after her")
	check(not _level.hud.boss_bar.is_open(), "the health bar goes away while she is under the shelter")
	_place(24.0)
	await physics_frames(3)
	check(_boss.is_engaged() and not door.is_open() and _level.hud.boss_bar.is_open(), "the fight and his health bar go on when she comes back, the door stays locked")


## 過了護欄他停手、不受傷；在外面動手，他走過來把人推回裡面，不扣她的血，然後繼續打。
func _test_truce() -> void:
	_boss.data.attack_cooldown = 0.2
	_boss._storm_wait = 0.0
	_place(30.0)
	for i in 900:
		await physics_frames(1)
		if _boss._in_storm() and _boss.fsm.is_in(&"act"):
			break
	check(_boss._in_storm(), "he is calling the lightning when she runs past the rail")
	_place(64.0)
	check(await wait_state(_boss, &"truce", 60), "he stops as soon as she is past the rail")
	await physics_frames(5)
	check(not _boss.storm.is_calling() and not _boss.is_engaged(), "the storm is over and it no longer counts as fighting")
	var health := _level.player.health.current
	var moved := false
	for i in 1200:
		await physics_frames(1)
		moved = moved or not _boss.fsm.is_in(&"truce")
		if absf(_boss.global_position.x - 59.5 * TILE) < 8.0 and _boss.is_on_floor() and _boss.velocity.x == 0.0:
			break
	check(absf(_boss.global_position.x - 59.5 * TILE) < 8.0 and _boss.facing == 1 and not moved, "he comes to the rail and faces the chair (%s)" % _boss.global_position)
	var before := _boss.health.current
	_boss.hurtbox.receive(DamageInfo.create(5, Combat.Team.PLAYER, &"test_shot"))
	var blast := DamageInfo.create(5, Combat.Team.PLAYER, &"test_blast")
	blast.bypass_guard = true
	_boss.hurtbox.receive(blast)
	check(_boss.health.current == before, "nothing hurts him while he stands down")
	var pushed := false
	for i in 1500:
		await physics_frames(1)
		pushed = pushed or _boss._pushing
		if not _boss.fsm.is_in(&"truce"):
			break
	check(pushed and _level.player.global_position.x < 61.0 * TILE, "he walks her back inside the rail (%s)" % _level.player.global_position)
	check(_level.player.health.current == health, "and it does not cost her any health")
	check(_boss.is_engaged() and _boss.health.floor_health < before, "then the fight goes on and he can be hurt again")


## 打完才讀檔回來：他坐在椅子旁，燈照讀過的次數，檢修梯的門閂等著她，走過去也不會重打。
func _test_after() -> void:
	var roof := _level.data
	await end_level(_level)
	_level = await spawn_level(roof)
	_boss = _thorns()[0] as ThornBoss
	await physics_frames(6)
	check(_boss.fsm.is_in(&"released") and not _boss.is_awake() and _boss.chair.lit == 3, "loading after the fight finds him beside the chair (%s, %d lamps)" % [_boss.fsm.current, _boss.chair.lit])
	check(absf(_boss.global_position.x - 60.5 * TILE) >= 40.0 and _boss.facing == 1, "and he leaves the ladder latch free, facing the chair (%s)" % _boss.global_position)
	_place(40.0)
	await physics_frames(60)
	check(not _boss.is_awake() and (_level._portals[&"roof_relay"] as Portal).is_open(), "and the fight does not start again")


## 上屋頂：留線的人控制室決定之後就能上，轉接的人要等雨巷的安全尾聲。
func _test_gate() -> void:
	var kept := GameState.world_flags.duplicate()
	for row: Array in [[false, false, false, false], [true, false, false, true], [true, true, false, false], [true, true, true, true]]:
		GameState.set_flag(&"ch6_control_call_decided", row[0])
		GameState.set_flag(&"ali_call_relayed", row[1])
		GameState.set_flag(&"ch6_ali_rain_arrival_resolved", row[2])
		Story.outcomes.refresh_derived()
		check(GameState.has_flag(&"ch6_roof_ready") == row[3], "the way to the roof follows the call: %s" % [row])
	GameState.world_flags = kept


## 沒有鑰匙打不開；鑰匙掉了走過去就撿到；按住一段時間斷開，這一場結束。
func _test_box() -> void:
	_boss.data.attack_cooldown = 1000.0
	_boss._storm_wait = 1000.0
	var box := _boss.cut_box
	check(box.box != null and absf(box.global_position.x - BOX * TILE) < 40.0, "the box hangs outside the rail (%s)" % box.global_position)
	await _hold_at_box()
	check(_ended.is_empty() and not box.has_key and box._locked.enabled, "without the keys it stays locked")
	_boss._drop_keys()
	for i in 200:
		await physics_frames(1)
		if _boss.dropped_keys() != Vector2.INF:
			break
	var keys := _boss.dropped_keys()
	check(keys != Vector2.INF, "the keys land on the roof")
	_level.player.teleport_to(Vector2(keys.x, FLOOR))
	await physics_frames(4)
	check(box.has_key and _boss.dropped_keys() == Vector2.INF and box.box.enabled, "walking over them picks them up and unlocks the box")
	_level.player.health.setup(50, 0.1)
	await _hold_at_box()
	check(_ended.is_empty() and _level.player.health.current == 49 and box.box.enabled, "while the roof has power the box only gives her a shock")
	_boss._apply_phase(2, false)
	_boss.dark.begin()
	box.set_dead(true)
	await physics_frames(4)
	for i in 3:
		check(_ended.is_empty() and box.pulled == i, "lever %d is still up" % (i + 1))
		await _hold_at_box()
	check(_ended == [[&"cut_before", 0]], "holding the box ends the fight before anything was read (%s)" % [_ended])
	check(_boss.fsm.is_in(&"released") and not _boss.is_dying() and not _boss.is_engaged() and not _boss.is_fighting(), "he is alive and no longer fights")
	check((_level._portals[&"roof_relay"] as Portal).is_open(), "and the stairwell door opens again")
	_place(40.0)
	var health := _level.player.health.current
	_boss.data.attack_cooldown = 0.1
	await physics_frames(240)
	check(_boss.fsm.is_in(&"released") and _level.player.health.current == health and _ended.size() == 1, "coming back inside does not start it again")


func _hold_at_box() -> void:
	_level.player.teleport_to(Vector2(_boss.cut_box.global_position.x, FLOOR))
	await physics_frames(6)
	PadInput.press(&"interact")
	await physics_frames(125)
	PadInput.release(&"interact")
	await physics_frames(2)


## 找不到箱子：記下來，這一場照打。
func _test_no_box() -> void:
	var lost := ThornDisconnect.new()
	_boss.add_child(lost)
	check(not lost.setup(_boss, {"box_prop": "test_missing_box"}) and lost.box == null, "a missing box is reported and the fight goes on")
	await physics_frames(2)
	lost.queue_free()


## 存檔接回打到一半的這一場：從頭打。
func _test_resume() -> void:
	_boss.restore_lost_health(60)
	await physics_frames(2)
	check(_boss.health.current == _boss.health.max_health and _boss.phase == 0, "a saved fight starts over")
