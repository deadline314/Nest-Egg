class_name DoorLooks
extends RefCounted
## 出入口門的外觀（BG-84）：每一種門有門框、門板兩張圖（本機生成、和場景擺設同一種畫法），門洞在門框圖裡的位置、
## 門框上狀態燈的位置、開門方式（swing 往裡推開、slide 側滑進牆）、門軸在哪一側與開關門的聲音（sounds）。每個區域用哪一種寫在 areas
## （區域 id 含有那段字就用那一種，由上往下找第一個），沒寫到的用 default。全部在 data/environment/door_looks.json。
## 資料或圖缺了：記錄是哪一種、哪個檔，回傳空字典，門退回舊的簡單畫法，不會讓關卡壞掉。

const PATH := "res://data/environment/door_looks.json"
const MOTIONS := ["swing", "slide"]

static var _data: Dictionary = {}
static var _loaded := false


## 這個區域的門外觀：{frame: Texture2D, leaf: Texture2D, opening: Rect2（門框圖的比例）, lamp: Vector2（比例）, motion, hinge: -1 左／1 右, id}。
static func for_area(area_id: String) -> Dictionary:
	_load()
	var look_id := str(_data.get("default", ""))
	for pair in _data.get("areas", []):
		if pair is Array and pair.size() == 2 and area_id.contains(str(pair[0])):
			look_id = str(pair[1])
			break
	return look(look_id)


static func look(look_id: String) -> Dictionary:
	_load()
	var entry: Variant = (_data.get("looks", {}) as Dictionary).get(look_id)
	if not entry is Dictionary:
		if not look_id.is_empty():
			push_error("[DoorLooks] %s 沒有門的外觀「%s」，改用簡單畫法。" % [PATH, look_id])
		return {}
	var spec := entry as Dictionary
	var frame := _texture(spec, "frame", look_id)
	var leaf := _texture(spec, "leaf", look_id)
	var opening: Array = spec.get("opening", [])
	var lamp: Array = spec.get("lamp", [0.5, 0.05])
	if frame == null or leaf == null or opening.size() != 4 or lamp.size() != 2:
		if frame != null and leaf != null:
			push_error("[DoorLooks] %s 的門「%s」門洞或燈的位置寫錯（opening 要 4 個比例、lamp 要 2 個）。" % [PATH, look_id])
		return {}
	var motion := str(spec.get("motion", "swing"))
	if not MOTIONS.has(motion):
		push_error("[DoorLooks] %s 的門「%s」開門方式「%s」不認得，改用 swing。" % [PATH, look_id, motion])
		motion = "swing"
	return {
		"id": look_id, "frame": frame, "leaf": leaf, "motion": motion,
		"opening": Rect2(float(opening[0]), float(opening[1]), float(opening[2]) - float(opening[0]), float(opening[3]) - float(opening[1])),
		"lamp": Vector2(float(lamp[0]), float(lamp[1])),
		"hinge": -1 if str(spec.get("hinge", "left")) == "left" else 1,
		"sounds": spec.get("sounds", {}) if spec.get("sounds") is Dictionary else {},
	}


## 閘門零件組（shutter、bulkhead）的聲音：{move: 升降, latch: 拉開門閂}，寫在 gate_sounds。
static func gate_sounds(part_id: String) -> Dictionary:
	_load()
	var entry: Variant = (_data.get("gate_sounds", {}) as Dictionary).get(part_id)
	return entry if entry is Dictionary else {}


## 從聲音表取 key 那一聲；沒寫或音效庫裡沒有就記錄並用 fallback，門照樣會響。
static func sound(sounds: Dictionary, key: String, fallback: StringName) -> StringName:
	var id := StringName(str(sounds.get(key, "")))
	if id == &"":
		return fallback
	if not Sfx.has_sound(id):
		push_error("[DoorLooks] %s 的聲音 %s＝%s 不在音效庫，改用 %s。" % [PATH, key, id, fallback])
		return fallback
	return id


## 閘門與門閂門的零件（parts 底下的 shutter、bulkhead）：{零件名: Texture2D}。缺任何一張就記錄並回傳空字典（退回簡單畫法）。
static func part(part_id: String) -> Dictionary:
	_load()
	var entry: Variant = (_data.get("parts", {}) as Dictionary).get(part_id)
	if not entry is Dictionary:
		push_error("[DoorLooks] %s 沒有零件組「%s」，改用簡單畫法。" % [PATH, part_id])
		return {}
	var result := {}
	for key: String in (entry as Dictionary):
		var texture := _texture(entry, key, part_id)
		if texture == null:
			return {}
		result[key] = texture
	return result


## 所有外觀的 id（檢查用）。
static func ids() -> PackedStringArray:
	_load()
	return PackedStringArray((_data.get("looks", {}) as Dictionary).keys())


static func _texture(spec: Dictionary, key: String, look_id: String) -> Texture2D:
	var path := str(spec.get(key, ""))
	var texture: Texture2D = RigLibrary.optional_texture(path) if not path.is_empty() and ResourceLoader.exists(path, "Texture2D") else null
	if texture == null:
		push_error("[DoorLooks] %s 的「%s」找不到 %s 的圖：%s" % [PATH, look_id, key, path])
	return texture


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if not parsed is Dictionary:
		push_error("[DoorLooks] 讀不到或格式錯誤：%s，門用簡單畫法。" % PATH)
		return
	_data = parsed


## 測試用：清掉快取，下次重新讀檔。
static func reload() -> void:
	_loaded = false
	_data = {}
