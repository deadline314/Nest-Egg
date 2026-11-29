extends RefCounted
## BG-101：每區的天氣資料、和故事線時段表的一致性、雨勢與風接到雨、閃電頻率改由天氣決定、減少介面動態。
## 壞資料用的區域 id 含 test_weather_bad，執行器會忽略它的錯誤輸出。

const STORY_PATH := "res://design/22-living-scenes/STORY_CONSTRAINTS.md"


static func run(suite: TestSuite) -> void:
	Weather.reload()
	_check_data(suite)
	_check_story_table(suite)
	_check_bad_data(suite)
	_check_lightning(suite)
	await _check_rain_layer(suite)
	await _check_level(suite)


static func _check_data(suite: TestSuite) -> void:
	var ids := Weather.area_ids()
	suite.check(ids.size() >= 30, "the weather table lists the story areas (%d)" % ids.size())
	for id in ids:
		var weather := Weather.settings_for(StringName(id))
		for key: String in Weather.FIELDS:
			var limits: Array = Weather.FIELDS[key]
			var value := float(weather.get(key, NAN))
			suite.check(value >= limits[0] and value <= limits[1], "%s: weather %s is set and in range (%s)" % [id, key, value])
	suite.check(is_equal_approx(Weather.settings_for(&"ch1_stall")["rain"], 0.3), "the noodle stall at dawn has light rain")
	suite.check(is_equal_approx(Weather.settings_for(&"ch1_street")["rain"], RainLayer.REFERENCE_RAIN), "the harbour street keeps the original medium rain")
	suite.check(Weather.settings_for(&"ch6_harbor_plaza")["rain"] > 0.9, "the harbour plaza before the broadcast has a downpour")
	suite.check(Weather.settings_for(&"ch6_broadcast_outside")["wind"] < 0.0, "the broadcast forecourt's slanted rain blows the other way")
	suite.check(Weather.settings_for(&"ch1_vault").is_empty(), "an area whose rain is undecided is not in the weather table")


## 故事線的表：「是」的區域有雨、「否」的沒有、「未定」的不在天氣表；天氣表的每一區都在故事線的表裡。
static func _check_story_table(suite: TestSuite) -> void:
	var story := story_rain_table()
	suite.check(story.size() >= 40, "the story table's rain column is readable (%d areas)" % story.size())
	for id: String in story:
		var weather := Weather.settings_for(StringName(id))
		match story[id]:
			"yes":
				suite.check(not weather.is_empty() and weather["rain"] > 0.0, "%s rains as the story table says" % id)
			"no":
				suite.check(not weather.is_empty() and weather["rain"] == 0.0, "%s stays dry as the story table says" % id)
			_:
				suite.check(weather.is_empty(), "%s is undecided in the story table, so the weather table leaves it alone" % id)
	for id in Weather.area_ids():
		suite.check(story.has(id), "weather area %s is in the story table" % id)


## STORY_CONSTRAINTS.md「每區的時間與天氣」的下雨欄：區域 id → "yes"／"no"／"undecided"。
## 「是…」「外面下…」算下雨（室內聽得到、看得到外面的雨），「否…」不下，「未定」不決定。
static func story_rain_table() -> Dictionary:
	var result := {}
	var in_section := false
	for line in FileAccess.get_file_as_string(STORY_PATH).split("\n"):
		if line.begins_with("## 每區的時間與天氣"):
			in_section = true
			continue
		if in_section and line.begins_with("## "):
			break
		if not in_section or not line.begins_with("| ch"):
			continue
		var cells := line.strip_edges().trim_prefix("|").split("|")
		var rain := cells[3].strip_edges()
		var verdict := "undecided"
		if rain.begins_with("否"):
			verdict = "no"
		elif rain.begins_with("是") or rain.begins_with("外面下"):
			verdict = "yes"
		var ident := cells[0].strip_edges().split(" ")[0]
		for part in ident.split("／"):
			result[part if part.begins_with("ch") else "ch4_factory_" + part] = verdict
	return result


static func _check_bad_data(suite: TestSuite) -> void:
	Weather.use_data({
		"presets": {"medium": {"rain": 0.5}, "test_weather_bad_preset": {"rain": "heavy"}},
		"areas": {
			"test_weather_bad_missing": {"preset": "no_such_weather"},
			"test_weather_bad_values": {"preset": "medium", "rain": 3.0, "wind": "east", "fog": 1.0, "gust": 0.2},
			"test_weather_bad_entry": 7,
		},
	}, "test_weather_bad")
	var missing := Weather.settings_for(&"test_weather_bad_missing")
	suite.check(missing == Weather.FALLBACK, "an unknown preset falls back to medium rain")
	var values := Weather.settings_for(&"test_weather_bad_values")
	suite.check(is_equal_approx(values["rain"], 0.5) and is_equal_approx(values["wind"], Weather.FALLBACK["wind"]) and is_equal_approx(values["gust"], 0.2) and not values.has("fog"),
			"out-of-range, non-number and unknown fields are skipped while the good override applies (%s)" % values)
	suite.check(is_equal_approx(Weather.preset("test_weather_bad_preset")["rain"], Weather.FALLBACK["rain"]), "a preset with a broken value keeps the fallback for it")
	suite.check(Weather.settings_for(&"test_weather_bad_entry") == Weather.FALLBACK, "an area entry that is not an object uses medium rain")
	Weather.use_data(null)
	suite.check(Weather.area_ids().is_empty(), "missing weather data leaves every area as it was")
	Weather.reload()


static func _check_lightning(suite: TestSuite) -> void:
	suite.check(is_equal_approx(Weather.lightning_rate(&"ch6_harbor_plaza"), 0.5) and is_equal_approx(Weather.lightning_rate(&"ch6_broadcast_overpass"), 0.5), "the open downpour areas get rare far lightning (%.2f)" % Weather.lightning_rate(&"ch6_harbor_plaza"))
	suite.check(Weather.lightning_rate(&"ch1_street") == 0.0 and Weather.lightning_rate(&"ch6_ali_homefront") == 0.0 and Weather.lightning_rate(&"ch6_rain_chase_alley") == 0.0, "areas whose script has no thunder get no lightning")
	Weather.use_data({"presets": {"storm": {"rain": 0.9, "lightning": 2.0}}, "areas": {"ch1_stall": {"preset": "storm"}, "ch2_harbor_street": {"preset": "storm"}}}, "test_weather_bad_time")
	suite.check(Weather.lightning_rate(&"ch1_stall") == 0.0 and Weather.lightning_rate(&"ch2_harbor_street") == 0.0, "dawn and daytime cancel lightning through the colour script's time of day")
	Weather.reload()
	suite.check(Weather.lightning_rate(&"ch1_vault") == 0.0 and Weather.near_lightning_rate(&"ch1_vault") == 0.0, "an area without weather gets no lightning (lighting profiles no longer decide, BG-102)")
	suite.check(Weather.near_lightning_rate(&"ch6_harbor_plaza") == 0.0 and Weather.near_lightning_rate(&"ch6_broadcast_overpass") == 0.0, "the open downpour areas only get far flashes, never scene-lighting strikes")
	var controller := LightingController.new()
	controller.current.lightning_rate = 3.0
	suite.check(controller.effective_lightning_rate() == 0.0, "the lighting profile's old lightning rate is no longer read")
	controller.lightning_rate = 0.6
	suite.check(is_equal_approx(controller.effective_lightning_rate(), 0.6), "the weather's rate decides")
	controller.free()


static func _check_rain_layer(suite: TestSuite) -> void:
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var counts := {}
	var alphas := {}
	for amount: float in [0.3, RainLayer.REFERENCE_RAIN, 0.95]:
		var rain := RainLayer.new()
		rain.configure({"rain": amount, "swing": 0.0, "wind": 0.16, "gust": 0.55})
		suite.runner.add_child(rain)
		await suite.frames(2)
		counts[amount] = rain.shown_drops(0) + rain.shown_drops(1) + rain.shown_drops(2)
		alphas[amount] = rain.self_modulate.a
		var built := rain._points.size()
		await suite.frames(2)
		suite.check(rain._points.size() == built and built == _expected_vertices(amount), "rain %.2f builds its mesh once for its own peak and drawing never grows it (%d vertices)" % [amount, built])
		rain.free()
	var reference := 0
	for layer: Dictionary in RainLayer.LAYERS:
		reference += int(layer["count"])
	suite.check(counts[RainLayer.REFERENCE_RAIN] == reference, "medium rain draws the original number of drops (%d)" % counts[RainLayer.REFERENCE_RAIN])
	suite.check(counts[0.3] < reference and counts[0.95] > reference, "light rain draws fewer drops and a downpour more (%d / %d / %d)" % [counts[0.3], reference, counts[0.95]])
	suite.check(alphas[0.3] < alphas[RainLayer.REFERENCE_RAIN] and alphas[0.95] <= 1.0, "light rain is fainter and heavy rain never brighter than the original (%.2f / %.2f)" % [alphas[0.3], alphas[0.95]])
	# 雨勢起伏：會變，但每秒變得很少（不會被看成閃爍）。
	var swinging := RainLayer.new()
	swinging.configure({"rain": 0.5, "swing": 0.15, "wind": 0.2, "gust": 0.6})
	suite.runner.add_child(swinging)
	var lowest := 1.0
	var highest := 0.0
	var fastest := 0.0
	var previous := swinging.current_rain()
	var winds := PackedFloat32Array()
	for second in 200:
		swinging._time = float(second)
		var now := swinging.current_rain()
		lowest = minf(lowest, now)
		highest = maxf(highest, now)
		fastest = maxf(fastest, absf(now - previous))
		previous = now
		winds.append(swinging.current_wind())
	suite.check(highest - lowest > 0.15 and highest <= 0.65 + 0.001 and lowest >= 0.35 - 0.001, "rain strength drifts within its swing (%.2f..%.2f)" % [lowest, highest])
	suite.check(fastest < 0.02, "rain strength changes slowly (%.3f per second at most)" % fastest)
	suite.check(winds[0] != winds[50], "gusts change the wind over time")
	Settings.set_reduce_ui_motion(true)
	swinging._time = 30.0
	var steady_wind := swinging.current_wind()
	swinging._time = 61.0
	suite.check(steady_wind == swinging.current_wind() and is_equal_approx(steady_wind, 0.2), "reduced motion: no gusts, the rain keeps its base slant")
	suite.check(is_equal_approx(swinging.current_rain(), 0.5 * RainLayer.REDUCED_MOTION_SCALE), "reduced motion: no swing and fewer drops")
	await suite.frames(2)
	var reduced_count := swinging.shown_drops(0) + swinging.shown_drops(1) + swinging.shown_drops(2)
	suite.check(reduced_count < reference * 0.6, "reduced motion draws fewer drops (%d)" % reduced_count)
	swinging.free()
	Settings.set_reduce_ui_motion(reduce)


## 雨勢 peak 時網格該有的頂點數：每滴一個四邊形，最近的一層再加一個亮頭。
static func _expected_vertices(peak: float) -> int:
	var total := 0
	for i in RainLayer.LAYERS.size():
		var drops := ceili(float(RainLayer.LAYERS[i]["count"]) * peak / RainLayer.REFERENCE_RAIN - 0.001)
		total += drops * (8 if i == RainLayer.LAYERS.size() - 1 else 4)
	return total


static func _check_level(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch6_broadcast_outside.tres") as LevelData)
	var rain := level._rain
	suite.check(rain != null and rain.wind < 0.0 and rain.rain > 0.6, "the broadcast forecourt's rain uses its slanted-rain weather")
	suite.check(is_equal_approx(level._lighting.lightning_rate, Weather.lightning_rate(&"ch6_broadcast_outside")) and is_equal_approx(level._lighting.near_lightning_rate, Weather.near_lightning_rate(&"ch6_broadcast_outside")), "the level hands the weather's lightning rates to the lighting")
	await suite.end_level(level)
	level = await suite.start_level(load("res://data/levels/ch3_showroom.tres") as LevelData)
	suite.check(level._rain == null, "a dry area spawns no rain")
	await suite.end_level(level)
