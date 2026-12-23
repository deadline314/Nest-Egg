class_name ThornLoopScenario
extends ThornFightScenario
## 棘的整個迴圈（NE-560 第 3 步）：玩家照他當下的動作應對，連打幾輪。--play= 選打法：
##   break  每次召雷都去打掉夾子
##   leave  從不打夾子，只躲
##   behind 不打夾子，跟在雷後面一格一格走
##   hug    召雷時整段貼著他站，看能白打多少
##   cling  從頭到尾貼著他，這一段不召雷（看平常的放電）
##   step   召雷時貼著他，但會躲：身體一閃就退開，放完再貼回去，腳下的圈打下來之前挪開
##          --with=pistol|rifle|melee 換成真的武器按住打（不給就是固定的小傷害），--no-discharge 關掉放電當對照，--calm 開減少閃光，--hp=180 體力加倍（自動玩家百發百中，加倍約等於一半打中的人）
##   mixed  躲得不好的人：打夾子，但甩纜與放電各吃一次（量特效與影格時間用）
## --skip-listen 第二條命等母親回答的那 0.8 秒不動手（第 6 步；不給就是每次等待都打）。打到他按掉復原就停，印出兩條命各多久、第二條命出手幾次。
## --late 從快要叫人的體力開始（第 4 步）。每一次扣血的時間、來源與他當下的狀態寫到 events.csv。其餘錄法和 thorn_fight 相同。

const KEEP := 92.0

var _style := "break"
var _seconds := 34.0
var _weapon := ""
var _clock := 0.0
var _shot_in := 0.0
var _jump_in := 0.0
var _dash_in := 0.0
var _frames: PackedFloat32Array = []  # 每個畫面的實際間隔（毫秒），錄影時沒有意義
var _skip_listen := false
var _lives: PackedStringArray = []
var _tries := 0
var _moves := 0
var _events: PackedStringArray = ["time,who,amount,source,state,move,player_x,boss_x"]


func _play() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):
			_style = arg.trim_prefix("--play=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--with="):
			_weapon = arg.trim_prefix("--with=")
		elif arg.begins_with("--hp="):
			_boss.health.setup(int(arg.trim_prefix("--hp=")), 0.0)
		elif arg == "--no-discharge":
			_boss.pattern.moves[&"discharge"]["params"]["hold"] = 1000.0
	if "--late" in OS.get_cmdline_user_args():
		_boss.health.current = roundi(_boss.health.max_health * 0.57)  # 從快要叫人的地方開始
	if "--calm" in OS.get_cmdline_user_args():
		Settings._config.set_value(Settings.DISPLAY_SECTION, "reduce_flashes", true)  # 只在這一次有效，不寫進使用者的設定檔
		Settings.display_changed.emit()
	if _weapon != "" and _weapon != "melee":
		player.loadout.equip(load("res://data/weapons/%s.tres" % _weapon) as WeaponData)
	var thorn := _boss as ThornBoss
	_skip_listen = "--skip-listen" in OS.get_cmdline_user_args()
	thorn.fsm.state_changed.connect(_on_state)
	player.health.setup(60, 0.6)
	player.hurtbox.hit_received.connect(_note.bind("player"))
	for box: Hurtbox in _boss.find_children("*", "Hurtbox", true, false):
		box.hit_received.connect(_note.bind("clamp" if thorn.cable != null and box == thorn.cable.hurtbox else "thorn"))
	_beat = _style
	var last := [Time.get_ticks_usec()]
	var slow: PackedStringArray = []
	var tick := func() -> void:
		var now := Time.get_ticks_usec()
		_frames.append((now - int(last[0])) / 1000.0)
		if _frames[-1] > 25.0:
			slow.append("%.1f 秒 %.0f 毫秒（%s）" % [_clock, _frames[-1], thorn.current_move()])
		last[0] = now
	get_tree().process_frame.connect(tick)
	await _go(24.5)
	await _until(&"idle", 20.0)  # 等他登場完
	thorn._storm_wait = 1000.0 if _style == "cling" else minf(thorn._storm_wait, 4.0)
	while _clock < _seconds and thorn.is_fighting():
		_think(thorn)
		if fmod(_clock, 2.0) < get_physics_process_delta_time():
			for ref in thorn._summons:
				var guard := ref.get_ref() as Enemy
				if guard != null:
					_events.append("%.2f,guard,%d,,%s,,%.0f,%.0f" % [_clock, guard.health.current, guard.fsm.current, player.global_position.x, guard.global_position.x])
		await get_tree().physics_frame
		_clock += get_physics_process_delta_time()
	get_tree().process_frame.disconnect(tick)
	_release()
	await _hold(0.5)
	print("[ThornLoop] %s %s：%.1f 秒，他剩 %d，玩家被扣 %d" % [_style, _weapon, _clock, _boss.health.current, player.health.max_health - player.health.current])
	print("[ThornLoop] 兩條命：%s；第二條命等了 %d 次、出手 %d 次；召雷 %d 次" % ["、".join(_lives), _tries, _moves, thorn._storms])
	_frames.sort()
	if not _frames.is_empty():
		print("[ThornLoop] 影格時間（毫秒）：%d 格，中位 %.1f，95%% %.1f，99%% %.1f，最久 %.1f" % [_frames.size(), _frames[_frames.size() / 2], _frames[int(_frames.size() * 0.95)], _frames[int(_frames.size() * 0.99)], _frames[-1]])
		print("[ThornLoop] 超過 25 毫秒：%s" % ("%d 格，例如 %s" % [slow.size(), "、".join(slow.slice(0, 6))] if not slow.is_empty() else "沒有"))
	var file := FileAccess.open(out_dir.path_join("events.csv"), FileAccess.WRITE)
	file.store_string("\n".join(_events))


func _on_state(_from: StringName, to: StringName) -> void:
	if to in [&"down", &"refuse"]:
		_lives.append("%.1f 秒 %s" % [_clock, to])
	elif to == &"listen":
		_tries += 1
	elif to == &"windup" and (_boss as ThornBoss).reads > 0:
		_moves += 1


func _note(info: DamageInfo, who: String) -> void:
	_events.append("%.2f,%s,%d,%s,%s,%s,%.0f,%.0f" % [_clock, who, info.amount, info.source_id, _boss.fsm.current, _boss.current_move(), player.global_position.x, _boss.global_position.x])


## 一格的應對：先決定站哪裡，再決定要不要跳、衝刺、開槍。
func _think(thorn: ThornBoss) -> void:
	var delta := get_physics_process_delta_time()
	_shot_in -= delta
	_jump_in -= delta
	_dash_in -= delta
	var x := player.global_position.x
	var side := signf(x - thorn.global_position.x)
	if side == 0.0:
		side = 1.0
	var goal := x
	var shoot_clamp := false
	var kind := StringName(thorn._move().get("kind", &""))
	if _style == "cling":
		goal = thorn.global_position.x + side * 30.0
	elif thorn._in_storm():
		goal = _storm_goal(thorn, x, side)
		shoot_clamp = _style in ["break", "mixed"] and thorn.cable.hurtbox.enabled
	elif thorn.whip.is_showing():
		if thorn.whip.locked and _style != "mixed" and absf(thorn.whip.mark.x - x) < 40.0:
			goal = thorn.whip.mark.x + side * 46.0
	elif thorn.fsm.is_in(&"act") and kind == &"lunge":
		if absf(x - thorn.global_position.x) < 74.0 and player.is_on_floor():
			_jump_in = 0.38
	elif thorn.fsm.is_in(&"yanked"):
		goal = thorn.global_position.x + side * 40.0
	elif not thorn.storm_due():
		var gap := absf(x - thorn.global_position.x)
		if gap < KEEP - 14.0 or gap > KEEP + 30.0:
			goal = thorn.global_position.x + side * KEEP
	if thorn.discharge.is_warning() and not _style in ["hug", "cling", "mixed"]:
		goal = thorn.global_position.x + side * 74.0
	if thorn.cable.live and player.is_on_floor() and thorn.cable.ground_run().grow(6.0).has_point(player.global_position + Vector2(0, -3)):
		_jump_in = 0.35
	goal = _out_of_the_water(thorn, goal, x)
	goal = clampf(goal, 8.0 * TILE, 46.0 * TILE)
	_step_to(goal, x)
	_at_clamp = shoot_clamp
	if _skip_listen and thorn.fsm.is_in(&"listen"):
		_set_action(&"shoot", false)
		_set_action(&"melee", false)
		return
	if _weapon != "":
		# 貼身的兩種只在召雷時動手：量的是站滿一次召雷能打多少
		var firing := thorn._in_storm() or not _style in ["hug", "step"]
		if _weapon == "melee":
			if _shot_in <= 0.0:
				_shot_in = 0.1
			_set_action(&"melee", firing and _shot_in > 0.05)
		else:
			_set_action(&"shoot", firing)
		return
	if _shot_in <= 0.0 and (shoot_clamp or not thorn._in_storm() or _style != "break"):
		_shot_in = 0.13 if shoot_clamp else 0.34
		_shoot()


var _at_clamp := false


func _aim_at() -> Vector2:
	return (_boss as ThornBoss).cable.at + Vector2(0, 6) if _at_clamp else super._aim_at()


func _storm_goal(thorn: ThornBoss, x: float, side: float) -> float:
	var storm := thorn.storm
	if _style == "step":
		return _dodging_hug(thorn, x, side)
	if _style == "hug":
		return thorn.global_position.x + side * 30.0
	if _style in ["break", "mixed"]:
		return thorn.cable.at.x + thorn.cable.side * 74.0  # 夾子那一側，離塔遠一點
	var rings := storm.ring_points()
	if rings.is_empty():
		return x
	var toward := signf(storm.terminal(thorn.cable.side).x - rings[0].x)
	if _style == "leave":
		return rings[0].x - toward * 40.0 if storm._landed < rings.size() else x
	# 跟在雷後面：第一個圈打下來之前往後讓一步，之後站進剛打過的那一格
	if storm._landed == 0:
		return rings[0].x - toward * 32.0
	return rings[mini(storm._landed, rings.size()) - 1].x


## 貼著他，但不站在還沒打下來的圈裡；兩側都被圈住就先退開。
func _dodging_hug(thorn: ThornBoss, x: float, side: float) -> float:
	if thorn.discharge.is_warning():
		return thorn.global_position.x + side * 74.0
	var best := INF
	for offset: float in [-36.0, -30.0, -24.0, -18.0, 18.0, 24.0, 30.0, 36.0]:
		var spot := thorn.global_position.x + offset
		var clear := true
		for i in range(thorn.storm._landed, thorn.storm.ring_points().size()):
			clear = clear and absf(thorn.storm.ring_points()[i].x - spot) > 26.0
		if clear and absf(spot - x) < absf(best - x):
			best = spot
	return best if is_finite(best) else x - signf(thorn.global_position.x - x) * 60.0


## 主雷快到、夾子還在的時候不留在水裡。
func _out_of_the_water(thorn: ThornBoss, goal: float, x: float) -> float:
	if thorn.water == null or not (thorn.water.is_live() or thorn.water.pools[0].state != LiveWater.State.CALM or thorn.water.pools[0].unrest > 0.0):
		return goal
	for pool in thorn.water.pools:
		var half := pool.width * 0.5 + 10.0
		if absf(goal - pool.global_position.x) < half:
			var away := signf(x - pool.global_position.x)
			return pool.global_position.x + (away if away != 0.0 else -1.0) * (half + 2.0)
	return goal


func _step_to(goal: float, x: float) -> void:
	var side := signf(goal - x) if absf(goal - x) > 5.0 else 0.0
	_set_action(&"move_left", side < 0.0)
	_set_action(&"move_right", side > 0.0)
	var between := (_boss.global_position.x - x) * side
	if side != 0.0 and between > 0.0 and between < 34.0 and absf(goal - x) > between and _dash_in <= 0.0:
		_dash_in = 0.8  # 他擋在路上：衝刺穿過去
	_set_action(&"dash", _dash_in > 0.7)
	if _jump_in <= 0.0 and side != 0.0 and player.is_on_floor() and _blocked(side):
		_jump_in = 0.45
	_set_action(&"jump", _jump_in > 0.0)
