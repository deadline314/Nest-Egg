extends ScenarioBase
## 近戰招式的逐格動作量測（NE-488），無頭也能跑：
##   godot --headless --path . res://tools/melee_motion_trace.tscn -- [--weapon=maul] [--facing=-1] [--out=<絕對路徑.json>]
##       [--negative=linear|grip-off]
## 五把近戰武器的每一招在真的遊戲裡從待機出手、播完、再待機 30 格，每個物理影格記錄：招式進度、骨盆位置、
## 每根骨頭的世界角度、兩隻手與兩隻腳的位置、武器角度與刃尖位置、後手到桿上握點的距離。
## 每一招印一行 MELEE_TRACE {...}：
##   rom        每根骨頭在這一招裡轉了多少（度）：看「哪些零件真的在動」——只有手臂在動、髖與胸不動就是只用手揮。
##   hip        骨盆前後、上下移動的範圍（像素）。
##   tip_peak   刃尖速度最快的那一格在哪一段（windup／active／follow／recovery），揮出去的武器應該在出招段最快。
##   tip_stalls 出招前一格到跟隨段之間，刃尖速度掉到峰值兩成以下又加速的次數（每個關鍵點都停一下＝機器人）。
##   anticip    出招前刃尖往反方向（往後）帶的格數（預備）。
##   slide      踩地的腳在招式中滑了多少（像素，累計）。
##   pop        收招回待機後 30 格內，單格角度變化最大的骨頭與角度（度）——交接跳格。
##   grip_gap   握點離掌心最遠多少（像素）；second_gap 雙手招式後手離桿上握點最遠多少（雙手都要握實）。
## 最後一行 MELEE_TRACE_IDLE 量拿著每把武器站著 90 格：武器角度與刃尖每格最大變化（站著不動時武器不抖）。
## --negative=linear 把招式的手部路徑換成直線內插的舊寫法（檢查 tip_stalls 抓得到退化）；grip-off 每格把武器往外推 3 像素
## （檢查 grip_gap 抓得到握點移開）。

const WEAPONS: PackedStringArray = ["blade", "dagger", "glaive", "maul", "whip"]
const BONES: Array[StringName] = [&"hip", &"chest", &"head", &"arm_front_upper", &"arm_front_lower", &"hand_front",
		&"arm_back_upper", &"arm_back_lower", &"hand_back", &"leg_front_upper", &"leg_front_lower", &"foot_front",
		&"leg_back_upper", &"leg_back_lower", &"foot_back"]
const TAIL_FRAMES := 30
const IDLE_FRAMES := 90

var _only := ""
var _facing := 1
var _out := ""
var _negative := ""
var _dump: Dictionary = {}


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--weapon="):
			_only = argument.trim_prefix("--weapon=")
		elif argument.begins_with("--facing="):
			_facing = -1 if argument.trim_prefix("--facing=") == "-1" else 1
		elif argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--negative="):
			_negative = argument.trim_prefix("--negative=")
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	var data := NewEnemiesSuite.arena_data()
	data.chapter = &"ch1_kasa"
	await open_arena("", 12.0, data)
	var old_steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	var idle := {}
	for weapon_id in WEAPONS:
		if not _only.is_empty() and weapon_id != _only:
			continue
		var weapon := load("res://data/weapons/melee/melee_%s.tres" % weapon_id) as WeaponData
		var set := MeleeData.set_of(weapon)
		var moves: Array = set.combo()
		if not set.extension_attack().is_empty():
			moves.append(set.extension_attack())
		if not set.hold().is_empty():
			moves.append(str(set.hold()["attack"]))
		idle[weapon_id] = await _idle(weapon)
		for id: Variant in moves:
			var row := await _trace(weapon, set, str(id))
			print("MELEE_TRACE ", JSON.stringify(row["summary"]))
			_dump["%s/%s" % [weapon_id, id]] = row["frames"]
	print("MELEE_TRACE_IDLE ", JSON.stringify(idle))
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_dump))
			file.close()
	Engine.max_physics_steps_per_frame = old_steps
	await finish()
	await AudioRelease.settle(get_tree())
	get_tree().quit(0)


func _arm(weapon: WeaponData) -> void:
	player._interrupt_melee()
	player.loadout.reset(weapon)
	player._melee_cooldown_left = 0.0
	player._melee_combo_left = 0.0
	place_player(12.0)
	player.facing = _facing
	player.aim_dir = Vector2(_facing, 0)
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2(_facing, 0)
	await settle(40)


func _idle(weapon: WeaponData) -> Dictionary:
	await _arm(weapon)
	var held := player._visual.melee_held()
	var last_angle := NAN
	var last_tip := Vector2.INF
	var worst_angle := 0.0
	var worst_tip := 0.0
	for i in IDLE_FRAMES:
		await get_tree().physics_frame
		await get_tree().process_frame
		var tip := held.tip_point()
		if is_finite(last_angle):
			worst_angle = maxf(worst_angle, absf(angle_difference(last_angle, held.angle())))
			worst_tip = maxf(worst_tip, tip.distance_to(last_tip))
		last_angle = held.angle()
		last_tip = tip
	return {"angle_step_deg": snappedf(rad_to_deg(worst_angle), 0.01), "tip_step_px": snappedf(worst_tip, 0.01)}


func _phase_of(progress: float, follow_end: float) -> String:
	if progress < 0.0:
		return "idle"
	if progress < MeleeModule.POSE_ACTIVE_FROM:
		return "windup"
	if progress < MeleeModule.POSE_RECOVERY_FROM:
		return "active"
	return "follow" if progress < follow_end else "recovery"


func _trace(weapon: WeaponData, set: MeleeSet, id: String) -> Dictionary:
	await _arm(weapon)
	var rig := player._visual.rig
	var held := player._visual.melee_held()
	if not player._start_melee_attack(false):
		return {"summary": {"weapon": weapon.id, "move": id, "error": "no start"}, "frames": []}
	player._melee_attack = set.attack(id, id == set.extension_attack())
	if _negative == "linear":
		_linearize(player._melee_attack)
	var attack: Dictionary = player._melee_attack
	var follow_end := 0.7 + 0.3 * clampf(MeleeMove.follow(attack) / maxf(0.0001, float(attack["recovery"])), 0.0, 1.0)
	var origin := player.global_position
	var frames: Array = []
	var tail := 0
	var guard := 0
	while (player.melee_pose_progress() >= 0.0 or tail < TAIL_FRAMES) and guard < 400:
		await get_tree().physics_frame
		await get_tree().process_frame
		guard += 1
		if player.melee_pose_progress() < 0.0:
			tail += 1
		if _negative == "grip-off":
			held._origin += held._direction * 3.0
		var frame := {"p": snappedf(player.melee_pose_progress(), 0.001), "phase": _phase_of(player.melee_pose_progress(), follow_end),
				"x": snappedf((player.global_position.x - origin.x) * _facing, 0.01), "bones": {}, "pos": {}}
		for bone in BONES:
			if rig.has_bone(bone):
				var node := rig.bone(bone)
				var a := node.global_rotation
				frame["bones"][str(bone)] = snappedf(rad_to_deg(a if _facing > 0 else PI - a), 0.01)
				var local := node.global_position - player.global_position
				frame["pos"][str(bone)] = [snappedf(local.x * _facing, 0.01), snappedf(local.y, 0.01)]
		var tip := held.tip_point() - player.global_position
		frame["tip"] = [snappedf(tip.x * _facing, 0.01), snappedf(tip.y, 0.01)]
		frame["weapon"] = snappedf(rad_to_deg(held.angle()), 0.01)
		var palm := rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")
		frame["grip_gap"] = snappedf(palm.distance_to(held.hold().origin), 0.01)
		frame["second_gap"] = -1.0
		if player.melee.two_handed_now() and held.has_second_grip() and rig.has_bone(&"hand_back"):
			var back := rig.bone(&"hand_back").global_transform * rig.hand_grip_offset(&"hand_back")
			var shaft := held.hold()
			var along := (back - shaft.origin).dot(shaft.x.normalized())
			frame["second_gap"] = snappedf(back.distance_to(shaft.origin + shaft.x.normalized() * along), 0.01)
		frame["feet"] = []
		for foot: StringName in [&"foot_front", &"foot_back"]:
			if rig.has_bone(foot):
				var p := rig.bone(foot).global_position
				frame["feet"].append([snappedf(p.x * _facing, 0.01), snappedf(FLOOR_Y - p.y, 0.01)])
		frames.append(frame)
	return {"summary": _summarize(weapon.id, id, frames), "frames": frames}


## 負控制：招式的手部路徑改成每段各自 smoothstep 內插的舊寫法（關鍵點之間速度歸零）。
func _linearize(attack: Dictionary) -> void:
	attack["path_interp"] = "smoothstep"


func _summarize(weapon_id: String, id: String, frames: Array) -> Dictionary:
	var rom := {}
	var lo := {}
	var hi := {}
	var counts := {}
	var hip_x := Vector2(INF, -INF)
	var hip_y := Vector2(INF, -INF)
	var speeds: Array[float] = []
	var phases: Array[String] = []
	var anticip := 0
	var slide := 0.0
	var pop := {"bone": "", "deg": 0.0}
	var grip_gap := 0.0
	var second_gap := -1.0
	for i in frames.size():
		var f: Dictionary = frames[i]
		counts[f["phase"]] = int(counts.get(f["phase"], 0)) + 1
		if f["phase"] != "idle":
			for bone: String in f["bones"]:
				lo[bone] = minf(float(lo.get(bone, INF)), float(f["bones"][bone]))
				hi[bone] = maxf(float(hi.get(bone, -INF)), float(f["bones"][bone]))
			if f["pos"].has("hip"):
				hip_x = Vector2(minf(hip_x.x, f["pos"]["hip"][0] + f["x"]), maxf(hip_x.y, f["pos"]["hip"][0] + f["x"]))
				hip_y = Vector2(minf(hip_y.x, f["pos"]["hip"][1]), maxf(hip_y.y, f["pos"]["hip"][1]))
			grip_gap = maxf(grip_gap, float(f["grip_gap"]))
			second_gap = maxf(second_gap, float(f["second_gap"]))
		if i > 0:
			var g: Dictionary = frames[i - 1]
			var tip := Vector2(f["tip"][0] + f["x"], f["tip"][1])
			var last := Vector2(g["tip"][0] + g["x"], g["tip"][1])
			speeds.append(tip.distance_to(last))
			phases.append(f["phase"])
			if f["phase"] == "windup" and tip.x < last.x - 0.2:
				anticip += 1
			for k in mini(f["feet"].size(), g["feet"].size()):
				if f["phase"] != "idle" and float(f["feet"][k][1]) < 1.0 and float(g["feet"][k][1]) < 1.0:
					slide += absf(float(f["feet"][k][0]) - float(g["feet"][k][0]))
			if f["phase"] == "idle" and g["phase"] == "idle" or (f["phase"] == "idle" and g["phase"] == "recovery"):
				for bone: String in f["bones"]:
					var d := absf(angle_difference(deg_to_rad(float(g["bones"][bone])), deg_to_rad(float(f["bones"][bone]))))
					if rad_to_deg(d) > float(pop["deg"]):
						pop = {"bone": bone, "deg": snappedf(rad_to_deg(d), 0.1), "frame": i}
	for bone: String in lo:
		rom[bone] = snappedf(rad_to_deg(absf(angle_difference(deg_to_rad(float(lo[bone])), deg_to_rad(float(hi[bone]))))), 0.1)
	var peak := 0
	for i in speeds.size():
		if speeds[i] > speeds[peak]:
			peak = i
	# 從出招前一格到跟隨段結束之間：速度掉到峰值兩成以下、之後又回到峰值四成以上，就算一次「停住再走」。
	var stalls := 0
	var low := false
	var top := speeds[peak] if not speeds.is_empty() else 0.0
	var started := false
	for i in speeds.size():
		if phases[i] == "active" or (i + 1 < phases.size() and phases[i + 1] == "active"):
			started = true
		if not started or phases[i] in ["recovery", "idle"]:
			continue
		if speeds[i] < top * 0.2:
			low = true
		elif low and speeds[i] > top * 0.4:
			stalls += 1
			low = false
	return {"weapon": weapon_id, "move": id, "frames": counts, "rom": rom,
			"hip": {"x": snappedf(hip_x.y - hip_x.x, 0.1), "y": snappedf(hip_y.y - hip_y.x, 0.1)},
			"tip_peak": phases[peak] if not phases.is_empty() else "", "tip_peak_px": snappedf(top, 0.1), "tip_stalls": stalls,
			"anticip": anticip, "slide": snappedf(slide, 0.1), "pop": pop, "grip_gap": snappedf(grip_gap, 0.01), "second_gap": snappedf(second_gap, 0.01)}
