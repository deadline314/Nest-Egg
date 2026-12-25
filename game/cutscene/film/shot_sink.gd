extends FilmShot
## 鏡 3：從水底往上看。他沉下來，箱子打開，紙一張張漂走，水面上的光越來越遠。

const LIGHT := Vector2(960, 470)
const BEATS := [1.0, 2.1, 3.4, 5.0]      ## 心跳落在第幾秒；最後一下之後就沒有了
const PAPERS := 7
const MOUTH := Vector2(120.0, -300.0)     ## 臉在身體中心的哪裡（s3_man 的像素）

var _surface: Sprite2D
var _man: Sprite2D
var _box: Sprite2D
var _dark: ColorRect


func _build() -> void:
	fade_in = false
	_surface = plate(self, "opening/s3_bg", Vector2.ZERO, LIGHT)
	tune(_surface, {"water": Vector2(-2.0, -1.0), "water_sway": 7.0})
	sketch(self, _paint_far)
	_box = plate(self, "opening/s3_box", Vector2.ZERO, Vector2(400, 540))
	sketch(self, _paint_papers)
	sketch(self, _paint_breath)   # 他背對我們，氣從另一邊冒出來
	_man = plate(self, "opening/s3_man", Vector2.ZERO, Vector2(370, 440))
	_dark = ColorRect.new()
	_dark.size = FRAME
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)


func _show(t: float) -> void:
	var away := smoothstep(0.0, seconds, t)
	_surface.scale = Vector2.ONE * lerpf(1.75, 1.06, 1.0 - pow(1.0 - away, 1.6))
	_surface.position = LIGHT + Vector2(14.0 * sin(t * 0.7), 10.0 * cos(t * 0.5))
	var beat := 0.0
	for at: float in BEATS:
		if t > at:
			beat += exp(-(t - at) * 5.0) + 0.6 * exp(-absf(t - at - 0.26) * 14.0)
	var left := lerpf(1.0, 0.22, smoothstep(1.5, 7.6, t)) + 0.07 * beat
	tune(_surface, {"clock": t * 0.6, "tint": Vector3(left * 0.92, left, left * 1.05), "soft": 5.0 * smoothstep(3.0, 7.5, t)})
	_man.transform = _man_at(t)
	var shade := lerpf(0.75, 0.40, _sunk(t))
	tune(_man, {"tint": Vector3(0.80, 0.95, 1.05) * shade, "water": Vector2(-2.0, -1.0), "water_sway": 1.6, "clock": t * 0.5})
	_box.scale = Vector2.ONE * (0.20 + 0.05 * t)
	_box.position = Vector2(1240.0 + 38.0 * t, 520.0 - 12.0 * t)
	_box.rotation = 0.4 + 0.13 * t
	tune(_box, {"tint": Vector3(0.56, 0.84, 0.94) * lerpf(0.72, 0.22, away)})
	_dark.color = Color(0.004, 0.010, 0.018, smoothstep(0.35, 0.0, t) + smoothstep(6.6, 7.9, t))


## 沉了多深（0～1）。
func _sunk(t: float) -> float:
	return pow(smoothstep(-0.8, seconds, t), 1.35)


func _man_at(t: float) -> Transform2D:
	var sunk := _sunk(t)
	var at := Vector2(lerpf(1010.0, 900.0, sunk) + 12.0 * sin(t * 0.8), lerpf(455.0, 560.0, sunk))
	return Transform2D(-0.30 + 0.42 * sunk + 0.02 * sin(t * 1.1), Vector2.ONE * lerpf(0.30, 0.98, sunk), 0.0, at)


## 往上飄的氣泡和水裡的灰塵。
func _paint_far(canvas: Node2D, t: float) -> void:
	for i in 60:
		var turn := t * lerpf(0.03, 0.09, pick(i, 1)) + pick(i, 2)
		var at := Vector2(pick(i, 3) * FRAME.x + 30.0 * sin(t * 0.4 + i), FRAME.y * (1.0 - fposmod(turn, 1.0)))
		canvas.draw_circle(at, lerpf(0.8, 2.4, pick(i, 4)), Color(0.62, 0.80, 0.90, 0.20 * sin(PI * fposmod(turn, 1.0))), true, -1.0, true)


func _paint_breath(canvas: Node2D, t: float) -> void:
	# 嘴邊漏出來的氣，往水面走，越遠越小；到第五秒就沒有了。
	for i in 34:
		var born := pick(i, 11) * 4.8
		var age := (t - born) / 2.4
		if age <= 0.0 or age >= 1.0:
			continue
		var from := _man_at(born) * (MOUTH + Vector2(40.0 * (pick(i, 12) - 0.5), 0.0))
		var at := from.lerp(LIGHT + Vector2(lerpf(-210.0, 210.0, pick(i, 13)), -60.0), age) + Vector2(12.0 * sin(t * 5.0 + i), 0.0)
		var size := lerpf(3.0, 11.0, pick(i, 14)) * (1.0 - 0.6 * age)
		canvas.draw_arc(at, size, 0.0, TAU, 20, Color(0.72, 0.90, 1.0, 0.55 * (1.0 - age)), 1.4, true)
		canvas.draw_circle(at - Vector2(size, size) * 0.35, size * 0.2, Color(0.85, 0.96, 1.0, 0.7 * (1.0 - age)), true, -1.0, true)


## 箱子裡的紙：一張張滑出來，翻著面漂遠。
func _paint_papers(canvas: Node2D, t: float) -> void:
	for i in PAPERS:
		var age := t - 1.3 - i * 0.5
		if age <= 0.0:
			continue
		var way := Vector2.from_angle(lerpf(-2.5, 0.5, pick(i, 21))) * lerpf(46.0, 92.0, pick(i, 22))
		var start := Vector2(1240.0 + 38.0 * (t - age), 520.0 - 12.0 * (t - age))
		var at := start + way * age * (1.0 - 0.035 * age) + Vector2(18.0 * sin(age * 1.3 + i), 0.0)
		var turn := lerpf(-1.0, 1.0, pick(i, 23)) * age * 0.55 + i
		var flip := cos(age * lerpf(0.7, 1.3, pick(i, 24)) + i)
		var size := Vector2(66.0, 92.0) * (0.75 + 0.05 * age)
		var sheet := PackedVector2Array()
		for corner in 12:            # 紙是軟的：兩條長邊彎一點
			var down := (corner if corner < 6 else 11 - corner) / 5.0
			var side := -1.0 if corner < 6 else 1.0
			sheet.append(at + (Vector2(side * size.x * 0.5 * flip + 9.0 * sin(down * 3.0 + age * 1.6), (down - 0.5) * size.y)).rotated(turn))
		var light := lerpf(0.62, 0.16, smoothstep(1.5, 7.4, t)) * (0.7 + 0.3 * absf(flip))
		if absf(flip) > 0.06:
			canvas.draw_colored_polygon(sheet, Color(light * 0.62, light * 0.92, light * 0.94, smoothstep(0.0, 0.4, age)))
		canvas.draw_polyline(sheet + PackedVector2Array([sheet[0]]), Color(0.02, 0.04, 0.06, 0.8 * smoothstep(0.0, 0.4, age)), 1.6, true)
