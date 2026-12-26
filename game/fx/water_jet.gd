class_name WaterJet
extends Node2D
## 從管口往前噴的一股水（NE-649）：剛出來是結實的一股，越遠越散成一絲一絲，最後落在地上；打到人或牆就在那裡濺開。
## 只管畫面與水有多長，傷害由噴水的人自己算。原點在管口。

const SPEED := 380.0
const LIFT := 60.0
const GRAVITY := 620.0
const STEPS := 16
## 一絲一絲的水：幾條、每條幾秒長、離中線最遠幾像素（落地處）。
const THREADS := 26
const THREAD_TIME := 0.07
const SPREAD := 6.5
## 水頭收尖的一段（秒）。
const TIP := 0.06
## 打到人的那一端剩幾成粗。
const BLUNT := 0.4
## 打在人身上往回濺的水花：幾條、多久一輪（秒）、最長幾像素。
const FAN := 9
const FAN_TIME := 0.16
const FAN_REACH := 15.0
const SPLASH_EVERY := 0.04
## 半徑：管口、落地處（像素）。
const NARROW := 1.5
const WIDE := 3.2
const COLOR := Color(0.36, 0.5, 0.58)
const FOAM := Color(0.68, 0.8, 0.87)

var _way := 1
var _height := 0.0
## 水從管口飛到落地（或撞牆）要多久。
var _flight := 0.0
## 前面有人擋著：水飛到這個時間就打在他身上。
var _blocked := INF
var _time := 0.0
var _shut_at := INF
var _splash_in := 0.0


## height：管口離地多高；wall：前面幾像素有牆，沒有就是 INF。
func setup(way: int, height: float, wall: float) -> void:
	_way = way
	_height = height
	_flight = minf((LIFT + sqrt(LIFT * LIFT + 2.0 * GRAVITY * height)) / GRAVITY, wall / SPEED)
	z_index = WorldLayers.ENTITY_BEHIND


## 水柱現在碰得到多遠。
func length() -> float:
	return SPEED * minf(_time, _flight)


## 前面幾像素有人擋著；沒有就是 INF。
func block(distance: float) -> void:
	_blocked = distance / SPEED


## 水落在哪裡（世界座標）。
func landing() -> Vector2:
	return global_position + _at(_flight)


func shut() -> void:
	_shut_at = minf(_shut_at, _time)


func _process(delta: float) -> void:
	_time += delta
	if _time > _shut_at + _flight:
		queue_free()
		return
	_splash_in -= delta
	var end := minf(_flight, _blocked)
	if _splash_in <= 0.0 and _time > end and _shut_at + end > _time:
		_splash_in = SPLASH_EVERY
		Fx.splash(global_position + _at(end) + Vector2(randf_range(-5.0, 2.0) * _way, randf_range(-3.0, 1.0)))
	queue_redraw()


func _at(t: float) -> Vector2:
	return Vector2(_way * SPEED * t, minf(-LIFT * t + 0.5 * GRAVITY * t * t, _height))


## 水裡一團一團的粗細，跟著水往前走（t 是離管口幾秒）。
func _lump(t: float, seed_at: float) -> float:
	var born := (_time - t) * 60.0 + seed_at
	return 0.5 + 0.25 * sin(born * 1.3) + 0.25 * sin(born * 2.9 + 1.7)


## 每條水絲自己的亂數（0～1），同一條每一格都一樣。
static func _odd(index: int, salt: float) -> float:
	return fposmod(sin(float(index) * 12.9898 + salt) * 437.585, 1.0)


func _draw() -> void:
	var from := maxf(0.0, _time - _shut_at)
	var end := minf(_flight, _blocked)
	var to := minf(_time, end)
	if to - from < 0.01:
		return
	_draw_stream(from, to, to < end or _shut_at < _time)
	for i in THREADS:
		_draw_thread(i, from, to)
	if _blocked < _flight and _time > end and from < end:
		_draw_fan(end)


## 中間那一股：管口最結實，越遠越透、越不整齊；水頭是尖的。
func _draw_stream(from: float, to: float, loose: bool) -> void:
	var last: Array[Vector2] = []
	var last_color := Color()
	for i in STEPS + 1:
		var t := lerpf(from, to, float(i) / STEPS)
		var far := t / _flight
		var wide := lerpf(NARROW, WIDE, far) * lerpf(1.0, 0.5 + 0.7 * _lump(t, 0.0), far)
		wide *= lerpf(0.0 if loose else BLUNT, 1.0, clampf((to - t) / TIP, 0.0, 1.0))
		if from > 0.0:
			wide *= clampf((t - from) / TIP, 0.0, 1.0)
		var middle := _at(t)
		var above := middle + Vector2(0.0, -wide)
		var below := Vector2(middle.x, minf(middle.y + wide, _height))
		var color := Color(COLOR.lerp(FOAM, 0.35 * (1.0 - far)), lerpf(0.8, 0.28, far))
		if not last.is_empty() and below.y - above.y > 0.05:
			draw_primitive([last[0], above, below, last[1]], [last_color, color, color, last_color], [])
		last = [above, below]
		last_color = color


## 一絲水：順著水的弧線往前飛，頭尾淡掉，越遠離中線越開。
func _draw_thread(index: int, from: float, to: float) -> void:
	var cycle := _flight + THREAD_TIME
	var head := fposmod(_time + cycle * (index + _odd(index, 0.0)) / THREADS, cycle)
	var tail := head - THREAD_TIME * lerpf(0.4, 1.0, _odd(index, 1.0))
	head = minf(head, to)
	tail = maxf(tail, from)
	if head - tail < 0.008:
		return
	var side := (_odd(index, 2.0) * 2.0 - 1.0) * SPREAD
	var tint := FOAM if index % 3 != 0 else COLOR.darkened(0.25)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for step in 5:
		var along := step / 4.0
		var t := lerpf(tail, head, along)
		var far := t / _flight
		var at := _at(t) + Vector2(0.0, side * far * far + side * 0.12)
		points.append(Vector2(at.x, minf(at.y, _height)))
		colors.append(Color(tint, 0.75 * sin(PI * lerpf(0.12, 0.95, along))))
	draw_polyline_colors(points, colors, lerpf(0.6, 1.3, _odd(index, 3.0)), true)


## 打在人身上：水往回、往上下散成一滴一滴，再往下掉。水滴頭圓、尾巴收尖又透明。
func _draw_fan(end: float) -> void:
	var at := _at(end)
	for i in FAN:
		var life := fposmod(_time / FAN_TIME + _odd(i, 4.0), 1.0)
		var aim := Vector2.from_angle(lerpf(-1.9, 1.5, (i + _odd(i, 5.0)) / FAN))
		aim.x = -absf(aim.x) * _way * 0.8
		var reach := FAN_REACH * lerpf(0.5, 1.0, _odd(i, 6.0))
		var tip := at + aim * reach * life + Vector2(0.0, 9.0 * life * life)
		if tip.y > _height:
			continue
		var before := maxf(0.0, life - 0.18)
		var tail := at + aim * reach * before + Vector2(0.0, 9.0 * before * before)
		var half := lerpf(0.9, 0.35, life)
		var side := (tip - tail).orthogonal().normalized() * half
		var tint := Color(FOAM, 0.75 * (1.0 - life))
		if side != Vector2.ZERO:
			draw_primitive([tail, tip + side, tip - side], [Color(FOAM, 0.0), tint, tint], [])
		draw_circle(tip, half, tint, true, -1.0, true)
