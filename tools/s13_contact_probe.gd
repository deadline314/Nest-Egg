extends Node
## 開發工具（NE-507）：S13 搬運的接觸點量測。印出鷺仰躺／被托抱時頭、肩、膝與握點的舞台座標，以及搬運工、凜各種姿勢的肩與手，
## 給 tools/story/medic_transport_staging.py 排站位用（手搆不到就是站錯位置）。
## 另外對每個接觸（誰、什麼姿勢、哪隻手、目標點、手的方向、掌心）印出「演員站在哪個 x 範圍內手搆得到」，排站位時取範圍中間。
## 用法：godot --headless --path . res://tools/s13_contact_probe.tscn [-- --queries=<json>]
## --queries：其他舞台用同一套量法。JSON 是陣列，每筆 {kind, pose, facing, hand, target:[x,y], angle, contact:[x,y]|null,
##   label, scale, ground, seat_sag?}；給了就只印這些接觸的可站範圍（NE-502 第三章廚房等）。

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


## 身體零件（手臂、手以外）不透明輪廓的最低點：[y, 零件名]；per_part 收每個零件自己的最低點。網格零件照網格變形換算，貼圖零件照骨頭變換。
func _lowest_body(a: CutsceneActor, per_part := {}) -> Array:
	var best := [-INF, ""]
	for node: Variant in a.rig.get("_parts"):
		if not (node is CanvasItem and (node as CanvasItem).is_visible_in_tree()):
			continue
		var part_name := String((node as Node).name)
		if part_name.contains("arm") or part_name.contains("hand") or part_name.contains("glow"):
			continue
		var tex: Texture2D = (node as Node).get("texture")
		if tex is CanvasTexture:
			tex = (tex as CanvasTexture).diffuse_texture
		if tex == null:
			continue
		var image := tex.get_image()
		if image == null:
			continue
		if image.is_compressed():
			image.decompress()
		var edge := PackedVector2Array()
		for x in range(0, image.get_width(), 3):
			for y in image.get_height():
				if image.get_pixel(x, y).a > 0.5:
					edge.append(Vector2(x, y))
					break
			for y in range(image.get_height() - 1, -1, -1):
				if image.get_pixel(x, y).a > 0.5:
					edge.append(Vector2(x, y))
					break
		for src in edge:
			var point := Vector2.INF
			if node is RigPartMesh:
				point = StagePropBinding.mesh_part(node as RigPartMesh, src).stage_point(holder)
			elif node is Sprite2D:
				point = holder.to_local((node as Sprite2D).to_global(CharacterRig.part_source_point(node as Sprite2D, src)))
			if point.is_finite() and point.y > float(best[0]):
				best = [point.y, part_name]
			if point.is_finite():
				per_part[part_name] = maxf(float(per_part.get(part_name, -INF)), point.y)
	return best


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
	# 仰躺的接觸（NE-501）：身體（手臂以外）不透明輪廓的最低點對承托面——地板 296、擔架收起時的床墊 271.52、架高 228.51；
	# 頭的最低點另外印，對枕墊頂（床墊面上方約 3.3）
	for spot: Vector2 in [Vector2(505, 296), Vector2(505, 271.52), Vector2(505, 228.51)]:
		var lying := _actor("egret", "egret/transport", spot, 1, &"lie", 3.0)
		var parts_low := {}
		var low := _lowest_body(lying, parts_low)
		print("LIE_CONTACT surface=%.2f lowest=%.2f gap=%.2f part=%s head=%.2f" % [spot.y, low[0], spot.y - float(low[0]), low[1], float(parts_low.get("head", NAN))])
		lying.free()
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
