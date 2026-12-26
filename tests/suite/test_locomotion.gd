class_name LocomotionSuite
extends TestSuite
## 主角的移動動作量測（NE-208）：以固定速度走、跑，量骨盆上下起伏的幅度、頻率、平滑度與腳滑步，
## 門檻依據 design/12-cast-redraw/LOCOMOTION_REFERENCE.md 第 6 節（長度以站立骨盆高度 L 為單位）。
## 敵人（腳踩實地的人形）只檢查起伏與腳滑（NE-209）；要看完整數字用 tools/rig_locomotion_report.tscn --skin=。

const SKIN := "rin"
## 主角的滿速。
const RUN_SPEED := 150.0
## 量測的速度：慢走、走、慢跑、衝刺邊緣、滿速。
const SPEEDS: Array[float] = [30.0, 70.0, 105.0, 135.0, 150.0]
## 起伏幅度（峰谷，以 L 計）上限：業界走 0.03–0.06、跑 0.06–0.09（見參考文件第 2 節）。
const MAX_PP_L := 0.09
## 高於 3 倍主頻率的能量比例：越小越平滑。
const MAX_HF := 0.05
## 垂直加速度峰值相對於同幅度純正弦的倍率。
const MAX_ACC_RATIO := 3.5
## 單格骨盆高度的最大變化（以 L 計）。
const MAX_FRAME_STEP_L := 0.02
## 踩地的腳在世界座標的最大滑動（以 L 計）。
const MAX_SLIDE_L := 0.03
## 步頻（每秒幾步）的合理範圍：走 1.4–2.4、跑 2.4–5。
const MIN_STEP_HZ := 1.0
const MAX_STEP_HZ := 4.5


func run() -> void:
	await _test_motion_data()
	await _test_grounded_handoffs()
	await _test_gait_is_smooth()
	await _test_stride_scales_with_speed()
	await _test_grounded_characters()
	await _test_walking_posture()
	await _test_step_rate()
	await _test_even_steps()
	await _test_protagonist_jog_control()
	await _test_crouch_walk()
	await _test_free_hand()


## Idle and gait must share a planted transition, including actual lunge-sized body offsets.
func _test_grounded_handoffs() -> void:
	var audit := preload("res://tests/helpers/gait_handoff_audit.gd")
	var broken := preload("res://tests/helpers/broken_gait_handoff.gd")
	for facing in [-1, 1]:
		for body in [Vector3.ZERO, Vector3(14, 5, 0.35)]:
			var rig := _make()
			var result: Dictionary = audit.measure(rig, facing, body)
			var label := "facing %d, body %s" % [facing, str(body)]
			check(float(result["leg_pop"]) <= audit.MAX_LEG_STEP, "%s: idle/run/idle leg changes stay within %.2f rad (%.3f)" % [label, audit.MAX_LEG_STEP, result["leg_pop"]])
			check(float(result["penetration"]) <= audit.MAX_PENETRATION, "%s: grounded foot anchors do not cross the floor (%.3f px)" % [label, result["penetration"]])
			_free(rig)
			await frames(1)
			var control := _make()
			control.animator = broken.new(control)
			var failure: Dictionary = audit.measure(control, facing, body)
			check(not bool(failure["accepted"]), "%s: the same audit rejects a deliberately lost idle contact target" % label)
			_free(control)
			await frames(1)


func _make(skin := SKIN) -> CharacterRig:
	var holder := Node2D.new()
	runner.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	check(rig.setup(skin), "rig builds: %s" % skin)
	return rig


func _free(rig: CharacterRig) -> void:
	rig.get_parent().queue_free()


## 主角的資料啟用等高跑法與步長縮放；預設值不啟用，所以其他角色不受影響。
func _test_motion_data() -> void:
	var defaults: Dictionary = HumanoidAnimator.DEFAULT_MOTION["move"]
	check(float(defaults["level"]) == 0.0 and float(defaults["stride_exp"]) == 0.0, "the new gait fields are off by default")
	var motion := HumanoidAnimator._load_motion(SKIN)
	var move: Dictionary = motion["move"]
	check(float(move["level"]) > 0.0 and float(move["stride_exp"]) > 0.0, "%s uses the level gait with speed-scaled strides" % SKIN)
	check(float(move["bounce"]) + float(move["rise"]) <= MAX_PP_L * 27.0, "%s's designed bob stays inside the budget (%.1f px)" % [SKIN, float(move["bounce"]) + float(move["rise"])])
	await frames(1)


## 各速度的量測都在門檻內：幅度小、單一頻率、沒有高頻抖動、腳不滑。
func _test_gait_is_smooth() -> void:
	var rig := _make()
	var leg := absf(rig.rest(&"hip").y)
	for speed in SPEEDS:
		var r := LocomotionAudit.measure(rig, speed, RUN_SPEED)
		var label := "%s at %.0f px/s" % [SKIN, speed]
		check(float(r["pp_l"]) <= MAX_PP_L, "%s: the pelvis moves %.3f L peak to peak (limit %.2f)" % [label, r["pp_l"], MAX_PP_L])
		check(float(r["hf"]) <= MAX_HF, "%s: the pelvis motion has no high-frequency shake (%.3f of the energy)" % [label, r["hf"]])
		check(float(r["acc_ratio"]) <= MAX_ACC_RATIO, "%s: the vertical acceleration is %.1fx a pure sine (limit %.1f)" % [label, r["acc_ratio"], MAX_ACC_RATIO])
		check(float(r["frame_step"]) <= MAX_FRAME_STEP_L * leg, "%s: the pelvis changes %.2f px per frame at most" % [label, r["frame_step"]])
		check(float(r["slide_l"]) <= MAX_SLIDE_L, "%s: a planted foot slides %.3f L (limit %.2f)" % [label, r["slide_l"], MAX_SLIDE_L])
		check(float(r["f_main"]) >= MIN_STEP_HZ and float(r["f_main"]) <= MAX_STEP_HZ, "%s: the bob repeats %.2f times a second (one per step)" % [label, r["f_main"]])
		check(float(r["head_pp"]) <= float(r["pp"]) * 1.5 + 0.2, "%s: the head moves no more than the pelvis (%.2f vs %.2f px)" % [label, r["head_pp"], r["pp"]])
	_free(rig)
	await frames(1)


## 慢走的步頻不比全速跑快；從走換到跑步頻只會變快，跑起來之後維持在同一個範圍、不隨速度亂跳。
func _test_stride_scales_with_speed() -> void:
	var rig := _make()
	var rates: Array[float] = []
	for speed in [30.0, 60.0, 90.0, 120.0, 150.0]:
		rates.append(float(LocomotionAudit.measure(rig, speed, RUN_SPEED)["f_main"]))
	check(rates[0] < rates[4], "a slow walk steps slower than a full run (%.2f vs %.2f Hz)" % [rates[0], rates[4]])
	check(rates[0] <= rates[1] and rates[1] <= rates[2], "going from a walk to a run only quickens the step (%.2f → %.2f → %.2f Hz)" % [rates[0], rates[1], rates[2]])
	for i in range(3, rates.size()):
		check(absf(rates[i] - rates[i - 1]) <= 0.5, "the step rate stays steady once the stride has grown (%.2f → %.2f Hz)" % [rates[i - 1], rates[i]])
	_free(rig)
	await frames(1)


## 所有腳踩實地（art/motion 的 grounding）的角色：走與跑的骨盆起伏不超過門檻、踩地的腳不滑。
func _test_grounded_characters() -> void:
	var checked := 0
	for file in DirAccess.get_files_at("res://art/motion"):
		if not file.ends_with(".json"):
			continue
		var skin := file.get_basename()
		if skin == SKIN or not bool(HumanoidAnimator._load_motion(skin).get("grounding", false)):
			continue
		var holder := Node2D.new()
		runner.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		if not rig.setup(skin):
			holder.queue_free()
			continue
		checked += 1
		for speed in [60.0, 120.0]:
			var r := LocomotionAudit.measure(rig, speed, speed)
			check(float(r["pp_l"]) <= MAX_PP_L, "%s at %.0f px/s: the pelvis moves %.3f L peak to peak (limit %.2f)" % [skin, speed, r["pp_l"], MAX_PP_L])
			check(float(r["slide_l"]) <= MAX_SLIDE_L, "%s at %.0f px/s: a planted foot slides %.3f L (limit %.2f)" % [skin, speed, r["slide_l"], MAX_SLIDE_L])
		holder.queue_free()
		await frames(1)
	check(checked >= 8, "the grounded enemies were measured (%d)" % checked)


## 走路的姿勢（NE-480）：每個有動作資料的角色以自己實際走路的速度走一段，骨盆不能太低、支撐中段膝蓋不能彎太深、
## 兩腳要邁得開、上身不能後仰——擋住「坐在看不見的椅子上往前挪」那種步態（迷彩獵手、狙擊手曾經如此）。
## 門檻與速度見 GaitLimits；也用一份故意改壞的動作資料確認擋得住。主角另外由上面的主角項目管。
func _test_walking_posture() -> void:
	var speeds := GaitLimits.walk_speeds()
	var checked := 0
	for file in DirAccess.get_files_at("res://art/motion"):
		if not file.ends_with(".json"):
			continue
		var skin := file.get_basename()
		var holder := Node2D.new()
		runner.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		if not rig.setup(skin):
			holder.queue_free()
			continue
		checked += 1
		if skin == GaitLimits.PROTAGONIST:
			check(_protagonist_problems(rig).is_empty(), "%s walks no lower than her own stance and jogs no lower than her run: %s" % [skin, "; ".join(_protagonist_problems(rig))])
		else:
			var pace: Array = GaitLimits.pace_for(skin, speeds)
			var problems := GaitLimits.problems(LocomotionAudit.measure(rig, float(pace[0]), float(pace[1])), skin)
			check(problems.is_empty(), "%s walks upright at %.0f px/s: %s" % [skin, pace[0], "; ".join(problems)])
		holder.queue_free()
		await frames(1)
	check(checked >= 30, "every character with motion data was measured walking (%d)" % checked)
	# 負控制：把迷彩獵手改回等高跑法、不隨速度縮步長（修正前的資料），同一組檢查要擋下來。
	var holder := Node2D.new()
	runner.add_child(holder)
	var bad := CharacterRig.new()
	holder.add_child(bad)
	check(bad.setup("stalker"), "rig builds: stalker (negative control)")
	var animator := bad.animator as HumanoidAnimator
	animator._motion = animator._motion.duplicate(true)  # 同一個角色共用一份，不能改到別的骨架
	animator._slow = null  # 修正前沒有另外的走路步態
	var move: Dictionary = animator._motion["move"]
	move["level"] = 1.0
	move["level_from"] = 0.0
	move["stride_exp"] = 0.0
	move["stride"] = 56.0
	var pace: Array = GaitLimits.pace_for("stalker", speeds)
	check(not GaitLimits.problems(LocomotionAudit.measure(bad, float(pace[0]), float(pace[1])), "stalker").is_empty(),
			"the old crouched stalker gait is rejected")
	holder.queue_free()
	await frames(1)



## 步頻（NE-615）：任何會走的外觀，慢走與全速都不踩碎步。敵人用自己的走路速度與跑速；其他人用遊戲裡那套人物動畫慢走，再跑滿速。
func _test_step_rate() -> void:
	var speeds := GaitLimits.walk_speeds()
	var checked := 0
	for file in DirAccess.get_files_at("res://art/motion"):
		if not file.ends_with(".json"):
			continue
		var skin := file.get_basename()
		var fighter: bool = speeds.has(skin) or skin == SKIN
		var holder := Node2D.new()
		runner.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		if not rig.setup(skin, "" if fighter else "npc"):
			holder.queue_free()
			continue
		checked += 1
		var pace: Array = GaitLimits.pace_for(skin, speeds)
		var stroll := float(pace[0]) if fighter else GaitLimits.STROLL * rig.animator._leg_length
		var walk := float(LocomotionAudit.measure(rig, stroll, float(pace[1]))["step_rate"])
		var run := float(LocomotionAudit.measure(rig, float(pace[1]), float(pace[1]))["step_rate"])
		check(walk > 0.5 and walk <= GaitLimits.MAX_WALK_STEP_RATE, "%s walks at %.0f px/s with %.2f steps a second (limit %.1f)" % [skin, stroll, walk, GaitLimits.MAX_WALK_STEP_RATE])
		check(run > 0.5 and run <= GaitLimits.MAX_RUN_STEP_RATE, "%s runs at %.0f px/s with %.2f steps a second (limit %.1f)" % [skin, pace[1], run, GaitLimits.MAX_RUN_STEP_RATE])
		holder.queue_free()
		await frames(1)
	check(checked >= 30, "every character with motion data had its steps counted (%d)" % checked)
	# 資料寫得太小步（修正前的敵人）也不會踩成碎步；凜慢走時左右兩步一樣久、一直有一隻腳在地上。
	var tiny := _make()
	tiny.animator._motion = tiny.animator._motion.duplicate(true)  # 同一個角色共用一份，不能改到別的骨架
	(tiny.animator._motion["move"] as Dictionary)["stride"] = 20.0
	check(float(LocomotionAudit.measure(tiny, RUN_SPEED, RUN_SPEED)["step_rate"]) <= GaitLimits.MAX_RUN_STEP_RATE, "a stride that is far too small in the data is widened instead of pattering")
	_free(tiny)
	var rig := _make()
	var input := RigInput.new()
	input.facing = 1
	input.on_floor = true
	input.run_speed = RUN_SPEED
	input.velocity = Vector2(56.0, 0.0)
	var landed: Array[int] = []
	var airborne := 0
	for i in 420:
		var before: Array = rig.animator._was_stance.duplicate()
		rig.animate(LocomotionAudit.DT, input)
		if i < 90:
			continue
		var now: Array = rig.animator._was_stance
		airborne += int(not now[0] and not now[1])
		if now[0] and not before[0] or now[1] and not before[1]:
			landed.append(i)
	var gaps: Array[int] = []
	for i in range(1, landed.size()):
		gaps.append(landed[i] - landed[i - 1])
	check(gaps.size() >= 8 and gaps.max() - gaps.min() <= 1, "both feet take the same time per step at a slow walk (%d to %d frames)" % [gaps.min(), gaps.max()])
	check(airborne == 0, "a slow walk always has a foot on the ground")
	_free(rig)
	await frames(1)


## 每種走法每一步都一樣久（NE-615）：戰鬥時走、過場裡走、提著重物走、凜蹲著走；過場與蹲走也不能換腳太快。
func _test_even_steps() -> void:
	var speeds := GaitLimits.walk_speeds()
	for file in DirAccess.get_files_at("res://art/motion"):
		if not file.ends_with(".json"):
			continue
		var skin := file.get_basename()
		if (speeds.has(skin) or skin == SKIN) and not GaitLimits.NEVER_WALKS_IN_COMBAT.has(skin):
			var fighter := _make(skin)
			var pace: Array = GaitLimits.pace_for(skin, speeds)
			_check_steps("%s in combat" % skin, LocomotionAudit.measure(fighter, float(pace[0]), float(pace[1])), float(pace[0]))
			_free(fighter)
		var holder := Node2D.new()
		runner.add_child(holder)
		var actor := CharacterRig.new()
		holder.add_child(actor)
		if actor.setup(skin, "npc"):
			for leg_speed: float in [GaitLimits.STROLL, GaitLimits.BRISK]:
				var speed := leg_speed * actor.animator._leg_length
				for load: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
					_check_steps("%s in a scene, carrying %s" % [skin, load], LocomotionAudit.measure(actor, speed, GaitLimits.ACTOR_RUN, false, false, load), speed)
		holder.queue_free()
		await frames(1)
	var rig := _make()
	for speed: float in [20.0, 40.0, 60.0]:
		_check_steps("%s crouched" % SKIN, LocomotionAudit.measure(rig, speed, RUN_SPEED, true), speed)
	_free(rig)
	check(LocomotionAudit.unevenness(PackedFloat32Array([0, 21, 48, 69, 96])) > GaitLimits.MAX_STEP_UNEVEN, "a walk with one quick and one slow step is rejected")
	check(LocomotionAudit.unevenness(PackedFloat32Array([0, 24, 47, 71, 95])) <= GaitLimits.MAX_STEP_UNEVEN, "a walk that is one frame off is accepted")


func _check_steps(label: String, r: Dictionary, speed: float) -> void:
	check(float(r["step_uneven"]) <= GaitLimits.MAX_STEP_UNEVEN, "%s at %.0f px/s: steps differ by %.0f%% (limit %.0f%%)" % [label, speed, 100.0 * float(r["step_uneven"]), 100.0 * GaitLimits.MAX_STEP_UNEVEN])
	check(float(r["step_rate"]) <= GaitLimits.MAX_WALK_STEP_RATE, "%s at %.0f px/s: %.2f steps a second (limit %.1f)" % [label, speed, r["step_rate"], GaitLimits.MAX_WALK_STEP_RATE])


## 主角（NE-481）：慢走不低於她自己的持槍站姿；90～120 的小跑骨盆不低於滿速跑。
func _protagonist_problems(rig: CharacterRig) -> PackedStringArray:
	var stance := LocomotionAudit.measure(rig, 0.5, GaitLimits.PROTAGONIST_RUN)
	var walks: Array = []
	for speed in GaitLimits.PROTAGONIST_WALK:
		walks.append(LocomotionAudit.measure(rig, speed, GaitLimits.PROTAGONIST_RUN))
	var jogs: Array = []
	for speed in GaitLimits.PROTAGONIST_JOG:
		jogs.append(LocomotionAudit.measure(rig, speed, GaitLimits.PROTAGONIST_RUN))
	return GaitLimits.protagonist_problems(stance, walks, jogs)


## 負控制（NE-481）：凜跑步時腿伸不直、骨盆整個壓低，小跑段的檢查要擋下來。
func _test_protagonist_jog_control() -> void:
	var rig := _make()
	var animator := rig.animator as HumanoidAnimator
	animator._motion = animator._motion.duplicate(true)  # 同一個角色共用一份，不能改到別的骨架
	var move: Dictionary = animator._motion["move"]
	move["reach"] = 0.9
	check(not _protagonist_problems(rig).is_empty(), "a sagging jog is rejected")
	_free(rig)
	await frames(1)


## 單手拿東西時另一隻手（NE-704）：跑步與空中手腕不能垂到大腿根下面，手肘有彎，離地、落地那幾格不跳。拿掉資料要失敗。
func _test_free_hand() -> void:
	check((HumanoidAnimator.DEFAULT_MOTION["arms"] as Dictionary)["free"] == {}, "the free arm just hangs by default")
	for with_data: bool in [true, false]:
		var rig := _make()
		var animator := rig.animator as HumanoidAnimator
		if not with_data:
			animator._free_run = Vector3.INF
			animator._free_air = Vector3.INF
		var input := RigInput.new()
		input.on_floor = true
		input.two_handed = false
		input.run_speed = RUN_SPEED
		input.velocity = Vector2(RUN_SPEED, 0.0)
		var lowest := -INF
		var straightest := INF
		var jump := 0.0
		var last := NAN
		for i in 180:
			input.on_floor = i < 120 or i >= 160
			input.velocity.y = 0.0 if input.on_floor else -240.0 + (i - 120) * 12.0
			rig.animate(1.0 / 60.0, input)
			var angle := rig.bone(&"arm_back_lower").rotation
			if i > 60:
				jump = maxf(jump, absf(angle_difference(last, angle)))
			last = angle
			if (i > 60 and i < 120) or (i > 130 and i < 160):
				lowest = maxf(lowest, rig.to_local(rig.bone(&"hand_back").global_position).y - rig.to_local(rig.bone(&"leg_front_upper").global_position).y)
				straightest = minf(straightest, absf(angle))
		if with_data:
			check(lowest < 4.0 and straightest > 0.8, "跑步與空中，空著的手收在腰邊（手腕最低在髖下 %.1f、手肘最少彎 %.2f）" % [lowest, straightest])
			check(jump < 0.25, "空著的手換動作時不跳（一格最多轉 %.2f）" % jump)
		else:
			check(straightest < 0.8, "沒有這份資料時手是直直垂著的（檢查抓得到）")
		_free(rig)
	await frames(1)


## 蹲走（NE-534）：主角的低姿前進是等高參考加上由步態算的小起伏——骨盆起伏比站著走更小（≤ 0.03 L）、單一頻率、
## 沒有高頻抖動、腳不滑、頭不比骨盆晃；持槍（停下是單膝跪）與空手都一樣。蹲著起步、停下時骨盆不一格跳、不先往上彈。
## 拿掉蹲走資料（回到舊的「身體高度由腳反推」）同一套檢查要失敗。其他角色沒有 crouch.walk，照舊。
const CROUCH_MAX_PP_L := 0.03
const CROUCH_MAX_STEP := 3.0
const CROUCH_MAX_JERK := 2.0
const CROUCH_MAX_BUMP := 0.6


func _test_crouch_walk() -> void:
	check((HumanoidAnimator.DEFAULT_MOTION["crouch"] as Dictionary)["walk"] == {}, "the crouch walk is off by default")
	var rig := _make()
	var leg := absf(rig.rest(&"hip").y)
	for kneel: bool in [false, true]:
		for speed: float in [20.0, 40.0, 60.0]:
			var r := LocomotionAudit.measure(rig, speed, RUN_SPEED, true, kneel)
			var label := "%s crouch-walking at %.0f px/s (%s)" % [SKIN, speed, "gun" if kneel else "no gun"]
			check(float(r["pp_l"]) <= CROUCH_MAX_PP_L, "%s: the pelvis moves %.3f L peak to peak (limit %.2f)" % [label, r["pp_l"], CROUCH_MAX_PP_L])
			check(float(r["hf"]) <= MAX_HF and float(r["acc_ratio"]) <= MAX_ACC_RATIO, "%s: one smooth bob per step (hf %.3f, %.1fx a sine)" % [label, r["hf"], r["acc_ratio"]])
			check(float(r["frame_step"]) <= MAX_FRAME_STEP_L * leg, "%s: the pelvis changes %.2f px per frame at most" % [label, r["frame_step"]])
			check(float(r["slide_l"]) <= MAX_SLIDE_L, "%s: a planted foot slides %.3f L" % [label, r["slide_l"]])
			check(float(r["head_pp"]) <= float(r["pp"]) * 1.5 + 0.2, "%s: the head moves no more than the pelvis (%.2f vs %.2f px)" % [label, r["head_pp"], r["pp"]])
		var handoff := LocomotionAudit.crouch_handoff(rig, 60.0, RUN_SPEED, kneel)
		check(float(handoff["step"]) <= CROUCH_MAX_STEP and float(handoff["jerk"]) <= CROUCH_MAX_JERK and float(handoff["bump"]) <= CROUCH_MAX_BUMP,
				"%s crouched start and stop (%s) stay smooth: step %.2f px, jerk %.2f, bump %.2f" % [SKIN, "gun" if kneel else "no gun", handoff["step"], handoff["jerk"], handoff["bump"]])
	_free(rig)
	await frames(1)
	var control := _make()
	control.animator._motion = control.animator._motion.duplicate(true)  # 動作資料可能是共用快取，不能改到別的骨架
	(control.animator._motion["crouch"] as Dictionary)["walk"] = {}
	var old := LocomotionAudit.measure(control, 60.0, RUN_SPEED, true, false)
	check(float(old["pp_l"]) > CROUCH_MAX_PP_L, "the same check rejects the old crouch walk that derives the body height from the feet (%.3f L)" % old["pp_l"])
	_free(control)
	await frames(1)
