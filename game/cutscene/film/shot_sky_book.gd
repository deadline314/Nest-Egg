extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 5 前段：有太陽的房間。一隻老人的手翻過一頁，指尖停在第一行。看不到臉，不說是誰。
## 那一行字由遊戲寫（沈望筆記本的第一條），寫在翻過去的那一頁上，跟著紙一起轉過來。

const LINE := {"zh": "早上先開窗。", "ja": "朝はまず窓を開ける。", "en": "Mornings: open the window first."}
const TURNS := 0.12
const LETS_GO := 0.6
const LANDS := 1.0
const RESTS := 1.5               ## 指尖停住；skylight.py 對著這幾個時間
const LEAVES := 3.35
const INK := Color(0.13, 0.15, 0.22, 0.86)
## 書頁的角（原稿座標）：書溝上下、右頁外緣上下、左頁外緣上下
const FOLD := [Vector2(851, 128), Vector2(1024, 878)]
const RIGHT := [Vector2(1357, 26), Vector2(1670, 717)]
const LEFT := [Vector2(346, 176), Vector2(480, 979)]
const TIP := Vector2(10, 15)                   ## 手那張圖裡的指尖
const STOP := Vector2(752, 236)                ## 第一行寫完的地方，指尖停在下緣
const LEAF_STEPS := 14

var _hand: Sprite2D
var _shadow: Sprite2D


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	plate(world, "sky/book")
	sketch(world, _paint_page)
	_shadow = plate(world, "sky/book_hand", Vector2.ZERO)
	_shadow.modulate = Color(0.10, 0.07, 0.05, 0.30)
	_hand = plate(world, "sky/book_hand", Vector2.ZERO)
	glowing_sketch(world, _paint_dust)


func _show(t: float) -> void:
	aim(Vector2(lerpf(665.0, 640.0, t / seconds), 436.0), lerpf(1.37, 1.42, t / seconds))
	var turn := smoothstep(TURNS, LANDS, t)
	# 指尖按著紙的外緣帶過去，過了一半放開，滑到第一行
	var at := on_page(0.9, 0.62, turn).lerp(STOP, smoothstep(LETS_GO, RESTS, t))
	at += Vector2(5.0 * sin(maxf(t - RESTS, 0.0) * 1.6), 0.0) * smoothstep(RESTS, RESTS + 0.4, t)
	var away := smoothstep(LEAVES, LEAVES + 0.95, t)
	at += Vector2(620.0, 420.0) * away
	var lift := maxf(sin(PI * turn) * 0.8, minf(away * 4.0, 1.0))
	_hand.position = at - TIP
	_shadow.position = _hand.position + Vector2(10.0, 16.0) + Vector2(26.0, 34.0) * lift




## 紙上的一點：across 0＝書溝、1＝外緣；down 0＝上、1＝下；turn 0＝還在右邊、1＝翻到左邊。紙是軟的，外緣慢一點跟上。
static func on_page(across: float, down: float, turn: float) -> Vector2:
	var angle := PI * clampf(turn * 1.18 - 0.18 * across * (1.0 - turn), 0.0, 1.0)
	var fold: Vector2 = (FOLD[0] as Vector2).lerp(FOLD[1], down)
	var right: Vector2 = (RIGHT[0] as Vector2).lerp(RIGHT[1], down) - fold
	var left: Vector2 = (LEFT[0] as Vector2).lerp(LEFT[1], down) - fold
	var side := right * cos(angle) if angle < PI * 0.5 else left * -cos(angle)
	return fold + side * across + Vector2(20.0, -430.0) * sin(angle) * across


func _paint_page(canvas: Node2D, t: float) -> void:
	var turn := smoothstep(TURNS, LANDS, t)
	if turn > 0.0 and turn < 1.0:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var order := PackedInt32Array()
		for i in LEAF_STEPS + 1:
			var across := float(i) / LEAF_STEPS
			var bend := sin(PI * turn) * (0.4 + 0.6 * across)
			var shade := Color(0.90, 0.85, 0.72).lerp(Color(0.63, 0.55, 0.42) if turn < 0.5 else Color(0.97, 0.92, 0.80), bend)
			points.append_array([on_page(across, 0.0, turn), on_page(across, 1.0, turn)])
			colors.append_array([shade, shade])
			if i < LEAF_STEPS:
				order.append_array([i * 2, i * 2 + 1, i * 2 + 3, i * 2, i * 2 + 3, i * 2 + 2])
		# 紙底下的影子
		var low := PackedVector2Array([on_page(0.0, 0.0, turn), on_page(1.0, 0.0, turn) + Vector2(30, 330) * sin(PI * turn), on_page(1.0, 1.0, turn) + Vector2(30, 330) * sin(PI * turn), on_page(0.0, 1.0, turn)])
		canvas.draw_colored_polygon(low, Color(0.16, 0.11, 0.07, 0.20))
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), order, points, colors)
		var edge := PackedVector2Array()
		for down in 9:
			edge.append(on_page(1.0, down / 8.0, turn))
		canvas.draw_polyline(edge, Color(0.16, 0.13, 0.11, 0.8), 2.4, true)
		for down: float in [0.0, 1.0]:
			var side := PackedVector2Array()
			for i in LEAF_STEPS + 1:
				side.append(on_page(float(i) / LEAF_STEPS, down, turn))
			canvas.draw_polyline(side, Color(0.16, 0.13, 0.11, 0.7), 2.0, true)
	if turn > 0.62:
		_write(canvas, turn)


## 第一行字：跟著紙轉過來，寫在格線上。
func _write(canvas: Node2D, turn: float) -> void:
	var text: String = LINE.get(Story.language, LINE["zh"])
	var font := UiKit.font()
	var from := on_page(0.90, 0.085, turn)
	var to := on_page(0.05, 0.085, turn)
	var flat := on_page(0.90, 0.085, 1.0).distance_to(on_page(0.05, 0.085, 1.0))
	var size := 58
	while size > 20 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > flat * 0.80:
		size -= 1
	var down := ((FOLD[1] as Vector2) - FOLD[0]).normalized()
	canvas.draw_set_transform_matrix(Transform2D((to - from) / flat, Vector2(down.x * 0.6, down.y), from))
	canvas.draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(INK, INK.a * smoothstep(0.62, 0.9, turn)))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## 光裡的灰塵：很少，慢慢飄。
func _paint_dust(canvas: Node2D, t: float) -> void:
	for i in 16:
		var at := Vector2(1300.0 * pick(i, 1) + 26.0 * sin(t * 0.5 + i), fposmod(900.0 * pick(i, 2) - 16.0 * t, 900.0))
		canvas.draw_circle(at, 1.2 + 1.5 * pick(i, 3), Color(1.0, 0.93, 0.76, 0.16 + 0.14 * sin(t * 1.4 + i * 2.0)), true, -1.0, true)
