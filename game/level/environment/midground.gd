class_name Midground
extends RefCounted
## 中景（BG-69）：立面與走道之間的一排靠牆物件（花台、回收桶、販賣機、貨箱），讓角色不是貼著一面平牆。
## 資料：地圖 JSON 頂層的 "midground"：{"pieces": [擺設 id], "spacing": [最小, 最大], "from": 欄, "to": 欄}。
## 已經照設計排好樓的區域改寫 "at": [[擺設 id, 欄, 站的那一列（可省略，省略＝最上面的地面）], …]（BG-114）：指定放哪一件、靠哪一面牆，不隨機；同樣要通過下面的規則，不合的略過。
## 物件用一般的場景擺設資料（站在地上、有接地陰影、經過同樣的支撐檢查），只是由這裡依規則排出位置：
## 只放在背後真的有立面的地方（靠牆，空曠的高台不放）、不和地圖上手擺的擺設重疊、不擋在出入口、人物、拾取物這類實體前面；密度有上限（MAX_PER_VIEW），
## 戰鬥範圍（敵人出生點附近）間隔加倍。畫的時候比角色暗一階（TINT）。規則集中在 plan()，遊戲與檢查共用。

## 中景擺設節點上的標記（檢查與截圖用）。
const META := &"midground"
## 比角色暗一階、比立面清楚。
const TINT := Color(0.62, 0.6, 0.62)
## BG-71：貼圖本身很亮的擺設（白色石材、白色長椅）再壓暗，讓平均反照率不超過這個值（角色以下）；
## 有主光的區段往主光色靠這麼多。
const TARGET_ALBEDO := 0.18
const KEY_TINT := 0.35
## BG-74：手擺的非互動、不發光擺設也吃區段色調（往色彩腳本的主色偏一點，亮度不變）；
## 有主光的區段裡貼圖很亮的（白色石材）壓到平均反照率不超過 HAND_ALBEDO（比中景亮、比角色暗）。
const HAND_ALBEDO := 0.3
const HAND_SPREAD := 0.12

static var _albedo_cache: Dictionary = {}


## 中景物件的顏色：一般是 TINT；貼圖很亮的再壓到 TARGET_ALBEDO；有主光（key_color 的 alpha > 0）時往主光色靠。
static func tint_for(prop: PropData, key_color: Color) -> Color:
	var albedo := albedo_of(prop)
	var level := minf(TINT.v, TARGET_ALBEDO / maxf(albedo, 0.01))
	var tint := Color(level, level, level)
	if key_color.a > 0.0:
		tint = Color(level * lerpf(1.0, key_color.r, KEY_TINT), level * lerpf(1.0, key_color.g, KEY_TINT), level * lerpf(1.0, key_color.b, KEY_TINT))
	return tint


## 手擺的擺設要不要調色：會發光、有燈、窗戶會亮的是點綴（燈本身要亮），不調。
static func tones_hand_prop(prop: PropData) -> bool:
	return prop != null and not prop.has_glow and prop.light_radius <= 0.0 and not prop.glow_life


## 手擺擺設的顏色：往區段主色偏一點（main 的 alpha 為 0 時不偏）；有主光時很亮的貼圖再壓暗並往主光色靠。
static func hand_tint_for(prop: PropData, main: Color, key_color: Color) -> Color:
	var tint := Color.WHITE
	if main.a > 0.0:
		tint = ColorScript._retint(Color.WHITE, main, HAND_SPREAD)
	if key_color.a > 0.0:
		var level := minf(1.0, HAND_ALBEDO / maxf(albedo_of(prop), 0.01))
		tint = Color(tint.r * level * lerpf(1.0, key_color.r, KEY_TINT), tint.g * level * lerpf(1.0, key_color.g, KEY_TINT), tint.b * level * lerpf(1.0, key_color.b, KEY_TINT))
	return tint


## 擺設貼圖不透明部分的平均亮度（0~1，只算一次）。讀不到圖時當作中等亮度。
static func albedo_of(prop: PropData) -> float:
	if prop == null or prop.texture.is_empty():
		return 0.5
	if _albedo_cache.has(prop.texture):
		return _albedo_cache[prop.texture]
	var value := 0.5
	var texture := RigLibrary.optional_texture(prop.texture)
	var image := texture.get_image() if texture != null else null
	if image != null:
		if image.is_compressed():
			image.decompress()
		var total := 0.0
		var count := 0
		var step := maxi(1, int(maxf(image.get_width(), image.get_height()) / 64.0))
		for y in range(0, image.get_height(), step):
			for x in range(0, image.get_width(), step):
				var pixel := image.get_pixel(x, y)
				if pixel.a > 0.5:
					total += pixel.get_luminance()
					count += 1
		if count > 0:
			value = total / float(count)
	_albedo_cache[prop.texture] = value
	return value
## 一個畫面寬（約 640 遊戲像素）裡最多幾件；戰鬥範圍最多幾件。
const VIEW_WIDTH := 640.0
const MAX_PER_VIEW := 5
const MAX_PER_VIEW_COMBAT := 2
## 物件之間至少隔多遠；離實體（出入口、人物、拾取物…）的中心至少多遠。
const MIN_GAP := 40.0
const ENTITY_CLEAR := 28.0
const COMBAT_REACH := 160.0


## 排出中景的擺設項目（和地圖 props 同一種格式，多一個 "midground": true）。
## taken 是地圖上手擺擺設的範圍；entity_x 是所有實體出生點的 x；enemy_x 是敵人出生點；where 用在錯誤訊息。
## walls 是立面的範圍（null 代表不檢查有沒有靠牆）。
static func plan(spec: Variant, layout: LevelLayout, dirs: PackedStringArray, taken: Array[Rect2], entity_x: PackedFloat32Array,
		enemy_x: PackedFloat32Array, where: String, walls: BackWallGeometry = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if spec == null:
		return result
	if typeof(spec) != TYPE_DICTIONARY:
		push_error("[Midground] %s 的 midground 必須是物件" % where)
		return result
	var data := spec as Dictionary
	var ids: Variant = data.get("pieces", [])
	var spacing: Variant = data.get("spacing", [60, 140])
	if typeof(ids) != TYPE_ARRAY or (ids as Array).is_empty() or typeof(spacing) != TYPE_ARRAY or (spacing as Array).size() != 2 \
			or typeof(spacing[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(spacing[1]) not in [TYPE_INT, TYPE_FLOAT] \
			or float(spacing[0]) < MIN_GAP or float(spacing[1]) < float(spacing[0]) \
			or typeof(data.get("from", 0)) not in [TYPE_INT, TYPE_FLOAT] or typeof(data.get("to", 0)) not in [TYPE_INT, TYPE_FLOAT]:
		push_error("[Midground] %s 的 midground 要有 pieces、spacing [最小（至少 %d）, 最大]、from、to，這一層不放" % [where, int(MIN_GAP)])
		return result
	var fixed: Array = data.get("at", []) if data.get("at", []) is Array else []
	for spot: Variant in fixed:
		if not (spot is Array and (spot as Array).size() in [2, 3] and spot[0] in ids and (spot as Array).slice(1).all(func(value: Variant) -> bool: return typeof(value) in [TYPE_INT, TYPE_FLOAT])):
			push_error("[Midground] %s 的 midground.at 要是 [pieces 裡的擺設 id, 欄, 列]（%s），這一層不放" % [where, spot])
			return result
	var props: Array[PropData] = []
	for id: Variant in ids:
		var prop := PropLibrary.find_in(StringName(str(id)), dirs)
		if prop == null:
			push_error("[Midground] %s 的 midground 零件 %s 不在這一區的擺設資料夾裡，略過" % [where, id])
			continue
		props.append(prop)
	if props.is_empty():
		return result
	var tile := float(layout.tile_size)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:midground" % where)
	var cursor := float(data.get("from", 0)) * tile + rng.randf_range(0.0, float(spacing[0]))
	var end := minf(float(data.get("to", 0)) * tile, layout.pixel_size().x)
	var placed_rects: Array[Rect2] = []
	var next := 0
	while cursor < end and (fixed.is_empty() or next < fixed.size()):
		var prop := props[rng.randi() % props.size()]
		if not fixed.is_empty():
			prop = PropLibrary.find_in(StringName(str(fixed[next][0])), dirs)
			cursor = float(fixed[next][1]) * tile
			next += 1
		var entry := {"id": String(prop.id), "x": int(cursor / tile), "dx": snappedf(fmod(cursor, tile), 0.1), "ground": true, "midground": true}
		if not fixed.is_empty() and (fixed[next - 1] as Array).size() == 3:
			entry.merge({"ground": false, "y": int(fixed[next - 1][2])}, true)
		var resolved := PropPlacement.resolve(entry, prop, layout)
		var gap := rng.randf_range(float(spacing[0]), float(spacing[1]))
		if resolved.is_empty():
			cursor += tile
			continue
		var rect: Rect2 = resolved["rect"]
		var combat := _near(rect, enemy_x, COMBAT_REACH)
		if rect.end.x > end or _overlaps(rect.grow(MIN_GAP * 0.5), taken) or _overlaps(rect.grow(MIN_GAP * 0.5 - 1.0), placed_rects) \
				or _near(rect, entity_x, ENTITY_CLEAR) or not ScenerySupport.has_ground(layout, rect, prop.id) \
				or (walls != null and not walls.covers(rect)) \
				or _count_in_view(rect, placed_rects) >= (MAX_PER_VIEW_COMBAT if combat else MAX_PER_VIEW):
			cursor += tile
			continue
		result.append(entry)
		placed_rects.append(rect)
		cursor = rect.end.x + (gap * 2.0 if combat else gap)
	return result


static func _overlaps(rect: Rect2, others: Array[Rect2]) -> bool:
	for other in others:
		if rect.intersects(other):
			return true
	return false


static func _near(rect: Rect2, xs: PackedFloat32Array, reach: float) -> bool:
	for x in xs:
		if x > rect.position.x - reach and x < rect.end.x + reach:
			return true
	return false


## 以這一件為中心、一個畫面寬內已經有幾件。
static func _count_in_view(rect: Rect2, placed: Array[Rect2]) -> int:
	var center := rect.get_center().x
	var count := 0
	for other in placed:
		if absf(other.get_center().x - center) < VIEW_WIDTH * 0.5:
			count += 1
	return count
