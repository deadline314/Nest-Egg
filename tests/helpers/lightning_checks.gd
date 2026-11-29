extends RefCounted
## BG-102：閃電與雷的時間結構、遠近、亮度與間隔上限、減少閃光、遠閃不改場景亮度、過場不用全畫面白色疊層。
## 設計見 design/22-living-scenes/WEATHER.md 第 3.5 節。

const STEP := 0.001
const FRAME := 1.0 / 60.0


static func run(suite: TestSuite) -> void:
	_check_shape(suite)
	_check_reduced(suite)
	_check_distance(suite)
	_check_scheduler(suite)
	await _check_reduced_scheduler(suite)
	await _check_level(suite)
	await _check_stage(suite)


## 一次閃電曲線裡的峰數：亮度往上之後掉到峰值的 85% 以下才算一個峰（預閃直接接進主閃，不算）。
static func peaks_of(bolt: LightningBolt) -> int:
	var count := 0
	var high := 0.0
	var rising := false
	var previous := 0.0
	var t := 0.0
	while t <= bolt.duration + STEP:
		var level := bolt.level_at(t)
		if level > previous:
			rising = true
			high = maxf(high, level)
		elif rising and level < high * 0.85:
			count += 1
			rising = false
			high = level
		if not rising:
			high = level
		previous = level
		t += STEP
	return count


static func _check_shape(suite: TestSuite) -> void:
	var rng := RandomNumberGenerator.new()
	var bolt := LightningBolt.new()
	var worst_duration := 0.0
	var most_peaks := 0
	var pulse_counts := {}
	var pre_ok := true
	var restrike_ok := true
	var main_ok := true
	var afterglow_ok := true
	for seed in 300:
		rng.seed = seed
		bolt.plan(rng, LightningBolt.Kind.FAR, false)
		worst_duration = maxf(worst_duration, bolt.duration)
		most_peaks = maxi(most_peaks, peaks_of(bolt))
		pulse_counts[bolt.pulse_count()] = true
		var t := 0.0
		var top := 0.0
		while t < bolt._pulse_start[0]:
			pre_ok = pre_ok and bolt.level_at(t) <= LightningBolt.PRE_PEAK + 0.001
			t += STEP
		while t < bolt.duration:
			top = maxf(top, bolt.level_at(t))
			t += STEP
		main_ok = main_ok and is_equal_approx(top, 1.0) and bolt._pulse_end[0] - bolt._pulse_start[0] <= LightningBolt.MAIN_TIME.y + 0.001
		for i in range(1, bolt.pulse_count()):
			restrike_ok = restrike_ok and bolt._pulse_peak[i] <= 0.7 + 0.001 and bolt._pulse_peak[i] < bolt._pulse_peak[i - 1]
		afterglow_ok = afterglow_ok and bolt.duration - bolt._glow_start >= LightningBolt.AFTERGLOW_TIME.x - 0.001
	suite.check(worst_duration <= LightningBolt.MAX_DURATION + 0.0001, "a lightning bolt never lasts longer than 0.9 s (%.3f)" % worst_duration)
	suite.check(most_peaks <= 3, "a bolt has at most three brightness peaks, so no second ever holds more than three (%d)" % most_peaks)
	suite.check(pulse_counts.has(1) and pulse_counts.has(3), "bolts vary between a single flash and two restrikes (%s)" % str(pulse_counts.keys()))
	suite.check(pre_ok, "the leader glow before the main flash stays at a quarter of its brightness or less")
	suite.check(main_ok, "the main flash is the brightest moment and lasts 50-90 ms")
	suite.check(restrike_ok, "each restrike is at most 70% and weaker than the one before")
	suite.check(afterglow_ok, "the afterglow fades over at least 250 ms instead of switching off")


static func _check_reduced(suite: TestSuite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bolt := LightningBolt.new()
	bolt.plan(rng, LightningBolt.Kind.NEAR, true)
	var top := 0.0
	var reached := -1.0
	var t := 0.0
	while t < bolt.duration:
		top = maxf(top, bolt.level_at(t))
		t += STEP
	t = 0.0
	while t < bolt.duration and reached < 0.0:
		if bolt.level_at(t) >= top * 0.95:
			reached = t
		t += STEP
	suite.check(bolt.kind == LightningBolt.Kind.FAR, "reduced flashes turn a near strike into a far one (sky only)")
	suite.check(peaks_of(bolt) == 1 and top <= LightningBolt.REDUCED_PEAK + 0.001, "reduced flashes: one peak at 35%% brightness (%d peaks, %.2f)" % [peaks_of(bolt), top])
	suite.check(reached >= 0.1, "reduced flashes take at least 100 ms to brighten, no sudden jump (%.3f s)" % reached)
	suite.check(bolt.level_at(FRAME) < top * 0.1, "reduced flashes start dim on the first frame")


static func _check_distance(suite: TestSuite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bolt := LightningBolt.new()
	var silent := 0
	var delays_ok := true
	var closer_is_brighter := true
	var samples: Array[Vector2] = []
	for i in 500:
		bolt.plan(rng, LightningBolt.Kind.FAR, false)
		if bolt.thunder_delay < 0.0:
			silent += 1
		else:
			delays_ok = delays_ok and bolt.thunder_delay >= 4.0 and bolt.thunder_delay <= 12.0
		samples.append(Vector2(bolt.distance_km, bolt.strength))
	samples.sort()
	for i in range(1, samples.size()):
		closer_is_brighter = closer_is_brighter and samples[i].y <= samples[i - 1].y + 0.0001
	suite.check(silent > 100 and silent < 200, "about 30%% of far flashes are too far to hear (%d / 500)" % silent)
	suite.check(delays_ok, "far thunder arrives 4-12 s after the flash")
	suite.check(closer_is_brighter, "the closer the flash, the brighter it is and the sooner its thunder")
	var near_ok := true
	for i in 200:
		bolt.plan(rng, LightningBolt.Kind.NEAR, false)
		near_ok = near_ok and bolt.thunder_delay >= 0.3 and bolt.thunder_delay <= 1.5
	suite.check(near_ok, "near thunder follows 0.3-1.5 s after the flash")


## 排程：任兩次至少 8 秒、兩次近閃至少 25 秒、間隔不規律；頻率 0 時不打。
static func _check_scheduler(suite: TestSuite) -> void:
	var controller := LightingController.new()
	controller._lightning_rng.seed = 5
	controller.lightning_rate = 20.0
	controller.near_lightning_rate = 10.0
	var times: Array[float] = []
	var near_times: Array[float] = []
	var clock := 0.0
	for frame in 60 * 900:
		clock += FRAME
		controller._update_lightning(FRAME)
		if controller._bolt_time == 0.0:
			times.append(clock)
			if controller._bolt.kind == LightningBolt.Kind.NEAR:
				near_times.append(clock)
	var shortest := INF
	var gaps := PackedFloat32Array()
	for i in range(1, times.size()):
		shortest = minf(shortest, times[i] - times[i - 1])
		gaps.append(times[i] - times[i - 1])
	var near_shortest := INF
	for i in range(1, near_times.size()):
		near_shortest = minf(near_shortest, near_times[i] - near_times[i - 1])
	var mean := 0.0
	for gap in gaps:
		mean += gap / gaps.size()
	var spread := 0.0
	for gap in gaps:
		spread += (gap - mean) * (gap - mean) / gaps.size()
	suite.check(times.size() > 20 and near_times.size() > 3, "the scheduler strikes both far and near bolts (%d / %d)" % [times.size(), near_times.size()])
	suite.check(shortest >= LightingController.LIGHTNING_MIN_GAP - FRAME, "two strikes are always at least 8 s apart (%.2f)" % shortest)
	suite.check(near_shortest >= LightingController.NEAR_LIGHTNING_MIN_GAP - FRAME, "two near strikes are at least 25 s apart (%.2f)" % near_shortest)
	suite.check(sqrt(spread) > 1.0, "the gaps are random, not a regular beat (spread %.2f s)" % sqrt(spread))
	controller.lightning_rate = 0.0
	controller.near_lightning_rate = 0.0
	controller._lightning_gap = 0.0
	var quiet := true
	for frame in 60 * 60:
		controller._update_lightning(FRAME)
		quiet = quiet and controller._bolt_time < 0.0
	suite.check(quiet, "an area without lightning in its weather never strikes")
	controller.free()


static func _check_reduced_scheduler(suite: TestSuite) -> void:
	var saved := Settings.storage_path()
	Settings.use_storage("user://test_lightning.cfg")
	Settings.set_reduce_flashes(true)
	var controller := LightingController.new()
	controller.lightning_rate = 0.0
	controller.near_lightning_rate = 30.0
	var near := 0
	var strikes := 0
	for frame in 60 * 300:
		controller._update_lightning(FRAME)
		if controller._bolt_time == 0.0:
			strikes += 1
			near += 1 if controller._bolt.kind == LightningBolt.Kind.NEAR else 0
	suite.check(strikes > 0 and near == 0, "reduced flashes never strike near lightning (%d strikes)" % strikes)
	controller.free()
	Settings.use_storage(saved)
	DirAccess.remove_absolute("user://test_lightning.cfg")
	await suite.frames(1)


## 真實關卡：進區後一段時間不打；遠閃只亮天空、環境光不變；近閃環境光有上限；暫停期間不前進。
static func _check_level(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var lighting := level._lighting
	var background := level._background as LevelBackground
	suite.check(lighting._lightning_gap > LightingController.LIGHTNING_QUIET_AFTER_ENTER - 2.0, "no lightning in the first seconds after entering an area (%.2f s left)" % lighting._lightning_gap)
	suite.check(is_zero_approx(lighting.lightning_rate) and is_zero_approx(lighting.effective_lightning_rate()), "the harbour street's weather has no lightning, whatever its lighting profile says")
	suite.check(background != null and background._sky_flash != null and not background._sky_flash.visible, "the sky has a hidden flash layer ready")
	var ambient_before := lighting.current.ambient_color
	var luma_before := LightKit.ambient_luma
	lighting._lightning_gap = 0.0
	suite.check(lighting.strike(LightningBolt.Kind.FAR), "a far strike starts")
	var bolt := lighting.current_bolt()
	lighting._bolt_time = bolt._pulse_start[0] + 0.01
	lighting.snap()
	suite.check(background.sky_flash_level() > 0.2 and background._sky_flash.visible, "a far flash lights the sky (%.2f)" % background.sky_flash_level())
	suite.check(lighting.current.ambient_color.is_equal_approx(ambient_before) and is_equal_approx(LightKit.ambient_luma, luma_before),
			"a far flash leaves the walkway, characters and enemies at their usual brightness")
	suite.check(is_zero_approx(lighting.flash_level()), "lightning no longer uses the whole-scene flash")
	suite.check(not lighting.strike(LightningBolt.Kind.FAR), "lightning respects the minimum gap")
	lighting._bolt_time = bolt.duration + 0.1
	lighting._update_lightning(0.0)
	lighting.snap()
	suite.check(lighting._bolt_time < 0.0 and is_zero_approx(background.sky_flash_level()) and not background._sky_flash.visible, "the sky flash fades out and hides again")
	# 近閃（第六章屋頂與頭目戰）：環境光往閃電色亮，有上限。
	lighting._lightning_gap = 0.0
	lighting._near_gap = 0.0
	suite.check(lighting.strike(LightningBolt.Kind.NEAR), "a near strike starts")
	lighting._bolt_time = lighting.current_bolt()._pulse_start[0] + 0.01
	lighting.snap()
	var near_luma := LightKit.luminance(lighting.current.ambient_color)
	var cap := maxf(luma_before, minf(luma_before * LightingController.NEAR_AMBIENT_GAIN, LightingController.NEAR_AMBIENT_MAX_LUMA))
	suite.check(near_luma > luma_before and near_luma <= cap + 0.001, "a near flash lifts the scene within 1.8x and 0.35 (%.3f -> %.3f, cap %.3f)" % [luma_before, near_luma, cap])
	lighting._lightning_gap = 0.0
	lighting._near_gap = 1.0
	suite.check(not lighting.strike(LightningBolt.Kind.NEAR), "near strikes respect their own 25 s gap")
	# 戰鬥中（有敵人正在交戰）近閃改成遠閃。
	var enemy := level._create_enemy(load("res://data/enemies/grunt.tres") as EnemyData)
	enemy.position = level.player.global_position + Vector2(120, 0)
	level._entities.add_child(enemy)
	await suite.frames(2)
	enemy._alert_left = 30.0
	lighting.lightning_rate = 0.0
	lighting.near_lightning_rate = 60.0
	var engaged := Music.engaged_enemies()
	var near_in_combat := 0
	var strikes := 0
	for frame in 60 * 30:
		lighting._near_gap = 0.0
		lighting._update_lightning(FRAME)
		if lighting._bolt_time == 0.0:
			strikes += 1
			near_in_combat += 1 if lighting._bolt.kind == LightningBolt.Kind.NEAR else 0
	suite.check(engaged > 0 and strikes > 0 and near_in_combat == 0, "during combat near strikes become far flashes (%d engaged, %d strikes, %d near)" % [engaged, strikes, near_in_combat])
	lighting.lightning_rate = 0.0
	lighting.near_lightning_rate = 0.0
	lighting._bolt_time = -1.0
	lighting._lightning_gap = 1.0e9
	lighting.snap()
	await suite.end_level(level)
	var bright := LightingController.near_flash_ambient(Color(0.6, 0.6, 0.6), 1.0)
	suite.check(LightKit.luminance(bright) <= 0.6 + 0.001, "a scene already brighter than the cap is not lifted further")


## 過場：閃電只亮舞台的天空層，全畫面的白色疊層不動；沒有天空的舞台不亮。
static func _check_stage(suite: TestSuite) -> void:
	var movie := CutscenePlayer.new()
	suite.runner.add_child(movie)
	movie._overlay_mode = true
	movie._build_ui()
	var stage := StageLibrary.build(&"rainy_harbor")
	movie._stage_holder.add_child(stage)
	movie._stage = stage
	movie._running = true
	await movie._do_fx({"kind": "lightning", "time": 0.6})
	var lit := 0.0
	var overlay := 0.0
	for frame in 70:
		await suite.frames(1)
		overlay = maxf(overlay, movie._flash.color.a)
		var flash := stage.sky_flash()
		if flash != null and flash.visible:
			lit = maxf(lit, float((flash.material as ShaderMaterial).get_shader_parameter(&"level")))
	suite.check(lit > 0.1, "cutscene lightning lights the stage sky (%.2f)" % lit)
	suite.check(overlay == 0.0, "cutscene lightning no longer whites out the screen with an overlay")
	suite.check(stage.sky_flash() != null and stage.sky_flash().get_index() < 3, "the stage's lit sky sits behind the far skyline (layer %d)" % (stage.sky_flash().get_index() if stage.sky_flash() != null else -1))
	suite.check(not stage.sky_flash().visible, "the stage sky goes dark again after the bolt")
	movie._running = false
	movie.queue_free()
	var room := StageLibrary.build(&"ch1_pawnshop_kitchen")
	room.set_lightning(1.0, 0.5)
	suite.check(room.sky_flash() == null, "a stage without a sky (an interior) does not light up")
	room.free()
	await suite.frames(1)
