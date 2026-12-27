class_name DoorsScenario
extends ScenarioBase
## 凜開門的連續圖（BG-165）：站在門邊、按互動，照 --at 的秒數各拍一張。要加 --fixed-fps 60，存圖的停頓才不算進動作裡。
## 用法：… res://tools/screenshot.tscn -- --scenario=doors --level=ch1_handoff --door=handoff_arrival --at=0,0.3,0.6 --out=<資料夾>
## --door 是出入口 id，或 ShutDoor 的鑰匙「區域@欄」；--flags=a,b 先立好旗標；--stand 從門的中心往右多遠（負的在左邊）；
## --shoot 先開槍打斷鎖；--arrive 改拍從另一頭進來；--zoom 鏡頭倍率。
## --film=<秒>：不拍圖，從 --stand 走到門邊再按，錄影用（配 --write-movie）；印出從第幾格開始。

const SETTLE_SECONDS := 1.0


func run() -> void:
	var level_id := _option("level", "ch1_handoff")
	var door_id := _option("door", "handoff_arrival")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for flag in _option("flags", "").split(",", false):
		GameState.set_flag(StringName(flag))
	level = Level.new()
	var arriving := _has("arrive")
	if arriving:
		GameState.pending_portal = StringName(door_id)
	level.configure(load("res://data/levels/%s.tres" % level_id) as LevelData)
	add_child(level)
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	while not level._initialization_complete:
		await get_tree().process_frame
	player = level.player
	player.health.setup(999, 0.0)
	var door := _door(door_id)
	if door == null:
		failures += 1
		push_error("[Doors] %s 沒有門 %s" % [level_id, door_id])
		await finish()
		return
	var at := door.global_position
	if not arriving:
		await clear_enemies()
		player.global_position = at + Vector2(-160.0, -30.0)   # 有的門就是起點，要先離開一下才會再聽按鍵
		await wait(0.2)
		player.global_position = at + Vector2(float(_option("stand", "15")), -1.0)
		player.velocity = Vector2.ZERO
	_frame(at)
	if not arriving:
		await wait(SETTLE_SECONDS)
		_frame(at)
		if _has("shoot"):
			await _shoot((door as ShutDoor)._lock)
		print("READY can_act=%s available=%s target=%s" % [DoorAct.can_act(player), door.call(&"interaction_available"), Story.framing.is_interaction_target(door)])
		if _has_option("film"):
			print("FILM %d" % Engine.get_frames_drawn())
			await wait(0.4)
			await _walk_up(at)
		await get_tree().physics_frame   # 訊號在這一格的處理之前，按下才算「剛按」
		Input.action_press(&"interact")
		await get_tree().physics_frame
		Input.action_release(&"interact")
	if _has_option("film"):
		await wait(float(_option("film", "3")))
		await finish()
		return
	var passed := 0.0
	for moment: float in _option("at", "0,0.25,0.5,0.75,1.0,1.3").split_floats(","):
		while passed < moment:
			await get_tree().physics_frame
			passed += get_physics_process_delta_time()
		await get_tree().process_frame
		capture("%s-%s-%03d" % [_option("tag", "open"), door_id.replace("@", "_"), roundi(moment * 100.0)])
	await finish()


## 按著方向鍵走到門邊。
func _walk_up(at: Vector2) -> void:
	var off := at.x - player.global_position.x
	var key := &"move_right" if off > 0.0 else &"move_left"
	Input.action_press(key, 0.6)
	while absf(at.x - player.global_position.x) > float(_option("near", "16")):
		await get_tree().physics_frame
	Input.action_release(key)
	await wait(0.35)


func _has_option(key: String) -> bool:
	return not _option(key, "").is_empty()


func _shoot(lock: DoorLock) -> void:
	var from := lock.global_position + Vector2(40.0, -8.0)
	SwayKick.graze(player.get_world_2d().direct_space_state, from, lock.global_position + Vector2(-20.0, 4.0))
	await wait(0.8)


func _door(id: String) -> Node2D:
	if level._portals.has(StringName(id)):
		return level._portals[StringName(id)]
	for shut: ShutDoor in level.find_children("*", "ShutDoor", true, false):
		if shut._key == id:
			return shut
	return null


func _frame(at: Vector2) -> void:
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.limit_left = -1000000   # 地圖邊上的門也拍在正中間
	camera.limit_right = 1000000
	camera.zoom = Vector2.ONE * float(_option("zoom", "3.8"))
	camera.global_position = at + Vector2(0.0, float(_option("up", "-34")))
	camera.reset_smoothing()


func _has(key: String) -> bool:
	return OS.get_cmdline_user_args().has("--" + key)


func _option(option: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % option):
			return arg.get_slice("=", 1)
	return fallback
