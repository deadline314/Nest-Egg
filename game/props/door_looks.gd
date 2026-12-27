class_name DoorLooks
extends RefCounted
## 出入口門的外觀（BG-84）：每一種門有門框、門板兩張圖（本機生成、和場景擺設同一種畫法），門洞在門框圖裡的位置、
## 門框上狀態燈的位置、開門方式（swing 往裡推開、slide 側滑進牆）、門軸在哪一側與開關門的聲音（sounds）。每個區域用哪一種寫在 areas
## （區域 id 含有那段字就用那一種，由上往下找第一個），沒寫到的用 default。全部在 data/environment/door_looks.json。
## 出口長得要像它的名字，兩頭是同一個東西（BG-165）：exits 寫每個出口（「區域.出口」）用哪一種，兩頭寫同一種；兩頭看到的裡面不同時（往下的樓梯、往上的樓梯）各寫一種。
## 窗、電梯、檢修口、樓梯、巷口、梯子也是外觀，多出來的欄位：size 畫多大（世界像素，沒寫就跟出入口一樣大）、lift 離地多高（窗台）、
## inside 門洞裡看得到的畫面、rest 走得過去時平常開幾成、shut_frame 還不能走時換成哪張圖；沒有門板的（梯子、柵門貨梯）只寫 frame。
## 門板畫在整張圖上的（貨梯的柵門、播音室的門、屋頂樓梯間）寫 cut＝true：門板就是 opening 那一塊，從圖上切出來會動；門本身就是場景擺設的，props 寫「擺設: 外觀」。
## handle 把手在門板上的哪裡（比例）、button 按鈕在門框圖上的哪裡（按了才開的電梯）、lit 門洞裡亮著的燈光顏色。
## dark_shut 還不能走時裡面的燈是關的（樓梯間：打開之後才看得到燈）。
## shaft 是維修井（ServiceShaft）：down 地上的機械艙蓋、up 牆上的爬梯，climb 是爬梯到天花板多高。
## 資料或圖缺了：記錄是哪一種、哪個檔，回傳空字典，門退回舊的簡單畫法，不會讓關卡壞掉。

const PATH := "res://data/environment/door_looks.json"
## swing 往裡推開、out 往外推開、slide 側滑、part 兩片往兩邊開。
const MOTIONS := ["swing", "out", "slide", "part"]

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


## 這個出口的外觀：exits 有寫就用，沒寫的跟著區域。
static func for_exit(area_id: String, portal_id: StringName) -> Dictionary:
	_load()
	var found := look(str(exits().get("%s.%s" % [area_id, portal_id], "")))
	return found if not found.is_empty() else for_area(area_id)


## 出口名字和外觀的對照表：{「區域.出口」: 外觀}。
static func exits() -> Dictionary:
	_load()
	return _data["exits"] if _data.get("exits") is Dictionary else {}


static func look(look_id: String) -> Dictionary:
	_load()
	var entry: Variant = (_data.get("looks", {}) as Dictionary).get(look_id)
	if not entry is Dictionary:
		if not look_id.is_empty():
			push_error("[DoorLooks] %s 沒有門的外觀「%s」，改用簡單畫法。" % [PATH, look_id])
		return {}
	var spec := entry as Dictionary
	var frame := _texture(spec, "frame", look_id)
	var leaf := _texture(spec, "leaf", look_id) if spec.has("leaf") else null
	var region := Rect2(Vector2.ZERO, leaf.get_size()) if leaf != null else Rect2()
	var opening: Array = spec.get("opening", [0.0, 0.0, 1.0, 1.0] if not spec.has("leaf") else [])
	if bool(spec.get("cut", false)) and frame != null and opening.size() == 4:
		leaf = frame
		region = Rect2(Vector2(opening[0], opening[1]) * frame.get_size(), Vector2(opening[2] - opening[0], opening[3] - opening[1]) * frame.get_size())
	var size: Array = spec.get("size", [0.0, 0.0])
	var lamp: Array = spec.get("lamp", [0.5, 0.05])
	if frame == null or (leaf == null and spec.has("leaf")) or opening.size() != 4 or lamp.size() != 2 or size.size() != 2:
		if frame != null and (leaf != null or not spec.has("leaf")):
			push_error("[DoorLooks] %s 的門「%s」門洞、燈或大小寫錯（opening 要 4 個比例、lamp 要 2 個、size 要寬和高）。" % [PATH, look_id])
		return {}
	var motion := str(spec.get("motion", "swing"))
	if not MOTIONS.has(motion):
		push_error("[DoorLooks] %s 的門「%s」開門方式「%s」不認得，改用 swing。" % [PATH, look_id, motion])
		motion = "swing"
	return {
		"id": look_id, "frame": frame, "leaf": leaf, "leaf_region": region, "motion": motion,
		"handle": _point(spec, "handle"), "button": _point(spec, "button"), "lit": Color(str(spec.get("lit", ""))) if spec.has("lit") else Color.BLACK,
		"inside": _texture(spec, "inside", look_id) if spec.has("inside") else null,
		"shut_frame": _texture(spec, "shut_frame", look_id) if spec.has("shut_frame") else null,
		"size": Vector2(float(size[0]), float(size[1])), "lift": float(spec.get("lift", 0.0)), "rest": clampf(float(spec.get("rest", 0.0)), 0.0, 1.0),
		"opening": Rect2(float(opening[0]), float(opening[1]), float(opening[2]) - float(opening[0]), float(opening[3]) - float(opening[1])),
		"lamp": Vector2(float(lamp[0]), float(lamp[1])), "has_lamp": spec.has("lamp"),
		"hinge": -1 if str(spec.get("hinge", "left")) == "left" else 1,
		"sounds": spec.get("sounds", {}) if spec.get("sounds") is Dictionary else {},
		"dark_shut": bool(spec.get("dark_shut", false)), "shaft": str(spec.get("shaft", "")), "climb": float(spec.get("climb", 0.0)),
	}


static func _point(spec: Dictionary, key: String) -> Vector2:
	var at: Variant = spec.get(key)
	return Vector2(float(at[0]), float(at[1])) if at is Array and at.size() == 2 else Vector2.INF


## 門就畫在這種場景擺設上時的外觀；不是門回傳空字典。
static func on_prop(prop_id: StringName) -> Dictionary:
	_load()
	var props: Variant = _data.get("props")
	return look(str(props.get(String(prop_id), ""))) if props is Dictionary and props.has(String(prop_id)) else {}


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
