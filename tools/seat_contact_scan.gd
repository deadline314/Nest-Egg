extends Node
## 坐姿接觸掃描（NE-530）：每一段過場裡每一個坐姿，照過場的設定擺好演員、等姿勢到位，
## 量臀部對座面、腳對地面（CutsceneSeat），列出問題。
## 用法：godot --headless --path . res://tools/seat_contact_scan.tscn -- [--out=<絕對路徑.json>]

var _out := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if OS.get_cmdline_user_args().has("--solve"):
		await solve_all(self)
		get_tree().quit()
		return
	var results := await scan_all(self)
	var bad := results.filter(func(r: Dictionary) -> bool: return not str(r["problem"]).is_empty())
	for r: Dictionary in results:
		print("SEAT %s #%d %s %s contact=%s rear=%.1f hip=%.1f sole=%.1f bend=%.2f %s" % [r["scene"], r["step"], r["actor"], r["stage"], r["contact"], r.get("rear_x", NAN), r.get("hip_x", NAN), r["sole_y"], r["bend"], r["problem"]])
	print("SEAT_SCAN sits=%d problems=%d" % [results.size(), bad.size()])
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(results.map(func(r: Dictionary) -> Dictionary:
				var copy := r.duplicate()
				copy["contact"] = [r["contact"].x, r["contact"].y] if r["contact"] is Vector2 else null
				return copy), " "))
	get_tree().quit()


## 所有過場的坐姿量測：[{scene, step, actor, stage, contact, sole_y, bend, problem}]。
static func scan_all(host: Node) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for id: String in Story._scenes:
		var scene: Variant = Story._scenes[id]
		if scene is Dictionary and (scene as Dictionary).get("steps") is Array:
			results.append_array(await scan_scene(host, id, scene))
	return results


static func scan_scene(host: Node, scene_id: String, scene: Dictionary) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var stage_id := ""
	var definition: Dictionary = {}
	var actors: Dictionary = {}
	var index := 0
	for raw: Variant in scene["steps"]:
		index += 1
		if not raw is Dictionary:
			continue
		var step: Dictionary = raw
		match str(step.get("do", "")):
			"scene":
				stage_id = str(step.get("id", ""))
				definition = StageLibrary.definition(StringName(stage_id)) if StageLibrary.exists(StringName(stage_id)) else {}
				actors.clear()
			"actor":
				actors[str(step.get("id", ""))] = step.duplicate()
				if str(step.get("pose", "")) == "sit":
					results.append(await measure_step(host, scene_id, index, stage_id, definition, step, step, _others(actors, str(step.get("id", "")))))
			"remove":
				actors.erase(str(step.get("id", "")))
			"face":
				# 走到座位再轉身坐下（例如從門口走進來、轉向餐桌）：面向要跟著過場走，臀部才量在對的那一側。
				if actors.has(str(step.get("id", ""))):
					actors[str(step["id"])]["facing"] = int(step.get("dir", actors[str(step["id"])].get("facing", 1)))
			"move":
				if actors.has(str(step.get("id", ""))):
					actors[str(step["id"])]["pos"] = step.get("to")
					actors[str(step["id"])]["pose"] = str(step.get("then", "idle"))
					if str(step.get("then", "")) == "sit":
						var posed: Dictionary = actors[str(step["id"])].duplicate()
						posed["pose"] = "sit"
						results.append(await measure_step(host, scene_id, index, stage_id, definition, posed, step, _others(actors, str(step["id"]))))
			"pose":
				if actors.has(str(step.get("id", ""))):
					actors[str(step["id"])]["pose"] = str(step.get("pose", "idle"))
				if actors.has(str(step.get("id", ""))) and str(step.get("pose", "")) == "sit":
					var posed: Dictionary = actors[str(step["id"])].duplicate()
					posed["pose"] = "sit"
					results.append(await measure_step(host, scene_id, index, stage_id, definition, posed, step, _others(actors, str(step["id"]))))
	return results


## 和這個演員同時在台上、水平距離 120 舞台像素內的其他演員（照他們當時的位置、面向與姿勢）。
static func _others(actors: Dictionary, id: String) -> Array:
	var me: Dictionary = actors.get(id, {})
	var mine := StageLayers.vec2_of(me.get("pos"))
	var out := []
	for other_id: String in actors:
		if other_id == id:
			continue
		var other: Dictionary = actors[other_id]
		if absf(StageLayers.vec2_of(other.get("pos")).x - mine.x) <= 120.0:
			out.append(other)
	return out


## 照過場的 actor 設定擺一個坐著的演員，跑一陣子讓姿勢到位，量好後移除。
static func measure_step(host: Node, scene_id: String, index: int, stage_id: String, definition: Dictionary, actor_step: Dictionary, step: Dictionary, others: Array = []) -> Dictionary:
	var holder := Node2D.new()
	host.add_child(holder)
	var actor := CutsceneActor.new()
	var result := {"scene": scene_id, "step": index, "actor": str(actor_step.get("id", "")), "stage": stage_id, "contact": Vector2.INF, "sole_y": NAN, "bend": 0.0, "problem": ""}
	if not actor.setup(StringName(str(actor_step.get("id", ""))), str(actor_step.get("kind", "")), str(actor_step.get("portrait", "")), float(actor_step.get("scale", 1.0)), str(actor_step.get("weapon", ""))) or actor.rig == null:
		actor.free()
		holder.queue_free()
		result["problem"] = "沒有骨架外觀，無法量坐姿"
		return result
	holder.add_child(actor)
	actor.position = StageLayers.vec2_of(actor_step.get("pos"))
	actor.face(int(actor_step.get("facing", 1)))
	var floor_y := float(definition.get("floor", NAN)) if definition.has("floor") else NAN
	actor.ground_y = float(actor_step["ground"]) if actor_step.has("ground") else floor_y
	if actor_step.has("seat_sag"):
		actor.configure_seat(actor_step["seat_sag"])
	actor.set_pose(&"sit")
	# 同一時間在台上、離這個人不遠的其他演員照他們當時的姿勢擺上去，量腿有沒有疊在一起（NE-502）
	var placed: Array[CutsceneActor] = []
	for other_step: Dictionary in others:
		var other := CutsceneActor.new()
		if not other.setup(StringName(str(other_step.get("id", ""))), str(other_step.get("kind", "")), "", float(other_step.get("scale", 1.0)), "") or other.rig == null:
			other.free()
			continue
		holder.add_child(other)
		other.position = StageLayers.vec2_of(other_step.get("pos"))
		other.face(int(other_step.get("facing", 1)))
		other.ground_y = float(other_step["ground"]) if other_step.has("ground") else floor_y
		if other_step.has("seat_sag"):
			other.configure_seat(other_step["seat_sag"])
		other.set_pose(StringName(str(other_step.get("pose", "idle"))))
		placed.append(other)
	for i in 120:
		actor._process(1.0 / 60.0)
		for other in placed:
			other._process(1.0 / 60.0)
	await host.get_tree().process_frame
	var measured := CutsceneSeat.measure(actor, holder)
	measured["others"] = placed.map(func(other: CutsceneActor) -> Dictionary: return {"id": str(other.actor_id), "legs": CutsceneSeat.leg_rects(other, holder)})
	result["contact"] = measured.get("contact", Vector2.INF)
	result["sole_y"] = float(measured.get("sole_y", NAN))
	result["bend"] = float(measured.get("thigh_bend", 0.0))
	result["rear_x"] = float(measured.get("rear_x", NAN))
	result["hip_x"] = float(measured.get("hip_x", NAN))
	# 腳該踩的地方：過場寫了 ground 就用它；用坐深（seat_sag）擺的演員原點就是腳底（例如小薇的腳踏）；其餘用舞台地面線。
	var feet_y := float(actor_step["ground"]) if actor_step.has("ground") else (actor.position.y if actor_step.has("seat_sag") else floor_y)
	result["problem"] = CutsceneSeat.problem(measured, definition, feet_y)
	holder.queue_free()
	return result


## 每一個不同的坐法（舞台、演員、外觀、位置、縮放）：找讓臀部剛好落在座面上的 seat_sag，與讓臀部後緣靠到椅背的 x 位移。
## 只印出建議值，資料要改在產生器的來源。
static func solve_all(host: Node) -> void:
	var seen := {}
	for id: String in Story._scenes:
		var scene: Variant = Story._scenes[id]
		if not (scene is Dictionary and (scene as Dictionary).get("steps") is Array):
			continue
		var stage_id := ""
		var definition: Dictionary = {}
		var actors: Dictionary = {}
		for raw: Variant in scene["steps"]:
			if not raw is Dictionary:
				continue
			var step: Dictionary = raw
			var kind := str(step.get("do", ""))
			if kind == "scene":
				stage_id = str(step.get("id", ""))
				definition = StageLibrary.definition(StringName(stage_id)) if StageLibrary.exists(StringName(stage_id)) else {}
			if kind == "actor":
				actors[str(step.get("id", ""))] = step.duplicate()
			var posed: Dictionary = {}
			if kind == "actor" and str(step.get("pose", "")) == "sit":
				posed = step.duplicate()
			elif kind == "move" and str(step.get("then", "")) == "sit" and actors.has(str(step.get("id", ""))):
				posed = actors[str(step["id"])].duplicate()
				posed["pos"] = step.get("to")
			elif kind == "pose" and str(step.get("pose", "")) == "sit" and actors.has(str(step.get("id", ""))):
				posed = actors[str(step["id"])].duplicate()
			if posed.is_empty():
				continue
			var key := "%s|%s|%s|%s|%s" % [stage_id, posed.get("kind"), posed.get("pos"), posed.get("scale"), posed.get("facing")]
			if seen.has(key):
				continue
			seen[key] = true
			await solve_one(host, id, stage_id, definition, posed)


static func solve_one(host: Node, scene_id: String, stage_id: String, definition: Dictionary, posed: Dictionary) -> void:
	var low := 0.0
	var high := 0.9
	var current := float(posed.get("seat_sag", -1.0))
	var best := {}
	var seat: Dictionary = {}
	for i in 12:
		var sag := (low + high) * 0.5
		var trial := posed.duplicate()
		trial["seat_sag"] = sag
		var r := await measure_step(host, scene_id, 0, stage_id, definition, trial, trial)
		if not (r["contact"] is Vector2) or not (r["contact"] as Vector2).is_finite():
			print("SOLVE %s %s cannot measure" % [scene_id, posed.get("id")])
			return
		seat = CutsceneSeat.seat_under(definition, (r["contact"] as Vector2).x)
		if seat.is_empty():
			print("SOLVE %s %s %s no seat under x=%.1f" % [scene_id, stage_id, posed.get("id"), (r["contact"] as Vector2).x])
			return
		var top := StageFitAudit.furniture_rect(seat).position.y
		best = r
		best["sag"] = sag
		if (r["contact"] as Vector2).y < top:
			low = sag
		else:
			high = sag
	var top := StageFitAudit.furniture_rect(seat).position.y
	var dx := float(seat["back_x"]) - float(best.get("rear_x", 0.0)) if seat.has("back_x") else 0.0
	print("SOLVE %s %s %s pos=%s scale=%s sag %.3f -> %.3f (contact y %.2f, seat %.2f) dx=%.1f seat=%s" % [scene_id, stage_id, posed.get("id"), posed.get("pos"), posed.get("scale"), current, best["sag"], (best["contact"] as Vector2).y, top, dx, seat.get("id")])
