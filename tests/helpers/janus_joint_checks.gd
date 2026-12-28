class_name JanusJointChecks
extends Node
## 守門人機器的接點（NE-640，待看 25）：每一格量「零件接在上一節的那一點」離上一節多遠，量的是畫圖用的同一份位置。
## 整場戰鬥的測試都開著它，另外把伸縮、傾斜的每一種組合掃一遍。

const TOLERANCE := 0.05
## 一格之內滑座最多移多遠：轉向、合上、彈開都不能用跳的。
const MAX_STEP := 7.0
const POST := Rect2(22.0, -102.0, 11.0, 84.0)
const HOUSING := Rect2(-40.0, -66.2, 21.5, 30.0)
## [零件, 零件上的點, 接在誰身上, 那一點要落在這個範圍裡]。
const JOINTS: Array[Array] = [
	[&"frame", Vector2(-27.0, -17.5), &"base", Rect2(-34.0, -20.2, 14.6, 7.0)], [&"frame", Vector2(27.7, -17.5), &"base", Rect2(19.9, -20.2, 15.7, 7.0)],
	[&"scan_rail", Vector2(0.0, -48.0), &"frame", POST], [&"scan_block", Vector2.ZERO, &"scan_rail", Rect2(-2.4, -51.5, 4.8, 50.0)], [&"scanner", Vector2.ZERO, &"scan_block", Rect2(-2.0, -2.0, 4.0, 4.0)],
	[&"bar_seat", Vector2(-10.0, 6.0), &"frame", POST], [&"bar", Vector2.ZERO, &"bar_seat", Rect2(-2.0, -2.0, 4.0, 4.0)],
	[&"shoe_low", Vector2(-7.0, 0.0), &"frame", Rect2(22.0, -102.0, 11.0, 90.0)], [&"shoe_high", Vector2(-7.0, 0.0), &"frame", Rect2(22.0, -102.0, 11.0, 90.0)],
	[&"hatch", Vector2.ZERO, &"frame", HOUSING], [&"comm", Vector2(0.0, 0.2), &"frame", Rect2(-15.9, -121.8, 23.8, 5.8)]]
## 兩側夾臂各一套：[哪一節, 點, 接在哪一節, 範圍]。
const ARM_JOINTS: Array[Array] = [
	[JanusArms.HANG_OUTER, Vector2(0.0, -4.0), JanusArms.BEAM, Rect2(-51.0, -5.5, 58.0, 11.0)],
	[JanusArms.HANG_MID, Vector2(0.0, -24.0), JanusArms.HANG_OUTER, Rect2(-3.75, 0.0, 7.5, 28.0)],
	[JanusArms.HANG_INNER, Vector2(0.0, -24.0), JanusArms.HANG_MID, Rect2(-2.6, -27.0, 5.2, 27.0)],
	[JanusArms.BLOCK, Vector2(0.0, 4.0), JanusArms.HANG_INNER, Rect2(-1.75, -27.0, 3.5, 27.0)],
	[JanusArms.ARM_OUTER, Vector2.ZERO, JanusArms.BLOCK, Rect2(-2.0, -2.0, 4.0, 4.0)], [JanusArms.AXLE, Vector2.ZERO, JanusArms.BLOCK, Rect2(-2.0, -2.0, 4.0, 4.0)],
	[JanusArms.ARM_MID, Vector2(-21.0, 0.0), JanusArms.ARM_OUTER, Rect2(0.0, -3.9, 26.0, 7.8)],
	[JanusArms.ARM_INNER, Vector2(-20.0, 0.0), JanusArms.ARM_MID, Rect2(-24.0, -2.6, 25.0, 5.2)]]
## 一定要量到的時候。
const MOMENTS: Array[StringName] = [&"facing right", &"facing left", &"arms coming out", &"holding the chair", &"longest arm", &"lowest arm", &"both arms shut", &"turned with the arms out", &"frame rocking",
		&"shield crooked", &"shield crooked and up", &"scanner broken", &"bar broken", &"hatch gone", &"switched off", &"rolling home"]

var gaps: Dictionary[String, float] = {}
var where: Dictionary[String, String] = {}
var seen: Dictionary[StringName, bool] = {}
var frames := 0
var worst_step := 0.0

var _boss: JanusBoss
var _gantry: JanusGantry
var _closing: JanusClosing
var _last: Array[Vector2] = []
var _facing := 0
var _x := 0.0


func _init() -> void:
	process_physics_priority = 1000


func watch(boss: JanusBoss) -> void:
	_boss = boss
	_gantry = boss.gantry if boss != null else null
	_closing = boss.closing if boss != null else null
	_last.clear()
	_facing = 0


static func gap_of(parts: Dictionary[StringName, Transform2D], child: StringName, at: Vector2, parent: StringName, room: Rect2) -> float:
	var point := parts[parent].affine_inverse() * (parts[child] * at)
	return point.distance_to(point.clamp(room.position, room.end))


## 目前每個接點差多遠；壞掉、已經拿掉的不量。
static func measure(gantry: JanusGantry) -> Dictionary[String, float]:
	var found: Dictionary[String, float] = {}
	for joint in JOINTS:
		var id: StringName = joint[0]
		if id == &"bar" and gantry.bar_gone or id == &"hatch" and gantry.hatch_gone or id == &"comm" and gantry.comm_gone or String(id).begins_with("shoe") and gantry.shield_down:
			continue
		var key := "%s on %s" % [id, joint[2]]
		found[key] = maxf(found.get(key, 0.0), gap_of(gantry.parts, id, joint[1], joint[2], joint[3]))
	for side: int in [-1, 1]:
		var names: Array = JanusArms.NAMES[side]
		for joint in ARM_JOINTS:
			found["%s on %s" % [names[joint[0]], names[joint[2]]]] = gap_of(gantry.parts, names[joint[0]], joint[1], names[joint[2]], joint[3])
		# 樑裡面那一頭還在束環後面。
		found["%s in its collar" % names[JanusArms.BEAM]] = maxf(0.0, (gantry.parts[&"frame"].affine_inverse() * (gantry.parts[names[JanusArms.BEAM]] * Vector2(-51.0, 0.0))).x * side - 29.0)
	return found


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_gantry) or not _gantry.is_inside_tree() or _gantry.parts.is_empty():
		return
	frames += 1
	var now := measure(_gantry)
	for key in now:
		if now[key] > gaps.get(key, -1.0):
			gaps[key] = now[key]
			where[key] = "facing %d, pitch %.3f, lift %.2f, bolts %d, rear %s, front %s" % [_gantry.facing, _gantry.pitch, _gantry.lift, _gantry.bolts, _arm(-1), _arm(1)]
	_step()
	_note()


func _arm(side: int) -> String:
	var arm := _gantry.arms.side(side)
	return "(%.1f %.1f %.1f fold %.2f)" % [arm.x, arm.y, arm.face, arm.fold]


func _step() -> void:
	var at: Array[Vector2] = []
	for world: int in [-1, 1]:
		at.append(_gantry.mirror(_gantry.parts[JanusArms.NAMES[world * _gantry.facing][JanusArms.BLOCK]].origin))
	for i in _last.size():
		if at[i].distance_to(_last[i]) > worst_step:
			worst_step = at[i].distance_to(_last[i])
			where[""] = "%s to %s, rear %s, front %s" % [_last[i], at[i], _arm(-1), _arm(1)]
	_last = at


func _note() -> void:
	var arms := _gantry.arms
	var out := arms.front.fold <= 0.0
	seen[&"facing right" if _gantry.facing > 0 else &"facing left"] = true
	_mark(&"arms coming out", arms.front.fold > 0.05 and arms.front.fold < 0.95)
	_mark(&"longest arm", arms.reach(1) > 25.0)
	_mark(&"lowest arm", arms.front.y > -38.0)
	_mark(&"turned with the arms out", out and _facing != 0 and _facing != _gantry.facing)
	_mark(&"frame rocking", absf(_gantry.pitch) > 0.03)
	_mark(&"shield crooked", _gantry.bolts == 1 and not _gantry.shield_down)
	_mark(&"shield crooked and up", _gantry.bolts == 1 and not _gantry.shield_down and _gantry.lift > 0.9)
	_mark(&"scanner broken", _gantry.scanner_gone and _gantry.arm > 1.0)
	_mark(&"bar broken", _gantry.bar_gone)
	_mark(&"hatch gone", _gantry.hatch_gone)
	_mark(&"switched off", not _gantry.powered)
	if is_instance_valid(_closing):
		_mark(&"holding the chair", _closing.gripping and _closing.closed.max() >= JanusClosing.GRIP_FRONT)
		_mark(&"both arms shut", _closing.closed.min() >= 1.0 and _closing.shutting)
	_mark(&"rolling home", _gantry.get_parent().name == "ParkedGantry" and absf(_gantry.global_position.x - _x) > 0.01)
	_facing = _gantry.facing
	_x = _gantry.global_position.x


func _mark(moment: StringName, now: bool) -> void:
	if now:
		seen[moment] = true


func report(suite: EnemySuiteBase) -> void:
	for moment in MOMENTS:
		suite.check(seen.has(moment), "the joints were measured while: %s" % moment)
	for key in gaps:
		suite.check(gaps[key] <= TOLERANCE, "%s never comes apart in %d frames (%.2f at %s)" % [key, frames, gaps[key], where[key]])
	suite.check(worst_step <= MAX_STEP, "the arms never jump (%.1f in one frame, %s)" % [worst_step, where.get("", "")])


## 每一種組合：伸出多少、收了多少、降多低、車身傾多少、盾架歪不歪；最後故意拆開一節，量得出來才算數。
static func sweep(suite: EnemySuiteBase, gantry: JanusGantry) -> void:
	var worst := 0.0
	var at := ""
	for out: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for closed: float in [JanusClosing.SHUT_WINDUP, 0.0, 0.5, 1.0, JanusClosing.GRIP_FRONT + 0.025]:
			for drop: float in [0.0, JanusClosing.GRIP_DROP]:
				for pitch: float in [-JanusWorks.PITCH_MAX, 0.0, JanusWorks.PITCH_MAX]:
					for lift: float in [0.0, 0.5, 1.0]:
						gantry.arms.pose(-1, out, JanusClosing.CLAMP_Y + drop, closed, 0.0)
						gantry.arms.pose(1, out, JanusClosing.CLAMP_Y + drop, closed, 1.0)
						gantry.pitch = pitch
						gantry.lift = lift
						gantry.bolts = 1 if lift > 0.0 else 2
						gantry.arm_height = lerpf(8.0, 44.0, lift)
						gantry.refresh()
						var now := measure(gantry)
						for key in now:
							if now[key] > worst:
								worst = now[key]
								at = "%s, out %.2f, closed %.2f, drop %.0f, pitch %.2f, lift %.1f" % [key, out, closed, drop, pitch, lift]
	suite.check(worst <= TOLERANCE, "no part leaves the one it hangs on, however far it reaches (%.2f %s)" % [worst, at])
	gantry.parts[&"front_hang_inner"] = gantry.parts[&"front_hang_inner"] * Transform2D(0.0, Vector2(0.0, 30.0))
	suite.check(measure(gantry)["front_hang_inner on front_hang_mid"] > 5.0, "a part pulled out on purpose is noticed")
