extends FilmShot
## 鏡 6：收據漂到凜的靴子前面，她撿起來看，再抬頭看最上面那道照不下來的陽光。

const SIZE := 0.44
const RIN := Vector2(537.0, 275.0)      ## 她那張原稿的左上角放在畫面哪裡
const NECK := Vector2(556, 372)
const TIE := Vector2(410, 165)
const SOLE := Vector2(268, 1275)
const SLAB_WATER := 980.0
const PINK := Color(1.0, 0.12, 0.66)
const SOLE_TOP := 0.7                   ## 鞋底最亮只到定格的七成
const STALL := Vector4(62.0, 560.0, 90.0, 170.0)

var _camera: Node2D
var _street: Sprite2D
var _bulb: Sprite2D
var _shaft: Sprite2D
var _tail: Sprite2D
var _head: Sprite2D
var _body: Sprite2D
var _sole: Sprite2D
var _halo: Sprite2D
var _spill: Sprite2D


func _build() -> void:
	seconds = 5.0
	_camera = Node2D.new()
	add_child(_camera)
	_street = plate(_camera, "s6_bg")
	tune(_street, {"water": Vector2(870, 990), "steam": STALL})
	_bulb = lamp(_camera, Vector2(57, 456), Vector2(260, 220), Color(1.0, 0.58, 0.24, 0.24))
	_shaft = lamp(_camera, Vector2(1095, 150), Vector2(150, 620), Color(1.0, 0.86, 0.55, 0.2))
	sketch(_camera, _paint_far)
	plate(_camera, "s6_slab")
	var rin := Node2D.new()
	rin.position = RIN
	rin.scale = Vector2.ONE * SIZE
	_camera.add_child(rin)
	_tail = plate(rin, "s6_tail", Vector2(179, 91), TIE)
	tune(_tail, {"nudge_count": 2, "nudge_at": [Vector4(110, 520, 190, 330), Vector4(60, 620, 150, 180)]})
	_head = plate(rin, "s6_head", Vector2(386, 77), NECK)
	_body = plate(rin, "s6_body", Vector2(172, 340))
	_sole = plate(rin, "s6_sole", Vector2(180, 1128))
	_halo = lamp(_camera, RIN + SOLE * SIZE, Vector2(120, 100), PINK)
	_spill = lamp(_camera, Vector2(RIN.x + SOLE.x * SIZE, SLAB_WATER + 40.0), Vector2(44, 70), PINK)
	sketch(_camera, _paint_near)


## 鞋底接觸不良：亮著、抖兩下、暗掉一下又回來。0～1。
static func sole_light(t: float) -> float:
	var turn := fposmod(t, 1.9)
	var on := 1.0 if turn < 1.15 or (turn > 1.24 and turn < 1.31) or turn > 1.62 else 0.12
	return on * (0.92 + 0.08 * sin(t * 23.0))


func _show(t: float) -> void:
	var up := smoothstep(1.1, 2.5, t)
	var zoom := lerpf(1.10, 1.02, smoothstep(0.6, 4.8, t))
	_camera.scale = Vector2.ONE * zoom
	var aim := Vector2(lerpf(860.0, 940.0, up), lerpf(600.0, 520.0, up))
	_camera.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	tune(_street, {"clock": t})
	_bulb.modulate.a = 0.22 * (1.0 + 0.06 * sin(t * 11.0) * sin(t * 3.1))
	_shaft.modulate.a = 0.10 + 0.14 * up + 0.015 * sin(t * 1.3)
	var bow := 0.42 * (1.0 - up) - 0.02 * sin(PI * clampf((t - 2.5) / 0.6, 0.0, 1.0))
	var breath := sin(t * 1.5)
	_head.rotation = bow
	_head.position = NECK + Vector2(0.0, breath * 1.2)
	_tail.position = NECK + (TIE - NECK).rotated(bow) + Vector2(0.0, breath * 1.2)
	var late := 0.42 * (1.0 - smoothstep(1.4, 3.1, t))
	_tail.rotation = 0.05 * late + 0.02 * sin(t * 1.2)
	tune(_tail, {"nudge_by": [Vector2(60.0 * (late - bow) + 7.0 * sin(t * 1.2 - 0.8), 0.0), Vector2(8.0 * sin(t * 1.2 - 1.5), 0.0)]})
	var glow := sole_light(t) * SOLE_TOP
	_sole.modulate = Color(glow, glow, glow, 1.0)
	_halo.modulate.a = 0.20 * glow
	_spill.modulate.a = 0.42 * glow


func _paint_far(canvas: Node2D, t: float) -> void:
	rain_rings(canvas, t, Rect2(-40, 885, 2000, 190), 40, Color(0.55, 0.70, 0.86, 0.5))
	rain(canvas, t, 200, 0.0, Color(0.55, 0.68, 0.82, 0.34))


func _paint_near(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 80, 0.75, Color(0.68, 0.80, 0.94, 0.34), 20)
