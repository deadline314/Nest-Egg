class_name TitleDetails
extends Node2D
## 主選單裡會動的小東西（NE-674）：晾著的衣服、電線、飛過天光的鳥、屋頂上的雨點和簷口滴下來的水。
## 一個節點自己畫完，數量固定，不另外開粒子。座標是場景（640×360）。

const DARK := Color(0.012, 0.03, 0.036)
const LIT := Color(0.94, 0.89, 0.72)
const ROOF := Vector2(141.0, 462.0)  ## 屋頂平的那一段
const ROOF_Y := 286.6
const SPLASHES := 26
const DRIPS := 9
## 晾衣繩：兩頭、垂多少、衣服（從左邊算起的比例、寬、長、顏色深淺）、大小。
const LINES := [
	{"from": Vector2(140.6, 257.0), "to": Vector2(196.0, 262.0), "sag": 5.0, "pole": 286.0, "far": 0.0,
		"cloth": [[0.2, 9.0, 13.0, 0.5], [0.4, 6.0, 9.0, 0.2], [0.58, 11.0, 10.0, 0.8], [0.8, 7.0, 14.0, 0.35]]},
	{"from": Vector2(364.0, 171.0), "to": Vector2(397.0, 176.0), "sag": 2.4, "pole": 0.0, "far": 1.0,
		"cloth": [[0.18, 3.4, 5.0, 0.6], [0.4, 4.4, 4.0, 0.3], [0.62, 3.0, 5.6, 0.9], [0.82, 4.0, 4.4, 0.4]]},
	{"from": Vector2(246.0, 206.0), "to": Vector2(284.0, 201.0), "sag": 3.0, "pole": 0.0, "far": 1.0,
		"cloth": [[0.3, 4.0, 5.4, 0.8], [0.52, 3.0, 4.4, 0.2], [0.7, 4.6, 5.0, 0.5]]},
]
## 橫過樓之間的電線：兩頭、垂多少。
const WIRES := [[Vector2(455.0, 252.0), Vector2(398.0, 285.0), 5.0], [Vector2(262.0, 122.0), Vector2(384.0, 131.0), 7.0]]

var day := 1.0
var wind := 1.0
var clock := 0.0
## 鳥：正在飛的一群；飛完隔一陣子再來。
var birds: Array[Dictionary] = []
var next_flock := 6.0
## 鳥經過裂縫時擋掉的一點光。
var bird_shade := 0.0


func step(delta: float, light: float, still: bool) -> void:
	day = light
	wind = 0.0 if still else 1.0
	if not still:
		clock += delta
		_step_birds(delta)
	queue_redraw()


func release_birds() -> void:
	birds.clear()
	var way := -1.0 if randf() < 0.5 else 1.0
	var start := Vector2(250.0 if way > 0.0 else 392.0, randf_range(34.0, 104.0))
	for i in randi_range(4, 8):
		birds.append({"at": start + Vector2(-way * i * randf_range(3.0, 8.0), randf_range(-7.0, 7.0)), "to": Vector2(way * randf_range(15.0, 20.0), randf_range(-4.5, -1.0)),
			"size": randf_range(1.0, 1.7), "beat": randf_range(8.0, 11.0), "phase": randf() * TAU, "age": -i * 0.15})


func _step_birds(delta: float) -> void:
	bird_shade = 0.0
	if birds.is_empty():
		next_flock -= delta
		if next_flock <= 0.0:
			next_flock = randf_range(16.0, 34.0)
			release_birds()
		return
	var alive := false
	for bird in birds:
		bird["age"] = float(bird["age"]) + delta
		var turn := sin(clock * 0.8 + float(bird["phase"])) * 3.0
		bird["at"] = (bird["at"] as Vector2) + ((bird["to"] as Vector2) + Vector2(0.0, turn)) * delta
		if float(bird["age"]) < 9.0:
			alive = true
		if absf((bird["at"] as Vector2).x - 320.0) < 20.0:
			bird_shade += 0.02
	if not alive:
		birds.clear()


func _draw() -> void:
	for line: Dictionary in LINES:
		_draw_line_of_clothes(line)
	for wire: Array in WIRES:
		_draw_wire(wire[0], wire[1], wire[2], Color(DARK, 0.85), 0.55)
	_draw_birds()
	_draw_water()


func _rope(from: Vector2, to: Vector2, sag: float, u: float) -> Vector2:
	var gust := (sin(clock * 0.9 + from.x) + 0.5 * sin(clock * 2.3 + to.x)) * wind
	return from.lerp(to, u) + Vector2(gust * 0.5, sag + gust * sag * 0.12) * 4.0 * u * (1.0 - u)


func _draw_wire(from: Vector2, to: Vector2, sag: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 13:
		points.append(_rope(from, to, sag, i / 12.0))
	draw_polyline(points, color, width, true)


func _draw_line_of_clothes(line: Dictionary) -> void:
	var from: Vector2 = line["from"]
	var to: Vector2 = line["to"]
	var far := float(line["far"])
	var ink := DARK.lerp(Color(0.05, 0.13, 0.145), far)
	if float(line["pole"]) > 0.0:
		draw_line(to + Vector2(0.4, -5.0), Vector2(to.x - 0.3, float(line["pole"])), DARK, 0.9, true)
	_draw_wire(from, to, float(line["sag"]), ink, 0.5)
	for cloth: Array in line["cloth"]:
		var u := float(cloth[0])
		var width := float(cloth[1])
		var long := float(cloth[2])
		var left := _rope(from, to, float(line["sag"]), u - width * 0.5 / absf(to.x - from.x))
		var right := _rope(from, to, float(line["sag"]), u + width * 0.5 / absf(to.x - from.x))
		var points := PackedVector2Array([left, right])
		var edge := PackedVector2Array([left])
		var tint := ink.lerp(Color(0.13, 0.2, 0.2), 0.35 + float(cloth[3]) * 0.5)
		# 布：上緣夾在繩子上，越往下被風帶得越開
		for i in range(1, 5):
			points.append(_blown(right, long, i / 4.0, u + 0.3))
		for i in range(4, 0, -1):
			points.append(_blown(left, long * (0.92 + 0.08 * float(cloth[3])), i / 4.0, u))
		for i in range(1, 5):
			edge.append(_blown(left, long * (0.92 + 0.08 * float(cloth[3])), i / 4.0, u))
		draw_colored_polygon(points, tint)
		draw_polyline(edge if left.x > 336.0 else PackedVector2Array([points[1], points[2], points[3], points[4], points[5]]), Color(LIT, lerpf(0.24, 0.1, far) * day), 0.5, true)


func _blown(top: Vector2, long: float, v: float, seed_at: float) -> Vector2:
	var gust := 0.5 + 0.5 * sin(clock * 0.6 + seed_at * 3.0)
	var flap := sin(clock * 3.4 - v * 3.2 + seed_at * 21.0) * (0.25 + 0.55 * gust)
	return top + Vector2((-0.22 - 0.24 * gust + flap * 0.22) * v * v * wind, v * (1.0 - 0.07 * gust * wind)) * long


func _draw_birds() -> void:
	for bird in birds:
		var age := float(bird["age"])
		var seen := smoothstep(0.0, 0.8, age) * smoothstep(9.0, 7.6, age)
		if seen <= 0.0:
			continue
		var at: Vector2 = bird["at"]
		var size := float(bird["size"])
		# 拍幾下、滑一段
		var glide := smoothstep(0.2, 0.7, sin(clock * 0.9 + float(bird["phase"])))
		var flap := lerpf(sin(clock * float(bird["beat"]) + float(bird["phase"])), 0.35, glide)
		var tip := Vector2(size * 1.5, -flap * size * 1.1)
		var color := Color(0.02, 0.05, 0.055, seen * 0.9)
		draw_polyline(PackedVector2Array([at + Vector2(-tip.x, tip.y), at + Vector2(-size * 0.6, tip.y * 0.6 - size * 0.15), at, at + Vector2(size * 0.6, tip.y * 0.6 - size * 0.15), at + tip]), color, 0.55, true)


## 屋頂上緣濺起來的雨、簷口往下滴的水。每一滴的位置照編號與第幾輪算，不另外記。
func _draw_water() -> void:
	if wind <= 0.0:
		return
	var bright := 0.25 + 0.75 * day
	for i in SPLASHES:
		var period := 0.5 + _hash(i) * 0.8
		var cycle := floorf(clock / period + _hash(i + 50))
		var t := fposmod(clock / period + _hash(i + 50), 1.0)
		if t > 0.42:
			continue
		var u := t / 0.42
		var x := lerpf(ROOF.x, ROOF.y, _hash(int(cycle) * 37 + i * 13))
		var near := 1.0 - clampf(absf(x - 330.0) / 150.0, 0.0, 0.75)
		var color := Color(LIT, (1.0 - u) * 0.6 * bright * near)
		for side: float in [-1.0, 0.25, 1.0]:
			var reach := 1.0 + 1.2 * _hash(int(cycle) + i)
			var at := Vector2(x + side * reach * u, ROOF_Y - 4.0 * reach * u * (1.0 - u))
			draw_line(at, at + Vector2(side * 0.25, 0.35), color, 0.35)
	for i in DRIPS:
		var period := 1.7 + _hash(i + 200) * 2.6
		var t := fposmod(clock / period + _hash(i + 300), 1.0) * period
		if t > 0.7:
			continue
		var x := lerpf(ROOF.x + 30.0, ROOF.y - 20.0, (i + _hash(i + 400)) / DRIPS)
		var y := ROOF_Y + 3.0 + 190.0 * t * t
		draw_line(Vector2(x, y), Vector2(x, y + 1.0 + 7.0 * t), Color(LIT, 0.26 * bright * (1.0 - t / 0.7)), 0.4)


static func _hash(n: int) -> float:
	return fposmod(sin(float(n) * 12.9898) * 43758.5453, 1.0)
