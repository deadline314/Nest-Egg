extends "res://tools/scenarios/field_fights_scenario.gd"
## 頭目與菁英各打一場（NE-595）：沒有自己打法的三場。看門狗、阿勇、棘、裁用各自的情境（watchdog_fight、yong_fight、thorn_loop、atropos_loop）。
##   ... --scenario=boss_fights --fight=janus --boss-trace=<檔案.csv>
## 自動操作看得懂預兆：三次躲兩次，第三次站著挨，兩種結果都錄得到。
## 加 --move=<招式 id> 只看那一招：頭目每次都出它，主角站在原地不開槍、不閃。

const BOSSES := {
	"inspector_street": {"level": "ch1_street", "boss": &"ch1_inspector", "back": 15.0, "weapon": "pistol", "keep": 70.0, "seconds": 26.0},
	"inspector_vault": {"level": "ch1_vault", "boss": &"ch1_inspector", "back": 7.0, "weapon": "melee_blade", "keep": 30.0, "seconds": 26.0},
	"reclaimer": {"level": "level_02", "boss": &"reclaimer", "back": 12.0, "weapon": "rifle", "keep": 110.0, "seconds": 44.0, "tough": 3},
	"janus": {"level": "ch3_gate_hall", "boss": &"janus", "back": 18.0, "weapon": "rifle", "keep": 100.0, "seconds": 75.0, "flags": [&"ch3_janus_intro_seen"]},
}

var _foe: Enemy
var _windups := 0
var _dodging := true
var _jump_left := 0.0
var _dash_wait := 0.0


func run() -> void:
	_read_arguments()
	var id := "janus"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fight="):
			id = argument.trim_prefix("--fight=")
	if not BOSSES.has(id):
		push_error("[BossFights] 沒有這一場：%s（有的：%s）" % [id, ", ".join(BOSSES.keys())])
		failures += 1
		await finish()
		return
	var fight: Dictionary = BOSSES[id].duplicate()
	seed(595)
	fight["from"] = 4
	fight["row"] = 4
	await _enter(fight)
	Story._layer.offset = Vector2.ZERO
	for flag: StringName in fight.get("flags", []):
		GameState.set_flag(flag, true, false)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if (node as Enemy).data.id == fight["boss"]:
			_foe = node
	if _foe == null and not level._layout.boss_spawn.is_empty():  # 走進場地才會出現的頭目
		var at: Vector2 = level._layout.boss_spawn["position"]
		_foe = spawn_enemy("res://data/enemies/%s.tres" % fight["boss"], at.x / TILE, at.y)
		level._arena_triggered = true  # 走近時場地不再生一隻
		await settle(4)
		_foe.health.setup(_foe.health.max_health * int(fight.get("tough", 1)), 0.0)
	if _foe == null:
		push_error("[BossFights] %s 裡找不到 %s" % [fight["level"], fight["boss"]])
		failures += 1
		await finish()
		return
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--move="):
			only = argument.trim_prefix("--move=")
	if only != "" and _foe is PatternBoss:
		for phase: Dictionary in (_foe as PatternBoss).pattern.phases:
			phase["moves"] = [StringName(only)] as Array[StringName]
		player.teleport_to(Vector2(_foe.global_position.x - 110.0, _foe.global_position.y))
		snap_camera()
		var left := 12.0
		while left > 0.0:
			await get_tree().physics_frame
			_protect()
			left -= get_physics_process_delta_time()
		await finish()
		return
	_foe.fsm.state_changed.connect(func(_from: StringName, to: StringName) -> void:
		if String(to).ends_with("windup"):
			_windups += 1
			_dodging = _windups % 3 != 0)
	player.teleport_to(Vector2(_foe.global_position.x - float(fight["back"]) * TILE, _foe.global_position.y))
	snap_camera()
	await wait(0.6)
	await _fight_boss(fight)
	await finish()


func _fight_boss(fight: Dictionary) -> void:
	var melee := str(fight["weapon"]).begins_with("melee_")
	var clock := 0.0
	var after := 4.0
	while clock < float(fight["seconds"]) and after > 0.0:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		clock += delta
		_jump_left -= delta
		_dash_wait -= delta
		if is_instance_valid(_foe) and _foe.get(&"halted") == true:
			after -= delta * 0.5  # 守門人停機後還要拔插銷
		if not is_instance_valid(_foe) or _foe.is_dying():
			after -= delta
			_release()
			continue
		if GameplayLock.is_locked():
			_release()
			continue
		_act(_foe, float(fight["keep"]), melee, clock, true)
		_answer()
	_release()
	print("[BossFights] %s：%.1f 秒，剩 %d" % [fight["boss"], clock, _foe.health.current if is_instance_valid(_foe) else 0])


## 看招式決定怎麼躲。
func _answer() -> void:
	var boss := _foe as PatternBoss
	var to := _foe.global_position.x - player.global_position.x
	var gap := absf(to)
	var acting := _foe.fsm.is_in(&"act")
	var kind := StringName(boss._move().get("kind", &"")) if boss != null and (acting or boss.fsm.is_in(&"windup")) else &""
	var duck := false
	if boss != null:
		_aim_at_part(boss)
	if boss == null:
		if _dodging and _foe.fsm.is_in(&"grab_windup") and gap < 70.0:
			_walk(player.global_position.x - signf(to) * 60.0)
		elif _dodging and not _foe.fsm.is_in(&"patrol") and not _foe.fsm.is_in(&"recover") and gap < 80.0 and absf(_foe.velocity.x) > 120.0:
			_hop()
	elif _dodging:
		match kind:
			&"lunge":
				if acting and gap < 110.0:
					_hop()
			&"shove":  # 推不遠：預兆時退開；背後沒路就等他衝出來再衝刺穿過去
				if not _wall_ahead(-to):
					_walk(boss.global_position.x - signf(to) * 170.0)
				elif acting:
					_walk(boss.global_position.x + signf(to) * 80.0)
					if _dash_wait <= 0.0:
						_dash_wait = 1.1
			&"burst", &"fan":
				if acting or boss.is_aim_locked():
					_hop()
			&"missiles":
				_walk(_clear_spot(boss._marks))
			&"scan":
				if (boss as JanusBoss).gantry.scan_height > 20.0:
					duck = acting
				elif acting and float(boss.get(&"_scan_extent")) > gap - 60.0:
					_hop()
	_hold(&"move_down", duck)
	_hold(&"jump", _jump_left > 0.0 and not duck)
	_hold(&"dash", _dash_wait > 1.0)


func _hop() -> void:
	if _jump_left <= -0.1 and player.is_on_floor():
		_jump_left = 0.38


func _walk(goal: float) -> void:
	var offset := goal - player.global_position.x
	_hold(&"move_right", offset > 5.0)
	_hold(&"move_left", offset < -5.0)


func _clear_spot(marks: PackedVector2Array) -> float:
	var x := player.global_position.x
	for step in 12:
		for side: float in [-1.0, 1.0]:
			var spot := x + side * step * 12.0
			var clear := true
			for mark in marks:
				clear = clear and absf(mark.x - spot) > 40.0
			if clear:
				return spot
	return x


func _aim_at_part(boss: PatternBoss) -> void:
	for part: Hurtbox in boss.hurtbox.parts:
		if part.enabled and boss.is_part_open(part.part_id) and part.part_id not in [&"shield", &"comm"]:
			AimInput._last_stick_dir = (part.center() - player.aim_origin()).normalized()
			return


func _release() -> void:
	super._release()
	for action: StringName in [&"dash", &"move_down", &"interact"]:
		_hold(action, false)
