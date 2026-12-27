extends "res://tools/scenarios/gun_walk_scenario.gd"
## 槍口火的根部有沒有貼住槍口（NE-699）：每把槍各打三發，前兩格各拍一張放大的正常畫面和一張量測圖。
## 量測圖把槍看得見的金屬塗成洋紅、黑的外框和槍口的洞塗成藍的、背後蓋黑，讀圖的工具才分得出槍和火：python tools/muzzle_gap.py <資料夾>
##   godot --path . --fixed-fps 60 --resolution 1280x720 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=muzzle_gap [--weapons=pistol,enemy:grunt]
## 印「GAP 名字 發 格 槍口的畫面座標 角度 一像素多大」。敵人的槍寫 enemy:敵人 id。

const CAPTURE := preload("res://tools/viewport_capture.gd")
const KEYED := "shader_type canvas_item; render_mode unshaded; void fragment() { vec4 gun = texture(TEXTURE, UV); COLOR = vec4(step(0.2, max(gun.r, max(gun.g, gun.b))), 0.0, 1.0, step(0.5, gun.a)); }"
const SHOTS := 3
const FRAMES := 2
const HALF := Vector2i(300, 130)  ## 裁哪一塊：槍口左右、上下各幾個畫面像素


func _read_arguments() -> void:
	_view = 4.0
	_weapons = ["pistol", "smg", "rifle", "spread", "spread:shotgun_fire", "spread:shotgun_choke", "spread:shotgun_arc", "spread:slug", "spread:rifle_long", "launcher", "laser", "railgun", "mech_cannon",
			"enemy:grunt", "enemy:elite_grunt", "enemy:sweeper", "enemy:sniper", "enemy:heavy_gunner", "enemy:mortar"]
	super._read_arguments()


## 先把正常的畫面全部拍完：塗過洋紅的槍不會變回來。
func _walk(id: String) -> void:
	await _take(id, false)
	if id == _weapons[-1]:
		for each in _weapons:
			await _take(each, true)


func _take(id: String, keyed: bool) -> void:
	await clear_enemies()
	Fx.marks().clear()
	await _stand()
	var foe: Enemy
	var ride: Vehicle
	if id.begins_with("enemy:"):
		foe = spawn_enemy("res://data/enemies/%s.tres" % id.trim_prefix("enemy:"), _x / TILE + 5.0, _floor)
		foe.facing = -1
		await get_tree().create_timer(0.3).timeout
		foe.set_physics_process(false)
		player.health.setup(99999, 0.0)
	elif id == "mech_cannon":
		ride = await _ride()
	else:
		player.loadout.select(player.loadout.equip(_weapon(id)))
		player.loadout.refill_all()
	AimInput._last_stick_dir = Vector2.RIGHT
	await wait(0.6)
	var cover := _cover(foe, ride) if keyed else []
	for shot in SHOTS:
		await _shot(id, shot, foe, ride, keyed)
	for node: Node in cover:
		node.queue_free()
	if ride != null:
		AimInput.set_virtual_gamepad(ride, false)
		player.dismount_vehicle(false)
		ride.queue_free()


func _gun(foe: Enemy) -> Sprite2D:
	return (foe.rig if foe != null else player._visual.rig)._weapon_sprite


## 背後蓋黑、槍塗成洋紅、火畫在最上面。回傳用完要拿掉的東西。
func _cover(foe: Enemy, ride: Vehicle) -> Array:
	var black := Polygon2D.new()
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	black.material = unlit
	black.color = Color.BLACK
	black.polygon = [Vector2(-900, -900), Vector2(900, -900), Vector2(900, 900), Vector2(-900, 900)]
	black.z_as_relative = false
	black.z_index = 3000
	black.position = _camera.global_position
	level.add_child(black)
	Fx.sprites().z_as_relative = false
	Fx.sprites().z_index = 3600
	if ride == null:
		var gun := _gun(foe)
		var shader := Shader.new()
		shader.code = KEYED
		var paint := ShaderMaterial.new()
		paint.shader = shader
		gun.material = paint
		gun.z_as_relative = false
		gun.z_index = 3500
	return [black]


## 等到有一團跟著槍口的火。
func _wait_for_flame(most: int) -> void:
	var field := Fx.sprites()
	for i in most:
		for k in field._capacity:
			if field._life[k] > 0.0 and field._follow[k].is_valid():
				return
		await get_tree().process_frame


func _shot(id: String, shot: int, foe: Enemy, ride: Vehicle, keyed: bool) -> void:
	_camera.global_position = (_gun(foe).global_position if ride == null else ride.global_position + Vector2(0.0, -24.0)) + Vector2(26.0 if foe == null else -26.0, 0.0)
	_camera.reset_smoothing()
	await wait(0.5)
	Fx.sprites().clear()
	if foe != null:
		foe.set_physics_process(true)  # 讓他自己瞄準、自己開火
		await _wait_for_flame(420)
	else:
		_hold(&"shoot", true)
		await _wait_for_flame(120)
	for frame in FRAMES:
		var before := _gun(foe).global_transform  # 畫出來的槍晚一個物理格
		await RenderingServer.frame_post_draw
		var canvas := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
		var at := canvas * (ride._muzzle() if ride != null else foe._muzzle() if foe != null else player.drawn_muzzle())
		var corner := (Vector2i(at) - HALF).clampi(0, 100000)
		var image := get_viewport().get_texture().get_image().get_region(Rect2i(corner, HALF * 2))
		var name := "%s_%d_%d%s" % [id.replace(":", "-"), shot, frame, "_key" if keyed else ""]
		CAPTURE.encode(image, get_viewport().use_hdr_2d).save_png(out_dir.path_join(name + ".png"))
		at -= Vector2(corner)
		print("GAP %s %.2f %.2f %.4f %.3f" % [name, at.x, at.y, 0.0 if ride != null or frame == 0 else before.x.angle(), canvas.get_scale().x])
	_hold(&"shoot", false)
	if foe != null:
		foe.set_physics_process(false)
