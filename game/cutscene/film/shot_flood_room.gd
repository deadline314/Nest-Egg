extends FilmShot
## 洪水那一夜，鏡 2：她在椅子上，沒有呼吸。老K跪下來，頭慢慢低下去，外套一直滴水。後面的終端機亮了。

const BULB := Vector2(1020, 10)
const FLOOR := 1146.0
const SCALE := 0.77
const KNEEL := Vector2(540, 1006)      ## 跪著那張圖的地面參考點
const PLACE := Vector2(1615, FLOOR)
const NECK := Vector2(486, 196)
const DOWN := 2.1                      ## 跪到底是第幾秒
const SCREEN_ON := 6.0
const SCREEN := [Vector2(147, 481), Vector2(277, 487), Vector2(300, 591), Vector2(166, 600)]
const COLD := Color(0.62, 0.74, 0.86)
const TEAL := Color(0.36, 0.92, 0.80)
## 會動的地方（身體那張圖的座標）：胸口、靠鏡頭的肩膀、垂著的手、膝上的手。
const LOOSE := [Vector4(330, 300, 200, 260), Vector4(480, 190, 190, 200), Vector4(415, 640, 90, 110), Vector4(75, 440, 80, 100)]

var _camera: Node2D
var _room: Sprite2D
var _man: Node2D
var _body: Sprite2D
var _head: Sprite2D
var _cone: Sprite2D
var _spill: Sprite2D


func _build() -> void:
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_room = plate(_camera, "flood/room")
	_cone = lamp(_camera, BULB + Vector2(60, 330), Vector2(900, 820), Color(1.0, 0.76, 0.42))
	glowing_sketch(_camera, _paint_screen)
	_spill = lamp(_camera, Vector2(300, 560), Vector2(460, 420), TEAL)
	sketch(_camera, _paint_shadow)
	_man = Node2D.new()
	_camera.add_child(_man)
	_body = plate(_man, "flood/kneel_body", Vector2(168, 140) - KNEEL)
	_head = plate(_man, "flood/kneel_head", Vector2(296, 50) - KNEEL, NECK - KNEEL)
	tune(_body, {"nudge_count": LOOSE.size(), "nudge_at": LOOSE})
	sketch(_camera, _paint_water)
	glowing_sketch(_camera, _paint_dust)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	var zoom := lerpf(0.86, 0.94, push)
	var aim := Vector2(1085, lerpf(650, 700, push))
	var room := Vector2(2304, 1280)
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - room * zoom, Vector2.ZERO)
	var flicker := 1.0 + 0.04 * sin(t * 12.0) * sin(t * 3.3) - 0.22 * smoothstep(0.975, 1.0, sin(t * 1.6 + 2.4))
	tune(_room, {"tint": Vector3.ONE * 1.35 * flicker})
	_cone.modulate.a = 0.040 * flicker
	var on := _screen_on(t)
	_spill.modulate.a = 0.045 * on
	# 跪下去：身體先沉，膝蓋著地停住；頭最後才低下來。
	var settle := smoothstep(0.0, DOWN, t)
	var thud := exp(-maxf(t - DOWN, 0.0) * 6.0) * sin(maxf(t - DOWN, 0.0) * 14.0)
	_man.position = PLACE + Vector2(46.0 * (1.0 - settle), 0.0)
	_man.scale = Vector2(SCALE * (1.0 - 0.02 * (1.0 - settle)), SCALE * (1.0 + 0.10 * (1.0 - settle) - 0.008 * thud))
	var breath := sin(t * 2.5) * lerpf(1.0, 0.55, smoothstep(4.0, 9.0, t))
	var bow := smoothstep(DOWN - 0.3, DOWN + 2.2, t)
	_head.rotation = lerpf(0.20, -0.075, bow) + 0.008 * breath
	_head.position = NECK - KNEEL + Vector2(-5.0 * bow, -4.0 * breath + 9.0 * bow)
	tune(_body, {"nudge_by": [Vector2(-1.5 * breath, -4.5 * breath), Vector2(1.0 * breath, -6.0 * breath + 7.0 * bow),
		Vector2(6.0 * thud + 1.5 * sin(t * 1.3), 3.0 * thud), Vector2(0.8 * sin(t * 23.0), 0.8 * sin(t * 29.0)) * smoothstep(3.0, 6.0, t)]})
	var dark := Vector3(0.27, 0.33, 0.42) * flicker
	var warm := Vector3(0.80, 0.68, 0.50) * flicker
	tune(_body, {"tint": dark, "lit": Vector4(150, -40, 560, 760), "lit_color": warm})
	tune(_head, {"tint": dark, "lit": Vector4(40, -30, 260, 330), "lit_color": warm * 1.05})


static func _screen_on(t: float) -> float:
	if t < SCREEN_ON:
		return 0.0
	return 0.3 if t < SCREEN_ON + 0.09 or (t > SCREEN_ON + 0.16 and t < SCREEN_ON + 0.24) else 1.0 - 0.05 * sin(t * 21.0)


func _paint_screen(canvas: Node2D, t: float) -> void:
	var on := _screen_on(t)
	if on <= 0.0:
		return
	var at := func(u: float, v: float) -> Vector2: return SCREEN[0].lerp(SCREEN[1], u).lerp(SCREEN[3].lerp(SCREEN[2], u), v)
	canvas.draw_colored_polygon(PackedVector2Array(SCREEN), Color(TEAL, 0.10 * on))
	# 讀取的進度：一條一條填滿，最後整條亮著。遠到讀不出字，不畫字。
	for row in 5:
		var full: float = smoothstep(0.25 + row * 0.22, 0.6 + row * 0.22, t - SCREEN_ON) * [0.72, 0.5, 0.64, 0.38, 0.78][row]
		if full > 0.02:
			canvas.draw_line(at.call(0.1, 0.18 + 0.15 * row), at.call(0.1 + full, 0.18 + 0.15 * row), Color(TEAL, 0.55 * on), 5.0, true)


func _paint_shadow(canvas: Node2D, _t: float) -> void:
	canvas.draw_set_transform(PLACE + Vector2(10, -6), 0.0, Vector2(1.0, 0.13))
	glow(canvas, Vector2.ZERO, 560.0, Color(0.0, 0.0, 0.01, 0.95))
	canvas.draw_set_transform(Vector2.ZERO)


func _paint_water(canvas: Node2D, t: float) -> void:
	var spot := func(from: Vector2) -> Vector2: return _man.position + (from - KNEEL) * _man.scale
	var shade := Color(COLD, 0.55)
	drip(canvas, t, spot.call(Vector2(575, 846)), FLOOR + 6.0, 0.95, 3.4, shade, 1)
	drip(canvas, t + 0.5, spot.call(Vector2(690, 580)), FLOOR - 4.0, 1.25, 3.2, shade, 2)
	drip(canvas, t + 0.2, spot.call(Vector2(238, 658)), FLOOR - 14.0, 1.1, 3.2, shade, 3)
	if t > DOWN + 1.6:
		drip(canvas, t + 0.7, _man.position + (_head.position + (Vector2(330, 184) - NECK).rotated(_head.rotation)) * _man.scale, FLOOR - 20.0, 1.5, 3.0, shade, 4)
	# 她的雨鞋也在滴。
	drip(canvas, t + 0.3, Vector2(1262, 952), 1118.0, 1.3, 3.2, shade, 5)
	var knee := t - DOWN + 0.12
	burst(canvas, spot.call(Vector2(560, 1000)), knee, 130.0, 12, Color(COLD, 0.7), 31)
	ring(canvas, spot.call(Vector2(560, 1002)), 170.0, knee / 1.1, Color(COLD, 0.26), 0.16, 2.2)


func _paint_dust(canvas: Node2D, t: float) -> void:
	for i in 26:
		var at := Vector2(700.0 + 760.0 * pick(i, 1) + 26.0 * sin(t * 0.3 + i), 70.0 + fposmod(560.0 * pick(i, 2) + t * lerpf(5.0, 13.0, pick(i, 3)), 560.0))
		var close := 1.0 - minf(absf(at.x - BULB.x - 30.0) / (90.0 + at.y * 0.55), 1.0)
		canvas.draw_circle(at, lerpf(0.8, 1.9, pick(i, 4)), Color(1.0, 0.84, 0.58, 0.20 * close * (0.6 + 0.4 * sin(t * 1.3 + i))), true, -1.0, true)
