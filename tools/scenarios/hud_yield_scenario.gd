extends ScenarioBase
## 有人走到數字後面時數字變淡（NE-670）：沒人、凜在彈藥後面、清掃兵在心電圖後面、快沒血時凜在心電圖後面。
## 凜和敵人直接擺到數字的位置，不受地面影響；數字變多淡一起印出來。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=hud_yield

const GRUNT := "res://data/enemies/grunt.tres"


func run() -> void:
	await open_arena("res://data/lighting/transfer.tres", 14.0)
	level.hud.visible = true
	player.health.setup(6, 0.0)
	player.health.take_damage(DamageInfo.create(1, Combat.Team.ENEMY, &"test"))
	await wait(1.2)
	var fade := level.hud.instruments.yielding
	(get_viewport().get_camera_2d() as Node).process_mode = Node.PROCESS_MODE_DISABLED
	capture("1_clear")
	await _behind(player, fade.weapon)
	capture("2_rin_behind_ammo")
	print("HUD_YIELD weapon=%.2f vitals=%.2f" % [fade.weapon.alpha, fade.vitals.alpha])
	var enemy := spawn_enemy(GRUNT, 20.0)
	await wait(0.6)
	enemy._alert_left = 10.0
	await _behind(enemy, fade.vitals)
	capture("3_enemy_behind_health")
	print("HUD_YIELD weapon=%.2f vitals=%.2f engaged=%s" % [fade.weapon.alpha, fade.vitals.alpha, enemy.is_engaged()])
	enemy.queue_free()
	player.health.setup(6, 0.0)
	var hurt := DamageInfo.create(5, Combat.Team.ENEMY, &"test")
	hurt.ignore_invulnerability = true
	player.health.take_damage(hurt)
	await _behind(player, fade.vitals)
	capture("4_red_stays")
	print("HUD_YIELD red vitals=%.2f" % fade.vitals.alpha)
	await finish()


func _behind(body: Node2D, zone: HudYield.Zone) -> void:
	body.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 60:
		body.global_position = body.get_canvas_transform().affine_inverse() * (zone.rect.get_center() + Vector2(0.0, 24.0))
		await settle(1)
