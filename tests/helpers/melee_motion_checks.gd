class_name MeleeMotionChecks
extends RefCounted
## 近戰招式的動作品質（NE-488）：同一套量法給測試（MeleeWeaponsSuite）與逐格量測工具（tools/melee_motion_trace.tscn）用。
## 一格紀錄（sample）是朝右空間、以招式開始時腳底為原點的骨頭世界角度（度）與位置、刃尖、握點離掌心的距離、兩隻腳。
## summarize 把一整招整理成指標，problems 依門檻列出不合格的項目（空的＝通過）。

const BONES: Array[StringName] = [&"hip", &"chest", &"head", &"arm_front_upper", &"arm_front_lower", &"hand_front",
		&"arm_back_upper", &"arm_back_lower", &"hand_back", &"leg_front_upper", &"leg_front_lower", &"foot_front",
		&"leg_back_upper", &"leg_back_lower", &"foot_back"]
## 交接檢查只看上半身（腿由腳的 IK 決定，落腳本來就是一下停住）。
const HANDOFF_BONES: Array[String] = ["hip", "chest", "head", "arm_front_upper", "arm_front_lower", "hand_front", "arm_back_upper", "arm_back_lower", "hand_back"]
## 腳踝到腳掌前端多遠（像素）。
const BALL := 5.6
const LIMITS := {
	"hip_rom": 3.0,        # 骨盆至少轉幾度（身體有參與）
	"head_over_chest": 2.0, # 頭的轉動最多比胸多幾度（頭要穩）
	"slide": 1.5,          # 踩地的腳累計滑動（像素）
	"handoff_jerk": 16.0,  # 收招接回待機的上半身二階差分（度／格²）
	"grip_gap": 0.6,       # 握點離掌心（像素）
	"second_gap": 1.0,     # 雙手招式後手離桿（像素）
	# 出招段刃尖離胸口的最遠距離要和判定範圍對得上（同 MeleeSuite 的畫面射程檢查）。
	"reach_short": 0.85,
	"reach_long": 1.3,
	"reach_slack": 10.0,
	"zigzags": 3,          # 軟鞭折成鋸齒的地方（一格裡幾處）
	"sink": 3.0,
	"off_feet": 6.5,       # 招式裡轉身時，骨盆超出兩個腳踝多遠（像素）：再多就像整個人往後倒
}


## 鞭子在前搖走到這裡以後就把鞭梢往前甩，出手那幾格是鞭梢到位：這段時間最快也算揮出去的時候。
const WHIP_THROWN := 0.7


## 每一招都從同一格開始量：備戰的站姿、呼吸、垂著的鞭子從頭算。不然同一招會隨她當下吸到哪一口氣、有沒有放鬆，時過時不過。
static func from_same_stance(player: Player) -> void:
	var animator := player._visual.rig.animator
	animator._time = 0.0
	animator.readiness._time = 0.0
	animator.readiness.reset(false)
	player._visual._combat_hold = 60.0
	if player._visual.melee_held().whip() != null:
		player._visual.melee_held().whip().clear()  # 鞭子重新垂好，不留著上一招甩到一半的樣子


## 滑到人背後的那一招（slip）單獨量時面前沒有人：拿掉滑步與轉身，只量刺出去的那一下；滑過去的樣子由 _test_dagger_slip 量。
static func in_place(attack: Dictionary) -> Dictionary:
	if not attack.has("slip"):
		return attack
	var out := attack.duplicate(true)
	out.erase("slip")
	out.erase("spin")
	return out


static func sample(player: Player, phase: String, progress: float, origin: Vector2, facing: int) -> Dictionary:
	var rig := player._visual.rig
	var held := player._visual.melee_held()
	var frame := {"p": snappedf(progress, 0.001), "phase": phase, "x": snappedf((player.global_position.x - origin.x) * facing, 0.01), "bones": {}, "pos": {}}
	for bone in BONES:
		if rig.has_bone(bone):
			var node := rig.bone(bone)
			# 朝左時骨架是鏡像的：用骨頭 x 軸的方向鏡像回朝右再算角度（global_rotation 在負縮放下拆出來的角度不可靠）。
			var axis := node.global_transform.x
			frame["bones"][str(bone)] = snappedf(rad_to_deg(Vector2(axis.x * facing, axis.y).angle()), 0.01)
			var local := node.global_position - player.global_position
			frame["pos"][str(bone)] = [snappedf(local.x * facing, 0.01), snappedf(local.y, 0.01)]
	var tip := held.striking_end(player.melee.attack) - player.global_position
	frame["butt"] = bool(player.melee.attack.get("butt", false))
	frame["tip"] = [snappedf(tip.x * facing, 0.01), snappedf(tip.y, 0.01)]
	frame["hand_turn"] = player._visual._input.melee_hand_turn
	frame["low"] = snappedf(held.drawn_tip().y - player.global_position.y, 0.01)
	frame["zigzags"] = held.whip().zigzags() if held.whip() != null and held.whip().is_laid() else 0
	frame["weapon"] = snappedf(rad_to_deg(held.angle()), 0.01)
	if player.melee.phase == MeleeModule.Phase.ACTIVE:
		var chest := player.global_position + Vector2(0.0, -Player.BODY_SIZE.y * 0.55)
		frame["reach"] = snappedf((held.striking_end(player.melee.attack) - chest).dot(player.melee.swing_direction), 0.1)
	var palm := rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")
	frame["grip_gap"] = snappedf(palm.distance_to(held.hold().origin), 0.01)
	frame["second_gap"] = -1.0
	if player.melee.two_handed_now() and MeleeMove.second_hold(player.melee.attack, player.melee_pose_progress()) >= 1.0 and held.has_second_grip() and rig.has_bone(&"hand_back"):
		var back := rig.bone(&"hand_back").global_transform * rig.shaft_grip_offset(&"hand_back")
		var shaft := held.hold()
		var along := (back - shaft.origin).dot(shaft.x.normalized())
		frame["second_gap"] = snappedf(back.distance_to(shaft.origin + shaft.x.normalized() * along), 0.01)
	frame["feet"] = []
	for foot: StringName in [&"foot_front", &"foot_back"]:
		if rig.has_bone(foot):
			var p := rig.bone(foot).global_position
			frame["feet"].append([snappedf(p.x * facing, 0.01), snappedf(player.global_position.y - p.y, 0.01)])
	if rig.turn != null and rig.turn.is_spinning() and frame["feet"].size() == 2:
		var hip := rig.bone(&"hip").global_position.x * facing
		var feet := Vector2(minf(frame["feet"][0][0], frame["feet"][1][0]), maxf(frame["feet"][0][0], frame["feet"][1][0]))
		frame["off_feet"] = snappedf(maxf(feet.x - hip, hip - feet.y), 0.1)
	return frame


## 故意改壞的對照：手的路徑每個關鍵點都停住（等於改回每段各自緩動的舊寫法）。
static func stop_every_key(attack: Dictionary) -> void:
	var path: Variant = attack.get("path")
	if path is Array:
		var keys: Array = (path as Array).duplicate(true)
		for key: Dictionary in keys:
			key["stop"] = true
		attack["path"] = keys
		attack.erase("_path_curve")


static func phase_of(progress: float, follow_end: float) -> String:
	if progress < 0.0:
		return "idle"
	if progress < MeleeModule.POSE_ACTIVE_FROM:
		return "windup"
	if progress < MeleeModule.POSE_RECOVERY_FROM:
		return "active"
	return "follow" if progress < follow_end else "recovery"


static func follow_end(attack: Dictionary) -> float:
	return 0.7 + 0.3 * clampf(MeleeMove.follow(attack) / maxf(0.0001, float(attack["recovery"])), 0.0, 1.0)


static func summarize(frames: Array) -> Dictionary:
	var lo := {}
	var hi := {}
	var counts := {}
	var hip_x := Vector2(INF, -INF)
	var hip_y := Vector2(INF, -INF)
	var speeds: Array[float] = []
	var phases: Array[String] = []
	var anticip := 0
	var slide := 0.0
	var grip_gap := 0.0
	var second_gap := -1.0
	var reach := 0.0
	# 踩地：腳掌前端離地 1 像素以內。量前端不量腳踝：腳跟抬起時腳踝會繞著踩住的前端轉，那不是滑（NE-597）。
	var sink := 0.0
	var zigzags := 0
	var off_feet := 0.0
	var ankle_low: Array[float] = [INF, INF]
	for f: Dictionary in frames:
		for k in mini(2, f["feet"].size()):
			ankle_low[k] = minf(ankle_low[k], float(f["feet"][k][1]))
	var balls: Array = []
	for f: Dictionary in frames:
		balls.append(_balls(f, ankle_low))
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
			reach = maxf(reach, float(f.get("reach", 0.0)))
			zigzags = maxi(zigzags, int(f.get("zigzags", 0)))
			sink = maxf(sink, float(f["low"]))
			off_feet = maxf(off_feet, float(f.get("off_feet", 0.0)))
			second_gap = maxf(second_gap, float(f["second_gap"]))
		if i > 0:
			var g: Dictionary = frames[i - 1]
			var tip := Vector2(f["tip"][0] + f["x"], f["tip"][1])
			var last := Vector2(g["tip"][0] + g["x"], g["tip"][1]) if f["butt"] == g["butt"] else tip  # 從刃尖換成量桿尾的那一格不算移動
			var twirls: bool = f["phase"] == "windup" and absf(float(f["hand_turn"]) - float(frames[i - 1]["hand_turn"])) > 0.05  # 在手裡轉刀：刀尖本來就快，不算揮
			speeds.append(0.0 if twirls else tip.distance_to(last))
			phases.append(f["phase"])
			if f["phase"] == "windup" and tip.x < last.x - 0.2:
				anticip += 1
			for k in mini(f["feet"].size(), g["feet"].size()):
				var here: Vector2 = balls[i][k]
				var before: Vector2 = balls[i - 1][k]
				if f["phase"] != "idle" and here.y < 1.0 and before.y < 1.0:
					slide += absf(here.x - before.x)
	var rom := {}
	for bone: String in lo:
		rom[bone] = snappedf(rad_to_deg(absf(angle_difference(deg_to_rad(float(lo[bone])), deg_to_rad(float(hi[bone]))))), 0.1)
	var peak := 0
	for i in speeds.size():
		if speeds[i] > speeds[peak]:
			peak = i
	for i in range(peak + 1, speeds.size()):  # 差不到 5% 算一樣快，取比較晚的那一格
		if speeds[i] >= speeds[peak] * 0.95 and phases[i] in ["windup", "active"]:
			peak = i
	# 刀開始快速揮出（前搖最後一格或出招段裡第一次超過峰值四成）之後到出招段結束：速度掉到峰值兩成以下、
	# 之後又回到峰值四成以上，就算一次「停住再走」。預備頂點的停頓在揮出之前，不算。
	var stalls := 0
	var low := false
	var top := speeds[peak] if not speeds.is_empty() else 0.0
	var started := false
	for i in speeds.size():
		if phases[i] in ["follow", "recovery", "idle"]:
			continue
		if not started:
			started = (phases[i] == "active" or (i + 1 < phases.size() and phases[i + 1] == "active")) and speeds[i] > top * 0.4
			continue
		if speeds[i] < top * 0.2:
			low = true
		elif low and speeds[i] > top * 0.4:
			stalls += 1
			low = false
	# 前搖的最後一格（下一格就進出招段）是出手的那一格，算揮出，不算預備。
	var peak_phase := phases[peak] if not phases.is_empty() else ""
	if peak_phase == "windup" and peak + 1 < phases.size() and phases[peak + 1] == "active":
		peak_phase = "active"
	return {"tip_peak_at": float(peak) / maxf(1.0, float(phases.rfind("windup"))) if peak_phase == "windup" else 1.0, "frames": counts, "rom": rom, "hip": {"x": snappedf(hip_x.y - hip_x.x, 0.1), "y": snappedf(hip_y.y - hip_y.x, 0.1)},
			"sink": snappedf(sink, 0.1), "zigzags": zigzags, "off_feet": off_feet, "tip_peak": peak_phase, "tip_peak_px": snappedf(top, 0.1), "tip_stalls": stalls,
			"anticip": anticip, "slide": snappedf(slide, 0.1), "handoff": handoff_jerk(frames),
			"grip_gap": snappedf(grip_gap, 0.01), "second_gap": snappedf(second_gap, 0.01), "reach": snappedf(reach, 0.1)}


## 兩隻腳掌前端的位置：x、離地高度。
static func _balls(frame: Dictionary, ankle_low: Array[float]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in mini(2, frame["feet"].size()):
		var turn := deg_to_rad(float(frame["bones"][["foot_front", "foot_back"][k]]))
		var sole := Vector2(BALL, ankle_low[k]).rotated(turn)
		out.append(Vector2(float(frame["feet"][k][0]) + sole.x, float(frame["feet"][k][1]) - sole.y))
	return out


## 收招接回待機：最後 4 格收招加上之後的待機，上半身每根骨頭角度的二階差分（度／格²）最大值與骨頭。
static func handoff_jerk(frames: Array) -> Dictionary:
	var last := -1
	for i in frames.size():
		if (frames[i] as Dictionary)["phase"] != "idle":
			last = i
	var worst := {"bone": "", "deg": 0.0}
	if last < 0:
		return worst
	for i in range(maxi(2, last - 2), frames.size()):
		var a: Dictionary = frames[i - 2]["bones"]
		var b: Dictionary = frames[i - 1]["bones"]
		var c: Dictionary = frames[i]["bones"]
		for bone: String in HANDOFF_BONES:
			if not c.has(bone):
				continue
			var j := absf(rad_to_deg(angle_difference(deg_to_rad(float(b[bone])), deg_to_rad(float(c[bone]))) \
					- angle_difference(deg_to_rad(float(a[bone])), deg_to_rad(float(b[bone])))))
			if j > float(worst["deg"]):
				worst = {"bone": bone, "deg": snappedf(j, 0.1)}
	return worst


## 手的路徑本身（資料層、細取樣）：從預備的頂點（出招前最後一個 stop 關鍵點）到出招段的 0.6，握把速度掉到這段最快的 15% 以下
## 又再加速的次數。每格取樣太粗，看不出「關鍵點上減速」；這裡直接取 240 個點。
static func path_stops(attack: Dictionary) -> int:
	var path: Variant = attack.get("path")
	if not path is Array or (path as Array).size() < 2:
		return 0
	var from := 0.0
	for key: Dictionary in path:
		if float(key["t"]) < MeleeModule.POSE_ACTIVE_FROM and bool(key.get("stop", false)):
			from = float(key["t"])
	var to := 0.6
	var steps := 240
	var speeds: Array[float] = []
	var last := Vector3.INF
	for i in steps + 1:
		var sample := MeleeMove.path_at(attack, lerpf(from, to, float(i) / steps))
		var grip := Vector2.from_angle(sample[0]) * sample[1]
		var tip := grip + Vector2.from_angle(sample[0] + sample[2]) * 10.0
		var turn := MeleeMove.spin_at(attack, lerpf(from, to, float(i) / steps))
		var point := Vector3(grip.x + tip.x, grip.y + tip.y, 0.0)
		if not turn.is_empty():  # 整圈轉身的招式，手是跟著身體繞過去的
			var chest := turn[1]
			var weapon := chest + turn[3]
			point = Vector3(grip.x * 2.0 * cos(chest) + (tip.x - grip.x) * cos(weapon), grip.y + tip.y,
					grip.x * 2.0 * sin(chest) + (tip.x - grip.x) * sin(weapon))
		if last.is_finite():
			speeds.append(point.distance_to(last))
		last = point
	var top := 0.0
	for v in speeds:
		top = maxf(top, v)
	var stops := 0
	var low := false
	var started := false
	for v in speeds:
		if not started:
			started = v > top * 0.4
			continue
		if v < top * 0.15:
			low = true
		elif low and v > top * 0.4:
			stops += 1
			low = false
	return stops


## 不合格的項目（空的＝通過）。hits 是這一招的判定段數（多段攻擊每段之間收手再刺是設計，不算停住再走）。
## hit_range 0：這一招不是揮過去打到的（鞭子的「拉」：鞭梢早就纏在對方身上），不量打多遠、鞭梢哪一段最快。
## whips：鞭子一招抽好幾下時，鞭梢每多抽一下就要折返一次，是設計。
static func problems(summary: Dictionary, hits: int, two_handed: bool, hit_range := 0.0, whips := false) -> PackedStringArray:
	var out := PackedStringArray()
	var reach := float(summary.get("reach", 0.0))
	if int(summary.get("zigzags", 0)) > LIMITS["zigzags"]:
		out.append("whip folds into a zigzag at %d places" % int(summary["zigzags"]))
	if float(summary.get("sink", 0.0)) > LIMITS["sink"]:
		out.append("weapon tip goes %.1f px into the floor" % float(summary["sink"]))
	if hit_range > 0.0 and (reach < hit_range * LIMITS["reach_short"] or reach > maxf(hit_range * LIMITS["reach_long"], hit_range + LIMITS["reach_slack"])):
		out.append("weapon reaches %.1f px for a %.0f px hit range" % [reach, hit_range])
	var rom: Dictionary = summary["rom"]
	if hit_range > 0.0 and str(summary["tip_peak"]) != "active" and not (whips and float(summary["tip_peak_at"]) >= WHIP_THROWN):
		out.append("tip is fastest in %s, not while striking" % summary["tip_peak"])
	if int(summary["tip_stalls"]) > maxi(0, hits - 1) * (2 if whips else 1):
		out.append("tip stops and restarts %d times while striking" % summary["tip_stalls"])
	if int(summary.get("path_stops", 0)) > maxi(0, hits - 1):
		out.append("hand path stops and restarts %d times between the windup apex and contact" % summary["path_stops"])
	if float(rom.get("hip", 0.0)) < LIMITS["hip_rom"]:
		out.append("pelvis turns only %.1f°" % float(rom.get("hip", 0.0)))
	# 整圈轉身時骨頭在畫面上會左右翻面，角度量不出頭穩不穩（頭本來就要先轉過去找目標）
	if not bool(summary.get("spins", false)) and float(rom.get("head", 0.0)) > float(rom.get("chest", 0.0)) + LIMITS["head_over_chest"]:
		out.append("head turns %.1f° against chest %.1f°" % [float(rom.get("head", 0.0)), float(rom.get("chest", 0.0))])
	if float(summary.get("off_feet", 0.0)) > LIMITS["off_feet"]:
		out.append("body is %.1f px outside its feet while turning" % float(summary["off_feet"]))
	if float(summary["slide"]) > LIMITS["slide"]:
		out.append("planted feet slide %.1f px" % float(summary["slide"]))
	if float(summary["handoff"]["deg"]) > LIMITS["handoff_jerk"]:
		out.append("handoff to idle jumps %.1f° on %s" % [float(summary["handoff"]["deg"]), summary["handoff"]["bone"]])
	if float(summary["grip_gap"]) > LIMITS["grip_gap"]:
		out.append("grip is %.2f px off the palm" % float(summary["grip_gap"]))
	if two_handed and float(summary["second_gap"]) > LIMITS["second_gap"]:
		out.append("rear hand is %.2f px off the shaft" % float(summary["second_gap"]))
	return out
