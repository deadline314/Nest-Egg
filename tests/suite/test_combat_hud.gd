class_name CombatHudSuite
extends TestSuite
## 戰鬥介面（NE-43）：頭目血條（登場展開、階段刻度閃光）、信用點讀數、義體電量、橫幅分類、
## 通訊對話框滑入，以及每個元素都有一句說明。


func run() -> void:
	await _test_boss_bar()
	await _test_boss_bar_accessibility()
	await _test_boss_cells()
	await _test_player_vitals_accessibility()
	await _test_huge_health()
	await _test_credits_tag()
	await _test_credit_counter_accessibility()
	await _test_banner_kinds()
	await _test_localized_pickups()
	await _test_tooltips()
	await _test_cyber_motion()
	await _test_reload_prompt_clearance()
	await _test_reload_hint_words()
	await _test_corner_instrument_obstacles()
	await _test_yield()
	await _test_ammo_and_pulse()
	await _test_aim_feedback_accessibility()
	await _test_localized_hud_help()
	await preload("res://tests/helpers/hud_background_hover_checks.gd").run(self)
	await _test_localized_dialogue_continue()
	await _test_radio_panel()
	await _test_banner_below_radio()
	await _test_radio_card()
	await _test_radio_clearance()
	await _test_radio_tall_clearance(false)
	await _test_radio_tall_clearance(true)
	await _test_radio_crowded_gutter()


## 有人在數字後面就變淡（NE-670）：離開才恢復，在邊緣來回走不閃，紅色警示留得比較亮。
func _test_yield() -> void:
	var level := await start_level(PropsSuite.level_data(), 2)
	var player := level.player
	var fade := HudYield.new()
	fade.weapon.rect = Rect2(500, 280, 120, 62)
	var at := func(x: float) -> Transform2D: return Transform2D(0.0, Vector2(x, 330) - player.global_position)
	for i in 30:
		fade.update(1.0 / 60.0, player, at.call(560.0))
	check(is_equal_approx(fade.weapon.alpha, HudYield.FADED) and fade.boss.alpha == 1.0, "the numbers she stands behind fade, the others stay")
	var lowest := 0.0
	for i in 120:
		fade.update(1.0 / 60.0, player, at.call(500.0 - 14.0 - (6.0 if i % 8 < 4 else 0.0)))
		lowest = maxf(lowest, fade.weapon.alpha)
	check(lowest <= HudYield.FADED + 0.001, "stepping back and forth at the edge does not flicker (%.2f)" % lowest)
	fade.weapon.warning = true
	for i in 30:
		fade.update(1.0 / 60.0, player, at.call(560.0))
	check(is_equal_approx(fade.weapon.alpha, HudYield.FADED_WARNING), "a red warning keeps more of its light")
	for i in 60:
		fade.update(1.0 / 60.0, player, at.call(300.0))
	check(is_equal_approx(fade.weapon.alpha, 1.0), "the numbers come back when she leaves")
	await end_level(level)


## 通用短句三種語言都有、要填的格子一樣多，分到同一種橫幅（NE-684）。
func _check_notice_languages() -> void:
	var before := Story.language
	for key: StringName in NoticeText.COPY:
		var kinds := {}
		var slots := {}
		for language: String in ["zh", "ja", "en"]:
			Story.set_language(language)
			var text := NoticeText.of(key)
			check(not text.strip_edges().is_empty(), "notice %s has %s text" % [key, language])
			kinds[Hud._toast_kind(text)] = true
			slots[text.count("%")] = true
		check(kinds.size() == 1 and slots.size() == 1, "notice %s is the same kind with the same blanks in every language" % key)
	Story.set_language(before)


## 準星下的換彈提示跟著手把、改鍵與語言換（NE-684）。
func _test_reload_hint_words() -> void:
	var level := await start_level(PropsSuite.level_data())
	var ring := level.hud.ammo_ring
	var before := Story.language
	var was_pad := InputBindings.using_gamepad
	var old_code := InputBindings.get_code(&"reload", 0)
	for language: String in ["zh", "ja", "en"]:
		Story.set_language(language)
		for pad: bool in [false, true]:
			InputBindings._set_device(not pad)
			InputBindings._set_device(pad, 0 if pad else -1)
			check(ring._hint_key == InputBindings.primary_label(&"reload") and ring._hint_text == NoticeText.of(&"reload"),
					"the reload hint shows the %s key in %s (%s %s)" % ["pad" if pad else "keyboard", language, ring._hint_key, ring._hint_text])
			var screen := ring.get_viewport_rect()
			for corner: Vector2 in [Vector2.ZERO, screen.size]:
				ring._point = corner
				check(screen.encloses(ring._hint_rect()), "the reload hint stays on screen at %s" % corner)
	InputBindings._set_device(false)
	InputBindings._codes[&"reload"][0] = KEY_T
	InputBindings.bindings_changed.emit()
	check(ring._hint_key == "T", "a rebound key shows in the reload hint (%s)" % ring._hint_key)
	InputBindings._codes[&"reload"][0] = old_code
	Story.set_language(before)
	InputBindings._set_device(was_pad)
	InputBindings.bindings_changed.emit()
	await end_level(level)


func _test_reload_prompt_clearance() -> void:
	var level := await start_level(PropsSuite.level_data())
	var ring := level.hud.ammo_ring
	var loadout := level.player.loadout
	var slot := loadout.active_slot
	loadout.set_ammo(slot, 2, -1)
	await frames(15)
	var bounds_for_ring: Callable = PromptLayout._obstacles.get(ring, Callable())
	var reserved: Rect2 = bounds_for_ring.call() if bounds_for_ring.is_valid() else Rect2()
	var to_world := level.get_viewport().get_canvas_transform().affine_inverse()
	check(reserved.has_point(to_world * ring._point) and reserved.has_point(to_world * (ring._hint_rect().get_center())),
			"world prompts leave the low-ammo hint and reticle readable together")
	if bounds_for_ring.is_valid():
		check(loadout.start_reload(), "the equipped magazine starts a reload")
		check(ring._reloading, "reload feedback reflects the loadout signal before an idle frame")
		await frames(2)
		reserved = bounds_for_ring.call()
		# The world camera can move while the HUD stays in viewport coordinates.
		to_world = level.get_viewport().get_canvas_transform().affine_inverse()
		if HudRules.corner_layout():
			# NE-512：角落儀表已經有換彈進度，準星旁只留弧線、不寫字，也就不必替字留位置。
			check(not reserved.has_area(), "with corner instruments the reticle shows only the reload arc and reserves no label space")
		else:
			check(reserved.has_point(to_world * (ring._point + Vector2(-15, 24))),
					"active reload feedback reserves the same label position")
		loadout.set_ammo(slot, loadout.active_weapon().magazine_size, -1)
		reserved = bounds_for_ring.call()
		check(not reserved.has_area() and ring._reload_progress == 0.0,
				"a full magazine clears the reload label and its prompt clearance before the next frame")
		check(ring._done_left == 0.0, "refilling a cancelled reload does not show its completion")
		loadout.set_ammo(slot, 2, -1)
		check(loadout.start_reload() and loadout.tick(loadout.active_weapon().reload_time + 0.01),
				"finishing a real reload emits completion")
		check(not ring._reloading and ring._done_left == AmmoRing.DONE_TIME,
				"completion replaces the progress cue immediately")
		loadout.set_ammo(slot, 2, -1)
		check(loadout.start_reload() and ring._done_left == 0.0,
				"a new reload replaces the previous completion cue")
	await end_level(level)


func _test_aim_feedback_accessibility() -> void:
	var motion_before := Settings.get_reduce_ui_motion()
	var flashes_before := Settings.get_reduce_flashes()
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(false)
	var level := await start_level(PropsSuite.level_data())
	var reticle := level.hud.crosshair
	var ring := level.hud.ammo_ring
	reticle._bloom = 0.35
	var aim_gap := reticle._tick_gap()
	EventBus.dry_fired.emit()
	reticle._dry_left *= 0.8
	EventBus.hit_confirmed.emit(Vector2.ZERO, true)
	EventBus.hit_marker.emit(&"weak")
	check(reticle._tick_gap() > aim_gap and reticle._draw_center() != reticle._screen_point,
			"ordinary reticle widens on a kill and recoils from a dry shot")
	Settings.set_reduce_flashes(true)
	check(is_equal_approx(reticle._flash_scale, Settings.REDUCED_FLASH_SCALE) and ring._reduce_pulses
			and not ring._reduce_motion and reticle._tick_gap() > aim_gap,
			"reduced flashes dims burst feedback without removing reticle motion")
	Settings.set_reduce_ui_motion(true)
	check(reticle._draw_center() == reticle._screen_point and is_equal_approx(reticle._tick_gap(), aim_gap)
			and reticle._kill_left > 0.0 and reticle._weak_left > 0.0,
			"reduced motion stops active decorative displacement and keeps real aim and hit markers")
	EventBus.reload_completed.emit()
	check(ring._done_left == AmmoRing.DONE_TIME and ring._reduce_pulses and ring._reduce_motion,
			"reduced settings keep reload completion available at a fixed radius")
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(false)
	check(reticle._draw_center() == reticle._screen_point and is_equal_approx(reticle._tick_gap(), aim_gap)
			and not ring._reduce_pulses, "restoring ordinary settings does not replay completed aim motion")
	EventBus.hit_confirmed.emit(Vector2.ZERO, true)
	check(reticle._tick_gap() > aim_gap, "the next actual kill starts ordinary reticle motion again")
	Settings.set_reduce_ui_motion(motion_before)
	Settings.set_reduce_flashes(flashes_before)
	await end_level(level)


func _test_boss_bar() -> void:
	var level := await start_level(PropsSuite.level_data())
	var bar := level.hud.boss_bar
	check(not bar.is_open(), "沒有頭目時血條不顯示")
	EventBus.boss_started.emit("測試頭目", 100)
	await frames(2)
	check(bar.is_open() and bar.modulate.a < 1.0, "頭目登場時血條淡入")
	for i in 90:
		await runner.get_tree().physics_frame
		if bar.modulate.a >= 0.99:
			break
	check(bar.modulate.a >= 0.99 and bar.scale == Vector2.ONE, "淡入後完整顯示")
	EventBus.boss_health_changed.emit(70, 100)
	check(is_equal_approx(bar.ratio(), 0.7) and bar._flash == 0.0, "還沒跨過刻度時不閃")
	EventBus.boss_health_changed.emit(49, 100)
	check(bar._flash > 0.5, "跨過階段刻度時閃一下")
	EventBus.boss_health_changed.emit(30, 100)
	check(is_equal_approx(bar.ratio(), 0.3), "血條跟著血量")
	EventBus.boss_defeated.emit()
	for i in 60:
		await runner.get_tree().physics_frame
		if not bar.is_open():
			break
	check(not bar.is_open(), "頭目擊敗後血條收起")
	await end_level(level)


## 每個頭目的小圖示（NE-672）：圖和資料齊全；少一個時那一個馬上開始離開，其他的不動。
func _test_boss_cells() -> void:
	for id: String in ["yong", "atropos", "thorn"]:
		var hooks: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/bosses/%s.json" % id)) as Dictionary)["hooks"]
		check(BossCells.looks().has(hooks.get("cells")), "%s has a picture of its own under the bar (%s)" % [id, hooks.get("cells")])
	var level := await start_level(PropsSuite.level_data())
	var bar := level.hud.boss_bar
	for look: String in BossCells.looks():
		if look.begins_with("_"):
			continue
		EventBus.boss_started.emit("測試頭目", 100)
		EventBus.boss_cells_changed.emit(3.0, 3, look)
		var cells := bar._cells
		check(cells._art != null and cells.visible and not cells._is_moving(), "%s: three of them, standing still" % look)
		check(cells.position.x >= 0.0 and cells.position.x + cells.size.x <= BossBar.SIZE.x, "%s stays under the bar" % look)
		EventBus.boss_cells_changed.emit(2.0, 3, look)
		check(cells._moving[2] > 0.0 and cells._moving[0] == 0.0 and cells._moving[1] == 0.0, "%s: the last one leaves at once, the others stay" % look)
		await motion(1.2)
		check(not cells._is_moving() and not cells.is_processing(), "%s: then it is quiet again" % look)
	EventBus.boss_cells_changed.emit(2.0, 3, "no_such_icon")
	check(bar._cells._art == null and bar._cells.visible, "an unknown look falls back to plain marks")
	EventBus.boss_defeated.emit()
	await end_level(level)


func _test_boss_bar_accessibility() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_flashes := Settings.get_reduce_flashes()
	var level := await start_level(PropsSuite.level_data())
	var bar := level.hud.boss_bar
	for mode: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		Settings.set_reduce_ui_motion(bool(mode.x))
		Settings.set_reduce_flashes(bool(mode.y))
		EventBus.boss_started.emit("測試頭目", 100)
		check(bar.visible and bar.scale == Vector2.ONE, "accessible boss bar starts at full width")
		if mode.x:
			check(bar.modulate.a == 1.0, "reduced motion displays the complete boss bar immediately")
		EventBus.boss_health_changed.emit(45, 100)
		check(bar._crossed.has(0) and bar._flash == 0.0 and is_equal_approx(bar._bar._trail, 0.45),
				"the phase tick stays crossed without a phase flash or white trail")
		EventBus.boss_health_changed.emit(15, 100)
		check(is_equal_approx(bar.ratio(), 0.15) and not bar._bar._pulse and not bar._bar.is_processing(),
				"accessible boss bar shows real low health without a pulse or per-frame update")
		EventBus.boss_defeated.emit()
		if mode.x:
			check(not bar.visible, "reduced motion hides the defeated boss bar immediately")
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(false)
	EventBus.boss_started.emit("測試頭目", 100)
	check(bar.modulate.a < 1.0 and bar.scale == Vector2.ONE, "normal mode still starts the boss bar animation")
	Settings.set_reduce_ui_motion(true)
	check(bar.visible and bar.scale == Vector2.ONE and bar.modulate.a == 1.0,
			"switching reduced motion on finishes an active opening animation")
	Settings.set_reduce_ui_motion(false)
	EventBus.boss_health_changed.emit(15, 100)
	check(bar._flash > 0.0 and bar._bar._pulse, "ordinary phase and low-health feedback still run")
	Settings.set_reduce_flashes(true)
	check(bar._flash == 0.0 and not bar._bar.is_processing() and is_equal_approx(bar._bar._trail, 0.15),
			"turning on reduced flashes clears the active pulse, flash, and white trail")
	Settings.set_reduce_flashes(false)
	check(bar._bar._pulse and bar._flash == 0.0, "restoring normal mode resumes low health without replaying the phase flash")
	EventBus.boss_defeated.emit()
	check(bar.visible, "normal mode still fades out a defeated boss bar")
	Settings.set_reduce_ui_motion(true)
	check(not bar.visible, "switching reduced motion on finishes an active close animation")
	Settings.set_reduce_ui_motion(previous_motion)
	Settings.set_reduce_flashes(previous_flashes)
	await end_level(level)


func _test_player_vitals_accessibility() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_flashes := Settings.get_reduce_flashes()
	var level := await start_level(PropsSuite.level_data())
	var tag := level.hud.vitals_tag
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(false)
	EventBus.player_health_changed.emit(6, 6)
	tag.presence.alpha = 0.12
	EventBus.player_health_changed.emit(2, 6)
	EventBus.player_guard_changed.emit(25.0, 100.0, false)
	tag._tick_effects(0.05)
	EventBus.player_parried.emit(Vector2.ZERO)
	check(tag.is_low_health() and tag._lost_time[2] >= 0.0 and tag._shake_left > 0.0 and tag.presence.pop > 0.0,
			"ordinary player vitals retain health loss, shake, pop and low-health state")
	check(tag._parry_left > 0.0 and tag._guard_ghost > tag._guard_shown and tag._guard_shown > tag.guard_ratio,
			"ordinary player vitals retain parry feedback and the guard trail")
	Settings.set_reduce_flashes(true)
	var low_color := tag._health_color(1.0)
	tag._time += 0.24
	check(tag._lost_time[2] < 0.0 and tag._parry_left == 0.0 and tag._guard_ghost == tag._guard_shown
			and tag._shake_left > 0.0 and tag._health_color(1.0).is_equal_approx(low_color),
			"reduced flashes clears active light effects while retaining the ordinary motion")
	Settings.set_reduce_ui_motion(true)
	check(tag._shake_left == 0.0 and tag.presence.pop == 0.0 and is_equal_approx(tag._guard_shown, tag.guard_ratio),
			"switching reduced motion on finishes existing shake, pop and guard easing")
	EventBus.player_health_changed.emit(4, 6)
	EventBus.player_guard_changed.emit(0.0, 100.0, true)
	EventBus.player_parried.emit(Vector2.ZERO)
	check(tag.health == 4 and tag._gain_time[2] < 0.0 and tag.guard_broken and tag._guard_shown == 0.0
			and tag._parry_left == 0.0 and tag.presence.pop == 0.0, "reduced player vitals keep the actual new values and break state")
	EventBus.player_guard_changed.emit(65.0, 100.0, false)
	tag._tick_effects(0.05)
	check(is_equal_approx(tag._guard_shown, 0.65) and not tag._guard_rising and not tag.guard_broken,
			"recovery remains visible immediately without a scan or break indicator")
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(false)
	check(tag._gain_time[2] < 0.0 and tag._parry_left == 0.0 and tag._shake_left == 0.0,
			"returning to ordinary settings does not replay retired player effects")
	Settings.set_reduce_ui_motion(previous_motion)
	Settings.set_reduce_flashes(previous_flashes)
	await end_level(level)


## 生命設得很高（聲音實驗室的主角打不死）時，HUD 每格要做的事不會跟著變多。曾經一格血畫一下心跳，整輪測試跑滿 45 分鐘。
func _test_huge_health() -> void:
	var level := await start_level(PropsSuite.level_data())
	EventBus.player_health_changed.emit(5, 6)
	var usual := await _fastest_frame()
	EventBus.player_health_changed.emit(999998, 999999)
	var huge := await _fastest_frame()
	check(huge < usual * 3.0 + 10.0, "the HUD costs the same however high the maximum health is (%.1f ms, usually %.1f ms)" % [huge, usual])
	check(level.hud.vitals_tag._lost_time.size() <= VitalsTag.MAX_PIPS, "the tag beside her head only times the pips it can draw (%d)" % level.hud.vitals_tag._lost_time.size())
	await end_level(level)


## 連續幾格裡最快的一格（毫秒）：機器忙的時候只會讓別格變慢，不會讓最快的那格變慢很多。
func _fastest_frame() -> float:
	await frames(2)
	var fastest := INF
	for i in 10:
		var from := Time.get_ticks_usec()
		await runner.get_tree().process_frame
		fastest = minf(fastest, (Time.get_ticks_usec() - from) / 1000.0)
	return fastest


func _test_credits_tag() -> void:
	var level := await start_level(PropsSuite.level_data())
	var tag := level.hud.credits_tag
	Progression.add_credits(50)
	await frames(2)
	check(tag.value() == 50 and tag._flash > 0.0 and tag._shown < 50.0, "增加信用點時數字往上跳動並閃白")
	for i in 90:
		await runner.get_tree().physics_frame
	check(is_equal_approx(tag._shown, 50.0), "跳動結束後顯示正確數字")
	Progression.credits = 50
	Progression.credits_changed.emit(20, -30)
	await frames(1)
	check(tag.value() == 20 and tag._flash_color == UiStyle.color(&"danger"), "花費時閃紅")
	await end_level(level)


func _test_credit_counter_accessibility() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_flashes := Settings.get_reduce_flashes()
	var level := await start_level(PropsSuite.level_data())
	var tag := level.hud.credits_tag
	Settings.set_reduce_ui_motion(true)
	Settings.set_reduce_flashes(false)
	check(Progression.add_credits(30) == 30, "the original wallet gains credits")
	check(tag.value() == 30 and tag._shown == 30.0 and tag._flash == 0.0 and not tag.is_processing(),
			"reduced motion immediately shows the actual gain without a flash")
	check(Progression.spend(8) and tag._shown == 22.0 and tag._flash == 0.0 and not tag.is_processing(),
			"reduced motion immediately shows the actual spend without a flash")
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(true)
	check(Progression.add_credits(11) == 11 and tag.value() == 33 and tag._shown < 33.0 and tag._flash == 0.0 and tag.is_processing(),
			"reduced flashes keeps the ordinary count-up without a gain flash")
	check(Progression.spend(4) and tag._shown == 29.0 and tag._flash == 0.0 and not tag.is_processing(),
			"reduced flashes also suppresses the expense flash")
	Settings.set_reduce_ui_motion(true)
	check(Progression.add_credits(7) == 7 and tag._shown == 36.0 and tag._flash == 0.0,
			"both settings keep the credit counter still and correct")
	check(not Progression.spend(37) and tag.value() == 36 and tag._shown == 36.0,
			"an unaffordable expense leaves the displayed balance unchanged")
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(false)
	check(Progression.add_credits(8) == 8 and tag._shown < 44.0 and tag._flash > 0.0,
			"ordinary counting and flashing resume for a new gain")
	Settings.set_reduce_ui_motion(true)
	check(tag._shown == 44.0 and tag._flash == 0.0 and not tag.is_processing(),
			"enabling reduced motion immediately finishes the active count-up")
	Settings.set_reduce_ui_motion(false)
	check(Progression.spend(6) and tag._flash > 0.0 and tag._flash_color == UiStyle.color(&"danger"),
			"ordinary expenses still use the red feedback")
	Settings.set_reduce_flashes(true)
	check(tag.value() == 38 and tag._shown == 38.0 and tag._flash == 0.0 and not tag.is_processing(),
			"enabling reduced flashes clears the active expense flash")
	Settings.set_reduce_ui_motion(previous_motion)
	Settings.set_reduce_flashes(previous_flashes)
	await end_level(level)


func _test_banner_kinds() -> void:
	check(Hud._toast_kind("取得 醫療針") == UiBanner.Kind.ITEM, "取得類提示是物品橫幅")
	check(Hud._toast_kind("警告：回收部接近") == UiBanner.Kind.WARNING, "警告類提示是警告橫幅")
	check(Hud._toast_kind("檢查點") == UiBanner.Kind.INFO, "其他是一般橫幅")
	_check_notice_languages()
	var level := await start_level(PropsSuite.level_data())
	level.hud.show_toast("檢查點已啟用")
	await frames(10)
	check(level.hud.toast_banner.is_showing(), "提示用橫幅顯示")
	check(absf(level.hud.toast_banner.position.x + level.hud.toast_banner.size.x * 0.5 - 320.0) < 3.0, "橫幅水平置中")
	await _check_pickup_feed(level.hud)
	await _check_pickup_kinds(level.hud)
	await _check_first_document_hint(level.hud)
	await end_level(level)


## 取得類提示進左下的拾取紀錄，不佔畫面中央；同一句計次，列數有上限，時間到淡出。
func _check_pickup_feed(hud: Hud) -> void:
	var feed := hud.pickup_feed
	hud.show_toast("取得 測試護符")
	await frames(2)
	check(feed.lines() == PackedStringArray(["取得 測試護符"]) and hud.toast_banner._label.text != "取得 測試護符", "取得類提示進入拾取紀錄，不顯示中央橫幅")
	hud.show_toast("取得 測試護符")
	check(feed.lines() == PackedStringArray(["取得 測試護符 ×2"]), "同一句再出現時計次，不洗版")
	for i in 5:
		hud.show_toast("取得 測試零件 %d" % i)
	# 列數上限跟著介面資訊量（NE-510：精簡 2 行、完整 4 行）。
	var rows := clampi(int(HudRules.value("pickup_rows")), 1, PickupFeed.MAX_ROWS)
	check(feed.lines().size() == rows and feed.lines()[-1] == "取得 測試零件 4", "超過上限時換掉最舊的一行，最新的在最下面")
	await frames(1)
	var credits := hud.credits_tag.get_global_rect()
	var newest := (feed.get_child(feed.get_child_count() - 1) as Control).get_global_rect()
	check(newest.position.y >= credits.end.y and absf(newest.end.x - credits.end.x) < 16.0 and newest.size.x < 200.0, "拾取紀錄在右上角信用點下方靠右，每行只和文字一樣寬")
	Story._scenes["ne228_feed_radio"] = {"mode": "radio", "lines": [{"speaker": "mei", "text": "測試通訊。"}]}
	Story.play(&"ne228_feed_radio", false)
	await frames(2)
	var kept: float = (feed.get_child(feed.get_child_count() - 1) as PickupFeed._Row).left
	await frames(5)
	check(not feed.visible and is_equal_approx((feed.get_child(feed.get_child_count() - 1) as PickupFeed._Row).left, kept), "通訊出現時拾取紀錄讓位，剩餘時間保留")
	Story._scenes.erase("ne228_feed_radio")
	Story._layer.cancel_radio()
	# Feed visibility is published by _process; physics ticks can finish before any UI update.
	await runner.get_tree().create_timer(0.0, true, false, true).timeout
	check(feed.visible and feed.lines().size() == rows, "通訊結束後拾取紀錄回來")
	# The feed uses process delta. Advance to the actual fade boundary rather
	# than inferring it from elapsed wall time on a busy test machine.
	var latest := feed.get_child(feed.get_child_count() - 1) as PickupFeed._Row
	feed._process(maxf(0.0, latest.left - PickupFeed.FADE * 0.5))
	check(latest.visible and latest.modulate.a > 0.0 and latest.modulate.a < 1.0, "停留結束後仍顯示淡出中的拾取文字")
	feed._process(PickupFeed.FADE)
	check(feed.lines().is_empty() and not feed.is_processing(), "時間到後全部淡出，閒置時不再每影格更新")


## 拾取紀錄每一行前面是七類之一的小圖示：每樣道具都有分類，只有一句話的通知也認得出是什麼。
func _check_pickup_kinds(hud: Hud) -> void:
	for item in StoryItems.catalog():
		check(PickupKind.of_story_item(item) in PickupKind.ALL, "%s 有分類（圖示 %s）" % [item.id, item.icon])
	for item in ConsumableBag.catalog():
		check(PickupKind.of_icon(item.icon) in PickupKind.ALL, "%s 有分類（圖示 %s）" % [item.id, item.icon])
	var pass_card := StoryItems.find(&"maintenance_pass")
	var recording := StoryItems.find(&"rec_old_k_voicemail")
	for pair: Array in [[StoryItems.acquire_message(pass_card), PickupKind.KEY], [StoryItems.acquire_message(recording), PickupKind.ELECTRONIC],
			[NoticeText.of(&"credits_up") % 30, PickupKind.MONEY], ["取得 沒有這樣東西", &""]]:
		hud.show_toast(pair[0])
		await frames(1)
		var row := hud.pickup_feed.get_child(hud.pickup_feed.get_child_count() - 1) as PickupFeed._Row
		check(row.base_text == pair[0] and row.glyph.kind == pair[1] and row.glyph.visible == (pair[1] != &""),
				"「%s」的圖示是「%s」（%s）" % [pair[0], pair[1], row.glyph.kind])
	var spoken := Story.language
	var widest := ["", 0.0]
	for language in ["zh", "ja", "en"]:
		Story.language = language
		for item in StoryItems.catalog():
			var line := StoryItems.acquire_message(item)
			hud.show_toast(line)
			var row := hud.pickup_feed.get_child(hud.pickup_feed.get_child_count() - 1) as PickupFeed._Row
			var width := row.get_combined_minimum_size().x
			if width > widest[1]:
				widest = [line, width]
	Story.language = spoken
	hud.pickup_feed._process(PickupFeed.HOLD + 0.1)
	await frames(2)
	hud.show_toast(widest[0])
	await frames(2)
	var longest := (hud.pickup_feed.get_child(hud.pickup_feed.get_child_count() - 1) as Control).get_global_rect()
	check(longest.position.x >= 160.0 and longest.end.x <= 640.0, "三種語言最長的一行也在畫面裡（%s，%s）" % [widest[0], longest])
	EventBus.pickup_notice_requested.emit("取得 K-7 的彈藥 +6", PickupKind.AMMO)
	await frames(1)
	check((hud.pickup_feed.get_child(hud.pickup_feed.get_child_count() - 1) as PickupFeed._Row).glyph.kind == PickupKind.AMMO, "撿到的東西自己說是哪一類")
	hud.pickup_feed._process(PickupFeed.HOLD + 0.1)


func _test_localized_pickups() -> void:
	var previous := Story.language
	Story.language = "en"
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	var origin := player.global_position
	var rifle := WeaponPickup.new()
	rifle.configure(load("res://data/weapons/rifle.tres"))
	rifle.position = level._entities.to_local(origin + Vector2(32, 0))
	level._entities.add_child(rifle)
	check(rifle.hint_text() == "K-7 Guard Rifle: " + (load("res://data/weapons/rifle.tres") as WeaponData).localized_descriptions["en"],
			"the world pickup uses the same localized weapon name and description")
	player.global_position = rifle.global_position
	await frames(6)
	var hud := level.hud
	check(player.loadout.find_slot(&"rifle") >= 0, "real overlapping bodies still award the weapon")
	check(hud.pickup_feed.lines().has("Picked up K-7 Guard Rifle")
			and hud.toast_banner._label.text != "Picked up K-7 Guard Rifle", "localized acquisitions still use the pickup feed")

	var item := load("res://data/consumables/med_injector.tres") as ConsumableData
	for index in range(player.consumables.count(item.id), item.max_carry):
		if not player.consumables.add(item):
			break
	var injector := ConsumablePickup.new()
	injector.configure(item)
	injector.position = level._entities.to_local(player.global_position)
	level._entities.add_child(injector)
	await frames(8)
	check(is_instance_valid(injector) and not injector.is_queued_for_deletion() and injector._full_notified
			and injector._prompt.shown_text() == "You can't carry another Med Injector (max %d)" % item.max_carry,
			"a full inventory still leaves the pickup in place and gives the localized reason")
	Story.language = previous
	await end_level(level)


func _test_tooltips() -> void:
	var level := await start_level(PropsSuite.level_data())
	var hud := level.hud
	await frames(3)
	check(hud.credits_tag.tooltip_text != "", "信用點有說明")
	check(hud.boss_bar.tooltip_text != "", "頭目血條有說明")
	var original := Story.language
	var help := {
		"zh": ["改裝武器", "頭目會變招"],
		"ja": ["武器の改造", "攻撃が変わります"],
		"en": ["weapon upgrades", "attacks will change"],
	}
	for language: String in help:
		Story.set_language(language)
		check(hud.credits_tag.get_tooltip().contains(help[language][0]), "%s credit hover explains how to spend credits" % language)
		check(hud.boss_bar.get_tooltip().contains(help[language][1]), "%s boss hover explains phase marks" % language)
	hud.boss_bar.set_phase_marks(PackedFloat64Array())
	Story.set_language("en")
	check(hud.boss_bar.get_tooltip() == "How much is left in this phase.",
			"without thresholds the boss bar describes the current stage remaining")
	var original_help := hud.credits_tag.tooltip_text
	hud.credits_tag.tooltip_text = "Custom help"
	check(hud.credits_tag.get_tooltip() == "Custom help", "an explicitly supplied credit hint takes precedence")
	hud.credits_tag.tooltip_text = original_help
	Story.set_language(original)
	check(hud.cyber_gauge.mouse_filter == Control.MOUSE_FILTER_PASS, "義體電量可以顯示說明")
	for slot in hud.weapon_bar.row_count():
		check(hud.weapon_bar.get_child(slot).get_tooltip() != "", "武器欄第 %d 列有說明" % (slot + 1))
	var empty := hud.weapon_bar.get_child(Loadout.slot_limit() - 1) as Control
	check(not empty.get_tooltip().contains("{"), "an empty weapon slot only says that it is empty")
	await end_level(level)


func _test_cyber_motion() -> void:
	var original := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var level := await start_level(PropsSuite.level_data())
	var cyber := level.player.cyber
	var gauge := level.hud.cyber_gauge
	cyber.charge = CyberSystem.MAX_CHARGE
	cyber.debug_set_ability(Progression.find_ability(&"emp_pulse"))
	check(gauge.visible and gauge._ready_to_use and is_equal_approx(gauge._bar.ratio(), 1.0), "reduced motion keeps the ready indicator and full charge")
	check(not gauge.is_processing(), "an ability becoming ready with reduced motion does not start the pulse")
	Settings.set_reduce_ui_motion(false)
	check(gauge.is_processing(), "returning to normal motion starts the current ready pulse")
	Settings.set_reduce_ui_motion(true)
	check(not gauge.is_processing() and gauge._ready_to_use, "enabling reduced motion stops the current pulse immediately")
	check(cyber.try_activate() and not gauge._ready_to_use and gauge._bar.ratio() < 1.0, "reduced motion still displays spent charge")
	Settings.set_reduce_ui_motion(original)
	await end_level(level)


func _check_consumable_feedback(level: Level, language: String) -> void:
	var player := level.player
	var bag := player.consumables
	var hud := level.hud
	var med := ConsumableBag.find(&"med_injector")
	var cell := ConsumableBag.find(&"shield_cell")
	var messages := {
		"zh": ["生命已滿", "沒有醫療針", "回復 1 格生命", "護盾已滿"],
		"ja": ["ライフは満タンです", "回復注射がありません", "ライフが1回復", "ガードは満タンです"],
		"en": ["Health is full", "No Med Injector left", "restored 1 health", "Guard is full"],
	}
	var quick := InputEventAction.new()
	quick.action = &"use_item"
	quick.pressed = true
	player._unhandled_input(quick)
	check(hud.toast_banner._label.text == messages[language][0] and bag.count(med.id) == 1,
		"%s quick use warns at full health without consuming the item" % language)
	bag.take(med.id)
	player._unhandled_input(quick)
	check(hud.toast_banner._label.text == messages[language][1], "%s quick use labels empty stock" % language)
	bag.add(med)
	var page := ConsumablesPage.new()
	page.context = InventoryContext.new(player)
	var result: Array[String] = []
	page.context.message.connect(func(text: String, _warning: bool) -> void: result.append(text))
	player.health.current = player.health.max_health - 1
	check(page._activate_entry(ConsumableBag.catalog().find(med)) and bag.count(med.id) == 0
		and result.size() == 1 and result.back().contains(messages[language][2]),
		"%s inventory reports one actual point of healing and spends one item" % language)
	player.guard = player.guard_max()
	var cell_index := ConsumableBag.catalog().find(cell)
	check(not page._activate_entry(cell_index) and bag.count(cell.id) == 1 and result.back() == messages[language][3],
		"%s full guard remains stocked and explains why it cannot be used" % language)
	player._guard_lockout_left = 0.1
	check(page._activate_entry(cell_index) and bag.count(cell.id) == 0 and not player.is_guard_broken(),
		"%s an item can still clear a guard break when the guard gauge is full" % language)
	page.free()


func _test_localized_hud_help() -> void:
	var original := Story.language
	var original_guard_hint := Player._block_hint_shown
	var was_gamepad := InputBindings.using_gamepad
	var previous_device := InputBindings.active_device
	var item_names := {"zh": ["醫療針", "護盾電池"],
		"ja": ["回復注射", "シールド電池"], "en": ["Med Injector", "Shield Cell"]}
	var guard_messages := {
		"zh": ["快被打中時", "破防！"],
		"ja": ["当たる直前に", "ガードが崩れた。"],
		"en": ["right before it hits", "Your guard broke."],
	}
	var locales := {
		"zh": ["暫停，按鍵在設定裡看", "剩 3 條命", "使用", "背包", "充滿後"],
		"ja": ["ポーズ。キーは設定で確認", "残機 ×3", "使う", "所持品", "溜まったら"],
		"en": ["Pause. Keys are in Settings", "Lives ×3", "Use", "Bag", "when it's full"],
	}
	var legacy := ConsumableData.new()
	legacy.display_name = "原名"
	legacy.description = "原效果"
	legacy.localized_names["en"] = "Fallback"
	legacy.localized_names["ja"] = " "
	check(legacy.display_name_for("ja") == "Fallback", "a blank item translation follows the English fallback")
	check(legacy.display_name_for("unknown") == "原名" and legacy.description_for("en") == "原效果",
		"older items fall back to their authored text")
	for language: String in locales:
		Story.set_language(language)
		var level := await start_level(PropsSuite.level_data(), 2)
		var hud := level.hud
		check(hud._controls.text == locales[language][0] and hud._lives_label.text == locales[language][1],
				"%s HUD presents the opening help and remaining lives in the selected language" % language)
		var cap := Keycap.text_of(hud._hint_caps[0])
		check(cap == InputBindings.primary_label(&"pause"), "%s HUD still shows the active pause binding" % language)
		var bag := level.player.consumables
		var items := hud._items_label
		bag.restore({})
		check(not items.visible, "%s HUD removes the hover target when the bag is empty" % language)
		bag.add(ConsumableBag.find(&"shield_cell"))
		check(items.visible and items.tooltip_text.contains(locales[language][3]) and items.tooltip_text.contains(InputBindings.primary_label(&"inventory")),
				"%s HUD points to the inventory when no quick item is carried" % language)
		bag.add(ConsumableBag.find(&"med_injector"))
		for expected_name: String in item_names[language]:
			check(items.text.contains(expected_name + " ×1"), "%s HUD uses the localized consumable name" % language)
		check(items.tooltip_text.contains(locales[language][2]) and items.tooltip_text.contains(InputBindings.primary_label(&"use_item")),
				"%s HUD says how to use the current quick item" % language)
		check(hud.cyber_gauge.tooltip_text.contains(locales[language][4]) and hud.cyber_gauge.tooltip_text.contains(InputBindings.primary_label(&"ability")),
				"%s HUD explains cyber charge and the current activation binding" % language)
		var player := level.player
		_check_consumable_feedback(level, language)
		InputBindings._set_device(false, -1)
		Player._block_hint_shown = false
		player.is_blocking = true
		player._block_time = player.parry_window_length() + 1.0
		var shot := DamageInfo.create(1, Combat.Team.ENEMY, &"guard_copy", -player.aim_dir)
		shot.is_projectile = true
		check(player._guard(shot) == Hurtbox.Guard.BLOCK and player.is_blocking, "an ordinary hit starts the guard hint")
		var label := hud.toast_banner._label
		var keyboard_label := InputBindings.primary_label(&"block")
		check(label.text.contains(guard_messages[language][0]) and label.text.contains(keyboard_label),
				"%s guard advice uses the current keyboard and mouse binding" % language)
		InputBindings._set_device(true, 0)
		check(label.text.contains(InputBindings.primary_label(&"block")) and not label.text.contains(keyboard_label),
				"%s an already visible guard hint updates after switching device" % language)
		player.guard = 1.0
		check(player._guard(shot) == Hurtbox.Guard.BLOCK and player.is_guard_broken() and label.text == guard_messages[language][1],
				"%s localizes break feedback at the actual guard break" % language)
		InputBindings._set_device(was_gamepad, previous_device)
		await end_level(level)
	Player._block_hint_shown = original_guard_hint
	Story.set_language(original)


func _test_localized_dialogue_continue() -> void:
	var language := Story.language
	var device := InputBindings.active_device
	var gamepad := InputBindings.using_gamepad
	var layer := DialogueLayer.new()
	runner.add_child(layer)
	var lines: Array[Dictionary] = [{"name": "老K", "color": Color.WHITE, "portrait": "", "text": "準備好了就出發。"}]
	var labels := {"zh": "繼續", "ja": "続ける", "en": "Continue"}
	for locale: String in labels:
		Story.language = locale
		InputBindings._set_device(false, -1)
		layer.start_cinematic(&"test_continue_dialogue", lines)
		check(layer._continue.text == InputBindings.format("{ui_accept} " + labels[locale]),
				"dialogue shows the current locale and keyboard confirmation: " + locale)
		InputBindings._set_device(true, 999)
		check(layer._continue.text == InputBindings.format("{ui_accept} " + labels[locale]),
				"open dialogue refreshes the confirmation after changing devices: " + locale)
		layer.cancel_cinematic()

		layer.enqueue_radio(&"test_continue_radio", lines, true)
		check(layer._radio_continue.text == InputBindings.format("{ui_accept} " + labels[locale]),
				"important radio shows a localized controller confirmation: " + locale)
		InputBindings._set_device(false, -1)
		check(layer._radio_continue.text == InputBindings.format("{ui_accept} " + labels[locale]),
				"open radio refreshes the confirmation after changing devices: " + locale)
		layer.cancel_radio()
	Story.language = language
	InputBindings._set_device(gamepad, device)
	layer.queue_free()
	await frames(1)


func _test_radio_panel() -> void:
	Story._scenes["test_radio_panel"] = {"mode": "radio", "lines": [{"speaker": "mei", "text": "測試通訊。"}]}
	var layer: DialogueLayer = Story._layer
	# 清掉前面測試留下的通訊佇列與面板，才看得到滑入。
	layer._radio_queue.clear()
	layer._radio_active = false
	layer._radio_root.visible = false
	layer._radio_root.modulate.a = 0.0
	check(Story.play(&"test_radio_panel", false), "可以播放通訊")
	# 播放會同步設定滑入起點；等三個影格可能已超過 0.15 秒，不能代表「剛出現」。
	check(layer._radio_root.visible and layer._radio_root.modulate.a < 1.0, "通訊面板從側邊滑入（剛出現時還沒完全不透明）")
	for i in 40:
		await runner.get_tree().physics_frame
	check(layer._radio_root.modulate.a > 0.95 and layer._radio_root.position.is_equal_approx(layer._radio_home), "滑入後停在定位")
	var home := layer._radio_home
	layer._radio_home = home - Vector2(0, 6)
	layer._position_radio(true)
	check(layer._radio_home.is_equal_approx(home - Vector2(0, 6)), "沒有東西擋住時，正在讀的通訊留在原地")
	layer._position_radio()
	check(layer._radio_home.is_equal_approx(home), "下一句重新找位置")
	Story._scenes.erase("test_radio_panel")
	for i in 400:
		await runner.get_tree().physics_frame
		if not layer._radio_active:
			break


## NE-505：通訊框與「挑戰完成」橫幅同時出現時不疊在一起，兩段字都讀得到；只有橫幅時位置不變。
func _test_banner_below_radio() -> void:
	var level := await start_level(PropsSuite.level_data())
	var hud := level.hud
	var banner := hud.toast_banner
	var layer: DialogueLayer = Story._layer
	hud.show_toast("檢查點已啟用")
	await frames(4)
	check(is_equal_approx(banner.position.y, Hud.TOAST_HOME.y), "只有橫幅時停在原本的位置")
	for i in 200:
		await runner.get_tree().physics_frame
		if not banner.is_showing() and not layer._radio_active:
			break
	Story._scenes["test_radio_banner"] = {"mode": "radio", "lines": [{"speaker": "mei", "text": "通訊和挑戰完成同時出現時，兩段字都要讀得到。"}]}
	check(Story.play(&"test_radio_banner", false), "可以播放通訊")
	for i in 30:
		await runner.get_tree().physics_frame
	var reading := DialogueLayer.radio_rect()
	hud.show_toast("挑戰完成：測試（+10 信用點）")
	await frames(6)
	var radio := DialogueLayer.radio_rect()
	check(reading.has_area() and radio.position.is_equal_approx(reading.position), "正在讀的通訊框不會因為橫幅出現而跳開（%s → %s）" % [reading, radio])
	var box := Rect2(banner.position, banner.size)
	check(radio.has_area() and banner.is_showing(), "通訊框與橫幅同時在畫面上")
	check(not radio.intersects(box), "橫幅排在通訊框下方、不重疊（通訊 %s，橫幅 %s）" % [radio, box])
	check(box.end.y < 233.0, "排下來的橫幅仍在畫面上半部、不進對話框的位置")
	var spoken_at := layer._radio_root.position
	layer._radio_root.position.y = 320.0
	check(DialogueLayer.radio_rect().position.y > 300.0 and hud._free_toast_row() + banner.size.y <= 360.0, "話說在畫面最底下時，橫幅不會被擠出畫面")
	layer._radio_root.position = spoken_at
	Story._scenes.erase("test_radio_banner")
	for i in 400:
		await runner.get_tree().physics_frame
		if not layer._radio_active:
			break
	await end_level(level)


## 通訊的外觀（NE-592）：一塊反白的名字和一句話，沒有框；一出現就是整句的高度，之後接短句會縮回去；水平置中、不出畫面。
func _test_radio_card() -> void:
	var level := await start_level(PropsSuite.level_data())
	var layer: DialogueLayer = Story._layer
	var old_skip := Story.auto_skip
	Story.auto_skip = false
	layer.cancel_radio()
	await frames(2)
	var card := layer._radio_root as RadioCard
	var long_line: Array[Dictionary] = [{"name": "老K", "text": "倉庫的電是從隔壁偷接的，燈會閃。看到快壞的燈就繞過去，別站在下面。"}]
	layer.enqueue_radio(&"test_card_long", long_line)
	await frames(6)
	check(layer._radio_name.text == "老K" and (card.name_label.get_theme_stylebox(&"normal") as StyleBoxFlat).bg_color == UiStyle.color(&"accent"),
			"名字是反白的一塊（%s）" % layer._radio_name.text)
	var early := card.size.y
	for i in 600:
		if layer._radio_text.visible_ratio >= 1.0:
			break
		await frames(1)
	await frames(3)
	var tall := card.size.y
	var view := card.get_viewport_rect()
	check(layer._radio_text.get_line_count() >= 2 and is_equal_approx(early, tall), "一出現就是整句的高度，逐字顯示時不會中途長高（%.0f → %.0f）" % [early, tall])
	check(card.get_global_rect().grow(1.0).encloses(layer._radio_text.get_global_rect()) and view.encloses(card.get_global_rect())
			and absf(card.get_global_rect().get_center().x - view.get_center().x) <= 2.0, "整句在畫面下方置中（%s）" % card.get_global_rect())
	layer.cancel_radio()
	var short_line: Array[Dictionary] = [{"name": "不明訊號", "text": "有人嗎。"}]
	layer.enqueue_radio(&"test_card_short", short_line)
	for i in 60:
		await frames(1)
		if card.size.y < tall - 2.0:
			break
	check(card.size.y < tall - 2.0, "長句之後接短句會縮回去（%.0f → %.0f）" % [tall, card.size.y])
	layer.cancel_radio()
	Story.auto_skip = old_skip
	await end_level(level)


## A declared screen-space obstacle exercises placement, not character art.
func _test_radio_clearance() -> void:
	var layer: DialogueLayer = Story._layer
	var previous_skip := Story.auto_skip
	Story.auto_skip = false
	Story.reset_active_presentation(&"test_setup")
	var obstacle := Node.new()
	runner.get_tree().root.add_child(obstacle)
	var screen_rect := Rect2(Vector2(302, 312), Vector2(36, 36))
	var world_rect := layer.get_viewport().get_canvas_transform().affine_inverse() * screen_rect
	PromptLayout.add_obstacle(obstacle, func() -> Rect2: return world_rect)
	Story._scenes["test_radio_clearance"] = {"mode": "radio", "freeze": true, "lines": [{"speaker": "mei", "text": "通訊閱讀期間保留完整的角色空間。"}]}
	check(Story.play(&"test_radio_clearance", false), "radio clearance retains the real presentation input")
	var clear := true
	for i in 16:
		await frames(1)
		clear = clear and not layer._radio_root.get_global_rect().intersects(screen_rect)
	check(clear, "radio remains clear of registered actors throughout its entrance")
	check(layer._safe_rect.encloses(layer._radio_root.get_global_rect()), "radio clearance stays inside the cinematic safe rectangle")
	check(layer._radio_active and not Story.progress_snapshot().has(&"test_radio_clearance"), "radio positioning does not finish or advance the unread presentation")
	Story.reset_active_presentation(&"test_teardown")
	Story._scenes.erase("test_radio_clearance")
	obstacle.queue_free()
	await frames(1)
	Story.auto_skip = previous_skip


func _test_radio_tall_clearance(reduced: bool) -> void:
	var layer: DialogueLayer = Story._layer
	var previous_skip := Story.auto_skip
	var previous_scale := Settings.get_ui_text_scale()
	var previous_motion := Settings.get_reduce_ui_motion()
	Story.auto_skip = false
	Story.reset_active_presentation(&"test_setup")
	Settings.set_ui_text_scale(1.2)
	Settings.set_reduce_ui_motion(reduced)
	var obstacle := Node.new()
	runner.get_tree().root.add_child(obstacle)
	var screen_rect := Rect2(Vector2(282, 117), Vector2(65, 138))
	var world_rect := layer.get_viewport().get_canvas_transform().affine_inverse() * screen_rect
	PromptLayout.add_obstacle(obstacle, func() -> Rect2: return world_rect)
	var hud_obstacle := Node.new()
	runner.get_tree().root.add_child(hud_obstacle)
	var hud_rect := layer.get_viewport().get_canvas_transform().affine_inverse() * Rect2(328, 0, 312, 110)
	PromptLayout.add_obstacle(hud_obstacle, func() -> Rect2: return hud_rect)
	Story._scenes["test_radio_tall_clearance"] = {"mode": "radio", "freeze": true, "lines": [{"speaker": "mei", "text": "Welcome to Skydome Backup Service. Your backup is complete."}]}
	check(Story.play(&"test_radio_tall_clearance", false), "tall radio uses the real reader at enlarged text size")
	check(not layer._radio_root.get_global_rect().intersects(screen_rect) and (layer._radio_root.modulate.a >= 0.99 if reduced else layer._radio_root.modulate.a < 1.0), "blocked entrance respects motion preference and starts in clear space")
	await frames(3)
	check(not layer._radio_root.get_global_rect().intersects(screen_rect), "tall radio finds the available edge slot between actor and screen boundary")
	check(layer._safe_rect.encloses(layer._radio_root.get_global_rect()), "enlarged radio remains fully inside the safe rectangle")
	check(layer._radio_active and not Story.progress_snapshot().has(&"test_radio_tall_clearance"), "edge placement preserves unread radio state")
	Story.reset_active_presentation(&"test_teardown")
	Story._scenes.erase("test_radio_tall_clearance")
	obstacle.queue_free()
	hud_obstacle.queue_free()
	await frames(1)
	Settings.set_ui_text_scale(previous_scale)
	Settings.set_reduce_ui_motion(previous_motion)
	Story.auto_skip = previous_skip


func _test_radio_crowded_gutter() -> void:
	var layer: DialogueLayer = Story._layer
	var old_skip := Story.auto_skip
	var old_scale := Settings.get_ui_text_scale()
	var old_motion := Settings.get_reduce_ui_motion()
	Story.auto_skip = false
	Story.reset_active_presentation(&"test_setup")
	Settings.set_ui_text_scale(1.2)
	Settings.set_reduce_ui_motion(true)
	var reservations: Array[Rect2] = [Rect2(156.75, 109.82, 71, 39), Rect2(142, 156, 72, 23),
		Rect2(518, 8, 110, 30), Rect2(12, 270, 132, 78), Rect2(16, 111, 61, 143),
		Rect2(183, 116, 65, 139), Rect2(261, 115, 63, 139), Rect2(625, 114, 63, 139)]
	var owners: Array[Node] = []
	for rect in reservations:
		var owner := Node.new()
		runner.get_tree().root.add_child(owner)
		owners.append(owner)
		var world_rect := layer.get_viewport().get_canvas_transform().affine_inverse() * rect
		PromptLayout.add_obstacle(owner, func() -> Rect2: return world_rect)
	Story._scenes["test_radio_crowded_gutter"] = {"mode": "radio", "freeze": true, "lines": [{"speaker": "voice", "text": "歡迎使用天穹備份服務，備份已經完成。"}]}
	check(Story.play(&"test_radio_crowded_gutter", false), "crowded radio uses the real enlarged reader")
	var clear := true
	for i in 16:
		await frames(1)
		for rect in reservations:
			clear = clear and not layer._radio_root.get_global_rect().intersects(rect)
	check(clear, "crowded radio preserves every actor and HUD reservation")
	check(layer._safe_rect.encloses(layer._radio_root.get_global_rect()), "compact gutter retains the original safe rectangle")
	check(layer._radio_active and not Story.progress_snapshot().has(&"test_radio_crowded_gutter"), "compact gutter preserves unread state and confirmation")
	Story.reset_active_presentation(&"test_teardown")
	Story._scenes.erase("test_radio_crowded_gutter")
	for owner in owners:
		owner.queue_free()
	await frames(1)
	Settings.set_ui_text_scale(old_scale)
	Settings.set_reduce_ui_motion(old_motion)
	Story.auto_skip = old_skip


## 子彈（NE-592）：剩四分之一以下算快沒了；三位數的彈匣也不撐出右下角。心電圖一下心跳一格血，剩一格算快死。
func _test_ammo_and_pulse() -> void:
	var level := await start_level(PropsSuite.level_data())
	await frames(2)
	var board := level.hud.instruments
	board.mag_size = 12
	board.mag = 4
	check(not board.is_ammo_low(), "a third of the magazine is not low")
	board.mag = 3
	check(board.is_ammo_low(), "a quarter of the magazine turns the number red")
	board.mag_size = 200
	board.mag = 200
	var view := Rect2(Vector2.ZERO, Vector2(640, 360))
	check(view.encloses(board._weapon_rect()), "a three-digit magazine stays on screen (%s)" % board._weapon_rect())
	EventBus.player_health_changed.emit(1, 6)
	check(board.is_low(), "one heart left counts as low")
	for i in 60:
		board._pulse.advance(1.0 / 60.0, 1.0)
	check(board._pulse.h < 0.01, "the line catches up with one heart left (%.3f)" % board._pulse.h)
	EventBus.player_health_changed.emit(6, 6)
	check(not board.is_low(), "full health is not low")
	await end_level(level)
	_test_pulse_style()


## 血量的樣子只看比例：從滿血到剩一格每一步都朝同一個方向變，沒有一步跳很多；上限是多少都算得出來。
func _test_pulse_style() -> void:
	var looks := {
		"hue": func(at: float) -> float: return HealthPulse.color_at(at).h * 360.0,
		"height": HealthPulse.height_at,
		"calm": func(at: float) -> float: return -HealthPulse.bpm_at(at),
		"clean": func(at: float) -> float: return -HealthPulse.noise_at(at),
		"even": func(at: float) -> float: return -HealthPulse.uneven_at(at),
		"clear edge": func(at: float) -> float: return -HealthPulse.edge_at(at),
	}
	for name: String in looks:
		var look: Callable = looks[name]
		var span: float = look.call(1.0) - look.call(0.0)
		var worst := 0.0
		var steady := true
		for i in range(200, 0, -1):
			var step: float = look.call(i / 200.0) - look.call((i - 1) / 200.0)
			steady = steady and step >= -0.001
			worst = maxf(worst, step / span)
		check(span > 0.0 and steady and worst < 0.03, "%s follows health without steps (range %.2f, largest step %.3f of it)" % [name, span, worst])
	check(HealthPulse.edge_at(0.4) == 0.0 and HealthPulse.edge_at(0.0) == 1.0, "the red edge starts below about a third")
	for maximum in [1, 6, 99]:
		check(HealthPulse.fraction(maximum, maximum) == 1.0 and HealthPulse.fraction(0, maximum) == 0.0, "full and empty are the ends with %d hearts" % maximum)
		if maximum > 1:
			check(HealthPulse.fraction(1, maximum) == 0.0, "one heart left of %d is the low end" % maximum)
		var pulse := HealthPulse.new()
		pulse.set_health(maximum, maximum)
		check(pulse._samples.count(0.0) < HealthPulse.SAMPLES / 2, "the line is drawn from the first frame")
		var before := pulse._samples.size()
		for i in 90:
			pulse.set_health(maximum - i * maximum / 90, maximum)
			pulse.advance(1.0 / 60.0, 1.0)
		check(is_finite(pulse.h) and pulse._samples.size() == before, "a maximum of %d works all the way down" % maximum)
		pulse.free()
	var motion := Settings.get_reduce_ui_motion()
	var flashes := Settings.get_reduce_flashes()
	var calm := HealthPulse.new()
	Settings.set_reduce_ui_motion(false)
	Settings.set_reduce_flashes(true)
	calm.set_health(6, 6)
	calm.set_health(1, 6)
	var least := INF
	var most := 0.0
	for i in 180:
		calm.advance(1.0 / 60.0, 1.0)
		if i > 90:
			least = minf(least, calm.edge_alpha())
			most = maxf(most, calm.edge_alpha())
	check(calm._hit == 0.0 and least > 0.0 and most - least < 0.0005, "reduced flashes keep the red edge steady and the line unshaken (%.4f to %.4f)" % [least, most])
	Settings.set_reduce_ui_motion(true)
	calm.advance(1.0 / 60.0, 1.0)
	var line := calm._samples.duplicate()
	for i in 30:
		calm.advance(1.0 / 60.0, 1.0)
	check(calm._samples == line, "reduced motion keeps the line still")
	calm.free()
	Settings.set_reduce_ui_motion(motion)
	Settings.set_reduce_flashes(flashes)
	var broken := HealthPulse.validated({"bpm": [150], "hue_curve": "x", "beat": [[0.4, 0.0, 1.0]], "follow": 9.0}, "test_health_pulse_bad")
	check(broken["bpm"] == HealthPulse.DEFAULTS["bpm"] and broken["beat"] == HealthPulse.DEFAULTS["beat"] and broken["follow"] == 9.0, "broken fields fall back one by one")


## 角落儀表（NE-512）：左上生命與右下武器各登記一塊避讓範圍，都留在自己的角落，畫面中央留給世界提示。
func _test_corner_instrument_obstacles() -> void:
	HudRules.layout_override = "corners"
	var level := await start_level(PropsSuite.level_data())
	await frames(4)
	var instruments := level.hud.instruments
	check(instruments != null, "the corner layout builds the instruments")
	if instruments != null:
		instruments.presence.poke()
		instruments.presence.alpha = 1.0
		var view := level.get_viewport().get_canvas_transform().affine_inverse() * level.get_viewport().get_visible_rect()
		var owners := 0
		for owner: Node in PromptLayout._obstacles:
			if is_instance_valid(owner) and owner.get_parent() == instruments:
				owners += 1
				var rect: Rect2 = PromptLayout._obstacles[owner].call()
				check(rect.has_area() and rect.size.x < view.size.x * 0.5 and rect.size.y < view.size.y * 0.5
						and not rect.has_point(view.get_center()),
						"%s keeps to its corner and leaves the centre free" % owner.name)
		check(owners == HudInstruments.CORNERS.size(), "each corner registers its own obstacle (%d)" % owners)
	await end_level(level)
	HudRules.layout_override = ""


## 第一次拿到文件或錄音：拾取紀錄在「取得」那行後面多一行「按鍵＋去背包看」；之後的文件不再重複（NE-510）。
## 直接送取得事件給 HUD，不真的把文件放進存檔（避免旗標留到後面的測試）。
func _check_first_document_hint(hud: Hud) -> void:
	HudRules.forget_taught(Hud.INVENTORY_HINT)
	var picks: Array[StoryItemData] = []
	for item in StoryItems.catalog():
		if item.is_collectible():
			picks.append(item)
		if picks.size() == 2:
			break
	check(picks.size() == 2, "有兩件文件可以測拾取提示")
	if picks.size() < 2:
		return
	var hint := InputBindings.format(HudRules.hint_text(Hud.INVENTORY_HINT))
	for item in picks:
		hud._on_story_item_acquired(item)
		hud.show_toast(StoryItems.acquire_message(item))
		await frames(2)
	var lines := hud.pickup_feed.lines()
	check(not hint.is_empty() and lines.count(hint) == 1 and lines.find(hint) == lines.find(StoryItems.acquire_message(picks[0])) + 1,
		"第一次取得文件：取得那行後面接一行去背包看的提示，之後不再重複（%s）" % " | ".join(lines))
	check(HudRules.taught(Hud.INVENTORY_HINT), "提示記為教過")
