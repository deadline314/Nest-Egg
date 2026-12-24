class_name ThornDischarge
extends Node2D
## 棘放電（NE-560 第 3 步）的演出：身體閃兩下、每下一聲，電從身上往兩邊的地面竄，竄到哪裡就打到哪裡，放出來的那一下整片地面都是電。
## 平常是一招，召雷時他舉著手也會放；什麼時候放、打中誰由 ThornBoss 決定。

const FLASHES := [0.2, 0.6]
const RELEASE_TIME := 0.28
const COLOR := Color(0.55, 0.88, 1.0)

var _boss: ThornBoss
var _seconds := 0.9
var _radius := 52.0
## 預兆走到哪裡（0～1）；負數＝沒有在放。
var _t := -1.0
var _flashed := 0
var _bright := 0.0
var _release := 0.0
var _fx: TelegraphFx


func _init() -> void:
	name = "Discharge"


func setup(boss: ThornBoss) -> void:
	_boss = boss


func begin(seconds: float, radius: float) -> void:
	_seconds = maxf(0.1, seconds)
	_radius = radius
	_t = 0.0
	_flashed = 0


func is_warning() -> bool:
	return _t >= 0.0


## 被打斷或倒下。
func cancel() -> void:
	_t = -1.0


## 每物理影格呼叫；回傳 true 的那一格就是放電。
func advance(delta: float) -> bool:
	if _t < 0.0:
		return false
	_t += delta / _seconds
	if _flashed < FLASHES.size() and _t >= FLASHES[_flashed]:
		_flash(_flashed)
		_flashed += 1
	if _t < 1.0:
		return false
	_t = -1.0
	_release = RELEASE_TIME
	if not Settings.get_reduce_flashes():
		Fx.flash_light(_boss.body_center(), COLOR, _radius * 1.3, 0.8, 0.2)
	Sfx.play(&"arc_discharge", 0.0, 0.03, 2)
	Feel.shake_strength(2.4, 0.14)
	return true


func _flash(index: int) -> void:
	_bright = 1.0
	if _boss.rig != null:
		_boss.rig.flash(1.0, Color(0.72, 1.0, 1.15))
	Fx.arc(_boss.mast_tip(), _boss.hand_point(), COLOR, 0.14, 1.2, 0.35, 0 if Settings.get_reduce_flashes() else 1)
	Sfx.play(&"short_circuit", -8.0 + 3.0 * index, 0.0, 1, 1.0 + 0.12 * index)


func _physics_process(delta: float) -> void:
	if _t < 0.0 and _release <= 0.0 and _bright <= 0.0:
		return
	_bright = maxf(0.0, _bright - delta / 0.3)
	_release = maxf(0.0, _release - delta)
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	var feet := global_position
	var side := Vector2(_radius, 0.0)
	if _t >= 0.0:
		var amount := 0.3 + 0.4 * _t + 0.3 * _bright
		_fx.ground(feet - side, feet + side, amount, Palette.DANGER)
		for way: float in [-1.0, 1.0]:
			_fx.arc(_boss.body_center(), feet + side * way, amount, COLOR)
	if _release > 0.0:
		var fade := _release / RELEASE_TIME
		_fx.ground(feet - side, feet + side, fade, COLOR)
		for reach: float in [-1.0, -0.55, 0.6, 1.0]:
			_fx.arc(_boss.body_center(), feet + side * reach, fade, COLOR)
