class_name GatekeeperScenario
extends WatchdogFightScenario
## 守門人整場（NE-608）：玩家用真的輸入，照他現在的那一步應對。
## --play= 第二段讓他卡在哪一步（scan、pass、call），rude（第一段站在線內不動，看他把人推回去）、lunch（先打大鐘）、body（只對身體開槍）、damage（站著不打，每隔幾秒直接弄壞一處，看壞掉的樣子）、beats（不演登場，直接看兩段換階段；--again 看第二次的短版）；
## --phase=1、2 直接從那一段開始；--seconds= 最長秒數；--until= 打到第幾段開始就停。扣血與每一步寫到 events.csv。
## --sound：把聲音另存成 sound.wav（遠端錄的影片沒有聲音），紀錄裡印出它從影片的第幾格開始，剪的時候用 ffmpeg 合起來。

const HALL := "res://data/levels/ch3_gate_hall.tres"
const DAMAGE: Array[StringName] = [&"scanner", &"bar", &"bolt_low", &"bolt_high", &"comm"]
const DAMAGE_EVERY := 2.4
const STEP_PART: Dictionary[String, StringName] = {"scan": &"scanner", "pass": &"bar", "call": &"comm"}

var _style := "scan"
var _seconds := 90.0
var _until := 3
var _from := 0
var _rows: PackedStringArray = ["time,what,value,state,move,player_x,boss_x,player_y,lift"]
var _boss: JanusBoss
var _recorder: AudioEffectRecord
var _damaged := 0
var _next_damage := 0.0
var _calm := 0.0


func run() -> void:
	if OS.get_cmdline_user_args().has("--sound"):
		_recorder = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, _recorder)
		_recorder.set_recording_active(true)
		print("[Gatekeeper] 聲音從第 %d 格開始" % Engine.get_process_frames())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):
			_style = arg.trim_prefix("--play=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--until="):
			_until = int(arg.trim_prefix("--until="))
		elif arg.begins_with("--phase="):
			_from = int(arg.trim_prefix("--phase="))
	if _style == "beats":
		EnemyEntrance.enabled = false
	seed(_seed)
	Enemy.activation_culling_enabled = false
	GameState.start_new_run(GameState.difficulties[_difficulty])
	GameState.set_flag(&"ch3_janus_intro_seen", true, false)
	if _from > 0:
		GameState.set_flag(&"ch3_janus_shield_misses", 3, false)
	if _from > 1:
		GameState.set_flag(&"ch3_janus_comm_broken", true, false)
	if OS.get_cmdline_user_args().has("--again"):
		for at: int in [1, 2]:
			GameState.set_flag(StringName(BossBeat.SAW % ["janus", BossPattern.DEFAULT_SET, at]))
	level = Level.new()
	level.configure(load(HALL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(200, 0.6)
	player.loadout.refill_all()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is JanusBoss:
			_boss = node
	_dog = _boss
	if _boss == null:
		push_error("[Gatekeeper] 門禁大廳裡找不到守門人")
		await finish()
		return
	player.global_position.x = _boss.global_position.x - 230.0
	snap_camera()
	AimInput.set_virtual_gamepad(player, true)
	player.health.damaged.connect(func(info: DamageInfo) -> void: _mark("hurt:%s" % info.source_id, player.health.current))
	_boss.fsm.state_changed.connect(func(_a: Variant, _b: Variant = null) -> void: _mark("state", _boss.bolts_left))
	if OS.get_cmdline_user_args().has("--debug"):
		var boxes := _boss._parts_by_id.duplicate()
		boxes[&"body"] = _boss.hurtbox
		for id: StringName in boxes:
			(boxes[id] as Hurtbox).hit_received.connect(func(_info: DamageInfo) -> void: _mark("hit:%s" % id, 0))
			(boxes[id] as Hurtbox).hit_blocked.connect(func(_info: DamageInfo) -> void: _mark("blocked:%s" % id, 0))
	var phase := 0
	while _elapsed < _seconds and is_instance_valid(_boss) and _boss.phase < _until and not _boss.pin_pulled:
		await get_tree().physics_frame
		_elapsed += get_physics_process_delta_time()
		player.loadout.refill_all()
		phase = _boss.phase
		match phase:
			_ when _style == "lunch" and _boss.fsm.current != &"closing" and _play_lunch(): pass
			_ when _style == "body": _play_body()
			_ when _style == "damage": _play_damage()
			_ when _style == "beats": _play_beats()
			0: _play_queue()
			1: _play_forget()
			_: _play_closing()
		if Engine.get_physics_frames() % 12 == 0:
			_mark("t", _boss.straps_left)
	if is_instance_valid(_boss):
		phase = 3 if _boss.halted else _boss.phase
	_release_all()
	_set_action(&"interact", false)
	await wait(2.5)
	var file := FileAccess.open(out_dir.path_join("events.csv"), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_rows))
	print("[Gatekeeper] %s：%.1f 秒，走到第 %d 段，扣血 %d" % [_style, _elapsed, phase + 1, 200 - player.health.current])
	await finish()


## 錄影到秒數就直接結束程式，收尾只能放在這裡。
func _exit_tree() -> void:
	if _recorder == null:
		return
	_recorder.set_recording_active(false)
	var sound := _recorder.get_recording()
	if sound == null or sound.save_to_wav(out_dir.path_join("sound.wav")) != OK:
		push_error("[Gatekeeper] 聲音沒有存成 %s" % out_dir.path_join("sound.wav"))


func _mark(what: String, value: int) -> void:
	if is_instance_valid(_boss):
		_rows.append("%.2f,%s,%d,%s,%s,%.0f,%.0f,%.0f,%.2f" % [_elapsed, what, value, _boss.fsm.current, _boss.current_move(), player.global_position.x, _boss.global_position.x, player.global_position.y, _boss.gantry.lift])


func _shoot_part(id: StringName) -> void:
	var box: Hurtbox = _boss._parts_by_id.get(id)
	var open := box != null and _boss.is_part_open(id)
	if open:
		_set_stick((box.center() - player.global_position - Vector2(0.0, -40.0)).normalized())
	_set_action(&"shoot", open and fmod(_elapsed, 0.2) < 0.1)


## 先打三下大鐘；他去吃飯的時候直接打螺栓、爬上去扯通訊器。
func _play_lunch() -> bool:
	if _boss.phase == 2:
		return false
	var clock := _boss.hall.global_position + JanusHall.CLOCK_AT
	var px := player.global_position.x
	if _boss.hall.clock_hits < JanusHall.HITS:
		_press_move(0.0, false)
		_set_stick((clock - player.global_position - Vector2(0.0, -40.0)).normalized())
		_set_action(&"shoot", fmod(_elapsed, 0.3) < 0.15)
		return true
	if not _boss.is_resting():
		_set_action(&"shoot", false)
		return _boss.fsm.is_in(&"lunch")
	if _boss.phase == 0:
		var goal := _boss.global_position.x - _boss.facing * 90.0
		_press_move(goal - px if absf(goal - px) > 6.0 else 0.0, false)
		if absf(goal - px) <= 8.0:
			_shoot_part(&"bolt_low" if _boss.bolts_left == 2 else &"bolt_high")
		return true
	return false


func _play_damage() -> void:
	_press_move(0.0, false)
	if not _boss.is_awake() or _damaged >= DAMAGE.size() or _elapsed < _next_damage:
		return
	_next_damage = _elapsed + DAMAGE_EVERY
	var id := DAMAGE[_damaged]
	_damaged += 1
	_mark("break:%s" % id, 0)
	if id == &"comm":
		_boss._tear_comm()
	else:
		_boss._lose_part(id)
		_boss._on_part_broken(id)


## 螺栓打掉看第一段，歇一下再扯通訊器看第二段。
func _play_beats() -> void:
	_press_move(0.0, false)
	_set_stick(Vector2.RIGHT)  # 她看著他，不照滑鼠停的地方背對過去
	Story.auto_skip = false  # 換階段要說話（ST-98）
	EnemyEntrance.enabled = true
	_calm = _calm + get_physics_process_delta_time() if _boss.is_awake() and _boss.beat() == null else 0.0
	if _calm < 1.2:
		return
	_calm = 0.0
	if _boss.phase == 1:
		_boss._tear_comm()
	elif _boss.phase == 0:
		var id := JanusBoss.BOLTS[2 - _boss.bolts_left]
		_boss._lose_part(id)
		_boss._on_part_broken(id)


## 只站著對身體開槍，不管流程：要證明這樣過不了關。
func _play_body() -> void:
	_press_move(0.0, false)
	_set_stick((_boss.global_position - player.global_position + Vector2(0.0, -20.0)).normalized())
	_set_action(&"shoot", fmod(_elapsed, 0.2) < 0.1)


func _play_queue() -> void:
	var side := signf(player.global_position.x - _boss.anchor().x)
	var goal := _boss.anchor().x + side * 168.0
	if _style == "rude" and _elapsed < 12.0:
		goal = _boss.anchor().x + side * 100.0
	var passing := _boss.gantry.lift > 0.55
	if passing and _boss.facing == int(side):
		goal = _boss.anchor().x - side * 95.0  # 抬起來了：從底下跑過去
	elif passing:
		goal = _boss.anchor().x + side * 95.0
	_press_move(goal - player.global_position.x if absf(goal - player.global_position.x) > 6.0 else 0.0, false)
	if (player.global_position.x - _boss.global_position.x) * _boss.facing < -72.0:
		_shoot_part(&"bolt_low" if _boss.bolts_left == 2 else &"bolt_high")
	else:
		_set_action(&"shoot", false)


func _play_forget() -> void:
	var gantry := _boss.gantry
	var px := player.global_position.x
	var low := gantry.scan_height < 20.0
	var beam := _boss._strike.is_armed() or _boss._steps._strike.is_armed()
	if _boss.stuck_on == &"" and not _boss.is_resting():
		_set_action(&"interact", false)
		var side := signf(px - _boss.global_position.x)
		var goal := _boss.global_position.x + side * 130.0
		if _style == "call":
			goal = 724.0  # 把他引到高台旁邊再打
		_press_move(goal - px if absf(goal - px) > 14.0 else 0.0, false)
		_set_action(&"jump", beam and low)
		_set_action(&"move_down", not low and beam)
		if _style != "call" or _boss.global_position.x > 598.0:
			_shoot_part(STEP_PART.get(_style, &"scanner"))
		return
	_set_action(&"shoot", false)
	_set_action(&"move_down", false)
	var up := gantry.global_position.y - player.global_position.y
	if _boss.stuck_on == &"call":
		_climb_ledges(up)
		return
	var step := _boss.global_position.x + _boss.facing * (56.0 if _boss.stuck_on in [&"scan", &""] else 80.0)
	var goal := step if up < 60.0 else gantry.comm_point().x
	if up > 40.0 and _boss.stuck_on in [&"scan", &""] or up > 84.0:
		goal = gantry.comm_point().x
	_press_move(goal - px if absf(goal - px) > 5.0 else 0.0, false)
	var near := absf(step - px) < 16.0
	var ground := player.is_on_floor()
	var hop := near and ground and up < 60.0 and (_boss.stuck_on != &"pass" or gantry.lift < 0.15 or up > 20.0 and gantry.lift > 0.9)
	_set_action(&"jump", hop or not ground and player.velocity.y < 0.0 or beam and low and up < 10.0 or _boss.stuck_on == &"pass" and up > 78.0 and up < 112.0 and ground)
	_set_action(&"interact", up > 110.0 and absf(gantry.comm_point().x - px) < 20.0)


## 卡在叫號時門架上沒有東西可以踩：從旁邊的高台跳過去。
func _climb_ledges(up: float) -> void:
	var px := player.global_position.x
	var goal := 664.0 if up < 40.0 else 694.0 if up < 70.0 else _boss.gantry.comm_point().x
	_press_move(goal - px if absf(goal - px) > 5.0 else 0.0, false)
	var ground := player.is_on_floor()
	_set_action(&"jump", ground and (up < 40.0 and absf(goal - px) < 14.0 or up >= 40.0 and up < 110.0 and px < 705.0) or not ground and player.velocity.y < 0.0)
	_set_action(&"interact", up > 110.0 and absf(_boss.gantry.comm_point().x - px) < 20.0)


func _play_closing() -> void:
	var closing := _boss.closing
	var goal := _boss.global_position.x + (1.0 if closing.pushing == 1 else -1.0) * JanusClosing.SIDE_AT
	var px := player.global_position.x
	_press_move(goal - px if absf(goal - px) > 5.0 else 0.0, false)
	var low := _boss.gantry.scan_height < 20.0
	var swept := closing._strike.is_armed()
	_set_action(&"jump", swept and low)
	_set_action(&"move_down", swept and not low)
	_set_action(&"interact", closing.active and not swept)
	_set_action(&"shoot", false)
