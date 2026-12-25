class_name CityMap
extends RefCounted
## 世界地圖畫成城市側面圖時的資料（NE-673）：每個地方在圖上的位置、包含哪些關卡，以及地方之間的線怎麼走。
## 一章加一筆資料和兩張圖就有側面圖；沒有資料、資料不對或漏了關卡的章節，世界地圖用原本的方塊排法。
## 連線通不通不寫在這裡，照關卡真正的出入口算。

const PATH := "res://data/navigation/city_maps.json"
const LEVELS := "res://data/levels/%s.tres"

## 圖的大小（地圖畫面的像素）；圖檔可以是它的整數倍。
var size := Vector2.ZERO
## 沒去過時的暗輪廓、全部亮燈，兩張完全對齊。空字串＝還沒有圖，畫簡單的輪廓。
var dark_path := ""
var lit_path := ""
## 水面從圖的哪個高度開始；0＝沒有水。
var water := 0.0
## {id, levels: PackedStringArray, named_by: 用哪一關的名字, rect: Rect2, light: 亮起來的範圍 Rect2, sign: 名字的底線,
## lamps: 燈的位置 PackedVector2Array, flicker: 會閃的範圍 Rect2, steam: 冒煙的位置 Vector2（零＝沒有）}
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
	var problem := map._read(raw) if raw is Dictionary else "不是物件"
	if problem.is_empty():
		return map
	push_error("[CityMap] %s 的 %s：%s" % [PATH, chapter, problem])
	return null


func place_of(level_path: String) -> int:
	return places.find_custom(func(place: Dictionary) -> bool: return level_path in place["levels"])


## 這一章還沒擺到圖上的關卡。
func missing(level_paths: Array) -> Array:
	return level_paths.filter(func(path: String) -> bool: return place_of(path) < 0)


func _read(raw: Dictionary) -> String:
	var numbers := _numbers(raw.get("size"), 2)
	if numbers.is_empty() or numbers[0] <= 0.0 or numbers[1] <= 0.0:
		return "size 要是兩個正數"
	size = Vector2(numbers[0], numbers[1])
	dark_path = str(raw.get("dark", ""))
	lit_path = str(raw.get("lit", ""))
	water = float(raw.get("water", 0.0))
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
		numbers = _numbers(entry.get("light", entry["rect"]), 4)
		if numbers.is_empty():
			return "%s 的 light 要是四個數字" % id
		var light := Rect2(numbers[0], numbers[1], numbers[2], numbers[3])
		var flicker := _numbers(entry.get("flicker", [0, 0, 0, 0]), 4)
		var steam := _numbers(entry.get("steam", [0, 0]), 2)
		if flicker.is_empty() or steam.is_empty():
			return "%s 的 flicker 要是四個數字、steam 要是兩個" % id
		var lamps := PackedVector2Array()
		for lamp: Variant in entry.get("lamps", []):
			numbers = _numbers(lamp, 2)
			if numbers.is_empty():
				return "%s 的 lamps 有一點不是兩個數字" % id
			lamps.append(Vector2(numbers[0], numbers[1]))
		var names: Variant = entry.get("levels")
		if not names is Array or names.is_empty():
			return "%s 沒有 levels" % id
		var levels := PackedStringArray()
		for level: Variant in names:
			levels.append(LEVELS % level)
		ids.append(id)
		places.append({"id": id, "levels": levels, "named_by": LEVELS % entry.get("named_by", names[0]),
			"rect": rect, "light": light, "lamps": lamps,
			"sign": float(entry.get("sign", rect.position.y + 14.0)), "flicker": Rect2(flicker[0], flicker[1], flicker[2], flicker[3]), "steam": Vector2(steam[0], steam[1])})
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
