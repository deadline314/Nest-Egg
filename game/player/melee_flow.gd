class_name MeleeFlow
extends RefCounted
## 連段的銜接（NE-597）：下一刀從上一刀停下來的地方直接接過去，中間不回持刀姿勢。
## 只決定畫面上現在演哪一招、演到哪裡、刀在哪；出手時間、判定與傷害都照 MeleeModule。
##  - 收招時已經按了下一下：後半段直接演下一刀的預備，真的出手時也從預備開始演。
##  - 換招的那一格記下刀的位置與速度，用沒有回彈的彈簧收掉差距，刀走的是連續的弧線。
## 招式組的 flow 寫 true 才啟用（MeleeSet.flows）。

## 換招的差距每秒收掉多快：照離出手還有多久來定，出手前剛好收完，刀不會先到位再停著等。
const CATCH_UP := Vector2(14.0, 60.0)
const CATCH_SPAN := 4.5
## 上一招的姿勢還占這麼多以上才算接得上，否則照舊從持刀姿勢開始。
const LINK_FROM := 0.5
## 架起武器時每秒追上多快。
const GUARD_CATCH := 34.0
## 刀被彈回來 1 弧度，握把往身體縮幾單位。
const STRIKE_REACH := 6.0
## 刀和下一招的預備差這麼多弧度以上，就不能只挑近的方向轉。
const HALF_TURN := 2.4

var move: Dictionary = {}
var progress := -1.0
## 正在演還沒出手的下一刀。
var early := false

## 骨架這一格多快追上姿勢（每秒）；0＝照動作資料。
var pull := 0.0

## 這一格整個人轉多少（骨盆、胸口、頭）與武器比胸口多轉多少（MeleeMove.spin）；不轉身是 0。
var spin := Vector3.ZERO
var weapon_turn := 0.0
## 手掌比武器多轉多少（MeleeMove.hand_turn）：換成反手握的那一下，手腕走近路，刀在手裡多轉半圈。
var hand_turn := 0.0

var _linked := false
var _catch := CATCH_UP.y
var _shown := Vector3.ZERO  # 握把方向、距離、武器角度
var _rate := Vector3.ZERO
var _offset := Vector3.ZERO
var _offset_rate := Vector3.ZERO
var _grip_offset := 0.0
var _grip_rate := 0.0


## 這一格演哪一招；weight 是上一格招式姿勢占多少。
func pick(melee: MeleeModule, weight: float) -> void:
	early = false
	if not melee.is_active():
		spin = Vector3.ZERO
		weapon_turn = 0.0
		move = {}
		progress = -1.0
		return
	var next := melee.coming_attack() if melee.set_in_use.flows() else {}  # 其他招式組只有從格擋出的那一招會進來
	early = not next.is_empty()
	var wanted := next if early else melee.attack
	if not is_same(wanted, move):
		_linked = weight > LINK_FROM
		move = wanted
		_offset = Vector3.INF
		_catch = clampf(CATCH_SPAN / maxf(0.001, melee.until_strike(move, early)), CATCH_UP.x, CATCH_UP.y)
	var ready := MeleeMove.windup_at(move)
	progress = ready if early else melee.pose_progress()
	if _linked:
		progress = maxf(progress, ready)
	pull = _catch if _linked and progress <= ready else 0.0


## 正從上一招接過來：招式姿勢已經滿了，不用再淡入一次。
func is_linked() -> bool:
	return _linked


## 打到東西：刀往回退 kick 弧度，drag 秒內退到最遠再追上原本的路徑。只動畫面上的刀，出手與判定的時間不變。
func strike(kick: float, drag: float) -> void:
	if kick <= 0.0 or not _offset.is_finite():
		return
	_catch = 1.0 / maxf(drag, 0.02)
	var back := -signf(_rate.z) * kick
	_offset_rate += Vector3(back * 0.5, -kick * STRIKE_REACH, back) * _catch * exp(1.0)


## 用武器格擋（MeleeGuard）：換段的時候從現在的位置接過去；從招式直接架起來就不先回持刀姿勢。
func pick_guard(guard: MeleeGuard, weight: float) -> void:
	early = false
	move = guard.move
	if guard.jumped:
		guard.jumped = false
		_linked = weight > LINK_FROM
		_offset = Vector3.INF
		_catch = GUARD_CATCH
	progress = maxf(guard.progress, MeleeGuard.RAISED) if _linked and guard.part == MeleeGuard.Part.RAISE else guard.progress
	pull = GUARD_CATCH if _linked and guard.part == MeleeGuard.Part.RAISE else 0.0


## 招式照原本的路徑演（沒有啟用 flow）時也記著刀在哪，接著架起來才接得上。
func watch(path_now: PackedFloat32Array, delta: float) -> void:
	if path_now.is_empty():
		return
	var now := Vector3(path_now[0], path_now[1], path_now[0] + path_now[2])
	_rate = (now - _shown) / maxf(delta, 0.0001)
	_shown = now


## 刀現在的 (握把方向, 握把離肩膀的距離, 武器相對這個方向的傾角)。
func path(melee: MeleeModule, delta: float) -> PackedFloat32Array:
	var sample := melee.path_of(move, progress)
	var turn := MeleeMove.spin_at(move, progress)
	var turned := turn[3] if not turn.is_empty() else 0.0
	if cos(turned) * cos(weapon_turn) < 0.0 and not _offset.is_finite():
		# 同一個指向有兩種寫法：朝後（沒轉）＝朝前再轉半圈。換成新招用的那一種，刀才不會多掃半圈。
		_shown.z = PI - _shown.z
		_rate.z = -_rate.z
	weapon_turn = turned
	spin = Vector3(turn[0], turn[1], turn[2]) if not turn.is_empty() else Vector3.ZERO
	if sample.is_empty():
		return sample
	var target := Vector3(sample[0], sample[1], sample[0] + sample[2])
	var grip := MeleeMove.hand_turn(move, progress)
	if not _offset.is_finite():
		_offset = _shown - target if _linked else Vector3.ZERO
		_offset = Vector3(wrapf(_offset.x, -PI, PI), _offset.y, wrapf(_offset.z, -PI, PI))
		_grip_offset = hand_turn - grip if _linked else 0.0
		_grip_rate = 0.0
		if absf(_grip_offset) > 0.1:
			_offset.z = wrapf(_offset.z + _grip_offset, -PI, PI) - _grip_offset
		elif _linked and absf(_offset.z) > HALF_TURN:  # 差將近半圈，往哪邊轉都算近：照這一招自己舉刀的方向走，刀才不會從腳邊繞上去
			var start := melee.path_of(move, 0.0)
			var from := start[0] + start[2]
			_offset.z = from + wrapf(_shown.z - from, -PI, PI) - target.z
		_offset_rate = _rate if _linked else Vector3.ZERO
		_shown = target + _offset  # 同一個角度可能差整圈：換成新招的寫法，不然下一格的速度會多算一整圈
	var step := (_offset_rate + _offset * _catch) * delta
	var decay := exp(-_catch * delta)
	_offset = (_offset + step) * decay
	_offset_rate = (_offset_rate - step * _catch) * decay
	var grip_step := (_grip_rate + _grip_offset * _catch) * delta
	_grip_offset = (_grip_offset + grip_step) * decay
	_grip_rate = (_grip_rate - grip_step * _catch) * decay
	hand_turn = grip + _grip_offset
	var now := target + _offset
	_rate = (now - _shown) / maxf(delta, 0.0001)
	_shown = now
	return PackedFloat32Array([now.x, now.y, now.z - now.x])
