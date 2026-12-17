extends Node
## 開發工具（NE-507）：S13 搬運的接觸點量測。印出鷺仰躺／被托抱時頭、肩、膝與握點的舞台座標，以及搬運工、凜各種姿勢的肩與手，
## 給 tools/story/medic_transport_staging.py 排站位用（手搆不到就是站錯位置）。
## 另外對每個接觸（誰、什麼姿勢、哪隻手、目標點、手的方向、掌心）印出「演員站在哪個 x 範圍內手搆得到」，排站位時取範圍中間。
## 用法：godot --headless --path . res://tools/s13_contact_probe.tscn [-- --queries=<json>]
## --queries：其他舞台用同一套量法。JSON 是陣列，每筆 {kind, pose, facing, hand, target:[x,y], angle, contact:[x,y]|null,
##   label, scale, ground, seat_sag?}；給了就只印這些接觸的可站範圍（NE-502 第三章廚房等）。

## 擔架床墊上的人放在床墊面下多深（與 tools/story/medic_transport_staging.py 的 EGRET_SINK 相同）
const MATTRESS_SINK := 7.4
var holder := Node2D.new()


func _actor(id: String, kind: String, pos: Vector2, facing: int, pose: StringName, secs := 2.5, scale := 1.9, ground := 296.0, sag := -1.0) -> CutsceneActor:
	var a := CutsceneActor.new()
	a.setup(StringName(id), kind, "", scale, "")
	holder.add_child(a)
	a.position = pos
	a.ground_y = ground
	a.face(facing)
	if sag >= 0.0:
		a.configure_seat(sag)
	a.set_pose(pose)
	for i in int(secs * 60):
		a._advance_stage_actor(1.0 / 60.0)
	return a


func _pt(a: CutsceneActor, part: String, src: Vector2) -> Vector2:
	var p := a.rig.contact_surface(StringName(part))
	if p is RigPartMesh:
		var b := StagePropBinding.mesh_part(p as RigPartMesh, src)
		return b.stage_point(holder)
	if p is Sprite2D:
		return holder.to_local((p as Sprite2D).to_global(CharacterRig.part_source_point(p as Sprite2D, src)))
	return Vector2.INF


func _bone(a: CutsceneActor, name: String) -> Vector2:
	var b := a.rig.bone(StringName(name))
	return b.global_position if b else Vector2.INF


func _ready() -> void:
	add_child(holder)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--queries="):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--queries=")))
			if not parsed is Array:
				push_error("[contact_probe] --queries must name a JSON array")
				get_tree().quit(2)
				return
			_query_windows(parsed)
			get_tree().quit()
			return
	# 仰躺的接觸（NE-501）：畫出來的身體輪廓（CutsceneOutline，手臂以外）每一欄的最低點對承托面。
	# 地板用 lie；擔架床墊用 lie_pillow，人放在床墊面下 MATTRESS_SINK（陷進床墊，床墊正面畫在演員前面、約 7.5 高）。
	# 肩到小腿（x 450～538）每一欄：pressed＝壓進 1 以上的比例、gap＝露出的最大空隙、press＝最深壓進多少；頭對枕墊頂（床墊面上方 3.3）。
	for spec: Array in [[&"lie", 296.0, 0.0], [&"lie_hurt", 296.0, 0.0], [&"lie_pillow", 271.52, MATTRESS_SINK], [&"lie_pillow", 228.51, MATTRESS_SINK]]:
		var surface: float = spec[1]
		var lying := _actor("egret", "egret/transport", Vector2(505, surface + float(spec[2])), 1, spec[0], 3.0)
		var lows := {}
		var columns := CutsceneOutline.lowest_by_column(lying, holder, CutsceneOutline.is_limb_or_glow, lows)
		var pressed := 0
		var total := 0
		var worst_gap := -INF
		var deepest := 0.0
		for x in range(450, 539):
			if not columns.has(x):
				continue
			total += 1
			var depth := float(columns[x]) - surface
			if depth >= 1.0:
				pressed += 1
			worst_gap = maxf(worst_gap, -depth)
			deepest = maxf(deepest, depth)
		var head := float(lows.get("head", NAN))
		print("LIE_CONTACT pose=%s surface=%.2f columns=%d pressed>=1: %d (%.0f%%) worst_gap=%.2f deepest=%.2f head_bottom=%.2f (pillow top %.2f)" % [spec[0], surface, total, pressed, 100.0 * pressed / maxf(total, 1), worst_gap, deepest, head, surface - 3.3])
		lying.free()
	# 雙膝跪的接地（NE-501）：膝與小腿（含護脛）、兩隻靴子畫出來的輪廓最低點，對地板 296；兩個面向都量
	for spec: Array in [["rin", &"kneel_both", 1.9], ["rin", &"low_kneel", 1.9], ["ch2_greycoat/transport", &"low_kneel", 1.9], ["ch2_medic/transport", &"low_kneel", 1.824]]:
		var facing := 1
		var kneel := _actor("k", spec[0], Vector2(427, 296), facing, spec[1], 3.0, spec[2])
		var lows := {}
		CutsceneOutline.lowest_by_column(kneel, holder, Callable(), lows)
		var parts := PackedStringArray()
		for key: String in lows:
			if key.contains("lower") or key.contains("calf") or key.contains("shin") or key.contains("trouser") or key.ends_with("foot_front") or key.ends_with("foot_back"):
				parts.append("%s %.2f" % [key.get_slice("__", 1) if key.contains("__") else key, 296.0 - float(lows[key])])
		print("KNEEL_CONTACT %s %s floor=296 gap(+浮起/−陷入) %s" % [spec[0], spec[1], ", ".join(parts)])
		kneel.free()
	for pose: StringName in [&"lie", &"carried"]:
		var e := _actor("egret", "egret/transport", Vector2(478, 296), 1, pose)
		print(pose, " head=", _bone(e, "head"), " neck=", _bone(e, "neck"), " chest=", _bone(e, "chest"), " hip=", _bone(e, "hip"),
			" kneeF=", _bone(e, "leg_front_lower"), " kneeB=", _bone(e, "leg_back_lower"), " footF=", _bone(e, "foot_front"),
			" handF=", _bone(e, "hand_front"), " armF=", _bone(e, "arm_front_upper"))
		for src in [Vector2(126, 38), Vector2(150, 60), Vector2(200, 50), Vector2(210, 80), Vector2(200, 300)]:
			print("  torso", src, " -> ", _pt(e, "torso", src))
		for src in [Vector2(70, 318), Vector2(98, 330), Vector2(130, 300)]:
			print("  thighF", src, " -> ", _pt(e, "leg_front_upper", src), " thighB ", _pt(e, "leg_back_upper", src))
		e.free()
	for spec in [["ch2_greycoat/transport", &"squat"], ["ch2_greycoat/transport", &"half_squat"], ["ch2_medic/transport", &"squat"], ["ch2_medic/transport", &"half_squat"], ["rin", &"kneel"], ["rin", &"low_kneel"], ["ch2_greycoat/transport", &"low_kneel"], ["ch2_medic/transport", &"low_kneel"], ["rin", &"stoop"]]:
		var p := _actor("p", spec[0], Vector2(400, 296), 1, spec[1])
		print(spec, " shoulderF=", _bone(p, "arm_front_upper"), " shoulderB=", _bone(p, "arm_back_upper"), " handF=", _bone(p, "hand_front"),
			" chest=", _bone(p, "chest"), " head=", _bone(p, "head"), " hip=", _bone(p, "hip"), " footF=", _bone(p, "foot_front"), " footB=", _bone(p, "foot_back"),
			" upper=", (p.rig.bone(&"arm_front_lower").position.length() if p.rig.bone(&"arm_front_lower") else -1.0) * 1.9,
			" lower=", (p.rig.bone(&"hand_front").position.length() if p.rig.bone(&"hand_front") else -1.0) * 1.9)
		p.free()
	_reach_windows()
	get_tree().quit()


## [外觀, 姿勢, 面向, 手, 目標（舞台座標）, 手的方向, 掌心（手圖像素，空＝預設握點）, 說明]
const QUERIES := [
	# 鷺的原點在 x=505（斷電桿）
	["egret/transport", &"idle", 1, &"front", Vector2(516.4, 226.5), 0.5, null, "鷺抓斷電桿（上）"],
	["egret/transport", &"idle", 1, &"front", Vector2(504.5, 232.6), 0.5, null, "鷺抓斷電桿（拉下）"],
	["egret/transport", &"idle", 1, &"back", Vector2(503.0, 230.0), 1.45, null, "鷺提傘柄"],
	# 以下目標在鷺的原點 x=478 量（上面印出的臥姿位置）；舞台用時整組加上（鷺的 x − 478）
	["rin", &"low_kneel", 1, &"front", Vector2(423.9, 276.2), 1.45, Vector2(96.5, 37.5), "凜扶鷺的肩頂"],
	["ch2_greycoat/transport", &"low_kneel", 1, &"front", Vector2(424.8, 281.4), 1.45, Vector2(75.5, 48.5), "前搬運工托腋下（躺）"],
	["ch2_greycoat/transport", &"low_kneel", 1, &"back", Vector2(429.0, 257.0), 1.45, Vector2(75.5, 48.5), "前搬運工後手托腋下（扶坐起來）"],
	["ch2_greycoat/transport", &"half_squat", 1, &"front", Vector2(434.5, 219.0), 1.45, Vector2(75.5, 48.5), "前搬運工托腋下（抬起）"],
	["ch2_medic/transport", &"low_kneel", -1, &"front", Vector2(484.8, 266.2), 1.7, Vector2(43.5, 47.5), "後搬運工托膝窩（扶坐起來）"],
	["ch2_medic/transport", &"half_squat", -1, &"back", Vector2(485.1, 240.1), 1.7, Vector2(43.5, 47.5), "後搬運工托膝窩（抬起）"],
	["ch2_greycoat/transport", &"low_kneel", 1, &"front", Vector2(403.0, 278.2), 1.7, Vector2(75.5, 48.5), "前搬運工跪著握低把手"],
	["ch2_medic/transport", &"low_kneel", -1, &"front", Vector2(528.5, 278.2), 1.45, Vector2(43.5, 47.5), "後搬運工跪著握低把手"],
	["rin", &"low_kneel", -1, &"front", Vector2(675.7, 278.2), 1.7, Vector2(96.5, 37.5), "凜跪著推擔架把手"],
]


func _query_windows(queries: Array) -> void:
	for raw: Variant in queries:
		var q: Dictionary = raw
		var t: Array = q["target"]
		var c: Variant = q.get("contact")
		_window([q["kind"], StringName(q["pose"]), int(q["facing"]), StringName(q["hand"]), Vector2(t[0], t[1]), float(q["angle"]),
			Vector2(c[0], c[1]) if c is Array else null, q["label"]], float(q.get("scale", 1.9)), float(q.get("ground", 296.0)), float(q.get("seat_sag", -1.0)))


func _reach_windows() -> void:
	for q: Array in QUERIES:
		_window(q)


func _window(q: Array, scale := 1.9, ground := 296.0, sag := -1.0) -> void:
	var a := _actor("q", q[0], Vector2(0, ground), q[2], q[1], 2.5, scale, ground, sag)
	var target: Vector2 = q[4]
	var contact: Variant = null
	if q[6] != null:
		contact = a.rig.hand_source_point(q[3], q[6])
	var best: Array[int] = []
	var best_angle := float(q[5])
	for step in 26:
		var angle := float(q[5]) if step == 0 else -PI + step * TAU / 25.0
		var hits: Array[int] = []
		for dx in range(-int(37.0 * scale), int(37.0 * scale) + 1):
			a.position = Vector2(target.x + dx, ground)
			if a.rig.place_hand(q[3], holder.to_global(target), angle, 1.0, contact):
				hits.append(dx)
		if hits.size() > best.size() + (6 if step > 0 else 0):
			best = hits
			best_angle = angle
	var shown := "搆不到" if best.is_empty() else "演員 x %.0f～%.0f（中間 %.0f），手的方向 %.2f" % [target.x + best[0], target.x + best[-1], target.x + (best[0] + best[-1]) * 0.5, best_angle]
	print("REACH ", q[7], "：", shown)
	if not best.is_empty():
		# 站在範圍中間時膝與腳落在哪裡（排站位時看會不會和別人的身體重疊）
		a.position = Vector2(target.x + (best[0] + best[-1]) * 0.5, ground)
		print("  at x=%.0f kneeF=%s kneeB=%s footF=%s footB=%s hip=%s" % [a.position.x, _bone(a, "leg_front_lower"), _bone(a, "leg_back_lower"), _bone(a, "foot_front"), _bone(a, "foot_back"), _bone(a, "hip")])
	a.free()
