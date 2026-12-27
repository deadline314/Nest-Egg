class_name BackWallGeometry
extends RefCounted
## The exact wall rectangles and holes used by both drawing and scenery placement.

const PANEL_TILES := 4
## 一層樓至少這麼高（像素，約一扇門）才是走道旁邊的樓。
const NEAR_STOREY := 56.0
## 棟與棟高低差超過這麼多，高的那一棟就露出側面；側牆畫這麼寬（近的樓／退到後面的樓）。
const BARE_SIDE_MIN := 10.0
const BARE_SIDE_WIDTH := 4.0
const BARE_SIDE_WIDTH_FAR := 2.0
static var _facade_support: Dictionary = {}
var columns := 0
var _panel := 64.0
var rows := 0
var holes := PackedByteArray()
var outdoor := PackedByteArray()
var facade_top := PackedFloat32Array()
var ground := PackedFloat32Array()
## 每一段立面要往下蓋到哪裡（世界 y）：這一段裡最低的空格底緣。有裂縫、下一層或懸空平台底下的空間時會比 ground 低。
var deep := PackedFloat32Array()
var modules: Array[Array] = []
var support_rects: Array[Rect2] = []
## 露在外面的樓側面（一路到地面，隔壁矮的樓會蓋掉下半截）：{"rect": Rect2 側牆（在樓的外緣）, "path": String, "from": Rect2 取自貼圖的哪一塊（0~1）, "right": bool,
## "tone": Color, "roof": float 屋簷的高度（世界 y），不加屋簷是 INF}（BG-154）。
var bare_sides: Array[Dictionary] = []
## 每一欄看得見的屋頂（世界 y）：壓頂的圖上緣多半是透明的，不能直接拿圖的上緣比高低。沒有立面的欄是 INF。
var visible_roof := PackedFloat32Array()
## 立面上真的會照到街上的光源：{"at": Vector2, "strength": float, "color": Color}（亮著的店面、門燈）。
var street_lights: Array[Dictionary] = []
## 一樓畫成打不開的門（世界矩形，BG-165）。
var barred_doors: Array[Rect2] = []

func setup(layout: LevelLayout, seed_value: int, theme: EnvironmentTheme) -> void:
	var tile := layout.tile_size
	var panel := float(tile * PANEL_TILES)
	var size := layout.pixel_size()
	_panel = panel
	columns = ceili(size.x / panel)
	rows = ceili(size.y / panel)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	holes.resize(columns * rows)
	for row in rows:
		for col in columns:
			var zone := theme.zone_at(col * PANEL_TILES) if theme != null else null
			var chance := zone.hole_chance if zone != null else 0.22
			var y := row * panel
			holes[row * columns + col] = 1 if y > panel and y < size.y - panel * 2.0 and rng.randf() < chance else 0
	var follow_platforms := theme != null and theme.facades_follow_platforms
	# 一棟樓佔幾欄：原本固定兩欄；立面寫了 varied_roofline 的區段每棟 1～3 欄不等（另一個亂數，不動原本的亂數序列）。
	var starts := PackedByteArray()
	var group_of := PackedInt32Array()
	starts.resize(columns)
	group_of.resize(columns)
	var widths := RandomNumberGenerator.new()
	widths.seed = seed_value * 31 + 7
	var run_left := 0
	var group_id := -1
	for col in columns:
		if _varied(theme.zone_at(col * PANEL_TILES) if theme != null else null):
			if run_left <= 0:
				run_left = widths.randi_range(1, 3)
				group_id += 1
				starts[col] = 1
			run_left -= 1
		else:
			run_left = 0
			starts[col] = 1 if col % 2 == 0 else 0
			if starts[col] == 1:
				group_id += 1
		group_of[col] = group_id if col > 0 or starts[col] == 1 else 0
	outdoor.resize(columns)
	facade_top.resize(columns)
	ground.resize(columns)
	deep.resize(columns)
	modules.resize(columns)
	support_rects.clear()
	street_lights.clear()
	for col in columns:
		var covered := 0
		var surface := INF
		for x in range(col * PANEL_TILES, mini((col + 1) * PANEL_TILES, layout.width)):
			covered += layout.covered_columns[x]
			# 建築站在實心地面上：單向平台是架在樓前的走道，不能把整棟樓墊到半空中（舊主題保留跟著平台長高的規則）。
			var top := layout.surface_heights[x] if follow_platforms else _solid_top(layout, x)
			if top > 0.0:
				surface = minf(surface, top)
		outdoor[col] = 1 if covered * 2 < PANEL_TILES else 0
		ground[col] = surface if surface != INF else size.y
		deep[col] = maxf(ground[col], _lowest_open_bottom(layout, col * PANEL_TILES, mini((col + 1) * PANEL_TILES, layout.width)))
		facade_top[col] = ground[col] - rng.randf_range(4.0, 9.0) * tile if starts[col] == 1 or col == 0 else facade_top[col - 1]
		facade_top[col] = minf(facade_top[col], ground[col] - 2.0 * tile)
	# 地面有高低、底下另外補牆（below）的樓：樓層照最高的那一段地面排平，不跟著坡一格一格錯開。
	var base := {}
	for col in columns:
		var house := theme.building_at(col * PANEL_TILES) if theme != null else null
		if house != null and house.below >= 0 and outdoor[col] == 1:
			base[house] = minf(base.get(house, INF), ground[col])
	for col in columns:
		var zone := theme.zone_at(col * PANEL_TILES) if theme != null else null
		var left := col * panel
		if outdoor[col] == 0:
			for row in rows:
				if holes[row * columns + col] == 0:
					support_rects.append(Rect2(left, row * panel, panel, panel).intersection(Rect2(Vector2.ZERO, size)))
		elif zone == null or zone.facades.is_empty():
			support_rects.append(Rect2(left, facade_top[col], panel, deep[col] - facade_top[col]))
		else:
			var group := col / 2 if not _varied(zone) else group_of[col]
			var facade: FacadeData = zone.facades[(seed_value + group * 7) % zone.facades.size()]
			var key := seed_value + group * 13
			# 不規則的屋頂線：同一棟樓的每一欄各自挑一樓與樓層模組，相鄰兩欄不會是同一張。
			var spread := col * 5 if facade.varied_roofline else 0
			var building := theme.building_at(col * PANEL_TILES)
			var at := building.index_at(col * PANEL_TILES) if building != null else -1
			if building != null:
				facade = building.facade
			if facade.open_air:
				facade_top[col] = deep[col]   # 什麼都不畫，連預設的店面也不畫
				continue
			var foot: float = base.get(building, ground[col])
			var y := foot - facade.ground_height
			var parts: Array[Dictionary] = []
			parts.append({"rect": Rect2(left, y, panel, facade.ground_height), "path": FacadeData.pick(facade.ground, building.ground[at] if building != null else key + spread)})
			if building != null:
				parts[0]["room"] = 0.0  # 一樓的燈真的照到街上，不跟著窗光閃
			var floors := building.floors.size() if building != null \
					else maxi(1, int((ground[col] - facade_top[col] - facade.ground_height - facade.cap_height) / facade.body_height))
			for i in floors:
				y -= facade.body_height
				parts.append({"rect": Rect2(left, y, panel, facade.body_height), "path": FacadeData.pick(facade.body, building.floors[i][at] if building != null else key + i * 3 + col % 2 + spread)})
				if building != null and not facade.distant:
					parts[-1]["room"] = fposmod(0.17 + col * 0.61803 + i * 0.37, 1.0)  # 一個模組是一戶，燈一起閃；黃金比例讓會閃的戶沿街平均分散
			var lamp: Vector3 = facade.lights.get(str(parts[0]["path"]).get_file().get_basename(), Vector3.ZERO)
			if lamp.z > 0.0:
				street_lights.append({"at": Vector2(left + lamp.x, ground[col] - lamp.y), "strength": lamp.z, "color": facade.light_color})
			var barred: Vector2 = facade.barred.get(str(parts[0]["path"]).get_file().get_basename(), Vector2.ZERO)
			if barred.y > 0.0:
				barred_doors.append(Rect2(left + barred.x - barred.y * 0.5, ground[col] - facade.ground_height, barred.y, facade.ground_height))
			y -= facade.cap_height
			parts.append({"rect": Rect2(left, y, panel, facade.cap_height), "path": FacadeData.pick(facade.cap, building.cap[at] if building != null else key + spread)})
			if building != null:
				facade_top[col] = y
			# 地面以下還有看得到的空間（屋頂的裂縫、下一層、平台底下）：同一棟樓往下多蓋幾層標準樓層，
			# 從縫裡看到的是這棟樓的牆，不是遠景。實心地形會蓋住多畫的部分。
			var below := foot
			var lower_floor := 0
			var lower_height := facade.below_height if facade.below_height > 0.0 else facade.body_height
			while below < deep[col] - 0.5:
				parts.append({"rect": Rect2(left, below, panel, lower_height),
						"path": facade.body[building.below] if building != null and building.below >= 0 and building.below < facade.body.size() else FacadeData.pick(facade.below if not facade.below.is_empty() else facade.body, key + 101 + lower_floor * 3 + col % 2)})
				below += lower_height
				lower_floor += 1
			if facade.tone != Color.WHITE:
				for part in parts.slice(1):  # 地面那一條（站著的女兒牆）照常
					part["tone"] = facade.tone
			modules[col] = parts
			for part in parts:
				support_rects.append(_opaque_wall_rect(part))
	_find_bare_sides(theme)


## 高的樓旁邊是比較矮的樓或天空：那一側補上牆的側面，不然整棟像一片切齊的紙板。只管照名單排好的樓。
func _find_bare_sides(theme: EnvironmentTheme) -> void:
	bare_sides.clear()
	visible_roof.resize(columns)
	visible_roof.fill(INF)
	var level_roof := {}   # 欄 → 屋頂是平的；垮掉的壓頂（整張都不平）不加屋簷
	for col in columns:
		for part: Dictionary in modules[col]:
			if is_equal_approx((part["rect"] as Rect2).position.y, facade_top[col]):
				var solid := _opaque_wall_rect(part)
				visible_roof[col] = solid.position.y
				level_roof[col] = solid.size.y > 0.5
	for col in columns:
		var building := theme.building_at(col * PANEL_TILES) if theme != null else null
		if modules[col].is_empty() or building == null or building.facade.low_wall:
			continue
		for right: bool in [false, true]:
			var beside := col + (1 if right else -1)
			if beside < 0 or beside >= columns or modules[beside].is_empty():
				continue
			if visible_roof[beside] - visible_roof[col] < BARE_SIDE_MIN:
				continue
			var near := not building.facade.distant
			var wide := BARE_SIDE_WIDTH if near else BARE_SIDE_WIDTH_FAR
			for part: Dictionary in modules[col]:
				var face: Rect2 = part["rect"]
				var share := wide / face.size.x
				bare_sides.append({
					"rect": Rect2(face.end.x if right else face.position.x - wide, face.position.y, wide, face.size.y), "path": part["path"],
					"from": Rect2(1.0 - share if right else 0.0, 0.0, share, 1.0), "right": right,
					"tone": part.get("tone", Color.WHITE), "roof": visible_roof[col] if level_roof.get(col, false) and near and is_equal_approx(face.position.y, facade_top[col]) else INF})


## 這個區段的立面要不要不規則的屋頂線（任一張立面寫了 varied_roofline）。
static func _varied(zone: EnvZone) -> bool:
	if zone == null:
		return false
	for facade in zone.facades:
		if facade != null and facade.varied_roofline:
			return true
	return false


## 第 x 欄最上面那個實心格的頂面（世界 y）；整欄沒有實心格回傳 INF。
static func _solid_top(layout: LevelLayout, x: int) -> float:
	for y in layout.height:
		if layout.cell(x, y) == LevelBuilder.SOLID and not layout.is_fixture(x, y):
			return float(y * layout.tile_size)
	return INF


## 第 from～to 欄（不含 to）裡最低的空格底緣（世界 y）；整段都是實心就回傳 0。
static func _lowest_open_bottom(layout: LevelLayout, from: int, to: int) -> float:
	var lowest := 0
	for x in range(from, to):
		for y in range(layout.height - 1, -1, -1):
			if layout.cell(x, y) != LevelBuilder.SOLID:
				lowest = maxi(lowest, y + 1)
				break
	return float(lowest * layout.tile_size)


static func _opaque_wall_rect(part: Dictionary) -> Rect2:
	if _facade_support.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment/facade_wall_support.json"))
		if raw is Dictionary:
			_facade_support = raw
	var rect: Rect2 = part["rect"]
	var fraction := float(_facade_support.get(part["path"], 1.0))
	rect.position.y += rect.size.y * fraction
	rect.size.y *= 1.0 - fraction
	return rect


## x 這裡的樓一層多高（像素）；室內的牆沒有樓層，回傳 INF。
func storey_height(x: float) -> float:
	var column := int(x / _panel)
	if column < 0 or column >= modules.size() or modules[column].is_empty():
		return INF
	return (modules[column][0]["rect"] as Rect2).size.y


## x 這裡的牆是不是近在走道旁邊（一層樓至少一扇門高）。遠處的小樓只是背景：不能把托架鎖在上面，也不會接到走道的影子。
func is_near(x: float) -> bool:
	return storey_height(x) >= NEAR_STOREY


func covers(rect: Rect2) -> bool:
	var uncovered: Array[Rect2] = [rect]
	for support in support_rects:
		var next: Array[Rect2] = []
		for area in uncovered:
			var overlap := area.intersection(support)
			if not overlap.has_area():
				next.append(area)
				continue
			if overlap.position.y > area.position.y:
				next.append(Rect2(area.position, Vector2(area.size.x, overlap.position.y - area.position.y)))
			if overlap.end.y < area.end.y:
				next.append(Rect2(Vector2(area.position.x, overlap.end.y), Vector2(area.size.x, area.end.y - overlap.end.y)))
			if overlap.position.x > area.position.x:
				next.append(Rect2(Vector2(area.position.x, overlap.position.y), Vector2(overlap.position.x - area.position.x, overlap.size.y)))
			if overlap.end.x < area.end.x:
				next.append(Rect2(Vector2(overlap.end.x, overlap.position.y), Vector2(area.end.x - overlap.end.x, overlap.size.y)))
		uncovered = next
		if uncovered.is_empty():
			return true
	return false
