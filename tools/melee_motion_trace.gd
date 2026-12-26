extends ScenarioBase
## 近戰招式的逐格動作量測（NE-488），無頭也能跑：
##   godot --headless --path . res://tools/melee_motion_trace.tscn -- [--weapon=maul] [--facing=-1] [--out=<絕對路徑.json>]
##       [--negative=linear|grip-off|no-hip] [--aim-down]（往前下 45° 瞄準，量跟著準星的招式）
## 五把近戰武器的每一招在真的遊戲裡從待機出手、播完、再待機 30 格，每個物理影格記錄骨頭的世界角度與位置、刃尖、握點、兩隻腳
## （量法與門檻在 tests/helpers/melee_motion_checks.gd，測試用同一套）。每一招印一行 MELEE_TRACE {...}：
##   rom        每根骨頭在這一招裡轉了多少（度）：看「哪些零件真的在動」。
##   hip        骨盆前後、上下移動的範圍（像素）。
##   tip_peak   刃尖最快的一格在哪一段；tip_stalls 出手到出招段結束之間「停住再走」的次數；anticip 前搖往後帶的格數。
##   slide      踩地的腳累計滑動（像素）；handoff 收招接回待機上半身的二階差分（度／格²）。
##   grip_gap   握點離掌心（像素）；second_gap 雙手招式後手離桿。
##   problems   不合格的項目（空的＝通過）。
## 最後一行 MELEE_TRACE_IDLE 量拿著每把武器站著 90 格：武器角度與刃尖每格最大變化；MELEE_TRACE_DONE failed=N。
## --transitions 改量交接：跑步中出招（按住往前走）、出招一結束就跳、出招中被打（真的受傷反應），以及不出招直接起跳的基準；
## 每一種印一行 MELEE_TRANSITION {...}：交接前後幾格內全部骨頭（含腿）角度的最大二階差分（度／格²）與骨頭
## （跑步中出招看收招接回跑步、出招後跳看起跳前後 6 格、被打斷看打中後 1～8 格；出招本身的揮擊不算）。
## --negative 是故意改壞的對照（檢查要抓得到）：linear 手的路徑每個關鍵點都停住（舊的每段各自緩動）；
## grip-off 每格把武器往外推 3 像素；no-hip 拿掉骨盆的轉動。
## --poses=<資料夾>：每一招每格骨架的姿勢（CharacterRig.pose_snapshot）寫成 <資料夾>/<武器>_<招式>_f<面向>.json，
##   給 rig_joint_audit --replay 逐格重現、量接點（NE-488）。

const WEAPONS: PackedStringArray = ["blade", "dagger", "glaive", "maul", "whip"]
const TAIL_FRAMES := 30
const IDLE_FRAMES := 90

var _only := ""
var _facing := 1
var _out := ""
var _negative := ""
var _transitions := false
var _aim_down := false
var _poses_dir := ""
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
		elif argument == "--transitions":
			_transitions = true
		elif argument == "--aim-down":
			_aim_down = true
		elif argument.begins_with("--poses="):
			_poses_dir = argument.trim_prefix("--poses=").replace("\\", "/")
			DirAccess.make_dir_recursive_absolute(_poses_dir)
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	var data := NewEnemiesSuite.arena_data()
	data.chapter = &"ch1_kasa"
	await open_arena("", 12.0, data)
	var old_steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	var idle := {}
	var failed := 0
	if _transitions:
		await _measure_transitions()
		Engine.max_physics_steps_per_frame = old_steps
		await finish()
		await AudioRelease.settle(get_tree())
		get_tree().quit(0)
		return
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
		moves.append_array(set.link_moves())
		idle[weapon_id] = await _idle(weapon)
		for id: Variant in moves:
			var row := await _trace(weapon, set, str(id))
			print("MELEE_TRACE ", JSON.stringify(row["summary"]))
			failed += 1 if not (row["summary"]["problems"] as PackedStringArray).is_empty() else 0
			_dump["%s/%s" % [weapon_id, id]] = row["frames"]
	print("MELEE_TRACE_IDLE ", JSON.stringify(idle))
	print("MELEE_TRACE_DONE failed=%d" % failed)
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
	var aim := Vector2(_facing, 1.0 if _aim_down else 0.0).normalized()
	player.aim_dir = aim
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = aim
	MeleeMotionChecks.from_same_stance(player)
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


func _trace(weapon: WeaponData, set: MeleeSet, id: String) -> Dictionary:
	await _arm(weapon)
	var held := player._visual.melee_held()
	var origin := player.global_position
	var frames: Array = [MeleeMotionChecks.sample(player, "idle", -1.0, origin, _facing)]
	var poses: Array = [_snapshot(frames[0])]
	if not player._start_melee_attack(false):
		return {"summary": {"weapon": weapon.id, "move": id, "problems": PackedStringArray(["no start"])}, "frames": []}
	player._melee_attack = MeleeMotionChecks.in_place(set.attack(id, id == set.extension_attack()))
	var attack: Dictionary = player._melee_attack
	if _negative == "linear":
		MeleeMotionChecks.stop_every_key(attack)
	var follow_end := MeleeMotionChecks.follow_end(attack)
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
		var frame := MeleeMotionChecks.sample(player, MeleeMotionChecks.phase_of(player.melee_pose_progress(), follow_end), player.melee_pose_progress(), origin, _facing)
		if _negative == "no-hip":
			frame["bones"]["hip"] = 0.0
		frames.append(frame)
		poses.append(_snapshot(frame))
	if not _poses_dir.is_empty():
		var file := FileAccess.open("%s/%s_%s_f%d.json" % [_poses_dir, str(weapon.id).trim_prefix("melee_"), id, _facing], FileAccess.WRITE)
		if file == null:
			push_error("[melee_motion_trace] 寫不出姿勢檔到 " + _poses_dir)
		else:
			file.store_string(JSON.stringify(poses, "", false, true))
			file.close()
	var summary := MeleeMotionChecks.summarize(frames)
	summary["path_stops"] = MeleeMotionChecks.path_stops(attack)
	summary["spins"] = attack.has("spin")
	if attack.has("lift"):
		summary["sink"] = 0.0  # 輕武器的空中招在這裡是站著量的，砍到腳下是本來的動作；落地才砸的招照樣檢查
	summary["weapon"] = weapon.id
	summary["move"] = id
	summary["problems"] = MeleeMotionChecks.problems(summary, MeleeMove.hits(attack).size(), MeleeMove.hands(attack) == 2, 0.0 if attack.get("yank", false) else float(attack["range"]),
			bool(set.hold().get("loop", false)) and str(set.hold().get("attack", "")) == id)
	return {"summary": summary, "frames": frames}


func _measure_transitions() -> void:
	for weapon_id in WEAPONS:
		if not _only.is_empty() and weapon_id != _only:
			continue
		var weapon := load("res://data/weapons/melee/melee_%s.tres" % weapon_id) as WeaponData
		var first := str(MeleeData.set_of(weapon).combo()[0])
		for kind: String in ["jump_only", "run_attack", "attack_jump", "interrupt"]:
			await _arm(weapon)
			var frames: Array = []
			var events: Array[int] = []
			var forward := &"move_right" if _facing > 0 else &"move_left"
			if kind == "run_attack":
				Input.action_press(forward)
				for i in 40:
					await _step(frames)
				events.append(frames.size())
				player._try_melee()
				await _until_melee_ends(frames)
				events.append(frames.size())
				for i in 20:
					await _step(frames)
				Input.action_release(forward)
			elif kind == "attack_jump" or kind == "jump_only":
				for i in 10:
					await _step(frames)
				if kind == "attack_jump":
					player._try_melee()
					await _until_melee_ends(frames)
				events.append(frames.size())
				Input.action_press(&"jump")
				await _step(frames)
				await _step(frames)
				Input.action_release(&"jump")
				for i in 40:
					await _step(frames)
			else:
				player._try_melee()
				while player.melee.phase != MeleeModule.Phase.ACTIVE and frames.size() < 120:
					await _step(frames)
				events.append(frames.size())
				var hit := DamageInfo.new()
				hit.amount = 1
				hit.origin = player.global_position + Vector2(20.0 * _facing, 0.0)
				player._on_damaged(hit)
				for i in 40:
					await _step(frames)
			# 只看交接本身：跑步中出招看收招接回跑步那一刻；被打斷看打中之後；跳看起跳前後（出招的揮擊本來就快，不算）。
			var window := Vector2i(-6, 6)
			if kind == "run_attack":
				events = [events[1]]
			elif kind == "interrupt":
				window = Vector2i(1, 8)
			var worst := _event_jerk(frames, events, window)
			var series: Array = []
			if not str(worst["bone"]).is_empty():
				for i in range(maxi(0, events[0] - 2), mini(frames.size(), events[0] + 10)):
					series.append(snappedf(float(frames[i][worst["bone"]]), 0.1))
			print("MELEE_TRANSITION ", JSON.stringify({"weapon": weapon_id, "kind": kind, "first_move": first, "events": events, "worst": worst, "series": series}))


## 這一格骨架的姿勢；「check」是遊戲裡這一格量到的骨頭世界角度，重現時用來確認姿勢一樣。
func _snapshot(frame: Dictionary) -> Dictionary:
	var record := player._visual.rig.pose_snapshot()
	record["check"] = frame["bones"]
	return record


func _step(frames: Array) -> void:
	await get_tree().physics_frame
	await get_tree().process_frame
	var bones := {}
	var rig := player._visual.rig
	for bone in MeleeMotionChecks.BONES:
		if rig.has_bone(bone):
			var axis := rig.bone(bone).global_transform.x
			bones[str(bone)] = rad_to_deg(Vector2(axis.x * _facing, axis.y).angle())
	frames.append(bones)


func _until_melee_ends(frames: Array) -> void:
	var guard := 0
	while player.melee.phase != MeleeModule.Phase.NONE and guard < 200:
		await _step(frames)
		guard += 1


## 事件前後各 6 格：每根骨頭角度的二階差分最大值（度／格²）。
func _event_jerk(frames: Array, events: Array[int], window := Vector2i(-6, 6)) -> Dictionary:
	var worst := {"bone": "", "deg": 0.0, "frame": -1}
	for event in events:
		for i in range(maxi(2, event + window.x), mini(frames.size(), event + window.y + 1)):
			for bone: String in frames[i]:
				var a := float(frames[i - 2][bone])
				var b := float(frames[i - 1][bone])
				var c := float(frames[i][bone])
				var j := absf(rad_to_deg(angle_difference(deg_to_rad(b), deg_to_rad(c)) - angle_difference(deg_to_rad(a), deg_to_rad(b))))
				if j > float(worst["deg"]):
					worst = {"bone": bone, "deg": snappedf(j, 0.1), "frame": i - event}
	return worst
