extends FilmShot
## 上屋頂，鏡 1：水從頂樓的門縫一階一階流下來。凜扶著扶手往上走，每一步都踩進水裡。

const EDGE: Array[float] = [495.0, 523.0, 556.0, 595.0, 638.0, 687.0, 752.0, 838.0, 945.0]   ## 流水的那幾階（量圖）
const CENTRE := 948.0
const HALF := 147.0            ## 最上面那一階的半寬，往下每個像素多 SPREAD
const SPREAD := 0.576
const TREAD: Array[float] = [556.0, 523.0, 495.0, 465.0, 440.0, 420.0, 403.0, 388.0]   ## 她踩的每一階，由下往上
const VANISH := 240.0          ## 樓梯往這一列收成一點，人也跟著變小
const GROUND := Vector2(1010, 430)                   ## 圖裡踩著的那隻腳
const SOLE := {"left": Vector2(1010, 430), "right": Vector2(1032, 406)}
const HAND := Vector2(1084, 268)
const RAIL := 0.757            ## 扶手每往下一個像素往右多少
const STEP_TIME := 1.12
const FIRST := 0.35            ## 開頭正走到第一步的一半
const LAMP := Vector2(980, 85)
const COLD := Color(0.60, 0.74, 0.90)
## 馬尾、垂著的手、外套下襬左右（身體那張圖的座標，原點在 BODY_AT）。
const BODY_AT := Vector2(950, 150)

var _camera: Node2D
var _place: Sprite2D
var _water: Polygon2D
var _halo: Sprite2D
var _body: Sprite2D
var _arm: Sprite2D
var _lining: Sprite2D      ## 外套裡面，兩條腿的後面
var _legs: Dictionary[String, Sprite2D] = {}


func _build() -> void:
	_camera = Node2D.new()
	add_child(_camera)
	_place = plate(_camera, "roof/stairs")
	tune(_place, {"water": Vector2(935, 1030), "water_sway": 2.4})
	_water = Polygon2D.new()
	var top := HALF
	var low := HALF + (EDGE[8] - EDGE[0]) * SPREAD
	_water.polygon = PackedVector2Array([Vector2(CENTRE - top, EDGE[0]), Vector2(CENTRE + top, EDGE[0]), Vector2(CENTRE + low, EDGE[8]), Vector2(CENTRE - low, EDGE[8])])
	var look := ShaderMaterial.new()
	look.shader = preload("res://game/cutscene/film/film_cascade.gdshader")
	for value: Array in [["edge", PackedFloat32Array(EDGE)], ["centre", CENTRE], ["wide", HALF], ["spread", SPREAD], ["warm_until", 640.0]]:
		look.set_shader_parameter(value[0], value[1])
	_water.material = look
	_camera.add_child(_water)
	_halo = lamp(_camera, LAMP, Vector2(420, 360), Color(1.0, 0.80, 0.46))
	sketch(_camera, _paint_shadow)
	_arm = plate(_camera, "roof/climb_arm", Vector2(1040, 240), GROUND)
	_lining = plate(_camera, "roof/climb_lining", Vector2(980, 290), GROUND)
	_legs["left"] = plate(_camera, "roof/climb_left", Vector2(990, 250), SOLE["left"])
	_legs["right"] = plate(_camera, "roof/climb_right", Vector2(1010, 250), SOLE["right"])
	_body = plate(_camera, "roof/climb_body", BODY_AT, GROUND)
	tune(_body, {"nudge_count": 4, "nudge_at": [Vector4(44, 88, 46, 44), Vector4(26, 158, 26, 40), Vector4(44, 186, 40, 30), Vector4(100, 186, 40, 30)]})
	sketch(_camera, _paint_near)


## 走到第幾階：踩穩的時候慢，換腳的時候快。
static func level_at(t: float) -> float:
	var walked := FIRST + t / STEP_TIME
	return walked - 0.11 * sin(TAU * walked)


static func tread(level: float) -> float:
	var below := clampi(int(floorf(level)), 0, TREAD.size() - 2)
	return lerpf(TREAD[below], TREAD[below + 1], level - below)


static func size_at(y: float) -> float:
	return (y - VANISH) / (GROUND.y - VANISH)


## 站在 y 這一列時，人在哪裡：手要一直搭在扶手上。
static func root_at(y: float) -> Vector2:
	var size := size_at(y)
	var hand_y := y + (HAND.y - GROUND.y) * size
	return Vector2(HAND.x + (hand_y - HAND.y) * RAIL - (HAND.x - GROUND.x) * size, y)


func _show(t: float) -> void:
	var push := smoothstep(-0.6, seconds + 0.8, t)
	var zoom := lerpf(1.04, 1.72, push)
	var aim := Vector2(960, 560).lerp(Vector2(985, 330), push)
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO) + Vector2(1.6 * sin(t * 0.7), 1.2 * sin(t * 1.1))
	var flicker := 1.0 + 0.03 * sin(t * 13.0) * sin(t * 3.7) - 0.22 * smoothstep(0.975, 1.0, sin(t * 1.7 + 0.4))
	tune(_place, {"clock": t, "tint": Vector3.ONE * 1.12 * flicker})
	(_water.material as ShaderMaterial).set_shader_parameter("clock", t)
	_halo.modulate.a = 0.050 * flicker
	_climb(t, flicker)


func _climb(t: float, light: float) -> void:
	var level := level_at(t)
	var turn := fposmod(FIRST + t / STEP_TIME, 1.0)
	var y := tread(level)
	var size := size_at(y)
	var sink := sin(PI * minf(turn * 2.4, 1.0)) * 4.0                       # 踩穩那一下膝蓋吃重
	var root := root_at(y) + Vector2(0.0, sink * size)
	var side := cos(PI * (FIRST + t / STEP_TIME)) * 4.5 * size
	_body.position = root + Vector2(side, 0.0)
	_body.scale = Vector2.ONE * size
	_body.rotation = 0.018 * cos(PI * (FIRST + t / STEP_TIME))
	_lining.transform = _body.transform
	_arm.position = root + Vector2(side * 0.3, 0.0)
	_arm.scale = Vector2.ONE * size
	var step := int(floorf(level))
	var stand := "left" if step % 2 == 0 else "right"
	var swing := "right" if step % 2 == 0 else "left"
	var over := smoothstep(0.08, 0.92, level - step)
	_foot(stand, float(step), 0.0, root.x, size)
	_foot(swing, lerpf(step - 1.0, step + 1.0, over), 9.0 * sin(PI * over), root.x, size)
	var late := cos(PI * (FIRST + t / STEP_TIME) - 0.7)
	var drop := sin(TAU * turn - 0.9)
	tune(_body, {"tint": Vector3.ONE * 1.12 * light, "nudge_by": [Vector2(5.0 * late, 2.0 * drop), Vector2(2.5 * late, 1.5 * drop), Vector2(3.0 * late, 1.6 * drop), Vector2(3.0 * late, 1.6 * drop)]})
	for part: Sprite2D in [_arm, _lining, _legs["left"], _legs["right"]]:
		tune(part, {"tint": Vector3.ONE * 1.12 * light})


func _foot(leg: String, level: float, lift: float, x: float, size: float) -> void:
	var y := tread(maxf(level, 0.0)) + (maxf(-level, 0.0) * 36.0)
	var own := size_at(y)
	var grown := 1.0 if leg == "left" else 1.06            # 圖裡右腳站在比較遠的上一階，畫得比較小
	_legs[leg].scale = Vector2.ONE * own * grown
	_legs[leg].position = Vector2(x + (SOLE[leg].x - GROUND.x) * size, y - lift * own + 2.0)


func _paint_shadow(canvas: Node2D, t: float) -> void:
	var y := tread(level_at(t))
	var size := size_at(y)
	canvas.draw_set_transform(Vector2(root_at(y).x + 12.0 * size, y + 4.0), 0.0, Vector2(1.0, 0.30))
	glow(canvas, Vector2.ZERO, 95.0 * size, Color(0.0, 0.005, 0.015, 0.62))
	canvas.draw_set_transform(Vector2.ZERO)


func _paint_near(canvas: Node2D, t: float) -> void:
	var now := int(floorf(FIRST + t / STEP_TIME))
	for back in 2:                                          # 每踩一步，水往兩邊濺
		var landed := now - back
		if landed < 1:
			continue
		var age := t - (landed - FIRST) * STEP_TIME
		var y := TREAD[mini(landed, TREAD.size() - 1)]
		var size := size_at(y)
		var at := Vector2(root_at(y).x + (SOLE["left" if landed % 2 == 0 else "right"].x - GROUND.x) * size, y)
		burst(canvas, at, age, 44.0 * size, 10, Color(COLD, 0.55), landed * 11)
		ring(canvas, at, 70.0 * size, age / 1.1, Color(COLD, 0.28), 0.14, 1.2)
	# 天花板漏水：滴在樓梯上、滴在最下面那片水裡。
	for row: Array in [[Vector2(905, 142), 420.0, 1.35, 1.5], [Vector2(1112, 118), 556.0, 0.95, 1.6], [Vector2(812, -30), 752.0, 1.15, 2.4], [Vector2(1195, -30), 838.0, 1.5, 2.8], [Vector2(560, -30), 985.0, 1.05, 3.2], [Vector2(1420, -30), 1010.0, 1.3, 3.4]]:
		drip(canvas, t + 3.0 + row[2], row[0], row[1], row[2], row[3], Color(COLD, 0.7), int(row[0].x))
