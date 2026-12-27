class_name CurlingSlip
extends Node2D
## 折了三年的單子（NE-614）：上下兩片一鬆開就往中間捲回去，用東西壓住紙角才會攤平。
## 紙躺在桌墊上：on_table() 把紙上的一點照桌墊的透視放到桌面，越靠近自己越寬。
## 原點是紙的中心；weigh() 收下桌上每樣東西的底面中心（紙的座標），其餘由四個角各自的彈簧決定。
## 一片一片照折痕彎出弧線再畫成網格：看得到正面還是背面、亮還是暗，都由弧線的方向決定。

signal sprang(corner: int)

const SIZE := Vector2(184, 239)
const CORNERS: Array[Vector2] = [Vector2(-92, -119.5), Vector2(92, -119.5), Vector2(-92, 119.5), Vector2(92, 119.5)]
## 離紙角這麼近就壓得住。
const CORNER_REACH := 36.0
## 沒壓在角上：壓在同一片的別處，角只會翹一點；放在中間那段，紙片靠著它立起來。
const PRESSED := 0.3
const PROPPED := 0.6
const FLAT := 0.06
const COLUMNS := 12
const ROWS := 12
## 完全放開時紙片彎過去的角度，與往上翹的高度在畫面上看起來多高。
const BEND := 2.72
const LIFT := 0.62
## 桌墊兩側的邊往上延伸會碰到的那一點（離紙的中心多遠）、紙比原來小多少、往遠處縮得多快。
const VANISH := Vector2(23.0, -819.0)
const SMALLER := 0.9
const AWAY := 0.000884
## 剛被壓住的角碰到桌面會彈一下，彈回來多少。
const BOUNCE := 0.34
const LAMP := Vector2(-0.52, 0.85)   # 燈在上緣：光從畫面上方斜著下來（y、z）
const SHADOW := Color(0.02, 0.01, 0.02, 0.34)

var front: Texture2D
var back: Texture2D
## 紙在桌墊上斜了多少（弧度）。
var tilt := 0.0
## 每個角捲起多少：0 攤平、1 放開。
var curl := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var _goal := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var _speed := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## 整張紙中間拱起來多少：東西壓下去的那一下往上，再平回去。
var _arch := 0.0
var _arch_speed := 0.0
var _points := PackedVector2Array()
var _ground := PackedVector2Array()
var _colors := PackedColorArray()
var _dark := PackedColorArray()
var _uvs := PackedVector2Array()
var _heads := PackedInt32Array()
var _tails := PackedInt32Array()
var _all := PackedInt32Array()


func _init() -> void:
	var count := (COLUMNS + 1) * (ROWS + 1)
	_points.resize(count)
	_ground.resize(count)
	_colors.resize(count)
	_dark.resize(count)
	_dark.fill(SHADOW)
	_uvs.resize(count)
	for row in ROWS:
		for column in COLUMNS:
			_add_quad(_all, row, column)


## 桌上的東西現在壓在哪裡。
func weigh(at: Array[Vector2]) -> void:
	for corner in 4:
		var goal := goal_of(corner, at)
		if goal > 0.9 and _goal[corner] <= 0.9:
			sprang.emit(corner)
		_goal[corner] = goal


## 東西壓上去的那一刻：這個角彈一下，其他角和紙的中間拱起來。hard：放得多重（0～1）。
func knock(corner: int, hard: float) -> void:
	_arch_speed += 11.0 + 8.0 * hard
	for other in 4:
		if other != corner and _goal[other] > 0.0:
			_speed[other] += 2.6 + 2.0 * hard
	if hard > 0.5:   # 手太快放開，角先彈回來一下
		curl[corner] = maxf(curl[corner], 0.45)
		_speed[corner] = 4.0


static func goal_of(corner: int, at: Array[Vector2]) -> float:
	var goal := 1.0
	var side := signf(CORNERS[corner].y)
	for foot in at:
		if foot.distance_to(CORNERS[corner]) <= CORNER_REACH:
			return 0.0
		if absf(foot.x) > SIZE.x * 0.5 or absf(foot.y) > SIZE.y * 0.5:
			continue
		if foot.y * side > SIZE.y / 6.0:
			if absf(foot.x) < SIZE.x * 0.3:   # 壓著另一個角時，這個角照樣捲過來
				goal = minf(goal, PRESSED)
		elif absf(foot.y) <= SIZE.y / 6.0:
			goal = minf(goal, PROPPED)
	return goal


func is_flat() -> bool:
	for amount in curl:
		if absf(amount) > FLAT:
			return false
	return true


func step(delta: float) -> void:
	for i in 4:
		var pressing := _goal[i] < curl[i]
		var stiffness := 460.0 if pressing else 70.0
		var damping := 21.0 if pressing else 8.5
		# 一格太長也不會彈飛：切成小步。
		var steps := maxi(1, ceili(delta * 120.0))
		for unused in steps:
			_speed[i] += ((_goal[i] - curl[i]) * stiffness - _speed[i] * damping) * delta / steps
			curl[i] = minf(curl[i] + _speed[i] * delta / steps, 1.25)
			if curl[i] < 0.0:
				curl[i] = 0.0
				_speed[i] = -_speed[i] * BOUNCE if _speed[i] < -0.8 else 0.0
	_arch_speed += (-_arch * 260.0 - _arch_speed * 11.0) * minf(delta, 1.0 / 30.0)
	_arch = maxf(0.0, _arch + _arch_speed * minf(delta, 1.0 / 30.0))
	queue_redraw()


func _draw() -> void:
	if front == null or back == null:
		return
	var under := PackedVector2Array()
	for corner in [0, 1, 3, 2]:
		under.append(on_table(CORNERS[corner]) + Vector2(3.0, 4.0))
	draw_colored_polygon(under, Color(0, 0, 0, 0.3))
	var wide := Vector2(212, 190)
	draw_texture_rect(LightKit.soft_texture(), Rect2(-wide * 0.5 + Vector2(4, 8), wide), false, Color(0, 0, 0, 0.42))
	_draw_middle()
	_draw_flap(-1.0, curl[0], curl[1])
	_draw_flap(1.0, curl[2], curl[3])


## 中間那一段貼著桌子；東西壓下去的那一下往上拱。
func _draw_middle() -> void:
	var loose := (curl[0] + curl[1] + curl[2] + curl[3]) * 0.25
	for row in ROWS + 1:
		for column in COLUMNS + 1:
			var i := row * (COLUMNS + 1) + column
			var u := float(column) / COLUMNS
			var t := float(row) / ROWS
			_points[i] = _raised(Vector2((u - 0.5) * SIZE.x, (t - 0.5) * SIZE.y / 3.0), _hump(u))
			_uvs[i] = Vector2(u, (1.0 + t) / 3.0)
			var shade := 0.94 - 0.10 * loose + _slope(u)
			_colors[i] = Color(shade, shade, shade)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _all, _points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), front.get_rid())


func _hump(u: float) -> float:
	return _arch * 16.0 * sin(PI * u)


## 拱起來的時候靠燈的那一側亮、另一側暗。
func _slope(u: float) -> float:
	return _arch * 0.35 * cos(PI * u)


## 紙上的一點離桌面 z 高時在畫面上的哪裡。
func _raised(at: Vector2, z: float) -> Vector2:
	return on_table(at) - Vector2(0.0, z * LIFT)


func _draw_flap(side: float, left: float, right: float) -> void:
	var length := SIZE.y / 3.0
	_heads.clear()
	_tails.clear()
	for column in COLUMNS + 1:
		var u := float(column) / COLUMNS
		var amount := lerpf(left, right, smoothstep(0.0, 1.0, u))
		var y := length * 0.5
		var z := _hump(u)
		for row in ROWS + 1:
			var s := float(row) / ROWS
			var angle := _angle(amount, s)
			if row > 0:
				var middle := _angle(amount, s - 0.5 / ROWS)
				y += cos(middle) * length / ROWS
				z += sin(middle) * length / ROWS
			var i := row * (COLUMNS + 1) + column
			var x := (u - 0.5) * SIZE.x * (1.0 + z * 0.0011)
			var arched := z - _hump(u) * s   # 拱起來的只有中間，紙邊還貼著
			_points[i] = _raised(Vector2(x, y * side), arched)
			_ground[i] = on_table(Vector2(x + z * 0.10, y * side + z * 0.16))
			var v := s / 3.0
			_uvs[i] = Vector2(u, 1.0 / 3.0 - v if side < 0.0 else 2.0 / 3.0 + v)
			# 正面的法線跟著弧線往中間倒；看到背面時法線反過來。
			var facing := Vector2(-side * sin(angle), cos(angle))
			var seen := facing if facing.y >= 0.0 else -facing
			var shade := 0.46 + 0.56 * maxf(0.0, seen.dot(LAMP)) + _slope(u) * (1.0 - s)
			_colors[i] = Color(shade, shade * 0.985, shade * 0.955)
	for row in ROWS:
		for column in COLUMNS:
			var amount := lerpf(left, right, smoothstep(0.0, 1.0, (column + 0.5) / COLUMNS))
			_add_quad(_heads if cos(_angle(amount, (row + 0.5) / ROWS)) >= 0.0 else _tails, row, column)
	var canvas := get_canvas_item()
	if maxf(left, right) > FLAT:
		RenderingServer.canvas_item_add_triangle_array(canvas, _all, _ground, _dark)
	if not _heads.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas, _heads, _points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), front.get_rid())
	if not _tails.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas, _tails, _points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), back.get_rid())


## 沿著紙片走到 s（0 折痕～1 紙邊）時彎了多少：折痕附近彎得最多，越往外越直。
static func _angle(amount: float, s: float) -> float:
	return amount * BEND * smoothstep(-0.12, 0.62, s)


static func _add_quad(into: PackedInt32Array, row: int, column: int) -> void:
	var a := row * (COLUMNS + 1) + column
	var b := a + COLUMNS + 1
	into.append_array([a, a + 1, b + 1, a, b + 1, b])


## 攤平的紙上一點在桌面上的哪裡（離紙的中心）。
func on_table(at: Vector2) -> Vector2:
	var flat := at.rotated(tilt) * SMALLER
	var near := 1.0 / (1.0 - AWAY * flat.y)
	return Vector2(VANISH.x + (flat.x - VANISH.x) * near, VANISH.y * (1.0 - near))


## 桌面座標換成紙的座標（攤平的紙）。
func to_local_flat(at: Vector2) -> Vector2:
	var from := at - position
	var near := maxf(0.1, 1.0 - from.y / VANISH.y)
	var flat := Vector2(VANISH.x + (from.x - VANISH.x) / near, (1.0 - 1.0 / near) / AWAY)
	return (flat / SMALLER).rotated(-tilt)
