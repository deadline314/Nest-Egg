extends Node
## 開發工具：所有場景人物與敵人站著、走路、拿東西時，手肘有沒有從背後露出來（NE-695）。過場由 reach_survey 量。
##   godot --headless --path . res://tools/scene_motion/elbow_survey.tscn -- [--only=vig,ch2_vig] [--top=20]
## 另外量遠側的手：手掌露出來、前臂卻被身體擋住（NE-530），印成 loose；走路多印整個週期有幾成的格子這樣（share）。--walk 只量空手走路。
## 每一項印最差的一格；超過的印 ELBOW_OUT；遠側的手只露出手掌的另外列成 LOOSE_HAND（不算超過）；只列遊戲裡真的會出現的：HOLDS 是每個人套一次量手肘用的，不列，最後一行印 ELBOW_SURVEY_DONE。

const DT := 1.0 / 30.0
const SETTLE := 12
const WALK := 56.0
const ARM_STEPS: Array[String] = ["reach", "carry", "release", "pose"]
const LOOSE_SHARE := 0.22  ## 走路、擦手時手從身體後面出來、收回去的那一下，手掌一定比前臂早一點露出來；整個週期最多這麼多格
const ROBED: Array[StringName] = [&"ch6_old_k_counter"]  ## 坐在地上，彎起來的浴袍擋住那隻手（放大看過）；衣服彎折後的形狀這裡量不到
const PASSING := 0.25  ## 站著、拿東西時也一樣：手收回去、抬起來那一下不算
## 抱在胸前、遞到前面、端在肚子前：相對遠側肩膀、手臂全長的倍數（往前、往下）。
const HOLDS := {"hug": Vector2(0.7, 0.45), "offer": Vector2(0.88, 0.2), "tray": Vector2(0.7, 0.68)}

var _stage := Node2D.new()
var _only := PackedStringArray()
var _rows: Array[Dictionary] = []
var _loose: PackedStringArray = []


func _ready() -> void:
	add_child(_stage)
	var top := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",", false)
		elif arg.begins_with("--top="):
			top = int(arg.trim_prefix("--top="))
	var walk_only := OS.get_cmdline_user_args().has("--walk")
	var kinds := {}
	for data in _all("res://data/npcs") as Array[Resource]:
		var npc := data as NpcData
		if npc == null or npc.rig_id == "" or RigLibrary.character(npc.rig_id).is_empty():
			continue
		kinds[npc.rig_id] = true
		if not walk_only and _wanted(npc.id, npc.rig_id):
			_survey_npc(npc)
	for kind: String in kinds:
		if _wanted(kind, kind):
			_survey_walk(kind)
			if not walk_only:
				_survey_holds(kind)
	if walk_only:
		_finish(top)
		return
	if _wanted("ch2_vig", "vig"):   # 收帳人抱著帳本、翻帳本
		for facing: int in [1, -1]:
			_survey_hold("vig", "ledger facing %d" % facing, CollectorRound.TUCK_HAND, CollectorRound.TUCK_ANGLE, "chest", facing)
		_survey_hold("vig", "open ledger", CollectorRound.OPEN_HAND, CollectorRound.OPEN_ANGLE)
	for path in _files("res://data/street_acts", ".json"):
		_survey_act(path)
	for data in _all("res://data/enemies"):
		var enemy := data as EnemyData
		if enemy != null and enemy.rig_skin != "" and _wanted(enemy.id, enemy.rig_skin):
			_survey_enemy(enemy)
	_finish(top)


func _finish(top: int) -> void:
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["out"] > b["out"])
	var over := 0
	for i in _rows.size():
		var row := _rows[i]
		over += int(row["out"] > 0.0)
		if row["out"] > 0.0 or i < top:
			print("%s %s %s %s %.2f" % ["ELBOW_OUT" if row["out"] > 0.0 else "ELBOW", row["who"], row["what"], row["side"], row["out"]])
	for line in _loose:
		print(line)
	print("ELBOW_SURVEY_DONE cases=%d over=%d" % [_rows.size(), over])
	get_tree().quit()


func _wanted(id: String, kind: String) -> bool:
	return _only.is_empty() or _only.has(id) or _only.has(kind)


func _files(folder: String, ending: String) -> PackedStringArray:
	var found := PackedStringArray()
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_files(folder.path_join(sub), ending))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(ending):
			found.append(folder.path_join(file))
	return found


func _all(folder: String) -> Array[Resource]:
	var found: Array[Resource] = []
	for path in _files(folder, ".tres"):
		found.append(load(path))
	return found


func _note(rig: CharacterRig, who: String, what: String, worst: Dictionary) -> void:
	for side: StringName in [&"front", &"back"]:
		worst[side] = maxf(worst.get(side, -INF), ElbowChecks.excess(rig, side))
	worst["shoulder"] = maxf(worst.get("shoulder", -INF), ElbowChecks.shoulder_out(rig))
	worst["cloth"] = maxf(worst.get("cloth", -INF), ElbowChecks.cloth_out(rig))
	var loose := ElbowChecks.loose_hand(rig)
	worst["frames"] = int(worst.get("frames", 0)) + 1
	worst["loose_frames"] = int(worst.get("loose_frames", 0)) + int(loose > 0.0)
	worst["loose"] = maxf(worst.get("loose", -INF), loose)
	worst["who"] = who
	worst["what"] = what


func _keep(worst: Dictionary) -> void:
	var walking := str(worst["what"]) == "walk"   # 空手走路；拿著東西走照拿東西的規則
	for side: StringName in [&"front", &"back", &"shoulder", &"cloth"]:
		if walking and side == &"back":
			continue   # 走路時手肘本來就會擺到身體後面
		if is_finite(worst.get(side, -INF)):
			_rows.append({"who": worst["who"], "what": worst["what"], "side": side, "out": worst[side]})
	var share := float(worst.get("loose_frames", 0)) / float(worst["frames"])
	if walking:
		_rows.append({"who": worst["who"], "what": "%s share %.2f" % [worst["what"], share], "side": &"loose", "out": share - LOOSE_SHARE})
	elif share > PASSING and not worst.has("applied"):
		_loose.append("LOOSE_HAND %s %s %.2f" % [worst["who"], worst["what"], share])


## 站好（或走一段），量每一格。
func _run(actor: CutsceneActor, who: String, what: String, seconds: float, speed := 0.0, applied := false) -> void:
	var worst := {"applied": true} if applied else {}
	for i in SETTLE + int(seconds / DT):
		actor.position.x += speed * DT * actor.facing
		actor._process(DT)
		if i >= SETTLE:
			_note(actor.rig, who, what, worst)
	_keep(worst)


func _actor(kind: String, facing := 1) -> CutsceneActor:
	var actor := CutsceneActor.new()
	_stage.add_child(actor)
	actor.set_process(false)
	actor.setup(StringName(kind), kind, "", 1.0, "")
	actor.facing = facing
	actor._shown_facing = facing
	return actor


## 他平常做的事，手上照資料拿著東西。
func _survey_npc(npc: NpcData) -> void:
	var actor := _actor(npc.rig_id, npc.facing)
	actor.pose = npc.pose
	actor.set_loop(npc.loop, npc.loop_scale)
	for rest in npc.hand_rests:
		if not rest.follows_hand:
			actor.set_hand_target(rest.reach_step())
	_run(actor, npc.id, "%s %s%s" % [npc.pose, npc.loop, " held" if not npc.hand_rests.is_empty() else ""], 3.0, 0.0, npc.id in ROBED)
	actor.free()


## 空手走路，走滿兩個週期以上。
func _survey_walk(kind: String) -> void:
	var actor := _actor(kind)
	actor.pose = &"walk"
	_run(actor, kind, "walk", 2.5, WALK)
	actor.free()


## 每個人都抱、遞、端一次，站著和走路。
func _survey_holds(kind: String) -> void:
	for hold: String in HOLDS:
		var actor := _actor(kind)
		actor._process(DT)
		var arm := actor.rig.rest(&"arm_back_lower").length() + actor.rig.rest(&"hand_back").length()
		var to := actor.shoulder_point(&"back") + (HOLDS[hold] as Vector2) * arm * actor.rig.body_scale()
		actor.free()
		_survey_hold(kind, hold, to, -0.2, "actor", 1, true)


func _survey_hold(kind: String, hold: String, to: Vector2, angle: float, space := "actor", facing := 1, applied := false) -> void:
	var actor := _actor(kind, facing)
	actor.set_hand_target({"hand": "back", "space": space, "to": [to.x, to.y], "angle": angle, "time": 0.0})
	_run(actor, kind, "stand " + hold, 0.5, 0.0, applied)
	actor.pose = &"walk"
	_run(actor, kind, "walk " + hold, 1.4, WALK, applied)
	actor.free()


## 街道小戲：每一步伸手做到位時量。
func _survey_act(path: String) -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var cast := {}
	var steps: Array = spec["steps"]
	for at in steps.size():
		var step: Dictionary = steps[at]
		if step.get("do") not in ARM_STEPS:
			continue
		var who := str(step["who"])
		if not cast.has(who):
			var npc := load(str(spec["cast"][who]["npc"])) as NpcData
			if not _wanted(npc.id, npc.rig_id):
				return
			cast[who] = _actor(npc.rig_id)
		var actor: CutsceneActor = cast[who]
		match str(step["do"]):
			"reach":
				actor.set_hand_target({"hand": step["hand"], "space": "actor", "to": [float(step["at"][0]), -float(step["at"][1])], "angle": float(step.get("angle", 0.0)), "time": 0.0})
			"carry":
				actor.set_hand_target({"hand": step["hand"], "space": "carry", "load": float(step.get("load", 0.4)), "time": 0.0})
			"release":
				actor.set_hand_target({"hand": step["hand"], "release": true, "time": 0.0})
			_:   # 彎腰、蹲下要先做完，後面的手才量得到真的姿勢
				actor.pose = StringName(str(step["pose"]))
				for i in 40:
					actor._process(DT)
				continue
		if _goes_on(steps, at):
			continue
		_run(actor, "%s/%s" % [path.get_file().get_basename(), who], "%s %s" % [step["do"], step.get("at", "")], 0.3)
	for who: String in cast:
		(cast[who] as Node).free()


## 後面馬上接著同一個人的下一個動作（中間沒有等）：遊戲裡兩隻手一起動，等都做了再量。
func _goes_on(steps: Array, at: int) -> bool:
	for i in range(at + 1, steps.size()):
		var next: Dictionary = steps[i]
		if next.get("do") in ["wait", "say", "walk"]:
			return false
		if next.get("do") in ARM_STEPS and next["who"] == steps[at]["who"]:
			return true
	return false


## 敵人：站著、瞄準照 StanceAudit 給的輸入，再加走路。
func _survey_enemy(enemy: EnemyData) -> void:
	var rig := CharacterRig.new()
	rig.carried_shield = enemy.rig_shield
	add_child(rig)
	if rig.setup(enemy.rig_skin):
		rig.set_weapon(enemy.rig_weapon)
		for pose: String in ["calm", "ready", "aim", "aim_up", "aim_down", "walk"]:
			var input := StanceAudit.stand(rig, enemy, "ready" if pose == "walk" else pose)
			input.velocity.x = enemy.move_speed if pose == "walk" else 0.0
			var worst := {"applied": true} if enemy.rig_weapon != "" and pose != "walk" else {}   # 兩隻手都在槍上，前臂被槍擋住很正常
			for i in 45:
				rig.animate(DT, input)
				_note(rig, enemy.id, "%s %s" % [pose, enemy.rig_weapon], worst)
			_keep(worst)
	rig.free()
