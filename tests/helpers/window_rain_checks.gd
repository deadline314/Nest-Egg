extends RefCounted
## BG-108：窗上的雨——窗戶擺設的資料表與掛法、關卡裡窗跟著雨勢與閃電、乾的區域不畫、暫停時停住、減少動態變慢、
## 室內靠窗聽得到雨打窗；過場舞台上畫的窗用自己的時鐘（暫停樹照常動）並跟著舞台的閃電亮。
## 壞資料的來源名含 test_weather_bad／test_staged_bad，執行器會忽略它的錯誤輸出。

const FRAME := 1.0 / 60.0
const WARD_WINDOW := &"nursing_ward__rain_window_wide"


static func run(suite: TestSuite) -> void:
	_check_table(suite)
	await _check_attach(suite)
	await _check_level(suite)
	await _check_stage(suite)


static func _check_table(suite: TestSuite) -> void:
	var table := WindowRain.table()
	suite.check(table.has(String(WARD_WINDOW)) and table.size() >= 4, "the window table lists the ward, office, kitchen and street windows (%d)" % table.size())
	for id: String in table:
		var known := ResourceLoader.exists("res://data/environment/props/%s.tres" % id)
		if not known:
			for dir in DirAccess.get_directories_at("res://data/environment/scene_props"):
				if ResourceLoader.exists("res://data/environment/scene_props/%s/%s.tres" % [dir, id]):
					known = true
					break
		suite.check(known, "window %s is a real scene prop" % id)
	WindowRain.use_table({"props": {"good": {"glass": [0.1, 0.1, 0.9, 0.9], "inside": true}, "backwards": {"glass": [0.9, 0.1, 0.1, 0.9], "inside": true},
			"three": {"glass": [0.1, 0.1, 0.9], "inside": true}, "no_side": {"glass": [0.1, 0.1, 0.9, 0.9]}, "outside_unit": {"glass": [0.1, 0.1, 1.5, 0.9], "inside": false},
			"bad_open": {"glass": [0.1, 0.1, 0.9, 0.9], "inside": true, "open": "yes"}}}, "test_weather_bad_windows")
	var bad := WindowRain.table()
	suite.check(bad.has("good") and bad.size() == 1, "broken window entries are logged and skipped, good ones kept")
	WindowRain.use_table(7, "test_weather_bad_windows_root")
	suite.check(WindowRain.table().is_empty(), "a broken window file leaves every window dry instead of crashing")
	WindowRain._table_loaded = false
	WindowRain.table()


## 擺設掛上窗：玻璃範圍跟著擺設大小，左右翻轉時鏡像；從室內看的窗才登記成聽得到；不在表上的擺設不掛。
static func _check_attach(suite: TestSuite) -> void:
	var host := Node2D.new()
	suite.runner.add_child(host)
	var window := WindowRain.attach_to_prop(host, WARD_WINDOW, Vector2(200, 100), false)
	var flipped_host := Node2D.new()
	suite.runner.add_child(flipped_host)
	var flipped := WindowRain.attach_to_prop(flipped_host, WARD_WINDOW, Vector2(100, 100), true)
	var outside_host := Node2D.new()
	suite.runner.add_child(outside_host)
	var outside := WindowRain.attach_to_prop(outside_host, &"rain_chase_alley__ali_window", Vector2(100, 100), false)
	suite.check(window != null and window.position.is_equal_approx(Vector2(22, 13)) and window.size.is_equal_approx(Vector2(156, 74)),
			"a window's glass follows the prop size (%s %s)" % [window.position if window else Vector2.ZERO, window.size if window else Vector2.ZERO])
	suite.check(flipped != null and is_equal_approx(flipped.position.x, 11.0), "a flipped prop mirrors its glass")
	suite.check(window != null and window.material == WindowRain.level_material(), "every window in a level shares one material (one set of weather values per frame)")
	suite.check(WindowRain.attach_to_prop(host, &"no_such_window_prop", Vector2(10, 10), false) == null, "props not in the table get no window rain")
	var vent := WindowRain.attach_to_prop(host, &"ch2_medic_transport__vent_window", Vector2(100, 100), false)
	suite.check(vent != null and vent.open and vent.inside and not window.open, "a louvred vent is open (rain and lightning between the slats, no drops on glass)")
	suite.check(WindowRain.active().has(window) and outside != null and not outside.inside and not WindowRain.active().has(outside),
			"windows seen from inside are listed for the window sound, a window seen from the street is not")
	host.global_position = Vector2(1000, 500)
	suite.check(is_equal_approx(WindowRain.nearness(Vector2(1100, 560)), 1.0) and WindowRain.nearness(Vector2(1000 + 156 + WindowRain.HEAR_FAR + 40, 560)) == 0.0
			and WindowRain.nearness(Vector2(1100, 560 + WindowRain.HEAR_HEIGHT + 200)) == 0.0, "the window sound is full beside the glass and gone far away or on another floor")
	var listed := WindowRain.active().size()
	host.free()
	flipped_host.free()
	outside_host.free()
	await suite.frames(1)
	suite.check(WindowRain.active().size() == listed - 3, "freed windows are no longer listed")


static func _check_level(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch4_ward_lamp_bay.tres") as LevelData)
	var rain := level._rain
	var prop: Node2D = null
	for node in suite.runner.get_tree().get_nodes_in_group(PropNode.GROUP):
		if (node as Node).get(&"data") != null and (node.get(&"data") as PropData).id == WARD_WINDOW:
			prop = node
	var window: WindowRain = prop.get_node_or_null(^"WindowRain") if prop != null else null
	suite.check(rain != null and window != null, "the ward's rain window carries window rain")
	if rain == null or window == null:
		await suite.end_level(level)
		return
	suite.check(window.source != null and window.source_uv.size.x > 0.0, "the ward window reads its own painted glass, so the flash lights the painted sky and the sill plant stays in front")
	var shared := WindowRain.level_material()
	rain._update(FRAME)
	suite.check(is_equal_approx(float(shared.get_shader_parameter(&"rain")), rain.current_rain()) and rain.current_rain() > 0.0,
			"the window follows the area's rain (%.2f)" % float(shared.get_shader_parameter(&"rain")))
	# 暫停（暫停選單）：雨停住，窗上的雨也停住。
	var clock := float(shared.get_shader_parameter(&"clock"))
	suite.runner.get_tree().paused = true
	await suite.frames(4)
	var frozen := is_equal_approx(float(shared.get_shader_parameter(&"clock")), clock)
	suite.runner.get_tree().paused = false
	suite.check(frozen, "the window rain holds still while the game is paused")
	# 閃電：窗外跟著天空亮，打完就暗回去。
	var lighting: LightingController = level._lighting
	lighting._lightning_gap = 0.0
	var struck := lighting.strike(LightningBolt.Kind.FAR)
	var peak := 0.0
	for i in 60:
		lighting._update_lightning(FRAME)
		peak = maxf(peak, float(shared.get_shader_parameter(&"flash")))
	for i in 120:
		lighting._update_lightning(FRAME)
	suite.check(struck and peak > 0.1 and is_equal_approx(WindowRain.level_flash(), 0.0), "a lightning flash lights the sky outside the window and fades (peak %.2f)" % peak)
	# 減少動態：雨絲與水痕變慢。
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	rain._update(FRAME)
	suite.check(is_equal_approx(float(shared.get_shader_parameter(&"motion")), WindowRain.REDUCED_MOTION), "reduced motion slows the window rain")
	Settings.set_reduce_ui_motion(reduce)
	rain._update(FRAME)
	# 室內靠窗：雨打窗的聲音；走遠就沒有。
	var audio := rain.audio()
	var player := level.player
	var layout: LevelLayout = level._layout
	var column := int((window.global_position.x + window.size.x * 0.5) / layout.tile_size)
	player.global_position = Vector2(column * layout.tile_size + 8.0, layout.floor_below(column, 4) - 2.0)
	for i in 40:
		rain._update(FRAME)
	var cover := audio.cover() if audio != null else WeatherAudio.Cover.OPEN
	var near_weight := audio.weight(&"window") if audio != null else 0.0
	suite.check(audio != null and cover == WeatherAudio.Cover.INDOOR and near_weight > 0.2,
			"beside the ward window, indoors, the rain on the glass is heard (cover %d, weight %.2f)" % [cover, near_weight])
	player.global_position.x += WindowRain.HEAR_FAR + window.size.x + 200.0
	for i in 40:
		rain._update(FRAME)
	suite.check(audio != null and audio.weight(&"window") == 0.0, "far from any window the glass sound is gone")
	# 閃電淡出可能停在極小的殘光（停在哪裡看機器快慢）：離開區域時一樣要真的歸零。
	WindowRain.set_level_flash(0.6)
	WindowRain.set_level_flash(0.000001)
	WindowRain.reset_level()
	suite.check(WindowRain.level_flash() == 0.0 and float(shared.get_shader_parameter(&"flash")) == 0.0,
			"leaving an area clears even a faint leftover lightning flash")
	# 乾的區域：離開下雨的區域時窗上的雨與閃電歸零；乾的區域沒有雨，不會再寫進去。
	await suite.end_level(level)
	var left_rain := float(shared.get_shader_parameter(&"rain"))
	var left_flash := WindowRain.level_flash()
	var dry := await suite.start_level(load("res://data/levels/ch3_glass_edge.tres") as LevelData)
	suite.check(left_rain == 0.0 and left_flash == 0.0 and dry._rain == null, "after leaving a rainy area the windows are dry (rain %f, flash %f, dry area rain layer %s)" % [left_rain, left_flash, dry._rain])
	await suite.end_level(dry)


## 過場舞台上畫的窗：暫停樹照常動、跟著舞台的閃電亮；寫錯的窗記錄並略過。
static func _check_stage(suite: TestSuite) -> void:
	var stage := StageLibrary.build(&"ch3_late_window")
	suite.runner.add_child(stage)
	var layer := StageLayers.create({"kind": "window_rain", "windows": [[331, 160, 156, 70]], "rain": 0.4}, "BG-108 stage window")
	stage.add_layer(layer)
	var windows := layer.get_children()
	suite.check(windows.size() == 1 and windows[0] is WindowRain and not WindowRain.active().has(windows[0]), "a painted stage window gets window rain in stage space (not heard by the level)")
	# 等它開始處理（加進舞台後下一次處理才開始走）再暫停，量的是「暫停中照常走」。
	for i in 30:
		if float(layer.call(&"clock")) > 0.0:
			break
		await suite.frames(1)
	var clock: float = layer.call(&"clock")
	suite.runner.get_tree().paused = true
	# 等畫面影格，不等物理影格：負載高時一個畫面影格會補跑好幾個物理影格，中間不會處理。
	for i in 4:
		await suite.runner.get_tree().process_frame
	var moving: float = layer.call(&"clock")
	var diag := "can %s/%s mode %d/%d/%d scale %.2f paused %s" % [layer.can_process(), stage.can_process(), layer.process_mode, layer.get_parent().process_mode, stage.process_mode, Engine.time_scale, suite.runner.get_tree().paused]
	suite.runner.get_tree().paused = false
	suite.check(clock > 0.0 and moving > clock, "the stage window keeps raining while a cutscene pauses the game (%.3f -> %.3f, %s)" % [clock, moving, diag])
	stage.set_lightning(0.6, 0.5)
	var shared := (windows[0] as WindowRain).material as ShaderMaterial
	suite.check(shared.get_shader_parameter(&"reads_glass") == false, "a painted stage window has no glass picture to read and rains over the whole glass")
	suite.check(is_equal_approx(float(shared.get_shader_parameter(&"flash")), 0.6) and shared != WindowRain.level_material(), "the stage's lightning lights its painted window, not the level's")
	stage.set_lightning(0.0, 0.5)
	stage.queue_free()
	var bad := StageLayers.create({"kind": "window_rain", "windows": [[0, 0, -5, 4], "x", [1, 2, 3, 4]]}, "test_staged_bad window")
	suite.check(bad != null and bad.get_child_count() == 1, "a broken stage window is logged and skipped, the good one kept")
	bad.free()
	await suite.frames(1)
