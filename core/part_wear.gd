class_name PartWear
extends RefCounted
## 身上某個部位累積挨了多少傷害（NE-604、NE-610）：快壞時說一次，壞掉時說一次，之後不再算。
## 哪個敵人的哪個部位會壞寫在 data/combat/part_breaks.json；沒寫的敵人沒有這個物件，行為照舊。
## 打中哪一根骨頭由受擊外形決定（DamageInfo.bone，NE-599），這裡不另外做判定。

enum Change { NONE, WORN, BROKEN }

const PATH := "res://data/combat/part_breaks.json"

## 這一次讓狀況改變的是哪個部位、打在哪根骨頭上。
var part: StringName = &""
var bone: StringName = &""
## 那個部位壞掉時要演的反應（資料的 reaction，見 PartReaction）；沒寫是空的。
var reaction: Dictionary = {}

var _parts: Array[Dictionary] = []


## 這個敵人會壞的部位；沒有寫就回傳 null。
static func for_enemy(id: StringName, max_health: int) -> PartWear:
	var all: Variant = RigLibrary.load_json(PATH).get("enemies", {})
	var listed: Variant = (all as Dictionary).get(String(id), {}) if all is Dictionary else {}
	if not listed is Dictionary or (listed as Dictionary).is_empty():
		return null
	var wear := PartWear.new()
	for name: String in listed:
		var entry: Variant = listed[name]
		var share := float(entry.get("health", 0.0)) if entry is Dictionary else 0.0
		var bones: Variant = entry.get("bones", []) if entry is Dictionary else []
		if share <= 0.0 or share >= 1.0 or not bones is Array or (bones as Array).is_empty():
			push_error("[PartWear] %s 的 enemies.%s.%s 要有 bones（骨頭名開頭的清單）與 health（0～1，占總生命幾成），這個部位不會壞" % [PATH, id, name])
			continue
		var spec: Variant = entry.get("reaction", {})
		var line: Variant = entry.get("on_weapon", [])
		if not spec is Dictionary or not line is Array or not (line as Array).size() in [0, 5]:
			push_error("[PartWear] %s 的 enemies.%s.%s：reaction 要是物件、on_weapon 要有 5 個數字（x0, y0, x1, y1, 半寬），這個部位不會壞" % [PATH, id, name])
			continue
		wear._parts.append({"through": bool(entry.get("through", false)), "behind": bool(entry.get("behind", false)), "reaction": spec, "on_weapon": PackedFloat32Array(line), "id": StringName(name), "bones": PackedStringArray(bones), "left": maxi(1, roundi(max_health * share)),
				"worn_at": floori(max_health * share * clampf(float(entry.get("worn_at", 0.5)), 0.0, 1.0)), "worn": false})
	return wear if not wear._parts.is_empty() else null


## 打在 hit_bone 上 amount 點；outright＝不管剩多少直接打壞。一次最多說一件事：直接打壞就只說壞掉。
func take(hit_bone: StringName, amount: int, from_behind := false, outright := false) -> Change:
	for entry in _parts:
		if int(entry["left"]) <= 0 or entry["behind"] and not from_behind or not _covers(entry["bones"], hit_bone):
			continue
		entry["left"] = 0 if outright else int(entry["left"]) - amount
		part = entry["id"]
		bone = hit_bone
		reaction = entry["reaction"]
		if int(entry["left"]) <= 0:
			return Change.BROKEN
		if not entry["worn"] and int(entry["left"]) <= int(entry["worn_at"]):
			entry["worn"] = true
			return Change.WORN
		return Change.NONE
	return Change.NONE


## 那個部位早就壞了（離開再回來）：之後不再算，回傳它的反應設定。
func already_broken(id: StringName) -> Dictionary:
	for entry in _parts:
		if entry["id"] == id:
			entry["left"] = 0
			return entry["reaction"]
	return {}


## 被身體擋住、但子彈穿過去也算打中的部位（資料的 through；every＝全部都算）：還沒壞的那些的骨頭名開頭。
func through_bones(every := false) -> PackedStringArray:
	var result := PackedStringArray()
	for entry in _parts:
		if (every or entry["through"]) and int(entry["left"]) > 0:
			result.append_array(entry["bones"])
	return result


## 這根骨頭上有還沒壞的部位。
func covers(hit_bone: StringName) -> bool:
	return _parts.any(func(entry: Dictionary) -> bool: return int(entry["left"]) > 0 and _covers(entry["bones"], hit_bone))


## 畫在武器上的部位（瞄準鏡）。
func on_weapon() -> Array[StringName]:
	var result: Array[StringName] = []
	for entry in _parts:
		if not (entry["on_weapon"] as PackedFloat32Array).is_empty():
			result.append(entry["id"])
	return result


## 那個部位在武器貼圖上的位置 [x0, y0, x1, y1, 半寬]；不在武器上或已經壞了是空的。
func weapon_line(id: StringName) -> PackedFloat32Array:
	for entry in _parts:
		if entry["id"] == id and int(entry["left"]) > 0:
			return entry["on_weapon"]
	return PackedFloat32Array()


static func _covers(bones: PackedStringArray, hit_bone: StringName) -> bool:
	for prefix in bones:
		if String(hit_bone).begins_with(prefix):
			return true
	return false
