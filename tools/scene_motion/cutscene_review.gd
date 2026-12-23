extends Node
## 把過場照順序真的演一遍，量劇本看不出來的事，也可以在畫面有變化的每一句台詞各存一張小圖（ST-84）：
##   godot --headless --path . --fixed-fps 30 res://tools/scene_motion/cutscene_review.tscn -- --chapter=ch2_heron [--pick=last] [--scenes=a,b] [--from=0 --count=40]
##   加 --stills=<資料夾> 就存圖（要開視窗，經過 gpu_lock），檔名是「順序_場景_第幾步」。
## 印出來的每一行 REVIEW 是一件要人看的事：
##   crossed   走路的人和另一個人在同一條地板線上交換了左右
##   touching  走路停下來以後，兩個人站得比半個身體寬還近
##   furniture 走路穿過和演員同一層的家具
##   unseen    說話的人在場上，畫面卻拍不到他的頭
##   waiting   沒有台詞、沒有人動，連續超過 DEAD_AIR 秒
## 只有開發工具用，不進遊戲。

const DEAD_AIR := 2.5
const SAME_FLOOR := 8.0        ## 腳底差在這個範圍內算同一條地板線（舞台像素）
const BODY := 0.26             ## 站著的身體寬 ÷ 身高
const STANDING: Array[StringName] = [&"idle", &"walk", &"run", &"talk", &"stand"]
const MAX_SECONDS := 240.0

var _stills := ""
var _pick := 0
var _shot := 0
var _picture: SubViewport
var _last_look := ""


func _ready() -> void:
	CutscenePlayable.autopilot = true
	var chapter := ""
	var only := PackedStringArray()
	var from := 0
	var count := 100000
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--chapter": chapter = value
			"--scenes": only = value.split(",", false)
			"--from": from = int(value)
			"--count": count = int(value)
			"--pick": _pick = -1 if value == "last" else int(value)
			"--stills": _stills = value
	if not _stills.is_empty():
		DirAccess.make_dir_recursive_absolute(_stills)
		_make_picture()
	var file := "res://data/story/%s.json" % chapter
	var ids := PackedStringArray()
	if chapter.is_empty():
		ids = only
	else:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
		if not data is Dictionary:
			push_error("[cutscene_review] 讀不到 %s" % file)
			get_tree().quit(1)
			return
		for id: String in data["scenes"]:
			if str(data["scenes"][id].get("mode", "")) == "animated" and (only.is_empty() or only.has(id)):
				ids.append(id)
	_shot = from * 100
	for i in range(from, mini(ids.size(), from + count)):
		_shot = maxi(_shot, i * 100)
		await _review(ids[i])
	print("REVIEW done %d scenes" % mini(ids.size() - from, count))
	get_tree().quit()


func _make_picture() -> void:
	var shader := Shader.new()
	shader.code = preload("res://tools/scene_motion/stage_record.gd").TO_SCREEN
	var rect := TextureRect.new()
	rect.material = ShaderMaterial.new()
	(rect.material as ShaderMaterial).shader = shader
	rect.texture = get_window().get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture = SubViewport.new()
	_picture.size = Vector2i(480, 270)
	rect.size = _picture.size
	_picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_picture.add_child(rect)
	add_child(_picture)


func _still(id: String, step: int, note := "") -> void:
	if _stills.is_empty():
		return
	for i in 2:
		await RenderingServer.frame_post_draw
	_picture.get_texture().get_image().save_jpg(_stills.path_join("%05d_%s_%03d%s.jpg" % [_shot, id, step, note]), 0.9)
	_shot += 1


func _report(kind: String, id: String, step: int, text: String) -> void:
	print("REVIEW %s %s#%d %s" % [kind, id, step, text])


func _review(id: String) -> void:
	if not Story.has_scene(StringName(id)):
		push_error("[cutscene_review] 沒有過場 %s" % id)
		return
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(StringName(id), Story._scenes[id])
	_last_look = ""
	var before: Dictionary[StringName, Vector2] = {}
	var told: Dictionary[String, bool] = {}
	var still := 0.0
	var clock := 0.0
	while clock < MAX_SECONDS:
		await get_tree().process_frame
		if not is_instance_valid(player) or not player.is_running():
			break
		var delta := get_process_delta_time()
		clock += delta
		if player.choice_active():
			player.choose(player._choice_options.size() - 1 if _pick < 0 else mini(_pick, player._choice_options.size() - 1))
			continue
		if player._pressing:
			player._advance_requested = true
		var now: Dictionary[StringName, Vector2] = {}
		for name: StringName in player._actors:
			var actor := player._actors[name] as CutsceneActor
			if is_instance_valid(actor) and actor.visible:
				now[name] = actor.position
		var crossing := _check_paths(id, player, before, now, told)
		var busy := player._dialogue.visible or player._center_text.modulate.a > 0.05 and not player._center_text.text.is_empty() \
				or player._playable != null or player._fade.color.a > 0.05 or _moving(player, before, now)
		still = 0.0 if busy else still + delta
		if still > DEAD_AIR and not told.has("waiting%d" % player._step_at):
			told["waiting%d" % player._step_at] = true
			_report("waiting", id, player._step_at, "超過 %.1f 秒沒有台詞也沒有動作" % DEAD_AIR)
		before = now
		if crossing:
			await _still(id, player._step_at, "_cross")
		if player._dialogue.visible and player._playable == null and not player._advance_requested:
			player._dialogue.complete()
			await get_tree().process_frame
			if not is_instance_valid(player) or not player.is_running():
				break
			_check_speaker(id, player)
			var look := _look(player)
			if look != _last_look:
				_last_look = look
				await _still(id, player._step_at)
			if is_instance_valid(player):
				player._advance_requested = true
	if clock >= MAX_SECONDS:
		_report("stuck", id, player._step_at if is_instance_valid(player) else -1, "演了 %.0f 秒還沒結束" % MAX_SECONDS)
	if is_instance_valid(player):
		if player.is_running():
			player.cancel()
		player.queue_free()
	await get_tree().process_frame


## 有沒有人或手上的東西在動（位置、手、道具）。
func _moving(player: CutscenePlayer, before: Dictionary[StringName, Vector2], now: Dictionary[StringName, Vector2]) -> bool:
	for name in now:
		var actor := player._actors[name] as CutsceneActor
		if not before.has(name) or before[name].distance_to(now[name]) > 0.05 or actor.turning() or actor.settling():
			return true
		for hand: StringName in [&"front", &"back"]:
			if actor.hand_targets_active() and not actor.hand_target_settled(hand):
				return true
	for tween in player._tweens:
		if tween.is_valid() and tween.is_running():
			return true
	return false


func _check_paths(id: String, player: CutscenePlayer, before: Dictionary[StringName, Vector2], now: Dictionary[StringName, Vector2], told: Dictionary[String, bool]) -> bool:
	var found := false
	var names := now.keys()
	for i in names.size():
		var a: StringName = names[i]
		var walker := player._actors[a] as CutsceneActor
		var a_moved := before.has(a) and absf(before[a].x - now[a].x) > 0.02
		if a_moved and walker.pose in [&"walk", &"run"]:
			_check_furniture(id, player, a, walker, told)
		for j in range(i + 1, names.size()):
			var b: StringName = names[j]
			var other := player._actors[b] as CutsceneActor
			if not before.has(a) or not before.has(b) or absf(now[a].y - now[b].y) > SAME_FLOOR:
				continue
			var gap := now[a].x - now[b].x
			var key := "%s-%s-%d" % [a, b, player._step_at]
			var b_moved := absf(before[b].x - now[b].x) > 0.02
			if (a_moved or b_moved) and signf(gap) != signf(before[a].x - before[b].x) and absf(gap) < 40.0 and not told.has("x" + key):
				told["x" + key] = true
				found = true
				_report("crossed", id, player._step_at, "%s 和 %s 在 x=%.0f 穿過彼此（腳底 y %.0f、%.0f）" % [a, b, now[a].x, now[a].y, now[b].y])
			var body := minf(walker.reading_height(), other.reading_height()) * BODY
			if player._dialogue.visible and walker.pose in STANDING and other.pose in STANDING and absf(gap) < body * 0.5 and not told.has("t%s-%s" % [a, b]):
				told["t%s-%s" % [a, b]] = true
				_report("touching", id, player._step_at, "%s 和 %s 只差 %.0f（身體寬約 %.0f）" % [a, b, absf(gap), body])
	return found


func _check_furniture(id: String, player: CutscenePlayer, name: StringName, actor: CutsceneActor, told: Dictionary[String, bool]) -> void:
	var stage := ""
	for i in mini(player._step_at, player._steps.size()):
		if str((player._steps[i] as Dictionary).get("do", "")) == "scene":
			stage = str((player._steps[i] as Dictionary).get("id", ""))
	if not StageLibrary.exists(StringName(stage)):
		return
	for item: Variant in StageLibrary.definition(StringName(stage)).get("furniture", []):
		if not item is Dictionary or str(item.get("plane", "")) != "actor" or not item.get("rect") is Array:
			continue
		var rect: Array = item["rect"]
		var key := "f%s-%s" % [name, item.get("id", "")]
		if actor.position.x > float(rect[0]) and actor.position.x < float(rect[0]) + float(rect[2]) and not told.has(key):
			told[key] = true
			_report("furniture", id, player._step_at, "%s 走過 %s（x %.0f～%.0f）" % [name, item.get("id", ""), rect[0], float(rect[0]) + float(rect[2])])


func _check_speaker(id: String, player: CutscenePlayer) -> void:
	var step: Dictionary = player._steps[player._step_at - 1] if player._step_at > 0 and player._step_at <= player._steps.size() else {}
	var who := StringName(str(step.get("speaker", "")))
	for name: StringName in player._actors:
		var actor := player._actors[name] as CutsceneActor
		if not is_instance_valid(actor) or actor.speaker_id != who or actor.reading_height() <= 0.0:
			continue
		var head := player.to_screen(actor.position - Vector2(0.0, actor.reading_height() * 0.9))
		var safe := Story.framing.safe_rect()
		if not actor.visible or not safe.grow(-6.0).has_point(head):
			_report("unseen", id, player._step_at, "%s 在說話，頭在畫面 (%.0f, %.0f)，看得到的範圍是 %s" % [name, head.x, head.y, safe])


## 這一格和上一張圖比有沒有值得再拍一張的變化：換景、鏡頭、站位、朝向、姿勢，或中間做過動作。
func _look(player: CutscenePlayer) -> String:
	var parts := PackedStringArray()
	if player._stage_holder != null:
		parts.append("%s %.1f" % [player._stage_holder.position.snapped(Vector2(8, 8)), player._stage_holder.scale.x])
	for name: StringName in player._actors:
		var actor := player._actors[name] as CutsceneActor
		if is_instance_valid(actor):
			parts.append("%s %s %d %s" % [name, actor.position.snapped(Vector2(6, 6)), actor.facing, actor.pose])
	var acts := 0
	for i in mini(player._step_at, player._steps.size()):
		if str((player._steps[i] as Dictionary).get("do", "")) in ["reach", "prop_hold", "prop_move", "prop_visible", "world_action", "fx"]:
			acts += 1
	parts.append(str(acts))
	return "|".join(parts)
