class_name MeleeForge
extends RefCounted
## 近戰武器自己的等級與每十級的重鑄（NE-655）。數字在 data/parts/forge.json，這裡把每把武器變成一個
## 「本來就有、可以一直升」的零件（位置 PartData.FORGE），所以買、升、退、存檔全部走 PartLedger 與 PartShop。
## 重鑄＝那一級換用另一組招式；圖、選單大圖、聲音都跟著那一組走。

const DATA := "res://data/parts/forge.json"
const STEP := 10
const MAX_LEVEL := 30


static func id_of(weapon_id: StringName) -> StringName:
	return StringName("forge_" + weapon_id)


static func part_of(weapon: WeaponData) -> PartData:
	return PartCatalog.find(id_of(weapon.id)) if weapon != null else null


static func level_of(weapon: WeaponData) -> int:
	return Progression.parts.level(id_of(weapon.id)) if weapon != null else 0


## 升到這一級是不是重鑄。
static func is_reforge(level: int) -> bool:
	return level > 0 and level % STEP == 0


## 每把寫在資料裡的武器各一個；寫壞的說明是哪一把、略過。
static func parts() -> Array[PartData]:
	var made: Array[PartData] = []
	var data := RigLibrary.load_json(DATA)
	for weapon_id: String in data.get("weapons", {}):
		var part := _build(StringName(weapon_id), data["weapons"][weapon_id], data)
		var problems := PackedStringArray(["not an object with forms and price"]) if part == null else part.validate()
		if problems.is_empty():
			made.append(part)
		else:
			push_error("[MeleeForge] %s/weapons/%s: %s" % [DATA, weapon_id, "; ".join(problems)])
	return made


static func _build(weapon_id: StringName, raw: Variant, data: Dictionary) -> PartData:
	if not raw is Dictionary or not raw.get("forms") is Array or raw["forms"].is_empty() or not _is_price(raw.get("price")) or not _is_price(raw.get("price_step")):
		return null
	var part := PartData.new()
	part.id = id_of(weapon_id)
	part.owner = weapon_id
	part.slot = PartData.FORGE
	part.stock = true
	part.display_name = str(raw.get("name", ""))
	part.localized_names.assign(raw.get("localized_names", {}))
	part.good = str(data.get("good", ""))
	part.localized_goods.assign(data.get("localized_goods", {}))
	part.localized_bads.assign({"en": "", "ja": ""})
	var forms := {}
	for form: Variant in raw["forms"]:
		if not form is Dictionary or not is_reforge(int(form.get("level", 0))) or not _is_price(form.get("price")) or not ResourceLoader.exists("%s/%s.json" % [MeleeData.PROFILE_DIR, form.get("profile")]):
			return null
		forms[int(form["level"])] = form
	var profile := ""
	for i in range(1, int(forms.keys().max()) + 1):
		var level := PartLevelData.new()
		var form: Dictionary = forms.get(i, {})
		profile = str(form.get("profile", profile))
		var price: Vector3i = _price(form["price"]) if not form.is_empty() else _price(raw["price"]) + _price(raw["price_step"]) * (i - 2) / 10 if i > 1 else Vector3i.ZERO
		level.credits = price.x
		level.scrap = price.y
		level.factory = price.z
		level.melee_profile = profile
		level.note = str(form.get("note", data.get("note", "")))
		level.localized_notes.assign(form.get("localized_notes", data.get("localized_notes", {})))
		level.stats = {&"damage": float(data.get("damage_per_level", 0.0)) * (i - 1)}
		part.levels.append(level)
	return part


static func _is_price(raw: Variant) -> bool:
	return raw is Array and raw.size() == 3 and raw.all(func(n: Variant) -> bool: return n is float or n is int)


static func _price(raw: Array) -> Vector3i:
	return Vector3i(int(raw[0]), int(raw[1]), int(raw[2]))
