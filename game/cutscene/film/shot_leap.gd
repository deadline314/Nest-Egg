extends FilmShot
## 鏡 2-2：他跑過屋頂，跳過兩棟樓之間那條很寬的巷子，差一點。收帳人在後面追，燈一直照著他，開了兩槍。

const EDGE := Vector2(905, 520)      ## 起跳的屋簷（s2_bg 的座標）
const LAND := Vector2(1240, 506)     ## 對面的屋簷
const JUMP := 2.0                    ## 第幾秒離地
const FLIGHT := 1.2                  ## 在空中多久
const FROM := Vector2(940, 520)      ## 離地那一刻，兩腳站的那條線在哪裡
const FALL := Vector2(214.0, 300.0)  ## 往上的速度、往下的加速（一次跳躍）：先高一點，到對面時已經掉到屋簷下
const RUN_SPEED := 270.0
const SHOTS_AT := [1.15, 1.75]
const TORCH := Color(0.86, 0.93, 1.0)
const MAN_SIZE := 0.40

## 送件的人的動作圖（art_src/film/opening/courier_sheet.py）：前面是跑步的格子，後面是跳出去的格子。站直和收帳人一樣高。
const COURIER := "opening/s2_courier"
const RUN_CELLS := 12
const LEAP_CELLS := 14
const SPAN := 438.2                  ## 一個步伐前進多少，圖上的像素
const PUSH := 0.35                   ## 跑到一個步伐的哪裡，後腳離地
const FEET := Vector2(200, 416)      ## 腳踩的那條線在一格的哪裡
const CHEST := Vector2(10, -215)     ## 手電筒照的地方

var _camera: Node2D
var _roof: Sprite2D
var _man: Sprite2D
var _lit: Sprite2D  ## 他身上被手電筒照到的那一側
var _chaser: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_roof = plate(_camera, "opening/s2_bg")
	_chaser = plate(_camera, FilmChaser.ART)
	FilmChaser.dress(_chaser, MAN_SIZE)
	tune(_chaser, {"tint": Vector3(0.22, 0.27, 0.36)})
	glowing_sketch(_camera, _paint_beam)
	_man = _courier(COURIER, Vector3(0.40, 0.48, 0.60))
	_lit = _courier(COURIER + "_lit", Vector3(1.35, 1.38, 1.42))
	glowing_sketch(_camera, _paint_flash)
	sketch(_camera, func(canvas: Node2D, t: float) -> void:
		rain(canvas, t * 0.55, 260, 0.1, Color(0.6, 0.72, 0.86, 0.32))
		rain(canvas, t * 0.55, 90, 0.7, Color(0.68, 0.80, 0.94, 0.32), 20)
		near_drops(canvas, t * 0.55, 4, Color(0.72, 0.82, 0.94, 0.16)))


func _courier(file: String, tint: Vector3) -> Sprite2D:
	var sprite := plate(_camera, file)
	sprite.region_enabled = true
	sprite.offset = -FEET
	sprite.scale = Vector2.ONE * MAN_SIZE
	tune(sprite, {"tint": tint})
	return sprite


## 他兩腳站的那條線在哪裡：跑到屋簷，跳出去，差一點。
func _run_at(t: float) -> Vector2:
	var along := (t - JUMP) / FLIGHT
	if along <= 0.0:
		return FROM + Vector2((t - JUMP) * RUN_SPEED, 0.0)
	return Vector2(lerpf(FROM.x, LAND.x - 62.0, along), FROM.y - FALL.x * along + FALL.y * along * along)


func _run_cell(t: float) -> int:
	if t >= JUMP:
		return RUN_CELLS + clampi(int((t - JUMP) / FLIGHT * LEAP_CELLS), 0, LEAP_CELLS - 1)
	return int(fposmod(PUSH + (t - JUMP) * RUN_SPEED / (SPAN * MAN_SIZE), 1.0) * RUN_CELLS)


func _chest(t: float) -> Vector2:
	return _run_at(t) + CHEST * MAN_SIZE


## 收帳人追到屋簷邊，最後半秒煞住。
func _man_at(t: float) -> Vector2:
	var left := maxf(0.0, 2.8 - t)
	return Vector2(EDGE.x - 60.0 - RUN_SPEED * left * left / (left + 0.35), EDGE.y + 6.0)


## 他跑了幾個步伐：停在屋簷邊的時候，剛好是一腳跨前踩住。
func _way(t: float) -> float:
	return FilmChaser.LANDS[0] + 0.02 + (_man_at(t).x - _man_at(seconds).x) / (FilmChaser.SPAN * MAN_SIZE)


func _hand(t: float) -> Vector2:
	return _man_at(t) + FilmChaser.lamp(_way(t)) * MAN_SIZE


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	var zoom := lerpf(1.95, 2.35, push)
	var focus := Vector2(lerpf(500.0, 1030.0, push), lerpf(450.0, 485.0, push))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - focus * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	for shot: float in SHOTS_AT:
		if t > shot:
			_camera.position += Vector2(sin((t - shot) * 90.0), cos((t - shot) * 70.0)) * 7.0 * exp(-(t - shot) * 14.0)
	FilmChaser.step(_chaser, _way(t))
	_chaser.position = _man_at(t)
	var cell := _run_cell(t)
	for sprite: Sprite2D in [_man, _lit]:
		sprite.position = _run_at(t)
		sprite.region_rect = Rect2(Vector2(cell % FilmChaser.COLUMNS, cell / FilmChaser.COLUMNS) * FilmChaser.CELL, FilmChaser.CELL)
	_lit.modulate.a = 1.0 - 0.45 * absf(_shake(t))


## 手在晃，光也跟著晃一點，可是一直罩著他（-1～1）。
func _shake(t: float) -> float:
	return sin(t * 9.0) * 0.6 + sin(t * 23.0) * 0.4


func _paint_beam(canvas: Node2D, t: float) -> void:
	var hand := _hand(t)
	beam(canvas, hand, (_chest(t) - hand).angle() + 0.025 * _shake(t), 820.0, 0.15, Color(TORCH, 0.42))
	glow(canvas, hand, 11.0, Color(TORCH, 1.0))
	glow(canvas, hand, 46.0, Color(TORCH, 0.22))
	burst(canvas, Vector2(EDGE.x - 6.0, EDGE.y), t - JUMP, 26.0, 9, Color(0.62, 0.76, 0.92, 0.7), 5)


func _paint_flash(canvas: Node2D, t: float) -> void:
	var hand := _hand(t)
	for shot: float in SHOTS_AT:
		var age := t - shot
		if age >= 0.0 and age < 0.09:
			var way := (_chest(t) - Vector2(0.0, 46.0) - hand).normalized()   # 從他頭上飛過去
			glow(canvas, hand + way * 12.0, 26.0, Color(1.0, 0.78, 0.46, 1.0))
			glow(canvas, hand, 170.0, Color(1.0, 0.62, 0.28, 0.35))
			canvas.draw_line(hand + way * 60.0, hand + way * 900.0, Color(1.0, 0.85, 0.6, 0.5), 1.6, true)
