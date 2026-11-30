extends RefCounted
## BG-104：雨和世界的接觸——擋雨面（擺設、傘）、水花落點、天氣自己的水滴池、肩頭水花、棚緣與傘緣滴水、水窪漣漪跟雨勢、
## 會變的水面、暫停與減少動態。壞資料的來源名含 test_weather_bad，執行器會忽略它的錯誤輸出。

const FRAME := 1.0 / 60.0


static func run(suite: TestSuite) -> void:
	_check_table(suite)
	await _check_attach(suite)
	await _check_level(suite)


static func _check_table(suite: TestSuite) -> void:
	var table := RainShelter.table()
	suite.check(table.size() >= 15, "the shelter table lists the stalls, awnings and kiosks (%d)" % table.size())
	for id: String in table:
		var path := ""
		for found in ["res://data/environment/props/%s.tres" % id]:
			path = found
		var known := ResourceLoader.exists(path)
		if not known:
			for dir in DirAccess.get_directories_at("res://data/environment/scene_props"):
				if ResourceLoader.exists("res://data/environment/scene_props/%s/%s.tres" % [dir, id]):
					known = true
					break
		suite.check(known, "shelter %s is a real scene prop" % id)
	RainShelter.use_table({"props": {"good": {"x": [0.1, 0.9], "top": 0.1, "drip": 0.3}, "backwards": {"x": [0.9, 0.1], "top": 0.1, "drip": null},
			"no_drip_key": {"x": [0.0, 1.0], "top": 0.0}, "drip_above_top": {"x": [0.0, 1.0], "top": 0.5, "drip": 0.2}}}, "test_weather_bad_shelters")
	var bad := RainShelter.table()
	suite.check(bad.has("good") and not bad.has("backwards") and not bad.has("no_drip_key") and not bad.has("drip_above_top"), "broken shelter entries are logged and skipped, good ones kept")
	RainShelter.use_table("oops", "test_weather_bad_shelters_root")
	suite.check(RainShelter.table().is_empty(), "a broken shelter file leaves every prop unsheltered instead of crashing")
	RainShelter._table_loaded = false
	RainShelter.table()


## 擺設掛上擋雨面：位置與寬度跟著擺設大小，左右翻轉時鏡像；不在表上的擺設不掛。
static func _check_attach(suite: TestSuite) -> void:
	var host := Node2D.new()
	suite.runner.add_child(host)
	host.position = Vector2(100, 200)
	var shelter := RainShelter.attach_to_prop(host, &"harbor_street__fish_cart", Vector2(100, 50), false)
	var flipped_host := Node2D.new()
	suite.runner.add_child(flipped_host)
	flipped_host.position = Vector2(100, 200)
	var flipped := RainShelter.attach_to_prop(flipped_host, &"harbor_street__fish_cart", Vector2(100, 50), true)
	suite.check(shelter != null and is_equal_approx(shelter.span().x, 102.0) and is_equal_approx(shelter.span().y, 195.0) and is_equal_approx(shelter.span().z, 201.0),
			"a prop's shelter follows its size (%s)" % (shelter.span() if shelter != null else Vector3.ZERO))
	suite.check(flipped != null and is_equal_approx(flipped.span().x, 105.0) and is_equal_approx(flipped.span().y, 198.0), "a flipped prop mirrors its shelter")
	suite.check(RainShelter.attach_to_prop(host, &"no_such_prop_here", Vector2(10, 10), false) == null, "props not in the table do not block rain")
	suite.check(RainShelter.active().has(shelter) and is_equal_approx(RainShelter.top_at(150.0), 201.0) and RainShelter.top_at(20.0) == INF, "attached shelters are registered and found by column")
	suite.check(shelter.covers(150.0, 230.0) and not shelter.covers(150.0, 190.0) and not shelter.covers(300.0, 230.0), "a shelter covers what is below its top edge and inside its width")
	var registered := RainShelter.active().size()
	host.free()
	flipped_host.free()
	await suite.frames(1)
	suite.check(RainShelter.active().size() == registered - 2, "freed shelters are no longer registered")


static func _check_level(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	var rain := level._rain
	var player := level.player
	suite.check(rain != null and rain.droplets() != null and rain.droplets().multimesh.instance_count == WeatherDroplets.CAPACITY, "the rain owns a fixed-size droplet pool (%d)" % WeatherDroplets.CAPACITY)
	# 傘（任何東西都能掛）：主角頭上撐一把，傘下不落雨、雨停在傘面上、傘緣滴水。
	var umbrella := RainShelter.new()
	umbrella.width = 36.0
	umbrella.drip_mode = RainShelter.DripMode.RIM
	umbrella.drip_drop = 3.0
	umbrella.position = Vector2(0, -62)
	player.add_child(umbrella)
	await suite.frames(2)
	_simulate(rain, FRAME)
	var x := player.global_position.x
	var top := umbrella.span().z
	suite.check(is_equal_approx(rain.landing_at(x), top) and rain.landing_at(x + 60.0) > top + 20.0, "rain lands on the umbrella over the player and on the ground beside her (%.1f / %.1f)" % [rain.landing_at(x), rain.landing_at(x + 60.0)])
	var listed := false
	for i in rain._stop_count:
		listed = listed or (is_equal_approx(rain._stops[i].z, top) and rain._stops[i].w == 0.0)
	suite.check(listed, "the umbrella is handed to the rain shader as a shelter, so no streak falls below it")
	# 肩頭水花：撐傘時沒有，收傘後有。
	var drops := rain.droplets()
	var before := int(drops.spawned[&"shoulder"])
	_simulate(rain, 4.0)
	var under := int(drops.spawned[&"shoulder"]) - before
	var drips_rim := int(drops.spawned[&"drip"])
	umbrella.free()
	await suite.frames(1)
	before = int(drops.spawned[&"shoulder"])
	_simulate(rain, 4.0)
	var open := int(drops.spawned[&"shoulder"]) - before
	suite.check(under == 0 and open >= 3, "rain taps on her shoulders only when nothing shelters her (%d under the umbrella, %d in the open over 4 s)" % [under, open])
	suite.check(drips_rim >= 8, "water runs off the umbrella's rim (%d drips in 4 s)" % drips_rim)
	# 棚子的前緣一排滴水；雨越大滴得越快。
	var awning := RainShelter.new()
	awning.width = 60.0
	awning.drip_mode = RainShelter.DripMode.EDGE
	awning.drip_drop = 6.0
	level.add_child(awning)
	awning.global_position = player.global_position + Vector2(80, -70)
	await suite.frames(1)
	_simulate(rain, FRAME)
	var light := _drips_over(rain, 0.3, 6.0)
	var heavy := _drips_over(rain, 0.95, 6.0)
	suite.check(light > 3 and heavy > light, "an awning's edge drips, faster in heavier rain (%d light / %d heavy in 6 s)" % [light, heavy])
	awning.free()
	# 落地水花走天氣自己的池，數量跟雨勢。
	var splashes := int(drops.spawned[&"splash"])
	_simulate(rain, 2.0)
	suite.check(int(drops.spawned[&"splash"]) - splashes > 20, "splashes land on the ground from the weather's own pool")
	# 水窪漣漪跟雨勢；會變的水面（玩法線的水體元件）擋住雨並畫漣漪。
	suite.check(PropNode.puddle_rain() > 0.5, "puddles ripple with the rain (%.2f)" % PropNode.puddle_rain())
	var water := _Water.new()
	water.span = Vector2(x - 40.0, x + 40.0)
	water.level = player.global_position.y - 30.0
	level.add_child(water)
	rain._groups_refresh_at = 0.0
	_simulate(rain, 0.1)
	suite.check(is_equal_approx(rain.landing_at(x), water.level), "rain lands on a raised water surface (%.1f)" % rain.landing_at(x))
	water.level += 20.0
	_simulate(rain, 0.05)
	suite.check(is_equal_approx(rain.landing_at(x), water.level), "the landing height follows the water as it drops (%.1f)" % rain.landing_at(x))
	water.free()
	# 暫停：水滴的時鐘不走。
	var clock := drops.clock()
	suite.runner.get_tree().paused = true
	await suite.frames(3)
	var frozen := is_equal_approx(drops.clock(), clock)
	suite.runner.get_tree().paused = false
	suite.check(frozen, "splashes freeze while the game is paused")
	# 減少動態：沒有肩頭水花。
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	before = int(drops.spawned[&"shoulder"])
	_simulate(rain, 3.0)
	suite.check(int(drops.spawned[&"shoulder"]) == before, "reduced motion: no splashes on shoulders")
	Settings.set_reduce_ui_motion(reduce)
	await suite.end_level(level)
	await suite.frames(2)
	suite.check(PropNode.puddle_rain() == 0.0, "leaving the rain stills the puddles")


static func _simulate(rain: RainLayer, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		rain._update(FRAME)
		t += FRAME


static func _drips_over(rain: RainLayer, amount: float, seconds: float) -> int:
	var saved := [rain.rain, rain.swing]
	rain.rain = amount
	rain.swing = 0.0
	var start := int(rain.droplets().spawned[&"drip"])
	_simulate(rain, seconds)
	rain.rain = saved[0]
	rain.swing = saved[1]
	return int(rain.droplets().spawned[&"drip"]) - start


## 測試用的水體：照玩法線水體元件的介面回報水面。
class _Water:
	extends Node2D

	var span := Vector2.ZERO
	var level := 0.0

	func _enter_tree() -> void:
		add_to_group(RainLayer.WATER_GROUP)

	func water_span() -> Vector2:
		return span

	func surface_y(_x: float) -> float:
		return level
