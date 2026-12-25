extends FilmShot
## 鏡 6 結尾：收據收進外套口袋。手和紙往下推一段，口袋前緣是另外一層，蓋在紙前面不動。

var _picture: Node2D
var _jacket: Sprite2D


func _build() -> void:
	fade_in = false
	_picture = Node2D.new()
	add_child(_picture)
	_jacket = plate(_picture, "opening/s6_pocket")
	plate(_picture, "opening/s6_pocket_lip")
	sketch(self, func(canvas: Node2D, t: float) -> void: rain(canvas, t, 90, 0.7, Color(0.66, 0.78, 0.92, 0.32), 40))


func _show(t: float) -> void:
	var push := smoothstep(0.15, 1.0, t)
	tune(_jacket, {"nudge_count": 1, "nudge_at": [Vector4(1480, 430, 620, 560)], "nudge_by": [Vector2(-34.0, 118.0) * push]})
	var zoom := lerpf(1.06, 1.12, smoothstep(0.0, seconds, t))
	_picture.scale = Vector2.ONE * zoom
	_picture.position = FRAME * 0.5 * (1.0 - zoom)
