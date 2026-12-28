extends FilmShot
## 鏡 6 開頭：一張收據順著水漂到凜的靴子前面，她伸手把它撿起來。

const SLIP_SCALE := 0.52
const FLAT := 0.2                          ## 躺在水面上看起來壓扁多少
const LANE := 965.0                        ## 收據漂過來的水面高度
const START := 760.0                       ## 一開始就在水上，從這裡漂過來
const REST := Vector2(1560.0, 965.0)       ## 靴尖下面、石板前面
const HAND_SCALE := 0.66                    ## 手比靴子靠近鏡頭一點
const GRAB := Vector2(655.0, 1400.0)       ## 手的圖裡，拇指和食指夾住紙的那一點
const THUMB := Vector2(735.0, 1214.0)      ## 拇指轉的關節
const CLOSE := 0.42                        ## 夾住時拇指往內轉多少
const EDGE := Vector2(0.0, -252.0)         ## 紙上被夾住的地方：上緣中間
const PINCH := 3.9                         ## 第幾秒捏住
const SOLE := Vector2(1400.0, 560.0)
const PINK := Color(1.0, 0.12, 0.66)

var _camera: Node2D
var _street: Sprite2D
var _soles: Sprite2D
var _halo: Sprite2D
var _slip: Node2D
var _hand: Sprite2D
var _thumb: Sprite2D


func _build() -> void:
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_street = plate(_camera, "opening/s6_boots")
	tune(_street, {"water": Vector2(235, 620), "water_sway": 3.5})
	sketch(_camera, _paint_water)
	plate(_camera, "opening/s6_boots_slab")   # 石板和靴子不能跟著水晃，水圈也只畫在水上
	_soles = plate(_camera, "opening/s6_boots_sole")
	_halo = lamp(_camera, SOLE, Vector2(420, 200), PINK)
	_thumb = plate(_camera, "opening/s6_pick_thumb", Vector2.ZERO, THUMB)   # 拇指在紙後面，其他手指在紙前面
	_slip = Node2D.new()
	_camera.add_child(_slip)
	_slip.add_child(ReceiptSlip.new())
	_hand = plate(_camera, "opening/s6_pick", Vector2.ZERO, GRAB)
	_hand.scale = Vector2.ONE * HAND_SCALE
	_hand.modulate = Color(0.60, 0.68, 0.80)   # 夜裡的手，跟收據同一種冷光
	_thumb.scale = _hand.scale
	_thumb.modulate = _hand.modulate
	sketch(_camera, _paint_rain)


func _show(t: float) -> void:
	var zoom := lerpf(1.0, 1.10, smoothstep(0.0, seconds, t))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - Vector2(1300, 700) * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	tune(_street, {"clock": t})
	var glow := sole_light(t) * SOLE_TOP
	_soles.modulate = Color(glow, glow, glow)
	_halo.modulate.a = 0.03 * glow
	_slip.scale = Vector2(1.0, lerpf(FLAT, 0.9, smoothstep(PINCH, PINCH + 0.5, t))) * SLIP_SCALE
	var paper := _slip.get_child(0) as Node2D
	paper.rotation = lerpf(_tilt(t), 0.12, smoothstep(PINCH, PINCH + 0.8, t))
	_slip.modulate = Color(0.62, 0.68, 0.80)
	# 夾住以後，紙跟著手走：上緣留在指間，下半截垂著
	var lift := smoothstep(PINCH, PINCH + 1.1, t)
	var held := _afloat(PINCH) + EDGE.rotated(_tilt(PINCH)) * Vector2(1.0, FLAT) * SLIP_SCALE + Vector2(20.0, -760.0) * lift * lift
	_slip.position = _afloat(t) if t < PINCH else held - EDGE.rotated(paper.rotation) * _slip.scale
	var reach := smoothstep(2.7, PINCH - 0.2, t)
	_hand.position = Vector2(held.x + 40.0 * (1.0 - reach), lerpf(-520.0, held.y, reach))
	_hand.rotation = lerpf(-0.10, 0.0, reach)
	_thumb.position = _hand.position + (THUMB - GRAB).rotated(_hand.rotation) * HAND_SCALE
	_thumb.rotation = _hand.rotation + CLOSE * smoothstep(PINCH - 0.25, PINCH, t)


## 漂過來時越來越慢，最後輕輕撞一下停住。
func _afloat(t: float) -> Vector2:
	return Vector2(lerpf(START, REST.x, _came(t)) - 9.0 * sin(clampf((t - 2.6) / 0.7, 0.0, 1.0) * PI), LANE + 3.0 * sin(t * 1.9))


func _tilt(t: float) -> float:
	return lerpf(1.32, 1.57, _came(t)) + 0.05 * sin(t * 1.1)   # 紙是橫著漂的


func _came(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t / 2.7, 0.0, 1.0), 2.0)


func _paint_water(canvas: Node2D, t: float) -> void:
	rain_rings(canvas, t, Rect2(-40, 700, 2000, 380), 46, Color(0.55, 0.70, 0.86, 0.5))
	# 紙推開的水紋；撿起來那一下比較大
	for i in 4:
		var born := i * 0.75
		ring(canvas, Vector2(lerpf(START, REST.x, 1.0 - pow(1.0 - clampf(born / 2.7, 0.0, 1.0), 2.0)), LANE + 10.0), 190.0, (t - born) / 1.7, Color(0.62, 0.76, 0.90, 0.55), 0.14)
	for i in 3:
		ring(canvas, REST + Vector2(0.0, 6.0), 170.0 + i * 60.0, (t - PINCH - i * 0.16) / 1.2, Color(0.70, 0.82, 0.95, 0.7), 0.14, 2.6)


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 170, 0.35, Color(0.62, 0.74, 0.88, 0.28), 24)
	rain(canvas, t, 70, 1.0, Color(0.66, 0.78, 0.92, 0.32), 20)
	near_drops(canvas, t, 4, Color(0.72, 0.82, 0.94, 0.16))
	splashes(canvas, t, PackedVector2Array([Vector2(650, 575), Vector2(1080, 560)]), 24.0, Color(0.75, 0.86, 0.97, 0.7), 22.0)
	splashes(canvas, t, PackedVector2Array([Vector2(1480, 380), Vector2(1700, 440), Vector2(1720, 440)]), 11.0, Color(0.75, 0.86, 0.97, 0.65), 18.0, 150)
	# 拿起來之後紙上的水滴下來
	for i in 5:
		var fall := t - PINCH - 0.35 - i * 0.13
		if fall > 0.0 and fall < 0.5:
			var top := _slip.position + Vector2(-20.0 + i * 11.0, 150.0)
			canvas.draw_line(top + Vector2(0.0, 900.0 * fall * fall), top + Vector2(0.0, 900.0 * fall * fall + 14.0), Color(0.75, 0.85, 0.96, 0.6), 2.0, true)
