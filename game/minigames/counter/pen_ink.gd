class_name PenInk
extends Node
## 墨水照字跡一筆一筆長出來（NE-614）：先把每個字印成小圖，沿著筆畫走一遍，記下筆尖先後經過哪裡。
## 寫到一半的字只畫筆尖走過的地方；提筆換到下一劃的時候沒有墨水。沒有畫面可以印字（無頭測試）時 has() 一律是 false。

const PRINT := 36
const BOX := Vector2i(48, 54)
const FOOT := 40.0
## 多濃才算筆畫、多淡以上要跟著上墨。
const INK_FROM := 110
const SOFT_FROM := 12
## 一圈鄰格，從正上方順時針。
const RING: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]

## 每個字：筆尖依序經過的點（x、y 是印出來的像素，z 是 1 就是提著筆移過去的）、每一點塗上哪幾個像素。
var _paths: Dictionary[String, PackedVector3Array] = {}
var _cells: Dictionary[String, Array] = {}
var _order := PackedStringArray()
var _sheet: Texture2D


## 印好、走完才回來。
func learn(text: String) -> void:
	for letter in text:
		if letter not in _order and letter.strip_edges() != "":
			_order.append(letter)
	if _order.is_empty():
		return
	var view := SubViewport.new()
	view.transparent_bg = true
	view.size = Vector2i(BOX.x * _order.size(), BOX.y)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var page := Node2D.new()
	page.draw.connect(func() -> void:
		for i in _order.size():
			page.draw_string(Typography.font(LedgerBook.HAND_FONT_ROLE), Vector2(BOX.x * i + 4, FOOT), _order[i], HORIZONTAL_ALIGNMENT_LEFT, -1, PRINT, Color.WHITE))
	view.add_child(page)
	add_child(view)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("[PenInk] 印不出要寫的字，改成整個字一起出現")
		return
	image.convert(Image.FORMAT_RGBA8)
	_sheet = ImageTexture.create_from_image(image)
	var bytes := image.get_data()
	for i in _order.size():
		_walk(_order[i], bytes, i * BOX.x, image.get_width())
		await get_tree().process_frame   # 一格算一個字，畫面不會停住


func has(letter: String) -> bool:
	return _paths.has(letter)


## 這個字寫到 part（0～1）時筆尖在哪裡（字高 1 的比例，左下是原點）；z 是 1 就是提著筆。
func nib(letter: String, part: float) -> Vector3:
	var path := _paths[letter]
	var at := part * (path.size() - 1)
	var from := path[floori(at)]
	var to := path[mini(floori(at) + 1, path.size() - 1)]
	var here := from.lerp(to, at - floori(at))
	return Vector3((here.x + 0.5 - 4.0) / PRINT, (here.y + 0.5 - FOOT) / PRINT, to.z)


func paint(on: CanvasItem, letter: String, part: float, at: Vector2, px: float, color: Color) -> void:
	var left := _order.find(letter) * BOX.x
	var size := px / PRINT
	var cells := _cells[letter]
	for i in floori(part * (cells.size() - 1)) + 1:
		for cell: Vector2i in cells[i]:
			var from := Vector2(cell)
			on.draw_texture_rect_region(_sheet, Rect2(at + (from - Vector2(4.0, FOOT)) * size, Vector2.ONE * size), Rect2(from + Vector2(left, 0), Vector2.ONE), color)


## 先把字磨成一條中線，再從左上的筆畫開頭順著同一個方向寫到底；走不下去就提筆到下一劃的開頭。
func _walk(letter: String, bytes: PackedByteArray, left: int, wide: int) -> void:
	var ink: Array[Vector2i] = []
	var line: Dictionary[Vector2i, bool] = {}
	for y in BOX.y:
		for x in BOX.x:
			var dark := bytes[(y * wide + left + x) * 4 + 3]
			if dark > SOFT_FROM:
				ink.append(Vector2i(x, y))
			if dark > INK_FROM:
				line[Vector2i(x, y)] = true
	_thin(line)
	if line.is_empty():
		return
	var path := PackedVector3Array()
	var here := Vector2i.ZERO
	var way := Vector2.ZERO
	while not line.is_empty():
		var next := _onward(line, here, way) if not path.is_empty() else here
		var lifted := next == here
		if lifted:
			next = _stroke_start(line, here)
			if not path.is_empty():   # 提筆移過去也要時間
				var steps := clampi(int(Vector2(here).distance_to(next) / 4.0), 2, 6)
				for i in steps:
					var air := Vector2(here).lerp(next, (i + 1.0) / (steps + 1.0))
					path.append(Vector3(air.x, air.y, 1.0))
			way = Vector2.ZERO
		else:
			way = way.lerp(Vector2(next - here).normalized(), 0.35).normalized()
		path.append(Vector3(next.x, next.y, 0.0))
		line.erase(next)
		if not lifted:   # 斜線旁邊多出來的一格算同一步
			for side in RING:
				if maxi(absi(next.x + side.x - here.x), absi(next.y + side.y - here.y)) <= 1:
					line.erase(next + side)
		here = next
	var cells: Array = []
	for i in path.size():
		cells.append([])
	for dot in ink:   # 每一點墨在筆尖離它最近的時候出現
		var nearest := 0
		var least := INF
		for i in path.size():
			var far := Vector2(path[i].x - dot.x, path[i].y - dot.y).length_squared()
			if path[i].z == 0.0 and far < least:
				least = far
				nearest = i
		cells[nearest].append(dot)
	_paths[letter] = path
	_cells[letter] = cells


## 同一劃的下一格；沒有就回傳原地。橫著可以折下去，不會往回、也不會折上去；和別的筆畫交叉的地方直直穿過。
static func _onward(line: Dictionary[Vector2i, bool], here: Vector2i, way: Vector2) -> Vector2i:
	var best := here
	var least := INF
	for reach in [1, 4]:
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var step := Vector2(x, y)
				if not line.has(here + Vector2i(x, y)):
					continue
				var same := way.dot(step.normalized())
				if way != Vector2.ZERO and (same < -0.3 or (y < 0 and same < 0.5) or (reach > 1 and same < 0.85)):
					continue
				var cost := step.length() - same * 2.0
				if cost < least:
					least = cost
					best = here + Vector2i(x, y)
		if best != here or way == Vector2.ZERO:
			break
	return best


## 下一劃從哪裡開始：筆畫的頭，偏上偏左、離現在近的先。
static func _stroke_start(line: Dictionary[Vector2i, bool], here: Vector2i) -> Vector2i:
	var best := here
	var least := INF
	for cell in line:
		var touching := 0
		for side in RING:
			touching += int(line.has(cell + side))
		var cost := Vector2(cell).distance_to(here) * 0.5 + 1.2 * cell.y + 0.5 * cell.x + (0.0 if touching <= 1 else 8.0)
		if cost < least:
			least = cost
			best = cell
	return best


## 一層一層剝到只剩一格寬的中線（Zhang–Suen）。
static func _thin(line: Dictionary[Vector2i, bool]) -> void:
	var peeled := true
	while peeled:
		peeled = false
		for turn in 2:
			var gone: Array[Vector2i] = []
			for cell in line:
				var round := 0
				var edges := 0
				var there: Array[bool] = []
				for side in RING:
					there.append(line.has(cell + side))
				for i in 8:
					round += int(there[i])
					edges += int(not there[i] and there[(i + 1) % 8])
				var open := not (there[2] and there[4] and (there[0] or there[6])) if turn == 0 else not (there[0] and there[6] and (there[2] or there[4]))
				if round >= 2 and round <= 6 and edges == 1 and open:
					gone.append(cell)
			for cell in gone:
				line.erase(cell)
			peeled = peeled or not gone.is_empty()
