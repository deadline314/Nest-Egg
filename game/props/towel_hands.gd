class_name TowelHands
extends Node2D
## 凜拿起櫃台上的毛巾擦頭髮（NE-614 第六章）：走近、彎腰拿起來、抖開包著馬尾從後頸往下擰兩次、放回櫃台。演完自己收掉。

signal picked_up
signal put_back(texture: Texture2D)
signal finished

const DIR := "res://art/environment/scene_props/pawnshop_front_contacts/%s.png"
const WIDE := 11.0
const STAND_OFF := 13.0
const WALK_MAX := 1.4
const HOLD: StringName = &"front"
const OTHER: StringName = &"back"
const STOOP := 0.5
const SINK := 7.0
const HEAD_DOWN := 0.2
## 毛巾圖上捏著的那一點（三張同一個位置）。
const GRIP := Vector2(240, 30)
## 後頸和馬尾：離頭骨多遠（面向右）。
const NAPE := Vector2(-6.0, 1.0)
const TAIL := Vector2(-11.0, 12.0)
const CHEST := Vector2(9.0, 12.0)
## 從胸前到後頸要繞過臉前面：走直線會貼著肩膀，手臂彎不了那麼小。
const OVER := Vector2(6.0, -9.0)
## 每一步：[到這一秒為止, 手到哪裡]。
const PICK := 0.6
const UP := 1.15
const RUB_FROM := 1.6
const RUB_SECONDS := 2.6
const RUBS := 2
const DOWN := 0.55
const PUT := 0.6
const LEAVE := 0.4

var _player: Player
var _at := Vector2.ZERO
var _side := 1
var _walk := 0.0
var _time := 0.0
var _taken := false
var _put := false
var _towel: Sprite2D
## 有幾格手搆不到，毛巾會離開手；應該是 0。
var missed := 0


func configure(player: Player, at: Vector2) -> void:
	_player = player
	_at = at
	_side = 1 if at.x >= player.global_position.x else -1


func _ready() -> void:
	process_priority = 60
	process_physics_priority = 60
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	_player.facing = _side
	_player.aim_dir = Vector2(_side, 0.0)
	_player.cart_drive = 0.0
	_player.set_noncombat_room(true)
	_towel = Sprite2D.new()
	_towel.centered = false
	_towel.offset = -GRIP
	_towel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_towel.modulate = HeavyCarry.IN_ROOM
	_look(&"towel")
	_towel.hide()
	add_child(_towel)


func _look(state: StringName) -> void:
	_towel.texture = load(DIR % state) as Texture2D
	_towel.scale = Vector2(-_side if state == &"towel_hanging" else 1, 1) * WIDE / 480.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead():
		queue_free()
		return
	if _walk >= 0.0:
		_walk += delta
		var off := _at.x - _side * STAND_OFF - _player.global_position.x
		_player.cart_drive = 0.0 if absf(off) < 1.5 else clampf(off / 14.0, -0.5, 0.5)
		if (absf(off) < 1.5 and absf(_player.velocity.x) < 8.0) or _walk > WALK_MAX:
			_walk = -1.0
			_player.cart_drive = 0.0
			_player.facing = _side
			_player.set_avoidance_held(true)
		return
	_time += delta
	_pose()


func _pose() -> void:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"head"):
		_towel.global_position = _at
		if _time > UP:
			_finish()
		return
	var side := float(_side)
	var head := rig.bone(&"head").global_position
	var there := func(off: Vector2) -> Vector2: return head + Vector2(off.x * side, off.y)
	var chest: Vector2 = there.call(CHEST)
	var rubbed := RUB_FROM + RUB_SECONDS
	var back := rubbed + DOWN
	var stoop := smoothstep(0.0, PICK, _time) * (1.0 - smoothstep(PICK, UP, _time)) + smoothstep(back - 0.2, back + PUT, _time) * (1.0 - smoothstep(back + PUT, back + PUT + LEAVE, _time))
	rig.bow(STOOP * stoop, HEAD_DOWN * maxf(stoop, smoothstep(UP, RUB_FROM, _time) * (1.0 - smoothstep(rubbed, back, _time))), SINK * stoop)
	head = rig.bone(&"head").global_position   # 低頭以後頭的位置變了
	var hand := chest
	var angle := 0.9
	if _time < PICK:
		hand = chest.lerp(_at, smoothstep(0.0, PICK, _time))
	elif _time < UP:
		hand = _at.lerp(chest, smoothstep(PICK, UP, _time))
	elif _time < RUB_FROM:
		hand = _around(chest, there.call(NAPE), smoothstep(UP, RUB_FROM, _time))
	elif _time < rubbed:
		var along := 0.5 - 0.5 * cos((_time - RUB_FROM) / RUB_SECONDS * RUBS * TAU)
		hand = (there.call(NAPE) as Vector2).lerp(there.call(TAIL), along)
	elif _time < back:
		hand = _around(there.call(NAPE), chest, smoothstep(rubbed, back, _time))
	elif _time >= back + PUT:
		hand = _at.lerp(chest, smoothstep(back + PUT, back + PUT + LEAVE, _time))
	else:
		hand = chest.lerp(_at, smoothstep(back, back + PUT, _time))
	var high := smoothstep(UP, RUB_FROM, _time) * (1.0 - smoothstep(rubbed, back, _time))
	angle = lerpf(angle, -2.4, high)
	var weight := smoothstep(0.0, 0.2, _time) * (1.0 - smoothstep(back + PUT, back + PUT + LEAVE, _time))
	missed += 0 if rig.place_hand(HOLD, hand, (Vector2(cos(angle) * side, sin(angle))).angle(), weight, rig.closed_grip_offset(HOLD), 0.5, high > 0.5) else 1
	(_player._visual as PlayerVisual)._input.hand_grip_front = _time >= PICK - 0.1 and not _put
	_towel.global_position = rig.bone(&"hand_front").to_global(rig.closed_grip_offset(HOLD))   # 捏在掌心，不是手腕
	if high > 0.0:   # 另一隻手托著馬尾
		rig.place_hand(OTHER, there.call(TAIL + Vector2(1.0, 6.0)), Vector2(-side, 0.4).angle(), high * weight, null, 0.0, true)
	if not _taken and _time >= PICK:
		_taken = true
		_towel.show()
		Sfx.play(&"brush_cloth", -8.0)
		picked_up.emit()
	if _taken and not _put:
		if _time > PICK + 0.25 and _time < back:
			_look(&"towel_hanging")
		elif _time >= back:
			_look(&"towel_used")
	if not _put and _time >= back + PUT:
		_put = true
		_towel.hide()
		Sfx.play(&"brush_cloth", -12.0)
		put_back.emit(_towel.texture)
	if _time >= back + PUT + LEAVE:
		_finish()


func _around(from: Vector2, to: Vector2, t: float) -> Vector2:
	return from.lerp(to, t) + Vector2(OVER.x * _side, OVER.y) * sin(PI * t)


func _finish() -> void:
	if not _put:
		_put = true
		put_back.emit(load(DIR % &"towel_used"))
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_player):
		if _player._visual is PlayerVisual:
			(_player._visual as PlayerVisual)._input.hand_grip_front = false
		_player.cart_drive = NAN
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)
