class_name GroundSection
extends Node2D
## 地面剖面（BG-72、BG-76）：可走地面以下原本是整片重複的地磚或死黑；這一層蓋在地形上，讓它像一個有材質的剖面：
## 緊貼走道的一段（start 像素）維持原樣（走道邊緣的對比不動），以下換成不透明的剖面底色，往下 fade_depth 像素內漸暗到最暗色，
## 再往下維持最暗色（不是純黑）。每一層地面下面都有（多層的室內與街道，下層的地面下面也有），不只最上面那層。
## 材質（style）：
## - steel：橋面樑、間隔不一的基樁（受光面與背光面、樁帽）、偶爾一條管線（港口、高架）。
## - masonry：室外的地基——錯縫的石塊、上方一道管溝（裡面一條管線）、間隔的排水口與往下的水痕。
## - mains：低窪與工廠區——混凝土牆前面兩三條粗水管，接頭有法蘭，接頭下面有滲水。
## - conduit：高科技區——一層層線槽，線束在支架之間垂下來，偶爾一個接線箱與冷光指示燈。
## - interior：室內的樓板——頂端一道混凝土樓板、下面是有對拉孔的牆板、一條線槽與支架、偶爾一個地漏格柵。
## 懸空的高架段（under_deck > 0）：走道下面沒有實心地形時，從橋面下緣往下到下一層地面（或地圖底）畫一層由透明漸濃的霧，
## 霧裡有零星的遠處燈點與底部一兩道濕地面的反光，看得到「下面還有城市」而不是一片黑；畫在立面後面（不蓋到擺設與地形）。
## 夜景的環境光很暗，剖面的頂端有最低明度（min_level），讀得出材質但仍比走道暗；結構比底色亮一點。
## 剖面不畫水平的亮邊（只有朝主光的直邊有亮邊），不會被看成可以站的平台頂面。
## 資料：地圖 JSON 頂層的 "ground_section"：{"style": "steel", "start": 14, "fade": 0.82, "fade_depth": 0（0 = 整段）,
## "min_level": 0~1, "under_deck": 0~1, "lip_shadow": 0~1, "piles": [最小間隔, 最大間隔], "pipes": 0~1, "from": 欄, "to": 欄}。
## from／to（選填）只在這段欄位裡畫；地圖可以寫一串（同一區不同段用不同材質）。
## top_ramp：剖面頂端多少像素由暗漸到材質（搭配較小的 start，走道下就不會是一條平的暗帶）。
## lip_shadow：在維持原樣的那一段（走道下 start 像素內）往下疊一道淡淡的陰影，像地板邊緣下方的影子（走道邊緣更清楚）。
## face（選填）：地面突然變高（FACE_TILES 格以上）的那一面貼的圖，圖的左緣是露出來的直邊、上緣是上面那條路，往裡面自己淡掉；
## 牆朝右露出來時左右翻轉，中間挖空的房間不蓋（BG-156：原本是占掉半個畫面的死黑）。
## 只畫一次（靜態，不重畫）；三個畫質都畫（它是構圖不是特效）。資料壞掉時記錄是哪個區域哪一項，這一層不畫。

## 地面下面至少要有幾格實心，才算「有剖面」的地面（薄薄一層的平台不算）。
const MIN_DEPTH_TILES := 2
const STYLES: Array[String] = ["steel", "masonry", "mains", "conduit", "interior"]
const DEFAULT_START := 14.0
const DEFAULT_FADE := 0.82
const DEFAULT_MIN_LEVEL := 0.0
const DEFAULT_PILES := Vector2(56.0, 104.0)
const DEFAULT_PIPES := 0.5
## 最暗色的下限（感知亮度）：有設 min_level 時，最暗處也不會是純黑。
const DEEP_FLOOR := 0.6
## 橋面樑的厚度、基樁的寬度、管線的粗細（像素）。
const BEAM := 5.0
const PILE_WIDTH := Vector2(6.0, 16.0)
## 基樁頂端的樁帽比樁身寬多少、多高；背光面佔樁寬的比例與暗多少（往最暗的底色混）。
const PILE_CAP := Vector2(2.0, 3.0)
const SHADOW_SHARE := 0.45
const SHADOW_MIX := 0.55
const PIPE := 5.0
## 石塊的高與寬、管溝的高、排水口的間隔（像素）。
const COURSE := 9.0
const BLOCK := Vector2(18.0, 30.0)
const TRENCH := 8.0
## 管溝比結構暗多少（往最暗色混）：只暗一點，不在走道下面再疊一條黑帶。
const TRENCH_DARK := 0.45
const DRAINS := Vector2(70.0, 140.0)
## 從走道滲下來的水痕（BG-140）：間隔、寬、長（像素），有寬有窄，一片石牆才不會整面一樣平。
const SEEP_GAP := Vector2(34.0, 120.0)
const SEEP_WIDTH := Vector2(7.0, 30.0)
const SEEP_LENGTH := Vector2(18.0, 64.0)
const SEEP_MIX := 0.42
## 室內：樓板厚度、牆板寬度、線槽離樓板多遠。
## 粗水管：第一條離剖面頂多遠、管徑範圍、上下兩條的間隔、接頭（法蘭）間隔。
const MAIN_TOP := 12.0
const MAIN_WIDTH := Vector2(10.0, 20.0)
const MAIN_GAP := Vector2(8.0, 16.0)
const FLANGES := Vector2(54.0, 110.0)
## 線槽：上下間隔、支架間隔、線束垂下來多少、指示燈顏色。
const RACK := 17.0
const HANGERS := Vector2(38.0, 58.0)
const SAG := Vector2(2.0, 6.0)
const STRAND := 1.5
const BOX := Vector2(13.0, 10.0)
const PILOT := Color(0.35, 0.75, 0.9)
const SLAB := 7.0
const PANEL := Vector2(40.0, 64.0)
const TRAY_DROP := 14.0
## 懸空段：橋面下至少要空幾格才算懸空；霧漸淡的深度（像素）；燈點的平均間隔（像素）。
const VOID_TILES := 3
const VOID_FADE := 220.0
## 霧最濃時的不透明度（遠景畫到底之後的黑底上看得出霧，遠景本身仍透得過來）。
const FOG_ALPHA := 0.55
const LIGHT_SPACING := 34.0
## 霧的層：在立面後面（不蓋到擺設、地形與角色）。
const UNDER_DECK_Z := WorldLayers.BACK_WALL - 1
## 地板邊緣下方的影子從邊緣下多少像素開始（走道頂面的亮邊不動）。
const LIP_CLEAR := 4.0
## 走道下緣影子的顏色：不用 deep，亮的區域 deep 比走道下面那條還亮，疊上去反而變亮。
const LIP_COLOR := Color(0.02, 0.02, 0.03)
## 底色的亮度上限：白天的樣品房環境光很亮，剖面不能比牆還搶眼。
const MAX_LEVEL := 0.2
## 剖面頂端往下幾像素開始暗、再過幾像素暗到底、暗到底時蓋掉多少。
const SINK_FROM := 4.0
const SINK_DEPTH := 46.0
const SINK := 0.88
## 高起來幾格以上才算一面牆、貼圖一個世界像素幾點、畫多亮（圖本身已經是夜裡的亮度）。
const FACE_TILES := 6
const FACE_SCALE := 4.0
const FACE_LEVEL := Color(0.72, 0.72, 0.75)
## 牆腳以下再往下畫幾格，一路暗掉（和旁邊走道下面一樣）。
const FACE_FOOT := 3
## 分塊的寬度（像素）：畫面外的塊整塊不畫。
const CHUNK := 512.0

var style := "steel"
var start := DEFAULT_START
var fade := DEFAULT_FADE
var fade_depth := 0.0
var min_level := DEFAULT_MIN_LEVEL
var under_deck := 0.0
var lip_shadow := 0.0
var top_ramp := 0.0
var _voids: Array[Rect2] = []
var _lights: PackedColorArray = PackedColorArray()
var piles := DEFAULT_PILES
var pipes := DEFAULT_PIPES
## 剖面底色（頂端）、最暗色、結構的顏色、朝主光的直邊亮邊、細線（接縫、溝）的顏色。
var base := Color(0.06, 0.05, 0.06)
var deep := Color(0.02, 0.02, 0.03)
var structure := Color(0.09, 0.08, 0.09)
var edge := Color(1, 1, 1, 0.08)
var seam := Color(0, 0, 0, 0.4)
## 主光的 x（像素）：每根基樁朝主光那一側是受光面、另一側是背光面；NAN 時光從左邊來。
var key_x := NAN
## 地圖材質覆蓋區（格座標，例如放在地上的貨櫃）：它們有自己的材質，剖面從覆蓋區下面才開始，不蓋在貨櫃上（NE-462）。
var covered: Array[Rect2i] = []
## 覆蓋區的本體貼圖：[{rect: Rect2i, texture: Texture2D, scale: float}]；地圖的覆蓋區寫 "stairs": true 時多一張 tread（踏面）與 tread_scale。地形本體在遮光體裡、夜裡照不到燈，
## 剖面這一層（自發光）也替它們畫一次自己的材質，暗場裡讀得出是貨櫃，而不是一塊黑。
var covered_art: Array[Dictionary] = []
## 覆蓋區本體畫多亮（相對於貼圖）：和剖面一樣看得出材質、仍比走道與角色暗。
const COVERED_LEVEL := 0.7
## 樓梯踏面的厚度、往外凸出多少（像素）。
const TREAD := 5.0
const TREAD_NOSE := 1.5
var _layout: LevelLayout
var _face: Texture2D
var _runs: Array[Rect2] = []
var _from := 0
var _to := 0
var _seed := 0
## 目前正在畫的那一塊（_draw_chunk 設定）。
var _c: Batch


## 一塊地面的所有圖形收成一份三角形，一次送出：逐個矩形、多邊形或有寬度的線，每一個都是一次繪製指令，
## 地面占滿畫面時每格要多花半毫秒的 CPU。照加入的順序畫，所以疊在上面的還是在上面。
class Batch:
	const ROUND := 12
	var _points := PackedVector2Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()

	func draw_polygon(points: PackedVector2Array, colors: PackedColorArray) -> void:
		var first := _points.size()
		_points.append_array(points)
		_colors.append_array(colors)
		for i in range(1, points.size() - 1):
			_indices.append_array([first, first + i, first + i + 1])

	func draw_rect(rect: Rect2, color: Color) -> void:
		draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]),
			PackedColorArray([color, color, color, color]))

	func draw_circle(center: Vector2, radius: float, color: Color, sides := ROUND) -> void:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in sides:
			points.append(center + Vector2.from_angle(TAU * i / sides) * radius)
			colors.append(color)
		draw_polygon(points, colors)

	func draw_line(from: Vector2, to: Vector2, color: Color, width: float) -> void:
		var side := (to - from).orthogonal().normalized() * width * 0.5
		draw_polygon(PackedVector2Array([from + side, to + side, to - side, from - side]), PackedColorArray([color, color, color, color]))

	func send(canvas: CanvasItem) -> void:
		if not _indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points, _colors)


## 讀資料並找出要畫的地面（每一段：平的、下面有剖面的地面），回傳 false 代表這一區不畫。
## ambient 是區段的環境光（決定底色與結構的色調）；accent 是直邊亮邊的顏色（主光色或白色）。
func setup(layout: LevelLayout, spec: Variant, where: String, ambient: Color, accent: Color) -> bool:
	name = "GroundSection"
	if spec == null:
		return false
	if typeof(spec) != TYPE_DICTIONARY:
		push_error("[GroundSection] %s 的 ground_section 必須是物件，這一區不畫地面剖面" % where)
		return false
	var data := spec as Dictionary
	var problems := PackedStringArray()
	style = str(data.get("style", "steel"))
	if style not in STYLES:
		problems.append("style 要是 %s（%s）" % ["、".join(STYLES), style])
	start = _number(data, "start", DEFAULT_START, 0.0, 64.0, problems)
	fade = _number(data, "fade", DEFAULT_FADE, 0.0, 1.0, problems)
	fade_depth = _number(data, "fade_depth", 0.0, 0.0, 2000.0, problems)
	min_level = _number(data, "min_level", DEFAULT_MIN_LEVEL, 0.0, 1.0, problems)
	under_deck = _number(data, "under_deck", 0.0, 0.0, 1.0, problems)
	lip_shadow = _number(data, "lip_shadow", 0.0, 0.0, 1.0, problems)
	top_ramp = _number(data, "top_ramp", 0.0, 0.0, 64.0, problems)
	pipes = _number(data, "pipes", DEFAULT_PIPES, 0.0, 1.0, problems)
	_from = int(_number(data, "from", 0.0, 0.0, 100000.0, problems))
	_to = int(_number(data, "to", float(layout.width), 0.0, 100000.0, problems))
	var raw_piles: Variant = data.get("piles", [DEFAULT_PILES.x, DEFAULT_PILES.y])
	if typeof(raw_piles) != TYPE_ARRAY or (raw_piles as Array).size() != 2 or typeof(raw_piles[0]) not in [TYPE_INT, TYPE_FLOAT] \
			or typeof(raw_piles[1]) not in [TYPE_INT, TYPE_FLOAT] or float(raw_piles[0]) < 24.0 or float(raw_piles[1]) < float(raw_piles[0]):
		problems.append("piles 必須是 [最小間隔（至少 24）, 最大間隔]")
	else:
		piles = Vector2(float(raw_piles[0]), float(raw_piles[1]))
	if not problems.is_empty():
		push_error("[GroundSection] %s 的 ground_section 有問題，這一區不畫地面剖面：%s" % [where, "；".join(problems)])
		return false
	if data.has("face"):
		if ResourceLoader.exists(str(data["face"])):
			_face = load(str(data["face"])) as Texture2D
		else:
			push_error("[GroundSection] %s 的 face 找不到圖 %s，變高的那一面照舊只有底色" % [where, data["face"]])
	_tone(ambient)
	edge = Color(accent, 0.3)
	_seed = hash(where)
	_lights = PackedColorArray([Color(accent, 1.0), Palette.CYAN, Palette.MAGENTA, Color(1.0, 0.72, 0.4)])
	_layout = layout
	_find_runs(layout)
	if under_deck > 0.0:
		_find_voids(layout)
	# 分塊（CHUNK 寬）：每塊是一個節點，畫面外的塊整塊不畫（一個橫跨整關的節點每格都要送出所有圖元）。
	var buckets := _chunked(_runs)
	for index: int in buckets:
		var chunk := Node2D.new()
		chunk.name = "Chunk%d" % index
		chunk.use_parent_material = true
		chunk.draw.connect(_draw_chunk.bind(chunk, buckets[index], index))
		add_child(chunk)
	if not _runs.is_empty() and layout.slopes.any(func(slope: Vector4) -> bool: return _under(slope)):
		var ramps := Node2D.new()
		ramps.name = "Slopes"
		ramps.use_parent_material = true
		ramps.draw.connect(_draw_slopes.bind(ramps))
		add_child(ramps)
	if not covered_art.is_empty():
		var art := Node2D.new()
		art.name = "Covered"
		art.use_parent_material = true
		art.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED  # 貼圖平鋪（和地形本體一樣）
		art.draw.connect(_draw_covered.bind(art))
		add_child(art)
	if _face != null:
		var faces := Node2D.new()
		faces.name = "Faces"
		faces.use_parent_material = true
		faces.draw.connect(_draw_faces.bind(faces))
		add_child(faces)
	var void_buckets := _chunked(_voids)
	for index: int in void_buckets:
		var layer := Node2D.new()
		layer.name = "UnderDeck%d" % index
		layer.z_as_relative = false
		layer.z_index = UNDER_DECK_Z
		layer.material = LightKit.emissive_material()
		layer.draw.connect(_draw_voids.bind(layer, void_buckets[index], index))
		add_child(layer)
	return not _runs.is_empty() or not _voids.is_empty()


## 把每一段切成不超過 CHUNK 寬的小段，依所在的塊分組：{塊編號: [Rect2]}。
static func _chunked(rects: Array[Rect2]) -> Dictionary:
	var buckets := {}
	for rect in rects:
		var x := rect.position.x
		while x < rect.end.x - 0.01:
			var index := int(floorf(x / CHUNK))
			var piece_end := minf(rect.end.x, (index + 1) * CHUNK)
			if not buckets.has(index):
				var list: Array[Rect2] = []
				buckets[index] = list
			(buckets[index] as Array[Rect2]).append(Rect2(x, rect.position.y, piece_end - x, rect.size.y))
			x = piece_end
	return buckets


## 地面突然變高、露出來的那幾面：[{x 直邊的欄界, top 上面那條路的列, rows 到下面那條路有幾列, right 牆朝右露出來}]。
static func find_faces(layout: LevelLayout) -> Array[Dictionary]:
	var faces: Array[Dictionary] = []
	for column in range(1, layout.width - 1):
		for side: int in [-1, 1]:
			var row := 1
			while row < layout.height:
				if not _solid(layout, column, row) or _solid(layout, column, row - 1):
					row += 1
					continue
				var end := row
				while end < layout.height and _solid(layout, column, end) and not _solid(layout, column + side, end):
					end += 1
				if end - row >= FACE_TILES:
					while end < layout.height and not _solid(layout, column + side, end):  # 牆裡挖了房間：牆一直到下面那條路為止
						end += 1
					faces.append({"x": column + maxi(side, 0), "top": row, "rows": end - row, "right": side > 0})
				row = maxi(end, row + 1)
	return faces


## 一列一列往裡面貼，只畫在實心格上（中間挖空的房間不蓋）；牆腳以下幾列暗到看不見。
func _draw_faces(canvas: Node2D) -> void:
	var tile := float(_layout.tile_size)
	var columns := int(_face.get_size().x / FACE_SCALE / tile)
	for face in find_faces(_layout):
		var x := int(face["x"])
		if x < _from or x > _to:
			continue
		var top := int(face["top"])
		var inward := -1 if face["right"] else 1
		canvas.draw_set_transform(Vector2(x * tile, top * tile), 0.0, Vector2(inward, 1.0))
		var cut := {}   # 牆裡挖了房間的那幾欄：房間底下是走道自己的剖面，不再貼牆
		for row in range(int(start / tile), mini(int(face["rows"]) + FACE_FOOT, _layout.height - top)):
			var first := -1
			for step in columns + 1:
				var column := x + step * inward - (1 if inward < 0 else 0)
				var solid := step < columns and _solid(_layout, column, top + row) and not cut.has(column)
				if step < columns and not solid:
					cut[column] = true
				if solid and first < 0:
					first = step
				elif not solid and first >= 0:
					# 走道頂面那一條（start）維持原樣。
					_draw_face_strip(canvas, Rect2(first * tile, maxf(row * tile, start), (step - first) * tile, minf(tile, (row + 1) * tile - start)), int(face["rows"]) * tile)
					first = -1
	canvas.draw_set_transform(Vector2.ZERO)


## 牆比圖還深時上下鏡射接下去，看不出接縫。
func _draw_face_strip(canvas: Node2D, rect: Rect2, foot: float) -> void:
	var area := _face.get_size() / FACE_SCALE
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var points := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for point in points:
		uvs.append(Vector2(point.x / area.x, pingpong(point.y, area.y) / area.y))
		colors.append(Color(FACE_LEVEL, 1.0 - clampf((point.y - foot) / (FACE_FOOT * _layout.tile_size), 0.0, 1.0)))
	canvas.draw_polygon(points, colors, uvs, _face)


func void_count() -> int:
	return _voids.size()


## 懸空段：可走的薄層（平台或不到 MIN_DEPTH_TILES 厚的實心）下面至少空 VOID_TILES 格，從薄層下緣往下到下一個實心（或地圖底）。
func _find_voids(layout: LevelLayout) -> void:
	var tile := float(layout.tile_size)
	var open := {}
	for column in range(_from, mini(layout.width, _to)):
		var here := {}
		var row := 1
		while row < layout.height - 1:
			var cell := layout.cell(column, row)
			var walkable := _solid(layout, column, row) or cell == LevelBuilder.PLATFORM
			if not walkable or _solid(layout, column, row - 1):
				row += 1
				continue
			var under := row + 1
			while under < layout.height and _solid(layout, column, under):
				under += 1
			var floor_end := under
			while under < layout.height and not _solid(layout, column, under):
				under += 1
			if floor_end - row <= MIN_DEPTH_TILES and under - floor_end >= VOID_TILES:
				var key := Vector2i(floor_end, under)
				var rect := Rect2(column * tile, floor_end * tile, tile, (under - floor_end) * tile)
				if open.has(key) and is_equal_approx((open[key] as Rect2).end.x, rect.position.x):
					here[key] = (open[key] as Rect2).merge(rect)
				else:
					here[key] = rect
			row = maxi(floor_end, row + 1)
		for key: Vector2i in open:
			if not here.has(key):
				_voids.append(open[key])
		open = here
	for key: Vector2i in open:
		_voids.append(open[key])


## 懸空段的霧、遠處燈點與濕地面的反光（畫在 UnderDeck 子節點上，在立面後面）。
func _draw_voids(layer: Node2D, areas: Array[Rect2], index: int) -> void:
	var batch := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + 1 + index * 7919
	# 霧從橋面下緣完全透明開始（遠景本來看得到的地方照樣看得到），往下漸濃；遠景畫到底之後的黑底就被霧蓋住。
	var fog := Color(structure.lerp(base, 0.4), FOG_ALPHA * under_deck)
	for area in areas:
		var span := minf(VOID_FADE, area.size.y)
		_fade_rect(batch, Rect2(area.position, Vector2(area.size.x, span)), fog)
		if span < area.size.y:
			batch.draw_rect(Rect2(area.position.x, area.position.y + span, area.size.x, area.size.y - span), fog)
		# 遠處的燈：在霧的下半部，稀疏、小、外面一圈很淡的光暈。
		var x := area.position.x + rng.randf_range(4.0, LIGHT_SPACING)
		while x < area.end.x - 2.0:
			var y := area.position.y + rng.randf_range(span * 0.35, maxf(span * 0.35 + 1.0, minf(area.size.y - 4.0, span * 1.1)))
			var color: Color = _lights[rng.randi() % _lights.size()]
			batch.draw_circle(Vector2(x, y), 3.5, Color(color, 0.12 * under_deck))
			batch.draw_circle(Vector2(x, y), 1.2, Color(color, 0.75 * under_deck))
			x += rng.randf_range(LIGHT_SPACING * 0.5, LIGHT_SPACING * 1.6)
		# 下層地面的濕反光：底部一兩道淡淡的橫向光痕（只在看得到地面的地方）。
		if area.size.y < 400.0:
			for k in 2:
				var streak_y := area.end.y - 3.0 - k * 4.0
				var from := area.position.x + rng.randf_range(0.0, area.size.x * 0.3)
				var to := minf(area.end.x, from + rng.randf_range(area.size.x * 0.3, area.size.x * 0.8))
				_line_rect(batch, Vector2(from, streak_y), Vector2(to, streak_y), Color(_lights[k % _lights.size()], 0.14 * under_deck))
	batch.send(layer)


## 顏色：色調取環境光；頂端的底色至少有 min_level 的亮度（夜景不會變成黑），最暗色也有下限。
func _tone(ambient: Color) -> void:
	base = Color(ambient.r * 0.5, ambient.g * 0.43, ambient.b * 0.4)
	if base.get_luminance() < min_level:
		base = ColorScript.match_luminance(base if base.get_luminance() > 0.001 else Color(0.5, 0.5, 0.55), min_level)
	elif base.get_luminance() > maxf(MAX_LEVEL, min_level):
		base = ColorScript.match_luminance(base, maxf(MAX_LEVEL, min_level))
	structure = base * 1.45
	structure.a = 1.0
	var deep_level := maxf(base.get_luminance() * 0.2, min_level * DEEP_FLOOR)
	deep = ColorScript.match_luminance(Color(ambient.r * 0.1, ambient.g * 0.09, ambient.b * 0.09), deep_level) if deep_level > 0.0 else Color(ambient.r * 0.1, ambient.g * 0.09, ambient.b * 0.09)
	deep.a = 1.0
	seam = Color(deep, 0.55)


func run_count() -> int:
	return _runs.size()


## 每一層地面：實心格、上面不是實心、下面還有至少 MIN_DEPTH_TILES 格實心的，從那一格往下到這塊實心的底都算剖面
## （所以多層的區域每一層的地面下面都有；最上面一列與四周的邊界牆不算）。同一高度、同一底部的相鄰欄併成一段。
func _find_runs(layout: LevelLayout) -> void:
	var tile := float(layout.tile_size)
	var open := {}
	for column in range(_from, mini(layout.width, _to)):
		var here := {}
		var row := 1
		while row < layout.height:
			if not _solid(layout, column, row) or _solid(layout, column, row - 1):
				row += 1
				continue
			while row + 1 < layout.height and _is_covered(column, row) and _solid(layout, column, row + 1):
				row += 1
			var bottom := row
			while bottom + 1 < layout.height and _solid(layout, column, bottom + 1):
				bottom += 1
			if bottom - row >= MIN_DEPTH_TILES:
				var key := Vector2i(row, bottom)
				var rect := Rect2(column * tile, row * tile + start, tile, (bottom + 1 - row) * tile - start)
				here[key] = (open[key] as Rect2).merge(rect) if open.has(key) and is_equal_approx((open[key] as Rect2).end.x, rect.position.x) else rect
				if open.has(key) and not is_equal_approx((open[key] as Rect2).end.x, rect.position.x):
					_runs.append(open[key])
			row = bottom + 1
		for key: Vector2i in open:
			if not here.has(key):
				_runs.append(open[key])
		open = here
	for key: Vector2i in open:
		_runs.append(open[key])


## 和地形畫覆蓋區一樣：只畫在實心格上（逐列找連續的實心格）。
func _draw_covered(canvas: Node2D) -> void:
	var tile := float(_layout.tile_size)
	var tint := Color(COVERED_LEVEL, COVERED_LEVEL, COVERED_LEVEL)
	for entry in covered_art:
		var cells: Rect2i = entry["rect"]
		var texture := entry["texture"] as Texture2D
		if texture == null:
			continue
		var scale_factor := float(entry.get("scale", 1.0))
		for row in range(cells.position.y, cells.end.y):
			var first := -1
			for column in range(cells.position.x, cells.end.x + 1):
				var solid := column < cells.end.x and _layout.cell(column, row) == LevelBuilder.SOLID
				if solid and first < 0:
					first = column
				elif not solid and first >= 0:
					var run := Rect2(first * tile, row * tile, (column - first) * tile, tile)
					canvas.draw_texture_rect_region(texture, run, Rect2(run.position * scale_factor, run.size * scale_factor), tint)
					first = -1
		if entry.get("tread") is Texture2D:
			_draw_treads(canvas, cells, entry["tread"], float(entry["tread_scale"]))


## 樓梯的踏面（BG-163）：上面是空的每一格蓋一條磨舊的水泥，往外露的那一側留一點磨圓的邊。
func _draw_treads(canvas: Node2D, cells: Rect2i, texture: Texture2D, scale_factor: float) -> void:
	var tile := float(_layout.tile_size)
	for column in range(cells.position.x, cells.end.x):
		for row in range(cells.position.y, cells.end.y):
			if not _solid(_layout, column, row) or _solid(_layout, column, row - 1):
				continue
			var left := 0.0 if _solid(_layout, column - 1, row) else TREAD_NOSE
			var right := 0.0 if _solid(_layout, column + 1, row) else TREAD_NOSE
			var strip := Rect2(column * tile - left, row * tile, tile + left + right, TREAD)
			canvas.draw_texture_rect_region(texture, strip, Rect2(strip.position.x * scale_factor, 0.0, strip.size.x * scale_factor, TREAD * scale_factor))
			canvas.draw_rect(Rect2(strip.position + Vector2(0.0, TREAD), Vector2(strip.size.x, 1.5)), Color(0.0, 0.0, 0.0, 0.45))   # 踏面底下的影子
	for column in range(cells.position.x, cells.end.x):   # 往外露的立面：描一條深邊，後面的牆壓一道影子，樓梯才跟牆分得開
		for row in range(cells.position.y, cells.end.y):
			for side: int in [-1, 1]:
				if _solid(_layout, column, row) and not _solid(_layout, column + side, row):
					var x := (column + (1 if side > 0 else 0)) * tile
					canvas.draw_rect(Rect2(x - (1.0 if side > 0 else 0.0), row * tile + TREAD, 1.0, tile - TREAD), Color(0.03, 0.03, 0.04))
					canvas.draw_rect(Rect2(x - (0.0 if side > 0 else 5.0), row * tile + TREAD, 5.0, tile - TREAD), Color(0.0, 0.0, 0.0, 0.35))


## 掛著的實心物（抽油煙罩、倉櫃）有自己的樣子，不是地層。
static func _solid(layout: LevelLayout, column: int, row: int) -> bool:
	return layout.cell(column, row) == LevelBuilder.SOLID and not layout.is_fixture(column, row)


func _is_covered(column: int, row: int) -> bool:
	for rect in covered:
		if rect.has_point(Vector2i(column, row)):
			return true
	return false


## 畫一塊（_Chunk 的 draw 呼叫）：那一塊裡的剖面段，亂數依塊的編號固定（重畫或換塊順序都一樣）。
func _draw_chunk(chunk: Node2D, runs: Array[Rect2], index: int) -> void:
	_c = Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + index * 7919
	for run in runs:
		# 不透明的底色蓋掉重複的地磚，往下漸暗：fade_depth 內從底色漸到最暗色，再往下維持最暗色。
		_c.draw_rect(run, base)
		var span := run.size.y if fade_depth <= 0.0 else minf(fade_depth, run.size.y)
		_fade_rect(_c, Rect2(run.position, Vector2(run.size.x, span)), Color(deep, fade))
		if span < run.size.y:
			_c.draw_rect(Rect2(run.position.x, run.position.y + span, run.size.x, run.size.y - span), Color(deep, 1.0).lerp(base, 1.0 - fade))
		if top_ramp > 0.0:
			# 剖面的頂端由暗漸到材質（BG-77）：走道下面不是一條平的暗帶接著一段磚，而是從暗慢慢出現。
			_ramp_rect(_c, Rect2(run.position, Vector2(run.size.x, minf(top_ramp, run.size.y))), Color(deep, 1.0))
		if lip_shadow > 0.0 and start > LIP_CLEAR:
			# 地板邊緣下方的影子：從邊緣下 LIP_CLEAR 像素開始（走道頂面的亮邊不動）往下加深到剖面開始處。
			_fade_rect(_c, Rect2(run.position.x, run.position.y - start + LIP_CLEAR, run.size.x, start - LIP_CLEAR), Color(LIP_COLOR, lip_shadow))
		match style:
			"masonry":
				_masonry(run, rng)
			"mains":
				_mains(run, rng)
			"conduit":
				_conduit(run, rng)
			"interior":
				_interior(run, rng)
			_:
				_steel(run, rng)
		# 整條剖面連同水管、石塊往下很快暗掉（BG-156）：走路時畫面底下不是一條一條平的大色塊。
		var dark := Color(deep, SINK)
		var below := Rect2(run.position + Vector2(0.0, SINK_FROM), run.size - Vector2(0.0, SINK_FROM))
		if below.size.y > 0.0:
			var sink := minf(SINK_DEPTH, below.size.y)
			_fade_rect(_c, Rect2(below.position, Vector2(below.size.x, sink)), Color(dark, SINK * sink / SINK_DEPTH))
			_c.draw_rect(Rect2(below.position.x, below.position.y + sink, below.size.x, below.size.y - sink), dark)
	_c.send(chunk)
	_c = null


func _under(slope: Vector4) -> bool:
	return slope.x >= _from * _layout.tile_size - 0.01 and slope.z <= _to * _layout.tile_size + 0.01


## 斜坡底下（BG-164）：剖面是照格子一階一階找的，這裡跟著斜面重畫邊緣的影子和頂端那道樑，蓋掉台階的形狀，兩端和平地的樑接起來。
func _draw_slopes(canvas: Node2D) -> void:
	_c = Batch.new()
	for slope in _layout.slopes:
		if not _under(slope):
			continue
		var dark := start * 0.7
		_band(slope, LIP_CLEAR, dark, Color(LIP_COLOR, 0.0), LIP_COLOR)
		_band(slope, dark, start, LIP_COLOR, LIP_COLOR)
		var beam := TRENCH + 3.0 if style == "masonry" else BEAM
		_band(slope, start, start + _layout.tile_size + beam, base, base)   # 蓋到最低那一階的樑下面
		if style == "masonry":
			var trench := structure.lerp(deep, TRENCH_DARK)
			_band(slope, start + 3.0, start + 3.0 + TRENCH, trench, trench)
			_band(slope, start + 3.0 + TRENCH * 0.45, start + 5.0 + TRENCH * 0.45, structure, structure)
		else:
			_band(slope, start, start + BEAM, structure, structure)
	_c.send(canvas)
	_c = null


## 跟斜面平行的一條帶子：從斜面往下 from 到 to。
func _band(slope: Vector4, from: float, to: float, top: Color, bottom: Color) -> void:
	_c.draw_polygon(PackedVector2Array([Vector2(slope.x, slope.y + from), Vector2(slope.z, slope.w + from), Vector2(slope.z, slope.w + to), Vector2(slope.x, slope.y + to)]),
			PackedColorArray([top, top, bottom, bottom]))


## 鋼構：橋面樑、基樁、偶爾一條管線。
func _steel(run: Rect2, rng: RandomNumberGenerator) -> void:
	_c.draw_rect(Rect2(run.position.x, run.position.y, run.size.x, BEAM), structure)
	_line_rect(_c, Vector2(run.position.x, run.position.y + BEAM), Vector2(run.end.x, run.position.y + BEAM), seam)
	var x := run.position.x + rng.randf_range(8.0, piles.x)
	var last := INF  # 左邊還沒有基樁時不畫管線，管線才不會從半空中開始
	while x < run.end.x - 6.0:
		var width := rng.randf_range(PILE_WIDTH.x, PILE_WIDTH.y)
		_pile(Rect2(x, run.position.y + BEAM, width, run.size.y - BEAM))
		# 偶爾在兩根基樁之間有一條管線（高度不一，兩端有接頭）。
		if rng.randf() < pipes and x - last > 24.0:
			var y := run.position.y + BEAM + rng.randf_range(8.0, maxf(9.0, minf(run.size.y, _detail_depth(run)) * 0.55))
			var pipe := Rect2(last + 2.0, y, x - last - 2.0, PIPE)
			_c.draw_rect(pipe, structure)
			_line_rect(_c, Vector2(pipe.position.x, pipe.end.y), pipe.end, seam)
			_c.draw_rect(Rect2(pipe.position.x - 1.0, y - 1.0, 3.0, PIPE + 2.0), structure)
			_c.draw_rect(Rect2(pipe.end.x - 2.0, y - 1.0, 3.0, PIPE + 2.0), structure)
		last = x + width
		x += width + rng.randf_range(piles.x, piles.y)


## 一根基樁：受光面、背光面（朝主光的反方向、暗一截）、受光那側一條亮邊、頂端略寬的樁帽（樁帽不畫水平亮邊）。
func _pile(pile: Rect2) -> void:
	_c.draw_rect(pile, structure)
	var light_side := -1.0 if is_nan(key_x) or key_x < pile.get_center().x else 1.0
	var shadow_width := roundf(pile.size.x * SHADOW_SHARE)
	var shadow_x := pile.end.x - shadow_width if light_side < 0.0 else pile.position.x
	_c.draw_rect(Rect2(shadow_x, pile.position.y, shadow_width, pile.size.y), structure.lerp(deep, SHADOW_MIX))
	var lit_x := pile.position.x + 1.0 if light_side < 0.0 else pile.end.x - 1.0
	_line_rect(_c, Vector2(lit_x, pile.position.y), Vector2(lit_x, pile.end.y), edge)
	var cap := Rect2(pile.position.x - PILE_CAP.x, pile.position.y, pile.size.x + PILE_CAP.x * 2.0, PILE_CAP.y)
	_c.draw_rect(cap, structure)
	_line_rect(_c, Vector2(cap.position.x, cap.end.y), Vector2(cap.end.x, cap.end.y), structure.lerp(deep, SHADOW_MIX))


## 室外地基：上方一道管溝（裡面一條管線），下面錯縫的石塊（越往下越淡），間隔的排水口與往下的水痕。
func _masonry(run: Rect2, rng: RandomNumberGenerator) -> void:
	var depth := _detail_depth(run)
	var trench := Rect2(run.position.x, run.position.y + 3.0, run.size.x, TRENCH)
	_c.draw_rect(trench, structure.lerp(deep, TRENCH_DARK))
	_c.draw_rect(Rect2(trench.position.x, trench.position.y + TRENCH * 0.45, trench.size.x, 2.0), structure)
	var y := trench.end.y + 2.0
	var row := 0
	while y < run.position.y + depth:
		var strength := 1.0 - (y - run.position.y) / depth
		var line := Color(seam, seam.a * strength)
		_line_rect(_c, Vector2(run.position.x, y), Vector2(run.end.x, y), line)
		# 每一排從這一塊（CHUNK）的左邊排起、亂數跟著高度走：隔壁那段比較淺（下面是房間）時，石塊照樣接得上，不會有一道直的接縫（BG-157）。
		var anchor := floorf(run.position.x / CHUNK) * CHUNK
		var stones := RandomNumberGenerator.new()
		stones.seed = hash([_seed, anchor, roundi(y)])
		var x := anchor + (0.0 if row % 2 == 0 else BLOCK.x * 0.5) + stones.randf_range(0.0, 6.0)
		while x < run.end.x:
			if x >= run.position.x:
				_line_rect(_c, Vector2(x, y), Vector2(x, minf(y + COURSE, run.end.y)), line)
			# 偶爾一塊比較亮的石頭（受光），讀得出是一塊一塊的。
			var left := maxf(x + 1.0, run.position.x)
			var right := minf(x + BLOCK.x - 1.0, run.end.x)
			if stones.randf() < 0.18 and right > left:
				_c.draw_rect(Rect2(left, y + 1.0, right - left, COURSE - 2.0), Color(structure, 0.35 * strength))
			x += stones.randf_range(BLOCK.x, BLOCK.y)
		y += COURSE
		row += 1
	_seep(run, rng, trench.end.y + 1.0)
	# 排水口：管溝下方的半圓暗口，下面一道往下淡掉的水痕。
	var drain := run.position.x + rng.randf_range(16.0, DRAINS.x)
	while drain < run.end.x - 8.0:
		var mouth := Vector2(drain, trench.end.y + 4.0)
		_c.draw_circle(mouth, 3.0, deep)
		_c.draw_rect(Rect2(mouth.x - 4.0, mouth.y - 4.0, 8.0, 1.0), structure)
		_c.draw_rect(Rect2(drain - 1.0, mouth.y + 3.0, 2.0, minf(depth * 0.5, run.size.y - 12.0)), Color(deep, 0.5))
		drain += rng.randf_range(DRAINS.x, DRAINS.y)


## 水痕：上緣一樣寬、往下收成長短不一的兩三道，越往下越淡（頂點顏色，不用貼圖）。
func _seep(run: Rect2, rng: RandomNumberGenerator, top: float) -> void:
	var wet := Color(deep, SEEP_MIX)
	var dry := Color(deep, 0.0)
	var x := run.position.x + rng.randf_range(0.0, SEEP_GAP.x)
	while x < run.end.x - SEEP_WIDTH.x:
		var width := minf(rng.randf_range(SEEP_WIDTH.x, SEEP_WIDTH.y), run.end.x - x)
		var strands := 1 + int(width / 11.0)
		for k in strands:
			var left := x + width * k / strands
			var right := x + width * (k + 1) / strands
			var end := minf(top + rng.randf_range(SEEP_LENGTH.x, SEEP_LENGTH.y), run.end.y)
			var middle := (left + right) * 0.5
			_c.draw_polygon(PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(middle + 1.0, end), Vector2(middle - 1.0, end)]),
				PackedColorArray([wet, wet, dry, dry]))
		x += width + rng.randf_range(SEEP_GAP.x, SEEP_GAP.y)


## 低窪與工廠區：兩三條粗水管橫過混凝土牆，越下面越暗；接頭有法蘭，法蘭下面有滲水。上緣不畫亮邊（不會被看成平台）。
func _mains(run: Rect2, rng: RandomNumberGenerator) -> void:
	var depth := _detail_depth(run)
	var seams := run.position.x + rng.randf_range(20.0, PANEL.y)
	while seams < run.end.x:  # 混凝土牆的澆置縫
		_line_rect(_c, Vector2(seams, run.position.y), Vector2(seams, run.position.y + depth), Color(seam, seam.a * 0.6))
		seams += rng.randf_range(PANEL.x, PANEL.y) * 2.0
	for pipe in _main_pipes(run):
		var y := pipe.x
		var width := pipe.y
		var strength := 1.0 - (y - run.position.y) / depth
		var body := deep.lerp(structure, 0.35 + 0.65 * strength)
		_c.draw_rect(Rect2(run.position.x, y, run.size.x, width), body.lerp(deep, 0.35))
		_c.draw_rect(Rect2(run.position.x, y + width * 0.25, run.size.x, width * 0.3), body)
		_c.draw_rect(Rect2(run.position.x, y + width - 2.0, run.size.x, 2.0), deep)
		var joint := run.position.x + rng.randf_range(10.0, FLANGES.x)
		while joint < run.end.x - 8.0:
			_c.draw_rect(Rect2(joint, y - 2.0, 3.0, width + 4.0), body)
			_c.draw_rect(Rect2(joint + 3.0, y - 2.0, 1.0, width + 4.0), deep)
			_c.draw_rect(Rect2(joint + 4.0, y - 2.0, 3.0, width + 4.0), body.lerp(deep, 0.3))
			if rng.randf() < 0.4:
				var end := minf(y + width + rng.randf_range(SEEP_LENGTH.x, SEEP_LENGTH.y), run.end.y)
				_ramp_rect(_c, Rect2(joint + 2.0, y + width, 3.0, end - y - width), Color(deep, 0.8))
			joint += rng.randf_range(FLANGES.x, FLANGES.y)


## 這段地面下每一條水管的 (上緣 y, 粗細)：只看地面的高度，所以同一條地面不管切成幾塊，水管都接得起來。
func _main_pipes(run: Rect2) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + int(run.position.y)
	var list := PackedVector2Array()
	var y := run.position.y + MAIN_TOP
	while y < run.position.y + _detail_depth(run) * 0.7:
		var width := rng.randf_range(MAIN_WIDTH.x, MAIN_WIDTH.y)
		list.append(Vector2(y, width))
		y += width + rng.randf_range(MAIN_GAP.x, MAIN_GAP.y)
	return list


## 高科技區：樓板下一層層線槽，線束在支架之間垂下來；偶爾一個接線箱，上面一顆冷光指示燈。
func _conduit(run: Rect2, rng: RandomNumberGenerator) -> void:
	var depth := _detail_depth(run)
	_c.draw_rect(Rect2(run.position.x, run.position.y, run.size.x, SLAB), structure.lerp(deep, 0.3))
	var bottom := run.position.y + depth * 0.62
	var posts := PackedFloat32Array([run.position.x])
	while posts[-1] < run.end.x:
		posts.append(minf(posts[-1] + rng.randf_range(HANGERS.x, HANGERS.y), run.end.x))
	for i in posts.size() - 1:  # 每一塊的左端也有支架，線束在交界才有東西吊著
		_line_rect(_c, Vector2(posts[i], run.position.y + SLAB), Vector2(posts[i], bottom), structure)
	var y := run.position.y + SLAB + 8.0
	while y < bottom:
		var strength := 1.0 - (y - run.position.y) / depth
		var tray := deep.lerp(structure, strength)
		_c.draw_rect(Rect2(run.position.x, y + 5.0, run.size.x, 2.0), tray)
		for i in posts.size() - 1:
			var from := posts[i]
			var span := posts[i + 1] - from
			for strand in 2:  # 兩股線，垂的深淺不一；三段折線就夠像
				var drop := rng.randf_range(SAG.x, SAG.y) * minf(1.0, span / HANGERS.x)
				var high := y + strand * 2.0
				var left := Vector2(from + span * 0.3, high + drop)
				var right := Vector2(from + span * 0.7, high + drop)
				var color := tray.lerp(deep, 0.3 + strand * 0.3)
				_c.draw_line(Vector2(from, high), left, color, STRAND)
				_c.draw_line(left, right, color, STRAND)
				_c.draw_line(right, Vector2(from + span, high), color, STRAND)
			if span > BOX.x + 14.0 and rng.randf() < 0.16:
				var box := Rect2(Vector2(from + span * 0.5 - BOX.x * 0.5, y + 1.0), BOX)
				_c.draw_rect(box, tray)
				_c.draw_rect(Rect2(box.position.x, box.end.y - 1.0, box.size.x, 1.0), deep)
				_c.draw_rect(Rect2(box.position + Vector2(2.0, 2.0), Vector2(2.0, 1.0)), Color(PILOT, 0.35 + 0.4 * strength))
		y += RACK


## 室內樓板：頂端一道混凝土樓板，下面有對拉孔的牆板（直縫），一條線槽與支架，偶爾一個地漏格柵。
func _interior(run: Rect2, rng: RandomNumberGenerator) -> void:
	var depth := _detail_depth(run)
	_c.draw_rect(Rect2(run.position.x, run.position.y, run.size.x, SLAB), structure)
	_line_rect(_c, Vector2(run.position.x, run.position.y + SLAB), Vector2(run.end.x, run.position.y + SLAB), seam)
	var x := run.position.x + rng.randf_range(0.0, PANEL.x * 0.5)
	while x < run.end.x:
		var width := rng.randf_range(PANEL.x, PANEL.y)
		_line_rect(_c, Vector2(x, run.position.y + SLAB), Vector2(x, run.position.y + depth), seam)
		# 對拉孔：每塊牆板兩排小點。
		for hole_y in [run.position.y + SLAB + 10.0, run.position.y + SLAB + 30.0]:
			if hole_y < run.position.y + depth:
				for hole_x in [x + width * 0.25, x + width * 0.75]:
					if hole_x < run.end.x:
						_c.draw_circle(Vector2(hole_x, hole_y), 1.2, Color(deep, 0.8))
		x += width
	# 線槽：一條橫向的槽，支架往上吊在樓板下。
	var tray_y := run.position.y + SLAB + TRAY_DROP
	if tray_y + 3.0 < run.end.y:
		_c.draw_rect(Rect2(run.position.x, tray_y, run.size.x, 3.0), structure)
		var hanger := run.position.x + rng.randf_range(8.0, 30.0)
		while hanger < run.end.x:
			_line_rect(_c, Vector2(hanger, run.position.y + SLAB), Vector2(hanger, tray_y), structure)
			hanger += rng.randf_range(36.0, 60.0)
	# 地漏格柵：偶爾一個，三條短橫槓。
	var grate := run.position.x + rng.randf_range(40.0, 120.0)
	while grate < run.end.x - 12.0:
		for k in 3:
			_line_rect(_c, Vector2(grate, run.position.y + 2.0 + k * 1.6), Vector2(grate + 10.0, run.position.y + 2.0 + k * 1.6), Color(deep, 0.9))
		grate += rng.randf_range(120.0, 220.0)


## 細節畫到多深：有 fade_depth 時就到那裡（再往下是最暗色），沒有時到整段的一半。
func _detail_depth(run: Rect2) -> float:
	return minf(fade_depth, run.size.y) if fade_depth > 0.0 else run.size.y * 0.5


## 由上往下變不透明的一塊：上緣透明、到 35% 處 0.6、底部 1.0（乘上 color 的 alpha）。用頂點顏色畫成兩段多邊形，
## 不用貼圖：整層都是沒有貼圖的三角形，一塊一次送完（BG-76 量過：貼圖和純色交錯會讓呼叫多出八百多次）。
static func _fade_rect(canvas: Batch, rect: Rect2, color: Color) -> void:
	var mid := rect.position.y + rect.size.y * 0.35
	var top := Color(color, 0.0)
	var middle := Color(color, color.a * 0.6)
	var bottom := color
	canvas.draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, mid), Vector2(rect.position.x, mid)]),
		PackedColorArray([top, top, middle, middle]))
	canvas.draw_polygon(PackedVector2Array([Vector2(rect.position.x, mid), Vector2(rect.end.x, mid), rect.end, Vector2(rect.position.x, rect.end.y)]),
		PackedColorArray([middle, middle, bottom, bottom]))


## 由上往下變透明的一塊（頂端是 color，底部完全透明），頂點顏色畫成。
static func _ramp_rect(canvas: Batch, rect: Rect2, color: Color) -> void:
	var clear := Color(color, 0.0)
	canvas.draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]),
		PackedColorArray([color, color, clear, clear]))


## 一條水平或垂直的 1 像素線，畫成 1 像素寬的矩形。
static func _line_rect(canvas: Batch, from: Vector2, to: Vector2, color: Color) -> void:
	canvas.draw_rect(Rect2(minf(from.x, to.x), minf(from.y, to.y), maxf(1.0, absf(to.x - from.x)), maxf(1.0, absf(to.y - from.y))), color)


static func _number(data: Dictionary, key: String, fallback: float, low: float, high: float, problems: PackedStringArray) -> float:
	if not data.has(key):
		return fallback
	var value: Variant = data[key]
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) < low or float(value) > high:
		problems.append("%s 要是 %s~%s 的數字（%s）" % [key, low, high, value])
		return fallback
	return float(value)
