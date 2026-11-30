class_name RainLookScenario
extends ScenarioBase
## 雨的畫面驗收（BG-103，原生 Forward+）：使用者最常看到的三個地方（第一章港區街道夜、電話亭巷、第二章白天的港區街道）
## 加上第六章港區廣場（暴雨），每區：
##   - 連續 4 格（約 60 fps 的相鄰影格），看雨絲的長短、粗細、遠近與動態
##   - 主角附近的放大（判讀：主角附近的雨不能比修改前搶眼）
##   - 量「雨讓主角附近變亮多少」：同一格開雨與關雨各拍 4 格平均相減，只算主角周圍的方框
## 只依賴 Level 與 Player，修改前後的程式都能跑（--tag=before／after 決定檔名）。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=rain_look [--tag=after]

const LEVELS := ["ch1_street", "ch1_booth_alley", "ch2_harbor_street", "ch6_harbor_plaza"]
const FRAMES := 16
const SAVED := 4
## 主角周圍的方框（世界座標，相對腳底）。
const PLAYER_BOX := Rect2(-28.0, -60.0, 56.0, 64.0)


func run() -> void:
	var tag := "after"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for id: String in LEVELS:
		await _open(id)
		await _shoot(id, tag)
		await finish()
	print("RAIN_LOOK failures=%d" % failures)


func _open(id: String) -> void:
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
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(TITLE_CARD_TIME)
	while UiLayers.presentation_busy(get_tree()):
		await wait(0.2)
	await wait(3.0)
	# 鏡頭與主角停住，開雨與關雨才是同一格。
	for node: Node in [get_viewport().get_camera_2d(), player]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	await settle(3)


func _shoot(id: String, tag: String) -> void:
	var rained := await _frames()
	for i in SAVED:
		_save(rained[i], "BG-103-%s-%s-%d" % [id, tag, i])
	_save(_crop_player(rained[0]), "BG-103-%s-%s-zoom" % [id, tag])
	var rain_nodes := _rain_nodes()
	for node in rain_nodes:
		node.visible = false
	var dry := await _frames()
	for node in rain_nodes:
		node.visible = true
	_save(dry[0], "BG-103-%s-%s-dry" % [id, tag])
	var near := _box_lift(rained, dry, _player_rect(rained[0]))
	var whole := _box_lift(rained, dry, Rect2i(0, 0, rained[0].get_width(), rained[0].get_height()))
	print("RAIN_LOOK %s %s rain lift near player %.4f, whole frame %.4f (luma, 0-1)" % [id, tag, near, whole])


## 雨的節點：天氣的雨與（修改前才有的）前景雨簾；關掉它們就是「沒有雨」的同一格。
func _rain_nodes() -> Array[CanvasItem]:
	var nodes: Array[CanvasItem] = []
	if level._rain != null:
		nodes.append(level._rain)
	var foreground: Node = level.get("_foreground")
	if foreground != null and foreground.get("_curtain") != null:
		nodes.append(foreground.get("_curtain"))
	return nodes


## 連續幾格（先全部讀回來再存檔，存檔很慢，邊拍邊存就不是相鄰的影格了）。
func _frames() -> Array[Image]:
	var images: Array[Image] = []
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		images.append(get_viewport().get_texture().get_image())
	return images


func _save(raw: Image, file_name: String) -> void:
	var image := preload("res://tools/viewport_capture.gd").encode(raw, get_viewport().use_hdr_2d)
	var path := out_dir.path_join(file_name + ".png")
	if image.save_png(path) != OK:
		failures += 1
		push_error("[RainLookScenario] 無法儲存 %s" % path)


func _player_rect(image: Image) -> Rect2i:
	var viewport := get_viewport()
	var to_screen := viewport.get_final_transform() * viewport.get_canvas_transform()
	var a := to_screen * (player.global_position + PLAYER_BOX.position)
	var b := to_screen * (player.global_position + PLAYER_BOX.end)
	return Rect2i(Vector2i(a), Vector2i(b - a)).intersection(Rect2i(0, 0, image.get_width(), image.get_height()))


## 主角周圍放大：方框外擴一倍、放大成 3 倍（最近鄰），看清楚雨絲與主角的關係。
func _crop_player(raw: Image) -> Image:
	var rect := _player_rect(raw).grow_individual(56, 40, 56, 24).intersection(Rect2i(0, 0, raw.get_width(), raw.get_height()))
	var crop := raw.get_region(rect)
	crop.resize(rect.size.x * 3, rect.size.y * 3, Image.INTERPOLATE_NEAREST)
	return crop


## 方框裡「有雨」比「沒雨」平均亮多少（線性 HDR 轉 sRGB 後的 Rec.709 luma，幾格平均）。
static func _box_lift(rained: Array[Image], dry: Array[Image], rect: Rect2i) -> float:
	var total := 0.0
	var count := 0
	for i in rained.size():
		for y in range(rect.position.y, rect.end.y, 2):
			for x in range(rect.position.x, rect.end.x, 2):
				var a := rained[i].get_pixel(x, y).linear_to_srgb()
				var b := dry[i].get_pixel(x, y).linear_to_srgb()
				total += (0.2126 * (a.r - b.r) + 0.7152 * (a.g - b.g) + 0.0722 * (a.b - b.b))
				count += 1
	return total / maxf(1.0, count)
