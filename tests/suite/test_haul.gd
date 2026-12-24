class_name HaulSuite
extends TestSuite
## 老鬼的搬運戰（NE-559）：沒有一招會傷人；抱得到、跳得過、掙得脫；被扛走三次由他送到門口；讀檔接著走；外套最後才出現。

const ALLEY := "res://data/levels/ch5_basement_stair.tres"
const TILE := 16.0

var _haul: HaulEncounter
var _level: Level


func run() -> void:
	_test_data()
	await _test_holding()
	await _test_arms()
	await _test_rope_and_free()
	await _test_crate_turns_him()
	await _test_parts()
	await _test_three_times()
	await _test_near_the_door()
	await _test_resume()
	await _test_running_past()


func _test_data() -> void:
	var data := load(ALLEY) as LevelData
	var spec := HaulEncounter.read(data.haul)
	check(not spec.is_empty(), "the alley's data loads")
	check(HaulEncounter.skin(data.haul) == str(spec["rig"]), "the look is known before entering, so it can be loaded ahead")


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
		if porter._umbrella.visible:
			early = porter.actor.hand_contact_local(&"back").distance_to(HaulPorter.STANCES[&"over"]["back"])
			break
	check(porter._umbrella.visible and early < 9.0, "the umbrella opens when his hand is up, not while he kneels (%.1f px)" % early)
	porter.queue_free()


func _open(column := 14.0) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	_level = await spawn_level(load(ALLEY) as LevelData)
	_haul = _level.get_node_or_null(^"Haul") as HaulEncounter
	check(_haul != null and _haul.porter != null, "the porter is in the alley")
	_stand(column)
	await physics_frames(3)


func _stand(column: float) -> void:
	_level.player.set_physics_process(false)
	var row := _level._layout.height - 1
	while row > 0 and _level._layout.cell(int(column), row - 1) == "#":
		row -= 1
	_level.player.teleport_to(Vector2(column * TILE, row * TILE))
	_level.player.state = Player.State.NORMAL


## 直接把他放到某一段的地上，從走近開始。
func _put(stretch: int, x: float) -> void:
	_haul.stretch = stretch
	_haul.coat_on = _haul.coat_on and stretch < 2
	_haul.porter.visible = true
	_haul._move = "grab"
	_haul._tries = 0
	_haul._place(x)
	_haul._land()


func _until(phases: Array, seconds := 8.0) -> bool:
	for i in int(seconds * 60.0):
		if _haul.phase in phases:
			return true
		await physics_frames(1)
	return false


func _test_arms() -> void:
	await _open(20.0)
	var health := _level.player.health.current
	var credits := Progression.credits
	_put(0, 26.0 * TILE)
	check(await _until([HaulEncounter.Phase.TELL]), "he opens his arms before grabbing")
	check(await _until([HaulEncounter.Phase.CARRY]), "standing still in front of him ends on his shoulder")
	await physics_frames(20)
	check(_level.player.global_position.distance_to(_haul._seat()) < 6.0, "she rides on his shoulder")
	check(await _until([HaulEncounter.Phase.ACT], 12.0), "he sets her down")
	check(absf(_level.player.global_position.y - _haul._ground()) < 2.0, "her feet are on the ground after being set down")
	check(await _until([HaulEncounter.Phase.LEAVE]), "he walks off after the small thing he does for her")
	check(_level.player.health.current == health and Progression.credits == credits, "being carried costs neither health nor money")
	check(_level.player.shouldered == 0 and _level.player.z_index == WorldLayers.PLAYER_Z, "she is herself again")
	# 在頭上那條路，他抱不到
	_put(0, 22.0 * TILE)
	_level.player.global_position = Vector2(20.0 * TILE, _haul._ground() - 64.0)
	check(not await _until([HaulEncounter.Phase.CARRY], 5.0), "he cannot reach her on the walkway")
	await end_level(_level)


func _test_rope_and_free() -> void:
	await _open(66.0)
	_level.player.set_physics_process(true)   # 站在地上才套得到
	await physics_frames(10)
	_haul.stretch = 1
	_haul.porter.visible = true
	_haul._move = "rope"
	_haul._place(74.0 * TILE)
	_haul._land()
	check(_haul.phase == HaulEncounter.Phase.SWING, "the rope is swung overhead first")
	check(await _until([HaulEncounter.Phase.CARRY]), "the loop pulls her in")
	Input.action_press(&"interact")
	check(await _until([HaulEncounter.Phase.MISS], 3.0), "holding the key gets her loose")
	Input.action_release(&"interact")
	check(_haul.carried == 0 and _level.player.shouldered == 0, "getting loose does not count as being carried off")
	await end_level(_level)


func _test_crate_turns_him() -> void:
	await _open(33.0)
	var crate: SuspendedLoad
	for node: Node in _level.get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		if absf((node as SuspendedLoad).global_position.x - 29.5 * TILE) < 24.0:
			crate = node as SuspendedLoad
	check(crate != null, "a crate hangs in the first stretch")
	_put(0, 36.0 * TILE)
	check(await _until([HaulEncounter.Phase.CARRY]), "he has her")
	if crate != null:
		crate._on_released(DamageInfo.new())
		await _until([HaulEncounter.Phase.LOWER], 12.0)
		check(_haul._x() > 33.0 * TILE and _haul.carried == 0, "with the way back blocked he carries her forward instead")
	await end_level(_level)


func _test_parts() -> void:
	await _open(14.0)
	_put(0, 30.0 * TILE)
	_haul.porter._canopy_box.health.kill(DamageInfo.new())
	_haul.porter._lantern_box.health.kill(DamageInfo.new())
	await physics_frames(2)
	check(not _haul.porter.umbrella_whole and not _haul.porter.lantern_whole, "the umbrella and the lantern can be broken")
	check(_haul.porter._umbrella.visible or _haul.porter._closed.visible == false, "a broken umbrella does not come back folded")
	await end_level(_level)


func _test_three_times() -> void:
	await _open(20.0)
	check(not _haul._coat_prop.visible, "the coat is not on the steps before he takes it off")
	var acts: Array[int] = []
	for i in 3:
		var at := [20.0, 66.0, 118.0][i] as float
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
	await _open(135.0)
	_haul.carried = 2
	_haul._smoke_left = 60.0
	_put(2, 139.0 * TILE)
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
	_haul.porter.break_umbrella(true)
	var saved: Dictionary = _haul.capture_state()
	await end_level(_level)
	await _open(66.0)
	_haul.restore_state(saved)
	check(_haul.stretch == 1 and _haul.carried == 2 and not _haul.whistle and not _haul.porter.umbrella_whole and _haul.porter.lantern_whole, "a reload keeps what already happened")
	_haul.restore_state({"done": true})
	check(_haul.phase == HaulEncounter.Phase.GONE and _haul._coat_prop.visible, "after it is over only the coat is left")
	await end_level(_level)


func _test_running_past() -> void:
	await _open(144.5)
	check(await _until([HaulEncounter.Phase.FAREWELL], 2.0), "reaching the door is enough")
	check(await _until([HaulEncounter.Phase.GONE], 9.0), "he lays the coat down and leaves")
	check(not GameState.has_flag(&"ch5_haul_set_down_at_door") and _haul._coat_prop.visible, "she got there on her own")
	await end_level(_level)
	GameState.set_flag(&"ch5_bian_coat_identified")
	_level = await spawn_level(load(ALLEY) as LevelData)
	_haul = _level.get_node_or_null(^"Haul") as HaulEncounter
	check(_haul != null and _haul.porter == null, "once the coat has been read he does not come back")
	await end_level(_level)
