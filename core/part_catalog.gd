class_name PartCatalog
extends RefCounted
## 所有零件（data/parts/<武器 id>/*.tres）。壞掉的檔案說明是哪一個、略過；其他照常。

const DIR := "res://data/parts"

static var _parts: Dictionary[StringName, PartData] = {}
static var _loaded := false


static func all() -> Array[PartData]:
	_ensure()
	return _parts.values()


static func find(id: StringName) -> PartData:
	_ensure()
	return _parts.get(id)


static func for_slot(owner: StringName, slot: StringName) -> Array[PartData]:
	return all().filter(func(part: PartData) -> bool: return part.owner == owner and part.slot == slot)


## 那個位置本來就有的零件；沒有就是 null。
static func stock(owner: StringName, slot: StringName) -> PartData:
	for part in all():
		if part.stock and part.owner == owner and part.slot == slot:
			return part
	return null


## 這把武器有哪些位置已經有零件可換。
static func slots_with_parts(owner: StringName) -> Array[StringName]:
	var slots: Array[StringName] = []
	for part in all():
		if part.owner == owner and part.slot not in slots:
			slots.append(part.slot)
	return slots


static func slots_of(weapon: WeaponData) -> Array[StringName]:
	if weapon == null:
		return []
	return PartData.MELEE_SLOTS if weapon.is_melee() else PartData.GUN_SLOTS


## 每個位置都有零件可換的武器：舊的改裝完全由零件取代。
static func is_complete(owner: StringName) -> bool:
	return [PartData.GUN_SLOTS, PartData.MELEE_SLOTS].any(func(slots: Array) -> bool:
		return slots.all(func(slot: StringName) -> bool: return not for_slot(owner, slot).is_empty()))


## 換成這個零件的舊改裝；沒有就是 null。
static func replacing(owner: StringName, upgrade: StringName) -> PartData:
	for part in all():
		if part.owner == owner and upgrade != &"" and part.replaces_upgrade == upgrade:
			return part
	return null


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var folders := DirAccess.get_directories_at(DIR)
	folders.sort()
	for folder in folders:
		for res in ResourceCatalog.load_dir(DIR.path_join(folder), PartData, "PartCatalog"):
			var part := res as PartData
			if not part.validate().is_empty():
				continue  # ResourceCatalog 已經說明是哪個檔案的哪一格
			if String(part.owner) != folder or _parts.has(part.id):
				push_error("[PartCatalog] %s 的 owner 要和資料夾同名、id 不能重複，已略過" % part.resource_path)
				continue
			_parts[part.id] = part
	for part in MeleeForge.parts():
		_parts[part.id] = part
