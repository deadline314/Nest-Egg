class_name SkyWalkSuite
extends TestSuite
## 玻璃邊緣的吊掛步道（NE-708），在真正的地圖上：每個缺口掉下去都會死、從最近的電話亭重來、風來之前有預兆、蹲低吹不動、
## 鍵盤和手把都走得過去、敵人掉下去不會卡住門、離開與存檔重讀後照樣能走。

const EDGE := "res://data/levels/ch3_glass_edge.tres"
const TILE := 16.0
## 從重來的地方走回摔下去的地方最多幾秒（票的驗收條件）。
const WALK_BACK := 20.0

var level: Level
var _cause: StringName = &""


func run() -> void:
	Story.auto_skip = true
	var died := func(cause: StringName) -> void: _cause = cause
	EventBus.player_died.connect(died)
	await _test_every_gap()
	await _test_wind()
	await _test_hint()
	await _test_walk(false)
	await _test_walk(true)
	await _test_fallen_enemy()
	await _test_leave_and_save()
	EventBus.player_died.disconnect(died)
	GameState.start_new_run(GameState.difficulties[1])


func _open() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	await _enter()


func _enter(runtime := {}) -> void:
	for scene in Story.scene_ids():
		Story._seen[StringName(scene)] = true
	GameState.set_flag(StringName(AreaFilm.SEEN % "ch3_glass_edge"))
	GameState.current_level_path = EDGE
	level = Level.new()
	level.configure(load(EDGE) as LevelData)
	if not runtime.is_empty():
		level.configure_resume(runtime)
	runner.get_tree().root.add_child(level)
	await frames(3)
	await physics_frames(3)
	_cause = &""


func _walk() -> SkyWalk:
	return level.get_node_or_null(^"SkyWalk") as SkyWalk


func _put(column: float, row: float) -> void:
	level.player.teleport_to(Vector2(column, row) * TILE)
	level.player.velocity = Vector2.ZERO
	await physics_frames(3)


func _wait_until(done: Callable, seconds: float) -> bool:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frames(1)
	return done.call()


## 步道上每個缺口：[左緣, 右緣]（像素）。
func _gaps() -> Array[Vector2]:
	var open: Array[Vector2] = []
	var from := -1
	for x in range(1, level._layout.width):
		var empty := true
		for y in range(18, level._layout.height):
			empty = empty and level._layout.cell(x, y) == LevelBuilder.EMPTY
		if empty and from < 0:
			from = x
		elif not empty and from >= 0:
			open.append(Vector2(from, x) * TILE)
			from = -1
	return open


func _booths() -> Array[Checkpoint]:
	var found: Array[Checkpoint] = []
	for node in level.find_children("*", "Checkpoint", true, false):
		found.append(node as Checkpoint)
	return found


func _test_every_gap() -> void:
	await _open()
	var gaps := _gaps()
	check(_walk() != null and gaps.size() == 9, "nine gaps in the walkway (%d)" % gaps.size())
	var speed := level.player.tuning.run_speed
	for gap in gaps:
		check(gap.y - gap.x <= 4.0 * TILE, "the gap at column %d can be jumped without a dash (%d tiles)" % [gap.x / TILE, (gap.y - gap.x) / TILE])
		var nearest := INF
		for booth in _booths():
			nearest = minf(nearest, absf(booth.global_position.x - gap.x))
		check(nearest / speed * 2.0 < WALK_BACK, "a booth is close to the gap at column %d (%.0f px)" % [gap.x / TILE, nearest])
	await end_level(level)
	for gap in gaps:
		await _open()
		# 先經過左邊最近的電話亭：不用按鍵就備份好了。
		var booth: Checkpoint = null
		for other in _booths():
			if other.global_position.x < gap.x and (booth == null or other.global_position.x > booth.global_position.x):
				booth = other
		var at := booth.global_position
		await _put(at.x / TILE, at.y / TILE)
		check(await _wait_until(func() -> bool: return booth.activated, 2.0) and GameState.checkpoint_position.distance_to(at) < 1.0, "walking past the booth at %d saves" % (at.x / TILE))
		await _put((gap.x + gap.y) * 0.5 / TILE, 19.0)
		check(await _wait_until(func() -> bool: return level.player.is_dead(), 3.0) and _cause == &"pit", "falling at column %d is death (%s)" % [gap.x / TILE, _cause])
		await end_level(level)
		await _enter()
		check(level.player.deadly_fall, "the walkway is still deadly after starting again")
		check(not level.player.is_dead() and level.player.global_position.distance_to(at) < 3.0 * TILE and level.player.is_on_floor(), "she starts again at that booth (%.1f)" % (level.player.global_position.x / TILE))
		await end_level(level)


func _test_wind() -> void:
	await _open()
	var walk := _walk()
	for gust: Dictionary in walk._spec["gusts"]:
		var from := float(gust["span"][0]) * TILE
		var deck: Rect2
		for each in walk._decks:
			if each.position.x > from and deck.size.x == 0.0:
				deck = each
		await _put(deck.get_center().x / TILE, deck.position.y / TILE)
		var told := [0.0]
		var step := 1.0 / Engine.physics_ticks_per_second
		var player := level.player
		PadInput.press(&"move_down")
		var blew := await _wait_until(func() -> bool:
			told[0] += step if absf(walk.wind) > 0.45 else 0.0
			return walk.push != 0.0, 8.0)
		check(blew and told[0] >= 1.0, "the wind shows %.2f s before it pushes" % told[0])
		var stood := player.global_position.x
		await physics_frames(50)
		check(walk.push != 0.0 and absf(player.global_position.x - stood) < 1.0 and player.is_on_floor(), "crouched, she stays where she is (%.1f px)" % (player.global_position.x - stood))
		PadInput.release(&"move_down")
		var way := signf(walk.push)
		await physics_frames(12)
		check((player.global_position.x - stood) * way > 4.0, "standing up, she is pushed along (%.1f px)" % (player.global_position.x - stood))
	await _put(20.0, 20.0)
	check(level.player.wind == 0.0, "no wind away from the walkway")
	await end_level(level)


## 起風的那一段前面只提示一次怎麼站穩。
func _test_hint() -> void:
	await _open()
	var prompt := _walk()._prompt
	HudRules.forget_taught(WorldPrompt.teach_id(prompt.once))
	await _put(61.0, 20.0)
	var shown := await _wait_until(func() -> bool: return prompt._alpha >= 0.99, 4.0)
	check(shown, "she is told how to stand firm")
	check(await _wait_until(func() -> bool: return prompt._alpha <= 0.0, 12.0), "and it goes away by itself")
	await end_level(level)


## 從左邊走到右邊：等風停才跳，起風就蹲。
func _test_walk(pad: bool) -> void:
	var before := PadInput.enabled
	PadInput.enabled = pad
	await _open()
	await _put(38.0, 20.0)
	var name := "a gamepad" if pad else "the keyboard"
	for i in _gaps().size():
		var gap := _gaps()[i]
		await _jump(gap)
		if level.player.is_dead():
			break
	check(not level.player.is_dead() and level.player.global_position.x > 100.0 * TILE, "with %s she gets across (column %.1f)" % [name, level.player.global_position.x / TILE])
	PadInput.enabled = before
	await end_level(level)


func _jump(gap: Vector2) -> void:
	var player := level.player
	var walk := _walk()
	PadInput.press(&"move_right")
	await _wait_until(func() -> bool: return player.global_position.x > gap.x - 14.0, 4.0)
	PadInput.release(&"move_right")
	PadInput.press(&"move_down")
	await _wait_until(func() -> bool: return walk._gust < 0 or walk._clock < 0.3 and walk.push == 0.0, 8.0)
	PadInput.release(&"move_down")
	PadInput.press(&"move_right")
	await _wait_until(func() -> bool: return player.global_position.x > gap.x - 5.0, 1.0)
	PadInput.press(&"jump")
	await _wait_until(func() -> bool: return player.velocity.y >= 0.0 and not player.is_on_floor(), 1.0)
	PadInput.release(&"jump")
	await _wait_until(func() -> bool:
		if player.global_position.x > gap.y + 8.0:
			PadInput.release(&"move_right")
		return player.is_on_floor() or player.is_dead(), 2.0)
	PadInput.release(&"move_right")
	await physics_frames(6)


func _test_fallen_enemy() -> void:
	await _open()
	var foe := level._create_entity(load("res://data/enemies/grunt.tres")) as Enemy
	foe.position = Vector2(61.0, 20.0) * TILE
	level._entities.add_child(foe)
	await _put(57.0, 20.0)
	await physics_frames(10)
	foe.thrown(LaunchData.new(), 1.0)
	check(await _wait_until(func() -> bool: return not is_instance_valid(foe) or foe.is_dying(), 4.0), "an enemy knocked off the walkway counts as beaten")
	await physics_frames(20)
	for id: StringName in level._portals:
		check(is_instance_valid(level.portal(id)), "the door %s is still there" % id)
	check(not GameplayLock.is_locked() and level.player.state == Player.State.NORMAL, "nothing is locked")
	await end_level(level)


func _test_leave_and_save() -> void:
	await _open()
	await _put(78.0, 20.0)
	await physics_frames(20)
	var saved := RunSnapshot.capture(EDGE, level.run_snapshot())
	var decoded := RunSaveCodec.decode(RunSaveCodec.encode(saved))
	var prepared := RunSnapshot.prepare(decoded.get("data", {}))
	check(prepared.has("data"), "a save on the walkway can be read (%s)" % prepared.get("error", ""))
	await end_level(level)
	await _enter()
	check(_walk() != null and await _wait_until(func() -> bool: return level.player.is_on_floor(), 2.0), "coming back, the walkway is there")
	await end_level(level)
	if not prepared.has("data"):
		return
	RunSnapshot.apply(prepared["data"], false)
	await _enter(prepared["data"]["runtime"])
	check(level.player.is_on_floor() and absf(level.player.global_position.x - 78.0 * TILE) < 3.0 * TILE, "after loading she stands on the pier")
	await _put(84.0, 19.0)
	check(await _wait_until(func() -> bool: return level.player.is_dead(), 3.0), "and the drop is as deadly as before")
	await end_level(level)
