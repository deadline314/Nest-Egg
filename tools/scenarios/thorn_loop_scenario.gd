class_name ThornLoopScenario
extends ThornFightScenario
## 棘的整場（NE-605）：玩家用真的輸入，照他當下的動作應對，打到結束。--play= 選打法：
##   field 用場上的東西：天線、變壓箱、他的靴子手套，停電後拿鑰匙去斷線箱
##   body  只打身體，看三盞燈怎麼滅
##   song  和 field 一樣，但控制室排了那首歌
## --weapon= 換武器（預設手槍），--seconds= 最長秒數，--hp= 玩家體力，--from=2 或 3 直接從那一段開始（錄影用）。每次扣血與換段寫到 events.csv，最後印出每一段多久。

const HOME_BOARD := 41.8
const LEFT_DRY := 25.0

var _style := "field"
var _seconds := 240.0
var _clock := 0.0
var _jump_in := 0.0
var _dash_in := 0.0
var _aim := Vector2.INF
var _phases: PackedStringArray = []
var _events: PackedStringArray = ["time,who,amount,source,part,state,move,player_x,boss_x"]


func _play() -> void:
	var weapon := "pistol"
	var life := 0
	var from := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):
			_style = arg.trim_prefix("--play=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--from="):
			from = int(arg.trim_prefix("--from="))
		elif arg.begins_with("--weapon="):
			weapon = arg.trim_prefix("--weapon=")
		elif arg.begins_with("--hp="):
			life = int(arg.trim_prefix("--hp="))
	GameState.set_flag(ThornBoss.SONG_FLAG, _style == "song")
	player.loadout.equip(load("res://data/weapons/%s.tres" % weapon) as WeaponData)
	var thorn := _boss as ThornBoss
	thorn.fsm.state_changed.connect(_on_state)
	if life > 0:
		player.health.setup(life, 0.6)
	player.hurtbox.hit_received.connect(_note.bind("player"))
	thorn.hurtbox.hit_received.connect(_note.bind("thorn"))
	for part in thorn.hurtbox.parts:
		part.hit_received.connect(_note.bind("part"))
	_beat = _style
	Story.auto_skip = false  # 母親說的話要看得到
	await _go(23.0)
	await _until(&"idle", 20.0)
	if from >= 2:
		thorn.wear_part(&"mast", 999, &"skip")
	if from >= 3:
		thorn.break_part(&"boots")
		thorn._burn_out()
	var last := -1
	while _clock < _seconds and thorn.is_fighting() and not player.is_dead():
		if thorn.phase != last:
			last = thorn.phase
			_phases.append("第 %d 段 %.1f 秒" % [last + 1, _clock])
			_events.append("%.2f,phase,%d,,,,,," % [_clock, last + 1])
		_think(thorn)
		await get_tree().physics_frame
		_clock += get_physics_process_delta_time()
	_release()
	Input.action_release(&"shoot")
	Input.action_release(&"interact")
	await _hold(6.0)
	print("[ThornLoop] %s：%.1f 秒結束（%s），燈剩 %d，玩家被扣 %d%s" % [_style, _clock, GameState.get_flag(ThornBoss.END_FLAG, ""), thorn.chair.lit, player.health.max_health - player.health.current, "，玩家倒下" if player.is_dead() else ""])
	print("[ThornLoop] %s；桿子 %.0f%% 靴子 %.0f%% 手套 %.0f%%" % ["、".join(_phases), thorn.part_ratio(&"mast") * 100.0, thorn.part_ratio(&"boots") * 100.0, thorn.part_ratio(&"gloves") * 100.0])
	var file := FileAccess.open(out_dir.path_join("events.csv"), FileAccess.WRITE)
	file.store_string("\n".join(_events))


func _on_state(_from: StringName, to: StringName) -> void:
	_events.append("%.2f,state,,,,%s,%s,%.0f,%.0f" % [_clock, to, _boss.current_move(), player.global_position.x, _boss.global_position.x])


func _note(info: DamageInfo, who: String) -> void:
	_events.append("%.2f,%s,%d,%s,%s,%s,%s,%.0f,%.0f" % [_clock, who, info.amount, info.source_id, info.part, _boss.fsm.current, _boss.current_move(), player.global_position.x, _boss.global_position.x])


## 一格的應對：站哪裡、要不要跳、瞄哪裡、開不開槍。
func _think(thorn: ThornBoss) -> void:
	var delta := get_physics_process_delta_time()
	_jump_in -= delta
	_dash_in -= delta
	_aim = Vector2.INF
	var x := player.global_position.x
	var goal := x
	if _style == "body":
		goal = _keep_away(thorn, x)
		_aim = thorn.hurtbox.center() + Vector2(0, -8)
	else:
		match thorn.phase:
			0:
				goal = _high(thorn, x)
			1:
				goal = _wet(thorn, x)
			_:
				goal = _dark(thorn, x)
	if thorn.fsm.is_in(&"act") and StringName(thorn._move().get("kind", &"")) == &"lunge" and absf(x - thorn.global_position.x) < 74.0 and player.is_on_floor():
		_jump_in = 0.38
	if thorn.water != null and thorn.water.run_touches(x + signf(thorn.global_position.x - x) * 14.0) and player.is_on_floor():
		_jump_in = 0.3
	if thorn.whip.is_showing() and thorn.whip.locked and absf(thorn.whip.mark.x - x) < 40.0:
		goal = thorn.whip.mark.x + signf(x - thorn.whip.mark.x + 0.1) * 48.0
	elif thorn.cable.live and thorn.cable.state != ThornCable.State.BITING and player.is_on_floor() and thorn.cable.ground_run().grow(6.0).has_point(player.global_position + Vector2(0, -3)):
		_jump_in = 0.35
	if thorn.discharge.is_warning():
		goal = thorn.global_position.x + signf(x - thorn.global_position.x + 0.1) * 80.0
	_step_to(clampf(goal, 14.0 * TILE, 84.0 * TILE), x)
	_set_action(&"reload", _aim == Vector2.INF and Engine.get_physics_frames() % 40 < 4 and thorn.fsm.is_in(&"idle"))
	_set_action(&"shoot", _aim != Vector2.INF and Engine.get_physics_frames() % 14 < 7)


func _keep_away(thorn: ThornBoss, x: float) -> float:
	var side := signf(x - thorn.global_position.x + 0.1)
	var gap := absf(x - thorn.global_position.x)
	return thorn.global_position.x + side * 92.0 if gap < 78.0 or gap > 140.0 else x


## 第一段：他在側道上召雷，等雷快下來才打他旁邊那支天線的卡榫；他還沒上去時先閃。
func _high(thorn: ThornBoss, x: float) -> float:
	if thorn._in_storm() and thorn.fsm.is_in(&"act"):
		var near := thorn._last_perch
		if thorn.storm.strike_in() < 0.95 and not thorn.antennas.is_raised(near):
			_aim = thorn.antennas.latch_point(near)
		return thorn.antennas.foot(near).x - 74.0
	if thorn.fsm.is_in(&"yanked") and thorn._stagger_pose == &"shock":
		_aim = thorn._parts_by_id[&"mast"].center()
	return _keep_away(thorn, x)


## 第二段：待在踏板上，先打靴子再打手套；靴子破了、他站在水裡就打變壓箱；纜頭卡住就打回去。
func _wet(thorn: ThornBoss, x: float) -> float:
	var goal := HOME_BOARD * TILE
	if absf(x - goal) < 20.0 and player.is_on_floor() and player.global_position.y > 300.0:
		_jump_in = 0.3
	_set_action(&"move_down", player.global_position.y < 260.0 and player.is_on_floor())
	if player.global_position.y < 260.0 and player.is_on_floor():
		_jump_in = 0.1  # 跳過頭上了鋼側道：穿下來
	if thorn.cable.state == ThornCable.State.STUCK:
		_aim = thorn.cable.at
	elif thorn.is_part_broken(&"boots"):
		if thorn._dump_rest <= 0.0 and player.global_position.y < 300.0 and thorn.global_position.x < 47.0 * TILE:
			_aim = thorn._box_at + Vector2(0, 12)
	else:
		_aim = thorn._parts_by_id[&"boots"].center()
	return goal


## 停電：沒有鑰匙就等他停下來聽，從背後慢慢走過去；有鑰匙就去斷線箱按住。
func _dark(thorn: ThornBoss, x: float) -> float:
	_set_action(&"interact", false)
	if thorn.cut_box.has_key:
		_set_action(&"move_down", false)
		var box := thorn.cut_box.global_position.x
		if thorn.fsm.is_in(&"windup") or thorn.fsm.is_in(&"act") or (absf(thorn.global_position.x - x) < 60.0 and not thorn.fsm.is_in(&"listen")):
			_set_action(&"move_down", false)
			return x + signf(x - thorn.global_position.x + 0.1) * 120.0 if x > 40.0 * TILE and absf(x - 84.0 * TILE) > 30.0 else 66.0 * TILE  # 他摸過來了：讓開，等他走遠再回去
		_set_action(&"interact", absf(x - box) < 10.0)
		return box
	var above := player.global_position.y < 260.0 and player.is_on_floor()
	_set_action(&"move_down", above)  # 停電時還在鋼側道上：穿下來
	if above:
		_jump_in = 0.1
	if thorn.dropped_keys() != Vector2.INF:
		return thorn.dropped_keys().x
	if thorn.fsm.is_in(&"listen") or absf(thorn.global_position.x - x) > 150.0:
		return thorn.global_position.x - 14.0
	return x


func _aim_at() -> Vector2:
	return _aim if _aim != Vector2.INF else _boss.hurtbox.center()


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
