class_name DrinkMachineScenario
extends ScenarioBase
## 街上的飲料販賣機（NE-682）：受了傷走過去買，喝到賣完燈滅。
## 用法（錄影）：python tools/remote_run.py movie --scenario=drink_machine --seconds=32
## --cans=1 只買幾罐就停；--stills=秒數,秒數 按下去之後第幾秒拍一張（只拍第一罐）。


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % _option("level", "ch1_street")) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	var machine := level.find_children("*", "DrinkMachine", true, false)[0] as DrinkMachine
	Progression.add_credits(200)
	player.health.current = player.health.max_health - 3   # 受了傷，但不到畫面變灰的程度
	player.health.health_changed.emit(player.health.current, player.health.max_health)
	player.global_position = machine.global_position + Vector2(78.0, 0.0)
	snap_camera()
	if _option("stills", "").is_empty():
		level.camera.acquire_presentation_focus(self, machine.global_position + Vector2(-20.0, -38.0), 2.0)
	await wait(TITLE_CARD_TIME)
	Input.action_press(&"move_left", 0.6)
	while player.global_position.x > machine.global_position.x + 24.0:
		await get_tree().physics_frame
	Input.action_release(&"move_left")
	var stills := _option("stills", "").split_floats(",", false)
	for bought in mini(machine.left, int(_option("cans", "9"))):
		await wait(0.9)
		if bought == 0 and not stills.is_empty():
			await wait(1.6)   # 站定，槍垂下來
			await RenderingServer.frame_post_draw
			capture("drink_before")
		await _press()
		var passed := 0.0
		while machine.buying():
			await get_tree().process_frame
			passed = machine._t
			if not stills.is_empty() and passed >= stills[0]:
				await RenderingServer.frame_post_draw
				capture("drink_%.2f" % stills[0])
				stills.remove_at(0)
	await wait(1.6)
	if out_dir != "" and not _option("stills", "").is_empty():
		await RenderingServer.frame_post_draw
		capture("drink_end")
	await finish()


func _press() -> void:
	Input.action_press(&"interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(&"interact")
	await get_tree().physics_frame


func _option(option: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % option):
			return argument.get_slice("=", 1)
	return fallback
