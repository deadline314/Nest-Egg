class_name ThornGuardsSuite
extends ThornSuite
## 棘叫人上樓（NE-560 第 4 步）。和 ThornSuite 分開，兩邊可以同時跑。


func run() -> void:
	await _open()
	await _test_guards()
	await end_level(_level)


## 剩一半多一點：叫兩名保全，只叫一次。他們從牆外爬上來、走下鐵梯、翻過屋脊；雷圈改成五個，保全站在圈裡一樣挨雷。
func _test_guards() -> void:
	_boss._storm_wait = 1000.0
	_boss.data.attack_cooldown = 0.2
	_boss.global_position = Vector2(37.5 * TILE, FLOOR)
	_place(20.0)
	await wait_state(_boss, &"idle", 300)
	check(_boss.phase == 0 and not _boss._call_due, "he fights alone until he has lost almost half his health")
	_boss.health.current = floori(_boss.health.max_health * 0.55) + 1
	var hit := DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot")
	_boss.hurtbox.receive(hit)
	check(_boss.phase == 1 and not _boss.fsm.is_in(&"phase_shift"), "crossing 55% does not stop the fight for a cutscene")
	var called := false
	for i in 400:
		await physics_frames(1)
		called = called or (_boss.fsm.is_in(&"windup") and _boss.current_move() == &"guards")
		if called:
			break
	check(called and _boss.alive_summons() == 0, "his next move is the call and nobody is on the roof yet")
	_boss.data.attack_cooldown = 1000.0  # 之後只看保全
	var guards: Array[Enemy] = []
	var stairs: Array[bool] = [false, false]
	var hidden: Array[bool] = [false, false]
	for i in 1500:
		await physics_frames(1)
		guards.clear()
		for ref in _boss._summons:
			if ref.get_ref() != null:
				guards.append(ref.get_ref())
		for n in guards.size():
			hidden[n] = hidden[n] or (guards[n].fsm.is_in(&"climb") and guards[n].z_index < WorldLayers.PROPS and not guards[n].hurtbox.enabled)
			stairs[n] = stairs[n] or (guards[n].fsm.is_in(&"enter") and guards[n].hurtbox.enabled and not guards[n].is_on_floor() and guards[n].global_position.y < FLOOR - 40.0)
		if guards.size() == 2 and not guards[0].call(&"is_entering") and not guards[1].call(&"is_entering"):
			break
	check(guards.size() == 2 and _boss.summoned_total() == 2, "two guards come up (%d)" % guards.size())
	if guards.size() < 2:
		return
	check(not guards[0]._uses_activation_culling() and not guards[1]._uses_activation_culling(), "they keep coming while they are off screen")  # 測試裡休眠是關著的，只能這樣確認
	check(hidden == [true, true] and stairs == [true, true], "they climb up behind the parapet and can be shot on the stairs (%s %s)" % [hidden, stairs])
	check(guards[0].global_position.x < 48.0 * TILE and absf(guards[0].global_position.y - FLOOR) < 2.0, "the first one gets past the ridge (%s)" % guards[0].global_position)
	check(guards[1].global_position.x < 53.0 * TILE and guards[1].global_position.y < FLOOR - 28.0, "the second one stays on top of the ridge (%s)" % guards[1].global_position)
	await physics_frames(40)
	check(guards[0].is_alerted() and guards[0].collision_mask == Layers.SOLID, "they arrive on alert and stand on the ground like anyone else")
	_boss.data.attack_cooldown = 0.2
	await physics_frames(200)
	check(guards[0].global_position.x < 45.0 * TILE, "the first one comes after her (%s)" % guards[0].global_position)
	check(guards[1].global_position.y < FLOOR - 28.0, "the second one keeps the ridge")
	check(_boss.summoned_total() == 2 and not _boss._call_due, "he calls only once")

	check(await _storm(20.0, false), "he calls the lightning in the second half")
	_boss.data.attack_cooldown = 1000.0
	check(_boss.storm.ring_points().size() == 5, "five rings now (%d)" % _boss.storm.ring_points().size())
	if _boss.storm.ring_points().size() < 2:
		return
	guards[0].global_position = Vector2(_boss.storm.ring_points()[1].x, FLOOR)
	for i in 200:
		if guards[0].is_dying():
			break
		guards[0].velocity = Vector2.ZERO
		guards[0].global_position.x = _boss.storm.ring_points()[1].x if _boss.storm.ring_points().size() > 1 else guards[0].global_position.x
		await physics_frames(1)
	check(guards[0].is_dying(), "a guard who stands in a ring is struck down")
	var pool := _boss.water.pools[2]
	var before := guards[1].health.current
	guards[1].velocity = Vector2.ZERO
	guards[1].global_position = Vector2(pool.global_position.x, FLOOR)
	await physics_frames(2)
	pool.go_live(1.0)
	await physics_frames(6)
	check(guards[1].health.current < before or guards[1].is_dying(), "live water shocks a guard who stands in it (%d -> %d)" % [before, guards[1].health.current])
	# 路上被打暈：掉到屋頂上，醒來接著翻過屋脊，不會留在樓梯後面。
	_boss._call_due = true
	_boss.data.attack_cooldown = 0.2
	var late: Enemy = null
	for i in 900:
		await physics_frames(1)
		if _boss.summoned_total() >= 3:
			late = _boss._summons[-1].get_ref() as Enemy
			if late != null and late.fsm.is_in(&"enter"):
				break
	_boss.data.attack_cooldown = 1000.0
	check(late != null and late.global_position.y < FLOOR - 40.0, "another guard for the check stands on the stairs")
	if late == null:
		return
	late.stun(0.5)
	for i in 900:
		await physics_frames(1)
		if not late.call(&"is_entering"):
			break
	check(not late.call(&"is_entering") and late.global_position.x < 53.0 * TILE and late.collision_mask == Layers.SOLID, "a guard knocked off the stairs still gets over the ridge (%s)" % late.global_position)
	for ref in _boss._summons:
		if ref.get_ref() != null:
			(ref.get_ref() as Node).queue_free()
	_boss.guards.stop()
