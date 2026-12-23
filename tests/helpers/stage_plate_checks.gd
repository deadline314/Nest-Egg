extends RefCounted
## 用關卡當背景的過場（data/cutscene/stage_plates.json）：背景照片是照現在的關卡拍的，照片範圍裡的擺設在舞台上和關卡同一個位置。
## 舞台換了一張圖的同一件擺設（拆開的餐桌、關著燈的鐵門）在圖層寫 level_prop；那場戲自己擺的寫在照片的 acted。
## 關卡搬了東西或改了光，這裡會失敗：重照背景（stage_plate 情境），再重新產生那一章的故事。

const NEAR := 0.3
## 21:9 的黑邊裡看得到的範圍（螢幕像素，從畫面中心算）。
const SEEN := Vector2(320.0, 180.0 - CutsceneChecker.LETTERBOX_BAR)


static func run(s: TestSuite) -> void:
	var stages := {}
	for file in DirAccess.get_files_at(StageLibrary.DIR):
		if file.ends_with(".json"):
			var definition := StageLibrary.definition(StringName(file.get_basename()))
			for layer: Dictionary in definition.get("layers", []):
				stages.get_or_add(str(layer.get("path", "")), []).append([file.get_basename(), definition, layer])
	_check_cameras(s, stages)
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
		var standing: bool = entry.get("ground", false) or not entry.has("support")   # 站在高一層走道上的沒有 ground，直接寫它站的那一列
		if not standing or left >= rect.end.x or left + prop.size.x <= rect.position.x:
			continue
		if (plate.get("acted", {}) as Dictionary).has(entry["id"]):   # 那場戲自己擺同一樣東西（寫原因）
			continue
		seen += 1
		var wanted := float(photo["pos"][0]) + (left - rect.position.x) * scale
		if not layers.any(func(layer: Dictionary) -> bool:
				return (layer.get("path", "") == prop.texture or layer.get("level_prop", "") == entry["id"]) and absf(_left_of(layer) - wanted) <= NEAR):
			missing.append("%s should be at %.1f" % [entry["id"], wanted])
	s.check(seen > 0 and missing.is_empty(), "%s: every prop in the photograph stands where the level has it (%d): %s" % [label, seen, missing])


## 鏡頭停下來的每一步都還在照片裡面；拍到外面會露出黑邊。
static func _check_cameras(s: TestSuite, stages: Dictionary) -> void:
	var photos := {}
	for plate: Dictionary in StagePlates.entries().values():
		for user: Array in stages.get(plate["path"], []):
			var layer: Dictionary = user[2]
			var width := float(layer["scale"]) * float(layer["source_width"])
			photos[StringName(user[0])] = Rect2(StageLayers.vec2_of(layer["pos"]), Vector2(width, width * float(plate["rect"][3]) / float(plate["rect"][2]))).grow(0.5)
	var outside := PackedStringArray()
	var seen := 0
	var scenes: Dictionary = Story.audit_data()["scenes"]
	for id: String in scenes:
		for state in CutsceneChecker.settled_states(scenes[id]):
			if not photos.has(state["stage"]):
				continue
			seen += 1
			var half: Vector2 = SEEN / float(state["zoom"])
			var photo: Rect2 = photos[state["stage"]]
			if not photo.encloses(Rect2((state["cam"] as Vector2) - half, half * 2.0)):
				outside.append("%s step %d (%s): camera %s zoom %.2f, photograph %s" % [id, state["index"], state["stage"], state["cam"], state["zoom"], photo])
	s.check(seen > 0 and outside.is_empty(), "the camera never leaves the photograph of the level (%d stops):\n%s" % [seen, "\n".join(outside)])


static func _left_of(layer: Dictionary) -> float:
	return float(layer["pos"][0]) - float(layer.get("pivot", [0.0, 0.0])[0]) * float(layer["scale"])
