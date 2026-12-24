class_name UiStyleSuite
extends TestSuite
## 介面設計語言（NE-592，design/22-living-scenes/UI_SYSTEM.md）：樣式資料與容錯、字的對比、最小字級、像素字的字級與缺字、按鍵、沒有寫死的顏色。


func run() -> void:
	_test_data()
	_test_contrast()
	_test_looks()
	_test_quiet_backdrop()
	_test_min_size()
	_test_cues()
	_test_pixel_text()
	_test_no_stray_colors()
	await _test_drawing()


## 介面事件表（UI_SYSTEM.md）：每一個事件都在資料裡、觸發時通知觀察者，連續觸發受最短間隔限制。
func _test_cues() -> void:
	var expected := ["ui_cursor", "ui_confirm", "ui_back", "ui_denied", "ui_panel_open", "ui_panel_close", "ui_tab",
		"ui_notify", "ui_quest_update", "ui_pickup", "ui_weapon_switch", "ui_value_tick", "ui_save"]
	var names := UiCue.names()
	check(expected.all(func(n: String) -> bool: return names.has(n)), "every documented UI event is in the cue table")
	var heard: Array[StringName] = []
	var listener := func(cue: StringName, _source: Node) -> void: heard.append(cue)
	UiCue.connect_listener(listener)
	UiCue.fire(&"ui_quest_update")
	UiCue.fire(&"ui_quest_update")
	UiCue.disconnect_listener(listener)
	check(heard == [&"ui_quest_update"], "a cue reaches listeners once and repeats inside its minimum interval are dropped")


func _test_data() -> void:
	UiStyle.override({})
	# 使用者挑了哪一套都要過：主色是檔案裡那一套寫的，危險的紅永遠一樣。
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UiStyle.PATH))
	var written := [Color(file["colors"]["accent"])]
	for look: Dictionary in (file["looks"] as Dictionary).values():
		written.append(Color((look.get("colors", {}) as Dictionary).get("accent", file["colors"]["accent"])))
	check(UiStyle.color(&"accent") in written and UiStyle.color(&"danger") == Color("ff3a2f"), "the style file provides the main colour and the danger red")
	UiStyle.override({"colors": {"accent": "not-a-colour", "ink": 7}, "shade": {"feather": -2, "alpha": 0.5}, "_origin": "test_ui_style_bad"})
	check(UiStyle.color(&"accent") == Color("a8ffc8") and UiStyle.color(&"ink") == Color("eafff2"), "broken colours fall back to the built-in roles")
	check(is_equal_approx(UiStyle.value("shade", "feather"), 14.0) and is_equal_approx(UiStyle.value("shade", "alpha"), 0.5), "a negative size falls back while valid fields still apply")
	UiStyle.override({})


## 字壓在暗暈上、後面是最亮的場景（純白）時，要讀的字對比仍至少 4.5:1；選單的底比較實，次要文字也要過；反白塊上的深色字同樣。
func _test_contrast() -> void:
	var dark := UiStyle.color(&"panel").darkened(0.5)
	var hud := Typography.blend(dark, UiStyle.value("shade", "alpha"), Color.WHITE)
	var menu := Typography.blend(dark, UiStyle.value("shade", "menu"), Color.WHITE)
	for entry: Array in [[&"ink", hud], [&"accent", hud], [&"ink", menu], [&"accent", menu], [&"muted", menu]]:
		var ratio := Typography.contrast_ratio(UiStyle.color(entry[0]), entry[1])
		check(ratio >= Typography.MIN_CONTRAST, "%s%s text over a white scene has contrast %.2f (at least 4.5)" % [UiStyle._look_override + " " if not UiStyle._look_override.is_empty() else "", entry[0], ratio])
	check(Typography.contrast_ratio(UiStyle.color(&"panel"), UiStyle.color(&"accent")) >= 7.0, "dark text reads clearly on an inverted row or key")


## 每一套樣式（NE-611）：字壓在選單底上、白字壓在漸層的每一段上都讀得清楚；選單的紅和危險的純紅分得開；名稱寫錯退回舊螢幕綠。
func _test_looks() -> void:
	var looks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UiStyle.PATH))["looks"]
	for look: String in looks:
		if look == "green":
			continue  # 沒有漸層；基本的對比由 _test_contrast 與共用主題檢查驗
		UiStyle.override_look(look)
		var menu := Typography.blend(UiStyle.color(&"panel").darkened(0.5), UiStyle.value("shade", "menu"), Color.WHITE)
		for role: StringName in [&"ink", &"accent", &"muted", &"data"]:
			var ratio := Typography.contrast_ratio(UiStyle.color(role), menu)
			check(ratio >= Typography.MIN_CONTRAST, "%s: %s text on the menu has contrast %.2f (at least 4.5)" % [look, role, ratio])
		var stops: Array[Color] = [UiStyle.color(&"glow_a"), UiStyle.color(&"glow_b"), UiStyle.color(&"glow_c")]
		for i in 9:
			var stop := stops[i / 4].lerp(stops[mini(i / 4 + 1, 2)], (i % 4) / 4.0)
			var ratio := Typography.contrast_ratio(UiStyle.color(&"on"), stop)
			check(ratio >= Typography.MIN_CONTRAST, "%s: selected text reads at step %d of the gradient (%.2f)" % [look, i, ratio])
			var apart := absf(wrapf(stop.h - UiStyle.color(&"danger").h, -0.5, 0.5)) * 360.0
			check(apart >= 20.0, "%s: gradient step %d is %.0f degrees away from the danger red" % [look, i, apart])
		check(Typography.contrast_ratio(UiStyle.color(&"panel"), UiStyle.color(&"accent")) >= Typography.MIN_CONTRAST, "%s: dark text reads on a key" % look)
		_test_contrast()  # 戰鬥畫面上的字也用這套的顏色
		check(UiStyle.color(&"danger") == Color("ff3a2f") and UiFx.on(), "%s keeps the danger red and turns the motion on" % look)
	UiStyle.override_look("green")
	_test_contrast()
	check(UiStyle.color(&"accent") == Color("a8ffc8") and not UiFx.on(), "the old green can still be picked by name")
	UiStyle.override_look("no_such_look")
	check(UiStyle.color(&"accent") == Color("a8ffc8") and not UiFx.on(), "an unknown look falls back to the green")
	UiStyle.override({})
	check(UiFx._rolled("¥420", 3, 1.0) == "¥420" and UiFx._rolled("¥420", 3, 0.0).length() == 4 and UiFx._rolled("¥420", 3, 0.4).begins_with("¥4"),
		"rolling digits stop from left to right on the real number")


## 低光影品質、減少閃爍、減少介面動態：背景走線與漸層當場停住，關掉後再動（NE-611）。
func _test_quiet_backdrop() -> void:
	var quality := Settings.get_light_quality()
	var flashes := Settings.get_reduce_flashes()
	var motion := Settings.get_reduce_ui_motion()
	UiStyle.override_look("duet")
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	Settings.set_reduce_flashes(false)
	Settings.set_reduce_ui_motion(false)
	var backdrop := UiFx.backdrop(true)
	var title := UiStyle.title_material()
	var moves := func() -> bool: return float(backdrop.get_shader_parameter(&"motion")) > 0.0 and float(title.get_shader_parameter(&"flow")) > 0.0
	var still := func() -> bool: return float(backdrop.get_shader_parameter(&"motion")) == 0.0 and float(title.get_shader_parameter(&"flow")) == 0.0
	check(moves.call(), "the backdrop and the titles move at high quality")
	for entry: Array in [["low light quality", Settings.set_light_quality, LightQuality.Tier.LOW, LightQuality.Tier.HIGH], ["reduce flashes", Settings.set_reduce_flashes, true, false], ["reduce UI motion", Settings.set_reduce_ui_motion, true, false]]:
		entry[1].call(entry[2])
		check(still.call(), "%s stops the backdrop and the titles at once" % entry[0])
		entry[1].call(entry[3])
		check(moves.call(), "they move again after %s is turned off" % entry[0])
	check(float(UiFx.backdrop(true, false).get_shader_parameter(&"trace")) == 0.0 and float(backdrop.get_shader_parameter(&"trace")) > 0.0, "the map page has no wires behind its own lines")
	Settings.set_light_quality(quality)
	Settings.set_reduce_flashes(flashes)
	Settings.set_reduce_ui_motion(motion)
	UiStyle.override_look("")


## 像素字：換算成實際畫面像素後一定是 12 的整數倍；有缺字就整串改用內文粗體，不會一串兩種字。
func _test_pixel_text() -> void:
	var scale := PixelText._screen_scale()
	for design in [12, 16, 24, 36, 60, 84]:
		var face := PixelText.font_at(design) as FontVariation
		var real := PixelText.size_at(design) * face.variation_transform.x.x * scale
		check(is_equal_approx(snappedf(real, 12.0), snappedf(real, 0.05)), "pixel text %d lands on whole dots (%.2f real pixels)" % [design, real])
	check(PixelText.covers("武器 12／60") and PixelText.font_for("武器", 24) == PixelText.font_at(24), "ordinary words use the pixel face")
	var missing := "武器" + char(0x2A6D6)
	check(not PixelText.covers(missing) and PixelText.font_for(missing, 24) == UiStyle.strong_font(), "one missing glyph moves the whole string to the body face")
	var label := UiKit.pixel("武器", 24)
	runner.add_child(label)
	label.text = missing
	PixelText.refit(label)
	check(label.get_theme_font(&"font") == UiStyle.strong_font(), "a label picks its face again when its text changes")
	label.queue_free()


## 介面的顏色只從樣式檔來。例外：紙張文件、準星、遊戲物件的示意圖本來就不是介面色。
func _test_no_stray_colors() -> void:
	var allowed := ["res://ui/kit/ui_style.gd", "res://ui/restoration_record.gd", "res://ui/crosshair.gd"]
	var literal := RegEx.create_from_string("Color\\(\"#?[0-9a-fA-F]{6,8}\"\\)|Palette\\.")
	var stray: Array[String] = []
	var folders: Array[String] = ["res://ui"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for child in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(child))
		for file in DirAccess.get_files_at(folder):
			var path := folder.path_join(file)
			if file.ends_with(".gd") and not allowed.has(path) and literal.search(FileAccess.get_file_as_string(path)) != null:
				stray.append(path)
	check(stray.is_empty(), "interface colours come from the style file, not from literals: %s" % [stray])


## 最小字級：外文小標與說明小字不小於 9（720p 18 像素）。
func _test_min_size() -> void:
	check(Typography.base_size(&"label") >= 9 and Typography.base_size(&"caption") >= 9, "the smallest UI text is at least 9 design pixels (18 px at 720p)")


func _test_drawing() -> void:
	var canvas := _Probe.new()
	runner.add_child(canvas)
	await frames(2)
	check(canvas.drawn, "the shared shade and keycap draw without errors")
	var size := Keycap.size_of("E")
	check(size.x >= size.y - 0.01 and size.y > 0.0, "a single-letter keycap is at least square")
	canvas.queue_free()
	await frames(1)


class _Probe extends Control:
	var drawn := false

	func _draw() -> void:
		UiStyle.shade(self, Rect2(4, 4, 120, 24))
		Keycap.draw(self, Rect2(4, 40, 16, 14), "E")
		drawn = true
