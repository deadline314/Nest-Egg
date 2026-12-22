class_name ThornDisconnectScenario
extends ThornFightScenario
## 不打到底的路（NE-560 第 5 步）：先去碰上鎖的斷線箱；在護欄外開槍，被棘推回去；他掉了鑰匙，撿起來，
## 再跑到箱子旁按住，這一場結束。錄法和 thorn_fight 相同；每一拍另外存一張截圖。


func _play() -> void:
	var thorn := _boss as ThornBoss
	player.health.setup(60, 0.6)
	thorn._storm_wait = 1000.0
	await _go(24.0)
	await _until(&"idle", 3.0)
	_beat = "locked"
	player.teleport_to(Vector2(78.0 * TILE, 320.0))
	await _hold(0.4)
	await _go(82.6)
	await _hold(0.7)
	await capture("locked")
	Input.action_press(&"interact")
	await _hold(0.25)
	Input.action_release(&"interact")
	await capture("refused")
	_beat = "truce"
	await _go(64.0)
	await _until(&"truce", 2.0)
	for i in 900:
		await get_tree().physics_frame
		if absf(thorn.global_position.x - 59.5 * TILE) <= 6.0:
			break
	await _hold(0.5)
	await capture("truce")
	for i in 4:
		_shoot()
		await _hold(0.2)
	_beat = "pushed"
	for i in 12:
		await _hold(0.3)
		await capture("push_%02d" % i)
	_beat = "keys"
	await _go(50.0)
	thorn._drop_keys()
	await _hold(1.0)
	await capture("keys")
	await _go(thorn.dropped_keys().x / TILE if thorn.dropped_keys() != Vector2.INF else 50.0)
	await _hold(0.3)
	await capture("picked")
	_beat = "cut"
	await _go(82.6, 12.0)
	await _hold(0.4)
	Input.action_press(&"interact")
	await _hold(0.9)
	await capture("holding")
	await _hold(0.9)
	Input.action_release(&"interact")
	await capture("cut")
	await _go(64.0)
	await _hold(1.0)
	await capture("after")
