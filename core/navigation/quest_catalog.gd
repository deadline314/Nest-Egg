class_name QuestCatalog
extends RefCounted
## 唯讀任務檢視；來源是故事產生器輸出的 quests，絕不自行建立完成旗標。

var quests: Array[Dictionary] = []
var issues := PackedStringArray()
static var _translation_reports: Dictionary[String, bool] = {}


func load_story_sources(paths: Array[String] = Story.CHAPTER_PATHS, chapter := &"", quest_id := "", maps: QuestMapIndex = null) -> void:
	quests.clear()
	issues.clear()
	var layouts: Dictionary[String, LevelLayout] = {}
	if maps != null:
		for level_path: String in maps.areas:
			layouts[level_path] = maps.areas[level_path]["layout"]
	for path in paths:
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
			issues.append("%s: 無法讀取故事資料。" % path)
			continue
		if chapter == &"" or _source_chapter(json.data) == chapter:
			_read_source(json.data, path, layouts, quest_id)


func read_source(source: Dictionary, path: String) -> void:
	_read_source(source, path, {})


static func _source_chapter(source: Dictionary) -> String:
	var metadata: Variant = source.get("chapter")
	return str(metadata.get("id", source.get("for_chapter", "")) if metadata is Dictionary else source.get("for_chapter", ""))


func _read_source(source: Dictionary, path: String, layouts: Dictionary[String, LevelLayout], quest_id := "") -> void:
	var raw: Variant = source.get("quests", [])
	if not raw is Array:
		issues.append("%s.quests: 必須是陣列。" % path)
		return
	for i in raw.size():
		if not quest_id.is_empty() and (not raw[i] is Dictionary or raw[i].get("id") != quest_id):
			continue
		var at := "%s.quests[%d]" % [path, i]
		if not raw[i] is Dictionary:
			issues.append("%s: 必須是物件。" % at)
			continue
		var quest: Dictionary = raw[i].duplicate(true)
		var valid := true
		for key in ["id", "title", "background", "complete_flag"]:
			if not quest.get(key) is String or str(quest.get(key, "")).is_empty():
				issues.append("%s.%s: 必須是非空文字。" % [at, key])
				valid = false
		if not quest.get("reward", "") is String:  # 沒有實際拿到錢或物品就留空，畫面不顯示這一段
			issues.append("%s.reward: 必須是文字。" % at)
			valid = false
		if quest.get("title") is String and quest["title"].length() > 16:
			issues.append("%s.title: 標題超過一行的 16 字預算。" % at)
			valid = false
		if not quest.get("kind", "main") in ["main", "side"]:
			issues.append("%s.kind: 必須是 main 或 side。" % at)
			valid = false
		for key in ["requires_flags", "visible_flags"]:
			if not quest.get(key, []) is Array or not (quest.get(key, []) as Array).all(func(f: Variant) -> bool: return f is String and not f.is_empty()):
				issues.append("%s.%s: 必須是旗標名稱陣列。" % [at, key])
				valid = false
		if quest.get("requires_flags", []) is Array and not quest.get("requires_flags", []).is_empty():
			for key in ["blocked_reason", "suggestion"]:
				if not quest.get(key) is String or str(quest.get(key, "")).is_empty():
					issues.append("%s.%s: 缺少阻塞說明。" % [at, key])
					valid = false
		if not quest.get("completion_requires_steps", false) is bool:
			issues.append("%s.completion_requires_steps: 必須是布林值。" % at)
			valid = false
		var steps: Variant = quest.get("steps")
		if not steps is Array or steps.is_empty():
			issues.append("%s.steps: 必須有至少一個步驟。" % at)
			valid = false
		else:
			for j in steps.size():
				var step: Variant = steps[j]
				if not step is Dictionary or not step.get("title") is String or str(step.get("title", "")).is_empty() or not step.get("complete_flag") is String or str(step.get("complete_flag", "")).is_empty():
					issues.append("%s.steps[%d]: 缺少目標或完成旗標。" % [at, j])
					valid = false
				elif step["title"].length() > 28:
					issues.append("%s.steps[%d].title: 目標超過一行的 28 字預算。" % [at, j])
					valid = false
				elif not _valid_location(step.get("location"), layouts):
					issues.append("%s.steps[%d].location: 找不到真實區域或有效格座標。" % [at, j])
					valid = false
		if quests.any(func(q: Dictionary) -> bool: return q.get("id") == quest.get("id")):
			issues.append("%s.id: 任務編號重複。" % at)
			valid = false
		if valid:
			quest["chapter"] = _source_chapter(source)
			quest["kind"] = quest.get("kind", "main")
			quest["source"] = at
			for j in quest["steps"].size():
				quest["steps"][j]["source"] = "%s.steps[%d]" % [at, j]
			quests.append(quest)


## Resolve only display text through the existing story fallback policy. Canonical
## quest dictionaries stay unchanged, so flags, routing and length validation use
## their authored values even when the translated title is longer.
static func display_text(record: Dictionary, field: String) -> String:
	var source := str(record.get(field, ""))
	if Story.language == StoryLocale.SOURCE_LANGUAGE:
		return source
	var carrier := {"text": source}
	for language in ["ja", "en"]:
		var translated: Variant = record.get(StoryLocale.field_key(field, language))
		if translated is String:
			carrier[language] = translated
	var missing := StoryLocale.localize(carrier, Story.language)
	if not missing.is_empty():
		var where := str(record.get("source", "quest/unknown")) + "/" + field
		var key := where + ":" + Story.language + ":" + str(missing)
		if not _translation_reports.has(key):
			_translation_reports[key] = true
			push_warning("[QuestCatalog] " + StoryLocale.report(where, missing, "沒有%s譯文" % Story.language))
	return str(carrier["text"])


static func valid_location(raw: Variant) -> bool:
	return _valid_location(raw, {})


static func _valid_location(raw: Variant, layouts: Dictionary[String, LevelLayout]) -> bool:
	if not raw is Dictionary or not raw.get("level") is String or not raw.get("cell") is Array:
		return false
	var cell: Array = raw["cell"]
	if cell.size() != 2 or not cell.all(func(n: Variant) -> bool: return (n is int or n is float) and is_finite(float(n)) and float(n) == floorf(float(n))):
		return false
	var path: String = raw["level"]
	if not layouts.has(path):
		var data := load(path) as LevelData if ResourceLoader.exists(path) else null
		layouts[path] = LevelBuilder.parse(data) if data != null else null
	var layout: LevelLayout = layouts[path]
	return layout != null and cell[0] >= 0 and cell[1] >= 0 and cell[0] < layout.width and cell[1] < layout.height and layout.cell(int(cell[0]), int(cell[1])) != "#"


func find(id: String) -> Dictionary:
	for quest in quests:
		if quest["id"] == id:
			return quest
	return {}


## 故事接受純量旗標；String 沒有 bool 建構子，使用語言的條件判定。
static func flag_set(flags: Dictionary, name: String) -> bool:
	return true if flags.get(name, false) else false


static func all_flags(names: Array, flags: Dictionary) -> bool:
	return names.all(func(flag: Variant) -> bool: return flag_set(flags, str(flag)))


static func status(quest: Dictionary, flags: Dictionary) -> String:
	if flag_set(flags, str(quest["complete_flag"])) and (not quest.get("completion_requires_steps", false) or current_step(quest, flags).is_empty()):
		return "completed"
	return "active" if all_flags(quest.get("requires_flags", []), flags) else "blocked"


func list_for(chapter: String, kind: String, completed: bool, flags: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest in quests:
		if quest["chapter"] != chapter or (kind != "all" and quest["kind"] != kind):
			continue
		if not all_flags(quest.get("visible_flags", []), flags):
			continue
		if (status(quest, flags) == "completed") == completed:
			result.append(quest)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["kind"] == "main" and b["kind"] != "main")
	return result


static func current_step(quest: Dictionary, flags: Dictionary) -> Dictionary:
	for step: Dictionary in quest.get("steps", []):
		if not flag_set(flags, str(step["complete_flag"])):
			return step
	return {}


## 交付檢查：定義與生產者由 Session 3 提供；沒有資料時回報缺口，不把模擬當成功。
## chapter 不為空時只檢查該章的任務；同一任務重複用到的旗標只報一次。
func validate_flags(known: Array, reachable: Array, chapter := "") -> PackedStringArray:
	var problems := PackedStringArray()
	for quest in quests:
		if not chapter.is_empty() and quest["chapter"] != chapter:
			continue
		var names: Array = [quest["complete_flag"]]
		names.append_array(quest.get("requires_flags", []))
		names.append_array(quest.get("visible_flags", []))
		for step: Dictionary in quest["steps"]:
			names.append(step["complete_flag"])
		var seen: Dictionary = {}
		for name in names:
			if seen.has(name):
				continue
			seen[name] = true
			if not known.has(name) or not reachable.has(name):
				problems.append("%s: 旗標 %s 未定義或不可達。" % [quest["source"], name])
	return problems
