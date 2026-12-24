class_name ChapterExitGoal
extends RefCounted
## 這一章的主線都做完、下一段主線在另一章的區域時，目標改成「通往那一章的門」：句子沿用那扇門自己的提示，不另外寫一份。
## 沒有這一步的話，第四章和老K談完、第五章掛上電話之後，畫面上會沒有目標也沒有方向。

const ID := "chapter_exit"

## 各章的主線任務 (只留旗標)：第一次問到那一章才讀檔。
static var _mains: Dictionary[String, Array] = {}


static func find(maps: QuestMapIndex, chapter: String, flags: Dictionary) -> Dictionary:
	for path: String in maps.areas:
		var area: Dictionary = maps.areas[path]
		if String((area["data"] as LevelData).chapter) != chapter:
			continue
		for marker: Dictionary in area["markers"]:
			if marker["kind"] != "exit":
				continue
			var portal := (marker["resource"] as PortalData).current(flags)
			if maps.areas.has(portal.target_level) or not QuestMapIndex.portal_is_open(portal, flags):
				continue
			var target := _chapter_of(portal.target_level)
			if target.is_empty() or target == chapter or not _has_open_main(target, flags):
				continue
			return _goal(portal, path, marker["cell"], chapter)
	return {}


static func _goal(portal: PortalData, path: String, cell: Vector2i, chapter: String) -> Dictionary:
	var step := {"complete_flag": "", "location": {"level": path, "cell": [cell.x, cell.y]}, "source": path}
	for language: String in [StoryLocale.SOURCE_LANGUAGE, "ja", "en"]:
		var key := "title" if language == StoryLocale.SOURCE_LANGUAGE else StoryLocale.field_key("title", language)
		step[key] = portal.default_prompt(language).replace("{interact}", "").strip_edges()
	var goal := step.duplicate()
	goal.merge({"id": ID, "kind": "main", "chapter": chapter, "steps": [step]}, true)
	return goal


## 區域檔案的章節：直接看地圖資料，不載入整個關卡。
static func _chapter_of(path: String) -> String:
	var metadata := load(QuestMapIndex.Metadata.PATH) as QuestMapIndex.Metadata if ResourceLoader.exists(QuestMapIndex.Metadata.PATH) else null
	var data: LevelData = metadata.levels.get(path) if metadata != null else null
	if data == null and ResourceLoader.exists(path):
		data = load(path) as LevelData
	return String(data.chapter) if data != null else ""


static func _has_open_main(chapter: String, flags: Dictionary) -> bool:
	if not _mains.has(chapter):
		_mains[chapter] = _read_mains(chapter)
	return _mains[chapter].any(func(quest: Dictionary) -> bool:
		return QuestCatalog.all_flags(quest["visible_flags"], flags) and QuestCatalog.all_flags(quest["requires_flags"], flags) \
				and not QuestCatalog.flag_set(flags, quest["complete_flag"]))


static func _read_mains(chapter: String) -> Array:
	for path: String in Story.CHAPTER_PATHS:
		if path.get_file().get_basename() != chapter:
			continue
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not source is Dictionary or not source.get("quests") is Array:
			push_warning("[ChapterExitGoal] %s 讀不到任務，章末不顯示往下一章的方向。" % path)
			return []
		var rows: Array = []
		for quest: Variant in source["quests"]:
			if quest is Dictionary and quest.get("kind", "main") == "main":
				rows.append({"visible_flags": quest.get("visible_flags", []), "requires_flags": quest.get("requires_flags", []),
						"complete_flag": str(quest.get("complete_flag", ""))})
		return rows
	return []
