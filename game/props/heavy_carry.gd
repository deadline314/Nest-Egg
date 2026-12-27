class_name HeavyCarry
extends Node2D
## 兩手抱一樣有重量的東西走幾步放下（NE-614 第六章的點歌簿）：先蹲低靠過去、手托到底下，撐起來的時候身體往後讓，
## 小步走，放下時彎腰、手最後才離開。演完自己收掉。

signal lifted
signal put_down
## 站直了。
signal settled

const FRONT: StringName = &"front"
const BACK: StringName = &"back"
## 東西在世界裡多寬（像素）。
const WIDE := 21.0
## 房間裡沒有螢幕亮。
const IN_ROOM := Color(0.66, 0.62, 0.56)
const REACH_SECONDS := 0.5
const LIFT_SECONDS := 0.75
const PUT_SECONDS := 0.85
const LEAVE_SECONDS := 0.45
## 站在離東西多遠的地方搬。
const FROM := 13.0
const WALK_MAX := 1.2
const CARRY_MAX := 4.0
## 抱著走多快（玩家走路的幾成）。
const HEAVY := 0.3
## 抱在肚子前面：離肩膀多遠（以手臂長為 1）。
const HOLD := Vector2(0.74, 0.74)
const LEAN := 0.34
const SINK := 5.0
## 撐起來和走路時往後讓。
const BACKWARD := -0.09
const SAG := 2.0
const BEND := 0.55

enum Step { WALK, REACH, LIFT, CARRY, PUT, LEAVE }

var art: Texture2D
var _player: Player
var _source := Vector2.ZERO
var _target := Vector2.ZERO
var _step := Step.WALK
var _time := 0.0
var _walked := 0.0
var _box: Sprite2D


static func sprite_of(of: Texture2D) -> Sprite2D:
	return LunchboxHands.box_sprite(of, WIDE)


## from、to：東西的底中點，在哪裡、要放到哪裡。
func configure(player: Player, from: Vector2, to: Vector2) -> void:
	_player = player
	_source = from
	_target = to


func _ready() -> void:
	process_priority = 60
	process_physics_priority = 60   # 排在骨架之後
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	_player.set_noncombat_room(true)
	_box = sprite_of(art)
	_box.modulate = IN_ROOM
	_box.hide()
	add_child(_box)
	_face(_source.x)


func _exit_tree() -> void:
	_let_go()


func _let_go() -> void:
	if is_instance_valid(_player):
		_player.cart_drive = NAN
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)
	_player = null


func _face(x: float) -> void:
	_player.facing = 1 if x >= _player.global_position.x else -1
	_player.aim_dir = Vector2(_player.facing, 0.0)


## 走到 x；到了就站定。
func _go(x: float, pace: float, limit: float) -> bool:
	var off := x - _player.global_position.x
	_player.cart_drive = 0.0 if absf(off) < 1.5 else clampf(off / 12.0, -pace, pace)
	return (absf(off) < 1.5 and absf(_player.velocity.x) < 8.0) or _time > limit


func _next(step: Step) -> void:
	_step = step
	_time = 0.0


func _hold_still(hold: bool) -> void:
	_player.cart_drive = 0.0
	_player.set_avoidance_held(hold)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead():
		queue_free()
		return
	_time += delta
	match _step:
		Step.WALK:
			if _go(_source.x - FROM, 0.5, WALK_MAX):
				_hold_still(true)
				_face(_source.x)
				_next(Step.REACH)
		Step.REACH:
			if _time >= REACH_SECONDS:
				_box.show()
				lifted.emit()
				Sfx.play(&"foley_paper", -10.0, 0.0, 0, 0.7)
				_next(Step.LIFT)
		Step.LIFT:
			if _time >= LIFT_SECONDS:
				_hold_still(false)
				_next(Step.CARRY)
		Step.CARRY:
			_walked += absf(_player.velocity.x) * delta
			if _go(_target.x - FROM, HEAVY, CARRY_MAX):
				_hold_still(true)
				_face(_target.x)
				_next(Step.PUT)
		Step.PUT:
			if _time >= PUT_SECONDS:
				_box.hide()
				Sfx.play(&"mat_wood", -7.0, 0.0, 0, 0.62)
				Sfx.play(&"foley_paper", -13.0, 0.0, 0, 0.7)
				put_down.emit()
				_next(Step.LEAVE)
		Step.LEAVE:
			if _time >= LEAVE_SECONDS:
				_let_go()   # 先放開，接手的人才能自己抓住她；反過來槍會閃出來一下
				settled.emit()
				queue_free()
				return
	_pose()


func _pose() -> void:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		_box.global_position = _target if _step >= Step.PUT else _source
		return
	if _step == Step.WALK:
		return
	var side := float(_player.facing)
	var arm := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()) * rig.body_scale()
	var ease_in := smoothstep(0.0, 1.0, clampf(_time / {Step.REACH: REACH_SECONDS, Step.LIFT: LIFT_SECONDS, Step.PUT: PUT_SECONDS, Step.LEAVE: LEAVE_SECONDS}.get(_step, 1.0), 0.0, 1.0))
	# 彎下去多少、往後讓多少、手貼上去多少。
	var stoop := 0.0
	var back := 0.0
	var touch := 1.0
	match _step:
		Step.REACH:
			stoop = ease_in
			touch = ease_in
		Step.LIFT:
			stoop = 1.0 - ease_in
			back = smoothstep(0.25, 0.7, _time / LIFT_SECONDS)
		Step.CARRY:
			back = 1.0
		Step.PUT:
			stoop = ease_in
			back = 1.0 - ease_in
		Step.LEAVE:
			stoop = 1.0 - ease_in
			touch = 1.0 - ease_in
	rig.bow(LEAN * stoop + BACKWARD * back, 0.2 * maxf(stoop, 0.5 * back), SINK * stoop + SAG * back)
	var shoulder := rig.bone(&"arm_front_upper").global_position
	# 每走一步東西跟著沉一下。
	var held := shoulder + Vector2(HOLD.x * side, HOLD.y) * arm + Vector2(0.0, 0.9 * absf(sin(_walked * 0.22)))
	var at := held
	match _step:
		Step.REACH:
			at = _source
		Step.LIFT:
			# 先往上離開架子，再收到身體前面。
			var rise := smoothstep(0.12, 0.75, _time / LIFT_SECONDS)
			at = _source.lerp(held, smoothstep(0.35, 1.0, _time / LIFT_SECONDS))
			at.y = lerpf(_source.y - 3.0 * sin(PI * rise), held.y, smoothstep(0.4, 1.0, _time / LIFT_SECONDS))
		Step.PUT:
			at = held.lerp(_target, ease_in)
			at.y -= 3.0 * sin(PI * ease_in)
		Step.LEAVE:
			at = _target
	var lap := Vector2(-side * WIDE * 0.26, -0.5)
	rig.place_hand(FRONT, at + lap, Vector2(side, 0.15).angle(), touch, null, BEND)
	if _step != Step.REACH and _step != Step.LEAVE:
		_box.global_position = rig.hand_contact_global(FRONT) - lap
	var far := rig.bone(&"arm_back_upper").global_position
	var other := (_box.global_position if _box.visible else at) + Vector2(side * WIDE * 0.14, -0.5) - far
	rig.place_hand(BACK, far + other.limit_length(arm), Vector2(side, 0.15).angle(), touch)
