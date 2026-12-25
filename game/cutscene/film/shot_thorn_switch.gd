extends FilmShot
## 棘和他母親，鏡 5：他脫了手套的手放在椅子的拉桿上，停了一下，自己按到底。最後一盞綠燈變成白的，不會再讀了。

const PRESS := 3.45                             ## 開始往下按；thorn.py 對著這兩個時間
const DOWN := 3.95                              ## 按到底
const LETS_GO := 7.7
const HINGE := Vector2(728, 811)
const TURN := deg_to_rad(17.0)
const SINK := Vector2(24, 62)                   ## 手按到底移了多遠
const LAMP := Vector2(412, 778)
const FOCUS := Vector2(520, 640)                ## 繞著這一點推近

var _world: Node2D
var _base: Sprite2D
var _white: Sprite2D
var _lever: Sprite2D
var _shade: Sprite2D
var _hand: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_world = Node2D.new()
	add_child(_world)
	_base = plate(_world, "thorn/switch")
	_white = plate(_world, "thorn/switch_white", Vector2(20, 480))
	_lever = plate(_world, "thorn/lever", Vector2(684, 594), HINGE)
	_shade = plate(_world, "thorn/press_hand", Vector2(750, -124))
	_shade.modulate = Color(0, 0, 0, 0.45)
	_hand = plate(_world, "thorn/press_hand", Vector2(750, -124))
	for sprite: Sprite2D in [_shade, _hand]:
		tune(sprite, {"nudge_count": 2, "nudge_at": [Vector4(70, 640, 130, 90), Vector4(760, 330, 420, 330)]})
	glowing_sketch(_world, _paint_lamp)
	sketch(_world, _paint_wet)
	sketch(self, func(canvas: Node2D, t: float) -> void: near_drops(canvas, t, 2, Color(0.60, 0.70, 0.80, 0.20), 90))


## 按下去多少：先慢慢壓，過了那個點一下到底。
static func pushed(t: float) -> float:
	return pow(clampf((t - PRESS) / (DOWN - PRESS), 0.0, 1.0), 1.7)


static func green(t: float) -> float:
	if t < DOWN:
		return 1.0
	return 0.55 if t > DOWN + 0.10 and t < DOWN + 0.17 else 0.0      # 掙扎一下才變白


func _show(t: float) -> void:
	var push := smoothstep(0.0, DOWN, t)
	_world.scale = Vector2.ONE * lerpf(1.03, 1.10, push)
	var thud := exp(-(t - DOWN) * 11.0) if t > DOWN else 0.0
	_world.position = FOCUS * (1.0 - _world.scale.x) + Vector2(0, 3.0 * thud * sin((t - DOWN) * 55.0))
	var on := pushed(t)
	var near := smoothstep(0.0, 1.5, t)
	var gone := smoothstep(LETS_GO, LETS_GO + 1.0, t)
	var shake := Vector2(0.9 * sin(t * 17.0), 0.9 * sin(t * 23.0)) * smoothstep(1.4, 2.2, t) * (1.0 - on)      # 放上去之後手有一點抖
	var at := Vector2(150, -230) * pow(1.0 - near, 1.6) + SINK * on + Vector2(110, -330) * gone * gone + shake + Vector2(0, 1.5 * sin(t * 1.7))
	_hand.position = at
	_shade.position = at + Vector2(16, 26) + Vector2(20, 30) * (1.0 - near + gone)
	_lever.rotation = TURN * on
	var bend := [Vector2(0, 5) * sin(PI * minf(on, 1.0)) + Vector2(0, -8) * (1.0 - near), Vector2(0, -2.5) * sin(t * 1.7)]
	tune(_hand, {"nudge_by": bend, "tint": Vector3(0.86, 0.90, 0.96)})
	tune(_shade, {"nudge_by": bend, "soft": 14.0 + 14.0 * (1.0 - near + gone)})
	_white.modulate.a = 1.0 - green(t)
	var glim := 1.0 + 0.05 * sin(t * 2.2) * green(t)
	for sprite: Sprite2D in [_base, _white]:
		tune(sprite, {"tint": Vector3.ONE * 1.12, "lit": Vector4(LAMP.x - (20 if sprite == _white else 0), LAMP.y - (480 if sprite == _white else 0), 190, 200), "lit_color": Vector3.ONE * 1.12 * glim})


func _paint_lamp(canvas: Node2D, t: float) -> void:
	var on := green(t)
	var tone := Color(0.90, 0.90, 0.84).lerp(Color(0.45, 0.95, 0.62), on)
	glow(canvas, LAMP, 200.0, Color(tone, 0.075 + 0.02 * on * sin(t * 2.2)))
	glow(canvas, Vector2(420, 1010), 150.0, Color(tone, 0.030))


func _paint_wet(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 80, 0.30, Color(0.55, 0.68, 0.80, 0.30), 40, [[LAMP, 260.0, Color(0.72, 0.86, 0.76)]])
	for dome: float in [70.0, 236.0, 412.0]:
		splashes(canvas, t, PackedVector2Array([Vector2(dome - 62, 742), Vector2(dome - 40, 704), Vector2(dome, 686), Vector2(dome + 40, 704), Vector2(dome + 62, 742)]), 11.0, Color(0.78, 0.88, 0.92, 0.75), 13.0, int(dome))
	splashes(canvas, t, PackedVector2Array([Vector2(1090, 800), Vector2(1200, 740), Vector2(1420, 712), Vector2(1700, 700)]), 26.0, Color(0.74, 0.80, 0.86, 0.60), 13.0, 170)
	rain_rings(canvas, t, Rect2(0, 930, 1920, 130), 30, Color(0.62, 0.74, 0.80, 0.34), 60)
