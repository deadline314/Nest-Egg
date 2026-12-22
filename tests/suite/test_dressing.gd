class_name DressingSuite
extends TestSuite
## 場景擺設的規則（NE-462）：每一件手擺擺設都登記了種類；總檢過的章節裡大小、地方、牆上的東西都對；
## 故意放錯（病床擺進當舖、罐子當成門、沒登記的擺設、招牌放在地上）每一種都要被抓到。

const PAWNSHOP := "res://data/levels/ch1_pawnshop.tres"


func run() -> void:
	var rules := DressingAudit.load_rules()
	check(not rules.is_empty(), "the dressing rules load")
	_test_registry(rules)
	var result := DressingAudit.run(rules)
	print("[Dressing] 檢查 %d 件，問題 %d 件；還沒總檢：%s" % [result["counted"], (result["problems"] as Array).size(), rules.get("pending", [])])
	check((result["problems"] as Array).is_empty(), "every audited area follows the dressing rules: %s" % DressingAudit.format(result["problems"]).replace("\n", " / "))   # 一行印完：CI 的摘要只留失敗那一行，區名和規則要在上面
	_test_controls(rules)
	# 進度：連還沒總檢的章節一起掃，印出來給總檢的人看（不算失敗）。
	var everything := rules.duplicate(true)
	everything["pending"] = []
	var full := DressingAudit.run(everything)
	print("[Dressing] 全部章節 %d 件，問題 %d 件：
%s" % [full["counted"], (full["problems"] as Array).size(), DressingAudit.format(full["problems"])])


## 所有戰役地圖用到的擺設都要登記（包括還沒總檢的章節），每一區都有區域種類。
func _test_registry(rules: Dictionary) -> void:
	var missing := PackedStringArray()
	var areas := PackedStringArray()
	var edition := CampaignEdition.current()
	for file in DirAccess.get_files_at(DressingAudit.LEVEL_DIR):
		var level := load(DressingAudit.LEVEL_DIR + file) as LevelData if file.ends_with(".tres") else null
		if not DressingAudit.is_chapter_area(level, edition):
			continue
		if not (rules["levels"] as Dictionary).has(String(level.id)):
			areas.append(String(level.id))
		for entry: Dictionary in level.load_props():
			if not (rules["props"] as Dictionary).has(str(entry["id"])) and not missing.has(str(entry["id"])):
				missing.append(str(entry["id"]))
	check(missing.is_empty(), "every placed prop has a kind: %s" % missing)
	check(areas.is_empty(), "every campaign area has an area type: %s" % areas)


func _test_controls(rules: Dictionary) -> void:
	var level := load(PAWNSHOP) as LevelData
	var entries := level.load_props()
	check(_codes(DressingAudit.audit_level(level, entries, rules)).is_empty(), "the pawnshop itself passes")
	var bed := entries.duplicate(true)
	bed.append({"id": "nursing_ward__ward_bed", "x": 20})
	check(_codes(DressingAudit.audit_level(level, bed, rules)).has("wrong_place"), "a ward bed in the pawnshop is caught")
	var strange := entries.duplicate(true)
	strange.append({"id": "made_up__thing", "x": 20})
	check(_codes(DressingAudit.audit_level(level, strange, rules)).has("unregistered"), "an unregistered prop is caught")
	var resized := rules.duplicate(true)
	resized["props"]["pawnshop_front__fare_jar"] = "door"
	check(_codes(DressingAudit.audit_level(level, entries, resized)).has("size"), "a jar-sized door is caught")
	var floor_sign := entries.duplicate(true)
	floor_sign.append({"id": "pawnshop_front__pawn_sign", "x": 30})
	check(_codes(DressingAudit.audit_level(level, floor_sign, rules)).has("wall_decor_on_floor"), "a wall sign standing on the floor is caught")


func _codes(problems: Array[Dictionary]) -> PackedStringArray:
	var codes := PackedStringArray()
	for problem in problems:
		codes.append(problem["code"])
	return codes
