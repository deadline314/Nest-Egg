class_name HitOutlineScenario
extends ScenarioBase
## 受擊範圍和畫面差多少（NE-599）：每種敵人真的走、瞄準、出招、挨打，隔一小段量一次，印出每種敵人最差與平均的數字。
## 用法（不用開視窗）：
##   godot --headless --fixed-fps 60 --path . res://tools/screenshot.tscn -- --out=<資料夾> --scenario=hit_outline [--enemies=a,b]

const Checks := preload("res://tests/helpers/hit_outline_checks.gd")
const SECONDS := 5.0
const EVERY := 0.4


func run() -> void:
	await open_arena("", 12.0)
	Enemy.activation_culling_enabled = false
	player.health.setup(99999, 0.0)
	var ids: PackedStringArray = []
	for file in DirAccess.get_files_at("res://data/enemies"):
		ids.append(file.get_basename())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--enemies="):
			ids = arg.trim_prefix("--enemies=").split(",", false)
	print("| 敵人 | 隔空（平均／最差） | 打不中（平均／最差） | 原本隔空 | 原本打不中 | 最差的狀態 |")
	for id in ids:
		await clear_enemies()
		place_player(12.0)
		var enemy := spawn_enemy("res://data/enemies/%s.tres" % id, 17.0)
		await settle(3)
		if enemy.hurtbox.outline == null:
			print("| %s | 沒有外形 |" % id)
			continue
		enemy.health.setup(99999, 0.0)
		var sum := Vector4.ZERO
		var worst := Vector2.ZERO
		var worst_state := ["", ""]
		var count := 0
		for i in int(SECONDS / EVERY):
			await wait(EVERY)
			if not is_instance_valid(enemy) or enemy.hurtbox.outline == null:
				break
			if i % 4 == 3:
				enemy.hurtbox.receive(DamageInfo.create(3, Combat.Team.PLAYER, &"rifle", Vector2(120, 0)))
				await settle(3)
			var now := Checks.measure(enemy)
			if now.is_empty():
				continue
			count += 1
			sum += Vector4(now["outside"], now["inside"], now["box_outside"], now["box_inside"])
			for axis in 2:
				var value: float = now[["outside", "inside"][axis]]
				if value > worst[axis]:
					worst[axis] = value
					worst_state[axis] = String(enemy.fsm.current)
		if count > 0:
			sum *= 100.0 / count
			print("| %s | %.1f / %.1f | %.1f / %.1f | %.0f | %.0f | %s, %s |" % [id, sum.x, worst.x * 100.0, sum.y, worst.y * 100.0, sum.z, sum.w, worst_state[0], worst_state[1]])
	await finish()
