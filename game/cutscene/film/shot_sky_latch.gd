extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 1 中段：她的手碰到門閂。沒有鎖。她摸了一下，就放開。

const TOUCHES := 0.35
const LEAVES := 0.8

var _hand: Sprite2D


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	plate(world, "sky/latch")
	sketch(world, func(canvas: Node2D, t: float) -> void:
		glow(canvas, Vector2(735, 415) + _off(t) * 1.15 + Vector2(10, 14), 70.0, Color(0.02, 0.01, 0.0, 0.38 * (1.0 - _off(t).length() / 420.0))))
	_hand = plate(world, "sky/latch_hand", Vector2(0, 369), Vector2(120, 960))
	glowing_sketch(world, func(canvas: Node2D, t: float) -> void: glow(canvas, Vector2(330, -40), 720.0, Color(1.0, 0.70, 0.34, 0.05 + 0.006 * sin(t * 2.3))))


static func _off(t: float) -> Vector2:
	var near := 1.0 - smoothstep(0.0, TOUCHES, t)
	var away := smoothstep(LEAVES, LEAVES + 0.75, t)
	return Vector2(-120.0, 74.0) * near + Vector2(-330.0, 230.0) * away


func _show(t: float) -> void:
	aim(Vector2(lerpf(860.0, 880.0, t / seconds), 480.0), lerpf(1.12, 1.15, t / seconds))
	_hand.position = Vector2(120, 960) + _off(t)
	# 指尖落下去、輕輕壓一下、抬起來
	_hand.rotation = 0.05 * (1.0 - smoothstep(0.0, TOUCHES, t)) - 0.012 * smoothstep(TOUCHES, TOUCHES + 0.12, t) + 0.06 * smoothstep(LEAVES, LEAVES + 0.4, t)
