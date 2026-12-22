class_name HandOver
extends RefCounted
## 插件「換手」（NE-582 樣本）：從敵人身上衝刺穿過去，手上這把槍從備彈補三分之一彈匣；平常換彈慢 25%。
## 帶著這個插件（劇情道具 plug_hand_over）才有效。

const ITEM := &"plug_hand_over"
const SHARE := 1.0 / 3.0
const RELOAD_TIME_SCALE := 1.25
## 衝刺剛停、身體還在滑的這段時間穿過去也算。
const AFTER_DASH := 0.1

var _left := 0.0
var _direction := 0
## 衝刺開始時還在前方的敵人。
var _ahead: Array[Enemy] = []


func fitted() -> bool:
	return StoryItems.holds(ITEM)


func reload_scale() -> float:
	return 1.0 / RELOAD_TIME_SCALE if fitted() else 1.0


func begin(player: Player, direction: int, seconds: float) -> void:
	_ahead.clear()
	_left = 0.0
	if not fitted():
		return
	_left = seconds + AFTER_DASH
	_direction = direction
	for enemy: Enemy in player.get_tree().get_nodes_in_group(&"enemies"):
		if not enemy.is_dying() and (enemy.global_position.x - player.global_position.x) * direction > 0.0:
			_ahead.append(enemy)


## 每個物理影格：回傳這一格穿過了幾個敵人。
func passed(player: Player, delta: float) -> int:
	if _left <= 0.0:
		return 0
	_left -= delta
	var count := 0
	for i in range(_ahead.size() - 1, -1, -1):
		if not is_instance_valid(_ahead[i]) or _ahead[i].is_dying():
			_ahead.remove_at(i)
			continue
		var enemy := _ahead[i]
		if (player.global_position.x - enemy.global_position.x) * _direction <= 0.0:
			continue
		_ahead.remove_at(i)
		# 從上面或下面越過去不算：身體要碰得到。
		if player.global_position.y > enemy.global_position.y - enemy.data.body_size.y and player.global_position.y - Player.SHOULDER_HEIGHT < enemy.global_position.y:
			count += 1
	return count
