class_name SlopeSuite
extends TestSuite
## 斜坡（BG-164）：地圖寫得出斜坡；懸空的斜面（BG-167）只有上面踩得住；主角、敵人、推車、丟出去的東西走上走下都不離地、不一頓一頓；兩隻腳各自踩在斜面上；影子跟著。

const MAP_PATH := "res://tests/fixtures/slope_map.json"
const TILE := 16.0
const GRUNT := "res://data/enemies/grunt.tres"

var _level: Level
var _layout: LevelLayout


func run() -> void:
	_test_layout()
	_level = await start_level(yard())
	_layout = _level._layout
	_level.player.health.setup(999, 0.0)
	await _test_run(8.0, 62.0)
	await _test_run(62.0, 8.0)
	await _test_run(66.0, 92.0)
	await _test_feet()
	await _test_slide()
	await _test_things()
	await _test_chase()
	await end_level(_level)
	await _test_stairs()


static func yard() -> LevelData:
	var data := LevelData.new()
	data.id = &"slope_test"
	data.height = 26
	data.layout_path = MAP_PATH
	return data


## 世界 x 的地面高度。
func _floor(x: float) -> float:
	return _layout.slope_height(x, _layout.floor_below(int(x / TILE), 0)) if _layout.on_slope(int(x / TILE), int(_layout.floor_below(int(x / TILE), 0) / TILE)) \
			else _layout.floor_below(int(x / TILE), 0)


func _test_layout() -> void:
	var layout := LevelBuilder.parse(yard())
	check(layout.slopes.size() == 3 and layout.warnings.is_empty(), "the map's three slopes load: %s" % layout.warnings)
	check(is_equal_approx(layout.floor_below(27, 0), lerpf(18.0, 12.0, 7.5 / 16.0) * TILE), "the floor of a sloped column is the slope itself")
	check(is_equal_approx(layout.floor_below(10, 0), 18.0 * TILE) and is_equal_approx(layout.floor_below(40, 0), 12.0 * TILE), "flat columns keep their row")
	var broken := LevelLayout.new()
	broken.tile_size = 16
	broken.width = 20
	broken.height = 20
	LevelBuilder._read_slopes([{"x0": 1, "x1": 2, "y0": 10, "y1": 2}, {"x0": 1}, 3], broken)
	check(broken.slopes.is_empty() and broken.warnings.size() == 3, "slopes too steep to walk or half written are left out with a warning")


func _put(column: float) -> void:
	var player := _level.player
	player.teleport_to(Vector2(column * TILE, _floor(column * TILE)))
	player.velocity = Vector2.ZERO
	await physics_frames(20)


func _test_run(from: float, to: float) -> void:
	var player := _level.player
	await _put(from)
	var way := signf(to - from)
	var key := &"move_right" if way > 0.0 else &"move_left"
	Input.action_press(key)
	await physics_frames(25)
	var airborne := 0
	var jolt := 0.0
	var slowest := INF
	var last := player.global_position
	var last_step := 0.0
	var count := 0
	while (to * TILE - player.global_position.x) * way > 0.0 and count < 600:
		await physics_frames(1)
		var moved := player.global_position - last
		airborne += 0 if player.is_on_floor() else 1
		jolt = maxf(jolt, absf(moved.y - last_step))
		slowest = minf(slowest, moved.length())
		last_step = moved.y
		last = player.global_position
		count += 1
	Input.action_release(key)
	check(count < 600, "she gets from column %d to %d (stopped at %.1f)" % [int(from), int(to), last.x / TILE])
	check(airborne == 0, "her feet never leave the slope between %d and %d (%d frames off)" % [int(from), int(to), airborne])
	check(slowest > player.tuning.run_speed / 60.0 * 0.7, "she keeps her speed (slowest %.2f px a frame)" % slowest)
	check(jolt < 2.6, "no jolt where flat ground meets the slope (%.2f px)" % jolt)


## 站在平地時腳踝離地多高是基準；站在斜坡上兩隻腳各自離腳下的斜面一樣高。
func _test_feet() -> void:
	var rig := _level.player._visual.rig
	var gaps := func() -> Array:
		return [&"foot_front", &"foot_back"].map(func(foot: StringName) -> float:
			var at := rig.bone(foot).global_position
			return _floor(at.x) - at.y)
	await _put(10.0)
	await physics_frames(40)
	var flat: Array = gaps.call()
	for column: float in [27.0, 52.0, 78.0, 20.3, 35.8, 46.2, 57.6]:   # 坡中間，和坡兩端的轉角（一腳在坡上、一腳在平地）
		for face: int in [1, -1]:
			await _put(column)
			_level.player.facing = face
			await physics_frames(50)
			var here: Array = gaps.call()
			for i in 2:
				check(absf(here[i] - flat[i]) < 1.6, "column %d facing %d: foot %d stands on the slope (%.1f px, %.1f on flat ground)" % [int(column), face, i, here[i], flat[i]])


func _test_slide() -> void:
	var player := _level.player
	for way: int in [1, -1]:
		await _put(50.0)
		await physics_frames(60)   # 滑步的冷卻
		player.facing = way
		Input.action_press(&"move_right" if way > 0 else &"move_left")
		await physics_frames(2)
		Input.action_press(&"dash")
		await physics_frames(2)
		Input.action_release(&"dash")
		var off := 0
		var slid := 0
		while player.state == Player.State.DASH and slid < 60:
			slid += 1
			off += 0 if player.is_on_floor() else 1
			await physics_frames(1)
		Input.action_release(&"move_right" if way > 0 else &"move_left")
		check(slid > 3 and off <= 1, "the slide %s the slope stays on it (%d of %d frames off)" % ["down" if way > 0 else "up", off, slid])


func _test_things() -> void:
	await _put(8.0)
	var stone := CharacterBody2D.new()
	stone.collision_mask = Layers.SOLID
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(10, 10)
	shape.shape = box
	shape.position.y = -5.0
	stone.add_child(shape)
	var shadow := ContactShadow.attach(stone, 6.0)
	stone.position = Vector2(28.0 * TILE, _floor(28.0 * TILE) - 20.0)
	_level._entities.add_child(stone)
	for i in 40:
		stone.velocity.y += 15.0
		stone.move_and_slide()
		await physics_frames(1)
	check(stone.is_on_floor() and absf(stone.position.x - 28.0 * TILE) < 1.0, "something dropped on the slope comes to rest where it lands")
	check(shadow.is_cast() and absf(shadow.global_rotation - atan2(-96.0, 256.0)) < 0.02, "and its shadow lies along the slope (%.2f)" % shadow.global_rotation)
	stone.queue_free()


func _test_chase() -> void:
	await _put(62.0)
	var enemy := _level._create_enemy(load(GRUNT) as EnemyData)
	enemy.position = Vector2(41.0 * TILE, 12.0 * TILE)
	_level._entities.add_child(enemy)
	await physics_frames(30)
	enemy.set_physics_process(false)
	var off := 0
	for i in 200:
		enemy.velocity.x = 90.0
		enemy.velocity.y = 0.0 if enemy.is_on_floor() else enemy.velocity.y
		enemy.move_and_slide()
		off += 0 if enemy.is_on_floor() else 1
		await physics_frames(1)
	check(off <= 2 and enemy.global_position.x > 55.0 * TILE, "an enemy comes down the slope on its feet (%d frames off, column %.1f)" % [off, enemy.global_position.x / TILE])
	enemy.queue_free()


## 懸空的斜面（BG-163、BG-167）：第一章街道的兩座鋼樓梯。照走法一路按左右就上得去、下得來，中間不用跳；底下的街走得過去；
## 從底下跳得上去、按下加跳穿得下去。
func _test_stairs() -> void:
	_level = await start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	_layout = _level._layout
	var player := _level.player
	player.health.setup(999, 0.0)
	check(_layout.ramps.size() == 4 and _layout.slopes.is_empty() and _layout.warnings.is_empty(), "the street has two stairs of two flights: %s" % _layout.warnings)
	# [從哪裡開始走, 每一段往哪走到第幾欄、那裡的地面列]
	for way: Array in [
			[47.5, 52, [[63.0, 52], [43.5, 42], [66.0, 32]], "up the stairs by the canteen"],
			[66.5, 32, [[43.5, 42], [63.0, 52], [47.5, 52]], "down them and back along the street underneath"],
			[133.5, 52, [[150.8, 52], [137.0, 45], [151.5, 37]], "up the stairs by the blockade"],
			[151.5, 37, [[137.0, 45], [150.8, 52], [133.5, 52]], "down them and back along the low street underneath"]]:
		player.teleport_to(Vector2(way[0] * TILE, way[1] * TILE))
		await physics_frames(15)
		for leg: Array in way[2]:
			_clear_enemies()
			var off := await _walk_to(player, leg[0] * TILE)
			check(absf(player.global_position.x - leg[0] * TILE) < 8.0 and absf(player.global_position.y - leg[1] * TILE) < 6.0 and off == 0,
					"she walks %s: column %.1f row %d (at %.1f, %.2f; %d frames off the ground)" % [way[3], leg[0], leg[1], player.global_position.x / TILE, player.global_position.y / TILE, off])

	await _test_treads(player)
	var lower := lerpf(_layout.ramps[0].y, _layout.ramps[0].w, (56.0 * TILE - _layout.ramps[0].x) / (_layout.ramps[0].z - _layout.ramps[0].x))
	player.teleport_to(Vector2(56.0 * TILE, 52.0 * TILE))
	await physics_frames(15)
	Input.action_press(&"jump")
	await physics_frames(20)
	Input.action_release(&"jump")
	await physics_frames(50)
	check(player.is_on_floor() and absf(player.global_position.y - lower) < 5.0, "a jump from the street lands on the lower flight (%.1f, it is at %.1f)" % [player.global_position.y, lower])
	Input.action_press(&"move_down")
	await physics_frames(2)
	Input.action_press(&"jump")
	await physics_frames(2)
	Input.action_release(&"jump")
	Input.action_release(&"move_down")
	await physics_frames(50)
	check(absf(player.global_position.y - 52.0 * TILE) < 1.0, "down and jump drops through it (%.1f)" % player.global_position.y)
	# 抄近路：站在下段往上跳，直接落在上段；從高街的雨棚跳到公寓屋頂。
	player.teleport_to(Vector2(49.0 * TILE, 43.5 * TILE))
	await physics_frames(20)
	Input.action_press(&"jump")
	await physics_frames(30)
	Input.action_release(&"jump")
	await physics_frames(50)
	check(player.is_on_floor() and player.global_position.y < 41.0 * TILE, "a jump from the lower flight lands on the upper one (row %.1f)" % (player.global_position.y / TILE))
	_clear_enemies()
	player.teleport_to(Vector2(124.0 * TILE, 37.0 * TILE))
	await physics_frames(15)
	Input.action_press(&"move_right")
	check(await _until(func() -> bool: return player.global_position.x >= 126.5 * TILE),
			"she reaches the end of the high street (column %.1f row %.1f, %s)" % [player.global_position.x / TILE, player.global_position.y / TILE, Player.State.find_key(player.state)])
	Input.action_press(&"jump")
	await physics_frames(40)
	Input.action_release(&"jump")
	check(await _until(player.is_on_floor), "she comes down again")
	Input.action_release(&"move_right")
	check(absf(player.global_position.y - 41.0 * TILE) < 1.0, "a jump from the high street reaches the roof of the flats (column %.1f row %.1f)" % [player.global_position.x / TILE, player.global_position.y / TILE])
	await end_level(_level)


## 站在樓梯上，兩隻腳各自踩在自己底下那一階踏板上，鞋底和站在平地時一樣平。
func _test_treads(player: Player) -> void:
	var rig := player._visual.rig
	var line := _layout.ramps[0]
	var feet := func(floor_y: Callable) -> Array:
		return [&"foot_front", &"foot_back"].map(func(foot: StringName) -> Vector2:
			var bone := rig.bone(foot)
			return Vector2(floor_y.call(bone.global_position.x) - bone.global_position.y, bone.global_transform.x.angle()))
	AimInput.set_virtual_gamepad(player, true)
	for face: int in [1, -1]:
		var aim := &"aim_right" if face > 0 else &"aim_left"
		Input.action_press(aim)
		player.teleport_to(Vector2(40.0 * TILE, 52.0 * TILE))
		await physics_frames(60)
		var flat: Array = feet.call(func(_x: float) -> float: return 52.0 * TILE)
		for column: float in [49.0, 53.2, 57.4]:
			player.teleport_to(Vector2(column * TILE, lerpf(line.y, line.w, (column * TILE - line.x) / (line.z - line.x)) - 24.0))   # 從上面落下去才踩得住
			await physics_frames(60)
			check(player.facing == face, "she looks the way she aims")
			var here: Array = feet.call(func(ankle: float) -> float:
				var x := ankle + HumanoidAnimator.SOLE_AHEAD * face
				return line.y + RigInput.tread_drop(line - Vector4(x, line.y, x, line.y), _layout.stairs[line], 0.0))
			for i in 2:
				check(absf(here[i].x - flat[i].x) < 1.0 and absf(angle_difference(here[i].y, flat[i].y)) < 0.08,
						"column %.1f facing %d: foot %d stands flat on its step (%.1f px, %.1f on flat ground, turned %.2f)" % [column, face, i, here[i].x, flat[i].x, angle_difference(here[i].y, flat[i].y)])
		Input.action_release(aim)
	AimInput.set_virtual_gamepad(player, false)


## 路障那一場的人會把她打離地，也會擋在路上。
func _clear_enemies() -> void:
	for enemy in runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()


## 等到條件成立；最多等 frames 格，等不到就回傳 false（被擋住時測試要失敗，不能永遠跑下去）。
func _until(done: Callable, frames := 300) -> bool:
	for i in frames:
		if done.call():
			return true
		await physics_frames(1)
	return done.call()


## 按著方向走到 x；回傳有幾格離地。
func _walk_to(player: Player, x: float) -> int:
	var key := &"move_right" if x > player.global_position.x else &"move_left"
	var side := signf(x - player.global_position.x)
	var off := 0
	Input.action_press(key)
	for i in 400:
		if (x - player.global_position.x) * side <= 2.0:
			break
		await physics_frames(1)
		off += 0 if player.is_on_floor() else 1
	Input.action_release(key)
	await physics_frames(12)
	return off
