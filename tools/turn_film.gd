extends "res://tools/melee_link_film.gd"
## 轉身的連續畫面（NE-590），要 Forward+ 原生視窗：
##   godot --path . res://tools/turn_film.tscn --fixed-fps 60 -- --out=<絕對資料夾> [--only=stand,run]
## 四種轉身（站著空手轉、跑步急轉、舉槍甩到背後、拿長刀轉）各拍兩次：old＝沒有轉身演出、new＝有。
## 每個物理步存一張 <種類>_<old|new>/f0000.jpg；翻面的那幾格寫進同資料夾的 flips.json。

const KINDS: Array[String] = ["stand", "run", "flick", "melee"]
const FRAME_SIZE := Vector2i(900, 560)

var _only: Array = KINDS
var _flips: Array[int] = []
var _last_facing := 1


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out_dir = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
	if not out_dir.is_absolute_path() or DisplayServer.get_name() == "headless":
		push_error("[TurnFilm] 需要原生視窗與 --out=<絕對資料夾>")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	await _open_stage()
	# 遊戲的鏡頭會往準星那邊看：換成不動的鏡頭，才看得出腳有沒有滑。
	var camera := Camera2D.new()
	camera.zoom = level.camera.zoom
	camera.position = Vector2(START_TILE * 16.0, FLOOR_Y - 40.0)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	level.add_child(camera)
	camera.make_current()
	var rig := player._visual.rig
	var turn := rig.turn
	for kind: String in _only:
		for version: String in ["old", "new"]:
			rig.turn = turn if version == "new" else null
			_folder = out_dir.path_join("%s_%s" % [kind, version])
			DirAccess.make_dir_recursive_absolute(_folder)
			_frame = 0
			_flips.clear()
			await _reset(kind)
			await call("_film_" + kind)
			var file := FileAccess.open(_folder.path_join("flips.json"), FileAccess.WRITE)
			file.store_string(JSON.stringify(_flips))
			file.close()
			print("TURN_FILM %s_%s %d frames, turns at %s" % [kind, version, _frame, _flips])
	rig.turn = turn
	await finish()
	get_tree().quit(0)


func _reset(kind: String) -> void:
	Input.action_release(&"move_left")
	Input.action_release(&"move_right")
	AimInput._last_stick_dir = Vector2.RIGHT
	player.global_position.x = START_TILE * 16.0
	player.velocity = Vector2.ZERO
	if kind == "melee":
		player.loadout.equip(load("res://data/weapons/melee/melee_blade.tres") as WeaponData)
	else:
		player.loadout.select(0)
	await settle(70)
	_last_facing = player.facing


func _look(direction: int) -> void:
	AimInput._last_stick_dir = Vector2(direction, 0.0)


func _film_stand() -> void:
	await _film(8)
	for direction: int in [-1, 1]:
		_look(direction)
		await _film(26)


func _film_melee() -> void:
	await _film_stand()


## 準星甩到背後，中間按住開火一小段：轉到一半也要立刻打得出去。
func _film_flick() -> void:
	player._visual._combat_hold = 9.0
	await _film(8)
	for direction: int in [-1, 1]:
		player._visual._combat_hold = 9.0
		_look(direction)
		await _film(24)
	_look(-1)
	await _film(1)
	Input.action_press(&"shoot")
	await _film(14)
	Input.action_release(&"shoot")
	await _film(8)


func _film_run() -> void:
	for direction: int in [1, -1, 1]:
		Input.action_release(&"move_left")
		Input.action_release(&"move_right")
		Input.action_press(&"move_right" if direction > 0 else &"move_left")
		_look(direction)
		await _film(26)
	Input.action_release(&"move_right")
	await _film(14)


## 框跟著人，存原始像素。
func _film(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		if player.facing != _last_facing:
			_last_facing = player.facing
			_flips.append(_frame)
		var image := get_viewport().get_texture().get_image()
		var at := player.get_global_transform_with_canvas().origin * Vector2(image.get_size()) / get_viewport().get_visible_rect().size
		var frame := Rect2i((Vector2i(at) - Vector2i(FRAME_SIZE.x / 2, FRAME_SIZE.y - 60)).clamp(Vector2i.ZERO, image.get_size() - FRAME_SIZE), FRAME_SIZE)
		image.get_region(frame).save_jpg(_folder.path_join("f%04d.jpg" % _frame), 0.92)
		_frame += 1
