extends FilmShot
## 第一次死掉，鏡 5：診所的天花板從糊到清楚。她眨兩次眼，手術燈亮起來，一隻飛蟲繞著燈轉。

const HerEyes := preload("res://game/cutscene/film/her_eyes.gd")
const PANES := [Vector2(923, 529), Vector2(1020, 589), Vector2(979, 687), Vector2(859, 680), Vector2(827, 589)]
const BULB := Vector2(923, 612)
const SWITCH := 3.35                            ## 燈亮的時間；wake.py 對著它

var _world: Node2D
var _roof: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_roof = plate(_world, "wake/ceiling", Vector2.ZERO, Vector2(960, 560))
	tune(_roof, {"nudge_count": 2, "nudge_at": [Vector4(150, 700, 130, 420), Vector4(1130, 440, 1, 1)], "lit": Vector4(BULB.x, BULB.y, 900, 620)})
	glowing_sketch(_world, _paint_lamp)
	sketch(_world, _paint_fly)
	sketch(self, _paint_lids)


func _show(t: float) -> void:
	var turn := smoothstep(5.45, 6.0, t)
	_world.scale = Vector2.ONE * (1.09 - 0.02 * smoothstep(0.0, 5.0, t))
	_world.rotation = 0.012 * sin(t * 0.55 + 0.4) - 0.02 * turn
	_world.position = Vector2(960, 540) - Vector2(960, 540) * _world.scale + Vector2(8.0 * sin(t * 0.7) - 70.0 * turn, 6.0 * sin(t * 0.9))
	var tube := 1.0 - 0.16 * _dip(t, 1.75) - 0.10 * _dip(t, 4.6) - 0.012 * absf(sin(t * 40.0))      # 旁邊的日光燈管偶爾跳一下
	var on := lamp_on(t)
	tune(_roof, {"soft": 20.0 * smoothstep(3.1, 0.6, t) + 9.0 * turn, "tint": Vector3(1.10, 1.14, 1.10) * tube,
		"lit_color": (Vector3(1.10, 1.14, 1.10) + Vector3(0.52, 0.46, 0.32) * on) * tube, "nudge_by": [Vector2(12.0 * sin(t * 1.1), 0.0), Vector2.ZERO]})


static func _dip(t: float, at: float) -> float:
	return smoothstep(at, at + 0.03, t) * smoothstep(at + 0.12, at + 0.07, t) + smoothstep(at + 0.17, at + 0.19, t) * smoothstep(at + 0.28, at + 0.24, t)


## 手術燈：先跳兩下才穩住。
static func lamp_on(t: float) -> float:
	var on := 0.5 * smoothstep(SWITCH, SWITCH + 0.03, t) * smoothstep(SWITCH + 0.13, SWITCH + 0.08, t) + 0.7 * smoothstep(SWITCH + 0.22, SWITCH + 0.25, t) * smoothstep(SWITCH + 0.36, SWITCH + 0.30, t)
	return on + smoothstep(SWITCH + 0.44, SWITCH + 0.9, t)


func _paint_lamp(canvas: Node2D, t: float) -> void:
	var on := lamp_on(t)
	if on <= 0.0:
		return
	for i in PANES.size():
		var each := on * (0.92 + 0.08 * pick(i, 4))
		glow(canvas, PANES[i], 46.0, Color(1.0, 0.94, 0.78, 0.62 * each))
		canvas.draw_circle(PANES[i] + Vector2(2, -6), 15.0, Color(1.0, 0.97, 0.88, 0.40 * each), true, -1.0, true)
	glow(canvas, BULB, 330.0, Color(1.0, 0.92, 0.74, 0.060 * on))


func _paint_fly(canvas: Node2D, t: float) -> void:
	if t < 2.3:
		return
	var at := fly_at(t)
	var way := (fly_at(t + 0.02) - at).angle()
	var near := 0.5 + 0.5 * sin(t * 2.7)
	canvas.draw_circle(at + Vector2(16, 22) * (0.5 + near), 5.0, Color(0, 0, 0, 0.13), true, -1.0, true)      # 影子落在天花板上
	canvas.draw_set_transform(at, way, Vector2.ONE * (0.85 + 0.5 * near))
	for side: float in [-1.0, 1.0]:
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(1, 0), Vector2(-5, 9.0 * side), Vector2(-9, 6.0 * side), Vector2(-4, 0)]), Color(0.75, 0.80, 0.82, 0.28 + 0.14 * sin(t * 90.0)))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(6, 0), Vector2(3, 2.8), Vector2(-5, 2.2), Vector2(-7, 0), Vector2(-5, -2.2), Vector2(3, -2.8)]), Color(0.05, 0.05, 0.06, 0.95))
	canvas.draw_set_transform(Vector2.ZERO)


## 飛蟲繞著燈，偶爾急轉。
static func fly_at(t: float) -> Vector2:
	var turn := t * 2.3 + 0.9 * sin(t * 1.7)
	return BULB + Vector2(cos(turn) * (205.0 + 50.0 * sin(t * 2.9)), sin(turn) * (150.0 + 38.0 * sin(t * 3.7 + 1.0))) + Vector2(9.0 * sin(t * 13.0), 8.0 * sin(t * 16.0))


func _paint_lids(canvas: Node2D, t: float) -> void:
	var open := 0.50 * smoothstep(0.3, 0.85, t) * smoothstep(1.45, 1.15, t) + 0.86 * smoothstep(1.55, 2.1, t)
	open = (open + 0.14 * smoothstep(2.9, 3.6, t)) * (1.0 - blink(t, 2.55)) * smoothstep(6.0, 5.78, t)
	HerEyes.lids(canvas, open)
