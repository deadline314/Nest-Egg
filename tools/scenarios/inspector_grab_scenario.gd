class_name InspectorGrabScenario
extends ScenarioBase
## NE-561：收帳人·督察的揪領子，在正式的第一章街道拍（督察搬到起點前方平坦的一段，其他打手清掉）。
## 1. 凜貼在他身邊不動：他後仰舉手、腳前亮出弧形範圍，抓住、拖過去、推開。
## 2. 再貼過去，他舉手時凜用真的方向鍵往後退出範圍：抓空，收招硬直。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=inspector_grab

const LEVEL := "res://data/levels/ch1_street.tres"
const CLOSE := 30.0
const SHIFT := 260.0


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var inspector: Enemy
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.data.id == &"ch1_inspector" and (inspector == null or enemy.global_position.x < inspector.global_position.x):
			inspector = enemy
	if inspector == null:
		failures += 1
		push_error("[InspectorGrabScenario] %s 找不到督察" % LEVEL)
		await finish()
		return
	_inspector = inspector
	_clear_others()
	# 原本的位置旁邊有油桶提示：搬到起點前方的平地。
	inspector.global_position = player.global_position + Vector2(SHIFT, -4.0)
	inspector.velocity = Vector2.ZERO
	await settle(10)

	# 一、貼著不動：被抓、拖過去、推開。
	player.global_position = Vector2(inspector.global_position.x + CLOSE, inspector.global_position.y)
	snap_camera()
	var before := player.health.current
	await _until(func() -> bool: return inspector.fsm.is_in(&"grab_windup"), 4.0)
	await wait(0.45)
	_clear_others()
	await _aim()
	capture("NE-561-1-windup")
	await _until(func() -> bool: return inspector.fsm.is_in(&"grab_hold"), 1.0)
	await wait(0.03)
	_clear_others()
	await _aim()
	capture("NE-561-2-grip")
	await _until(func() -> bool: return inspector.fsm.is_in(&"shove"), 1.0)
	await wait(0.08)
	_clear_others()
	await _aim()
	capture("NE-561-3-shove")
	var caught := player.health.current < before
	print("INSPECTOR grab: player %d -> %d" % [before, player.health.current])

	# 二、他舉手時往後退出範圍：抓空、收招。
	await _until(func() -> bool: return inspector.fsm.is_in(&"patrol"), 3.0)
	await wait(0.5)
	inspector.set(&"_grab_cooldown", 0.0)
	player.global_position = Vector2(inspector.global_position.x + CLOSE, inspector.global_position.y)
	player.velocity = Vector2.ZERO
	await _until(func() -> bool: return inspector.fsm.is_in(&"grab_windup"), 4.0)
	before = player.health.current
	var away := &"move_left" if inspector.global_position.x > player.global_position.x else &"move_right"
	await wait(0.2)
	Input.action_press(away)
	await wait(0.3)
	Input.action_release(away)
	_clear_others()
	await _aim()
	capture("NE-561-4-back-off")
	await _until(func() -> bool: return inspector.fsm.is_in(&"recover"), 1.0)
	await wait(0.1)
	_clear_others()
	await _aim()
	capture("NE-561-5-whiff")
	print("INSPECTOR back off: player %d -> %d state=%s" % [before, player.health.current, inspector.fsm.current])
	if not caught or player.health.current < before:
		failures += 1
		push_error("[InspectorGrabScenario] 貼著不動應該被抓（%s），退出範圍應該抓空" % caught)
	await finish()


var _inspector: Enemy


## 鏡頭定在兩人中間（跟隨鏡頭會往凜面向的方向超前，督察會被擠到畫面邊上）。
func _aim() -> void:
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.global_position = (_inspector.global_position + player.global_position) * 0.5 + Vector2(0, -40)
	await settle(2)


## 只留督察：其他打手（含後來才進場的）會搶畫面。
func _clear_others() -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node != _inspector and not node.is_queued_for_deletion():
			node.queue_free()


func _until(done: Callable, limit: float) -> void:
	var left := limit
	while left > 0.0 and not done.call():
		await get_tree().physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second
