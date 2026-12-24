class_name Unlocks
extends RefCounted
## 功能照進度一樣一樣開放（NE-636）。整張表在 data/unlocks.json，一個功能一列；程式只問 has()。
## 有沒有拿到只看故事旗標，所以跟著存檔走，不另外存。新增功能只加一列。

const PATH := "res://data/unlocks.json"
## 這一輪怎麼開放。沒有這個旗標的是這張表出現以前的存檔：原本能做的都留著。
const MODE_FLAG := &"unlock_mode"
const MODE_STEPS := "steps"
const MODE_ALL := "all"
## 玩完一次的記號（和看過的過場記在一起，跨存檔）；有了才能選一開始就全部都有。
const FINISHED_ONCE := &"campaign_finished"
const RESTORED_TEXT: Dictionary[String, String] = {"ja": "進行に合わせて「%s」が戻りました。", "en": "%s is back in your bag."}

static var _rows: Dictionary[StringName, Dictionary] = {}
static var _loaded := false


static func has(id: StringName) -> bool:
	var row := row_of(id)
	if row.is_empty():
		push_error("[Unlocks] %s 沒有「%s」這一列，當作已經有了" % [PATH, id])
		return true
	if GameState.has_flag(row["flag"]):
		return true
	match mode():
		MODE_ALL:
			return true
		MODE_STEPS:
			return not row["gated"]
	return not row["always_earned"]


## 這個背包分頁有沒有東西可以看；表裡沒提到的分頁一直都在。
static func has_page(page: StringName) -> bool:
	var listed := false
	for id in rows():
		if rows()[id]["page"] == page:
			if has(id):
				return true
			listed = true
	return not listed


## 這句提示寫到的按鍵是不是都已經有用；教還沒拿到的動作的提示不該出現。
static func knows(template: String) -> bool:
	for id in rows():
		var action: String = rows()[id]["action"]
		if not action.is_empty() and template.contains("{%s}" % action) and not has(id):
			return false
	return true


## 打倒這種敵人會掉哪一列的武器；已經有了或沒有這一列就是空的。
static func drop_of(enemy_id: StringName) -> StringName:
	for id in rows():
		if rows()[id]["dropped_by"] == enemy_id and not has(id):
			return id
	return &""


static func mode() -> String:
	return str(GameState.get_flag(MODE_FLAG, ""))


## 新的一輪從哪裡開始：一樣一樣拿，或一開始就全部都有（連同表上的武器）。
static func begin_run(everything: bool) -> void:
	GameState.set_flag(MODE_FLAG, MODE_ALL if everything else MODE_STEPS, false)
	if not everything:
		return
	for id in rows():
		var weapon := weapon_of(id)
		if weapon != null:
			GameState.keep_weapon(weapon, _primary())


## 拿起武器時呼叫：記下它在表上的那一列。
static func note_weapon(weapon: WeaponData) -> void:
	for id in rows():
		if weapon != null and rows()[id]["weapon"] == weapon.resource_path:
			take(id)


## 拿到表上的一樣東西：寫下它的旗標（已經有了就不動）。
static func take(id: StringName) -> void:
	var flag := flag_of(id)
	if flag != &"" and not GameState.has_flag(flag):
		GameState.set_flag(flag)


static func rows() -> Dictionary[StringName, Dictionary]:
	if not _loaded:
		_loaded = true
		_rows = load_rows(PATH)
	return _rows


## 表上的旗標都要先宣告，劇情結果存檔時才認得；沒宣告的旗標會讓整筆結果存不進去。
static func flag_defaults() -> Dictionary:
	var flags := {String(MODE_FLAG): ""}
	for id in rows():
		flags[String(rows()[id]["flag"])] = false
	return flags


static func row_of(id: StringName) -> Dictionary:
	return rows().get(id, {})


static func flag_of(id: StringName) -> StringName:
	return row_of(id).get("flag", &"")


static func weapon_of(id: StringName) -> WeaponData:
	var path: String = row_of(id).get("weapon", "")
	return null if path.is_empty() else load(path) as WeaponData


## 剛拿到這個旗標時要顯示的提示；沒有就是空字串。
static func hint_for_flag(flag: StringName, language: String) -> String:
	for id in rows():
		var row := rows()[id]
		if row["flag"] == flag and GameState.has_flag(flag):
			return StoryLocale.optional_text(row["translations"], language, row["hint"])
	return ""


## 讀檔時照走過的進度補回表上的東西（就地修改這份存檔資料），回傳要告訴玩家的話。
## 補過就有旗標，所以每一樣只補一次。
static func catch_up(snapshot: Dictionary) -> PackedStringArray:
	var notices := PackedStringArray()
	var flags: Dictionary = snapshot["story"]["flags"]
	for id in rows():
		var row := rows()[id]
		if flags.get(String(row["flag"]), false) or not row["passed"].any(func(flag: String) -> bool: return flags.get(flag, false) == true):
			continue
		flags[String(row["flag"])] = true
		var weapon := weapon_of(id)
		if weapon == null:
			continue
		for owner: Dictionary in [snapshot["runtime"], snapshot["state"]]:
			for key: String in ["loadout", "checkpoint_loadout", "level_start_loadout"]:
				var held: Array = owner[key].get("weapons", []) if owner.get(key) is Dictionary else []
				# 武器欄滿了就不補：補進去會擠掉玩家正在用的一把。
				if not owner.has(key) or held.has(weapon.resource_path) or held.size() >= Loadout.slot_limit():
					continue
				owner[key] = Loadout.snapshot_with(owner[key], weapon, _primary())
				if key == "loadout":
					notices.append(StoryLocale.optional_text(RESTORED_TEXT, Story.language, "已依故事進度補回「%s」。") % weapon.display_name_for(Story.language))
	return notices


static func _primary() -> WeaponData:
	var tuning := load(Loadout.TUNING_PATH) as PlayerTuning
	return tuning.default_weapon if tuning != null else null


## 壞掉的列說明是哪一列、略過；問到不存在的列時 has() 當作已經有，不會把玩家卡住。
static func load_rows(path: String, report := true) -> Dictionary[StringName, Dictionary]:
	var result: Dictionary[StringName, Dictionary] = {}
	var json := JSON.new()
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary or not json.data.get("unlocks") is Array:
		if report:
			push_error("[Unlocks] %s 讀不到 unlocks 清單，全部功能當作已經有了" % path)
		return result
	for i: int in json.data["unlocks"].size():
		var problem := _problem(json.data["unlocks"][i], result)
		if not problem.is_empty():
			if report:
				push_error("[Unlocks] %s 第 %d 列%s，已略過" % [path, i + 1, problem])
			continue
		var raw: Dictionary = json.data["unlocks"][i]
		var translations: Dictionary[String, String] = {}
		translations.assign(raw.get("translations", {}))
		result[StringName(raw["id"])] = {"flag": StringName(raw["flag"]), "gated": raw.get("gated") == true, "always_earned": raw.get("always_earned") == true,
			"passed": raw.get("passed", []), "page": StringName(raw.get("page", "")), "weapon": raw.get("weapon", ""),
			"action": raw.get("action", ""), "dropped_by": StringName(raw.get("dropped_by", "")), "drop_line": StringName(raw.get("drop_line", "")),
			"hint": raw.get("hint", ""), "translations": translations}
	return result


static func _problem(raw: Variant, known: Dictionary) -> String:
	if not raw is Dictionary:
		return "不是物件"
	for key: String in ["id", "flag"]:
		if not raw.get(key) is String or raw[key].is_empty():
			return "缺 %s" % key
	if known.has(StringName(raw["id"])):
		return "的 id 重複：%s" % raw["id"]
	for key: String in ["page", "weapon", "hint", "action", "dropped_by", "drop_line"]:
		if not raw.get(key, "") is String:
			return "（%s）的 %s 要是文字" % [raw["id"], key]
	if not raw.get("passed", []) is Array or not raw.get("translations", {}) is Dictionary:
		return "（%s）的 passed 要是清單、translations 要是物件" % raw["id"]
	if raw.get("weapon", "") != "" and not ResourceLoader.exists(raw["weapon"]):
		return "（%s）找不到武器 %s" % [raw["id"], raw["weapon"]]
	return ""
