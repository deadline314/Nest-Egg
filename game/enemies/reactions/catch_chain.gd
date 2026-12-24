extends "res://game/enemies/reactions/fumble.gd"
## 領口的鍊子斷了：他顧不得開槍，先一把接住，看一眼，收進口袋。鍊子在手上真的會晃。
## 設定：chain（鍊子那個零件的名稱）、caught（第幾秒接到手上）、pocket（第幾秒收起來）、bone（哪隻手），其餘同 fumble。

const HANG_ANGLE := 0.54  # 抓著一頭時整條鍊子垂下來的角度
const FIST := 5.0  # 手指捏住的地方，順著前臂在手腕前面多遠
const SWING_PULL := 90.0
const SWING_DRAG := 5.0

var _held: Sprite2D
var _swing := 0.0
var _swing_speed := 0.0
var _hand_x := 0.0
var _size := Vector2.ONE


func _tick(delta: float) -> void:
	super(delta)
	if _held == null and _phase == &"busy" and _time >= float(rule.get("caught", 0.12)) and _time < float(rule.get("pocket", 0.9)):
		_catch()
	if _held == null:
		return
	_dangle(delta)
	if _time >= float(rule.get("pocket", 0.9)):
		stop()


func stop() -> void:
	if not enemy.is_dying() and is_instance_valid(_held):
		_held.queue_free()
		_held = null


func _catch() -> void:
	var worn := enemy.rig.contact_part(StringName(str(rule.get("chain", ""))))
	var hand := enemy.rig.bone(StringName(str(rule.get("bone", "hand_back"))))
	if worn == null or hand == null:
		return
	worn.visible = false
	_held = Sprite2D.new()
	_held.texture = worn.texture
	_size = worn.scale
	_held.centered = false
	_held.offset = Vector2(-6.0, -6.0)  # 抓在鍊子的一頭
	_held.z_index = 11
	hand.add_child(_held)
	enemy.rig.bind_attachment(_held)
	_hand_x = hand.global_position.x
	_swing = -0.5


func _dangle(delta: float) -> void:
	var hand := _held.get_parent() as Node2D
	var moved := (hand.global_position.x - _hand_x) * enemy.facing
	_hand_x = hand.global_position.x
	_swing_speed += (-_swing * SWING_PULL - _swing_speed * SWING_DRAG) * delta + moved * 0.12
	_swing = clampf(_swing + _swing_speed * delta, -1.3, 1.3)
	var rig := enemy.rig
	var elbow := (hand.get_parent() as Node2D).global_position
	var fingers := hand.global_position + elbow.direction_to(hand.global_position) * FIST
	_held.global_transform = rig.global_transform * Transform2D(HANG_ANGLE + _swing, _size, 0.0, rig.to_local(fingers))
