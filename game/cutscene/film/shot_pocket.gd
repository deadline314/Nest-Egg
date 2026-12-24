extends FilmShot
## 鏡 6 結尾：收據收進外套口袋。整張圖裡只有手和紙往下滑一小段。

var _picture: Sprite2D


func _build() -> void:
	seconds = 1.9
	fade_in = false
	_picture = plate(self, "s6_pocket")
	sketch(self, func(canvas: Node2D, t: float) -> void: rain(canvas, t, 90, 0.7, Color(0.66, 0.78, 0.92, 0.32), 40))


func _show(t: float) -> void:
	var push := smoothstep(0.15, 1.0, t)
	tune(_picture, {"nudge_count": 1, "nudge_at": [Vector4(1000, 420, 330, 330)], "nudge_by": [Vector2(-10.0, 60.0) * push]})
	var zoom := lerpf(1.06, 1.12, smoothstep(0.0, seconds, t))
	_picture.scale = Vector2.ONE * zoom
	_picture.position = FRAME * 0.5 * (1.0 - zoom)
