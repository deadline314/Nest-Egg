class_name YongFightScenario
extends ScenarioBase
## 阿勇的整場（NE-607）：正式第二章二樓帳房，玩家用真的輸入（左右、跳、衝刺、開槍、近戰、互動）照他當下的動作應對，打到結束。
##   --play=field（預設）用場地：引他衝過頭踩結帳台、引他一棍砸進家具、近身推倒他舉的東西；body 只打身體；slip 帶著那張「清」去給他看
##   --route=cut／keep 第三段走哪條路；--difficulty=；--hp=玩家體力（預設打不死，只算受到多少傷害）；--weapon=
##   --front 不打，改成走過前室：聽兩個看門的聊天、看桌上那道溝（每 2 秒存一張）
##   --shots 每次換狀態存一張圖（檔名是秒數與狀態，看姿勢用）
##   --from=2／3 從那一段開始、--seconds= 最長秒數（錄影用）、--wall= 最多跑多少真實秒數
## 每次受傷與換段寫到 events.csv，最後印出每一段多久。這不是真人驗收；用法：
##   godot --headless --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=yong_fight [--play=body]

const LEVEL := "res://data/levels/ch2_ledger_office.tres"
const FRONT := "res://data/levels/ch2_ledger_front.tres"
const KEEP_DISTANCE := 112.0
const ENTRIES_WANTED := 7
const LEFT := 9.0 * 16.0
## 進入狀態多久之後才拍（動作做到一半才看得出來）。
const SHOT_AFTER := {&"windup": 0.55, &"settle": 0.6, &"pinned": 0.5, &"yanked": 0.3, &"reading": 1.0}
const RIGHT := 56.0 * 16.0

var _yong: YongBoss
var _style := "field"
var _route := "cut"
var _weapon := "pistol"
var _difficulty := 1
var _from := 1
var _limit := 360.0
var _wall := 100.0
var _life := 0
var _shots := false
var _clock := 0.0
var _taken := 0
var _last_hit := -10.0
var _shown: StringName = &""
var _dash_rest := 0.0
var _swing_rest := 0.0
var _jump_left := 0.0
var _marks: PackedStringArray = []
var _events: PackedStringArray = ["time,what,detail,state,move,player_x,player_y,boss_x,entries"]


func run() -> void:
	_read_args()
	seed(607)
	if OS.get_cmdline_user_args().has("--front"):
		await _walk_front()
		return
	Enemy.activation_culling_enabled = false
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[_difficulty])
	GameState.set_flag(&"ch2_slip_choice", "keep" if _style == "slip" else "unset", false)
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is YongBoss:
			_yong = node
	if _yong == null:
		push_error("[YongFight] 帳房裡找不到阿勇")
		await finish()
		return
	AimInput.set_virtual_gamepad(player, true)  # 用右搖桿瞄準，不動使用者的滑鼠
	player.loadout.equip(load("res://data/weapons/%s.tres" % _weapon) as WeaponData)
	player.health.setup(_life if _life > 0 else 9999, 0.6)
	player.health.damaged.connect(_on_player_damaged)
	if _route == "keep":  # 自動略過時選擇窗走預設（斷連），寫入的當下改成保留
		GameState.flag_changed.connect(func(flag: StringName, value: Variant) -> void:
			if flag == &"yong_link_choice" and value == "cut":
				GameState.set_flag(flag, "keep", false))
	_yong.fsm.state_changed.connect(func(_old: StringName, now: StringName) -> void: _note("state", now))
	if DisplayServer.get_name() != "headless":
		await wait(TITLE_CARD_TIME)
	if _from > 1:
		await _skip_ahead()
	var last := ""
	var started := Time.get_ticks_msec()
	while _clock < _limit and Time.get_ticks_msec() - started < _wall * 1000.0 and not _yong.is_subdued() and not player.is_dead():
		await get_tree().physics_frame
		if GameplayLock.is_locked():
			_release_all()
			continue
		var delta := get_physics_process_delta_time()
		_clock += delta
		_dash_rest -= delta
		_swing_rest -= delta
		_jump_left -= delta
		var now := "%s%d" % [_yong.stage, _yong.phase + 1 if _yong.stage == "fight" else 0]
		if _shots and _yong.fsm.current != _shown and _yong.fsm.time_in_state > SHOT_AFTER.get(_yong.fsm.current, 0.12):
			_shown = _yong.fsm.current
			capture("%05.1f-%s-%s" % [_clock, _shown, _yong.current_move()])
		if now != last:
			last = now
			_marks.append("%s %.1f 秒（受傷 %d）" % [now, _clock, _taken])
			_note("stage", now)
			print("YONG_FIGHT %s" % _marks[-1])
		_think()
		if Engine.get_physics_frames() % 600 == 0:
			print("YONG_FIGHT … %.0f 秒，%s／%s，帳本 %d 筆，受傷 %d" % [_clock, _yong.fsm.current, _yong.current_move(), _yong.ledger.entries, _taken])
	_release_all()
	if DisplayServer.get_name() != "headless":
		await wait(3.0)
	print("YONG_FIGHT play=%s route=%s difficulty=%s weapon=%s result=%s time=%.1f taken=%d" % [_style, _route, GameState.difficulty.id, _weapon,
			"subdued" if _yong.is_subdued() else ("player_down" if player.is_dead() else "not_finished"), _clock, _taken])
	print("YONG_FIGHT %s；帳本 %.0f%% 剩下 %.0f%%" % ["、".join(_marks), _yong.part_ratio(&"ledger") * 100.0, _yong.fight_left() * 100.0])
	if not out_dir.is_empty():
		var file := FileAccess.open(out_dir.path_join("events.csv"), FileAccess.WRITE)
		if file != null:
			file.store_string("\n".join(_events))
	AimInput.set_virtual_gamepad(player, false)
	Story.auto_skip = false
	await finish()


func _walk_front() -> void:
	Story.auto_skip = false  # 截圖工具預設略過劇情，這裡要看氣泡
	GameState.start_new_run(GameState.difficulties[_difficulty])
	level = Level.new()
	level.configure(load(FRONT) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	if DisplayServer.get_name() != "headless":
		await wait(TITLE_CARD_TIME)
	for step in 4:
		var goal: float = [9.5, 9.5, 27.0, 23.5][step] * 16.0
		if step == 2:
			player.teleport_to(Vector2(goal, player.global_position.y))
		for i in 120:
			var gap := goal - player.global_position.x
			_set_action(&"move_right", gap > 5.0 and not GameplayLock.is_locked())
			_set_action(&"move_left", gap < -5.0 and not GameplayLock.is_locked())
			_set_action(&"interact", step == 3 and i > 60 and i < 66)
			await get_tree().physics_frame
		capture("front-%02d" % step)
	_release_all()
	await finish()


func _read_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--play": _style = value
			"--route": _route = value
			"--weapon": _weapon = value
			"--difficulty": _difficulty = clampi(int(value), 0, GameState.difficulties.size() - 1)
			"--from": _from = int(value)
			"--seconds": _limit = float(value)
			"--hp": _life = int(value)
			"--shots": _shots = true
			"--wall": _wall = float(value)


func _skip_ahead() -> void:
	_yong._wake()
	while not _yong.fsm.is_in(&"idle"):
		await get_tree().physics_frame
	_yong.break_part(&"ledger")
	if _from > 2:
		_yong._lose_baton()
		_yong.finish_phase(&"table_down")


func _note(what: String, detail: String) -> void:
	_events.append("%.2f,%s,%s,%s,%s,%.0f,%.0f,%.0f,%d" % [_clock, what, detail, _yong.fsm.current, _yong.current_move(), player.global_position.x, player.global_position.y, _yong.global_position.x, _yong.ledger.entries])


func _on_player_damaged(info: DamageInfo) -> void:
	_taken += info.amount
	_last_hit = _clock
	_note("hurt", "%s %d" % [info.source_id, info.amount])


# ---------------------------------------------------------------------------
# 每一格的應對
# ---------------------------------------------------------------------------

func _think() -> void:
	var x := player.global_position.x
	var him := _yong.global_position.x
	var side := signf(x - him) if x != him else 1.0
	var gap := absf(x - him)
	var goal := x if gap > 86.0 and gap < 150.0 else him + side * KEEP_DISTANCE
	var aim := _yong.hurtbox.center()
	var fire := true
	var swing := false
	var use := false
	var kind := StringName(_yong._move().get("kind", &""))
	var coming := _yong.fsm.is_in(&"windup")
	if goal < LEFT or goal > RIGHT:
		goal = him - side * KEEP_DISTANCE  # 退到牆邊了：換到另一邊
	if _style != "body":
		match _yong.stage:
			"fight":
				if _yong.can_show_slip():
					goal = him + side * 40.0
					use = gap < 52.0
					fire = false
				elif _yong.fsm.is_in(&"reading"):
					goal = x
					fire = false
				elif _yong.phase == 0:
					if _yong.fsm.is_in(&"settle") or _yong.is_part_open(&"ledger"):
						aim = _yong._parts_by_id[&"ledger"].center()
						goal = him + side * 60.0
					elif _yong.plates.lit >= 0 and _yong.ledger.entries >= 3 and not coming:
						goal = _behind_plate(him)
						fire = _yong.ledger.entries < ENTRIES_WANTED
					else:
						fire = _yong.ledger.entries < ENTRIES_WANTED
				elif _yong.is_armed():
					goal = _bait_spot(him, side)
					fire = false
				elif _yong._load != null and coming:
					goal = him + side * 30.0
					swing = gap < 46.0
					fire = false
				elif _yong.next_piece() != null:
					goal = him + signf(_yong.next_piece().foot.x - him) * 80.0  # 擋在他要去的那一邊
					fire = false
	match _yong.stage:
		"cut_box":
			goal = _yong.isolation_box().global_position.x
			use = absf(x - goal) < 10.0
			fire = false
		"keep_first", "revived":
			var part: Hurtbox = _yong._parts_by_id[&"cell" if _yong.stage == "keep_first" else &"cover"]
			if _yong.is_part_open(part.part_id):
				aim = part.center()
				goal = x if gap > 40.0 and gap < 120.0 else him + side * 70.0
			elif _yong.fsm.is_in(&"recover"):
				goal = him - side * 60.0  # 他拳頭收不回來：繞到背後
			else:
				goal = him + side * 74.0
				fire = false
		"subdue":
			var cell := _yong.power_cell()
			if cell.enabled:
				goal = cell.global_position.x
				use = absf(x - goal) < 14.0
				fire = false
			else:
				goal = him + side * 74.0
	var fend := _yong.stage == "cut_box" and kind == &"slam" and (coming and _yong._telegraph_left < 0.3 or _yong.fsm.is_in(&"act"))  # 守著箱子：擋下拳頭再回去按
	_set_action(&"block", fend)
	# 躲：棍子與拳頭往後退；衝過來跳過去；紙飛來跳；抓人衝刺穿過。
	if fend:
		use = false
		fire = false
		goal = x
	elif (coming or _yong.fsm.is_in(&"act")) and kind == &"slam" and gap < 92.0 and _yong.stage != "cut_box":
		use = false
		goal = him + side * 150.0
		if gap < 60.0 or goal < LEFT or goal > RIGHT:
			_dash(-side if goal < LEFT or goal > RIGHT else side)
	elif _yong.fsm.is_in(&"act") and kind == &"lunge" and signf(_yong.velocity.x) == side and gap < 70.0:
		_jump_left = 0.4
	elif (coming and _yong._telegraph_left < 0.12 or _yong.fsm.is_in(&"act")) and kind == &"grab" and gap < 110.0:
		_dash(-side)
	elif coming and kind == &"heave" and not swing and gap > 70.0 and _yong._telegraph_left < 0.1:
		goal = x + side * 90.0
	if kind == &"close_book" and _style != "body" and (coming or _yong.fsm.is_in(&"act") or _yong.fsm.is_in(&"recover")):
		if _yong.ledger.torn:  # 兩邊都有紙：站定等紙飛出來，再從身後那一疊底下衝過去
			goal = (him + side * 120.0 if gap < 100.0 else x) if coming else him + side * 320.0
			if _yong.fsm.is_in(&"act") and _yong.fsm.time_in_state < 0.2:
				_dash(side)
			elif _yong.fsm.is_in(&"recover") and _paper_close():
				_jump_left = 0.25
		else:
			goal = him + side * 280.0  # 紙頁飛得比跑步慢：往空的那一邊跑開
		if goal < LEFT or goal > RIGHT:
			goal = him - side * 280.0
			if gap < 60.0 or _paper_close():
				_dash(-side)
	elif _paper_close():
		_jump_left = 0.25
	var drop := player.is_on_floor() and _yong.global_position.y - player.global_position.y > 40.0  # 跳上平台了：放下來
	_set_action(&"move_down", drop)
	if drop:
		_jump_left = 0.05 if Engine.get_physics_frames() % 20 < 4 else 0.0
	_walk(clampf(goal, LEFT, 63.0 * 16.0), x, use)
	_set_action(&"interact", use)
	_set_action(&"jump", _jump_left > 0.0)
	if swing and _swing_rest <= 0.0:
		_swing_rest = 0.45
	_set_stick((aim - player.muzzle_position()).normalized())
	_set_action(&"melee", swing and _swing_rest > 0.38)
	_set_action(&"shoot", not use and fire and Engine.get_physics_frames() % 12 < 6)
	if not fire and player.loadout.mag_in(player.loadout.active_slot) <= 4:  # 不開槍的時候把子彈補滿，跟人一樣（換彈只認按鍵事件，模擬按住沒有用）
		player.loadout.start_reload()
	player.loadout.refill_slot(player.loadout.active_slot, 1.0) if _style == "body" else null


## 亮著的結帳台在他和自己中間：他衝過來就會踩上去。
func _behind_plate(him: float) -> float:
	var at := _yong.plates.spot(_yong.plates.lit).x
	var away := signf(at - him) if at != him else 1.0
	return at + away * 26.0 if absf(at - him) < 170.0 else him + away * 90.0


## 站在家具前面等他舉棍。
func _bait_spot(him: float, side: float) -> float:
	var best := INF
	for piece in _yong.furniture:
		if piece.is_resting() and absf(piece.foot.x - him) < absf(best - him):
			best = piece.foot.x
	return best if best != INF else him + side * 40.0


func _paper_close() -> bool:
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot == null or not shot.active or shot.team != Combat.Team.ENEMY:
			continue
		if shot.global_position.distance_to(player.global_position + Vector2(0, -20)) < 46.0:
			return true
	return false


func _dash(direction: float) -> void:
	if _dash_rest > 0.0:
		return
	_dash_rest = 0.75
	_set_action(&"move_left", direction < 0.0)
	_set_action(&"move_right", direction > 0.0)
	_note("dash", "%.0f" % direction)


func _walk(goal: float, x: float, hold_still: bool) -> void:
	var dashing := _dash_rest > 0.68
	_set_action(&"dash", dashing)
	if dashing:
		return
	var way := 0.0 if hold_still or absf(goal - x) < 5.0 else signf(goal - x)
	_set_action(&"move_left", way < 0.0)
	_set_action(&"move_right", way > 0.0)
	var between := (_yong.global_position.x - x) * way
	if way != 0.0 and between > 0.0 and between < 36.0 and absf(goal - x) > between:
		_dash(way)  # 他擋在路上：衝刺穿過去


func _set_stick(direction: Vector2) -> void:
	for pair: Array in [[&"aim_right", maxf(0.0, direction.x)], [&"aim_left", maxf(0.0, -direction.x)], [&"aim_down", maxf(0.0, direction.y)], [&"aim_up", maxf(0.0, -direction.y)]]:
		if float(pair[1]) > 0.01:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])


func _set_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release_all() -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_down", &"jump", &"dash", &"shoot", &"interact", &"melee", &"block", &"reload", &"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		_set_action(action, false)
