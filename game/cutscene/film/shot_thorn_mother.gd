extends FilmShot
## 棘和他母親，鏡 2：隔著玻璃看她。她在補襪子，抬起頭，客氣地笑一下，請外面這個陌生人進來躲雨。玻璃上是他的倒影。

const WetGlass := preload("res://game/cutscene/film/wet_glass.gd")
const LOOKS_UP := 1.5
const SPEAKS := [[2.45, 3.0], [3.35, 4.45], [4.8, 6.0]]   ## 對著 thorn.json 的字幕

var _world: Node2D
var _mum: Sprite2D
var _mouth: Sprite2D
var _lids: Sprite2D
var _ghost: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	var warm := plate(_world, "thorn/warm", Vector2(-20, -20))
	warm.scale = Vector2.ONE * 2.05
	_mum = plate(_world, "thorn/mum", Vector2(260, 24))
	tune(_mum, {"nudge_count": 6, "nudge_at": [Vector4(500, 640, 300, 200), Vector4(872, 850, 120, 150), Vector4(486, 420, 34, 30), Vector4(571, 434, 26, 28), Vector4(540, 480, 90, 50), Vector4(700, 860, 120, 90)]})
	_mouth = plate(_world, "thorn/mum_talk", Vector2(700, 420))
	_lids = plate(_world, "thorn/mum_shut", Vector2(726, 304))
	for sprite: Sprite2D in [_mum, _mouth, _lids]:
		var origin := Vector2(260, 24) - sprite.offset
		tune(sprite, {"tint": Vector3(0.50, 0.42, 0.31), "lit": Vector4(540 + origin.x, 430 + origin.y, 760, 980), "lit_color": Vector3(1.10, 0.98, 0.80)})
	_ghost = plate(self, "thorn/son_ghost")
	_ghost.scale = Vector2.ONE * 2.1
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ghost.material = add
	glowing_sketch(self, _paint_sheen)
	sketch(self, _paint_water)


func _show(t: float) -> void:
	var up := smoothstep(LOOKS_UP - 0.1, LOOKS_UP + 0.55, t)
	var push := smoothstep(0.0, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.02, 1.07, push)
	_world.position = Vector2(960, 540) * (1.0 - _world.scale.x) + Vector2(2.0 * sin(t * 0.5), 2.0 * sin(t * 0.7))
	var says := 0.0
	for span: Array in SPEAKS:
		if t >= span[0] and t <= span[1]:
			says = absf(sin((t - span[0]) * 10.0 + 1.1 * sin(t * 3.9)))
	var smile := smoothstep(1.9, 2.4, t) * (1.0 - 0.6 * says)
	var chin := Vector2(-0.4, 2.6) * says
	# 頭低著的時候整顆頭往下一點，抬起來才到畫好的位置；補襪子的手先停一下，說完又繼續。
	var sews := 1.0 - 0.75 * smoothstep(LOOKS_UP - 0.3, LOOKS_UP + 0.2, t) * smoothstep(6.3, 5.6, t)
	var pull := (0.5 - 0.5 * cos(t * 2.6)) * sews
	tune(_mum, {"nudge_by": [Vector2(0, -2.2) * sin(t * 1.5), Vector2(15, -17) * pull, Vector2(-1.5, -4.0) * smile, Vector2(1.5, -3.5) * smile, chin, Vector2(2, -2) * pull]})
	_mouth.modulate.a = smoothstep(0.2, 0.55, says)
	_mouth.position = chin * 0.6
	_lids.modulate.a = maxf(1.0 - smoothstep(LOOKS_UP, LOOKS_UP + 0.18, t), blink(t, 3.1))
	_mum.position = Vector2(0, 5.0 * (1.0 - up))
	_mouth.position += _mum.position
	_lids.position = _mum.position
	_ghost.position = Vector2(1010 + 6.0 * sin(t * 0.8), 60.0 + 5.0 * sin(t * 2.0))
	_ghost.modulate = Color(0.46, 0.55, 0.70, 0.62 + 0.04 * sin(t * 1.3))


## 玻璃的反光：兩道斜斜的淡光。
func _paint_sheen(canvas: Node2D, _t: float) -> void:
	for band: Array in [[1500.0, 130.0, 0.014], [1690.0, 40.0, 0.020]]:
		var x: float = band[0]
		var w: float = band[1]
		var full := Color(0.55, 0.70, 0.86, band[2])
		var none := Color(full, 0.0)
		canvas.draw_polygon(PackedVector2Array([Vector2(x - w, 0), Vector2(x, 0), Vector2(x - 330, 1080), Vector2(x - w - 330, 1080)]), PackedColorArray([none, full, none, none]))
		canvas.draw_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + w, 0), Vector2(x + w - 330, 1080), Vector2(x - 330, 1080)]), PackedColorArray([full, none, none, none]))


func _paint_water(canvas: Node2D, t: float) -> void:
	for side: Rect2 in [Rect2(10, 60, 480, 960), Rect2(940, 60, 970, 960)]:      # 臉的前面不放水，不然像在流鼻水
		var room := roundi(side.size.x / 27.0)
		WetGlass.beads(canvas, side, room, 6.5, Color(0.84, 0.88, 0.90, 0.40), room)
		WetGlass.runs(canvas, t, side, room / 5, 8.0, Color(0.88, 0.91, 0.92, 0.55), room + 3)
