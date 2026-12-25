extends FilmShot
## 鏡 5-1：什麼聲音都沒有。黑暗的街邊，電話亭的燈閃兩下，亮了。

const LAMP := Vector2(950, 218)
const ON := [[0.0, 0.0], [1.05, 0.0], [1.07, 0.85], [1.13, 0.05], [1.42, 0.05], [1.44, 1.0], [1.52, 0.25], [1.60, 1.0]]   ## [秒, 多亮]

var _camera: Node2D
var _street: Sprite2D
var _man: Sprite2D
var _glow: Sprite2D
var _wet: Sprite2D


func _build() -> void:
	fade_out = false
	_camera = Node2D.new()
	add_child(_camera)
	_street = plate(_camera, "opening/s5_street")
	tune(_street, {"water": Vector2(952, 1040)})
	_man = plate(_camera, "opening/s5_down", Vector2.ZERO, Vector2(528, 1200))
	_man.position = Vector2(950, 846)
	_man.scale = Vector2.ONE * 0.24
	_glow = lamp(_camera, LAMP + Vector2(0, 300), Vector2(420, 560), Color(0.74, 0.90, 1.0))
	_wet = lamp(_camera, Vector2(950, 1005), Vector2(330, 70), Color(0.70, 0.88, 1.0))
	sketch(_camera, func(canvas: Node2D, t: float) -> void:
		rain_rings(canvas, t, Rect2(0, 958, 1920, 120), 40, Color(0.55, 0.70, 0.86, 0.45))
		rain(canvas, t, 230, 0.1, Color(0.55, 0.68, 0.82, 0.26), 0, [[LAMP + Vector2(0, 180), 380.0 * light_at(t) + 1.0, Color(0.80, 0.93, 1.0)]])
		rain(canvas, t, 80, 0.8, Color(0.68, 0.80, 0.94, 0.28), 20)
		near_drops(canvas, t, 4, Color(0.72, 0.82, 0.94, 0.14)))


static func light_at(t: float) -> float:
	for i in ON.size() - 1:
		if t <= ON[i + 1][0]:
			return lerpf(ON[i][1], ON[i + 1][1], (t - ON[i][0]) / (ON[i + 1][0] - ON[i][0]))
	return 1.0


func _show(t: float) -> void:
	var on := light_at(t)
	var zoom := lerpf(1.04, 1.16, smoothstep(0.0, seconds, t))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - Vector2(960, 600) * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	tune(_street, {"clock": t, "tint": Vector3.ONE * lerpf(0.55, 1.0, on)})
	tune(_man, {"tint": Vector3(0.62, 0.74, 0.86) * lerpf(0.06, 0.8, on)})
	_glow.modulate.a = 0.10 * on
	_wet.modulate.a = 0.09 * on
