class_name MainMenu
extends Control
## 主選單：左邊的選項、難度選擇，背景是雨夜的當舖（TitleScene，NE-674）。
## 每個選項都有一句重點說明（游標或焦點移上去時顯示在選單下方，同時是 tooltip）。
## 版面（NE-592）：左上是遊戲名與中文副標；選項由上往下排成一列，第一項（開始或繼續）字最大，選到時左邊一條細線。
## 選項只佔左邊的海面，不壓到招牌、櫥窗和人；版本號是右下角一行小字。
## 按下出發後選項淡掉，鏡頭往櫥窗推近，推到一半交給轉場接開場。

signal start_requested(difficulty: DifficultyData)
signal quit_requested
signal continue_requested
var continue_available := false
## 接續存檔所在的區域（LevelData 路徑）；空白時「繼續遊戲」的說明不帶地名。
var continue_level := ""
var overwrite_required := false
## 接續存檔裡的劇情旗標：櫥窗照它擺東西。
var progress_flags: Dictionary = {}
var save_notice := ""
var _overwrite_dialog: RunOverwritePrompt
var _continue_button: Button

const VERSION_TEXT := "DEMO 0.1"
## 推近做到幾成時開始轉場；轉場沒有接手（例如正忙）的話，過 RETURN_AFTER 秒選單回來。
const HAND_OVER := 0.5
const RETURN_AFTER := 2.0
const DIFFICULTY_DIM := Color(0.42, 0.42, 0.48)
## 選項的左上角、寬度，以及第一項與其他項的字級。
const LIST_AT := Vector2(20, 106)
const LIST_WIDTH := 176.0
const HERO_SIZE := 24
const ROW_SIZE := 16
const TITLE_SIZE := 60
const TITLE_AT := Vector2(30, 18)
const CARD_SIZE := Vector2(184, 194)
const COPY := {
	"subtitle": ["巢中之卵", "巣の卵", ""],
	"resume": ["繼續遊戲", "続きから", "Continue"],
	"resume_hint": ["從上次的存檔繼續。", "前回のセーブから続けます。", "Continue from your last save."],
	"start": ["開始任務", "任務を始める", "Start mission"],
	"start_hint": ["選難度，從頭開始", "難易度を選んで、最初から始めます。", "Pick a difficulty and start from the beginning."],
	"codex": ["圖鑑", "図鑑", "Codex"],
	"codex_hint": ["查看死法紀錄，重看過場。", "死に方の記録と、見たムービーを見返します。", "View your deaths and rewatch cutscenes."],
	"settings": ["設定", "設定", "Settings"],
	"settings_hint": ["音量、按鍵、顯示", "音量、キー、画面", "Sound, keys, and display"],
	"quit": ["離開", "終了", "Quit"],
	"quit_hint": ["關閉遊戲", "ゲームを閉じます。", "Close the game."],
	"developer": ["開發工具（F5）", "開発ツール（F5）", "Developer tools (F5)"],
	"developer_hint": ["音效、打擊感等開發工具", "効果音や手応えを調べる開発用の道具です。", "Tools for sound, hit feel, and more."],
	"difficulty": ["選擇難度", "難易度を選ぶ", "Choose a difficulty"],
	"difficulty_hint": ["開始後無法更改難度。", "始めた後は難易度を変えられません。", "Difficulty can't be changed after you start."],
	"confirm": ["出發", "出発", "Start"],
	"confirm_hint": ["用這個難度開始", "この難易度で始めます。", "Start on this difficulty."],
	"everything": ["開始時解鎖全部", "最初からすべて解放", "Start with everything unlocked"],
	"everything_hint": ["開局可以使用所有動作和武器。", "最初からすべての動きと武器を使えます。", "Use every move and weapon from the start."],
	"menu_controls": ["{ui_up}/{ui_down} 選擇　{ui_accept} 確認", "{ui_up}/{ui_down} 選択　{ui_accept} 決定", "{ui_up}/{ui_down} Move   {ui_accept} Select"],
	"difficulty_controls": ["{ui_left}/{ui_right} 選難度　{ui_accept} 確認　{ui_cancel} 返回",
		"{ui_left}/{ui_right} 難易度を選ぶ　{ui_accept} 決定　{ui_cancel} 戻る",
		"{ui_left}/{ui_right} Difficulty   {ui_accept} Select   {ui_cancel} Back"],
	"unlimited": ["無限", "無制限", "Unlimited"],
	"health_lives": ["生命 %d　命 %s", "ライフ %d　残機 %s", "Health %d   Lives %s"],
	"pace": ["敵人節奏　%s", "敵の攻撃の速さ　%s", "Enemy pace: %s"],
	"pace_slow": ["慢", "遅い", "Slow"],
	"pace_fast": ["快", "速い", "Fast"],
	"pace_standard": ["標準", "標準", "Standard"],
	"heals": ["檢查點回復生命　有", "チェックポイントで回復　あり", "Checkpoint healing: Yes"],
	"no_heal": ["檢查點回復生命　沒有", "チェックポイントで回復　なし", "Checkpoint healing: No"],
}
## 開發工具按鈕離右上角的距離（右、上）。
const DEV_BUTTON_MARGIN := Vector2(12, 8)

var _selected: DifficultyData
## 新的一輪要不要一開始就全部都有；玩完一次才有這個選項（NE-636）。
var everything := false
var _scene: TitleScene
var _leaving := false
var _ui: Control
var _main_page: Control
var _difficulty_page: Control
var _hint: Label
var _start_button: Button
var _menu_list: VBoxContainer
var _menu_focus: Button
var _tags: Array[UiButton] = []
var _confirm_button: Button
var _dev_button: Button
var _cards: Array[UiCard] = []
var _menu_legend: KeyLegend
var _difficulty_legend: KeyLegend
var _everything_toggle: CheckButton


func _ready() -> void:
	UiKit.fill_parent(self)
	if not get_parent() is Control:
		UiKit.fit_to_viewport(self)
	theme = UiKit.theme()
	_selected = GameState.difficulty
	UiKit.set_cursor_visible(true)
	Music.show_menu()
	_scene = TitleScene.new()
	_scene.flags = progress_flags
	add_child(_scene)

	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UiKit.theme()
	layer.add_child(_ui)
	_ui.add_child(_make_shade())
	_build_main_page()
	_build_difficulty_page()
	InputBindings.bindings_changed.connect(_refresh_legends)
	_refresh_legends()
	_show_page(_main_page)
	(_continue_button if _continue_button != null else _start_button).grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not _leaving and _difficulty_page.visible and event.is_action_pressed(&"ui_cancel"):
		_show_page(_main_page)
		_start_button.grab_focus()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# 版面
# ---------------------------------------------------------------------------

func _make_shade() -> Control:
	# 左側淡淡一層暗色：海面本來就暗，只壓住窗光和水光，字讀得清楚、景還看得到。
	var dark := UiStyle.color(&"panel").darkened(0.5)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(dark, 0.5), Color(dark, 0.4), Color(dark, 0.0)])
	gradient.offsets = PackedFloat32Array([0.0, 0.44, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0)
	tex.width = 256
	tex.height = 4
	var rect := TextureRect.new()
	rect.texture = tex
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.anchor_right = 0.36
	rect.offset_right = 0.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _build_main_page() -> void:
	_main_page = Control.new()
	_main_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_main_page)
	UiSelector.attach(_main_page)

	var title := UiKit.pixel("NEST EGG", TITLE_SIZE, UiStyle.color(&"accent"))
	title.material = UiStyle.title_material()
	title.position = TITLE_AT
	_main_page.add_child(title)
	var subtitle := UiKit.pixel(_text("subtitle"), 12)
	subtitle.position = Vector2(TITLE_AT.x + 2.0, 88)
	_main_page.add_child(subtitle)

	_menu_list = VBoxContainer.new()
	_menu_list.position = LIST_AT
	_menu_list.custom_minimum_size.x = LIST_WIDTH
	_menu_list.add_theme_constant_override(&"separation", 0)
	_main_page.add_child(_menu_list)
	if continue_available:
		# 接續存檔的說明講出會回到哪一章、哪個地點（章節名只在這類地方出現）。
		_continue_button = _menu_button(_text("resume"), continue_requested.emit, PlaceNames.resume_line(continue_level, Story.language))
	_start_button = _menu_button(_text("start"), _open_difficulty, _text("start_hint"))
	_menu_button(_text("codex"), _open_codex, _text("codex_hint"))
	_menu_button(_text("settings"), _open_settings, _text("settings_hint"))
	_menu_button(_text("quit"), quit_requested.emit, _text("quit_hint"))
	_link_focus(_tags)

	_hint = UiKit.label("", UiKit.FS_BODY, UiStyle.color(&"muted"))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # 地名長的語言換行，不把選項撐到牆上
	var hint_box := MarginContainer.new()
	hint_box.add_theme_constant_override(&"margin_left", int(UiTheme.ROW_PADDING.x))
	hint_box.add_theme_constant_override(&"margin_top", 0)  # 放大字又換行時也不壓到下面的按鍵說明
	hint_box.add_child(_hint)
	_menu_list.add_child(hint_box)
	if not save_notice.is_empty():
		var notice_panel := PanelContainer.new()
		notice_panel.theme_type_variation = &"TooltipPanel"
		notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notice_panel.position = Vector2(310, 225)
		notice_panel.custom_minimum_size.x = 300.0
		_main_page.add_child(notice_panel)
		var notice := UiKit.label(save_notice)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice_panel.add_child(notice)

	_menu_legend = _add_legend(_main_page)
	_menu_legend.position = Vector2(TITLE_AT.x + 2.0, 332)
	# 發行版標出收錄範圍，玩家一眼知道這份程式玩到哪一章；存檔也依此分開保存。
	var edition := CampaignEdition.current()
	var version_text := VERSION_TEXT if edition.development else "%s　%s" % [edition.version if not edition.version.is_empty() else VERSION_TEXT, edition.title(Story.language)]
	# 版本號：右下角一行小字。
	var version := UiKit.label(version_text, UiKit.FS_CAPTION, UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
	_main_page.add_child(version)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	_build_dev_entry()

	UiMotion.stagger_in([title, subtitle] + _tags)


## 編輯器與除錯版才有的開發工具入口：不依賴 F5 能不能送到遊戲視窗（編輯器可能先攔走 F5）。
func _build_dev_entry() -> void:
	if not DevMenu.is_available():
		return
	_dev_button = UiKit.button(_text("developer"), DevMenu.open, _text("developer_hint"))
	# 右上角、招牌的上方：寬度只跟字一樣，向左長。
	_dev_button.focus_mode = Control.FOCUS_NONE  # 用滑鼠或 F5；鍵盤與手把的選單不繞到開發用的按鈕
	_dev_button.custom_minimum_size.x = 0.0
	_dev_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_dev_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dev_button.offset_right = -DEV_BUTTON_MARGIN.x
	_dev_button.offset_top = DEV_BUTTON_MARGIN.y
	_bind_menu_highlight(_dev_button)
	_main_page.add_child(_dev_button)


## 加一個選項；第一個是主要動作，字大一級。
func _menu_button(text: String, on_pressed: Callable, tooltip: String) -> UiButton:
	var b := UiKit.button(text, on_pressed, tooltip) as UiButton
	b.make_nav(HERO_SIZE if _tags.is_empty() else ROW_SIZE)
	_menu_list.add_child(b)
	_tags.append(b)
	_bind_menu_highlight(b)
	return b


func _bind_menu_highlight(button: Button) -> void:
	button.focus_entered.connect(_focus_action.bind(button))
	button.gui_input.connect(_follow_pointer.bind(button))


## 用鍵盤移走之後，滑鼠在同一列裡再動一下也算選它。
func _follow_pointer(event: InputEvent, button: Button) -> void:
	if event is InputEventMouseMotion and not button.has_focus():
		button.grab_focus()


func _focus_action(button: Button) -> void:
	_menu_focus = button
	_update_hint()


## 焦點順序照清單：上下鍵與 Tab 依序移動，左右不跳到別的選項。
func _link_focus(entries: Array[UiButton]) -> void:
	for i in entries.size():
		var tag := entries[i]
		var previous := entries[maxi(i - 1, 0)]
		var next := entries[mini(i + 1, entries.size() - 1)]
		tag.focus_neighbor_top = tag.get_path_to(previous)
		tag.focus_neighbor_bottom = tag.get_path_to(next)
		tag.focus_neighbor_left = NodePath(".")
		tag.focus_neighbor_right = NodePath(".")
		tag.focus_previous = tag.get_path_to(previous)
		tag.focus_next = tag.get_path_to(next)


## 選單下方的說明：滑鼠指著的那一項優先，否則是焦點所在的那一項。
func _update_hint() -> void:
	if is_instance_valid(_menu_focus) and _hint != null:
		_hint.text = _menu_focus.tooltip_text


func _build_difficulty_page() -> void:
	_difficulty_page = Control.new()
	_difficulty_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_difficulty_page)

	var shade := ColorRect.new()
	shade.color = Color(UiStyle.color(&"panel").darkened(0.5), 0.86)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_difficulty_page.add_child(shade)
	UiFx.dress(_difficulty_page, shade, false, false)

	var heading := UiKit.page_name(_text("difficulty"))
	heading.position = Vector2(36, 28)
	_difficulty_page.add_child(heading)
	var sub := UiKit.label(_text("difficulty_hint"), UiKit.FS_BODY, UiStyle.color(&"muted"))
	sub.position = Vector2(36, 50)
	_difficulty_page.add_child(sub)

	var body := VBoxContainer.new()
	body.position = Vector2(36, 94)
	body.add_theme_constant_override(&"separation", 6)
	_difficulty_page.add_child(body)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	body.add_child(row)
	var group := ButtonGroup.new()
	for difficulty in GameState.difficulties:
		var card := _make_difficulty_card(difficulty, group)
		row.add_child(card)
		_cards.append(card)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 10)
	body.add_child(buttons)
	_confirm_button = UiKit.button(_text("confirm"), _on_start, _text("confirm_hint"))
	_confirm_button.custom_minimum_size = Vector2(150, 26)
	buttons.add_child(_confirm_button)
	if WatchedScenes.has(Unlocks.FINISHED_ONCE):
		_everything_toggle = CheckButton.new()
		_everything_toggle.text = _text("everything")
		_everything_toggle.tooltip_text = _text("everything_hint")
		_everything_toggle.toggled.connect(func(on: bool) -> void: everything = on)
		buttons.add_child(_everything_toggle)
	# 「返回」只在按鍵列出現一次（可以點），不再另放返回按鈕。
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.add_child(spacer)
	_difficulty_legend = _add_legend(buttons)
	_difficulty_legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _text(key: String) -> String:
	var index := maxi(0, StoryLocale.LANGUAGES.find(Story.language))
	return COPY[key][index]


func _add_legend(page: Control) -> KeyLegend:
	var legend := KeyLegend.new()
	page.add_child(legend)
	return legend


func _refresh_legends() -> void:
	_menu_legend.template = _text("menu_controls")
	_difficulty_legend.template = _text("difficulty_controls")


func _make_difficulty_card(difficulty: DifficultyData, group: ButtonGroup) -> UiCard:
	var card := UiCard.new(CARD_SIZE)
	card.toggle_mode = true
	card.button_group = group
	card.button_pressed = difficulty == _selected
	var description := difficulty.description_for(Story.language)
	card.tooltip_text = description
	UiKit.heavy(card.add_text(difficulty.display_name_for(Story.language), UiKit.FS_TITLE))
	card.add_text(description, UiKit.FS_BODY, UiStyle.color(&"muted"), true)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.content.add_child(spacer)
	card.content.add_child(UiDivider.new())
	var lives := "%d" % difficulty.lives if difficulty.has_limited_lives() else _text("unlimited")
	card.add_text(_text("health_lives") % [difficulty.player_max_health, lives])
	card.add_text(_text("pace") % _pace_text(difficulty.enemy_cooldown_multiplier))
	card.add_text(_text("heals" if difficulty.checkpoint_heals else "no_heal"))
	card.pressed.connect(_select_difficulty.bind(difficulty))
	return card


## 敵人冷卻倍率轉成一個字：倍率越大敵人越慢。
static func _pace_text(cooldown_multiplier: float) -> String:
	if cooldown_multiplier >= 1.2:
		return _text("pace_slow")
	if cooldown_multiplier <= 0.9:
		return _text("pace_fast")
	return _text("pace_standard")


func _select_difficulty(difficulty: DifficultyData) -> void:
	_selected = difficulty
	# 選好就到「出發」：手把與鍵盤再按一次確認就開始，不用自己往下找。
	_confirm_button.grab_focus()


func _show_page(page: Control) -> void:
	_main_page.visible = page == _main_page
	_difficulty_page.visible = page == _difficulty_page
	# 難度的說明字會落在凜和櫥窗前面：這一頁把背景壓暗，字才讀得清楚。
	_dim_scene(DIFFICULTY_DIM if page == _difficulty_page else Color.WHITE)


# ---------------------------------------------------------------------------
# 動作
# ---------------------------------------------------------------------------

func _open_difficulty() -> void:
	_show_page(_difficulty_page)
	for card in _cards:
		if card.button_pressed:
			card.grab_focus()
			break
	if UiFx.on():
		UiFx.power_on(_difficulty_page, _start_button.get_global_rect().get_center().y / size.y)
	else:
		UiMotion.stagger_in(_cards)


func _on_back() -> void:
	_show_page(_main_page)
	_start_button.grab_focus()


func _on_start() -> void:
	if not overwrite_required:
		_depart()
		return
	if is_instance_valid(_overwrite_dialog):
		return
	_overwrite_dialog = RunOverwritePrompt.new()
	_overwrite_dialog.confirmed.connect(_depart)
	UiOverlay.open(_ui, _overwrite_dialog)


## 選項淡掉，鏡頭往櫥窗推近，推到一半開始轉場。「減少介面動態」時直接開始。
func _depart() -> void:
	if _leaving:
		return
	if Settings.get_reduce_ui_motion():
		start_requested.emit(_selected)
		return
	_leaving = true
	get_viewport().gui_release_focus()
	_ui.process_mode = Node.PROCESS_MODE_DISABLED
	var seconds := _scene.push_seconds()
	_dim_scene(Color.WHITE)
	create_tween().tween_property(_ui, "modulate:a", 0.0, 0.3)
	create_tween().tween_method(_scene.push, 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var hand_over := create_tween()
	hand_over.tween_interval(seconds * HAND_OVER)
	hand_over.tween_callback(func() -> void: start_requested.emit(_selected))
	hand_over.tween_interval(seconds * (1.0 - HAND_OVER) + RETURN_AFTER)
	hand_over.tween_callback(_stay)


func _dim_scene(tint: Color) -> void:
	create_tween().tween_property(_scene, "modulate", tint, 0.0 if Settings.get_reduce_ui_motion() else 0.25)


## 沒有走成：鏡頭與選項回到原位，可以再按一次。
func _stay() -> void:
	if Transition.is_active():
		return
	_leaving = false
	_scene.push(0.0)
	_dim_scene(DIFFICULTY_DIM)
	_ui.modulate.a = 1.0
	_ui.process_mode = Node.PROCESS_MODE_INHERIT
	_confirm_button.grab_focus()


func _open_settings() -> void:
	var settings := SettingsScreen.new()
	UiOverlay.open(_ui, settings)


func _open_codex() -> void:
	var codex := CodexScreen.new()
	UiOverlay.open(_ui, codex)
