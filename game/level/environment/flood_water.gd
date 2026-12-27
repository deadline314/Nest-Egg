extends Node2D
## 淹水的水面（ST-83 的淹水街道、BG-141 的倉庫水坑）：一條會起伏的水線，前面一片蓋住腿的水身，後面一段看得到的水面。座標是放它的那一層的座標。
## 湧浪是一個往右推的浪頭。形狀在這裡算（人和漂著的東西要跟著它），厚薄、白沫、水花與倒影在 flood_water.gdshader，
## 後面那段水面在 flood_surface.gdshader；飛起來的水珠是少少幾顆、同一張貼圖，一次送出去。

const BODY_SHADER := preload("res://game/level/environment/flood_water.gdshader")
const PLAIN_SHADER := preload("res://game/level/environment/flood_water_plain.gdshader")
const SURFACE_SHADER := preload("res://game/level/environment/flood_surface.gdshader")
const STEP := 6.0
const CREST_WIDTH := 46.0
const CREST_HEIGHT := 32.0
const FOAM := Color(0.84, 0.93, 0.96)
const DROPS := 32
const SPRAY_EVERY := 0.07    ## 浪頭每隔多久甩出一顆水珠
const BURST_TIME := 0.55     ## 打在人身上的水花多久落完

## 水線的高度（舞台 y）與畫的範圍。
var line_y := 0.0
var view := Vector2(0.0, 640.0)
## 浪頭的位置；INF＝沒有浪。
var crest_x := INF
var crest_power := 1.0
## 站在水裡的人；四周有多亮（停電後白沫也暗）。
var body_x := 0.0
var daylight := 1.0
## 水身往下畫多深（預設到畫面外）；有底的水坑寫 floor_y，不會畫到底下。
var body := 170.0
var floor_y := INF
## 水線上面留多高給白沫和水花；看得到的水面有多寬（從牆腳到水線）；平常起伏多大；看得進去多深（倍）。
var above := 52.0
var surface := 13.0
var swell := 1.0
var sight := 1.0

var _time := 0.0
var _burst := 0.0
var _spray_in := 0.0
var _body := PackedVector2Array()
var _uvs := PackedVector2Array()
var _far := PackedVector2Array()
var _far_uvs := PackedVector2Array()
var _strip := PackedInt32Array()   ## 上緣、下緣一格一格接成的三角形
var _back: Node2D
var _front: Node2D
var _air: Node2D
var _material: ShaderMaterial
var _surface: ShaderMaterial
var _calm := false
## 水珠：位置、速度、剩幾秒，用完的留著下次再用。
var _drops := PackedVector2Array()
var _speeds := PackedVector2Array()
var _lives := PackedFloat32Array()
var _next_drop := 0


## 後面那片水面要在演員後面、前面的水身要在演員前面，所以分成兩個節點。
func setup(behind: Node2D, before: Node2D) -> void:
	_calm = Settings.get_reduce_ui_motion()
	_drops.resize(DROPS)
	_speeds.resize(DROPS)
	_lives.resize(DROPS)
	_material = ShaderMaterial.new()
	set_plain(false)
	_material.set_shader_parameter(&"sight", sight)
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE_SHADER
	_back = Node2D.new()
	_back.material = _surface
	_back.draw.connect(func() -> void: _draw_strip(_back, _far, _far_uvs))
	behind.add_child(_back)
	_front = Node2D.new()
	_front.material = _material
	_front.draw.connect(func() -> void: _draw_strip(_front, _body, _uvs))
	before.add_child(_front)
	_air = Node2D.new()
	_air.draw.connect(_draw_drops)
	_front.add_child(_air)


## 低階顯示卡用的簡化版：不讀畫面。
func set_plain(on: bool) -> void:
	_material.shader = PLAIN_SHADER if on else BODY_SHADER


func close() -> void:
	for node: Node2D in [_back, _front]:
		if is_instance_valid(node):
			node.queue_free()


func surface_at(x: float) -> float:
	var move := swell * (0.35 if _calm else 1.0)
	var y := line_y + (sin(x * 0.021 + _time * 1.5) * 2.0 + sin(x * 0.053 - _time * 2.3) * 1.1) * move
	return y - crest_at(x)


## 水底在哪裡；有斜坡的池子自己算。
func floor_at(_x: float) -> float:
	return floor_y


func crest_at(x: float) -> float:
	if crest_x == INF:
		return 0.0
	# 前緣陡、後面拖長：像被推過來的水，不是一個對稱的包。
	var gap := x - crest_x
	var width := CREST_WIDTH * (0.55 if gap > 0.0 else 1.5)
	return CREST_HEIGHT * crest_power * exp(-(gap * gap) / (width * width))


func splash(at: Vector2, push: float, count: int) -> void:
	if _calm:
		count = ceili(count * 0.4)
	for i in count:
		_throw(at + Vector2(randf_range(-8.0, 8.0), randf_range(-4.0, 2.0)), Vector2(push * randf_range(0.2, 1.0), randf_range(-150.0, -60.0)))


## 浪打在人身上：身前噴起一片水，再加幾顆水珠。
func strike(at: Vector2, push: float) -> void:
	_burst = 0.45 if _calm else 1.0
	splash(at, push, 10)


func _throw(at: Vector2, speed: Vector2) -> void:
	_drops[_next_drop] = at
	_speeds[_next_drop] = speed
	_lives[_next_drop] = randf_range(0.35, 0.7)
	_next_drop = (_next_drop + 1) % DROPS


func advance(delta: float, pixels_to_uv: float) -> void:
	_time += delta
	_burst = maxf(0.0, _burst - delta / BURST_TIME)
	for i in DROPS:
		if _lives[i] > 0.0:
			_lives[i] -= delta
			_speeds[i] += Vector2(0.0, 420.0 * delta)
			_drops[i] += _speeds[i] * delta
	_spray_in -= delta
	if crest_x != INF and _spray_in <= 0.0 and not _calm:
		_spray_in = SPRAY_EVERY
		var x := crest_x + randf_range(-6.0, 10.0)
		_throw(Vector2(x, surface_at(x) - 1.0), Vector2(randf_range(20.0, 75.0), randf_range(-70.0, -20.0)) * crest_power)
	_material.set_shader_parameter(&"pixels_to_uv", pixels_to_uv)
	_material.set_shader_parameter(&"crest_x", crest_x if crest_x != INF else 0.0)
	_material.set_shader_parameter(&"crest", crest_power if crest_x != INF else 0.0)
	_material.set_shader_parameter(&"body_x", body_x)
	_material.set_shader_parameter(&"burst", _burst)
	for material: ShaderMaterial in [_material, _surface]:
		material.set_shader_parameter(&"clock", _time)
		material.set_shader_parameter(&"daylight", daylight)
	_shape()
	_back.queue_redraw()
	_front.queue_redraw()
	_air.queue_redraw()


func _shape() -> void:
	var spans := ceili((view.y - view.x) / STEP)
	var step := (view.y - view.x) / spans   # 剛好收在右緣
	var count := spans + 1
	if _body.size() != count * 2:
		for points: PackedVector2Array in [_body, _uvs, _far, _far_uvs]:
			points.resize(count * 2)
		_strip.clear()
		for i in count - 1:
			var at := i * 2
			_strip.append_array([at, at + 1, at + 2, at + 2, at + 1, at + 3])
	for i in count:
		var x := view.x + i * step
		var y := surface_at(x)
		_body[i * 2] = Vector2(x, y - above)
		_uvs[i * 2] = Vector2(x, -above)
		var bottom := minf(y + body, floor_at(x))
		_body[i * 2 + 1] = Vector2(x, bottom)
		_uvs[i * 2 + 1] = Vector2(x, bottom - y)
		# 牆腳那一側起伏小一點，浪頭在遠處也矮一點
		_far[i * 2] = Vector2(x, minf(lerpf(line_y, y, 0.55) - surface, y - 3.0))
		_far_uvs[i * 2] = Vector2(x, 0.0)
		_far[i * 2 + 1] = Vector2(x, y + 1.0)
		_far_uvs[i * 2 + 1] = Vector2(x, 1.0)


## 自己給三角形：交給引擎切的話會切出很長的三角形，浪頭附近的深度就算歪了。
func _draw_strip(node: Node2D, points: PackedVector2Array, uvs: PackedVector2Array) -> void:
	if not _strip.is_empty():
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _strip, points, PackedColorArray([Color.WHITE]), uvs)


func _draw_drops() -> void:
	var dot := LightKit.soft_texture()
	for i in DROPS:
		if _lives[i] > 0.0:
			var size := 2.6 + fposmod(i * 0.618, 1.0) * 3.0   # 柔邊的圓點，看起來大約一半大
			var shade := FOAM * daylight
			_air.draw_texture_rect(dot, Rect2(_drops[i] - Vector2.ONE * size * 0.5, Vector2.ONE * size), false, Color(shade, minf(1.0, _lives[i] * 3.0)))
