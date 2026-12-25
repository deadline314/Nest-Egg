extends FilmShot
## 鏡 4：穿灰長外套的人撐著傘，把淹死的人扛在肩上，從麵攤前面涉水走過去。沒有一個人抬頭。

const RIG := preload("res://game/cutscene/film/carry_rig.gd")
const WATER := 965.0          ## 他踩的那條水線
const START := -250.0
const STAND := 1140.0         ## 走到這裡停
const LAMP := Vector2(276.0, 455.0)
const STALL := Vector4(262.0, 560.0, 130.0, 190.0)
const EATERS := [[Vector4(210, 700, 90, 90), 0.0], [Vector4(355, 600, 60, 60), 1.3], [Vector4(425, 690, 95, 80), 2.6], [Vector4(570, 615, 70, 70), 3.9], [Vector4(615, 700, 90, 90), 5.0]]
const DRIPS := [Vector2(172, 463), Vector2(220, 460), Vector2(296, 430), Vector2(366, 413), Vector2(403, 418), Vector2(700, 268), Vector2(799, 242), Vector2(862, 233), Vector2(921, 222)]
const UMBRELLA_TOP := [Vector2(172, 458), Vector2(247, 273), Vector2(437, 128), Vector2(667, 63), Vector2(807, 128), Vector2(917, 218)]   ## 雨打在傘面上的那條邊
const STALL_ROOF := [Vector2(75, 366), Vector2(400, 372), Vector2(720, 392)]
const WARM := Color(1.0, 0.74, 0.44)
const FALLING := 1500.0
const COLD := Color(0.55, 0.70, 0.86)

var _camera: Node2D
var _street: Sprite2D
var _bulb: Sprite2D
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
	# 水線以下的腿不畫：用一塊只到水線的框裁掉。
	var above := Control.new()
	above.clip_contents = true
	above.position = Vector2(-400, -400)
	above.size = Vector2(FRAME.x + 800.0, WATER + 400.0)
	above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera.add_child(above)
	var inside := Node2D.new()
	inside.position = Vector2(400, 400)
	above.add_child(inside)
	_man = _add_rig(inside)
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
	# 腳踩穩的時候身體往前送得比較快，換腳的時候慢。
	return START + RIG.STRIDE * (walked - 0.07 * sin(TAU * walked))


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
	tune(_group, {"line": line, "depth": 0.13 * zoom, "clock": t})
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
	_paint_wake(canvas, t)
	_paint_drips(canvas, t)
	var top := PackedVector2Array()
	for spot: Vector2 in UMBRELLA_TOP:
		top.append(_man.position + _man.place(&"umbrella", spot))
	splashes(canvas, t, top, 58.0, Color(0.80, 0.90, 1.0, 0.75), 15.0, 130)
	rain(canvas, t, 120, 0.7, Color(0.68, 0.80, 0.94, 0.32), 20, [[LAMP, 260.0, WARM], [_lantern.position, 170.0, WARM]])
	near_drops(canvas, t, 5, Color(0.72, 0.82, 0.94, 0.16))


## 每踩下一步，在腳落水的地方留一組往外擴的波紋；身體推開的水留在後面。
func _paint_wake(canvas: Node2D, t: float) -> void:
	var walked := steps_at(t)
	for back in 5:
		var step := int(floorf(walked)) - back
		if step < 0:
			break
		var landed := _time_of(float(step))
		var at := Vector2(walker_x(landed) + (RIG.foot_at(0.0)[0].x - RIG.FEET.x) * RIG.SIZE, WATER + (3.0 if step % 2 == 0 else -3.0))
		for loop in 3:
			ring(canvas, at, 150.0, (t - landed - loop * 0.22) / 2.4, Color(COLD, 0.42 - loop * 0.11), 0.15, 2.6)
		var splash := (t - landed) / 0.42
		if splash > 0.0 and splash < 1.0:
			for i in 9:
				var throw := Vector2(lerpf(-85.0, 105.0, pick(i + step * 31, 7)), -lerpf(60.0, 190.0, pick(i + step * 31, 8)))
				var where := at + throw * splash * 0.42 + Vector2(0.0, 0.5 * 900.0 * pow(splash * 0.42, 2.0))
				if where.y < WATER + 4.0:
					canvas.draw_circle(where, lerpf(2.6, 1.2, splash), Color(0.75, 0.86, 0.97, 0.7 * (1.0 - splash)), true, -1.0, true)
	for i in 9:
		var born := (floorf(t / 0.3) - i) * 0.3
		if born >= 0.0 and born < _time_of((STAND - START) / RIG.STRIDE - 0.2):
			ring(canvas, Vector2(walker_x(born) + 6.0, WATER + 1.0), 78.0, (t - born) / 2.7, Color(COLD, 0.2), 0.13, 2.0)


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
			var way := WATER + 6.0 - from.y
			if fallen < way:
				canvas.draw_line(from + Vector2(0, fallen), from + Vector2(0, minf(fallen + 6.0 + age * 36.0, way)), Color(0.78, 0.88, 0.98, 0.5), 1.8, true)
			else:
				ring(canvas, Vector2(from.x, WATER + 6.0), 26.0, (age - sqrt(2.0 * way / FALLING)) / 0.6, Color(COLD, 0.85), 0.18, 1.8)
