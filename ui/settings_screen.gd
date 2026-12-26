class_name SettingsScreen
extends Control
## 設定畫面（主選單與暫停選單共用）：音量、按鍵綁定、顯示。
## 所有變更自動存檔，劇情語言於下次啟動套用。暫停中也能操作（process_mode = ALWAYS）。

signal closed

const JOY_SLOT := -1
const LABEL_WIDTH := 120.0
## 列標題的左內距，與切換鈕的內距相同，整頁每一列的文字對齊。
const ROW_INDENT := 6.0
static var _indent_box: StyleBoxEmpty
const BINDING_WIDTH := 92.0
const COPY := {
	"audio_master_label": ["主音量", "全体の音量", "Master"],
	"audio_master_hint": ["所有聲音的音量。", "すべての音の音量です。", "Volume of all sound."],
	"audio_music_label": ["音樂", "音楽", "Music"],
	"audio_music_hint": ["背景音樂的音量。", "BGM の音量です。", "Volume of background music."],
	"audio_sfx_label": ["音效", "効果音", "Sound effects"],
	"audio_sfx_hint": ["射擊、命中和爆炸的音量。", "射撃、命中、爆発の音量です。", "Volume of gunfire, hits, and explosions."],
	"audio_ambience_label": ["環境音", "環境音", "Ambience"],
	"audio_ambience_hint": ["雨聲、風聲和機器聲的音量。", "雨、風、機械の音量です。", "Volume of rain, wind, and machines."],
	"audio_voice_label": ["說話聲", "話し声", "Voices"],
	"audio_voice_hint": ["角色說話的音量。最左邊是關閉。", "登場人物の声の音量です。左端でオフになります。", "Volume of characters' voices. All the way left is off."],
	"audio_ui_label": ["介面", "メニュー", "Interface"],
	"audio_ui_hint": ["選單、提示、通知和存檔的音量。", "メニュー、ヒント、通知、セーブの音量です。", "Volume of menus, hints, notices, and saving."],
	"text_speed": ["文字速度", "文字の速さ", "Text speed"],
	"text_speed_hint": ["台詞逐字顯示的速度。", "セリフの文字が出る速さです。", "How fast dialogue text appears."],
	"text_speed_0": ["慢", "遅い", "Slow"],
	"text_speed_1": ["一般", "ふつう", "Normal"],
	"text_speed_2": ["快", "速い", "Fast"],
	"text_speed_3": ["立即", "すぐに", "Instant"],
	"muted": ["靜音", "音を消す", "Mute"],
	"fullscreen": ["全螢幕", "フルスクリーン", "Fullscreen"],
	"fullscreen_hint": ["F11 也可以切換全螢幕。", "F11 でも切り替えられます。", "You can also press F11."],
	"story_language": ["劇情語言", "ゲームの言語", "Story language"],
	"language_hint": ["重新啟動遊戲後生效。", "ゲームを再起動すると変わります。", "Takes effect after you restart the game."],
	"language_saved": ["已儲存，重新啟動遊戲後生效。", "保存しました。ゲームを再起動すると変わります。", "Saved. Takes effect after you restart the game."],
	"hud": ["HUD 自動隱藏", "HUD を自動で隠す", "Auto-hide HUD"],
	"hud_hint": ["平時隱藏生命和護盾，受傷或格擋時顯示。", "ふだんはライフとガードを隠し、被弾時とガード時に表示します。", "Hides health and guard until you get hit or block."],
	"hud_full": ["完整介面資訊", "画面の情報をすべて表示", "Full HUD"],
	"hud_full_hint": ["關閉時，任務、信用點和武器只在需要時顯示。", "オフのとき、目標、クレジット、武器は必要なときだけ表示します。", "When off, quests, credits, and weapons appear only when needed."],
	"torn_clothes": ["衣服破損", "服の破れ", "Torn clothes"],
	"torn_clothes_hint": ["凜受傷時，衣服會破。", "凛が傷つくと、服が破れます。", "Rin's clothes tear when she is hurt."],
	"blood": ["血", "血の表現", "Blood"],
	"blood_hint": ["打中人和動物時會噴血。", "人や動物に当てると、血が出ます。", "People and animals bleed when hit."],
	"fight_camera": ["打鬥時鏡頭照顧對手", "戦闘中は相手も映す", "Keep opponents in view"],
	"fight_camera_hint": ["打鬥時，鏡頭對準凜和對手的中間。", "戦闘中、凛と相手の真ん中を映します。", "In fights, the camera centers between Rin and her opponent."],
	"quest_objective": ["顯示任務目標列", "現在の目標を表示", "Show quest objective"],
	"quest_objective_hint": ["顯示目前的任務目標。", "今の目標を表示します。", "Shows the current objective."],
	"quest_arrows": ["顯示目標方向箭頭", "目標の方向に矢印を出す", "Show goal arrows"],
	"quest_arrows_hint": ["用箭頭顯示目標的方向。", "目標の方向を矢印で示します。", "Shows the direction of the goal with an arrow."],
	"brightness": ["亮度", "明るさ", "Brightness"],
	"brightness_hint": ["暗處的亮度，預設 50%。", "暗い所の明るさです。初期値は 50%。", "Brightness of dark areas. The default is 50%."],
	"quality": ["光影品質", "光と影の品質", "Lighting quality"],
	"quality_hint": ["調低可以減少畫面卡頓。", "下げると動きがなめらかになります。", "Lower settings make the game run more smoothly."],
	"quality_high": ["高", "高", "High"],
	"quality_high_hint": ["", "すべての光と影を使います。", "Uses all the light and shadow."],
	"quality_medium": ["中", "中", "Medium"],
	"quality_medium_hint": ["", "画面を少し粗くして、光と影を半分にします。", "The picture is a little rougher, with half the lights and shadows."],
	"quality_low": ["低", "低", "Low"],
	"quality_low_hint": ["", "画面をさらに粗くして、最低限の光と足元の影だけにします。文字ははっきりしたままです。", "The picture is rougher, with only basic lights and shadows on the ground. Text stays sharp."],
	"reduce_flashes": ["減少閃光", "閃光を減らす", "Reduce flashes"],
	"reduce_flashes_hint": ["降低命中和爆炸的亮度，閃電只閃一次。", "命中や爆発の光を弱め、雷は一度だけ光らせます。", "Dims hits and explosions. Lightning only flashes once."],
	"reduce_motion": ["減少動態", "画面の動きを減らす", "Reduce motion"],
	"reduce_motion_hint": ["減少選單動畫和過場鏡頭的移動。", "メニューとムービーのカメラの動きを減らします。", "Reduces movement in menus and cutscene cameras."],
	"afterimages": ["衝刺殘影", "ダッシュの残像", "Dash afterimages"],
	"afterimages_hint": ["衝刺時顯示殘影。", "ダッシュ中に残像を表示します。", "Shows a trail when you dash."],
	"smooth_font": ["平滑字型", "なめらかな文字", "Smooth font"],
	"smooth_font_hint": ["開啟時使用平滑字，關閉時使用像素字。", "オンはなめらかな文字、オフはドット文字です。", "On for smooth letters, off for pixel letters."],
	"text_scale": ["介面文字", "画面の文字", "UI text size"],
	"text_normal": ["標準（100%）", "標準（100%）", "Standard (100%)"],
	"text_large": ["放大（120%）", "拡大（120%）", "Large (120%)"],
	"text_scale_hint": ["選單和提示的文字大小。", "メニューとヒントの文字の大きさです。", "Size of menu and hint text."],
	"skip_scenes": ["略過過場動畫", "ムービーを飛ばす", "Skip cutscenes"],
	"skip_scenes_hint": ["自動跳過過場和劇情對話。", "ムービーと物語の会話を自動で飛ばします。", "Skips cutscenes and story dialogue automatically."],
	"feel_shake": ["畫面震動", "画面の揺れ", "Screen shake"],
	"feel_shake_hint": ["命中和爆炸時畫面震動的強度。", "命中や爆発で画面が揺れる強さです。", "Strength of screen shake on hits and explosions."],
	"feel_hitstop": ["命中停頓", "ヒットストップ", "Hit stop"],
	"feel_hitstop_hint": ["命中敵人時畫面停頓的長度。", "攻撃が当たったときに画面が止まる長さです。", "Length of the pause when you land a hit."],
	"feel_particles": ["粒子", "パーティクル", "Particles"],
	"feel_particles_hint": ["火花和碎片的數量。", "火花や破片の量です。", "Amount of sparks and debris."],
	"zoom": ["畫面縮放", "画面の拡大", "Screen zoom"],
	"zoom_hint": ["完美格擋、終結敵人、頭目換階段和倒下時，畫面會短暫縮放。", "ジャストガード、とどめ、ボスの段階の変わり目と撃破のときに、画面が一瞬拡大します。", "Zooms in briefly on perfect blocks, finishers, boss phase changes, and boss defeats."],
	"damage_numbers": ["傷害數字", "ダメージの数字", "Damage numbers"],
	"damage_numbers_hint": ["命中弱點、重擊和格擋時顯示數字。", "弱点、強い攻撃、ガードのときに数字を表示します。", "Shows numbers on weak spots, heavy hits, and blocks."],
	"reset_audio": ["已恢復預設音量。", "音量を初期設定に戻しました。", "Sound reset to default."],
	"reset_bindings": ["已恢復預設按鍵。", "キーを初期設定に戻しました。", "Keys reset to default."],
	"reset_display": ["已恢復預設顯示設定。", "画面の設定を初期設定に戻しました。", "Display reset to default."],
	"reset_gameplay": ["已恢復預設遊戲玩法。", "ゲームプレイを初期設定に戻しました。", "Gameplay reset to default."],
	"reset_controller": ["已恢復預設手把設定。", "コントローラーを初期設定に戻しました。", "Controller reset to default."],
	"settings": ["設定", "設定", "Settings"],
	"audio": ["音量", "音量", "Sound"],
	"display": ["顯示", "画面", "Display"],
	"reset": ["恢復預設", "最初の設定に戻す", "Reset to default"],
	"reset_hint": ["只重設這一頁。", "このページだけを元に戻します。", "Resets only this page."],
	"reset_confirm": ["確定要恢復預設？", "初期設定に戻しますか？", "Reset this page?"],
	"reset_ask": ["再按一次，這一頁會全部恢復預設。", "もう一度押すと、このページをすべて初期設定に戻します。", "Press again to reset everything on this page."],
	"controls": ["{inventory_prev_tab}/{inventory_next_tab} 分頁　{ui_cancel} 返回", "{inventory_prev_tab}/{inventory_next_tab} タブ　{ui_cancel} 戻る",
		"{inventory_prev_tab}/{inventory_next_tab} Tabs   {ui_cancel} Back"],
	"saved": ["變更會自動儲存。語言在重新啟動後生效。", "変更は自動で保存されます。言語は再起動すると変わります。", "Changes save automatically. Language changes after a restart."],
	"keys": ["按鍵", "キー", "Keys"],
	"gameplay": ["遊戲玩法", "ゲームプレイ", "Gameplay"],
	"gameplay_tab_hint": ["打鬥的鏡頭、任務指引和過場。", "戦闘のカメラ、目標の案内、ムービーの設定です。", "Fight camera, quest guidance, and cutscenes."],
	"controller": ["手把", "コントローラー", "Controller"],
	"audio_tab_hint": ["分別調整各種聲音的音量。", "音の種類ごとに音量を変えます。", "Set the volume of each kind of sound."],
	"keys_tab_hint": ["更改鍵盤和手把的按鍵。", "キーボードとコントローラーのボタンを変えます。", "Change keyboard and controller buttons."],
	"display_tab_hint": ["畫面、文字、介面和動態效果。", "画面、文字、メニュー、動きの設定です。", "Screen, text, interface, and motion."],
	"controller_tab_hint": ["搖桿死區、反轉和震動。", "スティックの遊び、反転、振動の設定です。", "Stick deadzone, inversion, and vibration."],
	"hold": ["按住與連按", "長押しと連打", "Hold and tap"],
	"aim_deadzone": ["瞄準死區", "照準の遊び", "Aim deadzone"],
	"aim_deadzone_hint": ["忽略右搖桿的輕微移動。準心會自己移動時，請調高。", "右スティックのわずかな動きを無視します。照準が勝手に動くときは上げてください。", "Ignores small movements of the right stick. Turn this up if your aim drifts."],
	"invert": ["瞄準上下反轉", "上下の照準を反転", "Invert vertical aim"],
	"invert_hint": ["反轉右搖桿的上下方向。", "右スティックの上下を逆にします。", "Reverses up and down on the right stick."],
	"vibration": ["震動強度", "振動の強さ", "Vibration"],
	"vibration_hint": ["射擊、受傷和格擋時手把震動的強度。0 是關閉。", "射撃、被弾、ガードのときの振動の強さです。0 でオフになります。", "Strength of vibration when you shoot, get hit, or block. 0 is off."],
	"note": ["{inventory_prev_tab}/{inventory_next_tab} 分頁　%s　改鍵時長按 %s 取消", "{inventory_prev_tab}/{inventory_next_tab} タブ　%s　変更中は %s 長押しでやめる", "{inventory_prev_tab}/{inventory_next_tab} Tabs　%s　Hold %s to cancel a change"],
	"binding_action": ["動作", "操作", "Action"],
	"binding_key": ["鍵盤／滑鼠 %d", "キー／マウス %d", "Key / Mouse %d"],
	"binding_key_hint": ["選取後按新的按鍵，Backspace 清除。", "選んでから新しいキーを押す。Backspace で消す。", "Select one, then press the new key. Backspace clears it."],
	"binding_pad_hint": ["選取後按新的按鈕。搖桿和扳機無法更改。", "選んでから新しいボタンを押す。スティックとトリガーは変えられません。", "Select one, then press the new button. Sticks and triggers can't be changed."],
	"binding_cancel": ["已取消，沒有變更。", "取り消しました。変更はありません。", "Canceled. Nothing changed."],
	"binding_updated": ["「%s」已更改。", "「%s」を変えました。", "Changed \"%s.\""],
	"binding_swapped": [" 已和「%s」對調。", "「%s」と入れ替えました。", " Swapped with \"%s.\""],
	"waiting": ["按下…", "押してください…", "Press…"],
	"capture_pad": ["按新的手把按鈕，長按 %s 0.6 秒或 Esc 取消。", "新しいボタンを押す。%s を 0.6 秒長押しするか Esc でやめる。", "Press the new button. Hold %s for 0.6 seconds or press Esc to cancel."],
	"capture_key": ["按新的按鍵，Esc 或 %s 取消。", "新しいキーを押す。Esc か %s でやめる。", "Press the new key. Esc or %s to cancel."],
}

const QUALITY_COPY := {
	LightQuality.Tier.LOW: "quality_low",
	LightQuality.Tier.MEDIUM: "quality_medium",
	LightQuality.Tier.HIGH: "quality_high",
}

var _tabs: TabContainer
## 目前顯示的分頁（決定下一次切換時內容從哪一邊滑入）。
var _shown_tab := 0
var _status: Label
var _legend: KeyLegend
var _reset_button: Button
## 恢復預設要按兩次：第一次只把按鈕換成問句，焦點或游標離開、換分頁就取消。
var _reset_armed := false
var _sliders: Dictionary[StringName, HSlider] = {}
var _slider_values: Dictionary[StringName, Label] = {}
var _fullscreen: CheckButton
var _hud_auto_hide: CheckButton
var _hud_full: CheckButton
var _quality_option: OptionButton
var _reduce_flashes: CheckButton
var _reduce_ui_motion: CheckButton
var _dash_silhouettes: CheckButton
var _skip_cutscenes: CheckButton
var _smooth_font: CheckButton
var _text_scale_option: OptionButton
var _text_speed_option: OptionButton
var _story_language_option: OptionButton
var _zoom_pulse: CheckButton
var _damage_numbers: CheckButton
var _fight_camera: CheckButton
var _torn_clothes: CheckButton
var _blood: CheckButton
var _feel_sliders: Dictionary[String, HSlider] = {}
var _feel_values: Dictionary[String, Label] = {}
var _quest_toggles: Dictionary[String, CheckButton] = {}
var _brightness_slider: HSlider
var _brightness_value: Label
## "action:slot" -> Button
var _binding_buttons: Dictionary[String, Button] = {}
var _controller_sliders: Dictionary[String, HSlider] = {}
var _controller_values: Dictionary[String, Label] = {}
var _controller_invert: CheckButton
var _controller_note: Label
## 「按鍵」與「手把」分頁底部的按住／連按規則（NE-229）。
var _hold_rule_labels: Array[Label] = []
var _cancel_hold: Timer
var _cancel_hold_pressed := false

var _capturing := false:
	set(value):
		_capturing = value
		if value:
			add_to_group(UiButton.HOLD_FOCUS_GROUP)
		elif is_in_group(UiButton.HOLD_FOCUS_GROUP):
			remove_from_group(UiButton.HOLD_FOCUS_GROUP)
var _capture_action: StringName = &""
var _capture_slot := 0
var _capture_error := ""


func _ready() -> void:
	# 本頁底部已有聚焦說明，疊在暫停頁裡時不讓暫停頁的說明列重複顯示。
	add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cancel_hold = Timer.new()
	_cancel_hold.one_shot = true
	_cancel_hold.wait_time = 0.6
	_cancel_hold.ignore_time_scale = true
	_cancel_hold.timeout.connect(_cancel_capture)
	add_child(_cancel_hold)
	UiKit.fill_parent(self)
	if not get_parent() is Control:
		UiKit.fit_to_viewport(self)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP

	var shade := ColorRect.new()
	shade.color = UiStyle.color(&"panel").darkened(0.5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	UiFx.dress(self, shade)

	var layout := VBoxContainer.new()
	layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 24
	layout.offset_right = -24
	layout.offset_top = 14
	layout.offset_bottom = -12
	layout.add_theme_constant_override(&"separation", 6)
	add_child(layout)
	layout.add_child(UiKit.page_name(_text("settings")))
	layout.add_child(UiDivider.new())

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(tab: int) -> void:
		_cancel_capture()
		_disarm_reset()
		UiCue.fire(&"ui_tab", self)
		# 新分頁從移動的方向短距離滑入（往右翻＝從右邊進來）。
		var direction := 1.0 if tab > _shown_tab else -1.0
		_shown_tab = tab
		UiMotion.slide_in(_tabs.get_tab_control(tab), Vector2(UiMotion.SLIDE_DISTANCE * direction, 0.0))
		_focus_first.call_deferred())
	layout.add_child(_tabs)
	_tabs.add_child(_build_audio_tab())
	_tabs.add_child(_build_bindings_tab())
	_tabs.add_child(_build_display_tab())
	_tabs.add_child(_build_controller_tab())
	_tabs.add_child(_build_gameplay_tab())
	for index in _tabs.get_tab_count():
		var key: String = ["audio", "keys", "display", "controller", "gameplay"][index]
		_tabs.set_tab_title(index, _text(key))
		_tabs.set_tab_tooltip(index, _text(key + "_tab_hint"))

	_status = UiKit.label("", 10, UiStyle.color(&"muted"))
	layout.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 8)
	layout.add_child(buttons)
	_reset_button = UiKit.button(_text("reset"), _on_reset_pressed, _text("reset_hint"))
	_reset_button.focus_exited.connect(_disarm_reset)
	_reset_button.mouse_exited.connect(_disarm_reset)
	buttons.add_child(_reset_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.add_child(spacer)
	# 和其他畫面一樣的按鍵列；「{ui_cancel} 返回」可以點，不再另放返回按鈕。
	_legend = KeyLegend.new(_text("controls"))
	_legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buttons.add_child(_legend)

	_bind_hints(_tabs)
	InputBindings.bindings_changed.connect(_refresh_bindings)
	InputBindings.controller_options_changed.connect(_sync_controller_options)
	_refresh_bindings()
	_set_status(_text("saved"))
	_focus_first.call_deferred()


## 每個有說明的控制項，游標或焦點移上去時把那句說明顯示在底部（手把沒有 tooltip 也看得到）。
func _bind_hints(node: Node) -> void:
	if node is Control and (node as Control).tooltip_text != "":
		var control := node as Control
		control.focus_entered.connect(_show_control_hint.bind(control))
		control.mouse_entered.connect(_show_control_hint.bind(control))
	for child in node.get_children():
		_bind_hints(child)


func _show_control_hint(control: Control) -> void:
	if not _capturing:
		_set_status(control.tooltip_text)


func close() -> void:
	_cancel_capture()
	InputBindings.clear_held_inputs()
	Settings.save_now()
	closed.emit()
	queue_free()


# ---------------------------------------------------------------------------
# 音量
# ---------------------------------------------------------------------------

func _build_audio_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "音量"
	box.add_theme_constant_override(&"separation", 10)
	for entry in Settings.AUDIO_BUSES:
		var bus: StringName = entry["bus"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var tooltip := _audio_text(bus, "hint", entry["tooltip"])
		row.tooltip_text = tooltip
		var name_label := UiKit.label(_audio_text(bus, "label", entry["label"]), 12)
		name_label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
		_indent(name_label)
		row.add_child(name_label)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 5
		slider.custom_minimum_size = Vector2(260, 16)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_ALL
		slider.tooltip_text = tooltip
		slider.value = roundf(Settings.get_volume(bus) * 100.0)
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		row.add_child(slider)
		var value_label := UiKit.label("", 12, UiStyle.color(&"accent"))
		value_label.custom_minimum_size = Vector2(48, 0)
		row.add_child(value_label)
		box.add_child(row)
		_sliders[bus] = slider
		_slider_values[bus] = value_label
		_update_volume_label(bus)
	return box


func _audio_text(bus: StringName, field: String, fallback: String) -> String:
	var key := "audio_%s_%s" % [String(bus).to_lower(), field]
	return _text(key) if COPY.has(key) else fallback


func _on_volume_changed(value: float, bus: StringName) -> void:
	Settings.set_volume(bus, value / 100.0)
	_update_volume_label(bus)
	# 試聽：用介面音效讓玩家立刻聽到差異。
	UiCue.fire(&"ui_confirm")


func _update_volume_label(bus: StringName) -> void:
	if _slider_values.has(bus):
		var value := Settings.get_volume(bus)
		_slider_values[bus].text = _text("muted") if value <= 0.001 else "%d%%" % roundi(value * 100.0)


# ---------------------------------------------------------------------------
# 顯示
# ---------------------------------------------------------------------------

func _build_display_tab() -> Control:
	# 項目多時可以捲動，底下的按鈕不會被擠出畫面。
	var scroll := ScrollContainer.new()
	scroll.name = "顯示"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 4)
	scroll.add_child(box)
	_fullscreen = CheckButton.new()
	_fullscreen.text = _text("fullscreen")
	_fullscreen.tooltip_text = _text("fullscreen_hint")
	_fullscreen.focus_mode = Control.FOCUS_ALL
	_fullscreen.button_pressed = Settings.get_fullscreen()
	_fullscreen.toggled.connect(func(on: bool) -> void:
		Settings.set_fullscreen(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_fullscreen)
	box.add_child(_build_story_language_row())
	Settings.display_changed.connect(_sync_fullscreen)
	tree_exiting.connect(func() -> void: Settings.display_changed.disconnect(_sync_fullscreen))
	_hud_auto_hide = CheckButton.new()
	_hud_auto_hide.text = _text("hud")
	_hud_auto_hide.tooltip_text = _text("hud_hint")
	_hud_auto_hide.focus_mode = Control.FOCUS_ALL
	_hud_auto_hide.button_pressed = Settings.get_hud_auto_hide()
	_hud_auto_hide.toggled.connect(func(on: bool) -> void:
		Settings.set_hud_auto_hide(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_hud_auto_hide)
	_hud_full = CheckButton.new()
	_hud_full.text = _text("hud_full")
	_hud_full.tooltip_text = _text("hud_full_hint")
	_hud_full.focus_mode = Control.FOCUS_ALL
	_hud_full.button_pressed = Settings.get_hud_density() == HudRules.FULL
	_hud_full.toggled.connect(func(on: bool) -> void:
		Settings.set_hud_density(HudRules.FULL if on else HudRules.MINIMAL)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_hud_full)
	_torn_clothes = _saved_toggle("torn_clothes")
	box.add_child(_torn_clothes)
	_blood = _saved_toggle("blood")
	box.add_child(_blood)
	box.add_child(_build_brightness_row())
	box.add_child(_build_quality_row())
	_reduce_flashes = CheckButton.new()
	_reduce_flashes.text = _text("reduce_flashes")
	_reduce_flashes.tooltip_text = _text("reduce_flashes_hint")
	_reduce_flashes.focus_mode = Control.FOCUS_ALL
	_reduce_flashes.button_pressed = Settings.get_reduce_flashes()
	_reduce_flashes.toggled.connect(func(on: bool) -> void:
		Settings.set_reduce_flashes(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_reduce_flashes)
	_reduce_ui_motion = CheckButton.new()
	_reduce_ui_motion.text = _text("reduce_motion")
	_reduce_ui_motion.tooltip_text = _text("reduce_motion_hint")
	_reduce_ui_motion.focus_mode = Control.FOCUS_ALL
	_reduce_ui_motion.button_pressed = Settings.get_reduce_ui_motion()
	_reduce_ui_motion.toggled.connect(func(on: bool) -> void:
		Settings.set_reduce_ui_motion(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_reduce_ui_motion)
	_dash_silhouettes = CheckButton.new()
	_dash_silhouettes.text = _text("afterimages")
	_dash_silhouettes.tooltip_text = _text("afterimages_hint")
	_dash_silhouettes.focus_mode = Control.FOCUS_ALL
	_dash_silhouettes.button_pressed = Settings.get_dash_silhouettes()
	_dash_silhouettes.toggled.connect(func(on: bool) -> void:
		Settings.set_dash_silhouettes(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_dash_silhouettes)
	Settings.display_changed.connect(_sync_dash_silhouettes)
	tree_exiting.connect(func() -> void: Settings.display_changed.disconnect(_sync_dash_silhouettes))
	_smooth_font = CheckButton.new()
	_smooth_font.text = _text("smooth_font")
	_smooth_font.tooltip_text = _text("smooth_font_hint")
	_smooth_font.focus_mode = Control.FOCUS_ALL
	_smooth_font.button_pressed = Settings.get_ui_font() == "smooth"
	_smooth_font.toggled.connect(func(on: bool) -> void:
		Settings.set_ui_font("smooth" if on else "pixel")
		UiCue.fire(&"ui_confirm"))
	box.add_child(_smooth_font)
	var text_row := HBoxContainer.new()
	var text_label := UiKit.label(_text("text_scale"))
	text_label.custom_minimum_size.x = LABEL_WIDTH
	_indent(text_label)
	text_row.add_child(text_label)
	_text_scale_option = OptionButton.new()
	_text_scale_option.add_item(_text("text_normal"), 100)
	_text_scale_option.add_item(_text("text_large"), 120)
	_text_scale_option.tooltip_text = _text("text_scale_hint")
	_text_scale_option.select(1 if Settings.get_ui_text_scale() > 1.1 else 0)
	_text_scale_option.item_selected.connect(func(index: int) -> void:
		Settings.set_ui_text_scale(float(_text_scale_option.get_item_id(index)) / 100.0))
	text_row.add_child(_text_scale_option)
	box.add_child(text_row)
	var speed_row := HBoxContainer.new()
	var speed_label := UiKit.label(_text("text_speed"))
	speed_label.custom_minimum_size.x = LABEL_WIDTH
	_indent(speed_label)
	speed_row.add_child(speed_label)
	_text_speed_option = OptionButton.new()
	for i in Settings.TEXT_SPEED_COUNT:
		_text_speed_option.add_item(_text("text_speed_%d" % i))
	_text_speed_option.tooltip_text = _text("text_speed_hint")
	_text_speed_option.select(Settings.get_text_speed())
	_text_speed_option.item_selected.connect(func(index: int) -> void:
		Settings.set_text_speed(index))
	speed_row.add_child(_text_speed_option)
	box.add_child(speed_row)
	for entry: Array in FEEL_ROWS:
		var copy_key := "feel_" + String(entry[0])
		if COPY.has(copy_key):
			box.add_child(_build_feel_row(entry[0], _text(copy_key), _text(copy_key + "_hint")))
		else:
			box.add_child(_build_feel_row(entry[0], entry[1], entry[2]))
	_zoom_pulse = CheckButton.new()
	_zoom_pulse.text = _text("zoom")
	_zoom_pulse.tooltip_text = _text("zoom_hint")
	_zoom_pulse.focus_mode = Control.FOCUS_ALL
	_zoom_pulse.button_pressed = Settings.get_zoom_pulse()
	_zoom_pulse.toggled.connect(func(on: bool) -> void:
		Settings.set_zoom_pulse(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_zoom_pulse)
	ScrollCue.attach(scroll)
	return scroll


func _build_gameplay_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "遊戲玩法"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 4)
	scroll.add_child(box)
	_fight_camera = CheckButton.new()
	_fight_camera.text = _text("fight_camera")
	_fight_camera.tooltip_text = _text("fight_camera_hint")
	_fight_camera.focus_mode = Control.FOCUS_ALL
	_fight_camera.button_pressed = Settings.get_fight_camera()
	_fight_camera.toggled.connect(func(on: bool) -> void:
		Settings.set_fight_camera(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_fight_camera)
	for key: String in ["quest_objective", "quest_arrows"]:
		_quest_toggles[key] = _saved_toggle(key)
		box.add_child(_quest_toggles[key])
	_damage_numbers = CheckButton.new()
	_damage_numbers.text = _text("damage_numbers")
	_damage_numbers.tooltip_text = _text("damage_numbers_hint")
	_damage_numbers.focus_mode = Control.FOCUS_ALL
	_damage_numbers.button_pressed = Settings.get_damage_numbers()
	_damage_numbers.toggled.connect(func(on: bool) -> void:
		Settings.set_damage_numbers(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_damage_numbers)
	_skip_cutscenes = CheckButton.new()
	_skip_cutscenes.text = _text("skip_scenes")
	_skip_cutscenes.tooltip_text = _text("skip_scenes_hint")
	_skip_cutscenes.focus_mode = Control.FOCUS_ALL
	_skip_cutscenes.button_pressed = Settings.get_skip_cutscenes()
	_skip_cutscenes.toggled.connect(func(on: bool) -> void:
		Settings.set_skip_cutscenes(on)
		UiCue.fire(&"ui_confirm"))
	box.add_child(_skip_cutscenes)
	ScrollCue.attach(scroll)
	return scroll


## 預設開、直接照鍵名存的開關。
func _saved_toggle(key: String) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = _text(key)
	toggle.tooltip_text = _text(key + "_hint")
	var raw: Variant = Settings.get_value(Settings.DISPLAY_SECTION, key, true)
	toggle.button_pressed = raw if raw is bool else true
	toggle.toggled.connect(func(on: bool) -> void:
		Settings.set_value(Settings.DISPLAY_SECTION, key, on)
		Settings.display_changed.emit())
	return toggle


## F11 或「恢復預設」改了全螢幕時，勾選框跟著更新（不重複觸發設定）。
func _sync_fullscreen() -> void:
	if is_instance_valid(_fullscreen):
		_fullscreen.set_pressed_no_signal(Settings.get_fullscreen())


func _sync_dash_silhouettes() -> void:
	if is_instance_valid(_dash_silhouettes):
		_dash_silhouettes.set_pressed_no_signal(Settings.get_dash_silhouettes())


## 打擊回饋強度滑桿：[設定鍵, 名稱, 提示]。
const FEEL_ROWS: Array[Array] = [
	["shake", "畫面震動", "命中和爆炸時畫面震動的強度。"],
	["hitstop", "命中停頓", "命中敵人時畫面停頓的長度。"],
	["particles", "粒子", "火花和碎片的數量。"],
]


func _build_feel_row(key: String, label: String, tooltip: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.tooltip_text = tooltip
	var name_label := UiKit.label(label, 12)
	name_label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_indent(name_label)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 10
	slider.custom_minimum_size = Vector2(260, 16)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	slider.tooltip_text = tooltip
	slider.value = roundf(Settings.get_feel_scale(key) * 100.0)
	slider.value_changed.connect(func(value: float) -> void:
		Settings.set_feel_scale(key, value / 100.0)
		_update_feel_label(key))
	row.add_child(slider)
	var value_label := UiKit.label("", 12, UiStyle.color(&"accent"))
	value_label.custom_minimum_size = Vector2(48, 0)
	row.add_child(value_label)
	_feel_sliders[key] = slider
	_feel_values[key] = value_label
	_update_feel_label(key)
	return row


func _update_feel_label(key: String) -> void:
	_feel_values[key].text = "%d%%" % roundi(Settings.get_feel_scale(key) * 100.0)


func _build_quality_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.tooltip_text = _text("quality_hint")
	var name_label := UiKit.label(_text("quality"), 12)
	name_label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_indent(name_label)
	row.add_child(name_label)
	_quality_option = OptionButton.new()
	_quality_option.focus_mode = Control.FOCUS_ALL
	_quality_option.custom_minimum_size = Vector2(120, 0)
	for tier in [LightQuality.Tier.HIGH, LightQuality.Tier.MEDIUM, LightQuality.Tier.LOW]:
		_quality_option.add_item(_text(QUALITY_COPY[tier]), tier)
		_quality_option.set_item_tooltip(_quality_option.item_count - 1, _quality_hint(tier))
	_quality_option.tooltip_text = _quality_hint(Settings.get_light_quality())
	_select_quality_item()
	_quality_option.item_selected.connect(_on_quality_selected)
	row.add_child(_quality_option)
	return row


func _quality_hint(tier: int) -> String:
	if Story.language != "ja" and Story.language != "en":
		return LightQuality.DESCRIPTIONS[tier]
	return _text(QUALITY_COPY[tier] + "_hint")


func _select_quality_item() -> void:
	_quality_option.select(_quality_option.get_item_index(Settings.get_light_quality()))


func _on_quality_selected(index: int) -> void:
	var tier := _quality_option.get_item_id(index)
	Settings.set_light_quality(tier)
	_quality_option.tooltip_text = _quality_hint(tier)
	_set_status(_quality_option.tooltip_text, UiStyle.color(&"accent"))


func _build_story_language_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var label := UiKit.label(_text("story_language"))
	_indent(label)
	row.add_child(label)
	_story_language_option = OptionButton.new()
	_story_language_option.focus_mode = Control.FOCUS_ALL
	_story_language_option.tooltip_text = _text("language_hint")
	for caption: String in ["繁體中文", "日本語", "English"]:
		_story_language_option.add_item(caption)
	_sync_story_language_selection()
	_story_language_option.item_selected.connect(func(index: int) -> void:
		if Settings.set_story_language(StoryLocale.LANGUAGES[index]):
			_set_status(_text("language_saved"), UiStyle.color(&"accent")))
	row.add_child(_story_language_option)
	return row


func _sync_story_language_selection() -> void:
	_story_language_option.select(maxi(0, StoryLocale.LANGUAGES.find(Settings.get_story_language())))


func _build_brightness_row() -> Control:
	var tooltip := _text("brightness_hint")
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.tooltip_text = tooltip
	var name_label := UiKit.label(_text("brightness"), 12)
	name_label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_indent(name_label)
	row.add_child(name_label)
	_brightness_slider = HSlider.new()
	_brightness_slider.min_value = 0
	_brightness_slider.max_value = 100
	_brightness_slider.step = 5
	_brightness_slider.custom_minimum_size = Vector2(260, 16)
	_brightness_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brightness_slider.focus_mode = Control.FOCUS_ALL
	_brightness_slider.tooltip_text = tooltip
	_brightness_slider.value = roundf(Settings.get_brightness() * 100.0)
	_brightness_slider.value_changed.connect(_on_brightness_changed)
	row.add_child(_brightness_slider)
	_brightness_value = UiKit.label("", 12, UiStyle.color(&"accent"))
	_brightness_value.custom_minimum_size = Vector2(48, 0)
	row.add_child(_brightness_value)
	_update_brightness_label()
	return row


func _on_brightness_changed(value: float) -> void:
	Settings.set_brightness(value / 100.0)
	_update_brightness_label()


func _update_brightness_label() -> void:
	_brightness_value.text = "%d%%" % roundi(Settings.get_brightness() * 100.0)


# ---------------------------------------------------------------------------
# 按鍵
# ---------------------------------------------------------------------------

func _build_bindings_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "按鍵"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 10)
	scroll.add_child(column)
	var grid := GridContainer.new()
	grid.columns = 2 + InputBindings.KEY_SLOTS
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 4)
	column.add_child(grid)

	var headers: Array[String] = [_text("binding_action")]
	for slot in InputBindings.KEY_SLOTS:
		headers.append(_text("binding_key") % (slot + 1))
	headers.append(_text("controller"))
	for i in headers.size():
		var head := UiKit.label(headers[i], 10, UiStyle.color(&"muted"))
		if i == 0:
			_indent(head)
		grid.add_child(head)

	for entry in InputBindings.ACTIONS:
		var action: StringName = entry["id"]
		var label := UiKit.label(InputBindings.action_label(action), 11)
		label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
		_indent(label)
		grid.add_child(label)
		for slot in InputBindings.KEY_SLOTS:
			grid.add_child(_make_binding_button(action, slot, _text("binding_key_hint")))
		grid.add_child(_make_binding_button(action, JOY_SLOT, _text("binding_pad_hint")))
	column.add_child(_hold_rules_block())
	ScrollCue.attach(scroll)
	return scroll


## 按住與連按的規則：標題一行，下面每條一句；文字在 _refresh_bindings 依目前裝置更新。
func _hold_rules_block() -> Control:
	var block := VBoxContainer.new()
	block.add_theme_constant_override(&"separation", 2)
	var title := UiKit.label(_text("hold"), 11, UiStyle.color(&"accent"))
	_indent(title)
	block.add_child(title)
	var rules := UiKit.label("", 11, UiStyle.color(&"muted"))
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_indent(rules)
	block.add_child(rules)
	_hold_rule_labels.append(rules)
	return block


func _build_controller_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "手把"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 10)
	scroll.add_child(box)
	box.add_child(_controller_row("aim_deadzone", _text("aim_deadzone"), _text("aim_deadzone_hint"), 10, 60))
	_controller_invert = CheckButton.new()
	_controller_invert.text = _text("invert")
	_controller_invert.tooltip_text = _text("invert_hint")
	_controller_invert.focus_mode = Control.FOCUS_ALL
	_controller_invert.button_pressed = InputBindings.get_invert_aim_y()
	_controller_invert.toggled.connect(InputBindings.set_invert_aim_y)
	box.add_child(_controller_invert)
	box.add_child(_controller_row("vibration_strength", _text("vibration"), _text("vibration_hint"), 0, 100))
	_controller_note = UiKit.label("", 11, UiStyle.color(&"muted"))
	_controller_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_controller_note)
	box.add_child(_hold_rules_block())
	ScrollCue.attach(scroll)
	return scroll


func _controller_row(key: String, title: String, hint: String, minimum: float, maximum: float) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	var label := UiKit.label(title, 12)
	label.custom_minimum_size.x = LABEL_WIDTH
	_indent(label)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 1
	slider.custom_minimum_size = Vector2(260, 16)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	slider.tooltip_text = hint
	slider.value = (InputBindings.get_aim_deadzone() if key == "aim_deadzone" else InputBindings.get_vibration_strength()) * 100.0
	slider.value_changed.connect(func(value: float) -> void:
		if key == "aim_deadzone":
			InputBindings.set_aim_deadzone(value / 100.0)
		else:
			InputBindings.set_vibration_strength(value / 100.0))
	row.add_child(slider)
	var value_label := UiKit.label("%d%%" % roundi(slider.value), 12, UiStyle.color(&"accent"))
	value_label.custom_minimum_size.x = 48
	row.add_child(value_label)
	_controller_sliders[key] = slider
	_controller_values[key] = value_label
	return row


func _sync_controller_options() -> void:
	for key: String in _controller_sliders:
		var value := InputBindings.get_aim_deadzone() if key == "aim_deadzone" else InputBindings.get_vibration_strength()
		_controller_sliders[key].set_value_no_signal(value * 100.0)
		_controller_values[key].text = "%d%%" % roundi(value * 100.0)
	_controller_invert.set_pressed_no_signal(InputBindings.get_invert_aim_y())


func _make_binding_button(action: StringName, slot: int, tooltip: String) -> Button:
	var button := UiKit.button("", _begin_capture.bind(action, slot), tooltip)
	button.custom_minimum_size = Vector2(BINDING_WIDTH, 0)
	_binding_buttons[_binding_key(action, slot)] = button
	return button


func _binding_key(action: StringName, slot: int) -> String:
	return "%s:%d" % [action, slot]


func _text(key: String) -> String:
	var language := Story.language
	return COPY[key][1 if language == "ja" else 2 if language == "en" else 0]


func _refresh_bindings() -> void:
	_controller_note.text = InputBindings.format(_text("note")) % [
		ScrollCue.instruction(Story.language), InputBindings.joy_label(&"ui_cancel")]
	var rules := Hud.hold_rules()
	for label in _hold_rule_labels:
		label.text = rules
	for entry in InputBindings.ACTIONS:
		var action: StringName = entry["id"]
		for slot in InputBindings.KEY_SLOTS:
			_binding_buttons[_binding_key(action, slot)].text = InputBindings.code_label(InputBindings.get_code(action, slot))
		_binding_buttons[_binding_key(action, JOY_SLOT)].text = InputBindings.joy_label(action)
	# 拿手把的人按不到 F11。
	_fullscreen.tooltip_text = "" if InputBindings.using_gamepad else _text("fullscreen_hint")
	if _fullscreen.has_focus():
		_show_control_hint(_fullscreen)
	_refresh_capture_prompt()


func _refresh_capture_prompt() -> void:
	if not _capturing:
		return
	_binding_buttons[_binding_key(_capture_action, _capture_slot)].text = _text("waiting")
	if not _capture_error.is_empty():
		_set_status(_capture_error, UiStyle.color(&"danger"))
		return
	var cancel_button := InputBindings.joy_label(&"ui_cancel")
	if _capture_slot == JOY_SLOT:
		_set_status(_text("capture_pad") % cancel_button, UiStyle.color(&"accent"))
	else:
		_set_status(_text("capture_key") % cancel_button, UiStyle.color(&"accent"))


func _begin_capture(action: StringName, slot: int) -> void:
	_cancel_capture()
	_capturing = true
	_capture_action = action
	_capture_slot = slot
	_refresh_capture_prompt()


func _cancel_capture() -> void:
	if not _capturing:
		return
	_capturing = false
	_capture_error = ""
	_cancel_hold_pressed = false
	_cancel_hold.stop()
	_refresh_bindings()
	_set_status(_text("binding_cancel"))


func _input(event: InputEvent) -> void:
	AimInput.observe(event)
	if not _capturing:
		if event.is_action_pressed(&"ui_cancel"):
			close()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"inventory_prev_tab") or event.is_action_pressed(&"inventory_next_tab"):
			var step := -1 if event.is_action_pressed(&"inventory_prev_tab") else 1
			_tabs.current_tab = posmod(_tabs.current_tab + step, _tabs.get_tab_count())
			get_viewport().set_input_as_handled()
		else:
			var direction := 0
			if event.is_action_pressed(&"aim_down") or event.is_action_pressed(&"ui_page_down"):
				direction = 1
			elif event.is_action_pressed(&"aim_up") or event.is_action_pressed(&"ui_page_up"):
				direction = -1
			if direction != 0:
				var scroll := _tabs.get_tab_control(_tabs.current_tab) as ScrollContainer
				if ScrollCue.step(scroll, direction):
					get_viewport().set_input_as_handled()
		return
	if event is InputEventAction:
		# 類比導航轉出的邏輯事件不能移走改鍵視窗焦點。
		get_viewport().set_input_as_handled()
		return
	var pressed_key: bool = event is InputEventKey and event.is_pressed() and not event.is_echo()
	var pressed_mouse: bool = event is InputEventMouseButton and event.is_pressed()
	if pressed_key or pressed_mouse:
		get_viewport().set_input_as_handled()
		_capture_code(InputBindings.code_from_event(event))
	elif event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		var button := event as InputEventJoypadButton
		if button.button_index == JOY_BUTTON_B:
			if _capture_slot != JOY_SLOT and button.pressed:
				_cancel_capture()
			elif button.pressed:
				_cancel_hold_pressed = true
				_cancel_hold.start()
			elif _cancel_hold_pressed:
				_cancel_hold_pressed = false
				_cancel_hold.stop()
				_capture_joy(button.button_index)
		elif button.pressed and _capture_slot == JOY_SLOT:
			_capture_joy(button.button_index)


func _capture_joy(button: int) -> void:
	var reason := InputBindings.joy_binding_error(_capture_action, button)
	if not reason.is_empty():
		_capture_error = reason
		_refresh_capture_prompt()
		return
	_finish_capture(InputBindings.set_joy_button(_capture_action, button))


func _capture_code(code: int) -> void:
	if code == KEY_ESCAPE:
		_cancel_capture()
		return
	if _capture_slot == JOY_SLOT or code == InputBindings.NONE:
		return
	if code == KEY_BACKSPACE:
		_finish_capture(InputBindings.set_code(_capture_action, _capture_slot, InputBindings.NONE))
		return
	var reason := InputBindings.key_binding_error(_capture_action, _capture_slot, code)
	if not reason.is_empty():
		_capture_error = reason
		_refresh_capture_prompt()
		return
	_finish_capture(InputBindings.set_code(_capture_action, _capture_slot, code))


func _finish_capture(swapped: StringName) -> void:
	var action := _capture_action
	_capturing = false
	_capture_error = ""
	_cancel_hold_pressed = false
	_cancel_hold.stop()
	_refresh_bindings()
	var message := _text("binding_updated") % InputBindings.action_label(action)
	if swapped != &"":
		message += _text("binding_swapped") % InputBindings.action_label(swapped)
	_set_status(message, UiStyle.color(&"accent"))
	UiCue.fire(&"ui_confirm")


# ---------------------------------------------------------------------------

func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_button.text = _text("reset_confirm")
		_reset_button.add_theme_color_override(&"font_color", UiStyle.color(&"accent"))
		_set_status(_text("reset_ask"), UiStyle.color(&"accent"))
		return
	_disarm_reset()
	_reset_current_tab()


func _disarm_reset() -> void:
	if not _reset_armed or _reset_button == null:
		return
	_reset_armed = false
	_reset_button.text = _text("reset")
	_reset_button.remove_theme_color_override(&"font_color")


func _reset_current_tab() -> void:
	_cancel_capture()
	if _tabs.current_tab == 0:
		Settings.reset_audio()
		for bus: StringName in _sliders.keys():
			_sliders[bus].set_value_no_signal(roundf(Settings.get_volume(bus) * 100.0))
			_update_volume_label(bus)
		_set_status(_text("reset_audio"), UiStyle.color(&"accent"))
	elif _tabs.current_tab == 1:
		InputBindings.reset_to_defaults()
		_set_status(_text("reset_bindings"), UiStyle.color(&"accent"))
	elif _tabs.current_tab == 3:
		InputBindings.set_aim_deadzone(InputBindings.AIM_DEADZONE_DEFAULT)
		InputBindings.set_invert_aim_y(false)
		InputBindings.set_vibration_strength(1.0)
		_set_status(_text("reset_controller"), UiStyle.color(&"accent"))
	elif _tabs.current_tab == 4:
		Settings.reset_gameplay()
		_fight_camera.set_pressed_no_signal(false)
		for key: String in _quest_toggles:
			_quest_toggles[key].set_pressed_no_signal(true)
		_skip_cutscenes.set_pressed_no_signal(Settings.get_skip_cutscenes())
		_damage_numbers.set_pressed_no_signal(Settings.get_damage_numbers())
		_set_status(_text("reset_gameplay"), UiStyle.color(&"accent"))
	else:
		Settings.reset_display()
		_torn_clothes.set_pressed_no_signal(true)
		_blood.set_pressed_no_signal(true)
		_sync_story_language_selection()
		_hud_auto_hide.set_pressed_no_signal(Settings.get_hud_auto_hide())
		_hud_full.set_pressed_no_signal(Settings.get_hud_density() == HudRules.FULL)
		_sync_fullscreen()
		_brightness_slider.set_value_no_signal(roundf(Settings.get_brightness() * 100.0))
		_update_brightness_label()
		_select_quality_item()
		_reduce_flashes.set_pressed_no_signal(Settings.get_reduce_flashes())
		_reduce_ui_motion.set_pressed_no_signal(Settings.get_reduce_ui_motion())
		_sync_dash_silhouettes()
		_smooth_font.set_pressed_no_signal(Settings.get_ui_font() == "smooth")
		_text_scale_option.select(1 if Settings.get_ui_text_scale() > 1.1 else 0)
		_text_speed_option.select(Settings.get_text_speed())
		_zoom_pulse.set_pressed_no_signal(Settings.get_zoom_pulse())
		for key: String in _feel_sliders.keys():
			_feel_sliders[key].set_value_no_signal(roundf(Settings.get_feel_scale(key) * 100.0))
			_update_feel_label(key)
		_quality_option.tooltip_text = _quality_hint(Settings.get_light_quality())
		_set_status(_text("reset_display"), UiStyle.color(&"accent"))


func _set_status(text: String, color := UiStyle.color(&"muted")) -> void:
	_status.text = text
	_status.add_theme_color_override(&"font_color", color)


func _focus_first() -> void:
	var page := _tabs.get_current_tab_control()
	if page == null:
		return
	for control: Control in page.find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL:
			control.grab_focus()
			return


static func _indent(label: Label) -> void:
	if _indent_box == null:
		_indent_box = StyleBoxEmpty.new()
		_indent_box.content_margin_left = ROW_INDENT
	label.add_theme_stylebox_override(&"normal", _indent_box)
