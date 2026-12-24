class_name ArcCrawl
extends RefCounted
## 電在身上爬（NE-658）：從一點出發，跳到旁邊那片外形的邊上，順著邊走一小段，再跳到下一片。走哪幾片、往哪一頭每次重抽。
## 每一段就是一道 Fx.arc；一下最多 pieces 段，電弧的格子是大家共用的。

## 跳得到多遠的另一片、沿著一片的邊最多走多長（像素）。
const JUMP := 10.0
const ALONG := Vector2(8.0, 17.0)
## 比這短的邊併進下一段：太短的電弧會糊成一個小圈，一片圓角也會用掉好幾道。
const SHORTEST := 5.0


## shapes 是身體現在的外形（BodyOutline.shapes()）。回傳用了幾段。
static func run(shapes: Array[PackedVector2Array], from: Vector2, pieces := 4, color := Fx.SHOCK_COLOR) -> int:
	var left := shapes.duplicate()
	var at := from
	var used := 0
	while used < pieces:
		var start := _next_edge(left, at, used == 0)
		if start.x < 0:
			break
		var shape: PackedVector2Array = left[start.x]
		left.remove_at(start.x)
		if at.distance_to(shape[start.y]) > SHORTEST:
			_strike(at, shape[start.y], color)
			used += 1
		at = shape[start.y]
		var way := 1 if randf() < 0.5 else -1
		var room := randf_range(ALONG.x, ALONG.y)
		var corner := start.y
		var reached := at
		for step in shape.size() - 1:
			corner = posmod(corner + way, shape.size())
			reached = reached.move_toward(shape[corner], room)
			room -= at.distance_to(reached)
			if at.distance_to(reached) < SHORTEST and room > 0.0:
				continue
			if used >= pieces:
				break
			_strike(at, reached, color)
			used += 1
			at = reached
			if room <= 0.0:
				break
	return used


static func _strike(from: Vector2, to: Vector2, color: Color) -> void:
	Fx.arc(from, to, color, randf_range(0.04, 0.09), 0.8, 0.22, 0)


## 跳得到的那幾片裡抽一片（第一下找最近的）：x 是第幾片，y 是最近的角；沒有是 (-1, 0)。
static func _next_edge(shapes: Array[PackedVector2Array], at: Vector2, nearest: bool) -> Vector2i:
	var result := Vector2i(-1, 0)
	var best := INF
	for i in shapes.size():
		var close := INF
		var corner := 0
		for j in shapes[i].size():
			var distance := at.distance_to(shapes[i][j])
			if distance < close:
				close = distance
				corner = j
		var score := close if nearest else (randf() if close <= JUMP else INF)
		if score < best:
			best = score
			result = Vector2i(i, corner)
	return result
