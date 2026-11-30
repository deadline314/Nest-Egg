class_name RainContactScenario
extends ScenarioBase
## 雨和世界的接觸（BG-104，原生 Forward+）：鏡頭對準會擋雨的擺設（攤車、捲門雨遮、熱飲亭），主角站在旁邊的雨裡。
## 修前修後同一格：主角與鏡頭固定在同一個位置、雨的時鐘設成同一個時刻、亂數種子固定，之後逐格手動推進。
## 每區存連續 4 格、擺設附近放大 3 倍。只依賴 Level、RainLayer 的 _time／_drift／_update，修改前後的程式都能跑。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=rain_contact [--tag=before]

const SPOTS := [["ch1_street", "harbor_street__fish_cart"], ["ch1_booth_alley", "anchor_phone_booth__shutter_graffiti"],
		["ch2_harbor_street", "harbor_street__fish_cart"], ["ch6_harbor_plaza", "harbor_plaza__hot_drink_kiosk"]]
const FRAMES := 4
const RAIN_TIME := 120.0
const STEP := 1.0 / 60.0


func run() -> void:
	var tag := "after"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for spot: Array in SPOTS:
		await _shoot(str(spot[0]), StringName(spot[1]), tag)
		await finish()
	print("RAIN_CONTACT failures=%d" % failures)


func _shoot(id: String, prop_id: StringName, tag: String) -> void:
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % id) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	level._lighting._lightning_gap = 1.0e9
	var prop: Node2D = null
	for node in get_tree().get_nodes_in_group(PropNode.GROUP):
		if (node as Node2D).name == prop_id:
			prop = node
			break
	if prop == null:
		failures += 1
		push_error("[RainContactScenario] %s 找不到擺設 %s" % [id, prop_id])
		return
	var layout: LevelLayout = level._layout
	var column := int((prop.global_position.x - 56.0) / layout.tile_size)
	player.global_position = Vector2(column * layout.tile_size + 8.0, layout.floor_below(column, 4) - 2.0)
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await wait(0.2)
	player.global_position = Vector2(column * layout.tile_size + 8.0, layout.floor_below(column, 4) - 2.0)
	snap_camera()
	await wait(1.5)
	# 關卡鏡頭會朝準心（滑鼠）偏、有邊界與平滑，修前修後不一定停在同一格：換成一支固定在擺設旁的鏡頭。
	var level_camera := get_viewport().get_camera_2d()
	for node: Node in [level_camera, player]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	var fixed := Camera2D.new()
	fixed.zoom = level_camera.zoom if level_camera != null else Vector2.ONE
	fixed.global_position = Vector2(prop.global_position.x + 40.0, player.global_position.y - 70.0).round()
	level.add_child(fixed)
	fixed.make_current()
	await settle(3)
	var rain: Node2D = level._rain
	if rain == null:
		failures += 1
		push_error("[RainContactScenario] %s 沒有雨" % id)
		return
	rain.process_mode = Node.PROCESS_MODE_DISABLED
	rain.set(&"_time", RAIN_TIME)
	rain.set(&"_drift", 0.0)
	seed(1234)
	# 先推一秒，讓水花、滴水都已經在進行中，再開始拍。
	for i in 60:
		rain.call(&"_update", STEP)
		await RenderingServer.frame_post_draw
	var images: Array[Image] = []
	for i in FRAMES:
		rain.call(&"_update", STEP)
		await RenderingServer.frame_post_draw
		images.append(get_viewport().get_texture().get_image())
	var viewport := get_viewport()
	var to_screen := viewport.get_final_transform() * viewport.get_canvas_transform()
	var size: Vector2 = (prop.get(&"data") as PropData).size
	var a := to_screen * (prop.global_position + Vector2(-50.0, -30.0))
	var b := to_screen * (prop.global_position + size + Vector2(30.0, 20.0))
	var crop := Rect2i(Vector2i(a), Vector2i(b - a)).intersection(Rect2i(Vector2i.ZERO, images[0].get_size()))
	for i in images.size():
		_save(images[i], "BG-104-%s-%s-%d" % [id, tag, i])
	var zoom := images[0].get_region(crop)
	zoom.resize(crop.size.x * 2, crop.size.y * 2, Image.INTERPOLATE_NEAREST)
	_save(zoom, "BG-104-%s-%s-zoom" % [id, tag])
	print("RAIN_CONTACT %s %s prop at %s crop %s" % [id, tag, prop.global_position, crop])


func _save(raw: Image, file_name: String) -> void:
	var image := preload("res://tools/viewport_capture.gd").encode(raw, get_viewport().use_hdr_2d)
	var path := out_dir.path_join(file_name + ".png")
	if image.save_png(path) != OK:
		failures += 1
		push_error("[RainContactScenario] 無法儲存 %s" % path)
