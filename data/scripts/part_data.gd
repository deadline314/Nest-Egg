class_name PartData
extends Resource
## 一個零件（NE-641）。加零件只在 data/parts/<武器 id>/ 加檔案；格式見 design/29-builds/DATA.md。

enum Rarity { USED, FACTORY, MILITARY, UNIQUE }
const MAX_LEVELS: Array[int] = [2, 3, 4, 5]
const GUN_SLOTS: Array[StringName] = [&"muzzle", &"action", &"magazine", &"stock"]
const MELEE_SLOTS: Array[StringName] = [&"blade", &"core", &"grip"]
## 近戰武器自己的等級（MeleeForge）；不是能換的零件，沒有代價。
const FORGE := &"forge"
const SCHOOLS: Array[StringName] = [&"", &"burn", &"shock", &"dismantle", &"brawl", &"dark", &"credit"]

@export var id: StringName = &""
## 裝在哪把武器上（武器 id）。
@export var owner: StringName = &""
@export var slot: StringName = &""
@export var order: int = 0
@export var display_name: String = ""
@export var localized_names: Dictionary[String, String] = {}
## 好處、代價各一句。好處就是一招的槍機不寫 good，用那一招自己的說明（special_for）。
@export var good: String = ""
@export var localized_goods: Dictionary[String, String] = {}
@export var bad: String = ""
@export var localized_bads: Dictionary[String, String] = {}
@export var school: StringName = &""
@export var rarity: Rarity = Rarity.USED
## 槍本來就有的：不用買，那個位置空著就是它。
@export var stock: bool = false
## 店裡買得到；孤品只能撿到。
@export var sold: bool = true
@export var levels: Array[PartLevelData] = []
## 是哪個零件的改良版；拿到時舊的收走、投資全退。
@export var improves: StringName = &""

@export_group("Old saves")
## 舊存檔的哪一項改裝換成它、當初付多少。
@export var replaces_upgrade: StringName = &""
@export var replaces_price: int = 0


func display_name_for(language: String) -> String:
	return StoryLocale.optional_text(localized_names, language, display_name)


func good_for(language: String) -> String:
	return StoryLocale.optional_text(localized_goods, language, good)


## 這個零件給的那一招；槍本來就有的槍機是槍自己的招。沒有就是空的。
func special_for(language: String, weapon: WeaponData) -> String:
	var move := at_level(1).charged
	if move == null and stock and slot == &"action" and weapon != null:
		move = WeaponTuning.base_of(weapon).charged
	return "" if move == null else move.special_for(language)


func bad_for(language: String) -> String:
	return StoryLocale.optional_text(localized_bads, language, bad)


## 第幾級（從 1 算）的樣子；超出範圍就取最接近的一級。
func at_level(level: int) -> PartLevelData:
	return levels[clampi(level, 1, levels.size()) - 1]


func _brings_move() -> bool:
	return stock or not levels.is_empty() and levels[0] != null and levels[0].charged != null


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"" or owner == &"":
		errors.append("id/owner missing")
	if slot not in GUN_SLOTS and slot not in MELEE_SLOTS and slot != FORGE:
		errors.append("slot unknown: %s" % slot)
	if school not in SCHOOLS:
		errors.append("school unknown: %s" % school)
	for field: String in ["display_name", "good", "bad"].slice(0, 2 if slot == FORGE else 3):
		if str(get(field)).strip_edges().is_empty() and not (field == "good" and slot == &"action" and _brings_move()):
			errors.append(field + " missing")
	if rarity < Rarity.USED or rarity > Rarity.UNIQUE:
		errors.append("rarity unknown")
	elif levels.is_empty() or levels.size() > (MeleeForge.MAX_LEVEL if slot == FORGE else MAX_LEVELS[rarity]):
		errors.append("levels must be 1–%d for this rarity" % (MeleeForge.MAX_LEVEL if slot == FORGE else MAX_LEVELS[rarity]))
	for i in levels.size():
		if levels[i] == null:
			errors.append("levels/%d missing" % (i + 1))
			continue
		for problem in levels[i].validate():
			errors.append("levels/%d/%s" % [i + 1, problem])
	if replaces_price < 0 or replaces_price > PartLedger.MAX_CREDITS:
		errors.append("replaces_price outside 0–%d" % PartLedger.MAX_CREDITS)
	return errors
