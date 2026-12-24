extends Node
## 遮擋檢查（NE-550）：實際畫出畫面，算每個角色有多少像素被別的東西蓋住、被誰蓋、蓋在身體哪一段，
## 依 data/staging/occlusion_rules.json 的門檻判斷「軀幹或頭被前景蓋住」「被細長的東西切成兩半」「腳被底座切掉」。
## 做法：每一拍畫三種畫面——原本的畫面（證據圖）、全部一起的識別色圖（每個像素最上面是誰）、每個角色單獨的識別色圖（身體在哪、是哪一段）。
## 量的時候把遊戲時間停住（Engine.time_scale = 0），三張圖是同一個姿勢。
##
## 用法（要有顯示環境，原生 Forward+；外面包 tools/comfyui/gpu_lock.py，同時只開一個 Godot 視窗）：
##   godot --path . res://tools/occlusion_probe.tscn -- --out=<絕對路徑資料夾> [--scenes=id,id|--chapter=ch3] [--images=flagged|none|all]
##   godot --path . res://tools/occlusion_probe.tscn -- --out=<資料夾> --levels=ch3_office_hall,ch2_market|all [--step=3]
## 輸出：<out>/occlusion.json（每一拍每個角色一筆）、<out>/summary.txt、有問題的拍子各一張原畫面與一張標示圖（洋紅＝被物件蓋住、青＝被角色蓋住）。
## 結束碼：有判為問題、又沒有在例外清單裡的拍子時回傳 1。

const IdPass := preload("res://tools/occlusion/id_pass.gd")
const Metrics := preload("res://tools/occlusion/metrics.gd")
const LevelSweep := preload("res://tools/occlusion/level_sweep.gd")
const RULES_PATH := "res://data/staging/occlusion_rules.json"
## 兩拍之間整個遊戲一起加快幾倍（Engine.time_scale），量之前回到 1 倍等姿勢換完。
## 不能只用 player.speed：它只加快劇本的等待，換姿勢照原速，人還沒跪下劇本就走了，量到的是遊戲裡不會出現的畫面（S13 第 120 步）。
const TRAVEL_SCALE := 6.0
const STEP_PATTERN := "第 (\\d+) 步（([a-z_]+)）"
const ACTOR_BASE := 200

var out_dir := ""
var images := "flagged"
var rules: Dictionary = {}
var records: Array[Dictionary] = []
## 量不到的位置（關卡裡主角站不住的地方），寫進摘要。
var skipped := PackedStringArray()
## 量測本身失敗（超過時限等）：記下來繼續，整輪結束碼非零。
var failures := PackedStringArray()
## 一段過場的時限（實際時間）。
const SCENE_LIMIT_MS := 240000
var _step_regex := RegEx.create_from_string(STEP_PATTERN)
## 整類允許（rules 的 allow）每一條用了幾次；full_run＝這一輪是全量（allow 的上限只在全量時檢查）。
var allow_used := {}
var full_run := false
## 只列出來給人看、不算問題的代碼（rules 的 advisory）：手上拿著東西時，工具分不出「拿著」和「被切斷」。
const ADVISORY := "只提醒，要看圖判斷"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var scenes := PackedStringArray()
	var chapter := ""
	var levels := PackedStringArray()
	var column_step := 3
	var fixtures := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--scenes="):
			scenes = arg.trim_prefix("--scenes=").split(",", false)
		elif arg.begins_with("--chapter="):
			chapter = arg.trim_prefix("--chapter=")
		elif arg.begins_with("--images="):
			images = arg.trim_prefix("--images=")
		elif arg.begins_with("--levels="):
			levels = arg.trim_prefix("--levels=").split(",", false)
		elif arg.begins_with("--fixture="):
			fixtures.append(arg.trim_prefix("--fixture="))
		elif arg.begins_with("--step="):
			column_step = maxi(1, int(arg.trim_prefix("--step=")))
	if out_dir.is_empty():
		push_error("occlusion_probe：要給 --out=<絕對路徑資料夾>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	rules = load_rules()
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)  # 不搶焦點：使用者打的字不會變成主角的操作
	seed(20261202)  # 同一份資料每次量到一樣的結果（另外要用 --fixed-fps 60 執行，run_occlusion.py 會帶）
	full_run = (scenes.is_empty() and chapter.is_empty() and levels.is_empty()) or levels.has("all")
	if not fixtures.is_empty():
		_run_fixtures.call_deferred(fixtures)
	elif not levels.is_empty():
		_run_levels.call_deferred(levels, column_step)
	else:
		_run_cutscenes.call_deferred(scenes, chapter)


## 門檻與例外；檔案壞掉時記錄並用程式裡的預設值（Metrics.judge 的預設）。
static func load_rules() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH)) if FileAccess.file_exists(RULES_PATH) else null
	if not parsed is Dictionary:
		push_error("occlusion_probe：讀不到 %s，改用預設門檻、沒有例外" % RULES_PATH)
		return {"exceptions": []}
	return parsed


## 依規則允許的遮擋（rules 的 allow：一類物件可以蓋住身體的哪幾種方式，例如近前景欄杆可以蓋腳）。
func allowed(issue: Dictionary) -> String:
	var allow: Array = rules.get("allow", [])
	for i in allow.size():
		var entry: Variant = allow[i]
		if entry is Dictionary and str(issue.get("occluder", "")).contains(str(entry.get("occluder", "<none>"))) \
				and (entry.get("codes", []) as Array).has(str(issue["code"])) and not str(entry.get("reason", "")).strip_edges().is_empty():
			return str(entry["reason"])
	return ""


## 例外要寫負責的票號（NE-、BG-、ST- 開頭）。
static func ticket_ok(ticket: Variant) -> bool:
	return RegEx.create_from_string("^(NE|BG|ST)-[0-9]+$").search(str(ticket)) != null


## 場景或關卡內容的指紋：改過就和例外記的不一樣，例外自動失效、要重新確認（NE-552）。
static func fingerprint_of(value: Variant) -> String:
	return JSON.stringify(value, "", true).sha1_text().substr(0, 12)


## 擺到兩端時才出現的問題併進同一筆（同一種錯、同一個物件只記一次）。
func merge_swung(record: Dictionary, swing: Dictionary) -> void:
	var seen := {}
	for issue: Dictionary in record["issues"]:
		seen["%s|%s" % [issue["code"], issue.get("occluder", "")]] = true
	for issue: Dictionary in swing["issues"]:
		var key := "%s|%s" % [issue["code"], issue.get("occluder", "")]
		if not seen.has(key):
			seen[key] = true
			issue["note"] = str(issue.get("note", "")) + "（擺動到最遠時）"
			(record["issues"] as Array).append(issue)


## 這一筆問題有沒有在例外清單裡（過場：scene＋actor＋layer，step 可省略；關卡：level＋actor＋occluder，x 範圍可省略）。
func excepted(record: Dictionary, issue: Dictionary) -> String:
	if (rules.get("advisory", []) as Array).has(str(issue["code"])):
		issue["advisory"] = true
		return ADVISORY
	var rule := allowed(issue)
	if not rule.is_empty():
		return rule
	for entry: Variant in rules.get("exceptions", []):
		if not entry is Dictionary:
			continue
		var e: Dictionary = entry
		if e.has("scene") and str(e["scene"]) != str(record.get("scene", "")):
			continue
		if e.has("level") and str(e["level"]) != str(record.get("level", "")):
			continue
		if e.has("step") and int(e["step"]) != int(record.get("step", -1)):
			continue
		if e.has("actor") and str(e["actor"]) != str(record.get("actor", "")):
			continue
		if e.has("code") and str(e["code"]) != str(issue["code"]):
			continue
		if e.has("layer") and int(e["layer"]) != int(issue.get("layer", -1)):
			continue
		if e.has("occluder") and not str(issue.get("occluder", "")).contains(str(e["occluder"])):
			continue
		if e.has("x") and (float(record.get("x", 0.0)) < float(e["x"][0]) or float(record.get("x", 0.0)) > float(e["x"][1])):
			continue
		var reason := str(e.get("reason", "")).strip_edges()
		if reason.is_empty() or not ticket_ok(e.get("ticket", "")):
			issue["exception_invalid"] = "例外要寫 reason 與負責的票號 ticket（NE-／BG-／ST-），這一筆不採用"
			continue
		if str(e.get("fingerprint", "")) != str(record.get("fingerprint", "")):
			issue["exception_expired"] = "例外已過期：%s 改過了，重新確認後把 fingerprint 改成 %s（%s）" % [record.get("scene", record.get("level", "")), record.get("fingerprint", ""), e.get("ticket", "")]
			continue
		return "%s（%s）" % [reason, e.get("ticket", "")]
	return ""


# ---------------------------------------------------------------------------
# 過場
# ---------------------------------------------------------------------------

func _scene_ids(scenes: PackedStringArray, chapter: String) -> PackedStringArray:
	var result := PackedStringArray()
	for id: String in Story.scene_ids():
		var scene: Variant = Story._scenes[id]
		if not scene is Dictionary or str(scene.get("mode", "")) != "animated" or bool(scene.get("overlay", false)):
			continue
		if not scenes.is_empty() and not scenes.has(id):
			continue
		if not chapter.is_empty() and not id.begins_with(chapter + "_"):
			continue
		var staged := false
		for step: Variant in scene.get("steps", []):
			if step is Dictionary and str(step.get("do", "")) == "scene" and StageLibrary.exists(StringName(str(step.get("id", "")))):
				staged = true
				break
		if staged:
			result.append(id)
	return result


func _run_cutscenes(scenes: PackedStringArray, chapter: String) -> void:
	Story.auto_skip = false
	var ids := _scene_ids(scenes, chapter)
	print("OCCLUSION cutscenes=%d" % ids.size())
	for id in ids:
		await _run_scene(id)
	_finish("cutscene")


## 固定的檢查畫面（負控制、回歸測試）：tools/occlusion/fixtures/<名稱>.json，格式同動畫過場。
func _run_fixtures(names: PackedStringArray) -> void:
	for name in names:
		var path := "res://tools/occlusion/fixtures/%s.json" % name
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not parsed is Dictionary:
			push_error("occlusion_probe：讀不到檢查畫面 %s" % path)
			continue
		# 重現舊版本的舞台：stage_override＝{id, file}，暫時換掉舞台庫裡那一份定義，跑完還原。
		var override: Dictionary = parsed.get("stage_override", {})
		var stage_id := StringName(str(override.get("id", "")))
		if not override.is_empty():
			var old_def: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(override.get("file", ""))))
			if old_def is Dictionary:
				StageLibrary._cache[stage_id] = old_def
			else:
				push_error("occlusion_probe：%s 的 stage_override 讀不到 %s" % [path, override.get("file", "")])
		await _run_scene(name, parsed)
		if not override.is_empty():
			StageLibrary._cache.erase(stage_id)
	_finish("fixture")


func _run_scene(id: String, scene: Dictionary = {}) -> void:
	var player := CutscenePlayer.new()
	Engine.time_scale = TRAVEL_SCALE
	add_child(player)
	player.play(StringName(id), scene if not scene.is_empty() else Story._scenes[id])
	var captured := {}
	var frames := 0
	var started := Time.get_ticks_msec()
	while is_instance_valid(player) and player.is_running() and frames < 20000:
		if Time.get_ticks_msec() - started > SCENE_LIMIT_MS:
			failures.append("%s 超過一段過場的時限 %d 秒，後面的步驟沒量" % [id, SCENE_LIMIT_MS / 1000])
			break
		await get_tree().process_frame
		frames += 1
		if not is_instance_valid(player):
			break
		var found := _step_regex.search(player._current_where)
		if found == null:
			continue
		var index := int(found.get_string(1))
		var kind := found.get_string(2)
		if is_instance_valid(player._choice) and player._choice.visible:
			if not captured.has(index):
				captured[index] = true
				await _settle(player)
				if not is_instance_valid(player):
					break
				await _capture_beat(player, id, index, "choice")
			player.cancel()
			break
		if kind != "say":
			# 每一步結束、畫面停下來時都量一次（移動、換姿勢、淡入之後），不只台詞；全黑的時候不算（NE-551）。
			if not captured.has(index):
				captured[index] = true
				await _settle(player)
				if not is_instance_valid(player) or not player.is_running():
					break
				var now := _step_regex.search(player._current_where)
				if now != null and now.get_string(2) != "say" and not _faded(player):
					var at := int(now.get_string(1))
					captured[at] = true
					await _capture_beat(player, id, at, now.get_string(2))
			continue
		if not player._dialogue.is_complete():
			player._dialogue.complete()
			continue
		if not captured.has(index):
			captured[index] = true
			await _settle(player)
			if not is_instance_valid(player):
				break
			await _capture_beat(player, id, index, kind)
		player._advance_requested = true
	if is_instance_valid(player):
		if player.is_running():
			player.cancel()
		player.queue_free()
	await get_tree().process_frame


## 等走位、鏡頭停下來（演員位置連續 4 格不變，最多 4 秒），再量。
func _settle(player: CutscenePlayer) -> void:
	Engine.time_scale = 1.0
	var still := 0
	var last := {}
	for i in 240:
		await get_tree().process_frame
		if not is_instance_valid(player):
			Engine.time_scale = TRAVEL_SCALE
			return  # 過場在等待途中播完、播放器已經釋放
		var now := {}
		for actor_id: StringName in player._actors:
			var actor := player._actors[actor_id]
			if is_instance_valid(actor):
				now[actor_id] = actor.global_position
				# 換姿勢（靠、坐、轉身）是骨頭在動、位置不動：骨頭也要停下來（呼吸這種慢動作在容許範圍內）。
				for bone: Node in actor.find_children("*", "Bone2D", true, false):
					now[bone.get_instance_id()] = (bone as Node2D).global_position
		now[&"__cam"] = Vector3(player.cam_pos.x, player.cam_pos.y, player.cam_zoom)
		if player._fade != null:
			now[&"__fade"] = snappedf(player._fade.color.a if player._fade.visible else 0.0, 0.01)
		still = still + 1 if _same_pose(now, last) and _postures_done(player) else 0
		last = now
		if still >= 4:
			return



## 場上每個人的姿勢都換完了（看動畫器自己的進度，不猜要等幾格）。
static func _postures_done(player: CutscenePlayer) -> bool:
	for actor: CutsceneActor in player._actors.values():
		if not is_instance_valid(actor):
			continue
		if not _posture_done(actor):
			return false
	return true


static func _posture_done(actor: CutsceneActor) -> bool:
	return actor.rig == null or not actor.rig.animator is NpcAnimator or (actor.rig.animator as NpcAnimator).posture_progress() >= 1.0


## 黑幕（淡出、黑場）蓋住畫面的時候不量。
static func _faded(player: CutscenePlayer) -> bool:
	return player._fade != null and player._fade.visible and player._fade.color.a > 0.85


func _same_pose(now: Dictionary, last: Dictionary) -> bool:
	if now.size() != last.size():
		return false
	for key: Variant in now:
		if not last.has(key):
			return false
		var a: Variant = now[key]
		var b: Variant = last[key]
		if a is Vector2 and (a as Vector2).distance_to(b) > 0.3:
			return false
		if not a is Vector2 and a != b:
			return false
	return true


func _capture_beat(player: CutscenePlayer, scene_id: String, index: int, kind: String) -> void:
	var stage := player._stage
	if stage == null:
		return
	var actors: Array[CutsceneActor] = []
	for actor_id: StringName in player._actors:
		var actor := player._actors[actor_id]
		if is_instance_valid(actor) and actor.visible and actor.rig != null:
			actors.append(actor)
	if actors.is_empty():
		return
	Engine.time_scale = 0.0
	var viewport := get_viewport()
	if OS.get_cmdline_user_args().has("--overlay"):
		# 開發用深度疊圖的截圖（NE-553 驗收用）：開著疊圖存一張，再關掉繼續量。
		var overlay: Node = (load("res://tools/occlusion/depth_overlay.gd") as GDScript).new()
		get_tree().root.add_child(overlay)
		(await IdPass.frame(viewport)).save_png(out_dir.path_join("%s-s%02d-overlay.png" % [scene_id, index]))
		overlay.free()
	var frame := await IdPass.frame(viewport)
	var pass_ := IdPass.new()
	player._dialogue.modulate.a = 0.0  # 量到一半下一句台詞可能跳出來（show_line 會自己顯示），不能蓋掉演員
	# 只留舞台：對話、黑邊、淡入淡出、其他畫布層都藏起來。
	for child in player._root.get_children():
		if child != player._stage_holder:
			pass_.hide(child as CanvasItem)
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer != player and (layer as CanvasLayer).visible:
			pass_.hide_layer(layer as CanvasLayer)
	# 舞台的環境光（CanvasModulate）、天空閃光會改掉識別色。
	for child in stage.get_children():
		if child is CanvasItem and child != stage.back and child != stage.actors and child != stage.front:
			pass_.hide(child as CanvasItem)
	var layers := _stage_layers(stage)
	var walk_keys := {}
	for i in layers.size():
		pass_.mark(layers[i], i + 1, false)
		if layers[i].has_meta(&"actor_slot"):
			walk_keys[IdPass.layer_key(i)] = str(layers[i].get_meta(&"prop_id", ""))
	for i in actors.size():
		pass_.mark(actors[i], ACTOR_BASE + i, true)
	var ids := await IdPass.render(viewport)
	var swung := await LevelSweep._swung(pass_, viewport)
	# 罩住檢查：只畫舞台前景（depth front），不透明度門檻降低，玻璃淡色也算。
	var hidden_for_veil: Array[CanvasItem] = []
	for node: CanvasItem in actors + layers:
		if node.visible and not stage.front.is_ancestor_of(node):
			hidden_for_veil.append(node)
			node.visible = false
	pass_.set_cut(IdPass.VEIL_CUT)
	var veil := await IdPass.render(viewport)
	pass_.set_cut(IdPass.CUT)
	for node in hidden_for_veil:
		node.visible = true
	var safe := Story.framing.safe_rect()
	var view := viewport.get_visible_rect().size
	var sx := float(ids.get_width()) / view.x
	var sy := float(ids.get_height()) / view.y
	var bounds := Rect2i(Vector2i(int(safe.position.x * sx), int(safe.position.y * sy)), Vector2i(int(safe.size.x * sx), int(safe.size.y * sy)))
	var flagged := false
	var marked: Image = null
	var beat: Array[Dictionary] = []
	for i in actors.size():
		for j in actors.size():
			actors[j].visible = i == j
		for layer in layers:
			layer.visible = false
		var solo := await IdPass.render(viewport)
		for layer in layers:
			layer.visible = true
		var rect := _actor_rect(actors[i], viewport).intersection(bounds)
		if OS.get_cmdline_user_args().has("--dump"):
			ids.save_png(out_dir.path_join("%s-s%02d-ids.png" % [scene_id, index]))
			solo.save_png(out_dir.path_join("%s-s%02d-solo%d.png" % [scene_id, index, i]))
			print("dump rect=%s bounds=%s px=%s" % [rect, bounds, solo.get_pixelv(rect.get_center()) if rect.has_area() else null])
		if rect.size.x <= 0 or rect.size.y <= 0:
			continue
		var result := Metrics.measure(solo, ids, rect, ACTOR_BASE + i)
		result["veil"] = Metrics.measure(solo, veil, rect, ACTOR_BASE + i)
		result["seam"] = Metrics.judge_seam(ids, result, rules)
		result["seam"].append_array(Metrics.judge_limbs(solo, ids, result, ACTOR_BASE + i, rules))
		var record := _cutscene_record(player, scene_id, index, kind, actors[i], actors, layers, result)
		for extreme_ids: Image in swung:
			var swing_result := Metrics.measure(solo, extreme_ids, rect, ACTOR_BASE + i)
			swing_result["veil"] = result["veil"]
			merge_swung(record, _cutscene_record(player, scene_id, index, kind, actors[i], actors, layers, swing_result))
		for issue in _furniture_issues(stage, actors[i], solo, ids, ACTOR_BASE + i, result, walk_keys) + _contact_issues(player, index, actors[i], solo, ids, ACTOR_BASE + i, rect, layers):
			var reason := excepted(record, issue)
			if not reason.is_empty():
				issue["excepted"] = reason
			(record["issues"] as Array).append(issue)
		beat.append(record)
		if not (record["issues"] as Array).is_empty() or images == "all":
			if marked == null:
				marked = frame.duplicate()
			Metrics.highlight(solo, ids, rect, ACTOR_BASE + i, marked)
		for issue: Dictionary in record["issues"]:
			flagged = flagged or not issue.has("excepted")
	for actor in actors:
		actor.visible = true
	pass_.restore()
	player._dialogue.modulate.a = 1.0
	Engine.time_scale = TRAVEL_SCALE
	var name := "%s-s%02d" % [scene_id, index]
	for record in beat:
		record["image"] = name
		records.append(record)
	if images == "all" or (images == "flagged" and marked != null and _has_issue(beat)):
		frame.save_png(out_dir.path_join(name + ".png"))
		marked.save_png(out_dir.path_join(name + "-mask.png"))
	print("%s %s step %d actors=%d%s" % ["FLAG" if flagged else "ok  ", scene_id, index, actors.size(), "" if not flagged else " " + _issue_text(beat)])


func _has_issue(beat: Array[Dictionary]) -> bool:
	for record in beat:
		if not (record["issues"] as Array).is_empty():
			return true
	return false


func _issue_text(beat: Array[Dictionary]) -> String:
	var parts := PackedStringArray()
	for record in beat:
		for issue: Dictionary in record["issues"]:
			parts.append("%s:%s@%s" % [record["actor"], issue["code"], issue.get("occluder", "?")])
	return ", ".join(parts)


## 物件與角色的前後（第三類，NE-551）：舞台登記的家具（furniture 的 rect＝[x, 頂面 y, 寬, 高]，底邊＝它的基準線）
## 和角色的深度（站著＝腳底，坐著＝身下座位的底邊）比。兩個方向都算錯：
## covers_front：家具的基準線在角色前面，角色的腿腳卻畫在家具上面（家具畫在背景裡蓋不住人＝站進桌子、蓋住桌子前緣）；
## behind_covers：家具的基準線在角色後面，和角色同一條走線的家具圖層（actor_slot）卻蓋住了角色。
## 坐姿但身下沒有座位另報 no_seat（坐在半空中）。
func _furniture_issues(stage: StageLibrary.Stage, actor: CutsceneActor, solo: Image, ids: Image, actor_id: int, result: Dictionary, walk_keys: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var furniture: Variant = StageLibrary.definition(stage.stage_id).get("furniture", [])
	if not furniture is Array or int(result["total"]) < int(rules.get("min_visible_pixels", 400)):
		return issues
	var xf := get_viewport().get_final_transform() * stage.get_global_transform_with_canvas()
	var feet: Vector2 = xf * actor.position
	var region_total: PackedInt32Array = result["region_total"]
	var depth := actor.position.y
	var sitting := String(actor.pose).contains("sit")
	if sitting:
		# 坐著的人腳在前、臀在座位上：用髖骨的位置找座位；深度用座位的底邊。
		var hip := actor.find_child("hip", true, false) as Node2D
		var hips_x := stage.to_local(hip.global_position).x if hip != null else actor.position.x
		var seats := (furniture as Array).filter(func(e: Variant) -> bool: return e is Dictionary and str(e.get("kind", "")) == "seat")
		if seats.is_empty():
			return issues  # 沒登記座位（坐在檢查台、吧台椅上）：深度不明，交給資料層
		var seat_depth := NAN
		var slack := float(rules.get("seat_margin", 6.0))  # ponytail: 固定舞台像素，角色縮放差很多時改成依身高
		for seat: Dictionary in seats:
			var sr := StageLayers.rect_of(seat.get("rect"))
			if hips_x >= sr.position.x - slack and hips_x <= sr.end.x + slack:
				seat_depth = sr.end.y
		if is_nan(seat_depth):
			issues.append({"code": "no_seat", "value": snappedf(hips_x, 0.1), "occluder": "座位",
					"note": "坐姿但身下沒有座位：坐在半空中，常常也蓋住了桌子前緣"})
			return issues
		depth = seat_depth
	var furniture_ids := {}
	for entry: Variant in furniture:
		if entry is Dictionary:
			furniture_ids[str(entry.get("id", ""))] = true
	var tolerance := float(rules.get("order_tolerance", 2.0))
	var feet_covered := 0
	for key: int in result["occluders"]:
		if int(result["occluders"][key]["mark"]) != IdPass.ACTOR_MARK:
			feet_covered += int((result["occluders"][key]["region"] as PackedInt32Array)[IdPass.REGION_FEET])
	# 腳不在畫面裡（被切到畫面外）＝看不出深度，當成沒露出來。
	var feet_shown := 1.0 - float(feet_covered) / float(region_total[IdPass.REGION_FEET]) if region_total[IdPass.REGION_FEET] > 0 else 0.0
	var ratio := float(rules.get("furniture_legs_ratio", 0.2))
	for entry: Variant in furniture:
		if not entry is Dictionary or (rules.get("furniture_ignore_kinds", ["seat", "door", "wall", "window"]) as Array).has(str(entry.get("kind", ""))):
			continue
		var r := StageLayers.rect_of(entry.get("rect"))
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		var top_left: Vector2 = xf * r.position
		var bottom_right: Vector2 = xf * r.end
		var box := Rect2i(Vector2i(top_left), Vector2i(bottom_right - top_left))
		var margin := box.size.x * 0.1
		if feet.x < box.position.x + margin or feet.x > box.end.x - margin:
			continue
		var named := "家具 %s（%s，基準線 %.0f，角色深度 %.0f）" % [entry.get("id", "?"), entry.get("kind", "?"), r.end.y, depth]
		if r.end.y > depth + tolerance:
			var shown := Metrics.visible_in(solo, ids, box, actor_id)
			var legs := float(shown[IdPass.REGION_LEGS] + shown[IdPass.REGION_FEET]) / maxf(1.0, float(region_total[IdPass.REGION_LEGS] + region_total[IdPass.REGION_FEET]))
			if legs >= ratio:
				issues.append({"code": "covers_front", "value": snappedf(legs, 0.001), "occluder": named,
						"note": "家具在角色前面，角色的腿腳卻畫在家具上：站進家具裡，或蓋住了應該擋住他的家具"})
		elif r.end.y < depth - tolerance and not walk_keys.is_empty() and feet_shown >= 0.5:
			# 腳露在家具底邊之下（看得出人站在家具前面），家具圖層卻蓋住身體：前後矛盾。腳被家具擋住的（站在櫃台後面）看不出深度，不判。
			# 只算這件家具自己的圖層：蓋住他的可能是另一件登記過的家具（返店的桌子在櫃台的框裡），那一件由它自己的基準線判斷。
			var own := {}
			for key: int in walk_keys:
				if walk_keys[key] == str(entry.get("id", "")) or not furniture_ids.has(walk_keys[key]):
					own[key] = true
			var counts := Metrics.covered_in(solo, ids, box, actor_id, own)
			if counts.y > 0 and float(counts.x) / counts.y >= ratio:
				issues.append({"code": "behind_covers", "value": snappedf(float(counts.x) / counts.y, 0.001), "occluder": named,
						"note": "家具在角色後面，同一條走線的家具圖層卻蓋住了角色（actor_slot 排錯）"})
	return issues


## 該貼著承托面的部位離開了承托面（NE-551）：跪姿的膝蓋要碰到地面線，躺著的背、臀、腳跟要碰到床墊或地面。
## 承托面：步驟寫了 rests_on（舞台物件 id）就用那個物件在身體正下方最高的一列；沒寫就用演員自己的位置（腳底線）。
## 姿勢與部位見規則檔 pose_contacts；離開超過 contact_gap 世界像素算浮起來。
func _contact_issues(player: CutscenePlayer, index: int, actor: CutsceneActor, solo: Image, ids: Image, actor_id: int, rect: Rect2i, layers: Array[CanvasItem]) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var contacts: Dictionary = rules.get("pose_contacts", {})
	var part := str(contacts.get(String(actor.pose), ""))
	if part.is_empty() or not _posture_done(actor):  # 還在換姿勢：離地是對的
		return issues
	var regions := PackedInt32Array([IdPass.REGION_LEGS]) if part == "knee" else PackedInt32Array([IdPass.REGION_TORSO, IdPass.REGION_LEGS, IdPass.REGION_FEET])
	var low := Metrics.lowest(solo, rect, actor_id, regions)
	if low.z < 0:
		return issues
	var xf := get_viewport().get_final_transform() * player._stage.get_global_transform_with_canvas()
	var scale := xf.get_scale().y
	var support := _rests_on(player, index, _actor_id(player, actor))
	var contact_y := (xf * actor.position).y
	var against := "自己的地面線 y=%.0f" % actor.position.y
	if not support.is_empty():
		var key := -1
		for i in layers.size():
			if str(layers[i].get_meta(&"prop_id", "")) == support:
				key = IdPass.layer_key(i)
		var top := Metrics.top_of(ids, key, low.x, low.y, low.z + 1, int(12.0 * scale)) if key > 0 else -1
		if top < 0:
			issues.append({"code": "no_support", "value": 0.0, "occluder": "承托物 %s" % support,
					"note": "宣告躺在「%s」上，身體正下方 12 世界像素內卻找不到它" % support})
			return issues
		contact_y = top
		against = "承托物 %s 的上緣" % support
	var gap := (contact_y - float(low.z) - 1.0) / scale
	if gap > float(rules.get("contact_gap", 2.0)):
		issues.append({"code": "contact_gap", "value": snappedf(gap, 0.1), "occluder": against,
				"note": "%s 的%s離%s %.1f 世界像素，看起來浮在上面" % [actor.pose, "膝蓋" if part == "knee" else "身體下緣", against, gap]})
	return issues


func _actor_id(player: CutscenePlayer, actor: CutsceneActor) -> String:
	for id: StringName in player._actors:
		if player._actors[id] == actor:
			return String(id)
	return ""


## 到第 index 步為止，這個演員最後一次寫的 rests_on（換成沒寫的姿勢步驟就清掉）。
func _rests_on(player: CutscenePlayer, index: int, actor_id: String) -> String:
	var found := ""
	for i in mini(index, player._steps.size()):
		var step: Variant = player._steps[i]
		if step is Dictionary and str(step.get("id", "")) == actor_id and ["actor", "pose", "move"].has(str(step.get("do", ""))):
			if step.has("rests_on"):
				found = str(step["rests_on"])
			elif step.has("pose") or str(step.get("do", "")) == "actor":
				found = ""
	return found


## 舞台的每一個圖層節點（StageLayers 建立的，帶 &"kind"），依建立順序；夾在演員之間的家具也在內。
func _stage_layers(stage: StageLibrary.Stage) -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []
	for node: Node in stage.find_children("*", "", true, false):
		if node.has_meta(&"kind") and node is CanvasItem and (node as CanvasItem).is_visible_in_tree():
			result.append(node as CanvasItem)
	return result


## 角色在讀回影像上的範圍：零件外框換算成視窗像素，往外留 6 像素。
func _actor_rect(actor: Node2D, viewport: Viewport) -> Rect2i:
	var final := viewport.get_final_transform()
	var box := Rect2()
	var first := true
	for node: Node in actor.find_children("*", "", true, false):
		var rect := Rect2()
		if node is Sprite2D and (node as Sprite2D).texture != null:
			rect = (node as Sprite2D).get_rect()
		elif node is Polygon2D and (node as Polygon2D).polygon.size() > 2:
			var points := RigPartMesh.drawn_points(node as Polygon2D)
			rect = Rect2(points[0], Vector2.ZERO)
			for p in points:
				rect = rect.expand(p)
		else:
			continue
		var xf := final * (node as CanvasItem).get_global_transform_with_canvas()
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var p: Vector2 = xf * corner
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
	return Rect2i(box.grow(6.0)) if not first else Rect2i()


func _layer_name(stage: StageLibrary.Stage, node: CanvasItem) -> Dictionary:
	var index := int(node.get_meta(&"layer_index", 0))
	var def: Dictionary = {}
	var layers: Variant = StageLibrary.definition(stage.stage_id).get("layers", [])
	if layers is Array and index >= 1 and index <= (layers as Array).size():
		def = layers[index - 1]
	var depth := "actor_slot %d" % int(node.get_meta(&"actor_slot")) if node.has_meta(&"actor_slot") else str(node.get_meta(&"depth", "back"))
	var where := ""
	for key: String in ["id", "rect", "pos", "path"]:
		if def.has(key):
			where = "%s=%s" % [key, str(def[key]).get_file() if key == "path" else str(def[key])]
			break
	return {"layer": index, "kind": str(node.get_meta(&"kind", "")), "depth": depth, "name": "第 %d 層 %s %s %s" % [index, node.get_meta(&"kind", ""), depth, where]}


## 拿在手上的東西，包含固定在它身上的（水壺的蓋子跟著水壺）。
func _held(stage: StageLibrary.Stage, node: CanvasItem) -> bool:
	var id := str(node.get_meta(&"prop_id", ""))
	return not id.is_empty() and (stage.prop_held(id) or stage.prop_held(str(node.get_meta(&"parent_prop", ""))))


func _cutscene_record(player: CutscenePlayer, scene_id: String, index: int, kind: String, actor: CutsceneActor,
		actors: Array[CutsceneActor], layers: Array[CanvasItem], result: Dictionary) -> Dictionary:
	var region_total: PackedInt32Array = result["region_total"]
	var occluders: Array[Dictionary] = []
	for key: int in result["occluders"]:
		var entry: Dictionary = result["occluders"][key]
		var info := {"count": entry["count"], "region": Array(entry["region"] as PackedInt32Array)}
		if key == 0:
			info["name"] = "沒有登記的畫面"
		elif int(entry["mark"]) == IdPass.ACTOR_MARK:
			var other := actors[int(entry["id"]) - ACTOR_BASE] if int(entry["id"]) - ACTOR_BASE < actors.size() else null
			info["name"] = "演員 %s" % (other.actor_id if other != null else "?")
			info["actor"] = true
		else:
			info.merge(_layer_name(player._stage, layers[IdPass.layer_index(key)]))
		occluders.append(info)
	var record := {"mode": "cutscene", "scene": scene_id, "step": index, "kind": kind, "stage": String(player._stage.stage_id),
			"fingerprint": fingerprint_of(Story._scenes.get(scene_id, {})),
			"actor": String(actor.actor_id), "pos": [snappedf(actor.position.x, 0.5), snappedf(actor.position.y, 0.5)],
			"pose": String(actor.pose), "total": result["total"], "region_total": Array(region_total),
			"layer_ratio": snappedf(Metrics.layer_ratio(result), 0.001), "occluders": occluders, "issues": []}
	var walk := {}
	for i in layers.size():
		if layers[i].has_meta(&"actor_slot"):
			walk[IdPass.layer_key(i)] = true
	var found := Metrics.judge(result, rules, walk)
	found.append_array(Metrics.judge_veil(result["veil"], result, rules))
	found.append_array(result.get("seam", []))
	for issue in found:
		var key := int(issue["key"])
		var held := ""
		var layer := IdPass.layer_index(key)
		if layer >= 0:
			var named := _layer_name(player._stage, layers[layer])
			issue["layer"] = named["layer"]
			issue["occluder"] = named["name"]
			if _held(player._stage, layers[layer]) and str(issue["code"]) != "head":
				held = "拿在手上的東西屬於角色那一組（LAYER_ORDER.md §3.5）：可以擋在身體前面，擋到頭仍算問題"
		issue.erase("key")
		issue["value"] = snappedf(float(issue["value"]), 0.001)
		var reason := held if not held.is_empty() else excepted(record, issue)
		if not reason.is_empty():
			issue["excepted"] = reason
		(record["issues"] as Array).append(issue)
	return record


# ---------------------------------------------------------------------------
# 關卡
# ---------------------------------------------------------------------------

func _run_levels(levels: PackedStringArray, column_step: int) -> void:
	var sweep := LevelSweep.new(self)
	await sweep.run(levels, column_step)
	_finish("level")


# ---------------------------------------------------------------------------

func _finish(mode: String) -> void:
	var file := FileAccess.open(out_dir.path_join("occlusion-%s.json" % mode), FileAccess.WRITE)
	file.store_string(JSON.stringify(records, " "))
	file.close()
	var flagged := 0
	var flagged_units := {}
	for record in records:
		for issue: Dictionary in record["issues"]:
			if not issue.has("excepted"):
				flagged += 1
				flagged_units[_unit(record)] = true
				break
	var units := {}
	for record in records:
		units[_unit(record)] = true
	var summary := "OCCLUSION %s records=%d flagged_records=%d units=%d flagged_units=%d skipped=%d" % [mode, records.size(), flagged, units.size(), flagged_units.size(), skipped.size()]
	# 整類允許的筆數只准減少（NE-552）：全量時超過 max 就不通過。逐筆例外過期或缺票號也列出來。
	# 從最後的紀錄算，不在判斷時累加：擺動的兩端會重複判同一筆，邊判邊加會多算兩三倍。
	var allow_rules: Array = rules.get("allow", [])
	for record in records:
		for issue: Dictionary in record["issues"]:
			for i in allow_rules.size():
				if str(issue.get("excepted", "")) == str((allow_rules[i] as Dictionary).get("reason", "-")):
					allow_used[i] = int(allow_used.get(i, 0)) + 1
	var over := PackedStringArray()
	if full_run:
		var allow: Array = rules.get("allow", [])
		for i in allow.size():
			var cap: Variant = (allow[i] as Dictionary).get("max")
			if cap != null and int(allow_used.get(i, 0)) > int(cap):
				over.append("%s 用了 %d 筆，上限 %d" % [allow[i].get("occluder", "?"), int(allow_used.get(i, 0)), int(cap)])
	var expired := {}
	for record in records:
		for issue: Dictionary in record["issues"]:
			for key in ["exception_expired", "exception_invalid"]:
				if issue.has(key):
					expired[str(issue[key])] = true
	summary += " allow_used=%s" % [allow_used]
	for line in over:
		summary += "\nALLOW_OVER " + line
	for line: String in expired:
		summary += "\nEXCEPTION " + line
	for line in failures:
		summary += "\nFAILED " + line
	print(summary)
	var text := FileAccess.open(out_dir.path_join("summary-%s.txt" % mode), FileAccess.WRITE)
	text.store_string(summary + "\n")
	for line in skipped:
		text.store_line("SKIPPED " + line)
	text.close()
	get_tree().quit(1 if flagged > 0 or not over.is_empty() or not failures.is_empty() else 0)


static func _unit(record: Dictionary) -> String:
	if record.get("mode") == "cutscene":
		return "%s#%d" % [record["scene"], record["step"]]
	return "%s#%s" % [record.get("level", ""), record.get("spot", "")]
