extends FilmShot
## 上屋頂，鏡 5：後面的門響了。他沒有轉頭，只有眼睛往後看。

const SOUND := 0.75                 ## 門響；roof.py 對著這個時間

var _world: Node2D
var _face: Sprite2D
var _middle: Sprite2D
var _back: Sprite2D
var _lid: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_face = plate(_world, "roof/look")
	tune(_face, {"nudge_count": 6, "nudge_at": [Vector4(1690, 600, 76, 76), Vector4(1745, 620, 76, 64), Vector4(1840, 700, 200, 170), Vector4(300, 850, 420, 200), Vector4(1010, 320, 110, 40), Vector4(1070, 590, 50, 40)]})
	_middle = plate(_world, "roof/look_mid", Vector2(870, 325))
	_back = plate(_world, "roof/look_back", Vector2(870, 325))
	_lid = plate(_world, "roof/look_shut", Vector2(870, 325))
	sketch(_world, _paint_water)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds + 0.5, t)
	_world.scale = Vector2.ONE * lerpf(1.02, 1.08, push)
	_world.position = Vector2(930, 420) * (1.0 - _world.scale.x) + Vector2(1.5 * sin(t * 0.8), 1.2 * sin(t * 1.0))
	# 先停住、眨一下眼，眼珠才往後轉；頭不動。
	var back := smoothstep(SOUND + 0.42, SOUND + 0.60, t)
	_middle.visible = back > 0.3 and back < 0.8
	_back.visible = back >= 0.8
	_back.position = Vector2(0.8 * sin(t * 9.0), 0.0) * smoothstep(SOUND + 0.9, SOUND + 1.0, t)
	_lid.visible = blink(t, SOUND + 0.16) > 0.5
	var stitch := fposmod(t, 1.5) / 1.5
	var pull := smoothstep(0.0, 0.45, stitch) * smoothstep(1.0, 0.62, stitch)
	var hold := smoothstep(SOUND, SOUND + 0.12, t) * smoothstep(SOUND + 1.6, SOUND + 0.9, t)          # 聽到聲音那一下，呼吸停住
	tune(_face, {"clock": t, "nudge_by": [Vector2(-12, -23) * pull, Vector2(8, 9) * pull, Vector2(0, -2.5) * sin(t * 1.4), Vector2(0, -5.0) * sin(t * 1.9) * (1.0 - hold), Vector2(1.5, 3.5) * back, Vector2(1.5, -1.0) * sin(t * 1.9) * (1.0 - hold)]})


## 臉上的水慢慢往下流，下巴滴一滴；外面的雨在他和罩子中間。
func _paint_water(canvas: Node2D, t: float) -> void:
	for path: Array in [[Vector2(1098, 250), Vector2(1108, 330), 0.2, 2.6], [Vector2(612, 640), Vector2(606, 850), 0.0, 3.4], [Vector2(792, 610), Vector2(784, 730), 1.1, 3.0], [Vector2(1062, 850), Vector2(1052, 950), 0.6, 2.4]]:
		var u := fposmod((t + path[2]) / path[3], 1.0)
		var slide := (floorf(u * 4.0) + pow(fposmod(u * 4.0, 1.0), 2.4)) / 4.0
		var at: Vector2 = (path[0] as Vector2).lerp(path[1], slide)
		var fade := smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.9, u)
		canvas.draw_line(at - Vector2(0.0, 26.0 * minf(slide * 3.0, 1.0)), at, Color(0.80, 0.86, 0.92, 0.16 * fade), 2.0, true)
		canvas.draw_circle(at, 3.4, Color(0.86, 0.90, 0.94, 0.42 * fade), true, -1.0, true)
	drip(canvas, t, Vector2(1052, 962), 1400.0, 1.1, 3.6, Color(0.80, 0.86, 0.92, 0.6), 4)
	canvas.draw_set_transform(Vector2(1175, 0), 0.0, Vector2(0.09, 1.0))
	rain(canvas, t, 34, 0.35, Color(0.60, 0.70, 0.82, 0.55), 40)
	canvas.draw_set_transform(Vector2.ZERO)
