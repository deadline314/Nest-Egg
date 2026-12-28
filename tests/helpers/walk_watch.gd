extends RefCounted
## 走路順不順（NE-704）：每格記下身體、頭、兩腳、大腿，再算出前進量的變動、姿勢停住幾格、踩著的腳滑多少。
## 長度單位是角色的腿長（髖到踝），速度是每秒幾個腿長；角度是弧度，面向前方為正。

const BONES: Array[StringName] = [&"hip", &"head", &"foot_front", &"foot_back", &"leg_front_upper", &"leg_back_upper", &"leg_front_lower", &"leg_back_lower",
	&"arm_front_upper", &"arm_back_upper", &"chest"]
const COLUMNS := "t,x,hip_x,hip_y,head_x,head_y,ff_x,ff_y,fb_x,fb_y,ff_a,fb_a,thigh_f,thigh_b,knee_f,knee_b,arm_f,arm_b,chest,cam_x,pelvis"

const HELD := 0.25  ## 兩條大腿相對轉動的速度低於平均的這個比例，就算停住
const HUNG := 0.2  ## 擺在空中的腳相對骨盆往前的速度低於走路速度的這個比例，就算停在前面
const EASE_IN := 30  ## 等速之後再等幾格才算
const FLAT := 0.002  ## 腳掌斜度小於這個（弧度）算踩平

var rig: CharacterRig
var space: CanvasItem  ## 在誰的座標裡量（舞台、關卡）；鏡頭怎麼動都不影響
var leg := 1.0
var rows: Array[PackedFloat64Array] = []
var _clock := 0.0


func _init(watched: CharacterRig, measured_in: CanvasItem) -> void:
	rig = watched
	space = measured_in
	leg = rig.animator._leg_length * absf((space.get_global_transform().affine_inverse() * rig.global_transform).get_scale().y)


## 記下這一格。facing 是面向（1、-1）；camera_x 沒有就不寫。
func take(delta: float, facing: int, body_x: float, camera_x := 0.0) -> void:
	_clock += delta
	var at: Dictionary[StringName, Vector2] = {}
	var to_space := space.get_global_transform().affine_inverse()
	for bone in BONES:
		var p := to_space * rig.bone(bone).global_position
		at[bone] = Vector2(p.x * facing, p.y) / leg
	var foot := func(bone: StringName) -> float:
		var along := rig.bone(bone).global_transform.basis_xform(Vector2.RIGHT)
		return Vector2(along.x * facing, along.y).angle()
	var lean := func(from: StringName, to: StringName) -> float:
		var d: Vector2 = at[to] - at[from]
		return atan2(d.x, d.y)
	var thigh_f: float = lean.call(&"leg_front_upper", &"leg_front_lower")
	var thigh_b: float = lean.call(&"leg_back_upper", &"leg_back_lower")
	rows.append(PackedFloat64Array([_clock, body_x * facing / leg, at[&"hip"].x, at[&"hip"].y, at[&"head"].x, at[&"head"].y,
			at[&"foot_front"].x, at[&"foot_front"].y, at[&"foot_back"].x, at[&"foot_back"].y, foot.call(&"foot_front"), foot.call(&"foot_back"),
			thigh_f, thigh_b, thigh_f - float(lean.call(&"leg_front_lower", &"foot_front")), thigh_b - float(lean.call(&"leg_back_lower", &"foot_back")),
			_bone_lean(&"arm_front_upper", facing), _bone_lean(&"arm_back_upper", facing), _bone_lean(&"chest", facing), camera_x * facing / leg, _bone_lean(&"hip", facing)]))


func _bone_lean(bone: StringName, facing: int) -> float:
	var along := rig.bone(bone).global_transform.basis_xform(Vector2.DOWN)
	return atan2(along.x * facing, along.y)


## 等速那一段的結果：speed 每秒幾個腿長、body／hip／head 前進量偏離平均最多幾成、held 姿勢停住最久幾格、hold 佔一步的幾成、peak 大腿最快是平均的幾倍、
## knee 身體經過支撐腳正上方時那條腿的膝蓋彎多少（弧度）、slip 踩平的腳滑多少（走路速度的幾成）、step 一步多長、arm 上臂擺動幅度、hang 往前跨的腳落地前在空中停住最久幾秒、twist 胸相對骨盆轉動的幅度（弧度）。等速不到一秒回傳空的。
func report() -> Dictionary:
	var speeds := PackedFloat64Array()
	var top := 0.0
	for i in range(1, rows.size()):
		speeds.append((rows[i][1] - rows[i - 1][1]) / (rows[i][0] - rows[i - 1][0]))
		top = maxf(top, speeds[-1])
	var best := Vector2i.ZERO
	var from := 0
	for i in speeds.size() + 1:
		if i == speeds.size() or speeds[i] < 0.95 * top:
			if i - from > best.y - best.x:
				best = Vector2i(from, i)
			from = i + 1
	best += Vector2i(EASE_IN, -EASE_IN / 2)
	if best.y - best.x < 60:
		return {}
	var time := rows[best.y][0] - rows[best.x][0]
	var speed := (rows[best.y][1] - rows[best.x][1]) / time
	var swings := PackedFloat64Array()
	var out := {"speed": speed, "body": 0.0, "hip": 0.0, "head": 0.0, "slip": 0.0, "held": 0, "hang": 0.0}
	var twist := Vector2(INF, -INF)
	var hung := [0.0, 0.0]
	var arm := Vector2(INF, -INF)
	var knees := PackedFloat64Array()  # 兩條腿交錯那一刻，撐著身體那條腿的膝蓋彎多少
	var strides := PackedFloat64Array()  # 兩條腿交錯的時刻，一步一次
	var floor_y := -INF
	for i in range(best.x, best.y):
		floor_y = maxf(floor_y, maxf(rows[i][7], rows[i][9]))
	for i in range(best.x + 1, best.y + 1):
		var now := rows[i]
		var was := rows[i - 1]
		var dt := now[0] - was[0]
		for pair: Array in [["body", 1], ["hip", 2], ["head", 4]]:
			out[pair[0]] = maxf(out[pair[0]], absf((now[pair[1]] - was[pair[1]]) / dt / speed - 1.0))
		for foot: Array in [[6, 7, 10], [8, 9, 11]]:
			var flat := true
			for row: PackedFloat64Array in [was, now]:
				flat = flat and absf(row[foot[2]]) < FLAT and row[foot[1]] > floor_y - 0.01
			var side := 0 if foot[0] == 6 else 1
			if now[foot[0]] > now[2]:  # 已經跨到骨盆前面；踩住的腳相對骨盆是往後退的，不會算進來
				var forward: float = ((now[foot[0]] - now[2]) - (was[foot[0]] - was[2])) / dt / speed
				hung[side] = hung[side] + dt if absf(forward) < HUNG else 0.0
				out["hang"] = maxf(out["hang"], hung[side])
			else:
				hung[side] = 0.0
			if flat:
				out["slip"] = maxf(out["slip"], absf(now[foot[0]] - was[foot[0]]) / dt / speed)
		var spread := now[12] - now[13]
		var spread_was := was[12] - was[13]
		swings.append(absf(spread - spread_was) / dt)
		if (spread > 0.0) != (spread_was > 0.0):
			strides.append(now[0])
			knees.append(absf(now[14] if now[7] > now[9] else now[15]))
		twist = Vector2(minf(twist.x, now[18] - now[20]), maxf(twist.y, now[18] - now[20]))
		arm = Vector2(minf(arm.x, now[16]), maxf(arm.y, now[16]))
	var mean := 0.0
	for swing in swings:
		mean += swing / swings.size()
	var run := 0
	var peak := 0.0
	for swing in swings:
		run = run + 1 if swing < HELD * mean else 0
		out["held"] = maxi(out["held"], run)
		peak = maxf(peak, swing / mean)
	out["peak"] = peak
	out["step"] = speed * (strides[-1] - strides[0]) / (strides.size() - 1) if strides.size() > 1 else 0.0
	out["arm"] = arm.y - arm.x
	out["twist"] = twist.y - twist.x
	knees.sort()
	out["knee"] = knees[-1] if not knees.is_empty() else 0.0
	out["hold"] = float(out["held"]) * time / swings.size() / maxf(0.01, float(out["step"]) / speed)  # 一步裡停住幾成；慢走的一步本來就久，不能只看格數
	return out


func csv() -> String:
	var lines := PackedStringArray([COLUMNS])
	for row in rows:
		var cells := PackedStringArray()
		for value in row:
			cells.append("%.5f" % value)
		lines.append(",".join(cells))
	return "\n".join(lines)
