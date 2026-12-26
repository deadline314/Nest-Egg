class_name ReadinessSuite
extends TestSuite
## 進戰、待戰與收戰的動作（NE-584）：資料齊全、同類敵人有變化、開火與出招當格接管、反覆進出不重播也不跳格、
## 骨架接點不拉開、過場角色不受影響。

const DT := 1.0 / 60.0
const GUNS: Array[String] = ["pistol", "smg", "rifle", "shotgun", "launcher", "railgun", "laser"]
const MELEE: Array[String] = ["melee_dagger", "melee_blade", "melee_maul", "melee_glaive", "melee_whip"]
## 單一物理影格裡手腕最多移動多少（骨架單位）；換到瞄準那一格除外。
const HAND_STEP_MAX := 3.2


func run() -> void:
	_test_data()
	_test_variation()
	_test_replay_and_search()
	_test_takeover()
	_test_cues()
	await _test_rin_transitions()
	await _test_rin_walks_naturally()
	await _test_gun_down_beside_company()
	await _test_elbow_stays_beside_when_aiming_down()
	await _test_legacy_unchanged()


func _test_data() -> void:
	var data := RigLibrary.load_json(CombatReadiness.PATH)
	var profiles: Dictionary = data.get("profiles", {})
	for id in GUNS + MELEE:
		check(profiles.has("rin." + id), "Rin has a combat entry motion for %s" % id)
		var sounds: Dictionary = (profiles.get("rin." + id, {}) as Dictionary).get("sounds", {})
		for moment: String in ["raise", "lower"]:
			check(sounds.has(moment) and Sfx.has_sound(StringName(str(sounds[moment]))), "%s has a %s sound" % [id, moment])
	for skin: String in (data.get("skins", {}) as Dictionary):
		check(profiles.has(str(data["skins"][skin])), "enemy skin %s uses an existing readiness profile" % skin)
	for id: String in profiles:
		for kind: String in ["enter", "leave"]:
			for clip: Dictionary in (profiles[id] as Dictionary).get(kind, []):
				var last := -1.0
				var ordered := float(clip.get("time", 0.0)) > 0.0
				for key: Dictionary in clip["keys"]:
					ordered = ordered and float(key["t"]) > last and float(key["t"]) < 1.0
					last = float(key["t"])
					for field: String in key:
						ordered = ordered and (field == "t" or CombatReadiness.CHANNELS.has(StringName(field)))
				check(ordered, "%s.%s keys are ordered, inside 0..1 and use known channels" % [id, kind])
	for id in ["soldier", "elite", "thug", "heavy", "marksman", "prowler", "hover"]:
		check((profiles[id]["enter"] as Array).size() >= 3 and (profiles[id]["leave"] as Array).size() >= 3, "%s has several ways to notice and to search" % id)


func _test_variation() -> void:
	var seen: Dictionary = {}
	for seed_value in 6:
		var one := CombatReadiness.new()
		one.use_profile(&"soldier", seed_value)
		_run(one, true, 3.0)
		_run(one, false, 0.1)
		seen[snappedf(one.chest() + one.head() * 10.0, 0.001)] = true
	check(seen.size() >= 4, "soldiers standing next to each other do not notice in the same way (%d of 6 differ)" % seen.size())


func _test_replay_and_search() -> void:
	var one := CombatReadiness.new()
	one.use_profile(&"soldier")
	_run(one, true, 3.0)
	check(one.calm >= 0.99, "a calm soldier lowers the weapon")
	_run(one, false, DT)
	check(one.is_playing(), "noticing plays the entry motion")
	_run(one, false, 2.0)
	check(not one.is_playing() and one.calm <= 0.01, "the entry motion ends with the weapon up")
	_run(one, true, 0.3)
	check(one.is_playing() and one.calm <= 0.01, "losing the target searches before lowering the weapon")
	_run(one, false, DT)
	check(not one.is_playing(), "coming back at once does not replay the entry motion")
	var biggest := 0.0
	var before := one.lowered()
	for i in 240:
		one.update(DT, i % 14 < 7, 6.0)
		biggest = maxf(biggest, absf(one.lowered() - before))
		before = one.lowered()
	check(biggest < 0.2, "flickering in and out of combat never jumps (largest step %.3f)" % biggest)


func _test_takeover() -> void:
	var one := CombatReadiness.new()
	one.use_profile(&"rin.rifle")
	_run(one, true, 4.0)
	_run(one, false, 0.05)
	one.snap_ready()
	check(is_zero_approx(one.lowered()) and is_zero_approx(one.offset(&"aim")) and is_zero_approx(one.offset(&"reach")), "a shot puts the gun on target in the same frame")
	one.update(DT, false, 6.0, true)
	check(is_zero_approx(one.offset(&"aim")), "the entry motion does not pull the gun off target again")
	one.update(0.2, false, 6.0, true, true)
	check(not one.is_playing(), "a dash or a jump drops the entry motion")


## 舉起、放低各出聲一次；反覆進出、開火接管都不重複出聲。
func _test_cues() -> void:
	var one := CombatReadiness.new()
	one.use_profile(&"rin.rifle")
	var heard: Array[StringName] = []
	one.cue.connect(func(sound: StringName) -> void: heard.append(sound))
	_run(one, true, 4.0)
	check(heard.is_empty(), "standing around makes no weapon sound")
	_run(one, false, 1.5)
	check(heard == [&"ready_gun_up"], "raising the gun is heard once: %s" % [heard])
	_run(one, true, 0.1)
	check(heard.size() == 1, "the gun is still up while she looks around")
	_run(one, true, 0.9)
	check(heard == [&"ready_gun_up", &"ready_gun_down"], "lowering it is heard once: %s" % [heard])
	for i in 20:
		_run(one, i % 2 == 0, 0.1)
	check(heard.size() == 2, "flickering in and out stays quiet: %s" % [heard])
	_run(one, true, 4.0)
	heard.clear()
	one.snap_ready()
	_run(one, false, 0.5)
	_run(one, true, 4.0)
	heard.erase(&"ready_gun_down")
	one.update(DT, false, 6.0, true)
	check(heard.is_empty(), "a shot, a blow or a reload covers the raise: %s" % [heard])


func _test_rin_transitions() -> void:
	for id: String in GUNS:
		for facing: int in [1, -1]:
			var holder := Node2D.new()
			runner.get_tree().root.add_child(holder)
			var rig := CharacterRig.new()
			holder.add_child(rig)
			rig.setup("rin")
			rig.set_weapon(id)
			var input := RigInput.new()
			input.facing = facing
			input.aim_dir = Vector2(facing, 0.0)
			input.ready_profile = StringName("rin." + id)
			input.relaxed = true
			for i in 240:
				rig.animate(DT, input)
			var low := rig.bone(&"hand_front").global_position
			var gun := rig.muzzle_global() - low
			check(gun.y > 0.75 * gun.length() and rig.muzzle_global().y < holder.global_position.y - 1.0, "%s facing %d: standing with nobody to fight, the gun points at the ground without touching it (%s)" % [id, facing, gun])
			check(rig.bone(&"hand_back").global_position.distance_to(low) > 3.0 or absf(rig.bone(&"arm_back_lower").rotation) < 0.4, "%s facing %d: the other hand lets go and hangs" % [id, facing])
			input.works_gun = true
			for i in 20:
				rig.animate(DT, input)
			check(is_zero_approx(rig.animator.readiness.stand), "%s facing %d: the gun is back at the chest when both hands work on it" % [id, facing])
			input.works_gun = false
			var largest := 0.0
			var grip := 0.0
			for phase in 3:
				input.relaxed = phase == 1
				for i in 160:
					var before := rig.bone(&"hand_front").global_position
					rig.animate(DT, input)
					largest = maxf(largest, before.distance_to(rig.bone(&"hand_front").global_position))
					grip = maxf(grip, rig.weapon_root().global_position.distance_to(rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")))
			check(largest <= HAND_STEP_MAX, "%s facing %d: the hand moves without a jump (largest step %.2f)" % [id, facing, largest])
			check(grip < 0.6, "%s facing %d: the gun stays in the hand through the whole motion (%.2f)" % [id, facing, grip])
			check(low.distance_to(rig.bone(&"hand_front").global_position) > 1.0, "%s facing %d: calm and ready are different poses" % [id, facing])
			holder.queue_free()
	await runner.get_tree().process_frame


## 旁邊有自己人（NE-687）：走、跑、跳、衝刺、轉身，準星在哪裡槍口都朝著地上；要用槍時 0.15 秒內舉到準星的方向。
func _test_gun_down_beside_company() -> void:
	for id: String in GUNS:
		var holder := Node2D.new()
		runner.get_tree().root.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		rig.setup("rin")
		rig.set_weapon(id)
		var input := RigInput.new()
		input.ready_profile = StringName("rin." + id)
		input.relaxed = true
		input.gun_down = true
		input.run_speed = 150.0
		for i in 120:
			rig.animate(DT, input)
		var highest := INF
		var grip := 0.0
		var floor_gap := INF
		for how: Array in [[56.0, 1, true, false], [150.0, 1, true, false], [150.0, -1, true, false], [-56.0, 1, true, false], [150.0, 1, false, false], [360.0, 1, true, true]]:
			input.velocity.x = how[0]
			input.facing = how[1]
			input.on_floor = how[2]
			input.dashing = how[3]
			for i in 90:
				input.aim_dir = Vector2(input.facing, 0.0).rotated(sin(i * 0.2) * 1.4)
				rig.animate(DT, input)
				var barrel := rig.muzzle_global() - rig.bone(&"hand_front").global_position
				highest = minf(highest, barrel.y / barrel.length())
				grip = maxf(grip, rig.weapon_root().global_position.distance_to(rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")))
				if input.on_floor:
					floor_gap = minf(floor_gap, holder.global_position.y - rig.muzzle_global().y)
		check(highest > 0.7, "%s: beside a friend the muzzle always points at the ground, wherever the crosshair goes (%.2f)" % [id, highest])
		check(grip < 0.6, "%s: the hand never lets go of the gun while it hangs (%.2f)" % [id, grip])
		check(floor_gap > 0.0, "%s: the hanging muzzle does not dig into the floor (%.2f)" % [id, floor_gap])
		input.velocity.x = 56.0
		input.on_floor = true
		input.dashing = false
		input.aim_dir = Vector2.RIGHT
		for i in 90:
			rig.animate(DT, input)
		input.relaxed = false
		input.gun_down = false
		for i in 9:
			rig.animate(DT, input)
		check(rig.animator.readiness.lowered() < 0.01 and is_zero_approx(rig.animator.readiness.stand), "%s: the gun is up again within 0.15 s" % id)
		holder.queue_free()
	await runner.get_tree().process_frame


## 慢慢走路時（NE-656）：手肘垂在身邊，不往背後頂；踩地的時間裡鞋底多半是平的，離地時腳尖不高高立著。
func _test_rin_walks_naturally() -> void:
	for id: String in GUNS:
		var holder := Node2D.new()
		runner.get_tree().root.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		rig.setup("rin")
		rig.set_weapon(id)
		var input := RigInput.new()
		input.ready_profile = StringName("rin." + id)
		input.relaxed = true
		input.velocity.x = 56.0
		var animator := rig.animator as HumanoidAnimator
		for i in 180:
			rig.animate(DT, input)
		var behind := 0.0
		var steepest := 0.0
		var flat := 0
		var planted := 0
		for i in 180:
			rig.animate(DT, input)
			var upper := animator.bone_pos(&"arm_front_lower") - animator.bone_pos(&"arm_front_upper")
			behind = maxf(behind, -upper.x / upper.length())
			var tilt: float = animator._global_angle[&"foot_front"]
			steepest = maxf(steepest, tilt)
			if animator._cycle < animator._gait_duty:
				planted += 1
				flat += int(absf(tilt) < 0.1)
		check(behind < 0.45, "%s: the elbow hangs beside the ribs while walking, not behind the back (%.2f)" % [id, behind])
		check(steepest < 0.5, "%s: the back foot leaves the ground without standing on its toes (%.2f rad)" % [id, steepest])
		check(flat > planted * 0.5, "%s: the whole sole is on the ground for most of the step (%d of %d frames)" % [id, flat, planted])
		holder.queue_free()
	await runner.get_tree().process_frame


## 往下瞄準時（NE-700）：手肘留在身邊，手仍然握在握把上，槍口照瞄準的角度。
func _test_elbow_stays_beside_when_aiming_down() -> void:
	for skin: String in ["rin", "trooper", "heavy_gunner"]:
		for id: String in (GUNS if skin == "rin" else ["rifle"]):
			var rig := CharacterRig.new()
			runner.get_tree().root.add_child(rig)
			rig.setup(skin)
			rig.set_weapon(id)
			var animator := rig.animator as HumanoidAnimator
			for crouching: bool in [false, true]:
				var input := RigInput.new()
				input.crouching = crouching
				var behind := 0.0
				var slip := 0.0
				var tilt := 0.0
				for degrees in range(0, 90, 10):
					input.aim_dir = Vector2.RIGHT.rotated(deg_to_rad(degrees))
					for i in 40:
						rig.animate(DT, input)
					for side: String in ["front", "back"]:
						var upper := animator.bone_pos(StringName("arm_%s_lower" % side)) - animator.bone_pos(StringName("arm_%s_upper" % side))
						behind = maxf(behind, -upper.x / upper.length())
					var root := rig.weapon_root()
					slip = maxf(slip, root.position.distance_to(animator.bone_pos(&"hand_front") + rig.hand_grip_offset(&"hand_front").rotated(root.rotation)))
					tilt = maxf(tilt, absf(angle_difference(root.rotation, deg_to_rad(degrees))))
				var where := "%s %s%s" % [skin, id, " crouching" if crouching else ""]
				check(behind < HumanoidAnimator.ELBOW_BEHIND * 2.0, "%s: aiming down does not push either elbow out behind the back (%.2f)" % [where, behind])
				check(slip < 0.1 and tilt < 0.02, "%s: the hand stays on the grip and the barrel on the aim (%.2f px, %.3f rad)" % [where, slip, tilt])
			rig.queue_free()
	await runner.get_tree().process_frame


## 過場與場景人物沒有指定動作：放低武器和以前一樣是直線，也沒有任何疊加。
func _test_legacy_unchanged() -> void:
	var one := CombatReadiness.new()
	_run(one, true, 0.1)
	check(is_equal_approx(one.lowered(), one.calm) and is_zero_approx(one.chest()) and is_zero_approx(one.hip_drop()) and one.feet() == Vector4.ZERO, "characters without a profile only lower the weapon")


func _run(one: CombatReadiness, relaxed: bool, seconds: float) -> void:
	for i in maxi(1, roundi(seconds / DT)):
		one.update(DT, relaxed, 6.0)
