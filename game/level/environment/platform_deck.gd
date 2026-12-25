extends RefCounted
## Static, chunked visuals for ordinary one-way platforms. The collision surface
## is always at deck.position.y. Steel below it is scenery.

const DECK_DEPTH := 4.0
const BEAM_DEPTH := 12.0
## 平台把光擋住，下方貼著背牆的地方暗下來：多深（像素）、最深的地方多暗。只畫在真的有背牆的範圍。
const UNDER_DEPTH := 34.0
const UNDER_ALPHA := 0.62
const MOUNT_REACH := 14.0
const MOUNT_INSET := 11.0
const SUPPORT_SPACING := 76.0
## 吊桿最多往上接幾格（NE-462）：更高的實心（室外地圖頂端墊滿的那一片）看不到，吊上去只會是一根細黑線一路到畫面頂端。
const MAX_HANG_TILES := 4
## 落地的柱子比吊桿少（NE-462）：長走道下面每隔這麼遠才一根，兩端一定有。
const POST_SPACING := 160.0
## 落地柱的寬度、柱腳鋼板與柱頭托架（像素）：讀得出是一根有粗細、上下有接點的鋼柱，不是一條細黑線。
const POST_WIDTH := 7.0
const POST_BASE := Vector2(15.0, 4.0)
const POST_CAP := Vector2(11.0, 3.0)
## 落地柱要離地圖上放的東西（門、電話亭、人物、拾取物、互動物件、敵人出生點）至少這麼遠（像素）；
## 落在上面就沿著走道挪一格一格找空位，走道上找不到就不立這根（NE-462：廣場水尺左邊那根壓在拾取標記上）。
const POST_CLEAR := 14.0
## 燈具比較寬，柱子離燈至少這麼遠，不壓在燈籠或燈頭上（BG-144）。
const POST_LAMP_CLEAR := 26.0
const MODULE_SPACING := 36
const OUTLINE := Color("#151c25")
const STEEL := Color("#4c5869")
const STEEL_DARK := Color("#2e3845")
const STEEL_EDGE := Color("#8290a0")
## 落地柱站在髒牆前面：鋼色壓暗，再流一層和擺設共用的鏽水（一張 256 貼圖像素＝64 世界像素，接得起來）。
const POST_GRIME := preload("res://art/environment/walls/prop_grime.png")
const POST_GRIME_SPAN := 64.0
const POST_RUST := Color(0.27, 0.17, 0.12, 0.7)
const POST_DIM := 0.62
const CONTACT_SHADOW := Color(0.018, 0.025, 0.039, 0.52)

enum SupportKind { WALL, HANGER, POST }


class Support:
	var x: float
	var top: float
	var end: float
	var reach: float
	var kind: SupportKind
	## 固定點下面的牆有多長可以流鏽水（像素）。
	var stain: float
	## 下半截在樓的後面，看不到柱腳。
	var behind := false


var _decks_by_chunk: Dictionary[int, Array] = {}
var _supports_by_chunk: Dictionary[int, Array] = {}
var _tile: int
var _layout: LevelLayout
var _walls: BackWallGeometry
var _theme: EnvironmentTheme
var _material_boundaries := PackedFloat32Array()
## 地圖的材質覆蓋區（格子範圍與材質）：走道落在裡面就整塊用那個材質，例如木踏板。
var _regions: Array[Dictionary] = []
## 這張地圖自己的架子（BG-160）；null＝原本的鋼架。
var _look: DeckLook


func build(layout: LevelLayout, theme: EnvironmentTheme, walls: BackWallGeometry, decks: Array[Rect2], regions: Array[Dictionary] = []) -> void:
	_layout = layout
	_walls = walls
	_tile = layout.tile_size
	_theme = theme
	_look = DeckLook.for_theme(theme)
	_material_boundaries.clear()
	if _theme != null:
		for zone in _theme.zones:
			if zone != null:
				_material_boundaries.append(float(zone.from_tile * _tile))
	_regions = regions
	for region in regions:
		var cells: Rect2i = region["rect"]
		_material_boundaries.append(float(cells.position.x * _tile))
		_material_boundaries.append(float(cells.end.x * _tile))
	_material_boundaries.sort()
	_decks_by_chunk.clear()
	_supports_by_chunk.clear()
	for deck in decks:
		for chunk in range(_chunk_at(deck.position.x), _chunk_at(deck.end.x - 1.0) + 1):
			if not _decks_by_chunk.has(chunk):
				_decks_by_chunk[chunk] = []
			_decks_by_chunk[chunk].append(deck)
		_add_supports(deck, walls)


func draw_supports(canvas: CanvasItem, area: Rect2, texture_for: Callable) -> void:
	_shade_under(canvas, area)
	if _look != null:
		_look.load_art(texture_for)
		for support: Support in _supports_by_chunk.get(_chunk_at(area.position.x), []):
			match support.kind:
				SupportKind.WALL:
					_look.draw_brace(canvas, Vector2(support.x, support.top), signf(support.reach), support.stain)
				SupportKind.HANGER:
					_look.draw_hanger(canvas, support.x, minf(support.top, support.end), maxf(support.top, support.end))
				SupportKind.POST:
					_look.draw_post(canvas, support.x, support.top, support.end, not support.behind)
		return
	for support: Support in _supports_by_chunk.get(_chunk_at(area.position.x), []):
		match support.kind:
			SupportKind.WALL:
				_draw_wall_brace(canvas, support)
			SupportKind.HANGER:
				_draw_vertical_support(canvas, support, true)
			SupportKind.POST:
				_draw_post(canvas, support)


## 平台底下的暗處：從鋼梁下緣往下漸漸散開，兩端也散開；下方很近的地方就有地面時跟著變淺。
func _shade_under(canvas: CanvasItem, area: Rect2) -> void:
	if _walls == null:
		return
	for deck: Rect2 in _decks_by_chunk.get(_chunk_at(area.position.x), []):
		var top := deck.position.y + BEAM_DEPTH - 1.0
		var band := Rect2(deck.position.x, top, deck.size.x, UNDER_DEPTH).intersection(area)
		for wall in _walls.support_rects:
			if wall.intersects(band) and _walls.is_near(wall.get_center().x):
				ShadowPaint.shade(canvas, Vector3(deck.position.x, deck.end.x, top), UNDER_DEPTH, wall.intersection(area), UNDER_ALPHA)


func draw_decks(canvas: CanvasItem, area: Rect2, texture_for: Callable) -> void:
	for full: Rect2 in _decks_by_chunk.get(_chunk_at(area.position.x), []):
		var left := maxf(area.position.x, full.position.x)
		var right := minf(area.end.x, full.end.x)
		var y := full.position.y
		if _look != null and _region_material(Vector2i(floori(left / _tile), floori(y / _tile))) == null:
			var deck_row := floori(y / _tile)
			_look.draw_deck(canvas, full, left, right, _layout.cell(floori(full.position.x / _tile) - 1, deck_row) == LevelBuilder.SOLID,
					_layout.cell(floori(full.end.x / _tile), deck_row) == LevelBuilder.SOLID)
			continue
		_band(canvas, left, y, right - left, BEAM_DEPTH, OUTLINE)
		_draw_material_faces(canvas, left, right, y, texture_for)
		var first_module := maxi(1, ceili((left - full.position.x - 1.0) / MODULE_SPACING))
		var first_seam := int(full.position.x) + first_module * MODULE_SPACING
		for seam in range(first_seam, mini(ceili(right), int(full.end.x) - 2), MODULE_SPACING):
			if seam >= left:
				_band(canvas, seam, y + DECK_DEPTH + 1.0, 1.0, BEAM_DEPTH - DECK_DEPTH - 2.0, OUTLINE)
			if seam + 1 < right:
				_band(canvas, seam + 1.0, y + DECK_DEPTH + 1.0, 1.0, BEAM_DEPTH - DECK_DEPTH - 2.0, STEEL_EDGE.darkened(0.22))
		var row := floori(y / _tile)
		if left == full.position.x:
			_draw_end(canvas, full, _layout.cell(floori(left / _tile) - 1, row) == LevelBuilder.SOLID, true)
		if right == full.end.x:
			_draw_end(canvas, full, _layout.cell(floori(right / _tile), row) == LevelBuilder.SOLID, false)


func _draw_material_faces(canvas: CanvasItem, left: float, right: float, y: float, texture_for: Callable) -> void:
	var x := left
	for boundary in _material_boundaries:
		if boundary <= x:
			continue
		if boundary >= right:
			break
		_draw_deck_face(canvas, Vector2(x, boundary), y, texture_for)
		x = boundary
	_draw_deck_face(canvas, Vector2(x, right), y, texture_for)


func _draw_deck_face(canvas: CanvasItem, span: Vector2, y: float, texture_for: Callable) -> void:
	var left := span.x
	var width := span.y - span.x
	var zone := _theme.zone_at(floori(left / _tile)) if _theme != null else null
	var material: TerrainMaterialData = zone.material if zone != null else null
	var own := _region_material(Vector2i(floori(left / _tile), floori(y / _tile)))
	if own != null:
		material = own
	var trim := STEEL_EDGE
	_band(canvas, left, y, width, DECK_DEPTH, STEEL_EDGE)
	if material != null:
		var scale_factor := float(material.texture_scale)
		var texture: Texture2D = texture_for.call(material.top)
		var dest := Rect2(left, y, width, DECK_DEPTH)
		canvas.draw_texture_rect_region(texture, dest, Rect2(left * scale_factor, 0, width * scale_factor, DECK_DEPTH * scale_factor))
		if material.edge_color.a > 0.0:
			trim = trim.lerp(Color(material.edge_color, 1.0), 0.27)
	_band(canvas, left, y + DECK_DEPTH - 1.0, width, 1.0, trim)
	if own != null:
		# 不是鋼走道：下面的立面也用同一種材質，不畫鋼梁。
		var body: Texture2D = texture_for.call(own.body)
		var face := Rect2(left, y + DECK_DEPTH, width, BEAM_DEPTH - DECK_DEPTH - 1.0)
		canvas.draw_texture_rect_region(body, face, Rect2(face.position * own.effective_body_scale(), face.size * own.effective_body_scale()))
		return
	_band(canvas, left, y + DECK_DEPTH, width, BEAM_DEPTH - DECK_DEPTH - 2.0, STEEL)
	_band(canvas, left, y + DECK_DEPTH + 2.0, width, BEAM_DEPTH - DECK_DEPTH - 4.0, STEEL_DARK)
	_band(canvas, left, y + BEAM_DEPTH - 2.0, width, 1.0, STEEL)


func _region_material(cell: Vector2i) -> TerrainMaterialData:
	for region in _regions:
		if (region["rect"] as Rect2i).has_point(cell):
			return region["material"]
	return null


func _draw_end(canvas: CanvasItem, deck: Rect2, joins_solid: bool, left: bool) -> void:
	var width := minf(6.0 if joins_solid else 4.0, deck.size.x * 0.5)
	var x := deck.position.x if left else deck.end.x - width
	var y := deck.position.y + DECK_DEPTH
	_band(canvas, x, y, width, BEAM_DEPTH - DECK_DEPTH, OUTLINE)
	_band(canvas, x, y, width - 1.0, BEAM_DEPTH - DECK_DEPTH - 1.0, STEEL)
	if width >= 4.0:
		_bolt(canvas, Vector2(x + 2.0, y + 2.0))
		if joins_solid:
			_bolt(canvas, Vector2(x + 2.0, y + 5.0))


func _add_supports(deck: Rect2, walls: BackWallGeometry) -> void:
	var inset := minf(MOUNT_INSET, deck.size.x * 0.5)
	var span := deck.size.x - inset * 2.0
	var count := ceili(span / SUPPORT_SPACING) + 1
	var last_post := -INF
	for i in count:
		var ratio := float(i) / maxf(1.0, count - 1)
		var support := Support.new()
		support.x = floorf(deck.position.x + inset + ratio * span)
		support.top = deck.position.y + BEAM_DEPTH - 1.0
		var direction := 1.0 if ratio <= 0.5 else -1.0
		support.reach = direction * minf(MOUNT_REACH, deck.size.x - inset)
		var mount := Rect2(support.x - 2.0, support.top, 4.0, 16.0)
		if walls != null and walls.covers(mount) and walls.is_near(support.x):
			support.kind = SupportKind.WALL
			support.end = mount.end.y
			support.stain = _wall_below(mount.end.y, support.x, walls)
		elif not _resolve_open_support(support, floori(deck.position.y / _tile)):
			continue
		if support.kind == SupportKind.POST and not _clear_post_spot(support, deck):
			continue
		if support.kind == SupportKind.POST:
			var is_end := i == 0 or i == count - 1
			# 有自己外觀的架子只在兩端立柱子，多了像一排籠子（BG-160）。
			if not is_end and (_look != null or support.x - last_post < POST_SPACING):
				continue
			last_post = support.x
		var chunk := _chunk_at(support.x)
		if not _supports_by_chunk.has(chunk):
			_supports_by_chunk[chunk] = []
		_supports_by_chunk[chunk].append(support)


## 固定點往下還有多長的牆（最多一塊鏽水的長度），鏽水不流到地上或露天的地方。
func _wall_below(top: float, x: float, walls: BackWallGeometry) -> float:
	var length := 0.0
	while length < DeckLook.STAIN.size.y and walls.covers(Rect2(x - 4.0, top + length, 8.0, 4.0)) \
			and _layout.cell(floori(x / _tile), floori((top + length + 4.0) / _tile)) != LevelBuilder.SOLID:
		length += 4.0
	return length


## 落地柱碰到地圖上放的東西時，沿著走道往左右各挪一格、兩格……找空位（重新找落點）；都不行回傳 false。
func _clear_post_spot(support: Support, deck: Rect2) -> bool:
	if not _post_blocked(support):
		return true
	var origin := support.x
	var deck_row := floori(deck.position.y / _tile)
	for step in range(1, 6):
		for sign_x: float in [1.0, -1.0]:
			var x := origin + sign_x * step * _tile
			if x < deck.position.x + 3.0 or x > deck.end.x - 3.0:
				continue
			support.x = x
			if _resolve_open_support(support, deck_row) and support.kind == SupportKind.POST and not _post_blocked(support):
				return true
	support.x = origin
	return false


func _post_blocked(support: Support) -> bool:
	var column := floori(support.x / _tile)
	if _theme != null and _theme.clear_fronts.any(func(span: Vector2i) -> bool: return column >= span.x and column <= span.y):
		return true
	for spawn: Dictionary in _layout.spawns:
		var at: Vector2 = spawn["position"]
		if absf(at.x - support.x) < POST_CLEAR and at.y >= support.top - 4.0 and at.y <= support.end + 4.0:
			return true
	for lamp in _layout.lamps:
		if absf(lamp.x - support.x) < POST_LAMP_CLEAR and lamp.y >= support.top - 4.0 and lamp.y <= support.end + 4.0:
			return true
	# 下面的小平台就吊在這條走道上：柱子踩在它上面等於自己撐自己（BG-144）。
	var landing := floori(support.end / _tile)
	if landing < _layout.height and _layout.cell(column, landing) == LevelBuilder.PLATFORM and support.end - support.top <= MAX_HANG_TILES * _tile:
		return true
	return false


func _resolve_open_support(support: Support, deck_row: int) -> bool:
	var column := floori(support.x / _tile)
	for row in range(deck_row - 1, maxi(-1, deck_row - 1 - MAX_HANG_TILES), -1):
		match _layout.cell(column, row):
			LevelBuilder.SOLID:
				support.kind = SupportKind.HANGER
				support.end = float((row + 1) * _tile)
				return true
			LevelBuilder.PLATFORM:
				support.kind = SupportKind.HANGER
				support.end = minf(support.top - 1.0, row * _tile + BEAM_DEPTH - 1.0)
				return true
	# 上方近處沒有可以吊的東西、下方也沒有地面（NE-462）：不畫支撐（甲板本身的鋼梁就夠），
	# 不再畫一根吊到畫面外的細黑桿——室外那幾根從畫面頂端垂到地面的黑線就是它。
	return _stand_on_floor(support, deck_row)


func _stand_on_floor(support: Support, deck_row: int) -> bool:
	var column := floori(support.x / _tile)
	for row in range(deck_row + 1, _layout.height):
		match _layout.cell(column, row):
			LevelBuilder.SOLID, LevelBuilder.PLATFORM:
				# 落在地面，或落在下一層走道的甲板上（NE-462：上下兩層的走道，上層原本沒有任何支撐）。
				support.kind = SupportKind.POST
				support.end = float(row * _tile)
				support.behind = false
				if _look != null:
					_step_behind_wall(support)
				return support.end > support.top
	return false


## 柱子立在樓的後面：從屋頂後面冒出來，不擋在攤位前面（BG-160）。
func _step_behind_wall(support: Support) -> void:
	if _walls == null or not _walls.is_near(support.x):
		return
	for wall in _walls.support_rects:
		if support.x >= wall.position.x and support.x < wall.end.x and wall.end.y > support.top and wall.position.y < support.end:
			support.end = maxf(support.top, wall.position.y)
			support.behind = true


func _draw_wall_brace(canvas: CanvasItem, support: Support) -> void:
	var x := support.x
	var top := support.top
	var end := support.end
	var tip := x + support.reach
	_band(canvas, x - 3.0, top + 2.0, 7.0, end - top, CONTACT_SHADOW)
	_band(canvas, x - 2.0, top, 5.0, end - top, OUTLINE)
	_band(canvas, x - 1.0, top, 3.0, end - top - 1.0, STEEL_DARK)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(x, top), Vector2(tip, top), Vector2(tip, top + 2.0), Vector2(x, end - 3.0),
	]), STEEL)
	canvas.draw_line(Vector2(tip, top + 2.0), Vector2(x, end - 3.0), OUTLINE, 2.0)
	canvas.draw_line(Vector2(lerpf(tip, x, 0.12), top + 2.0), Vector2(x, end - 5.0), STEEL_EDGE, 1.0)
	_bolt(canvas, Vector2(x, end - 3.0))


func _draw_vertical_support(canvas: CanvasItem, support: Support, hanging: bool) -> void:
	var x := support.x
	var from := minf(support.top, support.end)
	var to := maxf(support.top, support.end)
	var width := 3.0 if hanging else 5.0
	_band(canvas, x - 1.0, from, width, to - from, OUTLINE)
	_band(canvas, x - 1.0, from, 1.0, to - from, STEEL)
	var mount_y := from if hanging else maxf(from, to - 3.0)
	_band(canvas, x - 3.0, mount_y, width + 4.0, minf(3.0, to - from), STEEL_DARK)


## 落地柱：有粗細的鋼柱（外框、暗面、受光的亮邊），柱頭托住甲板的鋼梁，柱腳一塊鋼板落在地面。
func _draw_post(canvas: CanvasItem, support: Support) -> void:
	var x := support.x
	var top := support.top
	var bottom := support.end
	if bottom <= top:
		return
	var left := x - POST_WIDTH * 0.5
	_band(canvas, left - 1.0, top + 2.0, POST_WIDTH + 3.0, bottom - top, CONTACT_SHADOW)
	_band(canvas, left - 1.0, top, POST_WIDTH + 2.0, bottom - top, OUTLINE)
	_band(canvas, left, top, POST_WIDTH, bottom - top, STEEL_DARK.darkened(1.0 - POST_DIM))
	_band(canvas, left, top, 2.0, bottom - top, STEEL.darkened(1.0 - POST_DIM))
	_band(canvas, left + 1.0, top, 1.0, bottom - top, STEEL_EDGE.darkened(1.0 - POST_DIM))
	var texels := POST_GRIME.get_width() / POST_GRIME_SPAN
	var from := Vector2(fposmod(x * 5.0, POST_GRIME_SPAN - POST_WIDTH), 0.0)
	var y := top
	while y < bottom:
		var piece := Vector2(POST_WIDTH, minf(POST_GRIME_SPAN, bottom - y))
		canvas.draw_texture_rect_region(POST_GRIME, Rect2(Vector2(left, y), piece), Rect2(from * texels, piece * texels), POST_RUST)
		y += POST_GRIME_SPAN
	_band(canvas, x - POST_CAP.x * 0.5, top, POST_CAP.x, POST_CAP.y, OUTLINE)
	_band(canvas, x - POST_CAP.x * 0.5 + 1.0, top, POST_CAP.x - 2.0, 1.0, STEEL_EDGE.darkened(1.0 - POST_DIM))
	_band(canvas, x - POST_BASE.x * 0.5, bottom - POST_BASE.y, POST_BASE.x, POST_BASE.y, OUTLINE)
	_band(canvas, x - POST_BASE.x * 0.5 + 1.0, bottom - POST_BASE.y, POST_BASE.x - 2.0, 1.0, STEEL.darkened(1.0 - POST_DIM))
	_bolt(canvas, Vector2(x - POST_BASE.x * 0.5 + 2.0, bottom - 2.0))
	_bolt(canvas, Vector2(x + POST_BASE.x * 0.5 - 4.0, bottom - 2.0))


static func _chunk_at(x: float) -> int:
	return floori(x / ChunkedDrawer.CHUNK_WIDTH)


static func _band(canvas: CanvasItem, x: float, y: float, width: float, height: float, color: Color) -> void:
	if width > 0.0 and height > 0.0:
		canvas.draw_rect(Rect2(x, y, width, height), color)


static func _bolt(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_rect(Rect2(at + Vector2(0.0, 1.0), Vector2(2.0, 1.0)), OUTLINE)
	canvas.draw_rect(Rect2(at, Vector2(2.0, 1.0)), STEEL_EDGE)
