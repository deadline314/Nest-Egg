extends "res://tools/scenarios/field_fights_scenario.gd"
## 舊廠會抓人的手臂（NE-707）：真的走進裝卸帶、用玩家的按鍵走。
##   screenshot.tscn -- --scenario=factory_arms --out=<資料夾>
const START := {"level": "ch4_factory_loading", "from": 18, "row": 19, "weapon": "pistol", "keep": 120.0}

var _seen: Array[int] = [-1, -1]
var _arms: Array[Node] = []


func run() -> void:
	_read_arguments()
	seed(707)
	await _enter(START)
	player.health.setup(player._max_health, player.tuning.hurt_invulnerability)
	player.health.damaged.connect(func(info: DamageInfo) -> void: print("ARM hurt %s hp %d" % [info.source_id, player.health.current]))
	_arms = level.find_children("*", "FactoryHunter", true, false)
	await _watch(func() -> bool: return _seen[0] == FactoryHunter.State.BACK, 12.0)
	await _watch(func() -> bool: return false, 1.6)
	await _go_right(47.6, 8.0)
	# 燈過來就站著不動，過去了再走；最後一次故意在燈裡走。
	var east := _arms[1] as FactoryHunter
	await _watch(func() -> bool: return absf(east.claw.x - 50.0 * TILE) < 14.0, 8.0)
	await _go_right(58.0, 4.0)
	var way := [1.0]
	await _watch(func() -> bool:   # 在第 58～61 欄之間來回走，不停下來
		var x := player.global_position.x / TILE
		way[0] = -1.0 if x > 60.5 else 1.0 if x < 58.5 else way[0]
		_hold(&"move_right", way[0] > 0.0)
		_hold(&"move_left", way[0] < 0.0)
		return east.held != null, 9.0)
	_release()
	await _watch(func() -> bool: return east.held == null, 5.0)
	await _watch(func() -> bool: return false, 0.5)
	# 打斷油管，踩著垂下來的手臂上去。
	AimInput.set_virtual_gamepad(player, true)
	var shots := [0]
	await _watch(func() -> bool:
		AimInput.restore_direction(player.aim_origin().direction_to(east._hose.global_position))
		shots[0] += 1
		_hold(&"shoot", shots[0] % 14 < 5)
		return east.state == FactoryHunter.State.BROKEN, 6.0)
	_release()
	AimInput.restore_direction(Vector2.RIGHT)
	await _go_right(east._step.global_position.x / TILE if not east._step.disabled else 67.5, 6.0)
	await _watch(func() -> bool: return not east._step.disabled, 5.0)
	for right: bool in [false, true]:
		_hold(&"move_right", right)
		_hold(&"jump", true)
		await _watch(func() -> bool: return false, 0.5)
		_hold(&"jump", false)
		await _watch(func() -> bool: return player.is_on_floor(), 1.5)
	_release()
	await _watch(func() -> bool: return false, 1.0)
	await finish()


func _go_right(column: float, seconds: float) -> void:
	_hold(&"move_right", true)
	await _watch(func() -> bool:
		_hold(&"jump", player.is_on_wall() or not player.is_on_floor() and player.velocity.y < 0.0)
		return player.global_position.x >= column * TILE, seconds)
	_release()


func _watch(done: Callable, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame
		for n in _arms.size():
			var arm := _arms[n] as FactoryHunter
			if arm.state != _seen[n]:
				_seen[n] = arm.state
				var id := "%d-%s" % [n, FactoryHunter.State.keys()[arm.state]]
				print("ARM %s claw %.1f,%.1f held %s she %.1f,%.1f" % [id, arm.claw.x / TILE, arm.claw.y / TILE, arm.held, player.global_position.x / TILE, player.global_position.y / TILE])
				if arm.state != FactoryHunter.State.SEARCH:
					capture("%d-%s" % [Engine.get_physics_frames(), id])
		if done.call():
			return
