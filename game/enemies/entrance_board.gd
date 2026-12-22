extends Node2D
## 登場時拿在手上、螢幕亮著的名單板（NE-577）：畫面照亮臉和手，手劃過去的那一行跟著被劃掉。
## 登場資料的 held：{"piece": GearArt 零件, "until": 幾秒收起來, "strike": [開始秒, 結束秒]}。

const HAND := &"hand_back"
const TILT := -0.32
## 要劃掉的那一行（板子的本地座標，握點在下緣中間）。
const ROW := [Vector2(-3.4, -5.9), Vector2(5.0, -5.9)]
const GLOW := Color(1.0, 0.72, 0.4)
const FADE := 0.25

var rig: CharacterRig
var spec: Dictionary
var time := 0.0
var _light: PointLight2D


static func put_in(hand_of: CharacterRig, held: Dictionary) -> Node2D:
	var board := new()
	board.rig = hand_of
	board.spec = held
	hand_of.add_child(board)
	return board


func _ready() -> void:
	z_index = rig.hand_draw_z(&"front") - 1
	_light = LightKit.create_point_light(GLOW, 46.0, 0.0, false, false)
	_light.position = Vector2(-3.0, -9.0)
	add_child(_light)
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	var hand := rig.bone(HAND)
	if hand == null:
		return
	transform = Transform2D(TILT, rig.to_local(hand.global_transform * rig.hand_grip_offset(HAND)))
	var left := clampf((float(spec["until"]) - time) / FADE, 0.0, 1.0)
	modulate.a = left
	_light.energy = 0.9 * left
	queue_redraw()


func _draw() -> void:
	GearArt.draw(self, StringName(str(spec["piece"])), Vector2.ZERO, 0.0)
	var strike: Array = spec["strike"]
	var done := clampf(inverse_lerp(float(strike[0]), float(strike[1]), time), 0.0, 1.0)
	if done > 0.0:
		draw_line(ROW[0], (ROW[0] as Vector2).lerp(ROW[1], done), LightKit.glow(Color(1.0, 0.36, 0.16), 1.5), 1.3, true)
