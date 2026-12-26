class_name LunchboxHands
extends Node2D
## 凜手上的鐵便當盒（NE-614）：放到桌上，或一手拿著、另一手用指節敲三下。演完自己收掉。

signal knocked
signal put_down
## 站直了；有人接著說話的話，說完才把槍拿回來。
signal stood

const ART := preload("res://art/environment/scene_props/clinic/clinic__lunchbox.png")
## 盒子在世界裡多寬（像素）。
const WIDE := 13.0
const HOLD: StringName = &"front"
const FIST: StringName = &"back"
const OUT_SECONDS := 0.22
const KNOCKS: Array[float] = [0.3, 0.46, 0.62]
const KNOCK_SECONDS := 0.92
const PUT_SECONDS := 0.7
const LEAVE_SECONDS := 0.4
## 拿在胸前：離肩膀多遠（以手臂長為 1）。
const CHEST := Vector2(0.7, 0.62)
## 桌面只到大腿：上身往前彎、膝蓋跟著彎，手才放得到。
const STOOP := 0.5
const SINK := 7.0
const BEND := 0.5
const HEAD_DOWN := 0.22
## 站在離桌上那個位置多遠，手剛好放得到；先走過去再放。
const PUT_FROM := 13.0
const WALK_MAX := 0.9
## 敲之前指節離盒蓋多高。
const RAISE := 6.0

var _player: Player
## 要放在哪裡（盒底中點）；INF 是拿著敲。
var _desk := Vector2.INF
var _time := 0.0
## 正在走過去多久了；負的是到了。
var _walk := -1.0
var _hits := 0
var _box: Sprite2D
var _placed := false
var _stood := false


static func box_sprite() -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = ART
	sprite.scale = Vector2.ONE * WIDE / ART.get_width()
	sprite.offset = Vector2(0.0, -ART.get_height() * 0.5)   # 原點在盒底中間
	return sprite


func configure(player: Player, desk := Vector2.INF) -> void:
	_player = player
	_desk = desk


func _ready() -> void:
	process_priority = 60
	process_physics_priority = 60   # 排在骨架之後
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	if _desk.is_finite():
		_player.facing = 1 if _desk.x >= _player.global_position.x else -1
		_walk = 0.0
	_player.aim_dir = Vector2(_player.facing, 0.0)
	_player.set_avoidance_held(_walk < 0.0)
	_player.set_noncombat_room(true)
	_box = box_sprite()
	add_child(_box)
	_box.visible = _walk < 0.0
	_pose()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead():
		queue_free()
		return
	if _walk >= 0.0:
		_approach(delta)
		return
	_time += delta
	if _desk.is_finite():
		if not _placed and _time >= PUT_SECONDS:
			_placed = true
			Sfx.play(&"guard_bowl_down", -6.0)
			_box.hide()
			put_down.emit()
		if _time >= PUT_SECONDS + LEAVE_SECONDS:
			if not _stood:
				_stood = true
				stood.emit()
			elif not Story.is_cinematic_active():
				queue_free()
			return
	else:
		while _hits < KNOCKS.size() and _time >= KNOCKS[_hits]:
			_hits += 1
			Sfx.play(&"mat_metal", -2.0, 0.0, 0, 1.4 + 0.06 * _hits)
			knocked.emit()
		if _time >= KNOCK_SECONDS:
			queue_free()
			return
	_pose()


func _approach(delta: float) -> void:
	_walk += delta
	var off := _desk.x - _player.facing * PUT_FROM - _player.global_position.x
	_player.cart_drive = 0.0 if absf(off) < 1.5 else clampf(off / 14.0, -0.5, 0.5)
	if (absf(off) < 1.5 and absf(_player.velocity.x) < 8.0) or _walk > WALK_MAX:
		_walk = -1.0
		_player.cart_drive = NAN
		_player.set_avoidance_held(true)
		_box.show()


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.cart_drive = NAN
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)


func _pose() -> void:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		_box.global_position = _desk if _desk.is_finite() else _player.global_position + Vector2(_player.facing * 12.0, -34.0)
		return
	var side := float(_player.facing)
	var shoulder := rig.bone(&"arm_front_upper").global_position
	var arm := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()) * rig.body_scale()
	var chest := shoulder + Vector2(CHEST.x * side, CHEST.y) * arm
	var half := Vector2(-side * WIDE * 0.2, 0.0)   # 手掌托在盒底
	if _desk.is_finite():
		var weight := 1.0 - smoothstep(0.0, 1.0, clampf((_time - PUT_SECONDS) / LEAVE_SECONDS, 0.0, 1.0))
		var down := smoothstep(0.0, 1.0, minf(_time / PUT_SECONDS, 1.0)) * weight
		rig.bow(STOOP * down, HEAD_DOWN * down, SINK * down)
		var goal := chest.lerp(_desk + half, smoothstep(0.0, 1.0, clampf(_time / PUT_SECONDS, 0.0, 1.0)))
		rig.place_hand(HOLD, goal, Vector2(side, 0.25).angle(), weight * smoothstep(0.0, OUT_SECONDS, _time), null, BEND)
		_box.global_position = rig.hand_contact_global(HOLD) - half
		# 另一隻手扶著盒子的另一頭；還搆不到的時候先伸到底，不會跳進跳出。
		var far := rig.bone(&"arm_back_upper").global_position
		var reach := _box.global_position + Vector2(side * WIDE * 0.2, 0.0) - far
		rig.place_hand(FIST, far + reach.limit_length(arm), Vector2(side, 0.25).angle(), weight * smoothstep(0.0, OUT_SECONDS, _time))
		return
	var held := smoothstep(0.0, OUT_SECONDS, _time) * (1.0 - smoothstep(KNOCK_SECONDS - 0.2, KNOCK_SECONDS, _time))
	rig.place_hand(HOLD, chest, Vector2(side, 0.1).angle(), held)
	_box.global_position = rig.hand_contact_global(HOLD) - half
	var gap := RAISE
	for hit in KNOCKS:
		gap = minf(gap, absf(_time - hit) / 0.08 * RAISE)
	var lid := _box.global_position + Vector2(0.0, -WIDE * ART.get_height() / ART.get_width() - gap)
	rig.place_hand(FIST, lid, Vector2(side * 0.6, 1.0).angle(), held)
