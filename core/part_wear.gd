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
		wear._parts.append({"id": StringName(name), "bones": PackedStringArray(bones), "left": maxi(1, roundi(max_health * share)),
				"worn_at": floori(max_health * share * clampf(float(entry.get("worn_at", 0.5)), 0.0, 1.0)), "worn": false})
	return wear if not wear._parts.is_empty() else null


## 打在 hit_bone 上 amount 點。一次最多說一件事：直接打壞就只說壞掉。
func take(hit_bone: StringName, amount: int) -> Change:
	for entry in _parts:
		if int(entry["left"]) <= 0 or not _covers(entry["bones"], hit_bone):
			continue
		entry["left"] = int(entry["left"]) - amount
		part = entry["id"]
		bone = hit_bone
		if int(entry["left"]) <= 0:
			return Change.BROKEN
		if not entry["worn"] and int(entry["left"]) <= int(entry["worn_at"]):
			entry["worn"] = true
			return Change.WORN
		return Change.NONE
	return Change.NONE


static func _covers(bones: PackedStringArray, hit_bone: StringName) -> bool:
	for prefix in bones:
		if String(hit_bone).begins_with(prefix):
			return true
	return false
