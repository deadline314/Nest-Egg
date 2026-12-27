class_name WindupFootingSuite
extends EnemySuiteBase
## 站在地上出招的人，前搖、收招和專屬反應時腳底都要踩著地；真的蹬地跳起來的那一段不算。

const FOLDER := "res://data/enemies/"
## 腳底離地超過這麼多像素就看得出來浮著，低於地面這麼多就是陷進去。
const FLOAT := 1.6
const SINK := 4.0
const SETTLE := 3
const WATCH := 40
## 玩家站著平射的子彈離地這麼高：起手屈膝不能低到子彈從頭上飛過。
const GUN_LINE := 43.0
## 本來就比槍線矮的人，起手最多再低這麼多。
const DUCK := 4.0
const PER_ROW := 12
## 爬梯子和翻越靠實際的路線，不能憑空開始，本來也不踩在地上。
const OFF_GROUND: Array[StringName] = [&"climb", &"over", &"vault"]


func run() -> void:
	await _test_every_action()


func _test_every_action() -> void:
	var paths: Array[String] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if file.ends_with(".tres"):
			var data := load(FOLDER + file) as EnemyData
			if data != null and not data.rig_skin.is_empty() and not data.rig_actions.is_empty() and data.uses_gravity:
				paths.append(FOLDER + file)
	check(paths.size() > 8, "there are people whose moves are drawn by hand (%d)" % paths.size())
	for first in range(0, paths.size(), PER_ROW):
		await _watch(paths.slice(first, first + PER_ROW))


## 一排人同時看：每個人各自把有專屬動作的狀態輪流做一遍。
func _watch(paths: Array[String]) -> void:
	await open_level(3.0)
	level.player.global_position.y -= 400.0
	level.player.set_physics_process(false)
	var people: Array[Enemy] = []
	for i in paths.size():
		people.append(spawn(paths[i], 8.0 + i * 1.7))
	await physics_frames(20)
	var turns := 0
	var stood := PackedFloat32Array()
	for enemy in people:
		stood.append(_reach(enemy).y)
		turns = maxi(turns, enemy.data.rig_actions.size())
	for turn in turns:
		var worst: Array[Vector2] = []
		var tops := PackedFloat32Array()
		for enemy in people:
			worst.append(Vector2.ZERO)
			tops.append(INF)
			var state := _state(enemy, turn)
			if enemy.fsm.has(state) and state not in OFF_GROUND:
				enemy.fsm.transition(state)
		for frame in WATCH:
			await physics_frames(1)
			for i in people.size():
				var enemy := people[i]
				if frame < SETTLE or not enemy.is_on_floor() or not enemy.fsm.is_in(_state(enemy, turn)) or enemy.rig.animator.is_lying():
					continue
				var span := _reach(enemy)
				var gap := span.x
				tops[i] = minf(tops[i], span.y)
				worst[i] = Vector2(maxf(worst[i].x, gap), minf(worst[i].y, gap))
		for i in people.size():
			var state := _state(people[i], turn)
			if state != &"" and state not in OFF_GROUND:
				check(worst[i].x <= FLOAT and worst[i].y >= -SINK, "%s keeps his feet on the ground in %s (%.1f off, %.1f into it)" % [people[i].data.id, state, worst[i].x, -worst[i].y])
				if String(state).contains("windup"):
					var low_enough := minf(GUN_LINE - 1.0, stood[i] - DUCK)
					check(tops[i] >= low_enough, "%s winds up without ducking under a level shot in %s (head at %.1f, standing %.1f)" % [people[i].data.id, state, tops[i], stood[i]])
	await end_level(level)


## 身體最低的地方離他腳下那條線多遠（x），最高的地方離地多高（y）。
func _reach(enemy: Enemy) -> Vector2:
	var lowest := -INF
	var highest := INF
	for part in enemy.hurtbox.outline._parts:
		if part.node != null and part.node.is_visible_in_tree():
			for shape in part.world():
				for point in shape:
					lowest = maxf(lowest, point.y)
					if part.bone == &"head":
						highest = minf(highest, point.y)
	return Vector2(enemy.global_position.y - lowest, enemy.global_position.y - highest)


func _state(enemy: Enemy, turn: int) -> StringName:
	return StringName(enemy.data.rig_actions.keys()[turn]) if turn < enemy.data.rig_actions.size() else &""
