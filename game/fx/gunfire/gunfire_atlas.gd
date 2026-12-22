class_name GunfireAtlas
extends RefCounted
## 開槍特效的貼圖圖集（NE-579）：槍口火焰、煙、塵土、水花、彈孔、彈殼與碎塊。由 art_src/vfx/gunfire/build.py 產生。
## 每個名稱底下有一到數個變體；錨點是貼在槍口或牆面上的那一點（0～1）。
## 顏色是預乘的：火焰加亮、煙與塵土蓋住後面，同一張圖、同一種混合就能一次畫完。
## 圖或表遺失時記錄一次位置並回報沒有這個名稱，呼叫端改用原本的柔光特效。

const TEXTURE_PATH := "res://art/vfx/gunfire/gunfire_atlas.png"
const TABLE_PATH := "res://art/vfx/gunfire/gunfire_atlas.json"

static var _loaded := false
static var _last := -1
static var _texture: Texture2D
## 名稱 → 第一格的索引與變體數；每一格的範圍與錨點放在平行陣列，畫的時候不查字典。
static var _groups: Dictionary[StringName, Vector2i] = {}
static var _regions: Array[Rect2] = []
static var _anchors := PackedVector2Array()


static func texture() -> Texture2D:
	_ensure_loaded()
	return _texture


static func has(cell: StringName) -> bool:
	_ensure_loaded()
	return _groups.has(cell)


static func names() -> Array[StringName]:
	_ensure_loaded()
	return _groups.keys()


static func variants(cell: StringName) -> int:
	_ensure_loaded()
	return _groups[cell].y if _groups.has(cell) else 0


## 某個名稱的一個變體在陣列裡的索引；沒有這個名稱回傳 -1。
static func pick(cell: StringName, variant := -1) -> int:
	_ensure_loaded()
	if not _groups.has(cell):
		return -1
	var group := _groups[cell]
	if variant >= 0:
		return group.x + variant % group.y
	# 連續兩次不拿同一張：連射時每一發都不一樣。
	var index := group.x + randi() % group.y
	if index == _last and group.y > 1:
		index = group.x + (index - group.x + 1) % group.y
	_last = index
	return index


static func region(index: int) -> Rect2:
	return _regions[index]


static func anchor(index: int) -> Vector2:
	return _anchors[index]


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_texture = load(TEXTURE_PATH) as Texture2D if ResourceLoader.exists(TEXTURE_PATH) else null
	var json: JSON = load(TABLE_PATH) as JSON if ResourceLoader.exists(TABLE_PATH) else null
	if _texture == null or json == null or typeof(json.data) != TYPE_DICTIONARY or typeof((json.data as Dictionary).get("cells")) != TYPE_DICTIONARY:
		push_error("[GunfireAtlas] 開槍圖集或格子表遺失、格式錯誤：%s、%s；改用原本的柔光特效" % [TEXTURE_PATH, TABLE_PATH])
		_texture = null
		return
	var bounds := Rect2(Vector2.ZERO, _texture.get_size())
	var cells: Dictionary = (json.data as Dictionary)["cells"]
	for id: String in cells:
		var first := _regions.size()
		for entry: Variant in cells[id]:
			var rect: Variant = (entry as Dictionary).get("rect") if typeof(entry) == TYPE_DICTIONARY else null
			var at: Variant = (entry as Dictionary).get("anchor") if typeof(entry) == TYPE_DICTIONARY else null
			if typeof(rect) != TYPE_ARRAY or (rect as Array).size() != 4 or typeof(at) != TYPE_ARRAY or (at as Array).size() != 2:
				push_error("[GunfireAtlas] %s 的 %s 有一格缺少 rect 或 anchor，略過" % [TABLE_PATH, id])
				continue
			var region_rect := Rect2(float(rect[0]), float(rect[1]), float(rect[2]), float(rect[3]))
			if not bounds.encloses(region_rect) or region_rect.size.x <= 0.0 or region_rect.size.y <= 0.0:
				push_error("[GunfireAtlas] %s 的 %s 超出圖集範圍 %s，略過" % [TABLE_PATH, id, region_rect])
				continue
			_regions.append(region_rect)
			_anchors.append(Vector2(float(at[0]), float(at[1])))
		if _regions.size() > first:
			_groups[StringName(id)] = Vector2i(first, _regions.size() - first)
