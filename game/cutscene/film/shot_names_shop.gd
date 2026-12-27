extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 4：老K擦櫃台擦到睡著。外面隱約有念名字的聲音，他醒過來，只看著門。鏡頭不動。

const HEARS := 1.35                ## 外面念到一個名字；names.py 對著這個時間
const NECK := Vector2(640, 470)
const DOZING := 0.27               ## 睡著時頭往前垂多少（弧度）

var _shop: Sprite2D
var _head: Sprite2D
var _head_shut: Sprite2D
var _shade: Sprite2D
var _street: Sprite2D


func _build() -> void:
	_shop = plate(world, "names/shop")
	tune(_shop, {"nudge_count": 3, "nudge_at": [Vector4(480, 520, 300, 190), Vector4(660, 750, 130, 90), Vector4(860, 640, 220, 110)]})
	var glass := window("names/shop_glass", Vector2(1456, 0))
	sketch(glass, _paint_rain).position = Vector2(-1456, 0)
	_head = plate(world, "names/shop_head", Vector2(560, 170), NECK)
	_head_shut = plate(world, "names/shop_head_shut", Vector2(560, 170), NECK)
	_shade = lamp(world, Vector2(640, 40), Vector2(520, 460), Color(1.0, 0.72, 0.36, 0.035))
	_street = lamp(world, Vector2(1568, 140), Vector2(170, 170), Color(0.62, 0.80, 1.0, 0.05))


func _show(t: float) -> void:
	aim(Vector2(1010, 505), 1.06)
	var wakes := smoothstep(HEARS + 0.75, HEARS + 1.75, t)
	var over := 0.045 * exp(-maxf(t - HEARS - 1.6, 0.0) * 3.0) * smoothstep(HEARS + 1.2, HEARS + 1.7, t)      # 抬過頭一點再回來
	var breath := sin(t * 1.5)
	var start := 0.02 * exp(-maxf(t - HEARS, 0.0) * 9.0) * float(t > HEARS)
	var angle := DOZING * (1.0 - wakes) + 0.012 * breath * (1.0 - wakes) - over - start
	var drop := Vector2(6.0, 30.0) * (1.0 - wakes) + Vector2(0.0, -2.2) * breath
	for head: Sprite2D in [_head, _head_shut]:
		head.rotation = angle
		head.position = NECK + drop
	# 眼睛先睜開，頭才抬起來；抬好了眨一次。
	var shut := t < HEARS + 0.70 or blink(t, HEARS + 2.2) > 0.6
	_head.visible = not shut
	_head_shut.visible = shut
	var rise := Vector2(0.0, 9.0 * (1.0 - wakes) - 3.0 * breath)
	tune(_shop, {"nudge_by": [rise, Vector2(5.0, 2.0) * smoothstep(HEARS + 0.7, HEARS + 1.0, t) * smoothstep(HEARS + 1.7, HEARS + 1.2, t), rise * 0.4]})
	_shade.modulate.a = 0.035 * (1.0 + 0.05 * sin(t * 1.9))
	_street.modulate.a = 0.05 * (1.0 + 0.06 * sin(t * 2.6))


func _paint_rain(canvas: Node2D, t: float) -> void:
	canvas.draw_set_transform(Vector2(1440, 0), 0.0, Vector2(0.16, 0.95))
	rain(canvas, t, 60, 0.12, Color(0.62, 0.78, 0.98, 0.40), 0)
	canvas.draw_set_transform(Vector2.ZERO)
	for i in 9:                         # 玻璃上往下流的水
		var u := fposmod(t * lerpf(0.10, 0.20, pick(i, 3)) + pick(i, 4), 1.0)
		var slide := (floorf(u * 5.0) + pow(fposmod(u * 5.0, 1.0), 2.4)) / 5.0
		var at := Vector2(lerpf(1475.0, 1715.0, pick(i, 5)) + 3.0 * sin(slide * 21.0), slide * 800.0)
		canvas.draw_line(at - Vector2(0.0, lerpf(26.0, 70.0, pick(i, 6))), at, Color(0.66, 0.80, 0.96, 0.26), 2.0, true)
	rain_rings(canvas, t, Rect2(1470, 640, 250, 160), 16, Color(0.66, 0.80, 0.96, 0.35), 90)
