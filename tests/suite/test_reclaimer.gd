class_name ReclaimerSuite
extends TestSuite
## 第二章頭目「回收員」（NE-29）：資料與圖鑑、每個招式的預兆與效果（衝刺斬、瞬移射擊、電軌通電）、
## 階段轉換、擊敗流程、三種難度下的長時間運作（所有招式都會出現、不報錯）。使用空曠測試場地。

const BOSS_PATH := "res://data/enemies/reclaimer.tres"
const FLOOR_Y := 20 * 16.0
const ARENA := Rect2(8 * 16.0, 0.0, 50 * 16.0, 23 * 16.0)
const MIN_TELEGRAPH := 0.3


func run() -> void:
	_test_data()
	await _test_dash()
	await _test_blink()
	await _test_rails()
	await _test_phases_and_defeat()
	await _test_soak()
	_test_part_wear()
	await _test_broken_leg()
	await _test_crawl_ground()


func _data() -> EnemyData:
	return load(BOSS_PATH) as EnemyData


func _open() -> Level:
	var level := await start_level(NewEnemiesSuite.arena_data())
	level.player.health.setup(999, 0.0)
	level.player.global_position = Vector2(14 * 16.0, FLOOR_Y)
	return level


func _spawn_boss(level: Level, x_tile := 48.0) -> Enemy:
	var boss := level._create_enemy(_data())
	boss.position = Vector2(x_tile * 16.0, FLOOR_Y)
	boss.call(&"set_arena", ARENA)
	level._entities.add_child(boss)
	return boss


func _wait_state(boss: Enemy, state: StringName, frames_max: int) -> bool:
	for i in frames_max:
		if boss.fsm.is_in(state):
			return true
		await physics_frames(1)
	return boss.fsm.is_in(state)


func _hurt(boss: Enemy, amount: int) -> void:
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"test")
	info.ignore_invulnerability = true
	boss.hurtbox.receive(info)


func _test_data() -> void:
	var data := _data()
	check(data != null and data.validate().is_empty() and data.is_boss, "reclaimer data valid and a boss")
	check(DefeatCodex.has_card(data.contact_source_id) and DefeatCodex.has_card(data.projectile.source_id), "reclaimer contact and shot have codex cards")
	for id in [&"reclaimer_dash", &"reclaimer_rail"]:
		check(DefeatCodex.has_card(id), "codex card exists: %s" % id)
	var found := 0
	for card in DefeatCodex.get_all_cards():
		if str(card["id"]).begins_with("reclaimer_"):
			found += 1
			check(not str(card["hint"]).is_empty(), "reclaimer card has a strategy: %s" % card["id"])
	check(found == 5, "five reclaimer codex cards (got %d)" % found)
	check(data.credit_value > 0 and data.max_health > load("res://data/enemies/shield_rusher.tres").max_health, "boss is tougher than regular enemies and drops credits")
	check(data.behavior != load("res://data/enemies/warden.tres").behavior, "a different behaviour from the warden")
	# 難度公平性：任何預兆都至少 0.3 秒（第二階段與連續衝刺已經是最短的）。
	for difficulty in GameState.difficulties:
		var shortest := data.telegraph_time * 0.8 * 0.6
		check(shortest >= MIN_TELEGRAPH, "shortest reclaimer telegraph is readable on %s (%.2f)" % [difficulty.id, shortest])
		check(data.attack_cooldown * difficulty.enemy_cooldown_multiplier * 0.7 >= 0.4, "reclaimer idle gap is fair on %s" % difficulty.id)


func _test_dash() -> void:
	var level := await _open()
	var boss := _spawn_boss(level)
	await _wait_state(boss, &"idle", 120)
	check(boss.fsm.is_in(&"idle"), "intro ends and the boss idles")
	boss.fsm.transition(&"dash_windup")
	await physics_frames(2)
	check(boss.is_telegraphing(), "the dash has a telegraph")
	check(not boss.fsm.is_in(&"dash"), "the dash does not start before the telegraph ends")
	var started := await _wait_state(boss, &"dash", 120)
	check(started, "the dash starts after the telegraph")
	check(boss.contact.damage == boss.data.ability_damage and boss.contact.source_id == &"reclaimer_dash", "dash uses dash damage and source")
	var recovered := await _wait_state(boss, &"dash_recover", 120)
	check(recovered, "the dash ends in a recovery")
	check(boss.is_vulnerable() and boss.hurtbox.damage_scale > 1.0, "recovery exposes the core with bonus damage")
	check(boss.contact.damage == boss.data.contact_damage, "contact damage resets after the dash")
	var idle := await _wait_state(boss, &"idle", 180)
	check(idle and not boss.is_vulnerable() and is_equal_approx(boss.hurtbox.damage_scale, 1.0), "damage bonus ends after the recovery")
	var arena_ok := boss.global_position.x >= ARENA.position.x and boss.global_position.x <= ARENA.end.x
	check(arena_ok, "the boss stays inside the arena (x = %.0f)" % boss.global_position.x)
	await physics_frames(60)
	await end_level(level)


func _test_blink() -> void:
	var level := await _open()
	var boss := _spawn_boss(level)
	await _wait_state(boss, &"idle", 120)
	boss.fsm.transition(&"blink_out")
	await physics_frames(20)
	check(boss.is_telegraphing() and boss._alpha < 1.0, "blink: the boss fades out with a telegraph")
	var marker: float = boss._blink_x
	check(marker >= ARENA.position.x and marker <= ARENA.end.x, "the reappear marker is inside the arena")
	var aimed := await _wait_state(boss, &"blink_aim", 120)
	check(aimed and absf(boss.global_position.x - marker) < 1.0 and is_equal_approx(boss._alpha, 1.0), "the boss reappears at the marker")
	check(boss.is_telegraphing(), "reappearing starts a second telegraph (aim line)")
	var before := ProjectilePool.active_count()
	var left := await _wait_state(boss, &"idle", 120)
	check(left and ProjectilePool.active_count() > before, "the blink shot fires a fan of bullets")
	await physics_frames(60)
	await end_level(level)


func _test_rails() -> void:
	var level := await _open()
	var player := level.player
	var boss := _spawn_boss(level)
	await _wait_state(boss, &"idle", 120)
	await physics_frames(3)
	var rails: Array[ElectricRail] = boss._rails
	check(rails.size() >= 4, "the arena is covered with rails (%d)" % rails.size())
	player.global_position = Vector2(boss._rails[3].rect.get_center().x, FLOOR_Y)
	boss.fsm.transition(&"rail_windup")
	await physics_frames(2)
	check(boss.is_telegraphing(), "the rail attack has a telegraph")
	var armed := 0
	for i in 200:
		await physics_frames(1)
		armed = rails.filter(func(r: ElectricRail) -> bool: return r.state != ElectricRail.State.IDLE).size()
		if armed > 0:
			break
	boss.set_physics_process(false)  # 之後不要再出新招，只觀察這一輪電軌
	check(armed >= 1 and armed < rails.size(), "some, but never all, rails are armed (%d of %d)" % [armed, rails.size()])
	check(rails[3].state == ElectricRail.State.WARNING, "the player's own section is marked with a warning first")
	check(not rails[3].is_live(), "a rail is not live during its warning")
	# 預警期間站在上面不會受傷；通電後會。
	var health := player.health.current
	await physics_frames(int(ElectricRail.State.WARNING) * 20)
	check(player.health.current == health, "standing on a warning rail is safe")
	var live := false
	for i in 120:
		await physics_frames(1)
		if rails[3].is_live():
			live = true
			break
	check(live, "the warned rail becomes live")
	player.global_position = Vector2(rails[3].rect.get_center().x, FLOOR_Y - 1.0)
	await physics_frames(20)
	check(player.health.current < health, "a live rail hurts the player standing on it")
	# 通電結束後恢復平靜。
	# 受傷會有短暫的時間減慢（Fx.hitstop），所以用「等到熄滅」而不是固定影格數。
	for i in 900:
		if rails.all(func(r: ElectricRail) -> bool: return r.state == ElectricRail.State.IDLE):
			break
		await physics_frames(1)
	var still: Array[String] = []
	for i in rails.size():
		if rails[i].state != ElectricRail.State.IDLE:
			still.append("%d:%d" % [i, rails[i].state])
	check(still.is_empty(), "rails switch off again (still active: %s)" % [still])
	await physics_frames(60)
	await end_level(level)


func _test_phases_and_defeat() -> void:
	var level := await _open()
	var boss := _spawn_boss(level)
	await _wait_state(boss, &"idle", 120)
	check(boss._phase == 1, "starts in phase 1")
	var defeated := [0]
	var on_defeat := func() -> void: defeated[0] += 1
	EventBus.boss_defeated.connect(on_defeat)
	_hurt(boss, boss.health.max_health / 2 + 1)
	await physics_frames(3)
	check(boss._phase == 2 and boss.fsm.is_in(&"phase_shift"), "dropping below half health starts phase 2")
	check(boss.is_telegraphing(), "the phase shift has a telegraph")
	var calm := await _wait_state(boss, &"idle", 240)
	check(calm, "the boss resumes fighting after the phase shift")
	# 第二階段的衝刺會連續兩次。
	boss._dash_count = 0
	boss.fsm.transition(&"dash_recover")
	var again := await _wait_state(boss, &"dash_windup", 240)
	check(again and boss._dash_count == 1, "phase 2 chains a second dash")
	# 擊敗：通知過關、電軌清除。
	var rails: Array[ElectricRail] = boss._rails.duplicate()
	_hurt(boss, boss.health.current + 5)
	await physics_frames(int(2.0 * 60.0))
	check(defeated[0] == 1, "defeating the boss reports exactly once (%d)" % defeated[0])
	await physics_frames(10)
	check(rails.all(func(r) -> bool: return not is_instance_valid(r) or r.is_queued_for_deletion()), "the rails are removed with the boss")
	EventBus.boss_defeated.disconnect(on_defeat)
	await end_level(level)


## 長時間運作：玩家站著不動（無敵），三種難度下各跑一段，所有招式都要出現且不報錯；
## 中途打到第二階段，確認階段轉換也走得過。
func _test_soak() -> void:
	for difficulty_index in GameState.difficulties.size():
		var level := await start_level(NewEnemiesSuite.arena_data(), difficulty_index)
		level.player.health.setup(9999, 0.0)
		level.player.global_position = Vector2(20 * 16.0, FLOOR_Y)
		seed(7000 + difficulty_index)  # 招式順序有亂數；固定種子才不會偶爾 40 秒內抽不到某一招
		var boss := _spawn_boss(level, 40.0)
		var visited: Dictionary[StringName, bool] = {}
		for i in int(40.0 * 60.0):
			await physics_frames(1)
			if not is_instance_valid(boss):
				break
			visited[boss.fsm.current] = true
			if i == int(18.0 * 60.0):
				_hurt(boss, boss.health.max_health / 2 + 1)
			if level.player.global_position.distance_to(boss.global_position) < 20.0:
				level.player.global_position = Vector2(20 * 16.0, FLOOR_Y)
		var difficulty := GameState.difficulties[difficulty_index]
		for state in [&"dash", &"blink_aim", &"rail_windup", &"phase_shift", &"dash_recover"]:
			check(visited.has(state), "%s: the boss performs %s within 40s" % [difficulty.id, state])
		check(is_instance_valid(boss) and not boss.health.is_dead, "%s: the boss survives the soak test" % difficulty.id)
		await end_level(level)


## 部位累積傷害（NE-604）：只算打在那個部位的、先說快壞了再說壞了、各說一次；沒寫資料的敵人沒有這個物件。
func _test_part_wear() -> void:
	check(PartWear.for_enemy(&"no_such_enemy", 100) == null, "enemies without part data keep no wear")
	for id: String in RigLibrary.load_json(PartWear.PATH)["enemies"]:
		var boss_file := "res://data/bosses/%s.json" % id
		check(not FileAccess.file_exists(boss_file) or not RigLibrary.load_json(boss_file).has("parts"), "%s wears out in one place only, not in part_breaks.json and in its boss data" % id)
	var wear := PartWear.for_enemy(&"reclaimer", 70)
	check(wear != null, "reclaimer legs can wear out")
	if wear == null:
		return
	check(wear.take(&"chest", 60) == PartWear.Change.NONE and wear.take(&"", 60) == PartWear.Change.NONE, "hits elsewhere do not wear the legs")
	var said: Array[int] = []
	for i in 40:
		var change := wear.take(&"leg_front_lower" if i % 2 == 0 else &"foot_back", 1)
		if change != PartWear.Change.NONE:
			said.append(change)
			said.append(i + 1)
	check(said == [PartWear.Change.WORN, 11, PartWear.Change.BROKEN, 21], "legs warn at half and break once at 30%% of his health (got %s)" % [said])


func _shoot_leg(boss: Enemy, amount: int) -> void:
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"test", Vector2(1, 0))
	info.ignore_invulnerability = true
	info.bone = &"leg_front_lower"
	boss.hurtbox.receive(info)


func _break_leg(level: Level, x_tile: float) -> Enemy:
	var boss := _spawn_boss(level, x_tile)
	await _wait_state(boss, &"idle", 120)
	_shoot_leg(boss, 12)
	check(not boss.fsm.is_in(&"leg_break"), "a worn leg still carries him")
	_shoot_leg(boss, 9)
	check(boss.fsm.is_in(&"leg_break"), "twenty-one points on the legs break one")
	return boss


## 斷腿：血沒有變多、換成爬行、站著的招式不再出現；蹲著打得到、撲抓站著會中、跳起來不會中。
func _test_broken_leg() -> void:
	var level := await _open()
	level.player.health.setup(999, 1.0)
	var boss := await _break_leg(level, 24.0)
	check(boss.health.current == boss.health.max_health - 21, "breaking the leg adds no health")
	check(boss.rig.find_child("leg_front_stump", true, false) != null, "the front thigh ends in a stump")
	level.player.global_position = Vector2(14 * 16.0, FLOOR_Y)
	var seen: Dictionary[StringName, bool] = {}
	var tallest := 0.0
	var hurt := [0]
	level.player.health.damaged.connect(func(info: DamageInfo) -> void: hurt[0] += int(info.source_id == &"reclaimer_grab"))
	for i in 60 * 12:
		await physics_frames(1)
		seen[boss.fsm.current] = true
		if boss.fsm.is_in(&"crawl"):
			tallest = maxf(tallest, -boss.hurtbox.outline.bounds().position.y + boss.global_position.y)
			if hurt[0] > 0 and seen.has(&"crawl_recover"):
				break
	check(seen.has(&"crawl_windup") and seen.has(&"crawl_grab") and seen.has(&"crawl_recover"), "he crawls up and grabs (%s)" % [seen.keys()])
	for state: StringName in [&"dash", &"blink_out", &"rail_windup", &"phase_shift"]:
		check(not seen.has(state), "no %s once the leg is gone" % state)
	check(hurt[0] > 0, "standing still gets her ankle grabbed")
	check(tallest > 8.0 and tallest < 34.0, "crawling he is low enough to jump over (%.0f px)" % tallest)
	hurt[0] = 0
	var jumped := 0
	var grabbing := false
	for i in 60 * 8:
		if jumped >= 2 and boss.fsm.is_in(&"crawl_recover"):
			break
		level.player.global_position.y = minf(level.player.global_position.y, FLOOR_Y)
		if boss.fsm.is_in(&"crawl_grab"):
			jumped += int(not grabbing)
			level.player.global_position.y = FLOOR_Y - 40.0
			level.player.velocity = Vector2.ZERO
		grabbing = boss.fsm.is_in(&"crawl_grab")
		await physics_frames(1)
	check(hurt[0] == 0 and jumped > 0, "jumping clears the grab (%d grabs)" % jumped)
	await _test_lying_turn(level, boss)
	var deaths := [0]
	boss.health.died.connect(func(_info: DamageInfo) -> void: deaths[0] += 1)
	_hurt(boss, 999)
	await physics_frames(5)
	check(deaths[0] == 1 and boss.is_dying(), "he dies once from the crawl")
	await end_level(level)


## 趴著轉身：腿貼著地面橫掃過去，不會豎起來，也不會一格就換邊。
func _test_lying_turn(level: Level, boss: Enemy) -> void:
	await _wait_state(boss, &"crawl", 180)
	boss.set("_grab_wait", 99.0)
	var side := -boss.facing
	var highest := 0.0
	var swept := false
	var turned := false
	var upper := 0  # 上半身還朝著原本那一邊的格數
	var from := boss.global_position.x
	var moved := 0.0
	for i in 40:
		level.player.global_position = Vector2(boss.global_position.x + 60.0 * side, FLOOR_Y)
		await level.get_tree().process_frame
		var foot := boss.rig.bone(&"foot_back").global_position
		highest = maxf(highest, boss.global_position.y - foot.y)
		swept = swept or absf(foot.x - boss.rig.bone(&"hip").global_position.x) < 20.0
		turned = turned or boss.rig.turn.is_active()
		upper += int(boss.rig.turn.upper_width() < 0.0)
		if boss.rig.turn.upper_turning():
			moved = maxf(moved, absf(boss.global_position.x - from))
	boss.set("_grab_wait", 0.0)
	check(upper >= 4 and moved < 4.0, "lying, his chest comes round on his hands instead of flipping at once (%d frames, moved %.1f px)" % [upper, moved])
	check(turned and swept and highest < 16.0, "lying, he turns with the leg along the floor (turned %s, swept %s, foot %.0f px up)" % [turned, swept, highest])


## 台階爬得上去、落差爬得下去、她站在貨櫃上時退到看得見的地方開槍，全程不離開場地。
func _test_crawl_ground() -> void:
	var level := await start_level(load("res://tools/dev_jump/heavy_shot_level.tres") as LevelData)
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await physics_frames(3)
	level.player.health.setup(9999, 1.0)
	var floor_y := 22 * 16.0
	var step := StaticBody2D.new()
	step.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(48.0, 16.0)
	step.add_child(shape)
	step.position = Vector2(47.0 * 16.0, floor_y - 8.0)
	level.add_child(step)
	for run: Array in [["over a step", 43.0, 53.0, floor_y, true], ["down the ledge", 58.0, 70.0, 27 * 16.0, true], ["at her on the container", 24.0, 31.0, 18 * 16.0, false]]:
		var boss := level._create_enemy(_data())
		boss.position = Vector2(float(run[1]) * 16.0, floor_y)
		boss.call(&"set_arena", Rect2(16.0, 0.0, 97 * 16.0, 27 * 16.0))
		level._entities.add_child(boss)
		boss._on_limb_broken(&"legs", &"leg_front_lower", DamageInfo.create(1, Combat.Team.PLAYER, &"test"))
		var shot := false
		for i in 60 * 9:
			level.player.global_position = Vector2(float(run[2]) * 16.0, float(run[3]))
			level.player.velocity = Vector2.ZERO
			await physics_frames(1)
			shot = shot or boss.fsm.is_in(&"crawl_aim")
			if shot if not run[4] else boss.fsm.is_in(&"crawl_grab") and absf(boss.global_position.y - float(run[3])) < 4.0:
				break
		var gap := absf(boss.global_position.x - level.player.global_position.x)
		if run[4]:
			check(gap < 90.0 and absf(boss.global_position.y - float(run[3])) < 4.0, "crawl %s: he reaches her (gap %.0f at %s)" % [run[0], gap, boss.global_position])
		else:
			check(shot and boss.is_on_floor() and boss._has_line_of_sight(), "crawl %s: he backs off until he can see her and shoots, at %s" % [run[0], boss.global_position])
		boss.queue_free()
		await physics_frames(3)
	await end_level(level)
