extends Node
## 開發工具：把過場照劇本真的播一遍，逐格量「人有沒有碰到東西」（NE-530、NE-531）。
##   godot --headless --fixed-fps 60 --path . res://tools/scene_motion/contact_survey.tscn -- [--scenes=a,b] [--out=<清單.json>] [--part=0/2]
##   --wrong：量完之後，把長椅、人、傘各移開一點再播同一場（WRONG），每一種印一行 CONTACT_CAUGHT，測試用來確認檢查抓得到。
## 每一件事一列，距離都用世界像素（舞台像素 ÷ 演員縮放）：
##   seat   坐定時臀部對座面、腳對地面（CutsceneSeat）；坐下與起身時臀部一格最多動多少
##   hand   伸手到位的那一格，掌心離指定的點多遠
##   hold   拿著東西的每一格，掌心離握點多遠、東西一格最多跳多遠
##   umbrella  傘的角度；撐開時傘面中心離頭的水平距離與傘緣高度
##   rest   沒人拿的傘與放下的東西，底邊離撐著它的面多遠
## 超過上限印 CONTACT_OVER，最後一行印 CONTACT_SURVEY_DONE。

const SAY_TIME := 0.4
const LONGEST_WAIT := 1.2
const STEP_LIMIT := 120.0
const SEAT_EVERY := 10       ## 坐著的人每幾格量一次臀部
const REST_EVERY := 10       ## 放著的東西每幾格量一次
const HAND_LIMIT := 1.0      ## 掌心離目標（世界像素）
const HOLD_JUMP := 4.0       ## 拿著的東西一格最多動多少，走路與揮手都不會超過
const HIP_JUMP := 1.6        ## 坐下、起身時臀部一格最多動多少
const NPC_FEET := 1.5         ## 關卡裡的人腳底可以離地多少（世界像素）
const REST_GAP := 2.0        ## 放著的東西底邊可以離開支撐面多少（舞台像素）
const TOP_DEPTH := 9.0       ## 桌面、座面看得到的深度：東西放在前後中間，底邊比後緣低一點

var _rows := {}      # "場景|步驟|種類|誰" -> 列
var _hips := {}      # 演員 -> 上一格臀部位置
var _held := {}      # 道具 -> {pos, angle}
var _touched := {}   # 曾經被拿過的道具
var _playing: CutscenePlayer
var _scene := ""
var _frame := 0
var _placed := {}    # 放著的東西 -> 上次看到的位置；還在動的不算放好
var _home := {}      # 放著的東西 -> 一開始的不透明範圍
var _spot := {}      # 放著的東西 -> 一開始的位置（支點），放回原位就跟原本一樣算
var _spots := {}     # 演員 -> 上一格站在哪裡
var _walking := {}   # 這一格正在走的人
var _laps: Array[Rect2] = []  # 這一格坐著的人的腿
var _wrong := {}     # 正在播的錯誤擺法，平常是空的

const WRONG_SCENE := "ch2_t_s14_return"
const WRONG: Array[Dictionary] = [  ## what：移開什麼；by：舞台像素；kind：哪一種檢查要抓到
	{"what": "furniture", "id": "booth_bench_seat", "by": Vector2(32, 0), "kind": "seat", "name": "長椅移開一格"},
	{"what": "furniture", "id": "booth_bench_seat", "by": Vector2(0, 2), "kind": "seat", "name": "座面低兩像素"},
	{"what": "actor", "id": "egret", "by": Vector2(-32, 0), "kind": "seat", "name": "坐著的人移開一格"},
	{"what": "actor", "id": "egret", "by": Vector2(0, -4), "kind": "seat", "name": "坐著的人浮起來"},
	{"what": "held", "id": "egret_closed_umbrella", "by": Vector2(0, -3), "kind": "hold", "name": "傘從手裡滑開"},
	{"what": "layer", "id": "egret_closed_umbrella", "by": Vector2(0, -6), "kind": "rest", "name": "靠著的傘離地"},
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	CutscenePlayable.autopilot = true
	var only := PackedStringArray()
	var out := ""
	var part := Vector2i(0, 1)
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--scenes": only = value.split(",", false)
			"--out": out = value
			"--part": part = Vector2i(int(value.get_slice("/", 0)), maxi(1, int(value.get_slice("/", 1))))
	var ids: Array[String] = []
	for id: StringName in Story._scenes:
		if (only.is_empty() or only.has(String(id))) and _touches(Story._scenes[id]):
			ids.append(String(id))
	var played := 0
	print("CONTACT_READY %.1fs scenes=%d" % [Time.get_ticks_msec() / 1000.0, ids.size()])
	for i in ids.size():
		if i % part.y == part.x:
			var began := Time.get_ticks_msec()
			await _play(ids[i])
			print("CONTACT_PLAYED %s %.1fs" % [ids[i], (Time.get_ticks_msec() - began) / 1000.0])
			played += 1
	if part.x == 0 and (only.is_empty() or only.has("npc")):
		await _people()
	_report(played, out)
	if OS.get_cmdline_user_args().has("--wrong"):
		for case: Dictionary in WRONG:
			_rows.clear()
			_wrong = case
			await _play(WRONG_SCENE)
			var caught := _rows.values().any(func(row: Dictionary) -> bool: return row["over"] and row["kind"] == case["kind"])
			print("CONTACT_CAUGHT %s %s" % ["yes" if caught else "no", case["name"]])
	get_tree().quit()


## 關卡裡會坐、靠、蹲、彎腰，或手一直擱在某處的人：腳底踩在地上、手在寫好的位置上。
## 坐在什麼上面、背後靠著什麼由關卡的擺設決定，這裡把臀部高度一起印出來，配 --scenario=npc_look 的照片看。
func _people() -> void:
	for file: String in ResourceLoader.list_directory("res://data/npcs"):
		var data := (load("res://data/npcs/" + file) as NpcData).duplicate() as NpcData
		if data.kind != NpcData.Kind.PERSON or data.pose == &"idle" and data.hand_rests.is_empty():
			continue
		if data.hand_rests_flag != &"":
			GameState.set_flag(data.hand_rests_flag, true, false)
		data.spawn_requires_flag = &""
		data.spawn_unless_flag = &""
		data.pose_before_flag = &""
		data.enter_from_x = 0.0
		var npc := NpcActor.new()
		npc.configure(data, Vector2i.ZERO)
		add_child(npc)
		for i in 120:
			await get_tree().process_frame
		var actor := npc._actor
		if actor == null or actor.rig == null:
			push_error("[contact_survey] 人物 %s 沒有骨架" % data.id)
			npc.queue_free()
			continue
		var id := "npc:" + String(data.id)
		var measured := CutsceneSeat.measure(actor, npc)
		var lift := absf(float(measured["sole_y"])) if measured.get("ok", false) else INF
		_note(id, 0, "feet", String(data.pose), lift, NPC_FEET, "腳底離地 %.2f，臀部在地面上 %.1f" % [lift, -(measured.get("contact", Vector2.ZERO) as Vector2).y])
		if data.pose == &"lean":  # 關卡裡的人會轉過來說話，一轉身靠的那一側就換邊，背後不會有東西
			_note(id, 0, "rest", "lean", INF, 0.0, "關卡裡的人用了靠的姿勢，轉身說話時背後沒有東西；改成站著")
		for rest: NpcHandRest in data.hand_rests:
			if rest.follows_hand:
				continue
			for reach: CutsceneReach in actor._reaches:
				if reach.hand == rest.hand:
					var gap := npc.to_local(actor.hand_contact_global(rest.hand)).distance_to(rest.at)
					_note(id, 0, "hand", String(rest.hand), gap, HAND_LIMIT, "掌心離寫好的位置 %.2f" % gap)
		npc.queue_free()
		await get_tree().process_frame


## 有坐、伸手、拿東西，或台上有傘的過場。
func _touches(scene: Dictionary) -> bool:
	if str(scene.get("mode", "")) != "animated":
		return false
	for step: Variant in CutsceneChecker._expanded_steps(scene.get("steps", [])):
		if not step is Dictionary:
			continue
		if step.get("do") in ["reach", "prop_hold"] or step.get("pose") == "sit" or step.get("then") == "sit":
			return true
		if step.get("do") == "scene" and (StageLibrary.definition(StringName(str(step.get("id", "")))).get("layers", []) as Array).any(func(layer: Variant) -> bool: return layer is Dictionary and not PropHandling.rule(layer).is_empty()):
			return true
	return false


## 量動作不用等人看完：台詞縮成短停頓，選項與按鍵直接往下。
func _quick(steps: Array) -> Array:
	var quick := steps.duplicate(true)
	for i in quick.size():
		match quick[i]["do"]:
			"say", "narrate", "title", "choice", "press", "part", "play", "world_action":
				quick[i] = {"do": "wait", "time": SAY_TIME}
			"wait":
				quick[i]["time"] = minf(float(quick[i].get("time", 0.0)), LONGEST_WAIT)
			"branch":
				for side: String in ["steps", "else_steps"]:
					quick[i][side] = _quick(quick[i].get(side, []))
	return quick


func _play(id: String) -> void:
	_hips.clear()
	_held.clear()
	_touched.clear()
	_placed.clear()
	_home.clear()
	_spot.clear()
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(StringName("survey_" + id), {"steps": _misplaced(_quick(Story._scenes[id]["steps"]))})
	_playing = player
	_scene = id
	for i in int(STEP_LIMIT * 60.0):
		await get_tree().process_frame
		if not is_instance_valid(player) or not player.is_running():
			break
	_playing = null
	if is_instance_valid(player):
		if player.is_running():
			push_error("[contact_survey] %s 播了 %d 秒還沒結束，停在第 %d 步" % [id, int(STEP_LIMIT), player.steps_run - 1])
			player.cancel()
		player.queue_free()
	await get_tree().process_frame


## 演員 0、手上的道具 10、相依的手 20 都更新完才量（process_priority 100），量到的就是畫出來的那一格。
func _process(_delta: float) -> void:
	if is_instance_valid(_playing) and _playing.is_running() and _playing._stage != null:
		_frame += 1
		_measure(_scene, _playing, _frame)


func _measure(id: String, player: CutscenePlayer, frame: int) -> void:
	var stage := player._stage
	var definition := _definition(stage)
	var step := player.steps_run - 1
	if frame % SEAT_EVERY == 0:
		_laps.clear()
	_walking.clear()  # 從坐著的人旁邊走過去的，腿本來就會交錯
	for walker: CutsceneActor in player._actors.values().filter(is_instance_valid):
		if walker.position.distance_to(_spots.get(walker.get_instance_id(), walker.position)) > 0.01:
			_walking[walker] = true
		_spots[walker.get_instance_id()] = walker.position
	for who: StringName in player._actors:
		var actor: CutsceneActor = player._actors[who]
		if not is_instance_valid(actor) or actor.rig == null or not actor.is_inside_tree():
			continue
		var holder := actor.get_parent() as Node2D
		var size := absf(actor.scale.y)
		_seat(id, step, frame, definition, player, actor, holder, size)
		for reach: CutsceneReach in actor._reaches:
			if not reach.settled() or reach.carrying() > 0.0:
				continue
			var goal := reach.target + (actor.position if reach._actor_space else Vector2.ZERO)
			var gap := holder.to_local(actor.hand_contact_global(reach.hand)).distance_to(goal) / size
			_note(id, step, "hand", "%s/%s" % [who, reach.hand], gap, HAND_LIMIT, "掌心離要碰的點 %.2f" % gap)
	for layer: Variant in definition.get("layers", []):
		if layer is Dictionary and layer.has("id"):
			_prop(id, step, frame, stage, definition, layer)


func _definition(stage: StageLibrary.Stage) -> Dictionary:
	var definition := StageLibrary.definition(stage.stage_id)
	if _wrong.get("what") != "furniture":
		return definition
	var moved := definition.duplicate(true)
	for item: Variant in moved.get("furniture", []):
		if item is Dictionary and str(item.get("id", "")) == _wrong["id"]:
			item["rect"][0] += _wrong["by"].x
			item["rect"][1] += _wrong["by"].y
	return moved


## 錯誤擺法裡「人」和「還沒拿起來的東西」直接改劇本的位置，照錯的播。
func _misplaced(steps: Array) -> Array:
	for step: Dictionary in steps:
		var spot: Variant = null
		if _wrong.get("what") == "actor" and step["do"] == "actor" and step["id"] == _wrong["id"]:
			spot = step["pos"]
		elif _wrong.get("what") == "layer" and step["do"] == "scene" and (step.get("props", {}) as Dictionary).has(_wrong["id"]):
			spot = step["props"][_wrong["id"]]["pos"]
		if spot is Array:
			spot[0] += _wrong["by"].x
			spot[1] += _wrong["by"].y
	return steps


func _seat(id: String, step: int, frame: int, definition: Dictionary, player: CutscenePlayer, actor: CutsceneActor, holder: Node2D, size: float) -> void:
	var hip := actor.rig.bone(&"hip")
	var animator := actor.rig.animator as NpcAnimator
	if hip == null or animator == null:
		return
	var at := holder.to_local(hip.global_position)
	var before: Variant = _hips.get(actor.get_instance_id())
	_hips[actor.get_instance_id()] = at
	var changing := animator.posture_progress() > 0.0 and animator.posture_progress() < 0.999
	if changing and before != null and actor.pose in [&"sit", &"idle", &"listen"]:
		var moved := (at - (before as Vector2)).length() / size
		_note(id, step, "hip", str(actor.actor_id), moved, HIP_JUMP, "坐下或起身時臀部一格動 %.2f" % moved)
	if actor.pose == &"slump" and animator.posture_ready(&"slump") and frame % SEAT_EVERY == 0:
		_laps.append_array(CutsceneSeat.leg_rects(actor, holder))   # 坐在地上的人腿上也放得住東西
	if actor.pose != &"sit" or not animator.posture_ready(&"sit") or frame % SEAT_EVERY != 0:
		return
	var measured := CutsceneSeat.measure(actor, holder)
	_laps.assign(_laps + (measured.get("legs", []) as Array))
	var others := []
	for other_id: StringName in player._actors:
		var other: CutsceneActor = player._actors[other_id]
		if is_instance_valid(other) and other != actor and other.rig != null and not _walking.has(other) and absf(other.position.x - actor.position.x) <= 120.0:
			others.append({"id": str(other_id), "legs": CutsceneSeat.leg_rects(other, holder)})
	measured["others"] = others
	var ground := actor.ground_y
	for y: Variant in definition.get("floors", []):  # 坐在高處小房間裡的人，腳踩的是那裡的地板
		if absf(actor.position.y - float(y)) < absf(actor.position.y - ground):
			ground = float(y)
	var issue := CutsceneSeat.problem(measured, definition, ground)
	var seat := CutsceneSeat.seat_under(definition, (measured.get("contact", Vector2.ZERO) as Vector2).x)
	var gap := absf((measured.get("contact", Vector2.INF) as Vector2).y - StageFitAudit.furniture_rect(seat).position.y) if not seat.is_empty() else INF
	_note(id, step, "seat", str(actor.actor_id), INF if not issue.is_empty() else gap, CutsceneSeat.SURFACE_TOLERANCE, issue if not issue.is_empty() else "臀部離座面 %.2f，腳底 %.1f／地面 %.1f" % [gap, measured["sole_y"], ground])


func _prop(id: String, step: int, frame: int, stage: StageLibrary.Stage, definition: Dictionary, layer: Dictionary) -> void:
	var name := str(layer["id"])
	var sprite := stage.prop_node(name) as Sprite2D
	if sprite == null or not sprite.is_visible_in_tree():
		_held.erase(name)
		return
	var umbrella := not PropHandling.rule(layer).is_empty()
	var actor := stage.prop_holder(name)
	if actor == null:
		if _held.has(name):
			_touched[name] = true
		_held.erase(name)
		if frame % REST_EVERY == 0 and (umbrella or _touched.has(name) or layer.has("support")):
			_rest(id, step, stage, definition, layer, sprite)
		return
	var hold := stage.prop_hold(name)
	if _wrong.get("what") == "held" and _wrong["id"] == name:
		sprite.position += _wrong["by"]
	var holder := actor.get_parent() as Node2D
	var size := absf(actor.scale.y)
	var grip := holder.to_local(sprite.to_global(sprite.call("source_point", hold._source_point)))
	var gap := grip.distance_to(holder.to_local(actor.hand_contact_global(hold._hand))) / size
	var who := "%s/%s" % [name, actor.actor_id]
	_note(id, step, "hold", who, gap, HAND_LIMIT, "握點離掌心 %.2f" % gap)
	if _held.has(name) and _held[name]["who"] == who and _held[name]["prop"] == sprite.get_instance_id():  # 切鏡會換一座舞台，前一個鏡頭的位置不能拿來比
		var jump := grip.distance_to(_held[name]["pos"]) / size
		_note(id, step, "jump", who, jump, HOLD_JUMP, "拿著的東西一格動 %.2f" % jump)
	_held[name] = {"pos": grip, "who": who, "prop": sprite.get_instance_id()}
	if umbrella:
		var issue := PropHandling.held_problem(layer, sprite, actor, holder)
		if issue.is_empty():
			issue = PropHandling.hand_hidden_problem(name, actor, hold._hand, holder)
		var tilt := rad_to_deg(absf(wrapf(sprite.global_rotation, -PI, PI)))
		_note(id, step, "umbrella", who, INF if not issue.is_empty() else tilt, 90.0, issue if not issue.is_empty() else "拿著，斜 %.0f 度" % tilt)


## 沒人拿的東西：底邊要在地面、登記的家具頂面上，或圖層自己寫了掛在哪裡（support）而且沒有被移動過。
func _rest(id: String, step: int, stage: StageLibrary.Stage, definition: Dictionary, layer: Dictionary, sprite: Sprite2D) -> void:
	var name := str(layer["id"])
	var box := _opaque_box(sprite, stage)
	if not box.has_area():
		return
	if not _touched.has(name) and not _home.has(name):
		_home[name] = box
		_spot[name] = sprite.position
	var still: bool = _placed.has(name) and box.position.distance_to(_placed[name]) < 0.1
	_placed[name] = box.position
	if not still:
		return
	var best := INF
	var on := ""
	var floors: Array = [definition.get("floor", NAN)] + (definition.get("floors", []) as Array)
	for y: Variant in floors:
		if absf(box.end.y - float(y)) < absf(best):
			best = box.end.y - float(y)
			on = "地面"
	for item: Variant in definition.get("furniture", []):
		var rect := StageFitAudit.furniture_rect(item)
		if rect == Rect2() or box.end.x < rect.position.x or box.position.x > rect.end.x:
			continue
		var gap := box.end.y - rect.position.y
		gap = 0.0 if gap >= 0.0 and gap <= TOP_DEPTH else (gap - TOP_DEPTH if gap > 0.0 else gap)
		if absf(gap) < absf(best):
			best = gap
			on = str((item as Dictionary).get("id", ""))
		if layer.get("support") == (item as Dictionary).get("id", "") and _home.has(name) and absf(box.end.y - _home[name].end.y) < absf(best):
			best = box.end.y - _home[name].end.y  # 寫明放在這件家具上的：在它上面橫著移，高度跟原本一樣就是放著
			on = str(item["id"])
	for lap: Rect2 in _laps:  # 坐著的人的腿上也放得住東西
		if box.end.x > lap.position.x and box.position.x < lap.end.x and box.end.y > lap.position.y and box.end.y < lap.end.y:
			best = 0.0
			on = "腿上"
	var spot: Variant = layer.get("pos")
	var back: bool = sprite.position.distance_to(_spot.get(name, Vector2.INF)) < REST_GAP or spot is Array and sprite.position.distance_to(Vector2(spot[0], spot[1])) < REST_GAP
	# 寫明「著地」的就照寫的量地面；其他寫了撐在哪裡（掛鉤、傘桶）的，沒被動過或放回原位就算數
	var hung := layer.has("parent_prop") or (layer.has("support") and not str(layer["support"]).contains("著地") and (not _touched.has(name) or back))
	_note(id, step, "rest", name, 0.0 if hung else absf(best), REST_GAP, "放著，底邊 y=%.1f，離「%s」%.1f%s" % [box.end.y, on, best, "（%s）" % layer["support"] if layer.has("support") else ""])


static var _used := {}


func _opaque_box(sprite: Sprite2D, stage: Node2D) -> Rect2:
	var texture: Texture2D = sprite.texture
	if texture is CanvasTexture:
		texture = (texture as CanvasTexture).diffuse_texture
	if texture == null:
		return Rect2()
	var region := Rect2i(sprite.region_rect) if sprite.region_enabled else Rect2i(Vector2i.ZERO, Vector2i(texture.get_size()))
	var key := "%s|%s" % [texture.get_rid(), region]
	if not _used.has(key):
		var image := texture.get_image()
		if image == null:
			return Rect2()
		if image.is_compressed():
			image.decompress()
		# 逐列取最左最右的不透明像素：斜放的東西用四個角會多算一截
		var edges := PackedVector2Array()
		for y in range(region.position.y, region.end.y):
			for backwards: bool in [false, true]:
				for i in region.size.x:
					var x := region.end.x - 1 - i if backwards else region.position.x + i
					if image.get_pixel(x, y).a >= CutsceneSeat.VISIBLE_ALPHA:
						edges.append(Vector2(x - region.position.x + 0.5, y - region.position.y + 0.5))
						break
		_used[key] = edges
	var origin := sprite.get_rect().position
	var to_stage := stage.global_transform.affine_inverse() * sprite.global_transform
	var box := Rect2()
	for i in (_used[key] as PackedVector2Array).size():
		var point: Vector2 = to_stage * (origin + _used[key][i])
		box = Rect2(point, Vector2.ZERO) if i == 0 else box.expand(point)
	return box


## 同一步同一件事只留最差的一格。
func _note(id: String, step: int, kind: String, who: String, value: float, limit: float, text: String) -> void:
	var key := "%s|%d|%s|%s" % [id, step, kind, who]
	if _rows.has(key) and _rows[key]["value"] >= value:
		return
	_rows[key] = {"scene": id, "step": step, "kind": kind, "who": who, "value": value, "over": value > limit, "text": text}


func _report(played: int, out: String) -> void:
	var over := 0
	var counts := {}
	for row: Dictionary in _rows.values():
		counts[row["kind"]] = int(counts.get(row["kind"], 0)) + 1
		if row["over"]:
			over += 1
			print("CONTACT_OVER %s 第 %d 步 %s %s：%s" % [row["scene"], row["step"], row["kind"], row["who"], row["text"]])
	if not out.is_empty():
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file == null:
			push_error("[contact_survey] 寫不進 %s" % out)
		else:
			for row: Dictionary in _rows.values():
				if not is_finite(row["value"]):
					row["value"] = -1
			file.store_string(JSON.stringify(_rows.values(), " "))
	print("CONTACT_SURVEY_DONE scenes=%d rows=%d over=%d %s" % [played, _rows.size(), over, counts])
