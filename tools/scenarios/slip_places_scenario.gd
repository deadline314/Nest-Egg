class_name SlipPlacesScenario
extends ScenarioBase
## 單子離開櫃台以後（NE-614）：榕伯攤子後面的拉門、裝卸間那一頭、帳房門口拿出來給人看。
## --only=give,door 只跑這幾段（錄影用）。


func run() -> void:
	Story.auto_skip = false
	await _at("res://data/levels/ch2_market.tres", 75.0, "market_shut", {})
	await _at("res://data/levels/ch2_market.tres", 77.0, "market_open", {&"ch2_slip_returned": true})
	await _at("res://data/levels/ch2_loading.tres", 108.0, "loading_open", {&"ch2_slip_returned": true})
	await _at("res://data/levels/ch2_ledger_front.tres", 21.9, "door", {&"ch2_slip_choice": "keep", &"ch2_named_1": true, &"ch2_named_2": true})
	await _at("res://data/levels/ch2_market.tres", 74.6, "give", {&"ch2_slip_choice": "return"})
	await _at("res://data/levels/ch2_market.tres", 29.0, "vig", {&"ch2_slip_choice": "keep"})
	await finish()


func _at(path: String, tile: float, name_of: String, flags: Dictionary) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only=") and not name_of in argument.get_slice("=", 1).split(","):
			return
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch2_brief_done", true)
	if name_of != "vig":
		GameState.set_flag(&"ch2_market_contact_done", true)
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if name_of in ["door", "give", "vig"]:
		StoryItems.acquire(SlipLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	player.global_position.x = tile * 16.0
	player.facing = 1
	snap_camera()
	await wait(TITLE_CARD_TIME)
	await capture(name_of)
	if name_of == "give":
		await _tap(&"interact")   # 真的按鍵和他說話
		for i in 26:
			await wait(0.6)
			if i % 6 == 1:
				await capture("give_%d" % i)
			if not Story.is_cinematic_active() and i > 3:
				break
			await _tap(&"ui_accept")
		for i in 5:
			await capture("give_over_%d" % i)
			await wait(0.3)
		await _walk(1.0)
		await capture("give_door")
	if name_of == "door":
		var loop := level.get_node("SlipLoop") as SlipLoop
		print("[slip] can_show=%s x=%.0f" % [loop._can_show(), player.global_position.x])
		await _tap(&"interact")
		for i in 6:
			await wait(0.4)
			await capture("door_show_%d" % i)
		await wait(1.6)
		await _walk(2.6)
		var men := get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool: return node is Enemy)
		await capture("door_past")
		print("[slip] shown=%s men=%s" % [GameState.has_flag(SlipLoop.SHOWN), men.map(func(man: Enemy) -> Array: return [man.waves_through, man.is_engaged()])])
	if name_of == "vig":   # 先付四十，再回頭找他，才拿出單子
		Progression.add_credits(200)
		var before := Progression.credits
		Story.restore_progress(["ch2_t_slip_keep"])
		await _tap(&"interact")
		await _talk_through("pay")
		print("[slip] paid=%d contact=%s receipt=%s" % [before - Progression.credits, GameState.has_flag(&"ch2_market_contact_done"), GameState.has_flag(&"ch2_evidence_receipt")])
		# 他接著去收別攤的錢（NE-663 那一圈），跟完、再回市場時他在自己的桌子後面。
		for flag: StringName in [&"ch2_round_window", &"ch2_round_banyan", &"ch2_round_hawker", &"ch2_round_done"]:
			GameState.set_flag(flag, true)
		level.queue_free()
		await settle(5)
		level = Level.new()
		level.configure(data)
		add_child(level)
		await settle(30)
		player = level.player
		player.global_position.x = 28.6 * 16.0
		player.facing = 1
		snap_camera()
		await wait(TITLE_CARD_TIME)
		await _tap(&"interact")
		await _talk_through("show")
		print("[slip] shown=%s holds=%s" % [GameState.has_flag(&"ch2_slip_vig_seen"), StoryItems.holds(SlipLoop.ITEM)])
		await wait(1.0)
	level.queue_free()
	await settle(5)


## 一句一句按到說完；選項停在第一個（付錢）。
func _talk_through(tag: String) -> void:
	await wait(0.6)
	var quiet := 0
	for i in 60:
		quiet = 0 if Story.is_cinematic_active() else quiet + 1
		if quiet > 2:
			return
		await capture("vig_%s_%02d" % [tag, i])
		await _tap(&"ui_accept")
		await wait(1.1)


func _walk(seconds: float) -> void:
	Input.action_press(&"move_right")
	await wait(seconds)
	Input.action_release(&"move_right")
	await wait(0.4)


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
