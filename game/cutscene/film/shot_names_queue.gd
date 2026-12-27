extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 6：隊伍裡的人本來各看各的，一個一個抬頭。鏡頭慢慢推向小販；念到他太太的名字，他停住。

const NAME := 5.90                 ## 念到他太太；names.py 對著這個時間
## 誰、頭在圖裡的哪一塊、什麼時候抬起來。離喇叭近的先。
const HEADS := [[Rect2(340, 480, 240, 170), 1.05], [Rect2(750, 565, 145, 125), 1.55], [Rect2(900, 340, 120, 105), 1.80], [Rect2(1145, 235, 105, 105), 2.10], [Rect2(1330, 148, 84, 80), 2.30], [Rect2(1436, 178, 70, 70), 2.62], [Rect2(1532, 122, 80, 68), 2.50], [Rect2(1655, 68, 70, 58), 2.85]]
## 看得到地面的幾塊，和每一塊同時有幾圈：水圈不能落在人身上。
const GROUND := [Rect2(470, 40, 560, 180), Rect2(1080, 30, 220, 190), Rect2(590, 420, 150, 190), Rect2(200, 500, 110, 480), Rect2(1280, 600, 480, 140), Rect2(1120, 740, 640, 270)]
const RINGS := [14, 6, 5, 7, 10, 18]

## 訊號斷掉的那一版：名字只念到一半。
var cut := false
var _queue: Sprite2D
var _low: Array[Sprite2D] = []
var _shut: Sprite2D


func _build() -> void:
	fade_out = false
	_queue = plate(world, "names/queue")
	tune(_queue, {"nudge_count": 5, "nudge_at": [Vector4(640, 750, 80, 90), Vector4(530, 760, 150, 200), Vector4(215, 180, 240, 230), Vector4(895, 330, 210, 90), Vector4(830, 760, 90, 110)], "water": Vector2(215, 260), "water_sides": Vector2(1695, 1791), "water_sway": 3.0})
	for head: Array in HEADS:
		var low := plate(world, "names/queue_low", (head[0] as Rect2).position)
		low.region_enabled = true
		low.region_rect = Rect2((head[0] as Rect2).position - Vector2(340, 60), (head[0] as Rect2).size)
		_low.append(low)
	_shut = plate(world, "names/queue_shut", Vector2(448, 512))
	sketch(world, _paint_water)
	sketch(self, _paint_rain)


func _show(t: float) -> void:
	var push := smoothstep(2.2, NAME + 1.2, t)
	aim(Vector2(900, 500).lerp(Vector2(640, 650), push), lerpf(1.02, 1.72, push) + 0.03 * smoothstep(NAME + 1.0, seconds, t))
	for i in _low.size():
		var up: float = t - HEADS[i][1]
		_low[i].modulate.a = smoothstep(0.10, 0.0, up)
		_low[i].position = Vector2(0.0, -2.0 * smoothstep(-0.12, 0.05, up))
	_shut.visible = blink(t, 3.4) > 0.6 or blink(t, NAME + 1.35) > 0.6
	var age := t - NAME
	# 聽到名字那一下，吸一口氣就停住，拿著單子的手慢慢掉下來一點。
	var held := smoothstep(0.0, 0.35, age)
	var talk := buzz(t, 0.2, NAME + (0.55 if cut else 1.3), 1.8)
	tune(_queue, {"clock": t, "nudge_by": [Vector2(1.0, 9.0) * smoothstep(0.5, 1.9, age), Vector2(0, -3.0) * sin(t * 1.7) * (1.0 - held) + Vector2(0, -4.5) * held, talk, Vector2(3.0 * sin(t * 1.3), 2.0 * sin(t * 1.9)), Vector2(0, -2.0) * sin(t * 1.5 + 1.0)]})


func _paint_water(canvas: Node2D, t: float) -> void:
	for i in GROUND.size():
		rain_rings(canvas, t, GROUND[i], RINGS[i], Color(0.60, 0.74, 0.86, 0.26), 50 + 10 * i)
	splashes(canvas, t, PackedVector2Array([Vector2(712, 374), Vector2(790, 292), Vector2(890, 262), Vector2(985, 285), Vector2(1078, 328)]), 26.0, Color(0.74, 0.84, 0.94, 0.55), 9.0, 140)
	splashes(canvas, t, PackedVector2Array([Vector2(412, 700), Vector2(440, 650), Vector2(560, 625), Vector2(630, 670)]), 13.0, Color(0.74, 0.84, 0.94, 0.5), 8.0, 150)
	splashes(canvas, t, PackedVector2Array([Vector2(1165, 290), Vector2(1200, 254), Vector2(1232, 285)]), 9.0, Color(0.80, 0.88, 0.96, 0.6), 6.0, 160)
	for i in 2:
		drip(canvas, t + 0.4 * i, Vector2([714.0, 1078.0][i], [380.0, 332.0][i]), [905.0, 800.0][i], [1.0, 1.2][i], 2.6, Color(0.76, 0.86, 0.96, 0.6), 20 + i)


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 130, 0.25, Color(0.56, 0.70, 0.84, 0.26), 0)
	near_drops(canvas, t, 4, Color(0.52, 0.62, 0.78, 0.17))
