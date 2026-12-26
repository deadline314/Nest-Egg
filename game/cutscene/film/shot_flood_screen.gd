extends FilmShot
## 洪水那一夜，鏡 4：扶手上的小螢幕亮起來，問本人要不要確認。他的右手伸到確認鍵上面，停住。
## 按下去的鏡頭（shot_flood_press.gd）用同一個畫面，只換手和螢幕怎麼動。

const TEXT := ["記憶已讀取", "可以復原", "請本人確認"]
const PANEL := [Vector2(760, 370), Vector2(865, 405), Vector2(757, 470), Vector2(657, 429)]   ## 上、右、下、左（量圖）
const PANEL_SIZE := Vector2(240, 257)
const KEY := [Vector2(893, 480), Vector2(957, 505), Vector2(906, 543), Vector2(839, 515)]
const KEY_MIDDLE := Vector2(899, 511)
const KEY_AREA := Vector4(899, 520, 100, 62)
const TIP := Vector2(268, 1012)          ## 食指指尖（手那張圖）
const HAND_SIZE := 1.25
const REST := Vector2(903, 462)         ## 停在按鍵上面的位置
const TEAL := Color(0.40, 0.96, 0.82)
const COLD := Color(0.70, 0.82, 0.90)
const ON := 0.7
const REACH := 4.3                      ## 手伸進來

var _camera: Node2D
var _rest: Sprite2D
var _hand: Sprite2D
var _screen_glow: Sprite2D
var _key_glow: Sprite2D
var _font: Font


func _build() -> void:
	fade_in = false
	fade_out = false
	_font = UiKit.font()
	_camera = Node2D.new()
	add_child(_camera)
	_rest = plate(_camera, "flood/armrest")
	tune(_rest, {"nudge_count": 1, "nudge_at": [KEY_AREA]})
	glowing_sketch(_camera, _paint_panel).texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_screen_glow = lamp(_camera, Vector2(762, 418), Vector2(330, 250), TEAL)
	_key_glow = lamp(_camera, KEY_MIDDLE, Vector2(150, 105), TEAL)
	sketch(_camera, _paint_shadow)
	_hand = plate(_camera, "flood/hand", Vector2(240, 0), TIP)
	_hand.scale = Vector2.ONE * HAND_SIZE
	tune(_hand, {"nudge_count": 3, "nudge_at": [Vector4(28, 918, 60, 130), Vector4(168, 872, 110, 110), Vector4(148, 812, 60, 120)]})
	sketch(_camera, _paint_drops)


func _show(t: float) -> void:
	var push := smoothstep(0.0, 4.2, t)
	var back := smoothstep(REACH - 0.2, REACH + 2.4, t)
	_frame(lerpf(1.12, 1.78, push) - 0.32 * back, Vector2(lerpf(860.0, 800.0, push) + 105.0 * back, lerpf(480.0, 448.0, push) - 5.0 * back))
	var come := smoothstep(REACH, REACH + 1.9, t)
	# 快碰到了，又縮回去一點，再停回來。
	var doubt := smoothstep(7.0, 7.5, t) * smoothstep(9.0, 8.2, t)
	_put_hand(t, Vector2(560.0, -760.0) * (1.0 - come) + Vector2(20.0, -46.0) * doubt, smoothstep(REACH + 1.2, REACH + 2.4, t))
	_glow(t, _power(t), 0.55 + 0.45 * sin(t * 4.2) if t > 3.1 else 0.0)


func _frame(zoom: float, aim: Vector2) -> void:
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - aim * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)


## 手的位置：離停住的地方多遠、抖多少（0～1）。
func _put_hand(t: float, away: Vector2, shake: float) -> void:
	var tremble := Vector2(1.7 * sin(t * 37.0) + 1.0 * sin(t * 23.0), 1.4 * sin(t * 31.0 + 1.0)) * shake
	_hand.position = REST + away + tremble + Vector2(2.0 * sin(t * 1.3), 3.0 * sin(t * 1.9))
	_hand.rotation = 0.05 * smoothstep(0.0, -600.0, away.y) + 0.004 * sin(t * 1.7) + 0.0015 * sin(t * 33.0) * shake
	tune(_hand, {"nudge_by": [Vector2(1.6 * sin(t * 29.0), 0.0) * shake, Vector2(3.0 * sin(t * 1.5), 5.0 * sin(t * 1.1) + 1.6 * sin(t * 27.0) * shake), Vector2(2.0 * sin(t * 1.2 + 1.0), 2.0 * sin(t * 25.0) * shake)]})


func _glow(t: float, power: float, key: float) -> void:
	tune(_rest, {"tint": Vector3.ONE * 1.12})
	_screen_glow.modulate.a = 0.045 * power
	_key_glow.modulate.a = 0.085 * key * power
	# 手背是上面那盞燈照的，指尖是下面的螢幕照的。
	tune(_hand, {"tint": Vector3(0.60, 0.56, 0.50), "lit": Vector4(40, 960, 260, 330), "lit_color": Vector3(0.60, 0.56, 0.50).lerp(Vector3(0.46, 0.80, 0.94), minf(power, 1.2) * (0.35 + 0.3 * key)), "soft": 0.0, "clock": t})


static func _power(t: float) -> float:
	if t < ON:
		return 0.0
	return 0.25 if t < ON + 0.07 or (t > ON + 0.14 and t < ON + 0.23) else 1.0 - 0.04 * sin(t * 19.0)


## 螢幕的座標（240×257，左上角是原點）對到圖裡歪著的螢幕。
static func panel_place() -> Transform2D:
	return Transform2D((PANEL[1] - PANEL[0]) / PANEL_SIZE.x, (PANEL[3] - PANEL[0]) / PANEL_SIZE.y, PANEL[0])


func _paint_panel(canvas: Node2D, t: float) -> void:
	var power := _power(t)
	if power <= 0.0:
		return
	_paint_plain(canvas, power)
	canvas.draw_set_transform_matrix(panel_place())
	for row in TEXT.size():
		var since := t - ON - 0.5 - row * 0.75
		if since > 0.0:
			var shown: String = (TEXT[row] as String).left(int(since / 0.09) + 1)
			canvas.draw_string(_font, Vector2(28, 74 + 66 * row), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, Color(TEAL, 0.95 * power * (0.72 + 0.28 * sin(t * 4.2) if row == 2 else 0.9)))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## 螢幕底色、按鍵透出來的光。
func _paint_plain(canvas: Node2D, power: float) -> void:
	canvas.draw_colored_polygon(PackedVector2Array(PANEL), Color(0.10, 0.42, 0.36, 0.34 * power))
	canvas.draw_colored_polygon(PackedVector2Array(KEY.map(func(corner: Vector2) -> Vector2: return corner + _key_down())), Color(TEAL, minf(_key_glow.modulate.a * 3.6, 0.5)))


func _key_down() -> Vector2:
	return Vector2.ZERO


func _paint_shadow(canvas: Node2D, _t: float) -> void:
	var high := clampf((REST.y - _hand.position.y) / 760.0, 0.0, 1.0)
	canvas.draw_set_transform(Vector2(_hand.position.x + 10.0 + 160.0 * high, 520.0), 0.32, Vector2(1.0, 0.42))
	glow(canvas, Vector2.ZERO, 150.0 + 190.0 * high, Color(0.0, 0.01, 0.015, 0.72 * (1.0 - high)))
	canvas.draw_set_transform(Vector2.ZERO)


func _paint_drops(canvas: Node2D, t: float) -> void:
	# 他袖子上的水滴在扶手上。
	for drop: Array in [[5.7, Vector2(1085, 452)], [7.9, Vector2(1190, 505)], [8.9, Vector2(1040, 480)]]:
		splat(canvas, t - drop[0], drop[1])


static func splat(canvas: Node2D, age: float, at: Vector2) -> void:
	if age < -0.22:
		return
	if age < 0.0:
		_smooth_lines(canvas, PackedVector2Array([at + Vector2(0, age * 3000.0 - 60.0), at + Vector2(0, age * 3000.0)]), PackedColorArray([Color(COLD, 0.0), Color(COLD, 0.8)]), 5.0)
		return
	burst(canvas, at, age, 62.0, 9, Color(COLD, 0.9), int(at.x))
	var stay := minf(age * 9.0, 1.0)
	canvas.draw_set_transform(at, 0.25, Vector2(1.0, 0.42) * stay)
	canvas.draw_circle(Vector2.ZERO, 13.0, Color(0.02, 0.07, 0.07, 0.55), true, -1.0, true)
	canvas.draw_circle(Vector2(-4, -5), 3.2, Color(COLD, 0.75), true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
