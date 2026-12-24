class_name MeleeCommandInput
extends Node
## 僅保存一筆短近戰命令。自己在局部 hitstop 仍接收事件，期限不隨父節點凍結延長。

var player: Player
var _deadline_ms := 0
var _held_actions: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not is_instance_valid(player):
		return
	for action: StringName in [&"melee", &"shoot"]:
		# Releases still retire the latch while paused, blocking or locked.
		if event.is_action_released(action):
			_held_actions[action] = false
			continue
		if action == &"shoot" and not player.holds_melee_weapon():
			continue
		if event.is_action_pressed(action):
			var was_pressed: bool = _held_actions.get(action, false)
			_held_actions[action] = true
			if not was_pressed:
				queue_command(action)


func accepts_input() -> bool:
	# 閃避中只有近戰武器收得下提早按的攻擊（閃避接攻擊，NE-237）；用武器擋著的時候可以直接出刀，舉著臂盾不行（NE-629）。
	return is_instance_valid(player) and (player.state == Player.State.NORMAL or (player.state == Player.State.DASH and player.holds_melee_weapon())) and (not player.is_blocking or not player.melee.guard_move().is_empty()) and not GameplayLock.is_locked() and not get_tree().paused


## action_press 的輪詢路徑；held latch 避免同一邊緣跨補步重複入列。
func poll(action: StringName) -> void:
	var pressed := Input.is_action_pressed(action)
	var was_pressed: bool = _held_actions.get(action, false)
	_held_actions[action] = pressed
	if pressed and not was_pressed:
		queue_command(action)


func queue_command(action: StringName = &"") -> void:
	if not accepts_input():
		return
	if action == &"shoot" and player.carry != null and (player.carry.is_holding() or player.carry.holds_back_shoot()):
		return
	if not player.can_melee():
		player._missing_move(false)
		return
	_deadline_ms = _now_msec() + int(MeleeData.buffer_time() * 1000.0)


func remaining() -> float:
	return maxf(0.0, (_deadline_ms - _now_msec()) / 1000.0)


func consume() -> void:
	_deadline_ms = 0


func clear() -> void:
	consume()


## Real monotonic time keeps commands expiring during local hitstop and pause.
## A deterministic input fixture may override the clock without changing expiry rules.
func _now_msec() -> int:
	return GameClock.msec()
