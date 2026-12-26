class_name WallPlateScenario
extends ScenarioBase
## 把一個關卡「不會動的背牆」整條畫成一張原尺寸的長圖（BG-156）：透明底、不受任何燈光、沒有窗光、雨、霧、人物與擺設，
## 給 tools/assets/wall_plate.py 整張重畫、切塊放回去。另外輸出每件擺設的位置與「會互動的東西在哪裡」的遮罩。
## 加 --data 只寫 <id>.json 與遮罩，不拍照，不用顯示卡（可以 --headless）。
## 加 --compare 只比對放回去的圖和原本的立面差多少。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=wall_plate --level=<關卡 id>
## 輸出：<id>_wall.png 與它的法線 <id>_wall_n.png（每世界像素 WallPlate.PX 點）、<id>_mask.png（每世界像素一點，白＝會互動）、<id>.json。

const VIEW := Vector2i(1280, 1024)
## 比這還大的碰撞範圍是戰鬥區、對話區這類看不見的觸發範圍，不是東西。
const TRIGGER := 160.0


func run() -> void:
	var id := "ch1_street"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			id = arg.trim_prefix("--level=")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % id) as LevelData)
	add_child(level)
	await settle(20)
	var size := Vector2i(level._layout.pixel_size())
	if OS.get_cmdline_user_args().has("--compare"):
		await _compare(size, id)
		return
	var walls := _bare_walls(level)
	var source := WallPlate.fingerprint(walls)
	if not OS.get_cmdline_user_args().has("--data"):
		await _save_pictures(walls, size, id)
	var lights: Array[Dictionary] = []
	for modules: Array in walls.geometry.modules:
		for module: Dictionary in modules:
			var glow := FacadeData.glow_path(str(module["path"]))
			if ResourceLoader.exists(glow):
				var rect: Rect2 = module["rect"]
				lights.append({"texture": glow, "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]})
	var props: Array[Dictionary] = []
	var mask := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	for node: PropNode in get_tree().get_nodes_in_group(PropNode.GROUP):
		var rect := Rect2(node.home, node.data.size)
		var acts := not node.data.impacts.is_empty() or node.data.platform.size.x > 0.0 or node.find_children("*", "PropReaction", true, false).size() > 0
		# 會掉、會晃、會依劇情搬走或晚一點才出現的，影子不能畫死在牆上
		var stays := node.visible and node.data.layer == PropData.Layer.BACK and node.find_children("*", "PropReaction", true, false).is_empty() \
				and not node.data.impacts.has("swing") and not node.data.impacts.has("hang")
		props.append({"stays": stays, "id": String(node.data.id), "texture": node.data.texture, "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y], "flip": node.flip, "acts": acts})
		if acts:
			mask.fill_rect(Rect2i(rect), Color.WHITE)
	for shape: CollisionShape2D in level._entities.find_children("*", "CollisionShape2D", true, false):
		if shape.shape == null:
			continue
		var area := shape.global_transform * shape.shape.get_rect()
		if area.size.x < TRIGGER and area.size.y < TRIGGER:
			mask.fill_rect(Rect2i(area), Color.WHITE)
	_check(mask.save_png(out_dir.path_join(id + "_mask.png")), id)
	var file := FileAccess.open(out_dir.path_join(id + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"level": id, "size": [size.x, size.y], "px": WallPlate.PX, "source": source, "arrangement": WallPlate.arrangement(level.data), "props": props, "lights": lights}, " "))
	file.close()
	print("WALL_PLATE %s %s props=%d lights=%d failures=%d" % [id, size, props.size(), lights.size(), failures])


func _save_pictures(walls: BackWall, size: Vector2i, id: String) -> void:
	_check((await _photograph(walls, size)).save_png(out_dir.path_join(id + "_wall.png")), id)
	var relief := _bare_walls(level)
	for modules: Array in relief.geometry.modules:
		for module: Dictionary in modules:
			module["tone"] = Color.WHITE
			var path := RigLibrary.companion_normal_path(str(module["path"]))
			if ResourceLoader.exists(path):
				relief._held[str(module["path"])] = load(path)   # 同一套畫法，改畫法線
	for zone in level.data.environment.zones:
		if zone != null and ResourceLoader.exists(RigLibrary.companion_normal_path(zone.interior)):
			relief._held[zone.interior] = load(RigLibrary.companion_normal_path(zone.interior))
	_check((await _photograph(relief, size)).save_png(out_dir.path_join(id + "_wall_n.png")), id)


## 放回去的整張背景和原本一格一格的立面差多少（放原圖時應該只剩壓縮的誤差）。
func _compare(size: Vector2i, id: String) -> void:
	var before := await _photograph(_bare_walls(level), size)
	var walls := _bare_walls(level, id)
	var after := await _photograph(walls, size)
	var stats := before.compute_image_metrics(after, false)
	_check(after.save_png(out_dir.path_join(id + "_plate.png")), id)
	print("WALL_PLATE_COMPARE %s %s" % [id, stats])


## 同一份牆面資料再搭一次，只留牆本身：不受光、不帶關卡的壓暗。
func _bare_walls(from: Level, plate_id := "") -> BackWall:
	var walls := BackWall.new()
	var flat := CanvasItemMaterial.new()
	flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	walls.chunk_material = flat
	walls.interior_rects = from._back_wall.interior_rects
	walls.plate_id = plate_id
	walls.setup(from._layout, hash(from.data.id), from.data.environment)
	walls.modulate = Color.WHITE
	for child in walls.get_children():
		if child.name == "InteriorBacks":
			(child as CanvasItem).material = flat
		elif child is Light2D:
			child.free()   # 只藏起來的話，燈光管理會再打開
		elif child.name in [&"FacadeGlow", &"FacadeAmbient"]:
			(child as Node2D).hide()
	return walls


func _photograph(walls: BackWall, size: Vector2i) -> Image:
	var view := SubViewport.new()
	view.size = VIEW
	view.transparent_bg = true
	view.world_2d = World2D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	view.add_child(walls)
	var whole := Image.create(size.x * WallPlate.PX, size.y * WallPlate.PX, false, Image.FORMAT_RGBA8)
	for y in range(0, whole.get_height(), VIEW.y):
		for x in range(0, whole.get_width(), VIEW.x):
			view.canvas_transform = Transform2D(0.0, Vector2.ONE * WallPlate.PX, 0.0, -Vector2(x, y))
			await settle(3)
			await RenderingServer.frame_post_draw
			var part := view.get_texture().get_image()
			part.convert(Image.FORMAT_RGBA8)
			whole.blit_rect(part, Rect2i(Vector2i.ZERO, VIEW), Vector2i(x, y))
	return whole


func _check(error: Error, id: String) -> void:
	if error != OK:
		failures += 1
		push_error("[WallPlate] %s 存不了：%s" % [id, error_string(error)])
