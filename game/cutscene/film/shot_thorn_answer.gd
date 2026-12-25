extends FilmShot
## 棘和他母親，鏡 4：他的臉貼近玻璃。雨水從額頭流下來。他先閉了一下眼睛，過很久才回答。

const SPEAKS := [[2.75, 3.05], [3.3, 4.25]]     ## 對著 thorn.json 的字幕
## 水在他臉上走的路：額頭、太陽穴、臉頰。不走眼睛下面。
const PATHS := [
	[Vector2(1306, 500), Vector2(1310, 600), Vector2(1307, 700), Vector2(1306, 850)],
	[Vector2(1362, 545), Vector2(1370, 600), Vector2(1360, 660), Vector2(1357, 790)],
	[Vector2(1272, 330), Vector2(1280, 395), Vector2(1268, 470), Vector2(1262, 640)],
	[Vector2(1484, 300), Vector2(1487, 360), Vector2(1488, 410), Vector2(1474, 462)],
]

const FOCUS := Vector2(1560, 580)               ## 繞著這一點推近

var _world: Node2D
var _son: Sprite2D
var _mouth: Sprite2D
var _lids: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_son = plate(_world, "thorn/son")
	tune(_son, {"nudge_count": 3, "nudge_at": [Vector4(1100, 960, 620, 180), Vector4(1450, 840, 130, 60), Vector4(1450, 455, 170, 50)]})
	_mouth = plate(_world, "thorn/son_talk", Vector2(1330, 752))
	_lids = plate(_world, "thorn/son_shut", Vector2(1350, 482))
	sketch(_world, _paint_water)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.02, 1.08, push)
	_world.position = FOCUS * (1.0 - _world.scale.x) + Vector2(0, 1.5 * sin(t * 1.6))
	var says := 0.0
	for span: Array in SPEAKS:
		if t >= span[0] and t <= span[1]:
			says = 0.25 + 0.75 * absf(sin((t - span[0]) * 9.0 + sin(t * 3.0)))
	var chin := Vector2(0, 2.4) * says
	var tight := smoothstep(0.7, 1.1, t) * smoothstep(2.4, 1.9, t)
	tune(_son, {"nudge_by": [Vector2(0, -5.0) * sin(t * 1.6), chin, Vector2(0, 3.0) * tight]})
	_mouth.modulate.a = smoothstep(0.15, 0.5, says)
	_mouth.position = chin * 0.5
	_lids.modulate.a = maxf(smoothstep(0.75, 0.95, t) * smoothstep(1.95, 1.72, t), blink(t, 4.45))


func _paint_water(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 46, 0.18, Color(0.56, 0.68, 0.82, 0.26), 9)
	for i in PATHS.size():
		var path: Array = PATHS[i]
		var turn := t / (2.6 + 0.7 * i) + 0.31 * i
		var u := pow(fposmod(turn, 1.0), 1.5)
		var fade := smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.9, u)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for k in 9:
			points.append(_on(path, maxf(u - 0.022 * k, 0.0)))
			colors.append(Color(1.0, 0.86, 0.58, 0.34 * fade * (1.0 - k / 8.0)))
		canvas.draw_polyline_colors(points, colors, 3.0, true)
		canvas.draw_circle(points[0], 4.4, Color(0.98, 0.80, 0.48, 0.45 * fade), true, -1.0, true)
		canvas.draw_circle(points[0] + Vector2(-1.2, 1.4), 1.6, Color(1.0, 0.96, 0.84, 0.95 * fade), true, -1.0, true)
	drip(canvas, t, Vector2(1614, 702), 1400.0, 1.9, 3.4, Color(1.0, 0.86, 0.58, 0.8))      # 鼻尖


static func _on(path: Array, u: float) -> Vector2:
	var at := clampf(u, 0.0, 1.0) * (path.size() - 1)
	var i := mini(int(at), path.size() - 2)
	return path[i].cubic_interpolate(path[i + 1], path[maxi(i - 1, 0)], path[mini(i + 2, path.size() - 1)], at - i)
