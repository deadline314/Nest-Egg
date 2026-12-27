extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 3：麵攤的收音機念出名字。吃麵的人筷子停住，阿婆抬頭看收音機，把火轉小，好聽清楚。

const NAME := 1.70                 ## 念出名字；names.py 對著這兩個時間
const TURNS := 2.95
const STOPS := NAME + 0.18
const KNOB := Vector2(650, 772)
const FLAME := Vector2(735, 783)

var _stall: Sprite2D
var _flame: Sprite2D
var _aunt: Sprite2D
var _aunt_shut: Sprite2D
var _guest: Sprite2D
var _guest_shut: Sprite2D
var _bulb: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_stall = plate(world, "names/stall")
	tune(_stall, {"nudge_count": 7, "nudge_at": [Vector4(1155, 490, 90, 90), Vector4(1228, 520, 46, 130), Vector4(630, 735, 78, 62), Vector4(250, 520, 260, 300), Vector4(1520, 640, 300, 340), Vector4(970, 185, 170, 120), Vector4(560, 270, 230, 230)]})
	var out := window("names/stall_rain", Vector2.ZERO, 2.0)
	sketch(out, _paint_far_rain).scale = Vector2.ONE * 0.5
	_flame = plate(world, "names/flame", Vector2(680, 740), FLAME)
	_aunt = plate(world, "names/aunt_up", Vector2(256, 96))
	_aunt_shut = plate(world, "names/aunt_shut", Vector2(256, 96))
	_guest = plate(world, "names/guest_up", Vector2(1152, 192))
	_guest_shut = plate(world, "names/guest_shut", Vector2(1152, 192))
	_bulb = lamp(world, Vector2(735, 20), Vector2(420, 330), Color(1.0, 0.74, 0.38, 0.05))
	sketch(world, _paint_steam)
	sketch(world, _paint_rain)


func _show(t: float) -> void:
	var pan := smoothstep(3.0, seconds + 0.3, t)
	aim(Vector2(860, 440).lerp(Vector2(1120, 400), pan), lerpf(1.10, 1.24, pan) + 0.02 * smoothstep(0.0, 3.0, t))
	var eats := smoothstep(STOPS, STOPS - 0.25, t)
	var lifts := (0.5 - 0.5 * cos(t * 3.1)) * eats + 0.55 * (1.0 - eats)
	var after := 0.0 if t < STOPS else exp(-(t - STOPS) * 2.4) * sin((t - STOPS) * 9.0)
	var turn := smoothstep(TURNS, TURNS + 0.55, t)
	var hum := buzz(t, NAME, NAME + 1.15, 1.6)
	tune(_stall, {"clock": t, "nudge_by": [Vector2(-2, -11) * lifts, Vector2(2.6 * sin(t * 4.0) * eats + 5.0 * after, -11.0 * lifts), Vector2(9, 6) * turn + Vector2(1.2 * sin(t * 6.0), 0.0) * (1.0 - turn), Vector2(0, -3.0) * sin(t * 1.6), Vector2(0, -2.6) * sin(t * 1.8 + 1.0), hum, Vector2(-15, -7) * smoothstep(NAME + 0.18, NAME + 0.52, t)]})
	# 兩個人都先眨一下眼，抬起來才看著收音機。
	_aunt.visible = t > NAME + 0.62
	_aunt_shut.visible = (t > NAME + 0.50 and t < NAME + 0.62) or blink(t, 4.3) > 0.6
	_guest.visible = t > STOPS + 0.36
	_guest_shut.visible = (t > STOPS + 0.24 and t < STOPS + 0.36) or blink(t, 5.05) > 0.6
	var settle := Vector2(6.0, 7.0) * pow(smoothstep(NAME + 1.05, NAME + 0.45, t), 1.5)      # 頭先抬了一點才換圖，換好再慢慢停住
	_aunt.position = Vector2(256, 96) + settle
	_aunt_shut.position = Vector2(256, 96) + settle
	_aunt.offset = Vector2.ZERO
	_aunt_shut.offset = Vector2.ZERO
	_flame.scale = Vector2(lerpf(1.25, 0.72, turn) + 0.03 * sin(t * 27.0), lerpf(1.35, 0.55, turn) * (1.0 + 0.10 * sin(t * 23.0) + 0.06 * sin(t * 37.0)))
	_bulb.modulate.a = 0.05 * (1.0 + 0.05 * sin(t * 2.3))


func _paint_far_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 170, 0.10, Color(0.46, 0.60, 0.80, 0.30), 0)


## 鍋蓋邊、麵碗上面的熱氣：細細的幾縷往上捲，火轉小就少了。
func _paint_steam(canvas: Node2D, t: float) -> void:
	var much := lerpf(1.0, 0.4, smoothstep(TURNS + 0.3, TURNS + 1.6, t))
	for spot: Array in [[Vector2(648, 572), 230.0, 1.0], [Vector2(700, 566), 190.0, 0.7], [Vector2(790, 566), 250.0, 0.9], [Vector2(850, 574), 180.0, 0.6], [Vector2(1140, 612), 120.0, 0.5]]:
		var root: Vector2 = spot[0]
		var strength: float = spot[2] * (much if root.x < 1000.0 else 1.0)
		for i in 26:
			var u := (i + 0.5) / 26.0
			var sway := 30.0 * u * sin(u * 5.0 - t * 1.5 + root.x) + 11.0 * u * sin(u * 11.0 - t * 2.3 + root.x * 0.7) + 26.0 * u * u
			var thick := 0.55 + 0.45 * sin(u * 9.0 - t * 2.9 + root.x * 1.3)
			glow(canvas, root + Vector2(sway, -float(spot[1]) * u), lerpf(9.0, 30.0, u), Color(0.80, 0.76, 0.68, 0.05 * strength * thick * smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.35, u)))


func _paint_rain(canvas: Node2D, t: float) -> void:
	# 棚子的邊在滴水。
	for i in 3:                         # 只滴在兩個人的臉中間
		drip(canvas, t + 0.37 * i, Vector2([700.0, 775.0, 1112.0][i], 34.0), 1100.0, lerpf(0.8, 1.5, pick(i, 60)), 3.0, Color(0.70, 0.78, 0.88, 0.55), i)
