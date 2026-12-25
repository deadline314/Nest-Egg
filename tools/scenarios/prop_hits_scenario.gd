class_name PropHitsScenario
extends ScenarioBase
## 擺設打了會怎樣（BG-124）：主角站在每一件擺設旁邊，真的瞄準、開槍，拍反應與留下的痕跡。
## 用法（錄影）：python tools/remote_run.py movie --scenario=prop_hits --level=ch6_harbor_plaza --props=harbor_plaza__queue_barriers --seconds=12
## 設施（電話亭、門、閘門…，NE-662）用 --facilities=ch1_street/Checkpoint,ch1_street/Portal:road,ch1_vault/Gate：關卡/類別[:出入口樣式]，一件一件換關卡。
## --props 用逗號分隔，照順序打；--stand 是主角離擺設邊緣多遠（像素），預設 60，負數站在右邊。

const FIRE_SECONDS := 0.9
const LOOK_SECONDS := 1.1
const CLOSE_ZOOM := 4.0
const AIM_ACTIONS: Array[StringName] = [&"aim_right", &"aim_left", &"aim_down", &"aim_up"]


func run() -> void:
	var facilities := _option("facilities", "").split(",", false)
	if not facilities.is_empty():
		var entered := ""
		for index in facilities.size():
			var level_id := facilities[index].get_slice("/", 0)
			if level_id != entered:
				entered = level_id
				await _enter(level_id)
				await wait(TITLE_CARD_TIME)
			var look := _facility(facilities[index].get_slice("/", 1))
			if look == null:
				failures += 1
				push_error("[PropHits] 沒有設施 %s" % facilities[index])
				continue
			var area := look.global_transform * look.area
			print("SEGMENT %s start %d" % [facilities[index], Engine.get_frames_drawn()])
			await _hit(area, index, true)
			print("SEGMENT %s end %d marks %d" % [facilities[index], Engine.get_frames_drawn(), look.marks()])
		await finish()
		return
	await _run_props()


func _enter(level_id: String) -> void:
	if level != null:
		level.queue_free()
		await settle(4)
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


## 離主角最近的那一件：Checkpoint、Gate、Lift，或 Portal:road。
func _facility(kind: String) -> StruckLook:
	var best: StruckLook
	for look: StruckLook in level.find_children("*", "StruckLook", true, false):
		if not look.get_parent().is_visible_in_tree():
			continue
		var place := look.get_parent()
		while place.get_script() == null:   # 架上的槍沒有自己的程式，算武器架的
			place = place.get_parent()
		if String(place.get_script().get_global_name()) != kind.get_slice(":", 0) \
				or (place is Portal and (place as Portal).data.style != kind.get_slice(":", 1)):
			continue
		if best == null or look.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = look
	return best


func _run_props() -> void:
	var level_id := _option("level", "ch6_harbor_plaza")
	await _enter(level_id)
	var targets: Array[PropNode] = []
	for id in _option("props", "").split(",", false):
		var prop := _find(StringName(id))
		if prop == null:
			failures += 1
			push_error("[PropHits] %s 裡沒有擺設 %s" % [level_id, id])
		else:
			targets.append(prop)
	if not targets.is_empty():
		await _stand_by(_area(targets[0]))
		await wait(TITLE_CARD_TIME)
	for index in targets.size():
		await _hit(_area(targets[index]), index)
	await finish()


func _area(prop: PropNode) -> Rect2:
	return Rect2(prop.global_position, prop.data.size)


func _hit(area: Rect2, index: int, close := false) -> void:
	await _stand_by(area)
	if close:
		_look_at(area)
	await settle(12)
	capture("prop-hits-%d-before" % index)
	var center := area.get_center()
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


## 鏡頭停在主角和那件東西中間，拉近看清楚反應。
func _look_at(area: Rect2) -> void:
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.zoom = Vector2.ONE * CLOSE_ZOOM
	camera.global_position = Vector2((area.get_center().x + player.global_position.x) * 0.5, clampf(area.get_center().y, player.global_position.y - 70.0, player.global_position.y - 30.0))
	camera.reset_smoothing()


func _aim(at: Vector2) -> void:
	var aim := player.aim_origin().direction_to(at)
	for index in 4:
		var amount := (aim.x if index < 2 else aim.y) * (1.0 if index % 2 == 0 else -1.0)
		if amount > 0.01:
			Input.action_press(AIM_ACTIONS[index], amount)
		else:
			Input.action_release(AIM_ACTIONS[index])


func _stand_by(area: Rect2) -> void:
	var gap := float(_option("stand", "60"))
	var x := area.position.x - gap if gap >= 0.0 else area.end.x - gap
	player.global_position = Vector2(x, area.get_center().y)   # 從擺設的高度落到它站的那一層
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
