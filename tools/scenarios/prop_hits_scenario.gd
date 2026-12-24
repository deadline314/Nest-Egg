class_name PropHitsScenario
extends ScenarioBase
## 擺設打了會怎樣（BG-124）：主角站在每一件擺設旁邊，真的瞄準、開槍，拍反應與留下的痕跡。
## 用法（錄影）：python tools/remote_run.py movie --scenario=prop_hits --level=ch6_harbor_plaza --props=harbor_plaza__queue_barriers --seconds=12
## --props 用逗號分隔，照順序打；--stand 是主角離擺設邊緣多遠（像素），預設 60，負數站在右邊。

const FIRE_SECONDS := 0.9
const LOOK_SECONDS := 1.1
const AIM_ACTIONS: Array[StringName] = [&"aim_right", &"aim_left", &"aim_down", &"aim_up"]


func run() -> void:
	var level_id := _option("level", "ch6_harbor_plaza")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % level_id) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)   # 用右搖桿瞄準，不動使用者的滑鼠
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	var targets: Array[PropNode] = []
	for id in _option("props", "").split(",", false):
		var prop := _find(StringName(id))
		if prop == null:
			failures += 1
			push_error("[PropHits] %s 裡沒有擺設 %s" % [level_id, id])
		else:
			targets.append(prop)
	if not targets.is_empty():
		await _stand_by(targets[0])
		await wait(TITLE_CARD_TIME)
	for index in targets.size():
		await _hit(targets[index], index)
	await finish()


func _hit(prop: PropNode, index: int) -> void:
	await _stand_by(prop)
	await settle(12)
	capture("prop-hits-%d-before" % index)
	var center := prop.global_position + prop.data.size * 0.5
	var left := FIRE_SECONDS
	Input.action_press(&"shoot")
	while left > 0.0:
		_aim(center)
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
	Input.action_release(&"shoot")
	capture("prop-hits-%d-hit" % index)
	await wait(LOOK_SECONDS)
	capture("prop-hits-%d-after" % index)
	for action in AIM_ACTIONS:
		Input.action_release(action)


func _aim(at: Vector2) -> void:
	var aim := player.aim_origin().direction_to(at)
	for index in 4:
		var amount := (aim.x if index < 2 else aim.y) * (1.0 if index % 2 == 0 else -1.0)
		if amount > 0.01:
			Input.action_press(AIM_ACTIONS[index], amount)
		else:
			Input.action_release(AIM_ACTIONS[index])


func _stand_by(prop: PropNode) -> void:
	var gap := float(_option("stand", "60"))
	var x := prop.global_position.x - gap if gap >= 0.0 else prop.global_position.x + prop.data.size.x - gap
	player.global_position = Vector2(x, prop.global_position.y + prop.data.size.y * 0.5)   # 從擺設的高度落到它站的那一層
	player.velocity = Vector2.ZERO
	for frame in 90:
		await get_tree().physics_frame
		if player.is_on_floor():
			break
	snap_camera()


func _find(id: StringName) -> PropNode:
	for node in get_tree().get_nodes_in_group(PropNode.GROUP):
		if (node as PropNode).data.id == id:
			return node as PropNode
	return null


func _option(option: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % option):
			return arg.get_slice("=", 1)
	return fallback
