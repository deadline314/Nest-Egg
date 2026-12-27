class_name HitReactionSuite
extends EnemySuiteBase
## 敵人受擊方向反應與依力道的死亡倒法（NE-103）也在這裡：正面／背面中彈身體往不同方向、倒法依方向與力道、屍體上限、脫落零件物件池。
## 機械類與觸手生物的受擊反應、損傷狀態、斷肢（NE-105）也在這裡。
## 部位受擊框與弱點（NE-104）也在這裡：頭的傷害倍率、同一發只算一次、判定跟著姿勢、爆炸與近戰不分部位、壞資料的容錯。
## 敵人受擊分層與命中頓幀（NE-102）：輕擊只閃白、累積畏縮、重擊硬直、出招中的霸體、反應後的保護時間、
## 頭目幾乎不畏縮、局部頓幀只凍結指定節點且重疊取最長。

const ELITE_PATH := "res://data/enemies/elite_grunt.tres"
const WARDEN_PATH := "res://data/enemies/warden.tres"
const RECLAIMER_PATH := "res://data/enemies/reclaimer.tres"
const KNOCKBACK := 40.0


func run() -> void:
	preload("res://tests/helpers/character_lighting_checks.gd").debris(self)
	_test_impact_values()
	_test_data()
	await _test_light_hits()
	await _test_reduced_rig_flashes()
	await _test_accumulated_flinch()
	await _test_heavy_hit_staggers()
	await _test_armor_states()
	await _test_no_lock_after_reaction()
	await _test_boss_is_hard_to_move()
	await _test_local_freeze()
	await _test_hurt_direction()
	await _test_hurt_follows_the_blade()
	await _test_player_hurt_direction()
	await _test_death_direction_and_force()
	_test_fall_follows_the_shot()
	_test_every_body_lies_down()
	_test_body_outlines_match_the_art()
	_test_shared_fall_bounces_once_and_varies()
	await _test_player_death_direction_and_force()
	await _test_player_death_on_ledge()
	await _test_corpse_cap()
	await _test_debris_pool()
	await _test_armor_still_flies_off()
	await _test_player_clothing_does_not_fly_off()
	_test_hurt_part_data()
	await _test_head_and_body_shots()
	await _test_every_head_can_be_hit()
	await _test_parts_follow_the_pose()
	await _test_explosion_hits_once()
	await _test_bad_part_data()
	_test_machine_reaction_data()
	await _test_machine_kick_and_stall()
	await _test_damage_stages()
	await _test_tentacle_wave_and_sever()


## 一發步槍彈等級的輕擊（傷害 1、擊退 40）。
func _light() -> DamageInfo:
	var info := hit(1)
	info.knockback = Vector2(KNOCKBACK, 0.0)
	return info


func _heavy(impact: float) -> DamageInfo:
	var info := hit(1)
	info.impact = impact
	return info


## 生成一隻生命很多的步兵（不會因為血量低進入終結狀態），並複製資料讓測試可以改。
func _spawn_trooper() -> Enemy:
	var enemy := spawn(GRUNT_PATH, 60.0)
	enemy.data = enemy.data.duplicate()
	enemy.health.setup(999, 0.0)
	return enemy


func _test_impact_values() -> void:
	var plain := DamageInfo.create(1, Combat.Team.PLAYER, &"t")
	check(is_equal_approx(plain.get_impact(), 1.0), "impact without knockback equals the damage")
	var rifle := DamageInfo.create(1, Combat.Team.PLAYER, &"t", Vector2(40, 0))
	check(is_equal_approx(rifle.get_impact(), 1.4), "impact adds knockback / 100 (%.2f)" % rifle.get_impact())
	var melee := DamageInfo.create(1, Combat.Team.PLAYER, &"t")
	melee.impact = 6.0
	check(is_equal_approx(melee.get_impact(), 6.0), "an explicit impact overrides the derived one")


func _test_data() -> void:
	for path: String in [GRUNT_PATH, ELITE_PATH, WARDEN_PATH, RECLAIMER_PATH]:
		var data := load(path) as EnemyData
		check(data.poise > 0.0 and data.flinch_time > 0.0 and data.stagger_time > data.flinch_time, "%s has sane reaction data" % data.id)
	check((load(WARDEN_PATH) as EnemyData).poise >= 50.0 and (load(RECLAIMER_PATH) as EnemyData).poise >= 50.0, "bosses barely flinch")
	check((load(ELITE_PATH) as EnemyData).poise > (load(GRUNT_PATH) as EnemyData).poise, "elite troopers are tougher than troopers")
	var armor := (load(GRUNT_PATH) as EnemyData).armor_states
	check(armor.has("leap") and armor.has("charge") and not armor.has("patrol") and not armor.has("aim") and not armor.has("windup"), "attack states carry armor; patrol, aim and wind-ups do not")


func _test_light_hits() -> void:
	await open_level(10.0)
	var enemy := _spawn_trooper()
	enemy.hurtbox.receive(_light())
	await physics_frames(1)
	check(enemy._flinch_left <= 0.0 and not enemy.is_stunned(), "one light hit neither flinches nor staggers")
	check(enemy.fsm.current == &"patrol" or enemy.fsm.current == &"aim", "a light hit does not change the current action (%s)" % enemy.fsm.current)
	await end_level(level)


func _test_accumulated_flinch() -> void:
	await open_level(10.0)
	var enemy := _spawn_trooper()
	for i in 2:
		enemy.hurtbox.receive(_light())
	check(enemy._flinch_left <= 0.0, "two light hits are still just light")
	enemy.hurtbox.receive(_light())
	check(enemy._flinch_left > 0.0 and not enemy.is_stunned(), "enough light hits make it flinch without a full stagger")
	check(Fx._frozen.has(enemy), "a flinch freezes the target for a moment")
	# 畏縮期間動作暫停，結束後回來。
	var held := enemy.fsm.time_in_state
	await physics_frames(3)
	check(is_equal_approx(enemy.fsm.time_in_state, held), "the current action's timer is paused during the flinch")
	for i in int(ceil(enemy.data.flinch_time * 60.0)) + 12:
		await physics_frames(1)
	check(enemy._flinch_left <= 0.0 and not enemy.is_stunned(), "the flinch ends by itself without a stun")
	await end_level(level)


func _test_heavy_hit_staggers() -> void:
	await open_level(10.0)
	var enemy := _spawn_trooper()
	enemy.hurtbox.receive(_heavy(6.0))
	check(enemy.is_stunned(), "a single heavy hit (melee, reflected shot, blast) staggers a trooper")
	check(is_equal_approx(enemy._stun_left, enemy.data.stagger_time), "the stagger lasts the data's stagger_time (%.2f)" % enemy._stun_left)
	await end_level(level)


func _test_armor_states() -> void:
	await open_level(10.0)
	var enemy := _spawn_trooper()
	enemy.data.armor_states = PackedStringArray([String(enemy.fsm.current)])
	for i in 6:
		enemy.hurtbox.receive(_light())
	check(enemy._flinch_left <= 0.0 and not enemy.is_stunned(), "light hits cannot interrupt an armored (attacking) state")
	enemy.hurtbox.receive(_heavy(enemy.data.poise * Enemy.STAGGER_RATIO + 0.5))
	check(not enemy.is_stunned(), "a normal heavy hit still cannot stagger an armored state")
	enemy.hurtbox.receive(_heavy(enemy.data.poise * Enemy.BREAK_RATIO + 0.5))
	check(enemy.is_stunned(), "only a break-level hit staggers an armored state")
	await end_level(level)


## 畏縮後的保護時間：連續射擊不會把敵人鎖在畏縮裡。
func _test_no_lock_after_reaction() -> void:
	await open_level(10.0)
	var enemy := _spawn_trooper()
	for i in 3:
		enemy.hurtbox.receive(_light())
	check(enemy._flinch_left > 0.0, "setup: the trooper flinched")
	enemy._flinch_left = 0.0
	for i in 8:
		enemy.hurtbox.receive(_light())
	check(enemy._flinch_left <= 0.0, "right after a reaction, more light hits do not flinch it again (no lock)")
	await end_level(level)


func _test_boss_is_hard_to_move() -> void:
	await open_level(10.0)
	var boss := spawn(WARDEN_PATH, 60.0)
	boss.health.setup(9999, 0.0)
	for i in 6:
		boss.hurtbox.receive(_light())
	boss.hurtbox.receive(_heavy(6.0))
	check(boss._flinch_left <= 0.0 and not boss.is_stunned(), "the boss shrugs off light hits and a melee-strength hit")
	await end_level(level)


func _test_local_freeze() -> void:
	var a := Node.new()
	var b := Node.new()
	Fx.freeze([a, null], 0.2)
	check(a.process_mode == Node.PROCESS_MODE_DISABLED and b.process_mode == Node.PROCESS_MODE_INHERIT, "only the listed nodes freeze, a null entry is ignored")
	Fx.freeze([a], 0.02)
	await physics_frames(6)
	check(a.process_mode == Node.PROCESS_MODE_DISABLED, "overlapping freezes keep the longer one instead of adding or shortening")
	for i in 30:
		await physics_frames(1)
	check(a.process_mode == Node.PROCESS_MODE_INHERIT and not Fx._frozen.has(a), "the node is released afterwards with its original mode")
	var c := Node.new()
	Fx.freeze([c], 0.05)
	c.free()
	await physics_frames(10)
	check(not Fx._frozen.has(c), "a node freed during a freeze is dropped safely")
	a.free()
	b.free()


## 還沒走動的步兵：面向左、不偵測、不移動，讓方向測試穩定。
func _spawn_still_trooper(x_tile: float) -> Enemy:
	var enemy := _spawn_trooper_at(x_tile)
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.facing = -1
	return enemy


func _spawn_trooper_at(x_tile: float) -> Enemy:
	var enemy := spawn(GRUNT_PATH, x_tile)
	enemy.data = enemy.data.duplicate()
	enemy.health.setup(999, 0.0)
	return enemy


## 敵人面向左時，往右的受力＝從正面來。
func _push(info: DamageInfo, to_right: bool) -> DamageInfo:
	info.knockback = Vector2(40.0 if to_right else -40.0, 0.0)
	return info


func _rim(rig: CharacterRig) -> Vector3:
	var value: Variant = rig._light_material.get_shader_parameter("hit_rim")
	return value if value is Vector3 else Vector3.ZERO


func _test_reduced_rig_flashes() -> void:
	await open_level(10.0)
	var player := level.player
	var prior_reduced := Settings.get_reduce_flashes()
	for reduced: bool in [false, true]:
		Settings.set_reduce_flashes(reduced)
		var light := _spawn_trooper()
		var heavy := _spawn_trooper()
		player.health.setup(6, 0.0)
		light.hurtbox.receive(_light())
		heavy.hurtbox.receive(_heavy(6.0))
		player.hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, &"rig_flash", Vector2(-80.0, 0.0)))
		var boost := LightKit.HIT_RIM * (Settings.REDUCED_FLASH_SCALE if reduced else 1.0)
		check(is_equal_approx(_rim(light.rig).z, boost * 0.5), "light enemy rig flash respects the setting (%s)" % reduced)
		check(is_equal_approx(_rim(heavy.rig).z, boost), "heavy enemy rig flash respects the setting (%s)" % reduced)
		check(is_equal_approx(_rim(player._visual.rig).z, boost), "player rig flash respects the setting (%s)" % reduced)
		check(_rim(player._visual.rig).x > 0.9 and heavy.rig._skeleton.modulate == Color.WHITE and player._visual.rig._skeleton.modulate == Color.WHITE, "a hit lights only the edge it came from, never the whole body (%s)" % reduced)
		check(heavy.is_stunned() and player.health.current == 5, "reducing rig flashes preserves the actual hit reactions (%s)" % reduced)
		# 命中停頓時身體不動，閃白照樣兩格就熄，不會停在最亮的那一格。
		await physics_frames(3)
		check(_rim(heavy.rig) == Vector3.ZERO, "the flash is over after two frames even while the hit is held (%s)" % reduced)
		# 命中的火花退到子彈來的那一側、不高過肩膀，不蓋住臉；打中頭時留在頭的高度。
		var face := heavy.global_position - Vector2(0.0, heavy.data.body_size.y * 0.9)
		var shot := heavy.spark_point(face, Vector2.RIGHT, false)
		check(shot.x < face.x and shot.y == face.y, "hit sparks start where the bullet touched him, on the shooter's side (%s)" % reduced)
		# 高速的子彈：命中點是牠真的碰到身體的地方，火花就在旁邊，不飄在空中。
		var from := heavy.global_position - Vector2(200.0, heavy.data.body_size.y * 0.6)
		var entered := heavy.hurtbox.outline.enter(from, Vector2(400.0, 0.0))
		var touch := from + Vector2(400.0 * entered, 0.0)
		check(entered >= 0.0 and touch.distance_to(heavy.spark_point(touch, Vector2.RIGHT, false)) <= Enemy.SPARK_CLEAR + 0.01 and absf(touch.x - face.x) < heavy.data.body_size.x,
				"sparks of a fast bullet stay on the body (%s): %s" % [reduced, touch - face])
		var head_shot := heavy.spark_point(face, Vector2.LEFT, true)
		check(head_shot.x > face.x and head_shot.y == face.y, "head hit sparks only move away from the face (%s)" % reduced)
		# Queued hitstop expires on wall time, while the rig only ticks on active physics frames.
		var tree := runner.get_tree()
		await tree.process_frame
		var actors: Array[Node] = [light, heavy, player]
		var deadline := Time.get_ticks_msec() + 2000
		while actors.any(Fx.is_frozen) and Time.get_ticks_msec() < deadline:
			await tree.process_frame
		check(not actors.any(Fx.is_frozen), "rig owners resume after hitstop (%s)" % reduced)
		await physics_frames(20)
		check(light.rig._skeleton.modulate.is_equal_approx(Color.WHITE), "light enemy flash returns to its base tint (%s)" % reduced)
		check(heavy.rig._skeleton.modulate.is_equal_approx(Color.WHITE), "heavy enemy flash returns to its base tint (%s)" % reduced)
		check(player._visual.rig._skeleton.modulate.is_equal_approx(Color.WHITE), "player flash returns to its base tint (%s)" % reduced)
	Settings.set_reduce_flashes(prior_reduced)
	await end_level(level)


func _test_hurt_direction() -> void:
	await open_level(10.0)
	var front := _spin_still(60.0)
	var back := _spin_still(66.0)
	front.hurtbox.receive(_push(hit(1), true))
	back.hurtbox.receive(_push(hit(1), false))
	check(front._rig_input.hurt_dir > 0.0 and back._rig_input.hurt_dir < 0.0, "a hit from the front and a hit from behind give opposite hurt directions")
	# 停頓中的姿勢跟著畫面影格走（NE-598）；電腦忙的時候幾個物理格會擠在同一個畫面影格裡，所以等到分得出前後為止。
	var chest_front := 0.0
	var chest_back := 0.0
	for i in 12:
		await frames(1)
		chest_front = front.rig.bone(&"chest").rotation
		chest_back = back.rig.bone(&"chest").rotation
		if chest_front < chest_back - 0.03:
			break
	check(chest_front < chest_back - 0.03, "hit from the front leans the chest back, from behind leans it forward (%.2f vs %.2f)" % [chest_front, chest_back])
	await end_level(level)


func _test_player_hurt_direction() -> void:
	await open_level(10.0)
	var player := level.player
	AimInput.set_virtual_gamepad(player, true)
	for facing: int in [-1, 1]:
		AimInput.restore_direction(Vector2(facing, 0.0))
		await physics_frames(2)
		for side: int in [1, -1]:
			player.health.setup(6, 0.0)
			var incoming := facing * side
			var info := DamageInfo.create(1, Combat.Team.ENEMY, &"hurt_direction", Vector2(-40.0 * incoming, 0.0))
			info.origin = player.global_position + Vector2(24.0 * incoming, -22.0)
			player.hurtbox.receive(info)
			var context := "player facing %d hit from relative side %d" % [facing, side]
			check(player.facing == facing and player.health.current == 5 and player._visual._input.hurt_dir == float(side), context)
			# A hit can queue a wall-clock stop across several physics ticks.
			for frame in 120:
				if not player._visual._input.hurt:
					break
				await physics_frames(1)
			check(not player._visual._input.hurt and player._visual.rig.animator._hurt_dir == float(side),
					context + " reaches the animator")
	AimInput.set_virtual_gamepad(player, false)
	AimInput.restore_direction(Vector2.RIGHT)
	await end_level(level)


func _spin_still(x_tile: float) -> Enemy:
	var enemy := _spawn_still_trooper(x_tile)
	return enemy


func _kill_with(enemy: Enemy, to_right: bool, impact: float) -> void:
	var info := _push(hit(999), to_right)
	info.impact = impact
	enemy.hurtbox.receive(info)


func _test_death_direction_and_force() -> void:
	await open_level(10.0)
	var front := _spawn_still_trooper(60.0)
	var back := _spawn_still_trooper(66.0)
	# 每具身體倒下的快慢差到 7%：兩個人都用不快不慢的那一種，第 40 格才比得準。
	front.rig.animator._death_seed = 0.0
	back.rig.animator._death_seed = 0.0
	_kill_with(front, true, 1.0)
	_kill_with(back, false, 1.0)
	check(front._rig_input.death_dir > 0.0 and back._rig_input.death_dir < 0.0, "the last hit's direction is passed to the death animation")
	for i in 40:
		await physics_frames(1)
	var hip_front := front.rig.bone(&"hip").rotation
	var hip_back := back.rig.bone(&"hip").rotation
	check(hip_front < -0.5 and hip_back > 0.5, "shot from the front falls backwards, shot from behind falls forwards (%.2f / %.2f)" % [hip_front, hip_back])
	var light := _spawn_still_trooper(72.0)
	var heavy := _spawn_still_trooper(78.0)
	_kill_with(light, true, 1.0)
	_kill_with(heavy, true, 7.0)
	check(is_equal_approx(light._rig_input.death_force, 0.0) and is_equal_approx(heavy._rig_input.death_force, 1.0), "a heavy final blow has full death force, a light one none")
	check(heavy.velocity.x > light.velocity.x and heavy.velocity.y < light.velocity.y, "a heavy kill is pushed further and hops up")
	var blasted := _spawn_still_trooper(84.0)
	var melee_kill := _spawn_still_trooper(90.0)
	var blast_info := hit(999)
	blast_info.impact = 7.0
	blast_info.knockback = Vector2(180.0, -260.0)
	var melee_info := hit(999)
	melee_info.impact = 7.0
	melee_info.knockback = Vector2(180.0, -60.0)
	blasted.hurtbox.receive(blast_info)
	melee_kill.hurtbox.receive(melee_info)
	check(blasted.velocity.y < melee_kill.velocity.y - 20.0, "an explosion throws the victim higher than a melee blow does")
	for i in 14:
		Fx.thaw_all()  # 頓幀看真實時間，機器忙時會讓兩隻凍住的影格數不同，每格解凍才與機器速度無關
		await physics_frames(1)
	check(absf(heavy.rig.bone(&"hip").rotation) > absf(light.rig.bone(&"hip").rotation) + 0.05, "a heavy kill falls faster and further than a light one")
	await end_level(level)


func _test_corpse_cap() -> void:
	await open_level(10.0)
	var group: Array[Enemy] = []
	for i in Enemy.MAX_CORPSES + 5:
		group.append(_spawn_still_trooper(40.0 + i * 3.0))
	for enemy in group:
		_kill_with(enemy, true, 1.0)
	check(Enemy._corpses.size() <= Enemy.MAX_CORPSES, "at most %d corpses are tracked (%d)" % [Enemy.MAX_CORPSES, Enemy._corpses.size()])
	# 淡出靠時間計時，機器忙的時候會慢一點：等到條件成立（最多兩秒）而不是固定等幾格。
	var standing := 0
	for i in 120:
		await physics_frames(1)
		standing = 0
		for enemy in group:
			if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
				standing += 1
		if standing <= Enemy.MAX_CORPSES:
			break
	check(standing <= Enemy.MAX_CORPSES, "the oldest corpses fade out quickly once the cap is passed (%d left)" % standing)
	await end_level(level)


func _test_debris_pool() -> void:
	await open_level(10.0)
	var made: Array[RigDebris] = []
	for i in RigDebris.MAX_ACTIVE + 6:
		var debris := RigDebris.spawn(null, Transform2D.IDENTITY, Vector2.ZERO, Vector2.ZERO)
		if debris != null:
			made.append(debris)
	check(made.size() == RigDebris.MAX_ACTIVE, "no more than %d debris pieces are active at once (%d)" % [RigDebris.MAX_ACTIVE, made.size()])
	check(RigDebris.spawn(null, Transform2D.IDENTITY, Vector2.ZERO, Vector2.ZERO) == null, "a full pool refuses more debris instead of creating nodes")
	for debris in made:
		debris.cancel()
		debris.free()
	var first := RigDebris.spawn(null, Transform2D.IDENTITY, Vector2.ZERO, Vector2.ZERO)
	check(first != null, "after pieces are released new ones can be taken again")
	level.add_child(first)
	first._recycle()
	await physics_frames(2)
	var again := RigDebris.spawn(null, Transform2D.IDENTITY, Vector2.ZERO, Vector2.ZERO)
	check(again == first and first.get_parent() == null, "a finished piece leaves the tree and is reused")
	again.cancel()
	again.free()
	await end_level(level)


## 裝甲片仍然會飛出去（改用物件池之後）。
func _test_armor_still_flies_off() -> void:
	await open_level(10.0)
	var enemy := _spawn_still_trooper(60.0)
	enemy.health.setup(10, 0.0)
	enemy.data.finish_health_ratio = 0.0
	for i in 6:
		enemy.hurtbox.receive(hit(1))
	await physics_frames(3)
	check(level.find_children("*", "RigDebris", true, false).size() > 0, "lost armor still flies off as debris")
	await end_level(level)


const HEAD_ENEMIES := ["grunt", "elite_grunt", "sniper", "stalker", "slasher", "flamer", "shield_rusher", "heavy_gunner"]


const FALL_CAUSES: Array[StringName] = [&"", &"leg", &"head", &"above", &"below"]


## (方向, 力道, FALL_CAUSES 第幾個)。
func _fall_cases() -> Array[Vector3]:
	var cases: Array[Vector3] = [Vector3(1, 1, 0), Vector3(-1, 1, 0)]
	for cause in FALL_CAUSES.size():
		cases.append_array([Vector3(1, 0, cause), Vector3(-1, 0, cause)])
	return cases


## 打中哪裡、從哪個角度來，決定怎麼倒。
func _test_fall_follows_the_shot() -> void:
	var shot := func(push: Vector2, bone: StringName) -> StringName:
		var info := hit(1)
		info.knockback = push
		info.bone = bone
		return RigInput.cause_of(info)
	check(shot.call(Vector2(40, 5), &"leg_front_lower") == &"leg", "a shot in the shin sweeps the legs")
	check(shot.call(Vector2(-40, 0), &"head") == &"head", "a shot in the head drops him on the spot")
	check(shot.call(Vector2(20, 35), &"head") == &"above", "a steep shot from above presses him down wherever it lands")
	check(shot.call(Vector2(20, -35), &"chest") == &"below", "a steep shot from below lifts him")
	check(shot.call(Vector2(40, 0), &"chest") == &"" and RigInput.cause_of(null) == &"", "a level shot in the body falls as before")
	var ends := {}
	for cause in FALL_CAUSES:
		var rig := CharacterRig.new()
		runner.add_child(rig)
		var input := RigInput.new()
		input.on_floor = true
		if rig.setup("trooper"):
			# 每具身體倒法略有不同，要拿同一具來比；1.55 是各種倒法最像的那一具（最小差 0.67）。
			rig.animator._death_seed = 1.55
			rig.animate(1.0 / 60.0, input)
			input.dead = true
			input.death_cause = cause
			for i in 18:
				rig.animate(1.0 / 60.0, input)
			ends[cause] = Vector3(rig.bone(&"hip").rotation, rig.bone(&"leg_front_lower").rotation, rig.bone(&"arm_front_upper").rotation)
		rig.free()
	for a in FALL_CAUSES:
		for b in FALL_CAUSES:
			if String(a) < String(b):
				check((ends[a] as Vector3).distance_to(ends[b]) > 0.4, "halfway down, a fall from '%s' looks different from '%s'" % [a, b])


## 每個人形敵人被打倒後都要躺平（頭和骨盆貼近地面），倒下途中身體不能一格跳一大段。
func _test_every_body_lies_down() -> void:
	var skins := {}
	for file in DirAccess.get_files_at("res://data/enemies"):
		var data := load("res://data/enemies/" + file.trim_suffix(".remap")) as EnemyData
		if data != null and not data.rig_skin.is_empty():
			skins[data.rig_skin] = true
	check(skins.size() > 10, "the humanoid enemies are found (%d)" % skins.size())
	for skin: String in skins:
		for case: Vector3 in _fall_cases():
			var from_front := case.x > 0.0
			var rig := CharacterRig.new()
			runner.add_child(rig)
			var input := RigInput.new()
			input.on_floor = true
			input.aim_dir = Vector2.RIGHT
			if rig.setup(skin):
				rig.animate(1.0 / 60.0, input)
				rig.set_armor_ratio(0.0, false)  # 被打倒時護甲已經碎了
				input.dead = true
				input.death_dir = case.x
				input.death_force = case.y
				input.death_cause = FALL_CAUSES[int(case.z)]
				var previous := rig.bone(&"hip").global_position.y
				var jump := 0.0
				for i in 90:
					rig.animate(1.0 / 60.0, input)
					var now := rig.bone(&"hip").global_position.y
					jump = maxf(jump, absf(now - previous))
					previous = now
				var side := "%s %s" % ["front" if from_front else "back", FALL_CAUSES[int(case.z)]]
				check(-previous < 13.0 and -rig.bone(&"head").global_position.y < 13.0, "%s lies flat after a hit from the %s (hip %.0f, head %.0f px up)" % [skin, side, -previous, -rig.bone(&"head").global_position.y])
				var animator := rig.animator as HumanoidAnimator
				if animator._death_is_shared():
					_check_body_touches_ground(animator, "%s hit from the %s" % [skin, side])
					animator._death_seed = PI * 0.5  # 個體差異裡倒得最慢的一具
					var fall := animator.fall_time()
					var fade_from := Enemy.corpse_time(fall)
					check(fade_from >= fall and fade_from + Enemy.CORPSE_FADE <= Enemy.CORPSE_GONE + 0.001, "%s fades only after it lies flat and is gone in time (falls %.2f s, fades from %.2f s)" % [skin, fall, fade_from])
				check(jump < 6.0, "%s falls without a jump after a hit from the %s (%.1f px in one frame)" % [skin, side, jump])
			rig.free()


## 躺定後頭、胸口或肚子、腳尖都碰到地面（NE-589）：差距不超過 1 像素，任何地方都不陷下去。肚子厚的人膝蓋可以離地，
## 骨盆最多離地 2.5；臉朝下時大腿與骨盆接近一直線，不能為了讓每個部位都著地而折成跪趴。
func _check_body_touches_ground(animator: HumanoidAnimator, who: String) -> void:
	var drape := animator._drape
	check(drape != null, "%s has body outlines" % who)
	if drape == null:
		return
	check(drape.lowest(animator._global_pos, animator._global_angle) <= 1.0, "%s does not sink into the ground (%.1f px)" % [who, drape.lowest(animator._global_pos, animator._global_angle)])
	var gap := func(bones: Array) -> float: return -drape._lowest_of(bones, animator._global_pos, animator._global_angle)
	var regions := {"head": [[&"head"], 1.0], "chest or belly": [[&"chest", &"hip"], 1.0], "hip": [[&"hip"], 2.5], "front foot": [[&"foot_front"], 1.0], "back foot": [[&"foot_back"], 1.0]}
	for region: String in regions:
		var up: float = gap.call(regions[region][0])
		check(up <= float(regions[region][1]), "%s rests the %s on the ground (%.1f px up)" % [who, region, up])
	if float(animator._global_angle[&"hip"]) > 0.0:
		for thigh: StringName in [&"leg_front_upper", &"leg_back_upper"]:
			var bend := absf(rad_to_deg(animator._rig.bone(thigh).rotation))
			check(bend <= 10.0, "%s lies face down with a straight hip (%s bends %.0f degrees)" % [who, thigh, bend])


## 輪廓資料要跟零件圖對得上：重切過零件圖卻沒重算輪廓時，這裡會說是哪一張。
func _test_body_outlines_match_the_art() -> void:
	var outlines := RigLibrary.load_json(CorpseDrape.OUTLINES)
	for skin: String in outlines:
		if skin == "description":
			continue
		var textures: Dictionary = RigLibrary.character(skin).get("textures", {})
		for part: String in outlines[skin]:
			var now := RigLibrary.vec2((textures.get(part, {}) as Dictionary).get("size"))
			check(now == RigLibrary.vec2((outlines[skin][part] as Dictionary)["size"]), "%s/%s has a current outline (run tools/art/build_body_outlines.py)" % [skin, part])


## 共用倒法：落地後只彈一次、彈完停住；兩個人不會倒得一模一樣；重擊換成被打飛的那一套。
func _test_shared_fall_bounces_once_and_varies() -> void:
	var arms: Array[float] = []
	var knees: Array[float] = []
	for seed_force: Vector2 in [Vector2(0.4, 0.0), Vector2(2.2, 0.0), Vector2(0.4, 1.0)]:
		var rig := CharacterRig.new()
		runner.add_child(rig)
		var input := RigInput.new()
		input.on_floor = true
		if rig.setup("enforcer"):
			var animator := rig.animator as HumanoidAnimator
			animator._death_seed = seed_force.x
			input.dead = true
			input.death_dir = 1.0
			input.death_force = seed_force.y
			var rises := 0
			var rising := false
			var previous := INF
			for i in 90:
				rig.animate(1.0 / 60.0, input)
				var now := rig.bone(&"hip").global_position.y
				if animator._death_time > animator._death_duration() * 0.95:
					if now < previous - 0.05 and not rising:
						rises += 1
						rising = true
					elif now > previous + 0.05:
						rising = false
				previous = now
				if i == 10:
					knees.append(rig.bone(&"leg_front_lower").rotation)
			check(rises == 1, "the body bounces once after it lands, force %.0f (%d)" % [seed_force.y, rises])
			arms.append(rig.bone(&"arm_front_lower").rotation)  # 上臂都落在地上，差異看前臂
		rig.free()
	check(arms.size() == 3, "all three falls played")
	if arms.size() == 3:
		check(absf(arms[0] - arms[1]) > 0.05, "two people end with their arms in slightly different places")
		check(absf(knees[0] - knees[2]) > 0.3, "a heavy hit throws the body instead of buckling the knees (%.2f, %.2f)" % [knees[0], knees[2]])


func _test_player_death_direction_and_force() -> void:
	for facing: int in [1, -1]:
		for from_front: bool in [true, false]:
			for heavy: bool in [true, false]:
				await open_level(28.0)
				var player := level.player
				player.facing = facing
				var info := DamageInfo.create(9999, Combat.Team.ENEMY, &"death_pose_test")
				info.impact = 7.0 if heavy else 1.0
				info.ignore_invulnerability = true
				# Strong hits use horizontal knockback even when their origin is misleading.
				var side := facing if from_front else -facing
				info.origin = player.global_position + Vector2(side * (-30.0 if heavy else 30.0), 0.0)
				if heavy:
					info.knockback = Vector2(-side * 140.0, 0.0)
				check(player.health.take_damage(info) and player.is_dead(), "the final hit kills through player health")
				await physics_frames(4)
				var animator := player._visual.rig.animator as HumanoidAnimator
				check(animator._death_time > 0.0 and animator._death_dir == (1.0 if from_front else -1.0),
						"the active player animator uses the final hit direction on either facing")
				check(animator._death_force == (1.0 if heavy else 0.0), "the final hit impact reaches the player animator")
				await end_level(level)
	await open_level(28.0)
	var player := level.player
	player.health.kill(null)
	await physics_frames(4)
	var animator := player._visual.rig.animator as HumanoidAnimator
	check(player.is_dead() and animator._death_dir == 1.0 and animator._death_force == 0.0,
			"a scripted death without a hit keeps the original unforced supine pose")
	await end_level(level)


func _test_player_death_on_ledge() -> void:
	await open_level()
	var player := level.player
	var edge := Vector2(57 * 16.0, 16 * 16.0)
	player.global_position = edge + Vector2(-1.0, -2.0)
	await physics_frames(8)
	check(player.is_on_floor() and absf(player.global_position.y - edge.y) < 1.0,
			"the live player stands on the last pixel of the one-way platform")
	player.facing = 1
	var blow := DamageInfo.create(9999, Combat.Team.ENEMY, &"death_ledge_test")
	blow.origin = player.global_position - Vector2(30.0, 0.0)
	blow.impact = 7.0
	blow.ignore_invulnerability = true
	check(player.health.take_damage(blow) and player.is_dead(), "the platform case uses a real lethal hit from behind")
	await physics_frames(72)
	check(player.is_on_floor() and absf(player.global_position.y - FLOOR_Y) < 1.0,
			"the unsupported prone torso settles on the floor below the platform")
	await end_level(level)


func _test_player_clothing_does_not_fly_off() -> void:
	for facing in [1, -1]:
		for side in [1, -1]:
			await open_level(10.0)
			var player := level.player
			var rig: CharacterRig = player._visual.rig
			player.facing = facing
			var cloth_before_setup := _cloth_scrap_count()
			player.health.setup(6, 0.0)
			rig.set_armor_ratio(1.0, false)
			var before := RigDebris._active
			_test_cloth_debris_origins(rig)
			player.health.setup(100, 0.0)
			var low_damage_armor := rig._armor_visible
			var low_damage_cloth := _cloth_scrap_count()
			var low_damage := DamageInfo.create(1, Combat.Team.ENEMY, &"clothing_threshold_test")
			low_damage.origin = player.global_position + Vector2(side * 30, 0)
			low_damage.ignore_invulnerability = true
			check(player.health.take_damage(low_damage) and player.health.current == 99, "sub-threshold clothing case applies real health damage")
			check(rig._armor_visible == low_damage_armor and _cloth_scrap_count() == low_damage_cloth,
					"health damage that does not cross an armor step emits no cloth scraps")
			Fx.cloth_tear(Vector2.INF, facing)
			Fx.cloth_tear(Vector2(NAN, NAN), facing)
			check(_cloth_scrap_count() == low_damage_cloth, "non-finite cloth particle origins are safely ignored")
			player.health.setup(6, 0.0)
			var cloth_budget := 0
			for armor_step: Array in rig._armor:
				cloth_budget += armor_step.size() * 3
			check(_cloth_scrap_count() == cloth_before_setup, "Rin setup and full armor do not emit cloth scraps")
			for i in 5:
				var armor_before := rig._armor_visible
				var cloth_before_hit := _cloth_scrap_count()
				var info := DamageInfo.create(1, Combat.Team.ENEMY, &"clothing_test")
				info.origin = player.global_position + Vector2(side * 30, 0)
				info.ignore_invulnerability = true
				player.health.take_damage(info)
				check(RigDebris._active == before, "Rin's damaged clothing never spawns a complete body part")
				if rig._armor_visible < armor_before:
					check(_cloth_scrap_count() > cloth_before_hit, "a real clothing break emits bounded matte cloth scraps")
					check(_has_valid_cloth_scraps(), "cloth scraps use small, fading, non-additive cloth parameters")
					check(_cloth_scrap_count() <= cloth_budget and Fx._soft.alive_count() <= ParticleField.CAPACITY and Fx._soft.get_child_count() == 0,
							"repeated clothing breaks stay within the fixed particle pool without allocating nodes")
			check(rig._armor_visible < rig.armor_count() and rig._under.all(func(part: CanvasItem) -> bool: return part.visible), "Rin's existing clothing damage remains visible")
			var before_heal := _cloth_scrap_count()
			player.health.heal(6)
			check(rig._armor_visible == rig.armor_count(), "healing still restores Rin's clothing")
			check(_cloth_scrap_count() == before_heal, "healing restores clothing without emitting more scraps")
			await physics_frames(40)
			check(_cloth_scrap_count() == 0, "cloth scraps expire from the fixed particle field")
			var fatal := DamageInfo.create(9999, Combat.Team.ENEMY, &"clothing_test")
			fatal.origin = player.global_position + Vector2(side * 30, 0)
			fatal.ignore_invulnerability = true
			player.health.take_damage(fatal)
			await physics_frames(2)
			check(player.is_dead() and rig._armor_visible == 0 and RigDebris._active == before, "a real fatal hit leaves Rin's body intact without physical body-part debris")
			await end_level(level)


func _test_cloth_debris_origins(rig: CharacterRig) -> void:
	var jacket := rig.find_child("armor_jacket", true, false) as CanvasItem
	var thigh := rig.find_child("armor_thigh", true, false) as CanvasItem
	var calf := rig.find_child("armor_calf", true, false) as CanvasItem
	check(jacket != null and thigh != null and calf != null, "Rin cloth anchors exist for chest, thigh, and calf parts")
	if jacket == null or thigh == null or calf == null:
		return
	check(rig._cloth_debris_origin(jacket).is_equal_approx(jacket.global_position)
			and rig._cloth_debris_origin(thigh).is_equal_approx(thigh.global_position)
			and rig._cloth_debris_origin(calf).is_equal_approx(calf.global_position)
			and jacket.global_position.distance_to(thigh.global_position) > 1.0
			and thigh.global_position.distance_to(calf.global_position) > 1.0,
			"cloth tear anchors follow distinct chest, thigh, and calf part transforms")
	var original_pose := rig._active_pose_set
	var fixture_key: StringName = &"cloth_origin_fixture"
	var fixture_mesh := Polygon2D.new()
	fixture_mesh.position = Vector2(10000.0, 10000.0)
	rig._skeleton.add_child(fixture_mesh)
	rig._pose_slots[fixture_key] = {"base": jacket, "alternatives": {fixture_key: fixture_mesh}}
	rig._active_pose_set = fixture_key
	check(rig._cloth_debris_origin(fixture_mesh).is_equal_approx(jacket.global_position),
			"a skeleton-origin pose mesh resolves to its logical garment anchor instead of its off-body node origin")
	rig._pose_slots.erase(fixture_key)
	rig._active_pose_set = original_pose
	fixture_mesh.queue_free()


func _cloth_scrap_count() -> int:
	if Fx._soft == null:
		return 0
	var count := 0
	for i in ParticleField.CAPACITY:
		if Fx._soft._life[i] > 0.0 and Fx._soft._cell[i] == VfxAtlas.Cell.SHARD and Fx._soft._col0[i].is_equal_approx(Fx.CLOTH_TEAR_COLOR):
			count += 1
	return count


func _has_valid_cloth_scraps() -> bool:
	if Fx._soft == null or Fx._soft.additive:
		return false
	var checked := 0
	for i in ParticleField.CAPACITY:
		if Fx._soft._life[i] <= 0.0 or Fx._soft._cell[i] != VfxAtlas.Cell.SHARD or not Fx._soft._col0[i].is_equal_approx(Fx.CLOTH_TEAR_COLOR):
			continue
		checked += 1
		if Fx._soft._size0[i] < 2.6 or Fx._soft._size0[i] > 4.2 or Fx._soft._max_life[i] < 0.32 or Fx._soft._max_life[i] > 0.48 or Fx._soft._col1[i].a != 0.0 or not is_equal_approx(Fx._soft._gravity[i], 110.0) or not is_equal_approx(Fx._soft._drag[i], 2.8):
			return false
	return checked > 0


func _head_point(enemy: Enemy) -> Vector2:
	return enemy.global_position + (enemy._parts[0]["box"] as Hurtbox).shape_offset()


func _test_hurt_part_data() -> void:
	for id: String in HEAD_ENEMIES:
		var data := load("res://data/enemies/%s.tres" % id) as EnemyData
		var ok := data.hurt_parts.size() > 0
		for def in data.hurt_parts:
			ok = ok and not str(def.get("id", "")).is_empty() and Vector2(def.get("size", Vector2.ZERO)).x > 0.0 and float(def.get("mult", 0.0)) > 1.0
		check(ok, "%s has a valid weak-point part" % id)


func _test_head_and_body_shots() -> void:
	await open_level(10.0)
	var head_target := _spawn_still_trooper(60.0)
	var body_target := _spawn_still_trooper(70.0)
	await physics_frames(2)
	var hp_head := head_target.health.current
	var hp_body := body_target.health.current
	var head_at := _head_point(head_target)
	shoot_from(head_at + Vector2(-48.0, 0.0), Vector2.RIGHT)
	shoot_from(body_target.global_position + Vector2(-48.0, -18.0), Vector2.RIGHT)
	for i in 30:
		await physics_frames(1)
	check(head_target.health.current == hp_head - 2, "a head shot does 1.5x damage, counted once (%d lost)" % (hp_head - head_target.health.current))
	check(body_target.health.current == hp_body - 1, "a body shot does normal damage (%d lost)" % (hp_body - body_target.health.current))
	# 受擊框層級：頭部位算弱點、身體不是。
	var head_info := hit(1)
	head_target.hurtbox.resolve_at(head_at).receive(head_info)
	var body_info := hit(1)
	body_target.hurtbox.receive(body_info)
	check(head_info.weak_hit and head_info.part == &"head" and not body_info.weak_hit, "a head hit is flagged as a weak-point hit, a body hit is not")
	check(head_target.hurtbox.resolve_at(head_target.global_position + Vector2(0, -8)).part_id == &"", "a point away from the head resolves to the whole body")
	await end_level(level)


## 每個有頭部受擊框的人形敵人：一出現框就在頭上，頭和身體的框之間沒有子彈穿得過去的縫。
func _test_every_head_can_be_hit() -> void:
	await open_level(10.0)
	var seen := 0
	var bullet := (load(RIFLE_SHOT_PATH) as ProjectileSpec).radius * 2.0
	for file in DirAccess.get_files_at("res://data/enemies"):
		var data := load("res://data/enemies/" + file.trim_suffix(".remap")) as EnemyData
		if data == null or data.rig_skin == "":
			continue
		var enemy := spawn("res://data/enemies/" + file.trim_suffix(".remap"), 60.0)
		for entry: Dictionary in enemy._parts:
			if (entry["box"] as Hurtbox).part_id != &"head":
				continue
			seen += 1
			var top := (entry["box"] as Hurtbox).shape_offset().y
			var gap := (enemy.hit_box_center(1).y - enemy.hit_box_size().y * 0.5) - (top + (entry["size"] as Vector2).y * 0.5)
			check(absf(enemy.anchor_node(entry["bone"]).global_position.y - enemy.global_position.y + (entry["offset"] as Vector2).y - top) < 1.0, "%s: the head box is on the head from the first frame" % data.id)
			check(gap < bullet + 1.0, "%s: no gap between head and body for a bullet (%.1f)" % [data.id, gap])
		enemy.free()
	check(seen >= 20, "the humanoid enemies were checked (%d)" % seen)
	await end_level(level)


func _test_parts_follow_the_pose() -> void:
	await open_level(10.0)
	var enemy := _spawn_still_trooper(60.0)
	await physics_frames(3)
	var standing_y := (enemy._parts[0]["box"] as Hurtbox).shape_offset().y
	enemy._rig_input.crouching = true
	for i in 30:
		await physics_frames(1)
	var crouch_y := (enemy._parts[0]["box"] as Hurtbox).shape_offset().y
	check(crouch_y > standing_y + 3.0, "the head hurt part drops when the enemy crouches (%.1f -> %.1f)" % [standing_y, crouch_y])
	_kill_with(enemy, true, 1.0)
	check(not (enemy._parts[0]["box"] as Hurtbox).can_receive(), "parts stop receiving hits when the enemy dies")
	await physics_frames(3)  # 死亡掉落與碎片是延遲加入的，等它們進場再結束關卡，才不會變成孤兒節點
	await end_level(level)


func _test_explosion_hits_once() -> void:
	await open_level(10.0)
	var enemy := _spawn_still_trooper(60.0)
	await physics_frames(2)
	var before := enemy.health.current
	Fx.explosion(enemy.global_position + Vector2(0, -22), 60.0, 2, Combat.Team.PLAYER, &"test")
	for i in 6:
		await physics_frames(1)
	check(enemy.health.current == before - 2, "an explosion hits the whole enemy once, ignoring parts (%d lost)" % (before - enemy.health.current))
	await end_level(level)


## 壞的部位資料：記錄具體位置並略過，不崩潰，其他部位照常。
func _test_bad_part_data() -> void:
	await open_level(10.0)
	var enemy := level._create_enemy(load(GRUNT_PATH) as EnemyData)
	enemy.data = enemy.data.duplicate()
	enemy.data.id = &"test_missing_part"
	enemy.data.hurt_parts = Array([{"id": "", "size": Vector2(4, 4), "mult": 2.0}, {"id": "ok", "bone": "no_such_bone", "size": Vector2(4, 4), "mult": 2.0}], TYPE_DICTIONARY, &"", null)
	enemy.position = Vector2(60.0 * 16.0, FLOOR_Y)
	level._entities.add_child(enemy)
	await physics_frames(3)
	check(enemy._parts.size() == 1 and (enemy._parts[0]["box"] as Hurtbox).part_id == &"ok", "a part with a missing bone falls back to a fixed position, an invalid one is skipped")
	await end_level(level)


const MACHINE_IDS := ["drone", "searchlight_drone", "repair_drone", "bomber", "shock_hound", "turret", "mimic"]


func _test_machine_reaction_data() -> void:
	var seen: Dictionary = {}
	for id: String in MACHINE_IDS:
		var data := load("res://data/enemies/%s.tres" % id) as EnemyData
		check(["wobble", "stall", "stumble"].has(data.hit_style) and data.hit_amount > 0.0, "%s has a valid body reaction (%s, %.1f)" % [id, data.hit_style, data.hit_amount])
		var key := "%s:%.1f" % [data.hit_style, data.hit_amount]
		check(not seen.has(key), "%s does not share its reaction with another machine (%s)" % [id, key])
		seen[key] = true
		var sorted := true
		for i in range(1, data.damage_states.size()):
			sorted = sorted and data.damage_states[i] < data.damage_states[i - 1]
		check(sorted and data.damage_states.size() >= 1, "%s has damage states from high to low" % id)


func _test_machine_kick_and_stall() -> void:
	await open_level(10.0)
	var drone := _spawn_machine("drone", 60.0, FLOOR_Y - 52.0)
	var hound := _spawn_machine("shock_hound", 66.0)
	await physics_frames(2)
	var vy := drone.velocity.y
	drone.hurtbox.receive(_heavy(6.0))
	hound.hurtbox.receive(_light())
	check(drone._body_kick > 0.9 and hound._body_kick > 0.2 and hound._body_kick < drone._body_kick, "a heavier hit kicks a machine's body harder")
	check(drone.velocity.y > vy + 50.0, "a flying machine loses lift when it is staggered (%.0f -> %.0f)" % [vy, drone.velocity.y])
	for i in 90:
		await physics_frames(1)
	check(is_zero_approx(drone._body_kick) and is_zero_approx(hound._body_kick), "the body kick settles back to zero")
	await end_level(level)


func _spawn_machine(id: String, x_tile: float, y := FLOOR_Y) -> Enemy:
	var enemy := spawn("res://data/enemies/%s.tres" % id, x_tile, y)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.facing = -1
	return enemy


func _test_damage_stages() -> void:
	await open_level(10.0)
	var drone := _spawn_machine("drone", 60.0, FLOOR_Y - 52.0)
	drone.data.finish_health_ratio = 0.0
	check(drone._damage_stage == 0, "a fresh machine is undamaged")
	drone.hurtbox.receive(hit(1))
	check(drone._damage_stage == 1, "at about two thirds health the first damage state starts (%d)" % drone._damage_stage)
	drone.hurtbox.receive(hit(1))
	check(drone._damage_stage == 2, "at about one third health the second damage state starts (%d)" % drone._damage_stage)
	for i in 120:
		await physics_frames(1)
	check(not drone.is_dying(), "a damaged machine keeps working while smoking")
	var start_y := drone.position.y
	_kill_with(drone, true, 1.0)
	for i in 20:
		await physics_frames(1)
	check(drone._wreck != null and drone.rotation == 0.0 and drone.position.y > start_y + 5.0, "a flying machine goes limp and falls when it is destroyed, it does not spin like one picture (%.0f px)" % (drone.position.y - start_y))
	var humanoid := _spawn_still_trooper(70.0)
	for i in 5:
		humanoid.hurtbox.receive(hit(1))
	check(humanoid._damage_stage == 0, "humanoids use armor shedding, not machine damage states")
	await end_level(level)


func _test_tentacle_wave_and_sever() -> void:
	await open_level(10.0)
	var control := ChainCreature.new()
	var target := ChainCreature.new()
	level.add_child(control)
	level.add_child(target)
	check(control.setup("test_creature") and target.setup("test_creature"), "the test creature loads")
	var dt := 1.0 / 60.0
	for i in 30:
		control.animate(dt, &"idle")
		target.animate(dt, &"idle")
	var mid := target.bone_count() / 2
	target.hit_wave(target.bone_of(2, mid).global_position, 1.0)
	for i in 4:
		control.animate(dt, &"idle")
		target.animate(dt, &"idle")
	var bend := absf(target.bone_of(2, mid).rotation - control.bone_of(2, mid).rotation)
	var other := absf(target.bone_of(0, mid).rotation - control.bone_of(0, mid).rotation)
	check(bend > 0.1, "a hit makes the struck tentacle whip near the hit (%.2f rad)" % bend)
	check(other < 0.01, "the other tentacles are not disturbed by the wave (%.3f rad)" % other)
	var tip_bend := 0.0
	for i in 14:  # 波往尖端傳：約 0.23 秒後尖端附近也在擺
		control.animate(dt, &"idle")
		target.animate(dt, &"idle")
		tip_bend = maxf(tip_bend, absf(target.bone_of(2, target.bone_count() - 2).rotation - control.bone_of(2, target.bone_count() - 2).rotation))
	check(tip_bend > 0.08, "the wave travels towards the tip (%.2f rad)" % tip_bend)
	for i in 80:
		control.animate(dt, &"idle")
		target.animate(dt, &"idle")
	check(absf(target.bone_of(2, mid).rotation - control.bone_of(2, mid).rotation) < 0.02, "the wave dies out")
	# 斷肢
	check(target.alive_tentacles() == 5, "five tentacles at the start")
	check(target.sever(2, Vector2.RIGHT) and target.alive_tentacles() == 4, "severing a tentacle removes exactly that one")
	check(not target.sever(2) and not target.sever(99) and not target.sever(-1), "severing twice or a missing tentacle does nothing")
	await physics_frames(3)
	check(level.find_children("*", "RigDebris", true, false).size() >= 1, "the severed tentacle flies off as a pooled piece")
	for i in 30:
		target.animate(dt, &"lash")
	check(target.alive_tentacles() == 4, "the creature keeps animating with a missing tentacle")
	control.queue_free()
	target.queue_free()
	await physics_frames(2)
	await end_level(level)


## 受擊的身體（NE-584）：被往下劈的人往前折、其他往後仰；停一下才撐起來；被打退時腳還踩在地上；
## 槍口被打開，但一開火就回正。鎖定時槍往回抵緊。
func _test_hurt_follows_the_blade() -> void:
	var moves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/melee/thermal_blade.json"))["attacks"]
	check(MeleeMove.swing(moves["fall_cut"]) > 0.5 and MeleeMove.swing(moves["cut_2"]) < -0.5, "a chop swings down and a rising cut swings up")
	var chest := {}
	for swing: float in [0.0, 1.0]:
		var rig := CharacterRig.new()
		runner.get_tree().root.add_child(rig)
		rig.setup("trooper")
		rig.set_weapon("rifle")
		var animator := rig.animator
		var input := RigInput.new()
		input.on_floor = true
		for i in 60:
			animator.update(1.0 / 60.0, input)
		var ground: float = animator._lowest_foot_y()
		input.hurt = true
		input.hurt_scale = 2.2
		input.hurt_hold = 0.12
		input.hurt_swing = swing
		input.staggered = true
		var sunk := 0.0
		var kept: Array[float] = []
		for i in 24:
			input.velocity.x = 200.0 * (1.0 - i / 24.0)
			animator.update(1.0 / 60.0, input)
			input.hurt = false
			sunk = maxf(sunk, animator._lowest_foot_y() - ground)
			kept.append(animator._hurt_amount())
		chest[swing] = rig.bone(&"chest").rotation
		check(sunk < 0.5, "the feet stay on the ground while pushed back (%.1f px)" % sunk)
		check(is_equal_approx(kept[1], kept[5]) and kept[23] < kept[5], "the body holds the hit before it recovers")
		input.hurt = true
		animator.update(1.0 / 60.0, input)
		input.hurt = false
		check(animator.is_gun_knocked() and not is_zero_approx(animator._hurt_gun()), "the muzzle is knocked aside")
		input.recoil = 1.0
		animator.update(1.0 / 60.0, input)
		check(not animator.is_gun_knocked() and is_zero_approx(animator._hurt_gun()), "firing brings the gun back on line")
		rig.queue_free()
	check(chest[1.0] > chest[0.0], "a downward chop folds the body forward, other hits lean it back")
	var readiness := CombatReadiness.new()
	readiness._profile = {"brace": {"stock": 2.0}}
	for i in 30:
		readiness.brace(1.0 / 60.0, 0.6)
	var tracking := readiness.stock()
	for i in 10:
		readiness.brace(1.0 / 60.0, 0.8, true)
	check(tracking > 1.0 and readiness.stock() < -1.0, "locking on pulls the gun into the shoulder (%.1f -> %.1f)" % [tracking, readiness.stock()])
	await physics_frames(1)
