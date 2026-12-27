class_name HaulSuite
extends TestSuite
## 後巷被老鬼追（NE-559）：沒有一招會傷人，也沒有東西傷得了他；抱得到、跳得過、掙得脫；矮洞、拉下的捲門、推倒的架子他過不去；
## 光比人先到；抓到之後從那一段的開頭重來、東西復原；抓滿次數由他送到門口；讀檔接著跑；外套最後才出現。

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
	await _test_light_first()
	await _test_things_in_his_way()
	await _test_left_alone()
	await _test_arms()
	await _test_rope_and_free()
	await _test_nothing_hurts_him()
	await _test_shutter()
	await _test_wet_slope()
	await _test_three_times()
	await _test_near_the_door()
	await _test_resume()
	await _test_running_past()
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
	check(porter.setup(str(HaulEncounter.read((load(ALLEY) as LevelData).haul)["rig"])), "his look loads")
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
	var hood := Vector2(87.5, 20.5) * TILE
	var slab := Vector2(87.5, 16.5) * TILE
	var dark: Array[bool] = [false, false]
	for node in _level.find_children("*", "LightOccluder2D", true, false):
		var outline := (node as LightOccluder2D).occluder.polygon
		dark[0] = dark[0] or Geometry2D.is_point_in_polygon(hood, outline)
		dark[1] = dark[1] or Geometry2D.is_point_in_polygon(slab, outline)
	check(_level._layout.cell(87, 20) == "#" and not dark[0] and dark[1], "the hood stops people but not light, and the floor above it still stops both")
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


## 路線是從地圖算的：每個出口都站得住；矮的東西飄得過去，兩格高的洞和沒抬起來的捲門把他的路切斷。
func _test_where_he_can_walk() -> void:
	await _open()
	for i in (_haul._spec["stretches"] as Array).size():
		_haul.stretch = i
		for place: Dictionary in _haul._part()["exits"]:
			check(not _haul._spread(int(place["x"]), int(place["row"])).is_empty(), "part %d: he fits where he comes out (%s, %d)" % [i + 1, place["x"], place["row"]])
		check(_haul._reaches(_haul._goal()) or not _haul._spread(int(_haul._part()["entry"][0]), int(_haul._part()["entry"][1])).is_empty(), "part %d: he fits where he sets her down" % (i + 1))
	var alley := _haul._spread(14, 18)
	check(alley.get(21) == 15 and alley.get(44) == 20 and alley.has(55), "he goes over the dumpster and the ditch")
	check(not alley.has(57), "the shutter stops him")
	check(not _haul._spread(82, 24).has(87), "a hole two tiles high stops him")
	_haul.stretch = 5
	_haul._place(220.0 * TILE, 25)
	var ramp: float = _level._layout.slope_height(220.0 * TILE, 25.0 * TILE)
	for side in [-1.0, 1.0]:
		var beside: Vector2 = _haul._beside(side * HaulEncounter.SET_DOWN_X)
		check(is_equal_approx(beside.y, _level._layout.slope_height(beside.x, beside.y)), "she is set down on the ramp, not inside it (%.1f)" % beside.y)
	check(is_finite(ramp) and is_equal_approx(_haul.porter.actor.position.y, ramp), "on the ramp he stands on its surface, not on the cells below it (%.1f, %.1f)" % [_haul.porter.actor.position.y, ramp])
	# 飄過垃圾子車：身體不會切進車身。
	_haul.stretch = 0
	_haul._place(16.0 * TILE, 18)
	_haul.porter.take(&"over", 0.0)
	var sunk := 0.0
	var floated := false
	for i in 200:
		_haul._walk(30.0 * TILE, HaulEncounter.CHASE_SPEED, 1.0 / 60.0)
		sunk = maxf(sunk, _haul.porter.actor.position.y - _haul._ground())
		floated = floated or _haul.porter.stance == &"float"
	check(sunk < 1.0 and floated and _haul.porter.stance == &"over", "he floats over the dumpster under the umbrella and walks on (%.1f px into it)" % sunk)
	await end_level(_level)


## 蹲著鑽得過兩格高的洞；在洞裡放開鍵不會站起來，出去才站直。
func _test_through_the_hole() -> void:
	await _open(84.5)
	var player := _level.player
	player.set_physics_process(true)
	Input.action_press(&"move_right")
	await physics_frames(50)
	check(player.global_position.x < 86.0 * TILE, "standing up she does not fit")
	Input.action_press(&"move_down")
	await physics_frames(20)
	check(player.global_position.x > 86.2 * TILE, "crouching she goes in")
	Input.action_release(&"move_down")
	await physics_frames(5)
	check(player.is_crouching, "under the wall she stays down")
	await physics_frames(100)
	Input.action_release(&"move_right")
	check(player.global_position.x > 90.0 * TILE and not player.is_crouching, "and stands up on the other side")
	await end_level(_level)


## 光先到牆上，人至少一秒之後才看得到。
func _test_light_first() -> void:
	await _open(14.0)
	_haul._rest = 0.0
	check(await _until([HaulEncounter.Phase.GLOW], 2.0), "his light comes first")
	var steps := 0
	while _haul.phase == HaulEncounter.Phase.GLOW and steps < 300:
		await physics_frames(1)
		steps += 1
		if steps == 55:
			check(_haul._door_light.energy > 0.5 and _haul.porter.shown == 0.0, "the wall is lit while he is still out of sight")
	check(steps >= 60, "the light is there %.1f s before he is" % (steps / 60.0))
	await end_level(_level)


func _test_things_in_his_way() -> void:
	await _open(26.0)
	_put(0, 34.0 * TILE, 18)
	var poles := _block("alley_poles")
	check(poles.try_use(poles.position) and not poles.try_use(poles.position), "the poles go over once")
	_level.player.teleport_to(Vector2(26.0 * TILE, 18 * TILE))
	check(not _haul._on_his_floor(), "he cannot get past them")
	check(await _until([HaulEncounter.Phase.LEAVE], 4.0), "so he goes round")
	await _until([HaulEncounter.Phase.AWAY], 2.0)
	for i in 300:
		await physics_frames(1)
		if poles.tile() == "":
			break
	check(poles.tile() == "" and poles.moved > 0.0, "after a while they lie flat and the way is clear again")
	await end_level(_level)


## 被抓一次：放回這一段的開頭，動過的東西復原，之後幾秒他抓不到人。
func _test_left_alone() -> void:
	await _open(47.4)
	var poles := _block("alley_poles")
	poles.try_use(poles.position)
	var gate := _block("alley_shutter")
	gate._raised = true
	_put(0, 51.0 * TILE, 18)
	check(await _until([HaulEncounter.Phase.ACT], 12.0), "he has carried her off and set her down")
	check(absf(_level.player.global_position.x - _haul._px(9.0)) < 40.0, "at the mouth of this part, not further back")
	check(gate.tile() == "#" and poles.moved == 0.0 and poles.in_reach() == poles._near(_level.player.global_position), "the shutter is down and the poles stand again")
	while _haul._safe <= 0.0:
		await physics_frames(1)
	var free := 0
	while _haul.phase != HaulEncounter.Phase.CARRY and free < 1500:
		_level.player.state = Player.State.NORMAL
		await physics_frames(1)
		free += 1
	check(free >= int(HaulEncounter.SAFE_SECONDS * 60.0), "she is left alone for %.0f seconds (%.1f)" % [HaulEncounter.SAFE_SECONDS, free / 60.0])
	await end_level(_level)


## 捲門：按住抬到蹲得過去；人在門下不會掉下來；過去之後拉得下來，他就過不去；沒拉的話他自己頂上去。
func _test_shutter() -> void:
	await _open(54.6)
	var player := _level.player
	var gate := _block("alley_shutter")
	player.set_physics_process(true)
	_haul._safe = 60.0
	check(gate.area.size.y >= 90.0 and _level._layout.cell(57, 11) == "#" and _level._layout.cell(57, 18) == "#", "the shutter fills the doorway from the ground to the lintel, taller than she is")
	Input.action_press(&"move_right")
	await physics_frames(40)
	check(player.global_position.x < 57.5 * TILE, "it is shut")
	Input.action_release(&"move_right")
	Input.action_press(&"interact")
	var steps := 0
	while gate.tile() == "#" and steps < 200:
		await physics_frames(1)
		steps += 1
	await physics_frames(20)
	Input.action_release(&"interact")
	check(steps >= 55 and steps <= 80 and gate.gap == HaulBlock.HALF_OPEN, "holding the key for a second lifts it half way (%.1f s, %.0f px)" % [steps / 60.0, gate.gap])
	Input.action_press(&"move_right")
	await physics_frames(20)
	check(player.global_position.x < 57.5 * TILE, "standing up she does not fit")
	Input.action_press(&"move_down")
	for i in 60:
		await physics_frames(1)
		if absf(player.global_position.x - gate.area.get_center().x) < 3.0:
			break
	check(not gate.try_use(player.global_position), "it cannot be pulled down on her own head")
	await physics_frames(50)
	Input.action_release(&"move_down")
	Input.action_release(&"move_right")
	await physics_frames(12)
	check(player.global_position.x > 59.0 * TILE and not player.is_crouching, "crouching she gets through")
	_haul.stretch = 1
	check(_haul._spread(50, 18).has(60), "left open, he comes through after her")
	_haul.porter.visible = true
	_haul._place(gate.area.get_center().x, 18)
	await physics_frames(30)
	check(gate.gap == HaulBlock.WAY_UP, "pushing it up as he goes")
	_haul.porter.visible = false
	player.teleport_to(Vector2(60.0, 18.0) * TILE)
	await physics_frames(2)
	check(gate.try_use(player.global_position) and not _haul._spread(50, 18).has(60), "pulled down, it stops him")
	await physics_frames(30)
	check(gate.gap == 0.0, "and it is all the way down")
	await end_level(_level)


## 濕的斜坡：不按鍵也會往下滑，跳得過中間的溝，到平地停下來。
func _test_wet_slope() -> void:
	await _open(215.0)
	var player := _level.player
	_haul._safe = 60.0
	player.teleport_to(Vector2(215.0 * TILE, _level._layout.slope_height(215.0 * TILE, 22.0 * TILE) - 2.0))
	player.set_physics_process(true)
	await physics_frames(40)
	check(player.is_sliding and player.is_crouching and player.velocity.x > 200.0, "the slope carries her down (%.0f px a second)" % player.velocity.x)
	Input.action_press(&"move_left")
	await physics_frames(20)
	check(player.velocity.x > 150.0, "she can slow down but not stop (%.0f)" % player.velocity.x)
	Input.action_release(&"move_left")
	player.teleport_to(Vector2(267.0, 40.0) * TILE + Vector2(0.0, -2.0))
	await physics_frames(40)
	check(not player.is_sliding and absf(player.velocity.x) < 1.0, "on the flat she stands still")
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
	await _open(118.0)
	_level.player.set_physics_process(true)   # 站在地上才套得到
	await physics_frames(10)
	_haul.stretch = 2
	_haul.porter.visible = true
	_haul._move = "rope"
	_haul._exit = _haul._part()["exits"][1]
	_haul._place(126.0 * TILE, 24)
	_haul._land()
	check(_haul.phase == HaulEncounter.Phase.SWING, "the rope is swung overhead first")
	check(await _until([HaulEncounter.Phase.CARRY]), "the loop pulls her in")
	Input.action_press(&"interact")
	check(await _until([HaulEncounter.Phase.MISS], 3.0), "holding the key gets her loose")
	Input.action_release(&"interact")
	check(_haul.carried == 0 and _level.player.shouldered == 0, "getting loose does not count as being carried off")
	check(_haul._safe > HaulEncounter.SAFE_SECONDS - 1.0, "and he leaves her alone for a while after that too")
	await end_level(_level)


## 打不傷：子彈打在傘面上，他照樣走；刀砍過來他側身讓開，推她一把。
func _test_nothing_hurts_him() -> void:
	await _open(34.0)
	_haul._safe = 60.0
	_put(0, 42.0 * TILE, 18)
	_haul._safe = 60.0
	var porter := _haul.porter
	await physics_frames(10)
	var shot := DamageInfo.create(40, Combat.Team.PLAYER, &"test_shot")
	shot.is_projectile = true
	shot.origin = porter.actor.position   # 真的子彈記的是打中的位置，不是開槍的人站哪裡
	check(porter._body_box.receive(shot) == Hurtbox.Result.BLOCKED and porter.stance == &"shield", "a bullet meets the umbrella")
	check(porter._umbrella._shake == 1.0, "and the cloth shakes")
	var at := _haul._x()
	await physics_frames(12)
	check(_haul.phase == HaulEncounter.Phase.STALK and _haul._x() < at - 5.0, "he keeps walking (%.0f px)" % (at - _haul._x()))
	await physics_frames(50)
	check(porter.stance == &"over", "then the umbrella goes back over his head")
	_haul._place(_level.player.global_position.x + 40.0, 18)
	await physics_frames(2)
	check(porter._body_box.receive(shot) == Hurtbox.Result.IGNORED and porter.stance == &"hook", "a muzzle against him: no room for the umbrella, he steps aside")
	check(await _until([HaulEncounter.Phase.STALK], 1.5), "and comes on")
	_haul._place(_level.player.global_position.x + 40.0, 18)
	var cut := DamageInfo.create(40, Combat.Team.PLAYER, &"test_blade")
	cut.origin = _level.player.global_position
	at = _haul._x()
	check(porter._body_box.receive(cut) == Hurtbox.Result.IGNORED and _haul.phase == HaulEncounter.Phase.SLIP, "a blade goes past him")
	await physics_frames(14)
	check(_haul._x() > at + 10.0 and _level.player.velocity.x < -50.0 and _level.player.state == Player.State.STAGGERED, "he has stepped aside and pushed her away (%.0f px, %.0f)" % [_haul._x() - at, _level.player.velocity.x])
	check(await _until([HaulEncounter.Phase.STALK], 1.5) and porter.visible and porter.shown == 1.0, "and he comes on as before")
	await end_level(_level)


func _test_three_times() -> void:
	await _open(20.0)
	check(not _haul._coat_prop.visible, "the coat is not on the crate before he lays it there")
	var acts: Array[int] = []
	var most := int(_haul._spec["catches"])
	for i in most:
		var part: int = [0, 1, 2, 6, 0][i]
		var at: float = [34.0, 80.0, 118.0, 270.0, 40.0][i]
		_stand(at)
		_put(part, (at + 5.0) * TILE)
		check(await _until([HaulEncounter.Phase.ACT], 15.0), "time %d: he sets her down" % (i + 1))
		acts.append(_haul._act)
		_level.player.set_physics_process(false)
		if i < most - 1:
			check(absf(_level.player.global_position.x - _haul._px(float(_haul._part()["entry"][0]))) < 60.0, "time %d: where that part begins" % (i + 1))
			await _until([HaulEncounter.Phase.AWAY])
	check(str(acts) == "[0, 1, 0, 1, 2]", "he does some small thing for her each time (%s)" % [acts])
	check(absf(_level.player.global_position.x - _haul._px(float(_haul._spec["door"]))) < 60.0, "the last time ends at the basement door")
	check(await _until([HaulEncounter.Phase.GONE], 9.0), "then he leaves")
	check(GameState.has_flag(&"ch5_haul_set_down_at_door") and _haul._coat_prop.visible and _haul._coat.visible, "the coat can be read and the story knows he brought her there")
	await end_level(_level)


## 門就在旁邊時一路走過去，畫面不變黑。
func _test_near_the_door() -> void:
	await _open(287.4)
	_block("cellar_shutter")._raised = true
	_haul.carried = int(_haul._spec["catches"]) - 1
	_haul._smoke_left = 60.0
	_level.player.global_position.x = 286.4 * TILE
	_put(6, 289.5 * TILE)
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
	_haul.carried = 2
	_haul.whistle = false
	var saved: Dictionary = _haul.capture_state()
	await end_level(_level)
	await _open(118.0)
	_haul.restore_state(saved)
	await physics_frames(2)
	check(_haul.stretch == 2 and _haul.carried == 2 and not _haul.whistle, "a reload keeps what already happened and goes on where she stands")
	_haul.restore_state({"done": true})
	check(_haul.phase == HaulEncounter.Phase.GONE and _haul._coat_prop.visible, "after it is over only the coat is left")
	await end_level(_level)


func _test_running_past() -> void:
	await _open(288.5)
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


## 哨子叫來的兩個人（主線看片退回過：站在牆上動也不動）：從門裡走出來、手會動、走回門裡。
func _test_helpers_come_out() -> void:
	await _open(262.0)
	_stand(262.0)
	_haul._helpers_due = true
	await physics_frames(30)
	check(_haul._helpers.is_empty(), "nobody comes out while she cannot see the door")
	_stand(268.5, 40)
	await physics_frames(3)
	check(_haul._helpers.size() == 2 and _haul._helpers.all(func(body: HaulPorter) -> bool: return not body.visible or absf(body.actor.position.x - _haul._helper_door.position.x) < 8.0), "both start in the doorway")
	var farthest := 0.0
	var stances := {}
	var jump := 0.0
	for i in 60 * 12:
		var before := _haul._helpers.map(func(body: HaulPorter) -> float: return body.actor.position.x)
		if i == 150:
			_stand(270.5, 40)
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
