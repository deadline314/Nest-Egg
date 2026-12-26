extends FilmShot
## 棘和他母親，鏡 3：她的手慢慢伸過來，快碰到的時候停了一下，才隔著玻璃按在他背後的補丁上。
## 由遠到近：他的背、玻璃外面的雨、玻璃上的反光、她的手。座標都是原稿的（寬 1792）。

const WetGlass := preload("res://game/cutscene/film/wet_glass.gd")
const PAINTED := Vector2(1792, 1024)
const HAND := Vector2(0, 255)                   ## 手那張圖的左上角（上面和右邊留了透明邊，影子糊開才不會被切齊）
const WRIST := Vector2(420, 860)
const TIPS := [Vector2(944, 352), Vector2(980, 392), Vector2(830, 372), Vector2(930, 580)]   ## 中指、食指、無名指、拇指的指尖
const AWAY := Vector2(-460, 590)                ## 一開始整隻手還在畫面下緣外面
const HOVER := Vector2(-15, 12)                 ## 停在玻璃前面，還差這麼一點
const COMES := 2.3
const TOUCH := 3.0                              ## 開始按上去；thorn.py 對著這兩個時間
const RESTS := 3.45
const PANE := Rect2(-20, -20, 1840, 1070)

var _world: Node2D
var _back: Sprite2D
var _shade: Sprite2D                            ## 手的影子，落在他背上
var _ghost: Sprite2D                            ## 手在玻璃上的倒影，碰到就合在一起
var _hand: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_back = plate(_world, "thorn/patch")
	tune(_back, {"nudge_count": 1, "nudge_at": [Vector4(900, 560, 900, 700)]})
	_shade = plate(_world, "thorn/hand", HAND, WRIST)
	_shade.modulate = Color(0, 0, 0, 0.5)
	sketch(_world, _paint_water)
	glowing_sketch(_world, _paint_glass)
	_ghost = plate(_world, "thorn/hand", HAND, WRIST)
	_ghost.modulate.a = 0.13
	_hand = plate(_world, "thorn/hand", HAND, WRIST)
	for sprite: Sprite2D in [_shade, _ghost, _hand]:
		tune(sprite, {"nudge_count": 4, "nudge_at": TIPS.map(func(tip: Vector2) -> Vector4: return Vector4(tip.x - 30.0, tip.y - HAND.y + 20.0, 110.0, 80.0))})


## 手離按住的位置多遠。
static func reach(t: float) -> Vector2:
	return AWAY.lerp(HOVER, smoothstep(0.0, COMES, t)) * (1.0 - smoothstep(TOUCH, RESTS, t)) + stroke(t)


## 按住以後，順著補丁摸一小段。
static func stroke(t: float) -> Vector2:
	return Vector2(13.0, -4.0) * smoothstep(4.6, 6.4, t)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.05, 1.11, push) * FRAME.x / PAINTED.x
	_world.position = FRAME * 0.5 - Vector2(900, 530) * _world.scale
	var breath := Vector2(1.5, -4.0) * sin(t * 1.9)              # 他的呼吸
	tune(_back, {"nudge_by": [breath]})

	var at := reach(t) + Vector2(1.6 * sin(t * 1.3), 1.4 * sin(t * 1.7 + 1.0))
	var held := smoothstep(TOUCH, RESTS, t)
	var turn := -0.035 * smoothstep(COMES, 0.6, t)
	_hand.position = WRIST + at
	_ghost.position = WRIST + at + Vector2(34, -20) * (1.0 - held)
	_shade.position = WRIST + at + Vector2(64, 46).lerp(Vector2(20, 18), held)
	# 手指一根一根貼上去：先中指，再食指、無名指，最後拇指。
	var press: Array[Vector2] = []
	for i in TIPS.size():
		press.append(Vector2(-3.0, 4.0) * (1.0 - smoothstep(TOUCH + 0.10 * i, TOUCH + 0.35 + 0.10 * i, t)) + Vector2(1.0, -1.6) * sin(t * 1.1 + i * 0.7) * held)
	for sprite: Sprite2D in [_hand, _ghost, _shade]:
		sprite.rotation = turn
		tune(sprite, {"nudge_by": press})
	tune(_shade, {"soft": lerpf(34.0, 12.0, held)})
	tune(_ghost, {"soft": 6.0})


## 雨下在玻璃外面，手在裡面：水珠疊在他的背上，手擋在水珠前面。
func _paint_water(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 60, 0.55, Color(0.66, 0.78, 0.92, 0.13), 3)
	WetGlass.beads(canvas, PANE, 80, 7.0, Color(0.70, 0.82, 0.92, 0.40), 20)
	WetGlass.runs(canvas, t, PANE, 13, 8.5, Color(0.74, 0.85, 0.94, 0.55), 31)


## 屋裡的燈照在玻璃上的反光，還有手按住以後，指尖旁邊慢慢起的霧。
func _paint_glass(canvas: Node2D, t: float) -> void:
	for band: Array in [[Vector2(1250, -160), 0.050, 0.055], [Vector2(1420, -160), 0.016, 0.040]]:
		beam(canvas, band[0] + Vector2(8.0 * sin(t * 0.3), 0.0), 2.05, 1500.0, band[1], Color(1.0, 0.84, 0.60, band[2]))
	var mist := smoothstep(RESTS, RESTS + 2.6, t)
	for tip: Vector2 in TIPS:
		glow(canvas, tip + stroke(t) + Vector2(-8, 6), 62.0, Color(0.72, 0.82, 0.88, 0.085 * mist))
