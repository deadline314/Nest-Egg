extends FilmShot
## 鏡 5-2：電話亭裡。他整個人癱著，下一秒猛地吸一口氣坐起來。

const GASP := 1.0
const SEAT := Vector2(528, 1200)

var _camera: Node2D
var _booth: Sprite2D
var _down: Sprite2D
var _up: Sprite2D
var _tube: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_booth = plate(_camera, "opening/s5_in")
	_tube = lamp(_camera, Vector2(960, 40), Vector2(1100, 620), Color(0.78, 0.92, 1.0))
	_down = plate(_camera, "opening/s5_down", Vector2.ZERO, SEAT)
	_up = plate(_camera, "opening/s5_up", Vector2.ZERO, SEAT)


func _show(t: float) -> void:
	var push := lerpf(1.0, 1.07, smoothstep(0.0, seconds, t))
	var jolt := 12.0 * exp(-maxf(t - GASP, 0.0) * 8.0) * sin(maxf(t - GASP, 0.0) * 50.0) if t > GASP else 0.0
	_camera.scale = Vector2.ONE * push
	_camera.position = (FRAME - FRAME * push) * Vector2(0.45, 0.6) + Vector2(0.0, jolt)
	var flicker := 1.0 - 0.10 * smoothstep(0.96, 1.0, sin(t * 7.3)) - 0.05 * sin(t * 41.0) * sin(t * 3.0)
	tune(_booth, {"clock": t, "tint": Vector3.ONE * flicker, "soft": 1.6})
	_tube.modulate.a = 0.035 * flicker
	# 坐起來：先往後一繃，再整個彈上來；之後胸口一直在喘，手在抖。
	var rise := smoothstep(GASP - 0.05, GASP + 0.05, t)
	var after := maxf(t - GASP, 0.0)
	var breath := sin(after * 5.2 - 0.6) * exp(-after * 0.16)
	for man: Sprite2D in [_down, _up]:
		man.position = Vector2(850.0, 1066.0)   # 地板在畫面下緣外，坐的地方剛好被黑邊蓋住
		man.scale = Vector2.ONE * 0.80
		tune(man, {"tint": Vector3(0.84, 0.93, 1.0) * flicker})
	_down.visible = rise < 1.0
	_down.modulate.a = 1.0
	_down.rotation = -0.03 * smoothstep(GASP - 0.25, GASP, t)
	_up.visible = rise > 0.0
	_up.modulate.a = rise
	_up.rotation = 0.10 * exp(-after * 9.0) * cos(after * 16.0) + 0.004 * sin(t * 37.0) * exp(-after * 0.4)
	_up.scale = Vector2(0.80 - 0.004 * breath, 0.80 + 0.010 * breath)
	tune(_up, {"nudge_count": 2, "nudge_at": [Vector4(430, 620, 210, 200), Vector4(410, 700, 120, 100)], "nudge_by": [Vector2(4.0 * breath, -9.0 * breath), Vector2(2.4 * sin(t * 43.0), 2.0 * sin(t * 51.0))]})
