extends RefCounted
## BG-106：天氣的聲音——雨聲依雨勢分層、室內與棚下悶掉、棚下傘下的雨棚聲、風聲跟陣風、區域分段的屋頂層與雨棚層、
## 原本依光影區段播的雨聲讓位、過場限制環境音時靜音、遠近雷。

const FRAME := 1.0 / 60.0


static func run(suite: TestSuite) -> void:
	for sound: StringName in [&"amb_rain_heavy", &"amb_rain_canopy", &"amb_rain_roof", &"thunder_near", &"thunder_far"]:
		suite.check(Sfx.bank().has_files(sound), "the sound bank has the weather sound %s" % sound)
	suite.check(not Sfx.bank().variants(&"thunder_near").is_empty() and Sfx.bank().variants(&"thunder_far").size() >= 3, "near and far thunder each have their own takes")
	var level := await suite.start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var rain := level._rain
	var audio := rain.audio()
	suite.check(audio != null and AudioServer.get_bus_index(WeatherAudio.BUS) >= 0 and AudioServer.get_bus_send(AudioServer.get_bus_index(WeatherAudio.BUS)) == WeatherAudio.PARENT_BUS,
			"weather sound has its own bus feeding the ambience volume")
	suite.check(Ambience._weather_owned == WeatherAudio.OWNED, "the zone ambience hands its rain and wind beds to the weather")
	var player := level.player
	# 雨勢分層。
	var mix := {}
	for amount: float in [0.0, 0.3, 0.55, 0.95]:
		_settle(audio, amount, 0.16, player.global_position)
		mix[amount] = [audio.weight(&"light"), audio.weight(&"medium"), audio.weight(&"heavy")]
	suite.check(mix[0.0] == [0.0, 0.0, 0.0], "no rain, no rain sound")
	suite.check(mix[0.3][0] > mix[0.3][1] and mix[0.3][2] == 0.0, "light rain plays the light bed (%s)" % [mix[0.3]])
	suite.check(mix[0.55][1] > mix[0.55][0] and mix[0.55][2] == 0.0, "medium rain plays the medium bed (%s)" % [mix[0.55]])
	suite.check(mix[0.95][2] > 0.8 and mix[0.95][1] > 0.0, "a downpour layers the heavy bed over the medium one (%s)" % [mix[0.95]])
	# 風聲跟著風與陣風。
	_settle(audio, 0.55, 0.1, player.global_position)
	var calm := audio.weight(&"wind")
	_settle(audio, 0.55, 0.3, player.global_position)
	suite.check(audio.weight(&"wind") > calm and calm > 0.0, "wind gets louder as it blows harder (%.2f -> %.2f)" % [calm, audio.weight(&"wind")])
	# 露天。
	_settle(audio, 0.55, 0.16, player.global_position)
	suite.check(audio.cover() == WeatherAudio.Cover.OPEN and audio.cutoff_hz() > 15000.0 and audio.weight(&"canopy") == 0.0, "out in the open the rain is full and there is no canopy layer")
	# 傘下（任何擋雨面）：雨略悶、多一層雨打在傘面的聲音。
	var umbrella := RainShelter.new()
	umbrella.width = 36.0
	umbrella.position = Vector2(0, -62)
	player.add_child(umbrella)
	_settle(audio, 0.55, 0.16, player.global_position)
	suite.check(audio.cover() == WeatherAudio.Cover.SHELTER and is_equal_approx(audio.cutoff_hz(), WeatherAudio.SHELTER_CUTOFF) and audio.weight(&"canopy") > 0.9,
			"under an umbrella the rain is slightly muffled and drums on the canopy (%.0f Hz)" % audio.cutoff_hz())
	umbrella.free()
	# 0.5 秒內轉換：走出傘下的第一格還沒變回露天。
	audio.update(FRAME, 0.55, 0.16, player.global_position, true)
	suite.check(audio.cutoff_hz() < 15000.0, "leaving shelter eases back over half a second, not in one frame")
	# 室內：頭上有屋頂（把主角那一欄的地表暫時改到頭頂上方）。
	var heights := rain.surface_heights
	var column := clampi(int(player.global_position.x / rain.tile_size), 0, heights.size() - 1)
	var saved := heights[column]
	rain.surface_heights[column] = player.global_position.y - 120.0
	_settle(audio, 0.55, 0.16, player.global_position)
	suite.check(audio.cover() == WeatherAudio.Cover.INDOOR and is_equal_approx(audio.cutoff_hz(), WeatherAudio.INDOOR_CUTOFF) and is_equal_approx(audio.bus_drop_db(), WeatherAudio.INDOOR_DROP)
			and audio.weight(&"roof") > 0.5, "indoors the rain is low-passed to 800 Hz, 8 dB quieter, with rain drumming on the roof")
	suite.check(audio.indoors(), "thunder knows the player is indoors (it plays muffled)")
	level._lighting._play_thunder(true)
	rain.surface_heights[column] = saved
	_settle(audio, 0.55, 0.16, player.global_position)
	# 區域分段（第二章攤道漲水）：雨棚層與屋頂層可以由段數加上去。
	audio.stage_canopy = 1.0
	audio.stage_roof = 0.6
	_settle(audio, 0.55, 0.16, player.global_position)
	suite.check(audio.weight(&"canopy") > 0.9 and audio.weight(&"roof") > 0.5, "a staged area can add the awning and roof layers out in the open")
	audio.stage_canopy = 0.0
	audio.stage_roof = 0.0
	# 過場只留某個環境音時，天氣靜音。
	var owner := Node.new()
	suite.runner.add_child(owner)
	Ambience.restrict_layers(owner, &"amb_city_night")
	_settle(audio, 0.55, 0.16, player.global_position)
	var muted := true
	for key: StringName in WeatherAudio.LAYERS:
		muted = muted and audio.player(key).volume_db <= WeatherAudio.SILENT_DB + 0.01
	suite.check(muted, "a cutscene that keeps only one ambience bed silences the weather")
	Ambience.release_layers(owner)
	owner.free()
	await suite.end_level(level)
	await suite.frames(2)
	suite.check(Ambience._weather_owned.is_empty(), "leaving the rain hands the rain and wind beds back to the zone ambience")


static func _settle(audio: WeatherAudio, amount: float, wind: float, at: Vector2) -> void:
	for i in 45:
		audio.update(FRAME, amount, wind, at, true)
