class_name NpcAnimationSuite
extends TestSuite
## NPC 動畫（NE-83）：動畫資料引用的骨頭都存在、姿勢與循環能運作（坐下降低骨盆、說話改變頭與手臂、循環改變手臂、幅度可調）、
## 沒設定或設錯的循環不會崩潰、走動與持武器時退回人形動畫、NPC 資料的循環名稱會被驗證。
## NE-250：起身前上身先前傾（預備）、坐下與起身沒有跳格；關鍵影格循環每一圈長度略有不同；手勢與切換資料只用每個 NPC 骨架都有的骨頭。

const DATA_PATH := "res://art/rigs/npc_animations.json"
const SKIN := "old_k"


func run() -> void:
	preload("res://tests/helpers/seated_move_checks.gd").readiness(self)
	_test_data_references_real_bones()
	await _test_poses()
	await _test_poses_touch_the_ground()
	await _test_whole_cast_cover()
	_test_cover_survives_repeated_noise()
	_test_cower_restores_current_story_pose()
	_test_rig_follows_story_flag()
	_test_level_people_keep_their_own_rate()
	await _test_talking_and_listening()
	await _test_seated_gestures_clear_the_face()
	await _test_loops()
	await _test_fallbacks()
	await _test_combat_states_use_the_humanoid_animator()
	await _test_springs_add_to_authored_pose()
	_test_garment_hems_swing()
	_test_npc_data_validation()
	_test_keyed_tracks()
	_test_motion_data_bones()
	await _test_posture_transitions()
	await _test_loop_cycles_vary()
	await _test_instance_seat_calibration()


## 建立一個 NPC 動畫器的骨架並跑幾格讓角度穩定。
func _rig_with(input: RigInput, settle := 40) -> CharacterRig:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	check(rig.setup(SKIN, "npc"), "an npc rig builds for %s" % SKIN)
	for i in settle:
		rig.animate(1.0 / 60.0, input)
	await frames(1)
	return rig


func _angle(rig: CharacterRig, bone: StringName) -> float:
	return rig.bone(bone).rotation


func _test_data_references_real_bones() -> void:
	var data := RigLibrary.load_json(DATA_PATH)
	check(not data.is_empty(), "npc animation data loads")
	var rig_bones: Array[String] = []
	for bone: Dictionary in RigLibrary.load_json(str(RigLibrary.character(SKIN).get("rig", ""))).get("bones", []):
		rig_bones.append(str(bone["name"]))
	var specials: Array[String] = ["_hip_x", "_hip_y"]
	for section: String in ["poses", "overlays", "loops"]:
		for key: String in (data.get(section, {}) as Dictionary).keys():
			var entry: Dictionary = data[section][key]
			var names: Array[String] = []
			for bone: Variant in (entry.get("bones", {}) as Dictionary).keys():
				names.append(str(bone))
			for track: Dictionary in entry.get("tracks", []):
				names.append(str(track.get("bone", "")))
				check(float(track.get("period", 1.0)) > 0.0, "%s.%s: a track has a positive period" % [section, key])
			for bone_name in names:
				check(rig_bones.has(bone_name) or specials.has(bone_name), "%s.%s only uses bones the rig has: %s" % [section, key, bone_name])
	for pose: String in ["stand", "sit", "lean", "crouch"]:
		check((data.get("poses", {}) as Dictionary).has(pose), "pose exists: %s" % pose)
	for overlay: String in ["talk", "listen", "wave"]:
		check((data.get("overlays", {}) as Dictionary).has(overlay), "overlay exists: %s" % overlay)


func _test_poses() -> void:
	var input := RigInput.new()
	input.two_handed = false
	var stand := await _rig_with(input)
	var stand_hip := stand.bone(&"hip").position.y
	input.npc_pose = &"sit"
	var sit := await _rig_with(input)
	check(sit.bone(&"hip").position.y > stand_hip + 5.0, "sitting lowers the pelvis (%.1f → %.1f)" % [stand_hip, sit.bone(&"hip").position.y])
	check(_angle(sit, &"leg_front_upper") < -1.0, "sitting puts the thigh forward")
	check(absf(_angle(stand, &"arm_front_upper")) < 0.3, "an unarmed standing npc lets the arm hang (no aiming pose)")
	input.npc_pose = &"lean"
	var lean := await _rig_with(input)
	check(_angle(lean, &"chest") < -0.05, "leaning tips the chest back (%.3f)" % _angle(lean, &"chest"))
	input.npc_pose = &"crouch"
	var crouch := await _rig_with(input)
	check(crouch.bone(&"hip").position.y > stand_hip + 4.0, "crouching lowers the pelvis")


## 坐、蹲的時候每個骨架的腳都平放在地面上：最低的腳離地不超過 0.8 像素（不懸空也不陷地），腳掌接近放平。
## 懸空曾經讓凜蹲在櫃台前「像坐在空氣椅子上」；現在用 IK 把腳放在地上，骨盆下沉的量由資料決定。
func _test_poses_touch_the_ground() -> void:
	var skins := PackedStringArray()
	for dir in DirAccess.get_directories_at("res://art/characters"):
		if FileAccess.file_exists("res://art/characters/%s/character.json" % dir):
			skins.append(dir)
	check(skins.size() >= 10, "the character folders were found (%d)" % skins.size())
	for skin in skins:
		for pose: StringName in [&"sit", &"crouch"]:
			var holder := Node2D.new()
			runner.get_tree().root.add_child(holder)
			var rig := CharacterRig.new()
			holder.add_child(rig)
			if not rig.setup(skin, "npc"):
				holder.queue_free()
				continue
			var input := RigInput.new()
			input.two_handed = false
			input.npc_pose = pose
			for i in 90:
				rig.animate(1.0 / 60.0, input)
			# 這裡量的是腳踝骨頭；另外畫的鞋比較厚的人（npc.body.feet 的 <姿勢>_sole）先扣掉那一截，看得到的鞋底由 ContactLimitsSuite 量。
			var sole := NpcAnimator._num(SoftBody.tuning("feet", skin), String(pose) + "_sole", 0.0) * rig.rest(&"leg_front_lower").length()
			var floating := rig.animator.ground_level() - rig.animator._lowest_foot_y() - sole
			check(absf(floating) <= 0.8, "%s %s: the lowest foot is on the ground (%.2f px off)" % [skin, pose, floating])
			var foot_angle := absf(rig.animator.foot_angle(&"foot_front"))
			check(foot_angle <= 0.35, "%s %s: the foot lies flat (%.2f rad)" % [skin, pose, foot_angle])
			holder.queue_free()
	await frames(1)


func _test_whole_cast_cover() -> void:
	var skins: Dictionary[String, bool] = {}
	for resource in ResourceCatalog.load_dir("res://data/npcs", NpcData, "NpcAnimationSuite"):
		var npc := resource as NpcData
		if not npc.rig_id.is_empty():
			skins[npc.rig_id] = true
	check(skins.has("egret") and skins.has("old_k"), "the cover audit includes the real NPC cast")
	for skin: String in skins:
		var rig := CharacterRig.new()
		runner.get_tree().root.add_child(rig)
		if not rig.setup(skin, "npc"):
			check(false, "NPC rig unavailable for cover: " + skin)
			rig.free()
			continue
		var animator := rig.animator as NpcAnimator
		var input := RigInput.new()
		input.two_handed = false
		for facing_value: int in [1, -1]:
			input.facing = facing_value
			input.aim_dir = Vector2(facing_value, 0)
			input.npc_pose = &"lean" if facing_value == 1 else &"sit"
			for frame in 40:
				rig.animate(1.0 / 60.0, input)
			check(animator.play_gesture(&"cover_head"), "%s can start covering from a resting posture" % skin)
			input.npc_pose = &"crouch"
			for frame in 54:
				rig.animate(1.0 / 60.0, input)
			var head := rig.bone(&"head").global_position
			for side: String in ["front", "back"]:
				var elbow := rig.bone(StringName("arm_%s_lower" % side))
				var wrist := rig.bone(StringName("hand_%s" % side))
				var length := wrist.position.length()
				check(absf(wrapf(elbow.rotation, -PI, PI)) <= 2.40,
					"%s %s cover keeps its elbow within a human folding range" % [skin, side])
				check(wrist.global_position.distance_to(head) <= length * rig.body_scale() * 1.25,
					"%s %s wrist remains near its head while covering" % [skin, side])
			animator.release_gesture()
			input.npc_pose = &"stand"
			for frame in 60:
				rig.animate(1.0 / 60.0, input)
			check(animator._head_cover == 0.0, "%s releases the cover pose and stands normally" % skin)
		rig.queue_free()
		await frames(2)



func _test_cover_survives_repeated_noise() -> void:
	var data := load("res://data/npcs/resident.tres") as NpcData
	var actor := CutsceneActor.new()
	runner.get_tree().root.add_child(actor)
	var ready := actor.setup(data.id, data.rig_id, "", 1.0, "")
	check(ready, "resident uses its production rig for prolonged cover")
	if not ready:
		actor.free()
		return
	var animator := actor.rig.animator as NpcAnimator
	for direction: int in [1, -1]:
		actor.face(direction)
		actor.set_pose(&"idle")
		for tick in 90:
			actor._advance_stage_actor(1.0 / 60.0)
		var awareness := NpcAwareness.new(actor, data)
		var source := Vector2(50 * direction, -6)
		for shot in NpcAwareness.COWER_COUNT:
			awareness.hear(Vector2.ZERO, source, 1.0, false)
		var minimum_cover := 1.0
		var hold_samples := 0
		for frame in 420:
			if frame == 105 or frame == 158:
				awareness.hear(Vector2.ZERO, source, 1.0, false)
			awareness.step(1.0 / 60.0, Vector2.ZERO, Vector2.INF, false)
			actor._advance_stage_actor(1.0 / 60.0)
			if frame >= 60 and awareness.is_cowering():
				minimum_cover = minf(minimum_cover, animator._head_cover)
				hold_samples += 1
		check(hold_samples >= 270 and minimum_cover >= 0.95,
			"both hands stay over the head until the noise has stopped (facing %d, samples %d, cover %.2f)" % [direction, hold_samples, minimum_cover])
		check(not awareness.is_cowering() and animator._head_cover == 0.0 and actor.pose == data.pose,
			"quiet releases the cover and restores the NPC's authored pose")
	actor.free()


## 站在關卡裡的人用自己的更新率（NE-581）：畫面更新再快也不多算，而且一秒鐘動完一秒鐘的動作。
func _test_level_people_keep_their_own_rate() -> void:
	var data := load("res://data/npcs/resident.tres") as NpcData
	var actors: Array[CutsceneActor] = []
	for i in 2:
		var actor := CutsceneActor.new()
		runner.get_tree().root.add_child(actor)
		check(actor.setup(data.id, data.rig_id, "", 1.0, ""), "resident stands in the level")
		actor.in_level = i == 1
		actor.position = runner.get_viewport().get_visible_rect().get_center()
		actor._advance_stage_actor(1.0 / 60.0)
		actors.append(actor)
	var updates := 0
	var widest := 0.0
	for i in 960:
		for actor in actors:
			actor._process(1.0 / 240.0)
		updates += 1 if actors[1]._waited == 0.0 else 0
		for bone_name: StringName in [&"head", &"hand_front", &"hand_back"]:
			widest = maxf(widest, actors[0].rig.bone(bone_name).global_position.distance_to(actors[1].rig.bone(bone_name).global_position))
	check(updates >= 75 and updates <= 260, "a person standing in the level updates 20 to 60 times a second on a 240 Hz screen (%d in four seconds)" % updates)
	check(absf(actors[0]._t - actors[1]._t) <= CutsceneActor.SLOW_STEP, "no time is lost between updates (%.3f / %.3f)" % [actors[0]._t, actors[1]._t])
	check(widest < 1.0, "the pose never strays a pixel from one that updates every frame (%.2f)" % widest)
	var before: Array[Vector2] = []
	var moving := 0
	var stuck := 0
	for actor in actors:
		check(actor.play_gesture(&"greet"), "the resident can raise a hand")
		before.append(actor.rig.bone(&"hand_front").global_position)
	for i in 120:
		var moved: Array[float] = []
		for j in 2:
			actors[j]._process(1.0 / 60.0)
			var at := actors[j].rig.bone(&"hand_front").global_position
			moved.append(at.distance_to(before[j]))
			before[j] = at
		if moved[0] > 0.3:
			moving += 1
			stuck += 1 if moved[1] < 0.02 else 0
	check(moving >= 10 and stuck <= 3, "a hand that moves keeps moving on every frame (%d of %d stood still)" % [stuck, moving])
	actors[1].position.x += 10000.0
	actors[1]._process(1.0 / 60.0)
	updates = 0
	for i in 120:
		actors[1]._process(1.0 / 60.0)
		updates += 1 if actors[1]._waited == 0.0 else 0
	check(updates >= 2 and updates <= 6, "out of view it only moves now and then (%d in two seconds)" % updates)
	for actor in actors:
		actor.free()


func _test_cower_restores_current_story_pose() -> void:
	var data := load("res://data/npcs/ch3_gatekeeper.tres") as NpcData
	var actor := CutsceneActor.new()
	runner.get_tree().root.add_child(actor)
	var ready := actor.setup(data.id, data.rig_id, "", 1.0, "")
	check(ready, "the aftercare actor uses the gatekeeper's production rig")
	if not ready:
		actor.free()
		return
	var previous := GameState.has_flag(data.pose_before_flag)
	for completed_during_cover: bool in [false, true]:
		GameState.set_flag(data.pose_before_flag, false)
		actor.set_pose(data.current_pose(GameState.has_flag))
		for frame in 90:
			actor._advance_stage_actor(1.0 / 60.0)
		var reaction := NpcAwareness.new(actor, data)
		for sound in NpcAwareness.COWER_COUNT:
			reaction.hear(Vector2.ZERO, Vector2(40, -4), 1.0, false)
		check(reaction.is_cowering(), "the gatekeeper crouches when exposed to three nearby sounds")
		var frames_to_quiet := ceili(NpcAwareness.COWER_QUIET * 60.0) + 2
		for frame in frames_to_quiet:
			if frame == 60 and completed_during_cover:
				GameState.set_flag(data.pose_before_flag, true)
			reaction.step(1.0 / 60.0, Vector2.ZERO, Vector2.INF, false)
			actor._advance_stage_actor(1.0 / 60.0)
		check(not reaction.is_cowering() and actor.pose == (data.pose if completed_during_cover else data.pose_before),
			"the gatekeeper resumes the story pose selected by its current flag (aftercare %s, pose %s)" % [completed_during_cover, actor.pose])
	GameState.set_flag(data.pose_before_flag, previous)
	actor.free()


## 早上的老K褲管是濕的，凜從屋頂回來時已經乾了（ST-97）。
func _test_rig_follows_story_flag() -> void:
	var data := load("res://data/npcs/ch2_old_k.tres") as NpcData
	var wet := data.current_rig(func(_flag: StringName) -> bool: return false)
	check(wet == "old_k/wet" and ResourceLoader.exists(RigLibrary.CHARACTER_PATH % wet) and data.current_rig(func(_flag: StringName) -> bool: return true) == "old_k",
			"Old K's trousers are wet until Rin comes back from the roof")


func _test_talking_and_listening() -> void:
	var input := RigInput.new()
	input.two_handed = false
	var quiet := await _rig_with(input)
	var quiet_arm := _angle(quiet, &"arm_front_upper")
	input.talking = true
	var talk := await _rig_with(input, 70)
	check(absf(_angle(talk, &"arm_front_upper") - quiet_arm) > 0.1, "talking moves the arm (gesture)")
	input.talking = false
	input.listening = true
	var listen := await _rig_with(input)
	check(_angle(listen, &"head") > _angle(quiet, &"head") + 0.03, "listening tilts the head")
	input.listening = false
	input.waving = true
	var wave := await _rig_with(input)
	var chin := wave.bone(&"head").global_position
	var waving_hand := wave.bone(&"hand_front").global_position
	var waving_elbow := wave.bone(&"arm_front_lower").global_position
	check(waving_hand.y < chin.y and waving_hand.x > chin.x, "waving raises the hand in front of the head")
	check(waving_elbow.y > chin.y, "the elbow stays below the chin, so the waving arm does not cover the face")


## 坐著、靠著說話時，手勢不能把手掌蓋到自己臉上（手勢的角度是照站姿寫的，疊在本來就彎著的手臂上會彎兩次）。
func _test_seated_gestures_clear_the_face() -> void:
	for skin: String in ["old_k", "rin"]:
		for posture: StringName in [&"sit", &"lean"]:
			var holder := Node2D.new()
			runner.get_tree().root.add_child(holder)
			var rig := CharacterRig.new()
			holder.add_child(rig)
			rig.setup(skin, "npc")
			var input := RigInput.new()
			input.two_handed = false
			input.npc_pose = posture
			input.talking = true
			input.npc_fidget = false
			var covered := 0
			var reach := rig.rest(&"arm_front_lower").length()
			for i in 1800:
				rig.animate(1.0 / 60.0, input)
				for side: StringName in [&"hand_front", &"hand_back"]:
					var from_chin := rig.bone(side).global_position - rig.bone(&"head").global_position
					if from_chin.y < 0.0 and absf(from_chin.x) < reach:  # 往前指的手伸得遠，不算蓋臉
						covered += 1
			check(covered == 0, "%s 用 %s 說話 30 秒，手不會蓋到臉（%d 格）" % [skin, posture, covered])
			holder.queue_free()
			await frames(1)


func _test_loops() -> void:
	var input := RigInput.new()
	input.two_handed = false
	var base := await _rig_with(input)
	var base_arm := _angle(base, &"arm_front_lower")
	input.npc_loop = &"stir"
	var stir := await _rig_with(input)
	check(absf(_angle(stir, &"arm_front_lower") - base_arm) > 0.3, "the stir loop moves the forearm")
	# 幅度倍率：同一時間點，倍率 0 的循環只剩平均值（沒有擺動）。
	var rig := await _rig_with(input, 1)
	var samples_full: Array[float] = []
	var samples_none: Array[float] = []
	for i in 90:
		input.npc_loop_scale = 1.0
		rig.animate(1.0 / 30.0, input)
		samples_full.append(_angle(rig, &"arm_front_lower"))
	var rig_flat := await _rig_with(input, 1)
	for i in 90:
		input.npc_loop_scale = 0.0
		rig_flat.animate(1.0 / 30.0, input)
		samples_none.append(_angle(rig_flat, &"arm_front_lower"))
	check(_range_of(samples_full) > _range_of(samples_none) + 0.1, "loop_scale 0 removes the swing (%.2f vs %.2f)" % [_range_of(samples_full), _range_of(samples_none)])
	input.npc_loop_scale = 1.0
	# 有 gate 的循環（咳嗽）在一個週期裡會有動作的時段與安靜的時段。
	input.npc_loop = &"cough"
	var cough := await _rig_with(input, 1)
	var low := INF
	var high := -INF
	for i in 8 * 30:
		cough.animate(1.0 / 30.0, input)
		var a := _angle(cough, &"chest")
		low = minf(low, a)
		high = maxf(high, a)
	check(high - low > 0.08, "a gated loop (cough) moves during its window (%.2f)" % (high - low))


func _range_of(values: Array[float]) -> float:
	var low := INF
	var high := -INF
	for v in values:
		low = minf(low, v)
		high = maxf(high, v)
	return high - low


func _test_fallbacks() -> void:
	var input := RigInput.new()
	input.two_handed = false
	input.npc_pose = &"no_such_pose"
	input.npc_loop = &"no_such_loop"
	var rig := await _rig_with(input)
	check(rig.is_valid() and absf(_angle(rig, &"arm_front_upper")) < 0.3, "an unknown pose and loop fall back to standing without crashing")


func _test_combat_states_use_the_humanoid_animator() -> void:
	var input := RigInput.new()
	input.two_handed = true
	input.velocity = Vector2(150, 0)
	var run := await _rig_with(input)
	check(absf(_angle(run, &"leg_front_upper")) > 0.1 or absf(_angle(run, &"leg_back_upper")) > 0.1, "walking or running still swings the legs")
	var armed := RigInput.new()
	armed.two_handed = true
	armed.aim_dir = Vector2(1, -1).normalized()
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	rig.setup(SKIN, "npc")
	rig.set_weapon("pistol")
	for i in 40:
		rig.animate(1.0 / 60.0, armed)
	await frames(1)
	check(rig.bone(&"hand_front").global_position.distance_to(rig.weapon_root().global_position) < 2.0, "an armed npc actor still holds the weapon (IK)")


func _test_springs_add_to_authored_pose() -> void:
	# Rin uses the humanoid_tall spring rig. Give its coat bone an authored NPC pose
	# through the same cached data path used by NpcAnimator, then restore that cache.
	var had_cached_data := RigLibrary._json_cache.has(DATA_PATH)
	var previous_data: Dictionary = RigLibrary._json_cache.get(DATA_PATH, {}).duplicate(true)
	var test_data := RigLibrary.load_json(DATA_PATH).duplicate(true)
	var poses: Dictionary = test_data["poses"]
	(poses["stand"]["bones"] as Dictionary)["coat_1"] = 0.35
	(poses["sit"]["bones"] as Dictionary)["coat_1"] = -0.35
	RigLibrary._json_cache[DATA_PATH] = test_data

	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	check(rig.setup("rin", "npc"), "Rin rig loads for authored-cloth spring regression")
	if rig.is_valid() and rig.animator is NpcAnimator and rig.has_bone(&"coat_1"):
		var animator := rig.animator as NpcAnimator
		var input := RigInput.new()
		input.two_handed = false
		input.npc_pose = &"stand"
		for i in 90:
			rig.animate(1.0 / 60.0, input)
		var authored_stand := animator._angles[&"coat_1"]
		var stand_spring := animator._spring_angle[&"coat_1"]
		check(absf(authored_stand) > 0.2, "NPC pose data contributes a nonzero coat author angle (%.3f)" % authored_stand)
		check(is_equal_approx(rig.bone(&"coat_1").rotation, authored_stand + animator._overlay.get(&"coat_1", 0.0) + stand_spring), "spring is added to the authored NPC angle, not substituted")
		var saved_author: float = animator._angles[&"coat_1"]
		var saved_overlay: float = animator._overlay.get(&"coat_1", 0.0)
		var saved_spring: float = animator._spring_angle[&"coat_1"]
		animator._angles[&"coat_1"] = 0.41
		animator._overlay[&"coat_1"] = -0.07
		animator._spring_angle[&"coat_1"] = 0.09
		animator._apply_body()
		var composed_angle := 0.43
		check(is_equal_approx(rig.bone(&"coat_1").rotation, composed_angle), "nonzero authored angle, overlay and spring compose exactly once")
		animator._apply_body()
		check(is_equal_approx(rig.bone(&"coat_1").rotation, composed_angle), "reapplying the body does not accumulate overlay or spring rotation")
		animator._angles[&"coat_1"] = saved_author
		animator._overlay[&"coat_1"] = saved_overlay
		animator._spring_angle[&"coat_1"] = saved_spring
		animator._apply_body()

		# Transition using actual stand/sit pose blending; spring stays separately bounded.
		input.npc_pose = &"sit"
		rig.animate(1.0 / 60.0, input)
		var transition_angle := animator._angles[&"coat_1"]
		check(absf(transition_angle - authored_stand) < 0.7 and not is_equal_approx(transition_angle, -0.35), "stand-to-sit cloth angle transitions instead of snapping")
		for i in 120:
			rig.animate(1.0 / 60.0, input)
		check(absf(animator._angles[&"coat_1"] - -0.35) < 0.04, "sit pose blend reaches its authored cloth angle")

		# The configured spring limits constrain the secondary component independently
		# from the authored pose, which may lie outside those limits.
		animator._spring_velocity[&"coat_1"] = 1000.0
		rig.animate(1.0 / 60.0, input)
		var spring_offset := animator._spring_angle[&"coat_1"]
		check(spring_offset >= -0.120001 and spring_offset <= 0.160001, "spring offset remains within configured min/max (%.3f)" % spring_offset)
		check(is_equal_approx(rig.bone(&"coat_1").rotation, animator._angles[&"coat_1"] + animator._overlay.get(&"coat_1", 0.0) + spring_offset), "spring offset is applied exactly once over the NPC pose")

		# Zero authored angle remains the previous spring-only result.
		(poses["stand"]["bones"] as Dictionary)["coat_1"] = 0.0
		input.npc_pose = &"stand"
		for i in 120:
			rig.animate(1.0 / 60.0, input)
		check(absf(animator._angles[&"coat_1"]) < 0.001, "zero-authored spring bone retains its legacy base angle")
		check(is_equal_approx(rig.bone(&"coat_1").rotation, animator._spring_angle[&"coat_1"]), "zero-authored spring bone exactly matches the previous spring-only output")
	else:
		check(false, "Rin spring fixture exposes the NPC animator and coat_1 bone")
	holder.queue_free()
	var spring_30 := _spring_offset_after(30)
	var spring_60 := _spring_offset_after(60)
	var spring_120 := _spring_offset_after(120)
	check(maxf(absf(spring_30 - spring_60), absf(spring_60 - spring_120)) < 0.01, "spring offset is stable at 30/60/120 FPS (%.4f / %.4f / %.4f)" % [spring_30, spring_60, spring_120])
	if had_cached_data:
		RigLibrary._json_cache[DATA_PATH] = previous_data
	else:
		RigLibrary._json_cache.erase(DATA_PATH)
	await frames(1)


func _spring_offset_after(fps: int) -> float:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rig := CharacterRig.new()
	holder.add_child(rig)
	var result := 0.0
	if rig.setup("rin", "npc") and rig.animator is NpcAnimator and rig.has_bone(&"coat_1"):
		var input := RigInput.new()
		input.two_handed = false
		input.velocity = Vector2(120.0, 0.0)
		for i in fps * 2:
			rig.animate(1.0 / float(fps), input)
		result = (rig.animator as NpcAnimator)._spring_angle[&"coat_1"]
	holder.queue_free()
	return result


func _test_garment_hems_swing() -> void:
	# NE-221：老K的大衣下襬與阿婆的圍裙掛在彈簧骨上，走動時要真的擺動，站定後回到原位。
	for skin: String in ["old_k", "ah_po"]:
		var rig := CharacterRig.new()
		runner.get_tree().root.add_child(rig)
		check(rig.setup(skin, "npc") and rig.has_bone(&"coat_1") and rig.has_bone(&"coat_2"), "%s has hem bones coat_1 and coat_2" % skin)
		if rig.is_valid() and rig.has_bone(&"coat_1"):
			var input := RigInput.new()
			input.two_handed = false
			var rest_angle := rig.bone(&"coat_1").rotation
			input.velocity = Vector2(150.0, 0.0)
			var swing := 0.0
			for i in 60:
				rig.animate(1.0 / 60.0, input)
				swing = maxf(swing, absf(rig.bone(&"coat_1").rotation - rest_angle))
			check(swing > 0.02, "%s hem swings while walking (%.3f rad)" % [skin, swing])
			input.velocity = Vector2.ZERO
			for i in 180:
				rig.animate(1.0 / 60.0, input)
			check(absf(rig.bone(&"coat_1").rotation - rest_angle) < 0.03, "%s hem settles when standing still (%.3f rad)" % [skin, absf(rig.bone(&"coat_1").rotation - rest_angle)])
		rig.queue_free()


func _test_npc_data_validation() -> void:
	check(NpcAnimator.loop_names().has("stir") and NpcAnimator.loop_names().has("hammer"), "the loop names are listed")
	var npc := NpcData.new()
	npc.id = &"test_npc_loop"
	npc.display_name = "測試"
	npc.loop = &"no_such_loop"
	check(not npc.validate().is_empty() and "".join(npc.validate()).contains("no_such_loop"), "an unknown loop name is reported with its place")
	npc.loop = &"stir"
	npc.loop_scale = 0.0
	check("".join(npc.validate()).contains("loop_scale"), "a loop_scale of 0 is reported")


const NPC_SKINS: Array[String] = ["old_k", "nurse", "night_worker", "resident", "mei", "wataru", "ah_po", "repairman_chen", "rin"]


## 關鍵影格：緩動種類、繞回、格式錯誤略過。
func _test_keyed_tracks() -> void:
	check(is_equal_approx(NpcAnimator.keyed([[0.0, 0.0], [0.5, 1.0, "in"]], 0.25), 0.25), "ease-in key: halfway is a quarter")
	check(is_equal_approx(NpcAnimator.keyed([[0.0, 0.0], [0.5, 1.0, "lin"]], 0.25), 0.5), "linear key")
	check(is_equal_approx(NpcAnimator.keyed([[0.0, 0.0], [0.5, 1.0]], 0.75), 0.5), "after the last key it wraps back to the first")
	check(is_equal_approx(NpcAnimator.keyed([[0.5, 1.0], "bad", [0.0, 0.0], ["x", 2]], 0.25), 0.5), "unsorted and broken keys are tolerated")
	check(NpcAnimator.keyed([], 0.3) == 0.0 and NpcAnimator.keyed(["x"], 0.3) == 0.0, "no valid keys gives 0")
	check(absf(NpcAnimator.breath_curve(0.0) + 1.0) < 0.001 and absf(NpcAnimator.breath_curve(0.4) - 1.0) < 0.001, "breathing in takes 40% of the cycle")
	check(absf(NpcAnimator.breath_curve(0.999) + 1.0) < 0.01, "and breathing out the rest, back to the start")


## 每個 NPC 骨架都有手勢、切換、循環用到的骨頭（新增角色時這裡會擋下缺骨頭的資料）。
func _test_motion_data_bones() -> void:
	var data := RigLibrary.load_json(DATA_PATH)
	var used: Dictionary = {}
	var hair: Dictionary = {}  # 用手托頭髮的手勢 → 頭髮的骨頭：只有挑了這個手勢的角色要有
	for title: String in (data.get("gestures", {}) as Dictionary).keys():
		var gesture: Dictionary = data["gestures"][title]
		for section: String in ["pose", "stroke", "sag", "drag", "drag_out"]:
			for bone: Variant in (gesture.get(section, {}) as Dictionary).keys():
				if str(bone).begins_with("hair_"):
					hair.get_or_add(title, []).append(str(bone))
				else:
					used[str(bone)] = "gestures"
		for wiggle: Variant in gesture.get("wiggle", []):
			used[str((wiggle as Dictionary).get("bone", ""))] = "gestures"
	for transition: Variant in (data.get("transitions", {}) as Dictionary).values():
		for bone: Variant in ((transition as Dictionary).get("lead", {}) as Dictionary).keys():
			used[str(bone)] = "transitions"
	check(used.size() > 8, "gestures and transitions use the arm, head and chest bones")
	for skin in NPC_SKINS:
		var bones: Array[String] = ["_hip_x", "_hip_y", String(NpcLife.HEAD_COVER_CHANNEL)]
		for bone: Dictionary in RigLibrary.load_json(str(RigLibrary.character(skin).get("rig", ""))).get("bones", []):
			bones.append(str(bone["name"]))
		for name: String in used.keys():
			check(bones.has(name), "%s has the bone %s used by %s" % [skin, name, used[name]])
		# 角色挑的手勢都存在
		var life: Dictionary = ((RigLibrary.load_json("res://art/motion/%s.json" % skin).get("npc", {}) as Dictionary).get("life", {}) as Dictionary)
		for section: String in ["beat", "fidget"]:
			for gesture_name: Variant in ((life.get(section, {}) as Dictionary).get("vocab", {}) as Dictionary).keys():
				check((data.get("gestures", {}) as Dictionary).has(gesture_name), "%s's %s gesture exists: %s" % [skin, section, gesture_name])
				check((hair.get(gesture_name, []) as Array).all(func(bone: String) -> bool: return bones.has(bone)), "%s has the hair used by %s" % [skin, gesture_name])


## 坐（或蹲）3 秒再站起來：骨盆升起 20% 時上身已經比坐著時前傾（先把重心移到腳上）；坐下與起身全程沒有跳格。
## 蹲是 NE-240 聽到連續槍響時蹲下抱頭用的，深蹲會碰到骨盆下沉上限，也要平順。
func _test_posture_transitions() -> void:
	for low_pose: StringName in [&"sit", &"crouch"]:
		await _test_posture_cycle(low_pose)


func _test_posture_cycle(low_pose: StringName) -> void:
	for skin in NPC_SKINS:
		var holder := Node2D.new()
		runner.get_tree().root.add_child(holder)
		var rig := CharacterRig.new()
		holder.add_child(rig)
		check(rig.setup(skin, "npc"), "%s builds as an NPC" % skin)
		var input := RigInput.new()
		input.two_handed = false
		var dt := 1.0 / 60.0
		var watched: Array[StringName] = [&"chest", &"head", &"arm_front_upper", &"arm_front_lower", &"leg_front_upper", &"leg_front_lower"]
		var series: Dictionary = {}
		for bone in watched:
			series[bone] = [] as Array[float]
		var hips: Array[float] = []
		var chests: Array[float] = []
		for i in int(7.0 / dt):
			var t := i * dt
			input.npc_pose = low_pose if t >= 1.0 and t < 4.0 else &"stand"
			rig.animate(dt, input)
			if t >= 0.5:
				for bone in watched:
					(series[bone] as Array[float]).append(rig.bone(bone).rotation)
			if t >= 3.5:
				hips.append(rig.bone(&"hip").global_position.y)
				# 上身前傾＝骨盆、腰椎、胸椎三段加起來（NE-585）
				chests.append(rig.bone(&"hip").rotation + rig.bone(&"chest").rotation + rig.bone(SoftBody.UPPER_CHEST).rotation)
		var worst := 0.0
		var where := ""
		for bone in watched:
			var values: Array[float] = series[bone]
			for i in range(2, values.size()):
				var jerk := absf(values[i] - 2.0 * values[i - 1] + values[i - 2])
				if jerk > worst:
					worst = jerk
					where = "%s@%.2fs" % [bone, 0.5 + i * dt]
		check(worst < 0.035, "%s: %s down and standing up have no popping frames (%.4f at %s; old code 0.106)" % [skin, low_pose, worst, where])
		var seated_hip := hips[0]
		var standing_hip := hips[hips.size() - 1]
		var seated_chest := chests[0]
		var lean := 0.0
		for i in hips.size():
			if (seated_hip - hips[i]) >= 0.2 * (seated_hip - standing_hip):
				lean = chests[i] - seated_chest
				break
		check(seated_hip - standing_hip > 2.0, "%s: the hips rise when standing up from %s (%.1f px)" % [skin, low_pose, seated_hip - standing_hip])
		check(lean > 0.08, "%s: leans the upper body forward before rising from %s (%.3f rad)" % [skin, low_pose, lean])
		holder.queue_free()
		await frames(1)


## 敲打循環：每一圈的長度略有不同（不是機器重複），但都在資料的變化範圍內。
func _test_loop_cycles_vary() -> void:
	var input := RigInput.new()
	input.two_handed = false
	input.npc_loop = &"hammer"
	var rig := await _rig_with(input, 1)
	var dt := 1.0 / 120.0
	var strikes: Array[float] = []
	var previous := 0.0
	for i in int(12.0 / dt):
		rig.animate(dt, input)
		var a := rig.bone(&"arm_front_upper").rotation
		if i > 120 and previous < -1.0 and a >= -1.0:  # 手臂往下敲過 -1.0 弧度的瞬間
			strikes.append(i * dt)
		previous = a
	var loop: Dictionary = RigLibrary.load_json(DATA_PATH)["loops"]["hammer"]
	var period := float(loop["period"])
	var vary := float(loop["vary"])
	var gaps: Array[float] = []
	for i in range(1, strikes.size()):
		gaps.append(strikes[i] - strikes[i - 1])
	check(gaps.size() >= 6, "the hammer strikes repeatedly (%d strikes)" % strikes.size())
	if gaps.is_empty():
		return
	check(gaps.max() - gaps.min() > period * 0.04, "the strikes are not perfectly regular (%.3f–%.3f s)" % [gaps.min(), gaps.max()])
	check(gaps.min() > period * (1.0 - vary) - 0.05 and gaps.max() < period * (1.0 + vary) + 0.05, "but stay within the data's variation (%.2f s ±%d%%)" % [period, int(vary * 100)])


## BG-46：按真座面校準此演員的坐姿；預設、其他演員及共用姿勢資料不受影響。
func _test_instance_seat_calibration() -> void:
	var holder := Node2D.new()
	runner.get_tree().root.add_child(holder)
	var rigs: Array[CharacterRig] = []
	for calibrated in [false, true]:
		var rig := CharacterRig.new()
		holder.add_child(rig)
		check(rig.setup("ali", "npc"), "Ali's calibrated seat rig builds")
		if calibrated:
			(rig.animator as NpcAnimator).seated_sag = 0.43
		rigs.append(rig)
	var input := RigInput.new()
	input.npc_pose = &"sit"
	input.two_handed = false
	for tick in 120:
		for rig in rigs:
			rig.animate(1.0 / 60.0, input)
	var baseline := rigs[0].animator
	var fitted := rigs[1].animator
	var baseline_contact := 265.5 + (baseline.bone_pos(&"hip").y + 3.5) * 3.9
	var fitted_contact := 265.5 + (fitted.bone_pos(&"hip").y + 3.5) * 3.9
	check(absf(baseline_contact - 209.0) > 2.0, "negative control: the uncalibrated chair pose misses this seat")
	check(absf(fitted_contact - 209.0) <= 0.5, "the calibrated pelvis contacts the real seat (%.3f)" % fitted_contact)
	check(absf(fitted.ground_level() - fitted._lowest_foot_y()) * 3.9 <= 0.5, "calibration keeps the feet planted")
	for bone: StringName in [&"leg_front_lower", &"leg_back_lower", &"foot_front", &"foot_back"]:
		check(is_equal_approx(rigs[1].bone(bone).position.length(), rigs[1].rest(bone).length()), "seat fitting preserves %s length" % bone)
	check((rigs[0].animator as NpcAnimator).seated_sag == -1.0, "another actor retains the original pose")
	check(is_equal_approx(float(RigLibrary.load_json(DATA_PATH)["poses"]["sit"]["feet"]["sag"]), 0.475), "the shared pose data was not mutated")
	input.npc_pose = &"stand"
	for tick in 120:
		for rig in rigs:
			rig.animate(1.0 / 60.0, input)
	var stand_error := (fitted.ground_level() - fitted._lowest_foot_y()) * 3.9
	print("SEAT_STAND_DIAGNOSTIC fitted=", stand_error, " baseline=", (baseline.ground_level() - baseline._lowest_foot_y()) * 3.9,
		" feet_weight=", (fitted as NpcAnimator)._feet_w, " pose=", (fitted as NpcAnimator)._pose_now, " hip=", fitted.bone_pos(&"hip"))
	check(absf(fitted.ground_level() - fitted._lowest_foot_y()) <= 0.5, "standing up retains the existing half-world-pixel foot tolerance (%.3f world px)" % (stand_error / 3.9))
	check(is_equal_approx(fitted.ground_level() - fitted._lowest_foot_y(), baseline.ground_level() - baseline._lowest_foot_y()), "the calibrated actor has exactly the baseline standing ground contact")
	holder.queue_free()
	await frames(1)
