class_name StairRamp
extends StaticBody2D
## 懸空的一段斜面（BG-167）：只有上面踩得住，從底下走得過去、跳得上去。
## 折返的樓梯（BG-163）在平台上兩段接在同一點：從這一段走下來再回頭，要接著往下走，不能又被帶回上面。
## 所以每一段記得身邊的人是從哪裡來的：剛從它走下來、或人在它底下的，暫時不擋；離開或跳到上面就恢復。按著下，也不會被帶上去。

enum From { AROUND, ON, UNDER, LEFT }

## 離低的那一端多遠以內還記得（像素）。
const REMEMBER := 64.0
## 腳離斜面這麼近算踩著（身體有寬度，上坡那一側的腳跟先碰到，中心會高幾個像素）；低過這麼多算在它底下；高過這麼多算在它上面。
const TOUCH := 8.0
const BELOW := 20.0
const ABOVE := 12.0

var _line := Vector4.ZERO
## 往上走是哪一邊（1＝右）。
var _uphill := 1.0
var _from: Dictionary[CharacterBody2D, From] = {}


static func make(line: Vector4, thick: float) -> StairRamp:
	var ramp := StairRamp.new()
	ramp._line = line
	ramp._uphill = 1.0 if line.w < line.y else -1.0
	ramp.collision_layer = Layers.PLATFORM
	ramp.collision_mask = 0
	var shape := CollisionPolygon2D.new()
	shape.polygon = PackedVector2Array([Vector2(line.x, line.y), Vector2(line.z, line.w), Vector2(line.z, line.w + thick), Vector2(line.x, line.y + thick)])
	shape.one_way_collision = true
	ramp.add_child(shape)
	var top := minf(line.y, line.w) - BELOW
	var span := Rect2(line.x - REMEMBER, top, line.z - line.x + REMEMBER * 2.0, maxf(line.y, line.w) - top + BELOW)
	var box := RectangleShape2D.new()
	box.size = span.size
	var near_shape := CollisionShape2D.new()
	near_shape.shape = box
	near_shape.position = span.get_center()
	var near := Area2D.new()
	near.collision_layer = 0
	near.collision_mask = Layers.PLAYER | Layers.ENEMY
	near.monitorable = false
	near.add_child(near_shape)
	near.body_entered.connect(ramp._enter)
	near.body_exited.connect(ramp._leave)
	ramp.add_child(near)
	return ramp


func _enter(body: Node2D) -> void:
	if body is CharacterBody2D:
		_from[body as CharacterBody2D] = From.AROUND


func _leave(body: Node2D) -> void:
	if body is CharacterBody2D and _from.erase(body as CharacterBody2D):
		body.remove_collision_exception_with(self)


func _physics_process(_delta: float) -> void:
	for body: CharacterBody2D in _from:
		var from := _where(body, _from[body])
		_from[body] = from
		if from == From.LEFT or (from == From.UNDER and body.is_on_floor()):
			body.add_collision_exception_with(self)
		else:
			body.remove_collision_exception_with(self)


func _where(body: CharacterBody2D, from: From) -> From:
	var feet := body.global_position
	if (feet.x - (_line.x if _uphill > 0.0 else _line.z)) * _uphill <= 0.0:   # 在低的那一端外面
		if body is Player and Input.is_action_pressed(&"move_down"):
			return From.LEFT
		return From.LEFT if from == From.ON or from == From.LEFT else From.AROUND
	var under := feet.y - lerpf(_line.y, _line.w, clampf((feet.x - _line.x) / (_line.z - _line.x), 0.0, 1.0))
	if under > BELOW:
		return From.UNDER
	if under < -ABOVE:
		return From.AROUND
	if from == From.AROUND and absf(under) < TOUCH and body.is_on_floor():
		return From.ON
	return from
