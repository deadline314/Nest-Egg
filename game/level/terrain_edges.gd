class_name TerrainEdges
extends ChunkedDrawer
## 地形與平台的亮邊：自發光，環境光再暗也看得到可站立的表面，跳躍落點不會看不清。
## 只畫頂面的細線；地形本體仍然受光，亮邊是「被濕氣與遠處霓虹微微照亮的金屬邊緣」。

const SOLID_EDGE_ALPHA := 0.55
const PLATFORM_EDGE_ALPHA := 0.7

var _solid_tops: Array[Rect2] = []
var _platform_tops: Array[Rect2] = []
## 環境主題（亮邊顏色取自各區段材質的 edge_color）；null 代表使用預設亮邊色。
var _theme: EnvironmentTheme
var _tile := 16


func _init() -> void:
	emissive = true


## 傳入地形的實心矩形與單向平台矩形（世界座標），並依地圖範圍建立區塊。
func build(solids: Array[Rect2], platforms: Array[Rect2], bounds: Rect2, theme: EnvironmentTheme = null, tile := 16) -> void:
	_solid_tops = solids
	_platform_tops = platforms
	_theme = theme
	_tile = tile
	build_chunks(bounds)


func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
	for full in _solid_tops:
		if full.position.y < area.position.y or full.position.y > area.end.y:
			continue
		_draw_line_segments(canvas, full, maxf(full.position.x, area.position.x), minf(full.end.x, area.end.x), SOLID_EDGE_ALPHA, 2.0)
	for full in _platform_tops:
		_draw_line_segments(canvas, full, maxf(full.position.x, area.position.x), minf(full.end.x, area.end.x), PLATFORM_EDGE_ALPHA, 1.0)


## 畫一段亮邊；有環境主題時依區段切開，各段用該區段材質指定的顏色。材質有 edge_fade 的段，兩端照整段（不是這個區塊）漸變。
func _draw_line_segments(canvas: CanvasItem, full: Rect2, from_x: float, to_x: float, default_alpha: float, width: float) -> void:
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
			_draw_faded(canvas, full, x, next_x, color, material.edge_fade * _tile, default_alpha, width)
		else:
			canvas.draw_line(Vector2(x, full.position.y), Vector2(next_x, full.position.y), color, width)
		x = next_x


func _material_at(x: float) -> TerrainMaterialData:
	var zone := _theme.zone_at(int(floor(x / _tile))) if _theme != null else null
	return zone.material if zone != null else null


func _edge_color(x: float, default_alpha: float) -> Color:
	var material := _material_at(x)
	return material.edge_color if material != null and material.edge_color.a > 0.0 else Color(Palette.TERRAIN_TOP, default_alpha)


## 這一區段的亮邊在整段的頭尾各漸變 fade 像素：接到旁邊區段的顏色，地形盡頭就淡到透明。只畫落在 [from_x, to_x) 的部分。
func _draw_faded(canvas: CanvasItem, full: Rect2, from_x: float, to_x: float, color: Color, fade: float, default_alpha: float, width: float) -> void:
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
	var points := PackedVector2Array([Vector2(from_x, full.position.y)])
	var colors := PackedColorArray([_tint_at(knots, tints, from_x)])
	for knot in knots:
		if knot > from_x and knot < to_x:
			points.append(Vector2(knot, full.position.y))
			colors.append(_tint_at(knots, tints, knot))
	points.append(Vector2(to_x, full.position.y))
	colors.append(_tint_at(knots, tints, to_x))
	canvas.draw_polyline_colors(points, colors, width)


static func _tint_at(knots: PackedFloat32Array, tints: PackedColorArray, x: float) -> Color:
	for i in range(knots.size() - 1):
		if x <= knots[i + 1]:
			var span := knots[i + 1] - knots[i]
			return tints[i].lerp(tints[i + 1], clampf((x - knots[i]) / span, 0.0, 1.0) if span > 0.0 else 1.0)
	return tints[tints.size() - 1]
