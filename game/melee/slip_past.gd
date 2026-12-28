class_name SlipPast
extends RefCounted
## 從踉蹌的人身邊滑到他背後（NE-653、NE-654）：決定滑不滑得過去、滑到哪裡、每一格走多快。
## 只在地面上；頭目、背後沒有地或有牆、沒在踉蹌的人都滑不過去。滑的時候打不到她。

## 離對方身體邊緣多遠停下來。
const CLEAR := 20.0
## 高低差超過這麼多就不算站在同一塊地上。
const LEVEL := 12.0
## 滑完之後這麼久以內，背後那個人還算是她的目標（秒）。
const REMEMBER := 0.8

var victim: Enemy

var _host: Player
var _to := 0.0
var _left := 0.0
var _remember := 0.0


func _init(host: Player) -> void:
	_host = host


func is_active() -> bool:
	return _left > 0.0


## 面前 reach 像素內最近、滑得過去的人；沒有是 null。
func find(reach: float) -> Enemy:
	var best: Enemy = null
	for node in _host.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not can_pass(enemy):
			continue
		var gap := (enemy.global_position.x - _host.global_position.x) * _host.facing
		if gap > 0.0 and gap <= reach and (best == null or gap < absf(best.global_position.x - _host.global_position.x)):
			best = enemy
	return best


func can_pass(enemy: Enemy) -> bool:
	if not _host.is_on_floor() or enemy.is_dying() or enemy.data.is_boss or not enemy.is_reeling() or absf(enemy.global_position.y - _host.global_position.y) > LEVEL:
		return false
	var motion := Vector2(_behind(enemy) - _host.global_position.x, 0.0)
	if _host.test_move(_host.global_transform.translated(Vector2.UP), motion):
		return false
	var there := _host.global_position + motion
	return not _host.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(there + Vector2.UP * LEVEL, there + Vector2.DOWN * LEVEL, Layers.SOLID)).is_empty()


func start(enemy: Enemy, seconds: float, clear := CLEAR) -> void:
	if enemy == null:
		return
	victim = enemy
	_to = _behind(enemy, clear)
	_left = seconds
	_remember = seconds + REMEMBER
	_host.health.grant_invulnerability(seconds + 0.05, false)


func stop() -> void:
	_left = 0.0


## 每個物理格一次：這一格的水平速度；沒在滑是 NAN。
func velocity_x(delta: float) -> float:
	_remember = maxf(0.0, _remember - delta)
	if _left <= 0.0:
		return NAN
	var speed := (_to - _host.global_position.x) / maxf(_left, delta)
	_left -= delta
	return speed if _left > 0.0 else 0.0


## 剛滑過去的那個人在哪一邊（1 右、-1 左）；太久、太遠或已經倒了是 0。
func side(reach: float) -> int:
	if _remember <= 0.0 or not is_instance_valid(victim) or victim.is_dying():
		return 0
	var gap := victim.global_position.x - _host.global_position.x
	return int(signf(gap)) if absf(gap) <= reach else 0


func _behind(enemy: Enemy, clear := CLEAR) -> float:
	return enemy.global_position.x + signf(enemy.global_position.x - _host.global_position.x) * (enemy.data.body_size.x * 0.5 + clear)
