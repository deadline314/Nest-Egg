extends Node
## 開發工具：把所有過場的伸手照劇本真的播一遍，量手腕彎多少、手肘夾多小（NE-585）。
##   godot --headless --fixed-fps 60 --path . res://tools/scene_motion/reach_survey.tscn -- [--scenes=a,b] [--top=20]
## 加 --out=<資料夾>（要有視窗）：每個伸手步驟到位時拍一格上半身近照，檔名 <場次>_<步驟>.png。
## 手腕：手掌方向和前臂方向差幾度（0＝打直）。手肘：上臂與前臂的夾角（180＝打直）。站著時上身往後仰幾度（提著東西轉身的那幾格不算）。手肘有沒有從背後露出來見 ElbowChecks。
## 每個伸手步驟記到位後最差的一格；超過 art/rigs/body_model.json 的 arms 上限就印 REACH_OVER，最後一行印 REACH_SURVEY_DONE。

const SAY_TIME := 0.4   ## 台詞不用等人看完
const LONGEST_WAIT := 1.2
const TOLERANCE := 1.0  ## 度
const STEP_LIMIT := 120.0  ## 一場最多模擬幾秒

var _out := ""
var _wrist_limit := 0.0  # --wrist：換掉資料裡的手腕上限，測試用來確認檢查會抓到
var _shots: Array[Dictionary] = []  # 這一格要拍的
var _found := {}  # "場次|步驟" -> {wrist, elbow, ...}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	var only := PackedStringArray()
	var top := 20
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenes="):
			only = arg.trim_prefix("--scenes=").split(",", false)
		elif arg.begins_with("--top="):
			top = int(arg.trim_prefix("--top="))
		elif arg.begins_with("--wrist="):
			_wrist_limit = float(arg.trim_prefix("--wrist="))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
			DirAccess.make_dir_recursive_absolute(_out)
	var played := 0
	for id: StringName in Story._scenes:
		if (not only.is_empty() and not only.has(String(id))) or not _reaches(Story._scenes[id]):
			continue
		await _play(id)
		played += 1
	_report(played, top)
	get_tree().quit()


func _reaches(scene: Dictionary) -> bool:
	return (scene.get("steps", []) as Array).any(func(step: Variant) -> bool: return step is Dictionary and step.get("do") == "reach" and not step.get("release", false))


func _play(id: StringName) -> void:
	var steps: Array = (Story._scenes[id]["steps"] as Array).duplicate(true)
	for i in steps.size():
		if steps[i]["do"] == "say":
			steps[i] = {"do": "wait", "time": SAY_TIME}
		elif steps[i]["do"] == "wait":
			steps[i]["time"] = minf(float(steps[i].get("time", 0.0)), LONGEST_WAIT)
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(StringName("survey_" + id), {"steps": steps})
	for i in int(STEP_LIMIT * 60.0):
		await get_tree().process_frame
		if not is_instance_valid(player) or not player.is_running():
			break
		_measure(id, steps, player)
		if not _shots.is_empty():
			await _capture()
	if is_instance_valid(player):
		if player.is_running():
			player.cancel()
		player.queue_free()
	await get_tree().process_frame


func _measure(id: StringName, steps: Array, player: CutscenePlayer) -> void:
	for who: StringName in player._actors:
		var actor: CutsceneActor = player._actors[who]
		if not is_instance_valid(actor) or actor.rig == null:
			continue
		for reach: CutsceneReach in actor._reaches:
			if not reach.settled():
				continue
			var index := mini(player.steps_run, steps.size()) - 1
			while index >= 0 and not (steps[index]["do"] == "reach" and steps[index]["id"] == String(who) and steps[index]["hand"] == String(reach.hand)):
				index -= 1
			var chain: Array = HumanoidAnimator.ARM_CHAINS[0 if reach.hand == &"front" else 1]
			var upper := actor.rig.bone(chain[0])
			if index < 0 or upper == null:
				continue
			var elbow := 180.0 - absf(rad_to_deg(wrapf(actor.rig.bone(chain[1]).rotation, -PI, PI)))
			var wrist := rad_to_deg(wrapf(actor.rig.bone(chain[2]).rotation - PI * 0.5, -PI, PI))
			var key := "%s|%d" % [id, index]
			var limits := SoftBody.tuning("arms", actor.rig.skin_id)
			var behind := ElbowChecks.excess(actor.rig, reach.hand)
			var excess := maxf(absf(wrist) - (_wrist_limit if _wrist_limit > 0.0 else _wrist_max(actor.rig, reach, limits)), float(limits["elbow"]) - elbow)
			var back := _lean_back(actor) if steps[index].get("space", "stage") != "carry" else 0.0
			excess = maxf(excess, back - float(limits["lean_back"]))
			var row: Dictionary = _found.get(key, {"scene": id, "step": index, "who": who, "hand": reach.hand, "pose": actor.pose, "wrist": 0.0, "elbow": 180.0, "back": 0.0, "behind": -INF, "excess": -INF, "missed": false, "space": steps[index].get("space", "stage")})
			if absf(wrist) > absf(row["wrist"]):
				row["wrist"] = wrist
				row["pose"] = actor.pose
			row["elbow"] = minf(row["elbow"], elbow)
			row["back"] = maxf(row["back"], back)
			row["behind"] = maxf(row["behind"], behind)
			row["missed"] = row["missed"] or reach.missed()
			row["excess"] = INF if row["missed"] else maxf(row["excess"], excess)
			if _out != "" and not _found.has(key):
				_shots.append({"file": "%s_%03d" % [id, index], "actor": actor})
			_found[key] = row


## 站著或走著時，骨盆到脖子往後仰幾度；為了讓開手而仰太多會像折腰。
func _lean_back(actor: CutsceneActor) -> float:
	if actor.pose not in [&"idle", &"walk"]:
		return 0.0
	var spine: Vector2 = actor.rig.animator._global_pos[&"neck"] - actor.rig.animator._global_pos[&"hip"]
	return rad_to_deg(atan2(-spine.x, -spine.y))


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	for shot in _shots:
		var actor: CutsceneActor = shot["actor"]
		var chest := actor.rig.bone(&"chest").get_global_transform_with_canvas()
		var to_pixels := Vector2(image.get_size()) / get_viewport().get_visible_rect().size
		var side := chest.get_scale().length() * 46.0 * to_pixels.y
		var rect := Rect2i(Vector2i(chest.origin * to_pixels - Vector2.ONE * side * 0.5), Vector2i.ONE * int(side)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		if rect.has_area():
			preload("res://tools/viewport_capture.gd").encode(image.get_region(rect), get_viewport().use_hdr_2d).save_png(_out.path_join(shot["file"] + ".png"))
	_shots.clear()


func _report(played: int, top: int) -> void:
	var rows := _found.values()
	var over := 0
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["excess"] > b["excess"])
	for i in rows.size():
		var row: Dictionary = rows[i]
		var bad: bool = row["excess"] > TOLERANCE or row["behind"] > 0.0
		over += int(bad)
		if bad or i < top:
			print("%s %s step %d %s/%s %s %s wrist %.0f elbow %.0f back %.0f%s%s" % ["REACH_OVER" if bad else "REACH", row["scene"], row["step"], row["who"], row["hand"], row["pose"], row["space"], row["wrist"], row["elbow"], row["back"], " 手肘露在背後 %.2f" % row["behind"] if row["behind"] > 0.0 else "", " 搆不到" if row["missed"] else ""])
	print("REACH_SURVEY_DONE scenes=%d reaches=%d over=%d" % [played, rows.size(), over])


## 這隻手現在最多能彎多少：張著、握拳照 body_model.json；拿筷子、托碗照外觀資料那一種握法的 bend。
static func _wrist_max(rig: CharacterRig, reach: CutsceneReach, limits: Dictionary) -> float:
	if not reach.closing() or not rig.has_hand_grip(reach.hand):
		return float(limits["wrist"])
	var bend := rig.grip_bend(&"hand_front" if reach.hand == &"front" else &"hand_back")
	return float(limits["fist"]) if bend < 0.0 else rad_to_deg(bend)
