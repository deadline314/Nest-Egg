class_name ReadinessScenario
extends ScenarioBase
## 截圖情境（NE-584）：正式關卡裡，主角拿著每一種武器從平靜到看見敵人、待戰、敵人倒下後收起；
## 接著每一種敵人從巡邏、發現、進戰到失去目標。影格固定間隔，一定要加 --fixed-fps 60：
##   godot --path . --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=readiness --size=1920x1080
##     [--place=關卡檔:欄] [--weapons=rifle,melee_blade] [--enemies=grunt] [--frames=8]

const TILE := 16.0
const CROP := Vector2i(400, 400)

var _place := "ch1_street:40"
var _weapons: PackedStringArray = ["rifle"]
var _enemies: PackedStringArray = []
var _frames := 8
var _x := 0.0
var _floor := FLOOR_Y


func run() -> void:
	Settings.use_storage("user://readiness-scenario-settings.cfg")  # 不碰玩家的設定檔
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		var value := pair[1] if pair.size() > 1 else ""
		match pair[0]:
			"place": _place = value
			"weapons": _weapons = value.split(",", false)
			"enemies": _enemies = value.split(",", false)
			"frames": _frames = maxi(1, int(value))
	await _open()
	for id in _weapons:
		await _watch_player(id)
	for id in _enemies:
		await _watch_enemy(id)
	await finish()


func _open() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var parts := _place.split(":")
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % parts[0]) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	level.hud.visible = false
	Story._layer.offset = Vector2(0.0, -4000.0)  # 對講機的字幕會擋住畫面
	var column := int(parts[1])
	_x = (float(column) + 0.5) * TILE
	_floor = level._layout.floor_below(column, floori(player.global_position.y / TILE) - 3)
	await clear_enemies()
	await _stand(_x)
	await wait(TITLE_CARD_TIME)


func _stand(x: float) -> void:
	player.teleport_to(Vector2(x, _floor))
	player.velocity = Vector2.ZERO
	AimInput._last_stick_dir = Vector2.RIGHT
	snap_camera()
	await settle(20)


## 平靜一格、進戰連續幾格、待戰一格、敵人倒下後收起的幾格。
func _watch_player(id: String) -> void:
	var path := "res://data/weapons/%s.tres" % id
	if not ResourceLoader.exists(path):
		path = "res://data/weapons/melee/%s.tres" % id
	player.loadout.select(player.loadout.equip(load(path) as WeaponData))
	await _stand(_x)
	await wait(5.0)
	var shots: Array[Image] = [_shot(player)]
	var enemy := spawn_enemy("res://data/enemies/sweeper.tres", _x / TILE + 9.0, _floor)
	enemy.set_physics_process(false)
	await _until_combat()
	for i in _frames - 4:
		shots.append(_shot(player))
		await _frames_later(5)
	await wait(0.4)
	shots.append(_shot(player))
	enemy.queue_free()
	await wait(3.3)
	shots.append(_shot(player))
	await wait(0.35)
	shots.append(_shot(player))
	await wait(1.6)
	_save(shots, "ready_%s" % id)


func _until_combat() -> void:
	var left := 2.0
	while left > 0.0 and player._visual.rig.animator.readiness.calm >= 0.99:
		await get_tree().physics_frame
		left -= 1.0 / 60.0


## 巡邏兩格、發現連續幾格、待戰、失去目標張望與放下。
func _watch_enemy(id: String) -> void:
	# 主角停在敵人背後的遠處、看不到也不動，只留敵人自己從巡邏到失去目標。
	player.global_position = Vector2(_x + 520.0, _floor)
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var enemy := spawn_enemy("res://data/enemies/%s.tres" % id, _x / TILE, _floor)
	enemy.facing = -1
	var shots: Array[Image] = []
	level.camera.set_process(false)
	level.camera.set_physics_process(false)
	for i in 2:
		await wait(0.7)
		await _look_at(enemy)
		shots.append(_shot(enemy))
	enemy.raise_alert(enemy.global_position + Vector2(-60.0, 0.0), 1.6)
	for i in _frames - 5:
		await _frames_later(6)
		await _look_at(enemy)
		shots.append(_shot(enemy))
	await wait(1.5)
	for i in 3:
		await wait(0.45)
		await _look_at(enemy)
		shots.append(_shot(enemy))
	_save(shots, "enemy_%s" % id.get_file())
	level.camera.set_process(true)
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_INHERIT
	level.camera.set_physics_process(true)
	enemy.queue_free()
	await settle(3)


func _look_at(node: Node2D) -> void:
	level.camera.global_position = node.global_position + Vector2(0.0, -30.0)
	level.camera.reset_smoothing()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _frames_later(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _shot(node: Node2D) -> Image:
	var image := get_viewport().get_texture().get_image()
	var screen := get_viewport().get_final_transform() * (get_viewport().get_canvas_transform() * (node.global_position + Vector2(4.0, -30.0)))
	var from := Vector2i(clampi(int(screen.x) - CROP.x / 2, 0, image.get_width() - CROP.x), clampi(int(screen.y) - CROP.y / 2, 0, image.get_height() - CROP.y))
	return preload("res://tools/viewport_capture.gd").encode(image.get_region(Rect2i(from, CROP)), get_viewport().use_hdr_2d)


func _save(shots: Array[Image], file_name: String) -> void:
	var sheet := Image.create(CROP.x * shots.size(), CROP.y, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, CROP), Vector2i(i * CROP.x, 0))
	var path := out_dir.path_join(file_name + ".png")
	if sheet.save_png(path) != OK:
		failures += 1
		push_error("[ReadinessScenario] 無法儲存 %s" % path)
	print("saved %s" % path)
