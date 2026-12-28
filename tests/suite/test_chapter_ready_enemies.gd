class_name ChapterReadyEnemiesSuite
extends EnemySuiteBase
## 舊開發關卡的敵人放進章節之前的相容檢查（NE-470）：鎮暴員、重裝機槍手、狙擊手、擲彈兵，
## 加上兩種用資料換外觀的收帳人變體（重槍手、盾手）。
## 場地見 EnemySuiteBase：掩體牆在欄 30～31（高 7 格），地面在第 20 列。

const RUSHER := "res://data/enemies/shield_rusher.tres"
const GUNNER := "res://data/enemies/heavy_gunner.tres"
const SNIPER := "res://data/enemies/sniper.tres"
const MORTAR := "res://data/enemies/mortar.tres"
const COLLECTOR_HEAVY := "res://data/enemies/collector_heavy.tres"
const COLLECTOR_SHIELD := "res://data/enemies/collector_shield.tres"
const CALLER := "res://data/enemies/collector_caller.tres"


func run() -> void:
	check_enemy_data([RUSHER, GUNNER, SNIPER, MORTAR, COLLECTOR_HEAVY, COLLECTOR_SHIELD],
			[&"collector_heavy_contact", &"collector_shield_contact", &"rusher_charge", &"heavy_gunner_shot"])
	_test_variant_looks()
	await _test_mortar_needs_to_see()
	await _test_gunner_engaged_while_closing()
	await _test_collector_heavy_has_no_front_armor()
	await _test_charge_stops_at_live_water()
	await _test_charge_into_obstacle_dazes()
	await _test_riot_shield_is_shown()
	await _test_riot_shield_drops_flat()
	await _test_corpse_at_a_ledge()
	await _test_still_corpse_stops_updating()
	await _test_idle_enemy_skips_poses()
	check_enemy_data([CALLER], [&"collector_caller_contact"])
	await _test_caller_brings_backup()
	await _test_caller_call_breaks_out_of_sight()
	await _test_caller_call_breaks_on_stun()
	await preload("res://tests/helpers/named_watch_checks.gd").run(self)
	await check_defeatable_on_every_difficulty([COLLECTOR_HEAVY, COLLECTOR_SHIELD])


## 收帳人變體沿用原本的行為，只換外觀與數值；名稱不再寫天穹。
func _test_variant_looks() -> void:
	var heavy := load(COLLECTOR_HEAVY) as EnemyData
	var shield := load(COLLECTOR_SHIELD) as EnemyData
	check(heavy.behavior == (load(GUNNER) as EnemyData).behavior and heavy.rig_skin == "collector_brute" and heavy.rig_weapon == "minigun",
			"the collector heavy is the heavy gunner's behaviour on the collector brute's look")
	check(shield.behavior == (load(RUSHER) as EnemyData).behavior and shield.rig_skin == "ch2_escort" and shield.rig_shield,
			"the shield collector is the riot officer's behaviour on the escort's look")
	for data: EnemyData in [heavy, shield]:
		check(not data.display_name.contains("天穹"), "%s is not named after the Dome" % data.id)


## 擲彈兵要先看到玩家才開砲；看到之後幾秒內，玩家躲到掩體後牠還是會越過掩體拋過去。
func _test_mortar_needs_to_see() -> void:
	await open_level(25.0)
	var mortar := spawn(MORTAR, 40.0)
	var aimed := false
	var engaged := false
	for i in 150:
		await physics_frames(1)
		place_player(25.0)
		aimed = aimed or mortar.fsm.is_in(&"aim")
		engaged = engaged or mortar.is_engaged()
	check(not aimed, "the grenadier does not fire at a player it has never seen (behind a wall)")
	check(not engaged, "an unseen player does not put the grenadier into combat (stealth challenges)")
	# 走出掩體：看到了就開砲。
	var seen_aim := false
	for i in 150:
		await physics_frames(1)
		place_player(33.0)
		if mortar.fsm.is_in(&"aim"):
			seen_aim = true
			break
	check(seen_aim, "the grenadier fires once it sees the player")
	# 再躲回牆後：還記得，越過牆拋過去。
	var lobbed_over := false
	for i in 220:
		await physics_frames(1)
		place_player(25.0)
		if i > 40 and mortar.fsm.is_in(&"aim"):
			lobbed_over = true
			break
	check(lobbed_over, "right after seeing the player, the grenadier lobs over the cover")
	# 很久沒看到就忘了。
	await physics_frames(int(60.0 * (4.0 + 1.0)))
	var late_aim := false
	for i in 180:
		await physics_frames(1)
		place_player(25.0)
		late_aim = late_aim or mortar.fsm.is_in(&"aim")
	check(not late_aim, "after a while out of sight the grenadier stops firing at the hidden player")
	await end_level(level)


## 重裝機槍手看到玩家、正在走近時就算已經發現玩家（還在巡邏狀態裡）。
func _test_gunner_engaged_while_closing() -> void:
	await open_level(10.0)
	var gunner := spawn(GUNNER, 28.0)
	var closing_engaged := false
	for i in 60:
		await physics_frames(1)
		place_player(10.0)
		if gunner.fsm.is_in(&"patrol") and absf(gunner.velocity.x) > 1.0 and signf(gunner.velocity.x) == -1.0:
			closing_engaged = gunner.is_engaged()
			break
	check(closing_engaged, "a heavy gunner walking toward a player it has seen counts as engaged")
	await end_level(level)


## 收帳人·重槍手沒有正面裝甲；天穹的重裝機槍手有。
func _test_collector_heavy_has_no_front_armor() -> void:
	await open_level(10.0)
	var armored := spawn(GUNNER, 20.0)
	var plain := spawn(COLLECTOR_HEAVY, 40.0)
	await physics_frames(4)
	armored.facing = -1
	plain.facing = -1
	var armored_before := armored.health.current
	var plain_before := plain.health.current
	armored.hurtbox.receive(hit(1, false, armored.global_position + Vector2(-40, -20)))
	plain.hurtbox.receive(hit(1, false, plain.global_position + Vector2(-40, -20)))
	check(armored.health.current == armored_before, "the Dome heavy gunner blocks a hit from the front")
	check(plain.health.current == plain_before - 1, "the collector heavy takes a hit from the front")
	await end_level(level)


## 衝鋒到通電的積水邊就停下，不會自己衝進去。
func _test_charge_stops_at_live_water() -> void:
	await open_level(10.0)
	var rusher := spawn(RUSHER, 22.0)
	var water := RefCounted.new()
	var water_rect := Rect2(Vector2(14.0 * 16.0, FLOOR_Y - 40.0), Vector2(48.0, 40.0))
	HazardZones.register(water, water_rect)
	var charged := false
	var entered := false
	for i in 200:
		await physics_frames(1)
		place_player(10.0)
		charged = charged or rusher.fsm.is_in(&"charge")
		entered = entered or water_rect.has_point(rusher.global_position + Vector2(0, -1))
	HazardZones.unregister(water)
	check(charged, "the riot officer charges at the player")
	check(not entered, "its charge stops at the edge of electrified water")
	await end_level(level)


## 衝鋒撞上擋路的實心物（像落地的貨箱，碰撞層和牆一樣）會暈眩並放下盾。
func _test_charge_into_obstacle_dazes() -> void:
	await open_level(10.0)
	var block := StaticBody2D.new()
	block.collision_layer = Layers.WORLD
	block.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(32.0, 32.0)
	block.add_child(shape)
	block.position = Vector2(16.0 * 16.0, FLOOR_Y - 16.0)
	level._entities.add_child(block)
	# 玩家站在箱子上：看得到，衝過來就撞上箱子。
	var rusher := spawn(COLLECTOR_SHIELD, 24.0)
	var dazed := false
	for i in 240:
		await physics_frames(1)
		place_player(16.0, FLOOR_Y - 32.0)
		if rusher.fsm.is_in(&"dazed"):
			dazed = true
			break
	check(dazed, "a shield charge into a crate-sized obstacle dazes the charger")
	var before := rusher.health.current
	rusher.hurtbox.receive(hit(1, false, rusher.global_position + Vector2(rusher.facing * 30.0, -20)))
	check(rusher.health.current == before - 1, "a dazed charger can be hit from the front")
	await end_level(level)


## 鎮暴員與收帳人·盾手都拿著外觀自帶的手持盾（NE-474、NE-475）：盾面零件看得到，不畫前臂偏折板的長滑軌；暈眩時盾燈熄掉。
## 盾手的擋板只在拿盾的角色身上：同一套外觀的押運手不顯示。
func _test_riot_shield_is_shown() -> void:
	await open_level(10.0)
	var rusher := spawn(RUSHER, 22.0)
	var shield_collector := spawn(COLLECTOR_SHIELD, 40.0)
	var escort := spawn("res://data/enemies/ch2_escort.tres", 58.0)
	await physics_frames(4)
	check(escort.rig != null and escort.rig.contact_surface(&"riot_shield") == null,
			"the plain escort, which shares the collector's look, carries no shield")
	for enemy: Enemy in [rusher, shield_collector]:
		var shield := enemy.rig.contact_surface(&"riot_shield") if enemy.rig != null else null
		check(shield != null and shield.is_visible_in_tree() and bool(enemy.call(&"uses_carried_shield")),
				"%s shows its own riot shield instead of the forearm plate" % enemy.data.id)
		check(shield != null and _shield_lit(shield), "a guarding %s's shield lamps are lit" % enemy.data.id)
		enemy.fsm.transition(&"dazed")
		await physics_frames(2)
		check(shield != null and not _shield_lit(shield), "a dazed %s's shield lamps go dark" % enemy.data.id)
	await end_level(level)


## 在平台邊緣被打倒（NE-589）：骨盆在平台外的滑出去掉到下面躺平；骨盆還在平台上的留在上面，懸空的頭或腿垂到平台面以下。
func _test_corpse_at_a_ledge() -> void:
	await open_level(10.0)
	var plank := StaticBody2D.new()
	plank.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(160.0, 8.0)
	shape.shape = rect
	plank.add_child(shape)
	var floor_y := level.player.global_position.y
	plank.position = Vector2(30.0 * 16.0, floor_y - 64.0)
	level.add_child(plank)
	var right := plank.position.x + 80.0
	var top := plank.position.y - 4.0
	# 站的位置離右邊緣多遠、被往哪邊打、會不會掉下去
	for case: Array in [[24.0, 1.0, false], [-5.0, 1.0, true], [24.0, -1.0, false], [2.0, -1.0, false]]:
		var enemy := spawn("res://data/enemies/grunt.tres", 30.0)
		enemy.global_position = Vector2(right - float(case[0]), top)
		await physics_frames(3)
		var side: float = case[1]
		var info := DamageInfo.create(99999, Combat.Team.PLAYER, &"ledge_test")
		info.ignore_invulnerability = true
		info.origin = enemy.global_position - Vector2(side * 40.0, 20.0)
		enemy.health.take_damage(info)
		await physics_frames(80)
		var hip := enemy.rig.bone(&"hip").global_position
		var label := "standing %.0f px from the edge, pushed %s" % [case[0], "out" if side > 0.0 else "in"]
		if case[2]:
			check(enemy.global_position.y > floor_y - 2.0 and absf(enemy._rig_input.death_tip) < 0.05, "%s: slides off and lies flat below" % label)
		else:
			check(enemy.is_on_floor() and enemy.global_position.y < top + 2.0 and hip.x < right, "%s: stays on the platform" % label)
			for bone: StringName in [&"head", &"leg_front_lower"]:
				var joint := enemy.rig.bone(bone).global_position
				if joint.x > right + 4.0:
					var tip := joint + (Vector2.UP if bone == &"head" else Vector2.DOWN).rotated(enemy.rig.bone(bone).global_rotation) * 8.0 * signf(enemy.rig.bone(bone).global_scale.y)
					check(tip.y > joint.y + 1.0, "%s: the overhanging %s hangs down (%.1f px)" % [label, bone, tip.y - joint.y])
		enemy.queue_free()
		await physics_frames(2)
	plank.queue_free()
	await end_level(level)


## 躺平不動的敵人不再算姿勢（NE-581）：停下的那一格就是最後的姿勢，腳下的地面不見時馬上醒來往下掉。
func _test_still_corpse_stops_updating() -> void:
	await open_level(10.0)
	for id: String in ["grunt", "elite_grunt", "sniper", "slasher", "flamer", "shield_rusher", "heavy_gunner"]:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 30.0)
		await physics_frames(3)
		await _knock_down(enemy)
		var waited := 0
		while is_instance_valid(enemy) and enemy._corpse_rest._still < CorpseRest.TICKS and waited < 110:
			await physics_frames(1)
			waited += 1
		check(is_instance_valid(enemy) and waited < 110, "a beaten %s stops updating once it lies still (after %d frames)" % [id, waited])
		if not is_instance_valid(enemy):
			continue
		enemy.rig.pose_change()
		for i in 40:
			enemy._drive_rig(1.0 / 60.0)
		var missed := enemy.rig.pose_change()
		check(missed < 0.01, "the %s was already in its final pose (%.4f left)" % [id, missed])
		enemy.queue_free()
		await physics_frames(2)
	var plank := StaticBody2D.new()
	plank.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(160.0, 8.0)
	shape.shape = rect
	plank.add_child(shape)
	plank.position = Vector2(30.0 * 16.0, level.player.global_position.y - 64.0)
	level.add_child(plank)
	var enemy := spawn("res://data/enemies/grunt.tres", 30.0)
	enemy.global_position = plank.position + Vector2(0.0, -4.0)
	await physics_frames(3)
	await _knock_down(enemy)
	for i in 110:
		if not is_instance_valid(enemy) or enemy._corpse_rest._still >= CorpseRest.TICKS:
			break
		await physics_frames(1)
	check(is_instance_valid(enemy) and enemy._corpse_rest._still >= CorpseRest.TICKS, "a body on a plank comes to rest")
	if not is_instance_valid(enemy):
		await end_level(level)
		return
	var lay_at := enemy.global_position.y
	plank.free()
	await physics_frames(4)
	check(enemy._corpse_rest._still < CorpseRest.TICKS and enemy.global_position.y > lay_at, "a still body wakes and falls when the floor under it is gone")
	enemy.queue_free()
	await end_level(level)


## 沒在做事的敵人少算幾次姿勢，動作的時間一格都不少；挨打時每格都算（NE-581）。
func _test_idle_enemy_skips_poses() -> void:
	await open_level(10.0)
	for i in 4:
		var fresh := spawn("res://data/enemies/grunt.tres", 14.0)
		fresh.set_physics_process(false)
		fresh._drive_rig(1.0 / 60.0)
		check(fresh._rig_wait == 0.0, "a new enemy is posed on its first tick, whatever its turn is")
		fresh.free()
	var enemy := spawn("res://data/enemies/grunt.tres", 14.0)
	await physics_frames(20)
	enemy.set_physics_process(false)  # 自己一格一格推，敵人不會走動或開槍
	enemy._telegraph_left = 0.0
	enemy.velocity = Vector2.ZERO
	enemy.rig.animate(1.0 / 60.0, enemy._rig_input)
	var seen := await _count_waits(enemy)
	check(enemy._rig_input.action == &"" and seen.x == 4.0, "a standing enemy works out its pose every other tick (%d of 8 skipped)" % seen.x)
	check(absf(seen.y - 8.0) < 1.5, "and its movement keeps the same speed (%.1f ticks shown in 8)" % seen.y)
	enemy._stun_left = 1.0
	check((await _count_waits(enemy)).x == 0.0, "a stunned enemy is updated on every tick")
	enemy._stun_left = 0.0
	enemy.global_position.x += 3000.0
	check((await _count_waits(enemy)).x == 6.0, "an enemy outside the picture is updated on one tick in four")
	enemy.queue_free()
	await end_level(level)


## 推 8 格：x＝沒算姿勢的格數，y＝動作實際走了幾格的時間。
func _count_waits(enemy: Enemy) -> Vector2:
	var from := enemy.rig.animator._time
	var skipped := 0.0
	for i in 8:
		await physics_frames(1)
		enemy._drive_rig(1.0 / 60.0)
		skipped += 1.0 if enemy._rig_wait > 0.0 else 0.0
	return Vector2(skipped, (enemy.rig.animator._time - from) * 60.0)


func _knock_down(enemy: Enemy) -> void:
	var info := DamageInfo.create(99999, Combat.Team.PLAYER, &"rest_test")
	info.ignore_invulnerability = true
	info.origin = enemy.global_position + Vector2(40.0, -20.0)
	enemy.health.take_damage(info)
	await physics_frames(30)


## 倒下的鎮暴員：盾牌脫手，躺平停在地上，不留在手上也不沉進地板（NE-589）。
func _test_riot_shield_drops_flat() -> void:
	await open_level(10.0)
	for from_front: bool in [true, false]:
		var rusher := spawn(RUSHER, 22.0)
		await physics_frames(4)
		var before := _debris()
		var info := DamageInfo.create(99999, Combat.Team.PLAYER, &"shield_drop_test")
		info.ignore_invulnerability = true
		info.origin = rusher.global_position + Vector2(rusher.facing * (40.0 if from_front else -40.0), -20.0)
		var floor_y := rusher.global_position.y
		var shield_scale := rusher.rig.body_scale()
		rusher.health.take_damage(info)
		await physics_frames(1)  # 掉落物下一格才進場景
		var shield: RigDebris = null
		for piece: RigDebris in _debris():
			if not before.has(piece) and piece._lies_flat:
				shield = piece
		check(shield != null and rusher.rig.contact_surface(&"riot_shield") == null, "a beaten shield bearer lets go of the shield")
		if shield != null:
			var deepest := -INF
			for i in 60:
				await physics_frames(1)
				deepest = maxf(deepest, shield.global_position.y + shield._reach_down())
			check(deepest < floor_y + 1.5, "the dropped shield never sinks into the floor (%.1f px)" % (deepest - floor_y))
			check(shield._reach_down() < 8.0 * shield_scale and shield.global_position.y + shield._reach_down() > floor_y - 4.0, "the dropped shield rests flat on the floor")
		rusher.queue_free()
		await physics_frames(2)
	await end_level(level)


func _debris() -> Array:
	return level.find_children("*", "RigDebris", true, false)


func _shield_lit(shield: Node2D) -> bool:
	for child in shield.get_children():
		if child is CanvasItem and (child as CanvasItem).visible:
			return true
	return false


# ---------------------------------------------------------------------------
# 收帳人·聯絡員（NE-476）
# ---------------------------------------------------------------------------

## 等聯絡員開始講話；逾時回傳 false。玩家每格放回原位。
func _await_call(caller: Enemy, player_tile: float, frames: int) -> bool:
	for i in frames:
		await physics_frames(1)
		place_player(player_tile)
		if caller.fsm.is_in(&"call"):
			return true
	return false


## 一直看得到玩家：講完就在自己背後叫出兩名增援，之後保持距離、不再叫第二次。
func _test_caller_brings_backup() -> void:
	await open_level(10.0)
	var caller := spawn(CALLER, 22.0)
	var started := await _await_call(caller, 10.0, 120)
	check(started, "the lookout picks up the handset when it sees the player")
	check(caller.is_engaged(), "a lookout on the handset counts as having spotted the player")
	var call_frames := int(60.0 * float(caller.data.behavior_params.get("call_time", 2.0)) * GameState.difficulty.enemy_cooldown_multiplier) + 30
	var marked := false
	for i in call_frames:
		await physics_frames(1)
		place_player(10.0)
		marked = marked or not (caller.get("call_spots") as Array).is_empty()
		if int(caller.get("calls_made")) > 0:
			break
	await physics_frames(3)
	check(marked, "the arrival spots are marked on the floor before backup arrives")
	check(int(caller.get("calls_made")) == 1 and caller.call("alive_summons") == 2, "a finished call brings two reinforcements")
	var behind := true
	for node in level.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy != caller and enemy.data.id == caller.data.summon.id:
			behind = behind and enemy.global_position.x > caller.global_position.x
	check(behind, "the reinforcements arrive on the lookout's far side, away from the player")
	for i in 60 * 10:
		await physics_frames(1)
		place_player(10.0)
		if caller.fsm.is_in(&"call"):
			break
	check(not caller.fsm.is_in(&"call") and int(caller.get("calls_made")) == 1, "the lookout calls only once")
	await end_level(level)


## 講到一半玩家躲到牆後或蒸汽後：回報斷掉，沒有增援。
func _test_caller_call_breaks_out_of_sight() -> void:
	await open_level(36.0)
	var caller := spawn(CALLER, 44.0)
	check(await _await_call(caller, 36.0, 120), "the lookout starts a call (wall test)")
	for i in 20:
		await physics_frames(1)
		place_player(36.0)
	for i in 200:
		await physics_frames(1)
		place_player(25.0)
	check(int(caller.get("calls_made")) == 0 and caller.call("alive_summons") == 0, "hiding behind a wall mid-call cuts the call: no backup")
	await end_level(level)
	await open_level(10.0)
	caller = spawn(CALLER, 22.0)
	check(await _await_call(caller, 10.0, 120), "the lookout starts a call (steam test)")
	var steam := StaticBody2D.new()
	steam.collision_layer = Layers.SCREEN
	steam.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(16.0, 120.0)
	steam.add_child(shape)
	steam.position = Vector2(16.0 * 16.0, FLOOR_Y - 60.0)
	level._entities.add_child(steam)
	for i in 200:
		await physics_frames(1)
		place_player(10.0)
	check(int(caller.get("calls_made")) == 0 and caller.call("alive_summons") == 0, "steam between the lookout and the player cuts the call")
	await end_level(level)


## 講到一半被打暈：回報斷掉。
func _test_caller_call_breaks_on_stun() -> void:
	await open_level(10.0)
	var caller := spawn(CALLER, 22.0)
	check(await _await_call(caller, 10.0, 120), "the lookout starts a call (stun test)")
	caller.stun(0.6)
	for i in 160:
		await physics_frames(1)
		place_player(30.0)
	check(int(caller.get("calls_made")) == 0 and caller.call("alive_summons") == 0, "stunning the lookout mid-call cuts the call")
	await end_level(level)
