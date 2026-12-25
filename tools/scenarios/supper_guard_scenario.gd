class_name SupperGuardScenario
extends ScenarioBase
## 倉庫後門吃麵的守衛（NE-682）：遠遠看他吃、加辣椒，走過去才站起來。
## 用法（錄影）：python tools/remote_run.py movie --scenario=supper_guard --seconds=20
## --wake=shot 站在遠處開槍驚動他；--stills=秒數,秒數 照開拍後的秒數存圖。
## --moments=meal:0.1,chili:0.4,rise:0.2 在動作進行到這個比例時各存一張近照（看手和碗筷）。

const LOOK := 8.0
const FRAMING := Vector2(18.0, 6.0)


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load("res://data/levels/ch1_street.tres") as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(60, 0.0)
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	var guard: Enemy
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node.has_method("is_eating"):
			guard = node
		else:
			node.queue_free()
	var table := PropNode.find(get_tree(), &"dawn_noodle_stall__noodle_bowls_table")
	player.global_position = Vector2(table.global_position.x - 70.0, table.global_position.y + table.data.size.y)
	snap_camera()
	await wait(TITLE_CARD_TIME)
	print("[SupperGuard] eating=%s at %s, table %s" % [guard.is_eating(), guard.global_position, table.global_position])
	var moments := _option("moments", "").split(",", false)
	if not moments.is_empty():
		await _close_ups(guard, table, moments)
		await finish()
		return
	var stills := _option("stills", "").split_floats(",", false)
	var shown := 0.0
	var walked := false
	var close := not stills.is_empty()
	level.camera.acquire_presentation_focus(self, table.global_position + (FRAMING if close else Vector2(-16.0, -14.0)), 4.0 if close else 2.0)
	while shown < LOOK + 7.0:
		await get_tree().physics_frame
		shown += get_physics_process_delta_time()
		if not walked and shown >= LOOK:
			walked = true
			if _option("wake", "") == "shot":
				EventBus.world_noise.emit(player.global_position, 1.0)
			else:
				Input.action_press(&"move_right", 0.7)
		if walked and player.global_position.x > table.global_position.x + 70.0:
			Input.action_release(&"move_right")
		if not stills.is_empty() and shown >= stills[0]:
			await RenderingServer.frame_post_draw
			capture("guard_%05.2f" % stills[0])
			stills.remove_at(0)
			if stills.is_empty():
				break
	Input.action_release(&"move_right")
	await finish()


func _close_ups(guard: Enemy, table: PropNode, moments: PackedStringArray) -> void:
	level.camera.acquire_presentation_focus(self, table.global_position + Vector2(13.0, 1.0), 9.0)
	for moment in moments:
		var state := StringName(moment.get_slice(":", 0))
		var at := moment.get_slice(":", 1).to_float()
		if state == &"rise" and guard.is_eating():
			EventBus.world_noise.emit(player.global_position, 1.0)
		var length: float = {&"meal": guard.MEAL_SECONDS, &"chili": guard.CHILI_SECONDS, &"rise": guard.RISE_SECONDS}[state]
		while not guard.fsm.is_in(state) or absf(fmod(guard.fsm.time_in_state, length) / length - at) > 0.01:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		capture("%s_%03d" % [state, roundi(at * 100.0)])


func _option(option: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % option):
			return argument.get_slice("=", 1)
	return fallback
