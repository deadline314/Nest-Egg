extends FilmShot
## 棘和他母親，鏡 6：她說他擋到門了，他就繞到椅子後面坐下。兩個人背靠背，隔著一片玻璃。雨小了。

const WetGlass := preload("res://game/cutscene/film/wet_glass.gd")

var _world: Node2D
var _backs: Sprite2D


func _build() -> void:
	fade_in = false
	_world = Node2D.new()
	add_child(_world)
	_backs = plate(_world, "thorn/backs")
	tune(_backs, {"nudge_count": 6, "lit": Vector4(690, 420, 340, 520), "water": Vector2(945, 1060), "water_sway": 2.0,
		"nudge_at": [Vector4(552, 561, 58, 62), Vector4(505, 660, 60, 110), Vector4(1130, 330, 120, 110), Vector4(1185, 440, 110, 100), Vector4(1130, 640, 200, 190), Vector4(760, 560, 170, 170)]})
	sketch(_world, _paint_wet)


func _show(t: float) -> void:
	var out := smoothstep(-0.8, seconds + 0.4, t)
	_world.scale = Vector2.ONE * lerpf(1.34, 1.04, out)
	_world.position = Vector2(960, 540) - Vector2(880, 560).lerp(Vector2(960, 540), out) * _world.scale
	var stitch := fposmod(t, 1.7) / 1.7
	var pull := smoothstep(0.0, 0.45, stitch) * smoothstep(1.0, 0.62, stitch)
	var lean := smoothstep(2.2, 4.4, t)              # 他的頭慢慢往後靠到玻璃上
	var warm := 1.06 + 0.035 * sin(t * 1.3)
	tune(_backs, {"clock": t, "tint": Vector3.ONE * 1.08, "lit_color": Vector3(1.03, 1.0, 0.94) * warm,
		"nudge_by": [Vector2(-9, -13) * pull, Vector2(-6, -7) * pull, Vector2(-26, 5) * lean, Vector2(-13, -7) * lean, Vector2(0, -3.0) * sin(t * 1.4), Vector2(0, -2.0) * sin(t * 1.2 + 1.0)]})


func _paint_wet(canvas: Node2D, t: float) -> void:
	var less := lerpf(1.0, 0.30, smoothstep(0.5, 6.5, t))
	rain(canvas, t, 110, 0.10, Color(0.54, 0.66, 0.80, 0.30 * less), 60)
	rain(canvas, t, 34, 0.45, Color(0.62, 0.74, 0.86, 0.32 * less), 80)
	WetGlass.runs(canvas, t, Rect2(300, 60, 690, 760), 7, 5.0, Color(0.90, 0.88, 0.78, 0.45), 7)
	splashes(canvas, t, PackedVector2Array([Vector2(1010, 520), Vector2(1040, 470), Vector2(1075, 340), Vector2(1150, 322), Vector2(1220, 345)]), 24.0 * less + 4.0, Color(0.76, 0.86, 0.95, 0.60), 9.0, 150)
	rain_rings(canvas, t, Rect2(0, 950, 1920, 110), 26, Color(0.60, 0.72, 0.84, 0.32 * less), 90)
