extends Node2D
## 淹水街道的水（ST-83）：一條會起伏的水線，前面一片蓋住腿的水身，後面一段看得到的水面。座標是舞台座標。
## 湧浪是一個往右推的浪頭；水身倒映岸上的燈（flood_water.gdshader 取水線上面的畫面）。

const SHADER := preload("res://game/cutscene/play/flood_water.gdshader")
const STEP := 10.0
const BODY := 170.0          ## 水身往下畫多深（到畫面外）
const SURFACE := 13.0        ## 看得到的水面有多寬：從牆腳到水線
const CREST_WIDTH := 46.0
const CREST_HEIGHT := 32.0
const FOAM := Color(0.78, 0.88, 0.92)
const LINE := Color(0.62, 0.78, 0.84, 0.45)
const FAR := Color(0.13, 0.2, 0.26, 0.96)
const DROPS := 36

## 水線的高度（舞台 y）與畫的範圍。
var line_y := 0.0
var view := Vector2(0.0, 640.0)
## 浪頭的位置；INF＝沒有浪。
var crest_x := INF
var crest_power := 1.0

var _time := 0.0
var _edge := PackedVector2Array()
var _body := PackedVector2Array()
var _uvs := PackedVector2Array()
var _far := PackedVector2Array()
var _back: Node2D
var _front: Node2D
var _material: ShaderMaterial
var _calm := false
## 水花：位置、速度、剩幾秒，用完的留著下次再用。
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
	_material.shader = SHADER
	_back = Node2D.new()
	_back.draw.connect(_draw_far)
	behind.add_child(_back)
	_front = Node2D.new()
	_front.material = _material
	_front.draw.connect(_draw_body)
	before.add_child(_front)
	var line := Node2D.new()
	line.draw.connect(_draw_line.bind(line))
	_front.add_child(line)


func close() -> void:
	for node: Node2D in [_back, _front]:
		if is_instance_valid(node):
			node.queue_free()


func surface_at(x: float) -> float:
	var swell := 0.35 if _calm else 1.0
	var y := line_y + (sin(x * 0.021 + _time * 1.5) * 2.0 + sin(x * 0.053 - _time * 2.3) * 1.1) * swell
	return y - crest_at(x)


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
		_drops[_next_drop] = at + Vector2(randf_range(-8.0, 8.0), randf_range(-4.0, 2.0))
		_speeds[_next_drop] = Vector2(push * randf_range(0.2, 1.0), randf_range(-150.0, -60.0))
		_lives[_next_drop] = randf_range(0.35, 0.7)
		_next_drop = (_next_drop + 1) % DROPS


func advance(delta: float, pixels_to_uv: float) -> void:
	_time += delta
	for i in DROPS:
		if _lives[i] > 0.0:
			_lives[i] -= delta
			_speeds[i] += Vector2(0.0, 420.0 * delta)
			_drops[i] += _speeds[i] * delta
	_material.set_shader_parameter(&"pixels_to_uv", pixels_to_uv)
	_material.set_shader_parameter(&"clock", _time)
	_shape()
	_back.queue_redraw()
	_front.queue_redraw()
	(_front.get_child(0) as Node2D).queue_redraw()


func _shape() -> void:
	var count := ceili((view.y - view.x) / STEP) + 1
	if _edge.size() != count:
		_edge.resize(count)
		_body.resize(count * 2)
		_uvs.resize(count * 2)
		_far.resize(count * 2)
	for i in count:
		var x := view.x + i * STEP
		var y := surface_at(x)
		var last := count * 2 - 1 - i
		_edge[i] = Vector2(x, y)
		_body[i] = _edge[i]
		_uvs[i] = Vector2(x, 0.0)
		_body[last] = Vector2(x, y + BODY)
		_uvs[last] = Vector2(x, BODY)
		# 牆腳那一側起伏小一點，浪頭在遠處也矮一點
		_far[i] = Vector2(x, minf(lerpf(line_y, y, 0.55) - SURFACE, y - 3.0))
		_far[last] = Vector2(x, y + 1.0)


func _draw_far() -> void:
	_back.draw_colored_polygon(_far, FAR)
	# 水面上一道一道的反光，順著水流往右漂
	for i in 14:
		var span := view.y - view.x
		var x := view.x + fposmod(i * 97.0 + _time * (9.0 + i % 4 * 3.0), span)
		var depth := 0.2 + 0.7 * fposmod(i * 0.37, 1.0)
		var y := surface_at(x) - SURFACE * depth
		_back.draw_line(Vector2(x, y), Vector2(x + 14.0 + i % 5 * 6.0, y + 0.4), Color(0.45, 0.6, 0.68, 0.32), 1.0)


func _draw_body() -> void:
	_front.draw_polygon(_body, PackedColorArray([Color.WHITE]), _uvs)


func _draw_line(node: Node2D) -> void:
	node.draw_polyline(_edge, LINE, 1.2)
	if crest_x != INF:
		# 浪頭上緣的白沫：碎的短線，跟著浪走
		for i in 14:
			var x := crest_x + (i - 9.0) * 6.5 + sin(_time * 7.0 + i) * 2.0
			var y := surface_at(x)
			var drop := 1.0 + absf(sin(i * 2.7 + _time * 3.0)) * 5.0   # 白沫沿著浪頭往下掛
			var width := 2.0 + absf(sin(i * 5.3)) * 4.0
			var strength := 0.2 + 0.35 * absf(sin(i * 3.9 + _time * 2.0))
			node.draw_line(Vector2(x, y + drop), Vector2(x + width, surface_at(x + width) + drop + 0.5), Color(FOAM, strength * crest_power), 1.2)
	for i in DROPS:
		if _lives[i] > 0.0:
			var tail := _speeds[i].normalized() * 3.0
			node.draw_line(_drops[i], _drops[i] - tail, Color(FOAM, minf(0.7, _lives[i] * 2.0)), 1.2)
