class_name HitOutlineSheetScenario
extends ScenarioBase
## 全部敵人的受擊範圍對照（NE-599）：每一格是一種敵人，紅色虛框＝原本的長方形，青色＝現在真的打得中的地方。
## 用法：screenshot.tscn -- --out=<資料夾> --scenario=hit_outline_sheet，再用 --clip 拍子彈從腿間穿過與打到腿的短片。

## 短片的每一發：敵人、瞄的地方（相對腳底）、角度、鏡頭倍率。
const CLIP: Array[Array] = [
	["grunt", Vector2(0, -36), 0.0, 4.6],
	["grunt", Vector2(0, -9), 0.0, 4.6],
	["slasher", Vector2(10.3, -25.8), 70.0, 4.6],
	["ch2_escort", Vector2(10.3, -26.8), 70.0, 4.6],
	["reclaimer", Vector2(0, -30), 0.0, 4.2],
]

var _shown: Enemy
var _camera: Camera2D


func run() -> void:
	Enemy.activation_culling_enabled = false
	if "--clip" in OS.get_cmdline_user_args():
		await _clip()
	else:
		await _sheet()
	await finish()


## 一隻一張，交給 python 拼成一張；檔名就是敵人 id。
func _sheet() -> void:
	await open_arena("res://data/lighting/neutral.tres", 12.0)
	player.visible = false
	var marks := Node2D.new()
	marks.z_index = 4000
	marks.z_as_relative = false
	marks.draw.connect(func() -> void: _draw_marks(marks))
	level.add_child(marks)
	for file in DirAccess.get_files_at("res://data/enemies"):
		await clear_enemies()
		place_player(6.0)
		_shown = spawn_enemy("res://data/enemies/" + file, 12.0)
		await wait(0.5)
		for frame in 600:  # 躲在下面的先等牠出來
			if _shown.hurtbox.enabled:
				break
			await get_tree().physics_frame
		if _shown.hurtbox.outline == null:
			continue
		_shown.process_mode = Node.PROCESS_MODE_DISABLED
		var area := _shown.hurtbox.outline.bounds()
		for corner in _shown.hurtbox.corners():
			area = area.expand(corner)
		_look(area.get_center(), minf(9.0, 230.0 / maxf(area.size.x * 0.6, area.size.y)))
		marks.queue_redraw()
		await settle(4)
		capture(file.get_basename())


func _draw_marks(on: Node2D) -> void:
	if not is_instance_valid(_shown):
		return
	for shape in _shown.hurtbox.outline.shapes():
		if not Geometry2D.triangulate_polygon(shape).is_empty():
			on.draw_colored_polygon(shape, Color(Palette.CYAN, 0.45))
	for box: Hurtbox in [_shown.hurtbox] + _shown.hurtbox.parts:
		var corners := box.corners()
		if box.enabled:
			corners.append(corners[0])
			on.draw_polyline(corners, Palette.DANGER, 0.7)


## 自己的鏡頭：關卡的鏡頭會追著主角跑。
func _look(at: Vector2, zoom: float) -> void:
	if _camera == null:
		_camera = Camera2D.new()
		level.add_child(_camera)
	_camera.zoom = Vector2.ONE * zoom
	_camera.global_position = at
	_camera.make_current()
	_camera.reset_smoothing()
	_camera.reset_physics_interpolation()


## 近拍：每一發先慢動作、再用原速重來一次。子彈該停在身體上，沒碰到身體的就飛過去。
func _clip() -> void:
	await open_arena("res://data/lighting/neutral.tres", 12.0)
	player.visible = false
	place_player(6.0)
	var spec := load("res://data/projectiles/rifle_shot.tres") as ProjectileSpec
	for shot in CLIP:
		await clear_enemies()
		seed(599)
		var enemy := spawn_enemy("res://data/enemies/%s.tres" % shot[0], 14.0)
		enemy.data = enemy.data.duplicate()
		enemy.data.detect_range = 0.0
		enemy.data.move_speed = 0.0
		enemy.health.setup(9999, 0.0)
		_look(enemy.global_position + Vector2(0, -26), shot[3])
		await wait(0.3)
		var way := Vector2.RIGHT.rotated(deg_to_rad(shot[2]))
		for speed: float in [0.12, 1.0]:
			Engine.time_scale = speed
			var before := enemy.health.current
			ProjectilePool.spawn(spec, enemy.global_position + (shot[1] as Vector2) - way * 80.0, way, Combat.Team.PLAYER)
			await get_tree().create_timer(1.8 if speed < 1.0 else 0.7, true, false, true).timeout
			print("SHOT %s speed=%.2f damage=%d" % [shot, speed, before - enemy.health.current])
			Engine.time_scale = 1.0
