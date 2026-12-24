class_name VictoryScreen
extends Control
## 結算畫面：章節名、評價項目一項一項跳出來，最後是敗北圖鑑進度與下一章預告。

signal replay_requested
signal menu_requested

const TITLE_MAX_WIDTH := 420.0
const REVEAL_INTERVAL := 0.22
const VALUE_X := 210.0
const COPY := {
	"results": ["結算", "結果", "Results"],
	"completed": ["任務完成", "任務完了", "Mission complete"],
	"difficulty": ["難度　%s", "難易度　%s", "Difficulty: %s"],
	"edition_end": ["故事目前只做到這裡，進度已經存好了。", "物語は今のところここまでです。進行状況は保存しました。", "That's all of the story for now. Your progress is saved."],
	"replay": ["再玩一次", "もう一度遊ぶ", "Play again"],
	"replay_hint": ["用相同的難度重新開始。", "同じ難易度で最初から遊びます。", "Start over on the same difficulty."],
	"menu": ["回主選單", "メインメニューに戻る", "Main menu"],
	"menu_hint": ["換難度或看圖鑑", "難易度を変えたり、図鑑を見たりできます。", "Change the difficulty or look at the codex."],
	"time": ["通關時間", "クリア時間", "Clear time"],
	"returns": ["復原次數", "復元した回数", "Restorations"],
	"kills": ["擊破數", "倒した数", "Enemies beaten"],
	"finishers": ["終結技", "とどめ", "Finishers"],
	"credits": ["信用點", "クレジット", "Credits"],
	"codex": ["死法圖鑑", "死に方図鑑", "Death codex"],
	"collection": ["背景收集", "集めた話", "Story found"],
}

## 剛通關的章節（Main 指定），用來取章節名與下一章預告。
var chapter: StringName = &"chapter_01"

var _rows: Array[Control] = []
var _skip_requested := false
var _buttons: Array[Button] = []


static func _text(key: String) -> String:
	var index := maxi(0, StoryLocale.LANGUAGES.find(Story.language))
	return COPY[key][index]


func _ready() -> void:
	# 蓋住遊戲的畫面：疊在遊戲上的演出（地點標示）看到它就藏起來（UiLayers.gameplay_covered）。
	add_to_group(UiLayers.COVER_GROUP)
	UiKit.fill_parent(self)
	if not get_parent() is Control:
		UiKit.fit_to_viewport(self)
	theme = UiKit.theme()
	UiKit.set_cursor_visible(true)
	Music.show_victory()
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.color(&"panel").darkened(0.5), 0.95)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	UiFx.dress(self, shade, true)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UiPanel.new(_text("results"))
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)

	var info := Story.chapter_info(chapter)
	# 標題與難度同一列，留出空間給章末的下一步與收錄說明（720p 也放得下按鈕）。
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override(&"separation", 16)
	var title := UiKit.screen_title(str(info.get("end_title", _text("completed"))))
	if PixelText.width(title.text, UiKit.SCREEN_TITLE_SIZE) > TITLE_MAX_WIDTH:
		PixelText.bind(title, 24)  # 英文章名長，小一級才放得進一列
	heading.add_child(title)
	var difficulty := UiKit.label(_text("difficulty") % GameState.difficulty.display_name_for(Story.language), UiKit.FS_BODY, UiStyle.color(&"muted"))
	difficulty.size_flags_vertical = Control.SIZE_SHRINK_END
	heading.add_child(difficulty)
	panel.body.add_child(heading)
	panel.body.add_child(UiDivider.new())

	# 評價兩欄排列：放大文字時整張結算仍在畫面內，按鈕不會被擠出畫面。
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override(&"h_separation", 16)
	panel.body.add_child(stats)
	for entry in _stat_entries():
		var row := _stat_row(entry["label"], str(entry["value"]), entry.get("color", UiStyle.color(&"ink")))
		stats.add_child(row)
		_rows.append(row)
	var teaser := str(info.get("teaser", ""))
	# 累積版本的最後一章交代收錄範圍與保存結果；長預告依欄寬換行。
	if CampaignEdition.current().is_last_chapter(chapter):
		var separator := " " if Story.language == "en" else "　"
		teaser = (teaser + separator if not teaser.is_empty() else "") + _text("edition_end")
	if teaser != "":
		panel.body.add_child(UiDivider.new())
		var teaser_label := UiKit.label(teaser, UiKit.FS_BODY, UiStyle.color(&"accent"))
		teaser_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel.body.add_child(teaser_label)
		_rows.append(teaser_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 8)
	panel.body.add_child(buttons)
	var replay := UiKit.button(_text("replay"), replay_requested.emit, _text("replay_hint"))
	replay.custom_minimum_size = Vector2(160, 0)
	var menu := UiKit.button(_text("menu"), menu_requested.emit, _text("menu_hint"))
	menu.custom_minimum_size = Vector2(140, 0)
	buttons.add_child(replay)
	buttons.add_child(menu)
	_buttons = [replay, menu]
	for b in _buttons:
		b.disabled = true
	replay.grab_focus.call_deferred()
	# 鍵盤與手把移動焦點時，在底部顯示同一句說明。
	FocusHintBar.attach(self, FocusHintBar.Placement.INLINE, buttons)
	panel.body.add_child(KeyLegend.choices(true))
	_run_reveal.call_deferred()


func _stat_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = [
		{"label": _text("time"), "value": UiKit.format_time(GameState.run_time)},
		{"label": _text("returns"), "value": GameState.deaths, "color": UiStyle.color(&"danger") if GameState.deaths > 0 else UiStyle.color(&"ink")},
		{"label": _text("kills"), "value": GameState.kills},
		{"label": _text("finishers"), "value": GameState.finishers},
		{"label": _text("credits"), "value": "¥ %d" % Progression.credits, "color": UiStyle.color(&"accent")},
		{"label": _text("codex"), "value": "%d / %d" % [DefeatCodex.unlocked_count(), DefeatCodex.total_count()]},
	]
	var collection := StoryItems.overall_collection()
	if collection.y > 0:
		entries.insert(5, {"label": _text("collection"), "value": "%d / %d" % [collection.x, collection.y]})
	return entries


func _stat_row(label_text: String, value_text: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	var name_label := UiKit.label(label_text, UiKit.FS_BODY, UiStyle.color(&"muted"))
	name_label.custom_minimum_size = Vector2(90, 0)
	row.add_child(name_label)
	row.add_child(UiKit.label(value_text, UiKit.FS_BODY, color))
	return row


## 項目一項一項跳出，結束後才開放按鈕（避免連點直接跳過）。按確認鍵或射擊鍵可以立刻全部顯示。
func _run_reveal() -> void:
	await UiMotion.reveal_sequence(_rows, REVEAL_INTERVAL,
			func(_n: Control) -> void: UiCue.fire(&"ui_cursor"),
			func() -> bool: return _skip_requested)
	for b in _buttons:
		if is_instance_valid(b):
			b.disabled = false
	if is_instance_valid(_buttons[0]):
		_buttons[0].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not _skip_requested and (event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"shoot")):
		_skip_requested = true
		get_viewport().set_input_as_handled()
