extends RefCounted
## 用關卡當背景的過場（data/cutscene/stage_plates.json）：背景照片是照現在的關卡拍的，照片範圍裡的擺設在舞台上和關卡同一個位置。
## 關卡搬了東西或改了光，這裡會失敗：重照背景（stage_plate 情境），再重新產生那一章的故事。

const NEAR := 0.3


static func run(s: TestSuite) -> void:
	var stages := {}
	for file in DirAccess.get_files_at(StageLibrary.DIR):
		if file.ends_with(".json"):
			var definition := StageLibrary.definition(StringName(file.get_basename()))
			for layer: Dictionary in definition.get("layers", []):
				stages.get_or_add(str(layer.get("path", "")), []).append([file.get_basename(), definition, layer])
	for id: String in StagePlates.entries():
		var plate: Dictionary = StagePlates.entries()[id]
		var level := load("res://data/levels/%s.tres" % plate["level"]) as LevelData
		var now := StagePlates.fingerprint(level)
		s.check(plate["source"] == now, "%s changed after its cutscene plate was shot, run the stage_plate scenario again: %s" % [id, now])
		var users: Array = stages.get(plate["path"], [])
		s.check(not users.is_empty(), "%s: some cutscene uses the plate" % id)
		for user: Array in users:
			_check_props(s, "%s in %s" % [id, user[0]], plate, level, user[1]["layers"], user[2])


static func _check_props(s: TestSuite, label: String, plate: Dictionary, level: LevelData, layers: Array, photo: Dictionary) -> void:
	var rect := StageLayers.rect_of(plate["rect"])
	var scale := float(photo["scale"]) * float(photo["source_width"]) / rect.size.x
	var dirs := level.environment.prop_dirs()
	var missing := PackedStringArray()
	var seen := 0
	for entry in level.load_props():
		var prop := PropLibrary.find_in(StringName(entry["id"]), dirs)
		var left := float(entry["x"]) * 16.0 + float(entry.get("dx", 0.0))
		var move := PropReaction.move_of(str(entry.get("react", "")))   # 照的時候已經搬走的擺設（plates 的 flags）
		if not move.is_empty() and plate.get("flags", []).has(String(move["flag"])):
			left += (move["offset"] as Vector2).x
		if not entry.get("ground", false) or left >= rect.end.x or left + prop.size.x <= rect.position.x:
			continue
		seen += 1
		var wanted := float(photo["pos"][0]) + (left - rect.position.x) * scale
		if not layers.any(func(layer: Dictionary) -> bool:
				return layer.get("path", "") == prop.texture and absf(float(layer["pos"][0]) - wanted) <= NEAR):
			missing.append("%s should be at %.1f" % [entry["id"], wanted])
	s.check(seen > 0 and missing.is_empty(), "%s: every prop in the photograph stands where the level has it (%d): %s" % [label, seen, missing])
