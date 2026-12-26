class_name PartLevelData
extends Resource
## 零件的一級（NE-643）：寫的是到這一級時的完整樣子，不是加多少。

## 到這一級要付的錢、舊零件、原廠件；第一級就是買價。
@export var credits: int = 0
@export var scrap: int = 0
@export var factory: int = 0
## 這一級看得見的那件事，一句。
@export var note: String = ""
@export var localized_notes: Dictionary[String, String] = {}
## 改哪些數字、給什麼本事（WeaponTuning.STATS、TRAITS 認得的名字）。
@export var stats: Dictionary[StringName, float] = {}
@export var status: HitStatusData
## 槍機才有：按住再放開的那一發。
@export var charged: ChargedShotData
## 開槍的樣子（data/feel/gunfire.json 的 looks）；空的＝不變。
@export var gunfire: StringName = &""
## 近戰武器重鑄後的樣子：換用 data/melee 的哪一組招式（圖、選單大圖也照這個名字）；空的＝不變。
@export var melee_profile: String = ""


func price() -> Vector3i:
	return Vector3i(credits, scrap, factory)


func note_for(language: String) -> String:
	return StoryLocale.optional_text(localized_notes, language, note)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not PartLedger.valid_price(price()):
		errors.append("price outside 0–%d credits / 0–%d materials" % [PartLedger.MAX_CREDITS, PartLedger.MAX_MATERIAL])
	if note.strip_edges().is_empty():
		errors.append("note missing")
	for key in stats:
		if key not in WeaponTuning.STATS and key not in WeaponTuning.TRAITS:
			errors.append("stats/%s unknown, use %s" % [key, WeaponTuning.STATS + WeaponTuning.TRAITS])
		elif not is_finite(stats[key]) or absf(stats[key]) > 1000.0:
			errors.append("stats/%s outside +/-1000" % key)
	if status != null:
		errors.append_array(status.validate())
	if charged != null:
		errors.append_array(charged.validate())
	if gunfire != &"" and not GunFx.look_ids().has(String(gunfire)):
		errors.append("gunfire unknown look: %s" % gunfire)
	return errors
