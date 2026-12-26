class_name RecorderHandover
extends Node2D
## 在街上把錄音機還給她（NE-612）：說話的時候提在凜伸出去的手上，說完她空出一隻手接過去、提在身邊。
## 對話時世界是停的，所以這裡一直都在跑；燈亮起來的棚子在兩條街外，凜走遠了才換過去（gone）。

signal gone

const HAND: StringName = &"front"
## 兩個人之間要留得下一台錄音機。
var apart := 40.0
## 開口說話時最多挪這麼多，站到兩隻手搆得到同一樣東西的距離。
const NUDGE := 26.0
const REACH := 0.96
## 說話時提在身前；要給的時候往她那邊伸。
const HOLD_OUT := Vector2(0.8, 0.6)
const HAND_OVER := Vector2(0.94, 0.34)
## 她握提把的另一頭，離中間多遠。
var handle_end := 7.0
const REACH_SECONDS := 0.45
const TAKE_SECONDS := 0.6
const OUT_OF_SIGHT := 420.0

var _player: Player
var _her: NpcActor
var _body: Node2D
## 手伸出去多少：1 是整隻伸著，0 是放下。
var out_amount := 1.0
## 說完話之後過了幾秒；負的是還在說。
var _passed := -1.0
var _taken := false
var _free := false
var _was_acting := false
## 接手那一刻機身和她的掌心差多少，提到身邊的時候收回零。
var _slack := Vector2.ZERO


func configure(player: Player, her: NpcActor) -> void:
	_player = player
	_her = her


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 60
	process_physics_priority = 60   # 排在兩個人的骨架之後
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	var side := signf(_player.global_position.x - _her.global_position.x)
	var step := Vector2(_her.global_position.x + side * apart - _player.global_position.x, 0.0)
	if side != 0.0 and absf(step.x) <= NUDGE and not _player.test_move(_player.global_transform, step):
		_player.global_position += step
	_player.facing = int(_toward())
	_was_acting = _her.acting
	_her.acting = true   # 東西還在兩個人中間，不轉回去做自己的事
	if not _her.data.hands_are_fixed(GameState.has_flag):
		_her.turn(-int(_toward()))
	_body = _make_body()
	add_child(_body)
	_carry()


## 手上拿的東西；換別的東西時改這裡和 _hung。
func _make_body() -> Node2D:
	var body := RecorderBody.new()
	body.lit = true
	body.fixed_antenna = true
	return body


## 話說完了：凜伸過去，她先握住提把的另一頭，再提到自己身邊。
func pass_over() -> void:
	_passed = 0.0
	_hold_still()
	_her.stow_held(HAND)
	var hand_at := _shoulder() + _reach_out(HAND_OVER) + Vector2(_toward() * handle_end, 0.0) - _her.global_position
	_her.reach({"hand": String(HAND), "space": "actor", "to": [hand_at.x, hand_at.y], "angle": Vector2(-_toward(), 0.2).angle(), "time": REACH_SECONDS})


## 手上的東西給出去之前不走動、不拿槍，臉也不跟著滑鼠轉開。
func _hold_still() -> void:
	_player.set_avoidance_held(true)
	_player.set_noncombat_room(true)
	_player.aim_dir = Vector2(_toward(), 0.0)   # 先轉好，視線才不會從頭頂繞過去
	_player.set_watching(true, _her)


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_her):
		queue_free()
		return
	if _passed >= 0.0:
		_passed += delta
		if not _taken and _passed >= REACH_SECONDS:
			_taken = true
			_slack = _body.global_position - _hung(_her.palm(HAND))
			_her.reach({"hand": String(HAND), "space": "carry", "load": 0.5, "time": TAKE_SECONDS})
		if _passed >= REACH_SECONDS + TAKE_SECONDS:
			_let_go()
		if _player.global_position.distance_to(_her.global_position) > OUT_OF_SIGHT:
			gone.emit()
			queue_free()
			return
	_carry()


func _physics_process(_delta: float) -> void:
	if is_instance_valid(_player) and is_instance_valid(_her):
		_carry()


func _exit_tree() -> void:
	if is_instance_valid(_her):
		_her.acting = _was_acting
	if _passed >= 0.0:
		_let_go()


func _let_go() -> void:
	if _free or not is_instance_valid(_player):
		return
	_free = true
	if is_instance_valid(_her):
		_her.acting = _was_acting
	_player.set_watching(false)
	_player.set_avoidance_held(false)
	_player.set_noncombat_room(false)


func _carry() -> void:
	var back := clampf((_passed - REACH_SECONDS) / TAKE_SECONDS, 0.0, 1.0)
	var at := Vector2.INF
	if back < 1.0:
		var out := HOLD_OUT.lerp(HAND_OVER, smoothstep(0.0, REACH_SECONDS, _passed))
		var rig := _rig()
		if rig != null:
			rig.place_hand(HAND, _shoulder() + _reach_out(out), Vector2(out.x * _toward(), out.y).angle(), (1.0 - smoothstep(0.0, 0.7, back)) * out_amount)
			at = _hung(rig.hand_contact_global(HAND))
	if _taken:
		at = _hung(_her.palm(HAND)) + _slack * (1.0 - smoothstep(0.0, 1.0, back))
	_body.visible = at.is_finite()
	if _body.visible:
		_body.global_position = at


## 提把在掌心，機身垂在下面。
func _hung(palm: Vector2) -> Vector2:
	return palm + Vector2(0.0, RecorderBody.handle_drop((_body as RecorderBody).width))


func _rig() -> CharacterRig:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	return rig if rig != null and rig.has_bone(&"arm_front_upper") else null


func _toward() -> float:
	return -1.0 if _her.global_position.x < _player.global_position.x else 1.0


func _shoulder() -> Vector2:
	var rig := _rig()
	return rig.bone(&"arm_front_upper").global_position if rig != null else _player.global_position + Vector2(0.0, -34.0)


## 往她那邊伸直手，掌心離肩膀多遠。
func _reach_out(way: Vector2) -> Vector2:
	var rig := _rig()
	var arm := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()) * rig.body_scale() * REACH if rig != null else 16.0
	return Vector2(way.x * _toward(), way.y).normalized() * arm
