extends FilmShot
## 鏡 6 後段：她看完收據，抬頭看最上面那道照不下來的陽光。

const SIZE := 0.44
const RIN := Vector2(537.0, 275.0)      ## 她那張原稿的左上角放在畫面哪裡
const NECK := Vector2(556, 372)
const TIE := Vector2(410, 165)
const SOLE := Vector2(268, 1275)
const HEEL := Vector2(190, 1190)        ## 鞋跟外緣
const SLAB_WATER := 980.0
const PINK := Color(1.0, 0.12, 0.66)
const WET := [[Vector2(402, 100), Vector2(560, 72), Vector2(690, 100)], [Vector2(235, 440), Vector2(330, 390), Vector2(470, 400)], [Vector2(740, 880), Vector2(890, 905)]]   ## 頭髮、肩膀、膝蓋：雨打在她身上的地方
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


func _build() -> void:
	fade_in = false
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_street = plate(_camera, "opening/s6_bg")
	tune(_street, {"water": Vector2(870, 990), "steam": STALL})
	_bulb = lamp(_camera, Vector2(57, 456), Vector2(260, 220), Color(1.0, 0.58, 0.24, 0.24))
	_shaft = lamp(_camera, Vector2(1095, 150), Vector2(150, 620), Color(1.0, 0.86, 0.55, 0.2))
	sketch(_camera, _paint_far)
	plate(_camera, "opening/s6_slab")
	var rin := Node2D.new()
	rin.position = RIN
	rin.scale = Vector2.ONE * SIZE
	_camera.add_child(rin)
	_tail = plate(rin, "opening/s6_tail", Vector2(179, 91), TIE)
	tune(_tail, {"nudge_count": 2, "nudge_at": [Vector4(110, 520, 190, 330), Vector4(60, 620, 150, 180)]})
	_head = plate(rin, "opening/s6_head", Vector2(386, 77), NECK)
	_body = plate(rin, "opening/s6_body", Vector2(172, 340))
	_sole = plate(rin, "opening/s6_sole", Vector2(180, 1128))
	_halo = lamp(_camera, RIN + HEEL * SIZE, Vector2(38, 62), PINK)   # 只貼著鞋跟外緣，靴筒和小腿要留在暗處
	sketch(_camera, _paint_glint)
	sketch(_camera, _paint_near)


func _show(t: float) -> void:
	var up := smoothstep(1.1, 2.5, t)
	var zoom := lerpf(1.10, 1.02, smoothstep(0.6, 4.8, t))
	_camera.scale = Vector2.ONE * zoom
	var aim := Vector2(lerpf(860.0, 940.0, up), lerpf(600.0, 520.0, up))
	_camera.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	tune(_street, {"clock": t})
	_bulb.modulate.a = 0.05 * (1.0 + 0.06 * sin(t * 11.0) * sin(t * 3.1))
	_shaft.modulate.a = 0.02 + 0.05 * up + 0.004 * sin(t * 1.3)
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
	_halo.modulate.a = 0.05 * glow


## 鞋底在水裡的倒影：幾條橫的碎光，越往下越短越淡，跟著水晃。
func _paint_glint(canvas: Node2D, t: float) -> void:
	var lit := sole_light(t) * SOLE_TOP
	for i in 7:
		var deep := i / 6.0
		var at := Vector2(RIN.x + SOLE.x * SIZE - 14.0 + 7.0 * sin(t * 2.3 + i * 1.9), SLAB_WATER + 16.0 + i * 11.0)
		var half := lerpf(26.0, 9.0, deep) * (0.75 + 0.25 * sin(t * 3.1 + i * 2.7))
		canvas.draw_line(at - Vector2(half, 0.0), at + Vector2(half, 0.0), Color(PINK, 0.42 * lit * (1.0 - 0.8 * deep)), 3.0, true)


func _paint_far(canvas: Node2D, t: float) -> void:
	rain_rings(canvas, t, Rect2(-40, 885, 2000, 190), 40, Color(0.55, 0.70, 0.86, 0.5))
	rain(canvas, t, 240, 0.0, Color(0.55, 0.68, 0.82, 0.30), 0, [[Vector2(1095, 330), 300.0, Color(0.95, 0.90, 0.76)], [Vector2(57, 456), 200.0, Color(1.0, 0.74, 0.44)]])


func _paint_near(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 90, 0.75, Color(0.68, 0.80, 0.94, 0.30), 20)
	near_drops(canvas, t, 4, Color(0.72, 0.82, 0.94, 0.14))
	splashes(canvas, t, PackedVector2Array([Vector2(385, 868), Vector2(900, 872), Vector2(1430, 892)]), 44.0, Color(0.75, 0.86, 0.97, 0.65), 13.0)
	for edge: Array in WET:
		splashes(canvas, t, PackedVector2Array(edge.map(func(spot: Vector2) -> Vector2: return RIN + spot * SIZE)), 13.0, Color(0.85, 0.92, 1.0, 0.7), 11.0, 150 + int(edge[0].x))
