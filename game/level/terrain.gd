class_name Terrain
extends ChunkedDrawer
## 地形：碰撞（合併後的矩形）、遮光體（讓光源投射陰影）與外觀繪製。
## 外觀採分塊繪製且只在建立時畫一次，不佔每影格效能。

const PANEL_PATH := "res://art/materials/metal_panel.png"
## 面板貼圖的邊長（像素）。實心矩形與區塊邊界都落在這個格線上，平鋪不會有接縫。
const PANEL_TEXTURE_SIZE := 16
const PlatformDeck = preload("res://game/level/environment/platform_deck.gd")

var _solid_rects: Array[Rect2] = []
var _platform_rects: Array[Rect2] = []
var _platform_decks := PlatformDeck.new()
## 有寫「是什麼」的平台（BG-163）：由 StandLook 畫，不畫架子。
var _stands: Array[StandLook.Stand] = []
## 單向平台的碰撞只有上緣這麼厚的一片。
const PLATFORM_THICK := 6.0
## 背牆幾何用來判斷平台能否在牆面固定。
var wall_geometry: BackWallGeometry
var _tile := 16
var _panel: Texture2D
var _layout: LevelLayout
## 環境主題（有地形材質時使用）；null 代表沿用單一金屬面板。
var _theme: EnvironmentTheme
## 材質貼圖快取（路徑 -> 受光貼圖）。
var _material_textures: Dictionary[String, Texture2D] = {}
## 材質覆蓋區：{ "rect": Rect2i（格）, "material": TerrainMaterialData }。例如貨櫃、天花板用不同於區段的材質。
var _regions: Array[Dictionary] = []
## 這張地圖有自己的地面剖面（GroundSection）：由它畫走道下方，不另外補光。
var has_ground_section := false
## 牆腳與天花板下緣的暗處：背牆接到地面、天花板的地方光照不進去（像素與最深的不透明度）。
const FOOT_DEPTH := 14.0
const FOOT_ALPHA := 0.4
const CEILING_DEPTH := 26.0
const CEILING_ALPHA := 0.5
## 子彈打穿牆時每隔多遠看一格、最多看多遠（像素）。
const BORE_STEP := 2.0
const BORE_MOST := 280.0
## 比這個長（像素）的實心算地面或樓板，不是站得上去的東西；最長的貨櫃是 185。
const LONGEST_THING := 190.0
const LIT_ONLY := preload("res://game/level/environment/lit_only.gdshader")
var _lit_only := ShaderMaterial.new()


func build(layout: LevelLayout, theme: EnvironmentTheme = null, regions: Array[Dictionary] = [], stands: Array[StandLook.Stand] = []) -> void:
	add_to_group(&"terrain")
	_layout = layout
	_theme = theme
	_regions = _resolve_regions(regions)
	_tile = layout.tile_size
	_panel = LitTextures.load_texture(PANEL_PATH, Vector2i(PANEL_TEXTURE_SIZE, PANEL_TEXTURE_SIZE))
	var solid_body := StaticBody2D.new()
	solid_body.name = "Solid"
	solid_body.collision_layer = Layers.WORLD
	solid_body.collision_mask = 0
	add_child(solid_body)
	for cells in layout.solid_rects:
		var rect := layout.cells_to_pixels(cells)
		_solid_rects.append(rect)
		solid_body.add_child(_make_shape(rect, false))
		for wall in _without_fixtures([rect]):   # 掛著的罩子、靠牆的冰箱不是牆：擋光會在它四周留下一塊黑框
			add_child(_make_occluder(wall))

	var platform_body := StaticBody2D.new()
	platform_body.name = "Platforms"
	platform_body.collision_layer = Layers.PLATFORM
	platform_body.collision_mask = 0
	add_child(platform_body)
	for slope in layout.slopes:
		var shape := CollisionPolygon2D.new()
		shape.polygon = _slope_shape(slope)
		solid_body.add_child(shape)
		add_child(_make_occluder_of(shape.polygon))
	for ramp in layout.ramps:
		add_child(StairRamp.make(ramp, PLATFORM_THICK))
	for cells in layout.platform_rects:
		var rect := layout.cells_to_pixels(cells)
		# 單向平台只用格子上緣的薄片做碰撞。
		var top := Rect2(rect.position, Vector2(rect.size.x, PLATFORM_THICK))
		_platform_rects.append(top)
		platform_body.add_child(_make_shape(top, true))
	_stands = stands
	_lit_only.shader = LIT_ONLY
	var every_solid := _solid_rects
	_solid_rects = _without_fixtures(every_solid)
	_platform_decks.build(layout, theme, wall_geometry, _without_stands(_platform_rects), _regions)
	_add_deck_layer("DeckSupports", _platform_decks.draw_supports)   # 支架在地形後面，走道在前面
	build_chunks(Rect2(Vector2.ZERO, layout.pixel_size()))
	_add_deck_layer("Decks", _platform_decks.draw_decks)
	if theme != null and theme.facade_ambient.a > 0.0 and not stands.is_empty():
		var ambient := _StandAmbient.new()
		ambient.name = "StandAmbient"
		ambient.terrain = self
		ambient.chunk_material = StandLook.ambient_material(theme.facade_ambient)
		add_child(ambient)
		ambient.build_chunks(Rect2(Vector2.ZERO, layout.pixel_size()))
		if not layout.slopes.is_empty():   # 底光那一次會把箱子的座畫到坡面上，坡面再蓋回來
			var cover := _SlopeCover.new()
			cover.name = "SlopeCover"
			cover.terrain = self
			add_child(cover)
			cover.build_chunks(Rect2(Vector2.ZERO, layout.pixel_size()))
	if not has_ground_section:
		var face := GroundFace.new()
		face.name = "GroundFace"
		add_child(face)
		face.build(self, _solid_rects, Rect2(Vector2.ZERO, layout.pixel_size()), _tile)
	# 亮邊自成一層：地面的自發光；站得上去的東西照著燈亮（BG-166）。
	for glowing: bool in [true, false]:
		var solids: Array[Rect2] = every_solid.filter(func(rect: Rect2) -> bool: return _is_ground(rect) == glowing and not _in_daylight(rect))
		var platforms: Array[Rect2] = _platform_rects.filter(func(rect: Rect2) -> bool: return not glowing and not _in_daylight(rect))
		var edges := TerrainEdges.new()
		edges.name = "Edges" if glowing else "StandEdges"
		edges.emissive = glowing
		edges.chunk_material = null if glowing else _lit_only
		add_child(edges)
		edges.build(solids, platforms, Rect2(Vector2.ZERO, layout.pixel_size()), _theme, _tile, layout)


func _add_deck_layer(layer_name: String, paint: Callable) -> void:
	var layer := _DeckLayer.new()
	layer.name = layer_name
	layer.terrain = self
	layer.paint = paint
	layer.chunk_material = _lit_only
	add_child(layer)
	layer.build_chunks(Rect2(Vector2.ZERO, _layout.pixel_size()))


## 地面或樓板：一路填到地圖底下，或長到不像一件東西。貨櫃底下連著地面，仍算貨櫃。
func _is_ground(rect: Rect2) -> bool:
	if rect.size.x >= LONGEST_THING:
		return true
	for region in _regions:
		if region["material"] != null and String(region["material"].id).begins_with("container") and _layout.cells_to_pixels(region["rect"]).intersects(rect):
			return false
	return rect.end.y >= _layout.pixel_size().y - 0.5


## 站在天光裡的東西（stands.json 的 daylight：玻璃橋面、橋墩），圖上自己有亮邊，不另外描。
func _in_daylight(rect: Rect2) -> bool:
	return _stands.any(func(stand: StandLook.Stand) -> bool: return stand.daylight > 0.0 and is_equal_approx(stand.rect.position.y, rect.position.y) \
			and stand.rect.position.x < rect.end.x and stand.rect.end.x > rect.position.x)


## position（世界座標）所在位置的地形材質 id；沒有環境主題或沒有材質時回傳空字串。腳步聲依此選擇地面種類。
func material_id_at(position: Vector2) -> StringName:
	var material := material_at(position)
	return material.id if material != null else &""


## position（世界座標）所在位置的地形材質（覆蓋區優先，其次是區段的材質）；沒有時回傳 null。可破壞的牆用它和周圍的地形同材質（BG-85）。
func material_at(position: Vector2) -> TerrainMaterialData:
	if _tile <= 0:
		return null
	var cell := Vector2i(int(floor(position.x / _tile)), int(floor(position.y / _tile)))
	for region in _regions:
		if (region["rect"] as Rect2i).has_point(cell) and region["material"] != null:
			return region["material"]
	if _theme != null:
		var zone := _theme.zone_at(cell.x)
		if zone != null and zone.material != null:
			return zone.material
	return null


## 這一格是不是實心地形（可破壞的牆判斷有沒有接到天花板、左右有沒有貼著牆）。
func is_solid_cell(cell: Vector2i) -> bool:
	return _layout != null and _is_solid(cell.x, cell.y)


## 從牆面上的 from 沿 direction 打穿實心地形，回傳穿出去的那一點。
## 材質沒有准許（shot_depth）、太厚、或後面通到地圖外面就是 INF。
func bore(from: Vector2, direction: Vector2, depth := -1.0) -> Vector2:
	if _layout == null:
		return Vector2.INF
	var room := Rect2(Vector2.ZERO, _layout.pixel_size())
	var allowed := INF
	var entered := -1.0
	var gone := 0.0
	while gone <= minf(allowed + maxf(entered, 0.0), BORE_MOST):
		var at := from + direction * gone
		if not room.has_point(at):
			return Vector2.INF
		if is_solid_cell(Vector2i((at / _tile).floor())):
			if entered < 0.0:
				entered = gone
			var material := material_at(at)
			allowed = minf(allowed, depth if depth > 0.0 else material.shot_depth if material != null else 0.0)
		elif entered >= 0.0:
			return at
		elif gone > _tile:
			return Vector2.INF
		gone += BORE_STEP
	return Vector2.INF


## 地形材質本體貼圖（和地形畫的是同一張、同一份快取）；畫的節點要自己留著這個參考（BG-32）。
func body_texture(material: TerrainMaterialData) -> Texture2D:
	return _material_texture(material.body) if material != null else null


## 扣掉已經寫明是什麼的那幾段，剩下的才用架子畫。
## 有自己樣子的實心物（抽油煙罩、倉櫃）不畫成牆：從實心的矩形裡挖掉。
func _without_fixtures(solids: Array[Rect2]) -> Array[Rect2]:
	var result := solids.duplicate()
	for fixture in _layout.fixtures:
		var hole := _layout.cells_to_pixels(fixture)
		var next: Array[Rect2] = []
		for solid: Rect2 in result:
			var cut := solid.intersection(hole)
			if not cut.has_area():
				next.append(solid)
				continue
			for part: Rect2 in [Rect2(solid.position, Vector2(solid.size.x, cut.position.y - solid.position.y)),
					Rect2(solid.position.x, cut.end.y, solid.size.x, solid.end.y - cut.end.y),
					Rect2(solid.position.x, cut.position.y, cut.position.x - solid.position.x, cut.size.y),
					Rect2(cut.end.x, cut.position.y, solid.end.x - cut.end.x, cut.size.y)]:
				if part.has_area():
					next.append(part)
		result = next
	return result


func _without_stands(decks: Array[Rect2]) -> Array[Rect2]:
	var result := decks.duplicate()
	for stand in _stands:
		var next: Array[Rect2] = []
		for deck: Rect2 in result:
			if not is_equal_approx(deck.position.y, stand.rect.position.y) or deck.end.x <= stand.rect.position.x or deck.position.x >= stand.rect.end.x:
				next.append(deck)
				continue
			if deck.position.x < stand.rect.position.x:
				next.append(Rect2(deck.position, Vector2(stand.rect.position.x - deck.position.x, deck.size.y)))
			if deck.end.x > stand.rect.end.x:
				next.append(Rect2(stand.rect.end.x, deck.position.y, deck.end.x - stand.rect.end.x, deck.size.y))
		result = next
	return result


func _make_shape(rect: Rect2, one_way: bool) -> CollisionShape2D:
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var node := CollisionShape2D.new()
	node.shape = shape
	node.position = rect.get_center()
	node.one_way_collision = one_way
	return node


## 斜面那一塊：上緣是斜線，下緣是最低那端的地面再往下一格（埋在實心的格子裡，接縫不會卡腳）。
func _slope_shape(slope: Vector4) -> PackedVector2Array:
	var bottom := maxf(slope.y, slope.w) + _tile
	return PackedVector2Array([Vector2(slope.x, slope.y), Vector2(slope.z, slope.w), Vector2(slope.z, bottom), Vector2(slope.x, bottom)])


func _make_occluder(rect: Rect2) -> LightOccluder2D:
	return _make_occluder_of(PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y),
	]))


func _make_occluder_of(outline: PackedVector2Array) -> LightOccluder2D:
	var polygon := OccluderPolygon2D.new()
	polygon.polygon = outline
	var occluder := LightOccluder2D.new()
	occluder.occluder = polygon
	LightKit.mark_shadow_occluder(occluder)
	return occluder


func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
	_shade_room_edges(canvas, area)
	_draw_stands(canvas, area)
	if _theme != null and not _theme.zones.is_empty():
		_draw_themed_chunk(canvas, area)
		return
	for full in _solid_rects:
		var rect := full.intersection(area)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		canvas.draw_texture_rect(_panel, rect, true)
		# 金屬面板接縫（每 2 格一條），讓大面積地形不單調。
		var x := full.position.x + _tile * 2.0
		while x < rect.end.x:
			if x > rect.position.x:
				canvas.draw_line(Vector2(x, rect.position.y + 3), Vector2(x, rect.end.y), Color(Palette.TERRAIN_EDGE, 0.5), 1.0)
			x += _tile * 2.0
		canvas.draw_rect(rect, Palette.TERRAIN_EDGE, false, 1.0)


## 背牆接到實心地面與天花板的那一條暗下來，房間才有深度。只畫在有背牆的地方；露天沒有牆就沒有。
func _shade_room_edges(canvas: CanvasItem, area: Rect2) -> void:
	if wall_geometry == null:
		return
	var walls: Array[Rect2] = []
	for wall in wall_geometry.support_rects:
		var seen := wall.intersection(area)
		if seen.has_area():
			walls.append(seen)
	for full in _solid_rects:
		var rect := full.intersection(area)
		if not rect.has_area():
			continue
		if is_equal_approx(rect.position.y, full.position.y):
			for run in _open_runs(rect, int(full.position.y / _tile) - 1):
				for wall in walls:
					ShadowPaint.shade(canvas, Vector3(run.x, run.y, full.position.y), -FOOT_DEPTH, wall, FOOT_ALPHA, false)
		if is_equal_approx(rect.end.y, full.end.y):
			for run in _open_runs(rect, int(full.end.y / _tile)):
				for wall in walls:
					ShadowPaint.shade(canvas, Vector3(run.x, run.y, full.end.y), CEILING_DEPTH, wall, CEILING_ALPHA, false)


## piece 的左右範圍裡，第 row 列不是實心的連續段（起點 x、終點 x）。
func _open_runs(piece: Rect2, row: int) -> Array[Vector2]:
	var runs: Array[Vector2] = []
	var start := -1.0
	var x := piece.position.x
	while x < piece.end.x:
		var column := int(floor(x / _tile))
		var open := row >= 0 and row < _layout.height and not _is_solid(column, row)
		if open and start < 0.0:
			start = x
		elif not open and start >= 0.0:
			runs.append(Vector2(start, x))
			start = -1.0
		x = minf(float(column + 1) * _tile, piece.end.x)
	if start >= 0.0:
		runs.append(Vector2(start, piece.end.x))
	return runs


# ---------------------------------------------------------------------------
# 材質繪製：本體平鋪 + 外露的頂端與左右邊緣各蓋一條材質條
# ---------------------------------------------------------------------------

func _draw_themed_chunk(canvas: CanvasItem, area: Rect2) -> void:
	for full in _solid_rects:
		var rect := full.intersection(area)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		# 依區段把矩形切成一段一段（每段同一種材質）。
		var x := rect.position.x
		while x < rect.end.x:
			var tile_x := int(floor(x / _tile))
			var zone := _theme.zone_at(tile_x)
			var next_x := rect.end.x
			for other in _theme.zones:
				if other != null and other.from_tile * _tile > x and other.from_tile * _tile < next_x:
					next_x = float(other.from_tile * _tile)
			if zone != null and zone.material != null:
				_draw_piece(canvas, zone.material, Rect2(x, rect.position.y, next_x - x, rect.size.y), full)
			x = next_x
	for slope in _layout.slopes:
		_draw_slope(canvas, slope, area)
	_draw_regions(canvas, area)


## 把地圖 JSON 的覆蓋區（x0、x1、y0、y1 為格座標，material 為材質 id）換成材質資源；壞掉的略過並記錄。
func _resolve_regions(raw: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in raw:
		var id := str(entry.get("material", ""))
		var path := "res://data/environment/materials/%s.tres" % id
		var material: TerrainMaterialData = load(path) as TerrainMaterialData if ResourceLoader.exists(path) else null
		if material == null or not (entry.has("x0") and entry.has("x1") and entry.has("y0") and entry.has("y1")) or int(entry["x1"]) < int(entry["x0"]) or int(entry["y1"]) < int(entry["y0"]):
			push_warning("[Terrain] 材質覆蓋區無效（material=%s），已略過：%s" % [id, entry])
			continue
		var x0 := int(entry["x0"])
		var y0 := int(entry["y0"])
		result.append({"rect": Rect2i(x0, y0, int(entry["x1"]) - x0 + 1, int(entry["y1"]) - y0 + 1), "material": material})
	return result


## 覆蓋區：只蓋在實心格上（逐列找出連續的實心格），外露判斷用鄰格，所以疊在地面上的貨櫃只有外側才有邊條。
func _draw_regions(canvas: CanvasItem, area: Rect2) -> void:
	for region in _regions:
		var cells: Rect2i = region["rect"]
		var material: TerrainMaterialData = region["material"]
		for row in range(cells.position.y, cells.end.y):
			var start := -1
			for column in range(cells.position.x, cells.end.x + 1):
				var solid := column < cells.end.x and _is_solid(column, row)
				if solid and start < 0:
					start = column
				elif not solid and start >= 0:
					var run := Rect2(start * _tile, row * _tile, (column - start) * _tile, _tile)
					var piece := run.intersection(area)
					if piece.size.x > 0.0 and piece.size.y > 0.0:
						_draw_piece(canvas, material, piece, run)
					start = -1


func _draw_piece(canvas: CanvasItem, material: TerrainMaterialData, piece: Rect2, full: Rect2) -> void:
	var scale_factor := float(material.texture_scale)
	var body := _material_texture(material.body)
	var body_scale := material.effective_body_scale()
	canvas.draw_texture_rect_region(body, piece, Rect2(piece.position * body_scale, piece.size * body_scale))
	var top_h := material.top_height
	var side_w := material.side_width
	# 頂端：上方那一格不是實心的欄才有頂面。
	var top_tex := _material_texture(material.top)
	for run in _exposed_runs_x(piece, full):
		var dest := Rect2(run.x, piece.position.y, run.y - run.x, top_h)
		canvas.draw_texture_rect_region(top_tex, dest, Rect2(dest.position.x * scale_factor, 0.0, dest.size.x * scale_factor, top_h * scale_factor))
	# 左右邊緣：外側那一格不是實心的列才有側邊。
	var side_tex := _material_texture(material.side)
	for run in _exposed_runs_y(piece, full, true):
		var dest := Rect2(piece.position.x, run.x, side_w, run.y - run.x)
		canvas.draw_texture_rect_region(side_tex, dest, Rect2(0.0, dest.position.y * scale_factor, side_w * scale_factor, dest.size.y * scale_factor))
	for run in _exposed_runs_y(piece, full, false):
		# 寬度給負的只會左右翻，位置不會跟著移：從邊緣往內一條的寬度開始畫，才不會跑到牆外面（BG-161）。
		var dest := Rect2(piece.end.x - side_w, run.x, -side_w, run.y - run.x)
		canvas.draw_texture_rect_region(side_tex, dest, Rect2(0.0, run.x * scale_factor, side_w * scale_factor, (run.y - run.x) * scale_factor))


## 斜面：本體貼圖照世界座標接著地面鋪，頂端那一條沿著斜線走。照區段切開，只畫落在 area 的部分。
func _draw_slope(canvas: CanvasItem, slope: Vector4, area: Rect2) -> void:
	var x := maxf(slope.x, area.position.x)
	var end := minf(slope.z, area.end.x)
	while x < end:
		var next := minf(floorf(x / _tile + 1.0) * _tile, end)
		var a := lerpf(slope.y, slope.w, (x - slope.x) / (slope.z - slope.x))
		var b := lerpf(slope.y, slope.w, (next - slope.x) / (slope.z - slope.x))
		var low := ceilf((maxf(a, b) - 0.01) / _tile) * _tile
		var zone := _theme.zone_at(int(x / _tile))
		if zone != null and zone.material != null and minf(a, b) < area.end.y and low >= area.position.y:
			var material := zone.material
			var body := _material_texture(material.body)
			var body_px := Vector2.ONE * material.effective_body_scale() / body.get_size()
			_strip(canvas, body, x, next, a, b, low - a, low - b, Vector2(x, a) * body_px, Vector2(next, b) * body_px, Vector2(next, low) * body_px, Vector2(x, low) * body_px)
			var top := _material_texture(material.top)
			var top_px := Vector2.ONE * float(material.texture_scale) / top.get_size()
			var deep := material.top_height * top_px.y
			_strip(canvas, top, x, next, a, b, material.top_height, material.top_height,
					Vector2(x * top_px.x, 0.0), Vector2(next * top_px.x, 0.0), Vector2(next * top_px.x, deep), Vector2(x * top_px.x, deep))
		x = next


func _strip(canvas: CanvasItem, texture: Texture2D, x: float, next: float, a: float, b: float, down_a: float, down_b: float, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var points := PackedVector2Array([Vector2(x, a), Vector2(next, b), Vector2(next, b + down_b), Vector2(x, a + down_a)])
	if down_a <= 0.01 or down_b <= 0.01:   # 尖的那一端只剩三個角
		points.remove_at(3 if down_a <= 0.01 else 2)
		canvas.draw_colored_polygon(points, Color.WHITE, PackedVector2Array([ua, ub, uc] if down_a <= 0.01 else [ua, ub, ud]), texture)
		return
	canvas.draw_colored_polygon(points, Color.WHITE, PackedVector2Array([ua, ub, uc, ud]), texture)


func _material_texture(path: String) -> Texture2D:
	if not _material_textures.has(path):
		_material_textures[path] = LitTextures.load_texture(path, Vector2i(64, 64))
	return _material_textures[path]


func _is_solid(cell_x: int, cell_y: int) -> bool:
	return _layout.cell(cell_x, cell_y) == LevelBuilder.SOLID or _layout.on_slope(cell_x, cell_y)


func _is_exposed_above(piece: Rect2, x: float) -> bool:
	return not _is_solid(int(floor(x / _tile)), int(floor(piece.position.y / _tile)) - 1)


## 沿 piece 頂邊找出上方不是實心的連續範圍（回傳 Vector2(起點 x, 終點 x) 的陣列）。
func _exposed_runs_x(piece: Rect2, _full: Rect2) -> Array[Vector2]:
	var runs: Array[Vector2] = []
	var row := int(floor(piece.position.y / _tile))
	var start := -1.0
	var x := piece.position.x
	while x < piece.end.x:
		var cell_x := int(floor(x / _tile))
		var segment_end := minf(float(cell_x + 1) * _tile, piece.end.x)
		var open := not _is_solid(cell_x, row - 1)
		if open and start < 0.0:
			start = x
		elif not open and start >= 0.0:
			runs.append(Vector2(start, x))
			start = -1.0
		x = segment_end
	if start >= 0.0:
		runs.append(Vector2(start, piece.end.x))
	return runs


## 沿 piece 的左（left = true）或右邊緣找出外側不是實心的連續範圍（y 起點、終點）。
func _exposed_runs_y(piece: Rect2, _full: Rect2, left: bool) -> Array[Vector2]:
	var runs: Array[Vector2] = []
	var column := int(floor(piece.position.x / _tile)) - 1 if left else int(floor((piece.end.x - 0.01) / _tile)) + 1
	var start := -1.0
	var y := piece.position.y
	while y < piece.end.y:
		var cell_y := int(floor(y / _tile))
		var segment_end := minf(float(cell_y + 1) * _tile, piece.end.y)
		var open := not _is_solid(column, cell_y)
		if open and start < 0.0:
			start = y
		elif not open and start >= 0.0:
			runs.append(Vector2(start, y))
			start = -1.0
		y = segment_end
	if start >= 0.0:
		runs.append(Vector2(start, piece.end.y))
	return runs


func _draw_stands(canvas: CanvasItem, area: Rect2) -> void:
	for stand in _stands:
		if stand.rect.position.x < area.end.x and stand.rect.end.x > area.position.x:
			StandLook.draw(canvas, stand, area, _material_texture)


## 站得上去的東西再以立面的底光畫一次。
class _StandAmbient:
	extends ChunkedDrawer

	var terrain: Terrain

	func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
		terrain._draw_stands(canvas, area)


## 走道、架子與它們的支架：沒有燈就暗（BG-166）。
class _DeckLayer:
	extends ChunkedDrawer

	var terrain: Terrain
	var paint: Callable

	func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
		paint.call(canvas, area, terrain._material_texture)


class _SlopeCover:
	extends ChunkedDrawer

	var terrain: Terrain

	func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
		for slope in terrain._layout.slopes:
			terrain._draw_slope(canvas, slope, area)
