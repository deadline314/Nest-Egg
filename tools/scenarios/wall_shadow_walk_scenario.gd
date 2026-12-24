extends GunfireScenario
## 牆上的影子跟不跟得上人（NE-657）：一個敵人在燈下走過去、跑回來、被打飛，鏡頭不動。
##   godot --path . --fixed-fps 60 --resolution 1920x1080 [--write-movie <檔案>.avi] res://tools/screenshot.tscn -- --out=<資料夾> --scenario=wall_shadow_walk
##     [--place=關卡檔:欄] [--enemies=grunt] [--view=2.6] [--quality=low|medium|high] [--count]
## 每一段開頭印「WALK 段落 frame=」。--count 不錄影，逐格讀輪廓圖，印出人在動而影子沒有重畫的格數；有一格就算失敗。
const TIERS := {"low": LightQuality.Tier.LOW, "medium": LightQuality.Tier.MEDIUM, "high": LightQuality.Tier.HIGH}
const HALF_WALK := 88.0

var _view := 2.6
var _count := false
var _shadows: WallShadows
var _enemy: Enemy
var _last_at := Vector2.INF
var _last_hash := 0
var _moving := 0
var _stale := 0


func run() -> void:
	_place = "ch1_warehouse:62"
	_read_arguments()
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--view="):
			_view = float(argument.trim_prefix("--view="))
		elif argument.begins_with("--quality="):
			Settings.set_light_quality(TIERS[argument.trim_prefix("--quality=")])
		elif argument == "--count":
			_count = true
	Enemy.activation_culling_enabled = false
	seed(657)
	await _open()
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		actor.queue_free()
	for prompt: Node in find_children("*", "WorldPrompt", true, false):
		(prompt as CanvasItem).hide()
	for node: Node in level.find_children("*", "Node2D", true, false):
		if node is Lamp:
			print("LAMP column=%d height=%.0f dead=%s" % [int(node.global_position.x / TILE), node.floor_y - node.global_position.y, node.dead])
			node.use_flicker(LampFlicker.STABLE, 0)
	_shadows = level.find_child("WallShadows", true, false) as WallShadows
	var camera := Camera2D.new()
	level.add_child(camera)
	camera.global_position = Vector2(_x, _floor - 40.0)
	camera.zoom = Vector2.ONE * _view
	camera.make_current()
	player.teleport_to(Vector2(_x - 190.0, _floor))
	for id in _enemies:
		_enemy = spawn_enemy("res://data/enemies/%s.tres" % id, (_x - HALF_WALK) / TILE, _floor)
		_enemy.health.setup(999, 0.0)
		_enemy.data = _enemy.data.duplicate()
		_enemy.data.detect_range = 0.0
		await settle(30)
		await _go("walk", 1, 1.0)
		await _go("run", -1, 2.2)
		print("WALK hit frame=%d" % Engine.get_frames_drawn())
		var blow := DamageInfo.create(1, Combat.Team.PLAYER, &"wall_shadow_walk")
		blow.knockback = Vector2(150.0, -120.0)
		blow.launch = LaunchData.new()
		_enemy.health.take_damage(blow)
		await _watch(70)
		_enemy.queue_free()
		await settle(4)
	if _count:
		print("WALL_SHADOW_STALE moving=%d stale=%d lights=%d" % [_moving, _stale, _shadows.active_lights()])
		failures += int(_moving == 0 or _stale > 0)
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await finish()


func _go(part: String, way: int, pace: float) -> void:
	print("WALK %s frame=%d" % [part, Engine.get_frames_drawn()])
	_enemy.data.move_speed *= pace
	_enemy.facing = way
	var left := 420
	while left > 0 and (_enemy.global_position.x - _x) * way < HALF_WALK:
		left -= 1
		_enemy.facing = way
		await _watch(1)


func _watch(frames: int) -> void:
	for i in frames:
		await RenderingServer.frame_post_draw
		if not _count or _shadows.silhouette() == null:
			continue
		var stamp := hash(_shadows.silhouette().get_image().get_data())
		# 飛出畫面之後輪廓圖裡沒有人，不算。
		if _last_at.is_finite() and absf(_enemy.global_position.x - _x) < 320.0 / _view and not _enemy.global_position.is_equal_approx(_last_at):
			_moving += 1
			_stale += int(stamp == _last_hash)
		_last_at = _enemy.global_position
		_last_hash = stamp
