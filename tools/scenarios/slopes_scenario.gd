class_name SlopesScenario
extends ScenarioBase
## 斜坡（BG-164）：在測試場上走、跑、滑步、近戰、被敵人追，錄影用。

const THEME := "res://data/environment/themes/ch5_basement_stair.tres"
const LIGHT := "res://data/lighting/alley_calm.tres"
const RUSHER := "res://data/enemies/shield_rusher.tres"
const SLASHER := "res://data/enemies/slasher.tres"


func run() -> void:
	var data := SlopeSuite.yard()
	var theme := (load(THEME) as EnvironmentTheme).duplicate() as EnvironmentTheme
	theme.buildings = []
	data.environment = theme
	await open_arena(LIGHT, 8.0, data)
	_stand(17.0)
	await wait(0.5)
	Input.action_press(&"move_right", 0.4)       # 輕推搖桿：用走的
	await wait(1.6)
	Input.action_release(&"move_right")
	await _hold([&"move_right"], 1.6)            # 跑上坡
	await capture("up")
	await _hold([&"move_right"], 1.65)
	await _tap(&"dash", 0.6)                    # 下坡滑步
	await wait(0.4)
	_stand(52.0)
	player.facing = -1
	await wait(0.8)                               # 站在坡上
	await capture("stand")
	player.facing = 1
	var rusher := _enemy(RUSHER, 61.0)            # 坡底衝上來撞
	await _until_near(rusher, 100.0)
	await capture("chase")
	await _hold([&"move_left"], 1.6)
	await wait(0.8)
	if is_instance_valid(rusher):
		rusher.queue_free()
	_stand(26.0)
	player.facing = 1
	await wait(0.6)
	var slasher := _enemy(SLASHER, 28.6)          # 在坡上揮刀：他站上坡，凜先出手
	await _until_near(slasher, 46.0)
	for i in 5:
		await _tap(&"melee", 0.32)
		if i == 1:
			await capture("melee")
	await wait(1.6)
	await capture("after")


func _enemy(path: String, column: float) -> Enemy:
	return spawn_enemy(path, column, level._layout.floor_below(int(column), 0) - 4.0)


func _until_near(enemy: Enemy, distance: float) -> void:
	for i in 50:
		if not is_instance_valid(enemy) or absf(enemy.global_position.x - player.global_position.x) < distance:
			return
		await wait(0.1)


func _stand(column: float) -> void:
	var x := column * 16.0
	player.teleport_to(Vector2(x, level._layout.floor_below(int(column), 0)))
	player.velocity = Vector2.ZERO
	snap_camera()


func _hold(actions: Array[StringName], seconds: float) -> void:
	for action in actions:
		Input.action_press(action)
	await wait(seconds)
	for action in actions:
		Input.action_release(action)


func _tap(action: StringName, seconds: float) -> void:
	Input.action_press(action)
	await wait(0.08)
	Input.action_release(action)
	await wait(seconds)
