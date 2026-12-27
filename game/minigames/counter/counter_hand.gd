class_name CounterHand
extends Node2D
## 櫃台上凜的手（NE-614）：張開伸過去、快碰到時換成捏的手、夾住、放下、鬆開；手掌壓紙；握筆寫字；橫拿鉛筆塗；捏著書頁的一角翻。手臂一直從畫面下面伸進來。
## 每張圖同一個手腕位置（art_src/minigames/counter/hands.py、hand_parts.py），換動作時手腕不會跳。
## 捏東西和拿筆的手拆成零件：手指在關節轉，不是換圖。

enum Pose { OPEN, GRIP, PRESS, WRITE, PINCH, SHADE, FLIP }

const PARTS := preload("res://art/minigames/counter/hand_parts.png")
const WHOLE: Dictionary[Pose, String] = {Pose.OPEN: "hand_open", Pose.GRIP: "hand_grip", Pose.PRESS: "hand_press"}
## 零件圖的一格多大；整隻手的圖比它矮這麼多。
const CELL := Vector2(300, 380)
const TOP := 40.0
const ARM := Rect2(1800, 0, 290, 1096)
## 手掌和茶杯一樣寬。
const SCALE_DOWN := 0.31
## 每個動作碰到東西的那一點（零件格子的座標）：指尖下、拳頭裡、掌心前緣、筆尖、拇指和食指中間、鉛筆芯的側面、拇指和食指夾住紙的地方。
const TOUCH: Array[Vector2] = [Vector2(165, 74), Vector2(172, 190), Vector2(172, 148), Vector2(53, 58), Vector2(116, 112), Vector2(-25, 113), Vector2(111, 79)]
## 關節的轉動點。
const FINGERS := Vector2(189, 198)
const FINGERS_TIP := Vector2(184, 143)
const THUMB := Vector2(85, 233)
const THUMB_TIP := Vector2(77, 169)
const PEN_INDEX := Vector2(215, 162)
const PEN_THUMB := Vector2(119, 238)
const PEN_REST := Vector2(194, 243)
const PENCIL_INDEX := Vector2(213, 182)
const PENCIL_THUMB := Vector2(104, 249)
const PENCIL_REST := Vector2(165, 214)
const FLIP_INDEX := Vector2(198, 167)
const FLIP_THUMB := Vector2(81, 217)
## 放開書頁時拇指往左、食指往右各張開多少。
const FLIP_OPEN := Vector2(-0.2, 0.1)
## 捏住時食指往拇指那邊彎多少：指腹壓在紙的後面。
const FLIP_PINCH := -0.5
## 鉛筆伸出手的左邊：圖往右放了這麼多才裝得進格子。
const PENCIL_ASIDE := 60.0
## 手指張到最開時各轉多少（弧度）：拇指往左、四指往右，指尖往裡彎。
const SPREAD_THUMB := -0.62
const SPREAD_FINGERS := 0.44
const SPREAD_TIPS := 0.24
const MAX_OPEN := 1.3
## 肩膀在畫面下面多遠、偏哪一邊：手移到哪裡，手臂都朝著那裡斜。寫字時手肘往外開。
const SHOULDER := Vector2(372, 640)
const WRITE_SHOULDER := Vector2(700, 600)
const SHADE_SHOULDER := Vector2(450, 640)
const WAIT_BELOW := 250.0
const COME_IN := 0.45
const TINT := Color(0.8, 0.79, 0.8)
## 手離桌面越高，影子越遠越淡。
const SHADOW_NEAR := Vector2(3.5, 4.0)
const SHADOW_FAR := Vector2(15.0, 13.0)
## 鉛筆芯的側面平貼著紙：影子從碰到紙的那一點開始，越往手那邊離得越開。
const SHADE_SPREAD := 1.045
const SHADE_TURN := 0.035
## 手移得快的時候手肘先走、手掌跟在後面，最多斜這麼多。
const LAG := 0.17

## 手碰東西的那一點（畫面座標）。
var goal := Vector2(320, 300)
var pose := Pose.OPEN:
	set(value):
		if value != pose:
			_shift += TOUCH[value] - TOUCH[pose]   # 手腕先留在原地，再移到新的位置
			pose = value
			if pose == Pose.PINCH:
				_open = 1.0
## 捏的手指張開多少：0 是圖上的樣子（快合起來），1 張到最開，負的是夾緊。
var spread := 1.0
## 寫字和塗的時候手指往前伸（正）還是縮回來（負）。
var flex := 0.0
## 筆尖往旁邊走、手掌還貼著紙的時候整隻手轉多少。
var twist := 0.0
## 手離桌面多高（0～1）。
var height := 0.35
var lift := 0.0
## 敲下去的那一下往下多少。
var dip := 0.0
## 夾著的東西：手指一直對著它被抓的那一點。
var follows: CounterWeight:
	set(value):
		follows = value
		_holds = false
## 手指已經夾到了：之後東西移多快手都跟著。
var _holds := false
var _hands: Array[_Rig] = []
var _shadow: CanvasGroup
## 夾著書頁的時候，紙在食指前面、拇指後面：拇指另外畫在這一層。
var _over: Node2D
var _thumbs: Array[_Rig] = []
var _down := WAIT_BELOW
var _shift := Vector2.ZERO
var _open := 1.0
var _lean := 0.0
var _lean_speed := 0.0
var _last := Vector2.INF


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shadow = CanvasGroup.new()
	add_child(_shadow)
	for i in 2:
		var hand := _Rig.new()
		hand.scale = Vector2.ONE * SCALE_DOWN
		hand.modulate = Color.BLACK if i == 0 else TINT
		(_shadow if i == 0 else self).add_child(hand)
		_hands.append(hand)
	_show()


## 書頁畫在手和這一層的中間（這一層要和手同一個父節點）。
func thumb_on(layer: Node2D) -> void:
	_over = layer
	for i in 2:
		var thumb := _Rig.new()
		thumb.scale = Vector2.ONE * SCALE_DOWN
		thumb.modulate = Color(0, 0, 0, 0.34) if i == 0 else TINT
		thumb.only_thumb()
		layer.add_child(thumb)
		_thumbs.append(thumb)
	_show()


## 伸進來或收回去；await 可以等它到位。
func come(inside: bool) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if inside else Tween.EASE_IN)
	tween.tween_property(self, "_down", 0.0 if inside else WAIT_BELOW, COME_IN)
	await tween.finished


## 已經在畫面外：下次再從下面伸進來。
func stay_out() -> void:
	_down = WAIT_BELOW


## 手指已經貼著了：從這一刻起東西和手是一起的。
func grab(weight: CounterWeight) -> void:
	follows = weight
	_holds = true


func _process(delta: float) -> void:
	lift = move_toward(lift, 1.0 if pose == Pose.GRIP else 0.0, delta * 6.0)
	_shift = _shift.lerp(Vector2.ZERO, 1.0 - exp(-16.0 * delta))
	_open = lerpf(_open, minf(spread, MAX_OPEN), 1.0 - exp(-20.0 * delta))
	if follows != null:   # 東西先動完，手才照著擺，兩個不會差一格
		var held := follows.hold_at()
		_holds = _holds or goal.distance_to(held) < 1.5
		goal = held if _holds else goal.lerp(held, 1.0 - exp(-28.0 * delta))
	var pace := (goal.x - _last.x) / maxf(delta, 0.001) if _last.is_finite() else 0.0
	_last = goal
	var step := minf(delta, 1.0 / 30.0)
	_lean_speed += ((clampf(-pace * (0.0002 if pose == Pose.FLIP else 0.0007), -LAG, LAG) - _lean) * 190.0 - _lean_speed * 17.0) * step
	_lean += _lean_speed * step
	_show()


func _show() -> void:
	position = goal + Vector2(0.0, _down - lift * CounterWeight.RISE + dip)
	var elbow := WRITE_SHOULDER if pose == Pose.WRITE else (SHADE_SHOULDER if pose == Pose.SHADE else SHOULDER)
	rotation = position.direction_to(elbow).angle() - PI * 0.5 + (twist if pose == Pose.WRITE else _lean)
	for hand in _hands:
		hand.show_pose(pose, _open, flex, _shift)
	if _over != null:
		_over.visible = pose == Pose.FLIP
		_over.transform = transform
		for i in _thumbs.size():
			_thumbs[i].show_pose(pose, _open, flex, _shift)
			if i == 0:
				_thumbs[i].position += Vector2(1.6, 2.2)
	var flat := pose == Pose.SHADE
	_shadow.position = (Vector2.ZERO if flat else SHADOW_NEAR).lerp(SHADOW_FAR, height).rotated(-rotation)
	_shadow.scale = Vector2.ONE * (SHADE_SPREAD if flat else 1.0)
	_shadow.rotation = SHADE_TURN if flat else 0.0
	_shadow.self_modulate = Color(1, 1, 1, lerpf(0.5, 0.2, height))


## 一整隻手：亮的一隻、影子一隻，姿勢一樣。
class _Rig:
	extends Node2D
	var _whole: Dictionary[Pose, Sprite2D] = {}
	var _pinch := Node2D.new()
	var _pen := Node2D.new()
	var _pencil := Node2D.new()
	var _flip := Node2D.new()
	var _fingers: Sprite2D
	var _fingers_tip: Sprite2D
	var _thumb: Sprite2D
	var _thumb_tip: Sprite2D
	var _pen_index: Sprite2D
	var _pen_thumb: Sprite2D
	var _pen_stick: Sprite2D
	var _pencil_index: Sprite2D
	var _pencil_thumb: Sprite2D
	var _pencil_stick: Sprite2D
	var _flip_index: Sprite2D
	var _flip_thumb: Sprite2D

	func _init() -> void:
		for pose: Pose in WHOLE:
			var hand := Sprite2D.new()
			hand.texture = load("res://art/minigames/counter/%s.png" % WHOLE[pose]) as Texture2D
			hand.centered = false
			hand.position.y = TOP
			add_child(hand)
			_whole[pose] = hand
		for hand: Node2D in [_pinch, _pen, _pencil, _flip]:
			var arm := _part(hand, 0, Vector2.ZERO)
			arm.region_rect = ARM
			arm.position.y = TOP
			add_child(hand)
		_part(_pinch, 0, Vector2.ZERO)
		_fingers = _part(_pinch, 2, FINGERS)
		_fingers_tip = _part(_fingers, 1, FINGERS_TIP, FINGERS)
		_thumb = _part(_pinch, 4, THUMB)
		_thumb_tip = _part(_thumb, 3, THUMB_TIP, THUMB)
		_part(_pinch, 5, Vector2.ZERO)
		_part(_pen, 6, Vector2.ZERO)
		_pen_stick = _part(_pen, 8, PEN_REST)
		_pen_index = _part(_pen, 7, PEN_INDEX)
		_pen_thumb = _part(_pen, 9, PEN_THUMB)
		_part(_pencil, 10, Vector2.ZERO)
		_pencil_stick = _part(_pencil, 12, PENCIL_REST)
		_pencil_stick.offset.x -= PENCIL_ASIDE
		_pencil_index = _part(_pencil, 11, PENCIL_INDEX)
		_pencil_thumb = _part(_pencil, 13, PENCIL_THUMB)
		_flip_index = _part(_flip, 15, FLIP_INDEX)
		_part(_flip, 14, Vector2.ZERO)
		_flip_thumb = _part(_flip, 16, FLIP_THUMB)

	func only_thumb() -> void:
		for part: CanvasItem in _flip.get_children():
			part.visible = part == _flip_thumb

	func _part(under: Node2D, cell: int, pivot: Vector2, from := Vector2.ZERO) -> Sprite2D:
		var part := Sprite2D.new()
		part.texture = PARTS
		part.region_enabled = true
		part.region_rect = Rect2(Vector2(cell % 6, cell / 6) * CELL, CELL)
		part.centered = false
		part.offset = -pivot
		part.position = pivot - from
		under.add_child(part)
		return part

	func show_pose(pose: Pose, open: float, flex: float, shift: Vector2) -> void:
		for other: Pose in _whole:
			_whole[other].visible = other == pose
		_pinch.visible = pose == Pose.PINCH
		_pen.visible = pose == Pose.WRITE
		_pencil.visible = pose == Pose.SHADE
		_flip.visible = pose == Pose.FLIP
		var touch := TOUCH[pose]
		if pose == Pose.PINCH:
			_thumb.rotation = SPREAD_THUMB * open
			_thumb_tip.rotation = SPREAD_TIPS * open
			_fingers.rotation = SPREAD_FINGERS * open
			_fingers_tip.rotation = -SPREAD_TIPS * open
		elif pose == Pose.WRITE:
			# 三樣東西的末端一起走同樣遠：食指、拇指、筆離轉動點的距離不同，轉的角度也不同。
			_pen_index.rotation = 0.085 * flex
			_pen_thumb.rotation = 0.085 * flex
			_pen_stick.rotation = 0.055 * flex
			touch = PEN_REST + (touch - PEN_REST).rotated(_pen_stick.rotation)
		elif pose == Pose.SHADE:
			_pencil_index.rotation = 0.07 * flex
			_pencil_thumb.rotation = 0.07 * flex
			_pencil_stick.rotation = 0.05 * flex
			touch = PENCIL_REST + (touch - PENCIL_REST).rotated(_pencil_stick.rotation)
		elif pose == Pose.FLIP:
			_flip_thumb.rotation = FLIP_OPEN.x * open
			_flip_index.rotation = lerpf(FLIP_PINCH, FLIP_OPEN.y, open)
		position = (shift - touch) * scale
