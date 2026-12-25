extends RefCounted
## 玻璃外面的水：掛著的水珠，和一條一條走走停停往下流的水。畫在 FilmShot.sketch() 的層上。


## area 是玻璃的範圍，count 是同時有幾條在流。size 是水珠的半徑。
static func runs(canvas: CanvasItem, t: float, area: Rect2, count: int, size: float, color: Color, salt := 0) -> void:
	for i in count:
		var life := lerpf(3.2, 7.0, FilmShot.pick(i, salt))
		var turn := t / life + FilmShot.pick(i, salt + 1)
		var round_salt := salt + int(floorf(turn)) * 13
		var at := area.position + Vector2(FilmShot.pick(i, round_salt + 2), 0.55 * FilmShot.pick(i, round_salt + 3)) * area.size
		var far := area.size.y * lerpf(0.35, 0.85, FilmShot.pick(i, round_salt + 4))
		var big := size * lerpf(0.6, 1.15, FilmShot.pick(i, round_salt + 5))
		var u := fposmod(turn, 1.0)
		var fade := smoothstep(0.0, 0.08, u) * smoothstep(1.0, 0.86, u)
		var last := at + _slide(u, far, i + salt)
		for k in range(1, 15):                   # 越往上越細越淡，最後看不見
			var thin := 1.0 - k / 15.0
			var next := at + _slide(maxf(u - 0.30 * k / 14.0, 0.0), far, i + salt)
			if next.distance_squared_to(last) > 0.5:
				canvas.draw_line(last, next, Color(color, color.a * fade * 0.34 * thin * thin), maxf(big * 0.62 * thin, 1.2), true)
				last = next
		bead(canvas, at + _slide(u, far, i + salt), big, Color(color, color.a * fade))


## 掛在玻璃上不動的小水珠。
static func beads(canvas: CanvasItem, area: Rect2, count: int, size: float, color: Color, salt := 0) -> void:
	for i in count:
		var at := area.position + Vector2(FilmShot.pick(i, salt + 6), FilmShot.pick(i, salt + 7)) * area.size
		bead(canvas, at, size * lerpf(0.35, 1.0, pow(FilmShot.pick(i, salt + 8), 2.0)), color)


## 一滴：淡淡的身體、下緣一點亮、左上一個小高光。
static func bead(canvas: CanvasItem, at: Vector2, size: float, color: Color) -> void:
	canvas.draw_set_transform(at, 0.0, Vector2(0.82, 1.12))
	canvas.draw_circle(Vector2.ZERO, size, Color(color, color.a * 0.20), true, -1.0, true)
	canvas.draw_arc(Vector2.ZERO, size * 0.80, 0.35, PI - 0.35, 12, Color(color, color.a * 0.70), size * 0.30, true)
	canvas.draw_circle(Vector2(-0.30, -0.36) * size, size * 0.20, Color(color, color.a), true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)


## 走走停停：停的時候幾乎不動，路線有一點歪。
static func _slide(u: float, far: float, salt: int) -> Vector2:
	var steps := 3.0 + salt % 3
	var down := (floorf(u * steps) + pow(fposmod(u * steps, 1.0), 2.6)) / steps
	return Vector2(5.0 * sin(down * 9.0 + salt) + 3.0 * sin(down * 23.0 + salt * 2.0), far * down)
