extends RefCounted
## 整張重畫的背牆（BG-156）：圖對得上現在的關卡、每一塊立面都蓋得到、只留鏡頭附近的塊、對不上就退回小貼圖。


static func run(s: TestSuite) -> void:
	for file in DirAccess.get_files_at(WallPlate.DIR):
		if file.ends_with(".json"):
			await _check_level(s, file.get_basename())
	s.check(not WallPlate.exists("no_such_level") and not WallPlate.exists(""), "a level without a repainted wall keeps its small wall pictures")


static func _check_level(s: TestSuite, id: String) -> void:
	var data := load("res://data/levels/%s.tres" % id) as LevelData
	s.check(data != null, "%s: the repainted wall belongs to a level" % id)
	var walls := _walls(data, id)
	s.check(walls.plate != null, "%s: the repainted wall matches the level (repaint it with tools/assets/wall_plate.py after moving walls)" % id)
	if walls.plate == null:
		walls.free()
		return
	var plate := walls.plate
	var listed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WallPlate.DIR + id + ".json"))
	s.check(listed["props"] == WallPlate.arrangement(data), "%s: the prop shadows on the wall match where the props stand (run wall_plate.py cut again after moving props)" % id)
	s.check(float(plate.tone.get("top", 0.0)) > 0.1, "%s: props on the repainted wall are told how bright the wall is (run wall_plate.py cut again)" % id)
	var bare := 0
	for modules: Array in walls.geometry.modules:
		for module: Dictionary in modules:
			var shown := (BackWallGeometry._opaque_wall_rect(module) as Rect2).intersection(Rect2(Vector2.ZERO, walls._layout.pixel_size()))
			if not shown.has_area():  # 整片在地圖外面，鏡頭照不到
				continue
			var middle := shown.get_center()
			if not plate._cells.any(func(cell: WallPlate._Cell) -> bool: return cell.rect.has_point(middle)):
				bare += 1
	s.check(bare == 0, "%s: every wall piece is on the repainted wall (%d missing)" % [id, bare])
	for cell in plate._cells:
		s.check(RigLibrary.texture_size(cell.path) == cell.rect.size * WallPlate.PX, "%s has the size of its place" % cell.path)
	s.check(walls.get_children().all(func(child: Node) -> bool: return not child is ChunkedDrawer._Chunk), "%s: the small wall pictures are not drawn as well" % id)
	var view := SubViewport.new()
	view.size = Vector2i(334, 188)
	s.runner.add_child(view)
	view.add_child(walls)
	# 換區揭開以前樹是暫停的，牆要靠進場前那一輪更新先載好（NE-705）
	walls.process_mode = Node.PROCESS_MODE_PAUSABLE
	view.canvas_transform = Transform2D(0.0, Vector2(0.0, -walls._layout.pixel_size().y * 0.7))
	var was_paused := s.runner.get_tree().paused
	s.runner.get_tree().paused = true
	EntryWarmup.settle(view)
	s.runner.get_tree().paused = was_paused
	var first := Rect2(Vector2(0.0, walls._layout.pixel_size().y * 0.7), view.size)
	s.check(plate._cells.all(func(cell: WallPlate._Cell) -> bool: return cell.texture != null or not cell.rect.intersects(first)), "%s: the wall is there before the picture fades in" % id)
	var most := 0
	for x in range(0, int(walls._layout.pixel_size().x), 160):
		view.canvas_transform = Transform2D(0.0, Vector2(-x, -walls._layout.pixel_size().y * 0.7))
		plate._process(0.0)
		var seen := Rect2(Vector2(x, walls._layout.pixel_size().y * 0.7), view.size)
		s.check(plate._cells.all(func(cell: WallPlate._Cell) -> bool: return cell.texture != null or not cell.rect.intersects(seen)), "%s: everything on screen at x %d is there" % [id, x])
		most = maxi(most, plate.held())
	var wide := float(listed["size"][0]) > view.size.x + 2.0 * WallPlate.KEEP + 320.0  # 小地圖整張都在鏡頭附近
	s.check(most < plate._cells.size() or not wide, "%s: only the pieces near the camera are kept (%d of %d)" % [id, most, plate._cells.size()])
	view.queue_free()
	var moved := _walls(data, "")
	var pieces: Array = moved.geometry.modules.filter(func(modules: Array) -> bool: return not modules.is_empty())
	if pieces.is_empty():  # 房間裡的牆是一整塊，沒有一片一片的牆面，改開一個洞
		var inside := moved.geometry.outdoor.find(0)
		moved.geometry.holes[inside] = 1 - moved.geometry.holes[inside]
	else:
		pieces[0][0]["rect"] = Rect2(1, 1, 64, 64)
	s.check(WallPlate.fingerprint(moved) != WallPlate.fingerprint(walls), "%s: moving a wall piece makes the repainted wall out of date" % id)
	moved.free()
	await s.runner.get_tree().process_frame


static func _walls(data: LevelData, plate_id: String) -> BackWall:
	var layout := LevelBuilder.parse(data)
	StandLook.of_level(data, layout)
	var walls := BackWall.new()
	walls.plate_id = plate_id
	walls.interior_rects = BackWall.interior_from_layout(data.load_layout_value("interior_backs"), layout.tile_size, plate_id)
	walls.setup(layout, hash(data.id), data.environment)
	return walls
