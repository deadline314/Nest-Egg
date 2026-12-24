class_name PhoneBoothLooks
extends RefCounted
## 電話亭的外觀 (NE-646)：每一種樣子有一組圖 (亭身 booth、亮著的燈 lit、話筒 handset) 與話筒、電話線、燈的位置，
## 全部在 data/environment/phone_booth_looks.json；哪一座亭子用哪一種寫在 data/navigation/phone_booths.json 的 look。
## 換圖只改資料：把那一種的 art 指到新的資料夾，位置照新圖量。圖或欄位有錯時記錄是哪一種、哪一欄，改用原本的亭子。

const PATH := "res://data/environment/phone_booth_looks.json"
const PIECES := ["booth", "lit", "handset"]
const ORIGINAL := {
	"id": "", "art": "res://art/props/phone_booth/%s.png", "height": 75.0,
	"handset": Vector2(-3.8, -47.6), "cord_from": Vector2(-2.8, -39.0),
	"sign": Rect2(-7.2, -70.6, 14.4, 3.0), "lamp": Vector2(0, -60),
}

static var _data: Dictionary = {}
static var _loaded := false
## 讀過的樣子留著用：同一種亭子只檢查一次。
static var _looks: Dictionary[String, Dictionary] = {}


## 一種樣子：{id, art, height, handset, cord_from, sign, lamp}。空字串＝預設的樣子。
static func look(look_id: String) -> Dictionary:
	_load()
	var id := look_id if not look_id.is_empty() else str(_data.get("default", ""))
	if not _looks.has(id):
		_looks[id] = _read(id)
	return _looks[id]


## 所有樣子的 id (檢查用)。
static func ids() -> PackedStringArray:
	_load()
	var looks: Variant = _data.get("looks", {})
	return PackedStringArray((looks as Dictionary).keys()) if looks is Dictionary else PackedStringArray()


static func _read(id: String) -> Dictionary:
	var looks: Variant = _data.get("looks", {})
	var spec: Variant = (looks as Dictionary).get(id) if looks is Dictionary else null
	if not spec is Dictionary:
		push_error("[PhoneBoothLooks] %s 沒有電話亭的樣子「%s」，改用原本的亭子。" % [PATH, id])
		return ORIGINAL
	var result := ORIGINAL.duplicate()
	result["id"] = id
	var art := str(spec.get("art", ""))
	for piece: String in PIECES:
		if art.count("%s") != 1 or not ResourceLoader.exists(art % piece, "Texture2D"):
			push_error("[PhoneBoothLooks] %s 的「%s」找不到 %s 的圖：%s，改用原本的亭子。" % [PATH, id, piece, art])
			return ORIGINAL
	result["art"] = art
	var numbers := {"height": _numbers(spec.get("height"), 1), "sign": _numbers(spec.get("sign"), 4)}
	for key: String in ["handset", "cord_from", "lamp"]:
		numbers[key] = _numbers(spec.get(key), 2)
	for key: String in numbers:
		var n: PackedFloat64Array = numbers[key]
		if n.is_empty() or (key == "height" and n[0] <= 0.0):
			push_error("[PhoneBoothLooks] %s 的「%s」欄位 %s 寫錯 (%s)，改用原本的亭子。" % [PATH, id, key, spec.get(key)])
			return ORIGINAL
		match n.size():
			1: result[key] = n[0]
			2: result[key] = Vector2(n[0], n[1])
			_: result[key] = Rect2(n[0], n[1], n[2], n[3])
	return result


## 剛好 count 個數字的清單 (count = 1 時就是一個數字)；不對就回傳空的。
static func _numbers(value: Variant, count: int) -> PackedFloat64Array:
	var list: Array = value if value is Array else [value]
	var result := PackedFloat64Array()
	for item: Variant in list:
		if not (item is float or item is int):
			return PackedFloat64Array()
		result.append(float(item))
	return result if result.size() == count else PackedFloat64Array()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if not parsed is Dictionary:
		push_error("[PhoneBoothLooks] 讀不到或格式錯誤：%s，全部用原本的亭子。" % PATH)
		return
	_data = parsed


## 測試用：清掉快取，下次重新讀檔。
static func reload() -> void:
	_loaded = false
	_data = {}
	_looks.clear()
