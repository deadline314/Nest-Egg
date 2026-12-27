class_name BackWall
extends ChunkedDrawer
## 背景牆面（與光源同一圖層，會被燈光照亮並顯示地形陰影）。
##   室內（有屋頂的欄）：完整的金屬牆板，部分破損鏤空露出後方夜景。
##   室外（沒有屋頂的欄）：只畫街邊建築的低樓層立面（店面玻璃、鐵捲門、冷氣機），
##   上方保持透空，讓城市天際線透出來。
## 採分塊繪製（見 ChunkedDrawer），只在建立時繪製一次。

const PANEL_TILES := 4
const PILLAR_EVERY := 12
const HOLE_CHANCE := 0.22
## 背牆（含上面的窗光）整體比可玩層暗一階、略偏冷：角色、敵人與可走的地面才會從牆面前跳出來。
const RECEDE_TINT := Color(1.22, 1.23, 1.26)
const WALL_COLOR := Color("1e2226")
const SEAM_COLOR := Color("333a40")
const PILLAR_COLOR := Color("23282c")
const FACADE_COLOR := Color("1b1f23")
## 一樓店面的光（BG-124）：強度 1 是一扇一個模組寬的店面櫥窗。
## 樓的側面：光從左上來，朝右的那一面背光；屋簷壓在側牆上面，往外伸一點。
const SIDE_LIT := Color(0.85, 0.85, 0.87)
const SIDE_SHADED := Color(0.66, 0.66, 0.7)
const EAVE_COLOR := Color("3a4147")
const STREET_LIGHT_ENERGY := 0.55
const STREET_LIGHT_RADIUS := 74.0
const GLASS_COLOR := Color("0d1424")
const SHUTTER_COLOR := Color("272c31")

var _tile := 16
var _layout: LevelLayout
var _seed := 1
var _columns := 0
var _rows := 0
var _holes := PackedByteArray()
var _outdoor := PackedByteArray()
var _facade_top := PackedFloat32Array()
var _ground := PackedFloat32Array()
## 環境主題（建築立面、室內牆面）；null 代表沿用程式繪製。
var _theme: EnvironmentTheme
## 每一欄的立面模組（由下往上）：{ "rect": Rect2, "path": String }。只在有立面主題時使用。
var _col_modules: Array[Array] = []
var geometry := BackWallGeometry.new()
## 這一關的 id：有整張重畫的背景（WallPlate）就用它，空字串或沒有圖就一格一格畫立面。
var plate_id := ""
var plate: WallPlate
var _glow: _FacadeGlow
## 畫過的貼圖要自己留著：繪製指令只記貼圖的編號、不算「有人在用」，沒留著的話釋放用不到的貼圖時（BG-32）
## 會被放掉，整面牆變成白色方塊。值可以是 null（沒有發光層）。
var _held: Dictionary[String, Texture2D] = {}


## 地圖指定要畫成室內牆的區域（世界座標）：挖進實心地形裡的房間（例如路障高台裡的秘密房），後面不該看到街景的立面（BG-85）。
## 關卡在 setup 之前設定；畫在立面與窗光的上面。
var interior_rects: Array[Rect2] = []


## 地圖 JSON 的 interior_backs（[[x0, x1, y0, y1], ...]，格座標、含兩端）換成世界座標；格式不對的略過並記錄是哪一筆。
static func interior_from_layout(raw: Variant, tile: int, where: String) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if raw == null:
		return rects
	if not raw is Array:
		push_warning("[BackWall] %s 的 interior_backs 不是陣列，已略過。" % where)
		return rects
	for entry in raw:
		if entry is Array and entry.size() == 4:
			var x0 := int(entry[0])
			var y0 := int(entry[2])
			rects.append(Rect2(x0 * tile, y0 * tile, (int(entry[1]) - x0 + 1) * tile, (int(entry[3]) - y0 + 1) * tile))
		else:
			push_warning("[BackWall] %s 的 interior_backs 有一筆格式不對（要 [x0, x1, y0, y1]），已略過：%s" % [where, entry])
	return rects


func setup(layout: LevelLayout, p_seed := 1, theme: EnvironmentTheme = null) -> void:
	_tile = layout.tile_size
	_layout = layout
	_seed = p_seed
	_theme = theme
	z_index = WorldLayers.BACK_WALL
	modulate = RECEDE_TINT
	var size := layout.pixel_size()
	geometry.setup(layout, p_seed, theme)
	_columns = geometry.columns
	_rows = geometry.rows
	_holes = geometry.holes
	_outdoor = geometry.outdoor
	_facade_top = geometry.facade_top
	_ground = geometry.ground
	_col_modules = geometry.modules
	plate = WallPlate.open(plate_id, self)
	if plate != null:
		add_child(plate)
	else:
		build_chunks(Rect2(Vector2.ZERO, size))
	if theme != null and not theme.downpipes.is_empty():
		var pipes := Downpipes.new()
		pipes.name = "Downpipes"
		pipes.walls = self
		pipes.tiles = theme.downpipes
		add_child(pipes)
	if not _col_modules.is_empty():
		var glow := _FacadeGlow.new()
		glow.name = "FacadeGlow"
		glow.walls = self
		# 自己一份材質：窗光改色（tint_windows）只影響這一面立面，不影響遠景、擺設與過場的窗光。
		glow.chunk_material = LightKit.window_life_material().duplicate()
		add_child(glow)
		glow.build_chunks(Rect2(Vector2.ZERO, size))
		_glow = glow
	if not _col_modules.is_empty() and theme != null and theme.facade_ambient.a > 0.0:
		var ambient := _FacadeAmbient.new()
		ambient.name = "FacadeAmbient"
		ambient.walls = self
		ambient.set_ambient(theme.facade_ambient)
		add_child(ambient)
		ambient.build_chunks(Rect2(Vector2.ZERO, size))
	for source in geometry.street_lights:
		var strength := float(source["strength"])
		var light := LightKit.create_point_light(source["color"], STREET_LIGHT_RADIUS * sqrt(strength), STREET_LIGHT_ENERGY * minf(1.0, strength))
		light.name = "StreetLight"
		light.position = source["at"]
		add_child(light, true)
	if plate == null and not interior_rects.is_empty():
		var inside := _InteriorBacks.new()
		inside.name = "InteriorBacks"
		inside.walls = self
		add_child(inside)


func tile_size() -> int:
	return _tile


## 有主光的區段（BG-69）：立面的窗光往主光色靠（amount 0~1），只留少數幾扇原色當點綴。
func tint_windows(color: Color, amount: float, accents := 0.12) -> void:
	if _glow == null:
		return
	var material := _glow.chunk_material as ShaderMaterial
	material.set_shader_parameter(&"key_tint", Vector3(color.r, color.g, color.b))
	material.set_shader_parameter(&"key_mix", clampf(amount, 0.0, 1.0))
	material.set_shader_parameter(&"accent_share", clampf(accents, 0.0, 1.0))


func window_material() -> ShaderMaterial:
	return _glow.chunk_material as ShaderMaterial if _glow != null else null


## 立面貼圖（畫過的留著；FacadeHaze 也從這裡拿同一張）。
func lit_texture(path: String, fallback_size: Vector2i) -> Texture2D:
	if not _held.has(path):
		_held[path] = LitTextures.load_texture(path, fallback_size)
	return _held[path]


func _optional(path: String) -> Texture2D:
	if not _held.has(path):
		_held[path] = RigLibrary.optional_texture(path)
	return _held[path]


func _zone_of_col(col: int) -> EnvZone:
	return _theme.zone_at(col * PANEL_TILES) if _theme != null else null


func _hole_chance(col: int) -> float:
	var zone := _zone_of_col(col)
	return zone.hole_chance if zone != null else HOLE_CHANCE


func _draw_chunk(canvas: CanvasItem, rect: Rect2) -> void:
	var panel := float(_tile * PANEL_TILES)
	var first_col := int(rect.position.x / panel)
	var last_col := mini(int(ceil(rect.end.x / panel)), _columns)
	for side in geometry.bare_sides:  # 先畫：隔壁矮的樓蓋掉側牆的下半截
		_draw_bare_side(canvas, side, rect)
	for col in range(first_col, last_col):
		if _outdoor[col] == 1:
			_draw_facade(canvas, col, rect)
		else:
			_draw_interior(canvas, col, rect)
	for side in geometry.bare_sides:
		if side["roof"] < INF and (side["rect"] as Rect2).grow(12.0).intersects(rect):
			_draw_eave(canvas, side)


## 露在天空前面的樓側面：樓自己最邊緣的牆面往後轉過去。只畫這一塊範圍裡的部分，才不會蓋到別塊已經畫好的隔壁那棟。
func _draw_bare_side(canvas: CanvasItem, side: Dictionary, rect: Rect2) -> void:
	var whole: Rect2 = side["rect"]
	var area := whole.intersection(rect)
	if not area.has_area():
		return
	var texture := lit_texture(str(side["path"]), Vector2i(64, 64) * 4)
	var from: Rect2 = side["from"]
	var part := Rect2(from.position + (area.position - whole.position) / whole.size * from.size, area.size / whole.size * from.size)
	var right: bool = side["right"]
	canvas.draw_texture_rect_region(_clamped(texture), area, Rect2(part.position * texture.get_size(), part.size * texture.get_size()),
			(side["tone"] as Color) * (SIDE_SHADED if right else SIDE_LIT))
	canvas.draw_rect(Rect2(whole.position.x if right else whole.end.x - 1.0, area.position.y, 1.0, area.size.y), Color(0, 0, 0, 0.45))


## 側牆頂上的一截屋簷，往外伸一點。
func _draw_eave(canvas: CanvasItem, side: Dictionary) -> void:
	var area: Rect2 = side["rect"]
	var out := area.end.x + 3.0 if side["right"] else area.position.x - 3.0
	var inner := area.position.x - 10.0 if side["right"] else area.end.x + 10.0
	var eave := Rect2(minf(out, inner), side["roof"], absf(out - inner), 3.0)
	canvas.draw_rect(Rect2(eave.position + Vector2(0, 3.0), Vector2(eave.size.x, 2.0)), Color(0, 0, 0, 0.4))
	canvas.draw_rect(eave, EAVE_COLOR)
	canvas.draw_rect(Rect2(eave.position, Vector2(eave.size.x, 0.75)), EAVE_COLOR.lightened(0.2))


## 牆面埋在實心地形裡的那幾列不畫（NE-581）：地形會整個蓋住，畫了只是多算一次燈光。
func _above_ground(cell: Rect2) -> Rect2:
	while cell.size.y > 0.0 and _solid_row(cell, cell.position.y + 0.5):
		var next := (floorf(cell.position.y / _tile) + 1.0) * _tile
		cell = Rect2(cell.position.x, next, cell.size.x, cell.end.y - next)
	while cell.size.y > 0.0 and _solid_row(cell, cell.end.y - 0.5):
		cell.size.y = (ceilf(cell.end.y / _tile) - 1.0) * _tile - cell.position.y
	return cell


func _solid_row(cell: Rect2, y: float) -> bool:
	for x in range(floori(cell.position.x / _tile), ceili(cell.end.x / _tile)):
		if _layout.cell(x, floori(y / _tile)) != LevelBuilder.SOLID:
			return false
	return true


func _draw_interior(canvas: CanvasItem, col: int, rect: Rect2) -> void:
	var panel := float(_tile * PANEL_TILES)
	var zone := _zone_of_col(col)
	var texture: Texture2D = null
	if zone != null and not zone.interior.is_empty():
		texture = lit_texture(zone.interior, Vector2i(256, 256))
	for row in _rows:
		if _holes[row * _columns + col] == 1:
			continue
		var cell := _above_ground(Rect2(col * panel, row * panel, panel, panel).intersection(rect))
		if not cell.has_area():
			continue
		if texture != null:
			var texture_scale := float(zone.interior_scale)
			canvas.draw_texture_rect_region(texture, cell, Rect2(cell.position * texture_scale, cell.size * texture_scale))
			continue
		canvas.draw_rect(cell, WALL_COLOR)
		canvas.draw_rect(cell, SEAM_COLOR, false, 1.0)
	var x := col * panel
	if (zone == null or zone.pillars) and col % (PILLAR_EVERY / PANEL_TILES) == 0 and x >= rect.position.x and x < rect.end.x:
		_draw_pillar(canvas, Rect2(x, rect.position.y, _tile, rect.size.y))


## 室內的柱子是一根工字鋼：中間的腹板退在後面，兩片翼板夾著它，光從左上來，右邊在牆上落一道影子。
func _draw_pillar(canvas: CanvasItem, body: Rect2) -> void:
	var strip := func(from: float, wide: float, color: Color) -> void:
		canvas.draw_rect(Rect2(body.position.x + from, body.position.y, wide, body.size.y), color)
	strip.call(body.size.x, 3.0, Color(0, 0, 0, 0.35))
	strip.call(0.0, body.size.x, PILLAR_COLOR)
	strip.call(4.0, body.size.x - 8.0, PILLAR_COLOR.darkened(0.35))
	strip.call(4.0, 2.0, PILLAR_COLOR.darkened(0.6))
	strip.call(0.0, 1.0, SEAM_COLOR.lightened(0.18))
	strip.call(body.size.x - 4.0, 1.0, SEAM_COLOR)


## 一塊立面模組。分塊開著重複取樣（地形平鋪要用），立面貼圖取到最邊會混進對面那一邊，棟與棟之間多一條細線；
## 立面貼圖本身改成不重複取樣，邊緣延伸自己的顏色，模組裡面每個像素不變（BG-124）。
static func draw_module(canvas: CanvasItem, texture: Texture2D, area: Rect2, tone := Color.WHITE) -> void:
	canvas.draw_texture_rect(_clamped(texture), area, false, tone)


static var _clamped_cache: Dictionary[Texture2D, CanvasTexture] = {}


static func _clamped(texture: Texture2D) -> Texture2D:
	if texture is CanvasTexture:
		(texture as CanvasTexture).texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED  # 只有立面在用的貼圖
		return texture
	if not _clamped_cache.has(texture):
		var wrapped := CanvasTexture.new()
		wrapped.diffuse_texture = texture
		wrapped.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		_clamped_cache[texture] = wrapped
	return _clamped_cache[texture]


## 街邊建築立面：店面玻璃（帶反光）、鐵捲門、冷氣機、招牌底座。
func _draw_facade(canvas: CanvasItem, col: int, rect: Rect2) -> void:
	if col < _col_modules.size() and not _col_modules[col].is_empty():
		for module: Dictionary in _col_modules[col]:
			var area: Rect2 = module["rect"]
			if area.intersects(rect):
				draw_module(canvas, lit_texture(str(module["path"]), Vector2i(area.size) * 4), area, module.get("tone", Color.WHITE))
		return
	var panel := float(_tile * PANEL_TILES)
	var left := col * panel
	var top := _facade_top[col]
	var ground := _ground[col]
	var body := Rect2(left, top, panel, geometry.deep[col] - top).intersection(rect)
	if body.size.x <= 0.0 or body.size.y <= 0.0:
		return
	canvas.draw_rect(body, FACADE_COLOR)
	canvas.draw_line(Vector2(left, top), Vector2(left + panel, top), SEAM_COLOR, 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed * 31 + col
	var kind := rng.randi() % 3
	var door := Rect2(left + 8, ground - _tile * 2.5, panel - 16, _tile * 2.5)
	if kind == 0:
		# 店面玻璃
		canvas.draw_rect(door, GLASS_COLOR)
		canvas.draw_line(door.position + Vector2(4, 4), door.position + Vector2(14, 16), Color(1, 1, 1, 0.08), 2.0)
		canvas.draw_rect(door, SEAM_COLOR, false, 1.0)
	elif kind == 1:
		# 鐵捲門
		canvas.draw_rect(door, SHUTTER_COLOR)
		var y := door.position.y + 3.0
		while y < door.end.y:
			canvas.draw_line(Vector2(door.position.x, y), Vector2(door.end.x, y), Color("1a1e2b"), 1.0)
			y += 4.0
	# 上層窗戶與冷氣機
	var wy := top + 8.0
	while wy < door.position.y - 14.0:
		canvas.draw_rect(Rect2(left + 8, wy, panel - 16, 10), GLASS_COLOR)
		if rng.randf() < 0.4:
			canvas.draw_rect(Rect2(left + 10, wy + 2, panel - 20, 6), Color(rng.randf_range(0.5, 1.0), 0.75, 0.5, 0.12))
		if rng.randf() < 0.5:
			canvas.draw_rect(Rect2(left + panel - 22, wy + 11, 12, 7), SHUTTER_COLOR)
		wy += 24.0


## 立面的自發光層（窗光、霓虹）：自發光材質，不受環境光壓暗。
class _FacadeGlow:
	extends ChunkedDrawer

	var walls: BackWall

	func _init() -> void:
		chunk_material = LightKit.window_life_material()

	func _draw_chunk(canvas: CanvasItem, rect: Rect2) -> void:
		for modules: Array in walls._col_modules:
			for module: Dictionary in modules:
				var area: Rect2 = module["rect"]
				if not area.intersects(rect):
					continue
				var glow := walls._optional(FacadeData.glow_path(str(module["path"])))
				if glow != null:
					var tone := LightKit.glow(Color.WHITE, 1.25)
					if module.has("room"):
						tone.a = 2.0 + float(module["room"])  # 見 window_life.gdshader
					BackWall.draw_module(canvas, glow, area, tone)


## 立面自己的環境光（主題的 facade_ambient，NE-462）：同一張立面模組以自發光、低強度再畫一次。
class _FacadeAmbient:
	extends ChunkedDrawer

	## 加在已經受光的立面上（相加、不受場景光）：暗處照立面本身的明暗亮起來；
	## 每個像素先壓到 CAP 以下，畫在立面上的燈與亮窗不會被加到過曝（亮窗另有自發光層）。
	const CAP := 0.3
	const SHADER := """shader_type canvas_item;
render_mode blend_add, unshaded;
uniform float cap = 0.3;
uniform vec3 tint = vec3(0.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	COLOR = vec4(min(t.rgb, vec3(cap)) * tint, t.a);
}
"""
	static var _shader: Shader

	var walls: BackWall

	func _init() -> void:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.set_shader_parameter(&"cap", CAP)
		chunk_material = material

	## 主題的 facade_ambient：顏色 × alpha 的強度。
	func set_ambient(ambient: Color) -> void:
		(chunk_material as ShaderMaterial).set_shader_parameter(&"tint", Vector3(ambient.r, ambient.g, ambient.b) * ambient.a)

	func _draw_chunk(canvas: CanvasItem, rect: Rect2) -> void:
		for modules: Array in walls._col_modules:
			for module: Dictionary in modules:
				var area: Rect2 = module["rect"]
				if area.intersects(rect):
					BackWall.draw_module(canvas, walls.lit_texture(str(module["path"]), Vector2i(area.size) * 4), area, module.get("tone", Color.WHITE))


## 挖進地形裡的房間的室內牆：區段的室內貼圖（沒有就用室內牆的顏色加接縫），上緣一條陰影（天花板壓下來）。
class _InteriorBacks:
	extends Node2D

	var walls: BackWall
	var _textures: Array[Texture2D] = []

	func _draw() -> void:
		for rect in walls.interior_rects:
			var zone := walls._zone_of_col(int(rect.position.x / (walls._tile * PANEL_TILES)))
			if zone != null and not zone.interior.is_empty():
				var texture := walls.lit_texture(zone.interior, Vector2i(256, 256))
				_textures.append(texture)
				var scale := float(zone.interior_scale)
				draw_texture_rect_region(texture, rect, Rect2(rect.position * scale, rect.size * scale))
			else:
				draw_rect(rect, WALL_COLOR)
				var x := rect.position.x
				while x < rect.end.x:
					draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), SEAM_COLOR, 1.0)
					x += walls._tile * 2.0
			draw_rect(rect, Color(0, 0, 0, 0.18))
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4.0)), Color(0, 0, 0, 0.3))
