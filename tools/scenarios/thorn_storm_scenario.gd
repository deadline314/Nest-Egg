class_name ThornStormScenario
extends ThornFightScenario
## 棘召雷（NE-560 第 2 步）的一輪：第一次夾在玩家這一側，玩家沿著圈亮的順序跑開 → 第二次夾在另一側，越過他、躲著圈打掉夾子，他電到自己跪下 →
## 第三次玩家在側道上，看得到屋頂上的圈與他的腳。錄法和 thorn_fight 相同。

var _at_clamp := false


func _play() -> void:
	var thorn := _boss as ThornBoss
	_beat = "first"
	await _go(20.0)
	await _called(thorn)
	await _hold(0.55)
	await _go(33.0, 2.6)
	await _until(&"recover", 6.0)
	await _until(&"idle", 4.0)
	_beat = "break"
	await _go(21.0)
	await _called(thorn)
	await _hold(0.45)
	await _pass_to(34.0)
	_at_clamp = true
	for i in 14:
		if not thorn.storm.hurtbox.enabled:
			break
		_shoot()
		await _hold(0.11)
	_at_clamp = false
	await _until(&"yanked", 5.0)
	await _hold(0.4)
	for i in 5:
		_shoot()
		await _hold(0.16)
	await _until(&"idle", 5.0)
	_beat = "catwalk"
	thorn.global_position = Vector2(31.0 * TILE, 320.0)
	player.teleport_to(Vector2(33.5 * TILE, 240.0))
	await _called(thorn)
	await _hold(0.5)
	await _go(37.5, 2.0)
	await _until(&"recover", 6.0)
	await _hold(1.2)


func _aim_at() -> Vector2:
	return (_boss as ThornBoss).storm.clamp_point() + Vector2(0, 6) if _at_clamp else super._aim_at()


## 不等十幾秒的間隔：現在就去召雷，等到他舉起手。
func _called(thorn: ThornBoss) -> void:
	thorn._storm_wait = 0.0
	var left := 12.0
	while left > 0.0 and not (thorn._in_storm() and thorn.fsm.is_in(&"windup")):
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
	await _until(&"act", 3.0)
