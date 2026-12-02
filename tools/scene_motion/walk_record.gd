extends Node
## 場景動態的驗收短片（NE-462）：載入一區，主角從 --from 欄以遊戲的走路速度往右走到 --to 欄，接著鏡頭拉近到 --close 欄的
## 擺設停幾秒（--zoom 倍），然後結束。配 Godot 的錄影一起用（實際倍率、原生 Forward+ 視窗）：
##   godot --path . --write-movie <out.avi> --fixed-fps 30 res://tools/scene_motion/walk_record.tscn -- --level=ch1_stall --from=8 --to=40 --close=26,18 --zoom=3
## 只有開發工具用，不進遊戲。

var _level_id := "ch1_stall"
var _from := 8
var _to := 40
var _close := Vector2i(26, 18)
var _zoom := 3.0
var _close_seconds := 5.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"level": _level_id = parts[1]
			"from": _from = int(parts[1])
			"to": _to = int(parts[1])
			"zoom": _zoom = float(parts[1])
			"seconds": _close_seconds = float(parts[1])
			"close":
				var xy := parts[1].split(",")
				if xy.size() == 2:
					_close = Vector2i(int(xy[0]), int(xy[1]))
	# 保險：不管哪一步卡住，30 秒一定結束（錄影檔每格都在長大）。
	get_tree().create_timer(30.0).timeout.connect(get_tree().quit)
	GameState.start_new_run(GameState.difficulties[1])
	var data := (load("res://data/levels/%s.tres" % _level_id) as LevelData).duplicate()
	data.announce_area = false
	var level := Level.new()
	level.configure(data)
	add_child(level)
	for i in 40:
		await get_tree().process_frame
	level.hud.visible = false
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var tile := float(level._layout.tile_size)
	var player := level.player
	player.global_position = Vector2(_from * tile + tile * 0.5, player.global_position.y)
	for i in 20:
		await get_tree().physics_frame
	# 走過去、停一下、走回來（遊戲的跑速大約 9 格／秒，一趟太短看不到東西在動）。
	await _walk(player, &"move_right", _to * tile)
	for i in 45:
		await get_tree().physics_frame
	await _walk(player, &"move_left", _from * tile)
	for i in 30:
		await get_tree().physics_frame
	# 再走回近拍的那件擺設旁邊站一下，鏡頭才拉近。
	await _walk(player, &"move_right", _close.x * tile - tile * 3.0)
	for i in 60:
		await get_tree().physics_frame
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera != null:
		camera.acquire_presentation_focus(self, Vector2(_close) * tile)
		camera.global_position = Vector2(_close) * tile
		# 鏡頭交給演出焦點時不再每格更新倍率：直接設成遊戲倍率的 --zoom 倍（只在這支工具裡）。
		camera.zoom = Vector2.ONE * camera.tuning.zoom * _zoom
		camera.reset_smoothing()
	var timer := 0.0
	while timer < _close_seconds:
		await get_tree().process_frame
		timer += get_process_delta_time()
	get_tree().quit()


func _walk(player: Node2D, action: StringName, target_x: float) -> void:
	Input.action_press(action)
	var guard := 0
	var last_x := player.global_position.x
	var stalled := 0
	# 走不動（被擋住）半秒就停，最多走 8 秒：錄影每格都寫進檔案，卡住會一直長大。
	while guard < 60 * 8 and stalled < 30 and (player.global_position.x < target_x if action == &"move_right" else player.global_position.x > target_x):
		await get_tree().physics_frame
		guard += 1
		stalled = stalled + 1 if absf(player.global_position.x - last_x) < 0.5 else 0
		last_x = player.global_position.x
	Input.action_release(action)
	if stalled >= 30 or guard >= 60 * 8:
		push_warning("[walk_record] 走到 x=%.0f 停住（目標 %.0f）" % [player.global_position.x, target_x])
