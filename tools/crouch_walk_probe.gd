extends ScenarioBase
## 蹲走的真實操作量測與連續影格（NE-534）：
##   godot --headless --path . res://tools/crouch_walk_probe.tscn -- [--weapon=pistol|blade] [--facing=-1]
##   godot --path . res://tools/crouch_walk_probe.tscn -- --out=<絕對資料夾> [--tag=after]   （原生視窗，另存連續影格）
## 真的按鍵：站著 → 按住下蹲 → 按住往前走 → 放開方向（停下）→ 放開下蹲（站起來）。每個物理影格記錄骨盆高度與全部骨頭角度，
## 每一段印一行 CROUCH_WALK {...}：phase、骨盆高度的峰谷與單格最大變化（像素）、全部骨頭角度的最大二階差分（度／格²）與骨頭；
## 最後 CROUCH_WALK_HIP 是整段骨盆高度（給曲線圖）。--out 時每 4 格存一張，拼成 <tag>-<武器>-<面向>.png（遊戲倍率）
## 與 <tag>-<武器>-<面向>-zoom.png（3.4 倍）。

const SEGMENTS := [["stand", 20], ["crouch", 40], ["walk", 90], ["stop", 40], ["rise", 40]]
const FILM_EVERY := 4

var _weapon := "pistol"
var _facing := 1
var _tag := "probe"


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--weapon="):
			_weapon = argument.trim_prefix("--weapon=")
		elif argument.begins_with("--facing="):
			_facing = -1 if argument.trim_prefix("--facing=") == "-1" else 1
		elif argument.begins_with("--out="):
			out_dir = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--tag="):
			_tag = argument.trim_prefix("--tag=")
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	var data := NewEnemiesSuite.arena_data()
	data.chapter = &"ch1_kasa"
	await open_arena("", 8.0 if _facing > 0 else 20.0, data)
	var old_steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	if _weapon == "blade":
		player.loadout.reset(load("res://data/weapons/melee/melee_blade.tres") as WeaponData)
	player.facing = _facing
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2(_facing, 0)
	var camera := get_viewport().get_camera_2d()
	var film: Array[Image] = []
	var zoom_film: Array[Image] = []
	await settle(40)
	var forward := &"move_right" if _facing > 0 else &"move_left"
	var hips: Array[float] = []
	var all_frames: Array = []
	for segment: Array in SEGMENTS:
		var name: String = segment[0]
		match name:
			"crouch":
				Input.action_press(&"move_down")
			"walk":
				Input.action_press(forward)
			"stop":
				Input.action_release(forward)
			"rise":
				Input.action_release(&"move_down")
		var frames: Array = []
		for i in int(segment[1]):
			await get_tree().physics_frame
			await get_tree().process_frame
			var sample := _sample()
			frames.append(sample)
			all_frames.append(sample)
			hips.append(snappedf(float(sample["hip"]), 0.01))
			if not out_dir.is_empty() and all_frames.size() % FILM_EVERY == 0:
				camera.global_position = player.global_position + Vector2(0.0, -24.0)
				await RenderingServer.frame_post_draw
				film.append(_cell(1.0))
				zoom_film.append(_cell(3.4))
		print("CROUCH_WALK ", JSON.stringify(_summary(name, frames, all_frames)))
	print("CROUCH_WALK_HIP ", JSON.stringify({"weapon": _weapon, "facing": _facing, "hip": hips, "segments": SEGMENTS}))
	if not out_dir.is_empty():
		_save_sheet(film, "%s-%s-%d.png" % [_tag, _weapon, _facing])
		_save_sheet(zoom_film, "%s-%s-%d-zoom.png" % [_tag, _weapon, _facing])
	Engine.max_physics_steps_per_frame = old_steps
	await finish()
	await AudioRelease.settle(get_tree())
	get_tree().quit(0)


func _sample() -> Dictionary:
	var rig := player._visual.rig
	var bones := {}
	for bone in MeleeMotionChecks.BONES:
		if rig.has_bone(bone):
			var axis := rig.bone(bone).global_transform.x
			bones[str(bone)] = rad_to_deg(Vector2(axis.x * _facing, axis.y).angle())
	var feet: Array = []
	for foot: StringName in [&"foot_front", &"foot_back"]:
		var p := rig.bone(foot).global_position
		feet.append([p.x * _facing, player.global_position.y - p.y])
	return {"hip": player.global_position.y - rig.bone(&"hip").global_position.y, "bones": bones, "feet": feet, "x": player.global_position.x * _facing}


## 這一段（含進入這一段的前兩格）：骨盆高度峰谷、單格最大變化、全部骨頭的最大二階差分。
func _summary(name: String, frames: Array, all_frames: Array) -> Dictionary:
	var start := all_frames.size() - frames.size()
	var low := INF
	var high := -INF
	var step := 0.0
	var worst := {"bone": "", "deg": 0.0}
	for i in range(maxi(2, start), all_frames.size()):
		var c: Dictionary = all_frames[i]
		var b: Dictionary = all_frames[i - 1]
		var a: Dictionary = all_frames[i - 2]
		low = minf(low, float(c["hip"]))
		high = maxf(high, float(c["hip"]))
		step = maxf(step, absf(float(c["hip"]) - float(b["hip"])))
		for bone: String in c["bones"]:
			var j := absf(rad_to_deg(angle_difference(deg_to_rad(float(b["bones"][bone])), deg_to_rad(float(c["bones"][bone]))) \
					- angle_difference(deg_to_rad(float(a["bones"][bone])), deg_to_rad(float(b["bones"][bone])))))
			if j > float(worst["deg"]):
				worst = {"bone": bone, "deg": snappedf(j, 0.1), "frame": i - start}
	return {"weapon": _weapon, "facing": _facing, "phase": name, "hip_pp": snappedf(high - low, 0.01), "hip_step": snappedf(step, 0.01), "jerk": worst}


## 以腳底為準切一格：遊戲倍率看整個人（世界 64×64 像素），放大看腿（世界 30×34 像素、約 3.4 倍）。
func _cell(magnify: float) -> Image:
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	image.convert(Image.FORMAT_RGBA8)
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var box := Rect2(-32.0, -60.0, 64.0, 64.0) if magnify < 2.0 else Rect2(-15.0, -32.0, 30.0, 34.0)
	var a := to_screen * (player.global_position + box.position)
	var b := to_screen * (player.global_position + box.end)
	var region := Rect2i(Vector2i(a), Vector2i(b - a)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var cell := image.get_region(region)
	if magnify < 2.0:
		cell.resize(150, 150, Image.INTERPOLATE_BILINEAR)
	else:
		cell.resize(210, 238, Image.INTERPOLATE_BILINEAR)
	return cell


func _save_sheet(cells: Array[Image], file_name: String) -> void:
	if cells.is_empty():
		return
	var w := cells[0].get_width()
	var h := cells[0].get_height()
	var columns := 15
	var sheet := Image.create(w * columns, h * ceili(float(cells.size()) / columns), false, Image.FORMAT_RGBA8)
	for i in cells.size():
		sheet.blit_rect(cells[i], Rect2i(Vector2i.ZERO, Vector2i(w, h)), Vector2i((i % columns) * w, (i / columns) * h))
	sheet.save_png(out_dir.path_join(file_name))
