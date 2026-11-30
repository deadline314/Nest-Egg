class_name WatchdogGlareScenario
extends ScenarioBase
## 看門狗貼近玩家時的白色過曝來源（NE-484）：正式第一章倉庫，看門狗定住在原地，玩家在固定距離，
## 逐一關掉「玩家身上的光」「槍燈」「受傷閃白」再拍，量看門狗與玩家範圍內線性 HDR 三色版都 > 0.92 的像素比例。
## 每張印一行 METRIC JSON。用法：godot --path . res://tools/screenshot.tscn -- --out=/絕對路徑 --scenario=watchdog_glare

const LEVEL := "res://data/levels/ch1_warehouse.tres"

var _dog: PatternBoss


func run() -> void:
	seed(484)
	Enemy.activation_culling_enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(9999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is PatternBoss:
			_dog = node
		else:
			node.queue_free()
	if _dog == null:
		failures += 1
		await finish()
		return
	await wait(TITLE_CARD_TIME)
	_dog.call(&"_wake")
	await wait(1.5)
	var light: PointLight2D = player.get("_light")
	var weapon_light: WeaponLight = player.get("_weapon_light")
	for gap: float in [160.0, 60.0, 30.0, 0.0]:
		_place(gap)
		await _settle_still()
		await _shot("NE-484-glare-%03d-all" % int(gap))
		light.enabled = false
		await _settle_still()
		await _shot("NE-484-glare-%03d-no_self_light" % int(gap))
		light.enabled = true
		weapon_light.set_active(false)
		await _settle_still()
		await _shot("NE-484-glare-%03d-no_weapon_light" % int(gap))
		weapon_light.set_active(true)
	# 受傷閃白：同一個位置讓玩家真的被撞一下，拍閃白那一格。
	_place(0.0)
	await _settle_still()
	var info := DamageInfo.create(1, Combat.Team.ENEMY, &"watchdog_contact")
	info.ignore_invulnerability = true
	player.health.take_damage(info)
	await RenderingServer.frame_post_draw
	await _shot("NE-484-glare-000-hurt_flash", false)
	await finish()


## 看門狗停在狗屋，玩家站在牠口鼻前 gap 像素（0＝疊在頭上）；兩個都不動。
func _place(gap: float) -> void:
	_dog.set_physics_process(false)
	_dog.facing = -1
	var snout := _dog.global_position.x - 58.0
	player.global_position = Vector2(snout - gap, _dog.anchor().y)
	player.velocity = Vector2.ZERO
	player.facing = 1
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera != null:
		var point := Vector2(_dog.global_position.x - 40.0, _dog.anchor().y - 56.0)
		camera.release_presentation_focus(self)
		camera.acquire_presentation_focus(self, point)
		camera.global_position = point


func _settle_still() -> void:
	await settle(12)


func _shot(file_name: String, wait_frame := true) -> void:
	if wait_frame:
		await RenderingServer.frame_post_draw
	capture(file_name)
	var raw := get_viewport().get_texture().get_image()
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var screen := Rect2(Vector2.ZERO, Vector2(raw.get_width(), raw.get_height()))
	var result := {"shot": file_name}
	for key: String in ["dog", "player"]:
		var rect := (to_screen * (_dog.prompt_obstacle_rect() if key == "dog" else player.prompt_obstacle_rect())).intersection(screen)
		var white := 0
		var total := 0
		for y in range(int(rect.position.y), int(rect.end.y), 2):
			for x in range(int(rect.position.x), int(rect.end.x), 2):
				var c := raw.get_pixel(x, y)
				total += 1
				if minf(c.r, minf(c.g, c.b)) > 0.92:
					white += 1
		result[key] = snappedf(float(white) / maxi(1, total), 0.0001)
	print("METRIC %s" % JSON.stringify(result))
