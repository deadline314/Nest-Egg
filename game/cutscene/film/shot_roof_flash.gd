extends FilmShot
## 上屋頂，鏡 3：閃電照出整片屋頂，城裡的燈一區一區熄掉，最後只剩那個罩子亮著。她站在門口看。

const FLASHES := [[0.85, 1.0], [1.12, 0.62]]            ## 只亮兩次；roof.py 對著第一次
const DARK := [[0, 330, 1.75], [1390, 1920, 2.05], [330, 720, 2.40], [720, 1390, 2.75]]   ## 哪一段樓在哪一秒停電
const FOCUS := Vector2(1240, 470)
const DOME_LAMP := Vector2(1272, 372)

var _world: Node2D
var _dim: Sprite2D
var _lit: Sprite2D
var _city: Sprite2D
var _near: Node2D
var _woman: Sprite2D
var _woman_lit: Sprite2D
var _halo: Sprite2D


func _build() -> void:
	fade_in = false
	_world = Node2D.new()
	add_child(_world)
	_dim = plate(_world, "roof/top_dark")
	_lit = plate(_world, "roof/top_lit")
	for sprite: Sprite2D in [_dim, _lit]:
		tune(sprite, {"nudge_count": 5, "water": Vector2(640, 1000), "water_sway": 2.0, "water_sides": Vector2(390, 2100),
			"nudge_at": [Vector4(1130, 470, 110, 90), Vector4(1172, 420, 48, 44), Vector4(1235, 525, 40, 24), Vector4(1285, 450, 44, 40), Vector4(1280, 520, 60, 60)]})
	glowing_sketch(_world, _paint_city)
	_halo = lamp(_world, DOME_LAMP, Vector2(250, 230), Color(1.0, 0.80, 0.46))
	sketch(_world, _paint_wet)
	_near = Node2D.new()
	add_child(_near)
	_woman = plate(_near, "roof/watch_dark", Vector2(330, 200), Vector2(505, 1060))
	_woman_lit = plate(_near, "roof/watch_lit", Vector2(330, 200), Vector2(505, 1060))
	for sprite: Sprite2D in [_woman, _woman_lit]:
		tune(sprite, {"nudge_count": 5, "nudge_at": [Vector4(100, 280, 90, 90), Vector4(80, 340, 80, 60), Vector4(120, 160, 70, 110), Vector4(110, 530, 110, 70), Vector4(260, 530, 90, 70)]})
	sketch(self, func(canvas: Node2D, t: float) -> void: near_drops(canvas, t, 4, Color(0.62, 0.72, 0.82, 0.18)))


static func _flash(t: float) -> float:
	var on := 0.0
	for row: Array in FLASHES:
		var age: float = t - row[0]
		on = maxf(on, row[1] * smoothstep(-0.035, 0.0, age) * exp(-maxf(age, 0.0) * 5.2))
	return on


func _show(t: float) -> void:
	var push := smoothstep(1.4, seconds + 0.6, t)
	_world.scale = Vector2.ONE * lerpf(1.02, 1.34, push)
	_world.position = (FRAME * 0.5).lerp(FOCUS, 0.55) * (1.0 - _world.scale.x) + Vector2(1.8 * sin(t * 0.6), 1.3 * sin(t * 0.8))
	# 她離鏡頭近，推過去的時候往旁邊退得比較快。
	_near.scale = Vector2.ONE * lerpf(1.02, 1.62, push)
	_near.position = FOCUS * (1.0 - _near.scale.x) + Vector2(2.6 * sin(t * 0.6), 1.8 * sin(t * 0.8))
	var flash := _flash(t)
	_lit.modulate.a = flash
	_woman_lit.modulate.a = flash
	var breath := sin(t * 1.9)
	var hands := sin(t * 1.3)
	for sprite: Sprite2D in [_dim, _lit]:
		tune(sprite, {"clock": t, "nudge_by": [Vector2(0.5, -1.6) * breath, Vector2(0.0, 1.6) * smoothstep(3.0, 3.6, t), Vector2(1.6, -1.0) * hands, Vector2(-0.8, 1.3) * smoothstep(3.4, 4.2, t), Vector2(0.0, -0.9) * sin(t * 1.5)]})
	var gust := 0.6 + 0.4 * sin(t * 1.7) * sin(t * 0.9 + 1.0)
	var blow := [Vector2(-22.0 * gust + 7.0 * sin(t * 6.1), -9.0 * gust + 4.0 * sin(t * 5.0)), Vector2(-16.0 * gust + 8.0 * sin(t * 6.1 - 0.9), 5.0 * sin(t * 5.3)), Vector2(-7.0 * gust + 2.5 * sin(t * 5.4), 0.0),
		Vector2(-8.0 * gust + 3.0 * sin(t * 4.4), -2.0 * gust), Vector2(-6.0 * gust + 3.0 * sin(t * 4.4 - 0.8), 0.0)]
	for sprite: Sprite2D in [_woman, _woman_lit]:
		tune(sprite, {"nudge_by": blow})
	_halo.modulate.a = 0.026 * (1.0 + 0.04 * sin(t * 3.1)) * lerpf(0.8, 1.15, smoothstep(2.0, 3.4, t))


## 遠處樓上的窗：一格一格的小光，停電時那一區一起暗，中間抖一下。
func _paint_city(canvas: Node2D, t: float) -> void:
	for district: Array in DARK:
		var age: float = t - district[2]
		var on := 1.0 if age < 0.0 else (0.55 if age > 0.09 and age < 0.15 else 0.0)
		if on <= 0.0:
			continue
		for at: Vector2 in _windows():
			if at.x >= district[0] and at.x < district[1]:
				var which := int(at.x * 7.0 + at.y * 13.0)
				canvas.draw_rect(Rect2(at, Vector2(2.6, 3.4)), Color(1.0, 0.74, 0.38, on * lerpf(0.10, 0.42, pick(which, 5))))


static var _panes := PackedVector2Array()


static func _windows() -> PackedVector2Array:
	if _panes.is_empty():
		var file := load("res://data/films/roof_windows.json") as JSON
		if file != null:
			for spot: Array in file.data["windows"]:
				_panes.append(Vector2(spot[0], spot[1]))
	return _panes


func _paint_wet(canvas: Node2D, t: float) -> void:
	var flash := _flash(t)
	var warm := [[Vector2(1272, 420), 230.0, Color(0.95, 0.80, 0.52)]]
	rain(canvas, t, 190, 0.10, Color(0.52, 0.64, 0.78, 0.26 + 0.30 * flash), 0, warm)
	rain(canvas, t, 70, 0.50, Color(0.62, 0.72, 0.84, 0.30 + 0.30 * flash), 20, warm)
	var top := PackedVector2Array()
	for k in 11:
		top.append(Vector2(1285, 430) + Vector2.from_angle(PI + 0.3 + (PI - 0.6) * k / 10.0) * Vector2(94, 100))
	splashes(canvas, t, top, 38.0, Color(0.80, 0.88, 0.96, 0.60), 6.0)
	rain_rings(canvas, t, Rect2(300, 640, 1620, 400), 60, Color(0.60, 0.72, 0.84, 0.26 + 0.2 * flash))
