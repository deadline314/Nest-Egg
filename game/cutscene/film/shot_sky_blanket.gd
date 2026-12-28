extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 1 前段：老K靠著櫃台睡著了。凜的手把毛毯往上拉好，停一下，放開。skylight.py 對著 PULLS。

const PULLS := 0.45
const LETS_GO := 1.6
const KNEE := Vector4(1330.0, 520.0, 330.0, 300.0)

var _sleep: Sprite2D
var _arm: Sprite2D
var _shade: Node2D


func _init() -> void:
	fade_out = false


func _build() -> void:
	_sleep = plate(world, "sky/sleep")
	tune(_sleep, {"nudge_count": 4, "nudge_at": [KNEE, Vector4(640, 480, 300, 210), Vector4(960, 700, 260, 160), Vector4(700, 230, 190, 190)]})
	_shade = sketch(world, func(canvas: Node2D, t: float) -> void:
		glow(canvas, Vector2(1370, 500) + _slide(t), 95.0, Color(0.02, 0.03, 0.03, 0.42 * (1.0 - _away(t)))))
	_arm = plate(world, "sky/sleep_arm", Vector2(1314, 29))
	glowing_sketch(world, func(canvas: Node2D, t: float) -> void:
		glow(canvas, Vector2(860, 10), 620.0 + 8.0 * sin(t * 2.1), Color(1.0, 0.70, 0.32, 0.10)))


## 拉毛毯：先在下面抓好，再往上拉到位。
static func _slide(t: float) -> Vector2:
	return Vector2(34.0, 22.0) * (1.0 - smoothstep(PULLS, PULLS + 0.62, t))


static func _away(t: float) -> float:
	return smoothstep(LETS_GO, LETS_GO + 0.85, t)


func _show(t: float) -> void:
	aim(Vector2(lerpf(900.0, 880.0, t / seconds), 470.0), lerpf(1.06, 1.09, t / seconds))
	var breath := 0.5 - 0.5 * cos(t * TAU / 3.4)
	var slide := _slide(t)
	var away := _away(t)
	_arm.position = slide + Vector2(560.0, -250.0) * away * away + Vector2(0.0, -34.0) * smoothstep(0.0, 0.25, away)
	var settle := 5.0 * exp(-maxf(t - LETS_GO - 0.12, 0.0) * 5.0) * smoothstep(LETS_GO, LETS_GO + 0.12, t)
	tune(_sleep, {"nudge_by": [slide + Vector2(0.0, settle), Vector2(1.5, -5.0) * breath, Vector2(0.5, -3.0) * breath, Vector2(0.6, 1.6) * breath]})
