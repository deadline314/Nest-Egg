class_name HintSign
extends Node2D
## 教學提示：地圖數字字元（1~9）對應 LevelData.hints 的文字，玩家靠近時在他頭上顯示重點操作說明。
## 只有字，沒有看板：街上沒有理由每隔幾步就立一台寫著驚嘆號的螢幕（NE-622）。

const TEXT_CATALOG := "res://data/levels/ch1_hint_text.json"

## 文字離地多高：在站著的人頭頂上面。
const TEXT_HEIGHT := 66.0

static var _translations: Dictionary = {}
static var _translations_loaded := false

var text := ""

## 同一件事只教一次（NE-510）：文字完整展開累積幾秒就記成教過；教過之後文字不再展開。戰鬥中不展開。
var _prompt: WorldPrompt
var _read := 0.0


func _ready() -> void:
	var prompt := WorldPrompt.new()
	# 教學看板教的是「按哪個鍵」：佔位符畫成按鍵帽，鍵鼠與手把各自顯示目前的綁定。
	prompt.keycaps = true
	# 看板是優先順序最低的「講話」：有人在講話（氣泡）時先等著，輪到它才展開文字（NE-491）。
	prompt.voice = TextTraffic.Voice.BOARD
	prompt.text = localized_text(text, Story.language)
	prompt.radius = 64.0
	prompt.offset = Vector2(0.0, -TEXT_HEIGHT)
	add_child(prompt)
	_prompt = prompt


static func localized_text(source: String, language: String) -> String:
	if source.is_empty() or language == StoryLocale.SOURCE_LANGUAGE or not StoryLocale.is_supported(language):
		return source
	if not _translations_loaded:
		_translations_loaded = true
		var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_CATALOG))
		if catalog is Dictionary:
			_translations = catalog
		else:
			push_warning("[HintSign] %s 無法讀取或格式錯誤，沿用看板原文。" % TEXT_CATALOG)
	var entry: Variant = _translations.get(source)
	if entry == null:
		return source
	if not entry is Dictionary:
		push_warning("[HintSign] %s 的「%s」譯文格式錯誤，沿用看板原文。" % [TEXT_CATALOG, source])
		return source
	var localized: Dictionary = entry.duplicate()
	localized["text"] = source
	var missing := StoryLocale.localize(localized, language)
	if not missing.is_empty():
		push_warning(StoryLocale.report("[HintSign] %s 的「%s」" % [TEXT_CATALOG, source], missing, "缺少看板譯文"))
	return localized["text"]


func _physics_process(delta: float) -> void:
	_update_teaching(delta)


## 看板的教學記號：用原文（不分語言）當作「同一件事」。
func teach_id() -> String:
	return WorldPrompt.teach_id(text)


func _update_teaching(delta: float) -> void:
	if _prompt == null:
		return
	var reading := _prompt.is_showing() and _prompt.display_alpha() >= 0.99
	if reading and not HudRules.taught(teach_id()):
		_read += delta
		if _read >= HudRules.timing("board_taught_seconds"):
			HudRules.mark_taught(teach_id())
	# 正在讀的不中途收掉（戰鬥除外）；教過的下一次不再展開。
	_prompt.enabled = Unlocks.knows(text) and not HudRules.in_combat() and (reading or _prompt.display_alpha() > 0.0 or not HudRules.taught(teach_id()))
