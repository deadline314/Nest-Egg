class_name DressingAudit
extends RefCounted
## 場景擺設的規則檢查（NE-462）：地圖手擺的每一件擺設要
##   1. 在 data/environment/dressing_rules.json 登記種類（unregistered）；
##   2. 高度落在那個種類相對主角身高 H 的範圍內（size：門 1.15–1.45H、桌 0.38–0.8H…，容許 tolerance）；
##   3. 屬於這個地方：擺設資料夾前綴決定類別（當舖、住家、工業、醫療…），區域種類只允許某些類別，
##      跨類的要在 also 寫理由（wrong_place）；
##   4. 牆上的東西（wall_decor）掛在牆上、天花板或別的擺設上，不放在地上（wall_decor_on_floor）；
##   5. 擺設要在這一區主題的擺設資料夾裡找得到（prop_missing），否則遊戲裡默默不畫。
## 「落在支撐面上」由 SceneAudit／ScenerySupport 檢查（prop_floating、prop_wall_missing…），這裡不重複。
## 還沒總檢的章節列在 rules 的 pending，不檢查；總檢完一章就刪一章。規則與出處見 design/22-living-scenes/SET_DRESSING.md。

const RULES_PATH := "res://data/environment/dressing_rules.json"
const LEVEL_DIR := "res://data/levels/"
const WALL_SUPPORTS := ["wall", "ceiling", "prop", "hang_prop"]


static func load_rules() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH)) if FileAccess.file_exists(RULES_PATH) else null
	if not parsed is Dictionary:
		push_error("[DressingAudit] %s 讀不到或格式錯誤" % RULES_PATH)
		return {}
	return parsed


## 掃戰役收錄、不在 pending 的關卡；回傳 {problems: [{code, where, message}], counted: 檢查了幾件}。
static func run(rules: Dictionary = {}) -> Dictionary:
	if rules.is_empty():
		rules = load_rules()
	var problems: Array[Dictionary] = []
	var counted := 0
	var edition := CampaignEdition.current()
	var pending: Array = rules.get("pending", [])
	for file in DirAccess.get_files_at(LEVEL_DIR):
		if not file.ends_with(".tres"):
			continue
		var level := load(LEVEL_DIR + file) as LevelData
		if not is_chapter_area(level, edition) or pending.has(String(level.id).get_slice("_", 0)):
			continue
		var entries := level.load_props()
		counted += entries.size()
		problems.append_array(audit_level(level, entries, rules))
	return {"problems": problems, "counted": counted}


## 章節裡的區域（chN_…）：舊的示範關卡 level_01／02 新遊戲到不了，不算。
static func is_chapter_area(level: LevelData, edition: CampaignEdition) -> bool:
	if level == null or not edition.includes_level(level):
		return false
	var prefix := String(level.id).get_slice("_", 0)
	return prefix.begins_with("ch") and prefix.trim_prefix("ch").is_valid_int()


## 檢查一區的擺設（entries 是地圖 JSON 的 props；測試可以餵改過的清單做反例）。
static func audit_level(level: LevelData, entries: Array, rules: Dictionary) -> Array[Dictionary]:
	var problems: Array[Dictionary] = []
	var area_type := str((rules.get("levels", {}) as Dictionary).get(String(level.id), ""))
	if area_type.is_empty():
		problems.append(_problem("unregistered_area", String(level.id), "這一區沒有在 levels 登記區域種類。"))
		return problems
	var allowed: Array = (rules.get("area_types", {}) as Dictionary).get(area_type, [])
	var also: Dictionary = (rules.get("also", {}) as Dictionary).get(area_type, {})
	var kinds: Dictionary = rules.get("kinds", {})
	var props: Dictionary = rules.get("props", {})
	var families: Dictionary = rules.get("families", {})
	var height := float(rules.get("actor_height", 58.0))
	var tolerance := float(rules.get("tolerance", 0.04))
	var dirs := level.environment.prop_dirs() if level.environment != null else PackedStringArray([PropLibrary.DEFAULT_DIR])
	for entry: Dictionary in entries:
		var id := str(entry.get("id", ""))
		var where := "%s 第 %s 欄的 %s（%s）" % [level.id, entry.get("x", "?"), id, level.layout_path]
		var kind := str(props.get(id, ""))
		if kind.is_empty() or not kinds.has(kind):
			problems.append(_problem("unregistered", where, "擺設沒有登記種類（dressing_rules.json 的 props）。"))
			continue
		var family := str(families.get(id.get_slice("__", 0) if id.contains("__") else id, ""))
		if not allowed.has(family) and not also.has(id):
			problems.append(_problem("wrong_place", where, "%s 類的擺設不屬於「%s」這種地方；不是放錯就在 also 寫理由。" % [family, area_type]))
		var prop := PropLibrary.find_in(StringName(id), dirs)
		if prop == null:
			# 這一區的主題沒有那個擺設的資料夾：遊戲裡會默默略過不畫（NE-462 踩過：工具板放了卻沒出現）。
			problems.append(_problem("prop_missing", where, "這一區的主題（EnvironmentTheme 的擺設資料夾）找不到這件擺設，遊戲裡不會出現。"))
			continue
		var span: Variant = (kinds[kind] as Dictionary).get("h")
		if prop != null and span is Array:
			var ratio := prop.size.y / height
			if ratio < float(span[0]) - tolerance or ratio > float(span[1]) + tolerance:
				problems.append(_problem("size", where, "%s 高 %.2fH（%.0f 像素），%s 應在 %.2f–%.2fH。" % [prop.display_name, ratio, prop.size.y, kind, span[0], span[1]]))
		if kind == "wall_decor" and not WALL_SUPPORTS.has(str(entry.get("support", "ground"))):
			problems.append(_problem("wall_decor_on_floor", where, "牆上的東西放在地上；support 要是牆、天花板或別的擺設。"))
	return problems


static func _problem(code: String, where: String, message: String) -> Dictionary:
	return {"code": code, "where": where, "message": message}


static func format(problems: Array) -> String:
	var lines := PackedStringArray()
	for problem: Dictionary in problems:
		lines.append("[%s] %s：%s" % [problem["code"], problem["where"], problem["message"]])
	return "\n".join(lines)
