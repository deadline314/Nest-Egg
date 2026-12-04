class_name ArtMotion
extends RefCounted
## 一張圖裡哪一塊會動（BG-113）：燈籠、霓虹常常是畫在整張背景裡的，沒有自己的圖層。
## data/environment/art_motion.json 以圖片路徑為鍵，寫出會擺的範圍（sway）與會閃的霓虹（flicker）；過場舞台用到那張圖就自動有，
## 不用改舞台資料。擺設的圖不寫在這裡，用 PropData 的 sway_parts、sway、steam_wisps（同一個來源，關卡與舞台一致）。
## 全部由著色器處理、每張圖一份材質、沒有每影格腳本；「減少動態」時停住。資料寫錯：記錄是哪一張圖、哪一欄，那張圖維持靜止。

const TABLE_PATH := "res://data/environment/art_motion.json"
const MAX_SWAY := 16
const MAX_FLICKER := 8
const MAX_SWAY_PX := 8.0

## 受光（physical）、自發光（整張背景）、加法（自發光層）三種畫法，位移與閃爍完全相同。
enum Draw { LIT, UNSHADED, ADD }

const PART_SHADERS: Dictionary[int, Shader] = {
	Draw.LIT: preload("res://game/level/environment/part_sway.gdshader"),
	Draw.UNSHADED: preload("res://game/level/environment/part_sway_emissive.gdshader"),
	Draw.ADD: preload("res://game/level/environment/part_sway_add.gdshader"),
}

static var _table: Dictionary = {}
static var _loaded := false


## 圖片的動態（sway、flicker 是貼圖 0～1 的範圍，sway_px 是舞台像素）；沒有或資料有錯時是空字典。
static func for_image(path: String) -> Dictionary:
	if not _loaded:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH)) if FileAccess.file_exists(TABLE_PATH) else null
		use_table(raw, TABLE_PATH)
	return _table.get(path, {})


## 換成另一份資料（測試也走這裡）。逐張檢查，有錯的那一張略過。
static func use_table(raw: Variant, source := TABLE_PATH) -> void:
	_loaded = true
	_table = {}
	if not raw is Dictionary:
		push_error("[ArtMotion] %s 讀不到或不是物件，背景圖全部維持靜止" % source)
		return
	for path: String in raw:
		if path.begins_with("_"):
			continue
		var parsed := _parse(raw[path])
		if parsed.has("problem"):
			push_error("[ArtMotion] %s 的「%s」%s，這張圖維持靜止" % [source, path, parsed["problem"]])
		else:
			_table[path] = parsed


static func reload() -> void:
	_loaded = false


## size 是量範圍時的圖片大小，範圍都用那個大小的像素寫：[左, 上, 寬, 高]，上緣是固定的那一端。
static func _parse(entry: Variant) -> Dictionary:
	if not entry is Dictionary or not entry.get("size") is Array or (entry["size"] as Array).size() != 2:
		return {"problem": "缺少 size（圖片的寬與高，兩個數字）"}
	var size := Vector2(float(entry["size"][0]), float(entry["size"][1]))
	if size.x <= 0.0 or size.y <= 0.0:
		return {"problem": "的 size 無效"}
	var result := {"sway_px": float(entry.get("sway_px", 0.0))}
	for field: Array in [["sway", MAX_SWAY], ["flicker", MAX_FLICKER]]:
		var rects := PackedVector4Array()
		var list: Variant = entry.get(field[0], [])
		if not list is Array or (list as Array).size() > int(field[1]):
			return {"problem": "的 %s 要是陣列、最多 %d 塊" % [field[0], field[1]]}
		for rect: Variant in list:
			if not rect is Array or (rect as Array).size() != 4 or not (rect as Array).all(func(v: Variant) -> bool: return v is float or v is int):
				return {"problem": "的 %s 每一塊要是四個數字（左、上、寬、高）：%s" % [field[0], rect]}
			var area := Rect2(float(rect[0]) / size.x, float(rect[1]) / size.y, float(rect[2]) / size.x, float(rect[3]) / size.y)
			if area.size.x <= 0.0 or area.size.y <= 0.0 or not Rect2(Vector2.ZERO, Vector2.ONE).encloses(area):
				return {"problem": "的 %s 有一塊超出圖片：%s" % [field[0], rect]}
			rects.append(Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
		result[field[0]] = rects
	if not (result["sway"] as PackedVector4Array).is_empty() and (result["sway_px"] <= 0.0 or result["sway_px"] > MAX_SWAY_PX):
		return {"problem": "的 sway_px 要在 0～%d 之間" % int(MAX_SWAY_PX)}
	return result


## 這張圖（或它的擺設資料）的材質；沒有動態時是 null。width 是整張圖在舞台上的寬度。
static func stage_material(path: String, prop: PropData, width: float, draw: Draw) -> ShaderMaterial:
	if prop != null:
		if prop.sway > 0.0 and prop.sway_hang:
			return PropNode.sway_material_for(prop.sway, true, draw)
		return PropNode.part_sway_material(prop, draw) if not prop.sway_parts.is_empty() else null
	var motion := for_image(path)
	if motion.is_empty():
		return null
	return parts_material("%s@%.1f" % [path, width], motion["sway"], motion["sway_px"], width, draw, motion["flicker"])


static func parts_material(key: String, parts: PackedVector4Array, amplitude: float, width: float, draw: Draw, flickers := PackedVector4Array()) -> ShaderMaterial:
	var padded := parts.duplicate()
	padded.resize(MAX_SWAY)
	var lights := flickers.duplicate()
	lights.resize(MAX_FLICKER)
	return PropNode.motion_material("%s:parts:%d" % [key, draw], PART_SHADERS[draw],
			{&"parts": padded, &"part_count": parts.size(), &"amplitude": amplitude, &"world_width": width, &"flickers": lights, &"flicker_count": flickers.size()})
