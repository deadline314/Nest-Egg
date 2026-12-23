extends Node
## 場景動態的驗收短片（NE-462、BG-113）：載入一區，主角照 --route 走一趟（遊戲的操作、遊戲的速度），然後結束。
## 配 Godot 的錄影一起用（原生 Forward+ 視窗）：
##   godot --path . --write-movie <out.avi> --fixed-fps 30 res://tools/scene_motion/walk_record.tscn -- --level=ch1_stall --from=8 --route="walk:24,wait:1.5,jump,wait:1,shoot,close:26:18:3:5"
## --from 是出發的欄；--row 是腳底的列（多層的區域要寫，不寫就是入口的高度）。
## 步驟：walk:欄、leap:欄（起跳並走到那一欄，上平台或跨過東西）、wait:秒、jump、shoot（往面向的前方開一槍）、close:欄:列:倍率:秒（鏡頭拉近停著看，再回到主角）、
## hold:欄:列:倍率（鏡頭停在那裡，主角照常走過去，看被碰到的反應）、free（鏡頭還給主角）、
## aim:欄:列（瞄準那一格，到下一次走路為止）、fire:秒（按住開槍）、melee（近戰一下）。--enemies=1 留著敵人（主角不會倒下）。--flags=甲,乙 先立好的劇情旗標。
## 錄影每格都寫進檔案：走不動半秒就算到了，整段最多 MAX_SECONDS 秒。只有開發工具用，不進遊戲。

const MAX_SECONDS := 120.0

var _level_id := "ch1_stall"
var _from := 8
var _row := -1
var _route := "walk:40,wait:1,walk:8"
var _keep_enemies := false
var _flags := PackedStringArray()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"level": _level_id = parts[1]
			"from": _from = int(parts[1])
			"row": _row = int(parts[1])
			"route": _route = parts[1]
			"enemies": _keep_enemies = parts[1] == "1"
			"flags": _flags = parts[1].split(",", false)
	get_tree().create_timer(MAX_SECONDS).timeout.connect(get_tree().quit)
	GameState.start_new_run(GameState.difficulties[1])
	for flag in _flags:
		GameState.set_flag(StringName(flag))
	var data := (load("res://data/levels/%s.tres" % _level_id) as LevelData).duplicate()
	data.announce_area = false
	data.show_chapter_card = false
	data.intro_scene = &""
	data.story_triggers = PackedStringArray()  # 只看場景，不播進場的劇情
	var level := Level.new()
	level.configure(data)
	add_child(level)
	for i in 40:
		await get_tree().process_frame
	level.hud.visible = false
	if not _keep_enemies:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			node.queue_free()
	var tile := float(level._layout.tile_size)
	var player := level.player
	if _keep_enemies:
		player.health.grant_invulnerability(MAX_SECONDS, false)
	AimInput.set_virtual_gamepad(player, true)  # 瞄準跟著走的方向，不讀也不動真的滑鼠
	AimInput.restore_direction(Vector2.RIGHT)
	player.global_position = Vector2(_from * tile + tile * 0.5, player.global_position.y if _row < 0 else float(_row) * tile - 2.0)
	for i in 20:
		await get_tree().physics_frame
	for step in _route.split(",", false):
		var words := step.split(":")
		match words[0]:
			"walk": await _walk(player, float(words[1]) * tile)
			"leap":
				Input.action_press(&"jump")
				await _walk(player, float(words[1]) * tile)
				Input.action_release(&"jump")
			"wait": await _wait(float(words[1]))
			"jump": await _press(&"jump", 0.35)
			"shoot": await _press(&"shoot", 0.1)
			"fire": await _press(&"shoot", float(words[1]))
			"melee": await _press(&"melee", 0.1)
			"aim":
				var target := Vector2(float(words[1]) + 0.5, float(words[2]) + 0.5) * tile
				AimInput.restore_direction((target - player.global_position - Vector2(0.0, -Player.BODY_SIZE.y * 0.62)).normalized())
				await _wait(0.25)
			"close":
				_hold(Vector2(float(words[1]), float(words[2])) * tile, float(words[3]))
				await _wait(float(words[4]))
				_free()
			"hold": _hold(Vector2(float(words[1]), float(words[2])) * tile, float(words[3]))
			"free": _free()
			_: push_error("[walk_record] 不認得的步驟：%s" % step)
	get_tree().quit()


func _wait(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _press(action: StringName, seconds: float) -> void:
	Input.action_press(action)
	await _wait(seconds)
	Input.action_release(action)


## 鏡頭交給演出焦點時不再每格更新倍率：直接設成遊戲倍率的 zoom 倍。
func _hold(at: Vector2, zoom: float) -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera == null or not camera.acquire_presentation_focus(self, at):
		push_error("[walk_record] 拿不到鏡頭，維持跟著主角")
		return
	camera.global_position = at
	camera.zoom = Vector2.ONE * camera.tuning.zoom * zoom
	camera.reset_smoothing()


func _free() -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera != null:
		camera.release_presentation_focus(self)


func _walk(player: Node2D, target_x: float) -> void:
	var right := target_x > player.global_position.x
	var action := &"move_right" if right else &"move_left"
	AimInput.restore_direction(Vector2.RIGHT if right else Vector2.LEFT)
	Input.action_press(action)
	var last_x := player.global_position.x
	var stalled := 0
	while stalled < 30 and (player.global_position.x < target_x if right else player.global_position.x > target_x):
		await get_tree().physics_frame
		stalled = stalled + 1 if absf(player.global_position.x - last_x) < 0.5 else 0
		last_x = player.global_position.x
	Input.action_release(action)
	if stalled >= 30:
		push_warning("[walk_record] 走到 x=%.0f 被擋住（目標 %.0f）" % [player.global_position.x, target_x])
