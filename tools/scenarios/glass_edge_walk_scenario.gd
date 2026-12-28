extends "res://tools/scenarios/factory_arms_scenario.gd"
## 玻璃邊緣的吊掛步道（NE-708）：用玩家的按鍵走過兩段；第三段起風時站著不蹲，被吹下去。
##   screenshot.tscn -- --scenario=glass_edge_walk --out=<資料夾>   加 --cross 就蹲低等風停，走到對岸
const EDGE := {"level": "ch3_glass_edge", "from": 34, "row": 19, "weapon": "pistol", "keep": 120.0}

var walk: SkyWalk


func run() -> void:
	_read_arguments()
	seed(708)
	await _enter(EDGE)
	walk = level.get_node(^"SkyWalk") as SkyWalk
	player.health.died.connect(func(info: DamageInfo) -> void: print("WALK died of %s at %.1f" % [info.source_id, player.global_position.x / TILE]))
	for right: float in [43.0, 50.0, 57.5]:
		await _hop(right)
	await _go_right(60.4, 3.0)
	await _calm()
	await _hop(65.0)
	await _brace()
	await _hop(71.0)
	await _hop(77.6)
	await _go_right(81.4, 3.0)
	await _calm()
	await _hop(86.0)
	if "--cross" in OS.get_cmdline_user_args():
		await _brace()
		await _hop(92.0)
		await _hop(98.0)
		await _go_right(104.0, 4.0)
		await _watch(func() -> bool: return false, 1.0)
		await finish()
		return
	await _watch(func() -> bool: return player.is_dead(), 8.0)
	await _watch(func() -> bool: return false, 2.0)
	await finish()


## 走到這一片的右端起跳，落在 column 那一片。
func _hop(column: float) -> void:
	var feet := player.global_position.y
	_hold(&"move_right", true)
	await _watch(func() -> bool: return not _ground_ahead(), 5.0)
	_hold(&"jump", true)
	await _watch(func() -> bool: return player.velocity.y >= 0.0 and not player.is_on_floor(), 1.0)
	_hold(&"jump", false)
	await _watch(func() -> bool:
		_hold(&"move_right", player.global_position.x < (column + 0.7) * TILE)
		return player.is_on_floor() or player.is_dead(), 1.5)
	_release()
	print("WALK to %.0f at %.1f from y %.0f to %.0f wind %.2f" % [column, player.global_position.x / TILE, feet, player.global_position.y, walk.wind])


func _ground_ahead() -> bool:
	var from := player.global_position + Vector2(7.0, -4.0)
	return not player.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 12.0), Layers.SOLID | Layers.PLATFORM)).is_empty()


## 等風真的停下來。
func _calm() -> void:
	await _watch(func() -> bool: return walk.push == 0.0 and walk._clock < 0.4, 8.0)


## 旗子一飄起來就蹲低，等這一陣吹完。
func _brace() -> void:
	await _watch(func() -> bool: return absf(walk.wind) > 0.5, 6.0)
	_hold(&"move_down", true)
	await _watch(func() -> bool: return walk.push != 0.0, 3.0)
	capture("brace-%d" % int(player.global_position.x / TILE))
	await _calm()
	_hold(&"move_down", false)
