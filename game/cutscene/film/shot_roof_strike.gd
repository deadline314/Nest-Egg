extends FilmShot
## 上屋頂，鏡 7：鑰匙扣回腰上，鏡頭從腰拉到全身。長桿往地上一頓，城裡的燈一區一區亮回來。

const STRIKE := 2.35                       ## 桿子落地；roof.py 對著這個時間，音樂從這裡進來
const BACK_ON := [[1090, 1290, 2.75], [560, 700, 3.20], [380, 560, 3.55], [1290, 1480, 3.90], [230, 380, 4.35], [1480, 1640, 4.70], [0, 230, 5.15], [1640, 1920, 5.55]]
const TIP := Vector2(640, 965)
const BELT := Vector2(792, 420)
const ELBOW := Vector2(762, 340)
const DOME_LAMP := Vector2(1228, 700)

var _world: Node2D
var _sky: Sprite2D
var _city: Array[Sprite2D] = []
var _man: Sprite2D
var _pole: Sprite2D
var _sleeve: Sprite2D
var _keys: Sprite2D
var _splash: Sprite2D
var _halo: Sprite2D


func _build() -> void:
	fade_in = false
	_world = Node2D.new()
	add_child(_world)
	_sky = plate(_world, "roof/night")
	tune(_sky, {"nudge_count": 2, "nudge_at": [Vector4(1205, 838, 14, 12), Vector4(1225, 800, 30, 40)], "water": Vector2(930, 1050), "water_sway": 2.2})
	for district: Array in BACK_ON:
		var lights := plate(_world, "roof/night_windows")
		lights.region_enabled = true
		lights.region_rect = Rect2(district[0], 0, district[1] - district[0], 1080)
		lights.offset = Vector2(district[0], 0)
		_city.append(lights)
	_halo = lamp(_world, DOME_LAMP, Vector2(230, 210), Color(1.0, 0.80, 0.42))
	sketch(_world, func(canvas: Node2D, t: float) -> void: _paint_rain(canvas, t, false))
	_sleeve = plate(_world, "roof/strike_sleeve", Vector2(600, 250), ELBOW)
	_man = plate(_world, "roof/strike_man", Vector2(560, 0))
	tune(_man, {"nudge_count": 3, "nudge_at": [Vector4(340, 280, 260, 200), Vector4(345, 90, 120, 100), Vector4(165, 520, 60, 120)]})
	_keys = plate(_world, "roof/strike_keys", Vector2(740, 410), BELT)
	_pole = plate(_world, "roof/strike_pole", Vector2(540, 0))
	_splash = plate(_world, "roof/strike_splash", Vector2(300, 720), TIP)
	sketch(_world, func(canvas: Node2D, t: float) -> void: _paint_rain(canvas, t, true))


## 桿子離地多高：先慢慢提，再一下子砸下去，震一下。
static func _lift(t: float) -> float:
	if t < STRIKE:
		return 62.0 * smoothstep(1.15, 1.95, t) * (1.0 - pow(clampf((t - (STRIKE - 0.17)) / 0.17, 0.0, 1.0), 2.0))
	return 5.0 * exp(-(t - STRIKE) * 11.0) * absf(sin((t - STRIKE) * 34.0))


func _show(t: float) -> void:
	var out := smoothstep(0.35, 3.1, t)
	var later := smoothstep(3.0, seconds + 0.6, t)
	var zoom := lerpf(lerpf(2.25, 1.10, out), 1.02, later)
	var aim := Vector2(815, 455).lerp(Vector2(930, 520), out)
	var age := t - STRIKE
	var shake := Vector2.ZERO if age < 0.0 else Vector2(5.0 * sin(age * 47.0), 12.0 * cos(age * 39.0)) * exp(-age * 6.0)
	_world.scale = Vector2.ONE * zoom
	_world.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO) + shake
	var lift := _lift(t)
	_pole.position = Vector2(-0.10 * lift, -lift)
	_sleeve.rotation = atan2(lift, 150.0)
	var sink := 0.0 if age < 0.0 else exp(-age * 5.0)
	var breath := sin(t * 1.8)
	tune(_man, {"clock": t, "tint": Vector3.ONE * 1.12, "nudge_by": [Vector2(0, -2.4) * breath + Vector2(0, -6.0) * lift / 62.0 + Vector2(0, 5.0) * sink, Vector2(0, -1.5) * breath + Vector2(0, 4.0) * sink, Vector2(3.0 * sin(t * 2.2) + 7.0 * sink * sin(age * 9.0), 0.0)]})
	for part: Sprite2D in [_pole, _sleeve, _keys]:
		tune(part, {"tint": Vector3.ONE * 1.12})
	# 剛扣上去，鑰匙還在晃；桿子落地那一下又跳一下。
	_keys.position = BELT + Vector2(0.0, -10.0 * smoothstep(0.16, 0.0, t))
	_keys.rotation = 0.42 * exp(-t * 1.7) * cos(t * 8.5) + (0.0 if age < 0.0 else 0.20 * exp(-age * 2.4) * sin(age * 9.0))
	_splash.visible = age >= 0.0 and age < 0.62
	_splash.scale = Vector2(lerpf(0.55, 1.12, minf(age * 6.0, 1.0)), lerpf(0.25, 1.0, sin(PI * clampf(age / 0.62, 0.0, 1.0))))
	_splash.modulate.a = 0.85 * smoothstep(0.62, 0.22, age)
	tune(_sky, {"clock": t, "tint": Vector3.ONE * 1.12, "nudge_by": [Vector2(1.2, -1.6) * sin(t * 2.2), Vector2(0.0, -0.6) * sin(t * 1.4)]})
	for i in _city.size():
		var since: float = t - BACK_ON[i][2]
		_city[i].modulate.a = 0.0 if since < 0.0 else (0.35 if since < 0.07 else (0.05 if since < 0.15 else 0.92))
	_halo.modulate.a = 0.045 * (1.0 + 0.03 * sin(t * 2.7))


func _paint_rain(canvas: Node2D, t: float, near: bool) -> void:
	if not near:
		rain(canvas, t, 170, 0.10, Color(0.50, 0.62, 0.80, 0.26), 0, [[DOME_LAMP + Vector2(0, 60), 190.0, Color(0.95, 0.80, 0.52)]])
		rain_rings(canvas, t, Rect2(0, 915, 1920, 150), 44, Color(0.60, 0.72, 0.84, 0.30))
		return
	rain(canvas, t, 60, 0.60, Color(0.60, 0.70, 0.84, 0.30), 20)
	splashes(canvas, t, PackedVector2Array([Vector2(730, 190), Vector2(800, 150), Vector2(860, 128), Vector2(880, 40), Vector2(940, 40), Vector2(960, 128), Vector2(1050, 160), Vector2(1100, 230)]), 34.0, Color(0.74, 0.84, 0.94, 0.58), 9.0, 140)
	var age := t - STRIKE
	burst(canvas, TIP, age, 210.0, 26, Color(0.74, 0.84, 0.95, 0.65), 5)
	burst(canvas, TIP, age - 0.04, 120.0, 16, Color(0.74, 0.84, 0.95, 0.5), 45)
	for k in 3:
		ring(canvas, TIP + Vector2(0, 4), 560.0, (age - 0.13 * k) / 1.5, Color(0.66, 0.78, 0.92, 0.42 - 0.1 * k), 0.13, 2.4)
