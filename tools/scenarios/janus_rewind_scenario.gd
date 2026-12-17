class_name JanusRewindScenario
extends ScenarioBase
## NE-558：守門人第二階段的倒帶掃描，在正式的第三章門禁大廳拍。
## 穩定度從四成開始（第二階段），玩家站在他前面中距離：低線掃出去時用真的跳躍鍵跳過，落地後按住下蹲讓高線從頭上掃回去。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=janus_rewind

const LEVEL := "res://data/levels/ch3_gate_hall.tres"
const STAND_OFF := 110.0


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	GameState.set_flag(&"ch3_janus_device_stability", 40, false)
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var janus: JanusBoss
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is JanusBoss:
			janus = node
	if janus == null:
		failures += 1
		push_error("[JanusRewindScenario] %s 找不到守門人" % LEVEL)
		await finish()
		return
	player.global_position = Vector2(janus.global_position.x - STAND_OFF, janus.global_position.y)
	snap_camera()
	janus.call(&"_wake")
	await _until(func() -> bool: return janus.fsm.is_in(&"idle") and janus.facing == -1, 6.0)
	print("JANUS phase=%d stability=%d" % [janus.phase, janus.health.current])
	var before := player.health.current
	janus.set(&"_move_id", &"scan_rewind")
	janus.set(&"_last_move", &"scan_rewind")
	janus.fsm.transition(&"windup")
	await wait(0.3)
	capture("NE-558-1-low-line")
	await wait(0.6)
	capture("NE-558-2-both-lines")
	await _until(func() -> bool: return janus.fsm.is_in(&"act"), 1.0)
	Input.action_press(&"jump")
	await wait(0.12)
	Input.action_release(&"jump")
	await wait(0.06)
	capture("NE-558-3-jump-low")
	await _until(func() -> bool: return player.is_on_floor(), 1.0)
	Input.action_press(&"move_down")
	await _until(func() -> bool: return bool(janus.get(&"_scan_back")), 1.0)
	await wait(0.1)
	capture("NE-558-4-switch")
	await _until(func() -> bool: return float(janus.get(&"_scan_extent")) > 0.5 * float(janus.pattern.moves[&"scan_rewind"]["params"]["reach"]), 1.0)
	capture("NE-558-5-duck-high")
	await _until(func() -> bool: return not janus.fsm.is_in(&"act"), 1.5)
	Input.action_release(&"move_down")
	print("JANUS rewind: player %d -> %d state=%s" % [before, player.health.current, janus.fsm.current])
	if player.health.current < before:
		failures += 1
		push_error("[JanusRewindScenario] 跳過低線、蹲過高線應該不受傷（%d -> %d）" % [before, player.health.current])
	await finish()


func _until(done: Callable, limit: float) -> void:
	var left := limit
	while left > 0.0 and not done.call():
		await get_tree().physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second
