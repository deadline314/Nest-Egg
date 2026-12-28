extends "res://game/cutscene/film/sky_wall.gd"
## 天光，鏡 6 上半：光沿著同一條縫往下掉，鏡頭追著它。經過每扇窗，窗框亮一下；窗裡的人停在剛才最後的樣子。

const PASSES := {"w4": 0.35, "w3": 1.0, "w2": 1.65, "w1": 2.3}       ## 光到每扇窗的時間；skylight.py 對著同一張表
const PATH := [[0.0, 860.0, 60.0], [0.35, 760.0, 500.0], [1.0, 1300.0, 1190.0], [1.65, 720.0, 1990.0], [2.3, 1300.0, 2860.0], [3.2, 1000.0, 3300.0]]
const SHINE := Color(1.0, 0.92, 0.74)
const GAP := 985.0           ## 兩排房子中間那條縫
const ON_WALL := Vector3(2.3, 2.0, 1.6)      ## 光柱旁邊的牆被照亮幾倍：用乘的，牆上的線條才留得住

var _light: Node2D


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	super()
	for file: String in ["w4_on", "w3_fist"]:
		cels[file].visible = true
	night = plate(world, "sky/w1_night", NIGHT_AT)
	_light = glowing_sketch(world, _paint_light)


func _show(t: float) -> void:
	var i := 0
	while i < PATH.size() - 2 and t >= PATH[i + 1][0]:
		i += 1
	var u := clampf((t - PATH[i][0]) / (PATH[i + 1][0] - PATH[i][0]), 0.0, 1.0)
	look(Vector2(lerpf(PATH[i][1], PATH[i + 1][1], smoothstep(0.0, 1.0, u)), lerpf(PATH[i][2], PATH[i + 1][2], u)), 1.32, Vector2(2.0 * sin(t * 9.0), 0.0))
	drift(t)
	var beam := Vector4(GAP + 0.02 * maxf(centre.y - 2200.0, 0.0), centre.y - 120.0, 330.0, 560.0)
	for wall in walls:
		tune(wall, {"lit": beam - Vector4(wall.offset.x, wall.offset.y, 0, 0), "lit_color": ON_WALL})
	for pane: Sprite2D in panes.values():        # 窗的圖蓋在牆上，要吃同一道光，不然看得到圖的邊
		tune(pane, {"lit": (beam - Vector4(pane.position.x, pane.position.y, 0, 0)) / pane.scale.x, "lit_color": ON_WALL})
	var home := shine(t, PASSES["w1"])           # 關了燈的那扇窗：平常跟著牆，光到的時候整扇亮一下
	tune(night, {"lit": (beam - Vector4(NIGHT_AT.x, NIGHT_AT.y, 0, 0)).lerp(Vector4(490, 330, 420, 380), home), "lit_color": ON_WALL.lerp(Vector3(4.4, 3.5, 2.3), home)})


static func shine(t: float, at: float) -> float:
	return smoothstep(at - 0.14, at + 0.04, t) * smoothstep(at + 0.75, at + 0.12, t)


## 一道光：上面一直接到頂，前端是軟的；邊上淡掉，中間最亮。
func _paint_light(canvas: Node2D, t: float) -> void:
	var front := centre.y + 330.0
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	const ACROSS := 13                 # 越往邊上越淡，暗牆上看不到光的邊
	var rows := [[centre.y - 700.0, 1.0], [front - 420.0, 1.0], [front - 150.0, 0.55], [front, 0.0]]
	for row: Array in rows:
		for k in ACROSS:
			var side := 2.0 * k / (ACROSS - 1) - 1.0
			points.append(Vector2(GAP + side * (92.0 + 0.02 * float(row[0])) + 0.02 * maxf(float(row[0]) - 2200.0, 0.0), row[0]))
			colors.append(Color(SHINE, 0.13 * pow(0.5 + 0.5 * cos(PI * side), 1.8) * float(row[1]) * (0.93 + 0.07 * sin(t * 7.0 + side))))
	for r in rows.size() - 1:
		for k in ACROSS - 1:
			var at := r * ACROSS + k
			order.append_array([at, at + 1, at + ACROSS + 1, at, at + ACROSS + 1, at + ACROSS])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), order, points, colors)
	for id: String in panes:
		var lit := shine(t, PASSES[id])
		if lit > 0.0:
			var row: Array = PANES[id]
			glow(canvas, Vector2(row[0] + row[2] * 0.52, row[1] + row[2] * 0.29), row[2] * 0.62, Color(SHINE, 0.09 * lit))
