class_name FacadeHaze
extends ChunkedDrawer
## 立面的空氣感（BG-69）：室外的立面依高度蓋一層區段的霧色（光影設定的 fog_color，和地面霧、遠景空氣同一個顏色，
## 由 LightingController 每次套用光影時更新），越往上越淡、越接近空氣的顏色；
## 走道往上 CLEAR 像素以內完全不蓋，角色與敵人身後的牆保持原本的對比。室內的段落（頭上有天花板）不畫。
## 霧只蓋在建築自己的輪廓裡（BG-113）：照每一塊立面貼圖的透明度畫，屋頂上方與樓之間的天空不蓋，不會露出一塊硬邊的長方形；
## 沒有立面貼圖的主題是程式畫的實心牆面，照牆面的範圍蓋。
## 只畫一次（靜態、分塊）；低畫質（沒有體積效果）時隱藏。

## 走道往上多少像素以內不加霧（高過高個子敵人的頭頂）。
const CLEAR := 80.0
## 預設濃度（立面最上緣的不透明度）；地圖 JSON 的 "facade_haze" 可以改（0 = 不加）。
const DEFAULT_STRENGTH := 0.22
const MAX_STRENGTH := 0.6
## 同一區又有遠處小樓、又有近處正常大小的樓時，近的那棟只留這麼多霧（BG-144）：不然它和遠處的一樣灰，像一塊面板。
const NEAR_SHARE := 0.25
## 頂點色的紅是高度（0＝立面最上緣、1＝走道往上 CLEAR）、綠是這一塊的霧要留多少；霧色與濃度是 tint（節點的 modulate 會乘進頂點色，不能用）。
const SHADER := """shader_type canvas_item;
render_mode unshaded;
uniform vec4 tint = vec4(1.0, 1.0, 1.0, 0.0);
varying float depth;
varying float share;
void vertex() {
	depth = COLOR.r;
	share = COLOR.g;
}
void fragment() {
	float fade = depth < 0.5 ? mix(1.0, 0.4, depth * 2.0) : mix(0.4, 0.0, depth * 2.0 - 1.0);
	COLOR = vec4(tint.rgb, tint.a * texture(TEXTURE, UV).a * fade * share);
}
"""

static var _shader: Shader

var strength := DEFAULT_STRENGTH
## 每一塊：share（霧留多少）、rect（世界座標）、from 與 to（那一塊上緣與下緣的高度 0～1）、path（立面貼圖；空字串＝實心）。
var _pieces: Array[Dictionary] = []
var _walls: BackWall
var _tint := Color(0, 0, 0, 0)


## walls：立面（幾何與已經載入的貼圖都跟它拿）；panel_width：一欄的寬度（像素）。
func setup(walls: BackWall, panel_width: float, p_strength: float) -> void:
	name = "FacadeHaze"
	strength = clampf(p_strength, 0.0, MAX_STRENGTH)
	_walls = walls
	z_as_relative = false
	z_index = WorldLayers.BACK_WALL
	var geometry := walls.geometry
	var bounds := Rect2()
	var has_far := range(geometry.columns).any(func(col: int) -> bool: return not geometry.is_near((col + 0.5) * panel_width))
	for col in geometry.columns:
		if col >= geometry.outdoor.size() or geometry.outdoor[col] == 0:
			continue
		var bottom := geometry.ground[col] - CLEAR
		var modules: Array = geometry.modules[col] if col < geometry.modules.size() else []
		var top := geometry.facade_top[col]
		for module: Dictionary in modules:
			top = minf(top, (module["rect"] as Rect2).position.y)
		if not is_finite(top) or not is_finite(bottom) or bottom - top < 8.0:
			continue
		var share := NEAR_SHARE if has_far and geometry.is_near((col + 0.5) * panel_width) else 1.0
		if modules.is_empty():
			_add(Rect2(col * panel_width, top, panel_width, bottom - top), top, bottom, "", share)
		for module: Dictionary in modules:
			# 整張背景重畫過的關卡（WallPlate）不再載入小貼圖：整塊都是牆的直接照範圍蓋，只有屋頂那幾張還要照透明度。
			var solid: bool = walls.plate != null and BackWallGeometry._opaque_wall_rect(module) == module["rect"]
			_add(module["rect"], top, bottom, "" if solid else str(module["path"]), share)
	for piece in _pieces:
		bounds = piece["rect"] if bounds.size == Vector2.ZERO else bounds.merge(piece["rect"])
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	chunk_material = ShaderMaterial.new()
	(chunk_material as ShaderMaterial).shader = _shader
	build_chunks(bounds)
	Settings.display_changed.connect(_refresh)
	_refresh()


func _add(rect: Rect2, top: float, bottom: float, path: String, share: float) -> void:
	if rect.position.y < bottom:
		_pieces.append({"rect": rect, "from": (rect.position.y - top) / (bottom - top), "to": (rect.end.y - top) / (bottom - top), "path": path, "share": share})


func band_count() -> int:
	return _pieces.size()


func _refresh() -> void:
	visible = LightQuality.volumetrics() and strength > 0.0 and not _pieces.is_empty()


## 區段霧色改變時更新顏色；不重畫。
func set_tint(fog: Color) -> void:
	var color := Color(fog.r, fog.g, fog.b, strength)
	if not _tint.is_equal_approx(color):
		_tint = color
		(chunk_material as ShaderMaterial).set_shader_parameter(&"tint", color)


func _draw_chunk(canvas: CanvasItem, rect: Rect2) -> void:
	for piece in _pieces:
		var area: Rect2 = piece["rect"]
		# 一塊只由它左緣所在的區塊畫一次：霧是半透明的，兩個區塊各畫一次會變濃。
		if area.position.x < rect.position.x or area.position.x >= rect.end.x:
			continue
		var from := float(piece["from"])
		var to := float(piece["to"])
		var cut := minf(1.0, (1.0 - from) / (to - from))  # 走道往上 CLEAR 以內不畫
		var bottom := area.position.y + area.size.y * cut
		var texture: Texture2D = null if str(piece["path"]).is_empty() else _walls.lit_texture(str(piece["path"]), Vector2i(area.size) * 4)
		var high := Color(from, float(piece["share"]), 0.0)
		var low := Color(minf(to, 1.0), float(piece["share"]), 0.0)
		canvas.draw_primitive(PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), Vector2(area.end.x, bottom), Vector2(area.position.x, bottom)]),
				PackedColorArray([high, high, low, low]), PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2(1.0, cut), Vector2(0.0, cut)]), texture)
