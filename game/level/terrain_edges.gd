class_name TerrainEdges
extends ChunkedDrawer
## 地形與平台的亮邊：自發光，環境光再暗也看得到可站立的表面，跳躍落點不會看不清。
## 只畫頂面的一條窄邊；地形本體仍然受光。亮邊是材質磨亮的稜角在反光（BG-141）：上緣亮、往下淡掉，
## 沿線有深有淡（磨損處亮、髒的地方暗，位置固定），不是一條一樣亮的介面線。
## 地面的亮邊自發光；貨櫃、架子、窗台、欄杆平台這些站得上去的東西 emissive = false，燈與槍燈照到才亮（BG-166）。

const SOLID_EDGE_ALPHA := 0.55
const PLATFORM_EDGE_ALPHA := 0.7
## 明暗沿線多長變一次（像素）、最髒處剩幾成亮度、亮邊下緣剩幾成。
const WEAR_STEP := 9.0
const WEAR_LOW := 0.55
const LOWER_LIP := 0.2

var _solid_tops: Array[Rect2] = []
var _platform_tops: Array[Rect2] = []
## 環境主題（亮邊顏色取自各區段材質的 edge_color）；null 代表使用預設亮邊色。
var _theme: EnvironmentTheme
var _tile := 16
var _layout: LevelLayout
## 正在畫的這個區塊的三角形：全部收齊才送出，一個區塊只畫一次。
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func _init() -> void:
	emissive = true


## 傳入地形的實心矩形與單向平台矩形（世界座標），並依地圖範圍建立區塊。
func build(solids: Array[Rect2], platforms: Array[Rect2], bounds: Rect2, theme: EnvironmentTheme = null, tile := 16, layout: LevelLayout = null) -> void:
	_layout = layout
	_solid_tops = solids if layout == null or layout.slopes.is_empty() else _outside_slopes(solids)
	_platform_tops = platforms
	_theme = theme
	_tile = tile
	build_chunks(bounds)


## 斜面底下的格子不畫亮邊（埋在土裡），只留露在外面的那幾段。
func _outside_slopes(solids: Array[Rect2]) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for full in solids:
		var row := int(full.position.y / _tile) - 1
		var start := full.position.x
		var x := start
		while x <= full.end.x:
			if x == full.end.x or _layout.on_slope(int(x / _tile), row):
				if x > start:
					result.append(Rect2(start, full.position.y, x - start, full.size.y))
				start = x + _tile
			x += _tile
	return result


func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
	_points.clear()
	_colors.clear()
	_indices.clear()
	for full in _solid_tops:
		if full.position.y < area.position.y or full.position.y > area.end.y:
			continue
		_draw_line_segments(full, maxf(full.position.x, area.position.x), minf(full.end.x, area.end.x), SOLID_EDGE_ALPHA, 2.0)
	for full in _platform_tops:
		_draw_line_segments(full, maxf(full.position.x, area.position.x), minf(full.end.x, area.end.x), PLATFORM_EDGE_ALPHA, 1.0)
	if _layout != null:
		for slope: Vector4 in _layout.slopes if emissive else _layout.ramps:
			if _layout.stairs.has(slope):
				continue
			var from := maxf(slope.x, area.position.x)
			var to := minf(slope.z, area.end.x)
			if to > from and minf(slope.y, slope.w) < area.end.y and maxf(slope.y, slope.w) >= area.position.y:
				var color := _edge_color((from + to) * 0.5, SOLID_EDGE_ALPHA)
				_draw_lip(slope.y, from, to, PackedFloat32Array([from, to]), PackedColorArray([color, color]), 2.0, (slope.w - slope.y) / (slope.z - slope.x), slope.x)
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points, _colors)


## 畫一段亮邊；有環境主題時依區段切開，各段用該區段材質指定的顏色。材質有 edge_fade 的段，兩端照整段（不是這個區塊）漸變。
func _draw_line_segments(full: Rect2, from_x: float, to_x: float, default_alpha: float, width: float) -> void:
	if to_x <= from_x:
		return
	var x := from_x
	while x < to_x:
		var next_x := to_x
		if _theme != null:
			for zone in _theme.zones:
				if zone != null and float(zone.from_tile * _tile) > x and float(zone.from_tile * _tile) < next_x:
					next_x = float(zone.from_tile * _tile)
		var color := _edge_color(x, default_alpha)
		var material := _material_at(x)
		if material != null and material.edge_fade > 0.0 and material.edge_color.a > 0.0:
			_draw_faded(full, x, next_x, color, material.edge_fade * _tile, default_alpha, width)
		else:
			_draw_lip(full.position.y, x, next_x, PackedFloat32Array([x, next_x]), PackedColorArray([color, color]), width)
		x = next_x


func _material_at(x: float) -> TerrainMaterialData:
	var zone := _theme.zone_at(int(floor(x / _tile))) if _theme != null else null
	return zone.material if zone != null else null


func _edge_color(x: float, default_alpha: float) -> Color:
	var material := _material_at(x)
	return material.edge_color if material != null and material.edge_color.a > 0.0 else Color(Palette.TERRAIN_TOP, default_alpha)


## 這一區段的亮邊在整段的頭尾各漸變 fade 像素：接到旁邊區段的顏色，地形盡頭就淡到透明。只畫落在 [from_x, to_x) 的部分。
func _draw_faded(full: Rect2, from_x: float, to_x: float, color: Color, fade: float, default_alpha: float, width: float) -> void:
	var start := full.position.x
	var end := full.end.x
	for zone in _theme.zones:
		if zone == null:
			continue
		var edge := float(zone.from_tile * _tile)
		if edge <= from_x:
			start = maxf(start, edge)
		elif edge >= to_x:
			end = minf(end, edge)
	fade = minf(fade, (end - start) * 0.5)
	var outer_left := Color(color, 0.0) if start <= full.position.x else _edge_color(start - 1.0, default_alpha)
	var outer_right := Color(color, 0.0) if end >= full.end.x else _edge_color(end, default_alpha)
	var knots := PackedFloat32Array([start, start + fade, end - fade, end])
	var tints := PackedColorArray([outer_left, color, color, outer_right])
	_draw_lip(full.position.y, from_x, to_x, knots, tints, width)


## 畫一段稜角的反光：一條帶狀的三角形，顏色照 knots／tints，亮度再乘上固定的磨損。
func _draw_lip(y: float, from_x: float, to_x: float, knots: PackedFloat32Array, tints: PackedColorArray, width: float, tilt := 0.0, tilt_from := 0.0) -> void:
	var stops := PackedFloat32Array([from_x])
	for knot in knots:
		if knot > from_x and knot < to_x:
			stops.append(knot)
	for step in range(int(floor(from_x / WEAR_STEP)) + 1, int(ceil(to_x / WEAR_STEP))):
		stops.append(step * WEAR_STEP)
	stops.append(to_x)
	stops.sort()
	for i in stops.size():
		var x := stops[i]
		var color := _tint_at(knots, tints, x)
		color.a *= wear_at(x, y)
		var at := _points.size()
		var line := y + (x - tilt_from) * tilt
		_points.append(Vector2(x, line - width * 0.5))
		_points.append(Vector2(x, line + width * 0.75))
		_colors.append(color)
		_colors.append(Color(color, color.a * LOWER_LIP))
		if i > 0:
			_indices.append_array([at - 2, at - 1, at, at - 1, at + 1, at])


## 這一點的稜角多亮（WEAR_LOW～1）：只看世界座標，相鄰區塊接得起來，每次進來都一樣。
static func wear_at(x: float, y: float) -> float:
	var at := x / WEAR_STEP
	var cell := floori(at)
	return lerpf(WEAR_LOW, 1.0, lerpf(_grit(cell, int(y)), _grit(cell + 1, int(y)), at - cell))


static func _grit(cell: int, row: int) -> float:
	return float(posmod(hash(Vector2i(cell, row)), 1000)) / 999.0


static func _tint_at(knots: PackedFloat32Array, tints: PackedColorArray, x: float) -> Color:
	for i in range(knots.size() - 1):
		if x <= knots[i + 1]:
			var span := knots[i + 1] - knots[i]
			return tints[i].lerp(tints[i + 1], clampf((x - knots[i]) / span, 0.0, 1.0) if span > 0.0 else 1.0)
	return tints[tints.size() - 1]
