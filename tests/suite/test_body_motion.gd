class_name BodyMotionSuite
extends TestSuite
## 過場與 NPC 的連續身體（NE-585）：靜止時和原畫一樣、呼吸只動胸腹不抬整個人、站坐換姿勢時腳不滑、坐著時手碰到大腿、
## 走路骨盆不下沉且踩地的腳跟著地面走、彎腰時骨盆一起轉且沒有超過關節範圍；主角與敵人的骨架不變；資料寫錯時退回安全值。

const SKINS: Array[String] = ["rin", "old_k", "mei", "wataru", "ah_po", "nurse"]
const DT := 1.0 / 60.0


func run() -> void:
	_test_only_npcs()
	_test_rest_shape()
	_test_breathing()
	_test_styles()
	_test_feet_and_hands()
	_test_own_manners()
	_test_bending()
	_test_bowed_head()
	_test_near_hands()
	_test_close_talk()
	_test_turning()
	_test_walk_curve()
	_test_walking()
	_test_running_on_a_slow_machine()
	_test_start_and_stop()
	_test_shoulders_settle()
	_test_easing_in_and_out()
	_test_brisk_and_backward_walking()
	_test_stepping_between_poses()
	_test_one_foot_stays_down()
	_test_hems()
	_test_sinking_to_the_floor()
	_test_carrying()
	_test_opening_step()
	_test_turn_ends_as_it_is_let_go()
	_test_swinging_load()
	await _test_masked_turn()
	_test_kneeling()


func _rig(skin: String, kind := "npc") -> CharacterRig:
	var rig := CharacterRig.new()
	runner.get_tree().root.add_child(rig)
	check(rig.setup(skin, kind), "%s builds as %s" % [skin, kind])
	rig.set_weapon("")
	return rig


func _input(posture := &"stand") -> RigInput:
	var input := RigInput.new()
	input.two_handed = false
	input.npc_pose = posture
	return input


func _run(rig: CharacterRig, input: RigInput, seconds: float) -> void:
	for i in roundi(seconds / DT):
		rig.animate(DT, input)


func _at(rig: CharacterRig, bone: StringName) -> Vector2:
	return rig.to_local(rig.bone(bone).global_position)


func _test_only_npcs() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		check(rig.has_soft_body() and rig.body_meshes().size() >= 2, "%s has a continuous body as an npc" % skin)
		rig.free()
	var fighter := _rig("rin", "humanoid")
	check(not fighter.has_soft_body() and not fighter.has_bone(SoftBody.UPPER_CHEST), "the player's combat skeleton is unchanged")
	fighter.free()


func _test_rest_shape() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var worst := 0.0
		for mesh in rig.body_meshes():
			var rest := mesh.rest_vertices()
			var now := mesh.deformed_vertices()
			for i in rest.size():
				worst = maxf(worst, rest[i].distance_to(now[i]))
		check(worst < 0.02, "%s looks like the art before anything moves (%.3f px)" % [skin, worst])
		rig.free()


## 呼吸：腰以上整塊往上一點點、圖不變形（待看 76），骨盆不跟著上下，腳不動；兩個人不同步。
func _test_breathing() -> void:
	var phases: Array[float] = []
	for skin in SKINS:
		var rig := _rig(skin)
		var input := _input()
		input.npc_still = true
		_run(rig, input, 1.0)
		var chest := Vector2(INF, -INF)
		var hip := Vector2(INF, -INF)
		var slide := 0.0
		var foot := _at(rig, &"foot_front")
		for i in 360:
			rig.animate(DT, input)
			var b := rig.bone(&"chest").position.y
			var h := rig.bone(&"hip").position.y
			chest = Vector2(minf(chest.x, b), maxf(chest.y, b))
			hip = Vector2(minf(hip.x, h), maxf(hip.y, h))
			slide = maxf(slide, foot.distance_to(_at(rig, &"foot_front")))
		var rise := chest.y - chest.x
		check(rise > 0.15 and rise <= 0.6, "%s lifts the chest a little with each breath (%.2f px)" % [skin, rise])
		check(hip.y - hip.x < 0.45, "%s does not bob as a whole (%.2f px)" % [skin, hip.y - hip.x])
		check(slide < 0.12, "%s stands on the same spot while breathing and shifting weight (%.2f px)" % [skin, slide])
		phases.append(rig.bone(&"chest").position.y - rig.rest(&"chest").y)
		rig.free()
	phases.sort()
	check(phases[-1] - phases[0] > 0.05, "people in one scene do not breathe in step")


func _test_styles() -> void:
	var styles := BodyMotion.breath_styles()
	for style: String in ["calm", "tense", "hurt", "winded", "asleep"]:
		check(styles.has(style), "breath style exists: %s" % style)
	var rig := _rig("old_k")
	var body := BodyMotion.new()
	body.setup(rig)
	check(body.style_for(&"test_no_such_style", &"", &"") == &"calm", "an unknown breath style falls back to calm")
	check(body.style_for(&"", &"lie_hurt", &"") == &"hurt", "a hurt pose breathes hurt")
	for i in 240:
		body.breathe(DT, &"calm", 1.0, 0.0, 0.0, 160.0)
	check(body.exertion > 0.9, "running makes a person breathe hard")
	for i in 900:
		body.breathe(DT, &"calm", 1.0, 0.0, 0.0, 0.0)
	check(body.exertion < 0.05, "and it settles after a rest")
	rig.free()


## 站→坐：腳不沉進地板、最後踩平，坐著時手貼著大腿。
func _test_feet_and_hands() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var input := _input()
		input.npc_still = true
		_run(rig, input, 1.0)
		var floor_y := _at(rig, &"foot_front").y
		var highest := 0.0
		input.npc_pose = &"sit"
		for i in 150:
			rig.animate(DT, input)
			highest = maxf(highest, maxf(_at(rig, &"foot_front").y, _at(rig, &"foot_back").y) - floor_y)
		check(highest < 0.3, "%s never sinks a foot into the floor while sitting down (%.2f px)" % [skin, highest])
		check(absf(_at(rig, &"foot_front").y - floor_y) < 0.2, "%s ends with the foot on the floor" % skin)
		var hip := _at(rig, &"leg_front_upper")
		var knee := _at(rig, &"leg_front_lower")
		var hand := _at(rig, &"hand_front")
		var away := hand.distance_to(Geometry2D.get_closest_point_to_segment(hand, hip, knee)) / hip.distance_to(knee)
		check(away < 0.45, "%s rests a hand on the thigh when seated (%.2f thigh)" % [skin, away])
		rig.free()


## 每個人站著時手有自己的放法、坐著時腳有自己的位置：背著手的人手真的在背後，說話做手勢時才離開；寫壞的腳用共用的位置。
func _test_own_manners() -> void:
	var rig := _rig("banyan")
	var input := _input()
	input.npc_still = true
	_run(rig, input, 2.0)
	check(_at(rig, &"hand_front").x < _at(rig, &"hip").x and _at(rig, &"hand_back").x < _at(rig, &"hip").x, "the old man holds both hands behind his back")
	input.velocity.x = 40.0
	var ahead := -INF
	for i in 120:
		rig.animate(DT, input)
		ahead = maxf(ahead, _at(rig, &"hand_front").x - _at(rig, &"hip").x)
	check(ahead > 2.0, "his arms swing again when he walks (%.1f px)" % ahead)
	rig.free()
	var gaps: Array[float] = []
	for skin: String in ["ali", "guest_chen"]:
		rig = _rig(skin)
		input = _input(&"sit")
		input.npc_still = true
		_run(rig, input, 2.0)
		gaps.append(absf(_at(rig, &"foot_front").x - _at(rig, &"foot_back").x) / rig.rest(&"leg_front_lower").length())
		rig.free()
	check(gaps[1] - gaps[0] > 0.15, "two people at one table do not sit alike (feet %.2f and %.2f thigh apart)" % [gaps[0], gaps[1]])


func _test_bending() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var input := _input(&"stoop")
		_run(rig, input, 2.0)
		check(rig.bone(&"hip").rotation > 0.25, "%s bends from the hips, not only the waist" % skin)
		for bone: StringName in [&"chest", SoftBody.UPPER_CHEST, &"neck", &"head"]:
			var angle := wrapf(rig.bone(bone).rotation, -PI, PI)
			check(angle > -0.6 and angle < 0.9, "%s %s stays within a human range (%.2f)" % [skin, bone, angle])
		var points: Dictionary[StringName, Vector2] = {}
		for bone_name in rig.bone_order():
			points[bone_name] = _at(rig, bone_name)
		var support := BodyMass.support(points)
		var mass := BodyMass.center(points).x
		check(mass > support.x and mass < support.y, "%s keeps the weight over the feet while bending (%.1f in %.1f~%.1f)" % [skin, mass, support.x, support.y])
		rig.free()


## 低頭（NE-702）：頭繞著頭骨下緣點，這一點離領口的距離和站直時一樣；上背一起彎，頭的方向仍是姿勢寫的那樣。
func _test_bowed_head() -> void:
	var motion := BodyMotion.new()
	for skin in ["vig", "janus", "old_k"]:
		var rig := _rig(skin)
		var length := (rig.rest(SoftBody.UPPER_CHEST) + rig.rest(&"neck")).length()
		var skull := Vector2(0.0, -float(SoftBody.tuning("bow", skin)["skull"]) * length)
		for posture: StringName in [&"read", &"rest", &"slump"]:
			_run(rig, _input(posture), 2.0)
			var head := rig.bone(&"head")
			var from_collar := rig.bone(&"neck").position + (head.position + skull.rotated(head.rotation)).rotated(rig.bone(&"neck").rotation)
			var straight := rig.rest(&"neck") + rig.rest(&"head").rotated(rig.bone(&"neck").rotation) + skull
			check(head.rotation > 0.1 and from_collar.distance_to(straight) < 0.3, "%s %s: the neck is as long as when standing (%.2f off)" % [skin, posture, from_collar.distance_to(straight)])
		motion.setup(rig)
		rig.free()
		var pose := {&"neck": 0.2, &"head": 0.6, &"arm_front_upper": 0.3}
		motion.share_bow(pose)
		var back := float(pose.get(SoftBody.UPPER_CHEST, 0.0))
		check(back > 0.2 and is_equal_approx(back + float(pose[&"neck"]) + float(pose[&"head"]), 0.8) and is_equal_approx(back + float(pose[&"arm_front_upper"]), 0.3), "%s: the upper back takes its share of a deep bow (%.2f)" % [skin, back])


## 踩平的腳相對身體等速往後＝對地面不滑；一步首尾相接。
## 手放在身前很近的地方：上臂不折到背後，上身也不往後仰成挺胸；人轉身時，跟著身體的手換到另一側。
func _test_near_hands() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var input := _input()
		_run(rig, input, 1.0)
		var chain: Array = HumanoidAnimator.ARM_CHAINS[0]
		var reach := rig.rest(chain[1]).length() + rig.rest(chain[2]).length()
		var shoulder := _at(rig, chain[0])
		for at: Vector2 in [Vector2(0.3, 0.45), Vector2(0.25, 0.1)]:
			rig.animate(DT, input)
			var chest := rig.bone(&"chest").rotation
			rig.place_hand(&"front", rig.to_global(shoulder + at * reach), 0.0, 1.0, null, 0.35)
			check(rig.bone(chain[0]).rotation < NpcAnimator.SHOULDER_BACK + 0.12, "%s keeps the elbow from folding behind the back (%.2f)" % [skin, rig.bone(chain[0]).rotation])
			check(absf(rig.bone(&"chest").rotation - chest) <= NpcAnimator.LEAN_AWAY + 0.001, "%s does not throw the chest out to make room" % skin)
		rig.free()
	var hand := CutsceneReach.new(&"front")
	hand.configure({"to": [20, -90], "space": "actor", "angle": 0.4, "time": 0.0})
	hand.turn_around()
	check(is_equal_approx(hand.target.x, 20.0), "a carried thing waits for the body to turn")
	hand.follow_turn(0.0)
	check(is_equal_approx(hand._to_target.x, -20.0) and is_equal_approx(hand._to_angle, PI - 0.4), "a carried thing changes sides with the person")


## 面前就站著人的時候，說話的手勢不往前指。
func _test_close_talk() -> void:
	var seen := {}
	for close: bool in [true, false]:
		var rig := _rig("old_k")
		var input := _input()
		input.talking = true
		input.npc_close = close
		var used := {}
		for i in 5400:
			rig.animate(DT, input)
			used[(rig.animator as NpcAnimator)._life._last_gesture] = true
		seen[close] = used.has(&"point")
		rig.free()
	check(not seen[true] and seen[false], "nobody points into the face of a person right in front of them")


## 原地轉身：翻面那一格腳還踩在原地，之後一腳一腳踏過去，不滑、不跳。
func _test_turning() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var input := _input()
		input.npc_still = true
		_run(rig, input, 2.5)
		var last := [rig.bone(&"foot_front").global_position, rig.bone(&"foot_back").global_position]
		input.facing = -1
		var jump := 0.0
		for i in 60:
			rig.animate(DT, input)
			for f in 2:
				var at: Vector2 = rig.bone([&"foot_front", &"foot_back"][f]).global_position
				jump = maxf(jump, at.distance_to(last[f]))
				last[f] = at
		check(jump < 1.3, "%s turns without a foot jumping (%.2f px in a frame)" % [skin, jump])
		check((last[0] as Vector2).x < (last[1] as Vector2).x, "%s ends with the front foot in front" % skin)
		rig.free()


func _test_walk_curve() -> void:
	var walk := WalkCycle.new()
	walk.setup("rin")
	var leg := 26.0
	var length := walk.stride(40.0, leg)
	var step := walk.foot(0.2, length, leg, 5.0)
	var next := walk.foot(0.3, length, leg, 5.0)
	check(absf((step.x - next.x) - length * 0.1) < 0.02, "a flat foot stays with the ground")
	check(walk.foot(0.0, length, leg, 5.0).distance_to(walk.foot(0.9999, length, leg, 5.0)) < 0.1, "the step closes")
	check(walk.foot(0.0, length, leg, 5.0).z < -0.1 and walk.foot(0.6, length, leg, 5.0).z > 0.2, "heel first, off the toe")


func _test_walking() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var input := _input()
		_run(rig, input, 0.5)
		var stand := _at(rig, &"hip").y
		input.velocity = Vector2(1.3 * absf(stand), 0.0)  # 走路的速度跟著腿長
		input.stage_grounded = true
		_run(rig, input, 1.0)
		check(rig.animator._walking and rig.animator._gait_w >= 1.0, "%s walks with planted feet, whatever the combat motion data says" % skin)
		var lowest := 0.0
		for i in 120:
			rig.animate(DT, input)
			lowest = maxf(lowest, _at(rig, &"hip").y - stand)
		check(lowest < 0.09 * absf(stand), "%s walks upright (hips drop %.2f px)" % [skin, lowest])
		input.velocity = Vector2.ZERO
		var jump := 0.0
		var last := _at(rig, &"foot_front")
		for i in 60:
			rig.animate(DT, input)
			jump = maxf(jump, last.distance_to(_at(rig, &"foot_front")))
			last = _at(rig, &"foot_front")
		check(jump < 2.2, "%s stops without a foot jumping (%.2f px in a frame)" % [skin, jump])
		rig.free()


## 起步、慢走、停下：踩著地的腳不跟著滑，手不會一格跳開；走得再慢也有踏步。
## 畫面很慢時跑步，身體每根骨頭都還在：每秒 5～15 張時胸口的彈簧曾經越彈越大變成無效數字，上半身就此消失。
func _test_running_on_a_slow_machine() -> void:
	for fps: int in [5, 8, 10, 15]:
		var rig := _rig("rin")
		var input := _input()
		input.velocity.x = 300.0
		input.run_speed = 300.0
		var lost := ""
		for i in fps * 60:
			rig.animate(1.0 / fps, input)
			if not rig.bone(&"head").global_transform.is_finite():
				lost = "after %.1f s" % (float(i) / fps)
				break
		check(lost.is_empty(), "rin keeps her upper body when running at %d frames per second %s" % [fps, lost])
		rig.free()


func _test_start_and_stop() -> void:
	for skin in SKINS:
		for speed: float in [6.0, 40.0]:
			var rig := _rig(skin)
			var input := _input()
			_run(rig, input, 1.0)
			var slide := 0.0
			var hand := 0.0
			var lifted := 0.0
			var body := 0.0
			var ground := maxf(_at(rig, &"foot_front").y, _at(rig, &"foot_back").y)
			var before := {}
			for i in 240:
				input.velocity.x = speed if i < 150 else 0.0
				rig.animate(DT, input)
				body += input.velocity.x * DT
				for bone: StringName in [&"foot_front", &"foot_back", &"hand_front", &"hand_back"]:
					var now := _at(rig, bone) + Vector2(body, 0.0)
					if before.has(bone):
						var was: Vector2 = before[bone]
						if bone == &"hand_front" or bone == &"hand_back":
							hand = maxf(hand, now.distance_to(was) - speed * DT)
						elif absf(now.y - ground) < 0.1 and absf(was.y - ground) < 0.1:
							slide += absf(now.x - was.x)
						else:
							lifted = maxf(lifted, ground - now.y)
					before[bone] = now
			check(lifted > 0.3, "%s steps at %.0f px/s instead of gliding (%.2f)" % [skin, speed, lifted])
			check(slide < 1.5 + 0.1 * body, "%s: planted feet stay put from the first step to the last at %.0f px/s (%.1f of %.1f px)" % [skin, speed, slide, body])
			check(hand < 2.5, "%s: hands do not jump between standing and walking at %.0f px/s (%.1f px in one frame)" % [skin, speed, hand])
			rig.free()


## 停在步伐的哪一拍都一樣：肩膀轉回正面，不留在最後那一步的角度（曾經歪著，彎腰時手就搆不到東西）。
func _test_shoulders_settle() -> void:
	for skin: String in ["rin", "old_k"]:
		var low := INF
		var high := -INF
		for i in 6:
			var rig := _rig(skin)
			var input := _input()
			input.velocity.x = 45.0
			_run(rig, input, 1.0 + i * 0.13)
			input.velocity.x = 0.0
			_run(rig, input, 1.5)
			var chest := rig.bone(&"clavicle_front").position.x - rig.bone(&"clavicle_back").position.x
			low = minf(low, chest)
			high = maxf(high, chest)
			rig.free()
		check(high - low < 0.15, "%s: the shoulders face forward again whichever step the walk ends on (%.2f px apart)" % [skin, high - low])


## 走到最快（再快就要用跑的）身體也不會每一步都掉下去；劇本給的時間不夠時晚一點到；倒退走時踩著的腳釘在地上。
func _test_brisk_and_backward_walking() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var npc := rig.animator as NpcAnimator
		var input := _input()
		input.velocity.x = npc.walk_speed()
		_run(rig, input, 1.5)
		var hips := Vector2(INF, -INF)
		for i in 90:
			rig.animate(DT, input)
			hips = Vector2(minf(hips.x, _at(rig, &"hip").y), maxf(hips.y, _at(rig, &"hip").y))
		check(npc._walking and hips.y - hips.x < 0.095 * npc._leg_length, "%s does not drop at every step of the fastest walk (%.3f of a leg)" % [skin, (hips.y - hips.x) / npc._leg_length])
		rig.free()
		var got := _ease_walk(skin, -30.0)
		check(got["slide"] < 2.5 and got["jump"] < 3.0, "%s walks backwards on planted feet (slides %.1f px, jumps %.1f px)" % [skin, got["slide"], got["jump"]])
	var ease := CutscenePlayer.WALK_EASE
	var share := CutscenePlayer.WALK_EASE_SHARE
	for seconds: float in [0.2, 1.0, 1.24, 3.0]:
		var needed := CutscenePlayer.walk_time(seconds)
		check(is_equal_approx(needed * (1.0 - minf(share, ease / needed)), seconds), "a walk of %.2f s at full speed gets the time to speed up and slow down (%.2f s)" % [seconds, needed])


## 站著、彎腰、蹲下互換：腳要換地方就抬起來踏過去，踩著地的時候不滑。
func _test_stepping_between_poses() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		_run(rig, _input(), 1.5)
		var ground := maxf(_at(rig, &"foot_front").y, _at(rig, &"foot_back").y)
		var slide := 0.0
		for posture: StringName in [&"stoop", &"stand"]:
			for i in 90:
				var was := [_at(rig, &"foot_front"), _at(rig, &"foot_back")]
				rig.animate(DT, _input(posture))
				for f in 2:
					var now := _at(rig, [&"foot_front", &"foot_back"][f])
					if absf(now.y - ground) < 0.1 and absf((was[f] as Vector2).y - ground) < 0.1:
						slide += absf(now.x - (was[f] as Vector2).x)
		check(slide < 2.0, "%s steps into and out of a stoop instead of sliding the feet (%.1f px)" % [skin, slide])
		rig.free()
		# 剛停下就彎腰：不管停在步伐的哪裡，腳都從原地踏過去，沒有一格跳開
		var jump := 0.0
		var where := ""
		for stop in 6:
			rig = _rig(skin)
			var input := _input()
			input.velocity.x = 40.0
			_run(rig, input, 0.4 + 0.13 * stop)
			input = _input(&"stoop")
			var step := [Vector2.ZERO, Vector2.ZERO]
			for i in 90:
				var was := [_at(rig, &"foot_front"), _at(rig, &"foot_back")]
				rig.animate(DT, input)
				for f in 2:
					var now := _at(rig, [&"foot_front", &"foot_back"][f]) - (was[f] as Vector2)
					var moved := now.distance_to(step[f]) if i > 0 else now.length()
					step[f] = now
					if moved > jump:
						jump = moved
						where = "stop %d, foot %d, frame %d" % [stop, f, i]
			rig.free()
		check(jump < 1.5, "%s stoops right after a walk without a foot jumping (its step changes by %.1f px in one frame, %s)" % [skin, jump, where])


## 走到凳子前停下、轉身坐下或彎腰：兩隻腳不會同時離地往前滑（NE-635）。
func _test_one_foot_stays_down() -> void:
	for skin in SKINS:
		for posture: StringName in [&"sit", &"stoop"]:
			var rig := _rig(skin)
			_run(rig, _input(), 1.0)
			var ground := _sole(rig, &"foot_front")
			var input := _input()
			input.velocity.x = 40.0
			_run(rig, input, 0.6)
			input = _input(posture)
			var highest := 0.0
			for i in 90:
				input.facing = 1 if i < 8 else -1
				rig.animate(DT, input)
				highest = maxf(highest, ground - maxf(_sole(rig, &"foot_front"), _sole(rig, &"foot_back")))
			check(highest < 0.6, "%s keeps one foot down on the way into %s (both %.2f px up)" % [skin, posture, highest])
			rig.free()


func _sole(rig: CharacterRig, foot: StringName) -> float:
	var low := -INF
	for point in StanceAudit.sole_points(rig, foot):
		low = maxf(low, point.y)
	return low


## 過場的走位有緩起緩停：加速與減速時踩著的腳釘在地上，走和小跑互換時沒有一格跳開。
func _test_easing_in_and_out() -> void:
	for skin in SKINS:
		for speed: float in [20.0, 55.0]:
			var got := _ease_walk(skin, speed)
			check(got["slide"] < 2.5, "%s: planted feet stay put while the walk speeds up and slows down at %.0f px/s (%.1f px)" % [skin, speed, got["slide"]])
			check(got["jump"] < 1.6, "%s: no limb jerks while the walk speeds up and slows down at %.0f px/s (%.1f px in one frame)" % [skin, speed, got["jump"]])
			check(got["apart"] > minf(2.0, 0.1 * float(got["leg"])), "%s: ends with one foot ahead of the other at %.0f px/s (%.1f px)" % [skin, speed, got["apart"]])
	var fast := _ease_walk("rin", 75.0)
	check(fast["jump"] < 2.2, "rin: breaking into a jog and slowing back to a walk do not jerk (%.1f px in one frame)" % fast["jump"])


func _ease_walk(skin: String, speed: float) -> Dictionary:
	const EASE := 0.35
	var rig := _rig(skin)
	var input := _input()
	_run(rig, input, 1.0)
	var ground := maxf(_at(rig, &"foot_front").y, _at(rig, &"foot_back").y)
	var got := {"slide": 0.0, "jump": 0.0, "apart": 0.0}
	var body := 0.0
	var before := {}
	var moved := {}
	for i in 160:
		var t := i * DT
		input.velocity.x = speed * minf(clampf(t / EASE, 0.0, 1.0), clampf((1.6 - t) / EASE, 0.0, 1.0))
		rig.animate(DT, input)
		body += input.velocity.x * DT
		var easing := t < EASE or t > 1.6 - EASE
		for bone: StringName in [&"foot_front", &"foot_back", &"hand_front", &"hand_back", &"leg_front_lower", &"leg_back_lower"]:
			var now := _at(rig, bone) + Vector2(body, 0.0)
			if before.has(bone):
				var step: Vector2 = now - before[bone]
				if moved.has(bone) and (t < EASE + 0.1 or t > 1.6 - EASE):
					got["jump"] = maxf(got["jump"], step.distance_to(moved[bone]))
				moved[bone] = step
				if easing and str(bone).begins_with("foot") and ground - now.y < 0.02 and ground - (before[bone] as Vector2).y < 0.02:
					got["slide"] += absf(step.x)
			before[bone] = now
	got["leg"] = rig.animator._leg_length  # 小孩腿短，步子也小
	got["apart"] = absf(_at(rig, &"foot_front").x - _at(rig, &"foot_back").x)
	rig.free()
	return got


## 長衣坐、跪、癱在地上時攤開，不穿到地板下。
func _test_hems() -> void:
	for skin: String in ["old_k", "old_k_robe", "ah_po"]:
		for posture: StringName in [&"slump", &"low_kneel", &"kneel_both", &"crouch", &"lie_hurt"]:
			var rig := _rig(skin)
			_run(rig, _input(posture), 2.5)
			var low := -INF
			for mesh in rig.body_meshes():
				for point in mesh.deformed_vertices():
					low = maxf(low, point.y)
			check(low < 1.7, "%s: clothes stay above the floor in %s (%.1f)" % [skin, posture, low])
			rig.free()


## 從蹲滑坐到地上：第一格不往上彈，途中鞋尖不插進地板。
func _test_sinking_to_the_floor() -> void:
	for skin: String in ["old_k", "old_k_robe"]:
		var rig := _rig(skin)
		var input := _input(&"crouch")
		_run(rig, input, 2.5)
		input.npc_pose = &"slump"
		var hip := _at(rig, &"hip").y
		var hop := 0.0
		var tilt := 0.0
		for i in roundi(1.5 / DT):
			rig.animate(DT, input)
			var now := _at(rig, &"hip").y
			hop = maxf(hop, hip - now)
			hip = now
			for foot: StringName in [&"foot_front", &"foot_back"]:
				tilt = maxf(tilt, rig.global_transform.affine_inverse().get_rotation() + rig.bone(foot).global_rotation)
		check(hop < 0.15, "%s sinks from a squat without rising first (%.2f px in one step)" % [skin, hop])
		check(tilt < 0.25, "%s keeps the toes out of the floor on the way down (%.2f)" % [skin, tilt])
		rig.free()


## 跪坐：臀部落在腳跟上、兩膝貼地、背是直的；和單膝跪、站著之間換過去時骨盆不跳。
func _test_kneeling() -> void:
	for skin: String in ["rin", "old_k", "egret", "ch2_medic/transport"]:
		var rig := _rig(skin)
		_run(rig, _input(&"kneel_both"), 2.5)
		var thigh := rig.rest(&"leg_front_lower").length()
		var hip := _at(rig, &"leg_front_upper")
		for side: String in ["front", "back"]:
			var knee := _at(rig, StringName("leg_%s_lower" % side))
			var ankle := _at(rig, StringName("foot_%s" % side))
			check(knee.y > -0.33 * thigh, "%s: the %s knee is on the floor (%.1f)" % [skin, side, knee.y])
			check(hip.distance_to(ankle) < 0.75 * thigh, "%s sits on the %s heel (%.1f of thigh %.1f)" % [skin, side, hip.distance_to(ankle), thigh])
			check(knee.x > hip.x + 0.6 * thigh and ankle.x > hip.x - 0.55 * thigh, "%s: the %s shin is folded under the body, not stretched out behind" % [skin, side])
		var spine := _at(rig, &"head") - _at(rig, &"hip")
		check(absf(spine.x) < 0.25 * absf(spine.y), "%s kneels upright (%.1f over %.1f)" % [skin, spine.x, spine.y])
		for posture: StringName in [&"kneel", &"low_kneel"]:
			_run(rig, _input(posture), 2.5)
			check(rig.bone(&"foot_back").rotation < 0.3, "%s: the back foot follows the shin in %s, toes on the floor" % [skin, posture])
			check(_at(rig, &"leg_back_lower").y > -0.33 * thigh, "%s: the back knee is on the floor in %s" % [skin, posture])
		var dip := 0.0
		for posture: StringName in [&"stand", &"low_kneel", &"stand", &"kneel", &"stand"]:
			for i in 130:
				rig.animate(DT, _input(posture))
				dip = maxf(dip, (rig.animator as HumanoidAnimator)._global_angle[&"foot_front"])
		check(dip < 0.06, "%s: the front toes never dig into the floor going down on one knee or getting up (%.2f)" % [skin, dip])
		var jump := 0.0
		for posture: StringName in [&"kneel", &"kneel_both", &"stand", &"low_kneel", &"stand"]:
			var before := _at(rig, &"hip")
			for i in 100:
				rig.animate(DT, _input(posture))
				jump = maxf(jump, _at(rig, &"hip").distance_to(before))
				before = _at(rig, &"hip")
		check(jump < 1.0, "%s: changing between kneeling poses moves the pelvis smoothly (%.2f px in one frame)" % [skin, jump])
		rig.free()


## 提著東西走：手肘幾乎伸直、手垂在肩膀下面只擺一點點，另一隻手照常擺，提東西那一邊肩膀低一點。
func _test_carrying() -> void:
	for skin in SKINS:
		var rig := _rig(skin)
		var npc := rig.animator as NpcAnimator
		var input := _input()
		input.velocity.x = 26.0
		_run(rig, input, 2.0)
		var level := npc.shoulder_of(&"front").y - npc.shoulder_of(&"back").y
		input.carry = Vector2(0.8, 0.0)
		_run(rig, input, 1.5)
		var angles := Vector2(INF, -INF)
		var free := Vector2(INF, -INF)
		var longest := rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()
		var reach := INF
		var drop := 0.0
		for i in 120:
			rig.animate(DT, input)
			var hang := npc.hanging_hand(&"front", Vector2.ZERO) - npc.shoulder_of(&"front")
			var angle := Vector2.DOWN.angle_to(hang)
			angles = Vector2(minf(angles.x, angle), maxf(angles.y, angle))
			reach = minf(reach, hang.length())
			var other := _at(rig, &"hand_back").x - npc.shoulder_of(&"back").x
			free = Vector2(minf(free.x, other), maxf(free.y, other))
			drop += (npc.shoulder_of(&"front").y - npc.shoulder_of(&"back").y - level) / 120.0
		check(reach > longest * 0.97, "%s carries with a nearly straight arm (%.2f of %.2f)" % [skin, reach, longest])
		check(maxf(absf(angles.x), absf(angles.y)) < 0.25 and angles.y - angles.x > 0.04, "%s lets the loaded hand hang and swing a little (%.2f to %.2f)" % [skin, angles.x, angles.y])
		check(free.y - free.x > 4.0, "%s keeps swinging the free arm (%.1f px)" % [skin, free.y - free.x])
		check(drop > 0.2, "%s lowers the shoulder on the loaded side (%.2f px)" % [skin, drop])
		rig.free()


## 起步第一步是小步；移動的速度先升上來、最後放慢，全程一樣遠。
func _test_opening_step() -> void:
	var walk := (_npc_walk())
	check(walk.stride(40.0, 27.0, 0.0, 0.0) < walk.stride(40.0, 27.0) * 0.8, "the first step is shorter than the following ones")
	check(walk.stride(40.0, 27.0, 1.0) < walk.stride(40.0, 27.0), "a heavy load shortens the step")
	var clock := preload("res://game/cutscene/cutscene_move_clock.gd")
	check(is_zero_approx(clock.travelled(0.0, 0.2)) and is_equal_approx(clock.travelled(1.0, 0.2), 1.0) and is_equal_approx(clock.travelled(0.5, 0.2), 0.5), "an eased move covers the same distance")
	check(clock.travelled(0.05, 0.2) < 0.02 and 1.0 - clock.travelled(0.95, 0.2) < 0.02, "an eased move starts and ends slowly")
	check(is_equal_approx(clock.travelled(0.3, 0.0), 0.3), "a move with a hand on the stage keeps its constant speed")


func _npc_walk() -> WalkCycle:
	var rig := _rig("old_k")
	var walk := (rig.animator as NpcAnimator)._walk
	rig.free()
	return walk


## 手上的壺比手晚一點跟上，手停了再晃一兩下就靜下來。
func _test_swinging_load() -> void:
	var hold := StagePropHold.new()
	hold._sway_length = 10.0
	var at := 0.0
	var lag := 0.0
	for i in 60:
		at += 1.0
		lag = maxf(lag, absf(hold._sway(at, DT)))
	var after := 0.0
	var crossings := 0
	var last := hold._sway(at, DT)
	for i in 60:
		var now := hold._sway(at, DT)
		after = maxf(after, absf(now))
		if signf(now) != signf(last):
			crossings += 1
		last = now
	for i in 240:
		last = hold._sway(at, DT)
	check(lag > 0.03 and lag <= StagePropHold.SWAY_LIMIT, "a carried kettle lags behind the hand (%.3f)" % lag)
	for above: bool in [false, true]:
		var held := StagePropHold.new()
		held._sway_length = 14.0
		held._upright = above
		var mass := Vector2(0.0, -1.0 if above else 1.0)
		held._lean(0.0, DT, 1.0)
		for i in 10:
			held._lean(2.0 * i, DT, 1.0)
		var trail := mass.rotated(held._lean(20.0, DT, 1.0)).x
		check(trail < -0.01, "what is %s the hand trails behind it while walking (%.3f)" % ["above" if above else "below", trail])
	check(after > 0.02 and crossings >= 1, "it swings on after the hand stops (%.3f, %d)" % [after, crossings])
	check(absf(last) < 0.005, "and comes to rest (%.4f)" % last)


## 手上的東西剛轉完就放下：轉完的動畫要馬上離手，不能再叫它播。
func _test_turn_ends_as_it_is_let_go() -> void:
	var hold := StagePropHold.new()
	for _i in 2:
		var tween := runner.get_tree().create_tween()
		tween.tween_property(hold, "turn", 1.0, 0.1)
		hold.drive(tween)
	hold._advance_turning(0.05)
	check(hold._turning.size() == 2, "a turn stays with the hand until it is done")
	hold._advance_turning(0.2)
	check(hold._turning.is_empty() and is_equal_approx(hold.turn, 1.0), "a finished turn leaves the hand in the same frame")
	hold.release()
	var early := runner.get_tree().create_tween()
	early.tween_property(hold, "turn", 0.0, 0.1)
	hold.drive(early)
	early.finished.connect(hold.release)
	hold._advance_turning(0.2)
	check(hold._turning.is_empty(), "letting go from inside the last step is safe")


## 過場裡轉身：先收窄再翻面，翻面那一格身體不是全寬。
func _test_masked_turn() -> void:
	var actor := CutsceneActor.new()
	runner.get_tree().root.add_child(actor)
	check(actor.setup(&"turner", "old_k", "", 2.0, ""), "an actor for the turn builds")
	actor.face(1)
	actor.set_process(true)
	for i in 30:
		actor._process(DT)
	actor.face(-1)
	check(actor.facing == -1 and actor.turning(), "the turn is decided at once and shown a moment later")
	var narrowest := 1.0
	var flipped_at := -1.0
	for i in 40:
		actor._process(DT)
		var width := absf(actor.rig.scale.x) / absf(actor.rig.scale.y)
		if flipped_at < 0.0 and not actor.turning():
			flipped_at = width
		narrowest = minf(narrowest, width)
	check(flipped_at > 0.0 and flipped_at < 0.9, "the body is narrow in the frame it changes sides (%.2f)" % flipped_at)
	check(narrowest < 0.85 and is_equal_approx(absf(actor.rig.scale.x), absf(actor.rig.scale.y)), "and comes back to its full width (%.2f)" % narrowest)
	actor.queue_free()
	await frames(1)
