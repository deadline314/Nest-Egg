class_name HeavyShotCompareScenario
extends ScenarioBase
## 有沒有霰彈槍重彈，打法差在哪裡（NE-593，沿用 NE-241 的機器人做法）：同一個機器人在同一塊場地打同一批敵人。
## 沒有重彈：走到霰彈打得到的距離、按住連發。有重彈：同樣的規則，但背後有牆、貨、平台邊緣或另一個人時按住再放開。
## 記錄清場秒數、受傷次數、開槍數、每個敵人是被什麼打倒的、被圍住時多久脫身。
## 用法：godot --headless --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=heavy_shot_compare

const LEVEL := "res://tools/dev_jump/heavy_shot_level.tres"
const WEAPON := "res://data/weapons/spread.tres"
const FLOOR := 352.0
const REACH := 95.0  # 霰彈有感的距離
const TOO_CLOSE := 42.0
const BEHIND := 150.0  # 目標背後這麼近有東西可撞，才值得用重彈
const LIMIT := 40.0
const FREE := 110.0  # 最近的敵人離這麼遠算脫身
## 站位、敵人與位置。
const FIGHTS := {
	"wall": {"player": 250.0, "foes": [["grunt", 380.0], ["ch2_escort", 420.0], ["grunt", 450.0]]},
	"ledge": {"player": 760.0, "foes": [["collector_shield", 900.0], ["ch2_escort", 930.0], ["slasher", 960.0]]},
	"surrounded": {"player": 720.0, "foes": [["grunt", 660.0], ["ch2_escort", 630.0], ["grunt", 780.0], ["ch2_escort", 815.0]]},
}
const RUNS := 5

var _weapon: WeaponData
var _tally := {}


func run() -> void:
	Enemy.activation_culling_enabled = false
	Settings.set_skip_cutscenes(true)
	_weapon = load(WEAPON) as WeaponData
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	while not level.is_initialized():
		await get_tree().process_frame
	player = level.player
	AimInput.set_virtual_gamepad(player, true)
	player.loadout.equip(_weapon)
	EventBus.enemy_killed.connect(func(_id: StringName, _finisher: bool) -> void: _tally["down"] += 1)
	player.health.damaged.connect(func(_info: DamageInfo) -> void: _tally["hurt"] += 1)
	var rows: Array[Dictionary] = []
	for heavy: bool in [false, true]:
		if heavy:
			Progression.add_credits(500)
			Progression.buy_upgrade(_weapon, Progression.find_upgrade(_weapon.charged.upgrade))
		for id: String in FIGHTS:
			var samples: Array[Dictionary] = []
			for i in RUNS:
				seed(593 + i)
				samples.append(await _fight(FIGHTS[id], heavy))
			samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["seconds"] < b["seconds"])
			var row: Dictionary = samples[RUNS / 2]
			row.merge({"fight": id, "heavy": heavy, "all_seconds": samples.map(func(s: Dictionary) -> float: return s["seconds"]),
					"all_hurt": samples.map(func(s: Dictionary) -> int: return s["hurt"])})
			rows.append(row)
			print("HEAVY_COMPARE " + JSON.stringify(row))
	AimInput.set_virtual_gamepad(player, false)
	var file := FileAccess.open(out_dir.path_join("heavy-shot-compare.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(rows, "  "))
	await finish()


func _fight(setup: Dictionary, heavy: bool) -> Dictionary:
	_release()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	player.teleport_to(Vector2(setup["player"], FLOOR))
	player.velocity = Vector2.ZERO
	player.health.setup(999, 0.5)
	player.loadout.refill_all()
	await wait(1.0)
	_tally = {"down": 0, "hurt": 0, "by": {}}
	for foe: Array in setup["foes"]:
		var enemy := level._create_enemy(load("res://data/enemies/%s.tres" % foe[0]) as EnemyData)
		enemy.position = Vector2(foe[1], FLOOR)
		level._entities.add_child(enemy)
		enemy.health.died.connect(_note_death)
	var seconds := 0.0
	var free_at := -1.0
	var distance := 0.0
	var ticks := 0
	var slot := player.loadout.active_slot
	var rounds := 0
	var last := player.loadout.mag_in(slot)
	while seconds < LIMIT and _tally["down"] < (setup["foes"] as Array).size():
		await get_tree().physics_frame
		seconds += get_physics_process_delta_time()
		var near := _drive(heavy)
		if near < INF:
			distance += near
			ticks += 1
			if free_at < 0.0 and near > FREE and seconds > 0.3:
				free_at = seconds
		var mag := player.loadout.mag_in(slot)
		rounds += maxi(0, last - mag)
		last = mag
	_release()
	return {"seconds": snappedf(seconds, 0.1), "down": _tally["down"], "hurt": _tally["hurt"], "rounds": rounds, "by": _tally["by"],
			"mean_distance": roundi(distance / maxi(1, ticks)), "free_at": snappedf(free_at, 0.1)}


func _note_death(info: DamageInfo) -> void:
	var source := String(info.source_id) if info != null else "?"
	_tally["by"][source] = int(_tally["by"].get(source, 0)) + 1


## 一格的操作。回傳最近的敵人多遠。
func _drive(heavy: bool) -> float:
	var target: Enemy = null
	var near := INF
	var best := INF
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy.is_dying():
			continue
		var gap := absf(enemy.global_position.x - player.global_position.x)
		near = minf(near, gap)
		# 有重彈時優先挑背後有東西可撞的那一個。
		var score := gap - (60.0 if heavy and _backed(enemy) else 0.0)
		if score < best:
			best = score
			target = enemy
	if target == null:
		return near
	var side := signf(target.global_position.x - player.global_position.x)
	var aim := target.hurtbox.center() - player.aim_origin()
	AimInput._last_stick_dir = aim.normalized()
	var gap := aim.length()
	_press(&"move_right", (side > 0.0) == (gap > REACH) and (gap > REACH or gap < TOO_CLOSE))
	_press(&"move_left", (side < 0.0) == (gap > REACH) and (gap > REACH or gap < TOO_CLOSE))
	_press(&"jump", player.is_on_wall() and player.velocity.y <= 0.0)  # 被貨櫃擋住就跳過去
	var wants := gap < REACH * 1.35
	if heavy and wants and player.charged.progress() == 0.0 and player._fire_cooldown_left <= 0.0 \
			and (not _backed(target) or player.loadout.mag_in(player.loadout.active_slot) < 2):
		wants = not Input.is_action_pressed(&"shoot")  # 背後沒有東西可撞，或剩一發蓄不了：照平常一發一發打
	elif heavy and player.charged.is_ready() and wants:
		wants = false  # 蓄好了、打得到：放開
	_press(&"shoot", wants)
	return near


## 目標背後（從玩家看過去）近處有牆、貨、平台邊緣或另一個人。
func _backed(target: Enemy) -> bool:
	var from := target.global_position
	var way := signf(from.x - player.global_position.x)
	var to := from.x + way * BEHIND
	if (from.x < 480.0 and to > 480.0) or (from.x < 992.0 and to > 992.0):
		return true
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other != target and not other.is_dying() and (other.global_position.x - from.x) * way > 0.0 \
				and absf(other.global_position.x - from.x) < BEHIND:
			return true
	return false


func _press(action: StringName, down: bool) -> void:
	if down and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not down and Input.is_action_pressed(action):
		Input.action_release(action)


func _release() -> void:
	for action: StringName in [&"move_left", &"move_right", &"jump", &"shoot"]:
		Input.action_release(action)
