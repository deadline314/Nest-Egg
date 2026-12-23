extends RefCounted
## BG-105：濕地面（反光線、燈的倒影、倒映）、雨霧讓霧變濃、燈下的雨絲、白天的雨幕、畫質三檔、減少動態、暫停。

const FRAME := 1.0 / 60.0


static func run(suite: TestSuite) -> void:
	_check_data(suite)
	_check_dry_spots(suite)
	await _check_level(suite)
	await _check_dry_level(suite)


static func _check_data(suite: TestSuite) -> void:
	suite.check(is_equal_approx(float(Weather.preset("dry")["wet"]), 0.0) and float(Weather.preset("downpour")["wet"]) >= float(Weather.preset("light")["wet"]),
			"each weather preset says how wet the ground gets (dry 0, downpour wettest)")
	suite.check(float(Weather.preset("downpour")["haze"]) > float(Weather.preset("light")["haze"]), "heavier rain hazes the distance more")
	# 倒影的亮度上限：燈的顏色 × 能量上限 × 倒影強度，永遠低於燈具發光的一半。
	suite.check(WetGround.STREAK * 1.5 < Lamp.GLOW_INTENSITY * 0.5, "a lamp's reflection stays under half of the lamp's own glow (%.2f < %.2f)" % [WetGround.STREAK * 1.5, Lamp.GLOW_INTENSITY * 0.5])


## 屋頂下（室內）、擋雨面下是乾的；沒有濕度時沒有反光線。
static func _check_dry_spots(suite: TestSuite) -> void:
	var wet := WetGround.new()
	wet.tile_size = 16
	wet.surface_heights = PackedFloat32Array([320.0, 320.0, 320.0, 320.0])
	wet.covered_columns = PackedByteArray([0, 1, 0, 0])
	suite.check(is_equal_approx(wet.wet_line_at(8.0), 320.0) and wet.wet_line_at(24.0) == INF, "the walkway is wet outdoors and dry under a roof")
	var host := Node2D.new()
	suite.runner.add_child(host)
	var awning := RainShelter.new()
	awning.width = 16.0
	awning.position = Vector2(40.0, 280.0)
	host.add_child(awning)
	suite.check(wet.wet_line_at(40.0) == INF and is_equal_approx(wet.wet_line_at(60.0), 320.0), "the ground under an awning stays dry")
	host.free()
	wet.surface_heights = PackedFloat32Array([320.0, 100.0, 288.0, INF])
	var view := Rect2(0.0, 0.0, 64.0, 360.0)
	suite.check(wet.wet_strip(view).is_equal_approx(Vector2(288.0, 320.0 + WetGround.BAND)), "only the strip that holds the wet walkways is drawn and copied (%s)" % wet.wet_strip(view))
	wet.covered_columns = PackedByteArray([1, 1, 1, 1])
	suite.check(is_equal_approx(wet.wet_strip(view).x, wet.wet_strip(view).y), "a view without wet ground draws nothing")
	wet.wetness = 0.0
	suite.check(wet.wet_line_at(8.0) == INF, "ground with no wetness shows no wet line")
	wet.free()


static func _check_level(suite: TestSuite) -> void:
	var saved_quality := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	var level := await suite.start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var wet := level._wet_ground
	var rain := level._rain
	suite.check(wet != null and is_equal_approx(wet.wetness, float(Weather.settings_for(&"ch1_street")["wet"])), "the harbour street's walkway is wet as its weather says")
	suite.check(wet != null and wet.z_index > WorldLayers.CHARACTERS_TOP and wet.z_index < WorldLayers.PROJECTILES, "wet reflections draw after the characters (so they can mirror them) and under bullets")
	wet._process(FRAME)
	var material := wet.material as ShaderMaterial
	suite.check(float(material.get_shader_parameter(&"reflect_strength")) > 0.0 and float(material.get_shader_parameter(&"break_up")) > 0.0 and wet._copy != null and wet._copy.visible,
			"high quality mirrors the scene in the wet ground and breaks lamp reflections with ripples")
	suite.check(wet._copy != null and wet._copy.copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT,
			"the mirrored picture is copied whole on every frame, so the wet ground never reads its own last frame and burns out")
	# 燈的倒影與燈下的雨絲：把鏡頭附近的燈交給著色器。
	# 挑一盞現在亮著的燈（鏡頭外的燈會被光源預算暫時關掉）。會閃的燈先固定在正常亮度（量的時候不會剛好閃到最暗），
	# 再等光源預算把燈打開（負載高時要多幾格），條件成立才量，不靠固定格數。
	var saved_hold := Lamp.flicker_hold
	Lamp.flicker_hold = 1.0
	var lamp: Lamp = null
	for attempt in 120:
		lamp = _lit_lamp()
		if lamp != null:
			break
		await suite.frames(1)
	suite.check(lamp != null, "the harbour street has a lamp to reflect")
	if lamp != null:
		var view := Rect2(lamp.global_position - Vector2(320, 180), Vector2(640, 360))
		WeatherLights.reset()
		var count := WeatherLights.update(level.get_tree(), view)
		var found := false
		for i in count:
			found = found or WeatherLights.positions[i].distance_to(Vector4(lamp.global_position.x, lamp.global_position.y, WeatherLights.positions[i].z, WeatherLights.positions[i].w)) < 40.0
		suite.check(count > 0 and found, "lights near the camera are handed to the wet ground and the rain (%d lights)" % count)
	# 面光源（掛在擺設上的招牌、燈箱）的倒影和發光體一樣寬；一般的燈是細的。
	var sign_width := 0.0
	for node in level.get_tree().get_nodes_in_group(LightKit.SCENE_LIGHTS):
		var light := node as PointLight2D
		if light != null and light.get_parent() is PropNode:
			sign_width = maxf(sign_width, WeatherLights.source_width(light))
	suite.check(sign_width > 8.0, "lights on props (signs, light boxes) report how wide they glow, so their reflection is as wide (%.0f px)" % sign_width)
	if lamp != null:
		suite.check(WeatherLights.source_width(lamp._light) == 0.0, "a plain lamp keeps the thin reflection")
	rain._update(FRAME)
	suite.check(int((rain._materials[RainLayer.NEAR_LAYER] as ShaderMaterial).get_shader_parameter(&"light_count")) == WeatherLights.count, "the rain shader gets the same lights, so drops in a lamp's cone glow a little")
	Lamp.flicker_hold = saved_hold
	# 雨霧：雨讓地面霧變濃，最多 1.5 倍。
	var boost := rain.fog_boost()
	level._lighting.snap()
	var density := level._lighting._fog.density
	var base := level._lighting.current.fog_density
	suite.check(boost > 0.0 and boost <= RainLayer.FOG_BOOST_MAX + 0.0001 and density > base and density <= base * (1.0 + RainLayer.FOG_BOOST_MAX) + 0.0001,
			"rain thickens the ground fog within 1.5x (%.3f -> %.3f)" % [base, density])
	# 中畫質：倒影不打碎、不倒映；落地水花照設計不減量。低畫質：只有反光線。
	var high_splash := _splashes(rain, 3.0)
	Settings.set_light_quality(LightQuality.Tier.MEDIUM)
	suite.check(float(material.get_shader_parameter(&"reflect_strength")) == 0.0 and float(material.get_shader_parameter(&"break_up")) == 0.0 and float(material.get_shader_parameter(&"streak_strength")) > 0.0,
			"medium quality keeps lamp reflections but does not break or mirror them")
	var medium_splash := _splashes(rain, 3.0)
	suite.check(absf(medium_splash - high_splash) <= high_splash * 0.15 + 2, "medium quality keeps the full number of ground splashes (%d vs %d)" % [medium_splash, high_splash])
	Settings.set_light_quality(LightQuality.Tier.LOW)
	suite.check(float(material.get_shader_parameter(&"streak_strength")) == 0.0 and float(material.get_shader_parameter(&"reflect_strength")) == 0.0, "low quality keeps only the wet line")
	var low_splash := _splashes(rain, 3.0)
	suite.check(low_splash < high_splash * 0.7, "low quality halves the splashes (%d vs %d)" % [low_splash, high_splash])
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	# 減少動態：倒影不晃。
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	suite.check(float(material.get_shader_parameter(&"wobble")) == 0.0, "reduced motion keeps reflections still")
	Settings.set_reduce_ui_motion(reduce)
	# 暫停：濕地面的時鐘不走。
	var clock := wet._clock
	suite.runner.get_tree().paused = true
	await suite.frames(3)
	var frozen := is_equal_approx(wet._clock, clock)
	suite.runner.get_tree().paused = false
	suite.check(frozen, "wet-ground ripples freeze while the game is paused")
	await suite.end_level(level)
	# 白天：雨幕較濃、偏灰白。
	level = await suite.start_level(load("res://data/levels/ch2_harbor_street.tres") as LevelData)
	suite.check(level._rain != null and level._rain.daylight, "daytime rain knows it is daytime")
	level._rain._update(FRAME)
	var sheet := level._rain._sheet_material
	suite.check(float(sheet.get_shader_parameter(&"alpha")) > RainLayer.SHEET_ALPHA * 1.5, "by day the rain shows as a greyer, thicker distant sheet")
	await suite.end_level(level)
	Settings.set_light_quality(saved_quality)


## 乾的區域沒有濕地面。
static func _check_dry_level(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch3_showroom.tres") as LevelData)
	suite.check(level._wet_ground == null and level._lighting.weather == null, "a dry area has no wet ground and no rain haze")
	await suite.end_level(level)


static func _splashes(rain: RainLayer, seconds: float) -> int:
	var before := int(rain.droplets().spawned[&"splash"])
	var saved := [rain.rain, rain.swing]
	rain.rain = RainLayer.REFERENCE_RAIN
	rain.swing = 0.0
	var t := 0.0
	while t < seconds:
		rain._update(FRAME)
		t += FRAME
	rain.rain = saved[0]
	rain.swing = saved[1]
	return int(rain.droplets().spawned[&"splash"]) - before


## 一盞亮著（光開著、看得見、亮度不是 0）的燈；沒有回傳 null。
static func _lit_lamp() -> Lamp:
	for candidate in Lamp._all:
		if is_instance_valid(candidate) and not candidate.dead and candidate._light != null and candidate._light.enabled 				and candidate._light.is_visible_in_tree() and candidate._light.energy > 0.01:
			return candidate
	return null
