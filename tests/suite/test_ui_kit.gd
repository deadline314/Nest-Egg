class_name UiKitSuite
extends TestSuite
## 介面共用元件（NE-35）：字體與備援、字級、切角外框、分段條、按鈕、橫幅、主題覆蓋。


func run() -> void:
	_test_font()
	_test_font_switch_keeps_shaped_glyphs_alive()
	_test_sizes()
	_test_small_heavy_text()
	await _test_kept_tail()
	await _test_widgets()
	await _test_item_icon_density()
	_test_theme()
	_test_pixel_geometry()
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
	await runner.get_tree().create_timer(UiStyle.duration("enter") + 0.12).timeout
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
	check(button._marker == 1.0 and button._marker_tween == null, "減少動態保留靜態焦點提示")
	Settings.set_value(Settings.DISPLAY_SECTION, "reduce_ui_motion", "broken")
	check(not Settings.get_reduce_ui_motion(), "損毀的介面動態設定退回預設")
	Settings.set_ui_text_scale(previous_scale)
	Settings.set_reduce_ui_motion(previous_motion)
	root.queue_free()
	await frames(2)


func _test_item_icon_density() -> void:
	var plate := IconPlate.new()
	runner.add_child(plate)
	await frames(2)
	for key in ["med_injector", "shield_cell", "ch1_data_disk", "ch1_grey_cloth", "doc_flyer", "doc_notice", "doc_log", "doc_news", "doc_stub", "credits_small", "credits_large", "boat_coin", "pistol", "mono_dagger"]:
		var texture := ItemIcons.item_hd(key)
		check(texture != null and texture.get_size() == Vector2(384,384), "native detail density: " + key)
		plate.show_icon(texture, 1, Palette.CYAN, false, true)
		check(plate.display_size() == Vector2(96,96), "HD artwork fits the existing detail plate: " + key)
	plate.show_icon(ItemIcons.item("med_injector"), 3, Palette.CYAN, false)
	check(plate.display_size() == Vector2(96,96) and plate.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "legacy fallback keeps its original size and filtering")
	var rifle := load("res://data/weapons/rifle.tres") as WeaponData
	check(ItemIcons.for_weapon_hd(null) == null and ItemIcons.for_weapon_hd(rifle) == null, "unsupported details safely use the existing card fallback")
	for path in ["res://data/weapons/pistol.tres", "res://data/weapons/melee/melee_dagger.tres"]:
		var weapon := load(path) as WeaponData
		check(ItemIcons.for_weapon_hd(weapon) != null and ItemIcons.for_weapon(weapon).get_size() == Vector2(32,32), "weapon artwork is connected through weapon data: " + path)
	plate.queue_free()
	await frames(2)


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
	var display := UiKit.special_font(&"display") as FontVariation
	var numbers := UiKit.special_font(&"readout") as FontVariation
	check(display.base_font.get_font_name() == "Nest Egg Tech" and numbers.base_font.get_font_name() == "Nest Egg Tech",
		"外文標題與讀數使用同一家族的方角字型")
	var sign_face := UiKit.special_font(&"title") as FontVariation
	check(sign_face.base_font.get_font_name() == "Nest Egg Sign TC", "標題使用招牌字型")
	for letter in "鷺凜告清值真教":
		check(smooth_base.has_char(letter.unicode_at(0)) and sign_face.has_char(letter.unicode_at(0)),
			"原始字型漏掉的常用字已補齊：" + letter)
	var digits := numbers.get_string_size("0011", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	check(is_equal_approx(digits, numbers.get_string_size("8877", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x), "數值變動時讀數寬度固定")
	UiKit.set_font_language("ja")
	var japanese := (font as FontVariation).base_font
	check(japanese.get_font_name() == "Nest Egg Text JP" and japanese.has_char("撃".unicode_at(0)), "日文使用有在地字形的同一家族")
	check(UiKit.special_font(&"display") == display and display.base_font.get_fallbacks()[0] == japanese,
		"切換語言保留已顯示的標題字型物件並同步備援")
	UiKit.set_font_language("zh")
	var label := Label.new()
	label.add_theme_font_override(&"font", UiKit.font())
	var smooth_width := label.get_theme_font(&"font").get_string_size("水位又上來了", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
	Settings.set_ui_font("pixel")
	check(UiKit.font_style() == "pixel" and (UiKit.font() as FontVariation).base_font != smooth_base, "切到像素字之後底層字型換掉")
	check(numbers.base_font == display.base_font and display.base_font == (font as FontVariation).base_font,
		"像素模式保留統一樣式，標題與讀數一同切換")
	var pixel_width := label.get_theme_font(&"font").get_string_size("水位又上來了", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
	check(smooth_width <= pixel_width + 0.01, "平滑字型的中文不比像素字寬（原本排得下的版面不會爆：%.0f vs %.0f）" % [smooth_width, pixel_width])
	Settings.set_value(Settings.DISPLAY_SECTION, "ui_font", "no_such_style")
	check(Settings.get_ui_font() == UiKit.DEFAULT_FONT_STYLE and UiKit.font_style() == UiKit.DEFAULT_FONT_STYLE, "設定裡寫了不存在的字型樣式時退回預設")
	label.free()
	Settings.set_ui_font(previous)
	Settings.reset_display()
	check(Settings.get_ui_font() == UiKit.DEFAULT_FONT_STYLE, "恢復顯示預設也會把字型改回預設")
	UiKit.set_font_language(Story.language)
	check(FileAccess.file_exists("res://art/fonts/OFL-GlowSans.txt") and FileAccess.file_exists("res://art/fonts/OFL-WD-XL-Lubrifont.txt")
		and FileAccess.file_exists("res://art/fonts/OFL-ChakraPetch.txt"), "字型套件附上開放授權")


func _test_font_switch_keeps_shaped_glyphs_alive() -> void:
	var previous := Settings.get_ui_font()
	Settings.set_ui_font("smooth")
	UiKit.set_font_language("ja")
	var server := TextServerManager.get_primary_interface()
	var japanese_rid: RID = UiKit.font().get_rids()[0]
	var display_rid: RID = UiKit.special_font(&"display").get_rids()[0]
	var shaped := server.create_shaped_text()
	check(server.shaped_text_add_string(shaped, "任務", [japanese_rid], UiKit.FS_BODY),
		"以日文字型排版後可保留已在繪製佇列中的字形")
	server.shaped_text_shape(shaped)

	UiKit.set_font_language("zh")
	Settings.set_ui_font("pixel")
	check(server.has(japanese_rid) and server.has(display_rid),
		"切換語言與樣式時保留前一幀仍會使用的字形 RID")
	check(server.shaped_text_is_ready(shaped), "既有排版在字型切換後仍可繪製")

	Settings.set_ui_font("smooth")
	UiKit.set_font_language("ja")
	check(UiKit.font().get_rids()[0] == japanese_rid and UiKit.special_font(&"display").get_rids()[0] == display_rid,
		"切回已用過的字型時重用字形快取")
	server.free_rid(shaped)
	UiKit.set_font_language(Story.language)
	Settings.set_ui_font(previous)


## 招牌字筆畫密：16 px 以下的標籤改用加粗的內文字，大標題才用招牌字。
func _test_small_heavy_text() -> void:
	var small := UiKit.heavy(UiKit.label("圖鑑", UiKit.FS_BODY))
	var heading := UiKit.heavy(UiKit.heading("重新開始區域"))
	var big := UiKit.heavy(UiKit.label("暫停", UiKit.FS_TITLE))
	check(small.get_theme_font(&"font") == UiStyle.strong_font() and heading.get_theme_font(&"font") == UiStyle.strong_font()
		and big.get_theme_font(&"font") != UiStyle.strong_font(), "small labels use the bold body face, titles keep the sign face")
	var sentence := UiKit.heavy(UiKit.label("轉床費用是 600 信用點。", UiKit.FS_TITLE))
	check(sentence.get_theme_font(&"font") == UiStyle.strong_font(), "a full sentence used as a title takes the bold body face")
	for l: Label in [small, heading, big, sentence]:
		l.free()


## 句尾一兩個字不單獨掉到下一行：各種寬度下，最後一行至少有 TAIL_CHARS 個字。
func _test_kept_tail() -> void:
	for text: String in ["回櫃台確認老 K 安全，陪他坐一會兒。", "聽老 K 說需要什麼，再到浴室幫他。", "扉を破るための散弾銃。近いほど痛い。"]:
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


func _test_sizes() -> void:
	check(UiKit.snap_size(9) == UiKit.FS_BODY and UiKit.snap_size(12) == UiKit.FS_BODY, "小字級吸附到內文")
	check(UiKit.snap_size(18) == UiKit.FS_TITLE, "中字級吸附到標題")
	check(UiKit.snap_size(34) == UiKit.FS_DISPLAY, "大字級吸附到大標")
	var label := UiKit.label("測試", 14)
	check(label.get_theme_font_size(&"font_size") == UiKit.FS_BODY, "label() 套用吸附後的字級")
	label.free()


func _test_widgets() -> void:
	var root := UiKit.full_rect_root(runner)
	# 切角外框的所有變化都能畫出來（不報錯、尺寸極小時安全略過）。
	for variant in 5:
		var box := ChamferBox.make(Palette.UI_PANEL, Palette.CYAN, 4)
		box.bracket = Palette.CYAN
		box.scanlines = 0.1
		box.glow = Color(Palette.CYAN, 0.1)
		box.dashed = variant == 1
		box.open_bottom = variant == 2
		box.corners = ChamferBox.Corner.TOP if variant == 3 else ChamferBox.Corner.ALL
		var panel := Panel.new()
		panel.add_theme_stylebox_override(&"panel", box)
		panel.size = Vector2(2, 2) if variant == 4 else Vector2(80, 30)
		root.add_child(panel)
	await frames(2)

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

	var hint := UiHint.new()
	root.add_child(hint)
	hint.set_text("按 E 檢查")
	hint.pop()
	await frames(2)
	check(hint.size.x > 40.0, "提示框依文字決定寬度")
	root.queue_free()
	await frames(2)


func _test_theme() -> void:
	var t := UiKit.theme()
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		check(t.get_stylebox(state, &"Button") is ChamferBox, "按鈕狀態 %s 使用切角外框" % state)
	check(t.get_stylebox(&"panel", &"TooltipPanel") is ChamferBox, "提示框使用切角外框")
	check(t.get_stylebox(&"tab_selected", &"TabContainer") is ChamferBox, "頁籤使用切角外框")
	check(t.has_icon(&"checked", &"CheckButton"), "勾選框有圖示")
	check(t.default_font_size == UiKit.FS_BODY, "預設字級為內文字級")
	var focus := t.get_stylebox(&"focus", &"Button") as ChamferBox
	check(is_zero_approx(focus.fill.a), "焦點框不以底色蓋住按鈕的目前狀態")


func _test_pixel_geometry() -> void:
	# 小圖示、窄頁籤及大面板都必須能填色；階梯轉角不能產生退化多邊形。
	for mask in [ChamferBox.Corner.ALL, ChamferBox.Corner.TOP, ChamferBox.Corner.TL, 0]:
		for dimensions: Vector2 in [Vector2(4, 4), Vector2(7, 17), Vector2(80, 30)]:
			var box := ChamferBox.make(Palette.UI_PANEL, Palette.CYAN, 6)
			box.pixel_corners = true  # 預設改成 45 度斜切（NE-511）；點陣字樣式與像素工具仍可選階梯角
			box.corners = mask
			var points := box._outline(Rect2(Vector2(9, 13), dimensions))
			var axis_aligned := true
			for i in points.size() - 1:
				var step := points[i + 1] - points[i]
				axis_aligned = axis_aligned and (is_zero_approx(step.x) or is_zero_approx(step.y))
			points.remove_at(points.size() - 1)
			check(axis_aligned and not Geometry2D.triangulate_polygon(points).is_empty(),
					"像素面板可填色且保持階梯邊緣：%s／%s" % [mask, dimensions])
