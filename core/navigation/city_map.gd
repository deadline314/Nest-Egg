class_name CityMap
extends RefCounted
## 世界地圖畫成城市示意圖時的資料（NE-673）：每個地方在哪裡、多大、包含哪些關卡、用哪張線稿，以及地方之間的線怎麼走。
## 一章加一筆資料就有示意圖；沒有資料、資料不對或漏了關卡的章節，世界地圖用原本的方塊排法。
## 連線通不通不寫在這裡，照關卡真正的出入口算。

const PATH := "res://data/navigation/city_maps.json"
const LEVELS := "res://data/levels/%s.tres"
const ART := "res://art/city_map/%s/%s.webp"

const SHAPES := ["flat", "gable", "step"]

var size := Vector2.ZERO
## 地面線與水面：左、右、高度；空的＝沒有。
var ground := PackedFloat32Array()
var water := PackedFloat32Array()
## {id, levels: PackedStringArray, named_by: 用哪一關的名字, rect: Rect2, shape: 沒有線稿時方塊的頂,
## art: 線稿的路徑，空的＝畫方塊, art_rect: 線稿蓋住的範圍, rin: 凜站的地方, name_above: 名字寫在上面}
var places: Array[Dictionary] = []
## {a, b: 兩個地方在 places 的位置, line: PackedVector2Array}
var links: Array[Dictionary] = []

static var _maps: Dictionary[StringName, CityMap] = {}
static var _loaded := false


static func for_chapter(chapter: StringName) -> CityMap:
	if not _loaded:
		_loaded = true
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		var chapters: Variant = raw.get("chapters") if raw is Dictionary else null
		if chapters is Dictionary:
			for id: String in chapters:
				var map := parse(chapters[id], id)
				if map != null:
					_maps[StringName(id)] = map
		else:
			push_error("[CityMap] %s 讀不到 chapters，世界地圖改用方塊排法" % PATH)
	return _maps.get(chapter)


## 有一處不對就整章不用，並說出是哪一處。
static func parse(raw: Variant, chapter: String) -> CityMap:
	var map := CityMap.new()
	var problem := map._read(raw, chapter) if raw is Dictionary else "不是物件"
	if problem.is_empty():
		return map
	push_error("[CityMap] %s 的 %s：%s" % [PATH, chapter, problem])
	return null


func place_of(level_path: String) -> int:
	return places.find_custom(func(place: Dictionary) -> bool: return level_path in place["levels"])


## 這一章還沒擺到圖上的關卡。
func missing(level_paths: Array) -> Array:
	return level_paths.filter(func(path: String) -> bool: return place_of(path) < 0)


func _read(raw: Dictionary, chapter := "") -> String:
	var numbers := _numbers(raw.get("size"), 2)
	if numbers.is_empty() or numbers[0] <= 0.0 or numbers[1] <= 0.0:
		return "size 要是兩個正數"
	size = Vector2(numbers[0], numbers[1])
	for key: String in ["ground", "water"]:
		if raw.has(key):
			numbers = _numbers(raw[key], 3)
			if numbers.is_empty():
				return "%s 要是三個數字" % key
			set(key, numbers)
	var ids: Array[String] = []
	var raw_places: Variant = raw.get("places")
	if not raw_places is Array or raw_places.is_empty():
		return "沒有 places"
	for entry: Variant in raw_places:
		if not entry is Dictionary or str(entry.get("id", "")).is_empty() or str(entry["id"]) in ids:
			return "places 第 %d 筆的 id 空白或重複" % (ids.size() + 1)
		var id := str(entry["id"])
		numbers = _numbers(entry.get("rect"), 4)
		if numbers.is_empty() or numbers[2] <= 0.0 or numbers[3] <= 0.0:
			return "%s 的 rect 要是四個數字" % id
		var rect := Rect2(numbers[0], numbers[1], numbers[2], numbers[3])
		var shape := str(entry.get("shape", SHAPES[0]))
		if not shape in SHAPES:
			return "%s 的 shape 要是 %s" % [id, SHAPES]
		var names: Variant = entry.get("levels")
		if not names is Array or names.is_empty():
			return "%s 沒有 levels" % id
		var levels := PackedStringArray()
		for level: Variant in names:
			levels.append(LEVELS % level)
		var art := ""
		var art_rect := Rect2()
		if entry.has("art"):
			numbers = _numbers(entry["art"], 4)
			if numbers.is_empty() or numbers[2] <= 0.0 or numbers[3] <= 0.0:
				return "%s 的 art 要是四個數字" % id
			art = ART % [chapter, id]
			art_rect = Rect2(numbers[0], numbers[1], numbers[2], numbers[3])
		var rin := Vector2(rect.get_center().x, rect.end.y)
		if entry.has("rin"):
			numbers = _numbers(entry["rin"], 2)
			if numbers.is_empty():
				return "%s 的 rin 要是兩個數字" % id
			rin = Vector2(numbers[0], numbers[1])
		ids.append(id)
		places.append({"id": id, "levels": levels, "named_by": LEVELS % entry.get("named_by", names[0]),
			"rect": rect, "shape": shape, "art": art, "art_rect": art_rect, "rin": rin, "name_above": entry.get("name_above") == true})
	var raw_links: Variant = raw.get("links", [])
	if not raw_links is Array:
		return "links 要是陣列"
	for entry: Variant in raw_links:
		var between: Variant = entry.get("between") if entry is Dictionary else null
		if not between is Array or between.size() != 2 or not between[0] in ids or not between[1] in ids:
			return "links 有一條的 between 不是兩個地方：%s" % [entry]
		var line := PackedVector2Array()
		for point: Variant in entry.get("line", []):
			numbers = _numbers(point, 2)
			if numbers.is_empty():
				return "%s 的 line 有一點不是兩個數字" % [between]
			line.append(Vector2(numbers[0], numbers[1]))
		if line.size() < 2:
			return "%s 的 line 至少要兩點" % [between]
		links.append({"a": ids.find(between[0]), "b": ids.find(between[1]), "line": line})
	return ""


static func _numbers(raw: Variant, count: int) -> PackedFloat32Array:
	if not raw is Array or raw.size() != count or raw.any(func(value: Variant) -> bool: return not (value is float or value is int)):
		return PackedFloat32Array()
	return PackedFloat32Array(raw)
