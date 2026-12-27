class_name HairScenario
extends PartShowScenario
## 頭髮的動態（NE-709）：站著、起跑、急停、轉身跑、跳、落地、蹲下。鏡頭跟著人。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<資料夾> --scenario=hair [--view=5] [--walk]（只慢慢走一段）


func run() -> void:
	var view := 5.0
	_at = "ch1_street:123:48"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="): view = float(a.trim_prefix("--view="))
	setup_stage()
	await _enter()
	_camera = Camera2D.new()
	player.add_child(_camera)
	_camera.position = Vector2(0, -30)
	_camera.zoom = Vector2.ONE * view
	_camera.make_current()
	await wait(1.0)
	print("REEL start %d" % Engine.get_process_frames())
	await _fade(0.0)
	if "--walk" in OS.get_cmdline_user_args():
		AimInput._last_stick_dir = Vector2.RIGHT
		Input.action_press(&"move_right")
		for i in 240:
			player.pace_limit = 56.0  # 玩家每格會自己放開
			await get_tree().physics_frame
		Input.action_release(&"move_right")
		await wait(0.4)
		print("REEL end %d" % Engine.get_process_frames())
		return
	await wait(1.6)
	await _hold([&"move_right"], 0.9)
	await wait(1.0)
	await _hold([&"move_left"], 0.45)
	await _hold([&"move_left", &"jump"], 0.35)
	await _hold([&"move_left"], 0.5)
	await wait(0.8)
	await _hold([&"jump"], 0.3)
	await wait(1.0)
	await _hold([&"move_right"], 0.12)
	await wait(0.9)
	print("REEL end %d" % Engine.get_process_frames())


func _hold(actions: Array, seconds: float) -> void:
	if &"move_left" in actions or &"move_right" in actions:
		AimInput._last_stick_dir = Vector2.LEFT if &"move_left" in actions else Vector2.RIGHT
	for action: StringName in actions:
		Input.action_press(action)
	await wait(seconds)
	for action: StringName in actions:
		Input.action_release(action)
