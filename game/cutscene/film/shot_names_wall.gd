extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 5：同一面牆、同一條電線。上面洗碗的女人停下來看喇叭；往下，電話亭裡的人聽到話筒傳出一樣的聲音。

const HEARS := 0.95                ## 她聽到；names.py 對著這三個時間
const DROPS_AT := 2.25             ## 鏡頭開始往下
const LISTENS := 4.15
const BELOW := 1248.0              ## 電話亭那張圖接在下面多遠
const SPLIT := 860.0

var _home: Sprite2D
var _down: Sprite2D
var _shut: Sprite2D
var _booth: Sprite2D
var _low: Sprite2D
var _closed: Sprite2D
var _tube: Sprite2D


func _build() -> void:
	_home = plate(world, "names/home")
	tune(_home, {"nudge_count": 4, "nudge_at": [Vector4(1365, 755, 90, 62), Vector4(1130, 600, 260, 230), Vector4(560, 610, 150, 130), Vector4(1230, 780, 110, 34)]})
	_down = plate(world, "names/home_down", Vector2(1040, 208))
	_shut = plate(world, "names/home_shut", Vector2(1040, 208))
	_booth = plate(world, "names/booth", Vector2(0, BELOW))
	tune(_booth, {"nudge_count": 3, "nudge_at": [Vector4(1010, 730, 190, 130), Vector4(890, 600, 70, 100), Vector4(900, 860, 46, 160)]})
	_low = plate(world, "names/booth_down", Vector2(864, BELOW + 448))
	_closed = plate(world, "names/booth_shut", Vector2(864, BELOW + 448))
	plate(world, "names/between", Vector2(0, SPLIT))
	_tube = lamp(world, Vector2(1002, BELOW + 300), Vector2(330, 330), Color(1.0, 0.78, 0.46, 0.03))
	sketch(world, _paint_water)
	sketch(self, _paint_rain)


func _show(t: float) -> void:
	var drop := smoothstep(DROPS_AT, DROPS_AT + 1.15, t)
	var from := Vector2(960, 500)
	var to := Vector2(930, BELOW + 560)
	aim(from.lerp(to, drop), 1.10 + 0.05 * smoothstep(0.0, DROPS_AT, t) * (1.0 - drop) + (0.10 + 0.05 * smoothstep(DROPS_AT + 1.0, seconds + 0.4, t)) * drop, Vector2.ZERO, BELOW + SIZE.y)
	var washes := smoothstep(HEARS + 0.1, HEARS - 0.15, t)
	var scrub := Vector2(9.0 * cos(t * 7.0), 5.0 * sin(t * 7.0)) * washes
	tune(_home, {"nudge_by": [scrub, Vector2(0, -2.4) * sin(t * 1.7), buzz(t, 0.35, 2.4, 1.6), scrub * 0.35]})
	_down.visible = t < HEARS + 0.22
	_shut.visible = (t >= HEARS + 0.22 and t < HEARS + 0.34) or blink(t, 2.05) > 0.6
	var breath := sin(t * 1.6)
	var lifts := smoothstep(LISTENS, LISTENS + 0.35, t)
	tune(_booth, {"nudge_by": [Vector2(0, -2.6) * breath, Vector2(-3.0, -4.0) * lifts, Vector2(2.4 * sin(t * 2.0), 0.0)]})
	_low.visible = t < LISTENS + 0.12
	_closed.visible = (t >= LISTENS + 0.12 and t < LISTENS + 0.24) or blink(t, LISTENS + 1.3) > 0.6
	_tube.modulate.a = 0.03 * (1.0 - 0.25 * float(fposmod(t, 1.9) < 0.05))


## 窗台滴下來的水、電線上往下流的水。
func _paint_water(canvas: Node2D, t: float) -> void:
	for i in 4:
		drip(canvas, t + i * 0.43, Vector2([1060.0, 1090.0, 1440.0, 1486.0][i], 1010.0), 1250.0 if i < 2 else BELOW + 1100.0, [1.1, 1.7, 0.9, 1.4][i], 3.0, Color(0.72, 0.82, 0.94, 0.6), i)
	for i in 6:
		var u := fposmod(t * 0.42 + pick(i, 2), 1.0)
		var at := Vector2(404.0 + 5.0 * sin(i * 2.0), u * (BELOW + 1024.0))
		_smooth_lines(canvas, PackedVector2Array([at - Vector2(0, 70), at]), PackedColorArray([Color(0.66, 0.78, 0.94, 0.0), Color(0.66, 0.78, 0.94, 0.36)]), 3.2)


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 60, 0.40, Color(0.56, 0.68, 0.84, 0.26), 0)
	near_drops(canvas, t, 3, Color(0.52, 0.62, 0.78, 0.17))
