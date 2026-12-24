class_name GearArt
extends RefCounted
## 敵人與機關的零件貼圖（NE-580）：刀、電擊棍、鏈鋸、液壓鉗、鐵鉤、鎖鏈、燃料罐、地刺、鐵樁、雷射發射器。
## 零件的範圍、握點與長度在 art/weapons/enemy_gear/enemy_gear.json（由 art_src/weapons/enemy_gear 產生）；
## 要多一種零件只加資料，用的地方寫零件名稱就能畫。貼圖或資料遺失時記錄一次錯誤，不畫零件、不影響戰鬥。

const FOLDER := "res://art/weapons/enemy_gear/"
const CHAIN_STEPS := 24
## 吊桿最長多少像素；再高就當作露天，不畫。
const HANGER_REACH := 320.0
const HANGER_STEEL := Color(0.22, 0.23, 0.26)
const HANGER_EDGE := Color(0.42, 0.44, 0.48)
const RAIL := preload("res://art/environment/props/pipe_horizontal.png")

static var _texture: Texture2D
static var _pieces: Dictionary = {}
static var _scale := 1.0
static var _loaded := false


## 握點在 at、前端朝 angle（canvas 的本地座標）。flip：朝左時把上下翻回來，刀刃才不會朝上。
static func draw(canvas: CanvasItem, id: StringName, at: Vector2, angle: float, flip := false, tint := Color.WHITE) -> void:
	var piece := _piece(id)
	if piece.is_empty():
		return
	var region: Rect2 = piece["region"]
	canvas.draw_set_transform(at, angle, Vector2(_scale, -_scale if flip else _scale))
	canvas.draw_texture_rect_region(_texture, Rect2(-(piece["grip"] as Vector2), region.size), region, tint)
	canvas.draw_set_transform(Vector2.ZERO)


## 把零件撐滿 rect（canvas 的本地座標）：地刺、鐵樁這類直接放在固定範圍裡的東西。
static func fit(canvas: CanvasItem, id: StringName, rect: Rect2, tint := Color.WHITE) -> void:
	var piece := _piece(id)
	if not piece.is_empty():
		canvas.draw_texture_rect_region(_texture, rect, piece["region"], tint)


## 吊軌與滑軌：一段鋼管沿著 x 從 left 接到 right，軌道中心在 y。貼圖是場景用的水管。
static func draw_rail(canvas: CanvasItem, left: float, right: float, y: float, thickness := 5.0) -> void:
	if RAIL == null or right <= left:
		return
	var segment := thickness * RAIL.get_width() / RAIL.get_height()
	var count := maxi(1, roundi((right - left) / segment))
	var width := (right - left) / count
	for i in count:
		canvas.draw_texture_rect(RAIL, Rect2(left + i * width, y - thickness * 0.5, width, thickness), false)


## 吊桿（BG-124）：掛在空中的機器從 points（世界座標）往上找最近的天花板或平台底，回傳每一根頂端的 y；上面沒有東西的那一根是 NAN。
## 要在物理影格裡呼叫，找一次存起來就好。
static func hanger_tops(canvas: CanvasItem, points: PackedVector2Array) -> PackedFloat32Array:
	var tops := PackedFloat32Array()
	for point in points:
		var ray := PhysicsRayQueryParameters2D.create(point, point + Vector2.UP * HANGER_REACH, Layers.WORLD | Layers.PLATFORM)
		var hit := canvas.get_world_2d().direct_space_state.intersect_ray(ray)
		tops.append(NAN if hit.is_empty() else (hit["position"] as Vector2).y)
	return tops


## 畫 hanger_tops 找到的吊桿：一根細鋼桿，頂端一塊鎖在天花板上的底板。canvas 不能有旋轉與縮放。
static func draw_hangers(canvas: CanvasItem, points: PackedVector2Array, tops: PackedFloat32Array) -> void:
	var origin := (canvas as Node2D).global_position
	for i in mini(points.size(), tops.size()):
		if is_nan(tops[i]):
			continue
		var top := Vector2(points[i].x, tops[i]) - origin
		var length := points[i].y - tops[i]
		canvas.draw_rect(Rect2(top.x - 1.0, top.y, 2.0, length), HANGER_STEEL)
		canvas.draw_rect(Rect2(top.x - 1.0, top.y, 0.7, length), HANGER_EDGE)
		canvas.draw_rect(Rect2(top.x - 4.0, top.y, 8.0, 2.0), HANGER_STEEL)
		canvas.draw_rect(Rect2(top.x - 4.0, top.y + 1.4, 8.0, 0.6), HANGER_EDGE)


## 當成一個節點用：握點在原點，高 height（像素）。要自己轉動、要排在別人後面的零件用這個。
static func sprite(id: StringName, height: float) -> Sprite2D:
	var node := Sprite2D.new()
	var piece := _piece(id)
	if piece.is_empty():
		return node
	node.texture = _texture
	node.region_enabled = true
	node.region_rect = piece["region"]
	node.centered = false
	node.offset = -(piece["grip"] as Vector2)
	node.scale = Vector2.ONE * height / float((piece["region"] as Rect2).size.y)
	return node


## 握點到前端的長度（像素）；沒有這個零件時是 0。
static func length(id: StringName) -> float:
	return float(_piece(id).get("length", 0.0))


## 一條鎖鏈：一節一節沿著下垂的弧線接過去。sag 是中間垂下多少像素。
static func draw_chain(canvas: CanvasItem, from: Vector2, to: Vector2, sag := 0.0, tint := Color.WHITE) -> void:
	var piece := _piece(&"chain")
	if piece.is_empty():
		return
	var region: Rect2 = piece["region"]
	var grip: Vector2 = piece["grip"]
	var link := float(piece["length"])
	# 先量弧長，再把整數節平均分在上面：每一節只微微伸縮，看不出接縫。
	var total := 0.0
	var last := from
	for i in range(1, CHAIN_STEPS + 1):
		var point := _hang(from, to, sag, float(i) / CHAIN_STEPS)
		total += last.distance_to(point)
		last = point
	var count := maxi(1, roundi(total / link))
	last = from
	for i in range(1, count + 1):
		var point := _hang(from, to, sag, float(i) / count)
		var along := point - last
		if along.length_squared() > 0.01:
			canvas.draw_set_transform(last, along.angle(), Vector2(along.length() / region.size.x, _scale))
			canvas.draw_texture_rect_region(_texture, Rect2(Vector2(0.0, -grip.y), region.size), region, tint)
		last = point
	canvas.draw_set_transform(Vector2.ZERO)


## 一條線（電纜）：沿著折線一段一段貼，紋路接著往下走。thickness 是畫出來的粗細（像素）。
static func draw_cable(canvas: CanvasItem, id: StringName, points: PackedVector2Array, thickness: float, tint := Color.WHITE) -> void:
	var piece := _piece(id)
	if piece.is_empty():
		return
	var region: Rect2 = piece["region"]
	var walked := 0.0
	for i in range(1, points.size()):
		var along := points[i] - points[i - 1]
		var span := along.length()
		if span < 0.05:
			continue
		var width := minf(span / _scale, region.size.x)
		var from := minf(fposmod(walked, region.size.x), region.size.x - width)
		canvas.draw_set_transform(points[i - 1], along.angle())
		canvas.draw_texture_rect_region(_texture, Rect2(-0.3, -thickness * 0.5, span + 0.6, thickness), Rect2(region.position + Vector2(from, 0.0), Vector2(width, region.size.y)), tint)
		walked += width
	canvas.draw_set_transform(Vector2.ZERO)


static func _hang(from: Vector2, to: Vector2, sag: float, u: float) -> Vector2:
	return from.lerp(to, u) + Vector2(0.0, 4.0 * sag * u * (1.0 - u))


static func _piece(id: StringName) -> Dictionary:
	if not _loaded:
		_load()
	return _pieces.get(id, {})


static func _load() -> void:
	_loaded = true
	var path := FOLDER + "enemy_gear.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) != TYPE_DICTIONARY or typeof((parsed as Dictionary).get("pieces")) != TYPE_DICTIONARY:
		push_error("[GearArt] 無法讀取零件資料：%s，武器與機關的零件不會顯示。" % path)
		return
	var image := FOLDER + str(parsed.get("texture", ""))
	_texture = load(image) as Texture2D if ResourceLoader.exists(image, "Texture2D") else null
	if _texture == null:
		push_error("[GearArt] 找不到零件貼圖：%s，武器與機關的零件不會顯示。" % image)
		return
	_scale = 1.0 / maxf(0.1, float(parsed.get("pixels_per_unit", 6.0)))
	for id: String in parsed["pieces"]:
		var entry: Dictionary = parsed["pieces"][id]
		var region: Array = entry.get("region", [])
		var grip: Array = entry.get("grip", [])
		if region.size() != 4 or grip.size() != 2:
			push_error("[GearArt] %s 的 pieces.%s 缺少 region 或 grip，略過。" % [path, id])
			continue
		_pieces[StringName(id)] = {"region": Rect2(region[0], region[1], region[2], region[3]), "grip": Vector2(grip[0], grip[1]), "length": maxf(1.0, float(entry.get("length", 10.0)))}
