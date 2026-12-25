extends FilmShot
## 洪水那一夜，鏡 3：老K托著她的手，捏了一下。她的手指沒有動，是他的手在抖。

const FOCUS := Vector2(960, 500)
const BULB := Vector2(965, 10)
const SQUEEZE := 2.3                            ## 捏下去的時間
const LET_GO := 3.9
const THUMB := Vector4(1000, 372, 150, 84)      ## 中心與半徑（圖的座標）
const UNDER := Vector4(1270, 606, 210, 78)
const PALM := Vector4(960, 500, 360, 230)
const LITTLE := Vector4(998, 684, 62, 70)       ## 她鬆開的兩根手指
const RING := Vector4(866, 690, 70, 70)
const WET := Color(0.80, 0.90, 0.96)

var _room: Sprite2D
var _hands: Sprite2D
var _bulb: Sprite2D
var _screen: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_room = plate(self, "flood/hands_room", Vector2.ZERO, FOCUS)
	_bulb = lamp(self, BULB, Vector2(620, 480), Color(1.0, 0.74, 0.40))
	_hands = plate(self, "flood/hands", Vector2.ZERO, FOCUS)
	tune(_hands, {"nudge_count": 5, "nudge_at": [THUMB, UNDER, PALM, LITTLE, RING]})
	sketch(_hands, _paint_wet)
	_screen = lamp(self, Vector2(-60, 620), Vector2(760, 620), Color(0.36, 0.85, 0.95))


func _show(t: float) -> void:
	var push := smoothstep(-1.0, seconds + 1.0, t)
	var flicker := 1.0 + 0.05 * sin(t * 12.0) * sin(t * 3.1)
	_room.scale = Vector2.ONE * lerpf(1.07, 1.12, push)
	_room.position = FOCUS + Vector2(8.0 - 16.0 * push, 0.0)
	tune(_room, {"soft": 2.0, "tint": Vector3(0.66, 0.70, 0.78) * flicker, "lit": Vector4(965, 60, 760, 560), "lit_color": Vector3(1.0, 0.95, 0.86) * flicker})
	_bulb.modulate.a = 0.05 * flicker
	_screen.modulate.a = 0.020 + 0.004 * sin(t * 5.0)

	var hold := smoothstep(SQUEEZE, SQUEEZE + 0.5, t) * smoothstep(LET_GO + 0.8, LET_GO, t)
	var loose := smoothstep(LET_GO + 0.3, LET_GO + 1.3, t)
	# 放開之後抖得更厲害；快慢兩個拍子疊起來，才不會像機器在震。
	var shake := lerpf(0.7, 2.3, smoothstep(LET_GO, LET_GO + 1.4, t)) * (1.0 - 0.7 * hold) * (0.65 + 0.35 * sin(t * 2.7))
	var tremble := Vector2(sin(t * 51.0) + 0.5 * sin(t * 77.0), sin(t * 58.0 + 1.0) + 0.6 * sin(t * 39.0)) * shake * 0.8
	_hands.scale = Vector2.ONE * lerpf(1.10, 1.19, push)
	_hands.position = FOCUS + Vector2(0.0, 5.0 * sin(t * 1.5)) + tremble
	_hands.rotation = 0.004 * sin(t * 1.1) - 0.006 * hold
	tune(_hands, {
		"nudge_by": [Vector2(-14.0, 32.0) * hold, Vector2(-14.0, -24.0) * hold + tremble * 0.8, Vector2(-4.0, -12.0) * hold, Vector2(-3.0, 13.0) * loose - tremble, Vector2(-4.0, 8.0) * loose - tremble * 0.7],
		"tint": Vector3(0.50, 0.56, 0.66) * flicker, "lit": Vector4(930, 260, 900, 560), "lit_color": Vector3(0.98, 0.90, 0.78) * flicker})


func _paint_wet(canvas: Node2D, t: float) -> void:
	canvas.draw_set_transform(-FOCUS)
	drip(canvas, t + 0.6, Vector2(1268, 566), 604.0, 1.9, 2.2, Color(WET, 0.42), 3)       # 袖口滴在他的手指上
	drip(canvas, t + 1.1, Vector2(846, 716), 1500.0, 2.7, 2.6, Color(WET, 0.42), 9)       # 再從他的手底下滴下去
	drip(canvas, t, Vector2(1640, 646), 1500.0, 2.3, 2.2, Color(WET, 0.32), 14)
	canvas.draw_set_transform(Vector2.ZERO)
