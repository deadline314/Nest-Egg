class_name ThornSuite
extends EnemySuiteBase
## 守衛長棘（NE-560）在正式第六章屋頂上的行為：只用走與跑兩段速度、跨得過天線座與屋脊、肩撞往門的方向推、
## 撞上屋脊會跪下露出胸口、玩家離開就回到原位、重試時從滿血重來。

const TILE := 16.0
const FLOOR := 320.0

var _level: Level
var _boss: ThornBoss


func run() -> void:
	await _open()
	_test_spawn()
	await _test_gait_and_post()
	await _test_hop()
	await _test_ridge_crash()
	await _test_shove_push()
	await _test_storm()
	await _test_storm_ground()
	await _test_behind_the_bolts()
	await _test_water()
	await _test_whip()
	await _test_discharge()
	await _test_floor_in_view()
	await _test_fall()
	await end_level(_level)
	await _open()
	_test_spawn()  # 門外重試：打到一半的那一場不留下來
	_test_missing_coil()
	await end_level(_level)


func _open() -> void:
	var fight: Dictionary = {}
	for entry in BossJump.load_fights():
		if entry["id"] == "thorn":
			fight = entry
	check(not fight.is_empty(), "the boss shortcut list has Thorn")
	_level = await start_level(load(str(fight["level"])) as LevelData)
	check(_thorns().is_empty(), "the shipped roof does not place Thorn yet")
	_boss = BossJump.spawn_unplaced(_level, fight) as ThornBoss
	_level.player.health.setup(50, 0.1)
	await physics_frames(4)


func _thorns() -> Array[Node]:
	return _level.get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool: return node is ThornBoss)


func _test_spawn() -> void:
	check(_thorns().size() == 1 and _boss.health.current == _boss.health.max_health, "one Thorn stands on the roof at full health")
	check(absf(_boss.global_position.x - 37.5 * TILE) < 1.0 and _boss.is_on_floor(), "he stands at his post (%s)" % _boss.global_position)


func _place(x_tile: float) -> void:
	_level.player.teleport_to(Vector2(x_tile * TILE, FLOOR))
	_level.player.velocity = Vector2.ZERO


## 玩家站到椅子那側：他跑過去，跨過 32 像素高的屋脊；玩家退到門邊：他回到原位。全程沒有停在半蹲的中間速度。
func _test_gait_and_post() -> void:
	_place(25.0)
	check(await wait_state(_boss, &"idle", 240), "Thorn wakes when the player comes near")
	var normal := _boss.data
	_boss.data = normal.duplicate() as EnemyData
	_boss.data.attack_cooldown = 1000.0  # 這一段只看走位，不讓他出手
	_boss._storm_wait = 1000.0
	_place(57.0)
	var fastest := 0.0
	var between := 0
	var longest := 0
	for goal: float in [57.0, 12.0]:
		_place(goal)
		var still := 0
		for i in 1200:
			await physics_frames(1)
			var speed := absf(_boss.velocity.x)
			fastest = maxf(fastest, speed)
			between = between + 1 if speed >= 55.0 and speed <= 75.0 else 0
			longest = maxi(longest, between)
			still = still + 1 if speed == 0.0 and _boss.is_on_floor() else 0
			if still > 50:  # 起跳前與落地後的停頓都比這個短
				break
		if goal == 57.0:
			check(_boss.global_position.x > 49.0 * TILE, "he runs over the ridge after a player near the chair (%s)" % _boss.global_position)
	check(absf(_boss.global_position.x - 37.5 * TILE) < 10.0, "he walks back to his post when the player leaves (%s)" % _boss.global_position)
	check(absf(fastest - 92.0) < 1.0, "his run is 92 px/s (%.1f)" % fastest)
	check(longest <= 6, "he passes through the squatting speeds without staying (%d frames)" % longest)
	_boss.data = normal


## 跳得過屋脊，但高度只夠翻過去；起跳前沉一下，落地停一拍。
func _test_hop() -> void:
	_boss.global_position = Vector2(46.0 * TILE, FLOOR)
	_place(57.0)
	var prep := 0
	var rest := 0
	var top := FLOOR
	for i in 400:
		await physics_frames(1)
		prep += int(_boss._hop_prep > 0.0 and _boss.is_on_floor() and _boss._rig_input.action == &"thorn.hop_ready")
		top = minf(top, _boss.global_position.y)
		rest += int(top < FLOOR - 20.0 and _boss.is_on_floor() and _boss.velocity.x == 0.0)
		if _boss.global_position.x > 50.0 * TILE:
			break
	var spare := FLOOR - 32.0 - top
	check(prep >= 7, "he sinks before he jumps (%d frames)" % prep)
	check(spare > 1.0 and spare < 8.0, "the jump only just clears the ridge (%.1f px to spare)" % spare)
	check(rest >= 8, "he stops for a beat when he lands (%d frames)" % rest)


## 讓他馬上召雷，等到他舉起手；side 是夾子要在線圈塔的哪一側（-1 左、1 右）。
func _storm(player_tile: float, first: bool) -> bool:
	_level.player.health.setup(50, 0.1)
	_place(player_tile)
	_boss._storms = 0 if first else 1
	_boss._storm_wait = 0.0
	for i in 900:
		if _boss._in_storm() and _boss.fsm.is_in(&"act"):
			return true
		await physics_frames(1)
	return false


## 第一次夾在玩家這一側；圈從玩家腳下往夾子排、一個接一個亮；站著不動會被打，打掉夾子他就電到自己、鑰匙掉下來。
func _test_storm() -> void:
	var lamps := _level.get_tree().get_nodes_in_group(PropNode.GROUP).filter(func(node: Node) -> bool: return (node as PropNode).data.id == &"broadcast_roof__flood_mast")
	check(await _storm(20.0, true), "he walks to the coil tower and calls the lightning")
	var storm := _boss.storm
	check(storm.cable.state == ThornCable.State.BITING and storm.cable.side == -1, "the first clamp bites on the player's side of the tower")
	var rings := storm.ring_points()
	check(rings.size() == 3 and absf(rings[0].x - 20.0 * TILE) < 10.0 and rings[1].x > rings[0].x and rings[2].x > rings[1].x, "three rings run from her feet towards the clamp (%s)" % rings)
	check(storm.lit_rings() <= 1, "the rings light one after another (%d at the start)" % storm.lit_rings())
	var before := _level.player.health.current
	await physics_frames(100)
	check(storm.lit_rings() == 3 and _level.player.health.current == before - 2, "standing in the first ring costs two points (%d -> %d)" % [before, _level.player.health.current])
	check(lamps.size() == 2 and (lamps[0] as PropNode).supply < 0.45, "the floodlights sink to four tenths")
	_place(14.0)
	check(await wait_state(_boss, &"recover", 240), "the clamp still bites, so the bolt goes into the roof and he reels the cable in")
	check(not storm.is_calling() and _boss._has_keys(), "nothing happens to him while the clamp holds")
	await physics_frames(90)
	check(is_equal_approx((lamps[0] as PropNode).supply, 1.0), "the floodlights come back")

	check(await wait_state(_boss, &"idle", 200) and await _storm(20.0, false), "he calls the lightning again")
	check(storm.cable.side == 1, "from then on the clamp is on the far side of the tower")
	_place(14.0)
	for i in 3:
		var hit := DamageInfo.create(3, Combat.Team.PLAYER, &"test_shot")
		storm.cable.hurtbox.receive(hit)
	check(storm.cable.state == ThornCable.State.LOOSE, "nine points of damage knock the clamp off")
	var full := _boss.health.current
	check(await wait_state(_boss, &"yanked", 300), "with the clamp off, the bolt stays in him and drops him to his knees")
	check(_boss.health.current == full - roundi(_boss.health.max_health * 0.1) and _boss.is_part_open(&"chest"), "his own lightning costs a tenth of his health and opens the chest (%d -> %d)" % [full, _boss.health.current])
	await physics_frames(60)
	check(not _boss._has_keys() and not storm._keys_falling and storm.keys_at.y > FLOOR - 20.0, "the keys lie on the roof (%s)" % storm.keys_at)
	check(await wait_state(_boss, &"idle", 200), "he stands up again")


## 側道上的人腳下那個圈在側道上；躲在側道底下的人，圈從側道的邊緣開始。
func _test_storm_ground() -> void:
	_boss.storm.begin(-1)
	_boss.storm.call_down(Vector2(40.0 * TILE, 240.0), 3, 40.0, 20.0, 0.4, 1.2)
	check(absf(_boss.storm.ring_points()[0].y - 240.0) < 2.0, "a ring under someone on the catwalk lies on the catwalk (%s)" % _boss.storm.ring_points())
	_boss.storm.call_down(Vector2(36.0 * TILE, FLOOR), 3, 40.0, 20.0, 0.4, 1.2)
	var first := _boss.storm.ring_points()[0]
	check(first.x < 31.0 * TILE and absf(first.y - FLOOR) < 2.0, "under the catwalk the rings start at its edge (%s)" % first)
	_boss.storm.finish()


## 打過的地方立刻安全：跟在雷後面一格，踩進每一個剛打完的圈，一直到主雷都不扣血；同一格提早踩進去就會。
func _test_behind_the_bolts() -> void:
	_boss.global_position = Vector2(30.0 * TILE, FLOOR)
	check(await _storm(20.0, true), "he calls the lightning for the one who walks behind it")
	var storm := _boss.storm
	var rings := storm.ring_points()
	var health := _level.player.health
	_place(rings[0].x / TILE - 3.0)
	for i in rings.size():
		var guard := 200
		while storm._landed <= i and guard > 0:
			await physics_frames(1)
			guard -= 1
		var before := health.current
		_place(rings[i].x / TILE)  # 雷打完的下一格就站進去
		await physics_frames(20)
		check(health.current == before, "ring %d is safe the moment its bolt has landed (%d -> %d)" % [i + 1, before, health.current])
	await wait_state(_boss, &"idle", 400)


## 夾子沒掉：主雷沿著銅纜進屋頂，電跑到每一灘水才通電。站在水裡扣兩點，跳起來、站在踏板上沒事；他自己踩在水裡沒事。夾子掉了就不通電。
func _test_water() -> void:
	var water := _boss.water
	check(water.pools.size() == 4, "the roof has four puddles (%d)" % water.pools.size())
	var middle := water.pools[2]
	check(await _storm(20.0, true), "he calls the lightning with the clamp left on")
	_place(37.0)
	var health := _level.player.health
	var before := health.current
	check(await wait_state(_boss, &"recover", 400) and not water.is_live(), "the water is not live yet when the bolt hits the roof")
	check(middle.state == LiveWater.State.WARNING, "its edge trembles first")
	var waited := 0
	while not middle.is_live() and waited < 60:
		await physics_frames(1)
		waited += 1
	check(middle.is_live() and waited >= 15 and waited <= 50, "the current takes a moment to run from the clamp to the puddle (%d frames)" % waited)
	await physics_frames(6)
	check(health.current == before - 2, "standing in live water costs two points (%d -> %d)" % [before, health.current])
	health.setup(50, 0.0)
	_boss.global_position = Vector2(37.0 * TILE, FLOOR)
	var his := _boss.health.current
	_level.player.teleport_to(Vector2(41.5 * TILE, 288.0))
	await physics_frames(20)
	check(middle.is_live() and _boss.health.current == his and health.current == 50, "he stands in it in rubber boots and she stands dry on the boards")
	_level.player.teleport_to(Vector2(39.0 * TILE, FLOOR - 24.0))
	await physics_frames(3)
	check(health.current == 50, "someone in the air above the water is not hit")
	await physics_frames(80)
	check(not water.is_live(), "the water calms down after a second")

	check(await _storm(20.0, true), "he calls it once more")
	_boss.cable.hurtbox.receive(DamageInfo.create(9, Combat.Team.PLAYER, &"test_shot"))
	var lit := false
	for i in 300:
		await physics_frames(1)
		lit = lit or water.is_live()
	check(not lit, "with the clamp off the water stays calm")
	await wait_state(_boss, &"idle", 300)


## 讓他馬上用某一招。
func _use(id: StringName) -> bool:
	_boss._storm_wait = 1000.0
	if not await wait_state(_boss, &"idle", 600):
		return false
	_boss._move_id = id
	_boss._last_move = id
	_boss.fsm.transition(&"windup")
	return true


## 甩纜：第一圈落點跟著人，第二圈停住；走開就沒事，不走扣一點；躺在地上的線帶電，跳過去沒事；打得到側道上。
func _test_whip() -> void:
	var health := _level.player.health
	_boss.global_position = Vector2(37.5 * TILE, FLOOR)
	_place(29.0)
	await physics_frames(20)
	health.setup(50, 0.1)
	await _use(&"whip")
	await physics_frames(20)
	_place(28.2)
	await physics_frames(5)
	check(absf(_boss.whip.mark.x - 28.2 * TILE) < 2.0 and not _boss.whip.locked, "the mark follows her during the first turn (%s, %s)" % [_boss.whip.mark, _level.player.global_position])
	while not _boss.whip.locked:
		await physics_frames(1)
	var mark := _boss.whip.mark
	_place(23.5)
	await wait_state(_boss, &"act", 100)
	check(_boss.whip.mark == mark, "the mark stays where it is during the second turn")
	await physics_frames(20)
	check(_boss.cable.live and _boss.cable.ground_run().size.x > 100.0, "the cable lies live along the roof (%s)" % _boss.cable.ground_run())
	check(health.current == 50, "walking out of the mark costs nothing")
	_level.player.teleport_to(Vector2(33.0 * TILE, FLOOR - 26.0))
	await physics_frames(2)
	check(health.current == 50, "jumping over the live cable costs nothing")
	_place(32.0)
	await physics_frames(4)
	check(health.current == 49, "standing on the live cable costs one point (%d)" % health.current)
	check(await wait_state(_boss, &"recover", 60) and not _boss.cable.live, "he drags the dead cable back")
	check(await wait_state(_boss, &"idle", 200), "the drag ends")

	health.setup(50, 0.1)
	_place(29.0)
	await _use(&"whip")
	await wait_state(_boss, &"recover", 200)
	check(health.current == 49, "standing still in the mark costs one point (%d)" % health.current)
	health.setup(50, 0.1)
	_level.player.teleport_to(Vector2(42.0 * TILE, 240.0))
	await _use(&"whip")
	await wait_state(_boss, &"recover", 200)
	check(health.current == 49 and absf(_boss.whip.mark.y - 240.0) < 2.0, "the cable reaches someone on the catwalk (%d, %s)" % [health.current, _boss.whip.mark])
	await wait_state(_boss, &"idle", 200)


## 貼著他太久就放電；看到第一下閃光往後退就沒事。召雷時舉著手也一樣放。
func _test_discharge() -> void:
	var health := _level.player.health
	_boss._storm_wait = 1000.0
	var hug := func() -> void: _place(_boss.global_position.x / TILE - 2.0)
	_boss.global_position = Vector2(37.5 * TILE, FLOOR)
	hug.call()
	health.setup(50, 0.1)
	_boss._last_move = &"shove"
	var warned := false
	for i in 400:
		await physics_frames(1)
		if _boss.fsm.is_in(&"windup") and _boss.current_move() == &"discharge":
			warned = true
			break
		if not _boss.fsm.is_in(&"idle") and _boss.current_move() != &"discharge":
			hug.call()
	check(warned, "staying against him makes him grab the mast")
	health.setup(50, 0.1)
	hug.call()
	await wait_state(_boss, &"recover", 120)
	check(health.current == 49, "his discharge costs one point at arm's length (%d)" % health.current)
	await _use(&"discharge")
	_place(_boss.global_position.x / TILE - 2.0)
	health.setup(50, 0.1)
	while _boss.discharge._flashed == 0:
		await physics_frames(1)
	_place(_boss.global_position.x / TILE - 4.2)
	await wait_state(_boss, &"recover", 120)
	check(health.current == 50, "stepping back at the first flash is enough")
	await wait_state(_boss, &"idle", 200)

	_place(28.0)
	_boss._hug = 5.0
	var free := _boss._custom_move_usable(&"discharge", &"discharge")
	_boss._storm_wait = 0.0
	check(free and _boss.storm_due() and not _boss._custom_move_usable(&"discharge", &"discharge"), "someone who keeps hugging him cannot hold off the storm that is due")
	_boss._storm_wait = 1000.0
	_boss._hug = 0.0

	check(await _storm(20.0, true), "he calls the lightning with someone at his side")
	health.setup(50, 0.1)
	var shocks := 0
	var last := health.current
	while _boss.fsm.is_in(&"act"):
		if absf(_level.player.global_position.x - _boss.global_position.x) > 40.0:
			_place(_boss.global_position.x / TILE + 2.0)
		await physics_frames(1)
		shocks += int(health.current == last - 1)
		last = health.current
	check(shocks >= 1, "she cannot stand against him through a whole storm (%d shocks)" % shocks)
	await wait_state(_boss, &"idle", 300)


## 玩家站在側道上時，他的腳與腳下的地面要在畫面裡；在地上跳起來鏡頭不往下。
func _test_floor_in_view() -> void:
	_boss._storm_wait = 1000.0
	var cooldown := _boss.data.attack_cooldown
	_boss.data.attack_cooldown = 1000.0  # 這一段只看鏡頭，不讓他把人撞下踏板
	_boss.global_position = Vector2(37.5 * TILE, FLOOR)
	_level.player.teleport_to(Vector2(40.0 * TILE, 240.0))
	await physics_frames(150)
	var camera := _level.player.get_viewport().get_camera_2d() as LevelCamera
	var half := camera.get_viewport_rect().size.y * 0.5 / camera.zoom.y
	AimInput.set_virtual_gamepad(_level.player, true)  # 準星的位置由測試決定，不看這台機器的滑鼠停在哪
	for aim: StringName in [&"aim_down", &"aim_right", &"aim_up"]:
		Input.action_press(aim)
		await physics_frames(60)
		var bottom := camera.get_screen_center_position().y + half
		check(absf(_level.player.global_position.y - 240.0) < 2.0 and bottom >= FLOOR + 8.0, "from the catwalk the roof under his feet is in view with %s (bottom edge %.0f)" % [aim, bottom])
		Input.action_release(aim)
	Input.action_press(&"jump")
	var spare := INF
	for i in 50:
		await physics_frames(1)
		spare = minf(spare, _level.player.global_position.y - 46.0 - (camera.get_screen_center_position().y - half))
	Input.action_release(&"jump")
	check(spare > 8.0, "a jump from the catwalk keeps her head in view (%.0f px to spare)" % spare)
	# 矮的踏板（高 32）平瞄本來就看得到他腳下，往上瞄也不能把那塊地抬出去。
	_level.player.teleport_to(Vector2(41.5 * TILE, FLOOR - 32.0))
	Input.action_press(&"aim_up")
	await physics_frames(90)
	var low := camera.get_screen_center_position().y + half
	check(absf(_level.player.global_position.y - (FLOOR - 32.0)) < 2.0 and low >= FLOOR + 8.0, "from the low boards the roof under his feet stays in view while aiming up (bottom edge %.0f)" % low)
	Input.action_release(&"aim_up")
	AimInput.set_virtual_gamepad(_level.player, false)
	_place(33.0)
	await physics_frames(60)
	check(camera._floor_goal <= 0.0, "on the same roof the camera does not look down")
	_boss.data.attack_cooldown = cooldown


## 找不到線圈塔：記錄是哪個欄位，這一場照打，只是不召雷。
func _test_missing_coil() -> void:
	var hooks := _boss.pattern.hooks.duplicate()
	hooks["coil_prop"] = "test_missing_prop"
	var probe := ThornStorm.new()
	_boss.add_child(probe)
	check(not probe.setup(_boss, _boss.cable, hooks), "without the coil tower he does not call the lightning")
	probe.queue_free()
	hooks["water_tiles"] = [["test_water_bad", 35], [12, 12]]
	var pools := ThornWater.new()
	_boss.add_child(pools)
	pools.setup(_boss, hooks, FLOOR)
	check(pools.pools.size() == 1, "a puddle with bad columns is left out and the others stay")
	pools.queue_free()
	hooks["guard_routes"] = [[[56, 0, "test_missing_prop_kind"], [50, 0, "walk"]]]
	var stairs := ThornGuards.new()
	_boss.add_child(stairs)
	check(not stairs.setup(_boss, hooks, FLOOR), "with a route nobody can walk he fights on alone")
	stairs.queue_free()


## 玩家站在屋脊前面、在他衝出來時離開：他撞上去跪下，胸口打得到，站起來就收起。
func _test_ridge_crash() -> void:
	_boss.global_position = Vector2(41.0 * TILE, FLOOR)
	_place(47.0)
	await _use(&"shove")
	check(await wait_state(_boss, &"act", 400), "he shoves at a player in reach")
	check(not _boss.is_part_open(&"chest"), "his chest is covered while he charges")
	_place(57.0)
	check(await wait_state(_boss, &"yanked", 120) and _boss.is_part_open(&"chest"), "charging into the ridge drops him to one knee with the chest open")
	check(await wait_state(_boss, &"idle", 200) and not _boss.is_part_open(&"chest"), "the chest is covered again once he stands up")


## 玩家站在他右邊被撞到：扣一點血，往門的方向（左）推開。
func _test_shove_push() -> void:
	_boss.global_position = Vector2(34.0 * TILE, FLOOR)
	_place(39.0)
	var before := _level.player.health.current
	var start := _level.player.global_position.x
	var damaged := false
	await _use(&"shove")
	for i in 400:
		await physics_frames(1)
		if _level.player.health.current < before:
			damaged = true
			break
	await physics_frames(30)
	check(damaged and _level.player.health.current == before - 1, "a shove costs one point (%d -> %d)" % [before, _level.player.health.current])
	check(_level.player.global_position.x < start - 30.0, "a shove always pushes towards the door (%.0f -> %.0f)" % [start, _level.player.global_position.x])


## 體力打光：他倒下但沒有死（第二條命見 ThornTwoLivesSuite），血條還在，這一場不會因此直接結束章節。
func _test_fall() -> void:
	var closed: Array[bool] = []
	var defeated: Array[bool] = []
	var on_closed := func() -> void: closed.append(true)
	var on_defeated := func(_id: Variant = null) -> void: defeated.append(true)
	EventBus.boss_bar_closed.connect(on_closed)
	EventBus.boss_defeated.connect(on_defeated)
	_boss.hurtbox.receive(lethal())
	await physics_frames(120)
	check(_boss.fsm.is_in(&"down") and not _boss.is_dying() and closed.is_empty(), "he falls, does not die, and his health bar stays")
	check(defeated.is_empty(), "his fall does not end the chapter by itself")
	EventBus.boss_bar_closed.disconnect(on_closed)
	EventBus.boss_defeated.disconnect(on_defeated)
