class_name WetGroundScenario
extends ScenarioBase
## 濕地面（BG-105，原生 Forward+）：鏡頭對準主角出生點之後的第一盞亮著的場景燈，主角站在燈旁。
## 修前修後同一格：主角與鏡頭固定在同一個位置、雨的時鐘設成同一個時刻、亂數種子固定，之後逐格手動推進。
## 每區存連續 4 格、燈下的走道放大 2 倍。只依賴 Level、Lamp、RainLayer 的 _time／_drift／_update，修改前後的程式都能跑。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=wet_ground [--tag=before]

## 每一項：關卡 id，可加第二項指定對準哪個擺設（沒寫就對準出生點之後第一盞亮著的燈）。
const SPOTS := [["ch1_street"], ["ch1_booth_alley"], ["ch2_harbor_street"]]
const FRAMES := 4
const RAIN_TIME := 120.0
const STEP := 1.0 / 60.0

## 存檔的票號前綴（子類別換成自己的票）。
var prefix := "BG-105"


func run() -> void:
	var tag := "after"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for spot: Array in SPOTS:
		await _shoot(str(spot[0]), tag, StringName(spot[1]) if spot.size() > 1 else &"")
		await finish()
	print("WET_GROUND failures=%d" % failures)


func _shoot(id: String, tag: String, prop_id: StringName = &"") -> void:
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
	var spawn_x := player.global_position.x
	var prop: Node2D = null
	if prop_id != &"":
		for node in get_tree().get_nodes_in_group(PropNode.GROUP):
			if (node as Node2D).name == prop_id:
				prop = node
				break
	if prop_id == &"":
		for lamp in Lamp._all:
			if is_instance_valid(lamp) and not lamp.dead and lamp.global_position.x > spawn_x + 60.0 and (prop == null or lamp.global_position.x < prop.global_position.x):
				prop = lamp
	if prop == null:
		failures += 1
		push_error("[WetGroundScenario] %s 找不到亮著的燈" % id)
		return
	var layout: LevelLayout = level._layout
	var focus_x: float = prop.global_position.x + (((prop.get(&"data") as PropData).size.x * 0.5) if prop is PropNode else 0.0)
	var column := int((focus_x - 36.0) / layout.tile_size)
	# 從擺設那一列往下找地板：室內有天花板，從地圖頂端找會站到屋頂上。
	var start_row := maxi(4, int(prop.global_position.y / layout.tile_size))
	player.global_position = Vector2(column * layout.tile_size + 8.0, layout.floor_below(column, start_row) - 2.0)
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await wait(0.2)
	player.global_position = Vector2(column * layout.tile_size + 8.0, layout.floor_below(column, start_row) - 2.0)
	snap_camera()
	await wait(1.5)
	# 關卡鏡頭會朝準心（滑鼠）偏、有邊界與平滑，修前修後不一定停在同一格：換成一支固定在擺設旁的鏡頭。
	var level_camera := get_viewport().get_camera_2d()
	for node: Node in [level_camera, player]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	var fixed := Camera2D.new()
	fixed.zoom = level_camera.zoom if level_camera != null else Vector2.ONE
	fixed.global_position = Vector2(focus_x, player.global_position.y - 70.0).round()
	level.add_child(fixed)
	fixed.make_current()
	await settle(3)
	var rain: Node2D = level._rain
	if rain == null:
		failures += 1
		push_error("[WetGroundScenario] %s 沒有雨" % id)
		return
	rain.process_mode = Node.PROCESS_MODE_DISABLED
	rain.set(&"_time", RAIN_TIME)
	rain.set(&"_drift", 0.0)
	seed(1234)
	_prepare(level, prop, tag)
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
	var floor_y := player.global_position.y
	var a := to_screen * Vector2(focus_x - 150.0, floor_y - 70.0)
	var b := to_screen * Vector2(focus_x + 150.0, floor_y + 30.0)
	var crop := Rect2i(Vector2i(a), Vector2i(b - a)).intersection(Rect2i(Vector2i.ZERO, images[0].get_size()))
	for i in images.size():
		_save(images[i], prefix + "-%s%s-%s-%d" % [id, "-" + String(prop_id) if prop_id != &"" else "", tag, i])
	var zoom := images[0].get_region(crop)
	zoom.resize(crop.size.x * 2, crop.size.y * 2, Image.INTERPOLATE_NEAREST)
	_save(zoom, prefix + "-%s%s-%s-zoom" % [id, "-" + String(prop_id) if prop_id != &"" else "", tag])
	print("WET_GROUND %s %s lamp at %s crop %s" % [id, tag, prop.global_position, crop])
	await _after(images, prop, id, tag)


## 子類別的掛鉤：開始推進雨之前（例如修前關掉某個效果），與拍完之後（另外的放大或時刻）。
func _prepare(_level: Level, _prop: Node2D, _tag: String) -> void:
	pass


func _after(_images: Array[Image], _prop: Node2D, _id: String, _tag: String) -> void:
	pass


func _save(raw: Image, file_name: String) -> void:
	var image := preload("res://tools/viewport_capture.gd").encode(raw, get_viewport().use_hdr_2d)
	var path := out_dir.path_join(file_name + ".png")
	if image.save_png(path) != OK:
		failures += 1
		push_error("[WetGroundScenario] 無法儲存 %s" % path)
