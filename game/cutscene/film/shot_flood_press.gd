extends "res://game/cutscene/film/shot_flood_screen.gd"
## 洪水那一夜，鏡 6：按下去。手不抖了。

const PRESS := 0.95


func _build() -> void:
	super()
	fade_in = false


func _show(t: float) -> void:
	_frame(lerpf(1.62, 1.74, smoothstep(0.0, seconds, t)), Vector2(885, 452))
	var lift := smoothstep(PRESS - 0.42, PRESS - 0.16, t) * smoothstep(PRESS, PRESS - 0.10, t)   # 按之前先抬起來一點
	var push := smoothstep(PRESS - 0.09, PRESS, t)
	_put_hand(t, Vector2(0.0, -24.0 * lift + 46.0 * push), 1.0 - smoothstep(PRESS - 0.5, PRESS - 0.2, t))
	tune(_rest, {"nudge_by": [_key_down()]})
	var shock := exp(-maxf(t - PRESS, 0.0) * 3.2) * float(t >= PRESS)
	_glow(t, 1.0 + 1.6 * shock, 1.25 if t >= PRESS else 0.55 + 0.45 * sin(t * 4.2 + 0.5))


func _key_down() -> Vector2:
	return Vector2(0.0, 7.0 * smoothstep(PRESS - 0.05, PRESS + 0.02, time))


func _paint_panel(canvas: Node2D, t: float) -> void:
	_paint_plain(canvas, 1.0)
	canvas.draw_set_transform_matrix(panel_place())
	if t < PRESS + 0.12:
		for row in TEXT.size():
			canvas.draw_string(_font, Vector2(28, 74 + 66 * row), TEXT[row], HORIZONTAL_ALIGNMENT_LEFT, -1, 37, Color(TEAL, 0.9))
	else:
		canvas.draw_string(_font, Vector2(28, 116), "復原中", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, TEAL)
		canvas.draw_rect(Rect2(28, 158, 184, 16), Color(TEAL, 0.25))
		canvas.draw_rect(Rect2(28, 158, 184.0 * smoothstep(PRESS + 0.2, seconds + 1.5, t), 16), TEAL)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


func _paint_drops(canvas: Node2D, t: float) -> void:
	splat(canvas, t + 4.0, Vector2(1085, 452))
	splat(canvas, t + 2.0, Vector2(1190, 505))
	splat(canvas, t + 1.0, Vector2(1040, 480))
