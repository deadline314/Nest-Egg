extends FilmShot
## 第一次死掉，鏡 7：旁邊的鐵盤上一杯還在冒煙的茶，杯子旁邊一角灰布。

const HerEyes := preload("res://game/cutscene/film/her_eyes.gd")
const TEA := Vector2(700, 408)

var _world: Node2D
var _tray: Sprite2D


func _build() -> void:
	fade_in = false
	_world = Node2D.new()
	add_child(_world)
	_tray = plate(_world, "wake/tray", Vector2.ZERO, Vector2(960, 560))
	tune(_tray, {"nudge_count": 1, "nudge_at": [Vector4(1500, 180, 260, 520)]})
	glowing_sketch(_world, _paint_steam)
	sketch(self, _paint_lids)


func _show(t: float) -> void:
	var push := smoothstep(-0.5, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.03, 1.10, push)
	_world.position = Vector2(960, 540) - Vector2(1000, 560) * _world.scale + Vector2(26.0 * smoothstep(0.7, 0.0, t) + 4.0 * sin(t * 0.8), 3.0 * sin(t * 1.0))
	tune(_tray, {"soft": 10.0 * smoothstep(0.75, 0.1, t), "tint": Vector3(0.80, 0.82, 0.80) * (1.0 - 0.012 * absf(sin(t * 40.0))), "nudge_by": [Vector2(5.0 * sin(t * 0.9), 0.0)]})


## 熱氣：兩股細細地往上捲，越高越散。
func _paint_steam(canvas: Node2D, t: float) -> void:
	for i in 26:
		var turn := t * 0.30 + i / 26.0
		var age := fposmod(turn, 1.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := TEA + Vector2(side * 46.0 * (1.0 - 0.5 * age) + 34.0 * sin(age * 6.5 + t * 0.9 + side) * age + 22.0 * age, -20.0 - 330.0 * age)
		glow(canvas, at, lerpf(20.0, 66.0, age), Color(0.96, 0.98, 1.0, 0.095 * sin(sqrt(age) * PI)))


func _paint_lids(canvas: Node2D, t: float) -> void:
	HerEyes.lids(canvas, smoothstep(0.0, 0.30, t))
