class_name LiveSumpSuite
extends TestSuite
## 泵室會導電的水（NE-706），在真正的泵室地圖上用玩家的按鍵：預警夠不夠跑、站著會被電、離開水面就沒事、敵人與絕緣的巡檢器、
## 電源箱（按與開槍、兩個一起跳）、一整波的進場與結束、死掉重來、離開再回來、通電中存檔重讀。

const PUMP := "res://data/levels/ch3_pump.tres"
const TILE := 16.0
const LEFT_BOX := 35
const RIGHT_BOX := 67
## 看到水閃到開始動的時間（秒）：一般人的反應再加一點。
const REACT := 0.35

var level: Level
var sump: PumpSump


func run() -> void:
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false
	if OS.get_cmdline_user_args().has("--sump-odds"):
		await _measure_odds()
		return
	for low: bool in [true, false]:
		await _test_escape(low)
	await _test_shock()
	await _test_breakers()
	await _test_probe_in_water()
	await _test_broken_appliance()
	await _test_wave()
	await _test_guns_alone()
	await _test_death_and_return()
	await _test_leave_and_return()
	await _test_save_and_load()
	GameState.start_new_run(GameState.difficulties[1])


func _open(low := true) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	if low:
		GameState.set_flag(&"ch3_pump_low")
	await _enter()


func _enter(runtime := {}) -> void:
	for scene in Story.scene_ids():
		Story._seen[StringName(scene)] = true
	var data := (load(PUMP) as LevelData).duplicate() as LevelData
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
	sump = level.get_node(^"PumpSump") as PumpSump
	await physics_frames(3)


func _put(x: float, row: float) -> void:
	level.player.global_position = Vector2(x * TILE, row * TILE)
	level.player.velocity = Vector2.ZERO
	await physics_frames(6)


## 只看水和電源箱：敵人和會叫下一波的遭遇戰都拿掉。
func _clear_enemies() -> void:
	_zone().queue_free()
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await frames(2)


## 站在池子最中間，水一閃（反應 REACT 秒後）就往岸上跑跳：通電前要離得開。
func _test_escape(low: bool) -> void:
	await _open(low)
	await _clear_enemies()
	await _put(51.0, 39.0)
	var health := level.player.health.current
	sump.surge()
	var clock := 0.0
	while sump.pool().state == LiveWater.State.CALM and clock < 3.0:
		await physics_frames(1)
		clock += 1.0 / Engine.physics_ticks_per_second
	var seen := 0.0
	var out := -1.0
	while seen < 4.0 and out < 0.0:
		if seen >= REACT:
			PadInput.press(&"move_right")
			var beat := fmod(seen - REACT, 0.7)
			if beat < 0.35:
				PadInput.press(&"jump")
			else:
				PadInput.release(&"jump")
		await physics_frames(1)
		seen += 1.0 / Engine.physics_ticks_per_second
		var feet := level.player.global_position
		if feet.x > sump.water_span().y or (feet.y <= sump.surface_y() and level.player.is_on_floor()):
			out = seen
	PadInput.release(&"move_right")
	PadInput.release(&"jump")
	check(out > 0.0 and level.player.health.current == health, "from the middle of the %s sump she reaches the bank before the water is live (%.2f s)" % ["low" if low else "full", out])
	await end_level(level)


func _boxes() -> Array[ChannelSwitch]:
	var found: Array[ChannelSwitch] = []
	for node in level.find_children("*", "ChannelSwitch", true, false):
		if (node as ChannelSwitch).data.resets_after > 0.0:
			found.append(node)
	found.sort_custom(func(a: ChannelSwitch, b: ChannelSwitch) -> bool: return a.global_position.x < b.global_position.x)
	return found


func _wait_until(done: Callable, seconds: float) -> bool:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frames(1)
	return done.call()


func _enemies(id := &"pump_inspector") -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and level.is_ancestor_of(enemy) and enemy.data.id == id and not enemy.is_dying():
			found.append(enemy)
	return found


func _kill(enemy: Enemy) -> void:
	var blow := DamageInfo.create(999, Combat.Team.PLAYER, &"test")
	blow.bypass_guard = true
	blow.ignore_invulnerability = true
	enemy.health.take_damage(blow)


func _zone() -> EncounterZone:
	for node in level.find_children("*", "EncounterZone", true, false):
		if (node as EncounterZone).data.id == &"ch3_pump_waves":
			return node
	return null


## 站在通電的水裡會被電；人在水面上（跳起來）就不會；水裡的機器人發抖、冒煙、停住，絕緣的沒事。
func _test_shock() -> void:
	await _open()
	for enemy in _enemies():
		enemy.set_physics_process(false)
	var victim := _enemies().filter(func(enemy: Enemy) -> bool: return enemy.global_position.y > 37.0 * TILE)[0] as Enemy
	victim.set_physics_process(true)
	var insulated := _enemies(&"insulation_inspector")[0]
	insulated.set_physics_process(false)
	await _put(LEFT_BOX + 0.5, 36.0)
	sump.surge()
	await _wait_until(sump.is_live, 4.0)
	check(await _wait_until(func() -> bool: return victim.status_effects().has(HitStatusData.Kind.SHOCK) and victim.health.current < victim.health.max_health, 0.5), "the inspector on its beat in the water takes the current and shakes")
	check(await _wait_until(func() -> bool: return victim.is_dying(), 2.6), "one charge is enough for it")
	check(insulated.health.current == insulated.health.max_health, "the insulated inspector is not hurt")
	await _wait_until(func() -> bool: return sump._surge < 0.0, sump.cycle())
	sump.surge()
	await _wait_until(sump.is_live, 4.0)
	var health := level.player.health.current
	level.player.global_position = Vector2(51.0 * TILE, sump.surface_y() - 30.0)
	level.player.velocity = Vector2(0.0, -200.0)
	await physics_frames(12)
	check(level.player.health.current == health, "in the air above the live water nothing happens")
	check(await _wait_until(func() -> bool: return level.player.health.current < health, 1.5), "coming down into it hurts")
	check(not DefeatCodex.unlock(PumpSump.SOURCE_SURGE, "zh").is_empty(), "dying in it has its own card")
	await end_level(level)


## 左右兩個電源箱：按與開槍都行，兩個一起跳掉，水安靜之後才一起復歸，可以一直重用。
func _test_breakers() -> void:
	await _open()
	await _clear_enemies()
	var boxes := _boxes()
	check(boxes.size() == 2, "one breaker on each bank")
	var cycle := sump.cycle()
	check(is_equal_approx(boxes[0].data.resets_after, cycle), "the breakers come back exactly when the sump is ready (%.2f / %.2f)" % [boxes[0].data.resets_after, cycle])
	await _put(LEFT_BOX + 0.5, 36.0)
	PadInput.press(&"interact")
	await physics_frames(3)
	PadInput.release(&"interact")
	check(boxes[0].active and boxes[1].active and sump._surge >= 0.0, "pressing one trips both and starts the surge")
	var started := sump._surge
	boxes[1].toggle()
	await physics_frames(3)
	check(sump._surge >= started and boxes[1].active, "a tripped breaker does nothing")
	check(await _wait_until(func() -> bool: return not boxes[0].active and not boxes[1].active and sump._surge < 0.0, cycle + 1.0), "both come back by themselves")
	check(sump.pool().state == LiveWater.State.CALM and not HazardZones.blocks(Vector2(51.0 * TILE, sump.surface_y() + 4.0)), "and the water is quiet")
	# 從對岸前面開槍打右邊那個：用真的槍。
	await _put(RIGHT_BOX - 4.0, 36.0)
	AimInput.set_virtual_gamepad(level.player, true)
	AimInput.restore_direction(level.player.global_position.direction_to(boxes[1].global_position))
	level.player.global_position.x = (RIGHT_BOX - 4.0) * TILE
	PadInput.press(&"move_right")
	await physics_frames(4)
	PadInput.release(&"move_right")
	PadInput.press(&"shoot")
	var hit := await _wait_until(func() -> bool: return sump._surge >= 0.0, 2.0)
	PadInput.release(&"shoot")
	AimInput.set_virtual_gamepad(level.player, false)
	check(hit and boxes[0].active, "shooting it works too, and trips the other one with it")
	await end_level(level)


## 絕緣巡檢器的探頭打壞後拖過集水槽：一樣先閃、再通電，不會一碰就電到人。
func _test_probe_in_water() -> void:
	await _open()
	for enemy in _enemies():
		enemy.queue_free()
	await _put(LEFT_BOX + 0.5, 36.0)
	var hanging := _enemies(&"insulation_inspector")[0] as InsulationInspector
	hanging.restore_habit(1)
	var states: Array[int] = []
	await _wait_until(func() -> bool:
		if states.is_empty() or states[-1] != sump.pool().state:
			states.append(sump.pool().state)
		return states.has(LiveWater.State.LIVE), 12.0)
	check(str(states) == "[0, 1, 2]", "a dragged probe makes the sump flash first (%s)" % [states])
	check(_boxes().all(func(box: ChannelSwitch) -> bool: return box.active), "and the breakers trip with it")
	await end_level(level)


## 池邊的電器被打壞也會把電導進水裡：預警要跟電源箱的一樣長，不能用小水窪的。
func _test_broken_appliance() -> void:
	await _open()
	await _clear_enemies()
	await _put(29.0, 36.0)
	var beside: Array[PropImpact] = []
	for node in level.find_children("*", "PropImpact", true, false):
		var prop := node as PropImpact
		if not prop.spec(&"power").is_empty() and absf(prop.global_position.x - 51.0 * TILE) < 12.0 * TILE:
			beside.append(prop)
	check(not beside.is_empty(), "there is an appliance beside the sump that can short into it")
	if not beside.is_empty():
		beside[0]._short(Vector2(51.0 * TILE, sump.surface_y() - 30.0))
		await _wait_until(func() -> bool: return sump.pool().state == LiveWater.State.WARNING, 1.0)
		var warned := 0.0
		while sump.pool().state == LiveWater.State.WARNING and warned < 5.0:
			await physics_frames(1)
			warned += 1.0 / Engine.physics_ticks_per_second
		check(sump.is_live() and warned >= float(sump._spec["surge"]["warn"]) - 0.05, "it flashes as long as after a breaker before it is live (%.2f s)" % warned)
	await end_level(level)


## 剩最後一台時四台一起進來，都站在地上、都找得到她；全倒下就結束，沒有任何門擋著。
func _test_wave() -> void:
	await _open()
	await _put(LEFT_BOX + 0.5, 36.0)
	var zone := _zone()
	check(zone != null and not zone.data.lock_combat_area, "the fight never locks anyone in")
	check(await _wait_until(func() -> bool: return zone.state == &"active", 2.0), "walking up to the sump starts it")
	for enemy in _enemies() + _enemies(&"insulation_inspector"):
		_kill(enemy)
	check(await _wait_until(func() -> bool: return _enemies().size() == 4, 2.0), "four more come at once")
	await physics_frames(30)
	var space := level.get_world_2d().direct_space_state
	for enemy in _enemies():
		var point := PhysicsPointQueryParameters2D.new()
		point.position = enemy.global_position + Vector2(0.0, -6.0)
		point.collision_mask = Layers.WORLD
		check(space.intersect_point(point, 1).is_empty() and enemy.is_on_floor(), "a newcomer stands on the ground (%.1f, %.1f)" % [enemy.global_position.x / TILE, enemy.global_position.y / TILE])
	check(_enemies().all(func(enemy: Enemy) -> bool: return enemy._alert_left > 0.0), "and all of them know where she is")
	await _put(RIGHT_BOX - 0.5, 36.0)
	level.player.health.setup(999, 0.0)
	check(await _wait_until(func() -> bool: return _enemies().any(func(enemy: Enemy) -> bool: return sump._wades(enemy)), 12.0), "crossing to the other bank brings them down into the water")
	for enemy in _enemies():
		_kill(enemy)
	check(await _wait_until(func() -> bool: return zone.state == &"cleared", 2.0), "it ends when they are all down")
	await end_level(level)


## 正常血量、只送按鍵打完整場：電完全幫不上忙也打得贏，用電也打得贏。
func _test_guns_alone() -> void:
	var guns := await _play_through(false)
	if not guns["won"]:   # 流彈一直把電打開時，偶爾會兩邊隔著水耗到輸（12 場 0 次，CI 遇過 1 次）；換個反應速度再打一次，連輸兩次才算打不贏
		guns = await _play_through(false, 2)
	check(guns["won"] and guns["shocked"] == 0, "the fight can be won with a gun alone (%s)" % guns)
	var power := await _play_through(true)
	check(power["won"] and power["surges"] > 0 and power["shocked"] > 0, "and with the breakers (%s)" % power)


## 這一刻起能不能繼續玩：水是安靜的、電源箱能推、水位沒跑掉、場上的敵人都站得住、兩邊的出口沒有被擋。
func _playable(moment: String, low := true) -> void:
	check(sump.pool().state == LiveWater.State.CALM and sump._surge < 0.0, "%s: the water is quiet" % moment)
	check(is_equal_approx(sump.surface_y(), float(sump._spec["low" if low else "full"]) * TILE), "%s: the water stands where it was left" % moment)
	var boxes := _boxes()
	check(boxes.size() == 2 and boxes.all(func(box: ChannelSwitch) -> bool: return not box.active and box._reset_in <= 0.0), "%s: both breakers are ready" % moment)
	check(level.find_children("*", "Gate", true, false).all(func(gate: Gate) -> bool: return gate.is_open or not gate.data.arena_gate), "%s: no arena gate is shut" % moment)
	check(not level.player.is_dead(), "%s: she is alive" % moment)
	boxes[0].toggle()
	check(await _wait_until(sump.is_live, 4.0), "%s: and it can be charged again" % moment)


func _fight_until_live() -> void:
	await _put(LEFT_BOX + 0.5, 36.0)
	await _wait_until(func() -> bool: return _zone().state == &"active", 2.0)
	for enemy in _enemies() + _enemies(&"insulation_inspector"):
		_kill(enemy)
	await _wait_until(func() -> bool: return _enemies().size() == 4, 2.0)
	_boxes()[0].toggle()
	await _wait_until(sump.is_live, 4.0)


func _test_death_and_return() -> void:
	for low: bool in [true, false]:
		await _open(low)
		Story._seen[&"ch1_c08_first_clinic"] = true
		await _fight_until_live()
		var end := DamageInfo.create(999, Combat.Team.ENEMY, PumpSump.SOURCE_SURGE)
		end.ignore_invulnerability = true
		end.bypass_guard = true
		level.player.health.take_damage(end)
		await physics_frames(4)
		check(level.player.is_dead(), "she dies in the middle of the fight")
		await end_level(level)
		await _enter()
		await _playable("after dying with the water %s" % ["low" if low else "full"], low)
		await end_level(level)


func _test_leave_and_return() -> void:
	await _open()
	await _fight_until_live()
	await end_level(level)
	await _enter()
	await _playable("after leaving in the middle")
	await end_level(level)


func _test_save_and_load() -> void:
	await _open()
	await _fight_until_live()
	var alive := _enemies().size()
	var saved := RunSnapshot.capture(PUMP, level.run_snapshot())
	var decoded := RunSaveCodec.decode(RunSaveCodec.encode(saved))
	var prepared := RunSnapshot.prepare(decoded.get("data", {}))
	check(prepared.has("data"), "a save made while the water is live can be read (%s)" % prepared.get("error", ""))
	await end_level(level)
	if not prepared.has("data"):
		return
	RunSnapshot.apply(prepared["data"], false)
	await _enter(prepared["data"]["runtime"])
	check(_enemies().size() == alive and _zone().state == &"active", "the same four are there and the fight goes on (%d, %s)" % [_enemies().size(), _zone().state])
	await _playable("after loading")
	for enemy in _enemies():
		_kill(enemy)
	check(await _wait_until(func() -> bool: return _zone().state == &"cleared", 2.0), "and it can still be finished")
	await end_level(level)


## 量測用（-- --only=LiveSumpSuite --sump-odds）：正常血量、只送按鍵，從左岸走進來打完整場；只用槍與用電各幾輪，印出勝負、剩血、秒數與被誰打到。
func _measure_odds() -> void:
	for power: bool in [false, true]:
		var won := 0
		for round_seed in 6:
			seed(round_seed + 1)
			var result := await _play_through(power, round_seed)
			won += int(result["won"])
			print("LIVE_SUMP odds power=%s seed=%d %s" % [power, round_seed + 1, result])
		print("LIVE_SUMP odds power=%s won %d / 6" % [power, won])


## 打完一整場。敵人衝過來就跳，保持距離開槍；power：電源箱能用、而且水裡有敵人而她在岸上時就走過去推。
func _play_through(power: bool, variant := 0) -> Dictionary:
	await _open()
	await _put(29.0 + variant * 0.7, 36.0)
	var player := level.player
	var hurt := {}
	player.health.damaged.connect(func(info: DamageInfo) -> void: hurt["%s@%s" % [info.source_id, player.health.current]] = info.amount)
	var start := player.health.current
	var surges := [0]
	var shocked := {}
	EventBus.mechanism_toggled.connect(func(channel: StringName, on: bool) -> void: surges[0] += int(on and channel == &"ch3_sump_surge"))
	if not power:
		sump.pool().hit_enemies.collision_mask = 0   # 流彈打到電源箱也不算數：這一組的電傷不到敵人
	# 看到敵人衝出來到按下跳：每一輪不一樣快（0.10～0.30 秒）。
	var react := 0.10 + variant * 0.04
	var ram_seen := 0.0
	AimInput.set_virtual_gamepad(player, true)
	var clock := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	while clock < 90.0 and not player.is_dead() and _zone().state != &"cleared":
		var foes := _enemies() + _enemies(&"insulation_inspector")
		foes.sort_custom(func(a: Enemy, b: Enemy) -> bool: return absf(a.global_position.x - player.global_position.x) < absf(b.global_position.x - player.global_position.x))
		if power and sump._surge >= 0.0 and sump._surge < 4.7:   # 水裡的留給電去打，只對付岸上的
			foes = foes.filter(func(enemy: Enemy) -> bool: return not sump._wades(enemy))
		var goal := player.global_position.x
		if foes.is_empty():
			goal = 47.0 * TILE if sump._surge < 0.0 or sump._surge > 4.7 else goal
		else:
			var gap := foes[0].global_position.x - player.global_position.x
			AimInput.restore_direction(player.aim_origin().direction_to(foes[0]._center()))
			if absf(gap) > 130.0:
				goal = foes[0].global_position.x
			elif absf(gap) < 80.0:
				goal = player.global_position.x - signf(gap) * 40.0
		var on_bank := not sump.pool().rect().grow(4.0).has_point(player.global_position)
		if sump._surge >= 0.0 and sump._surge < 5.0:   # 水在閃或通電：待在岸上
			var bank := (LEFT_BOX if player.global_position.x < 51.0 * TILE else RIGHT_BOX) * TILE
			goal = bank if not on_bank else (minf(goal, 41.0 * TILE) if bank < 51.0 * TILE else maxf(goal, 61.0 * TILE))
		var box := _boxes()[0 if player.global_position.x < 51.0 * TILE else 1]
		var charge := power and sump._surge < 0.0 and on_bank and foes.any(func(enemy: Enemy) -> bool: return absf(enemy.global_position.x - 51.0 * TILE) < 3.0 * TILE)
		if charge:
			goal = box.global_position.x
		_press(&"move_right", goal > player.global_position.x + 4.0)
		_press(&"move_left", goal < player.global_position.x - 4.0)
		_press(&"interact", charge and absf(goal - player.global_position.x) < 12.0 and fmod(clock, 0.2) < 0.1)
		_press(&"shoot", not foes.is_empty() and absf(foes[0].global_position.x - player.global_position.x) < 260.0 and fmod(clock, 0.3) < 0.15)
		var rammed: bool = foes.any(func(enemy: Enemy) -> bool:
			var ahead := player.global_position.x - enemy.global_position.x
			return absf(ahead) < 74.0 and absf(enemy.velocity.x) > 90.0 and signf(enemy.velocity.x) == signf(ahead))
		ram_seen = ram_seen + step if rammed else 0.0
		_press(&"jump", ram_seen >= react)
		for enemy in _enemies():
			if enemy.status_effects().has(HitStatusData.Kind.SHOCK):
				shocked[enemy.get_instance_id()] = true
		await physics_frames(1)
		clock += step
	for action: StringName in [&"move_right", &"move_left", &"interact", &"shoot", &"jump"]:
		_press(action, false)
	AimInput.set_virtual_gamepad(player, false)
	var result := {"won": _zone().state == &"cleared" and not player.is_dead(), "hp": "%d/%d" % [player.health.current, start], "surges": surges[0], "shocked": shocked.size(), "seconds": snappedf(clock, 0.1), "left": _enemies().size(), "hurt": hurt}
	await end_level(level)
	return result


func _press(action: StringName, on: bool) -> void:
	if on == Input.is_action_pressed(action):
		return
	if on:
		PadInput.press(action)
	else:
		PadInput.release(action)
