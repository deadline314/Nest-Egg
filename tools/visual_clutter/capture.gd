extends Node
## 畫面雜亂度的固定位置截圖（BG-114）：照 data/staging/clutter_views.json 的位置，用遊戲自己的鏡頭拍，交給 measure.py 量。
##   python tools/comfyui/gpu_lock.py -- <godot> --path . --fixed-fps 60 res://tools/visual_clutter/capture.tscn -- --out=<資料夾> [--levels=ch1_street,ch2_market]
## 找某一塊是哪一層畫的：--only=fish 只拍一個位置，--hide=Rain,FogLayer 藏起這些名字的節點，--tree 印出場景裡的節點與座標。
## 拍別的位置（例如每一件部件旁邊站著主角）：--views=<同格式的 json>；--still 只拍給人看的那張，不拍量測用的七張。
## --dark 拍之前關掉離主角最近的一盞路燈（開燈／關燈對照）。
## --without=FacadeGlow,doc_echo_flyer 每一格照常拍完後，逐一拿掉這幾樣再各拍一張（節點名稱，或擺設與拾取物的 id）：<關卡>__<位置>__no_<名稱>.png。
## 每一格存：<關卡>__<位置>.png（給人看的畫面：主角、人物、拾取物都在；敵人與 HUD 不在，敵人每次站的地方不一樣）
##          <關卡>__<位置>__0～6.png（量測用：主角不在、隔 0.2 秒一張，measure.py 取中位數濾掉雨滴與閃爍）
## 與 views.json（每一格腳底在畫面的哪一列、鏡頭倍率）。只有開發工具用，不進遊戲。

const Capture := preload("res://tools/viewport_capture.gd")
const VIEWS := "res://data/staging/clutter_views.json"
const SETTLE_FRAMES := 90
const SAMPLES := 7
const SAMPLE_GAP := 12

var _out := ""
var _record := {}
var _only_view := ""
var _hide := PackedStringArray()
var _tree := false
var _still := false
var _dark := false
var _without := PackedStringArray()


func _ready() -> void:
	var only := PackedStringArray()
	var source := VIEWS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--levels="):
			only = arg.trim_prefix("--levels=").split(",", false)
		elif arg.begins_with("--only="):
			_only_view = arg.trim_prefix("--only=")
		elif arg.begins_with("--hide="):
			_hide = arg.trim_prefix("--hide=").split(",", false)
		elif arg.begins_with("--views="):
			source = arg.trim_prefix("--views=")
		elif arg.begins_with("--without="):
			_without = arg.trim_prefix("--without=").split(",", false)
		elif arg == "--dark":
			_dark = true
		elif arg == "--tree":
			_tree = true
		elif arg == "--still":
			_still = true
	var views: Variant = JSON.parse_string(FileAccess.get_file_as_string(source))
	if _out.is_empty() or not views is Dictionary:
		push_error("[clutter] 要有 --out，且 %s 要讀得到" % source)
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	Lamp.flicker_hold = 1.0
	seed(1)
	GameState.start_new_run(GameState.difficulties[1])
	for id: String in views:
		if not id.begins_with("_") and (only.is_empty() or id in only):
			await _level(id, views[id])
	var file := FileAccess.open(_out.path_join("views.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_record, " "))
	file.close()
	get_tree().quit()


func _level(id: String, views: Array) -> void:
	var path := "res://data/levels/%s.tres" % id
	if not ResourceLoader.exists(path):
		push_error("[clutter] 沒有關卡 %s" % id)
		return
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.announce_area = false
	data.show_chapter_card = false
	data.intro_scene = &""
	data.story_triggers = PackedStringArray()
	var level := Level.new()
	level.configure(data)
	add_child(level)
	for i in 40:
		await get_tree().process_frame
	level.hud.visible = false
	for node: Node in level.find_children("*", "", true, false):
		if node is EncounterZone:  # 走過去會叫出敵人：這裡只看場景
			node.queue_free()
		elif _still and node is WorldPrompt:
			(node as CanvasItem).visibility_layer = 0  # 站在部件旁邊拍時，提示文字會擋住部件
	var player := level.player
	AimInput.set_virtual_gamepad(player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	var tile := float(level._layout.tile_size)
	if _tree:
		for node: Node in level.find_children("*", "CanvasItem", true, false):
			if node.get_parent() == level or node.get_parent().get_parent() == level or node.get_parent().get_parent().get_parent() == level:
				print(level.get_path_to(node), " ", node.get_script().resource_path.get_file() if node.get_script() != null else node.get_class(), " ", (node as Node2D).global_position if node is Node2D else Vector2.ZERO)
	for hidden in _hide:
		for node in _named(level, hidden):
			node.visible = false
	for view: Dictionary in views:
		if not _only_view.is_empty() and view["name"] != _only_view:
			continue
		var at: Array = view["at"]
		for node in get_tree().get_nodes_in_group(&"enemies"):
			node.queue_free()
		player.velocity = Vector2.ZERO
		player.global_position = Vector2((float(at[0]) + 0.5) * tile, float(at[1]) * tile - 1.0)
		var camera := get_viewport().get_camera_2d() as LevelCamera
		camera.snap_to_target() if camera.has_method(&"snap_to_target") else camera.reset_smoothing()
		for i in SETTLE_FRAMES:
			await get_tree().physics_frame
		# 等鏡頭停穩：第一格常常還在往前瞻的位置移，修前修後就不是同一格。
		var last := Vector2.INF
		for i in SETTLE_FRAMES * 4:
			if camera.get_screen_center_position().distance_to(last) < 0.001:
				break
			last = camera.get_screen_center_position()
			await get_tree().process_frame
		var key := "%s__%s" % [id, view["name"]]
		var drift := player.global_position.distance_to(Vector2((float(at[0]) + 0.5) * tile, float(at[1]) * tile))
		if drift > 6.0:
			push_warning("[clutter] %s：主角沒有站在 %s（差 %.0f 像素），位置要改" % [key, at, drift])
		var switched := _nearest_lamp(level, player.global_position) if _dark else null
		if switched != null:
			switched.visible = false
			for i in SETTLE_FRAMES:
				await get_tree().process_frame
		await _shot(key)
		for part in _without:
			var gone := _named(level, part).filter(func(node: CanvasItem) -> bool: return node.visible or node is Light2D)
			if gone.is_empty():
				push_warning("[clutter] %s：這一區沒有 %s" % [key, part])
				continue
			for node: CanvasItem in gone:
				_show(node, false)
			for i in 4:
				await get_tree().process_frame
			await _shot("%s__no_%s" % [key, part.trim_suffix("*")])
			for node: CanvasItem in gone:
				_show(node, true)
		player.visible = false
		for i in 0 if _still else SAMPLES:
			for f in SAMPLE_GAP:
				await get_tree().physics_frame
			await _shot("%s__%d" % [key, i])
		player.visible = true
		if switched != null:
			switched.visible = true
		var screen := get_viewport().get_canvas_transform() * player.global_position
		_record[key] = {"level": id, "view": view["name"], "note": view.get("note", ""), "feet": screen.y / get_viewport().get_visible_rect().size.y, "zoom": camera.zoom.x, "drift": snappedf(drift, 0.1), "origin": [get_viewport().get_canvas_transform().origin.x, get_viewport().get_canvas_transform().origin.y], "scale": get_viewport().get_canvas_transform().x.x, "draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


## 名字符合的節點，或資料的 id 是這個的擺設與拾取物。
## 燈要關掉而不是藏起來：光源預算每 0.1 秒會把藏起來的燈再打開。
static func _show(node: CanvasItem, on: bool) -> void:
	if node is Light2D:
		(node as Light2D).enabled = on
	else:
		node.visible = on


func _named(level: Level, what: String) -> Array[CanvasItem]:
	var found: Array[CanvasItem] = []
	for node: CanvasItem in level.find_children("*", "CanvasItem", true, false):
		var named := String(node.name).match(what)
		for field: StringName in [&"data", &"item"]:
			var data: Variant = node.get(field)
			named = named or data is Resource and str((data as Resource).get(&"id")) == what
		if named:
			found.append(node)
	return found


func _nearest_lamp(level: Level, at: Vector2) -> Lamp:
	var best: Lamp = null
	for node: Node in level.find_children("*", "", true, false):
		if node is Lamp and (best == null or (node as Lamp).global_position.distance_to(at) < best.global_position.distance_to(at)):
			best = node
	return best


func _shot(key: String) -> void:
	for card: Node in get_tree().root.find_children("*", "ChapterCard", true, false) + get_tree().root.find_children("*", "RadioCard", true, false):
		(card if card is CanvasLayer else (card as CanvasItem).get_canvas_layer_node()).visible = false  # 章節卡與無線電是介面，不是這一區的畫面
	await RenderingServer.frame_post_draw
	Capture.encode(get_viewport().get_texture().get_image(), get_viewport().use_hdr_2d).save_png(_out.path_join(key + ".png"))
