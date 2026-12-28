class_name TurnSuite
extends EnemySuiteBase
## 轉身（NE-590）：面向在按下的那一格就換，畫面用幾格轉過去；支撐腳不滑、關節不脫開、槍口就是子彈出來的地方，
## 轉完之後的姿勢和沒有這個演出的角色一模一樣。

const DT := 1.0 / 60.0
const JOINTS: Array[StringName] = [&"hip", &"chest", &"head", &"arm_front_upper", &"arm_back_upper", &"hand_front", &"hand_back", &"foot_front", &"foot_back"]
const CHAINS: Array = [[&"leg_front_upper", &"leg_front_lower", &"foot_front"], [&"leg_back_upper", &"leg_back_lower", &"foot_back"],
	[&"arm_front_upper", &"arm_front_lower", &"hand_front"], [&"arm_back_upper", &"arm_back_lower", &"hand_back"]]
## 一格裡關節在畫面上最多移動多少（世界像素）：翻面以前會一格跳過整個身體的寬度。
const MAX_JOINT_STEP := 9.0
## 伸在最前面的手掃得最快；以前是一格 32 像素。
const MAX_HAND_STEP := 18.0
const MIRRORED := {&"arm_front_upper": &"arm_back_upper", &"arm_back_upper": &"arm_front_upper"}
const MAX_FRAMES := 14
## 急轉多了煞住與跨出第一步。
const MAX_RUN_FRAMES := 20


func run() -> void:
	_test_data()
	for facing: int in [1, -1]:
		_test_kind(&"stand", facing, 0.0, "")
		_test_kind(&"flick", facing, 0.0, "rifle")
		_test_kind(&"run", facing, 150.0, "rifle")
	_test_brake()
	_test_turn_back()
	_test_interrupted()
	_test_art()
	_test_without_art()
	await _test_player()
	await _test_enemies()
	await _test_crowd()
	await _test_ponytail()


func _test_data() -> void:
	var base := RigTurn.DEFAULTS.duplicate(true)
	RigTurn._merge_numbers(base, {"frames": {"stand": 5}, "step_lift": 2, "unknown": 1}, "test")
	check(base["frames"]["stand"] == 5.0 and base["frames"]["run"] == RigTurn.DEFAULTS["frames"]["run"] and base["step_lift"] == 2.0 and not base.has("unknown"),
			"a character changes only the numbers it writes")


func _pair(weapon: String, skin := "rin") -> Array[CharacterRig]:
	var rigs: Array[CharacterRig] = []
	for turning: bool in [true, false]:
		var rig := CharacterRig.new()
		runner.add_child(rig)
		rig.setup(skin)
		rig.set_weapon(weapon)
		if turning:
			rig.enable_turn()
		rigs.append(rig)
	return rigs


func _step(rigs: Array[CharacterRig], input: RigInput, kind: StringName) -> void:
	for rig in rigs:
		rig.global_position.x += input.velocity.x * DT
		rig.animate(DT, input)
		rig.present_turn(DT, input, kind)


func _at(rig: CharacterRig, bone: StringName) -> Vector2:
	return rig.bone(bone).global_position


## 肢體畫到下一個關節的地方＝下一個關節真正的位置。
func _loosest_joint(rig: CharacterRig) -> float:
	var worst := 0.0
	for chain: Array in CHAINS:
		for i in 2:
			var reach := rig.bone(chain[i]).global_transform * rig.rest(chain[i + 1])
			worst = maxf(worst, reach.distance_to(_at(rig, chain[i + 1])))
	return worst


func _test_kind(kind: StringName, facing: int, speed: float, weapon: String) -> void:
	var label := "%s turn from %s" % [kind, "right" if facing > 0 else "left"]
	var rigs := _pair(weapon)
	var rig := rigs[0]
	var input := RigInput.new()
	input.facing = facing
	input.aim_dir = Vector2(facing, 0.0)
	input.velocity.x = speed * facing
	for i in 90:
		_step(rigs, input, kind)
	var before := {}
	for joint in JOINTS:
		before[joint] = _at(rig, joint)
	input.facing = -facing
	input.aim_dir = Vector2(-facing, 0.0)
	var worst_step := 0.0
	var worst_joint: StringName = &""
	var loosest := 0.0
	var slide := 0.0
	var planted := Vector2.INF
	var last := before
	var frames := 0
	var blended := 0
	for i in 40:
		input.velocity.x = move_toward(input.velocity.x, -speed * facing, 1600.0 * DT)
		_step(rigs, input, kind)
		if i == 0:
			check(rig.facing == -facing and rig.turn.is_active(), "%s: the direction changes on the same frame" % label)
		var turning := rig.turn.body_turning()
		frames += int(turning)
		blended += int(turning and not rig.turn.unblended)
		var now := {}
		for joint in JOINTS:
			now[joint] = _at(rig, joint)
		if turning:
			loosest = maxf(loosest, _loosest_joint(rig))
			for joint in JOINTS:
				if i == 0 and String(joint).begins_with("foot"):
					continue  # 兩腳對調，下面另外量
				var moved: float = now[joint].distance_to(last[joint])
				if MIRRORED.has(joint):  # 轉到正面時左右肩換邊，袖子一樣：看這個位置剛才有沒有肩膀
					moved = minf(moved, now[joint].distance_to(last[MIRRORED[joint]]))
				if String(joint).begins_with("hand"):
					moved *= MAX_JOINT_STEP / MAX_HAND_STEP
				if moved > worst_step:
					worst_step = moved
					worst_joint = joint
			# 支撐腳：起步前一直踩在同一個地方。
			var foot: StringName = [&"foot_front", &"foot_back"][rig.turn._support]
			if kind != &"run" and rig.turn._step_progress(rig.turn._support) <= 0.0:
				if planted == Vector2.INF:
					planted = before[[&"foot_back", &"foot_front"][rig.turn._support]]
				slide = maxf(slide, absf(now[foot].x - planted.x))
		last = now
	check(frames >= 4 and frames <= (MAX_RUN_FRAMES if kind == &"run" else MAX_FRAMES), "%s: finished in %d frames" % [label, frames])
	check(blended == 0 and not rig.turn.unblended, "%s: turning frames are drawn as posed, never blended with the frame before (%d blended)" % [label, blended])
	check(worst_step < MAX_JOINT_STEP, "%s: no joint jumps across the body (%s, %.0f%% of the limit)" % [label, worst_joint, worst_step / MAX_JOINT_STEP * 100.0])
	check(loosest < 0.6, "%s: arms and legs stay joined (%.2f px)" % [label, loosest])
	check(slide < 0.6, "%s: the supporting foot stays put (%.2f px)" % [label, slide])
	var apart := 0.0
	for name in rig.bone_order():
		apart = maxf(apart, _at(rigs[0], name).distance_to(_at(rigs[1], name)))
	check(apart < 0.001, "%s: ends in the untouched pose (%.4f px apart)" % [label, apart])
	check(_same_layers(rigs), "%s: drawing order and parts are back to normal" % label)
	for r in rigs:
		r.free()


func _same_layers(rigs: Array[CharacterRig]) -> bool:
	for i in rigs[0]._parts.size():
		var a := rigs[0]._parts[i]
		var b := rigs[1]._parts[i]
		if a.z_index != b.z_index or a.visible != b.visible or not (a as Node2D).transform.is_equal_approx((b as Node2D).transform):
			return false
	return true


## 轉到一半又轉回來：從畫面上現在的樣子接回去。
## 跑步中急轉的重心：煞車的腳踩在骨盆的舊方向外側不動，身體往新方向倒，另一隻腳跨到新方向；步伐走到哪裡轉都一樣。
func _test_brake() -> void:
	for facing: int in [1, -1]:
		for stride in 6:
			var rigs := _pair("rifle")
			var rig := rigs[0]
			var input := RigInput.new()
			input.facing = facing
			input.aim_dir = Vector2(facing, 0.0)
			input.velocity.x = 150.0 * facing
			for i in 60 + stride * 4:
				_step(rigs, input, &"run")
			input.facing = -facing
			input.aim_dir = Vector2(-facing, 0.0)
			var planted := INF
			var slide := 0.0
			var outside := INF
			var apart := INF
			var leaning := INF
			for i in 9:
				input.velocity.x = move_toward(input.velocity.x, -150.0 * facing, 1600.0 * DT)
				_step(rigs, input, &"run")
				var t := rig.turn._leg_time
				if t < RigTurn.BRAKE_DOWN:
					continue
				var brake := _at(rig, [&"foot_front", &"foot_back"][rig.turn._support]).x
				var step := _at(rig, [&"foot_back", &"foot_front"][rig.turn._support]).x
				var hip := _at(rig, &"hip").x
				planted = brake if planted == INF else planted
				slide = maxf(slide, absf(brake - planted))
				outside = minf(outside, (brake - hip) * facing)
				if t >= 5.0:
					apart = minf(apart, (brake - step) * facing)
					leaning = minf(leaning, (hip - _at(rig, &"head").x) * facing)
			var label := "sharp turn from %s, stride %d" % ["right" if facing > 0 else "left", stride]
			check(slide < 0.6, "%s: the braking foot stays put (%.2f px)" % [label, slide])
			check(outside > 5.0, "%s: the braking foot stands outside the hips on the old side (%.1f px)" % [label, outside])
			check(apart > 10.0, "%s: the other foot steps the new way, feet apart (%.1f px)" % [label, apart])
			check(leaning > 2.0, "%s: the upper body leans the new way (%.1f px)" % [label, leaning])
			for r in rigs:
				r.free()


func _test_turn_back() -> void:
	var rigs := _pair("rifle")
	var input := RigInput.new()
	for i in 60:
		_step(rigs, input, &"stand")
	for flips: Array in [[-1, 3], [1, 2], [-1, 20]]:
		var before := _at(rigs[0], &"hand_front")
		input.facing = flips[0]
		input.aim_dir = Vector2(flips[0], 0.0)
		_step(rigs, input, &"stand")
		var moved := before.distance_to(_at(rigs[0], &"hand_front"))
		check(moved < MAX_HAND_STEP, "turning back mid-way continues from the picture on screen (%.1f px)" % moved)
		for i in int(flips[1]) - 1:
			_step(rigs, input, &"stand")
	check(not rigs[0].turn.is_active() and _at(rigs[0], &"hand_front").distance_to(_at(rigs[1], &"hand_front")) < 0.001, "and still ends in the untouched pose")
	for r in rigs:
		r.free()


## 開火的那一格槍已經在新的方向；衝刺、受傷時整個到位。
func _test_interrupted() -> void:
	var rigs := _pair("rifle")
	var rig := rigs[0]
	var input := RigInput.new()
	for i in 60:
		_step(rigs, input, &"flick")
	input.facing = -1
	input.aim_dir = Vector2.LEFT
	_step(rigs, input, &"flick")
	check(rig.muzzle_global().distance_to(rigs[1].muzzle_global()) > 2.0, "the gun is still on its way round")
	for r in rigs:
		r.refresh_weapon_aim(input)
	check(rig.muzzle_global().distance_to(rigs[1].muzzle_global()) < 0.001, "a shot leaves from the muzzle in the new direction")
	var fired := rig.muzzle_global()
	for r in rigs:
		r.present_turn(DT, input, &"flick")
	check(rig.muzzle_global().distance_to(fired) < 0.001 and rig.turn.is_active(), "the muzzle on screen is where the bullet left while the legs finish")
	input.dashing = true
	_step(rigs, input, &"flick")
	check(not rig.turn.is_active(), "a dash ends the turn at once")
	for r in rigs:
		r.free()


func _turn_pictures(rig: CharacterRig) -> Array[String]:
	var shown: Array[String] = []
	for entry in rig.turn._art:
		if entry["shown"] != null:
			shown.append(String((entry["shown"] as Node).name))
	return shown


## 正面與斜前方的圖只在轉身途中出現，外套脫了就不用穿著外套的圖。
func _test_art() -> void:
	var rigs := _pair("rifle")
	var rig := rigs[0]
	check(rig.turn._art.size() == 5, "Rin's turning pictures all load (%d)" % rig.turn._art.size())
	var input := RigInput.new()
	for i in 30:
		_step(rigs, input, &"stand")
	check(_turn_pictures(rig).is_empty(), "no turning picture while she faces sideways")
	input.facing = -1
	input.aim_dir = Vector2.LEFT
	var seen := {}
	for i in 30:
		_step(rigs, input, &"stand")
		for shown in _turn_pictures(rig):
			seen[shown] = true
	for view: String in ["head_quarter", "head_front", "chest_quarter", "chest_front", "hip_front", "foot_front_front", "foot_back_front"]:
		check(seen.has("turn_" + view), "the turn passes through %s" % view)
	check(_turn_pictures(rig).is_empty(), "and leaves none of them behind")
	rig.set_armor_ratio(0.5)
	input.facing = 1
	input.aim_dir = Vector2.RIGHT
	seen.clear()
	for i in 30:
		_step(rigs, input, &"stand")
		for shown in _turn_pictures(rig):
			seen[shown] = true
	check(seen.has("turn_head_front") and not seen.has("turn_chest_front"), "with the jacket gone the picture of the jacket is not used")
	for r in rigs:
		r.free()


## 沒有替換圖的角色只做厚度位移，一樣轉得完、轉回原樣。
func _test_without_art() -> void:
	var rigs := _pair("", "trooper")
	check(rigs[0].turn != null and rigs[0].turn._art.is_empty(), "a character without turning pictures can still turn")
	var input := RigInput.new()
	for i in 30:
		_step(rigs, input, &"stand")
	input.facing = -1
	input.aim_dir = Vector2.LEFT
	_step(rigs, input, &"stand")
	check(rigs[0].turn.is_active(), "it turns with depth only")
	for i in 30:
		_step(rigs, input, &"stand")
	var apart := 0.0
	for name in rigs[0].bone_order():
		apart = maxf(apart, _at(rigs[0], name).distance_to(_at(rigs[1], name)))
	check(not rigs[0].turn.is_active() and apart < 0.001, "and ends in the untouched pose (%.4f px apart)" % apart)
	for r in rigs:
		r.free()


func _test_player() -> void:
	await open_level(12.0)
	var player := level.player
	var rig := player._visual.rig
	var was_gamepad := AimInput.using_gamepad
	var was_stick := AimInput._last_stick_dir
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	await physics_frames(20)
	AimInput._last_stick_dir = Vector2.LEFT
	await physics_frames(2)
	check(player.facing == -1 and rig.facing == -1 and rig.turn.is_active(), "aiming behind turns the player at once")
	await physics_frames(30)
	check(not rig.turn.is_active(), "the player's turn ends by itself")
	AimInput.using_gamepad = was_gamepad
	AimInput._last_stick_dir = was_stick
	await end_level(level)


func _still_enemy(path: String, tile: float) -> Enemy:
	var enemy := spawn(path, tile)
	enemy.data = enemy.data.duplicate()
	enemy.data.move_speed = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.detect_range = 0.0
	return enemy


## 敵人轉身只改畫面：弱點的受擊框、槍口在每一格都和不演轉身的同一個敵人一樣。
func _test_enemies() -> void:
	await open_level(12.0)
	for name: String in ["grunt", "collector_gunner", "collector_brute"]:
		var pair: Array[Enemy] = []
		for i in 2:
			pair.append(_still_enemy("res://data/enemies/%s.tres" % name, 14.0))
			pair[i]._pose_turn = 0
			pair[i]._rig_input.ready_seed = 1
		await physics_frames(20)
		pair[1].rig.turn = null
		for enemy in pair:
			enemy.facing = -enemy.facing
		var apart := 0.0
		var shown := 0
		for i in 30:
			await physics_frames(1)
			shown += int(pair[0].rig.turn.is_active())
			for k in pair[0]._parts.size():
				apart = maxf(apart, (pair[0]._parts[k]["box"] as Node2D).position.distance_to((pair[1]._parts[k]["box"] as Node2D).position))
			pair[0].rig.turn.restore()  # 出招前就是先還原再算槍口
			apart = maxf(apart, pair[0]._muzzle().distance_to(pair[1]._muzzle()))
		check(shown >= 7 and shown <= MAX_FRAMES and not pair[0].rig.turn.is_active(), "%s: the turn is shown and ends (%d frames)" % [name, shown])
		check(apart < 0.01, "%s: weak spots and muzzle are where they were without the turn (%.3f px)" % [name, apart])
		pair[0].facing = -pair[0].facing
		await physics_frames(3)
		var mid_turn := pair[0].rig.turn.is_active()
		pair[0].hurtbox.receive(lethal())
		await physics_frames(3)
		check(mid_turn and pair[0].is_dying() and pair[0].rig.turn == null and not pair[0].rig._limbs_wait, "%s: killed in the middle of a turn, the body falls with its limbs following" % name)
		for enemy in pair:
			enemy.free()
	await end_level(level)


## 一群人同時轉身：一格最多幾個人重算，每個人還是很快轉完，受擊框當格就換邊。
func _test_crowd() -> void:
	await open_level(12.0)
	var crowd: Array[Enemy] = []
	for i in 10:
		crowd.append(_still_enemy("res://data/enemies/grunt.tres", 13.0 + i * 0.5))
	await physics_frames(20)
	for enemy in crowd:
		enemy.facing = -enemy.facing
	var most := 0
	var ticks := 0
	var turned := {}
	while ticks < 40:
		ticks += 1
		await physics_frames(1)
		var drawn := 0
		for enemy in crowd:
			drawn += int(enemy.rig.turn.is_active() and not enemy._turn_waits)
			if enemy.rig.facing == enemy.facing and not enemy.rig.turn.is_active():
				turned[enemy] = ticks if not turned.has(enemy) else turned[enemy]
		most = maxi(most, drawn)
	check(most > 0 and most <= Enemy.SMOOTH_TURNS + 1, "ten turning at once: at most a few are worked out in one tick (%d)" % most)
	check(turned.size() == crowd.size() and int(turned.values().max()) <= 24, "ten turning at once: all are done quickly (%s)" % [turned.values()])
	await end_level(level)


## 馬尾從根到尾一段一段轉過去：髮尾不能一格跳到另一邊，也要跟得上（NE-709）。
func _test_ponytail() -> void:
	var rig := CharacterRig.new()
	runner.add_child(rig)
	rig.setup(&"rin")
	rig.enable_turn()
	var input := RigInput.new()
	input.on_floor = true
	var piece: HairStrand.Piece = rig.hair.pieces[0]
	var last := NAN
	var start := 0.0
	var farthest := 0.0
	for i in 60:
		input.facing = 1 if i < 30 else -1
		rig.scale.x = input.facing
		rig.animate(1.0 / 60.0, input)
		rig.present_turn(1.0 / 60.0, input, &"stand")
		var tip := (piece.global_transform * piece._deformed[-3]).x
		if i == 29:
			start = tip
		elif i > 29:
			farthest = maxf(farthest, absf(tip - last))
		last = tip
	check(start < -4.0 and last > 4.0, "her ponytail ends up behind her after a turn (%.1f to %.1f)" % [start, last])
	check(farthest < 5.0, "the tip of her ponytail sweeps round in a turn, it never jumps across (%.1f rig pixels in one frame)" % farthest)
	rig.queue_free()
