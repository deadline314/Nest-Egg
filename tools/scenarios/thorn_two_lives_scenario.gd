class_name ThornTwoLivesScenario
extends ThornFightScenario
## 兩條命（NE-560 第 6 步）：第一次倒下、椅子讀母親、爬起來、出手前的等待（一次讓他出手、一次打斷）、第二次倒下自己按掉復原、走去坐下。
## 錄法和 thorn_fight 相同；倒下與按掉的過程每 0.45 秒存一張截圖。


func _play() -> void:
	var thorn := _boss as ThornBoss
	player.health.setup(60, 0.6)
	thorn._storm_wait = 1000.0
	thorn.global_position.x = 57.0 * TILE
	await _go(52.0)
	await _until(&"idle", 3.0)
	thorn.data.attack_cooldown = 0.6
	_beat = "fall"
	_strike(thorn, 500)
	for i in 17:
		await _hold(0.45)
		await capture("fall_%02d" % i)
	_beat = "listen"
	await _until(&"listen", 6.0)
	_step_back(thorn)
	await _hold(0.5)
	await capture("listen")
	await _until(&"windup", 2.0)
	await _hold(0.3)
	await capture("windup")
	await _until(&"listen", 8.0)
	await _hold(0.3)
	_strike(thorn, 8)
	await capture("broken")
	_beat = "refuse"
	await _until(&"idle", 6.0)
	_step_back(thorn)
	_strike(thorn, 500)
	for i in 13:
		await _hold(0.45)
		await capture("refuse_%02d" % i)
	_beat = "sit"
	await _go(60.0)
	for i in 900:
		await get_tree().physics_frame
		if thorn._is_seated():
			break
	await _hold(1.2)
	await capture("sit")


func _strike(thorn: ThornBoss, amount: int) -> void:
	thorn.hurtbox.receive(DamageInfo.create(amount, Combat.Team.PLAYER, &"scenario"))


## 站開一點，不擋住他。
func _step_back(thorn: ThornBoss) -> void:
	player.teleport_to(Vector2(thorn.global_position.x - 7.0 * TILE, 320.0))
