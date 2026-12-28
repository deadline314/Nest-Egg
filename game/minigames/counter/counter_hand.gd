class_name CounterHand
extends Node2D
## 櫃台上凜的手（NE-614）：張開伸過去、拇指和食指慢慢合上、夾住、放下、鬆開；手掌壓紙；拿筆寫字；橫拿鉛筆塗；捏著書頁的一角翻。手臂一直從畫面下面伸進來。
## 每個動作都是同一隻手的手指在彎（hand_rig.gd），不是換圖。

enum Pose { OPEN, GRIP, PRESS, WRITE, PINCH, SHADE, FLIP }

## 手掌和茶杯一樣寬。
const SCALE_DOWN := 0.167
## 每個動作碰到東西的那一點（零件的座標）：指尖下、拳頭裡、掌心前緣、筆尖、拇指和食指中間、鉛筆芯的側面、拇指和食指夾住紙的地方。
const TOUCH: Array[Vector2] = [Vector2(386, 318), Vector2(399, 533), Vector2(399, 455), HandRig.PEN_NIB, Vector2(389, 391), HandRig.PENCIL_NIB, Vector2(389, 391)]
const FROM_BACK: Array[Pose] = [Pose.OPEN, Pose.GRIP, Pose.PRESS]
const MAX_OPEN := 1.3
## 換一個動作，手指要彎多久。
const RESHAPE := 0.26
## 手背朝上和虎口朝上是兩個角度：手先退出畫面下緣，換好再伸進來，各要多久。退到這個高度就整隻看不見了。
const SWAP := 0.2
const OUT_OF_VIEW := 480.0
## 寫字和塗的時候手腕慢慢跟，筆尖先走：手指最多伸縮這麼遠（畫面像素）。
const FINGER_REACH := 9.5
const WRIST_FOLLOW := 2.6
## 肩膀在畫面下面多遠、偏哪一邊：手移到哪裡，手臂都朝著那裡斜。寫字時手肘往外開。
const SHOULDER := Vector2(372, 640)
const WRITE_SHOULDER := Vector2(700, 600)
const SHADE_SHOULDER := Vector2(640, 640)
const WAIT_BELOW := 250.0
const COME_IN := 0.45
## 離檯燈近的和遠的時候各多亮；只有明暗，手的顏色不變。
const BRIGHT := Vector2(0.94, 0.66)
const LIGHT_REACH := 430.0
## 手離桌面越高，影子越遠越淡。
const SHADOW_NEAR := Vector2(3.5, 4.0)
const SHADOW_FAR := Vector2(15.0, 13.0)
## 鉛筆芯的側面平貼著紙：影子從碰到紙的那一點開始，越往手那邊離得越開。
const SHADE_SPREAD := 1.045
const SHADE_TURN := 0.035
## 手移得快的時候手肘先走、手掌跟在後面，最多斜這麼多。
const LAG := 0.17
## 平放的筆：手指捏在離筆尖多遠（畫面像素）；筆放平時影子貼著它。
const PEN_HOLD := HandRig.GRIP_BACK * SCALE_DOWN
const PEN_SHADOW := Vector2(1.0, 1.6)

static var _shapes: Dictionary[Pose, HandRig.Shape] = {}
static var _spread_out: HandRig.Shape

## 手碰東西的那一點（畫面座標）。
var goal := Vector2(320, 300)
var pose := Pose.OPEN:
	set(value):
		_next = value
		if value == pose:
			return
		var unseen := _down >= WAIT_BELOW or _drop >= 1.0
		if (value in FROM_BACK) != (pose in FROM_BACK) and not unseen:
			return   # 還看得到：等退出去再換
		_shift = Vector2.ZERO if unseen else _shift + TOUCH[value] - TOUCH[pose]   # 手腕先留在原地，再移到新的位置
		_was = _shape()
		_reshape = 1.0 if unseen else 0.0
		pose = value
		_wrist = goal
## 捏的手指張開多少：0 剛好碰到紙，1 張到最開，負的是夾緊。
var spread := 1.0
## 手離桌面多高（0～1）。
var height := 0.35
var lift := 0.0
## 敲下去的那一下往下多少。
var dip := 0.0
## 檯燈照到哪裡（畫面座標）。
var lamp := Vector2(320, 150)
## 夾著的東西：手指一直對著它被抓的那一點。
var follows: CounterWeight:
	set(value):
		follows = value
		_holds = false
## 放在桌上的筆：在哪一個節點上、筆尖和方向（那個節點的座標）。沒有就是空的，筆一直在手裡。
var pen_on: Node2D
var pen_at := Transform2D.IDENTITY
## 筆離開桌面多少：0 平放、1 在手裡。
var pen_up := 1.0
## 沒有人拿的時候躺在桌上的那一枝（影子、筆），手從它上面經過；手指要捏它的時候換手裡的那一枝。
var _lying: Array[Sprite2D] = []
## 手指已經夾到了：之後東西移多快手都跟著。
var _holds := false
var _hands: Array[HandRig] = []
var _shadow: CanvasGroup
## 夾著書頁的時候，紙在食指前面、拇指後面：拇指另外畫在這一層。
var _over: Node2D
var _thumbs: Array[HandRig] = []
var _down := WAIT_BELOW
var _shift := Vector2.ZERO
var _open := 1.0
var _lean := 0.0
var _lean_speed := 0.0
var _last := Vector2.INF
var _wrist := goal
var _was := HandRig.Shape.new()
var _reshape := 1.0
## 等手退出去才換的動作；手退出去多少（0～1）。
var _next := Pose.OPEN
var _drop := 0.0


func _init() -> void:
	if not _shapes.is_empty():
		return
	_shapes[Pose.OPEN] = HandRig.Shape.make({&"curl": Vector3(0.1, 0.12, 0.1), &"fan": 0.03})
	_shapes[Pose.GRIP] = HandRig.Shape.make({&"curl": Vector3(0.62, 0.95, 0.6), &"fan": -0.085, &"back_thumb": Vector3(0.12, 0.3, 0.25)})
	_shapes[Pose.PRESS] = HandRig.Shape.make({&"curl": Vector3(0.04, 0.03, 0.03), &"fan": 0.08, &"back_thumb": Vector3(-0.12, -0.05, 0.0)})
	_shapes[Pose.PINCH] = HandRig.Shape.make({&"index": Vector2(396, 388), &"thumb": Vector2(382, 394), &"middle": Vector3(0.1, 0.21, 0.09), &"ring": Vector3(0.0, 0.44, 0.09)})
	_shapes[Pose.FLIP] = _shapes[Pose.PINCH]
	_shapes[Pose.WRITE] = HandRig.Shape.make({&"index_long": 0.8, &"thumb_long": 0.7, &"root": -0.035, &"tip": 0.09, &"middle": Vector3(-0.66, 1.31, 0.52), &"ring": Vector3(-0.73, 1.4, 0.52)})
	_shapes[Pose.SHADE] = HandRig.Shape.make({&"index_long": 0.95, &"thumb_long": 0.72, &"root": -0.1, &"tip": -0.1, &"middle": Vector3(-0.8, 1.22, 0.52), &"ring": Vector3(-0.87, 1.31, 0.52)})
	_spread_out = HandRig.Shape.make({&"index": Vector2(455, 338), &"thumb": Vector2(318, 372), &"root": -0.1, &"middle": Vector3(0.31, -0.38, -0.17), &"ring": Vector3(0.35, -0.26, 0.0)})


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shadow = CanvasGroup.new()
	add_child(_shadow)
	for i in 2:
		var hand := HandRig.new()
		hand.scale = Vector2.ONE * SCALE_DOWN
		(_shadow if i == 0 else self).add_child(hand)
		if i == 0:
			hand.modulate = Color.BLACK
		_hands.append(hand)
	_show()


## 書頁畫在手和這一層的中間（這一層要和手同一個父節點）。
func thumb_on(layer: Node2D) -> void:
	_over = layer
	for i in 2:
		var thumb := HandRig.new()
		thumb.scale = Vector2.ONE * SCALE_DOWN
		thumb.modulate = Color(0, 0, 0, 0.34)
		thumb.only_thumb = true
		layer.add_child(thumb)
		_thumbs.append(thumb)
	_show()


## 伸進來或收回去；await 可以等它到位。
func come(inside: bool) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if inside else Tween.EASE_IN)
	tween.tween_property(self, "_down", 0.0 if inside else WAIT_BELOW, COME_IN)
	await tween.finished


## 要的動作已經擺在畫面裡，不是正在退出去換。
func settled() -> bool:
	return _drop <= 0.0 and _next == pose


## 已經在畫面外：下次再從下面伸進來。
func stay_out() -> void:
	_down = WAIT_BELOW


## 手指已經貼著了：從這一刻起東西和手是一起的。
func grab(weight: CounterWeight) -> void:
	follows = weight
	_holds = true


## 筆平放在 on 上面：筆尖在 at，筆桿朝 angle。
func lay_pen(on: Node2D, at: Vector2, angle: float) -> void:
	pen_on = on
	pen_at = Transform2D(angle, at)
	pen_up = 0.0
	for i in 2:
		var pen := HandRig.lying_pen()
		pen.transform = Transform2D(angle, Vector2.ONE * SCALE_DOWN, 0.0, at + (PEN_SHADOW if i == 0 else Vector2.ZERO))
		pen.modulate = Color(0, 0, 0, 0.45) if i == 0 else Color(BRIGHT.y, BRIGHT.y, BRIGHT.y)
		on.add_child(pen)
		_lying.append(pen)


func _let_lie(lying: bool) -> void:
	for pen in _lying:
		pen.visible = lying


## 放在桌上的筆要捏的地方（畫面座標）。
func pen_grip() -> Vector2:
	return pen_on.position + pen_at * Vector2(PEN_HOLD, 0.0)


## 張著手伸過去、合起來捏住筆桿、拿起來順進手裡，筆尖停在 nib 上面。
func take_pen(nib: Vector2) -> void:
	pose = Pose.PINCH
	spread = 0.75
	_open = 0.75
	height = 0.4
	goal = pen_grip() + Vector2(5, 9)
	await come(true)
	_let_lie(false)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "goal", pen_grip(), 0.2)
	tween.parallel().tween_property(self, "height", 0.06, 0.2)
	tween.tween_property(self, "spread", 0.08, 0.2)
	tween.tween_interval(0.12)
	await tween.finished
	Sfx.play(&"felt_slide", -20.0)
	_change_grip(Pose.WRITE, pen_on.position + pen_at.origin)
	var up := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(self, "goal", nib + Vector2(6, -13), 0.42)
	up.parallel().tween_property(self, "pen_up", 1.0, 0.36)
	up.parallel().tween_property(self, "height", 0.45, 0.3)
	up.tween_property(self, "goal", nib, 0.2)
	up.parallel().tween_property(self, "height", 0.06, 0.2)
	await up.finished


## 筆放回原來的地方：先放平，手指才張開。
func leave_pen() -> void:
	var down := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	down.tween_property(self, "goal", pen_on.position + pen_at.origin, 0.42)
	down.parallel().tween_property(self, "pen_up", 0.0, 0.42)
	down.parallel().tween_property(self, "height", 0.06, 0.42)
	await down.finished
	Sfx.play(&"felt_slide", -22.0)
	spread = 0.08
	_open = 0.08
	_change_grip(Pose.PINCH, pen_grip())
	await get_tree().create_timer(0.16).timeout
	create_tween().tween_property(self, "spread", 0.7, 0.2)
	await get_tree().create_timer(0.14).timeout
	_let_lie(true)
	await come(false)


## 手指已經捏著平放的筆：手不動，只是從「捏著」算改成從「筆尖」算（或反過來）。
func _change_grip(to: Pose, at: Vector2) -> void:
	var shift := _shift
	goal = at
	pose = to
	_shift = shift


func _process(delta: float) -> void:
	lift = move_toward(lift, 1.0 if pose == Pose.GRIP else 0.0, delta * 6.0)
	_shift = _shift.lerp(Vector2.ZERO, 1.0 - exp(-11.0 * delta))
	_open = lerpf(_open, minf(spread, MAX_OPEN), 1.0 - exp(-20.0 * delta))
	_reshape = minf(1.0, _reshape + delta / RESHAPE)
	var leaving := (_next in FROM_BACK) != (pose in FROM_BACK)
	_drop = move_toward(_drop, 1.0 if leaving else 0.0, delta / SWAP)
	if leaving and _drop >= 1.0:
		pose = _next
	if follows != null:   # 東西先動完，手才照著擺，兩個不會差一格
		var held := follows.hold_at()
		_holds = _holds or goal.distance_to(held) < 1.5
		goal = held if _holds else goal.lerp(held, 1.0 - exp(-28.0 * delta))
	var pace := (goal.x - _last.x) / maxf(delta, 0.001) if _last.is_finite() else 0.0
	_last = goal
	_wrist = goal - (goal - _wrist.lerp(goal, 1.0 - exp(-WRIST_FOLLOW * delta))).limit_length(_reach())
	var step := minf(delta, 1.0 / 30.0)
	_lean_speed += ((clampf(-pace * (0.0002 if pose == Pose.FLIP else 0.0007), -LAG, LAG) - _lean) * 190.0 - _lean_speed * 17.0) * step
	_lean += _lean_speed * step
	_show()


## 筆尖這一格才走到這裡（墨水畫好以後）：手馬上跟到，不差一格。
func reach_to(at: Vector2) -> void:
	goal = at
	_wrist = goal - (goal - _wrist).limit_length(_reach())
	_show()


## 筆尖貼著紙才用手指寫；提起來移動的時候是手臂帶著走，手指不伸長。
func _reach() -> float:
	return FINGER_REACH * minf(smoothstep(0.4, 0.1, height), pen_up)


func _writes() -> bool:
	return pose == Pose.WRITE or pose == Pose.SHADE


## 這一刻手指該怎麼擺（不管還在路上）。
func _shape() -> HandRig.Shape:
	var shape := _shapes[pose]
	if pose == Pose.PINCH or pose == Pose.FLIP:
		shape = shape.mix(_spread_out, _open)
	elif _writes():
		# 筆順進虎口多少，手指就從捏的樣子變成握筆的樣子多少；指腹一直在筆桿兩邊。
		shape = _shapes[Pose.PINCH].mix(shape, smoothstep(0.0, 1.0, pen_up))
		HandRig.hold(shape, _stick(), _held())
	return shape if _reshape >= 1.0 or (pen_on != null and pose == Pose.WRITE) else _was.mix(shape, smoothstep(0.0, 1.0, _reshape))


func _stick() -> HandRig.Stick:
	return HandRig.Stick.PEN if pose == Pose.WRITE else HandRig.Stick.PENCIL


## 手裡的筆（手的座標）：筆尖在哪裡、朝哪裡。手腕還沒跟上的那一段由手指伸出去；剛從桌上捏起來的筆還平躺著，慢慢順進虎口。
func _held() -> Transform2D:
	var nib := TOUCH[pose] + (goal - _wrist).rotated(-rotation) / SCALE_DOWN
	var lean := HandRig.lean_from(_stick(), nib)
	if pen_on != null and pen_up < 1.0:
		var flat := pen_on.rotation + pen_at.get_rotation() - rotation
		var part := smoothstep(0.0, 1.0, pen_up)
		nib = (TOUCH[Pose.PINCH] - Vector2.from_angle(flat) * HandRig.GRIP_BACK).lerp(nib, part)
		lean = lerp_angle(flat, lean, part)
	return Transform2D(lean, nib)


func _show() -> void:
	position = goal + Vector2(0.0, _down + (OUT_OF_VIEW - goal.y) * _drop * _drop - lift * CounterWeight.RISE + dip)
	var elbow := WRITE_SHOULDER if pose == Pose.WRITE else (SHADE_SHOULDER if pose == Pose.SHADE else SHOULDER)
	if pose == Pose.WRITE:
		elbow = SHOULDER.lerp(WRITE_SHOULDER, smoothstep(0.0, 1.0, pen_up if pen_on != null else _reshape))
	rotation = position.direction_to(elbow).angle() - PI * 0.5 + _lean * (0.25 if _writes() else 1.0)
	var touch := _held().origin if _writes() else TOUCH[pose]
	var shape := _shape()
	var tone := lerpf(BRIGHT.x, BRIGHT.y, smoothstep(60.0, LIGHT_REACH, position.distance_to(lamp)))
	_hands[1].modulate = Color(tone, tone, tone)
	var flat := pose == Pose.SHADE
	_shadow.position = (Vector2.ZERO if flat else SHADOW_NEAR).lerp(SHADOW_FAR, height).rotated(-rotation)
	_shadow.scale = Vector2.ONE * (SHADE_SPREAD if flat else 1.0)
	_shadow.rotation = SHADE_TURN if flat else 0.0
	_shadow.self_modulate = Color(1, 1, 1, lerpf(0.5, 0.2, height))
	for hand in _hands:
		_place(hand, shape, touch)
	if _over != null:
		_over.visible = pose == Pose.FLIP
		_over.transform = transform
		for i in _thumbs.size():
			_place(_thumbs[i], shape, touch)
			if i == 0:
				_thumbs[i].position += Vector2(1.6, 2.2)
			else:
				_thumbs[i].modulate = _hands[1].modulate


func _place(hand: HandRig, shape: HandRig.Shape, touch: Vector2) -> void:
	hand.position = (_shift - touch) * SCALE_DOWN
	hand.from_back = pose in FROM_BACK
	hand.stick = HandRig.Stick.PENCIL if pose == Pose.SHADE else HandRig.Stick.PEN if pose == Pose.WRITE or (not _lying.is_empty() and not _lying[0].visible) else HandRig.Stick.NONE
	if hand.stick != HandRig.Stick.NONE and not hand.only_thumb:
		if _writes():
			var held := _held()
			hand.nib = held.origin
			hand.lean = held.get_rotation()
		else:   # 筆還平放在桌上，手指在它兩邊；影子貼著它
			var shadow := hand.get_parent() != self
			var under := transform * (_shadow.transform if shadow else Transform2D.IDENTITY) * hand.transform
			var lies := under.affine_inverse() * Transform2D(0.0, PEN_SHADOW if shadow else Vector2.ZERO) * pen_on.transform * pen_at
			hand.nib = lies.origin
			hand.lean = lies.get_rotation()
	hand.pose(shape)
