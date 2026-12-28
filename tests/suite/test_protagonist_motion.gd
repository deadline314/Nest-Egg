class_name ProtagonistMotionSuite
extends TestSuite
## 主角動作重設計（NE-191）：新的動作欄位預設值＝不啟用（其他角色的動作完全不變）、凜全速奔跑有騰空而走路沒有、
## 慣性前傾的方向（加速前傾、煞車後仰）、待機時腳固定在地上而骨盆會移動、步態形狀函式的行為。
## NE-195：待機是挺直的準備站姿（兩腳前後錯開、腿近乎伸直），不是半蹲。
## NE-193：跑步時每隻腳著地一次落腳事件（腳底真的貼地的那一格）、站著不動沒有、速度越快越頻繁。
## NE-192：空中姿勢連續混合、起跳蹬地伸展、落地吸收（下沉再彈回）、衣襬衝量只作用在有資料的角色、整個節點的擠壓縮小。

const DT := 1.0 / 60.0
const OTHERS: Array[String] = ["trooper", "trooper_elite", "sniper", "flamer", "grenadier", "enforcer", "heavy_gunner", "warden", "reclaimer", "slasher", "stalker", "old_k", "mei"]
const LEGACY_TWO_HANDERS := [
	{"enemy": "elite_grunt", "skin": "trooper_elite", "weapon": "rifle"},
	{"enemy": "flamer", "skin": "flamer", "weapon": "flamethrower"},
	{"enemy": "mortar", "skin": "grenadier", "weapon": "launcher"},
	{"enemy": "sniper", "skin": "sniper", "weapon": "sniper"},
	{"enemy": "stalker", "skin": "stalker", "weapon": "rifle"},
]


func run() -> void:
	_test_defaults_are_inert()
	_test_gait_shape()
	_test_inertia_lean()
	await _test_flight_only_at_full_speed()
	await _test_idle_feet_stay_planted()
	await _test_air_pose_is_continuous()
	await _test_takeoff_stretch()
	await _test_landing_absorbs_and_recovers()
	await _test_landing_keeps_boots_near_floor()
	await _test_kneeling_keeps_boots_near_floor()
	await _test_crouch_pose_switches_with_weapon()
	await _test_crouch_walking_plants_steps()
	await _test_crouched_gun_muzzle()
	await _test_walking_and_running_keep_boots_near_floor()
	await _test_back_dash_keeps_ankles_near_floor()
	await _test_spring_impulses()
	await _test_secondary_motion_lifecycle()
	_test_node_squash_is_soft()
	await _test_footfall_events()
	await _test_legacy_two_hand_grips()
	await _test_unarmed_squat()
	await _test_guard_brace()
	await _test_flowing_hair()


func _make(skin: String, input: RigInput) -> CharacterRig:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	check(rig.setup(skin), "rig builds: %s" % skin)
	rig.set_weapon("rifle")
	input.facing = 1
	input.on_floor = true
	input.aim_dir = Vector2.RIGHT
	input.two_handed = true
	return rig


func _run(rig: CharacterRig, input: RigInput, frames_count: int) -> void:
	for i in frames_count:
		rig.animate(DT, input)


## 兩腳離地的高度中較低的那一隻（骨架空間，往上為正）：全速奔跑騰空時會大於 0。
func _lowest_foot_height(animator: HumanoidAnimator) -> float:
	return animator.ground_level() - animator._lowest_foot_y()


func _test_back_dash_keeps_ankles_near_floor() -> void:
	var input := RigInput.new()
	var rig := _make("rin", input)
	for facing: int in [-1, 1]:
		input.facing = facing
		input.aim_dir = Vector2(facing, 0)
		input.velocity = Vector2.ZERO
		_run(rig, input, 36)
		input.velocity.x = -facing * 360.0
		input.dashing = true
		_run(rig, input, 11)
		check(_lowest_foot_height(rig.animator) > -0.75, "back dash leaves space for the boots (facing %d)" % facing)
		input.dashing = false
		input.velocity.x *= 0.5
		_run(rig, input, 1)
		check(_lowest_foot_height(rig.animator) > -0.75, "dash recovery leaves space for the boots (facing %d)" % facing)
	rig.get_parent().queue_free()
	await frames(1)


func _test_defaults_are_inert() -> void:
	var defaults := HumanoidAnimator.DEFAULT_MOTION
	check(float(defaults["inertia"]["gain"]) == 0.0, "default motion has no inertia lean")
	check(float(defaults["move"]["bounce"]) == 0.0 and float(defaults["move"]["rise"]) == 0.0, "default motion has no body bounce")
	check(float(defaults["move"]["duty"]) >= HumanoidAnimator.WALK_DUTY, "default motion has no flight phase")
	check(not bool(defaults["move"]["grounding"]), "default motion keeps the original pendulum gait")
	check(not bool(defaults["idle"]["pin_feet"]), "default motion does not pin the feet in idle")
	for key: String in (defaults["torso"] as Dictionary).keys():
		check(float(defaults["torso"][key]) == 0.0, "default torso %s is off" % key)
	check(float(defaults["foot"]["heel"]) == 0.0 and float(defaults["foot"]["toe_off"]) == 0.0, "default foot roll is off")
	for skin in OTHERS:
		var motion := HumanoidAnimator._load_motion(skin)
		check(float(motion["inertia"]["gain"]) == 0.0, "%s: inertia lean stays off" % skin)
		# 腳踩實地的敵人用等高跑法（NE-209）：起伏只留一點點，由 LocomotionSuite 量測；其餘維持關閉。
		var level_gait := float(motion["move"]["level"]) > 0.0
		check(level_gait or (float(motion["move"]["bounce"]) == 0.0 and float(motion["move"]["rise"]) == 0.0), "%s: body bounce stays off unless it uses the level gait" % skin)
		check(float(motion["move"]["bounce"]) + float(motion["move"]["rise"]) <= 1.5, "%s: the designed body bounce is small (%.1f px)" % [skin, float(motion["move"]["bounce"]) + float(motion["move"]["rise"])])
		var stride_duty := 0.72 if skin == "old_k" else float(defaults["move"]["duty"])
		check(is_equal_approx(float(motion["move"]["duty"]), stride_duty), "%s: stride duty matches its authored gait" % skin)
		if skin == "old_k":
			check(bool(motion["move"]["grounding"]) and not bool(motion["grounding"]), "old_k grounds his steps while preserving the original idle pose")
		var fights := skin not in ["old_k", "mei"]
		check(bool(motion["idle"]["pin_feet"]) == fights, "%s: only people who fight stand on pinned feet (NE-627)" % skin)
		check(float(motion["torso"]["hip_swing"]) == 0.0 and float(motion["torso"]["chest_wobble"]) == 0.0, "%s: torso overlay stays off" % skin)
	check(float(defaults["air"]["apex_speed"]) == 0.0 and float(defaults["air"]["takeoff"]["time"]) == 0.0, "default motion keeps the two-pose air and no takeoff stretch")
	check(float(defaults["land"]["gain"]) == 0.0 and float(defaults["land"]["drop"]) == 0.0, "default motion has no landing absorb")
	check(float(defaults["dash"]["hip_drop"]) == 0.0, "default dash does not lower the body")
	for key: String in (defaults["impulse"] as Dictionary).keys():
		check(float(defaults["impulse"][key]) == 0.0, "default spring impulse %s is off" % key)
	for skin in OTHERS:
		var motion := HumanoidAnimator._load_motion(skin)
		check(float(motion["air"]["apex_speed"]) == 0.0 and float(motion["land"]["gain"]) == 0.0 and float(motion["dash"]["hip_drop"]) == 0.0, "%s: air, landing and dash stay as before" % skin)
		check(float(motion["impulse"]["jump"]) == 0.0 and float(motion["impulse"]["land"]) == 0.0, "%s: no spring impulses" % skin)
	var rin := HumanoidAnimator._load_motion("rin")
	check(float(rin["move"]["duty"]) < HumanoidAnimator.WALK_DUTY, "rin runs with a flight phase (duty %.2f)" % float(rin["move"]["duty"]))
	check(float(rin["inertia"]["gain"]) > 0.0 and bool(rin["idle"]["pin_feet"]), "rin has inertia lean and planted idle feet")


func _test_gait_shape() -> void:
	check(is_nan(GaitShape.body_sag(0.3, 0.44, 0.0, 0.0)), "body sag is disabled (NAN) without bounce or rise")
	var duty := 0.44
	var mid_stance := GaitShape.body_sag(duty * 0.5, duty, 5.0, 2.0)
	var mid_flight := GaitShape.body_sag(0.25 + duty * 0.5, duty, 5.0, 2.0)
	check(is_equal_approx(mid_stance, 5.0), "the body is lowest at mid-stance (%.2f)" % mid_stance)
	check(is_equal_approx(mid_flight, -2.0), "the body is highest in mid-flight (%.2f)" % mid_flight)
	check(is_equal_approx(GaitShape.body_sag(duty * 0.5 + 0.5, duty, 5.0, 2.0), mid_stance), "the bounce repeats once per step (twice per cycle)")
	var legacy := {"droop": 0.25, "heel": 0.0, "toe_off": 0.0}
	check(is_equal_approx(GaitShape.foot_angle(0.7, 0.55, 0.6, legacy), 0.25 * 0.6), "without roll the foot angle is the old droop")
	check(is_zero_approx(GaitShape.foot_angle(0.2, 0.55, 0.0, legacy)), "without roll the planted foot is flat")
	var roll := {"droop": 0.35, "heel": -0.3, "toe_off": 0.5}
	check(GaitShape.foot_angle(0.0, 0.44, 0.0, roll) < -0.2, "heel strike tilts the toe up")
	check(absf(GaitShape.foot_angle(0.44 * 0.5, 0.44, 0.0, roll)) < 0.1, "mid-stance the foot is flat")
	check(GaitShape.foot_angle(0.43, 0.44, 0.0, roll) > 0.3, "toe-off presses the toe down")


func _test_inertia_lean() -> void:
	var params := {"gain": 0.2, "ref_accel": 1600.0, "stiffness": 90.0, "damping": 11.0, "max": 0.3}
	var lean := InertiaLean.new()
	var speed := 0.0
	var peak := 0.0
	for i in 12:
		speed += 1600.0 * DT
		peak = maxf(peak, lean.update(DT, speed, params))
	check(peak > 0.08, "accelerating leans the body forward (%.3f)" % peak)
	for i in 120:
		lean.update(DT, speed, params)
	check(absf(lean.update(DT, speed, params)) < 0.01, "the lean settles at a steady speed")
	var low := 0.0
	for i in 10:
		speed = maxf(0.0, speed - 2100.0 * DT)
		low = minf(low, lean.update(DT, speed, params))
	check(low < -0.08, "braking leans the body back (%.3f)" % low)
	var off := InertiaLean.new()
	check(off.update(DT, 100.0, {"gain": 0.0}) == 0.0 and off.update(DT, 200.0, {"gain": 0.0}) == 0.0, "gain 0 turns the lean off")
	var flipped := InertiaLean.new()
	flipped.update(DT, 150.0, params)
	flipped.reset(-150.0)  # 面向翻轉：速度正負號改變，不能被當成巨大加速度
	var spike := 0.0
	for i in 10:
		spike = maxf(spike, absf(flipped.update(DT, -150.0, params)))
	check(spike < 0.02, "flipping the facing does not cause a lean spike (%.3f)" % spike)


func _test_flight_only_at_full_speed() -> void:
	var input := RigInput.new()
	var rig := _make("rin", input)
	input.run_speed = 150.0
	input.velocity = Vector2(150.0, 0.0)
	_run(rig, input, 60)
	var best := -INF
	var worst := INF
	for i in 120:
		rig.animate(DT, input)
		var height := -_painted_sole_depth(rig)
		best = maxf(best, height)
		worst = minf(worst, height)
	check(best > 0.5, "rin has a flight phase at full speed (both feet %.2f px off the ground)" % best)
	check(worst > -2.5, "rin's feet never sink into the ground while running (%.2f)" % worst)
	input.velocity = Vector2(70.0, 0.0)  # 走路（速度比例 0.47）
	_run(rig, input, 60)
	best = -INF
	for i in 120:
		rig.animate(DT, input)
		best = maxf(best, -_painted_sole_depth(rig))
	check(best < 0.5, "at walking speed one foot is always on the ground (%.2f)" % best)
	rig.get_parent().queue_free()
	await frames(1)


func _test_idle_feet_stay_planted() -> void:
	var input := RigInput.new()
	var rig := _make("rin", input)
	_run(rig, input, 90)
	var foot_min := INF
	var foot_max := -INF
	var hip_min := INF
	var hip_max := -INF
	for i in 600:  # 10 秒：超過一個重心轉移的週期
		rig.animate(DT, input)
		var foot_x := rig.animator.bone_pos(&"foot_front").x
		var hip_x := rig.animator.bone_pos(&"hip").x
		foot_min = minf(foot_min, foot_x)
		foot_max = maxf(foot_max, foot_x)
		hip_min = minf(hip_min, hip_x)
		hip_max = maxf(hip_max, hip_x)
	check(foot_max - foot_min < 0.5, "idle: the planted foot does not slide (%.2f px)" % (foot_max - foot_min))
	check(hip_max - hip_min < 1.5, "idle: only the chest and shoulders breathe, the pelvis stays over her feet (%.2f px)" % (hip_max - hip_min))
	check(absf(_lowest_foot_height(rig.animator)) < 0.6, "idle: the feet stay on the ground (%.2f)" % _lowest_foot_height(rig.animator))
	var spread := rig.animator.bone_pos(&"foot_front").x - rig.animator.bone_pos(&"foot_back").x
	check(spread > 10.0 and spread < 18.0, "idle: a ready stance with the front foot ahead of the back foot (%.1f px apart)" % spread)
	var sag := rig.bone(&"hip").position.y - rig.animator._rig.rest(&"hip").y
	check(sag < 3.5, "idle: the legs are nearly straight, not a half squat (hip %.1f px below standing height)" % sag)
	rig.get_parent().queue_free()
	await frames(1)


func _airborne(input: RigInput, vy: float) -> void:
	input.on_floor = false
	input.velocity = Vector2(80.0, vy)


## 垂直速度由上升掃到下落時，每一格每根骨頭的角度變化都很小（沒有在頂點瞬間切換姿勢）。
func _test_air_pose_is_continuous() -> void:
	var input := RigInput.new()
	var rig := _make("rin", input)
	_run(rig, input, 30)
	_airborne(input, -420.0)
	_run(rig, input, 20)
	var previous: Dictionary = {}
	var worst := 0.0
	var vy := -420.0
	while vy < 420.0:
		_airborne(input, vy)
		rig.animate(DT, input)
		for bone_name in rig.animator._rig.bone_order():
			var rotation := rig.bone(bone_name).rotation
			if previous.has(bone_name):
				worst = maxf(worst, absf(wrapf(rotation - float(previous[bone_name]), -PI, PI)))
			previous[bone_name] = rotation
		vy += 1000.0 * DT
	check(worst < 0.12, "the air pose changes smoothly from rising to falling (worst %.3f rad per frame)" % worst)
	rig.get_parent().queue_free()
	await frames(1)


## 起跳後前 0.1 秒後腿向後伸直蹬地，之後收腿（後腿大腿的角度變小）。
func _test_takeoff_stretch() -> void:
	var input := RigInput.new()
	var rig := _make("rin", input)
	_run(rig, input, 30)
	_airborne(input, -420.0)
	input.jumped = true
	_run(rig, input, 1)
	input.jumped = false
	_run(rig, input, 6)
	var stretched := rig.bone(&"leg_back_upper").rotation
	_run(rig, input, 30)
	var tucked := rig.bone(&"leg_back_upper").rotation
	check(stretched > tucked + 0.05, "right after take-off the back leg is pushed out behind, then tucks (%.2f → %.2f)" % [stretched, tucked])
	rig.get_parent().queue_free()
	await frames(1)


## 落地：骨盆先下沉（吸收衝擊），然後彈回站姿；衝擊越大下沉越深。
func _test_landing_absorbs_and_recovers() -> void:
	var depths: Array[float] = []
	for impact in [0.3, 1.0]:
		var input := RigInput.new()
		var rig := _make("rin", input)
		_run(rig, input, 120)
		var still_input := RigInput.new()
		var still := _make("rin", still_input)  # 沒有落地的對照：站著本來就有呼吸
		_run(still, still_input, 120)
		var standing := rig.bone(&"hip").position.y
		var lowest := standing
		input.landed = impact
		for i in 90:
			rig.animate(DT, input)
			still.animate(DT, still_input)
			input.landed = 0.0
			lowest = maxf(lowest, rig.bone(&"hip").position.y)
		depths.append(lowest - standing)
		check(absf(rig.bone(&"hip").position.y - still.bone(&"hip").position.y) < 1.0, "after landing the body returns to standing height (impact %.1f)" % impact)
		still.get_parent().queue_free()
		rig.get_parent().queue_free()
	check(depths[0] > 1.0, "a light landing still bends the knees (%.2f px)" % depths[0])
	check(depths[1] > depths[0] + 1.0 and depths[1] < 14.0, "a hard landing sinks deeper but not through the floor (%.2f vs %.2f px)" % [depths[1], depths[0]])
	await frames(1)


func _test_landing_keeps_boots_near_floor() -> void:
	for facing: int in [-1, 1]:
		var input := RigInput.new()
		var rig := _make("rin", input)
		input.facing = facing
		input.aim_dir = Vector2(facing, 0.0)
		_run(rig, input, 36)
		input.on_floor = false
		input.velocity = Vector2(0.0, 190.0)
		_run(rig, input, 24)
		input.on_floor = true
		input.velocity = Vector2.ZERO
		input.landed = 0.4
		var deepest := 0.0
		for _frame in 12:
			rig.animate(DT, input)
			input.landed = 0.0
			deepest = maxf(deepest, _painted_sole_depth(rig))
		check(deepest < 0.75, "landing keeps the painted soles above the floor (facing %d, depth %.2f)" % [facing, deepest])
		rig.get_parent().queue_free()
	await frames(1)


func _test_kneeling_keeps_boots_near_floor() -> void:
	for facing: int in [-1, 1]:
		var input := RigInput.new()
		var rig := _make("rin", input)
		input.facing = facing
		input.aim_dir = Vector2(facing, 0.0)
		_run(rig, input, 36)
		input.velocity.x = 150.0 * facing
		_run(rig, input, 18)
		input.crouching = true
		var deepest := 0.0
		for _frame in 16:
			input.velocity.x = move_toward(input.velocity.x, 0.0, 14.0)
			rig.animate(DT, input)
			deepest = maxf(deepest, _painted_sole_depth(rig))
		check(deepest < 0.65, "entering and holding a kneel keeps the painted soles above the floor (facing %d, depth %.2f)" % [facing, deepest])
		input.crouching = false
		deepest = 0.0
		for _frame in 8:
			rig.animate(DT, input)
			deepest = maxf(deepest, _painted_sole_depth(rig))
		check(deepest < 0.65, "leaving a kneel keeps the painted soles above the floor (facing %d, depth %.2f)" % [facing, deepest])
		rig.get_parent().queue_free()
	await frames(1)


func _test_crouch_pose_switches_with_weapon() -> void:
	for facing: int in [-1, 1]:
		var input := RigInput.new()
		var rig := _make("rin", input)
		input.facing = facing
		input.aim_dir = Vector2(facing, 0.0)
		input.crouching = true
		_run(rig, input, 30)
		var knee_height := rig.animator.ground_level() - rig.to_local(rig.bone(&"leg_back_lower").global_position).y
		check(rig.active_pose_parts() == &"kneel", "a held gun uses the dedicated kneel shape")
		rig.set_weapon("")
		input.crouch_uses_kneel = false
		input.melee_grip = true
		var deepest := 0.0
		for _frame in 24:
			rig.animate(DT, input)
			deepest = maxf(deepest, _painted_sole_depth(rig))
		check(rig.active_pose_parts() == &"crouch" and is_zero_approx(rig.animator._kneel_w),
				"switching to melee while crouched swaps the kneeling shape for the squatting one")
		check(rig.animator.ground_level() - rig.to_local(rig.bone(&"leg_back_lower").global_position).y > knee_height + 2.0
				and deepest < 0.65, "the squat raises the rear knee without burying either boot")
		input.melee_grip = false
		_run(rig, input, 4)
		for id: StringName in [&"foot_front", &"foot_back"]:
			var foot := rig.bone(id)
			var pitch := rig.to_local(foot.to_global(Vector2.RIGHT)).y - rig.to_local(foot.global_position).y
			check(absf(_painted_sole_depth(rig, id)) < 0.65 and absf(pitch) < 0.01,
					"an unarmed squat keeps the full %s sole on the floor" % id)
		rig.set_weapon("rifle")
		input.crouch_uses_kneel = true
		_run(rig, input, 24)
		check(rig.active_pose_parts() == &"kneel" and is_equal_approx(rig.animator._kneel_w, 1.0),
				"a return to the firearm restores the kneel")
		rig.get_parent().queue_free()
	await frames(1)


func _test_crouch_walking_plants_steps() -> void:
	for facing: int in [-1, 1]:
		var input := RigInput.new()
		var rig := _make("rin", input)
		input.facing = facing
		input.aim_dir = Vector2(facing, 0.0)
		input.crouching = true
		_run(rig, input, 30)
		input.crouch_walking = true
		input.velocity.x = 60.0 * facing
		_run(rig, input, 12)
		var deepest := 0.0
		var steps := 0
		for i in 72:
			rig.animate(DT, input)
			steps += rig.animator.consume_footfalls()
			deepest = maxf(deepest, _painted_sole_depth(rig))
		check(rig.active_pose_parts() == &"" and steps >= 3 and deepest < 0.75,
			"crouch walk plants both boots and releases the stationary knee pose (facing %d, steps %d, depth %.2f)" % [facing, steps, deepest])
		input.crouch_walking = false
		input.velocity.x = 0.0
		_run(rig, input, 24)
		check(rig.active_pose_parts() == &"kneel", "stopping in crouch returns to the stationary aiming pose")
		rig.get_parent().queue_free()
	await frames(1)


func _test_crouched_gun_muzzle() -> void:
	for facing: int in [-1, 1]:
		var input := RigInput.new()
		var rig := _make("rin", input)
		input.facing = facing
		input.crouching = true
		input.aim_dir = Vector2.DOWN
		var floor_y := rig.skeleton_to_global(Vector2(0.0, rig.animator._dash_floor)).y
		for weapon_id: String in ["rifle", "railgun"]:
			rig.set_weapon(weapon_id)
			input.crouched_muzzle_clearance = 0.0
			_run(rig, input, 30)
			var old_muzzle := rig.muzzle_global()
			input.crouched_muzzle_clearance = (2.75 if weapon_id == "rifle" else 3.75) / rig.body_scale()
			_run(rig, input, 1)
			var muzzle := rig.muzzle_global()
			var weapon := rig.weapon_def()
			var foregrip := (RigLibrary.vec2(weapon["foregrip"]) - RigLibrary.vec2(weapon["grip"])) * rig.weapon_scale()
			check(muzzle.y <= floor_y - input.crouched_muzzle_clearance * rig.body_scale() + 0.01,
					"%s leaves room for the whole projectile head" % weapon_id)
			check(absf(rig.weapon_root().rotation - PI * 0.5) < 0.001,
					"%s holds the barrel along the original aim" % weapon_id)
			check(rig.hand_contact_global(&"front").distance_to(rig.weapon_root().global_position) < 0.025
					and rig.hand_contact_global(&"back").distance_to(rig.weapon_root().to_global(foregrip)) < 0.025,
					"%s retains both grips while clearing the ground" % weapon_id)
			check(absf(muzzle.x - old_muzzle.x) < 6.0, "%s stays close to the original vertical ray while the elbow keeps beside the body (%.2f px)" % [weapon_id, muzzle.x - old_muzzle.x])
		rig.get_parent().queue_free()
	await frames(1)


func _test_walking_and_running_keep_boots_near_floor() -> void:
	for facing: int in [-1, 1]:
		for speed: float in [69.0, 150.0]:
			var input := RigInput.new()
			var rig := _make("rin", input)
			input.facing = facing
			input.aim_dir = Vector2(facing, 0.0)
			_run(rig, input, 36)
			input.velocity.x = speed * facing
			var deepest := 0.0
			for _frame in 120:
				rig.animate(DT, input)
				deepest = maxf(deepest, _painted_sole_depth(rig))
			check(deepest < 0.65, "grounded gait keeps the painted soles above the floor (facing %d, speed %.0f, depth %.2f)" % [facing, speed, deepest])
			rig.get_parent().queue_free()
	await frames(1)


func _painted_sole_depth(rig: CharacterRig, foot_only: StringName = &"") -> float:
	var depth := -INF
	for id: StringName in [&"foot_front", &"foot_back"]:
		if foot_only != &"" and foot_only != id:
			continue
		var foot := rig.bone(id)
		for point: Vector2 in rig.animator._dash_sole:
			depth = maxf(depth, rig.to_local(foot.to_global(point)).y - rig.animator._dash_floor)
	return depth


## 起跳、落地時凜的衣襬與頭髮被注入速度（有資料）；沒有資料的角色完全不動。
func _test_spring_impulses() -> void:
	for skin: String in ["rin", "trooper"]:
		var input := RigInput.new()
		var rig := _make(skin, input)
		_run(rig, input, 120)
		var before: float = 0.0
		for bone_name: StringName in rig.animator._spring_velocity.keys():
			before += absf(rig.animator._spring_velocity[bone_name])
		input.landed = 0.8
		rig.animate(DT, input)
		var after: float = 0.0
		for bone_name: StringName in rig.animator._spring_velocity.keys():
			after += absf(rig.animator._spring_velocity[bone_name])
		if skin == "rin":
			check(after > before + 1.0, "landing kicks rin's coat and hair springs (%.2f → %.2f)" % [before, after])
		else:
			check(absf(after - before) < 0.5, "%s springs are not kicked by landing (%.2f → %.2f)" % [skin, before, after])
		rig.get_parent().queue_free()
	await frames(1)


func _test_node_squash_is_soft() -> void:
	check(PlayerVisual.SQUASH_SCALE <= 0.35, "the sprite squash is a third of the old amount or less (%.2f)" % PlayerVisual.SQUASH_SCALE)


## 落腳事件：跑 2 秒大約每秒 1.9 個週期、3.75 步（NE-208 把步頻從 5.4 降到 3.75，身體才不抖）；事件發生那一格最低的腳底貼著地；站著不動沒有事件。
func _test_footfall_events() -> void:
	var input := RigInput.new()
	var rig := _make("rin", input)
	_run(rig, input, 60)
	check(rig.animator.consume_footfalls() == 0 and not rig.animator.is_stepping(), "standing still makes no footfalls")
	input.run_speed = 150.0
	input.velocity = Vector2(150.0, 0.0)
	_run(rig, input, 30)
	rig.animator.consume_footfalls()
	var total := 0
	var airborne_events := 0
	for i in 120:
		rig.animate(DT, input)
		var count := rig.animator.consume_footfalls()
		total += count
		if count > 0 and _lowest_foot_height(rig.animator) > 1.5:
			airborne_events += 1
	check(rig.animator.is_stepping(), "running reports that the feet are stepping")
	check(total >= 6 and total <= 9, "two seconds of running makes about eight footfalls (%d)" % total)
	check(airborne_events == 0, "every footfall happens when the foot is on the ground (%d did not)" % airborne_events)
	input.velocity = Vector2.ZERO
	_run(rig, input, 60)
	rig.animator.consume_footfalls()
	_run(rig, input, 60)
	check(rig.animator.consume_footfalls() == 0 and not rig.animator.is_stepping(), "stopping ends the footfalls")
	rig.get_parent().queue_free()
	await frames(1)


## 舊敵人角色沒有手掌偏移：雙手武器仍須在兩面向、實際巡邏／滿速步態中維持可達握點。
func _test_legacy_two_hand_grips() -> void:
	var failures: Array[String] = []
	var case_results: Array[String] = []
	var worst := 0.0
	for entry: Dictionary in LEGACY_TWO_HANDERS:
		var skin := str(entry["skin"])
		var weapon := str(entry["weapon"])
		var enemy := load("res://data/enemies/%s.tres" % str(entry["enemy"])) as EnemyData
		check(enemy != null, "%s enemy fixture exists" % str(entry["enemy"]))
		if enemy == null:
			continue
		for facing in [1, -1]:
			for speed in [enemy.move_speed, maxf(40.0, enemy.move_speed * 2.0)]:
				var input := RigInput.new()
				var rig := _make(skin, input)
				rig.set_weapon(weapon)
				input.facing = facing
				input.two_handed = true
				input.run_speed = maxf(40.0, enemy.move_speed * 2.0)
				input.velocity = Vector2(float(facing) * speed, 0.0)
				input.aim_dir = Vector2(float(facing), 0.0)
				var front_max := 0.0
				var back_max := 0.0
				var label := "%s/%s facing %d speed %.1f" % [skin, weapon, facing, speed]
				for frame in 60:
					rig.animate(DT, input)
					var definition := rig.weapon_def()
					var foregrip := (RigLibrary.vec2(definition["foregrip"]) - RigLibrary.vec2(definition["grip"])) * rig.weapon_scale()
					var expected_front: Vector2 = rig.weapon_root().global_position
					var expected_back: Vector2 = rig.weapon_root().global_transform * foregrip
					var front_palm: Vector2 = rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")
					var back_palm: Vector2 = rig.bone(&"hand_back").global_transform * rig.hand_grip_offset(&"hand_back")
					front_max = maxf(front_max, front_palm.distance_to(expected_front))
					back_max = maxf(back_max, back_palm.distance_to(expected_back))
					for chain in [[&"arm_front_upper", &"arm_front_lower", &"hand_front"], [&"arm_back_upper", &"arm_back_lower", &"hand_back"]]:
						var upper := str(chain[0])
						var lower := str(chain[1])
						var hand := str(chain[2])
						var expected_upper := rig.rest(StringName(lower)).length() * absf(rig.global_scale.x)
						var expected_lower := rig.rest(StringName(hand)).length() * absf(rig.global_scale.x)
						var actual_upper := rig.bone(StringName(upper)).global_position.distance_to(rig.bone(StringName(lower)).global_position)
						var actual_lower := rig.bone(StringName(lower)).global_position.distance_to(rig.bone(StringName(hand)).global_position)
						check(absf(actual_upper - expected_upper) < 0.001 and absf(actual_lower - expected_lower) < 0.001, "%s preserves %s bone lengths" % [label, upper])
					worst = maxf(worst, maxf(front_max, back_max))
				if front_max > 0.025 or back_max > 0.025:
					failures.append("%s front %.3f back %.3f" % [label, front_max, back_max])
				case_results.append("%s front=%.3f back=%.3f" % [label, front_max, back_max])
				rig.get_parent().queue_free()
		await frames(1)
	for result: String in case_results:
		print("LEGACY_GRIP " + result)
	check(failures.is_empty(), "legacy two-hand grip gaps stay within 0.025 world px; worst %.3f (%s)" % [worst, "; ".join(failures)])

	# Controls: Rin's authored palm offsets remain engaged; unarmed/two-hand, pistol/offhand,
	# shield/offhand and the NpcAnimator path keep their existing behavior.
	var input := RigInput.new()
	var rin := _make("rin", input)
	rin.set_weapon("rifle")
	input.velocity = Vector2(0.0, 0.0)
	input.run_speed = 150.0
	for frame in 30:
		rin.animate(DT, input)
	var rin_foregrip := (RigLibrary.vec2(rin.weapon_def()["foregrip"]) - RigLibrary.vec2(rin.weapon_def()["grip"])) * rin.weapon_scale()
	var rin_back_palm := rin.bone(&"hand_back").global_transform * rin.hand_grip_offset(&"hand_back")
	var rin_front_palm := rin.bone(&"hand_front").global_transform * rin.hand_grip_offset(&"hand_front")
	check(rin.hand_grip_offset(&"hand_front").length() > 0.0 and rin.hand_grip_offset(&"hand_back").length() > 0.0, "Rin retains authored two-hand palm offsets")
	check(rin_front_palm.distance_to(rin.weapon_root().global_position) < 0.025, "Rin authored front palm still meets rifle grip")
	check(rin_back_palm.distance_to(rin.weapon_root().global_transform * rin_foregrip) < 0.025, "Rin authored back palm still meets rifle foregrip")
	rin.set_weapon("")
	input.two_handed = true
	rin.animate(DT, input)
	check(not rin.weapon_root().visible, "unarmed two-handed input has no visible weapon")
	rin.set_weapon("pistol")
	input.two_handed = false
	rin.animate(DT, input)
	check(rin.hand_grip_offset(&"hand_back") == Vector2.ZERO, "single-hand pistol leaves the supporting hand unattached")
	var pistol_front_palm := rin.bone(&"hand_front").global_transform * rin.hand_grip_offset(&"hand_front")
	check(pistol_front_palm.distance_to(rin.weapon_root().global_position) < 0.025, "single-hand pistol remains attached to Rin's front palm")
	rin.set_weapon("pistol")
	input.shield_forward = true
	input.two_handed = false
	rin.animate(DT, input)
	check(rin.weapon_root().visible and rin.hand_grip_offset(&"hand_back") == Vector2.ZERO, "shield pose keeps pistol visible and left hand outside the two-hand grip")
	var shield_hand := rin.bone(&"hand_back").global_position
	input.shield_forward = false
	rin.animate(DT, input)
	check(shield_hand.distance_to(rin.bone(&"hand_back").global_position) > 1.0, "lowering the shield restores the relaxed offhand pose")
	rin.get_parent().queue_free()

	var npc_holder := Node2D.new()
	runner.get_tree().root.add_child(npc_holder)
	var npc := CharacterRig.new()
	npc_holder.add_child(npc)
	check(npc.setup("old_k", "npc"), "NPC animator fixture builds")
	npc.set_weapon("rifle")
	var npc_input := RigInput.new()
	npc_input.two_handed = false
	for frame in 30:
		npc.animate(DT, npc_input)
	check(not npc.weapon_root().visible, "NPC path continues to suppress weapon display even with a loaded rifle")
	npc_holder.queue_free()
	await frames(1)


## Exercise the real respawn and Story presentation owners with moving springs,
## including a stationary respawn that the 48px teleport detector cannot detect.
func _prime_secondary_motion(rig: CharacterRig) -> HumanoidAnimator:
	var input := RigInput.new()
	input.on_floor = true
	input.facing = 1
	input.velocity = Vector2(180, 0)
	input.run_speed = 180.0
	for tick in 45:
		rig.animate(DT, input)
	var animator := rig.animator as HumanoidAnimator
	check(animator._spring_angle.values().any(func(value: float) -> bool: return absf(value) > 0.03), "real running primes secondary motion before the lifecycle boundary")
	return animator


func _secondary_is_rest(animator: HumanoidAnimator) -> bool:
	for spring in animator._springs:
		var key := animator._spring_key(spring)
		var neutral := clampf(float(spring.get("rest", 0.0)), float(spring.get("min", HumanoidAnimator.SPRING_MIN)), float(spring.get("max", HumanoidAnimator.SPRING_MAX)))
		if not is_equal_approx(animator._spring_angle[key], neutral) or not is_zero_approx(animator._spring_velocity[key]):
			return false
	return true


func _test_secondary_motion_lifecycle() -> void:
	var level := await start_level(EnemySuiteBase.map_data())
	var player := level.player
	player.set_physics_process(false)
	player._visual.set_physics_process(false)
	player.facing = 1
	player.aim_dir = Vector2.RIGHT
	var rig := player._visual.rig
	var at := player.global_position
	var animator := _prime_secondary_motion(rig)
	player.play_respawn_fx()
	check(player.global_position == at and _secondary_is_rest(animator), "respawn at the same position immediately retires the previous hair and cloth momentum")
	var previous_skip := Story.auto_skip
	Story.auto_skip = false
	var stage := &"test_secondary_motion_stage"
	Story._scenes[String(stage)] = {"mode": "animated", "steps": [{"do": "scene", "id": "ch2_guest_book_room"}, {"do": "wait", "time": 30.0}]}
	_prime_secondary_motion(rig)
	Story.play(stage)
	await frames(2)
	check(Story.is_cinematic_active() and _secondary_is_rest(animator), "actual stage entry resets springs before the world resumes")
	_prime_secondary_motion(rig)
	Story.reset_active_presentation(&"motion_fixture_cancel")
	check(_secondary_is_rest(animator), "cancelling the actual stage resets springs while the old world is still stationary")
	Story.play(stage)
	await frames(2)
	_prime_secondary_motion(rig)
	Story.skip_cinematic()
	var end_deadline := Time.get_ticks_msec() + 3000
	while Story.is_cinematic_active() and Time.get_ticks_msec() < end_deadline:
		await frames(1)
	check(not Story.is_cinematic_active() and _secondary_is_rest(animator), "normal stage completion retires hidden animation momentum")
	_prime_secondary_motion(rig)
	player._visual.set_interacting(true)
	check(_secondary_is_rest(animator), "map reading entry resets secondary momentum")
	_prime_secondary_motion(rig)
	player._visual.set_interacting(false)
	check(_secondary_is_rest(animator), "map reading return resets secondary momentum")
	check(Story.can_replay(stage), "normal completion earned replay eligibility through the actual story owner")
	if Story.can_replay(stage):
		check(Story.replay(stage), "the completed fixture starts its actual read-only replay")
		await frames(2)
		_prime_secondary_motion(rig)
		Story.stop_replay()
		end_deadline = Time.get_ticks_msec() + 3000
		while Story.is_replaying() and Time.get_ticks_msec() < end_deadline:
			await frames(1)
		check(not Story.is_replaying() and _secondary_is_rest(animator), "returning from actual replay retires the old secondary momentum")
	var radio := &"test_secondary_motion_radio"
	Story._scenes[String(radio)] = {"mode": "radio", "lines": [{"speaker": "rin", "text": "一般通訊不重設角色動態。"}]}
	_prime_secondary_motion(rig)
	var angles := animator._spring_angle.duplicate()
	var velocities := animator._spring_velocity.duplicate()
	Story.play(radio)
	check(animator._spring_angle == angles and animator._spring_velocity == velocities, "ordinary radio keeps the ongoing secondary simulation")
	Story.reset_active_presentation(&"motion_fixture_cleanup")
	Story._scenes.erase(String(radio))
	Story._scenes.erase(String(stage))
	Story.auto_skip = previous_skip
	await end_level(level)


## 空手雙腳蹲（NE-394）：上身前傾壓在腳上、骨盆更低、前臂放到膝上，腳仍踩在地面；持槍的單膝跪不受影響；資料壞掉時沿用原本的垂放。
func _test_unarmed_squat() -> void:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rin := CharacterRig.new()
	holder.add_child(rin)
	check(rin.setup("rin"), "the protagonist rig builds for the squat check")
	# 對照組：同一個角色、同樣的時間與換武器，但從頭到尾沒蹲過；待機本身會呼吸與換重心，起身後要和它比，不是和某一格的自己比。
	var control := CharacterRig.new()
	holder.add_child(control)
	control.setup("rin")
	rin.set_weapon("")
	control.set_weapon("")
	var input := RigInput.new()
	input.on_floor = true
	input.two_handed = false
	var steady := RigInput.new()
	steady.on_floor = true
	steady.two_handed = false
	for i in 60:
		rin.animate(DT, input)
		control.animate(DT, steady)
	var standing_chest := rin.bone(&"chest").global_rotation
	var standing_hand := rin.bone(&"hand_front").global_position
	var standing_hip := rin.bone(&"hip").global_position.y
	var standing_foot := maxf(rin.bone(&"foot_front").global_position.y, rin.bone(&"foot_back").global_position.y)
	input.crouching = true
	input.crouch_uses_kneel = false
	for i in 90:
		rin.animate(DT, input)
		control.animate(DT, steady)
	var squat_chest := rin.bone(&"chest").global_rotation
	var squat_hand := rin.bone(&"hand_front").global_position
	var knee := rin.bone(&"leg_front_lower").global_position
	check(squat_chest - standing_chest > 0.2, "the unarmed squat leans the torso forward over the feet (%.2f rad)" % (squat_chest - standing_chest))
	check(rin.bone(&"hip").global_position.y - standing_hip > 8.0, "the hips sink lower than the old half squat")
	check(squat_hand.distance_to(knee) < 11.0 and squat_hand.x > rin.bone(&"hip").global_position.x and squat_hand.y < knee.y + 1.0,
			"the front forearm rests on the front knee instead of hanging straight down (%.1f px from the knee)" % squat_hand.distance_to(knee))
	check(squat_hand.distance_to(standing_hand) > 6.0, "the arm visibly leaves its hanging position in the squat")
	var squat_foot := maxf(rin.bone(&"foot_front").global_position.y, rin.bone(&"foot_back").global_position.y)
	check(absf(squat_foot - standing_foot) < 1.0, "both feet stay on the ground in the squat (%.2f px)" % (squat_foot - standing_foot))
	rin.set_weapon("rifle")
	control.set_weapon("rifle")
	input.two_handed = true
	steady.two_handed = true
	input.crouch_uses_kneel = true
	for i in 90:
		rin.animate(DT, input)
		control.animate(DT, steady)
	check(rin.bone(&"chest").global_rotation < squat_chest - 0.1, "the armed kneel keeps its upright torso")
	rin.set_weapon("")
	control.set_weapon("")
	input.two_handed = false
	steady.two_handed = false
	input.crouching = false
	for i in 120:
		rin.animate(DT, input)
		control.animate(DT, steady)
	var apart := rin.bone(&"hand_front").global_position.distance_to(control.bone(&"hand_front").global_position)
	check(apart < 0.75 and is_zero_approx((rin.animator as HumanoidAnimator)._squat_support),
			"standing up returns the arm to the same hang as a character that never squatted (%.2f px apart)" % apart)
	check(HumanoidAnimator._read_squat_arms({"arms": [0.1, -0.9, 0.0, -0.8]}, "test_no_such_enemy").size() == 4, "four finite squat arm angles are accepted")
	check(HumanoidAnimator._read_squat_arms({"arms": [0.1, "x", 0.0, 0.0]}, "test_no_such_enemy").is_empty()
			and HumanoidAnimator._read_squat_arms({"chest": 0.3}, "test_no_such_enemy").is_empty()
			and HumanoidAnimator._read_squat_arms(null, "test_no_such_enemy").is_empty(),
			"broken or missing squat arm data keeps the normal arm hang")
	var plain := CharacterRig.new()
	holder.add_child(plain)
	if plain.setup("trooper"):
		check((plain.animator as HumanoidAnimator)._squat_arms.is_empty(), "characters without squat data are unchanged")
	holder.queue_free()
	await frames(1)


## 前臂格擋的架勢（NE-395）：支撐手抬到肩線以上擋在身前、站定時壓低重心且腳不離地、收下巴；沒有資料的角色沿用原本的數值；資料壞掉時逐項退回預設。
func _test_guard_brace() -> void:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rin := CharacterRig.new()
	holder.add_child(rin)
	check(rin.setup("rin"), "the protagonist rig builds for the guard check")
	rin.set_weapon("rifle")
	var input := RigInput.new()
	input.on_floor = true
	input.two_handed = true
	for i in 60:
		rin.animate(DT, input)
	var standing_hip := rin.bone(&"hip").global_position.y
	var standing_head := rin.bone(&"head").global_rotation
	var standing_foot := maxf(rin.bone(&"foot_front").global_position.y, rin.bone(&"foot_back").global_position.y)
	input.blocking = true
	input.shield_forward = true
	input.shield_pose_weight = 1.0
	input.forearm_brace = true
	input.hand_grip_back = true
	input.guard_firearm_weight = 1.0
	for i in 90:
		rin.animate(DT, input)
	var shoulder := rin.bone(&"arm_back_upper").global_position
	var wrist := rin.bone(&"hand_back").global_position
	var hip := rin.bone(&"hip").global_position
	check(wrist.y < shoulder.y - 1.0 and wrist.x > shoulder.x + 4.0,
			"the guarding forearm is raised in front of the upper body, above the shoulder line (%s)" % (wrist - shoulder))
	check(hip.y - standing_hip > 1.5, "holding the guard lowers the centre of gravity (%.2f px)" % (hip.y - standing_hip))
	var guard_foot := maxf(rin.bone(&"foot_front").global_position.y, rin.bone(&"foot_back").global_position.y)
	check(absf(guard_foot - standing_foot) < 1.0, "the feet stay planted while guarding (%.2f px)" % (guard_foot - standing_foot))
	check(rin.bone(&"head").global_rotation > standing_head + 0.05, "the chin tucks behind the forearm")
	check(wrist.y < rin.weapon_root().global_position.y - 6.0, "the raised guard stays clear above the stowed weapon")
	input.blocking = false
	input.shield_forward = false
	input.shield_pose_weight = 0.0
	input.hand_grip_back = false
	input.guard_firearm_weight = 0.0
	for i in 90:
		rin.animate(DT, input)
	check(absf(rin.bone(&"hip").global_position.y - standing_hip) < 0.75, "releasing the guard returns to the standing height")
	var animator := rin.animator as HumanoidAnimator
	var defaults: Dictionary = (HumanoidAnimator.DEFAULT_MOTION["block"] as Dictionary)["brace"]
	check(animator._brace_wrist != Vector2(float(defaults["wrist"][0]), float(defaults["wrist"][1])) and animator._brace_hip_drop > 0.0,
			"the protagonist has her own guard stance data")
	animator._read_brace({"wrist": [1.0], "angle": "x", "hip_drop": NAN}, "test_no_such_enemy")
	check(animator._brace_wrist == Vector2(float(defaults["wrist"][0]), float(defaults["wrist"][1]))
			and is_equal_approx(animator._brace_angle, float(defaults["angle"])) and is_zero_approx(animator._brace_hip_drop),
			"each broken guard value falls back to its default")
	var plain := CharacterRig.new()
	holder.add_child(plain)
	if plain.setup("trooper"):
		var other := plain.animator as HumanoidAnimator
		check(other._brace_wrist == Vector2(float(defaults["wrist"][0]), float(defaults["wrist"][1])) and is_zero_approx(other._brace_hip_drop)
				and is_zero_approx(other._brace_head), "characters without guard stance data keep the original brace")
	holder.queue_free()
	await frames(1)


## 飄逸的頭髮（NE-396）：站著不動時髮束也會緩慢飄動，髮根與髮梢、兩片頭髮不同步；彎曲量在上下限內；壞資料會被指出。
func _test_flowing_hair() -> void:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rin := CharacterRig.new()
	holder.add_child(rin)
	check(rin.setup("rin"), "the protagonist rig builds for the hair check")
	rin.set_weapon("rifle")
	var animator := rin.animator as HumanoidAnimator
	var limits := {}
	for spring in rin.springs():
		limits[StringName(str(spring.get("id", spring.get("bone", ""))))] = Vector2(float(spring.get("min", -1.0)), float(spring.get("max", 1.0)))
	var ids: Array[StringName] = [&"hair_1", &"hair_2"]
	var bound := true
	for id in ids:
		bound = bound and animator._spring_angle.has(id) and limits.has(id)
	check(bound and rin.hair != null and rin.hair.pieces.size() == 2, "both hair pieces follow one strand on top of their bones")
	if not bound:
		holder.queue_free()
		return
	var input := RigInput.new()
	input.on_floor = true
	for i in 120:
		rin.animate(DT, input)
	var series := {}
	for id in ids:
		series[id] = []
	for i in 600:
		rin.animate(DT, input)
		for id in ids:
			(series[id] as Array).append(float(animator._spring_angle[id]))  # Array 是參照；Packed 陣列放進字典再取出來是複本
	var within := true
	for id in ids:
		var values: Array = series[id]
		var low := INF
		var high := -INF
		for value: float in values:
			low = minf(low, value)
			high = maxf(high, value)
		var limit: Vector2 = limits[id]
		within = within and low >= limit.x - 0.0001 and high <= limit.y + 0.0001
	check(within, "every hair spring stays within its angle limits")
	check(not HumanoidAnimator.spring_problem({"bone": "hair_1", "wind_rate": "x"}).is_empty()
			and not HumanoidAnimator.spring_problem({"bone": "hair_1", "wind_gust": NAN}).is_empty()
			and HumanoidAnimator.spring_problem({"bone": "hair_1", "wind_rate": 0.5, "wind_phase": -1.0, "wind_gust": 0.8}).is_empty(),
			"broken breeze values are reported and valid ones accepted")
	_check_strand(rin, input)
	holder.queue_free()
	await frames(1)


## 馬尾是一條會自己跟上的髮束（NE-709）：站著飄、跑起來往後、停下時髮尾比根部晚到、三綹不同步；不折、不抖、不往臉前面甩。
func _check_strand(rin: CharacterRig, input: RigInput) -> void:
	var hair := rin.hair
	var ends: Array[int] = []
	for i in hair._count:
		if is_equal_approx(hair._along[i], hair._along[-1]):
			ends.append(i)
	check(ends.size() == HairStrand.LOCKS, "the ponytail ends in %d locks" % HairStrand.LOCKS)
	var sharpest := 0.0
	var forward := 0.0
	var shake := 0.0
	var apart := 0.0
	var still := Vector2(INF, -INF)
	var root_back := -1  # 停下後根部、髮尾各在第幾格回到一半
	var tip_back := -1
	var root_at := 0.0
	var tip_at := 0.0
	var was := 0.0
	var was_step := 0.0
	var curl := 0.0  # 跑步時同一格裡，髮束各節的方向最多差多少
	var runs := [PackedFloat32Array(), PackedFloat32Array()]  # 跑步時中段、髮尾的方向
	var past := INF
	var settled := Vector2(INF, -INF)
	for i in 420:
		input.velocity.x = 210.0 if i >= 120 and i < 240 else 0.0
		if i == 330:
			input.facing = -input.facing
		rin.animate(DT, input)
		for joint in hair._count:
			var up := hair._parent[joint]
			if up >= 0:
				sharpest = maxf(sharpest, absf(hair._shown[joint] - hair._shown[up]))
			forward = maxf(forward, -hair._shown[joint])
		apart = maxf(apart, absf(hair._shown[ends[0]] - hair._shown[ends[2]]))
		var tip := hair._shown[ends[1]]
		if i < 120:
			still = Vector2(minf(still.x, tip), maxf(still.y, tip))
			if i > 2:
				shake = maxf(shake, absf(tip - was - was_step))
		was_step = tip - was
		was = tip
		if i >= 170 and i < 240:
			var line := hair._shown.slice(0, int(hair._tune["joints"]))
			curl = maxf(curl, Array(line).max() - Array(line).min())
			runs[0].append(hair._shown[2])
			runs[1].append(hair._shown[int(hair._tune["joints"]) - 1])
		elif i >= 240 and i < 300:
			past = minf(past, tip)
		elif i >= 306 and i < 330:
			settled = Vector2(minf(settled.x, tip), maxf(settled.y, tip))
		if i == 239:
			root_at = hair._shown[0]
			tip_at = tip
		if i > 239 and i < 330:
			if root_back < 0 and hair._shown[0] < root_at * 0.5:
				root_back = i
			if tip_back < 0 and tip < tip_at * 0.5:
				tip_back = i
	var left := settled.y - settled.x
	var late := _wave_lag(runs[0], runs[1]) * DT
	check(sharpest <= float(hair._tune["bend"]) + 0.001, "no two joints of the strand fold sharply (%.2f rad)" % sharpest)
	check(forward < 1.1, "the strand never swings up in front of her face (%.2f rad)" % forward)
	check(curl > 0.45, "at a run the tail bends in waves, it is not a straight board (%.2f rad between its joints)" % curl)
	check(late > 0.1 and late < 0.3, "a wave takes a moment to reach the tips (%.2f s)" % late)
	check(past < settled.x - 0.3, "when she stops the tail swings forward past where it hangs (%.2f rad)" % past)
	check(left < 0.35, "about a second later it is nearly still again (%.2f rad)" % left)
	check(still.y - still.x > 0.05, "the tips drift in a light breeze while she stands (%.2f rad)" % (still.y - still.x))
	check(shake < 0.004, "the drift is smooth, not a shiver (%.4f rad per frame squared)" % shake)
	check(apart > 0.05, "the locks do not move as one piece (%.2f rad apart)" % apart)
	check(root_at > 0.3 and tip_back > root_back and root_back > 0, "after she stops the tips settle later than the root (frame %d, then %d)" % [root_back, tip_back])
	for piece in hair.pieces:
		var area := piece.draw_area()
		check(Array(RigPartMesh.drawn_points(piece)).all(func(point: Vector2) -> bool: return point.is_finite() and area.has_point(point)), "%s stays inside the area the engine culls by" % piece.name)
	check(HairStrand.create(null, {}, "test") == null and HairStrand.create({"bones": ["none", "none"]}, {}, "test") == null, "a rig without a usable strand keeps its plain hair")


## 後面那一串比前面那一串晚幾格（錯開幾格時最像）。
func _wave_lag(first: PackedFloat32Array, second: PackedFloat32Array) -> int:
	var best := 0
	var most := -INF
	for lag in 24:
		var like := _series_correlation(Array(first.slice(0, first.size() - lag)), Array(second.slice(lag)))
		if like > most:
			most = like
			best = lag
	return best


func _series_correlation(a: Array, b: Array) -> float:
	var n := mini(a.size(), b.size())
	if n < 2:
		return 1.0
	var mean_a := 0.0
	var mean_b := 0.0
	for i in n:
		mean_a += float(a[i])
		mean_b += float(b[i])
	mean_a /= n
	mean_b /= n
	var cov := 0.0
	var var_a := 0.0
	var var_b := 0.0
	for i in n:
		var da := float(a[i]) - mean_a
		var db := float(b[i]) - mean_b
		cov += da * db
		var_a += da * da
		var_b += db * db
	return cov / sqrt(maxf(var_a * var_b, 0.0000001))
