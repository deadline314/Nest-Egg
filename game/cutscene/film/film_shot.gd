class_name FilmShot
extends Node2D
## 開場動畫的一個鏡頭（ST-89）。畫面座標固定 1920×1080；每一格只由時間算出來，所以可以跳到任何一秒，略過也不留東西。
## 加一個鏡頭：繼承這個類別，寫 _build() 放圖層、_show(t) 擺好第 t 秒的樣子，再排進影片的 SHOTS。

const FRAME := Vector2(1920.0, 1080.0)
const ART := "res://art/film/%s.webp"   ## 圖的名字是「哪一支/哪一張」
const PLATE := preload("res://game/cutscene/film/film_plate.gdshader")
const RAIN_TILT := -0.08
## 凜的鞋底最亮只到定格的七成。
const SOLE_TOP := 0.7

var seconds := 10.0
## 跟前後鏡頭之間要不要從黑裡淡出淡入；同一段動作裡直接接過去。
var fade_in := true
var fade_out := true
var time := 0.0


func _ready() -> void:
	_build()


func show_at(t: float) -> void:
	time = t
	_show(t)


func _build() -> void:
	pass


func _show(_t: float) -> void:
	pass


static func load_art(file: String) -> Texture2D:
	var path := ART % file
	if ResourceLoader.exists(path):
		return load(path)
	push_error("[Film] 找不到圖片 %s，這一層不畫" % path)
	return null


## 一張圖。origin 是這張圖左上角在原稿裡的位置，pivot 是轉動中心（原稿座標）。
func plate(parent: Node, file: String, origin := Vector2.ZERO, pivot := Vector2.ZERO) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.offset = origin - pivot
	sprite.position = pivot
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.texture = load_art(file)
	var look := ShaderMaterial.new()
	look.shader = PLATE
	look.set_shader_parameter("plain", not LightQuality.film_grade())
	sprite.material = look
	parent.add_child(sprite)
	return sprite


static func tune(sprite: CanvasItem, values: Dictionary) -> void:
	for key: String in values:
		(sprite.material as ShaderMaterial).set_shader_parameter(key, values[key])


## 圓形的光（相加）。遊戲用線性色彩相加，透明度 0.05～0.1 就已經看得見。
func lamp(parent: Node, at: Vector2, radius: Vector2, color: Color) -> Sprite2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 128
	disc.height = 128
	var sprite := Sprite2D.new()
	sprite.texture = disc
	sprite.position = at
	sprite.scale = radius / 64.0
	sprite.modulate = color
	var look := CanvasItemMaterial.new()
	look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	sprite.material = look
	parent.add_child(sprite)
	return sprite


## 手電筒的光：從 at 往 angle 照出去，中間亮、兩邊和遠處慢慢沒有。畫在 glowing_sketch() 的層上。
static func beam(canvas: CanvasItem, at: Vector2, angle: float, reach: float, spread: float, color: Color) -> void:
	_soft_fan(canvas, at, angle - spread * 1.6, angle + spread * 1.6, reach, color, true)


## 一團柔光：中間亮，往外慢慢沒有。
static func glow(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	_soft_fan(canvas, at, 0.0, TAU, radius, color, false)


static func _soft_fan(canvas: CanvasItem, at: Vector2, from: float, to: float, reach: float, color: Color, soft_sides: bool) -> void:
	const SLICES := 24
	const RINGS := [0.0, 0.05, 0.14, 0.28, 0.48, 0.72, 1.0]
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for slice in SLICES + 1:
		var across := float(slice) / SLICES
		var side := pow(sin(across * PI), 2.0) if soft_sides else 1.0
		for ring: float in RINGS:
			points.append(at + Vector2.from_angle(lerpf(from, to, across)) * reach * ring)
			colors.append(Color(color, color.a * side * pow(1.0 - ring, 1.8)))
	for slice in SLICES:
		for ring in RINGS.size() - 1:
			var corner := slice * RINGS.size() + ring
			var next := corner + RINGS.size()
			indices.append_array([corner, corner + 1, next + 1, corner, next + 1, next])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, colors)


## 會發光的自畫層：顏色用加的。
func glowing_sketch(parent: Node, painter: Callable) -> Node2D:
	var canvas := sketch(parent, painter)
	var look := CanvasItemMaterial.new()
	look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	look.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	canvas.material = look
	return canvas


## 自己畫線的一層。painter(canvas, t)。
func sketch(parent: Node, painter: Callable) -> Node2D:
	var canvas := Node2D.new()
	canvas.draw.connect(func() -> void: painter.call(canvas, time))
	parent.add_child(canvas)
	return canvas


## 固定的亂數（0～1）：同一個編號每次都一樣。
static func pick(index: int, salt: int) -> float:
	return fposmod(sin(index * 127.1 + salt * 311.7) * 43758.5453, 1.0)


## 在 at 眨一次眼：0＝張開，1＝閉上。
static func blink(t: float, at: float) -> float:
	return smoothstep(at, at + 0.07, t) * smoothstep(at + 0.24, at + 0.12, t)


static func ease_between(from: float, to: float, value: float) -> float:
	return smoothstep(from, to, value)


## 側面看的雨：count 滴，near 越大越靠近鏡頭（長、快、粗、亮）。兩端淡掉才像拖影，不像畫上去的短線。
## lights：[[位置, 半徑, 顏色]…]，雨落進光裡會被照亮。lean：雨往哪邊斜，鏡頭跟著人跑的時候斜得多。dry：雨打不到的地方（玻璃罩裡面）。
static func rain(canvas: CanvasItem, t: float, count: int, near: float, color: Color, salt := 0, lights: Array = [], lean := RAIN_TILT, dry := Rect2()) -> void:
	var tilt := lean - 0.03 * sin(t * 0.45) - 0.015 * sin(t * 1.1 + 2.0)   # 陣風
	for bucket in 2:                      # 同一層裡也有粗有細
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in range(bucket, count, 2):
			var speed := lerpf(1500.0, 2300.0, pick(i, salt + 1)) * (0.8 + near * 0.5)
			var length := lerpf(34.0, 92.0, pick(i, salt + 2)) * (0.55 + near * 1.1)
			var turn := t * speed / (FRAME.y + 300.0) + pick(i, salt + 3)
			var y := fposmod(turn, 1.0) * (FRAME.y + 300.0) - 150.0
			var x := pick(i + int(floorf(turn)) * 977, salt + 4) * (FRAME.x + 240.0 + absf(tilt) * FRAME.y) - 60.0 + y * tilt - maxf(tilt, 0.0) * FRAME.y
			var sheet := 0.62 + 0.38 * sin(x * 0.0042 + t * 1.6 + salt)        # 雨一陣一陣，有密有疏
			var shine := Color(color, color.a * lerpf(0.3, 1.0, pick(i, salt + 5)) * sheet)
			for light: Array in lights:
				var close := 1.0 - minf(Vector2(x, y).distance_to(light[0]) / float(light[1]), 1.0)
				shine = shine.lerp(Color(light[2], maxf(shine.a, 0.75)), close * close)
			var head := Vector2(x + length * tilt, y + length)
			if dry.has_area() and (dry.has_point(Vector2(x, y)) or dry.has_point(head)):
				continue
			var middle := Vector2(x, y).lerp(head, 0.7)
			var none := Color(shine, 0.0)
			points.append_array([Vector2(x, y), middle, middle, head])
			colors.append_array([none, shine, shine, none])
		_smooth_lines(canvas, points, colors, (0.9 + near * 1.6) * (1.0 + bucket * 0.55))


## 顏色從一端漸層到另一端的線段；draw_multiline_colors 一段只有一個顏色，所以拼成細長的三角形一次畫完。
static func _smooth_lines(canvas: CanvasItem, points: PackedVector2Array, colors: PackedColorArray, width: float) -> void:
	var corners := PackedVector2Array()
	var shades := PackedColorArray()
	var order := PackedInt32Array()
	for i in range(0, points.size(), 2):
		var side := (points[i + 1] - points[i]).orthogonal().normalized() * width * 0.5
		var first := corners.size()
		corners.append_array([points[i] - side, points[i] + side, points[i + 1] + side, points[i + 1] - side])
		shades.append_array([colors[i], colors[i], colors[i + 1], colors[i + 1]])
		order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	if not order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), order, corners, shades)


## 離鏡頭很近、失焦的幾滴：又寬又淡，一閃就過。
static func near_drops(canvas: CanvasItem, t: float, count: int, color: Color, salt := 70) -> void:
	for i in count:
		var turn := t * lerpf(1.5, 2.1, pick(i, salt)) + pick(i, salt + 1)
		var y := fposmod(turn, 1.0) * (FRAME.y + 700.0) - 500.0
		var x := pick(i + int(floorf(turn)) * 331, salt + 2) * FRAME.x
		var way := Vector2(RAIN_TILT, 1.0) * lerpf(240.0, 420.0, pick(i, salt + 3))
		for ply in 3:
			var points := PackedVector2Array([Vector2(x, y), Vector2(x, y) + way * 0.6, Vector2(x, y) + way * 0.6, Vector2(x, y) + way])
			var full := Color(color, color.a * 0.17)
			_smooth_lines(canvas, points, PackedColorArray([Color(full, 0.0), full, full, Color(full, 0.0)]), 2.5 + ply * 4.5)


## 雨打在東西上濺開：surface 是那條邊（傘面、肩膀、石板），rate 是每秒幾滴。每一滴彈起三顆小水珠。
static func splashes(canvas: CanvasItem, t: float, surface: PackedVector2Array, rate: float, color: Color, high := 16.0, salt := 110) -> void:
	if surface.size() < 2:
		return
	const LIFE := 0.24
	var first := int(floorf((t - LIFE) * rate))
	for n in range(first, int(floorf(t * rate)) + 1):
		var age := (t - (n + pick(n, salt)) / rate) / LIFE
		if age <= 0.0 or age >= 1.0:
			continue
		var along := pick(n, salt + 1) * (surface.size() - 1)
		var index := mini(int(along), surface.size() - 2)
		var at := surface[index].lerp(surface[index + 1], along - index)
		var fade := (1.0 - age) * color.a
		for drop in 3:
			var throw := Vector2(lerpf(-1.0, 1.0, pick(n * 3 + drop, salt + 2)), -lerpf(0.5, 1.3, pick(n * 3 + drop, salt + 3))) * high
			var where := at + throw * age * 1.6 + Vector2(0.0, high * 1.7 * age * age)
			canvas.draw_circle(where, lerpf(1.25, 0.5, age), Color(color, fade * 0.8), true, -1.0, true)


## 水面上一圈一圈往外擴的波紋。age 是 0～1；flat 是壓扁多少。
static func ring(canvas: CanvasItem, at: Vector2, radius: float, age: float, color: Color, flat := 0.16, width := 2.0) -> void:
	if age <= 0.0 or age >= 1.0:
		return
	canvas.draw_set_transform(at, 0.0, Vector2(1.0, flat))
	canvas.draw_arc(Vector2.ZERO, radius * sqrt(age), 0.0, TAU, 40, Color(color, color.a * (1.0 - age) * (1.0 - age)), width / flat * 0.45, true)
	canvas.draw_set_transform(Vector2.ZERO)


## 雨打在水面上的小波紋。area 是水面範圍，越下面越大（離鏡頭越近）。
static func rain_rings(canvas: CanvasItem, t: float, area: Rect2, count: int, color: Color, salt := 50) -> void:
	for i in count:
		var life := lerpf(0.5, 0.95, pick(i, salt))
		var turn := t / life + pick(i, salt + 1)
		var seed_at := i + int(floorf(turn)) * 613
		var down := pick(seed_at, salt + 2)
		var at := area.position + Vector2(pick(seed_at, salt + 3), down * down) * area.size
		var age := fposmod(turn, 1.0)
		ring(canvas, at, lerpf(9.0, 34.0, down), age, color, 0.18, 1.6)
		if age < 0.3:       # 打進水裡那一下彈起一小柱水
			var high := lerpf(4.0, 17.0, down) * sin(PI * age / 0.3)
			canvas.draw_line(at, at - Vector2(0.0, high), Color(color, color.a * 1.2 * (1.0 - age / 0.3)), lerpf(1.0, 2.2, down), true)


## 一腳踩進水裡、一滴水打在硬的東西上：水珠往兩邊濺起來再掉下去。age 是濺起來之後幾秒，far 是濺多遠。
static func burst(canvas: CanvasItem, at: Vector2, age: float, far: float, count: int, color: Color, salt := 0) -> void:
	const LIFE := 0.5
	if age <= 0.0 or age >= LIFE:
		return
	for i in count:
		var throw := Vector2(lerpf(-1.0, 1.0, pick(i, salt + 1)), -lerpf(0.35, 1.15, pick(i, salt + 2))) * far
		var where := at + throw * age * 2.4 + Vector2(0.0, far * 5.2 * age * age)
		if where.y < at.y + 3.0:
			canvas.draw_circle(where, lerpf(0.016, 0.008, age / LIFE) * far + 0.5, Color(color, color.a * (1.0 - age / LIFE)), true, -1.0, true)


## 從 at 滴下來的水：掛一下、變大、掉到 floor_y，碰到地上濺開並留一圈波紋。every 是幾秒一滴。
static func drip(canvas: CanvasItem, t: float, at: Vector2, floor_y: float, every: float, size: float, color: Color, salt := 0) -> void:
	const HANG := 0.45
	const PULL := 1500.0
	var falling := sqrt(maxf(floor_y - at.y, 1.0) * 2.0 / PULL)
	for older in 2:
		var number := int(floorf(t / every)) - older
		var age := t - (number + 0.5 * pick(number, salt)) * every
		if age < 0.0:
			continue
		if age < HANG:
			canvas.draw_circle(at + Vector2(0.0, size * age / HANG), size * (0.4 + 0.6 * age / HANG), color, true, -1.0, true)
		elif age < HANG + falling:
			var down := 0.5 * PULL * pow(age - HANG, 2.0)
			var tail := minf(PULL * (age - HANG) * 0.02, 46.0)
			_smooth_lines(canvas, PackedVector2Array([at + Vector2(0.0, maxf(down - tail, 0.0)), at + Vector2(0.0, down)]), PackedColorArray([Color(color, 0.0), color]), size * 1.3)
			canvas.draw_circle(at + Vector2(0.0, down), size * 0.65, color, true, -1.0, true)       # 前端是圓的
		else:
			var after := age - HANG - falling
			var landed := Vector2(at.x, floor_y)
			burst(canvas, landed, after, size * 9.0, 5, color, salt + number % 7)
			ring(canvas, landed, size * 11.0, after / 0.8, Color(color, color.a * 0.5), 0.2, 1.2)


## 鞋底接觸不良：亮著、抖兩下、暗掉一下又回來。0～1。
static func sole_light(t: float) -> float:
	var turn := fposmod(t, 1.9)
	var on := 1.0 if turn < 1.15 or (turn > 1.24 and turn < 1.31) or turn > 1.62 else 0.12
	return on * (0.92 + 0.08 * sin(t * 23.0))
