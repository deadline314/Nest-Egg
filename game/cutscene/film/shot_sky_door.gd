extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 1 後段：她走出去，把門輕輕帶上。鏡頭留在屋裡：櫃台的燈沒關，門閂沒推上。

const PULLS := 0.3
const SHUT := 1.05               ## 門關上；skylight.py 對著這個時間
const HINGE := Vector2(314.0, 86.0)
const OPEN := 1.32               ## 門往外開的角度
const EYES := 430.0              ## 視線的高度
const FAR := 1500.0              ## 離鏡頭多遠
const TALL_HER := 770.0

var _leaf: Texture2D
var _her: Sprite2D


func _init() -> void:
	fade_in = false


func _build() -> void:
	plate(world, "sky/shop_out", Vector2(290, 40))
	sketch(world, func(canvas: Node2D, t: float) -> void:
		for i in 26:
			var x := 320.0 + 335.0 * pick(i, 1)
			var y := fposmod(t * lerpf(900.0, 1300.0, pick(i, 2)) + 1100.0 * pick(i, 3), 1100.0)
			canvas.draw_line(Vector2(x, y), Vector2(x - 4.0, y + 46.0), Color(0.60, 0.70, 0.84, 0.22 + 0.2 * pick(i, 4)), 1.6, true))
	_her = plate(world, "roof/watch_dark", Vector2.ZERO, Vector2(155, 880))
	_leaf = load_art("sky/shop_leaf")
	sketch(world, _paint_leaf)
	plate(world, "sky/shop")
	glowing_sketch(world, func(canvas: Node2D, t: float) -> void:
		glow(canvas, Vector2(1460, 480), 330.0 + 3.0 * sin(t * 2.7), Color(1.0, 0.74, 0.36, 0.06)))


## 門開著的角度：慢慢帶上，最後一點點輕輕靠上去。
static func swing(t: float) -> float:
	var shut := clampf((t - PULLS) / (SHUT - PULLS), 0.0, 1.0)
	return OPEN * (1.0 - shut * shut * (3.0 - 2.0 * shut)) + 0.012 * exp(-maxf(t - SHUT, 0.0) * 9.0) * absf(sin((t - SHUT) * 22.0)) * float(t > SHUT)


static func deep(z: float) -> float:
	return FAR / (FAR + z)


func _show(t: float) -> void:
	aim(Vector2(lerpf(880.0, 905.0, t / seconds), 512.0), lerpf(1.07, 1.10, t / seconds))
	# 她往外走，走到門框右邊的牆後面
	var walk := smoothstep(0.0, 0.95, t)
	var near := deep(lerpf(190.0, 520.0, walk))
	_her.position = Vector2(lerpf(505.0, 790.0, walk * walk), EYES + 620.0 * near - 7.0 * absf(sin(t * 6.5)) * (1.0 - walk))
	_her.offset = Vector2(-155, -880)
	_her.scale = Vector2.ONE * TALL_HER * near / 880.0
	_her.visible = t < SHUT


func _paint_leaf(canvas: Node2D, t: float) -> void:
	var angle := swing(t)
	var shade := lerpf(1.0, 0.42, angle / OPEN)
	turned(canvas, _leaf, func(at: Vector2) -> Vector2:
		var size := deep(at.x * sin(angle))
		return Vector2(HINGE.x + at.x * cos(angle) * size, EYES + (HINGE.y + at.y - EYES) * size), Color(shade, shade, shade * lerpf(1.0, 1.15, angle / OPEN)))
