extends "res://game/cutscene/film/names_shot.gd"
## 名字傳出去，鏡 2：電線翻過矮牆，一路往下到巷子裡的麵攤。電線震一下，鏡頭跟著雨一起往下掉。

const DOWN := Vector2(1003, 800)       ## 巷底的麵攤：所有的東西都往這裡縮
const SHAKES := 0.55                    ## 電線震一下；names.py 對著這個時間

var _wall: Sprite2D
var _roof: Node2D
var _edge: Sprite2D
var _cart: Sprite2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_wall = plate(world, "names/wall")
	tune(_wall, {"nudge_count": 1, "nudge_at": [Vector4(560, 700, 60, 420)]})
	_cart = lamp(world, DOWN + Vector2(-4, -20), Vector2(150, 130), Color(1.0, 0.70, 0.34, 0.06))
	_roof = Node2D.new()
	_roof.position = DOWN
	world.add_child(_roof)
	_edge = plate(_roof, "names/parapet", -DOWN)
	tune(_edge, {"nudge_count": 1, "nudge_at": [Vector4(460, 190, 70, 260)]})
	sketch(self, _paint_fall)


## 掉了多少：先停一下，越掉越快。
func _fallen(t: float) -> float:
	return pow(clampf((t - 0.75) / (seconds - 0.75), 0.0, 1.0), 2.0)


func _show(t: float) -> void:
	var down := _fallen(t)
	var zoom := 1.03 + 2.7 * down
	aim(Vector2(800, 470).lerp(DOWN, smoothstep(0.0, 0.55, down)), zoom)
	_roof.scale = Vector2.ONE * (1.0 + 2.6 * down)      # 矮牆離鏡頭近，先從旁邊過去
	_roof.visible = down < 0.75
	var age := t - SHAKES
	var shiver := 0.0 if age < 0.0 else exp(-age * 3.6) * sin(age * 52.0)
	tune(_wall, {"nudge_by": [Vector2(5.0 * shiver, 0.0)], "blur": 0.10 * smoothstep(0.08, 0.7, down), "blur_centre": DOWN / SIZE})
	tune(_edge, {"nudge_by": [Vector2(6.0 * shiver, 0.0)], "blur": 0.05 * smoothstep(0.02, 0.4, down), "blur_centre": DOWN / Vector2(860, 1000)})
	_cart.modulate.a = 0.06 + 0.05 * down


func _paint_fall(canvas: Node2D, t: float) -> void:
	var middle := world.transform * DOWN
	var down := _fallen(t)
	# 從上面看雨：每一滴都往巷底掉。
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 120:
		var turn := t * lerpf(1.1, 1.7, pick(i, 1)) + pick(i, 2)
		var along := fposmod(turn, 1.0)
		var way := Vector2.from_angle(TAU * pick(i + int(floorf(turn)) * 401, 3))
		var far := 1300.0 * pow(1.0 - along, 2.4) + 20.0
		var from := middle + way * far
		var to := middle + way * maxf(far * (1.0 - 0.10 - 0.05 * down), 12.0)
		var shine := Color(0.62, 0.72, 0.86, 0.34 * smoothstep(0.0, 0.15, along) * smoothstep(1.0, 0.6, along))
		points.append_array([from, from.lerp(to, 0.7), from.lerp(to, 0.7), to])
		colors.append_array([Color(shine, 0.0), shine, shine, Color(shine, 0.0)])
	_smooth_lines(canvas, points, colors, 1.6)
