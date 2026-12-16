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
		alphas[amount] = float(rain._materials[RainLayer.NEAR_LAYER].get_shader_parameter(&"alpha"))
		var built := _capacities(rain)
		await suite.frames(2)
		suite.check(_capacities(rain) == built and built == _expected_capacity(amount), "rain %.2f builds its drops once for its own peak and drawing never grows them (%d drops)" % [amount, built])
		rain.free()
	var reference := 0
	for i in 3:
		reference += int(RainLayer.LAYERS[i]["count"])
	suite.check(counts[RainLayer.REFERENCE_RAIN] == reference, "medium rain draws the original number of drops (%d)" % counts[RainLayer.REFERENCE_RAIN])
	suite.check(counts[0.3] < reference and counts[0.95] > reference, "light rain draws fewer drops and a downpour more (%d / %d / %d)" % [counts[0.3], reference, counts[0.95]])
	var near_alpha := float(RainLayer.LAYERS[RainLayer.NEAR_LAYER]["alpha"])
	suite.check(alphas[0.3] < alphas[RainLayer.REFERENCE_RAIN] and alphas[0.95] <= near_alpha + 0.001 and near_alpha <= 0.4, "light rain is fainter and heavy rain never brighter than the original near rain (%.2f / %.2f, cap 0.4)" % [alphas[0.3], alphas[0.95]])
	# 雨勢起伏：會變，但每秒變得很少（不會被看成閃爍）。
	var swinging := RainLayer.new()
	swinging.configure({"rain": 0.5, "swing": 0.15, "wind": 0.2, "gust": 0.6})
	suite.runner.add_child(swinging)
	var lowest := 1.0
	var highest := 0.0
	var fastest := 0.0
	var previous := swinging.current_rain()
	for second in 200:
		swinging._time = float(second)
		var now := swinging.current_rain()
		lowest = minf(lowest, now)
		highest = maxf(highest, now)
		fastest = maxf(fastest, absf(now - previous))
		previous = now
	suite.check(highest - lowest > 0.15 and highest <= 0.65 + 0.001 and lowest >= 0.35 - 0.001, "rain strength drifts within its swing (%.2f..%.2f)" % [lowest, highest])
	suite.check(fastest < 0.02, "rain strength changes slowly (%.3f per second at most)" % fastest)
	_check_gusts(suite, swinging)
	Settings.set_reduce_ui_motion(true)
	swinging._time = 30.0
	var steady_wind := swinging.current_wind()
	swinging._time = 61.0
	suite.check(steady_wind == swinging.current_wind() and is_equal_approx(steady_wind, 0.2), "reduced motion: no gusts, the rain keeps its base slant")
	suite.check(is_equal_approx(swinging.current_rain(), 0.5 * RainLayer.REDUCED_MOTION_SCALE), "reduced motion: no swing and fewer drops")
	await suite.frames(2)
	var reduced_count := swinging.shown_drops(0) + swinging.shown_drops(1) + swinging.shown_drops(2)
	suite.check(reduced_count < reference * 0.6, "reduced motion draws fewer drops (%d)" % reduced_count)
	suite.check(swinging.shown_drops(3) == 0, "reduced motion drops the long near-camera streaks")
	swinging.free()
	Settings.set_reduce_ui_motion(reduce)
	await _check_drop_variety(suite)


## 陣風：隨機時刻開始、2～5 秒緩起緩落，其餘時間回到基準風；沒有固定週期。
static func _check_gusts(suite: TestSuite, rain: RainLayer) -> void:
	var starts: Array[float] = []
	var longest := 0.0
	var current := 0.0
	var calm := 0
	var steps := 0
	var t := 0.0
	var was := false
	var steepest := 0.0
	var previous := 0.0
	while t < 600.0:
		var level := RainLayer.gust_level(t)
		var on := level > 0.01
		if on and not was:
			starts.append(t)
			current = 0.0
		if on:
			current += 0.05
			longest = maxf(longest, current)
		else:
			calm += 1
		steepest = maxf(steepest, absf(level - previous) / 0.05)
		previous = level
		was = on
		steps += 1
		t += 0.05
	var gaps := PackedFloat32Array()
	for i in range(1, starts.size()):
		gaps.append(starts[i] - starts[i - 1])
	var spread := 0.0
	if gaps.size() > 1:
		var mean := 0.0
		for gap in gaps:
			mean += gap / gaps.size()
		for gap in gaps:
			spread += (gap - mean) * (gap - mean) / gaps.size()
	suite.check(starts.size() > 30 and float(calm) / steps > 0.3, "gusts come and go, with calm base wind between them (%d gusts, %.0f%% calm)" % [starts.size(), 100.0 * calm / steps])
	suite.check(longest <= RainLayer.GUST_TIME.y + 0.1, "a gust lasts at most 5 s (%.1f s)" % longest)
	suite.check(sqrt(spread) > 1.5, "gusts start at irregular times, not on a fixed beat (spread %.1f s)" % sqrt(spread))
	suite.check(steepest < 2.0, "gusts rise and fall smoothly (%.2f per second at most)" % steepest)
	rain._time = starts[0] + 1.0 if not starts.is_empty() else 0.0
	suite.check(rain.current_wind() > rain.wind, "during a gust the rain leans further than its base wind")


## 每滴雨不一樣：同一層裡速度與長度各有約 ±25% 的變化；越遠的層越細、越短、越慢、越淡，傾斜也越少。
static func _check_drop_variety(suite: TestSuite) -> void:
	var rain := RainLayer.new()
	suite.runner.add_child(rain)
	await suite.frames(1)
	for index in 3:
		var speeds := PackedFloat32Array()
		var lengths := PackedFloat32Array()
		for i in rain.capacity_of(index):
			var variation := RainLayer.drop_variation(index, i)
			speeds.append(variation.x)
			lengths.append(variation.y)
		var speed_span := _max(speeds) - _min(speeds)
		var length_span := _max(lengths) - _min(lengths)
		suite.check(speed_span > 0.35 and speed_span < 0.5 and length_span > 0.4, "layer %d: drops differ in speed and length (spans %.2f / %.2f)" % [index, speed_span, length_span])
	for index in range(1, 3):
		var near: Dictionary = RainLayer.LAYERS[index]
		var far: Dictionary = RainLayer.LAYERS[index - 1]
		suite.check(float(far["speed"]) < float(near["speed"]) and float(far["length"]) < float(near["length"]) and float(far["width"]) < float(near["width"]) and float(far["alpha"]) < float(near["alpha"]) and float(far["slant"]) < float(near["slant"]),
				"rain layer %d is thinner, shorter, slower, fainter and leans less than layer %d" % [index - 1, index])
	suite.check(rain.layer_node(0).z_index == WorldLayers.RAIN_FAR and rain.layer_node(1).z_index == WorldLayers.RAIN_FAR and rain.layer_node(2).z_index == WorldLayers.RAIN_NEAR and rain.sheet_node().z_index == WorldLayers.RAIN_SHEET,
			"far and mid rain are drawn behind the characters, near rain in front, the rain sheet behind the facades")
	rain.free()


static func _max(values: PackedFloat32Array) -> float:
	var best := -INF
	for v in values:
		best = maxf(best, v)
	return best


static func _min(values: PackedFloat32Array) -> float:
	var best := INF
	for v in values:
		best = minf(best, v)
	return best


static func _capacities(rain: RainLayer) -> int:
	var total := 0
	for i in RainLayer.LAYERS.size():
		total += rain.capacity_of(i)
	return total


## 雨勢 peak 時每層該有的雨滴數。
static func _expected_capacity(peak: float) -> int:
	var total := 0
	for layer: Dictionary in RainLayer.LAYERS:
		total += ceili(float(layer["count"]) * peak / RainLayer.REFERENCE_RAIN - 0.001)
	return total


static func _check_level(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch6_broadcast_outside.tres") as LevelData)
	var rain := level._rain
	suite.check(rain != null and rain.wind < 0.0 and rain.rain > 0.6, "the broadcast forecourt's rain uses its slanted-rain weather")
	# 暫停時雨停住（雨的時鐘是自己的，不用著色器的 TIME），解除暫停後接著下。
	var clock_before := float(rain._materials[RainLayer.NEAR_LAYER].get_shader_parameter(&"clock"))
	var time_before := rain._time
	suite.runner.get_tree().paused = true
	await suite.frames(3)
	var frozen := is_equal_approx(rain._time, time_before) and is_equal_approx(float(rain._materials[RainLayer.NEAR_LAYER].get_shader_parameter(&"clock")), clock_before)
	suite.runner.get_tree().paused = false
	# 等畫面影格：負載高時一個畫面影格會補跑好幾個物理影格，雨的時鐘只在畫面影格走。
	for i in 3:
		await suite.runner.get_tree().process_frame
	suite.check(frozen and rain._time > time_before, "the rain freezes while the game is paused and carries on afterwards")
	suite.check(is_equal_approx(level._lighting.lightning_rate, Weather.lightning_rate(&"ch6_broadcast_outside")) and is_equal_approx(level._lighting.near_lightning_rate, Weather.near_lightning_rate(&"ch6_broadcast_outside")), "the level hands the weather's lightning rates to the lighting")
	await suite.end_level(level)
	level = await suite.start_level(load("res://data/levels/ch3_showroom.tres") as LevelData)
	suite.check(level._rain == null, "a dry area spawns no rain")
	await suite.end_level(level)
