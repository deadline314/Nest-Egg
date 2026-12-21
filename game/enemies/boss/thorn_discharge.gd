class_name ThornDischarge
extends Node2D
## 棘放電（NE-560 第 3 步）的演出：身體閃兩下、每下一聲，地上到肩膀的一道弧畫出範圍，放完一圈往外淡掉。
## 平常是一招，召雷時他舉著手也會放；什麼時候放、打中誰由 ThornBoss 決定。

const FLASHES := [0.2, 0.6]
const RING_TIME := 0.28
const COLOR := Color(0.55, 0.88, 1.0)
const SEGMENTS := 26

var _boss: ThornBoss
var _seconds := 0.9
var _radius := 52.0
## 預兆走到哪裡（0～1）；負數＝沒有在放。
var _t := -1.0
var _flashed := 0
var _bright := 0.0
var _ring := 0.0
var _dome := PackedVector2Array()


func _init() -> void:
	name = "Discharge"
	z_index = 20
	LightKit.mark_emissive(self)
	_dome.resize(SEGMENTS + 1)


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
	_ring = RING_TIME
	if not Settings.get_reduce_flashes():
		Fx.flash_light(_boss.body_center(), COLOR, _radius * 1.3, 0.8, 0.2)
	Sfx.play(&"zap", 0.0, 0.03, 2, 0.75)
	Feel.shake_strength(2.4, 0.14)
	return true


func _flash(index: int) -> void:
	_bright = 1.0
	if _boss.rig != null:
		_boss.rig.flash(1.0, Color(0.72, 1.0, 1.15))
	Fx.arc(_boss.mast_tip(), _boss.hand_point(), COLOR, 0.14, 1.2, 0.35, 0 if Settings.get_reduce_flashes() else 1)
	Sfx.play(&"zap", -8.0 + 3.0 * index, 0.0, 1, 1.0 + 0.35 * index)


func _process(delta: float) -> void:
	if _t < 0.0 and _ring <= 0.0 and _bright <= 0.0:
		return
	_bright = maxf(0.0, _bright - delta / 0.3)
	_ring = maxf(0.0, _ring - delta)
	queue_redraw()


## 從他左腳邊到右腳邊的一道拱：範圍有多寬，拱就有多寬。
func _draw_dome(radius: float, color: Color, width: float) -> void:
	for i in SEGMENTS + 1:
		var angle := PI + PI * i / SEGMENTS
		_dome[i] = Vector2(cos(angle) * radius, sin(angle) * radius * 1.35)
	draw_polyline(_dome, color, width)


func _draw() -> void:
	if _t >= 0.0:
		_draw_dome(_radius, Color(LightKit.glow(Palette.DANGER, 1.0), 0.22 + 0.2 * _t + 0.4 * _bright), 1.2 + 0.8 * _bright)
	if _ring > 0.0:
		var fade := _ring / RING_TIME
		_draw_dome(_radius * (1.0 - 0.45 * fade * fade), Color(COLOR, 0.75 * fade), 2.4 * fade + 0.6)
