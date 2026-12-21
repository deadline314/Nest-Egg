class_name BossSharedRulesScenario
extends ScenarioBase
## 所有頭目共用的兩條規則各拍一次（NE-560）：
##   衝撞的紅線——有撲咬／衝撞的頭目在自己場地的好幾個位置定在預兆最後一格，拍有線與沒線各一張，明暗與長度另記 lines.csv；
##   鏡頭往下帶到頭目腳下——玩家站上比頭目高的每一種平台，走動加跳躍一段時間，逐格記鏡頭與兩人的畫面位置到 camera.csv，各拍一張。
## 只看其中一種：--only=lines 或 --only=camera。

const TILE := 16.0
const LINE_AT := 0.97
## 平台離頭目腳下多高算「站得比他高」（和鏡頭的 below_watch_range 同一個範圍）。
const RISE := Vector2(20.0, 120.0)
const REACH_TILES := 18

var shots := false
var only_boss := ""
var _lines: PackedStringArray = ["boss,move,spot,x0,x1,y"]
var _camera: PackedStringArray = ["boss,rise,rule,frame,grounded,cam_y,floor_goal,player_y,boss_y,state"]


func run() -> void:
	seed(560)
	Story.auto_skip = true
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg == "--shots":
			shots = true
		elif arg.begins_with("--boss="):
			only_boss = arg.trim_prefix("--boss=")
	for fight in BossJump.load_fights():
		if only_boss != "" and not str(fight["boss"]).contains(only_boss):
			continue
		await _open(fight)
		var boss := _find(str(fight["boss"]))
		if boss == null:
			failures += 1
			push_error("[BossSharedRules] %s 裡找不到 %s" % [fight["level"], fight["boss"]])
			continue
		if only != "camera":
			await _shoot_lines(boss)
		if only != "lines":
			await _watch_camera(boss)
		level.queue_free()
		level = null
		await settle(4)
	_save("lines.csv", _lines)
	_save("camera.csv", _camera)
	Story.auto_skip = false
	await finish()


func _open(fight: Dictionary) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(str(fight["level"])) as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	player.health.setup(9999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	if _find(str(fight["boss"])) == null:
		BossJump.spawn_unplaced(level, fight)
	if level.hud != null and level.hud.quest_guidance != null:
		level.hud.quest_guidance.visible = false
	await wait(TITLE_CARD_TIME)


func _find(id: String) -> PatternBoss:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var boss := node as PatternBoss
		if boss != null and boss.data != null and String(boss.data.id) == id:
			return boss
	return null


func _save(file_name: String, rows: PackedStringArray) -> void:
	var file := FileAccess.open(out_dir.path_join(file_name), FileAccess.WRITE)
	file.store_string("\n".join(rows))
	file.close()


func _shoot_lines(boss: PatternBoss) -> void:
	var move: StringName = &""
	for id: StringName in boss.pattern.moves:
		if StringName(boss.pattern.moves[id]["kind"]) == &"lunge":
			move = id
			break
	if move == &"":
		return
	var home := boss.global_position
	var spot := 0
	for offset: int in [-22, -16, -10, -5, 0, 6, 12, 18]:
		var at := home + Vector2(offset * TILE, 0.0)
		if not _stands(at) or not _stands(at + Vector2(-70.0, 0.0)):
			continue
		boss.global_position = at
		player.teleport_to(at + Vector2(-90.0, 0.0))
		boss._wake()
		await wait(0.1)
		boss.fsm.transition(&"idle")
		boss._anchor = at
		boss._move_id = move
		boss.fsm.transition(&"windup")
		snap_camera()
		for i in 12:
			boss._telegraph_left = boss.telegraph_seconds(move) * (1.0 - LINE_AT)
			boss.global_position = at
			await get_tree().physics_frame
		boss._telegraph_left = boss.telegraph_seconds(move) * (1.0 - LINE_AT)
		boss.set_physics_process(false)
		boss.queue_redraw()
		get_tree().paused = true
		await _shot("line_%s_%d_on" % [boss.data.id, spot])
		var from := boss.get_global_transform_with_canvas().origin
		var to_x := from.x + (boss._lunge_end_x - boss.global_position.x) * (get_viewport().get_camera_2d() as LevelCamera).zoom.x
		_lines.append("%s,%s,%d,%.1f,%.1f,%.1f" % [boss.data.id, move, spot, from.x, to_x, from.y])
		boss.fsm.current = &"idle"
		boss.queue_redraw()
		await _shot("line_%s_%d_off" % [boss.data.id, spot])
		get_tree().paused = false
		boss.set_physics_process(true)
		spot += 1
	boss.global_position = home
	boss._anchor = home
	boss.fsm.transition(&"idle")


func _shot(file_name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	capture(file_name)


## 這裡腳下是同一層地面，而且沒有被牆或箱子占住。
func _stands(at: Vector2) -> bool:
	var surface := _surface(at.x, at.y - 6.0, at.y + 8.0)
	return absf(surface - at.y) < 4.0 and _clear(at)


func _clear(at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at + Vector2(0.0, -20.0)
	query.collision_mask = Layers.WORLD
	return player.get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


func _surface(x: float, top: float, bottom: float) -> float:
	var ray := PhysicsRayQueryParameters2D.create(Vector2(x, top), Vector2(x, bottom), Layers.SOLID)
	var hit := player.get_world_2d().direct_space_state.intersect_ray(ray)
	return (hit["position"] as Vector2).y if not hit.is_empty() else INF


## 每一種高度挑離頭目最近的一處。
func _platforms(floor_at: Vector2) -> Dictionary[int, Vector2]:
	var found: Dictionary[int, Vector2] = {}
	for i in REACH_TILES * 2 + 1:
		var column := (i + 1) / 2 * (1 if i % 2 == 1 else -1)
		var x := floor_at.x + column * TILE
		for rise in range(int(RISE.x), int(RISE.y) + 1, 4):
			var y := _surface(x, floor_at.y - rise - 3.0, floor_at.y - rise + 2.0)
			if is_finite(y):
				var key := roundi(floor_at.y - y)
				if not found.has(key) and _clear(Vector2(x, y)) and _surface(x - 12.0, y - 3.0, y + 3.0) == y and _surface(x + 12.0, y - 3.0, y + 3.0) == y:
					found[key] = Vector2(x, y)
	return found


func _watch_camera(boss: PatternBoss) -> void:
	var home := boss.global_position
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var range_kept := camera.tuning.below_watch_range
	var spots := _platforms(home)
	print("%s 可以站得比他高：%s" % [boss.data.id, spots])
	for rise: int in spots:
		for rule: int in [0, 1]:
			_press(&"aim_right", rule == 0)
			_press(&"aim_up", rule == 1)
			boss.global_position = home
			boss.velocity = Vector2.ZERO
			boss._wake()
			player.teleport_to(spots[rise])
			await get_tree().physics_frame
			snap_camera()
			camera._floor_look = 0.0
			for i in (223 if shots else 480):
				var beat := i % 120
				_press(&"move_left", beat >= 20 and beat < 32)
				_press(&"move_right", beat >= 60 and beat < 72)
				_press(&"jump", beat >= 90 and beat < 104)
				await get_tree().physics_frame
				var view := get_viewport().get_canvas_transform()
				_camera.append("%s,%d,%d,%d,%d,%.2f,%.1f,%.1f,%.1f,%s" % [boss.data.id, rise, rule, i, int(player.is_on_floor()), camera.get_screen_center_position().y, camera._floor_goal,
						(view * player.global_position).y, (view * boss.global_position).y, boss.fsm.current])
				if shots and (i == 208 or i == 222):
					await _shot("cam_%s_%d_%d_%d" % [boss.data.id, rise, rule, i])
	for action: StringName in [&"move_left", &"move_right", &"jump", &"aim_right", &"aim_up"]:
		Input.action_release(action)
	camera.tuning.below_watch_range = range_kept


func _press(action: StringName, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)
