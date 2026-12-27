class_name DoorAct
extends Node
## 凜用手開門（BG-165）：走到門把旁邊、手碰到把手；鎖著的拉兩下，能開的推開（捲門往上抬、艙蓋掀開），再走進去。
## 這裡只管她的身體；門板怎麼動、把手現在在哪裡由門自己說。被打到、死掉、進過場就放手，門回到原樣。
##
## 門要有這幾個方法（Portal、ShutDoor）：
##   act_grip() -> Vector2       手現在該放的地方（世界座標）
##   act_side() -> int           平常站在把手的哪一邊（-1 左、1 右）；那一邊站不下就換另一邊
##   act_seconds() -> float      從手碰到到門開好幾秒
##   act_work(t: float)          開門：t 從 0 到 1
##   act_pull(amount: float)     鎖著：-1～1，拉扯的力道
##   act_through() -> Vector2    開到幾成（x）的時候往門裡走、走到哪裡（y，世界 x）；x 大於 1＝不走進去
##   act_cancel()                沒做完就停了
##   act_lit() -> bool           （可省略）門裡亮著，走進去不變暗
## 要爬的（ServiceShaft）多三個：
##   act_leave(player, t) -> bool   門開好以後她怎麼離開；回傳 true 的那一刻才換區
##   act_arrive(player, t) -> float 從另一頭過來：t 從 0 到 1；回傳要走到的世界 x（NAN＝還在爬，留在原地）
##   act_release(player)            把她的樣子還回去

## 手碰到以前、碰到之後、拉扯、放手各幾秒。
const WALK_MAX := 0.7
const REACH := 0.2
const PULLS := 0.62
const LET_GO := 0.22
## 站在把手旁邊多遠（像素）；差這麼近就算到了。
const STAND := 13.0
const NEAR := 1.6
## 門板跑到手臂外面多遠就完全放開；搆不到時上身最多往前傾幾弧度。
const LET_GO_FAR := 11.0
const PALM := 1.6
const LEAN := 0.3
## 把手比這低就要蹲下去（離地像素）；站著時肩膀約 45，手臂 21。越低上身越往前彎、膝蓋越彎。
const LOW_GRIP := 31.0
## 低到這個程度才蹲，不然彎一點腰就摸得到。
const CROUCH_BELOW := 0.3
const STOOP := 0.85
const SINK := 4.0
## 補那一截最多彎幾像素：把手不低的時候只彎一點點，低的才真的彎下去。
const SINK_EASY := 2.5
const SINK_MAX := 9.0
## 走進門裡時身體暗到幾成，花幾秒；換區時畫面蓋住前最多撐幾秒。
const DOORWAY_SHADE := Color(0.3, 0.32, 0.4)
## 裡面亮著的（電梯）只暗這麼多。
const LIT_SHADE := 0.3
const DOORWAY_SECONDS := 0.3
const HOLD_LIMIT := 2.4
## 拉不開時按這些就放手，不必等動作做完。
const BREAK_OFF: Array[StringName] = [&"move_left", &"move_right", &"jump", &"dash", &"shoot"]

enum Step { WALK, REACH, WORK, LET_GO, LEAVING, ARRIVING }

var _door: Node2D
var _player: Player
var _opens := false
## 門拉不動的那一刻，或門開到走得進去的那一刻叫一次。
var _done: Callable
var _told := false
var _step := Step.WALK
var _t := 0.0
var _side := 1.0
var _put_away := false
## 正把她定在原地（手在門把上）。
var _held := false
var _arrive_seconds := 0.0


## 現在能不能好好地伸手（站在地上、手上沒有扛東西、沒有別的演出）。不能的話門照舊直接開。
static func can_act(player: Player) -> bool:
	return is_instance_valid(player) and not player.is_dead() and player.state == Player.State.NORMAL and player.is_on_floor() \
			and not player.is_on_phone() and player.carry.pose() == &"" and not player.interaction.active and player.shouldered == 0 \
			and player._visual is PlayerVisual and not Story.is_cinematic_active()


static func start(door: Node2D, player: Player, opens: bool, done: Callable, hands := true) -> DoorAct:
	var act := DoorAct.new()
	act.name = "DoorAct"
	act._door = door
	act._player = player
	act._opens = opens
	act._done = done
	act._side = act._pick_side()
	if not hands:   # 已經開著的門、樓梯間、巷口：直接走進去
		act._step = Step.LEAVING
	door.add_child(act)
	return act


## 從另一頭爬過來。
static func arrive(door: Node2D, player: Player, seconds: float) -> DoorAct:
	var act := DoorAct.new()
	act.name = "DoorAct"
	act._door = door
	act._player = player
	act._told = true
	act._opens = true
	act._arrive_seconds = seconds
	act._step = Step.ARRIVING
	door.add_child(act)
	return act


func _init() -> void:
	process_physics_priority = 60   # 排在玩家的骨架之後，手才放得到把手上


func _ready() -> void:
	_put_away = not _player.is_noncombat_room()
	if _put_away:
		_player.set_noncombat_room(true)
	_player.health.damaged.connect(_interrupted)
	if _step == Step.ARRIVING:
		_player.cart_drive = 0.0
		_door.call(&"act_arrive", _player, 0.0)


func _exit_tree() -> void:
	_give_back()


## 把手的哪一邊站得下。
func _pick_side() -> float:
	var wanted := float(_door.call(&"act_side"))
	for side: float in [wanted, -wanted]:
		if WorldPropAction.route_clear(_player, Vector2(_station(side), _player.global_position.y)):
			return side
	return wanted


func _station(side: float) -> float:
	return (_door.call(&"act_grip") as Vector2).x + side * STAND


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	if not is_instance_valid(_player) or _player.is_dead() or (_told and (Story.is_cinematic_active() or GameplayLock.is_locked())):
		stop()
		return
	_t += delta
	match _step:
		Step.WALK:
			_walk()
		Step.REACH:
			_hold(smoothstep(0.0, REACH, _t))
			if _t >= REACH:
				_next(Step.WORK)
		Step.WORK:
			if _opens:
				_open()
			else:
				_pull()
		Step.LET_GO:
			_hold(1.0 - smoothstep(0.0, LET_GO, _t))
			if _t >= LET_GO:
				stop()
		Step.LEAVING:
			_walk_to((_door.call(&"act_through") as Vector2).y, 0.6)
			var gone := true
			if _door.has_method(&"act_leave"):
				gone = _door.call(&"act_leave", _player, _t)
			else:
				_shade(_t / DOORWAY_SECONDS)
			if gone:
				_tell()
			if _t > HOLD_LIMIT:   # 沒有真的換區（存檔失敗、對話完留在原地）
				stop()
		Step.ARRIVING:
			if not _held and _t < 0.1:   # 剛生成的那幾格還沒站到地上，先讓她落地再定住，不然會停在半空的姿勢
				_t = 0.0
				if _player.is_on_floor() and absf(_player.velocity.x) < 1.0:
					_hold_still(true)
			var aside := float(_door.call(&"act_arrive", _player, minf(_t / _arrive_seconds, 1.0)))
			if is_finite(aside):
				if _held:
					_hold_still(false)
				_walk_to(aside, 0.7)
			if _t >= _arrive_seconds:
				stop()


func _next(step: Step) -> void:
	_step = step
	_t = 0.0


## 真的走過去，不是滑過去。
func _walk() -> void:
	var off := _walk_to(_station(_side), 0.7)
	if (absf(off) < NEAR and absf(_player.velocity.x) < 12.0) or _t > WALK_MAX:
		_player.cart_drive = NAN
		_player.facing = int(-_side)
		_hold_still(true)
		(_player._visual as PlayerVisual)._input.stand_close = true
		_next(Step.REACH)


func _walk_to(x: float, pace: float) -> float:
	var off := x - _player.global_position.x
	_player.cart_drive = 0.0 if absf(off) < NEAR else clampf(off / 12.0, -pace, pace)
	return off


func _open() -> void:
	var t := minf(_t / float(_door.call(&"act_seconds")), 1.0)
	_door.call(&"act_work", t)
	var through: Vector2 = _door.call(&"act_through")
	if t >= through.x:
		# 門開到走得進去：放開門把，往裡走一步。
		if _held:
			_hold_still(false)
			_player.is_crouching = false
		_walk_to(through.y, 0.6)
	_hold(1.0 - smoothstep(through.x + 0.1, through.x + 0.4, t))
	if t >= 1.0 and through.x <= 1.0:
		_next(Step.LEAVING)
	elif t >= 1.0:
		_tell()
		_next(Step.LET_GO)


## 拉兩下，第二下比較用力。
func _pull() -> void:
	var t := _t / PULLS
	var amount := 0.0 if t >= 1.0 else sin(t * TAU * 2.0) * lerpf(0.65, 1.0, t)
	_door.call(&"act_pull", amount)
	_hold(1.0)
	if _t > 0.06:
		_tell()
	var broken_off := false
	for action in BREAK_OFF:
		broken_off = broken_off or Input.is_action_just_pressed(action)
	if t >= 1.0 or broken_off:
		_door.call(&"act_pull", 0.0)
		_next(Step.LET_GO)


func _hold_still(on: bool) -> void:
	_held = on
	_player.set_avoidance_held(on)


func _tell() -> void:
	if _told:
		return
	_told = true
	if _done.is_valid():
		_done.call()


func _hold(weight: float) -> void:
	var rig := (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		return
	var grip: Vector2 = _door.call(&"act_grip")
	var low := clampf((LOW_GRIP - (_player.global_position.y - grip.y)) / LOW_GRIP, 0.0, 1.0)
	_player.is_crouching = low > CROUCH_BELOW and weight > 0.35 and _held
	var reach := rig.arm_length(&"front") - PALM
	var bend := (0.12 + STOOP * low) * weight
	rig.bow(bend, -0.35 * low * weight)
	var shoulder := rig.bone(&"arm_front_upper").global_position
	# 彎了腰還差一截就把膝蓋彎下去，剛好補那一截。
	var across := minf(absf(grip.x - shoulder.x), reach * 0.8)
	var short := grip.y - shoulder.y - sqrt(reach * reach - across * across)
	rig.bow(0.0, 0.0, clampf(maxf(short, SINK * low), 0.0, lerpf(SINK_EASY, SINK_MAX, minf(low * 2.0, 1.0))) * weight)
	shoulder = rig.bone(&"arm_front_upper").global_position
	var away := shoulder.distance_to(grip)
	weight *= 1.0 - smoothstep(reach + 2.0, reach + LET_GO_FAR, away)   # 門板跑遠了就鬆手
	if weight <= 0.0:
		return
	(_player._visual as PlayerVisual)._input.hand_grip_front = _step == Step.WORK
	rig.place_hand(&"front", shoulder + (grip - shoulder).limit_length(reach), Vector2(_player.facing, 0.4 * low).angle(), weight, null, LEAN)


func _shade(t: float) -> void:
	var lit := bool(_door.call(&"act_lit")) if _door.has_method(&"act_lit") else false
	_player._visual.modulate = Color.WHITE.lerp(Color.WHITE.lerp(DOORWAY_SHADE, LIT_SHADE) if lit else DOORWAY_SHADE, clampf(t, 0.0, 1.0))


func _interrupted(_info: DamageInfo) -> void:
	stop()


## 放手，把身體還給玩家。
func stop() -> void:
	if not is_queued_for_deletion():
		if not _told or not _opens:
			_door.call(&"act_cancel")
		queue_free()
	_give_back()


func _give_back() -> void:
	if not is_instance_valid(_player):
		return
	var player := _player
	_player = null
	if player.health.damaged.is_connected(_interrupted):
		player.health.damaged.disconnect(_interrupted)
	player.cart_drive = NAN
	if is_instance_valid(_door) and _door.has_method(&"act_release"):
		_door.call(&"act_release", player)
	player._visual.modulate = Color.WHITE
	if not player.is_dead():
		player.is_crouching = false
		if _held:
			player.set_avoidance_held(false)
	if _put_away:
		player.set_noncombat_room(false)
	var input := (player._visual as PlayerVisual)._input
	input.stand_close = false
	input.hand_grip_front = false
