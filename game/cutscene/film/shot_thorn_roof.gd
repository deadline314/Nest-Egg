extends FilmShot
## 棘和他母親，鏡 1：屋頂，天線的燈一盞盞熄掉。他跪在玻璃罩外面，手貼著玻璃；她坐在裡面，手上一直有事做。

const MAST := [Vector2(170, 150), Vector2(120, 246), Vector2(116, 397)]
const OUT := [1.5, 2.7, 3.9]                    ## 三盞燈各在哪一秒熄；thorn.py 對著這三個時間
const FLASHES := [[0.7, 0.20], [5.1, 0.07]]     ## 遠處的閃電，一次比一次遠
const DOME := Vector2(1318, 560)
const FOCUS := Vector2(1720, 640)               ## 繞著這一點推近，圖的邊才不會跑進畫面

var _world: Node2D
var _roof: Sprite2D


func _build() -> void:
	_world = Node2D.new()
	add_child(_world)
	_roof = plate(_world, "thorn/wide")
	tune(_roof, {"nudge_count": 3, "nudge_at": [Vector4(900, 540, 210, 130), Vector4(1225, 645, 32, 26), Vector4(1100, 480, 90, 80)],
		"water": Vector2(880, 1010), "water_sway": 2.2, "lit": Vector4(1300, 560, 250, 420)})
	glowing_sketch(_world, _paint_light)
	sketch(_world, _paint_wet)
	sketch(self, func(canvas: Node2D, t: float) -> void: near_drops(canvas, t, 4, Color(0.62, 0.72, 0.82, 0.22)))


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds + 1.5, t)
	_world.scale = Vector2.ONE * lerpf(1.03, 1.24, push)
	_world.position = FOCUS * (1.0 - _world.scale.x) + Vector2(2.0 * sin(t * 0.6), 1.5 * sin(t * 0.8))
	var breath := sin(t * 2.3)                   # 打完了還在喘
	var warm := 1.05 + 0.03 * sin(t * 1.4) + 0.02 * sin(t * 3.7)
	tune(_roof, {"clock": t, "tint": Vector3.ONE * (1.06 + _flash(t)), "lit_color": Vector3(1.08, 1.06, 1.0) * warm,
		"nudge_by": [Vector2(-1.5, -5.0) * breath, Vector2(3.0 * sin(t * 2.1), -3.0 * absf(sin(t * 2.1))), Vector2(1.0, -2.0) * breath]})


static func _flash(t: float) -> float:
	var on := 0.0
	for row: Array in FLASHES:
		var age: float = t - row[0]
		if age > 0.0:
			on += row[1] * (exp(-age * 9.0) + 0.7 * exp(-absf(age - 0.16) * 26.0))
	return on * 4.0


func _paint_light(canvas: Node2D, t: float) -> void:
	for i in MAST.size():
		var age: float = t - OUT[i]
		var on := 1.0 if age < 0.0 else (0.7 if age > 0.12 and age < 0.19 else exp(-age * 7.0) * 0.4)
		glow(canvas, MAST[i], 46.0, Color(0.95, 0.30, 0.16, 0.20 * on))
		canvas.draw_circle(MAST[i], 3.4, Color(1.0, 0.55, 0.36, on), true, -1.0, true)
	glow(canvas, Vector2(700, 250), 900.0, Color(0.45, 0.58, 0.80, 0.10 * _flash(t)))


## 雨、罩子上濺開的水、地上的波紋。
func _paint_wet(canvas: Node2D, t: float) -> void:
	var warm := [[Vector2(1290, 470), 330.0, Color(0.95, 0.80, 0.52)]]
	rain(canvas, t, 150, 0.12, Color(0.52, 0.64, 0.78, 0.30), 0, warm)
	rain(canvas, t, 60, 0.55, Color(0.62, 0.72, 0.84, 0.34), 20, warm)
	var top := PackedVector2Array()
	for k in 15:
		top.append(DOME + Vector2(0, -80) + Vector2.from_angle(PI + 0.25 + (PI - 0.5) * k / 14.0) * Vector2(190, 196))
	splashes(canvas, t, top, 60.0, Color(0.80, 0.88, 0.96, 0.70), 11.0)
	splashes(canvas, t, PackedVector2Array([Vector2(850, 610), Vector2(930, 520), Vector2(1010, 478), Vector2(1035, 436), Vector2(1085, 434)]), 34.0, Color(0.74, 0.84, 0.94, 0.65), 9.0, 140)
	rain_rings(canvas, t, Rect2(0, 900, 1920, 150), 44, Color(0.60, 0.72, 0.84, 0.32))
