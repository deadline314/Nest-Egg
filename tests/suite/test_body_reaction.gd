class_name BodyReactionSuite
extends EnemySuiteBase
# changed-test-inputs: art/rigs/hit_reactions.json game/rig/hit_reaction.gd game/rig/humanoid_animator.gd game/rig/character_rig.gd game/enemies/enemy.gd autoload/fx.gd
## 敵人中招的身體反應（NE-598）：命中當格就動、4 格內到位、被打的部位先動、腳踩定不滑、左右交替、時間到就收回，
## 停頓中只有畫面在動、判定不動；重裝不退步；沒有資料時跟以前一樣。

const DT := 1.0 / 60.0
const SKIN := "trooper"
const ZONES: Array[StringName] = [&"head", &"body", &"leg"]
const HEAVY_PATH := "res://data/enemies/heavy_gunner.tres"
const STAGGER := 0.35


func run() -> void:
	_test_data()
	_test_joints()
	_test_zones()
	_test_timing()
	_test_order()
	_test_feet_hold()
	_test_alternates()
	_test_close_blow()
	_test_ends_where_it_started()
	_test_heavies_stay()
	_test_armour_feels_it()
	_test_bosses_feel_a_blocked_cut()
	_test_every_cut_shows()
	_test_falls_back()
	await _test_frozen()
	await _test_light_hop()
	await _test_gun_steady()


func _test_data() -> void:
	var data := RigLibrary.load_json(HitReaction.PATH)
	for id: String in data["profiles"]:
		check(HitReaction.problem_in(data, StringName(id)) == "", "%s reactions are complete (%s)" % [id, HitReaction.problem_in(data, StringName(id))])
	for skin: String in data["skins"]:
		check(data["profiles"].has(data["skins"][skin]), "%s uses a reaction set that exists" % skin)
	for path: String in DirAccess.get_files_at("res://data/enemies"):
		var enemy := load("res://data/enemies/" + path.trim_suffix(".remap")) as EnemyData
		if enemy != null and enemy.rig_skin != "":
			check(data["skins"].has(enemy.rig_skin), "%s (%s) has a reaction set" % [enemy.id, enemy.rig_skin])
	var broken := data.duplicate(true)
	broken["poses"]["leg.back"].pop_back()
	check(HitReaction.problem_in(broken, &"person").contains("leg.back"), "a missing pose is named")
	broken = data.duplicate(true)
	broken["steps"]["two"][0] = [0, 2, 0, 7]
	check(HitReaction.problem_in(broken, &"person").contains("two"), "a step that takes no time is named")


## 機械的關節往相反方向卡、活的一起縮；都會停下來。
func _test_joints() -> void:
	check(HitReaction.joint_offset(false, 1, 1.0) * HitReaction.joint_offset(false, 2, 1.0) < 0.0, "neighbouring joints of a machine jam in opposite directions")
	check(HitReaction.joint_offset(true, 1, 5.0) * HitReaction.joint_offset(true, 2, 5.0) > 0.0, "a living creature curls up in one direction")
	for living: bool in [true, false]:
		check(is_zero_approx(HitReaction.joint_offset(living, 3, 40.0)), "the joints come to rest")


func _test_zones() -> void:
	var info := hit(1)
	check(HitReaction.zone_of(info, 100.0, 50.0) == &"body", "a hit without a contact point counts as the torso")
	for sample: Array in [[55.0, &"head"], [75.0, &"body"], [92.0, &"leg"]]:
		info.contact_point = Vector2(0.0, sample[0])
		check(HitReaction.zone_of(info, 100.0, 50.0) == sample[1], "a contact %d px above the feet is the %s" % [100.0 - sample[0], sample[1]])
	info.part = &"head"
	check(HitReaction.zone_of(info, 100.0, 50.0) == &"head", "the head hitbox always counts as the head")


func _test_timing() -> void:
	for zone in ZONES:
		for side: float in [1.0, -1.0]:
			var body := _body(SKIN)
			var still := _pose(body)
			_strike(body, zone, side, 2)
			var first := _difference(still, _pose(body))
			for i in 3:
				_tick(body, true)
			var fourth := _difference(still, _pose(body))
			for i in 2:
				_tick(body, true)
			var sixth := _difference(still, _pose(body))
			var name := "%s %s" % [zone, "front" if side > 0.0 else "back"]
			check(first > 0.03, "%s: the body moves on the frame it is hit (%.3f)" % [name, first])
			check(fourth > sixth * 0.85, "%s: the pose is in place within 4 frames of the pause (%.2f of %.2f)" % [name, fourth, sixth])
			_free(body)


func _test_order() -> void:
	var body := _body(SKIN)
	_strike(body, &"head", 1.0, 2)
	var now: PackedFloat32Array = body.rig.animator.reaction._now
	check(absf(now[HitReaction.HEAD]) > 0.1 and now[HitReaction.HIP_X] == 0.0 and now[HitReaction.ARM_BACK] == 0.0, "a hit to the head moves the head first, the hips and hands later")
	_tick(body, true)
	now = body.rig.animator.reaction._now
	check(now[HitReaction.HIP_X] != 0.0 and now[HitReaction.GUN] == 0.0, "the hips follow, the weapon is still last")
	_tick(body, true)
	check(body.rig.animator.reaction._now[HitReaction.GUN] != 0.0, "the weapon is knocked aside at the end")
	_free(body)


## 人被推著走，踩著的那隻腳要停在原地。
func _test_feet_hold() -> void:
	for tier in [1, 2]:
		var body := _body(SKIN)
		var speed := -60.0
		_strike(body, &"body", 1.0, tier)
		var worst := 0.0
		var steps := 0
		var before := _soles(body)
		var lifted := [false, false]
		for i in 70:
			speed = move_toward(speed, 0.0, 400.0 * DT)
			body.rig.position.x += speed * DT
			_tick(body, false)
			var after := _soles(body)
			for foot in 2:
				var up: bool = body.rig.animator.reaction._lift[foot] > 0.05
				if up and not lifted[foot]:
					steps += 1
				if not up and not lifted[foot]:
					worst = maxf(worst, absf(after[foot].x - before[foot].x))
				lifted[foot] = up
			before = after
		check(worst < 0.5, "tier %d: a planted foot does not slide (%.2f px in a frame)" % [tier, worst])
		check(steps >= (2 if tier == 1 else 4), "tier %d: the feet step to catch the weight (%d steps)" % [tier, steps])
		check(not body.rig.animator.reaction.planted(), "tier %d: the feet go back to the normal stance" % tier)
		_free(body)


func _test_alternates() -> void:
	var body := _body(SKIN)
	var used: Array[int] = []
	for i in 4:
		_strike(body, &"body", 1.0, 2)
		used.append(body.rig.animator.reaction._variant)
		for k in 12:
			_tick(body, false)
	check(used[0] != used[1] and used[1] != used[2] and used[2] != used[3], "hits in a row alternate between the two poses (%s)" % [used])
	_free(body)


## 被近身砍中：不管輪到哪個姿勢，槍口都往下撥開，不會往上穿過對方的臉。
func _test_close_blow() -> void:
	var body := _body(SKIN)
	body.input.hit_close = true
	for zone in ZONES:
		for i in 2:
			_strike(body, zone, 1.0, 0)
			for k in 8:
				_tick(body, true)
			var gun := body.rig.animator.reaction.gun()
			check(gun > 0.5, "%s: a blade up close knocks the muzzle down (%.2f)" % [zone, gun])
	_free(body)


## 恢復的格數（從開始收回到姿勢跟沒挨打的人一樣）。
func _test_ends_where_it_started() -> void:
	for tier in 3:
		var body := _body(SKIN)
		var twin := _body(SKIN)
		_strike(body, &"body", 1.0, tier)
		_tick(twin, true)
		var frames := 0
		while body.rig.animator.reaction.active() and frames < 120:
			_tick(body, false)
			_tick(twin, false)
			frames += 1
		var data: Dictionary = RigLibrary.load_json(HitReaction.PATH)["tiers"][HitReaction.TIERS[tier]]
		check(float(data["recover"]) >= 12.0 and float(data["recover"]) <= 18.0, "tier %d recovers in 12 to 18 frames" % tier)
		check(frames < STAGGER * 60.0 + 26.0, "tier %d is over soon after the stun (%d frames)" % [tier, frames])
		for i in 30:
			_tick(body, false)
			_tick(twin, false)
		check(_difference(_pose(twin), _pose(body)) < 0.12, "tier %d ends in the same pose as someone who was not hit (%.3f)" % [tier, _difference(_pose(twin), _pose(body))])
		_free(body)
		_free(twin)


func _test_heavies_stay() -> void:
	for skin: String in ["warden", "thorn"]:
		var body := _body(skin)
		var before := _pose(body)
		_strike(body, &"body", 1.0, 2)
		for i in 4:
			_tick(body, true)
		check(not body.rig.animator.reaction.planted() and _difference(before, _pose(body)) > 0.02, "%s reacts with the upper body and does not step back" % skin)
		_free(body)


## 穿重甲的人：一刀（輕擊，沒被打斷）就看得出來，槍口偏、裝甲抖、踏半步站穩；被裝甲擋下只抖一下；抖完零件回原位。
func _test_armour_feels_it() -> void:
	var soft := _armoured(1.0, false)
	var cut := _armoured(4.5, false)
	var blocked := _armoured(4.5, true)
	check(cut["gun"] > 0.25 and cut["steps"] == 2, "one cut knocks a heavy's gun aside and makes him step to hold his weight (%.2f, %d steps)" % [cut["gun"], cut["steps"]])
	check(cut["body"] > soft["body"] * 1.4 and soft["steps"] == 0, "a single bullet moves him less than a cut (%.2f, %.2f)" % [soft["body"], cut["body"]])
	check(soft["body"] >= blocked["body"] * 0.99, "a bullet that lands never shows less than a cut the armour stops (%.2f, %.2f)" % [soft["body"], blocked["body"]])
	check(blocked["gun"] > 0.05 and blocked["gun"] < cut["gun"] * 0.75 and blocked["steps"] == 0, "a blocked cut still jolts the gun, but he stays put (%.2f)" % blocked["gun"])
	for result: Dictionary in [soft, cut, blocked]:
		check(result["plate"] > 0.1 and result["rest"] < 0.0001, "the shoulder plate rattles and settles exactly where it was (%.2f, %.4f)" % [result["plate"], result["rest"]])


## 頭目的裝甲擋下一刀也會晃一下（NE-676）；一般子彈打在上面不會讓他一直抖。
func _test_bosses_feel_a_blocked_cut() -> void:
	for skin: String in ["yong", "atropos"]:
		var body := _body(skin)
		var reaction := body.rig.animator.reaction
		check(reaction.feels_blocked(3.0) and not reaction.feels_blocked(1.4), "%s's armour passes on a cut, not a bullet" % skin)
		var before := _pose(body)
		body.input.hit_impact = 3.0
		body.input.hit_blocked = true
		_strike(body, &"body", 1.0, 0)
		for i in 5:
			_tick(body, i < 4)
		check(_difference(before, _pose(body)) > 0.1, "%s is jolted by a cut he blocks (%.2f)" % [skin, _difference(before, _pose(body))])
		_free(body)


func _armoured(impact: float, blocked: bool) -> Dictionary:
	var body := _body("heavy_gunner")
	var plate := body.rig.contact_surface(&"armor_shoulder")
	var home := plate.transform
	var before := _pose(body)
	body.input.hit_impact = impact
	body.input.hit_blocked = blocked
	_strike(body, &"body", 1.0, 0)
	var result := {"gun": 0.0, "body": 0.0, "plate": 0.0, "steps": 0}
	var lifted := false
	for i in 80:
		_tick(body, i < 4)
		var reaction := body.rig.animator.reaction
		result["gun"] = maxf(result["gun"], absf(reaction.gun()))
		result["body"] = maxf(result["body"], _difference(before, _pose(body)))
		result["plate"] = maxf(result["plate"], absf(plate.rotation - home.get_rotation()))
		var up := maxf(reaction._lift[0], reaction._lift[1]) > 0.05
		result["steps"] += 1 if up and not lifted else 0
		lifted = up
	result["rest"] = plate.position.distance_to(home.origin) + absf(plate.rotation - home.get_rotation())
	_free(body)
	return result


## 每一種人形敵人，邊開槍邊連挨三下最輕的匕首（NE-676）：每一下的下一格就看得出來、之後慢慢回去不跳格，
## 腳不滑、握槍的手不離開槍。沒挨打的雙胞胎用同樣的動作當對照。
func _test_every_cut_shows() -> void:
	var dagger: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/melee/mono_dagger.json"))["attacks"]["stab_1"]
	var bullet := DamageInfo.create(1, Combat.Team.PLAYER, &"t", Vector2(40.0, 0.0)).get_impact()
	var feels := float(RigLibrary.load_json(HitReaction.PATH)["tiers"][HitReaction.CUT]["feels"])
	check(bullet < feels and float(dagger["impact"]) >= feels, "the lightest stab is felt, a single bullet is not (%.1f, %.1f, %.1f)" % [bullet, feels, dagger["impact"]])
	var seen := {}
	for path: String in DirAccess.get_files_at("res://data/enemies"):
		var enemy := load("res://data/enemies/" + path.trim_suffix(".remap")) as EnemyData
		if enemy == null or enemy.rig_skin == "" or seen.has(enemy.rig_skin + enemy.rig_weapon):
			continue
		seen[enemy.rig_skin + enemy.rig_weapon] = true
		var body := _body(enemy.rig_skin, enemy.rig_weapon)
		var twin := _body(enemy.rig_skin, enemy.rig_weapon)
		body.input.hit_impact = float(dagger["impact"])
		var machine := body.input.hit_profile == &"machine"
		var least := INF
		var jump := 0.0
		var slid := 0.0
		var grip := 0.0
		var gun := 0.0
		for blow in 3:
			var before := _apart(body, twin)
			_strike(body, &"body", 1.0, 0)
			_tick(twin, true)
			least = minf(least, absf(_apart(body, twin) - before))
			var last := _apart(body, twin)
			for i in 40 if blow == 2 else 14:
				var held := i < 4
				for one: Body in [body, twin]:
					one.input.recoil = 1.0 if i % 5 == 4 else 0.0
					_tick(one, held)
				var now := _apart(body, twin)
				if i > 4:
					jump = maxf(jump, absf(now - last))
				last = now
				gun = maxf(gun, absf(body.rig.animator.reaction.gun()))
				for foot in 2:
					slid = maxf(slid, absf(_soles(body)[foot].x - _soles(twin)[foot].x)) if body.rig.animator.reaction._lift[foot] <= 0.0 and not body.rig.animator.reaction.planted() else slid
				if enemy.rig_weapon != "":
					grip = maxf(grip, absf(_grip(body) - _grip(twin)))
		var who := "%s (%s)" % [enemy.id, enemy.rig_skin]
		check(least > (0.03 if machine else 0.1), "%s: each of three stabs shows on the very next frame (%.3f)" % [who, least])
		check(jump < 0.12, "%s: he eases back, no jump (%.3f in a frame)" % [who, jump])
		check(slid < 1.0, "%s: the feet stay where they were (%.2f px)" % [who, slid])
		if enemy.rig_weapon != "":
			check(gun > 0.05 and grip < 1.0, "%s: the gun is knocked aside while he fires, and the hand stays on it (%.2f, %.2f px)" % [who, gun, grip])
		_free(body)
		_free(twin)
	check(seen.size() > 15, "every humanoid enemy is tried (%d)" % seen.size())


## 挨打的人和沒挨打的雙胞胎現在差多少（胸口，弧度）。
func _apart(body: Body, twin: Body) -> float:
	return body.rig.bone(&"chest").rotation - twin.rig.bone(&"chest").rotation


func _grip(body: Body) -> float:
	return body.rig.bone(&"hand_front").global_position.distance_to(body.rig.weapon_root().global_position)


func _test_falls_back() -> void:
	var body := _body(SKIN)
	body.input.hit_profile = &""
	_strike(body, &"body", 1.0, 2)
	for i in 6:
		_tick(body, false)
	check(not body.rig.animator.reaction.active() and absf(body.rig.bone(&"chest").rotation) > 0.05, "without data the old lean is still there")
	_free(body)


## 停頓中：人已經開始變姿勢、在抖，但位置與部位判定都沒有動。
func _test_frozen() -> void:
	await open_level(10.0)
	for path: String in [GRUNT_PATH, HEAVY_PATH]:
		var enemy := spawn(path, 60.0)
		enemy.data = enemy.data.duplicate()
		enemy.data.detect_range = 0.0
		enemy.health.setup(999, 0.0)
		await physics_frames(20)
		var info := hit(1)
		info.knockback = Vector2(80.0, 0.0)
		info.impact = enemy.data.poise * Enemy.BREAK_RATIO + 1.0
		info.bypass_guard = true
		var at := enemy.global_position
		var boxes := _boxes(enemy)
		var chest := enemy.rig.bone(&"chest").global_rotation
		enemy.hurtbox.receive(info)
		Fx.freeze([enemy], 10.0)
		var stun := enemy._stun_left
		var shaken := 0
		for i in 5:
			enemy.present_frozen(DT)
			shaken += 1 if enemy.rig.animator.reaction.shake != Vector2.ZERO else 0
		check(enemy.global_position == at and _boxes(enemy) == boxes, "%s: position and hitboxes hold still during the pause" % enemy.data.id)
		check(shaken >= 4 and absf(angle_difference(chest, enemy.rig.bone(&"chest").global_rotation)) > 0.03, "%s: the picture already reacts and shakes during the pause (%d frames, chest %.2f)" % [enemy.data.id, shaken, angle_difference(chest, enemy.rig.bone(&"chest").global_rotation)])
		check(is_equal_approx(enemy._stun_left, stun), "%s: the pause does not use up the stun" % enemy.data.id)
		Fx.thaw_all()
		enemy.queue_free()
		await physics_frames(2)
	await end_level(level)


## 輕擊把人頂起兩三像素：腿不能換成空中的姿勢再換回來。
func _test_light_hop() -> void:
	await open_level(10.0)
	for path: String in [GRUNT_PATH, HEAVY_PATH]:
		var enemy := spawn(path, 60.0)
		enemy.data = enemy.data.duplicate()
		enemy.data.detect_range = 0.0
		enemy.data.knockback_scale = 1.0
		enemy.data.move_speed = 0.01
		enemy.health.setup(999, 0.0)
		await physics_frames(60)
		var info := hit(1)
		info.knockback = Vector2(0.0, -60.0)
		info.impact = 0.5
		info.bypass_guard = true
		enemy.hurtbox.receive(info)
		var worst := 0.0
		var before := enemy.rig.bone(&"foot_back").global_position - enemy.global_position
		var left_floor := false
		for i in 20:
			await physics_frames(1)
			var after := enemy.rig.bone(&"foot_back").global_position - enemy.global_position
			worst = maxf(worst, before.distance_to(after))
			before = after
			left_floor = left_floor or not enemy.is_on_floor()
		check(left_floor and worst < 1.5, "%s: a light hit that lifts him a little does not swap his legs for a frame (%.2f px)" % [enemy.data.id, worst])
		enemy.queue_free()
		await physics_frames(2)
	await end_level(level)


## 槍被近身的一刀打偏之後慢慢轉回來，不會一格偏一格正。
func _test_gun_steady() -> void:
	await open_level(10.0)
	var enemy := spawn(GRUNT_PATH, 60.0)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.health.setup(999, 0.0)
	await physics_frames(60)
	var info := hit(1)
	info.source_id = &"melee"
	info.impact = 3.0
	info.bypass_guard = true
	info.origin = enemy.global_position + Vector2(30.0 * enemy.facing, 0.0)
	enemy.hurtbox.receive(info)
	await physics_frames(8)
	var flips := 0
	var before := enemy.rig.weapon_root().global_rotation
	var turned := 0.0
	for i in 16:
		await physics_frames(1)
		var now := enemy.rig.weapon_root().global_rotation
		var step := angle_difference(before, now)
		flips += int(step * turned < 0.0 and minf(absf(step), absf(turned)) > 0.05)
		turned = step
		before = now
	check(flips == 0, "a gun knocked aside swings back once, it does not flicker (%d reversals)" % flips)
	await end_level(level)


func _boxes(enemy: Enemy) -> Array:
	return enemy.find_children("*", "CollisionShape2D", true, false).map(func(shape: Node) -> Transform2D: return (shape as CollisionShape2D).global_transform)


class Body:
	var rig: CharacterRig
	var input := RigInput.new()


func _body(skin: String, weapon := "") -> Body:
	var body := Body.new()
	body.rig = CharacterRig.new()
	body.rig.setup(skin)
	if weapon != "":
		body.rig.set_weapon(weapon)
	runner.add_child(body.rig)
	body.input.on_floor = true
	body.input.facing = 1
	body.input.run_speed = 120.0
	body.input.aim_dir = Vector2.RIGHT
	body.input.hit_profile = HitReaction.profile_for(skin)
	for i in 40:
		_tick(body, false)
	return body


func _free(body: Body) -> void:
	body.rig.queue_free()


func _strike(body: Body, zone: StringName, side: float, tier: int) -> void:
	body.input.hurt = true
	body.input.hurt_dir = side
	body.input.hurt_scale = 1.0
	body.input.hit_zone = zone
	body.input.hit_tier = tier
	body.input.stagger_left = STAGGER if tier == 2 else 0.0
	_tick(body, true)
	body.input.hurt = false


func _tick(body: Body, frozen: bool) -> void:
	body.input.staggered = body.input.stagger_left > 0.0
	body.input.frozen = DT if frozen else 0.0
	body.rig.animate(0.0 if frozen else DT, body.input)
	body.input.frozen = 0.0
	if not frozen:
		body.input.stagger_left = maxf(0.0, body.input.stagger_left - DT)


func _pose(body: Body) -> Dictionary:
	var pose := {}
	for bone: StringName in [&"hip", &"chest", &"neck", &"head"]:
		pose[bone] = body.rig.bone(bone).rotation
	pose[&"height"] = body.rig.bone(&"hip").position.y * 0.05
	return pose


func _difference(a: Dictionary, b: Dictionary) -> float:
	var most := 0.0
	for bone: StringName in a:
		most = maxf(most, absf(float(a[bone]) - float(b[bone])))
	return most


func _soles(body: Body) -> Array[Vector2]:
	return [body.rig.bone(&"foot_front").global_position, body.rig.bone(&"foot_back").global_position]
