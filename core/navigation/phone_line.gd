class_name PhoneLine
extends RefCounted
## 電話線路 (NE-646)：同一章之內，拿過話筒的電話亭可以互相走到。
## 故事裡她是自己走過去的：電話只是問燈哪條路現在沒有人，雜訊那一秒是走路的時間。
## 不能做得像死後復原：不用復原的光、聲音、收據，也不扣錢、不加復原次數。
## 這裡只回答問題，不改任何狀態：這條線通了沒有、可以去哪裡、現在能不能走、不能走的原因。
## 每一章的線什麼時候通、每座亭子的樣子與「劇情要她留下」的地方都在 data/navigation/phone_booths.json。
## 資料寫錯時記錄是哪一筆並略過；線路不通時亭子照常備份，不影響原本的功能。

const PATH := "res://data/navigation/phone_booths.json"
## 現在走不開的原因。順序是 StoryLocale.LANGUAGES (中、日、英)。
const REASONS := {
	&"scene": ["這段劇情還沒結束，現在走不開。", "まだイベントの途中なので、今は離れられません。", "The scene is still going, so you can't leave yet."],
	&"boss": ["頭目還沒倒下，現在走不開。", "ボスがまだ倒れていないので、今は離れられません。", "The boss is still standing, so you can't leave yet."],
	&"locked": ["這裡的門還鎖著，現在出不去。", "ここの扉はまだ閉まっているので、今は出られません。", "The doors here are still locked, so you can't get out yet."],
	&"chase": ["這段追逐還沒結束，現在走不開。", "まだ追われている途中なので、今は離れられません。", "The chase isn't over, so you can't leave yet."],
	&"fight": ["附近還有敵人在打，現在走不開。", "近くの敵とまだ戦っているので、今は離れられません。", "You're still fighting enemies nearby, so you can't leave yet."],
}
const NO_ROUTE := ["現在還沒有路通到那裡", "今はまだ道がつながっていません", "No open way there yet"]
const SPOT_FORMAT := ["%s・%s", "%s・%s", "%s, %s"]

static var _data: Dictionary = {}
static var _loaded := false


# ---------------------------------------------------------------------------
# 線路
# ---------------------------------------------------------------------------

## 這一章的線通了沒有；沒有列在資料裡的章節沒有線路。
static func is_open(chapter: StringName) -> bool:
	_load()
	var line: Variant = _data["lines"].get(String(chapter))
	if line == null:
		return false
	var flag := StringName(line["open_flag"])
	return flag == &"" or GameState.has_flag(flag)


## 一座亭子的資料 {level, cell, look, spot}；沒有登記回傳空字典。
static func booth(level_path: String, cell: Vector2i) -> Dictionary:
	_load()
	return _data["booths"].get(_key(level_path, cell), {})


static func booths() -> Array:
	_load()
	return _data["booths"].values()


## 這一章資料裡排最前面、現在用得到的電話亭 {level, position, route_open}；沒有就是空字典。
static func first_booth(from: LevelData) -> Dictionary:
	var maps := QuestMapIndex.for_guidance(from.chapter)
	for entry: Dictionary in booths():
		for marker: Dictionary in maps.areas.get(entry["level"], {}).get("markers", []):
			if marker["kind"] == "checkpoint" and marker["cell"] == entry["cell"] and (not marker.has("flag") or GameState.has_flag(StringName(marker["flag"]))):
				return {"level": entry["level"], "position": marker["position"],
					"route_open": maps.has_open_route(from.resource_path, entry["level"], GameState.world_flags)}
	return {}


## 亭子腳底的位置在地圖的哪一格 (和地圖索引的標記同一種算法)。
static func cell_at(position: Vector2, tile: int) -> Vector2i:
	return Vector2i(int(position.x / tile), int(ceilf(position.y / tile)) - 1)


## 這座亭子用哪一種樣子 (PhoneBoothLooks 的 id)；沒有登記就是空字串，用預設的樣子。
static func look_id(level_path: String, cell: Vector2i) -> String:
	return str(booth(level_path, cell).get("look", ""))


## 從這座亭子可以打去的其他亭子：同一章、拿過話筒、有通電。照資料裡的順序。這座自己也要先拿過話筒。
## 每一筆：{level, position, name, route_open}；route_open 為 false 時那裡現在走不過去，選單裡看得到但不能選。
static func destinations(from_level: LevelData, from_position: Vector2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if from_level == null or not from_level.persistent_world or not is_open(from_level.chapter):
		return result
	_load()
	var maps := QuestMapIndex.for_guidance(from_level.chapter)
	var state := QuestMapState.for_run()
	var here := from_level.resource_path
	if not state.used_checkpoint(here, from_position, from_level.tile_size):
		return result  # 第一次拿起這座的話筒：先照原本的方式備份
	for entry: Dictionary in _data["booths"].values():
		var path: String = entry["level"]
		if not maps.areas.has(path):
			continue
		var data: LevelData = maps.areas[path]["data"]
		for marker: Dictionary in maps.areas[path]["markers"]:
			if marker["kind"] != "checkpoint" or marker["cell"] != entry["cell"]:
				continue
			var position: Vector2 = marker["position"]
			if path == here and position.distance_to(from_position) < 1.0:
				continue
			if marker.has("flag") and not GameState.has_flag(StringName(marker["flag"])):
				continue
			if not state.used_checkpoint(path, position, data.tile_size):
				continue
			result.append({"level": path, "position": position, "name": _name(data, entry),
				"route_open": maps.has_open_route(here, path, GameState.world_flags)})
	return result


## 地圖上的地名；同一個地方有兩座亭子時加上在哪一頭。
static func _name(data: LevelData, entry: Dictionary) -> String:
	var place := PlaceNames.place(data, Story.language)
	var spot: Dictionary = entry["spot"]
	return place if spot.is_empty() else _pick(SPOT_FORMAT) % [place, spot[_language()]]


# ---------------------------------------------------------------------------
# 現在能不能走
# ---------------------------------------------------------------------------

## 現在走不開的原因 (REASONS 的鍵，或 &"stay"＝劇情要她留下)；可以走回傳空字串。
static func block_reason(level: Level) -> StringName:
	if level == null or not level.is_inside_tree() or level.channel_result_pending or Story.is_cinematic_active() or GameplayLock.is_locked():
		return &"scene"
	if not _stay_rule(level.data.resource_path).is_empty():
		return &"stay"
	if HudRules.boss_fight or level.is_boss_pending():
		return &"boss"
	if _locked_in(level):
		return &"locked"
	if _chased(level):
		return &"chase"
	return &"fight" if HudRules.hud_combat() else &""


## 原因寫成給玩家看的一句話。
static func reason_text(reason: StringName, level_path: String) -> String:
	if reason == &"stay":
		var rule := _stay_rule(level_path)
		if not rule.is_empty():
			return rule["reason"][_language()]
	return _pick(REASONS.get(reason, REASONS[&"scene"]))


static func no_route_text() -> String:
	return _pick(NO_ROUTE)


static func _stay_rule(level_path: String) -> Dictionary:
	_load()
	for rule: Dictionary in _data["stay"]:
		if rule["level"] == level_path and GameState.has_flag(StringName(rule["after"])) and not GameState.has_flag(StringName(rule["until"])):
			return rule
	return {}


## 鎖著的戰鬥房間，或出入口正被機關關住。
static func _locked_in(level: Level) -> bool:
	for node in level.entities():
		if node is EncounterZone and node.state == &"active" and node.data.lock_combat_area:
			return true
		if node is Portal and node.is_shut():
			return true
	return false


## 正在被追，或正在趕路的橋段裡。
static func _chased(level: Level) -> bool:
	for node in level.entities():
		if node is LightCurtain and node.phase == LightCurtain.Phase.RUNNING:
			return true
	for node in level.get_children():
		if node.has_method(&"holds_player") and node.holds_player():
			return true
	return false


# ---------------------------------------------------------------------------
# 讀檔
# ---------------------------------------------------------------------------

static func _language() -> String:
	return Story.language if StoryLocale.is_supported(Story.language) else StoryLocale.SOURCE_LANGUAGE


static func _pick(copy: Array) -> String:
	return copy[maxi(0, StoryLocale.LANGUAGES.find(Story.language))]


static func _key(level_path: String, cell: Vector2i) -> String:
	return "%s@%d,%d" % [level_path, cell.x, cell.y]


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if not parsed is Dictionary:
		push_error("[PhoneLine] 讀不到或格式錯誤：%s，電話亭只能備份，不能去別的地方。" % PATH)
		parsed = {}
	_data = validated(parsed, PATH)


## 逐筆檢查；寫錯的那一筆記錄位置並略過。
static func validated(source: Dictionary, where: String) -> Dictionary:
	var out := {"lines": {}, "booths": {}, "stay": []}
	var lines: Variant = source.get("lines", {})
	for chapter: Variant in (lines if lines is Dictionary else {}):
		var line: Variant = lines[chapter]
		if line is Dictionary and line.get("open_flag") is String:
			out["lines"][chapter] = line
		else:
			push_error("[PhoneLine] %s lines.%s：要有 open_flag (旗標名，空字串＝一開始就通)，略過。" % [where, chapter])
	var list: Variant = source.get("booths", [])
	for index in (list as Array).size() if list is Array else 0:
		var entry: Variant = list[index]
		var cell: Variant = entry.get("cell") if entry is Dictionary else null
		var spot: Variant = entry.get("spot", {}) if entry is Dictionary else null
		if not (cell is Array and cell.size() == 2 and entry.get("level") is String and entry.get("look") is String
				and spot is Dictionary and (spot.is_empty() or _has_all_languages(spot))):
			push_error("[PhoneLine] %s booths 第 %d 筆：要有 level、cell ([欄, 列])、look；spot 要中日英都寫，略過。" % [where, index])
			continue
		var at := Vector2i(int(cell[0]), int(cell[1]))
		out["booths"][_key(entry["level"], at)] = {"level": entry["level"], "cell": at, "look": entry["look"], "spot": spot}
	var stay: Variant = source.get("stay", [])
	for index in (stay as Array).size() if stay is Array else 0:
		var rule: Variant = stay[index]
		if rule is Dictionary and rule.get("level") is String and rule.get("after") is String and rule.get("until") is String \
				and rule.get("reason") is Dictionary and _has_all_languages(rule["reason"]):
			out["stay"].append(rule)
		else:
			push_error("[PhoneLine] %s stay 第 %d 筆：要有 level、after、until 與中日英三種 reason，略過。" % [where, index])
	return out


static func _has_all_languages(copy: Dictionary) -> bool:
	for language in StoryLocale.LANGUAGES:
		if not copy.get(language) is String or (copy[language] as String).strip_edges().is_empty():
			return false
	return true


## 測試用：清掉快取，下次重新讀檔。
static func reload() -> void:
	_loaded = false
	_data = {}
