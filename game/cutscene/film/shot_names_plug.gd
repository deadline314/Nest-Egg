extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 1：凜把插頭推回插座。針對準孔、推到底，遠處桿子底下的燈亮了，鏡頭沿著電線往上。

const TOUCH := 1.15              ## 針碰到孔；names.py 對著這三個時間
const CLICK := 1.95
const POWER := 2.35
const TO_HOLES := 38.0           ## 手要往前多少，針才碰到孔
const DEEP := 76.0
const PINS := Rect2(884, 596, 36, 72)
const HOLES := 953.0
const LAMP := Vector2(988, 267)

var _roof: Sprite2D
var _lit: Sprite2D
var _arm: Sprite2D
var _pins: Sprite2D
var _rim: Sprite2D
var _halo: Sprite2D


func _build() -> void:
	fade_out = false
	_roof = plate(world, "names/roof")
	_lit = plate(world, "names/roof_lamp", Vector2(900, 200))
	_halo = lamp(world, LAMP, Vector2(210, 170), Color(1.0, 0.72, 0.34))
	sketch(world, _paint_far_rain)
	_pins = plate(world, "names/pins", PINS.position)
	_pins.region_enabled = true
	_arm = plate(world, "names/arm", Vector2(-120, -60))
	tune(_arm, {"nudge_count": 2, "nudge_at": [Vector4(300, 300, 420, 420), Vector4(560, 1000, 160, 260)]})
	_rim = plate(world, "names/rim", Vector2(940, 570))
	sketch(world, _paint_rain)


func _show(t: float) -> void:
	# 先對準（手有一點抖），針碰到孔停一下，再用力推到底。
	var near := smoothstep(0.15, TOUCH, t)
	var push := pow(clampf((t - (CLICK - 0.38)) / 0.38, 0.0, 1.0), 2.2)
	var hunt := (1.0 - push) * smoothstep(0.0, 0.3, t)
	var forward := lerpf(-34.0, TO_HOLES, near) + (DEEP - TO_HOLES) * push
	var age := t - CLICK
	var jolt := 0.0 if age < 0.0 else exp(-age * 13.0) * cos(age * 46.0)
	var hand := Vector2(forward + 3.0 * jolt, (2.2 * sin(t * 5.3) + 1.3 * sin(t * 8.9)) * hunt * (1.0 - near * 0.7) + 5.0 * (1.0 - near))
	_arm.position = hand
	_pins.position = PINS.position + hand
	var shown := clampf(HOLES - (PINS.position.x + forward), 0.0, PINS.size.x)      # 進到孔裡的那一段看不到
	_pins.visible = shown > 0.0
	_pins.region_rect = Rect2(0, 0, shown, PINS.size.y)
	_pins.offset = Vector2.ZERO
	_rim.position = Vector2(940, 570) + Vector2(4.0 * push * smoothstep(0.5, 0.0, maxf(age, 0.0)) + 2.0 * jolt, 0.0)
	_rim.offset = Vector2.ZERO
	tune(_arm, {"clock": t, "nudge_by": [Vector2(-0.35 * forward, -2.0 * sin(t * 1.7)), Vector2(-0.5 * forward, 0.0)]})
	var on := 0.0 if t < POWER else (0.7 if t < POWER + 0.06 else (0.1 if t < POWER + 0.15 else 1.0))
	_lit.modulate.a = on
	_halo.modulate.a = 0.10 * on * (1.0 + 0.04 * sin(t * 31.0))
	var up := smoothstep(2.75, seconds + 0.7, t)
	aim(Vector2(905, 590).lerp(Vector2(925, 250), up), lerpf(1.22, 1.72, up) + 0.03 * smoothstep(0.0, 2.6, t), Vector2(0.0, 3.0 * jolt))


func _paint_far_rain(canvas: Node2D, t: float) -> void:
	var on := smoothstep(POWER, POWER + 0.2, t)
	rain(canvas, t, 110, 0.05, Color(0.50, 0.60, 0.78, 0.26), 0, [[LAMP, 150.0, Color(0.95, 0.74, 0.42, on)]] if on > 0.0 else [])


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 46, 0.55, Color(0.60, 0.70, 0.84, 0.24), 20)
	var hand := _arm.position
	splashes(canvas, t, PackedVector2Array([Vector2(560, 495) + hand, Vector2(640, 450) + hand, Vector2(720, 470) + hand, Vector2(810, 520) + hand]), 12.0, Color(0.74, 0.84, 0.94, 0.5), 7.0, 140)
	splashes(canvas, t, PackedVector2Array([Vector2(1010, 560), Vector2(1080, 510), Vector2(1140, 480), Vector2(1210, 500)]), 11.0, Color(0.80, 0.88, 0.96, 0.6), 7.0, 170)
	drip(canvas, t, Vector2(1125, 768), 1080.0, 1.3, 2.6, Color(0.76, 0.84, 0.94, 0.65), 3)
	drip(canvas, t + 0.7, Vector2(640, 752) + hand, 1080.0, 1.7, 2.6, Color(0.72, 0.80, 0.92, 0.55), 5)
	burst(canvas, Vector2(955, 590), t - CLICK, 46.0, 9, Color(0.76, 0.85, 0.95, 0.6), 4)
