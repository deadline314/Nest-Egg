class_name FactoryArmSuite
extends TestSuite
## 舊廠會抓人的手臂（NE-707），在真正的裝卸帶地圖上：站著不動沒事、預警夠長、掙脫、被丟到哪裡、敵人進沖壓機、擲彈兵也會被抓、
## 打斷油管之後踩得上去，還有死掉、離開、存檔重讀、被抓到一半開始對話都不會卡住。

const FACTORY := "res://data/levels/ch4_factory_loading.tres"
const TILE := 16.0
const WEST := 0
const EAST := 1

var level: Level


func run() -> void:
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false
	await _test_standing_still()
	await _test_warning_and_escape()
	await _test_thrown_somewhere_safe()
	await _test_scene_while_held()
	await _test_slasher_to_press()
	await _test_mortar()
	await _test_step()
	await _test_death()
	await _test_leave_while_held()
	await _test_save_while_held()
	GameState.start_new_run(GameState.difficulties[1])


func _open(flags: Array[StringName] = []) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag in flags:
		GameState.set_flag(flag)
	await _enter()


func _enter(runtime := {}) -> void:
	for scene in Story.scene_ids():
		Story._seen[StringName(scene)] = true
	var data := (load(FACTORY) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.show_chapter_card = false
	level = Level.new()
	level.configure(data)
	if not runtime.is_empty():
		level.configure_resume(runtime)
	runner.get_tree().root.add_child(level)
	await frames(3)
	var film := level.get_node_or_null(^"AreaFilm") as AreaFilm
	if film != null:
		film.finish()
		await frames(2)
	await physics_frames(3)


func _arm(which: int) -> FactoryHunter:
	return level.find_children("*", "FactoryHunter", true, false)[which] as FactoryHunter


func _put(column: float, row: float) -> void:
	level.player.global_position = Vector2(column, row) * TILE
	level.player.velocity = Vector2.ZERO
	await physics_frames(4)


func _enemies(id: StringName) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and level.is_ancestor_of(enemy) and enemy.data.id == id and not enemy.is_dying():
			found.append(enemy)
	return found


func _clear_enemies() -> void:
	for node in level.find_children("*", "EncounterZone", true, false):
		node.queue_free()
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await frames(2)


func _wait_until(done: Callable, seconds: float) -> bool:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frames(1)
	return done.call()


## 在東段的燈裡用按鍵來回走，直到被抓。
func _get_caught() -> bool:
	var arm := _arm(EAST)
	await _put(57.0, 20.0)
	level.player.global_position.x = 60.0 * TILE
	var way := [1.0]
	var caught := await _wait_until(func() -> bool:
		var x := level.player.global_position.x / TILE
		way[0] = -1.0 if x > 61.0 else 1.0 if x < 59.0 else way[0]
		PadInput.press(&"move_right" if way[0] > 0.0 else &"move_left")
		PadInput.release(&"move_left" if way[0] > 0.0 else &"move_right")
		return arm.held == level.player, 20.0)
	PadInput.release(&"move_right")
	PadInput.release(&"move_left")
	return caught


## 她能走能跳、沒有吊著，也沒有掉出地圖。
func _playable(when: String) -> void:
	var player := level.player
	check(await _wait_until(func() -> bool: return player.is_on_floor() and player.state == Player.State.NORMAL, 3.0) and not player.hanging, "%s she stands on her own feet" % when)
	var from := player.global_position
	check(from.x > TILE and from.x < 80.0 * TILE and from.y <= 20.0 * TILE + 1.0, "%s she is inside the room (%.1f, %.1f)" % [when, from.x / TILE, from.y / TILE])
	var way: StringName = &"move_left" if from.x > 40.0 * TILE else &"move_right"
	PadInput.press(way)
	await physics_frames(20)
	PadInput.release(way)
	check(absf(player.global_position.x - from.x) > 12.0, "%s she can walk" % when)


func _test_standing_still() -> void:
	await _open()
	await _clear_enemies()
	var arm := _arm(EAST)
	await _put(57.0, 20.0)
	var lit := [0]
	var grabbed := await _wait_until(func() -> bool:
		lit[0] += int(arm._lit(level.player, FactoryHunter.HALF))
		return arm.state != FactoryHunter.State.SEARCH, 16.0)
	check(lit[0] > 10 and not grabbed, "the light passes over someone standing still and nothing happens (%d frames lit)" % lit[0])
	await end_level(level)


func _test_warning_and_escape() -> void:
	await _open()
	await _clear_enemies()
	var arm := _arm(EAST)
	var ticks := [0, 0]
	var watch := func() -> void:
		if is_instance_valid(arm) and arm.state == FactoryHunter.State.LOCK:
			ticks[0] += 1
		elif is_instance_valid(arm) and arm.state == FactoryHunter.State.STRIKE:
			ticks[1] = maxi(ticks[1], ticks[0])
		else:
			ticks[0] = 0
	runner.get_tree().physics_frame.connect(watch)
	check(await _get_caught(), "walking in the light gets her caught")
	check(ticks[1] >= roundi(0.6 * Engine.physics_ticks_per_second), "the light turns on her at least 0.6 s before the claw comes down (%d ticks)" % ticks[1])
	check(await _wait_until(func() -> bool: return arm.state == FactoryHunter.State.HAUL, 2.0) and level.player.hanging, "she hangs from the claw")
	var health := level.player.health.current
	PadInput.press(&"interact")
	await physics_frames(3)
	PadInput.release(&"interact")
	check(arm.held == null and level.player.health.current == health, "one press gets her loose without a scratch")
	await _playable("after breaking free")
	runner.get_tree().physics_frame.disconnect(watch)
	await end_level(level)


func _test_thrown_somewhere_safe() -> void:
	for from_right: bool in [false, true]:
		await _open()
		await _clear_enemies()
		var arm := _arm(EAST)
		await _put(66.0 if from_right else 47.0, 20.0)
		await physics_frames(10)
		var health := level.player.health.current
		if not await _get_caught():
			check(false, "she gets caught")
			continue
		check(await _wait_until(func() -> bool: return arm.held == null, 8.0), "the arm lets go of her by itself")
		check(health - level.player.health.current <= 1, "being thrown costs one at most")
		await _playable("thrown to the %s," % ["right" if from_right else "left"])
		var x := level.player.global_position.x
		check(x < arm._span.x + 3.0 * TILE or x > arm._span.y - 3.0 * TILE, "she lands at the edge of the light")
		await end_level(level)


## 被抓著的時候開始對話、開門：手臂要放開她。
func _test_scene_while_held() -> void:
	await _open()
	await _clear_enemies()
	if await _get_caught():
		var arm := _arm(EAST)
		await _wait_until(func() -> bool: return arm.state == FactoryHunter.State.HAUL, 2.0)
		var lock := GameplayLock.acquire(level)
		await frames(6)
		GameplayLock.release(lock)
		check(arm.held == level.player, "a talk in the middle of it only stops time")
		level.player.global_position = Vector2(12.0, 20.0) * TILE
		await physics_frames(3)
		check(arm.held == null and not level.player.hanging and level.player.global_position.x < 14.0 * TILE, "taken elsewhere by a door or a scene, she is not pulled back")
		await _playable("after the talk")
	await end_level(level)


func _test_slasher_to_press() -> void:
	await _open()
	await _put(18.5, 20.0)
	var arm := _arm(WEST)
	var before := _enemies(&"slasher").size()
	check(await _wait_until(func() -> bool: return arm.held is Enemy, 14.0), "a slasher walking under the light is taken")
	check(await _wait_until(func() -> bool: return arm.state == FactoryHunter.State.FEED, 8.0), "and carried to the press")
	check(await _wait_until(func() -> bool: return _enemies(&"slasher").size() < before, 4.0), "which finishes him")
	await end_level(level)


## 高架砲位的擲彈兵後退時也是在燈底下走。
func _test_mortar() -> void:
	await _open([&"ch4_demo_cover_cleared"])
	var arm := _arm(WEST)
	await _put(36.0, 14.0)
	await _wait_until(func() -> bool: return not _enemies(&"mortar").is_empty(), 6.0)
	var found := _enemies(&"mortar")
	check(not found.is_empty(), "the mortar is on the deck")
	if not found.is_empty():
		var mortar := found[0]
		for slasher in _enemies(&"slasher"):
			slasher.queue_free()
		level.player.health.setup(99, 0.0)
		check(arm._can_hold(mortar), "the arm can lift him")
		var step := [0]
		check(await _wait_until(func() -> bool:   # 站著不動等燈過來，讓他自己走
			step[0] += 1
			if step[0] % 90 == 0 and arm.held == null:
				level.player.global_position = Vector2(mortar.global_position.x - 40.0, 14.0 * TILE)
				level.player.velocity = Vector2.ZERO
			return arm.held == mortar, 40.0), "crowding him makes him back off into the light, and the arm takes him")
	await end_level(level)


## 打斷油管：手臂垂下來卡住，從地上踩著它上得去剩下的那截走道。
func _test_step() -> void:
	await _open()
	await _clear_enemies()
	var arm := _arm(EAST)
	await _put(64.0, 20.0)
	for i in FactoryHunter.HOSE:
		var hit := DamageInfo.create(1, Combat.Team.PLAYER, &"test")
		hit.ignore_invulnerability = true
		arm._hose.receive(hit)
		await physics_frames(12)
	check(arm.state == FactoryHunter.State.BROKEN, "shooting the hose breaks the arm")
	check(await _wait_until(func() -> bool: return not arm._step.disabled, 10.0), "it slides to the end and hangs there")
	await _put(arm._step.global_position.x / TILE, 20.0)
	PadInput.press(&"jump")
	await physics_frames(30)
	PadInput.release(&"jump")
	check(await _wait_until(func() -> bool: return level.player.is_on_floor(), 2.0) and level.player.global_position.y < 17.0 * TILE, "she can jump onto it from the floor (row %.1f)" % (level.player.global_position.y / TILE))
	PadInput.press(&"move_right")
	await physics_frames(6)
	PadInput.press(&"jump")
	await physics_frames(30)
	PadInput.release(&"jump")
	var up := await _wait_until(func() -> bool: return level.player.is_on_floor() and level.player.global_position.y <= 12.0 * TILE + 1.0, 1.5)
	PadInput.release(&"move_right")
	check(up, "and from there to the piece of walkway that is left (%.1f, %.1f)" % [level.player.global_position.x / TILE, level.player.global_position.y / TILE])
	await end_level(level)


func _test_death() -> void:
	await _open()
	Story._seen[&"ch1_c08_first_clinic"] = true
	var foes := _enemies(&"slasher").size()
	check(foes == 2 and await _get_caught(), "she is caught")
	var end := DamageInfo.create(999, Combat.Team.ENEMY, FactoryHunter.SOURCE)
	end.ignore_invulnerability = true
	end.bypass_guard = true
	level.player.health.take_damage(end)
	await physics_frames(4)
	check(level.player.is_dead() and _arm(EAST).held == null, "dying in the claw, it lets go")
	await end_level(level)
	await _enter()
	check(_enemies(&"slasher").size() == foes, "the walkway patrol is back")
	await _playable("after dying")
	check(await _get_caught(), "and the arms are hunting again")
	await end_level(level)


func _test_leave_while_held() -> void:
	await _open()
	check(await _get_caught(), "she is caught")
	await end_level(level)
	await _enter()
	check(_arm(EAST).held == null and not _arm(EAST)._hose.enabled == false and level.player.state == Player.State.NORMAL, "coming back, the arm is empty and whole")
	await _playable("after leaving")
	await end_level(level)


func _test_save_while_held() -> void:
	await _open()
	check(await _get_caught(), "she is caught")
	await _wait_until(func() -> bool: return _arm(EAST).state == FactoryHunter.State.HAUL, 2.0)
	var saved := RunSnapshot.capture(FACTORY, level.run_snapshot())
	var decoded := RunSaveCodec.decode(RunSaveCodec.encode(saved))
	var prepared := RunSnapshot.prepare(decoded.get("data", {}))
	check(prepared.has("data"), "a save made in the claw can be read (%s)" % prepared.get("error", ""))
	await end_level(level)
	if not prepared.has("data"):
		return
	RunSnapshot.apply(prepared["data"], false)
	await _enter(prepared["data"]["runtime"])
	check(_enemies(&"slasher").size() > 0, "the patrol is still there")
	await _playable("after loading")
	await end_level(level)
