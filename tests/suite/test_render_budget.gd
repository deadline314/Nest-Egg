class_name RenderBudgetSuite
extends TestSuite
## 效能退步檢查（NE-581）：三檔各進最重的場景，數「會決定顯示卡時間的東西」有沒有超過 data/release/render_budget.json。
## 這裡不量顯示卡時間（自動測試沒有顯示卡）；實際時間用 tools/render_cost_probe.tscn --check 量。

const STORAGE := "user://test_render_budget.cfg"
## 關卡：欄。和 design/08-lighting/PERFORMANCE_BUDGET.md 的最重場景相同。
const SPOTS: Dictionary[String, int] = {"ch1_street": 6, "ch3_mezzanine": 51, "ch4_factory_relay": 72}


func run() -> void:
	_test_tiers()
	await _test_picker()
	await _test_scaled_world()
	await _test_covered_level()
	await _test_still_level()
	for level_id in SPOTS:
		await _test_spot(level_id, SPOTS[level_id])


func _test_tiers() -> void:
	for path in EntryWarmup.COMBAT_SHADERS:
		check(ResourceLoader.exists(path), "%s is prepared before the first fight" % path)
	var budgets := RenderLoad.budgets()
	for tier: int in RenderLoad.TIER_KEYS:
		check(not RenderLoad.tier_budget(tier, "load").is_empty() and not RenderLoad.tier_budget(tier, "gpu").is_empty(), "%s has budgets" % RenderLoad.TIER_KEYS[tier])
	if budgets.size() == 3:
		check(float(budgets["low"]["gpu"]["gpu_ms"]) <= float(budgets["high"]["gpu"]["gpu_ms"]) / 3.0, "the low level is allowed a third of the high one at most")
	check(not RenderLoad.over_budget({"lights": 9}, {"lights": 8}).is_empty() and RenderLoad.over_budget({"lights": 8}, {"lights": 8}).is_empty(), "one light too many is reported")
	check(not RenderLoad.over_budget({}, {"lights": 8}).is_empty(), "a limit nobody measures is reported")
	check(is_equal_approx(RenderScale.scale_for(540, 1080.0), 0.5) and is_equal_approx(RenderScale.scale_for(540, 480.0), 1.0)
			and is_equal_approx(RenderScale.scale_for(0, 2160.0), 1.0) and is_equal_approx(RenderScale.scale_for(540, 2160.0), RenderScale.MIN_SCALE), "the inner resolution follows the window")


## 自動挑檔：第一個夠快的檔位就用；全都太慢就用低檔，而且不浪費時間量低檔。
func _test_picker() -> void:
	for sample: Array in [[2.0, 1.0, LightQuality.Tier.HIGH, 1], [20.0, 5.0, LightQuality.Tier.MEDIUM, 2], [60.0, 40.0, LightQuality.Tier.LOW, 2]]:
		var asked: Array[int] = []
		var chosen: int = await QualityPicker.choose(func(tier: int) -> float:
			asked.append(tier)
			return sample[0] if tier == LightQuality.Tier.HIGH else sample[1])
		check(chosen == sample[2] and asked.size() == sample[3], "a computer that needs %.0f ms on high gets %s" % [sample[0], RenderLoad.TIER_KEYS[chosen]])
	var saved := Settings.storage_path()
	Settings.use_storage(STORAGE)
	check(not Settings.has_light_quality(), "a fresh settings file has no level chosen yet")
	Settings.set_light_quality(LightQuality.Tier.LOW)
	check(Settings.has_light_quality(), "a chosen level is kept")
	Settings.reset_display()
	check(not Settings.has_light_quality(), "restoring the defaults measures the computer again")
	_restore_settings(saved)


## 視窗 1080 線：低檔的關卡只畫 540 線，說明文字與視窗其他東西不縮；切回高檔後視窗恢復原狀。
func _test_scaled_world() -> void:
	var saved := Settings.storage_path()
	Settings.use_storage(STORAGE)
	var window := runner.get_window()
	var size := window.size
	window.size = Vector2i(1920, 1080)
	var level := await start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var scaler := level.find_child("RenderScale", false, false) as RenderScale
	for tier: int in RenderLoad.TIER_KEYS:
		Settings.set_light_quality(tier)
		await frames(3)
		var lines := LightQuality.render_lines()
		var actual := int(RenderLoad.measure(level)["offscreen_lines"])
		check(actual == lines, "%s draws the level with %d lines (%d)" % [RenderLoad.TIER_KEYS[tier], lines, actual])
		check((window.canvas_cull_mask == RenderScale.WINDOW_MASK) == (lines > 0), "%s: the window leaves the level to the small picture" % RenderLoad.TIER_KEYS[tier])
		if lines > 0:
			check(scaler._items.size() > 0 and level.visibility_layer & 1 == 0, "%s: the prompts are drawn at full resolution (%d)" % [RenderLoad.TIER_KEYS[tier], scaler._items.size()])
			scaler._process(0.0)  # 這裡停在物理步驟與畫面更新之間；畫面送出前那一次由引擎呼叫
			check(scaler.world_viewport().canvas_transform == window.canvas_transform, "%s: the small picture follows the camera" % RenderLoad.TIER_KEYS[tier])
			# 跟著視窗的關卡畫布走（follow_viewport_enabled）會連同那張畫布一起被移到遠處，提示就全部不見。
			check(not scaler._sharp.follow_viewport_enabled and scaler._sharp.transform == window.canvas_transform, "%s: the prompts follow the camera on their own" % RenderLoad.TIER_KEYS[tier])
	Settings.set_light_quality(LightQuality.Tier.LOW)
	await frames(2)
	# 掛在一般 Node 底下的東西（例如限時挑戰的部件）也要進小畫面；疊加層（HUD）不能進。
	var plain := Node.new()
	var loose := Node2D.new()
	plain.add_child(loose)
	var overlay := CanvasLayer.new()
	var label := Node2D.new()
	overlay.add_child(label)
	level.add_child(plain)
	level.add_child(overlay)
	await frames(3)
	scaler._process(0.0)
	check(loose.visibility_layer & RenderScale.WORLD_LAYER != 0 and loose.visibility_layer & 1 == 0, "things under a plain node are drawn in the small picture too")
	check(label.visibility_layer == 1, "overlays stay on the window")
	await end_level(level)
	await frames(2)
	check(window.canvas_cull_mask == RenderScale.FULL_MASK and is_equal_approx(LightKit.glow_gain, 1.0), "leaving the level gives the window back")
	window.size = size
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	_restore_settings(saved)


## 舞台過場蓋滿畫面時關卡不畫；過場的畫面一收掉就恢復。
func _test_covered_level() -> void:
	var level := await start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var scaler := level.find_child("RenderScale", false, false) as RenderScale
	var post := scaler._post
	var cover := Node.new()
	runner.add_child(cover)
	cover.add_to_group(UiLayers.HIDES_LEVEL_GROUP)
	scaler._sync_cover()
	check(scaler.is_covered() and not post.visible and not LightKit.environment().glow_enabled, "a full-screen cutscene stops the level, its post effects and the glow")
	cover.remove_from_group(UiLayers.HIDES_LEVEL_GROUP)
	scaler._sync_cover()
	check(not scaler.is_covered() and post.visible and LightKit.environment().glow_enabled, "the level comes back in the same frame the cutscene picture goes away")
	cover.add_to_group(UiLayers.HIDES_LEVEL_GROUP)
	scaler._sync_cover()
	await end_level(level)
	await frames(2)
	check(LightKit.environment().glow_enabled, "leaving a covered level gives the glow back")
	cover.free()


## 暫停中開著選單時，後面的關卡停在最後一張；關掉選單就繼續畫（NE-639）。
func _test_still_level() -> void:
	var saved := Settings.storage_path()
	Settings.use_storage(STORAGE)
	Settings.set_light_quality(LightQuality.Tier.LOW)
	var window := runner.get_window()
	var size := window.size
	window.size = Vector2i(1920, 1080)
	var level := await start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var scaler := level.find_child("RenderScale", false, false) as RenderScale
	var view := scaler.world_viewport()
	var menu := SceneBackdrop.new()
	runner.add_child(menu)
	scaler._sync_cover()
	check(not scaler.is_still(), "a menu over a running level leaves the level moving")
	runner.get_tree().paused = true
	scaler._sync_cover()
	check(scaler.is_still() and view != null and view.render_target_update_mode == SubViewport.UPDATE_ONCE, "a menu over a paused level holds its last picture")
	menu.visible = false
	scaler._sync_cover()
	check(not scaler.is_still() and view != null and view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "the level is drawn again as soon as the menu closes")
	runner.get_tree().paused = false
	menu.free()
	await end_level(level)
	window.size = size
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	_restore_settings(saved)


func _test_spot(level_id: String, column: int) -> void:
	var saved := Settings.storage_path()
	Settings.use_storage(STORAGE)
	var level := await start_level(load("res://data/levels/%s.tres" % level_id) as LevelData)
	var tile := float(level._layout.tile_size)
	level.player.global_position = Vector2(column * tile + 8.0, level._layout.floor_below(column, 5) - 2.0)
	level.camera.snap_to_target()
	await frames(3)
	for tier: int in RenderLoad.TIER_KEYS:
		Settings.set_light_quality(tier)
		await frames(3)
		level._light_budget.refresh()
		var actual := RenderLoad.measure(level)
		print("RENDER_LOAD %s %s %s" % [level_id, RenderLoad.TIER_KEYS[tier], JSON.stringify(actual)])
		var problems := RenderLoad.over_budget(actual, RenderLoad.tier_budget(tier, "load"))
		check(problems.is_empty(), "%s stays inside the %s budget: %s" % [level_id, RenderLoad.TIER_KEYS[tier], "; ".join(problems)])
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await end_level(level)
	_restore_settings(saved)


func _restore_settings(path: String) -> void:
	Settings.use_storage(path)
	DirAccess.remove_absolute(STORAGE)
