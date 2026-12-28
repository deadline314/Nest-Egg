extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 6 下半前段：光落到屋頂，從牆邊移過來，蓋住她按在矮牆上的手。手指動了一下。

const REACHES := 0.12            ## 光開始移過來
const COVERS := 0.7
const DARK := Vector3(0.40, 0.45, 0.60)

var _hand: Sprite2D


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	_hand = plate(world, "sky/hand")
	tune(_hand, {"tint": DARK, "nudge_count": 2, "nudge_at": [Vector4(1290, 330, 200, 130), Vector4(1130, 240, 170, 110)]})
	sketch(world, _paint_drops)
	glowing_sketch(world, _paint_light)


func _show(t: float) -> void:
	aim(Vector2(lerpf(900.0, 930.0, t / seconds), 480.0), lerpf(1.22, 1.27, t / seconds))
	var on := smoothstep(REACHES, COVERS, t)
	tune(_hand, {
		"lit": Vector4(lerpf(-300.0, 860.0, on), 330.0, 760.0, 620.0),
		"lit_color": Vector3.ONE.lerp(Vector3(3.1, 2.6, 1.85), on),
		"nudge_by": [Vector2(2.0, -11.0) * smoothstep(0.62, 0.8, t) * (1.0 - 0.6 * smoothstep(0.8, 1.15, t)), Vector2(0.0, -7.0) * smoothstep(0.7, 0.88, t) * (1.0 - 0.6 * smoothstep(0.88, 1.2, t))]})


## 最後幾滴雨：打在牆上，彈一下就沒了。
func _paint_drops(canvas: Node2D, t: float) -> void:
	for i in 7:
		var age := (t - 1.1 * pick(i, 1)) / 0.28
		if age <= 0.0 or age >= 1.0:
			continue
		var x := lerpf(120.0, 1600.0, pick(i, 2))
		var at := Vector2(x, 0.42 * x - 60.0 + 260.0 * pick(i, 3) + 120.0)
		for k in 3:
			var way := Vector2(lerpf(-26.0, 26.0, pick(i * 7 + k, 4)), -34.0 - 16.0 * pick(i * 7 + k, 5))
			canvas.draw_circle(at + way * age + Vector2(0.0, 40.0 * age * age), 2.4 * (1.0 - age * 0.6), Color(0.80, 0.87, 0.96, 0.6 * (1.0 - age)), true, -1.0, true)


func _paint_light(canvas: Node2D, t: float) -> void:
	var on := smoothstep(REACHES, COVERS, t)
	glow(canvas, Vector2(lerpf(-300.0, 760.0, on), 180.0), 900.0, Color(1.0, 0.93, 0.76, 0.13 * on))
