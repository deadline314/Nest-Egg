class_name StagePlates
extends RefCounted
## 從關卡照出來的過場背景（NE-568，data/cutscene/stage_plates.json）：過場和關卡是同一個地方時，背景就是那一區本身。
## 照相在 tools/scenarios/stage_plate_scenario.gd；這裡只有清單與「關卡改過了、要重照」的指紋。

const DATA_PATH := "res://data/cutscene/stage_plates.json"


static func entries() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary or not (parsed as Dictionary).get("plates") is Dictionary:
		push_error("[StagePlates] 無法讀取 %s（需要 plates 字典）" % DATA_PATH)
		return {}
	return parsed["plates"]


## 決定那一區長相的資料：地形、擺設、燈具、立面主題、光影、色彩腳本。人物和出入口改了不算。
static func fingerprint(level: LevelData) -> String:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(level.layout_path))
	var solid := RegEx.create_from_string("[^#=]")
	var ground: Array = []
	for segment: Array in layout["segments"]:
		ground.append(segment.map(func(row: String) -> String: return solid.sub(row, ".", true)))
	var parts := PackedStringArray([JSON.stringify(ground), JSON.stringify(layout.get("props", [])),
			JSON.stringify(layout.get("lamp_fixtures", {})),
			FileAccess.get_file_as_string(level.environment.resource_path).replace("\r", ""), str(ColorScript.entry_for(level.id))])
	for zone in level.lighting_zones:
		parts.append("%d %s" % [zone.start_tile, FileAccess.get_file_as_string(zone.profile.resource_path).replace("\r", "")])
	return "\n".join(parts).sha256_text().left(16)
