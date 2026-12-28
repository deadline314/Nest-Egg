class_name WatchdogLoopScenario
extends WatchdogFightScenario
## 看門狗的整場（NE-606）：玩家用真的輸入，照牠當下的動作應對。--play= 選打法：
##   wrap 引牠從梁上撲過去、再從底下鑽回來，繞滿三圈後打頸圈
##   第二段：站在梁上不動，等牠走遠了再射底座。第三段：往門口跑，牠到門下時射斷第二個鉤子，打背上的電源。
##   stay 一直站在梁上，看牠跳回來時鍊子鬆開
##   leg 同 wrap，但牠的前腳一開始就壞了（第一下撲不上橫梁）
##   early 同 wrap，但鐵捲門一到就射下來，再去拉回來
##   camp 賴在梁上不停開槍，兩段都是（看牠怎麼把她弄下來）
##   whistle 蹲著走過睡著的牠，拿桌上的哨子，吹了之後關電源箱
##   booth 帶著第三段的進度在電話亭醒來，站著不動（看鏡頭先看一眼牠的樣子）
## --seconds= 最長秒數。扣血、圈數與換段寫到 events.csv。

var _style := "wrap"
var _seconds := 90.0
## 打到第幾段開始就停（1＝頸圈扯掉為止）。
var _until := 3
## 從第幾段開始（0＝第一段）。
var _from := 0
var _shoot_wait := 0.0
## 看過牠在底座前面煞住。
var _braked := false
var _log_lines: PackedStringArray = ["time,what,value,state,move,player_x,dog_x,player_y,dog_y"]


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):
			_style = arg.trim_prefix("--play=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--from="):
			_from = int(arg.trim_prefix("--from="))
		elif arg.begins_with("--until="):
			_until = int(arg.trim_prefix("--until="))
	seed(_seed)
	Enemy.activation_culling_enabled = false
	GameState.start_new_run(GameState.difficulties[_difficulty])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(200, 0.6)
	player.loadout.refill_all()
	player.global_position.x = (START_TILE if _style in ["wrap", "stay", "leg", "early", "camp", "crate"] else 20.0) * 16.0
	snap_camera()
	AimInput.set_virtual_gamepad(player, true)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Watchdog:
			_dog = node
		else:
			node.queue_free()
	var dog := _dog as Watchdog
	if dog == null or dog.chain == null:
		push_error("[WatchdogLoop] 倉庫裡找不到看門狗，或牠旁邊沒有橫梁")
		await finish()
		return
	if _style == "whistle":
		player.global_position.x = 43.0 * 16.0
		snap_camera()
	elif _style == "booth":
		player.global_position.x = 5.5 * 16.0
		snap_camera()
		dog.restore_state({"phase": 1, "broken": ["collar", "gun_arm"], "dock": 1, "sees": false, "spared": false})
	elif _from > 0:
		dog.restore_state({"phase": _from, "broken": ["collar"], "dock": 2 if _from > 1 else 0, "sees": false, "spared": false})
	dog.chain.tightened.connect(func(n: int) -> void: _mark("tight", n))
	dog.chain.slipped.connect(func(n: int) -> void: _mark("slip", n))
	player.health.damaged.connect(func(info: DamageInfo) -> void: _mark("hurt:%s" % info.source_id, player.health.current))
	dog.fsm.state_changed.connect(func(_a: Variant, _b: Variant = null) -> void: _mark("state", 0))
	var phase := 0
	if _style == "leg":
		dog.fsm.state_changed.connect(func(_a: Variant, _b: Variant = null) -> void: dog.break_part.call_deferred(&"front_leg"))
	while _elapsed < _seconds and is_instance_valid(dog) and dog.phase < _until and not dog.is_dying() and not dog.is_spared():
		await get_tree().physics_frame
		_elapsed += get_physics_process_delta_time()
		if _style == "whistle":
			_play_whistle(dog)
		elif _style != "booth":
			_play_fight(dog)
		if Engine.get_physics_frames() % 12 == 0:
			_mark("t", dog.chain.half_turns)
	if is_instance_valid(dog):
		phase = 3 if dog.is_dying() else dog.phase
	_release_all()
	_mark("end", phase)
	if _style == "whistle":
		Story.auto_skip = false
		await wait(16.0)  # 後門裡的守衛聊到牠
	await wait(2.0)
	var file := FileAccess.open(out_dir.path_join("events.csv"), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_log_lines))
	print("[WatchdogLoop] %s：%.1f 秒，走到第 %d 段，扣血 %d" % [_style, _elapsed, phase + 1, 200 - player.health.current])
	await finish()


func _mark(what: String, value: int) -> void:
	if is_instance_valid(_dog):
		_log_lines.append("%.2f,%s,%d,%s,%s,%.0f,%.0f,%.0f,%.0f" % [_elapsed, what, value, _dog.fsm.current, _dog.current_move(), player.global_position.x, _dog.global_position.x, player.global_position.y, _dog.global_position.y])


func _play_fight(dog: Watchdog) -> void:
	if _style == "camp" and dog.phase < 2:
		_play_camp(dog)
		return
	if _style == "crate" and _drop_crate(dog):
		return
	match dog.phase:
		0: _play_wrap(dog)
		1: _play_quiet(dog)
		_: _play_run(dog)


## 照平常繞梁，牠經過頭上那個吊箱底下時把箱子射下來。
func _drop_crate(dog: Watchdog) -> bool:
	for node in get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		var crate := node as SuspendedLoad
		if crate.is_hanging() and absf(crate.global_position.x - dog.chain.beam_x()) < 120.0 and absf(dog.global_position.x - crate.global_position.x) < 36.0 \
				and not dog.fsm.is_in(&"dormant"):
			_press_move(0.0, false)
			_aim(crate.cargo_center(), fmod(_elapsed, 0.2) < 0.1)
			return true
	return false


func _play_whistle(dog: Watchdog) -> void:
	var whistle := dog.whistle
	var px := player.global_position.x
	var goal := whistle.global_position.x
	if whistle.taken:
		goal = whistle._cut.global_position.x
	var left := goal - px
	var wall := absf(left) > 14.0 and absf(player.velocity.x) < 20.0 and px < 740.0 and not dog.is_stirring()
	_set_action(&"jump", wall or not player.is_on_floor() and player.velocity.y < 0.0)
	_set_action(&"move_down", not whistle.blown and not wall)
	_press_move(left if absf(left) > 5.0 and not dog.is_stirring() else 0.0, false)
	var use := absf(left) <= 14.0
	if whistle.taken and not whistle.blown:
		use = fmod(_elapsed, 1.0) < 0.2
	_set_action(&"interact", use)


func _play_wrap(dog: Watchdog) -> void:
	var beam := dog.chain.beam_x()
	var side := dog.chain.side_of(dog.global_position.x)
	var px := player.global_position.x
	var on_beam := player.is_on_floor() and player.global_position.y < dog.chain.beam_top() + 6.0
	var kind := StringName(dog._move().get("kind", &""))
	var acting := dog.fsm.is_in(&"act")
	var goal := px
	var jump := false
	var drop := false
	if dog.chain.is_caught():
		goal = beam + 26.0  # 站到梁的右端，從上面打頸圈
		jump = not on_beam and absf(px - beam) < 54.0
	elif on_beam and _style != "stay" and kind == &"over" and dog.fsm.is_in(&"windup") and dog._telegraph_left < 0.18 \
			and (dog._fell_short or not dog.is_part_broken(Watchdog.LEG)):
		drop = true  # 牠要撲過來了：從梁上漏下去，讓牠從頭上過
	elif on_beam or player.global_position.y < dog.chain.beam_top() + 6.0:
		goal = beam
	else:
		var here := 1 if px >= beam else -1
		if acting and kind == &"over":
			here = -dog.facing  # 往牠剛離開的那一邊走
			side = dog.facing
		if here == side:
			goal = beam  # 同一邊：上梁
			jump = absf(px - beam) < 54.0
		elif (acting or dog.fsm.is_in(&"windup")) and kind == &"under":
			goal = beam + here * 30.0
			jump = acting or dog._telegraph_left < 0.15
		else:
			goal = beam + here * 62.0
	if _wave_close() or acting and kind == &"burst" and not on_beam:
		jump = true
	jump = not drop and (jump or not player.is_on_floor() and player.velocity.y < 0.0)
	_press_move(goal - px, false)
	_set_action(&"jump", jump or drop)
	_set_action(&"move_down", drop)
	_aim_collar(dog)


func _play_camp(dog: Watchdog) -> void:
	var left := dog.chain.beam_x() - player.global_position.x
	var up := player.global_position.y < dog.chain.beam_top() + 6.0
	if dog.chain.is_swinging() or not up and dog.fsm.is_in(&"act"):
		# 掉下來了：跑開，等橫梁停下來再爬回去。
		_set_action(&"jump", false)
		_set_action(&"shoot", false)
		_press_move(dog.chain.beam_x() - 130.0 - player.global_position.x, false)
		return
	_press_move(left if absf(left) > 6.0 else 0.0, false)
	_set_action(&"jump", not up and absf(left) < 54.0 and (player.is_on_floor() or player.velocity.y < 0.0))
	_aim(dog.dock.center() if dog.phase == 1 else dog.global_position + Vector2(0, -30), up and player.is_on_floor() and fmod(_elapsed, 0.5) < 0.1)


func _play_quiet(dog: Watchdog) -> void:
	var beam := dog.chain.beam_x()
	var px := player.global_position.x
	var up := player.global_position.y < dog.chain.beam_top() + 6.0
	if _from == 1 and not up:  # 直接從這一段開始：先走近讓牠醒，再爬上橫梁
		_press_move((dog.global_position.x if dog.fsm.is_in(&"dormant") else beam) - px, false)
		_set_action(&"jump", absf(beam - px) < 54.0 and (player.is_on_floor() or player.velocity.y < 0.0))
		return
	_press_move(beam - px if up else 0.0, false)
	_set_action(&"jump", false)
	_set_action(&"move_down", not up)
	_shoot_wait -= get_physics_process_delta_time()
	var ready := dog.fsm.is_in(&"idle") and dog.dock != null and dog.dock.center().x - dog.global_position.x > 150.0 and _shoot_wait <= 0.0
	if ready:
		_shoot_wait = 2.5
	var at := dog.dock.center() if dog.dock != null else Vector2.INF
	if at.is_finite() and dog.dock.state == WatchdogDock.State.LOOSE and (_style != "wrap" or _braked):
		at += Vector2(150.0, -32.0)  # 撞歪過一次就認得了：改打它後面的牆
	_braked = _braked or dog._sniff_left > 0.0
	_aim(at, _shoot_wait > 2.2)


func _play_run(dog: Watchdog) -> void:
	if dog.fsm.is_in(&"dormant"):
		_press_move(dog.global_position.x - player.global_position.x, false)  # 先走近讓牠醒
		return
	_set_action(&"move_down", false)
	var door := dog.shutter
	var px := player.global_position.x
	var dx := dog.global_position.x - door.global_position.x
	# 門永遠在她和狗中間；第一個鉤子到門邊就射斷，第二個等牠快跑到門下才射。
	var here := -1.0 if dx > 0.0 else 1.0
	var pinned := dog.fsm.is_in(&"pinned")
	if pinned:
		here = -dog.facing  # 電源在背後，翻過去打
	var left := door.global_position.x + here * 84.0 - px
	# 門放太早：去拉吊鍊，把它收回去。
	var pulling := not pinned and door.state == WatchdogShutter.State.DOWN
	if pulling:
		left = door._pull.global_position.x - px
	_set_action(&"interact", pulling and absf(left) < 14.0)
	_press_move(left, false)
	var blocked := absf(left) > 8.0 and absf(player.velocity.x) < 40.0
	var gap := dog.global_position.x - px
	var over_dog := absf(gap) < 100.0 and signf(gap) == signf(left) and absf(left) > 60.0
	_set_action(&"jump", blocked or over_dog or not player.is_on_floor() and player.velocity.y < 0.0)
	if pinned:
		for part in dog.hurtbox.parts:
			if part.part_id == Watchdog.POWER:
				_aim(part.center(), fmod(_elapsed, 0.3) < 0.15)
		return
	var first := not door.is_cut(0)
	var due := absf(left) < 40.0 and (first or _style == "early" and not dog._wary or absf(dx) < 120.0 and dog.velocity.x * dx < -8000.0 and not dog._wary \
			or dog.current_move() == &"dart" and dog.fsm.is_in(&"windup") and dog._telegraph_left < 0.2)
	_aim(door.hook_point(0 if first else 1), due and door.is_hanging() and fmod(_elapsed, 0.2) < 0.1)


func _aim(at: Vector2, fire: bool) -> void:
	if at.is_finite():
		_set_stick((at - player.muzzle_position()).normalized())
	_set_action(&"shoot", fire)


func _aim_collar(dog: Watchdog) -> void:
	var target := Vector2.INF
	for part in dog.hurtbox.parts:
		if part.part_id == Watchdog.COLLAR and dog.is_part_open(Watchdog.COLLAR):
			target = part.center()
	var open := target != Vector2.INF
	if not open:
		target = dog.global_position + Vector2(0, -30)
	_set_stick((target - player.muzzle_position()).normalized())
	_set_action(&"shoot", open and fmod(_elapsed, 0.3) < 0.15)
