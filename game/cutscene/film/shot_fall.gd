extends FilmShot
## 鏡 1：從雲上的晴岸一路掉到淹水的街。每一層離鏡頭的深度不同，越近的越快從身邊擦過去。

const HOLE := Vector2(940.0, 690.0)      ## 井底：每一層都從這裡往外放大
const NEAR_FULL := 26.0                  ## 放到這麼大就早就在畫面外，不用再畫
## 深度：鏡頭掉到這個深度就穿過去。enter：放到多大才從黑暗裡浮出來（0＝一開始就在）。
const LAYERS := [
	{"art": "opening/s1_deep", "depth": 4.7, "base": 0.515, "enter": []},
	{"art": "opening/s1_water", "depth": 5.0, "base": 0.168, "enter": [2.6, 4.2]},
	{"art": "opening/s1_well", "depth": 3.5, "base": 1.0, "enter": []},
	{"art": "opening/s1_pipe", "depth": 2.4, "base": 1.0, "enter": []},
	{"art": "opening/s1_pipes", "depth": 2.9, "base": 0.7, "enter": [1.5, 2.2]},
	{"art": "opening/s1_tower", "depth": 1.55, "base": 1.0, "enter": []},
	{"art": "opening/s1_cloud", "depth": 0.95, "base": 1.04, "enter": []},
	{"art": "opening/s1_cloud", "depth": 0.34, "base": 1.3, "enter": [], "flip": true},
]
const FALL := [[0.0, 0.0], [2.6, 0.2], [4.6, 0.75], [7.4, 2.1], [9.6, 3.45], [11.0, 4.3], [12.0, 4.72]]   ## [秒, 掉到多深]
const DAY := Color(1.0, 1.0, 1.0)
const NIGHT := Color(0.60, 0.72, 0.92)

var _root: Node2D
var _sprites: Array[Sprite2D] = []
var _fall := Curve2D.new()
var _white: ColorRect


func _build() -> void:
	fade_in = false
	_root = Node2D.new()
	_root.position = HOLE
	add_child(_root)
	for layer: Dictionary in LAYERS:
		var sprite := plate(_root, layer["art"])
		if sprite.texture != null and sprite.texture.get_size() != FRAME:
			sprite.offset = (FRAME - sprite.texture.get_size()) * 0.5
		sprite.offset -= HOLE if layer["base"] == 1.0 or layer["art"] == "opening/s1_cloud" else FRAME * 0.5
		sprite.position = Vector2.ZERO
		tune(sprite, {"blur_centre": -sprite.offset / FRAME})
		if layer["art"] == "opening/s1_water":
			tune(sprite, {"water": Vector2(-2.0, -1.0), "water_sides": Vector2(500.0, 1370.0), "steam": Vector4(395.0, 760.0, 130.0, 90.0)})
		_sprites.append(sprite)
	sketch(self, _paint_rain)
	_white = ColorRect.new()
	_white.size = FRAME
	add_child(_white)


## 掉到多深：折線用平滑的切線接起來，速度不會忽快忽慢。
static func depth_at(t: float) -> float:
	var last := FALL.size() - 1
	for i in last:
		if t <= FALL[i + 1][0]:
			var a: Array = FALL[i]
			var b: Array = FALL[i + 1]
			var span: float = b[0] - a[0]
			var before: Array = FALL[maxi(i - 1, 0)]
			var after: Array = FALL[mini(i + 2, last)]
			var out: float = 0.0 if i == 0 else (b[1] - before[1]) / (b[0] - before[0])
			var into: float = (after[1] - a[1]) / (after[0] - a[0])
			return cubic_interpolate_in_time(a[1], b[1], a[1] - out * span, b[1] + into * span, (t - a[0]) / span, 1.0, -1.0, 2.0)
	return FALL[last][1]


func _show(t: float) -> void:
	var z := depth_at(t)
	var speed := (depth_at(t + 0.02) - z) / 0.02
	_root.rotation = 0.05 * smoothstep(2.0, 12.0, t) + 0.006 * sin(t * 1.7)
	_root.position = HOLE + Vector2(sin(t * 2.3), cos(t * 1.9)) * 5.0 * smoothstep(2.0, 5.0, t)
	for i in LAYERS.size():
		var layer: Dictionary = LAYERS[i]
		var sprite := _sprites[i]
		var left: float = layer["depth"] - z
		var grown: float = layer["depth"] / maxf(left, 0.001)
		sprite.visible = left > 0.02 and grown < NEAR_FULL
		if not sprite.visible:
			continue
		var size: float = layer["base"] * grown
		sprite.scale = Vector2(-size if layer.get("flip", false) else size, size)
		var enter: Array = layer["enter"]
		sprite.modulate.a = 1.0 if enter.is_empty() else smoothstep(enter[0], enter[1], grown)
		var dark := smoothstep(0.5, 2.6, z)
		var light := DAY.lerp(NIGHT, dark) * lerpf(1.0, 1.9, smoothstep(2.4, 4.3, z))
		tune(sprite, {"blur": clampf(speed / maxf(left, 0.05) * 0.03, 0.0, 0.28), "tint": Vector3(light.r, light.g, light.b), "clock": t})
	# 一開始在雲裡，雲散開才看到晴岸；最後落進黑水。
	_white.color = Color(1.0, 0.97, 0.9, 1.0 - smoothstep(0.0, 1.5, t)) if t < 6.0 else Color(0.01, 0.02, 0.035, smoothstep(11.55, 11.95, t))


## 雨和我們一起往下掉，看起來是從井底往外散開；越深越多。
func _paint_rain(canvas: Node2D, t: float) -> void:
	var z := depth_at(t)
	var count := int(210.0 * smoothstep(1.1, 3.6, z))
	for i in count:
		var life := lerpf(0.5, 1.1, pick(i, 1))
		var turn := t / life + pick(i, 2)
		var seed_at := i + int(floorf(turn)) * 409
		var age := fposmod(turn, 1.0)
		var angle := pick(seed_at, 3) * TAU
		var reach := 60.0 * exp(age * 3.3)
		var way := Vector2(cos(angle), sin(angle))
		canvas.draw_line(HOLE + way * reach, HOLE + way * reach * lerpf(1.05, 1.12, pick(i, 4)), Color(0.66, 0.78, 0.92, 0.24 * smoothstep(0.0, 0.5, age)), 1.0 + age * 1.6, true)
