class_name StandLook
extends RefCounted
## 站得上去的東西是什麼（BG-163）：地圖 JSON 的 stands 寫「這一段平台是雨棚／陽台／冰箱…、為什麼在這裡」，
## 這裡照種類拼圖。碰撞還是地圖上的 =，換外觀不會動到踩的位置。
## 種類的尺寸在 data/environment/stands.json，圖由 tools/assets/build_stands.py 產生。壞掉的略過並記錄，那一段退回原本的架子。

const PATH := "res://data/environment/stands.json"
const ART := "res://art/environment/stands/%s.png"
## 一個世界像素是圖上幾個像素。
const PX := 8.0
## 立面底光的幾成：這些東西的圖比牆面亮，吃滿的話白冷氣會比牆還亮。
const AMBIENT_SHARE := 0.55
const SHADOW := Color(0.0, 0.0, 0.0, 0.34)
## 踏板底下的暗處、踏板前緣受光的那條線。
const STEP_DARK := Color("#14171d")
const STEP_EDGE := Color("#aab4cc")
## 扶手立柱在圖的哪裡、多寬（世界像素）。
const RAIL_POST := Vector2(3.5, 3.0)
const SHADOW_OFFSET := Vector2(3.0, 4.0)


class Stand:
	var rect: Rect2      ## 踩的那一段（世界像素，高度是整件東西的高）
	var kind: String
	var cut: Array       ## 左端、中間、右端的寬（世界像素）；中間可以重複接
	var rise: float      ## 圖比踩的那條線高出多少（欄杆、花盆），畫在人的後面
	var foot: float      ## 最下面這麼高的一條往下接到地面；0＝不接
	var posts: Array     ## 落地柱在哪幾欄（世界 x）
	var solid: bool      ## 整塊實心（擋路、只能從底下鑽過去）；不是只有頂面能踩
	var fall: float      ## 懸空的斜面：從左端到右端低了多少（BG-167）；圖順著斜面往下錯開，垂下來的東西還是直的
	var step: float      ## 斜著放時一階多寬；0＝沒有踏板
	var beam: bool       ## 吊東西的鐵樑：不能踩，底下的鐵鍊掛在它上面
	var wall: bool       ## 固定在牆上，牆上有它的影子
	var daylight: float  ## 站在天光裡（玻璃橋面、橋墩）：圖畫亮幾倍，亮邊畫在圖上；0＝照這裡的燈
	var floors: PackedFloat32Array   ## 每一欄的地面（世界 y）

static var _kinds: Dictionary = {}
static var _ambient_shader: Shader


static func kinds() -> Dictionary:
	if _kinds.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("kinds")) != TYPE_DICTIONARY:
			push_error("[StandLook] %s 讀不到 kinds，平台都用原本的架子" % PATH)
			parsed = {"kinds": {}}
		_kinds = parsed["kinds"]
	return _kinds


## 這張地圖上站得上去的東西。實心的同時從地面裡扣掉（layout.fixtures）：後面的房子站在真正的地上，不是站在它們頭上，
## 所以一定要在蓋背牆之前呼叫。
static func of_level(data: LevelData, layout: LevelLayout) -> Array[Stand]:
	var stands: Variant = data.load_layout_value("stands")
	var slopes: Variant = data.load_layout_value("slopes")
	var result := resolve(stands if stands is Array else [], layout, data.id)
	if slopes is Array and not layout.ramps.is_empty():
		result.append_array(resolve_ramps(slopes, layout, data.id))
	for stand in result:
		if stand.solid:
			layout.fixtures.append(Rect2i(stand.rect.position / layout.tile_size, stand.rect.size / layout.tile_size))
	return result


## 把地圖寫的 stands 變成要畫的東西。
static func resolve(raw: Array, layout: LevelLayout, level_id: StringName) -> Array[Stand]:
	var result: Array[Stand] = []
	var tile := layout.tile_size
	for entry: Variant in raw:
		if typeof(entry) != TYPE_DICTIONARY or not (entry.has("x0") and entry.has("x1") and entry.has("y")):
			push_error("[StandLook] %s 的 stands 有一筆缺 x0、x1 或 y：%s" % [level_id, entry])
			continue
		var id := str(entry.get("kind", ""))
		var kind: Variant = kinds().get(id)
		if typeof(kind) != TYPE_DICTIONARY or not ResourceLoader.exists(ART % id):
			push_error("[StandLook] %s 第 %s 欄的「%s」沒有資料或沒有圖（%s），改用原本的架子" % [level_id, entry["x0"], id, ART % id])
			continue
		var stand := Stand.new()
		stand.kind = id
		stand.cut = kind["cut"]
		stand.rise = float(kind.get("rise", 0.0))
		stand.foot = float(kind.get("foot", 0.0))
		stand.step = float(kind.get("steps", 0.0))
		stand.solid = layout.cell(int(entry["x0"]), int(entry["y"])) == LevelBuilder.SOLID
		stand.beam = kind.get("hold") == "beam"
		stand.daylight = float(kind.get("daylight", 0.0))
		stand.wall = stand.beam or kind.get("hold") == "wall"
		stand.rect = Rect2(int(entry["x0"]) * tile, int(entry["y"]) * tile, (int(entry["x1"]) - int(entry["x0"]) + 1) * tile, float(kind["height"]))
		for column: Variant in entry.get("posts", []):
			stand.posts.append((float(column) + 0.5) * tile)
		for column in range(int(entry["x0"]), int(entry["x1"]) + 1):
			stand.floors.append(_solid_below(layout, column, int(entry["y"])))
		result.append(stand)
	return result


## 懸空的斜面（BG-167）：slopes 裡有寫 kind 的那幾段，圖跟平台用同一份資料。
static func resolve_ramps(raw: Array, layout: LevelLayout, level_id: StringName) -> Array[Stand]:
	var result: Array[Stand] = []
	for entry: Variant in raw:
		if typeof(entry) != TYPE_DICTIONARY or not (entry as Dictionary).has_all(["kind", "x0", "x1", "y0", "y1"]):
			continue
		var line: Dictionary = (entry as Dictionary).merged({"y": entry["y0"]})
		for stand in resolve([line], layout, level_id):
			stand.fall = (float(entry["y1"]) - float(entry["y0"])) * layout.tile_size
			result.append(stand)
	return result


## 跟後面的立面吃同一份底光（主題的 facade_ambient）：牆亮起來、鎖在牆上的東西也要一起亮，不然全是黑影。
static func ambient_material(ambient: Color) -> ShaderMaterial:
	if _ambient_shader == null:
		_ambient_shader = Shader.new()
		_ambient_shader.code = """shader_type canvas_item;
render_mode blend_add, unshaded;
uniform vec3 tint;
void fragment() {
	COLOR.rgb = min(COLOR.rgb, vec3(0.3)) * tint;
}
"""
	var material := ShaderMaterial.new()
	material.shader = _ambient_shader
	material.set_shader_parameter(&"tint", Vector3(ambient.r, ambient.g, ambient.b) * ambient.a * AMBIENT_SHARE)
	return material


static func _solid_below(layout: LevelLayout, column: int, row: int) -> float:
	var inside := layout.cell(column, row) == LevelBuilder.SOLID   # 整塊實心的東西：先走出它自己
	for y in range(row + 1, layout.height):
		if (layout.cell(column, y) == LevelBuilder.SOLID) != inside:
			if not inside:
				return float(y * layout.tile_size)
			inside = false
	return layout.pixel_size().y


static func draw(canvas: CanvasItem, stand: Stand, area: Rect2, texture_for: Callable) -> void:
	var texture: Texture2D = texture_for.call(ART % stand.kind)
	for x: float in stand.posts:
		_post(canvas, x, stand, area)
	if stand.foot > 0.0:
		_foot(canvas, texture, stand, area)
	if stand.wall:
		_span(canvas, texture, stand, area, SHADOW_OFFSET, SHADOW)
	_span(canvas, texture, stand, area, Vector2.ZERO, Color.WHITE if stand.daylight <= 0.0 else Color(stand.daylight, stand.daylight, stand.daylight))
	if stand.fall != 0.0 and stand.step > 0.0:
		_slice(canvas, texture, stand, RAIL_POST.x, stand.rect.end.x - RAIL_POST.y, RAIL_POST.y, area, Vector2.ZERO, Color.WHITE)   # 扶手收尾的那根立柱
		_steps(canvas, texture, stand, area)


## 左端、一塊一塊接過去的中間、右端；只畫落在 area 裡的部分。
static func _span(canvas: CanvasItem, texture: Texture2D, stand: Stand, area: Rect2, shift: Vector2, tint: Color) -> void:
	var left := float(stand.cut[0])
	var mid := float(stand.cut[1])
	var right := float(stand.cut[2])
	_slice(canvas, texture, stand, 0.0, stand.rect.position.x, left, area, shift, tint)
	var x := stand.rect.position.x + left
	var end := stand.rect.end.x - right
	while x < end - 0.01:
		_slice(canvas, texture, stand, left, x, minf(mid, end - x), area, shift, tint)
		x += mid
	_slice(canvas, texture, stand, left + mid, end, right, area, shift, tint)


static func _slice(canvas: CanvasItem, texture: Texture2D, stand: Stand, from: float, x: float, width: float, area: Rect2, shift: Vector2, tint: Color) -> void:
	var a := maxf(x, area.position.x)
	var b := minf(x + width, area.end.x)
	if b <= a:
		return
	if stand.fall != 0.0:
		_leaning(canvas, texture, stand, a, b, from + a - x, shift, tint)
		return
	canvas.draw_texture_rect_region(texture, Rect2(a + shift.x, stand.rect.position.y - stand.rise + shift.y, b - a, stand.rise + stand.rect.size.y),
			Rect2((from + a - x) * PX, 0.0, (b - a) * PX, (stand.rise + stand.rect.size.y) * PX), tint)


## 斜面：一欄一塊，左右照斜度錯開。
static func _leaning(canvas: CanvasItem, texture: Texture2D, stand: Stand, a: float, b: float, from: float, shift: Vector2, tint: Color) -> void:
	var tile := stand.rect.size.x / stand.floors.size()
	var size := texture.get_size() / PX
	var x := a
	while x < b - 0.01:
		var column := clampi(int((x - stand.rect.position.x) / tile + 0.001), 0, stand.floors.size() - 1)
		var next := minf(b, stand.rect.position.x + (column + 1) * tile)
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for corner: Vector2 in [Vector2(x, 0.0), Vector2(next, 0.0), Vector2(next, 1.0), Vector2(x, 1.0)]:
			var top := stand.rect.position.y + stand.fall * (corner.x - stand.rect.position.x) / stand.rect.size.x - stand.rise
			var deep := minf(size.y, stand.floors[column] - top) * corner.y   # 碰到地面就到那裡為止
			points.append(Vector2(corner.x, top + deep) + shift)
			uvs.append(Vector2((from + corner.x - a) / size.x, deep / size.y))
		canvas.draw_colored_polygon(points, tint, uvs, texture)
		x = next


## 一階一階的踏板：平的，正好在斜面那條線上；每一階往上一階的地方留一道暗的。
static func _steps(canvas: CanvasItem, texture: Texture2D, stand: Stand, area: Rect2) -> void:
	var slant := stand.fall / stand.rect.size.x
	var rise := absf(slant) * stand.step
	var x := stand.rect.position.x
	while x < stand.rect.end.x - 0.01:
		if x >= area.position.x and x < area.end.x:
			var y := stand.rect.position.y + slant * (x + stand.step * 0.5 - stand.rect.position.x)
			canvas.draw_rect(Rect2(x, y, stand.step, rise * 0.5 + 2.0), STEP_DARK)
			canvas.draw_texture_rect_region(texture, Rect2(x - 0.5, y, stand.step + 1.0, 2.2), Rect2(0.0, stand.rise * PX, (stand.step + 1.0) * PX, 2.2 * PX))
			canvas.draw_rect(Rect2(x - 0.5, y, stand.step + 1.0, 0.8), STEP_EDGE)
		x += stand.step


## 放在台階或斜坡上的東西：每一欄用最下面那一條接到自己的地面。
static func _foot(canvas: CanvasItem, texture: Texture2D, stand: Stand, area: Rect2) -> void:
	var tile := stand.rect.size.x / stand.floors.size()
	for i in stand.floors.size():
		var x := stand.rect.position.x + i * tile
		if x < area.position.x or x >= area.end.x:
			continue
		var from := fmod(i * tile, float(stand.cut[0]) + float(stand.cut[1]) + float(stand.cut[2]))
		var y := stand.rect.end.y
		while y < stand.floors[i]:
			var height := minf(stand.foot, stand.floors[i] - y)
			canvas.draw_texture_rect_region(texture, Rect2(x, y, tile, height), Rect2(from * PX, (stand.rise + stand.rect.size.y - stand.foot) * PX, tile * PX, height * PX))
			y += stand.foot


## 鐵管柱：從架子下緣到地面，柱腳一塊鋼板。
static func _post(canvas: CanvasItem, x: float, stand: Stand, area: Rect2) -> void:
	if x < area.position.x or x >= area.end.x:
		return
	var column := clampi(int((x - stand.rect.position.x) / stand.rect.size.x * stand.floors.size()), 0, stand.floors.size() - 1)
	var top := stand.rect.end.y - 1.0 if stand.solid else stand.rect.position.y + 4.0 + stand.fall * (x - stand.rect.position.x) / stand.rect.size.x
	var tall := stand.floors[column] - top
	canvas.draw_rect(Rect2(x + 1.0, top + 4.0, 4.0, tall - 4.0), SHADOW)
	canvas.draw_rect(Rect2(x - 2.0, top, 4.0, tall), Color("#14171d"))
	canvas.draw_rect(Rect2(x - 1.25, top, 2.5, tall), Color("#3c342f"))
	canvas.draw_rect(Rect2(x - 1.0, top, 0.75, tall), Color("#6e655c"))
	canvas.draw_rect(Rect2(x - 5.0, top + tall - 2.5, 10.0, 2.5), Color("#14171d"))
	canvas.draw_rect(Rect2(x - 4.5, top + tall - 2.0, 9.0, 0.75), Color("#5a524b"))
