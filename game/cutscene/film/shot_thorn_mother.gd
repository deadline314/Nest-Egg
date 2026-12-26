extends FilmShot
## 棘和他母親，鏡 2：從他跪著的高度，隔著玻璃看她；左邊糊掉的是他的頭和肩膀。
## 她在補襪子，抬起頭看著他，請外面這個陌生人進來躲雨。

const WetGlass := preload("res://game/cutscene/film/wet_glass.gd")
const MUM := Vector2(560, 24)                   ## 那幾張圖的左上角
const LOOKS_UP := 1.5
const SPEAKS := [[2.45, 3.0], [3.35, 4.45], [4.8, 6.0]]   ## 對著 thorn.json 的字幕

var _world: Node2D
var _mum: Sprite2D
var _mouth: Sprite2D
var _lids: Sprite2D
var _son: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	var warm := plate(_world, "thorn/warm", Vector2(-20, -20))
	warm.scale = Vector2.ONE * 2.05
	_mum = plate(_world, "thorn/mum", MUM)
	tune(_mum, {"nudge_count": 3, "nudge_at": [Vector4(600, 660, 320, 210), Vector4(196, 850, 130, 150), Vector4(365, 860, 120, 90)]})
	_mouth = plate(_world, "thorn/mum_talk", MUM + Vector2(500, 402))
	_lids = plate(_world, "thorn/mum_shut", MUM + Vector2(440, 264))
	for sprite: Sprite2D in [_mum, _mouth, _lids]:
		var origin := MUM - sprite.offset
		tune(sprite, {"tint": Vector3(0.50, 0.42, 0.31), "lit": Vector4(540 + origin.x, 350 + origin.y, 760, 980), "lit_color": Vector3(1.02, 0.90, 0.72)})
	glowing_sketch(self, _paint_sheen)
	sketch(self, _paint_water)
	_son = plate(self, "thorn/son_near")
	_son.scale = Vector2.ONE * 1.75
	tune(_son, {"soft": 10.0, "tint": Vector3(0.42, 0.48, 0.62)})


func _show(t: float) -> void:
	var up := smoothstep(LOOKS_UP - 0.1, LOOKS_UP + 0.55, t)
	var push := smoothstep(0.0, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.02, 1.07, push)
	_world.position = Vector2(960, 540) * (1.0 - _world.scale.x) + Vector2(2.0 * sin(t * 0.5), 2.0 * sin(t * 0.7))
	var says := 0.0
	for span: Array in SPEAKS:
		if t >= span[0] and t <= span[1]:
			says = absf(sin((t - span[0]) * 10.0 + 1.1 * sin(t * 3.9)))
	# 頭低著的時候整個人往下一點，抬起來才到畫好的位置；補襪子的手先停一下，說完又繼續。
	var sews := 1.0 - 0.75 * smoothstep(LOOKS_UP - 0.3, LOOKS_UP + 0.2, t) * smoothstep(6.3, 5.6, t)
	var pull := (0.5 - 0.5 * cos(t * 2.6)) * sews
	tune(_mum, {"nudge_by": [Vector2(0, -2.2) * sin(t * 1.5), Vector2(-11, -13) * pull, Vector2(-2, -2) * pull]})
	_mouth.visible = says > 0.45
	_lids.visible = t < LOOKS_UP or blink(t, 3.1) > 0.9 or blink(t, 6.2) > 0.9
	for sprite: Sprite2D in [_mum, _mouth, _lids]:
		sprite.position = Vector2(0, 5.0 * (1.0 - up))
	_son.position = Vector2(-560.0 - 26.0 * push + 3.0 * sin(t * 0.8), 420.0 + 4.0 * sin(t * 1.9))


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
	for side: Rect2 in [Rect2(10, 60, 920, 960), Rect2(1390, 60, 520, 960)]:      # 臉的前面不放水，不然像在流鼻水
		var room := roundi(side.size.x / 27.0)
		WetGlass.beads(canvas, side, room, 6.5, Color(0.84, 0.88, 0.90, 0.40), room)
		WetGlass.runs(canvas, t, side, room / 5, 8.0, Color(0.88, 0.91, 0.92, 0.55), room + 3)
