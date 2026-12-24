class_name FilmShot
extends Node2D
## 開場動畫的一個鏡頭（ST-89）。畫面座標固定 1920×1080；每一格只由時間算出來，所以可以跳到任何一秒，略過也不留東西。
## 加一個鏡頭：繼承這個類別，寫 _build() 放圖層、_show(t) 擺好第 t 秒的樣子，再排進影片的 SHOTS。

const FRAME := Vector2(1920.0, 1080.0)
const ART := "res://art/film/opening/"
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


## 一張圖。origin 是這張圖左上角在原稿裡的位置，pivot 是轉動中心（原稿座標）。
func plate(parent: Node, picture: String, origin := Vector2.ZERO, pivot := Vector2.ZERO) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.offset = origin - pivot
	sprite.position = pivot
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var path := ART + picture + ".webp"
	if ResourceLoader.exists(path):
		sprite.texture = load(path)
	else:
		push_error("[Film] 找不到圖片 %s，這一層不畫" % path)
	var look := ShaderMaterial.new()
	look.shader = PLATE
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


## 自己畫線的一層。painter(canvas, t)。
func sketch(parent: Node, painter: Callable) -> Node2D:
	var canvas := Node2D.new()
	canvas.draw.connect(func() -> void: painter.call(canvas, time))
	parent.add_child(canvas)
	return canvas


## 固定的亂數（0～1）：同一個編號每次都一樣。
static func pick(index: int, salt: int) -> float:
	return fposmod(sin(index * 127.1 + salt * 311.7) * 43758.5453, 1.0)


static func ease_between(from: float, to: float, value: float) -> float:
	return smoothstep(from, to, value)


## 側面看的雨：count 滴，near 越大越靠近鏡頭（長、快、亮）。
static func rain(canvas: CanvasItem, t: float, count: int, near: float, color: Color, salt := 0) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in count:
		var speed := lerpf(1500.0, 2300.0, pick(i, salt + 1)) * (0.8 + near * 0.5)
		var length := lerpf(26.0, 60.0, pick(i, salt + 2)) * (0.6 + near)
		var round_trip := (FRAME.y + 300.0) / speed
		var turn := t / round_trip + pick(i, salt + 3)
		var y := fposmod(turn, 1.0) * (FRAME.y + 300.0) - 150.0
		var x := pick(i + int(floorf(turn)) * 977, salt + 4) * (FRAME.x + 240.0) - 60.0 + y * RAIN_TILT
		points.append_array([Vector2(x, y), Vector2(x + length * RAIN_TILT, y + length)])
		colors.append(Color(color, color.a * lerpf(0.35, 1.0, pick(i, salt + 5))))
	canvas.draw_multiline_colors(points, colors, 1.4 + near * 1.0, true)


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
		ring(canvas, at, lerpf(9.0, 34.0, down), fposmod(turn, 1.0), color, 0.18, 1.6)


## 鞋底接觸不良：亮著、抖兩下、暗掉一下又回來。0～1。
static func sole_light(t: float) -> float:
	var turn := fposmod(t, 1.9)
	var on := 1.0 if turn < 1.15 or (turn > 1.24 and turn < 1.31) or turn > 1.62 else 0.12
	return on * (0.92 + 0.08 * sin(t * 23.0))
