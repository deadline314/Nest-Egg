class_name PauseMenu
extends CanvasLayer
## 暫停選單：暫停鍵開關。顯示操作說明，避免玩家忘記按鍵。

signal retry_requested
signal menu_requested
## 確認略過目前這一段（序章）；只有區域資料提供略過出口時才會出現。
signal skip_requested

## 長按略過按鈕多久直接略過（秒）；短按改開確認畫面（XAG107：長按要有單次確認的替代方式）。
const SKIP_HOLD := 1.0
const COPY := {
	"title": ["暫停", "ポーズ", "Paused"],
	"progress": ["目前進度", "現在の進行状況", "Run progress"],
	"controls": ["操作", "操作", "Controls"],
	"select": ["選擇", "決定", "Select"],
	"back": ["返回", "戻る", "Back"],
	"resume": ["繼續", "再開", "Resume"],
	"resume_hint": ["", "", ""],
	"quests": ["任務", "クエスト", "Quests"],
	"quests_hint": ["查看任務步驟並釘選目標。", "手順を確認して目標を追跡します。", "Review steps and track a quest."],
	"quests_keyboard": ["查看任務並釘選目標；快捷鍵 {quests}。", "{quests} でクエストを開けます。", "Open quests with {quests}."],
	"map": ["地圖", "地図", "Map"],
	"map_hint": ["查看目前區域與世界地圖。", "エリアと全体の地図を確認します。", "View the area and world maps."],
	"map_keyboard": ["查看區域與世界地圖；快捷鍵 {map}。", "{map} で地図を開けます。", "Open the map with {map}."],
	"settings": ["設定", "設定", "Settings"],
	"settings_hint": ["音量、按鍵、顯示", "音量、操作、表示を調整します。", "Adjust sound, controls and display."],
	"codex": ["圖鑑", "図鑑", "Codex"],
	"codex_hint": ["查看敗北紀錄，重看本輪看過的故事", "敗北記録や今回見た物語を確認します。", "Review defeats and replay seen stories."],
	"retry": ["從檢查點重來", "復帰地点から再開", "Retry checkpoint"],
	"retry_hint": ["保留檢查點保存的武器。", "セーブ時の武器を引き継ぎます。", "Keep the weapons saved there."],
	"restart": ["重新開始區域", "エリアの最初から再開", "Restart area"],
	"restart_hint": ["尚未啟用檢查點。", "チェックポイントがありません。", "No checkpoint yet."],
	"menu": ["回主選單", "メインメニューに戻る", "Main menu"],
	"menu_hint": ["返回主選單；會嘗試保存進度", "進行状況の保存を試みてメニューに戻ります。", "Return to the menu and try to save progress."],
	"time": ["遊玩時間　%s", "プレイ時間　%s", "Play time  %s"],
	"deaths": ["回溯次數　%d", "リトライ　%d", "Retries  %d"],
	"credits": ["信用點　　%d", "クレジット　%d", "Credits  %d"],
	"skip_hint": ["短按確認，長按直接略過。", "短く押すと確認、長押しでスキップ。", "Press to review, hold to skip."],
	"keep": ["繼續練習", "練習を続ける", "Keep practicing"],
	"keep_hint": ["返回暫停選單。", "ポーズ画面に戻ります。", "Return to the pause menu."],
	"skip_confirm": ["確認%s", "%s", "%s"],
	"skip_confirm_hint": ["略過這一段。", "この区間をスキップします。", "Skip this section."],
}

static var _navigation_warmed := false

## 死亡或過關畫面出現時由關卡關閉，避免同時開兩個選單。
var allowed := true

## 目前章節（Level 建立時指定），暫停畫面右側顯示章節名。
var chapter: StringName = &"chapter_01"
## 略過按鈕的文字（例如「略過序章」）；空白＝這個區域不能略過。
var skip_label := ""
## 確認畫面上的一句說明：略過後去哪裡、保留什麼。
var skip_note := ""
var skip_label_i18n: Dictionary[String, String] = {}
var skip_note_i18n: Dictionary[String, String] = {}

var _root: Control
var _menu_panel: UiPanel
var _info_panel: UiPanel
var _locale := ""
var _locale_index := 0
var _actions: Dictionary[String, Button] = {}
var _controls_heading: Label
var _menu_hints: FocusHintBar
var _resume_button: Button
var _controls_label: Label
## 章節與地點一行；時間、回溯、信用點排成兩欄（NE-512：標籤淡、數值粗的大數字，兩者底部對齊）。
var _place_label: Label
var _status_grid: GridContainer
## 操作說明排成按鍵帽＋動詞的格子；_controls_label 保留純文字（測試與朗讀用），不顯示。
var _controls_grid: GridContainer
var _wipe: UiWipe
var _chrome: _PageChrome
var _navigation: QuestMapScreen
var _settings: SettingsScreen
var _codex: CodexScreen
var _quest_button: Button
var _map_button: Button
var _skip_confirm: UiPanel
var _skip_note_label: Label
var _skip_keep: Button
var _skip_action: Button
var _skip_hints: FocusHintBar
var _skip_button: Button
var _skip_held := -1.0
var _skip_hold_done := false


func _ready() -> void:
	layer = UiLayers.PAUSE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = UiKit.full_rect_root(self)
	_set_display_language()
	var shade := SceneBackdrop.new()
	# Keep the pause modal's existing click barrier over the frozen world.
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(shade)

	# 整頁版面（NE-512，UI_SYSTEM.md）：左邊導覽欄（外文小標＋粗的大標題＋編號列），右邊內容頁（實色標題帶）、上方刻字、下方按鍵列。
	_chrome = _PageChrome.new()
	_root.add_child(_chrome)
	var menu := UiPanel.new(_text("title"), UiStyle.color(&"accent"), "", UiPanel.LOOK_NAV)
	menu.position = Vector2(28, 36)
	menu.custom_minimum_size = Vector2(196, 0)
	_root.add_child(menu)
	_menu_panel = menu
	_resume_button = _add_action("resume", close)
	menu.body.add_child(_resume_button)
	_quest_button = _add_action("quests", _open_navigation.bind("quests"))
	_map_button = _add_action("map", _open_navigation.bind("region"))
	menu.body.add_child(_quest_button)
	menu.body.add_child(_map_button)
	menu.body.add_child(_add_action("settings", _open_settings))
	menu.body.add_child(_add_action("codex", _open_codex))
	if not skip_label.is_empty():
		menu.body.add_theme_constant_override(&"separation", 5)
		_skip_button = UiKit.button(_skip_text(), _on_skip_pressed, _text("skip_hint"))
		_skip_button.button_down.connect(_on_skip_down)
		_skip_button.button_up.connect(_reset_skip_hold)
		_skip_button.focus_exited.connect(_reset_skip_hold)
		menu.body.add_child(_skip_button)
	menu.body.add_child(_add_action("retry", _on_retry))
	menu.body.add_child(_add_action("menu", _on_menu))
	var index := 0
	for child in menu.body.get_children():
		if child is UiButton:
			index += 1
			(child as UiButton).make_nav(index)

	var info := UiPanel.new(_text("progress"), UiStyle.color(&"objective"), "", UiPanel.LOOK_PAGE)
	info.position = Vector2(248, 44)
	info.custom_minimum_size = Vector2(364, 0)
	_root.add_child(info)
	_info_panel = info
	_place_label = UiKit.label("", UiKit.FS_BODY, UiStyle.color(&"ink"))
	info.body.add_child(_place_label)
	_status_grid = GridContainer.new()
	_status_grid.columns = 2
	_status_grid.add_theme_constant_override(&"h_separation", 16)
	_status_grid.add_theme_constant_override(&"v_separation", 2)
	info.body.add_child(_status_grid)
	_controls_heading = UiKit.styled(_text("controls"), &"heading", UiStyle.color(&"accent"))
	_controls_heading.add_theme_font_override(&"font", UiStyle.heavy_font())
	info.body.add_child(_controls_heading)
	_controls_grid = GridContainer.new()
	_controls_grid.columns = 2
	_controls_grid.add_theme_constant_override(&"h_separation", 18)
	_controls_grid.add_theme_constant_override(&"v_separation", 3)
	info.body.add_child(_controls_grid)
	_controls_label = UiKit.label("", UiKit.FS_BODY, Palette.UI_MUTED)
	_controls_label.visible = false
	info.body.add_child(_controls_label)
	_root.add_child(_KeyBar.new([[&"ui_accept", _text("select")], [&"ui_cancel", _text("back")]]))
	_wipe = UiWipe.new()
	_root.add_child(_wipe)
	# 鍵盤與手把移動焦點時，在底部顯示同一句說明。
	_menu_hints = FocusHintBar.attach(_root, FocusHintBar.Placement.BELOW, menu)
	_root.visible = false
	InputBindings.bindings_changed.connect(_on_bindings_changed)
	_on_bindings_changed()
	# Warm the actual first journal layout during level loading, then release it.
	if not _navigation_warmed:
		_open_navigation("quests")
		if is_instance_valid(_navigation):
			_refresh_info()
			_warm_text(_root)
			_navigation.free()
			_navigation = null
			_navigation_warmed = true


## Hidden layout alone does not rasterize the viewport-sized glyphs used on first display.
## This unparented canvas never reaches the screen; the Font owns its bounded startup cache.
func _warm_text(root: Control) -> void:
	var viewport := root.get_viewport()
	var oversampling := 1.0
	if viewport.is_using_oversampling():
		oversampling = viewport.oversampling_override if viewport.oversampling_override > 0.0 else viewport.get_final_transform().get_scale().x
	var canvas := RenderingServer.canvas_item_create()
	if not canvas.is_valid():
		push_warning("[PauseMenu] Cannot prepare journal glyphs: temporary canvas unavailable.")
		return
	for node in root.find_children("*", "Control", true, false):
		var text := ""
		if node is Label:
			text = node.text
		elif node is Button:
			text = node.text
		if text.is_empty():
			continue
		var control := node as Control
		var font := control.get_theme_font(&"font")
		var size := control.get_theme_font_size(&"font_size")
		if font == null or size <= 0:
			push_warning("[PauseMenu] Cannot prepare glyphs for %s: missing font or invalid size." % control.get_path())
			continue
		var line := text.replace("\n", " ")
		font.draw_string(canvas, Vector2.ZERO, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE,
			TextServer.JUSTIFICATION_WORD_BOUND | TextServer.JUSTIFICATION_KASHIDA, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, oversampling)
		if control.has_theme_constant(&"outline_size") and control.get_theme_constant(&"outline_size") > 0 \
				and control.has_theme_color(&"font_outline_color") and control.get_theme_color(&"font_outline_color").a > 0.0:
			font.draw_string_outline(canvas, Vector2.ZERO, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				control.get_theme_constant(&"outline_size"), Color.WHITE, TextServer.JUSTIFICATION_WORD_BOUND | TextServer.JUSTIFICATION_KASHIDA,
				TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, oversampling)
	RenderingServer.free_rid(canvas)


func _text(key: String) -> String:
	return COPY[key][_locale_index]


## 說明句裡的 {按鍵} 換成目前裝置的按鍵名。
func _hint(key: String) -> String:
	return InputBindings.format(_text(key + "_hint"))


func _set_display_language() -> void:
	_locale = Story.language
	_locale_index = 1 if _locale == "ja" else 2 if _locale == "en" else 0


func _add_action(key: String, callback: Callable) -> Button:
	var button := UiKit.button(_text(key), callback, _hint(key))
	_actions[key] = button
	return button


func _refresh_language() -> void:
	if _locale == Story.language:
		return
	_set_display_language()
	_menu_panel.set_title(_text("title"))
	_info_panel.set_title(_text("progress"))
	_controls_heading.text = _text("controls")
	for key: String in _actions:
		var button: Button = _actions[key]
		button.text = _text(key)
		button.tooltip_text = _hint(key)
	if is_instance_valid(_skip_button):
		_skip_button.text = _skip_text()
		_skip_button.tooltip_text = _text("skip_hint")
	_refresh_skip_copy()
	_on_bindings_changed()
	_refresh_retry_copy()
	_menu_hints.refresh_visible_hint()


func _refresh_retry_copy() -> void:
	var key := "retry" if GameState.has_checkpoint else "restart"
	var button := _actions["retry"]
	button.text = _text(key)
	button.tooltip_text = _text(key + "_hint")


func _on_bindings_changed() -> void:
	_resume_button.tooltip_text = _hint("resume")
	_quest_button.tooltip_text = _text("quests_hint") if InputBindings.using_gamepad else InputBindings.format(_text("quests_keyboard"))
	_map_button.tooltip_text = _text("map_hint") if InputBindings.using_gamepad else InputBindings.format(_text("map_keyboard"))
	if _root.visible:
		_refresh_info()


func _unhandled_input(event: InputEvent) -> void:
	# 設定畫面開啟時由它自己處理輸入（Esc 會先關閉設定）。
	if is_instance_valid(_navigation) or is_instance_valid(_settings) or is_instance_valid(_codex) or not GameplayLock.menu_allowed() or Story.is_cinematic_active():
		return
	if is_instance_valid(_skip_confirm):
		if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
			_cancel_skip()
		get_viewport().set_input_as_handled()
		return
	if allowed and (event.is_action_pressed(&"quests") or event.is_action_pressed(&"map")) and (not get_tree().paused or _root.visible):
		if not _root.visible:
			open()
		_open_navigation("quests" if event.is_action_pressed(&"quests") else "region")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"pause") or (_root.visible and event.is_action_pressed(&"ui_cancel")):
		if _root.visible:
			close()
		elif allowed:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	if not GameplayLock.menu_allowed():
		return
	_refresh_language()
	_refresh_retry_copy()
	Fx.reset_time()
	# 經過 GameplayLock：重要通訊凍結時開關選單，世界仍維持凍結到讀完。
	GameplayLock.set_base_paused(true)
	UiKit.set_cursor_visible(true)
	_root.visible = true
	UiCue.fire(&"ui_panel_open", self)
	_refresh_info()
	_resume_button.grab_focus()
	UiMotion.stagger_in([_menu_panel, _info_panel], 0.08, 16.0)
	_wipe.play([_menu_panel, _info_panel] as Array[Control], 0.06)
	_chrome.replay()


func close() -> void:
	_reset_skip_hold()
	if is_instance_valid(_skip_confirm):
		_skip_confirm.queue_free()
		_skip_confirm = null
		_menu_panel.visible = true
		_info_panel.visible = true
	if is_instance_valid(_navigation):
		_navigation.queue_free()
		_navigation = null
	if is_instance_valid(_settings):
		_settings.close()
	if is_instance_valid(_codex):
		_codex.queue_free()
		_codex = null
	if _root.visible:
		UiCue.fire(&"ui_panel_close", self)
	_root.visible = false
	InputBindings.clear_held_inputs()
	GameplayLock.set_base_paused(false)
	UiKit.set_cursor_visible(false)


## 章節、時間、死亡次數、信用點與操作說明。
func _refresh_info() -> void:
	var info := Story.chapter_info(chapter)
	# 章節名與目前地點：章節名不疊在遊戲畫面上，只在這類整理內容的地方出現。
	var place := PlaceNames.level_data(GameState.current_level_path)
	var lines: Array[String] = [
		PlaceNames.progress_line(place, Story.language, str(info.get("title", ""))),
		_text("time") % UiKit.format_time(GameState.run_time),
		_text("deaths") % GameState.deaths,
		_text("credits") % Progression.credits,
	]
	_place_label.text = lines[0]
	_rebuild_status(lines.slice(1))
	_controls_label.text = _controls_text()
	_rebuild_controls_grid()


## 進度欄的全部文字（章節與地點、各列標籤與數值）；測試與朗讀用。
func status_text() -> String:
	var parts := PackedStringArray([_place_label.text])
	for child in _status_grid.get_children():
		if child is Label and not (child as Label).is_queued_for_deletion():
			parts.append((child as Label).text)
	return " ".join(parts)


## 「標籤　數值」拆成兩格：標籤小而淡、數值是粗的大數字，底部對齊。
func _rebuild_status(lines: Array[String]) -> void:
	for child in _status_grid.get_children():
		_status_grid.remove_child(child)
		child.queue_free()
	var splitter := RegEx.create_from_string("^(.*?)[\\s\u3000]+(\\S+)$")
	for line in lines:
		var found := splitter.search(line)
		var name := UiKit.label(found.get_string(1) if found != null else line, UiKit.FS_BODY, UiStyle.color(&"muted"))
		name.size_flags_vertical = Control.SIZE_SHRINK_END
		name.custom_minimum_size.x = 0
		var value := UiKit.label(found.get_string(2) if found != null else "", UiKit.role_size(&"heading") + 2, UiStyle.color(&"ink"))
		value.add_theme_font_override(&"font", UiStyle.heavy_font(true))
		value.custom_minimum_size.x = 0
		_status_grid.add_child(name)
		_status_grid.add_child(value)


## 操作說明的格子：每一格是按鍵帽＋動詞，按鍵名稱跟著目前裝置。
func _rebuild_controls_grid() -> void:
	for child in _controls_grid.get_children():
		_controls_grid.remove_child(child)
		child.queue_free()
	for item in Hud.controls_hint().split("\u3000", false):
		var cut := item.rfind(" ")
		var verb := item.substr(0, cut) if cut > 0 else item
		var key := item.substr(cut + 1) if cut > 0 else ""
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		row.add_child(_keycap(key))
		row.add_child(UiKit.label(verb, UiKit.FS_CAPTION, UiStyle.color(&"muted")))
		_controls_grid.add_child(row)


## 和世界提示同樣的按鍵帽（Keycap 的色彩與切角）。
static func _keycap(label: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var box := ChamferBox.make(UiStyle.keycap_color("fill"), UiStyle.keycap_color("edge"), int(UiStyle.value("keycap", "cut")))
	box.corners = ChamferBox.Corner.BR
	box.margins(4, 0, 4, 0)
	cap.add_theme_stylebox_override(&"panel", box)
	cap.add_child(UiKit.label(label, UiKit.FS_CAPTION, UiStyle.color(&"ink")))
	return cap


## 操作提示排成兩欄，項目變多時暫停選單也不會撐滿畫面。
func _controls_text() -> String:
	var items := Hud.controls_hint().split("　", false)
	var lines := PackedStringArray()
	var spacing := "      " if _locale == "en" else "　　　"
	for i in range(0, items.size(), 2):
		var pair := items[i]
		if i + 1 < items.size():
			pair += spacing + items[i + 1]
		lines.append(pair)
	return "\n".join(lines)


func _open_settings() -> void:
	_settings = SettingsScreen.new()
	_settings.closed.connect(_on_settings_closed)
	UiOverlay.open(_root, _settings)


func _on_settings_closed() -> void:
	_settings = null
	if _root.visible:
		_refresh_info()


func _open_codex() -> void:
	_codex = CodexScreen.new()
	_codex.tree_exited.connect(func() -> void: _codex = null)
	UiOverlay.open(_root, _codex)


## 略過前先確認：預設焦點在「繼續練習」，取消就回到原本的選單，完全不改進度。
func _ask_skip() -> void:
	if is_instance_valid(_skip_confirm):
		return
	var panel := UiPanel.new(_skip_text(), Palette.NEON_YELLOW)
	panel.position = Vector2(250, 48)
	panel.custom_minimum_size = Vector2(354, 0)
	_skip_note_label = UiKit.label("", UiKit.FS_BODY, Palette.UI_TEXT)
	_skip_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skip_note_label.custom_minimum_size = Vector2(330, 0)
	panel.body.add_child(_skip_note_label)
	_skip_keep = UiKit.button("", _cancel_skip)
	_skip_action = UiKit.button("", _confirm_skip)
	panel.body.add_child(_skip_keep)
	panel.body.add_child(_skip_action)
	panel.add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	_skip_hints = FocusHintBar.attach(panel, FocusHintBar.Placement.INLINE, panel.body)
	_root.add_child(panel)
	_skip_confirm = panel
	_refresh_skip_copy()
	_menu_panel.visible = false
	_info_panel.visible = false
	_skip_keep.grab_focus()


func _skip_text() -> String:
	return StoryLocale.optional_text(skip_label_i18n, _locale, skip_label)


func _refresh_skip_copy() -> void:
	if not is_instance_valid(_skip_confirm):
		return
	_skip_confirm.set_title(_skip_text())
	_skip_note_label.text = StoryLocale.optional_text(skip_note_i18n, _locale, skip_note)
	_skip_keep.text = _text("keep")
	_skip_keep.tooltip_text = _text("keep_hint")
	_skip_action.text = _text("skip_confirm") % _skip_text()
	_skip_action.tooltip_text = _text("skip_confirm_hint")
	_skip_hints.refresh_visible_hint()


func _on_skip_down() -> void:
	_skip_held = 0.0
	_skip_hold_done = false


func _reset_skip_hold() -> void:
	_skip_held = -1.0
	if is_instance_valid(_skip_button):
		_skip_button.text = _skip_text()


## 長按時按鈕上顯示進度；滿了就直接略過，不再跳確認。
func _process(delta: float) -> void:
	if not _root.visible:
		return
	_refresh_language()
	if _skip_held < 0.0:
		return
	_skip_held += delta
	if _skip_held >= SKIP_HOLD:
		_skip_hold_done = true
		_reset_skip_hold()
		_confirm_skip()
		return
	_skip_button.text = "%s…%d%%" % [_skip_text(), int(_skip_held / SKIP_HOLD * 100.0)]


func _on_skip_pressed() -> void:
	if _skip_hold_done:
		_skip_hold_done = false
		return
	_ask_skip()


func _cancel_skip() -> void:
	if not is_instance_valid(_skip_confirm):
		return
	_skip_confirm.queue_free()
	_skip_confirm = null
	_menu_panel.visible = true
	_info_panel.visible = true
	_skip_button.grab_focus()


func _confirm_skip() -> void:
	_cancel_skip()
	close()
	skip_requested.emit()


func _on_retry() -> void:
	close()
	retry_requested.emit()


func _on_menu() -> void:
	close()
	menu_requested.emit()


func _open_navigation(page: String) -> void:
	var level := get_parent() as Level
	if level == null:
		return
	_navigation = QuestMapScreen.for_level(level)
	if _navigation == null:
		return
	_navigation.start_page = page
	_navigation.closed.connect(func() -> void: _navigation = null)
	UiOverlay.open(_root, _navigation)


## 整頁的外框（NE-512）：上方一條細線（進場時由左往右畫出），不放沒有資訊的刻字。
class _PageChrome extends Control:
	## 上方刻字列的線由左往右畫出來（進場的第一步，snap 長度）。
	var _line := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		process_mode = Node.PROCESS_MODE_ALWAYS

	func replay() -> void:
		if Settings.get_reduce_ui_motion():
			_line = 1.0
			queue_redraw()
			return
		_line = 0.0
		var tween := create_tween()
		tween.tween_method(func(v: float) -> void:
			_line = v
			queue_redraw(), 0.0, 1.0, UiStyle.duration("move")).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		draw_line(Vector2(28, 28), Vector2(28 + 584 * _line, 28), Color(UiStyle.color(&"line"), 0.8), 1.0)
		draw_rect(Rect2(28, 27, 36, 2), UiStyle.color(&"accent"))


## 底部的按鍵列：按鍵帽＋動詞，靠右；鍵鼠與手把跟著換。
class _KeyBar extends HBoxContainer:
	var _items: Array

	func _init(items: Array) -> void:
		_items = items
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override(&"separation", 6)
		alignment = BoxContainer.ALIGNMENT_END

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		offset_right = -28
		offset_bottom = -14
		offset_left = -260
		offset_top = -30
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_build()
		InputBindings.bindings_changed.connect(_build)

	func _build() -> void:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		for item: Array in _items:
			add_child(PauseMenu._keycap(InputBindings.primary_label(item[0])))
			var verb := UiKit.label(str(item[1]), UiKit.FS_CAPTION, UiStyle.color(&"muted"))
			verb.custom_minimum_size.x = 0
			add_child(verb)

