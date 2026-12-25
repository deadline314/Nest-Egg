class_name UiKitSuite
extends TestSuite
## 介面共用元件（NE-35）：字體與備援、字級、分段條、按鈕、橫幅、主題覆蓋。


func run() -> void:
	_test_font()
	_test_font_switch_keeps_shaped_glyphs_alive()
	_test_phrases_stay_whole()
	_test_sizes()
	_test_small_heavy_text()
	await _test_kept_tail()
	await _test_widgets()
	_test_item_icon_density()
	_test_theme()
	await _test_accessibility()


func _test_accessibility() -> void:
	var previous_scale := Settings.get_ui_text_scale()
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_ui_text_scale(1.0)
	var root := UiKit.full_rect_root(runner)
	var label := UiKit.label("長篇任務目標，放大後仍能閱讀")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size = Vector2(160, 60)
	root.add_child(label)
	await frames(2)
	var original_height := label.get_minimum_size().y
	Settings.set_ui_text_scale(1.2)
	await frames(2)
	check(label.get_theme_font_size(&"font_size") == 13, "文字放大即時更新已開啟的標籤")
	check(UiKit.theme().default_font_size == 13 and label.get_minimum_size().y >= original_height, "放大同步主題並重新計算文字版面")
	Settings.set_value(Settings.DISPLAY_SECTION, "ui_text_scale", "broken")
	check(Settings.get_ui_text_scale() == 1.0, "損毀的文字大小退回標準")
	Settings.set_ui_text_scale(INF)
	check(Settings.get_ui_text_scale() == 1.0, "無限大的文字設定退回標準")
	Settings.set_reduce_ui_motion(true)
	label.modulate.a = 0.0
	UiMotion.stagger_in([label])
	check(label.modulate.a == 1.0 and not label.has_meta(UiMotion.TWEEN_META), "減少動態直接顯示而不建立滑入動畫")
	UiMotion.count_up(label, 0, 120, 0.5)
	check(label.text == "120", "減少動態直接顯示最終數值")
	# 分頁滑入（NE-389）：減少動態時直接到位；正常時從移動方向滑回原位，連續呼叫以最後一次為準。
	var home := label.position
	UiMotion.slide_in(label, Vector2(UiMotion.SLIDE_DISTANCE, 0.0))
	check(label.position == home and label.modulate.a == 1.0 and not label.has_meta(UiMotion.TWEEN_META), "減少動態時分頁內容直接到位")
	Settings.set_reduce_ui_motion(false)
	UiMotion.slide_in(label, Vector2(UiMotion.SLIDE_DISTANCE, 0.0))
	check(is_equal_approx(label.position.x, home.x + UiMotion.SLIDE_DISTANCE) and label.modulate.a == 0.0, "分頁內容從移動的方向進來")
	UiMotion.slide_in(label, Vector2(-UiMotion.SLIDE_DISTANCE, 0.0))
	check(is_equal_approx(label.position.x, home.x - UiMotion.SLIDE_DISTANCE), "連續切換時以最後一次為準，不從滑到一半的位置起算")
	await motion(UiStyle.duration("enter") + 0.12)
	check(label.position.is_equal_approx(home) and is_equal_approx(label.modulate.a, 1.0) and not label.has_meta(UiMotion.TWEEN_META),
			"滑入結束後回到原位、完全顯示，不殘留位移或半透明")
	check(UiStyle.duration("enter") <= 0.15, "分頁滑入在 150 毫秒內完成")
	UiMotion.slide_in(label, Vector2(NAN, 0.0))
	check(label.position.is_equal_approx(home) and label.modulate.a == 1.0, "無效的位移直接顯示")
	Settings.set_reduce_ui_motion(true)
	var button := UiKit.button("確認", Callable())
	root.add_child(button)
	button.grab_focus()
	await frames(2)
	check(button.has_focus(), "減少動態時焦點照樣立刻到位")
	Settings.set_value(Settings.DISPLAY_SECTION, "reduce_ui_motion", "broken")
	check(not Settings.get_reduce_ui_motion(), "損毀的介面動態設定退回預設")
	Settings.set_ui_text_scale(previous_scale)
	Settings.set_reduce_ui_motion(previous_motion)
	root.queue_free()
	await frames(2)


func _test_item_icon_density() -> void:
	for key in ["med_injector", "shield_cell", "ch1_data_disk", "ch1_grey_cloth", "doc_flyer", "doc_notice", "doc_log", "doc_news", "doc_stub", "credits_small", "credits_large", "boat_coin", "pistol", "mono_dagger"]:
		var texture := ItemIcons.item_hd(key)
		check(texture != null and texture.get_size() == Vector2.ONE * (384 if key in ["pistol", "mono_dagger"] else 768), "native detail density: " + key)
	var rifle := load("res://data/weapons/rifle.tres") as WeaponData
	check(ItemIcons.for_weapon_hd(null) == null and ItemIcons.for_weapon_hd(rifle) == null, "unsupported details safely use the existing card fallback")
	for path in ["res://data/weapons/pistol.tres", "res://data/weapons/melee/melee_dagger.tres"]:
		var weapon := load(path) as WeaponData
		check(ItemIcons.for_weapon_hd(weapon) != null and ItemIcons.for_weapon(weapon).get_size() == Vector2(32,32), "weapon artwork is connected through weapon data: " + path)


func _test_font() -> void:
	var previous := Settings.get_ui_font()
	UiKit.set_font_language("zh")
	Settings.set_ui_font("smooth")
	var font := UiKit.font()
	check(font is FontVariation, "公開的字型是一層 FontVariation（切換樣式時所有使用者一起換）")
	var base := (font as FontVariation).base_font
	check(base is FontFile, "專案字體載入成功（FontFile）")
	check(base.get_fallbacks().size() >= 1, "專案字體有系統備援")
	check(font.has_char("回".unicode_at(0)) and font.has_char("溯".unicode_at(0)), "字體含常用劇情字")
	check(FileAccess.file_exists("res://art/fonts/OFL-Cubic11.txt") and FileAccess.file_exists("res://art/fonts/OFL-NotoSansTC.txt"), "兩種字體的授權文件都存在")
	# 樣式：預設平滑，可切到像素；亂寫的樣式退回預設；已經拿著字型的標籤立刻跟著換
	Settings.set_ui_font("smooth")
	check(Settings.get_ui_font() == "smooth" and UiKit.font_style() == "smooth", "預設是平滑字型")
	var smooth_base := (UiKit.font() as FontVariation).base_font
	check(smooth_base.get_font_name() == "Nest Egg Text TC", "繁中平滑樣式使用 Nest Egg Text TC")
	for letter in "鷺凜聽擊倉護頭，×":
		check(smooth_base.has_char(letter.unicode_at(0)), "主要繁中文字形可直接讀取：" + letter)
	for letter in "鷺凜告清值真教":
		check(smooth_base.has_char(letter.unicode_at(0)), "原始字型漏掉的常用字已補齊：" + letter)
	UiKit.set_font_language("ja")
	var japanese := (font as FontVariation).base_font
	check(japanese.get_font_name() == "Nest Egg Text JP" and japanese.has_char("撃".unicode_at(0)), "日文使用有在地字形的同一家族")
	UiKit.set_font_language("zh")
	var label := Label.new()
	label.add_theme_font_override(&"font", UiKit.font())
	var smooth_width := label.get_theme_font(&"font").get_string_size("水位又上來了", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
	Settings.set_ui_font("pixel")
	check(UiKit.font_style() == "pixel" and (UiKit.font() as FontVariation).base_font != smooth_base, "切到像素字之後底層字型換掉")
	var pixel_width := label.get_theme_font(&"font").get_string_size("水位又上來了", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
	check(smooth_width <= pixel_width + 0.01, "平滑字型的中文不比像素字寬（原本排得下的版面不會爆：%.0f vs %.0f）" % [smooth_width, pixel_width])
	Settings.set_value(Settings.DISPLAY_SECTION, "ui_font", "no_such_style")
	check(Settings.get_ui_font() == UiKit.DEFAULT_FONT_STYLE and UiKit.font_style() == UiKit.DEFAULT_FONT_STYLE, "設定裡寫了不存在的字型樣式時退回預設")
	label.free()
	Settings.set_ui_font(previous)
	Settings.reset_display()
	check(Settings.get_ui_font() == UiKit.DEFAULT_FONT_STYLE, "恢復顯示預設也會把字型改回預設")
	UiKit.set_font_language(Story.language)
	check(FileAccess.file_exists("res://art/fonts/OFL-GlowSans.txt"), "字型套件附上開放授權")


func _test_font_switch_keeps_shaped_glyphs_alive() -> void:
	var previous := Settings.get_ui_font()
	Settings.set_ui_font("smooth")
	UiKit.set_font_language("ja")
	var server := TextServerManager.get_primary_interface()
	var japanese_rid: RID = UiKit.font().get_rids()[0]
	var shaped := server.create_shaped_text()
	check(server.shaped_text_add_string(shaped, "任務", [japanese_rid], UiKit.FS_BODY),
		"以日文字型排版後可保留已在繪製佇列中的字形")
	server.shaped_text_shape(shaped)

	UiKit.set_font_language("zh")
	Settings.set_ui_font("pixel")
	check(server.has(japanese_rid),
		"切換語言與樣式時保留前一幀仍會使用的字形 RID")
	check(server.shaped_text_is_ready(shaped), "既有排版在字型切換後仍可繪製")

	Settings.set_ui_font("smooth")
	UiKit.set_font_language("ja")
	check(UiKit.font().get_rids()[0] == japanese_rid,
		"切回已用過的字型時重用字形快取")
	server.free_rid(shaped)
	UiKit.set_font_language(Story.language)
	Settings.set_ui_font(previous)


## 短標題用像素字；整句當標題時用加粗的內文字。
func _test_small_heavy_text() -> void:
	var title := UiKit.screen_title("暫停")
	var heading := UiKit.heavy(UiKit.heading("從這一區開頭重來"))
	var sentence := UiKit.heavy(UiKit.label("轉床費用是 600 信用點。", UiKit.FS_TITLE))
	check(title.get_theme_font(&"font") != UiStyle.strong_font() and heading.get_theme_font(&"font") != UiStyle.strong_font()
		and sentence.get_theme_font(&"font") == UiStyle.strong_font(), "screen titles use the pixel face, sentences the bold body face")
	for l: Label in [title, heading, sentence]:
		l.free()


## 句尾一兩個字不單獨掉到下一行：各種寬度下，最後一行至少有 TAIL_CHARS 個字。
func _test_kept_tail() -> void:
	for text: String in ["回櫃台看老K坐好了沒，陪他坐一會兒。", "聽老K說需要什麼，再到浴室幫他。", "扉を破るための散弾銃。近いほど痛い。"]:
		var label := UiKit.label(UiKit.keep_tail(text), UiKit.FS_BODY)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		runner.add_child(label)
		var shortest := 99
		for width in range(90, 200, 5):
			label.size = Vector2(width, 80)
			await runner.get_tree().process_frame
			if label.get_line_count() < 2:
				continue
			var visible := text.length() + UiKit.TAIL_CHARS - 1
			var last := 0
			for i in range(visible - 1, -1, -1):
				if label.text[i] == UiKit.WORD_JOINER:
					continue
				if label.get_character_bounds(i).position.y < label.get_character_bounds(visible - 1).position.y - 2.0:
					break
				last += 1
			shortest = mini(shortest, last)
		check(shortest >= UiKit.TAIL_CHARS and shortest < 99, "the last line of 「%s」 keeps at least %d characters (%d)" % [text, UiKit.TAIL_CHARS, shortest])
		label.free()
	check(UiKit.keep_tail("Stay with him for a while.") == "Stay with him for a while." and UiKit.keep_tail("短句。") == "短句。", "Latin and short lines are left alone")


func _test_phrases_stay_whole() -> void:
	var joined := UiKit.keep_phrases("水位漲了，走。")
	check(joined.replace(UiKit.WORD_JOINER, "") == "水位漲了，走。" and joined.contains("，走") and joined.contains("水" + UiKit.WORD_JOINER + "位"), "Chinese breaks only after punctuation")
	check(UiKit.keep_phrases("The rain, again.") == "The rain, again.", "Latin text is left alone")


func _test_sizes() -> void:
	check(UiKit.snap_size(9) == UiKit.FS_BODY and UiKit.snap_size(12) == UiKit.FS_BODY, "小字級吸附到內文")
	check(UiKit.snap_size(18) == UiKit.FS_TITLE, "中字級吸附到標題")
	check(UiKit.snap_size(34) == UiKit.FS_DISPLAY, "大字級吸附到大標")
	var label := UiKit.label("測試", 14)
	check(label.get_theme_font_size(&"font_size") == UiKit.FS_BODY, "label() 套用吸附後的字級")
	label.free()


func _test_widgets() -> void:
	var root := UiKit.full_rect_root(runner)
	var bar := SegmentBar.new()
	bar.segments = 10
	bar.size = Vector2(100, 6)
	root.add_child(bar)
	bar.set_ratio(0.5)
	check(is_equal_approx(bar.ratio(), 0.5), "分段條記住數值")
	bar.set_ratio(2.0)
	check(is_equal_approx(bar.ratio(), 1.0), "分段條數值夾在 0 到 1")
	bar.set_ratio(0.2)
	await frames(3)
	check(bar.is_processing(), "數值下降時殘影動畫啟動")
	bar.trail_hold = 0.0
	bar.trail_fade = 0.05
	await runner.get_tree().create_timer(0.4).timeout
	check(not bar.is_processing(), "殘影結束後停止每影格更新")

	var button := UiKit.button("測試", Callable(), "一句重點")
	check(button is UiButton and button.tooltip_text == "一句重點", "按鈕為共用元件並帶提示")
	root.add_child(button)
	var pressed_count := [0]
	button.pressed.connect(func() -> void: pressed_count[0] += 1)
	button.pressed.emit()
	await frames(2)
	check(pressed_count[0] == 1, "按鈕確認訊號正常")
	button.disabled = true
	await frames(2)
	check(button.disabled, "按鈕可禁用")

	var banner := UiBanner.new()
	root.add_child(banner)
	banner.show_text("取得：醫療包", UiBanner.Kind.ITEM, 0.2)
	await frames(8)
	check(banner.is_showing(), "橫幅滑入後可見")
	await runner.get_tree().create_timer(0.8).timeout
	check(not banner.is_showing(), "橫幅停留後自動退場")
	banner.show_text("保存失敗樣本", UiBanner.Kind.WARNING, 5.0)
	await frames(2)
	check(not banner.dismiss_text("舊提示") and banner._label.text == "保存失敗樣本" and banner.is_showing(), "不相符的撤回不改變仍有效橫幅")
	banner.show_text("另一則仍有效提示", UiBanner.Kind.INFO, 5.0)
	await frames(2)
	check(not banner.dismiss_text("保存失敗樣本") and banner._label.text == "另一則仍有效提示" and banner.is_showing(), "撤回舊提示不會清掉後來接手的新提示")
	check(banner.dismiss_text("另一則仍有效提示") and not banner.is_showing() and banner._label.text.is_empty(), "只撤回指定提示並立即釋放閱讀區")
	await frames(2)
	check(not banner.is_showing() and banner.prompt_obstacle_rect().has_area() == false, "撤回後原Tween不會讓橫幅或版面占位復活")

	var original := InputBindings.get_code(&"interact", 0)
	var old_gamepad := InputBindings.using_gamepad
	var old_device := InputBindings.active_device
	InputBindings._set_device(false)
	var instruction := "{interact} 放下"
	banner.show_text(instruction, UiBanner.Kind.INFO, 1.0)
	var tween := banner._tween
	check(banner._label.text == InputBindings.format(instruction), "橫幅直接顯示目前的鍵盤按鍵")
	InputBindings._set_device(true, 0)
	check(banner._label.text == InputBindings.format(instruction) and banner._tween == tween, "手把接手時更新按鍵並保留橫幅時間")
	InputBindings._set_device(false)
	InputBindings.set_code(&"interact", 0, KEY_KP_7)
	check(banner._label.text == InputBindings.format(instruction) and banner._tween == tween, "改鍵更新同一個橫幅")
	check(banner.dismiss_text(instruction) and banner._label.text.is_empty(), "改鍵後仍可用原訊息撤回自己的橫幅")
	InputBindings.set_code(&"interact", 0, original)
	InputBindings._set_device(old_gamepad, old_device)

	root.queue_free()
	await frames(2)


## 每一套樣式的共用主題（NE-611）：選到的一列沒有框、字和底分得開；平常只有字；換樣式後主題跟著重建。
func _test_theme() -> void:
	for look: String in ["green", "neon", "signal", "duet"]:
		UiStyle.override_look(look)
		var theme := UiKit.theme()
		var what := look
		var chosen := theme.get_stylebox(&"focus", &"Button")
		check(theme.get_color(&"font_focus_color", &"Button") == UiStyle.color(&"on") and theme.get_color(&"font_color", &"Button") == UiStyle.color(&"ink"), "%s：按鈕的字用這套樣式的顏色" % what)
		var bar := chosen as StyleBoxFlat
		if UiFx.on():
			var stops := bar == null or (bar.bg_color != UiStyle.color(&"danger") and bar.get_border_width_min() == 0)
			check(stops, "%s：選到的一列沒有框、不是危險的紅" % what)
		else:
			check(bar != null and bar.bg_color == UiStyle.color(&"accent") and bar.get_border_width_min() == 0 and UiStyle.color(&"on") == UiStyle.color(&"panel"), "%s：選到的一列整列反白，沒有框" % what)
		check(theme.get_stylebox(&"normal", &"Button") is StyleBoxEmpty, "%s：平常的按鈕只有字" % what)
		var tab := Button.new()
		FlatStyle.tab(tab, false)
		check((tab.get_theme_stylebox(&"focus") is StyleBoxEmpty) == UiFx.on(), "%s：分頁選到時的底由同一套樣式畫" % what)
		tab.free()
	UiStyle.override_look("")
	var t := UiKit.theme()
	check(t.has_icon(&"checked", &"CheckButton"), "勾選框有圖示")
	check(t.default_font_size == UiKit.FS_BODY, "預設字級為內文字級")
