class_name CollectorRoundScenario
extends ScenarioBase
## 跟著收帳人走一圈（NE-663）：凜站在雨棚上，看他在某一攤做事。
## 用法：--scenario=collector_round --stop=0 --seconds=12 [--zoom=4 近看，不跟遊戲鏡頭] [--before=40 從幾像素外走過來] [--play 自動操作跟著走完] [--stills=秒數,秒數 他在攤子前做到第幾秒各存一張] [--film 每格存一張，配合 --fixed-fps 30] [--follow 近看的鏡頭跟著他走]

## 自動操作：在這些地方起跳（墊高的雨棚、塌掉的三格、往貨道的上層）；罐子旁邊蹲著過。
const JUMPS: Array[float] = [893.0, 1282.0, 1640.0]
const MARKET := "res://data/levels/ch2_market.tres"


func run() -> void:
	var stop := 0
	var seconds := 12.0
	var zoom := 0.0
	var before := 40.0
	var plays := false
	var stills := PackedFloat64Array()
	var films := false
	var follows := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stop="):
			stop = int(arg.trim_prefix("--stop="))
		elif arg.begins_with("--seconds="):
			seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--zoom="):
			zoom = float(arg.trim_prefix("--zoom="))
		elif arg.begins_with("--stills="):
			stills = arg.trim_prefix("--stills=").split_floats(",", false)
		elif arg == "--film":
			films = true
		elif arg == "--follow":
			follows = true
		elif arg == "--play":
			plays = true
		elif arg.begins_with("--before="):
			before = float(arg.trim_prefix("--before="))
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(CollectorRound.STARTED)
	var spec := CollectorRound.read((load(MARKET) as LevelData).collector_round)
	for i in stop:
		GameState.set_flag(StringName(str(spec["stops"][i]["flag"])))
	var data := (load(MARKET) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(20)
	player = level.player
	var leg: Dictionary = spec["stops"][stop]
	player.global_position = Vector2(float(leg["x"]) - (before + 40.0 if plays else 50.0), 431.0)
	await settle(30)
	var round := level.get_node("CollectorRound") as CollectorRound
	round._npc.halt()
	round._npc.global_position.x = float(leg["x"]) - before
	round._speaking.clear()
	round._time = 1.0
	if zoom > 0.0:
		var own := Camera2D.new()
		own.zoom = Vector2.ONE * zoom
		own.position = Vector2(float(leg["x"]) + 10.0, 576.0 - 36.0)
		if follows:
			own.position = Vector2(10.0, -36.0)
			round._npc.add_child(own)
		else:
			level.add_child(own)
		own.make_current()
	Story.auto_skip = false   # 站定以後的對話要看得到
	if films:
		preload("res://tools/scene_motion/stage_record.gd").save_frames(level, out_dir)
	print("[CollectorRound] ready")
	if plays:
		for i in int(seconds * Engine.physics_ticks_per_second):
			_drive(round)
			await get_tree().physics_frame
		for action: StringName in [&"move_right", &"move_down", &"jump"]:
			Input.action_release(action)
	elif not stills.is_empty():
		for at in stills:
			while round.state != CollectorRound.State.BUSINESS or round._time < at:
				await get_tree().physics_frame
			await RenderingServer.frame_post_draw
			capture("round%d_%04.1f" % [stop, at])
	else:
		await wait(seconds)
	print("[CollectorRound] stop %d, caught %d, flag %s" % [round.stop, round.caught, GameState.has_flag(StringName(str(leg["flag"])))])


## 雨大時跟著走、該跳就跳；雨一變疏就停住。
func _drive(round: CollectorRound) -> void:
	var x := player.global_position.x
	var spells: Array = round._stops[mini(round.stop, round._stops.size() - 1)]["loud"]
	var thin := round._sky_time >= float(spells[round._spell % spells.size()]) - CollectorRound.THIN_SECONDS * 0.7
	var clear := round.state == CollectorRound.State.WALK and round.sky == CollectorRound.Downpour.LOUD and not thin
	var airborne := not player.is_on_floor()
	_hold(&"move_right", airborne or clear and x < round._at() - 18.0)
	_hold(&"move_down", not airborne and (round._spec["clutter"]["cans"] as Array).any(func(can: Array) -> bool: return absf(float(can[0]) - x) < 24.0))
	_hold(&"jump", airborne or clear and JUMPS.any(func(at: float) -> bool: return x >= at and x < at + 10.0))


func _hold(action: StringName, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)
