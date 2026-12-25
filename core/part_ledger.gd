class_name PartLedger
extends RefCounted
## 手上有哪些零件、每一級真的付了多少、裝在哪、五個配置（NE-641、NE-643、NE-645）。只管資料，錢與通知在 PartShop。
## 等級就是付過幾筆，不另外存，所以等級和付過的錢不會對不上。存檔格式見 design/29-builds/DATA.md 第 4 節。

const MAX_CREDITS := 99999
const MAX_MATERIAL := 9999
const SETUPS := 5
const MAX_NAME := 24

## 舊零件、原廠件。
var scrap := 0
var factory := 0
## 讀進來時認不得的零件付過的錢與材料：要還給玩家。
var owed := Vector3i.ZERO

var _owned: Dictionary[StringName, Array] = {}  # 零件 id -> 每一級付的 Vector3i
var _fitted: Dictionary[StringName, Dictionary] = {}  # 武器 id -> {位置: 零件 id}
var _setups: Array[Dictionary] = [{}, {}, {}, {}, {}]


static func valid_price(price: Vector3i) -> bool:
	return price.x >= 0 and price.x <= MAX_CREDITS and price.y >= 0 and price.y <= MAX_MATERIAL and price.z >= 0 and price.z <= MAX_MATERIAL


func owns(id: StringName) -> bool:
	return _owned.has(id) or _is_stock(id)


## 槍本來就有的零件不記帳，升了級才寫進存檔。
static func _is_stock(id: StringName) -> bool:
	var part := PartCatalog.find(id)
	return part != null and part.stock


func owned_ids() -> Array[StringName]:
	return _owned.keys()


## 現在幾級；沒有就是 0。
func level(id: StringName) -> int:
	return _owned[id].size() if _owned.has(id) else 1 if _is_stock(id) else 0


## 從 above 級以上總共付了多少（錢、舊零件、原廠件）。
func paid(id: StringName, above := 0) -> Vector3i:
	var total := Vector3i.ZERO
	for i in range(above, _owned.get(id, []).size()):
		total += _owned[id][i]
	return total


## 所有零件身上的錢與材料。
func invested() -> Vector3i:
	var total := Vector3i.ZERO
	for id in _owned:
		total += paid(id)
	return total


## 這個位置裝著哪個零件；空的＝原本的。
func fitted(owner: StringName, slot: StringName) -> StringName:
	var id: StringName = _fitted.get(owner, {}).get(slot, &"")
	var stock := PartCatalog.stock(owner, slot) if id == &"" else null
	return stock.id if stock != null else id


## 這把武器裝著的零件現在這一級的樣子。
func fitted_levels(owner: StringName) -> Array[PartLevelData]:
	var result: Array[PartLevelData] = []
	for slot in PartCatalog.slots_with_parts(owner):
		var id := fitted(owner, slot)
		if id != &"" and (level(id) > 1 or not _is_stock(id)):  # 本來就有的一級就是槍自己的資料
			result.append(PartCatalog.find(id).at_level(level(id)))
	return result


## 第 i 個配置：{"name", "fitted"}；沒存過是空的。
func setup(i: int) -> Dictionary:
	return _setups[i].duplicate(true) if i >= 0 and i < SETUPS else {}


## 現在裝的是不是就是第 i 個配置。
func is_setup_on(i: int) -> bool:
	var saved: Dictionary = setup(i).get("fitted", {})
	return not setup(i).is_empty() and saved.keys().all(func(owner: StringName) -> bool: return _fitted.get(owner, {}) == saved[owner])


## 第 i 個配置裡現在沒有的零件。
func setup_gaps(i: int) -> Array[StringName]:
	var gaps: Array[StringName] = []
	for slots: Dictionary in setup(i).get("fitted", {}).values():
		for id: StringName in slots.values():
			if not owns(id):
				gaps.append(id)
	return gaps


# ---------------------------------------------------------------------------
# 改動：呼叫端已經問過能不能做（PartShop），這裡只改資料
# ---------------------------------------------------------------------------

func add_level(id: StringName, price: Vector3i) -> void:
	if not _owned.has(id):
		_owned[id] = [Vector3i.ZERO] if _is_stock(id) else []
	_owned[id].append(price)


## 只留 keep 級（0＝整個拿掉），回傳退多少。
func drop_levels(id: StringName, keep: int) -> Vector3i:
	var refund := paid(id, keep)
	if keep > 0 and not (keep == 1 and _is_stock(id)):
		_owned[id].resize(mini(keep, level(id)))
		return refund
	_owned.erase(id)
	for owner in _fitted:
		for slot: StringName in _fitted[owner].keys():
			if _fitted[owner][slot] == id:
				_fitted[owner].erase(slot)
	return refund


func fit(owner: StringName, slot: StringName, id: StringName) -> void:
	if not _fitted.has(owner):
		_fitted[owner] = {}
	if id == &"" or _is_stock(id):
		_fitted[owner].erase(slot)
	else:
		_fitted[owner][slot] = id


## 記下現在裝了哪幾個。有零件可換但全部用原本的武器也記，換回來時才會拆掉。
func save_setup(i: int) -> void:
	var now: Dictionary = {}
	for id in _owned:
		now[PartCatalog.find(id).owner] = {}
	for owner in _fitted:
		now[owner] = _fitted[owner].duplicate()
	_setups[i] = {"name": _setups[i].get("name", ""), "fitted": now}


func rename_setup(i: int, text: String) -> void:
	_setups[i]["name"] = text.strip_edges().left(MAX_NAME)


## 換成第 i 個配置；沒有的零件那一格用原本的，配置裡沒提到的武器不動。
func use_setup(i: int) -> void:
	for owner: StringName in _setups[i]["fitted"]:
		_fitted[owner] = {}
		for slot: StringName in _setups[i]["fitted"][owner]:
			if owns(_setups[i]["fitted"][owner][slot]):
				_fitted[owner][slot] = _setups[i]["fitted"][owner][slot]


# ---------------------------------------------------------------------------
# 存檔
# ---------------------------------------------------------------------------

## 沒碰過零件時是空的，存檔就不寫這一格。
func to_dict() -> Dictionary:
	if _owned.is_empty() and scrap == 0 and factory == 0 and _setups.all(func(saved: Dictionary) -> bool: return saved.is_empty()):
		return {}
	var owned: Dictionary = {}
	for id in _owned:
		owned[String(id)] = _owned[id].map(func(price: Vector3i) -> Array: return [price.x, price.y, price.z])
	var setups: Array = []
	for saved in _setups:
		setups.append({} if saved.is_empty() else {"name": saved["name"], "fitted": _plain(saved.get("fitted", {}))})
	return {"scrap": scrap, "factory": factory, "owned": owned, "fitted": _plain(_fitted), "setups": setups}


static func _plain(fitted_parts: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for owner: StringName in fitted_parts:
		result[String(owner)] = {}
		for slot: StringName in fitted_parts[owner]:
			result[String(owner)][String(slot)] = String(fitted_parts[owner][slot])
	return result


## 讀一份存檔。壞掉或認不得的地方記進 issues 並拿掉（付過的加進 owed），其餘照常。
static func parse(raw: Variant, issues: PackedStringArray) -> PartLedger:
	var result := PartLedger.new()
	if not raw is Dictionary:
		issues.append("parts must be an object")
		return result
	for key: Variant in raw:
		if key not in ["scrap", "factory", "owned", "fitted", "setups"]:
			issues.append("parts/%s unknown field" % key)
	result.scrap = _material(raw, "scrap", issues)
	result.factory = _material(raw, "factory", issues)
	var owned: Variant = raw.get("owned", {})
	if not owned is Dictionary:
		issues.append("parts/owned must be an object")
		owned = {}
	for key: Variant in owned:
		result._read_owned(str(key), owned[key], issues)
	result._fitted = _read_fitted(raw.get("fitted", {}), "fitted", issues)
	for owner in result._fitted:
		for slot: StringName in result._fitted[owner].keys():
			if not result.owns(result._fitted[owner][slot]):
				issues.append("parts/fitted/%s/%s is not owned" % [owner, slot])
				result._fitted[owner].erase(slot)
	var setups: Variant = raw.get("setups", [])
	if not setups is Array or setups.size() > SETUPS:
		issues.append("parts/setups must be a list of at most %d" % SETUPS)
		setups = setups.slice(0, SETUPS) if setups is Array else []
	for i: int in setups.size():
		var saved: Variant = setups[i]
		if not saved is Dictionary or not saved.get("name", "") is String or saved.get("name", "").length() > MAX_NAME:
			issues.append("parts/setups/%d invalid" % i)
		elif not saved.is_empty():
			result._setups[i] = {"name": saved.get("name", ""), "fitted": _read_fitted(saved.get("fitted", {}), "setups/%d" % i, issues)}
	return result


func _read_owned(id: String, raw: Variant, issues: PackedStringArray) -> void:
	var part := PartCatalog.find(StringName(id))
	var prices: Array = []
	if raw is Array:
		for entry: Variant in raw:
			if entry is Array and entry.size() == 3 and entry.all(func(n: Variant) -> bool: return StoryTransactionData.integer_in(n, 0, MAX_CREDITS)) \
					and valid_price(Vector3i(int(entry[0]), int(entry[1]), int(entry[2]))):
				prices.append(Vector3i(int(entry[0]), int(entry[1]), int(entry[2])))
			else:
				issues.append("parts/owned/%s has an invalid payment" % id)
	if prices.is_empty():
		issues.append("parts/owned/%s has no payments" % id)
		return
	var keep := part.levels.size() if part != null else 0
	if prices.size() > keep:
		issues.append("parts/owned/%s unknown part or level, paying it back" % id)
		for i in range(keep, prices.size()):
			owed += prices[i]
		prices.resize(keep)
	if keep > 0:
		_owned[StringName(id)] = prices


static func _material(raw: Dictionary, key: String, issues: PackedStringArray) -> int:
	if StoryTransactionData.integer_in(raw.get(key, 0), 0, MAX_MATERIAL):
		return int(raw.get(key, 0))
	issues.append("parts/%s must be 0–%d" % [key, MAX_MATERIAL])
	return int(RunSaveCodec.number(raw.get(key), 0, 0, MAX_MATERIAL))


static func _read_fitted(raw: Variant, where: String, issues: PackedStringArray) -> Dictionary[StringName, Dictionary]:
	var result: Dictionary[StringName, Dictionary] = {}
	if not raw is Dictionary:
		issues.append("parts/%s must be an object" % where)
		return result
	for owner: Variant in raw:
		if not raw[owner] is Dictionary:
			issues.append("parts/%s/%s must be an object" % [where, owner])
			continue
		result[StringName(str(owner))] = {}
		for slot: Variant in raw[owner]:
			var part := PartCatalog.find(StringName(str(raw[owner][slot])))
			if part == null or String(part.owner) != str(owner) or String(part.slot) != str(slot):
				issues.append("parts/%s/%s/%s does not fit there: %s" % [where, owner, slot, raw[owner][slot]])
			else:
				result[part.owner][part.slot] = part.id
	return result


## 整理一份成長進度（就地修改）：認不得的零件退錢，舊改裝換成對應的零件（設計第 9 節）。重複做結果一樣。
static func tidy(progress: Dictionary) -> void:
	var issues := PackedStringArray()
	var ledger := parse(progress.get("parts", {}), issues)
	for issue in issues:
		push_warning("[PartLedger] 存檔的 %s" % issue)
	var credits := int(progress.get("credits", 0)) + ledger.owed.x
	ledger.scrap = mini(MAX_MATERIAL, ledger.scrap + ledger.owed.y)
	ledger.factory = mini(MAX_MATERIAL, ledger.factory + ledger.owed.z)
	var upgrades: Dictionary = progress.get("upgrades", {})
	for weapon: Variant in upgrades.keys():
		if not upgrades[weapon] is Array:
			continue
		var kept: Array = []
		for upgrade: Variant in upgrades[weapon]:
			var part := PartCatalog.replacing(StringName(str(weapon)), StringName(str(upgrade)))
			if part != null and not ledger.owns(part.id):
				ledger.add_level(part.id, Vector3i(part.replaces_price, 0, 0))
				if ledger.fitted(part.owner, part.slot) in [&"", part.id]:
					ledger.fit(part.owner, part.slot, part.id)
				continue
			var old := Progression.find_upgrade(StringName(str(upgrade)))
			var price := part.replaces_price if part != null else old.cost if old != null and PartCatalog.is_complete(StringName(str(weapon))) else -1
			if price < 0 or credits + price > MAX_CREDITS:
				kept.append(upgrade)
			else:
				credits += price
		if kept.is_empty():
			upgrades.erase(weapon)
		else:
			upgrades[weapon] = kept
	if progress.has("credits") or credits > 0:
		progress["credits"] = mini(MAX_CREDITS, credits)
	var saved := ledger.to_dict()
	if saved.is_empty():
		progress.erase("parts")
	else:
		progress["parts"] = saved
