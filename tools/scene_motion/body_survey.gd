extends Node
## 開發工具：把過場照正常的節奏從頭播到尾，逐格記下每個人身體的位置，也可以同時存連續畫面（NE-635）。
##   godot --headless --fixed-fps 60 --path . res://tools/scene_motion/body_survey.tscn -- --out=<資料夾> [--chapters=ch1_kasa,ch2_heron] [--scenes=a,b] [--part=0/3] [--pick=last]
##   --film=<資料夾> --every=6：每 6 格存一張小圖，檔名是「場景_格數」，和紀錄的格數相同（要開視窗，經過 gpu_lock）。--span=場景:從:到,…：只存這幾段，每格都存，大小同視窗。
## 每場一個 .bin（float32，一列一個人的一格，欄位見 COLUMNS）與一個 .json（演員、步驟）。
## 分析：python tools/scene_motion/body_survey.py <資料夾>。只有開發工具用，不進遊戲。

const READ_FRAMES := 45      ## 台詞講完再停多久
const LONGEST := 400.0       ## 一場最多播幾秒
const COLUMNS: PackedStringArray = ["frame", "step", "actor", "pose", "x", "y", "ground", "scale", "facing", "want_facing", "width", "gait", "walking",
	"posture", "talking", "reach_front", "reach_back", "breath", "seen", "fade", "sole_f", "sole_b", "heel_f", "toe_f", "heel_b", "toe_b"]
const BONES: Array[StringName] = [&"hip", &"chest", &"upper_chest", &"neck", &"head", &"arm_front_upper", &"arm_back_upper", &"arm_front_lower", &"arm_back_lower",
	&"hand_front", &"hand_back", &"leg_front_upper", &"leg_back_upper", &"leg_front_lower", &"leg_back_lower", &"foot_front", &"foot_back"]
const PICTURE := Vector2i(640, 360)

var _out := ""
var _film := ""
var _every := 6
var _spans: Dictionary[String, Array] = {}
var _pick := 0
var _player: CutscenePlayer
var _scene := ""
var _frame := 0
var _rows := PackedFloat32Array()
var _names: Array[StringName] = []
var _skins: Array[String] = []
var _poses: Array[StringName] = []
var _picture: SubViewport


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	CutscenePlayable.autopilot = true
	var only := PackedStringArray()
	var chapters := PackedStringArray()
	var part := Vector2i(0, 1)
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--out": _out = value
			"--film": _film = value
			"--every": _every = maxi(1, int(value))
			"--scenes": only = value.split(",", false)
			"--chapters": chapters = value.split(",", false)
			"--pick": _pick = -1 if value == "last" else int(value)
			"--part": part = Vector2i(int(value.get_slice("/", 0)), maxi(1, int(value.get_slice("/", 1))))
			"--flags":
				for flag in value.split(",", false):
					GameState.set_flag(StringName(flag))
			"--span":
				for span in value.split(",", false):
					var words := span.split(":")
					_spans.get_or_add(words[0], []).append(Vector2i(int(words[1]), int(words[2])))
	for folder in [_out, _film]:
		if not folder.is_empty() and DirAccess.make_dir_recursive_absolute(folder) != OK:
			push_error("[body_survey] 建不了資料夾 %s" % folder)
	if not _film.is_empty():
		_make_picture()
	var ids := _with_people(only, chapters)
	for i in ids.size():
		if i % part.y == part.x:
			await _play(ids[i])
	print("BODY_SURVEY_DONE")
	get_tree().quit()


func _with_people(only: PackedStringArray, chapters: PackedStringArray) -> PackedStringArray:
	var ids := PackedStringArray()
	for chapter in chapters:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/%s.json" % chapter))
		if not data is Dictionary:
			push_error("[body_survey] 讀不到章節 %s" % chapter)
			continue
		for id: String in data["scenes"]:
			var scene: Dictionary = data["scenes"][id]
			if str(scene.get("mode", "")) == "animated" and CutsceneChecker._expanded_steps(scene["steps"]).any(func(step: Variant) -> bool: return step is Dictionary and step.get("do") == "actor"):
				ids.append(id)
	return ids if only.is_empty() else (only if chapters.is_empty() else PackedStringArray(Array(ids).filter(func(id: String) -> bool: return only.has(id))))


func _make_picture() -> void:
	var shader := Shader.new()
	shader.code = preload("res://tools/scene_motion/stage_record.gd").TO_SCREEN
	var rect := TextureRect.new()
	rect.material = ShaderMaterial.new()
	(rect.material as ShaderMaterial).shader = shader
	rect.texture = get_window().get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture = SubViewport.new()
	_picture.size = PICTURE if _spans.is_empty() else get_window().size
	rect.size = _picture.size
	_picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_picture.add_child(rect)
	add_child(_picture)
	RenderingServer.frame_post_draw.connect(_save_picture)


func _save_picture() -> void:
	if not is_instance_valid(_player) or _scene.is_empty() or not _wants_picture():
		return
	_picture.get_texture().get_image().save_jpg(_film.path_join("%s_%05d.jpg" % [_scene, _frame]), 0.9)


func _wants_picture() -> bool:
	if _spans.is_empty():
		return _frame % _every == 0
	return _spans.get(_scene, []).any(func(span: Vector2i) -> bool: return _frame >= span.x and _frame <= span.y)


func _play(id: String) -> void:
	if not Story.has_scene(StringName(id)):
		push_error("[body_survey] 沒有過場 %s" % id)
		return
	_rows.clear()
	_names.clear()
	_skins.clear()
	_poses.clear()
	_frame = 0
	_scene = id
	var last_span := 0
	for span: Vector2i in _spans.get(id, []):
		last_span = maxi(last_span, span.y)
	var player := CutscenePlayer.new()
	add_child(player)
	player.play(StringName("survey_" + id), Story._scenes[id])
	_player = player
	var read := 0
	var most := 0
	for i in int(LONGEST * 60.0):
		await get_tree().process_frame
		if not is_instance_valid(player) or not player.is_running() or (last_span > 0 and _frame > last_span):
			break
		most = maxi(most, player.steps_run)
		if player.choice_active():
			player.choose(player._choice_options.size() - 1 if _pick < 0 else mini(_pick, player._choice_options.size() - 1))
			continue
		read = read + 1 if player._pressing or (player._dialogue.waits and player._dialogue.visible and player._dialogue.is_complete()) else 0
		if read >= READ_FRAMES:
			read = 0
			player._advance_requested = true
	_player = null
	if is_instance_valid(player):
		if player.is_running():
			if last_span == 0:
				push_error("[body_survey] %s 播了 %d 秒還沒結束" % [id, int(LONGEST)])
			player.cancel()
		player.queue_free()
	if not _out.is_empty():
		var file := FileAccess.open(_out.path_join(id + ".bin"), FileAccess.WRITE)
		file.store_buffer(_rows.to_byte_array())
		file.close()
		file = FileAccess.open(_out.path_join(id + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"columns": COLUMNS, "bones": BONES, "actors": _names, "skins": _skins, "poses": _poses, "frames": _frame, "steps": most}))
		file.close()
	print("BODY %s frames=%d people=%d" % [id, _frame, _names.size()])
	await get_tree().process_frame


## 演員 0、手上的東西 10、相依的手 20 都更新完才記（process_priority 100），記到的就是畫出來的那一格。
func _process(_delta: float) -> void:
	if not is_instance_valid(_player) or not _player.is_running():
		return
	_frame += 1
	if _out.is_empty() or _player._stage == null:
		return
	var screen := get_viewport().get_visible_rect().grow(-4.0)
	for id: StringName in _player._actors:
		var actor := _player._actors[id] as CutsceneActor
		if is_instance_valid(actor) and actor.is_visible_in_tree() and actor.rig != null and actor.rig.animator is NpcAnimator:
			_note(id, actor, screen)


func _index(list: Array, value: Variant) -> int:
	if not list.has(value):
		list.append(value)
	return list.find(value)


func _note(id: StringName, actor: CutsceneActor, screen: Rect2) -> void:
	var rig := actor.rig
	var animator := rig.animator as NpcAnimator
	var parent := actor.get_parent() as Node2D
	if not _names.has(id):
		_skins.append(rig.skin_id)
	var to_screen := actor.get_global_transform_with_canvas()
	var tall := Rect2(to_screen * Vector2(-8.0, -60.0), Vector2.ZERO).expand(to_screen * Vector2(8.0, 0.0))
	_rows.append_array([_frame, _player.steps_run - 1, _index(_names, id), _index(_poses, actor.pose), actor.position.x, actor.position.y, actor.ground_y, actor.scale.y * rig.body_scale(),
		actor._shown_facing, actor.facing, rig.turn_width, animator._gait_w, float(animator._walking), animator.posture_progress(), float(actor._input.talking),
		float(actor._reaches[0].active()), float(actor._reaches[1].active()), animator._body.breath_in if animator._body != null else -1.0,
		float(screen.intersects(tall)), maxf(_player._fade.color.a, 0.0)])
	var ends: Array[float] = []
	for foot: StringName in StanceAudit.FEET:
		var low := -INF
		var left := INF
		var right := -INF
		for point in StanceAudit.sole_points(rig, foot):
			low = maxf(low, point.y)
			left = minf(left, point.x)
			right = maxf(right, point.x)
		_rows.append(low)
		ends.append_array([left, right])
	_rows.append_array(ends)
	for bone_name in BONES:
		var bone := rig.bone(bone_name)
		if bone == null:
			_rows.append_array([NAN, NAN, NAN])
			continue
		var at := parent.to_local(bone.global_position)
		var way := parent.global_transform.affine_inverse().basis_xform(bone.global_transform.x)  # 往左看是整個人鏡射：翻回朝右再量角度
		_rows.append_array([at.x, at.y, atan2(way.y, way.x * actor._shown_facing)])
