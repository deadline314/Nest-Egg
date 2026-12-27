extends "res://tools/scenarios/field_fights_scenario.gd"
## 泵室會導電的水（NE-706）：真的走進泵室、用玩家的按鍵推電源箱，拍下電怎麼跑、敵人怎麼被電。
##   screenshot.tscn -- --scenario=live_sump --out=<資料夾> [--full]     --full＝排水之前、整池滿水
const START := {"level": "ch3_pump", "from": 29, "row": 32, "weapon": "pistol", "keep": 120.0}


func run() -> void:
	_read_arguments()
	seed(706)
	await _enter(START)
	# 影片用正常血量：看得出這場實際上會不會打死人。
	player.health.setup(player._max_health, player.tuning.hurt_invulnerability)
	player.health.damaged.connect(func(info: DamageInfo) -> void: print("SUMP hurt %s hp %d at %.1f,%.1f surge %.2f" % [info.source_id, player.health.current, player.global_position.x / TILE, player.global_position.y / TILE, (level.get_node(^"PumpSump") as PumpSump)._surge]))
	if not OS.get_cmdline_user_args().has("--full"):
		GameState.set_flag(&"ch3_pump_low")
	# 岸上兩台當作已經用槍打掉；水裡那台用第一次通電解決，下一波才會進來。
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if (node as Enemy).data.id == &"pump_inspector" and node.global_position.y < 37.0 * TILE:
			node.queue_free()
	var sump := level.find_children("*", "PumpSump", true, false)[0] as PumpSump
	await _walk_to(34.7 * TILE)
	await _wait_for(1.2)
	capture("a-before")
	await _throw()
	await _wait_until(sump.is_live)
	await _wait_for(0.25)
	capture("b-first-live")
	await _wait_until(func() -> bool: return sump._surge > 3.4)
	# 等電源箱復歸：邊打邊讓開。
	var foe := _visible_foe()
	var clock := 0.0
	while sump._surge >= 0.0 and sump._surge < 10.6:
		foe = _visible_foe()
		if foe != null:
			_act(foe, 90.0, false, clock, true, _rammed())
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
	_release()
	await _walk_to(52.0 * TILE)
	_report("引到水裡")
	var box := level.find_children("*", "ChannelSwitch", true, false).filter(func(node: Node) -> bool: return node.global_position.x > 62.0 * TILE and node.data.resets_after > 0.0)[0] as Node2D
	while sump._surge < 0.0 or sump._surge > 5.0:
		AimInput.restore_direction((player.global_position + Vector2(0.0, -30.0)).direction_to(box.global_position + Vector2(0.0, -34.0)))
		_hold(&"shoot", true)
		await get_tree().physics_frame
	_release()
	await _wait_until(func() -> bool: return sump.pool().state != LiveWater.State.CALM)
	capture("c-warning")
	await _wait_for(0.3)
	var hop := 0.0
	while player.global_position.x < 62.8 * TILE:
		_hold(&"move_right", true)
		_hold(&"jump", fmod(hop, 0.7) < 0.35)
		await get_tree().physics_frame
		hop += get_physics_process_delta_time()
	_release()
	_hold(&"move_left", true)
	await _wait_for(0.05)
	_release()
	await _wait_until(sump.is_live)
	await _wait_for(0.2)
	_report("通電")
	capture("d-live")
	await _wait_for(0.45)
	capture("e-live")
	await _wait_for(3.4)
	_report("之後")
	capture("f-after")
	await finish()


## 有敵人正朝她衝過來。
func _rammed() -> bool:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var ahead := player.global_position.x - (node as Enemy).global_position.x
		if absf(ahead) < 74.0 and absf(node.velocity.x) > 90.0 and signf(node.velocity.x) == signf(ahead):
			return true
	return false


func _wait_until(done: Callable) -> void:
	for i in 900:
		if done.call():
			return
		await get_tree().physics_frame
	push_error("[LiveSump] 等不到")


func _throw() -> void:
	Input.action_press(&"interact")
	await _wait_for(0.1)
	Input.action_release(&"interact")


func _report(moment: String) -> void:
	var line := PackedStringArray()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		line.append("%s(%.1f,%.1f %s%s hp%d)" % [enemy.data.id, enemy.global_position.x / TILE, enemy.global_position.y / TILE, enemy.fsm.current, ("!" if enemy.is_engaged() else "") + ("x" if enemy.is_dying() else "") + ("" if enemy.can_process() and enemy.is_processing() else "z"), enemy.health.current])
	print("SUMP %s 主角 %.1f hp%d | %s" % [moment, player.global_position.x / TILE, player.health.current, "  ".join(line)])


func _walk_to(x: float) -> void:
	for i in 600:
		var gap := x - player.global_position.x
		_hold(&"move_right", gap > 6.0)
		_hold(&"move_left", gap < -6.0)
		if absf(gap) <= 6.0:
			break
		await get_tree().physics_frame
	_release()


func _wait_for(time: float) -> void:
	for i in roundi(time * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
