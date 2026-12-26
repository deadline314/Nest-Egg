class_name HaulSuite
extends TestSuite
## 老鬼的搬運戰（NE-559）：沒有一招會傷人；抱得到、跳得過、掙得脫；矮洞、曬滿的布、放下的捲門他過不去；光比人先到；放下之後 15 秒內不再抓；被扛走三次由他送到門口；讀檔接著走；外套最後才出現。

const ALLEY := "res://data/levels/ch5_basement_stair.tres"
const TILE := 16.0

var _haul: HaulEncounter
var _level: Level


func run() -> void:
	_test_data()
	await _test_holding()
	await _test_kitchen()
	await _test_where_he_can_walk()
	await _test_through_the_hole()
	await _test_down_the_hatch()
	await _test_light_first()
	await _test_things_in_his_way()
	await _test_left_alone()
	await _test_arms()
	await _test_rope_and_free()
	await _test_crate_turns_him()
	await _test_parts()
	await _test_three_times()
	await _test_near_the_door()
	await _test_resume()
	await _test_running_past()
	await _test_acts_between()
	await _test_cart_slides()
	await _test_helpers_come_out()


func _test_data() -> void:
	var data := load(ALLEY) as LevelData
	var spec := HaulEncounter.read(data.haul)
	check(not spec.is_empty(), "the alley's data loads")
	check(HaulEncounter.skins(data.haul) == ["bian", "bian_uncoated", "ch2_greycoat"], "the look is known before entering, so it can be loaded ahead")


## 拿傘的那隻手真的到了該在的位置：以前後手被拒絕也沒人發現，傘就掛在腰上。
func _test_holding() -> void:
	var porter := HaulPorter.new()
	runner.get_tree().root.add_child(porter)
	check(porter.setup(str(HaulEncounter.read((load(ALLEY) as LevelData).haul)["rig"]), {}), "his look loads")
	for stance: StringName in HaulPorter.STANCES:
		var entry: Dictionary = HaulPorter.STANCES[stance]
		if entry["hold"] == &"":
			continue
		porter.take(&"bent", 0.0)
		await physics_frames(10)
		porter.take(stance, 0.0)
		await physics_frames(30)
		var off := porter.actor.hand_contact_local(entry["hold"]).distance_to(entry[String(entry["hold"])])
		check(off < 3.0, "%s: the hand with the umbrella is %.1f px from where it should be" % [stance, off])
	porter.take(&"give", 0.0)
	await physics_frames(40)
	porter.take(&"over")
	var early := 0.0
	for i in 90:
		await physics_frames(1)
		if porter._umbrella.state == &"open":
			early = porter.actor.hand_contact_local(&"back").distance_to(HaulPorter.STANCES[&"over"]["back"])
			break
	check(porter._umbrella.state == &"open" and early < 9.0, "the umbrella opens when his hand is up, not while he kneels (%.1f px)" % early)
	porter.queue_free()


func _open(column := 14.0) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	_level = await spawn_level(load(ALLEY) as LevelData)
	_haul = _level.get_node_or_null(^"Haul") as HaulEncounter
	check(_haul != null and _haul.porter != null, "the porter is in the alley")
	_stand(column)
	await physics_frames(3)


## 廚房（BG-163）：吊著的罩子擋人不擋光，牆照樣擋；鍋子底下有一圈會動的火。
func _test_kitchen() -> void:
	await _open()
	var hood := Vector2(78.5, 21.5) * TILE
	var slab := Vector2(78.5, 18.5) * TILE
	var dark: Array[bool] = [false, false]
	for node in _level.find_children("*", "LightOccluder2D", true, false):
		var outline := (node as LightOccluder2D).occluder.polygon
		dark[0] = dark[0] or Geometry2D.is_point_in_polygon(hood, outline)
		dark[1] = dark[1] or Geometry2D.is_point_in_polygon(slab, outline)
	check(_level._layout.cell(78, 21) == "#" and not dark[0] and dark[1], "the hood stops people but not light, and the floor above it still stops both")
	var fires := _level.find_children("*", "VisibleOnScreenNotifier2D", true, false).filter(func(node: Node) -> bool: return node is PropFlame)
	check(fires.size() == 1, "one stove is burning in the kitchen (%d)" % fires.size())
	await end_level(_level)


## row 是地面那一列；不寫就用那一欄最低的地面。
func _stand(column: float, row := -1) -> void:
	_level.player.set_physics_process(false)
	_level.player.teleport_to(Vector2(column * TILE, (row if row > 0 else _bottom(column)) * TILE))
	_level.player.state = Player.State.NORMAL


func _bottom(column: float) -> int:
	var row := _level._layout.height - 1
	while row > 0 and _level._layout.cell(int(column), row - 1) == "#":
		row -= 1
	return row


## 直接把他放到某一段的地上，從走近開始。
func _put(stretch: int, x: float, row := -1) -> void:
	_haul.stretch = stretch
	_haul.coat_on = _haul.coat_on and stretch < 2
	_haul.porter.visible = true
	_haul._exit = _haul._part()["exits"][0]
	_haul._move = "grab"
	_haul._tries = 0
	_haul._lost = 0.0
	_haul._safe = 0.0
	_haul._place(x, row if row > 0 else _bottom(x / TILE))
	_haul._land()


func _block(id: String) -> HaulBlock:
	for block in _haul._blocks:
		if block.id == id:
			return block
	check(false, "%s is in the alley" % id)
	return null


## 路線是從地圖算的：每個出口都站得住，矮洞、濕床單、貨架縫把他的路切斷。
func _test_where_he_can_walk() -> void:
	await _open()
	for i in 3:
		_haul.stretch = i
		for place: Dictionary in _haul._part()["exits"]:
			check(not _haul._spread(int(place["x"]), int(place["row"])).is_empty(), "stretch %d: he fits where he comes out (%d, %d)" % [i + 1, place["x"], place["row"]])
	_haul.stretch = 0
	var first := _haul._spread(12, 18)
	check(first.has(19) and not first.has(20) and not first.has(22), "a hole two tiles high stops him")
	check(not _haul._spread(34, 13).has(24), "wet sheets stop him")
	var by_door := _haul._spread(33, 18)
	check(by_door.has(35) and not by_door.has(36) and not by_door.has(38), "the locker standing in the alley stops him")
	_haul.stretch = 1
	check(not _haul._spread(95, 24).has(101), "the gap between the shelves stops him")
	var upstairs := _haul._spread(68, 18)
	check(upstairs.has(77) and not upstairs.has(80), "the bolted door stops him")
	_block("alley_bolt").restore()
	check(_haul._spread(68, 18).has(80), "once it is open it is open for him too")
	_haul.stretch = 2
	check(_haul._spread(134, 32).has(160), "he can follow her down the last steps")
	_haul._place(110.0 * 16.0, 27)
	var ramp: float = _level._layout.slope_height(110.0 * 16.0, 27.0 * 16.0)
	for side in [-1.0, 1.0]:
		var beside: Vector2 = _haul._beside(side * HaulEncounter.SET_DOWN_X)
		check(is_equal_approx(beside.y, _level._layout.slope_height(beside.x, beside.y)), "she is set down on the ramp, not inside it (%.1f)" % beside.y)
	check(is_finite(ramp) and is_equal_approx(_haul.porter.actor.position.y, ramp), "on the ramp he stands on its surface, not on the cells below it (%.1f, %.1f)" % [_haul.porter.actor.position.y, ramp])
	await end_level(_level)


## 蹲著鑽得過兩格高的洞；在洞裡放開鍵不會站起來，出去才站直。
func _test_through_the_hole() -> void:
	await _open(18.5)
	var player := _level.player
	player.set_physics_process(true)
	Input.action_press(&"move_right")
	await physics_frames(50)
	check(player.global_position.x < 20.0 * TILE, "standing up she does not fit")
	Input.action_press(&"move_down")
	await physics_frames(20)
	check(player.global_position.x > 20.2 * TILE, "crouching she goes in")
	Input.action_release(&"move_down")
	await physics_frames(5)
	check(player.is_crouching, "under the wall she stays down")
	await physics_frames(60)
	Input.action_release(&"move_right")
	check(player.global_position.x > 22.0 * TILE and not player.is_crouching, "and stands up on the other side")
	await end_level(_level)


## 樓上的格柵：停著或邊走邊按「下＋跳」都掉得下去，不會變成往上跳（以前走動中讀不到腳下是薄平台）。
func _test_down_the_hatch() -> void:
	await _open(74.6)
	var player := _level.player
	for walks: bool in [false, true]:
		_stand(74.6, 18)
		player.set_physics_process(true)
		await physics_frames(20)
		if walks:
			Input.action_press(&"move_right")
			await physics_frames(4)
		Input.action_press(&"move_down")
		Input.action_press(&"jump")
		await physics_frames(3)
		for action: StringName in [&"jump", &"move_down", &"move_right"]:
			Input.action_release(action)
		var highest := player.global_position.y
		for i in 40:
			await physics_frames(1)
			highest = minf(highest, player.global_position.y)
		check(player.global_position.y > 23.0 * TILE and highest > 17.9 * TILE, "down and jump goes through the grate (walking: %s, at row %.1f)" % [walks, player.global_position.y / TILE])
	_stand(74.6, 18)
	player.global_position.y -= 0.076   # 跑上來時腳底停在這個高度，引擎當下沒有碰撞紀錄
	player.velocity = Vector2(96.0, 0.0)
	player.move_and_slide()
	check(player.get_slide_collision_count() == 0 and player._is_standing_on_platform(), "the grate is felt even on a step that leaves no collision record")
	await end_level(_level)


## 光先到牆上，人至少一秒半之後才看得到。
func _test_light_first() -> void:
	await _open(14.0)
	_haul._rest = 0.0
	check(await _until([HaulEncounter.Phase.GLOW], 2.0), "his light comes first")
	var steps := 0
	while _haul.phase == HaulEncounter.Phase.GLOW and steps < 300:
		await physics_frames(1)
		steps += 1
		if steps == 80:
			check(_haul._door_light.energy > 0.5 and _haul.porter.shown == 0.0, "the wall is lit while he is still out of sight")
	check(steps >= 90, "the light is there %.1f s before he is" % (steps / 60.0))
	await end_level(_level)


func _test_things_in_his_way() -> void:
	await _open(26.0)
	_put(0, 34.0 * TILE, 18)
	var poles := _block("alley_poles")
	check(poles.try_use(Vector2(27.5 * TILE, 18 * TILE)) and not poles.try_use(Vector2(27.5 * TILE, 18 * TILE)), "the poles go over once")
	_level.player.teleport_to(Vector2(25.0 * TILE, 18 * TILE))
	check(not _haul._on_his_floor(), "he cannot get past them")
	check(await _until([HaulEncounter.Phase.LEAVE], 4.0), "so he goes round")
	await _until([HaulEncounter.Phase.AWAY], 2.0)
	var away := 0
	while _haul.phase in [HaulEncounter.Phase.AWAY, HaulEncounter.Phase.GLOW] and away < 700:
		await physics_frames(1)
		away += 1
	check(away >= 360 and away <= 510, "which takes him six to eight seconds (%.1f)" % (away / 60.0))
	check(poles.tile() == "", "by then the way is clear again")
	var gate := _block("alley_gate")
	var steps := 0
	while not gate.used and steps < 300:
		gate.lift(Vector2(49.5 * TILE, 18 * TILE), 1.0 / 60.0)
		await physics_frames(1)
		steps += 1
	check(steps >= 80 and steps <= 100 and gate._body.collision_layer == 0, "the stuck shutter takes a second and a half to lift (%.1f)" % (steps / 60.0))
	await end_level(_level)


## 被抓一次：放回這一段的入口，捲門還開著，之後 15 秒他抓不到人。
func _test_left_alone() -> void:
	await _open(40.0)
	_block("alley_ladder").restore()
	_put(0, 44.0 * TILE, 18)
	check(await _until([HaulEncounter.Phase.ACT], 12.0), "he has carried her off and set her down")
	check(absf(_level.player.global_position.x - _haul._px(9.0)) < 40.0, "at the mouth of this stretch, not further back")
	check(_block("alley_ladder").tile() == "=", "the ladder she lowered is still down")
	while _haul._safe <= 0.0:
		await physics_frames(1)
	var free := 0
	while _haul.phase != HaulEncounter.Phase.CARRY and free < 1500:
		_level.player.state = Player.State.NORMAL
		await physics_frames(1)
		free += 1
	check(free >= 900, "she is left alone for fifteen seconds (%.1f)" % (free / 60.0))
	await end_level(_level)


func _until(phases: Array, seconds := 8.0) -> bool:
	for i in int(seconds * 60.0):
		if _haul.phase in phases:
			return true
		await physics_frames(1)
	return false


func _test_arms() -> void:
	await _open(24.0)
	var health := _level.player.health.current
	var credits := Progression.credits
	_put(0, 30.0 * TILE)
	check(await _until([HaulEncounter.Phase.TELL]), "he opens his arms before grabbing")
	check(await _until([HaulEncounter.Phase.CARRY]), "standing still in front of him ends on his shoulder")
	await physics_frames(3)
	var body: HumanoidAnimator = _level.player._visual.rig.animator
	var head: float = body._global_angle[&"head"]
	var hair: float = body._spring_angle[&"hair_1"]
	check(head > 2.3, "she already hangs down his back when she lands on his shoulder: %.2f" % head)
	await physics_frames(17)
	check(absf(float(body._spring_angle[&"hair_1"]) - hair) < 0.5, "her hair starts out hanging instead of dropping: %.2f -> %.2f" % [hair, body._spring_angle[&"hair_1"]])
	check(_level.player.global_position.distance_to(_haul._seat()) < 6.0, "she rides on his shoulder")
	check(await _until([HaulEncounter.Phase.ACT], 12.0), "he sets her down")
	check(absf(_level.player.global_position.y - _haul._ground()) < 2.0, "her feet are on the ground after being set down")
	check(await _until([HaulEncounter.Phase.LEAVE]), "he walks off after the small thing he does for her")
	check(_level.player.health.current == health and Progression.credits == credits, "being carried costs neither health nor money")
	check(_level.player.shouldered == 0 and _level.player.z_index == WorldLayers.PLAYER_Z, "she is herself again")
	# 在頭上那條路，他抱不到
	_put(0, 34.0 * TILE, 18)
	_level.player.global_position = Vector2(30.5 * TILE, 12 * TILE)
	check(not await _until([HaulEncounter.Phase.CARRY], 3.0), "he cannot reach her on the walkway")
	await end_level(_level)


func _test_rope_and_free() -> void:
	await _open(66.0)
	_level.player.set_physics_process(true)   # 站在地上才套得到
	await physics_frames(10)
	_haul.stretch = 1
	_haul.porter.visible = true
	_haul._move = "rope"
	_haul._exit = _haul._part()["exits"][0]
	_haul._place(74.0 * TILE, 24)
	_haul._land()
	check(_haul.phase == HaulEncounter.Phase.SWING, "the rope is swung overhead first")
	check(await _until([HaulEncounter.Phase.CARRY]), "the loop pulls her in")
	Input.action_press(&"interact")
	check(await _until([HaulEncounter.Phase.MISS], 3.0), "holding the key gets her loose")
	Input.action_release(&"interact")
	check(_haul.carried == 0 and _level.player.shouldered == 0, "getting loose does not count as being carried off")
	check(_haul._safe > HaulEncounter.SAFE_SECONDS - 1.0, "and he leaves her alone for a while after that too")
	await end_level(_level)


func _test_crate_turns_him() -> void:
	await _open(94.5)
	var crate: SuspendedLoad
	for node: Node in _level.get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		if absf((node as SuspendedLoad).global_position.x - 92.5 * TILE) < 24.0:
			crate = node as SuspendedLoad
	check(crate != null, "a crate hangs from the hoist over the yard")
	_put(1, 95.5 * TILE)
	check(await _until([HaulEncounter.Phase.CARRY]), "he has her")
	if crate != null:
		crate._on_released(DamageInfo.new())
		await _until([HaulEncounter.Phase.LOWER], 12.0)
		check(_level.player.being_lowered, "her legs hang while he lowers her")
		await _until([HaulEncounter.Phase.LEAVE, HaulEncounter.Phase.ACT, HaulEncounter.Phase.AWAY], 4.0)
		check(not _level.player.being_lowered, "and she stands again once her feet are down")
		check(_haul._x() > 93.0 * TILE and _haul.carried == 0, "with the way back blocked he carries her forward instead")
	await end_level(_level)


func _test_parts() -> void:
	await _open(14.0)
	_put(0, 34.0 * TILE)
	_haul.porter._canopy_box.health.kill(DamageInfo.new())
	_haul.porter._lantern_box.health.kill(DamageInfo.new())
	await physics_frames(2)
	check(not _haul.porter.umbrella_whole and not _haul.porter.lantern_whole, "the umbrella and the lantern can be broken")
	check(not _haul.porter._umbrella.visible or _haul.porter._umbrella.state == &"broken", "a broken umbrella does not come back folded")
	await end_level(_level)


func _test_three_times() -> void:
	await _open(20.0)
	check(not _haul._coat_prop.visible, "the coat is not on the steps before he takes it off")
	var acts: Array[int] = []
	for i in 3:
		var at := [24.0, 66.0, 116.0][i] as float
		_stand(at)
		_put(i, (at + 5.0) * TILE)
		check(await _until([HaulEncounter.Phase.ACT], 15.0), "time %d: he sets her down" % (i + 1))
		acts.append(_haul._act)
		_level.player.set_physics_process(false)
		if i < 2:
			await _until([HaulEncounter.Phase.AWAY])
	check(str(acts) == "[0, 1, 2]", "he does a different thing each time")
	check(absf(_level.player.global_position.x - _haul._px(float(_haul._spec["door"]))) < 48.0, "the third time ends at the basement door")
	check(await _until([HaulEncounter.Phase.GONE], 9.0), "then he leaves")
	check(GameState.has_flag(&"ch5_haul_set_down_at_door") and _haul._coat_prop.visible and _haul._coat.visible, "the coat can be read and the story knows he brought her there")
	await end_level(_level)


## 門就在旁邊時一路走過去，畫面不變黑。
func _test_near_the_door() -> void:
	await _open(150.0)
	_haul.carried = 2
	_haul._smoke_left = 60.0
	_put(2, 154.0 * TILE)
	var dark := 0.0
	var stood := 0
	for i in 600:
		if _haul.phase == HaulEncounter.Phase.ACT:
			break
		var before := _haul._x()
		await physics_frames(1)
		dark = maxf(dark, _haul._curtain.color.a)
		stood += int(_haul.phase in [HaulEncounter.Phase.CARRY, HaulEncounter.Phase.FADE] and is_equal_approx(before, _haul._x()))
	check(_haul.phase == HaulEncounter.Phase.ACT and dark == 0.0, "he carries her the last few steps without the screen going dark (%.2f)" % dark)
	check(_haul._smoke_left <= 0.0, "no more smoke once she is on his shoulder")
	check(stood < 6, "he never stands still with her on his shoulder (%d steps)" % stood)
	await physics_frames(80)
	check(absf(_haul._dropped.position.x - _level.player.global_position.x) < 6.0, "the key ends at her feet")
	await end_level(_level)


func _test_resume() -> void:
	await _open(20.0)
	_haul.stretch = 1
	_haul.carried = 2
	_haul.whistle = false
	_block("alley_bolt").restore()
	_haul.porter.break_umbrella(true)
	var saved: Dictionary = _haul.capture_state()
	await end_level(_level)
	await _open(66.0)
	_haul.restore_state(saved)
	check(_haul.stretch == 1 and _haul.carried == 2 and not _haul.whistle and not _haul.porter.umbrella_whole and _haul.porter.lantern_whole and _block("alley_bolt").used and not _block("store_gate").used, "a reload keeps what already happened")
	_haul.restore_state({"done": true})
	check(_haul.phase == HaulEncounter.Phase.GONE and _haul._coat_prop.visible, "after it is over only the coat is left")
	await end_level(_level)


func _test_running_past() -> void:
	await _open(159.0)
	check(await _until([HaulEncounter.Phase.FAREWELL], 2.0), "reaching the door is enough")
	var door: Portal = _level._portals[&"stair_basement"]
	var opened := false
	var last_seen := INF
	for i in 9 * 60:
		await physics_frames(1)
		opened = opened or door.is_door_open()
		if _haul.phase == HaulEncounter.Phase.GONE:
			break
		if _haul.porter.shown > 0.05:
			last_seen = _haul._x()
	check(_haul.phase == HaulEncounter.Phase.GONE, "he lays the coat down and leaves")
	check(opened and not door.is_door_open() and absf(last_seen - door.global_position.x) < 6.0, "through the iron door, which shuts behind him (last seen %.0f px away)" % absf(last_seen - door.global_position.x))
	check(not GameState.has_flag(&"ch5_haul_set_down_at_door") and _haul._coat_prop.visible, "she got there on her own")
	await end_level(_level)
	GameState.set_flag(&"ch5_bian_coat_identified")
	_level = await spawn_level(load(ALLEY) as LevelData)
	_haul = _level.get_node_or_null(^"Haul") as HaulEncounter
	check(_haul != null and _haul.porter == null, "once the coat has been read he does not come back")
	await end_level(_level)


## 換段的兩段演出：她站著看、不受傷、演完他不在旁邊、第一招預兆慢一倍；跳過的結果一樣。
func _test_acts_between() -> void:
	EnemyEntrance.enabled = true
	for skipped: bool in [false, true]:
		await _open(49.0)
		_block("alley_gate").restore()
		_put(0, 47.0 * TILE, 18)
		_level.player.set_physics_process(true)
		_level.player.teleport_to(Vector2(52.6, 18.0) * TILE)
		check(await _until([HaulEncounter.Phase.WATCH], 2.0) and _level.player.is_watching(), "past the shutter he stops chasing, and she watches")
		var seconds := await _watch_act(skipped)
		check(seconds < 0.2 if skipped else seconds > 6.0 and seconds < 9.0, "the first act takes %.1f s (skipped: %s)" % [seconds, skipped])
		check(_haul.stretch == 1 and _haul.porter.shown == 0.0 and _haul.coat_on and not _level.player.is_watching(), "he is gone and she can move")
		check(await _until([HaulEncounter.Phase.SWING], 3.0) and _haul._slow > 1.0, "he comes out where the light was and swings the rope slowly")
		_haul._vanish()
		_haul._set_phase(HaulEncounter.Phase.AWAY)
		_haul._rest = 9.0
		_level.player.teleport_to(Vector2(106.6, 24.0) * TILE)
		check(await _until([HaulEncounter.Phase.WATCH], 2.0), "the last stretch starts with the second act")
		seconds = await _watch_act(skipped)
		check(seconds < 0.2 if skipped else seconds > 6.0 and seconds < 9.0, "the second act takes %.1f s (skipped: %s)" % [seconds, skipped])
		check(not _haul.coat_on and not _haul._rail_coat.visible and _haul.porter.actor.rig.skin_id == "bian_uncoated", "his coat is off, and he has taken it from the rail with him")
		check(Lamp.cut_farthest(0.0, 110.0 * TILE, 144.0 * TILE) == null, "the lamps on the way down are out")
		check(_haul._booked.is_empty() or str(_haul._booked["move"]) == "smoke", "smoke comes next")
		await end_level(_level)
	EnemyEntrance.enabled = false


func _watch_act(skipped: bool) -> float:
	var health := _level.player.health.current
	var steps := 0
	while _haul.phase == HaulEncounter.Phase.WATCH and steps < 900:
		if skipped and steps == 5:
			var cancel := InputEventAction.new()
			cancel.action = &"ui_cancel"
			cancel.pressed = true
			(_haul.get_node(^"Act") as HaulAct)._input(cancel)
		_level.player.health.take_damage(DamageInfo.create(1, Combat.Team.ENEMY, &"test_act"))
		await physics_frames(1)
		steps += 1
	check(_level.player.health.current == health, "nothing hurts her while she watches")
	return steps / 60.0


## 哨子叫來的兩個人（主線看片退回過：站在牆上動也不動）：從門裡走出來、手會動、走回門裡。
func _test_helpers_come_out() -> void:
	await _open(120.0)
	_stand(120.0, 28)
	_haul._helpers_due = true
	await physics_frames(30)
	check(_haul._helpers.is_empty(), "nobody comes out while she cannot see the door")
	_stand(147.0, 31)
	await physics_frames(3)
	check(_haul._helpers.size() == 2 and _haul._helpers.all(func(body: HaulPorter) -> bool: return not body.visible or absf(body.actor.position.x - _haul._helper_door.position.x) < 8.0), "both start in the doorway")
	var farthest := 0.0
	var stances := {}
	var jump := 0.0
	for i in 60 * 12:
		var before := _haul._helpers.map(func(body: HaulPorter) -> float: return body.actor.position.x)
		if i == 150:
			_stand(148.4, 36)
		await physics_frames(1)
		for k in 2:
			var body := _haul._helpers[k]
			jump = maxf(jump, absf(body.actor.position.x - float(before[k])))
			farthest = maxf(farthest, absf(body.actor.position.x - _haul._helper_door.position.x))
			stances[body.stance] = true
		if _haul._helpers_time < 0.0:
			break
	check(farthest > 60.0 and jump < 3.0 and stances.size() == 3, "they walk to their places and keep moving their arms (%.0f px, %.1f a step, %s)" % [farthest, jump, stances.keys()])
	check(_haul._helpers_time < 0.0 and _haul._helpers.all(func(body: HaulPorter) -> bool: return not body.visible) and _haul._helper_door.goal == 0.0, "they go back in and the door shuts")
	await end_level(_level)


## 坡上的推車滑下去：貼著坡、到底才擋人。
func _test_cart_slides() -> void:
	await _open(107.0)
	var cart := _block("stair_cart")
	check(cart.try_use(cart.position), "the cart can be pushed off")
	var off := 0.0
	var steps := 0
	while cart.is_sliding() and steps < 200:
		var at := cart.cart_at()
		if at.x < 113.5 * TILE:
			off = maxf(off, absf(at.y - _level._layout.slope_height(at.x, at.y)))
		if steps == 20:
			check(cart.tile() == "", "it does not block the way before it is there")
		await physics_frames(1)
		steps += 1
	check(steps > 40 and steps < 80 and off < 2.0, "it rolls down the slope in %.1f s and stays on it (%.1f px off)" % [steps / 60.0, off])
	check(cart.tile() == "#" and is_zero_approx(cart.cart_turn()), "at the bottom it stands level and blocks him")
	await end_level(_level)
