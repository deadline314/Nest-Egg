class_name GroundFace
extends ChunkedDrawer
## 走道下方的地面正面（BG-141）：實心地形擋住所有的燈，暗的區段裡走道以下會變成整塊純黑。
## 這裡把地形自己的材質淡淡再加一層，最上面最亮、往下幾格漸漸沉進黑裡，像走道的光漏下來。
## 環境越亮補得越少，亮的區段完全不補。只在建立時畫一次；有自己地面剖面（GroundSection）的地圖不用。

## 往下補幾格。
const DEPTH_TILES := 6
## 最上緣補到多亮（線性亮度）與最多把材質乘幾倍；材質本身越亮補得越少，暗柏油和亮鋼板補完看起來一樣深。
const TOP_LUMINANCE := 0.024
const MAX_GAIN := 1.2
## 每一段高度剩下的比例（曲線的形狀）。
const TINT := Color(0.96, 1.0, 1.1)
const STOPS: Array[float] = [0.0, 0.25, 0.55, 1.0]
const LEVELS: Array[float] = [1.0, 0.52, 0.18, 0.0]
## 環境光亮度到多少就完全不補。
const AMBIENT_FULL := 0.6

var _terrain: Terrain
var _solids: Array[Rect2] = []
var _tile := 16
var _shown := -1.0

## 每張材質貼圖要乘幾倍（只算一次，換關也留著）。
static var _gains: Dictionary[String, float] = {}


func _init() -> void:
	chunk_material = LightKit.additive_emissive_material()


func build(terrain: Terrain, solids: Array[Rect2], bounds: Rect2, tile: int) -> void:
	_terrain = terrain
	_solids = solids
	_tile = tile
	build_chunks(bounds)


## 目前的環境光要補多少（0～1）。
static func fill_for(ambient_luma: float) -> float:
	return clampf(1.0 - ambient_luma / AMBIENT_FULL, 0.0, 1.0)


func _process(_delta: float) -> void:
	var level := fill_for(LightKit.ambient_luma)
	if absf(level - _shown) < 0.01:
		return
	_shown = level
	visible = level > 0.0
	modulate = Color(level, level, level).linear_to_srgb()  # 高動態畫布把顏色當 sRGB


## 這張材質要乘幾倍才會到 TOP_LUMINANCE（線性）；讀不到像素就用保守的倍率。
static func gain_for(path: String, texture: Texture2D) -> float:
	if not _gains.has(path):
		var plain: Texture2D = (texture as CanvasTexture).diffuse_texture if texture is CanvasTexture else texture
		var image := plain.get_image() if plain != null else null
		var mean := TOP_LUMINANCE
		if image != null and not image.is_empty() and (not image.is_compressed() or image.decompress() == OK):
			image.clear_mipmaps()
			image.convert(Image.FORMAT_RGBA8)
			image.resize(8, 8, Image.INTERPOLATE_LANCZOS)
			mean = 0.0
			for i in 64:
				mean += LightKit.luminance(image.get_pixel(i % 8, i / 8).srgb_to_linear()) / 64.0
		_gains[path] = clampf(TOP_LUMINANCE / maxf(mean, 0.001), 0.0, MAX_GAIN)
	return _gains[path]


func _draw_chunk(canvas: CanvasItem, area: Rect2) -> void:
	for full in _solids:
		var rect := full.intersection(area)
		if not rect.has_area():
			continue
		var row := int(full.position.y / _tile)
		var start := rect.position.x
		var depth := -1
		var x := start
		while x < rect.end.x + 0.5:
			var column := int(floor(x / _tile))
			var here := _open_depth(column, row) if x < rect.end.x else -1
			var material := _terrain.material_at(Vector2(x, full.position.y + 1.0)) if here > 0 else null
			var before := _terrain.material_at(Vector2(x - 1.0, full.position.y + 1.0)) if depth > 0 else null
			if here != depth or material != before:
				if depth > 0:
					_draw_face(canvas, before, Rect2(start, full.position.y, x - start, depth * _tile))
				start = x
				depth = here
			x = float(column + 1) * _tile if x < rect.end.x else x + 1.0


## 這一格的上方是空的時，往下連續幾格是實心（最多 DEPTH_TILES）；上方被蓋住回傳 0。
func _open_depth(column: int, row: int) -> int:
	if _terrain.is_solid_cell(Vector2i(column, row - 1)):
		return 0
	var depth := 0
	while depth < DEPTH_TILES and _terrain.is_solid_cell(Vector2i(column, row + depth)):
		depth += 1
	return depth


func _draw_face(canvas: CanvasItem, material: TerrainMaterialData, rect: Rect2) -> void:
	if material == null:
		return
	var texture := _terrain.body_texture(material)
	if texture == null:
		return
	var uv := Vector2.ONE * material.effective_body_scale() / texture.get_size()
	var full := float(DEPTH_TILES * _tile)
	var gain := gain_for(material.body, texture)
	for i in STOPS.size() - 1:
		var top := rect.position.y + STOPS[i] * full
		var bottom := minf(rect.position.y + STOPS[i + 1] * full, rect.end.y)
		if bottom <= top:
			return
		var upper := LEVELS[i] * gain
		var lower := remap(bottom, top, rect.position.y + STOPS[i + 1] * full, LEVELS[i], LEVELS[i + 1]) * gain
		var points := PackedVector2Array([Vector2(rect.position.x, top), Vector2(rect.end.x, top), Vector2(rect.end.x, bottom), Vector2(rect.position.x, bottom)])
		var uvs := PackedVector2Array([points[0] * uv, points[1] * uv, points[2] * uv, points[3] * uv])
		var bright := Color(TINT.r * upper, TINT.g * upper, TINT.b * upper).linear_to_srgb()
		var dim := Color(TINT.r * lower, TINT.g * lower, TINT.b * lower).linear_to_srgb()
		canvas.draw_polygon(points, PackedColorArray([bright, bright, dim, dim]), uvs, texture)
