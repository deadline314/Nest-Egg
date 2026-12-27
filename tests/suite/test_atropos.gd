class_name AtroposSuite
extends EnemySuiteBase
## 清理隊長裁（NE-609）在正式的清掃工作廊：線先看得到範圍才擦、釘子打得動、她自己待在線裡才往下走、
## 正面的子彈她閃得開、做到一半的她會回去做完、尺與面罩壞了各有好處和代價、停電後三次交手、死掉從頭來。

const LEVEL_PATH := "res://data/levels/ch4_factory_cleaning.tres"
const FLOOR := 320.0

var _level: Level
var _boss: AtroposBoss
var _cells: Array = []


func run() -> void:
	await _open()
	_test_spawn()
	await _test_body_goes_nowhere()
	await _test_front_and_back()
	await _test_wire_warns_then_erases()
	await _test_nail_moves_the_line()
	await _test_pushed_in_from_behind()
	await _test_unfinished_business()
	await _test_broken_parts()
	await _close()
	await _open()
	check(_boss._caught == 0 and _boss.phase == 0 and not _boss.is_part_broken(&"ruler") and _boss.goods.size() == 4, "after a defeat the whole fight starts over, parts and goods included")
	await _test_handoff_and_dark()
	await _test_exchanges()
	await _close()
	await _test_saved_between()


func _open() -> void:
	Story.auto_skip = true
	_level = await start_level(load(LEVEL_PATH) as LevelData)
	_level.player.health.setup(200, 0.0)
	_boss = null
	for node in _level.get_tree().get_nodes_in_group(&"enemies"):
		if node is AtroposBoss and not node.is_queued_for_deletion():
			_boss = node
	EventBus.boss_cells_changed.connect(_on_cells)
	await physics_frames(4)


func _close() -> void:
	EventBus.boss_cells_changed.disconnect(_on_cells)
	await end_level(_level)


func _on_cells(left: float, total: int, _label: String) -> void:
	_cells = [left, total]


func _stand(x: float) -> void:
	_level.player.teleport_to(Vector2(x, FLOOR))
	_level.player.velocity = Vector2.ZERO


## x 那裡的貨先拿掉，不擋人也不留下做到一半的。
func _clear_near(x: float) -> void:
	for stack in _boss.goods:
		if absf(stack.global_position.x + stack.size.x * 0.5 - x) < 60.0:
			stack.erase(-INF, INF)


## 她站在 x、面向 side、待機，前一招不留東西。
func _settle(x: float, side: int) -> void:
	_boss.frame.stow()
	_boss._unfinished = null
	_boss._staggered = false
	_boss.fsm.transition(&"idle")
	_boss.global_position = Vector2(x, FLOOR)
	_boss.velocity = Vector2.ZERO
	_boss.facing = side
	_boss._behind_for = 0.0
	_boss._stumble_rest = 0.0
	_boss._front_hits = 0


func _use(id: StringName) -> void:
	_boss._move_id = id
	_boss.fsm.transition(&"act")


## 從 side 那一側打過來的一下。
func _strike(box: Hurtbox, side: float, amount := 1, bullet := false) -> void:
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, &"test")
	info.is_projectile = bullet
	info.ignore_invulnerability = true
	info.origin = _boss.global_position + Vector2(side * 60.0, -30.0)
	info.knockback = Vector2(-side * 40.0, 0.0)
	box.receive(info)


func _part(id: StringName) -> Hurtbox:
	for box: Hurtbox in _boss.hurtbox.parts:
		if box.part_id == id:
			return box
	return null


func _until(condition: Callable, frames_max: int) -> bool:
	for i in frames_max:
		if condition.call():
			return true
		await physics_frames(1)
	return condition.call()


func _test_spawn() -> void:
	check(_boss != null and _boss.fsm.is_in(&"dormant") and _boss.goods.size() == 4, "one captain sleeps among her four stacks")
	check(_boss._low < _boss.goods[0].global_position.x and _boss.goods[-1].global_position.x + _boss.goods[-1].size.x < _boss._high, "every stack is inside the ground she works")
	for id in _boss.pattern.moves:
		check(id in [&"lane_lunge", &"signal_burst", &"frame", &"finish", &"duel"], "every move is one of hers: %s" % id)
	for scene: String in [str(_boss.pattern.hooks["unfinished_scene"])]:
		check(Story.has_scene(StringName(scene)), "her line about the unfinished stack exists: %s" % scene)


## 打身體不會往下走，體力也不會少；場上沒有血條，只有還要幾次。
func _test_body_goes_nowhere() -> void:
	var bars: Array = []
	var note := func(_name: String, amount: int) -> void: bars.append(amount)
	EventBus.boss_started.connect(note)
	_stand(870.0)
	check(await wait_state(_boss, &"idle", 400), "she wakes when Rin comes near")
	EventBus.boss_started.disconnect(note)
	check(bars == [0] and _cells == [4.0, 4], "she shows a name and four cells, no health bar (%s, %s)" % [bars, _cells])
	_settle(1000.0, -1)
	for i in 60:
		_boss._stumble_rest = 1.0
		_strike(_boss.hurtbox, 1.0, 9)
	check(_boss.health.current == _boss.health.max_health and _boss.phase == 0 and _boss._caught == 0, "sixty hits on her back lead nowhere")


## 她看著的那一面：子彈過去、近戰被尺擋下；背後打得到，會往前踉蹌。
func _test_front_and_back() -> void:
	_boss.data = _boss.data.duplicate() as EnemyData
	_boss.data.attack_cooldown = 1000.0
	_settle(1000.0, -1)
	_stand(860.0)
	await physics_frames(3)
	check(_boss.is_watching() and _boss._bullets_pass, "she watches the muzzle in front of her")
	var hits := [0]
	var count := func(_info: DamageInfo) -> void: hits[0] += 1
	_boss.hurtbox.hit_received.connect(count)
	for box in _boss.hurtbox.parts:
		box.hit_received.connect(count)
	ProjectilePool.spawn(load("res://data/projectiles/pistol_shot.tres") as ProjectileSpec, Vector2(945.0, FLOOR - 36.0), Vector2.RIGHT, Combat.Team.PLAYER)
	var leaned := false
	for i in 40:
		await physics_frames(1)
		leaned = leaned or _boss._sway_left > 0.0
	check(leaned and hits[0] == 0, "a shot from the front goes past her as she leans away (%d hits)" % hits[0])
	_strike(_boss.hurtbox, -1.0)
	check(_boss.fsm.is_in(&"idle"), "a blow from the front does not move her")
	# 從背後：她還沒轉身
	_stand(1090.0)
	await physics_frames(4)
	check(_boss.facing == -1 and not _boss._bullets_pass, "she needs a moment to notice someone behind her")
	ProjectilePool.spawn(load("res://data/projectiles/pistol_shot.tres") as ProjectileSpec, Vector2(1070.0, FLOOR - 36.0), Vector2.LEFT, Combat.Team.PLAYER)
	check(await wait_state(_boss, &"yanked", 30) and hits[0] == 1, "a shot from behind lands and makes her stumble (%d hits)" % hits[0])
	_settle(1000.0, -1)
	_strike(_boss.hurtbox, 1.0, 1, true)
	await physics_frames(26)
	var nudged := 1000.0 - _boss.global_position.x
	check(nudged > 8.0 and nudged < _boss._gap(), "a bullet moves her one short step the way she was facing (%.0f)" % nudged)
	_settle(1000.0, -1)
	_strike(_boss.hurtbox, 1.0)
	await physics_frames(26)
	check(1000.0 - _boss.global_position.x > _boss._gap() + 6.0, "a kick sends her past where the near nail would be (%.0f)" % (1000.0 - _boss.global_position.x))
	_boss.hurtbox.hit_received.disconnect(count)
	for box in _boss.hurtbox.parts:
		box.hit_received.disconnect(count)
	await wait_state(_boss, &"idle", 120)
	_settle(1000.0, -1)
	_stand(1090.0)
	check(await _until(func() -> bool: return _boss.facing == 1, 90), "then she turns round")


## 線先拉在那裡至少兩秒，寬度就是會不見的範圍；時間到，裡面的人受傷、貨被切掉。
func _test_wire_warns_then_erases() -> void:
	var stack := _boss.goods[1]
	var at := stack.global_position.x + stack.size.x * 0.5
	_settle(at + 170.0, -1)
	_stand(at)
	_use(&"frame")
	var shown := 0
	var area := Rect2()
	for i in 400:
		await physics_frames(1)
		_stand(at)
		if _boss.frame.is_taut():
			shown += 1
			area = _boss.frame.area()
		elif shown > 0 and not _boss.frame.is_busy():
			break
	check(shown >= 120, "the wire stands taut for at least two seconds before it falls (%d frames)" % shown)
	check(area.size.x > 100.0 and area.has_point(Vector2(at, FLOOR - 5.0)), "it is strung around Rin (%s)" % area)
	check(_level.player.health.current == 200 - int(_boss.pattern.moves[&"frame"]["params"]["damage"]), "whoever is still inside is hit once (%d)" % _level.player.health.current)
	var left := stack.ratio() if is_instance_valid(stack) else 0.0
	check(left < 0.2, "and the stack inside is gone (%.2f)" % left)
	check(_boss._caught == 0, "she was outside")
	_level.player.health.setup(200, 0.0)
	await wait_state(_boss, &"idle", 240)


## 拉到最後一刻，把她面前的釘子打到她身後：她自己在線裡。
func _test_nail_moves_the_line() -> void:
	_clear_near(860.0)
	_settle(1000.0, -1)
	_stand(860.0)
	_use(&"frame")
	check(await _until(func() -> bool: return _boss.frame.is_committed(), 400), "her hands are on the wire for the last second")
	var nail := _boss.frame.nails[1]
	var before := nail.global_position.x
	check(before < _boss.global_position.x and not _boss.frame.contains_x(_boss.global_position.x), "she stands outside the near nail (%.0f, %.0f)" % [before, _boss.global_position.x])
	check(nail.hurtbox.global_position.y - AtroposNail.BOX.y > FLOOR - 24.0, "level fire passes over the nail; it takes a low shot or a kick")
	var info := DamageInfo.create(1, Combat.Team.PLAYER, &"test")
	info.knockback = Vector2(30.0, 0.0)
	for i in 2:   # 多打幾下線會一路拉到最右邊，把後面要用的貨也切掉
		nail.hurtbox.receive(info)
	await physics_frames(8)
	check(nail.global_position.x > before + 30.0 and _boss.frame.contains_x(_boss.global_position.x), "the nail slides and the line goes with it (%.0f -> %.0f)" % [before, nail.global_position.x])
	_stand(760.0)
	check(await _until(func() -> bool: return _boss._caught > 0, 120), "the line falls on her")
	check(_boss._caught == 1 and _boss.fsm.is_in(&"yanked") and _cells == [3.0, 4], "that counts once (%d, %s)" % [_boss._caught, _cells])
	await wait_state(_boss, &"idle", 300)


## 她在線外、背對著凜，被推一把就站進去了。
func _test_pushed_in_from_behind() -> void:
	_clear_near(860.0)
	_settle(1000.0, -1)
	_stand(860.0)
	_use(&"frame")
	await _until(func() -> bool: return _boss.frame.is_committed(), 400)
	_stand(1080.0)
	await physics_frames(12)
	check(_boss.facing == -1, "with both hands on the wire she does not turn at once")
	_strike(_boss.hurtbox, 1.0)
	check(await _until(func() -> bool: return _boss._caught == 2, 120), "a push from behind puts her inside her own line (%d)" % _boss._caught)
	await wait_state(_boss, &"idle", 300)


## 只切掉一半的貨：她會走回去、背對著凜把它做完；這時候讓她待在線裡，算兩次。
func _test_unfinished_business() -> void:
	_boss._need = 9
	var stack := _boss.goods[-1]
	stack.erase(stack.global_position.x, stack.global_position.x + stack.size.x * 0.5)
	check(stack.is_half_done(), "half a stack is left (%.2f)" % stack.ratio())
	_settle(1060.0, 1)
	_boss._unfinished = stack
	_stand(1090.0)
	check(await _until(func() -> bool: return _boss._kind() == &"finish" and _boss.fsm.is_in(&"act"), 600), "she walks back to finish it")
	var side := signf(stack.global_position.x + stack.size.x - _boss.global_position.x)
	check(_boss.facing == int(side) and not _boss.is_watching(), "and looks at nothing else (facing %d)" % _boss.facing)
	_stand(_boss.global_position.x - side * 60.0)
	var before := _boss._caught
	await _until(func() -> bool: return _boss.frame.is_taut() and _boss.frame.time_left() < 0.6, 400)
	check(_boss.facing == int(side), "Rin stands behind her the whole time and she never turns")
	_boss._stumble_rest = 0.0
	_strike(_boss.hurtbox, -side)
	check(await _until(func() -> bool: return _boss._caught > before, 120), "pushed into it, she goes with the last piece")
	check(_boss._caught == before + 3, "that is worth three (%d -> %d)" % [before, _boss._caught])
	await wait_state(_boss, &"idle", 300)
	check(_boss._unfinished == null, "and she lets it be")


## 壞掉的尺：站得更近，線卻更寬。壞掉的面罩：正面打得到她，但是線收得更快。
func _test_broken_parts() -> void:
	_settle(1000.0, -1)
	_boss.goods.clear()
	_stand(860.0)
	_use(&"frame")
	await _until(func() -> bool: return _boss.frame.is_taut(), 120)
	var width := _boss.frame.area().size.x
	var gap := _boss._gap()
	var span := _boss.frame.span
	_boss.break_part(&"ruler")
	_boss.break_part(&"visor")
	_settle(1000.0, -1)
	_use(&"frame")
	await _until(func() -> bool: return _boss.frame.is_taut(), 120)
	check(_boss._gap() < gap and _boss.frame.area().size.x > width * 1.2, "without the ruler she stands closer and strings it wider (%.0f -> %.0f)" % [width, _boss.frame.area().size.x])
	check(_boss.frame.span < span, "without the visor she hurries (%.1f -> %.1f)" % [span, _boss.frame.span])
	_settle(1000.0, -1)
	await physics_frames(3)
	check(not _boss.is_watching() and not _boss._bullets_pass, "and no longer sees the muzzle")
	for i in AtroposBoss.FLINCH_HITS:
		_strike(_boss.hurtbox, -1.0)
	check(_boss.fsm.is_in(&"yanked"), "shots from the front break her step")
	await wait_state(_boss, &"idle", 120)


## 夾滿次數：停手、等欄杆那邊的那一場；鷺離開以後燈滅、貨清光。
func _test_handoff_and_dark() -> void:
	_stand(870.0)
	await wait_state(_boss, &"idle", 400)
	var overrides: Array[StringName] = []
	var note := func(id: StringName, _profile: Resource, _fade: float) -> void: overrides.append(id)
	EventBus.lighting_override_requested.connect(note)
	var fighting := {}
	var watch := func(id: StringName, _value: Variant) -> void: fighting[id] = HudRules.boss_fight
	GameState.flag_changed.connect(watch)
	check(HudRules.boss_fight, "nobody can be talked to while she is still fighting")
	EnemyEntrance.enabled = true
	_boss._catch(4)
	check(_boss.fsm.is_in(&"yanked"), "the last one is shown before anything else happens")
	check(await _until(func() -> bool: return GameState.has_flag(AtroposBoss.MIDPOINT), 240), "then she stops and the talk at the railing may begin")
	check(await _until(func() -> bool: return GameState.has_flag(AtroposBoss.DEPARTED) and _boss.phase == 1, 1200), "after Egret has gone the second half starts")
	Story.auto_skip = false  # 這一段要說話（ST-98）
	check(await _until(func() -> bool: return _boss.beat() != null, 300) and not _boss._dark, "she cuts the lamps before it goes dark")
	check(await _until(func() -> bool: return Story.bubbles_showing(), 120) and _boss._cut_lamps.is_empty(), "they talk before she touches a lamp (ST-98)")
	check(await _until(func() -> bool: return not _boss._cut_lamps.is_empty(), 700) and not _boss._dark, "the lamps go out one by one")
	check(await _until(func() -> bool: return _boss.line.active, 300), "then the wire is strung in the dark")
	await physics_frames(2)
	check(_boss.line._start.distance_to(_boss.hand_point(&"hand_front")) < 6.0 and _boss.line._foot.distance_to(_boss.hand_point(&"foot_front")) < 6.0,
			"she holds the high wire and stands on the low one")
	check(WorldLayers.MAP_BUBBLES > WorldLayers.IN_THE_DARK and WorldLayers.BLACKOUT > WorldLayers.WORLD_PROMPTS, "her words can be read in the dark")
	var over: bool = await _until(func() -> bool: return _boss.beat() == null, 900)
	check(not Story.bubbles_showing(), "nobody is still talking when the fight goes on")
	Story.auto_skip = true
	check(over and _boss._opening == &"duel" and not _boss.line.active, "then she strings the wire, and the duel is her first move")
	EnemyEntrance.enabled = false
	_boss._opening = &""
	_boss._opening_slow = 1.0
	check(_boss.goods.is_empty() and overrides.has(AtroposBoss.DARK), "the lights go out and nothing is left to hide behind")
	check(fighting.get(AtroposBoss.MIDPOINT) == false, "Egret can be spoken to again if the talk at the railing was put off")
	check(HudRules.boss_fight, "the second half is a fight again")
	GameState.flag_changed.disconnect(watch)
	EventBus.lighting_override_requested.disconnect(note)
	check(await wait_state(_boss, &"idle", 400) and _cells == [3.0, 3], "three exchanges are left (%s)" % [_cells])


## 三次交手：高的線蹲下、低的線跳過、兩條一起衝過去；站著不動會中，第一次留一口氣；躲過之後打中她的背才算。
func _test_exchanges() -> void:
	_boss.data = _boss.data.duplicate() as EnemyData
	_boss.data.attack_cooldown = 1000.0
	var player := _level.player
	player.health.setup(3, 0.0)
	_settle(900.0, 1)
	_stand(1100.0)
	_boss._move_id = &"duel"
	_boss._start_move()
	check(_boss.line.shape == AtroposLine.Shape.HIGH, "the first line is strung high")
	_stand(_boss._low - 40.0)
	check(not _boss._custom_move_usable(&"duel", &"duel"), "nobody outside her ground is challenged")
	_stand(1100.0)
	check(_boss._custom_move_usable(&"duel", &"duel"), "inside it she is ready")
	check(await _until(func() -> bool: return _boss._lost == 1, 240) and player.health.current == 1, "standing still costs an exchange but the first one never kills (%d left)" % player.health.current)
	check(not _boss._open and _boss._won == 0, "she gives nothing away after a hit")
	player.health.setup(200, 0.0)
	var shapes: Array[int] = []
	for i in 3:
		await wait_state(_boss, &"idle", 400)
		_settle(900.0, 1)
		_stand(1100.0)
		_boss._move_id = &"duel"
		_boss._start_move()
		shapes.append(_boss.line.shape)
		# 躲的動作：高的用姿勢，另外兩種直接離開線的高度。
		if _boss.line.shape == AtroposLine.Shape.HIGH:
			PadInput.press(&"move_down")
		for k in 300:
			await physics_frames(1)
			if _boss.line.shape == AtroposLine.Shape.LOW and _boss.fsm.is_in(&"act") and not _boss._passed:
				player.global_position.y = FLOOR - 60.0
				player.velocity.y = 0.0
			elif _boss.line.shape == AtroposLine.Shape.BOTH and _boss.fsm.is_in(&"act") and not _boss._passed:
				player.health.grant_invulnerability(0.1)
			if _boss._open:
				break
		PadInput.release(&"move_down")
		check(_boss._open and _boss._lost == 1, "exchange %d is dodged and she overshoots with her back turned" % (i + 1))
		_strike(_boss.hurtbox, -signf(_boss.velocity.x if _boss.velocity.x != 0.0 else float(_boss.facing)))
		check(_boss._won == i + 1, "a hit now wins it (%d)" % _boss._won)
	check(shapes == [AtroposLine.Shape.HIGH, AtroposLine.Shape.LOW, AtroposLine.Shape.BOTH], "each exchange asks for a different answer (%s)" % [shapes])
	check(await _until(func() -> bool: return GameState.has_flag(AtroposBoss.RETREAT), 900), "after the third she leaves by the shutter")
	await physics_frames(3)
	check(not is_instance_valid(_boss) or _boss.is_queued_for_deletion(), "alive, and gone")


## 舊存檔與打到一半重來：鷺走了以後直接是停電的那一段；已經撤走就不再出現。
func _test_saved_between() -> void:
	Story.auto_skip = true
	var level_data := load(LEVEL_PATH) as LevelData
	_level = await start_level(level_data)
	GameState.set_flag(AtroposBoss.MIDPOINT, true)
	GameState.set_flag(AtroposBoss.DEPARTED, true)
	for retreated in [false, true]:
		if retreated:
			GameState.set_flag(AtroposBoss.RETREAT, true)
		var again := _level._create_enemy(load("res://data/enemies/atropos.tres") as EnemyData)
		again.position = Vector2(1032.0, FLOOR)
		_level._entities.add_child(again)
		await physics_frames(2)
		if retreated:
			check(not is_instance_valid(again) or again.is_queued_for_deletion(), "once she has left she stays away")
		else:
			var she := again as AtroposBoss
			check(she.phase == 1 and she.goods.is_empty() and she._won == 0, "a save made after Egret left starts in the dark with three exchanges")
			again.queue_free()
			await physics_frames(2)
	await end_level(_level)
