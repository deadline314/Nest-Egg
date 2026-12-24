class_name AtroposLoopScenario
extends ThornFightScenario
## 裁的整場（NE-609）：玩家用真的輸入，照她當下的動作應對，打到她撤離。--play= 選打法：
##   nail 拉緊的最後一刻把她面前的釘子打到她身後
##   back 繞到她背後，把她打進線裡
##   half 故意讓一疊貨只剩一截，等她回來做完
##   body 站在正面一直射她的身體
## --slip= 每一次拉線有多少機會沒把握住（0～1，像真人一樣失手），--seconds= 最長秒數，--hp= 玩家體力，--weak=visor 讓這個部位只剩一下就壞（拍壞掉的畫面用），--from=2 直接從停電後開始（錄影用），--stop=1 第一段結束就停。每次扣血與換狀態邊跑邊寫到 events.csv。

var _style := "nail"
var _seconds := 240.0
var _clock := 0.0
var _jump_in := 0.0
var _dash_wait := 0.0
var _aim := Vector2.INF
var _file: FileAccess
var _slip := 0.0
var _weak := &""
var _missing := false
var _was_busy := false


func run() -> void:
	seed(609)
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	var from := 1
	var life := 0
	var stop := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):
			_style = arg.trim_prefix("--play=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--weak="):
			_weak = StringName(arg.trim_prefix("--weak="))
		elif arg.begins_with("--slip="):
			_slip = float(arg.trim_prefix("--slip="))
		elif arg.begins_with("--from="):
			from = int(arg.trim_prefix("--from="))
		elif arg.begins_with("--hp="):
			life = int(arg.trim_prefix("--hp="))
		elif arg.begins_with("--stop="):
			stop = arg.trim_prefix("--stop=") == "1"
	if from >= 2:
		GameState.set_flag(AtroposBoss.MIDPOINT, true)
		GameState.set_flag(AtroposBoss.DEPARTED, true)
	level = Level.new()
	level.configure(load("res://data/levels/ch4_factory_cleaning.tres") as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	AimInput.set_virtual_gamepad(player, true)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is AtroposBoss:
			_boss = node
	if _boss == null:
		failures += 1
		await finish()
		return
	if level.hud != null and level.hud.quest_guidance != null:
		level.hud.quest_guidance.visible = false
	player.loadout.equip(load("res://data/weapons/pistol.tres") as WeaponData)
	if life > 0:
		player.health.setup(life, 0.6)
	_file = FileAccess.open(out_dir.path_join("events.csv"), FileAccess.WRITE)
	_file.store_line("time,who,amount,source,part,state,move,player_x,boss_x,caught,won")
	var her := _boss as AtroposBoss
	her.fsm.state_changed.connect(func(_was: StringName, to: StringName) -> void: _log("state", 0, &"", &"", to))
	player.hurtbox.hit_received.connect(func(info: DamageInfo) -> void: _log("player", info.amount, info.source_id, info.part, her.fsm.current))
	her.hurtbox.hit_received.connect(func(info: DamageInfo) -> void: _log("body", info.amount, info.source_id, info.part, her.fsm.current))
	if not _weak.is_empty():
		her.wear_part(_weak, her._parts_by_id[_weak].health.current - 1, &"scenario")
	for part in her.hurtbox.parts:
		part.hit_received.connect(func(info: DamageInfo) -> void: _log("part", info.amount, info.source_id, info.part, her.fsm.current))
	await wait(TITLE_CARD_TIME)
	get_tree().physics_frame.connect(_record)
	player.teleport_to(Vector2(780.0, 320.0))
	var ended := "時間到"
	while _clock < _seconds:
		if not is_instance_valid(her) or her.is_queued_for_deletion() or GameState.has_flag(AtroposBoss.RETREAT):
			ended = "她撤走了"
			break
		if player.is_dead():
			ended = "玩家倒下"
			break
		if stop and her.fsm.is_in(&"work_hold"):
			ended = "第一段結束"
			break
		_think(her)
		await get_tree().physics_frame
		_clock += get_physics_process_delta_time()
	_release()
	_set_action(&"shoot", false)
	get_tree().physics_frame.disconnect(_record)
	print("[AtroposLoop] %s：%.1f 秒，%s；玩家被扣 %d" % [_style, _clock, ended, player.health.max_health - player.health.current])
	if is_instance_valid(her):
		print("[AtroposLoop] 夾住 %d、贏 %d、輸 %d、尺 %.0f%%、面罩 %.0f%%、貨 %d" % [her._caught, her._won, her._lost, her.part_ratio(&"ruler") * 100.0, her.part_ratio(&"visor") * 100.0, her.goods.size()])
	await _hold(1.0)
	for action: StringName in [&"aim_right", &"aim_left", &"aim_down", &"aim_up"]:
		Input.action_release(action)
	_file.close()
	Story.auto_skip = false
	await finish()


func _log(who: String, amount: int, source: StringName, part: StringName, state: StringName) -> void:
	var her := _boss as AtroposBoss
	if is_instance_valid(her):
		_file.store_line("%.2f,%s,%d,%s,%s,%s,%s,%.0f,%.0f,%d,%d" % [_clock, who, amount, source, part, state, her.current_move(), player.global_position.x, her.global_position.x, her._caught, her._won])
		_file.flush()


func _record() -> void:
	if not is_instance_valid(_boss):
		return
	var aim := (_aim_at() - player.muzzle_position()).normalized()
	for pair: Array in [[&"aim_right", aim.x], [&"aim_left", -aim.x], [&"aim_down", aim.y], [&"aim_up", -aim.y]]:
		if float(pair[1]) > 0.01:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])


func _aim_at() -> Vector2:
	return _aim if _aim != Vector2.INF else _boss.hurtbox.center() + Vector2(0, -6)


## 一格的應對：站哪裡、要不要跳、瞄哪裡、開不開槍。
func _think(her: AtroposBoss) -> void:
	var delta := get_physics_process_delta_time()
	_jump_in -= delta
	_dash_wait -= delta
	_aim = Vector2.INF
	var x := player.global_position.x
	var side := signf(x - her.global_position.x + 0.1)
	var gap := absf(x - her.global_position.x)
	var goal := x
	var fire := false
	var kick := false
	var duck := false
	if her.frame.is_busy() and not _was_busy:
		_missing = randf() < _slip
	_was_busy = her.frame.is_busy()
	if her.fsm.is_in(&"work_hold") or her.fsm.is_in(&"work_retreat"):
		pass
	elif her.phase == 1:
		if her.line.active and her.fsm.is_in(&"act"):
			match her.line.shape:
				AtroposLine.Shape.HIGH:
					duck = true
				AtroposLine.Shape.LOW:
					if gap < 125.0 and player.is_on_floor():
						_jump_in = 0.3
				AtroposLine.Shape.BOTH:
					if gap < 75.0:
						_dash()
						goal = x - side * 60.0
		elif her.line.active and her.line.shape == AtroposLine.Shape.HIGH:
			duck = her._windup_amount() > 0.6
		else:
			fire = her._open
		if _style == "body":  # 只會射：不看線的高低
			duck = false
			_jump_in = 0.0
			_dash_wait = 0.0
			goal = x
			fire = true
	elif _style == "body":
		goal = her.global_position.x + side * 110.0 if gap < 90.0 or gap > 160.0 else x
		fire = true
		if her.frame.is_busy() and her.frame.contains_x(x, -10.0):
			goal = _way_out(her, x)
	elif her.frame.is_busy() and _missing:
		goal = _way_out(her, x)
	elif her.frame.is_busy() and her._kind() == &"finish" or her._is_going_back():
		goal = her.global_position.x - her.facing * (34.0 if her.frame.is_taut() else 60.0)
		kick = her.frame.is_taut() and her.frame.time_left() < 0.62
	elif her.frame.is_busy():
		var left := her.frame.time_left()
		match _style:
			"back":
				if left > 1.5:
					goal = her.global_position.x + side * 46.0
				elif not her._in_front(x):
					goal = her.global_position.x - her.facing * 34.0
					kick = left < 0.66
				else:
					goal = her.global_position.x - side * 70.0
					if gap < 44.0:
						_dash()
			"half" when her._caught < 3 and _cuts_half(her):
				goal = _way_out(her, x)
			_:
				var near := her.frame.nails[0] if absf(her.frame.nails[0].global_position.x - her.global_position.x) < absf(her.frame.nails[1].global_position.x - her.global_position.x) else her.frame.nails[1]
				goal = near.global_position.x + side * 58.0
				if her.frame.is_committed():
					_aim = near.global_position + Vector2(0, -12)
					fire = left > 0.16 and (near.global_position.x - x) * side < 0.0
					if left < 0.1:
						_dash()
						goal = x + side * 60.0
	elif her._staggered or her.is_looking_down():
		fire = true
		goal = her.global_position.x + side * 80.0
	elif _style == "half" and her._caught < 3 and _whole_stack(her, x) != null:
		var stack := _whole_stack(her, x)
		goal = stack.global_position.x + stack.size.x * 0.5 - 70.0
	else:
		goal = her.global_position.x + side * 120.0 if gap < 90.0 or gap > 170.0 else x
	if her.fsm.is_in(&"act") and her.current_move() == &"lane_lunge" and gap < 90.0 and player.is_on_floor():
		_jump_in = 0.38
	_step_to(clampf(goal, 672.0, 1384.0), x)
	_set_action(&"move_down", duck)
	_set_action(&"reload", not fire and Engine.get_physics_frames() % 60 < 4 and her.fsm.is_in(&"idle"))
	_set_action(&"melee", kick and Engine.get_physics_frames() % 20 < 4)
	_set_action(&"shoot", fire and Engine.get_physics_frames() % 11 < 5)


## 離玩家最近、還完整的一疊。
func _whole_stack(her: AtroposBoss, x: float) -> AtroposGoods:
	var best: AtroposGoods = null
	for stack in her.goods:
		if stack.ratio() > 0.95 and (best == null or absf(stack.global_position.x - x) < absf(best.global_position.x - x)):
			best = stack
	return best


## 這一框的邊會不會剛好落在某一疊中間。
func _cuts_half(her: AtroposBoss) -> bool:
	var rect := her.frame.area()
	for stack in her.goods:
		for edge: float in [rect.position.x, rect.end.x]:
			if edge > stack.global_position.x + 8.0 and edge < stack.global_position.x + stack.size.x - 8.0:
				return true
	return false


func _way_out(her: AtroposBoss, x: float) -> float:
	var rect := her.frame.area()
	return rect.position.x - 22.0 if x < rect.get_center().x else rect.end.x + 22.0


func _dash() -> void:
	if _dash_wait <= 0.0:
		_dash_wait = 0.6


func _step_to(goal: float, x: float) -> void:
	var side := signf(goal - x) if absf(goal - x) > 6.0 else 0.0
	_set_action(&"move_left", side < 0.0)
	_set_action(&"move_right", side > 0.0)
	_set_action(&"dash", _dash_wait > 0.5)
	if side != 0.0 and player.is_on_floor() and _blocked(side) and _jump_in < -0.05:
		_jump_in = 0.3
	_set_action(&"jump", _jump_in > 0.0)
