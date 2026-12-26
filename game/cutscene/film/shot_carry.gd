extends FilmShot
## 鏡 4：穿灰長外套的人撐著傘，把淹死的人扛在肩上，從麵攤前面涉水走過去。沒有一個人抬頭。

const RIG := preload("res://game/cutscene/film/carry_rig.gd")
const WATER := 965.0          ## 他身上的水線
const COAT := 98.0            ## 外套在水面那一圈的半寬
const BOWL := 11.0            ## 水面繞過身體前面，中間比兩側低多少
const START := -250.0
const STAND := 1140.0         ## 走到這裡停
const LAMP := Vector2(276.0, 455.0)
const STALL := Vector4(262.0, 560.0, 130.0, 190.0)
const EATERS := [[Vector4(210, 700, 90, 90), 0.0], [Vector4(355, 600, 60, 60), 1.3], [Vector4(425, 690, 95, 80), 2.6], [Vector4(570, 615, 70, 70), 3.9], [Vector4(615, 700, 90, 90), 5.0]]
const DRIP_FRONT := 27.0      ## 傘緣的水滴在他身前的水面，不滴在外套上
const DRIPS := [Vector2(172, 463), Vector2(220, 460), Vector2(296, 430), Vector2(366, 413), Vector2(403, 418), Vector2(700, 268), Vector2(799, 242), Vector2(862, 233), Vector2(921, 222)]
const UMBRELLA_TOP := [Vector2(172, 458), Vector2(247, 273), Vector2(437, 128), Vector2(667, 63), Vector2(807, 128), Vector2(917, 218)]   ## 雨打在傘面上的那條邊
const STALL_ROOF := [Vector2(75, 366), Vector2(400, 372), Vector2(720, 392)]
const WARM := Color(1.0, 0.74, 0.44)
const FALLING := 1500.0
const COLD := Color(0.55, 0.70, 0.86)

var _camera: Node2D
var _street: Sprite2D
var _bulb: Sprite2D
var _wader: CanvasGroup
var _man: Node2D
var _mirror: Node2D
var _group: CanvasGroup
var _lantern: Sprite2D
var _spill: Sprite2D


func _build() -> void:
	_camera = Node2D.new()
	add_child(_camera)
	_street = plate(_camera, "opening/s4_bg")
	tune(_street, {"water": Vector2(880, 985), "steam": STALL, "nudge_count": EATERS.size(), "nudge_at": EATERS.map(func(eater: Array) -> Vector4: return eater[0])})
	_bulb = lamp(_camera, LAMP, Vector2(360, 300), Color(1.0, 0.58, 0.24, 0.3))
	sketch(_camera, _paint_far)
	_group = CanvasGroup.new()
	_group.fit_margin = 40.0
	var look := ShaderMaterial.new()
	look.shader = preload("res://game/cutscene/film/film_reflection.gdshader")
	_group.material = look
	_camera.add_child(_group)
	_mirror = _add_rig(_group)
	sketch(_camera, _paint_behind)
	_wader = CanvasGroup.new()
	_wader.fit_margin = 40.0
	var wet := ShaderMaterial.new()
	wet.shader = preload("res://game/cutscene/film/film_waterline.gdshader")
	_wader.material = wet
	_camera.add_child(_wader)
	_man = _add_rig(_wader)
	_lantern = lamp(_camera, Vector2.ZERO, Vector2(230, 230), Color(1.0, 0.6, 0.26, 0.4))
	_spill = lamp(_camera, Vector2.ZERO, Vector2(46, 120), Color(1.0, 0.58, 0.24, 0.5))
	sketch(_camera, _paint_near)


func _add_rig(parent: Node) -> Node2D:
	var rig: Node2D = RIG.new()
	rig.shot = self
	parent.add_child(rig)
	return rig


## 走了幾步（小數是這一步走到哪）。最後兩步慢下來，在中間站定。
static func steps_at(t: float) -> float:
	var total := (STAND - START) / RIG.STRIDE
	var pace := 1.0 / RIG.STEP_TIME
	var slow := 1.6      # 停下來要多久
	var until := total / pace - slow * 0.5
	if t <= until:
		return t * pace
	var into := clampf((t - until) / slow, 0.0, 1.0)
	return until * pace + slow * pace * (into - into * into * 0.5)


static func walker_x(t: float) -> float:
	var walked := steps_at(t)
	# 水很深：踩穩的時候身體往前送得比較快，換腳的時候幾乎停住。
	return START + RIG.STRIDE * (walked - 0.09 * sin(TAU * walked))


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	var zoom := lerpf(1.02, 1.13, push)
	_camera.scale = Vector2.ONE * zoom
	var aim := Vector2(lerpf(900.0, 1020.0, push), lerpf(545.0, 585.0, push))
	_camera.position = FRAME * 0.5 - aim * zoom
	_camera.position = _camera.position.clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	var x := walker_x(t)
	var near_stall := smoothstep(620.0, 250.0, absf(x - 430.0))
	# 他走過麵攤的時候，吃麵的人都停下筷子，過去了才接著吃。
	var busy := 1.0 - near_stall
	var nods: Array = EATERS.map(func(eater: Array) -> Vector2: return busy * Vector2(1.5 * sin(t * 0.9 + eater[1]), 5.0 * maxf(0.0, sin(t * 1.25 + eater[1] * 2.0))))
	tune(_street, {"clock": t, "nudge_by": nods})
	var flicker := 1.0 + 0.06 * sin(t * 11.0) * sin(t * 3.1) - 0.25 * smoothstep(0.985, 1.0, sin(t * 1.7 + 0.6))
	_bulb.modulate.a = 0.06 * flicker
	for rig: Node2D in [_man, _mirror]:
		rig.pose(steps_at(t), t, near_stall)
	_man.position = Vector2(x, WATER)
	_mirror.position = Vector2(x, WATER)
	_mirror.scale.y = -_mirror.scale.x
	var line := (_camera.position.y + WATER * zoom) / FRAME.y
	tune(_group, {"line": line, "depth": 0.16 * zoom, "clock": t})
	tune(_wader, {"line": line, "middle": (_camera.position.x + x * zoom) / FRAME.x, "half_width": COAT * zoom / FRAME.x, "bowl": BOWL * zoom / FRAME.y, "depth": 0.045 * zoom, "clock": t})
	var flame := 0.9 + 0.1 * sin(t * 9.0 + 1.0) * sin(t * 4.3)
	_lantern.position = _man.position + _man.place(&"lantern", Vector2(741, 625))
	_lantern.modulate.a = 0.10 * flame
	_spill.position = Vector2(_lantern.position.x + 4.0, WATER + 62.0 + 3.0 * sin(t * 2.0))
	_spill.modulate.a = 0.12 * flame


func _paint_far(canvas: Node2D, t: float) -> void:
	rain_rings(canvas, t, Rect2(-40, 905, 2000, 160), 40, Color(COLD, 0.5))
	rain(canvas, t, 260, 0.0, Color(0.55, 0.68, 0.82, 0.30), 0, [[LAMP, 230.0, WARM], [Vector2(1130, 420), 330.0, Color(0.66, 0.86, 1.0)]])
	splashes(canvas, t, PackedVector2Array(STALL_ROOF), 46.0, Color(COLD, 0.55), 11.0)


func _paint_near(canvas: Node2D, t: float) -> void:
	_paint_wake(canvas, t, false)
	_paint_drips(canvas, t)
	var top := PackedVector2Array()
	for spot: Vector2 in UMBRELLA_TOP:
		top.append(_man.position + _man.place(&"umbrella", spot))
	splashes(canvas, t, top, 58.0, Color(0.80, 0.90, 1.0, 0.75), 15.0, 130)
	rain(canvas, t, 120, 0.7, Color(0.68, 0.80, 0.94, 0.32), 20, [[LAMP, 260.0, WARM], [_lantern.position, 170.0, WARM]])
	near_drops(canvas, t, 5, Color(0.72, 0.82, 0.94, 0.16))


## 水面在 across（從身體中間算起）那裡有多高；跟 film_waterline.gdshader 同一條線。
static func _line_at(across: float, t: float) -> float:
	var side := across / COAT
	return WATER + BOWL * sqrt(maxf(0.0, 1.0 - side * side)) + 1.5 * sin(side * 6.9 + t * 3.1) + 1.1 * sin(side * 15.7 - t * 4.3)


## 他現在走多快：1＝正常的步子，0＝站定。
static func pace_at(t: float) -> float:
	return clampf((steps_at(t + 0.05) - steps_at(t - 0.05)) * 10.0 * RIG.STEP_TIME, 0.0, 1.0)


func _paint_behind(canvas: Node2D, t: float) -> void:
	_paint_wake(canvas, t, true)
	_paint_hem(canvas, t)


## 外套下襬泡在水裡，往後漂開；他停下來以後，下襬慢慢漂回身邊。
func _paint_hem(canvas: Node2D, t: float) -> void:
	var x := walker_x(t)
	var trail := 0.0
	for back in 8:                  # 布跟得慢：看前面一秒多的平均速度
		trail += pace_at(t - back * 0.2) / 8.0
	var long := lerpf(60.0, 165.0, trail)
	var from := x - COAT * 0.7
	var edge := PackedVector2Array()
	var low := PackedVector2Array()
	var shades := PackedColorArray()
	var shine := PackedColorArray()
	for i in 25:
		var along := i / 24.0
		var sway := sin(t * 2.2 - along * 5.0) * 5.0 * along + sin(t * 3.7 - along * 11.0) * 2.2 * along
		var wide := 25.0 * pow(1.0 - along, 0.7) * (1.0 + 0.16 * sin(along * 13.0 - t * 1.8))
		var at := Vector2(from - along * long, WATER + 5.0 + sway)
		edge.append(at - Vector2(0.0, wide * 0.55))
		low.append(at + Vector2(0.0, wide * 0.6))
		shades.append(Color(0.022, 0.030, 0.060, 0.94 * (1.0 - along * along)))
		shine.append(Color(0.34, 0.46, 0.62, 0.55 * (1.0 - along) * smoothstep(-0.2, 1.0, sin(along * 9.0 - t * 1.6))))
	var shape := edge.duplicate()
	var fill := shades.duplicate()
	low.reverse()
	shades.reverse()
	shape.append_array(low)
	fill.append_array(shades)
	canvas.draw_polygon(shape, fill)
	canvas.draw_polyline_colors(edge, shine, 2.2, true)


## 身體推開的水：每往前送一步就從胸前鼓起一道，往前、往兩邊散，走遠了留在後面。far_side：畫身體後面那半圈，還是前面那半圈。
func _paint_wake(canvas: Node2D, t: float, far_side: bool) -> void:
	var walked := steps_at(t)
	for back in 12:
		var half := floorf(walked * 2.0) - back        # 一步兩道：大的是往前送，小的是換腳
		if half < 0.0:
			break
		var born := _time_of(half * 0.5)
		var big := int(half) % 2 == 0
		var at := Vector2(walker_x(born) + COAT * 0.25, WATER + BOWL * 0.5)
		_crest(canvas, at, (t - born) / (4.6 if big else 3.0), 330.0 if big else 190.0, (0.5 if big else 0.28) * pace_at(born + 0.1), int(half), far_side)
		if big and not far_side:
			burst(canvas, at + Vector2(COAT * 0.8, 0.0), t - born - 0.08, 30.0, 6, Color(0.75, 0.86, 0.97, 0.5 * pace_at(born + 0.1)), int(half))
	if far_side:
		return
	# 貼著外套的水光：斷斷續續，不是一條完整的線。
	var x := walker_x(t)
	for i in 30:
		var across := lerpf(-0.97, 0.97, i / 30.0) * COAT
		var next := lerpf(-0.97, 0.97, (i + 1) / 30.0) * COAT
		var shine := smoothstep(0.35, 1.0, sin(i * 0.83 + t * 2.3) * sin(i * 0.37 - t * 1.4) + 0.45)
		canvas.draw_line(Vector2(x + across, _line_at(across, t)), Vector2(x + next, _line_at(next, t)), Color(COLD, 0.06 + 0.45 * shine), 1.0 + 1.6 * shine, true)


## 一道往外走的浪：一道亮、下面一道暗，斷斷續續，走的方向（右邊）最高，後面幾乎沒有。
func _crest(canvas: Node2D, at: Vector2, age: float, far: float, strength: float, salt: int, far_side: bool) -> void:
	if age <= 0.0 or age >= 1.0 or strength <= 0.01:
		return
	var reach := COAT * 0.8 + far * sqrt(age)
	var start := -PI if far_side else 0.0
	var fade := strength * minf(age * 9.0, 1.0) * pow(1.0 - age, 1.6)
	var points := PackedVector2Array()
	var trough := PackedVector2Array()
	var light := PackedColorArray()
	var dark := PackedColorArray()
	for i in 61:
		var turn := start + PI * i / 60.0
		var rough := sin(turn * 7.0 + salt * 2.1 + time * 0.9) + 0.6 * sin(turn * 17.0 - salt * 1.3 + time * 1.7)
		var to := at + Vector2(cos(turn), sin(turn) * 0.17) * reach * (1.0 + 0.022 * rough)
		var lead := 0.18 + 0.82 * smoothstep(-0.8, 0.9, cos(turn))
		var ink := fade * lead * smoothstep(-0.4, 1.3, rough)
		points.append(to)
		trough.append(to + Vector2(0.0, 4.0))
		light.append(Color(COLD, ink * 0.75))
		dark.append(Color(0.0, 0.008, 0.02, ink))
	var thick := lerpf(4.6, 2.0, age)
	canvas.draw_polyline_colors(trough, dark, thick * 1.4, true)
	canvas.draw_polyline_colors(points, light, thick, true)


static func _time_of(walked: float) -> float:
	var low := 0.0
	var high := 20.0
	for i in 24:
		var middle := (low + high) * 0.5
		if steps_at(middle) < walked:
			low = middle
		else:
			high = middle
	return high


## 傘緣滴下來的水：掛一下、變大、掉進水裡，留一圈小波紋。
func _paint_drips(canvas: Node2D, t: float) -> void:
	for i in DRIPS.size():
		var every := lerpf(0.55, 1.05, pick(i, 90))
		var turn := t / every + pick(i, 91)
		for older in 3:
			var release := (floorf(turn) - older + 0.35 - pick(i, 91)) * every
			var from: Vector2 = Vector2(walker_x(release), WATER) + _man.place_at(&"umbrella", DRIPS[i], steps_at(release), release)
			var age := t - release
			if age < 0.0:
				canvas.draw_circle(from + Vector2(0, 2), lerpf(0.5, 2.2, clampf(1.0 + age / (every * 0.35), 0.0, 1.0)), Color(0.75, 0.86, 0.97, 0.8), true, -1.0, true)
				continue
			var fallen := 0.5 * FALLING * age * age
			var way := WATER + DRIP_FRONT - from.y
			if fallen < way:
				canvas.draw_line(from + Vector2(0, fallen), from + Vector2(0, minf(fallen + 6.0 + age * 36.0, way)), Color(0.78, 0.88, 0.98, 0.5), 1.8, true)
			else:
				ring(canvas, Vector2(from.x, WATER + DRIP_FRONT), 26.0, (age - sqrt(2.0 * way / FALLING)) / 0.6, Color(COLD, 0.85), 0.18, 1.8)
