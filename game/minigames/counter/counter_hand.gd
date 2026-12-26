class_name CounterHand
extends Node2D
## 櫃台上凜的手（NE-614）：張開靠近東西、抓起來、手掌壓住紙。手臂一直從畫面下面伸進來。
## 三張圖同一個手腕位置（art_src/minigames/counter/hands.py），換動作時手不會跳。

enum Pose { OPEN, GRIP, PRESS, WRITE }

const ART: Array[String] = ["hand_open", "hand_grip", "hand_press", "hand_grip"]
## 手掌和茶杯一樣寬。
const SCALE_DOWN := 0.31
## 每個動作碰到東西的那一點在圖上的哪裡：指尖下、拳頭裡、掌心前緣、手裡那支筆的筆尖。
const TOUCH: Array[Vector2] = [Vector2(165, 34), Vector2(172, 150), Vector2(172, 108), Vector2(16, 66)]
## 肩膀在畫面下面多遠、偏哪一邊：手移到哪裡，手臂都朝著那裡斜。
const SHOULDER := Vector2(372, 640)
const WAIT_BELOW := 250.0
const COME_IN := 0.45
## 筆夾在拇指和食指中間：先畫筆，手指蓋在上面。
const PEN := preload("res://art/minigames/counter/pen.png")
const PEN_NIB := Vector2(8, 17)
const PEN_LONG := 78.0

## 手碰東西的那一點（畫面座標）。
var goal := Vector2(320, 300)
var pose := Pose.OPEN
var lift := 0.0
## 敲下去的那一下往下多少。
var dip := 0.0
var _art: Array[Sprite2D] = []
var _pen: Sprite2D
var _down := WAIT_BELOW


func _ready() -> void:
	_pen = Sprite2D.new()
	_pen.texture = PEN
	_pen.centered = false
	_pen.offset = -PEN_NIB
	_pen.scale = Vector2.ONE * PEN_LONG / PEN.get_size().length()
	add_child(_pen)
	for i in ART.size():
		var hand := Sprite2D.new()
		hand.texture = load("res://art/minigames/counter/%s.png" % ART[i]) as Texture2D
		hand.centered = false
		hand.offset = -TOUCH[i]
		hand.scale = Vector2.ONE * SCALE_DOWN
		hand.modulate = Color(0.8, 0.79, 0.8)
		add_child(hand)
		_art.append(hand)
	_show()


## 伸進來或收回去；await 可以等它到位。
func come(inside: bool) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if inside else Tween.EASE_IN)
	tween.tween_property(self, "_down", 0.0 if inside else WAIT_BELOW, COME_IN)
	await tween.finished


## 已經在畫面外：下次再從下面伸進來。
func stay_out() -> void:
	_down = WAIT_BELOW


func _process(delta: float) -> void:
	lift = move_toward(lift, 1.0 if pose == Pose.GRIP else 0.0, delta * 6.0)
	_show()


func _show() -> void:
	position = goal + Vector2(0.0, _down - lift * CounterWeight.RISE + dip)
	rotation = position.direction_to(SHOULDER).angle() - PI * 0.5
	for i in _art.size():
		_art[i].visible = i == pose
	_pen.visible = pose == Pose.WRITE
