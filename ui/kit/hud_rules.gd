class_name HudRules
extends RefCounted
## 畫面資訊的減法規則（NE-510）：哪些元素在什麼時候出現，資料在 data/ui/hud_rules.json。
## 「介面資訊量」設定（精簡／完整）選一組規則；檔案缺或欄位錯時記錄「檔案 位置：原因」並用下面的內建預設，遊戲照常運作。
## 規則的理由與出處見 design/22-living-scenes/HUD_DECLUTTER.md。

const PATH := "res://data/ui/hud_rules.json"
const MINIMAL := "minimal"
const FULL := "full"
## 教過一次的提示記在設定檔的這個區段（跟著玩家，不寫進存檔與故事旗標：提示不是劇情進度，也不能當成「教學完成」）。
const TAUGHT_SECTION := "taught"

## HUD 的版面（NE-512）：corners＝角落儀表（生命左上、武器右下、任務右上）；character＝舊的主角身旁讀數與左下武器欄。
const LAYOUTS := ["corners", "character"]
const DEFAULTS := {
	"default_density": MINIMAL,
	"hud_layout": "corners",
	"densities": {
		MINIMAL: {
			"timer": false, "credits": "on_change", "lives": "on_change", "items": "on_change", "weapons": "on_change",
			"objective": "contextual", "location_revisit": false, "interaction_prompts": 1, "pickup_rows": 2,
			"board_repeat": false, "world_marks_radius": 112.0,
		},
		FULL: {
			"timer": true, "credits": "always", "lives": "always", "items": "always", "weapons": "always",
			"objective": "always", "location_revisit": true, "interaction_prompts": 3, "pickup_rows": 4,
			"board_repeat": true, "world_marks_radius": 0.0,
		},
	},
	"timing": {"on_change_seconds": 3.0, "objective_seconds": 6.0, "idle_reveal_seconds": 3.0, "board_taught_seconds": 2.5, "hint_read_seconds": 0.8},
	"limits": {"max_text_elements": 3, "max_boards_per_chapter": 3},
	"text_priority": {
		"order": ["speech", "key_move", "notice", "interaction", "challenge", "ambient", "object_hint", "board"],
		"beside": {"speech": ["key_move", "notice", "interaction"], "notice": ["interaction"], "ambient": ["key_move", "interaction"]},
		"notice_wait_seconds": 6.0, "challenge_settle_seconds": 0.8, "banner_rows": [112, 48, 72, 96, 136],
	},
}
## 只能是這幾個值的欄位。
const CHOICES := {
	"credits": ["always", "on_change"], "lives": ["always", "on_change"], "items": ["always", "on_change"],
	"weapons": ["always", "on_change"], "objective": ["always", "contextual"],
}

static var _data: Dictionary = {}
## 測試用：-1 照實際交戰判斷，0／1 強制不在／在戰鬥中。
static var combat_override := -1


## 測試用：換一份規則（傳空字典回到檔案）。
static func override(data: Dictionary) -> void:
	_data = _validated(data, str(data.get("_origin", "override"))) if not data.is_empty() else {}


static func density() -> String:
	var raw: Variant = Settings.get_value(Settings.DISPLAY_SECTION, "hud_density", _rules()["default_density"])
	return raw if raw is String and (raw == MINIMAL or raw == FULL) else String(_rules()["default_density"])


## 測試用：強制版面（"corners"／"character"）；空字串照規則檔。只影響之後才建立的 HUD。
static var layout_override := ""


static func corner_layout() -> bool:
	return (layout_override if not layout_override.is_empty() else String(_rules()["hud_layout"])) == "corners"


static func is_minimal() -> bool:
	return density() == MINIMAL


## 目前資訊量下的一個欄位（例如 "credits" → "on_change"）。
static func value(key: String) -> Variant:
	return _rules()["densities"][density()][key]


static func timing(key: String) -> float:
	return float(_rules()["timing"][key])


static func limit(key: String) -> int:
	return int(_rules()["limits"][key])


## 文字種類的先後（0 最先）；種類見 TextTraffic.NAMES。
static func text_rank(kind: String) -> int:
	return (_rules()["text_priority"]["order"] as Array).find(kind)


## 兩種文字可不可以同時在畫面上（登記在任一邊都算）。
static func text_beside(first: String, second: String) -> bool:
	var beside: Dictionary = _rules()["text_priority"]["beside"]
	return (beside.get(first, []) as Array).has(second) or (beside.get(second, []) as Array).has(first)


## text_priority 的其餘欄位（橫幅的等待秒數與可以放的高度）。
static func text_timing(key: String) -> float:
	return float(_rules()["text_priority"][key])


static func banner_rows() -> Array:
	return _rules()["text_priority"]["banner_rows"]


## 某個元素是不是只在數值改變後短暫出現。
static func on_change(key: String) -> bool:
	return value(key) == "on_change"


const RECENT_COMBAT_MS := 4000
static var _recent_combat_until := 0


## 戰鬥中：有敵人正在交戰。非戰鬥資訊（任務、信用點、看板、路人閒聊）這時候不出現。
static func in_combat() -> bool:
	if combat_override >= 0:
		return combat_override == 1
	return Music.engaged_enemies() > 0


## 頭目的名字與血條在畫面上（HUD 寫）：電話亭、交談、擺設說明、拾取紀錄與任務列都等打完再出。
static var boss_fight := false


## HUD 用的戰鬥狀態：交戰中，或剛打中敵人／剛受傷的幾秒內（交戰判定還沒成立時，任務列與操作卡也先讓位）。
static func hud_combat() -> bool:
	if combat_override >= 0:
		return combat_override == 1
	return boss_fight or in_combat() or Time.get_ticks_msec() < _recent_combat_until


## 剛打中敵人或剛受傷：之後幾秒也算交戰（敵人還沒發現主角、或剛被打倒時，engaged_enemies 會是 0）。
static func note_combat() -> void:
	_recent_combat_until = Time.get_ticks_msec() + RECENT_COMBAT_MS


## 同一件事只教一次：這位玩家看過了嗎（完整模式永遠回傳 false）。
static func taught(id: String) -> bool:
	return not bool(value("board_repeat")) and Settings.get_value(TAUGHT_SECTION, id, false) == true


## 忘掉一件教過的事（下次再教）；測試與之後「重新顯示教學」用。
static func forget_taught(id: String) -> void:
	Settings.set_value(TAUGHT_SECTION, id, false)


## 開發工具（res://tools/ 底下的截圖、稽核）不記：工具用的是玩家的設定檔，記下來玩家自己玩時看板就不教了。
static func mark_taught(id: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.current_scene != null and tree.current_scene.scene_file_path.begins_with("res://tools/"):
		return
	if Settings.get_value(TAUGHT_SECTION, id, false) != true:
		Settings.set_value(TAUGHT_SECTION, id, true)


## 只教一次的介面提示的字（data/ui/ui_hints.json，故事線寫）：目前語言，缺語言退回中文；找不到時記錄位置並回傳空字串（不顯示）。
const HINTS_PATH := "res://data/ui/ui_hints.json"
static var _hints: Dictionary = {}


static func hint_text(id: String) -> String:
	if _hints.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HINTS_PATH))
		_hints = (parsed as Dictionary).get("hints", {}) if parsed is Dictionary else {}
		if _hints.is_empty():
			push_error("[HudRules] %s：讀不到或缺少 hints 物件，只教一次的提示都不顯示。" % HINTS_PATH)
			_hints = {"_empty": {}}
	var entry: Variant = _hints.get(id)
	if not entry is Dictionary:
		push_error("[HudRules] %s hints.%s：沒有這個提示。" % [HINTS_PATH, id])
		return ""
	return str((entry as Dictionary).get(Story.language, (entry as Dictionary).get("zh", "")))


static func _rules() -> Dictionary:
	if _data.is_empty():
		var text := FileAccess.get_file_as_string(PATH)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		if not parsed is Dictionary:
			push_error("[HudRules] %s：讀不到或不是 JSON 物件，使用內建預設。" % PATH)
			parsed = {}
		_data = _validated(parsed, PATH)
	return _data


## 以內建預設為底，逐欄檢查型別與可選值；錯的欄位記錄位置並保留預設。
static func _validated(source: Dictionary, origin: String) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	var default_density: Variant = source.get("default_density", out["default_density"])
	if default_density is String and (default_density == MINIMAL or default_density == FULL):
		out["default_density"] = default_density
	else:
		push_error("[HudRules] %s default_density：必須是 minimal 或 full。" % origin)
	for section: String in ["timing", "limits"]:
		var given: Variant = source.get(section, {})
		if not given is Dictionary:
			push_error("[HudRules] %s %s：必須是物件。" % [origin, section])
			continue
		for key: String in out[section]:
			if (given as Dictionary).has(key):
				var v: Variant = given[key]
				if (v is float or v is int) and float(v) >= 0.0:
					out[section][key] = v
				else:
					push_error("[HudRules] %s %s.%s：必須是不小於 0 的數字。" % [origin, section, key])
	var layout: Variant = source.get("hud_layout", out["hud_layout"])
	if layout is String and LAYOUTS.has(layout):
		out["hud_layout"] = layout
	else:
		push_error("[HudRules] %s hud_layout：必須是 corners 或 character。" % origin)
	_validate_priority(source.get("text_priority", {}), out["text_priority"], origin)
	var densities: Variant = source.get("densities", {})
	if not densities is Dictionary:
		push_error("[HudRules] %s densities：必須是物件。" % origin)
		return out
	for mode: String in [MINIMAL, FULL]:
		var given: Variant = (densities as Dictionary).get(mode, {})
		if not given is Dictionary:
			push_error("[HudRules] %s densities.%s：必須是物件。" % [origin, mode])
			continue
		for key: String in out["densities"][mode]:
			if not (given as Dictionary).has(key):
				continue
			var fallback: Variant = out["densities"][mode][key]
			var v: Variant = given[key]
			var ok := typeof(v) == typeof(fallback) or ((v is int or v is float) and (fallback is int or fallback is float))
			if ok and CHOICES.has(key):
				ok = (CHOICES[key] as Array).has(v)
			if ok:
				out["densities"][mode][key] = v
			else:
				push_error("[HudRules] %s densities.%s.%s：值 %s 不合法，使用預設 %s。" % [origin, mode, key, str(v), str(fallback)])
	return out


## 文字的先後：每一種都要列到、不能重複；寫錯的欄位記錄位置並保留預設。
static func _validate_priority(given: Variant, out: Dictionary, origin: String) -> void:
	if not given is Dictionary:
		push_error("[HudRules] %s text_priority：必須是物件。" % origin)
		return
	var kinds: Array = DEFAULTS["text_priority"]["order"]
	var known := func(kind: Variant) -> bool: return kinds.has(kind)
	var number := func(v: Variant) -> bool: return (v is int or v is float) and float(v) >= 0.0
	var order: Variant = given.get("order", out["order"])
	if order is Array and order.size() == kinds.size() and kinds.all(func(kind: String) -> bool: return order.has(kind)):
		out["order"] = order
	else:
		push_error("[HudRules] %s text_priority.order：要剛好列出 %s 各一次。" % [origin, ", ".join(kinds)])
	var beside: Variant = given.get("beside", out["beside"])
	if beside is Dictionary and beside.keys().all(known) and beside.values().all(func(list: Variant) -> bool: return list is Array and list.all(known)):
		out["beside"] = beside
	else:
		push_error("[HudRules] %s text_priority.beside：必須是「種類：[種類]」。" % origin)
	for key: String in ["notice_wait_seconds", "challenge_settle_seconds"]:
		if number.call(given.get(key, out[key])):
			out[key] = given.get(key, out[key])
		else:
			push_error("[HudRules] %s text_priority.%s：必須是不小於 0 的數字。" % [origin, key])
	var rows: Variant = given.get("banner_rows", out["banner_rows"])
	if rows is Array and not rows.is_empty() and rows.all(number):
		out["banner_rows"] = rows
	else:
		push_error("[HudRules] %s text_priority.banner_rows：必須是高度的清單。" % origin)
