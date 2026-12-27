class_name ThornSuite
extends EnemySuiteBase
## 守衛長棘（NE-560、NE-605）在正式第六章屋頂上的行為：只用走與跑兩段速度、跨得過天線座與屋脊、肩撞往門的方向推、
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
	await _test_borrowed_bolt()
	await _test_whip()
	await _test_discharge()
	await _test_floor_in_view()
	await _test_mast()
	await _test_flood()
	_test_beat_talk()
	await _test_burnout()
	await _test_dark()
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
	_boss = _thorns()[0] as ThornBoss if not _thorns().is_empty() else null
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


## 讓他馬上召雷，等到他在側道上舉起手。
func _storm(player_tile: float) -> bool:
	_level.player.health.setup(50, 0.1)
	_place(player_tile)
	_boss._perch = -1
	_boss._last_perch = -1
	_boss._storm_wait = 0.0
	for i in 1200:
		if _boss._in_storm() and _boss.fsm.is_in(&"act"):
			return true
		await physics_frames(1)
	return false


## 等雷快要下來。
func _until_bolt(seconds: float) -> void:
	while _boss.storm.is_calling() and _boss.storm.strike_in() > seconds:
		await physics_frames(1)


## 第一段：他站到側道上，屋頂最高的是他的桿子。雷跟著最高的走：天線太早彈起來會被他踢倒，快下來才彈起來就換天線接，再跳到他身上；
## 打掉夾子，電留在他身上；都沒有就進屋頂，腳下的電要跳過去。這些都不扣他的體力，椅子也不會讀他母親。
func _test_borrowed_bolt() -> void:
	var storm := _boss.storm
	var health := _boss.health.current
	check(await _storm(24.0) and _boss.on_deck(), "he climbs to the catwalk before he calls the lightning (%s)" % _boss.global_position)
	check(storm.highest()[0] == &"mast", "up there his mast is the highest thing on the roof (%s)" % [storm.highest()])
	var near := _boss._last_perch
	var latch := _boss.antennas._latches[near]
	var scald := DamageInfo.create(1, Combat.Team.PLAYER, &"steam_burst")
	scald.environmental = true
	latch.receive(scald)
	check(not _boss.antennas.is_raised(near), "steam from the vent next to it leaves the antenna alone")
	latch.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot"))
	await physics_frames(25)
	check(_boss.antennas.is_raised(near) and storm.highest()[0] == &"antenna", "a hit on the latch sends the antenna up past him")
	await physics_frames(60)
	check(not _boss.antennas.is_raised(near), "raised too early, he kicks it down again")
	await _until_bolt(0.5)
	latch.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot"))
	check(await wait_state(_boss, &"yanked", 90) and is_equal_approx(_boss.part_ratio(&"mast"), 50.0 / 80.0) and is_equal_approx(_boss.fight_left(), 1.0 - 30.0 / 80.0 / 3.0), "raised at the last moment it takes the bolt and passes it on to his mast (%.2f)" % _boss.part_ratio(&"mast"))
	check(_boss.health.current == health and _boss.chair.lit == 3 and not _boss.antennas.is_raised(near), "that costs him no health and no lamp")
	check(await wait_state(_boss, &"idle", 300) and _boss.global_position.y > FLOOR - 8.0, "he is down on the roof when he gets up (%s)" % _boss.global_position)

	check(await _storm(24.0), "he tries again")
	storm.cable.hurtbox.receive(DamageInfo.create(9, Combat.Team.PLAYER, &"test_shot"))
	check(storm.cable.state == ThornCable.State.LOOSE and await wait_state(_boss, &"yanked", 300) and is_equal_approx(_boss.part_ratio(&"mast"), 25.0 / 80.0), "with the clamp shot off the bolt stays in him (%.2f)" % _boss.part_ratio(&"mast"))
	await wait_state(_boss, &"idle", 300)

	check(await _storm(20.0), "and again")
	_place(28.5)
	var before := _level.player.health.current
	check(await wait_state(_boss, &"recover", 400), "left alone, the bolt runs down the cable into the roof")
	var lit := false
	for i in 90:
		await physics_frames(1)
		lit = lit or _boss.water.is_live()
	check(lit and _level.player.health.current < before, "and whoever stands in the puddle pays for it (%d -> %d)" % [before, _level.player.health.current])
	await wait_state(_boss, &"idle", 300)

	# 他在地上時天線立著，他會走過去踢倒
	_boss._storm_wait = 1000.0
	_boss.antennas.set_raised(0, true)
	for i in 900:
		await physics_frames(1)
		if not _boss.antennas.is_raised(0):
			break
	check(not _boss.antennas.is_raised(0), "he walks over and kicks down an antenna that is left standing")
	await wait_state(_boss, &"idle", 200)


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


## 貼著他太久就放電；看到第一下閃光往後退就沒事。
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

	_boss._hug = 0.0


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
		PadInput.press(aim)
		await physics_frames(60)
		var bottom := camera.get_screen_center_position().y + half
		check(absf(_level.player.global_position.y - 240.0) < 2.0 and bottom >= FLOOR + 8.0, "from the catwalk the roof under his feet is in view with %s (bottom edge %.0f)" % [aim, bottom])
		PadInput.release(aim)
	PadInput.press(&"jump")
	var spare := INF
	for i in 50:
		await physics_frames(1)
		spare = minf(spare, _level.player.global_position.y - 46.0 - (camera.get_screen_center_position().y - half))
	PadInput.release(&"jump")
	check(spare > 8.0, "a jump from the catwalk keeps her head in view (%.0f px to spare)" % spare)
	# 矮的踏板（高 32）平瞄本來就看得到他腳下，往上瞄也不能把那塊地抬出去。
	_level.player.teleport_to(Vector2(41.5 * TILE, FLOOR - 32.0))
	PadInput.press(&"aim_up")
	await physics_frames(90)
	var low := camera.get_screen_center_position().y + half
	check(absf(_level.player.global_position.y - (FLOOR - 32.0)) < 2.0 and low >= FLOOR + 8.0, "from the low boards the roof under his feet stays in view while aiming up (bottom edge %.0f)" % low)
	PadInput.release(&"aim_up")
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


## 桿子撐不住就斷：尖端與礙子不見了，他不能再召雷，屋頂中段開始淹水。打多少體力都不會換段。
func _test_mast() -> void:
	check(_boss.phase == 0, "the fight is still in its first part")
	_boss.wear_part(&"mast", 80, &"test_bolt")
	await physics_frames(2)
	check(_boss.is_part_broken(&"mast") and _boss.phase == 1 and not _boss.storm_due(), "the broken mast starts the second part")
	var tips := _boss.rig.find_children("mast_tip", "CanvasItem", true, false)
	check(not tips.is_empty() and not (tips[0] as CanvasItem).visible and not _boss.available_moves().has(&"storm"), "the tip is gone and he cannot call the lightning any more")
	await wait_state(_boss, &"idle", 300)


## 第二段：接上變壓箱，中段的水一格一格通電、鋼側道也帶電，乾踏板沒事；他穿著靴子沒事。
func _test_flood() -> void:
	var water := _boss.water
	var health := _level.player.health
	var his := _boss.health.current
	_boss.data.attack_cooldown = 1000.0
	_boss._wild_wait = 1000.0
	for spot: Array in [[45.0, FLOOR, 2, "in the water"], [45.0, 240.0, 1, "on the steel catwalk"], [41.8, 288.0, 0, "on the dry boards"]]:
		health.setup(50, 3.0)
		_level.player.teleport_to(Vector2(float(spot[0]) * TILE, spot[1]))
		await _use(&"surge")
		await wait_state(_boss, &"idle", 400)
		await physics_frames(100)
		check(health.current == 50 - int(spot[2]), "a surge costs %d %s (%d)" % [spot[2], spot[3], 50 - health.current])
	health.setup(50, 0.5)
	_level.player.teleport_to(Vector2(43.0 * TILE, 240.0))
	await physics_frames(20)
	check(_boss.storm.highest()[0] == &"player", "without his mast, someone on the catwalk is the highest thing (%s)" % [_boss.storm.highest()])
	_boss._wild_wait = 0.0
	await physics_frames(100)
	check(health.current == 48, "and the lightning finds her there (%d)" % health.current)
	check(_boss.health.current == his and _boss._shocks == 0, "he walks through it in his rubber boots")


## 靴子破了，站在水裡會觸電；她打變壓箱也能讓水通電；第三次觸電，箱子燒掉。
func _test_burnout() -> void:
	_level.player.teleport_to(Vector2(41.8 * TILE, 288.0))
	_level.player.health.setup(50, 0.5)
	_boss._parts_by_id[&"boots"].receive(DamageInfo.create(14, Combat.Team.PLAYER, &"test_shot"))
	check(_boss.is_part_broken(&"boots") and not _boss.available_moves().has(&"surge"), "with split boots he no longer dares to send the current out")
	for count in [1, 2, 3]:
		await wait_state(_boss, &"idle", 400)
		_boss.global_position = Vector2(38.0 * TILE, FLOOR)
		_boss._dump_rest = 0.0
		EnemyEntrance.enabled = count == 3  # 最後一次照演
		Story.auto_skip = count < 3
		_boss._dump_box.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot"))
		check(await wait_state(_boss, &"yanked" if count < 3 else &"phase_shift", 120) and _boss._shocks == count, "shooting the power box shocks him, time %d" % count)
	check(_boss.beat() != null and not _boss.dark.active, "the burnt box is acted out, and the roof is not dark at once")
	var side := signf(_boss.global_position.x - _level.player.global_position.x)
	var shown := 0
	var heard := false
	while _boss.beat() != null and shown < 900:
		await physics_frames(1)
		shown += 1
		heard = heard or Story.bubbles_showing()
	EnemyEntrance.enabled = false
	Story.auto_skip = true
	check(heard and not Story.bubbles_showing(), "his mother asks about the keys and he answers, and nobody is still talking when the fight goes on")
	check(shown < 800 and signf(_boss.global_position.x - _level.player.global_position.x) == -side and _boss.is_on_floor(), "when the flash comes he is on her other side (%d frames, %s)" % [shown, _boss.global_position])
	check(_boss.is_opening() and _boss._opening == &"lash" and _boss.cable.state in [ThornCable.State.STOWED, ThornCable.State.REELING], "his first move in the dark is the blind lash")
	_boss._opening = &""
	_boss._opening_slow = 1.0
	check(is_equal_approx(_boss.fight_left(), 1.0 / 3.0) and _boss.phase == 2 and _boss.dark.active and _boss.storm.blackout, "the third time the box burns out and the roof goes dark")
	await wait_state(_boss, &"idle", 400)


## 換階段說的話（ST-98）：他母親被讀過以後認不得他，換成另一場；跳過時把話收掉、控制還給玩家。
func _test_beat_talk() -> void:
	var reads := _boss.reads
	_boss.reads = 0
	check(_boss.beat_talk(&"ch6_b_thorn_keys") == &"ch6_b_thorn_keys", "his mother still knows him")
	_boss.reads = 1
	check(_boss.beat_talk(&"ch6_b_thorn_keys") == &"ch6_b_thorn_keys_forgot" and _boss.beat_talk(&"ch6_b_thorn_outside") == &"ch6_b_thorn_outside", "once she has been read she takes him for someone else")
	_boss.reads = reads
	for scene: StringName in [&"ch6_b_thorn_outside", &"ch6_b_thorn_keys", &"ch6_b_thorn_keys_forgot"]:
		check(not Story.resolved_lines(scene).is_empty(), "%s is in the story" % scene)


## 摸黑揮銅纜：先有聲音和火花，砸在他以為她在的地方；讓開就沒事，躺在地上的線沒有電。
## 喇叭放起他點的歌：他先說話，隔幾秒她接；椅子讀過她以後，她把他當成別人。
func _test_song_talk() -> void:
	_place(_boss.global_position.x / TILE - 14.0)
	GameState.set_flag(ThornBoss.SONG_FLAG, true)
	await wait_state(_boss, &"idle", 300)
	_boss.dark.forget()
	_boss.dark._voice_in = 0.0
	check(await wait_state(_boss, &"listen", 200) and _boss._said.has(ThornBoss.SONG_HEARD), "he stops when his own song comes on and says so")
	await physics_frames(60)
	check(_boss._song_unanswered, "she lets him finish")
	await physics_frames(180)
	check(not _boss._song_unanswered and _boss.fsm.is_in(&"listen"), "then she answers and he goes on listening")
	_boss._song_unanswered = true
	var before := _boss.reads
	_boss.reads = 1
	check(_boss._next_words() == StringName(ThornBoss.SONG_ANSWER_LATE), "once the chair has read her she takes him for somebody else")
	_boss.reads = before
	GameState.set_flag(ThornBoss.SONG_FLAG, false)


func _test_lash() -> void:
	var health := _level.player.health
	await wait_state(_boss, &"idle", 400)
	_boss.global_position = Vector2(56.0 * TILE, FLOOR)
	_boss.dark.forget()
	_boss.dark._lash_in = 0.0
	_place(60.5)
	health.setup(50, 0.1)
	_boss.dark.hear_loud(64.0 * TILE)
	check(await wait_state(_boss, &"act", 400) and _boss.current_move() == &"lash", "in the dark he swings the cable at what he heard")
	check(_boss.whip.mark.x > 62.5 * TILE and not _boss.cable.live, "it lands where the sound was, not where she is (%s)" % _boss.whip.mark)
	await wait_state(_boss, &"recover", 200)
	check(health.current == 50, "stepping aside costs nothing (mark %s, she %s)" % [_boss.whip.mark, _level.player.global_position])
	await wait_state(_boss, &"idle", 200)


## 跪著的時候打中背後的電源：縮一下，連續打也不會每一下都縮。
func _test_wince() -> void:
	_boss.set_tag("kneeling", true)
	_boss._queue_stagger(1.0, &"shock")
	await wait_state(_boss, &"yanked", 60)
	var chest := _boss._parts_by_id[&"chest"]
	chest.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot"))
	await physics_frames(2)
	var left := _boss._wince_left
	check(left > 0.0 and _boss._rig_input.action == &"thorn.wince", "a shot in the pack on his back doubles him over")
	chest.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"test_shot"))
	await physics_frames(1)
	check(_boss._wince_left < left, "the next one does not start it over")


## 第三段：他看不到。站著不動他不會過來，開槍他就來；母親說話時走到他身後拿得到鑰匙。
func _test_dark() -> void:
	_boss.data.attack_cooldown = 0.2
	_boss.dark._voice_in = 1000.0
	_boss.dark._lash_in = 1000.0
	_boss.dark.forget()
	_boss.global_position = Vector2(56.0 * TILE, FLOOR)
	_place(40.0)
	_level.player.health.setup(50, 0.1)
	await physics_frames(200)
	check(_boss.fsm.is_in(&"idle") and _boss.global_position.x > 48.0 * TILE, "in the dark he does not find someone who stands still (%s)" % _boss.global_position)
	EventBus.world_noise.emit(_level.player.global_position, 1.0)
	check(await wait_state(_boss, &"windup", 400) and _boss.global_position.x < 50.0 * TILE, "one shot brings him over (%s)" % _boss.global_position)
	await wait_state(_boss, &"idle", 300)
	_boss.dark.forget()
	_boss.dark._voice_in = 0.0
	check(await wait_state(_boss, &"listen", 200), "he stops when his mother speaks")
	_place(_boss.global_position.x / TILE - 1.0)
	await physics_frames(60)
	check(_boss.cut_box.has_key and not _boss._has_keys(), "someone right behind him takes the keys")
	_boss.dark._play_song()
	var song := _boss.dark._song
	check(song != null and song.playing and song.stream.get(&"loop") == true, "the song from the roof speaker goes round until the fight is over")
	song.stop()
	await _test_song_talk()
	await _test_lash()
	await _test_wince()
	check(_boss.chair.lit == 3, "and his mother still remembers everything")
