class_name CutsceneChecker
extends RefCounted
## 過場動畫資料檢查：步驟種類、必填欄位、引用的場景／角色／講者／音效／轉場是否存在、台詞數量。
## Story.validate() 在遊戲啟動與測試時呼叫；也可用 tools/cutscene_check.gd 單獨檢查。

const MAX_SAYS := 16
const MAX_SAY_RUN := 3
const PLAY_WALK := 3.0          ## 可操作的段落裡，兩句台詞之間大概走幾秒
const MAX_SAY_LENGTH := 56
const MAX_TIME := 60.0
## 預估播放秒數的讀速：一句台詞 = SAY_BASE + SAY_PER_CHAR × 字數（玩家一般的閱讀與點擊速度）。場景可以用 budget 宣告預算（秒），超過就是問題。
const SAY_BASE := 1.0
const SAY_PER_CHAR := 0.08
const FX_KINDS: PackedStringArray = ["shake", "flash", "lightning", "noise", "tint", "rain", "vignette", "lights", "drip"]
const STYLES: PackedStringArray = ["normal", "whisper", "shout", "noise"]
const SUPPORTED_POSES: PackedStringArray = ["sit", "lean", "squat", "stoop", "crouch", "kneel", "dead", "lie", "lie_pillow", "lie_hurt", "slump", "carried", "half_squat", "low_kneel", "kneel_both"]
## 戰鬥用的姿勢：過場不用（NE-503）。凜的 crouch 是持槍單膝跪；過場要撿東西用 stoop、蹲下用 squat。
const COMBAT_POSES := {"crouch": "持槍單膝跪，撿東西改用 stoop、蹲下改用 squat", "aim_up": "朝上瞄準", "block": "格擋架勢", "jump": "跳躍"}

## 每種步驟的必填欄位。
const STEP_FIELDS: Dictionary = {
	"scene": ["id"],
	"letterbox": ["on"],
	"camera": [],
	"actor": ["id", "pos"],
	"pose": ["id", "pose"],
	"gesture": ["id", "name"],
	"move": ["id", "to"],
	"face": ["id", "dir"],
	"remove": ["id"],
	"prop": ["id", "state"],
	"reach": ["id", "hand"],
	"prop_move": ["id"],
	"prop_hold": ["id", "actor", "hand", "point"],
	"prop_release": ["id"],
	"prop_visible": ["id", "visible"],
	"part_layer": ["id", "parts"], "part_slip": ["id", "parts", "to"],
	"world_action": ["id"],
	"say": ["speaker", "text"],
	"narrate": ["lines"],
	"title": ["text"],
	"fx": ["kind"],
	"sfx": ["id"],
	"wait": ["time"],
	"fade": ["to"],
	"transition": ["kind"],
	"end": [],
	"choice": ["options", "default"],
	"branch": ["steps"],
	"part": ["done", "steps"],
	"play": ["game"],
	"film": ["id"],
	"press": ["text"],
}
## 畫面（舞台座標）的大小與中心；鏡頭預設在中心、縮放 1。
const STAGE_SIZE := Vector2(640, 360)
## 過場整段是 21:9 畫幅：上下各有一條黑邊，高度是 (360 − 640 ÷ 21 × 9) ÷ 2。演員的頭頂不能進到上方黑邊裡。
const LETTERBOX_BAR := (360.0 - 640.0 * 9.0 / 21.0) * 0.5
## 黑邊開著時對話框移到下黑邊之上（ST-22），框頂約在 233／360：演員的腳底在畫面上的位置不能低於這條線，腳會被框蓋住。
## 直接用對話框的版面常數計算，對話框改大小時檢查跟著變（舊的 266 是沒有黑邊時的框頂，ST-10 修正）。
const FEET_MAX_SCREEN_Y := STAGE_SIZE.y - LETTERBOX_BAR - CutsceneDialogue.SAFE_BOTTOM_GAP
## 頭頂離上方黑邊至少留這麼多像素才不算被切到（髮梢與馬尾會比骨架量到的身高再高一點）。
const HEAD_MARGIN := 2.0
## 各姿勢從腳底到頭頂的高度，占站立身高的比例（人體比例：坐高 0.50H、膝高 0.31H；見 skill scene-staging）。
## 坐在高處腳垂下來約 0.8H；蹲、跪約 0.7H；倒地只剩身體的厚度。沒列的姿勢當成站立。
## 畫面會停下來讓觀眾看的步驟：構圖檢查在這些步驟（與場景結束時）進行。
const SETTLED_STEPS: PackedStringArray = ["say", "wait", "narrate", "choice", "title"]
const POSE_HEIGHT := {"sit": 0.8, "crouch": 0.7, "squat": 0.7, "stoop": 0.8, "kneel": 0.7, "lean": 0.95, "dead": 0.3, "lie": 0.3, "lie_pillow": 0.3, "lie_hurt": 0.3, "slump": 0.55, "carried": 0.45, "half_squat": 0.85, "low_kneel": 0.6, "kneel_both": 0.6}
## 這些步驟需要先有舞台。
const NEEDS_STAGE: PackedStringArray = ["camera", "actor", "pose", "gesture", "move", "face", "remove", "prop", "reach", "prop_move", "prop_hold", "prop_release", "prop_visible", "part_layer", "part_slip", "play", "press"]


## 檢查一份動畫場景。speakers 是講者表（Story 的合併結果）。
static func validate(scene_id: String, scene: Dictionary, speakers: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if scene.has("silence_music") and not scene["silence_music"] is bool:
		problems.append("動畫場景 %s 的 silence_music 必須是布林值" % scene_id)
	if scene.has("ambience_only"):
		var ambience: Variant = scene["ambience_only"]
		if not ambience is String or not ambience.begins_with("amb_") or (Sfx.is_node_ready() and not Sfx.bank().has_files(StringName(ambience))):
			problems.append("動畫場景 %s 的 ambience_only 必須是有音檔的環境音 id" % scene_id)
	var steps: Variant = scene.get("steps", [])
	if typeof(steps) != TYPE_ARRAY or (steps as Array).is_empty():
		problems.append("動畫場景 %s 沒有任何步驟" % scene_id)
		return problems
	var defined: Dictionary[String, bool] = {}
	var actor_skins: Dictionary[String, String] = {}
	# 疊加演出（overlay）直接蓋在遊戲畫面上，不需要舞台。
	var has_stage := false
	var current_stage: StringName
	var says := 0
	var run := 0
	var index := 0
	var lit_checked: Dictionary[StringName, bool] = {}
	# 夾在演員之間的家具（actor_slot，NE-500）：id → [組, 看得見]；演員 id → 組。同一組的演員與家具零件會交錯（NE-503）。
	var slot_props: Dictionary = {}
	var actor_slots: Dictionary = {}
	if scene.has("pose_policy") and scene["pose_policy"] != "supported":
		problems.append("動畫場景 %s 的 pose_policy 不存在" % scene_id)
	for raw: Variant in _expanded_steps(steps):
		index += 1
		var where := "動畫場景 %s 第 %d 步" % [scene_id, index]
		if typeof(raw) != TYPE_DICTIONARY:
			problems.append("%s 不是物件" % where)
			continue
		var step: Dictionary = raw
		var kind := str(step.get("do", ""))
		if scene.get("pose_policy", "") == "supported" and kind in ["actor", "pose", "move"]:
			for pose_key in ["pose", "then"]:
				if SUPPORTED_POSES.has(str(step.get(pose_key, ""))):
					for context_key in ["pose_reason", "pose_support"]:
						var context: Variant = step.get(context_key, "")
						if not context is String or (context as String).strip_edges().is_empty():
							problems.append("%s 的 %s 姿勢「%s」缺少非空文字 %s" % [where, pose_key, step[pose_key], context_key])
		if kind in ["actor", "pose", "move"]:
			for pose_key in ["pose", "then"]:
				var combat := str(step.get(pose_key, ""))
				if COMBAT_POSES.has(combat):
					problems.append("%s 用了戰鬥姿勢「%s」（%s）：過場不用戰鬥姿勢" % [where, combat, COMBAT_POSES[combat]])
		if not STEP_FIELDS.has(kind):
			problems.append("%s 的動作「%s」不存在" % [where, kind])
			continue
		for key in STEP_FIELDS[kind]:
			if not step.has(key):
				problems.append("%s（%s）缺少欄位「%s」" % [where, kind, key])
		if NEEDS_STAGE.has(kind) and not has_stage:
			problems.append("%s（%s）之前沒有指定場景" % [where, kind])
		for time_key in ["time", "delay"]:
			if kind == "reach" or CutscenePropAction.FIELDS.has(kind):
				continue  # reach 先檢查型別與有限值，不能把損毀字串轉成 float。
			if step.has(time_key):
				var t := float(step[time_key])
				if t < 0.0 or t > MAX_TIME:
					problems.append("%s 的 %s 超出範圍（0 到 %d 秒）" % [where, time_key, int(MAX_TIME)])
		if kind == "say":
			says += 1
			run += 1
			problems.append_array(_check_say(where, step, speakers))
		else:
			run = 0
		if run > MAX_SAY_RUN:
			problems.append("%s 連續超過 %d 句台詞沒有演出，請在中間加入動作或鏡頭" % [where, MAX_SAY_RUN])
		if kind == "choice":
			problems.append_array(StoryRules.validate_choice(where, step))
		problems.append_array(_check_step(where, kind, step, defined))
		if kind == "actor":
			var actor_id := str(step.get("id", ""))
			if not actor_slots.has(actor_id):
				actor_slots[actor_id] = int(step["layer"]) if (step.get("layer") is int or step.get("layer") is float) and float(step["layer"]) >= 0.0 else actor_slots.size()
			elif step.get("layer") is int or step.get("layer") is float:
				actor_slots[actor_id] = int(step["layer"])
			_append_issue(problems, where, _slot_clash(actor_slots, slot_props))
			actor_skins[str(step.get("id", ""))] = str(step.get("kind", ""))
			# 有演員的舞台要有和畫裡光源一致的環境光與主光，否則演員是全白、像貼上去的（NE-503）。
			if has_stage and not lit_checked.has(current_stage) and StageLibrary.exists(current_stage) and step.get("pos") is Array:
				lit_checked[current_stage] = true
				_append_issue(problems, where, StageLibrary.lighting_consistency_problem(current_stage, StageLayers.vec2_of(step["pos"])))
		elif kind == "remove":
			actor_skins.erase(str(step.get("id", "")))
		elif kind in ["pose", "move"] and step.has("layer"):
			var layer_problem := _layer_problem(step["layer"])
			_append_issue(problems, where, layer_problem)
			if layer_problem.is_empty():
				actor_slots[str(step.get("id", ""))] = int(step["layer"])
				_append_issue(problems, where, _slot_clash(actor_slots, slot_props))
		if kind == "prop_visible" and slot_props.has(str(step.get("id", ""))):
			slot_props[str(step["id"])][1] = step.get("visible") == true
			_append_issue(problems, where, _slot_clash(actor_slots, slot_props))
		if kind == "remove":
			actor_slots.erase(str(step.get("id", "")))
		if kind == "scene":
			actor_skins.clear()
			actor_slots.clear()
			slot_props.clear()
			if StageLibrary.exists(StringName(str(step.get("id", "")))):
				var initial_props: Variant = step.get("props", {})
				for layer: Variant in StageLibrary.definition(StringName(str(step["id"]))).get("layers", []):
					if layer is Dictionary and layer.has("actor_slot") and layer.get("id") is String:
						var shown: bool = layer.get("visible", true) == true
						if initial_props is Dictionary and initial_props.get(layer["id"]) is Dictionary and initial_props[layer["id"]].has("visible"):
							shown = initial_props[layer["id"]]["visible"] == true
						slot_props[layer["id"]] = [int(layer["actor_slot"]), shown]
			has_stage = true
			current_stage = StringName(str(step.get("id", "")))
			problems.append_array(_check_stage(where, StringName(str(step.get("id", "")))))
			var initial: Variant = step.get("prop_states", {})
			if not initial is Dictionary or initial.size() > 8:
				problems.append(where + " 的 prop_states 必須是至多8項的物件")
			else:
				for id: Variant in initial:
					problems.append_array(_check_prop(where, current_stage, id, initial[id]))
			problems.append_array(_check_initial_props(where, current_stage, step.get("props", {})))
		elif kind == "prop" and has_stage:
			problems.append_array(_check_prop(where, current_stage, step.get("id"), step.get("state")))
		elif kind == "fx" and str(step.get("kind", "")) == "lights":
			var states: Variant = StageLibrary.definition(current_stage).get("light_states", {}) if has_stage else {}
			if not states is Dictionary or not (states as Dictionary).has(str(step.get("state", ""))):
				problems.append("%s 的燈光狀態「%s」不在舞台 %s 的 light_states 裡" % [where, step.get("state", ""), current_stage])
		elif kind == "reach":
			var issue := CutsceneReach.problem(step)
			if not issue.is_empty():
				problems.append(where + ": " + issue)
			elif has_stage and step.get("space", "stage") == "prop" and not step.get("release", false):
				problems.append_array(_check_reach_prop(where, current_stage, step))
			elif step.get("space", "stage") == "part" and not step.get("release", false):
				problems.append_array(_check_reach_part(where, actor_skins, step))
		elif kind == "world_action":
			var issue := WorldPropAction.problem(step.get("id"), scene_id, scene.get("overlay", false))
			if not issue.is_empty():
				problems.append(where + ": " + issue)
		elif CutscenePropAction.FIELDS.has(kind):
			var issue := CutscenePropAction.problem(step)
			if not issue.is_empty():
				problems.append(where + ": " + issue)
			elif has_stage:
				problems.append_array(_check_named_prop(where, current_stage, step["id"]))
				var layer := _prop_definition(current_stage, step["id"])
				if kind == "prop_hold":
					problems.append_array(_check_reach_prop(where, current_stage, {"prop": step["id"], "to": step["point"]}))
					_append_issue(problems, where, PropHandling.grip_problem(layer, StageLayers.vec2_of(step["point"])))
					if not layer.is_empty() and (layer.get("kind") != "sprite" or layer.has("parent_prop")):
						problems.append(where + ": only an independent sprite can be held")
				elif kind == "prop_move" and step.has("to") and layer.has("parent_prop"):
					problems.append(where + ": anchored part can rotate but cannot leave its hinge")
				if kind == "prop_move" and step.has("angle"):
					_append_issue(problems, where, PropHandling.angle_problem(layer, float(step["angle"])))
	if says > MAX_SAYS:
		problems.append("動畫場景 %s 有 %d 句台詞，上限 %d 句" % [scene_id, says, MAX_SAYS])
	if scene.has("budget"):
		var budget := float(scene["budget"])
		var estimate := estimate_seconds(scene)
		if budget <= 0.0:
			problems.append("動畫場景 %s 的 budget 必須是正數" % scene_id)
		elif estimate > budget:
			problems.append("動畫場景 %s 預估 %.0f 秒，超過預算 %.0f 秒（台詞每句約 %.1f 秒 + %.2f 秒 × 字數）" % [scene_id, estimate, budget, SAY_BASE, SAY_PER_CHAR])
	return problems


static func _check_reach_part(where: String, actors: Dictionary[String, String], step: Dictionary) -> PackedStringArray:
	if not actors.has(step["target_actor"]) or actors[step["target_actor"]].is_empty():
		return PackedStringArray([where + ": reach target actor is unavailable or has no rig"])
	var skin := RigLibrary.character(actors.get(step["target_actor"], ""))
	for part: Variant in skin.get("parts", []):
		if not part is Dictionary or part.get("name", part.get("texture", "")) != step["part"]:
			continue
		var texture: Dictionary = skin.get("textures", {}).get(part.get("texture", ""), {})
		var size := RigLibrary.vec2(texture.get("size"), Vector2.ZERO)
		var point := Vector2(step["to"][0], step["to"][1])
		if size.x <= 0.0 or size.y <= 0.0 or point.x < 0.0 or point.y < 0.0 or point.x > size.x or point.y > size.y:
			return PackedStringArray([where + ": reach source point is outside its registered actor part"])
		return PackedStringArray()
	return PackedStringArray([where + ": reach target actor/part is not registered or has been removed"])


static func _prop_definition(stage: StringName, id: String) -> Dictionary:
	for layer: Variant in StageLibrary.definition(stage).get("layers", []):
		if layer is Dictionary and layer.get("id", "") == id:
			return layer
	return {}


static func _check_named_prop(where: String, stage: StringName, id: String) -> PackedStringArray:
	return PackedStringArray(["%s: prop is not registered: %s" % [where, id]]) if _prop_definition(stage, id).is_empty() else PackedStringArray()


static func _check_initial_props(where: String, stage: StringName, props: Variant) -> PackedStringArray:
	var issue := CutscenePropAction.initial_problem(props)
	if not issue.is_empty():
		return PackedStringArray([where + ": " + issue])
	var problems := PackedStringArray()
	for id: String in props:
		problems.append_array(_check_named_prop(where, stage, id))
		if props[id].has("pos") and _prop_definition(stage, id).has("parent_prop"):
			problems.append(where + ": initial prop cannot move an anchored child: " + id)
		if props[id].has("state"):
			problems.append_array(_check_prop(where, stage, id, props[id]["state"]))
		if props[id].has("angle"):
			_append_issue(problems, where, PropHandling.angle_problem(_prop_definition(stage, id), float(props[id]["angle"])))
	return problems


## 演員和夾在演員之間的家具用同一組圖層時，零件會一半在家具前、一半在後（NE-503）。回傳空字串代表沒有衝突。
static func _slot_clash(actor_slots: Dictionary, slot_props: Dictionary) -> String:
	for prop_id: String in slot_props:
		if not slot_props[prop_id][1]:
			continue
		for actor_id: String in actor_slots:
			if int(actor_slots[actor_id]) == int(slot_props[prop_id][0]):
				return "演員「%s」和家具「%s」在同一組圖層（第 %d 組），零件會和家具交錯；演員的 layer 要比家具小（在後）或大（在前）" % [actor_id, prop_id, int(slot_props[prop_id][0])]
	return ""


static func _layer_problem(layer: Variant) -> String:
	if typeof(layer) in [TYPE_INT, TYPE_FLOAT] and int(layer) >= 0 and int(layer) < WorldLayers.MAX_STAGE_ACTORS:
		return ""
	return "圖層組 layer 要在 0 到 %d 之間" % (WorldLayers.MAX_STAGE_ACTORS - 1)


static func _append_issue(problems: PackedStringArray, where: String, issue: String) -> void:
	if not issue.is_empty():
		problems.append(where + ": " + issue)


static func _check_reach_prop(where: String, stage: StringName, step: Dictionary) -> PackedStringArray:
	for layer: Variant in StageLibrary.definition(stage).get("layers", []):
		if not layer is Dictionary or layer.get("id", "") != step["prop"]:
			continue
		if layer.get("kind") == "sprite":
			var issue := StageSpriteGeometry.problem(layer)
			if not issue.is_empty():
				return PackedStringArray([where + ": " + issue])
			var native := RigLibrary.texture_size(str(layer.get("path", "")))
			if native.x <= 0.0:
				return PackedStringArray([where + ": reach prop texture is missing"])
			var raw_width: Variant = layer.get("source_width", native.x)
			if typeof(raw_width) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw_width)) or float(raw_width) <= 0.0:
				return PackedStringArray([where + ": reach prop source_width must be finite and positive"])
			var source_width := float(raw_width)
			var frame := StageLayers.rect_of(layer.get("region"), Rect2(Vector2.ZERO, native * (source_width / native.x)))
			var point := Vector2(step["to"][0], step["to"][1])
			if point.x < frame.position.x or point.y < frame.position.y or point.x > frame.end.x or point.y > frame.end.y:
				return PackedStringArray([where + ": reach point is outside its prop region"])
		return PackedStringArray()
	return PackedStringArray(["%s: reach prop not registered: %s" % [where, step["prop"]]])


static func _check_prop(where: String, stage: StringName, id: Variant, state: Variant) -> PackedStringArray:
	if not id is String or not state is String:
		return PackedStringArray([where + " 的舞台物件與狀態必須是文字"])
	for layer: Variant in StageLibrary.definition(stage).get("layers", []):
		if layer is Dictionary and layer.get("id", "") == id and layer.get("kind") == "sprite":
			var states: Variant = layer.get("states", {})
			if state == "default" or (states is Dictionary and states.has(state)):
				return PackedStringArray()
			return PackedStringArray(["%s 的物件狀態不存在: %s" % [where, state]])
	return PackedStringArray(["%s 的舞台物件不存在: %s" % [where, id]])


## 預估一份動畫場景的播放秒數（不含玩家額外停留）：台詞依字數、等待／淡出／特效／標題依各自的時間，會等待的移動與鏡頭依其時間。
## 中間交給玩家操作（play）的場景，算的是連續只能看的最長一段。
static func estimate_seconds(scene: Dictionary) -> float:
	var total := 0.0
	var longest := 0.0
	var steps: Variant = scene.get("steps", [])
	if typeof(steps) != TYPE_ARRAY:
		return total
	for raw: Variant in steps:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var step: Dictionary = raw
		match str(step.get("do", "")):
			"say":
				total += SAY_BASE + SAY_PER_CHAR * float(str(step.get("text", "")).length())
			"narrate":
				var chars := 0
				for line: Variant in step.get("lines", []):
					chars += str(line).length()
				total += float(step.get("time", 2.2)) + 0.05 * float(chars)
			"title":
				total += float(step.get("time", 2.5)) + 0.8
			"play":   # 輪到玩家操作，後面重新算起
				longest = maxf(longest, total)
				total = 0.0
			"film":
				total += Film.seconds_of(str(step.get("id", "")))
			"wait", "fade", "fx":
				total += float(step.get("time", 0.5))
			"scene":
				total += float(step.get("fade", 0.0))
			"reach":
				if step.get("wait", true) and CutsceneReach.problem(step).is_empty():
					total += float(step.get("time", CutsceneReach.DEFAULT_TIME))
			"prop":
				total += float(step.get("time", 0.0)) if step.get("wait", true) else 0.0
			"prop_move":
				if step.get("wait", true) and CutscenePropAction.problem(step).is_empty():
					total += float(step.get("time", CutscenePropAction.DEFAULT_TIME))
			"world_action":
				# Includes the longest permitted approach and the fixture's feed wait.
				var spec := WorldPropAction.definition(str(step.get("id", "")))
				if not spec.is_empty():
					total += 6.0 if spec.get("kind") == "insert" else 7.0
			"move", "camera":
				if bool(step.get("wait", false)):
					total += float(step.get("time", 1.0))
	return maxf(longest, total)


static func _check_say(where: String, step: Dictionary, speakers: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if not speakers.has(str(step.get("speaker", ""))):
		problems.append("%s 的講者「%s」未定義" % [where, step.get("speaker", "")])
	var text := str(step.get("text", ""))
	if text.is_empty():
		problems.append("%s 的台詞沒有文字" % where)
	elif text.length() > MAX_SAY_LENGTH:
		problems.append("%s 的台詞 %d 字，超過 %d 字" % [where, text.length(), MAX_SAY_LENGTH])
	if step.has("style") and not STYLES.has(str(step["style"])):
		problems.append("%s 的說話風格「%s」不存在" % [where, step["style"]])
	return problems


## 演出的構圖檢查（新寫的過場要通過；舊的過場資料不強制）：演員的腳底在畫面上的位置不被對話框蓋住。
## 依序追蹤鏡頭（scene、camera 步驟的 pos／zoom）與每個演員最後的位置（actor、move），
## 腳底的畫面 y = 畫面中心 + (舞台 y − 鏡頭 y) × 縮放。每個演員只回報一次。
static func staging_problems(scene_id: String, scene: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var reported: Dictionary[String, bool] = {}
	var head_reported: Dictionary[String, bool] = {}
	var blocked_reported: Dictionary[String, bool] = {}
	for state in settled_states(scene):
		var cam: Vector2 = state["cam"]
		var zoom: float = state["zoom"]
		var index: int = state["index"]
		for actor: Dictionary in state["actors"]:
			var id: String = actor["id"]
			var feet: Vector2 = actor["feet"]
			# 鏡頭外的演員（切到另一個人的單人鏡頭時）看不到，腳與頭都不檢查。
			var on_screen_x := absf(feet.x - cam.x) * zoom <= STAGE_SIZE.x * 0.5
			if not on_screen_x:
				continue
			var screen_y := STAGE_SIZE.y * 0.5 + (feet.y - cam.y) * zoom
			if screen_y > FEET_MAX_SCREEN_Y and not reported.has(id):
				reported[id] = true
				problems.append("%s 第 %d 步：演員「%s」的腳底在畫面 y=%.0f，會被對話框蓋住（上限 %.0f）；把鏡頭中心往下移或降低縮放" % [scene_id, index, id, screen_y, FEET_MAX_SCREEN_Y])
			var tall: float = actor["tall"]
			var head_y := STAGE_SIZE.y * 0.5 + (feet.y - tall - cam.y) * zoom
			if tall > 0.0 and head_y < LETTERBOX_BAR + HEAD_MARGIN and not head_reported.has(id):
				head_reported[id] = true
				problems.append("%s 第 %d 步：演員「%s」的頭頂在畫面 y=%.0f，被上方黑邊切掉（黑邊到 %.0f）；把鏡頭拉遠或把鏡頭中心往上移" % [scene_id, index, id, head_y, LETTERBOX_BAR])
			var blocked := blocked_issue(state["stage"], actor)
			if not blocked.is_empty() and not blocked_reported.has(id):
				blocked_reported[id] = true
				problems.append("%s 第 %d 步：演員「%s」%s" % [scene_id, index, id, blocked])
	return problems


## 身體寬度約為站立身高的 0.3（側面，含手臂與頭髮的平均）；中線區間的容許是身寬的 20%（移開幾像素就好）。
const BODY_WIDTH_RATIO := 0.3
const CENTRE_CLEAR_RATIO := 0.2


## 姿勢要的橫向寬度（相對於站立身寬）：靠、坐、蹲的身體比站著寬。
const POSE_WIDTH := {"lean": 1.4, "sit": 1.5, "squat": 1.3, "half_squat": 1.2, "crouch": 1.3, "kneel": 1.3, "low_kneel": 1.4, "kneel_both": 1.4, "stoop": 1.2, "lie": 3.0, "lie_hurt": 3.0, "slump": 1.9}


## 停下來的演員有沒有落在舞台宣告的不能停留區間（blocked，NE-551，LAYER_ORDER.md §3.3）。回傳說明（空＝沒有）。
## 姿勢要的寬度大於它所在的可停留區間（兩段 body 區間之間的空隙）時，報「空間不夠就不要擺這個姿勢」。
static func blocked_issue(stage_id: StringName, actor: Dictionary) -> String:
	if not StageLibrary.exists(stage_id):
		return ""
	var blocked: Variant = StageLibrary.definition(stage_id).get("blocked", [])
	if not blocked is Array:
		return ""
	var feet: Vector2 = actor["feet"]
	var pose := str(actor.get("pose", "idle"))
	var width := float(actor.get("tall", 0.0)) * BODY_WIDTH_RATIO * float(POSE_WIDTH.get(pose, 1.0))
	if width <= 0.0:
		return ""
	var free_left := -INF
	var free_right := INF
	var hit := ""
	for entry: Variant in blocked:
		if not entry is Dictionary or not entry.get("x") is Array or (entry["x"] as Array).size() != 2:
			continue
		if entry.has("floor") and absf(feet.y - float(entry["floor"])) > 3.0:
			continue
		var x0 := float(entry["x"][0])
		var x1 := float(entry["x"][1])
		var reason := str(entry.get("reason", ""))
		if str(entry.get("keep_clear", "body")) == "centre":
			var gap := absf(feet.x - clampf(feet.x, x0, x1))
			if gap < width * CENTRE_CLEAR_RATIO and hit.is_empty():
				hit = "站在 x=%.0f，身體中線離不能停留的線 %.0f～%.0f 只有 %.1f（至少 %.1f）：%s" % [feet.x, x0, x1, gap, width * CENTRE_CLEAR_RATIO, reason]
			continue
		if x1 <= feet.x:
			free_left = maxf(free_left, x1)
		elif x0 >= feet.x:
			free_right = minf(free_right, x0)
		else:
			free_left = INF  # 腳就站在區間裡
		if feet.x + width * 0.5 > x0 and feet.x - width * 0.5 < x1 and hit.is_empty():
			hit = "站在 x=%.0f（姿勢「%s」身體約 %.0f～%.0f），碰到不能停留的區間 %.0f～%.0f：%s" % [feet.x, pose, feet.x - width * 0.5, feet.x + width * 0.5, x0, x1, reason]
	if free_right - free_left < width:
		var room := "沒有（腳就站在不能停留的區間裡）" if free_left > free_right else "只有 %.0f（x %.0f～%.0f）" % [free_right - free_left, free_left, free_right]
		return "擺姿勢「%s」要寬約 %.0f，這裡可停留的空間%s：空間不夠就不要擺這個姿勢，換位置或換姿勢" % [pose, width, room]
	return hit

## 觀眾會停下來看的每一步（台詞、等待、旁白、選項、標題，以及最後一步）當下的鏡頭與在場演員。
## 依序追蹤鏡頭（scene、camera 步驟的 pos／zoom）與每個演員的位置（actor、move）、身高與姿勢。
## 回傳 [{index, kind, step, cam, zoom, actors: [{id, feet, tall, facing, rig, scale}]}]；tall 是含縮放與姿勢的舞台身高，頭像剪影為 0；
## facing 是面向（1 右、-1 左，actor 的 facing、face 的 dir、move 往哪走）。
static func settled_states(scene: Dictionary) -> Array[Dictionary]:
	var states: Array[Dictionary] = []
	var steps: Variant = scene.get("steps", [])
	if typeof(steps) != TYPE_ARRAY:
		return states
	var cam := STAGE_SIZE * 0.5
	var zoom := 1.0
	var feet: Dictionary[String, Vector2] = {}
	# 每個演員站立時的身高（舞台像素，已乘縮放）與目前的姿勢；沒有骨架的演員（頭像剪影）不檢查頭頂。
	var heights: Dictionary[String, float] = {}
	var poses: Dictionary[String, String] = {}
	var facings: Dictionary[String, int] = {}
	var rigs: Dictionary[String, String] = {}
	var scales: Dictionary[String, float] = {}
	var stage_floor := NAN
	var stage_now := StringName()
	var art := TextBoxPlacement.DEFAULT_ART
	var index := 0
	for step: Variant in steps:
		index += 1
		if typeof(step) != TYPE_DICTIONARY:
			continue
		var kind := str((step as Dictionary).get("do", ""))
		match kind:
			"scene", "camera":
				if kind == "scene":
					# 舞台不存在的錯誤由 _check_stage 回報；這裡只在讀得到時取地面線，不重複記錄。
					var stage_id := StringName(str(step.get("id", "")))
					stage_now = stage_id
					stage_floor = float(StageLibrary.definition(stage_id).get("floor", NAN)) if StageLibrary.exists(stage_id) else NAN
					art = TextBoxPlacement.stage_art(StageLibrary.definition(stage_id)) if StageLibrary.exists(stage_id) else TextBoxPlacement.DEFAULT_ART
					# 換舞台（同一段裡切鏡）時播放器會清掉所有演員（CutscenePlayer._do_scene），這裡跟著重新追蹤。
					feet.clear()
					heights.clear()
					poses.clear()
					# 沒寫鏡頭時播放器用舞台設定的預設鏡頭（StageLibrary 的 camera）。
					if StageLibrary.exists(stage_id):
						var stage_cam: Dictionary = StageLibrary.definition(stage_id).get("camera", {})
						cam = StageLayers.vec2_of(stage_cam.get("pos"), STAGE_SIZE * 0.5)
						zoom = float(stage_cam.get("zoom", 1.0))
				if (step as Dictionary).has("pos"):
					cam = StageLayers.vec2_of(step["pos"])
				if (step as Dictionary).has("zoom"):
					zoom = float(step["zoom"])
			"actor":
				var actor_id := str(step.get("id", ""))
				feet[actor_id] = StageLayers.vec2_of(step.get("pos"))
				# 只有真的有骨架外觀的演員量得到身高；頭像剪影與不存在的外觀當成 0（不檢查頭頂）。
				var rig_kind := str(step.get("kind", ""))
				var has_rig := not rig_kind.is_empty() and FileAccess.file_exists(RigLibrary.CHARACTER_PATH % rig_kind)
				heights[actor_id] = RigLibrary.standing_height(rig_kind) * float(step.get("scale", 2.0)) if has_rig else 0.0
				poses[actor_id] = str(step.get("pose", "idle"))
				facings[actor_id] = 1 if int(step.get("facing", 1)) >= 0 else -1
				rigs[actor_id] = rig_kind
				scales[actor_id] = float(step.get("scale", 2.0))
			"face":
				if feet.has(str(step.get("id", ""))):
					facings[str(step["id"])] = 1 if int(step.get("dir", 1)) >= 0 else -1
			"move":
				if feet.has(str(step.get("id", ""))):
					var target := StageLayers.vec2_of(step.get("to"))
					if absf(target.x - feet[str(step["id"])].x) > 0.5:
						facings[str(step["id"])] = 1 if target.x > feet[str(step["id"])].x else -1
					feet[str(step["id"])] = target
					poses[str(step["id"])] = str(step.get("then", step.get("pose", poses.get(str(step["id"]), "idle"))))
			"pose":
				var posed := str(step.get("id", ""))
				if feet.has(posed):
					# 從坐姿站起來時，演員會落回舞台的地面線（見 CutsceneActor.set_pose）。
					if poses.get(posed, "idle") == "sit" and str(step.get("pose", "idle")) != "sit" and not is_nan(stage_floor):
						feet[posed].y = stage_floor
					poses[posed] = str(step.get("pose", "idle"))
			"remove":
				feet.erase(str(step.get("id", "")))
		# 鏡頭、站位與姿勢常常連著幾步一起換（先移鏡頭再站起來）：等到觀眾真的會停下來看的那一步
		# （台詞、等待、旁白、選項、標題）或場景結束才檢查，不在換到一半時誤報。
		if not SETTLED_STEPS.has(kind) and index < (steps as Array).size():
			continue
		var actors: Array[Dictionary] = []
		for id: String in feet:
			actors.append({"id": id, "feet": feet[id], "tall": float(heights.get(id, 0.0)) * float(POSE_HEIGHT.get(poses.get(id, "idle"), 1.0)),
					"facing": facings.get(id, 1), "rig": rigs.get(id, ""), "scale": scales.get(id, 2.0), "pose": poses.get(id, "idle")})
		states.append({"index": index, "kind": kind, "step": step, "cam": cam, "zoom": zoom, "actors": actors, "art": art, "stage": stage_now})
	return states


## 說話時背對在場所有人的台詞（NE-503）：走位之後忘了轉回來，兩個人就背對背講話。
## 只看畫面裡的人，和講者幾乎同一個位置（8 像素內）的不算；故意背對的登記在 TURNED_AWAY_PATH。
const TURNED_AWAY_PATH := "res://data/staging/turned_away_lines.json"


static func turned_away_lines(scene_id: String, scene: Dictionary, allowed: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var speaker_of: Dictionary[String, String] = {}
	for step: Variant in scene.get("steps", []):
		if step is Dictionary and step.get("do") == "actor":
			speaker_of[str(step.get("id", ""))] = str(step.get("speaker", ""))
	for state in settled_states(scene):
		if state["kind"] != "say":
			continue
		var line := str(state["step"].get("text", ""))
		var half_width := STAGE_SIZE.x * 0.5 / float(state["zoom"])
		var visible: Array = (state["actors"] as Array).filter(func(actor: Dictionary) -> bool: return absf(actor["feet"].x - state["cam"].x) <= half_width)
		var talker: Array = visible.filter(func(actor: Dictionary) -> bool: return speaker_of.get(actor["id"], "") == str(state["step"].get("speaker", "")))
		if talker.is_empty() or visible.size() < 2 or allowed.keys().any(func(opening: String) -> bool: return line.begins_with(opening)):
			continue
		var from: float = talker[0]["feet"].x
		var facing: int = talker[0]["facing"]
		if visible.all(func(actor: Dictionary) -> bool: return actor["id"] == talker[0]["id"] or (actor["feet"].x - from) * facing < -8.0):
			problems.append("%s 第 %d 步：「%s」說「%s」時背對在場的人；先用 face 轉過去，故意的登記在 %s" % [scene_id, state["index"], talker[0]["id"], line.left(16), TURNED_AWAY_PATH.get_file()])
	return problems


## 過場的文字框不蓋住講者（NE-492）：每一句台詞的對話框、每一個選擇框，都要有一個不蓋住在場演員臉與上半身的位置，
## 或鏡頭讓位後有。legacy = true 時改量舊的固定位置（對話框在下、選擇框在右上），用來算修前蓋住幾句。
static func text_box_problems(scene_id: String, scene: Dictionary, legacy := false) -> PackedStringArray:
	var problems := PackedStringArray()
	var safe := Rect2(0.0, LETTERBOX_BAR, STAGE_SIZE.x, STAGE_SIZE.y - LETTERBOX_BAR * 2.0)
	for state in settled_states(scene):
		var kind: String = state["kind"]
		var candidates: Array[Rect2] = []
		if kind == "say":
			candidates = TextBoxPlacement.dialogue_candidates(safe, Vector2(STAGE_SIZE.x - CutsceneDialogue.SIDE_MARGIN * 2.0, CutsceneDialogue.BOX_RECT.size.y),
					CutsceneDialogue.SIDE_MARGIN, CutsceneDialogue.SAFE_BOTTOM_GAP, CutsceneDialogue.TOP_GAP)
		elif kind == "choice":
			candidates = TextBoxPlacement.choice_candidate_set(safe, estimate_choice_size(state["step"], safe), CutsceneChoicePanel.INSET, CutsceneDialogue.SAFE_BOTTOM_GAP, CutsceneChoicePanel.PANEL_PADDING.y)
		else:
			continue
		if kind == "say" and state["step"].get("closer", false):
			problems.append_array(_closer_problems(scene_id, scene, state, candidates, safe))
			continue
		var protected := TextBoxPlacement.protected_rects(state["actors"], state["cam"], state["zoom"], STAGE_SIZE)
		var blocked := false
		if legacy:
			blocked = TextBoxPlacement.first_free([candidates[0]], protected, safe) < 0
		else:
			blocked = TextBoxPlacement.first_free(candidates, protected, safe) < 0 \
					and not TextBoxPlacement.make_room(state["actors"], state["cam"], state["zoom"], STAGE_SIZE, safe, candidates, state["art"])["ok"]
		if blocked:
			problems.append("%s 第 %d 步（%s）：%s蓋住在場演員的臉或上半身" % [scene_id, state["index"], kind, "對話框" if kind == "say" else "選擇框"])
	return problems


## 鏡頭靠近的那一句（ST-93）：說話的人要在舞台上，靠近後頭沒被黑邊切到、對話框也沒蓋住人。
static func _closer_problems(scene_id: String, scene: Dictionary, state: Dictionary, candidates: Array[Rect2], safe: Rect2) -> PackedStringArray:
	var where := "%s 第 %d 步（closer）" % [scene_id, state["index"]]
	var speaker := str(state["step"].get("speaker", ""))
	var ids: Array = scene["steps"].filter(func(step: Dictionary) -> bool: return step.get("do") == "actor" and speaker in [step.get("speaker"), step.get("id")]).map(func(step: Dictionary) -> String: return step["id"])
	var found: Array = (state["actors"] as Array).filter(func(actor: Dictionary) -> bool: return actor["id"] in ids and actor["tall"] > 0.0)
	if found.is_empty():
		return PackedStringArray(["%s：鏡頭要靠近「%s」，但是舞台上沒有這個人" % [where, speaker]])
	var near := TextBoxPlacement.closer(found[0], state["cam"], state["zoom"], STAGE_SIZE, state["art"])
	var problems := PackedStringArray()
	var head: float = STAGE_SIZE.y * 0.5 + (found[0]["feet"].y - found[0]["tall"] - near["cam"].y) * float(near["zoom"])
	if head < LETTERBOX_BAR + HEAD_MARGIN:
		problems.append("%s：靠近後「%s」的頭在畫面 y=%.0f，被上方黑邊切掉" % [where, speaker, head])
	if TextBoxPlacement.first_free(candidates, TextBoxPlacement.protected_rects(state["actors"], near["cam"], near["zoom"], STAGE_SIZE), safe) < 0:
		problems.append("%s：靠近後對話框蓋住在場演員的臉或上半身" % where)
	return problems


## 選擇框多大（靜態檢查用）：照面板的寬度規則，用真正的字型與字級量題目、選項與說明換行後的高度。
static func estimate_choice_size(step: Dictionary, safe: Rect2) -> Vector2:
	var width := floorf(minf(maxf(1.0, safe.size.x - CutsceneChoicePanel.INSET * 2.0), clampf(safe.size.x * 0.48, CutsceneChoicePanel.MIN_WIDTH, CutsceneChoicePanel.MAX_WIDTH)))
	var inner := width - CutsceneChoicePanel.PANEL_PADDING.x
	var font := UiKit.font()
	var height := CutsceneChoicePanel.PANEL_PADDING.y
	height += _text_height(UiStyle.strong_font(), str(step.get("text", "")), inner, UiKit.role_size(&"heading")) + 11.0
	var options: Variant = step.get("options", [])
	var note := 0.0
	if options is Array:
		for option: Variant in options:
			if not option is Dictionary:
				continue
			height += maxf(22.0, _text_height(font, str(option.get("text", "")), inner - 28.0, UiKit.role_size(&"body")) + 8.0) + 3.0
			note = maxf(note, _text_height(font, str(option.get("explanation", "")), inner, UiKit.role_size(&"body")))
	height += CutsceneChoicePanel.GAP + note + 4.0 + font.get_height(UiKit.role_size(&"caption"))
	return Vector2(width, ceilf(height))


static func _text_height(font: Font, text: String, width: float, size: int) -> float:
	if text.is_empty():
		return 0.0
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, width), size, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND).y


static func _check_stage(where: String, id: StringName) -> PackedStringArray:
	if not StageLibrary.exists(id):
		return PackedStringArray(["%s 的場景「%s」不存在（%s）" % [where, id, StageLibrary.path_of(id)]])
	return StageLibrary.validate(id)


static func _check_breath(where: String, step: Dictionary) -> PackedStringArray:
	var style := str(step.get("breath", ""))
	if style.is_empty() or BodyMotion.breath_styles().has(style):
		return []
	return ["%s 的呼吸「%s」不存在（可用：%s）" % [where, style, ", ".join(BodyMotion.breath_styles())]]


static func _check_step(where: String, kind: String, step: Dictionary, defined: Dictionary[String, bool]) -> PackedStringArray:
	var problems := PackedStringArray()
	match kind:
		"prop_hold":
			if not defined.has(str(step.get("actor", ""))):
				problems.append("%s references an actor that has not been defined: %s" % [where, step.get("actor", "")])
		"actor":
			var id := str(step.get("id", ""))
			defined[id] = true
			var skin := str(step.get("kind", ""))
			var portrait := str(step.get("portrait", ""))
			if skin == "" and portrait == "":
				problems.append("%s 的角色「%s」沒有指定骨架外觀（kind）或頭像（portrait）" % [where, id])
			elif skin != "" and RigLibrary.character(skin).is_empty() and (portrait.is_empty() or not ResourceLoader.exists(portrait)):
				problems.append("%s 的角色外觀「%s」不存在，也沒有可用的頭像" % [where, skin])
			if step.has("pose") and not CutsceneActor.POSES.has(str(step["pose"])):
				problems.append("%s 的動作「%s」不存在" % [where, step["pose"]])
			problems.append_array(_check_breath(where, step))

			if step.has("backdrop") and not step["backdrop"] is bool:
				problems.append("%s 的 backdrop 必須是 true 或 false（遠處建物上的背景人物）" % where)
			if step.has("shade"):
				var shade: Variant = step["shade"]
				if typeof(shade) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(shade)) or float(shade) < 0.1 or float(shade) > 1.0:
					problems.append("%s 的 shade 必須是 0.1..1 的數字（遠景人物變暗的程度）" % where)
			if step.has("phase"):
				var phase: Variant = step["phase"]
				if typeof(phase) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(phase)) or float(phase) < 0.0 or float(phase) > CutsceneActor.MAX_PHASE:
					problems.append("%s 的 phase 必須是 0..%d 的數字（登場前待機動作先走幾秒）" % [where, int(CutsceneActor.MAX_PHASE)])
			if step.has("jacket_off_flag") and (not step["jacket_off_flag"] is String or not String(step["jacket_off_flag"]).is_valid_identifier()):
				problems.append("%s 的 jacket_off_flag 必須是一個旗標名稱" % where)
			if step.has("soles_lit") and not step["soles_lit"] is bool:
				problems.append("%s 的 soles_lit 必須是 true 或 false" % where)
			for key: String in ["fidget", "hands_still", "arms_down"]:
				if step.has(key) and typeof(step[key]) != TYPE_BOOL:
					problems.append("%s 的 %s 必須是 true 或 false" % [where, key])
			if step.has("seat_sag"):
				var sag: Variant = step["seat_sag"]
				if typeof(sag) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(sag)) or float(sag) < 0.0 or float(sag) > 0.9:
					problems.append("%s 的 seat_sag 必須是 0..0.9 的有限數字" % where)
			if step.has("layer"):
				_append_issue(problems, where, _layer_problem(step["layer"]))
		"pose", "move", "face", "remove", "reach", "gesture":
			var id := str(step.get("id", ""))
			if not defined.has(id):
				problems.append("%s 引用了尚未出現的角色「%s」" % [where, id])
			if kind == "gesture" and not NpcGesture.exists(StringName(str(step.get("name", "")))):
				problems.append("%s 的手勢「%s」不存在（art/rigs/npc_animations.json 的 gestures）" % [where, step.get("name", "")])
			if kind == "pose" and not CutsceneActor.POSES.has(str(step.get("pose", ""))):
				problems.append("%s 的動作「%s」不存在" % [where, step.get("pose", "")])
			if kind == "pose":
				problems.append_array(_check_breath(where, step))
			if kind == "move" and step.has("pose") and not CutsceneActor.POSES.has(str(step["pose"])):
				problems.append("%s 的動作「%s」不存在" % [where, step["pose"]])
			if kind == "remove":
				defined.erase(id)
		"fx":
			if not FX_KINDS.has(str(step.get("kind", ""))):
				problems.append("%s 的特效「%s」不存在" % [where, step.get("kind", "")])
			for key: String in ["sound", "near"]:
				if step.has(key) and not Sfx.has_sound(StringName(str(step[key]))):
					problems.append("%s 的音效「%s」未定義" % [where, step[key]])
		"sfx":
			if not Sfx.has_sound(StringName(str(step.get("id", "")))):
				problems.append("%s 的音效「%s」未定義" % [where, step.get("id", "")])
		"transition":
			if Transition.kind_from_name(str(step.get("kind", ""))) < 0:
				problems.append("%s 的轉場「%s」不存在" % [where, step.get("kind", "")])
		"film":
			if Film.read(str(step.get("id", ""))).is_empty():
				problems.append("%s 的動畫「%s」不存在" % [where, step.get("id", "")])
		"play":
			if not defined.has(str(step.get("id", ""))):
				problems.append("%s 引用了尚未出現的角色「%s」" % [where, step.get("id", "")])
			_append_issue(problems, where, CutscenePlayable.problem(step))
			if not step.get("steps", []) is Array or not (step.get("steps", []) as Array).all(func(line: Variant) -> bool: return line is Dictionary and line.get("do") == "say"):
				problems.append("%s 的 steps 只能放台詞（say）" % where)
		"part":
			if not step.get("done") is String or not String(step["done"]).is_valid_identifier():
				problems.append("%s 的 done 必須是一個旗標名稱" % where)
		"narrate":
			var lines: Variant = step.get("lines", [])
			if typeof(lines) != TYPE_ARRAY or (lines as Array).is_empty() or (lines as Array).size() > 3:
				problems.append("%s 的旁白要有 1 到 3 行" % where)
			if step.has("at") and not _is_text_box(step["at"]):
				problems.append("%s 的 at 要填三個落在畫面內的數字（左上角位置與最大寬度）" % where)
	return problems


static func _is_text_box(value: Variant) -> bool:
	if not value is Array or (value as Array).size() != 3 or (value as Array).any(func(n: Variant) -> bool: return not (n is float or n is int)):
		return false
	return value[0] >= 0.0 and value[1] >= 0.0 and value[2] > 0.0 and value[0] + value[2] <= STAGE_SIZE.x and value[1] < STAGE_SIZE.y


static func _expanded_steps(raw: Array) -> Array:
	var result: Array = []
	for step: Variant in raw:
		result.append(step)
		if not step is Dictionary:
			continue
		if step.get("do") == "choice":
			var options: Variant = step.get("options", [])
			if options is Array:
				for option: Variant in options:
					if option is Dictionary and option.get("steps") is Array:
						result.append_array(_expanded_steps(option.steps))
		elif step.get("do") == "part":
			if step.get("steps") is Array:
				result.append_array(_expanded_steps(step["steps"]))
		elif step.get("do") == "play":
			if step.get("steps") is Array:
				for line: Variant in step["steps"]:   # 走一段才說一句：中間玩家在走，不是連續對白
					result.append(line)
					result.append({"do": "wait", "time": PLAY_WALK})
		elif step.get("do") == "branch":
			for key in ["steps", "else_steps"]:
				if step.get(key) is Array:
					result.append_array(_expanded_steps(step[key]))
	return result
