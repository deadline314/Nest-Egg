class_name RainLayer
extends Node2D
## 雨：每滴雨的位置由雜湊函式與時間決定（不保存任何狀態、不配置記憶體），在鏡頭範圍內循環。
## 三層景深（遠層慢而淡、近層快而亮）；雨滴落到地表會停下並濺起水花；有屋頂的區域不下雨。
## 雨勢、風與陣風由天氣資料決定（BG-101，Weather）：雨勢決定顯示幾滴與亮度，並隨時間緩慢起伏；
## 「減少介面動態」時沒有陣風、雨勢不起伏、數量降到 REDUCED_MOTION_SCALE。

const TILE_W := 600.0
const TILE_H := 360.0
const LAYERS := [
	{"count": 80, "speed": 520.0, "length": 6.0, "alpha": 0.16, "width": 1.0},
	{"count": 70, "speed": 700.0, "length": 10.0, "alpha": 0.26, "width": 1.0},
	{"count": 45, "speed": 900.0, "length": 15.0, "alpha": 0.4, "width": 1.5},
]
## 風造成的水平飄移（相對下落速度的比例）：基準值，再疊上緩慢的陣風。沒有天氣資料時用這兩個值。
const WIND := 0.16
const GUST_AMOUNT := 0.55
## 上面 LAYERS 的數量與亮度對應的雨勢（中雨）；雨勢 1 時每層最多是這個數量的 1 / REFERENCE_RAIN 倍。
const REFERENCE_RAIN := 0.55
## 雨勢最小時的亮度倍率（小雨淡一點；雨大時只變密、不變亮，近層不會比原本搶眼）。
const LIGHT_ALPHA_MIN := 0.6
## 雨勢起伏的兩個週期（秒）：疊起來沒有明顯的規律，又慢到不會被看成閃爍。
const SWING_PERIODS := Vector2(97.0, 151.0)
const REDUCED_MOTION_SCALE := 0.6
## 雨滴落地後的漣漪：持續秒數、最大半徑與亮度（只有最近的一層畫，落地前後各一道橢圓，克制不搶眼）。
const RIPPLE_TIME := 0.12
const RIPPLE_RADIUS := 5.0
const RIPPLE_ALPHA := 0.22
const SPLASHES_PER_SECOND := 40.0
## 近景雨滴亮頭的半邊長（像素）。
const HEAD_SIZE := 0.8

## 天氣（Weather.settings_for 的欄位）：雨勢、起伏、基準風、陣風比例。
var rain := REFERENCE_RAIN
var swing := 0.0
var wind := WIND
var gust := GUST_AMOUNT

## 每一欄地表的高度（像素）。由關卡設定；INF 代表沒有地面。
var surface_heights := PackedFloat32Array()
var tile_size := 16

var _time := 0.0
## 風的累積飄移量（風速隨時間變化，所以位置要累加而不是用時間乘風速）。
var _drift := 0.0
var _splash_budget := 0.0
var _seeds: Array[PackedVector2Array] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
## 每層第一個頂點的位置、上一影格畫了幾滴（多出來的那些要收起來）。
var _layer_start := PackedInt32Array()
var _shown := PackedInt32Array()
var _reduce_motion := false


func _ready() -> void:
	LightKit.mark_emissive(self)
	_build_mesh()
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()


## 套用天氣資料（Weather.settings_for 的結果）。要在加入場景樹之前呼叫（網格大小在 _ready 依它決定）。
func configure(weather: Dictionary) -> void:
	rain = float(weather.get("rain", REFERENCE_RAIN))
	swing = float(weather.get("swing", 0.0))
	wind = float(weather.get("wind", WIND))
	gust = float(weather.get("gust", GUST_AMOUNT))


## 現在的雨勢（含緩慢的起伏）。
func current_rain() -> float:
	if _reduce_motion:
		return rain * REDUCED_MOTION_SCALE
	var wave := 0.6 * sin(_time * TAU / SWING_PERIODS.x) + 0.4 * sin(_time * TAU / SWING_PERIODS.y + 1.3)
	return clampf(rain + swing * wave, 0.0, 1.0)


## 現在的風（含陣風）。
func current_wind() -> float:
	return _wind()


## 某一層這一影格畫了幾滴（測試用）。
func shown_drops(layer_index: int) -> int:
	return _shown[layer_index]


func _on_display_changed() -> void:
	_reduce_motion = Settings.get_reduce_ui_motion()


## 每層網格的滴數：依這一區最大的雨勢（雨勢＋起伏）在 _ready 建一次，之後只改畫幾滴，不重建也不增長。
## 中雨不起伏時剛好是 LAYERS 的數量（和天氣資料出現以前一樣大）。
func _capacity(layer: Dictionary) -> int:
	return ceili(float(layer["count"]) * clampf(rain + swing, 0.0, 1.0) / REFERENCE_RAIN - 0.001)


func _visible_count(layer: Dictionary, amount: float) -> int:
	return mini(_capacity(layer), roundi(float(layer["count"]) * amount / REFERENCE_RAIN))


## 每滴雨的起點（由雜湊決定，固定不變）與整片雨的頂點、顏色、索引；每影格只改頂點位置，不配置記憶體。
func _build_mesh() -> void:
	_seeds.clear()
	_points.clear()
	_colors.clear()
	_indices.clear()
	_layer_start.clear()
	_shown.clear()
	for layer_index in LAYERS.size():
		var layer: Dictionary = LAYERS[layer_index]
		var color := Color(Palette.RAIN, layer["alpha"])
		var seeds := PackedVector2Array()
		_layer_start.append(_points.size())
		_shown.append(_capacity(layer))
		for i in _capacity(layer):
			seeds.append(Vector2(_hash01(i * 7 + layer_index * 1013) * TILE_W, _hash01(i * 13 + layer_index * 7919 + 5) * TILE_H))
			_add_quad(color)
			if layer_index == LAYERS.size() - 1:
				_add_quad(Color(Palette.RAIN.lightened(0.5), minf(1.0, float(layer["alpha"]) * 1.2)))
		_seeds.append(seeds)


func _add_quad(color: Color) -> void:
	var base := _points.size()
	for corner in 4:
		_points.append(Vector2.ZERO)
		_colors.append(color)
	for offset: int in [0, 1, 2, 0, 2, 3]:
		_indices.append(base + offset)


## 目前的風（含陣風）：兩個不同週期的正弦疊起來，沒有明顯的規律。「減少介面動態」時固定在基準風。
func _wind() -> float:
	if _reduce_motion:
		return wind
	return wind * (1.0 + gust * (0.6 * sin(_time * 0.37) + 0.4 * sin(_time * 1.13 + 1.7)))


func _process(delta: float) -> void:
	_time += delta
	_drift += _wind() * delta
	_splash_budget += SPLASHES_PER_SECOND * current_rain() / REFERENCE_RAIN * delta
	var view := _visible_rect()
	while _splash_budget >= 1.0:
		_splash_budget -= 1.0
		var x := randf_range(view.position.x, view.end.x)
		var surface := _surface_at(x)
		if surface > view.position.y and surface < view.end.y:
			Fx.splash(Vector2(x, surface))
	queue_redraw()


func _draw() -> void:
	var view := _visible_rect()
	var direction := Vector2(_wind(), 1.0).normalized()
	var side := Vector2(direction.y, -direction.x)
	var amount := current_rain()
	self_modulate.a = clampf(LIGHT_ALPHA_MIN + (1.0 - LIGHT_ALPHA_MIN) * amount / REFERENCE_RAIN, LIGHT_ALPHA_MIN, 1.0)
	for layer_index in LAYERS.size():
		var layer: Dictionary = LAYERS[layer_index]
		var vertex := _layer_start[layer_index]
		var speed: float = layer["speed"]
		var tail := direction * float(layer["length"])
		var half := side * float(layer["width"]) * 0.5
		var nearest := layer_index == LAYERS.size() - 1
		var seeds := _seeds[layer_index]
		var shift := Vector2(_drift * speed - view.position.x, _time * speed - view.position.y)
		var stride := 8 if nearest else 4
		var count := _visible_count(layer, amount)
		# 雨勢變小時，上一影格還畫著的那幾滴收成一點（不重新配置頂點）。
		for i in range(count, _shown[layer_index]):
			for corner in stride:
				_points[vertex + i * stride + corner] = Vector2.ZERO
		_shown[layer_index] = count
		for i in count:
			var p := Vector2(view.position.x + fposmod(seeds[i].x + shift.x, TILE_W), view.position.y + fposmod(seeds[i].y + shift.y, TILE_H))
			var surface := _surface_at(p.x)
			if p.y > surface:
				# 已經落地的雨滴不畫（四個頂點收在同一點），最近的一層改畫漣漪。
				for corner in (8 if nearest else 4):
					_points[vertex + corner] = p
				vertex += 8 if nearest else 4
				if nearest and surface != INF:
					_draw_ripple(p.x, surface, (p.y - surface) / speed)
				continue
			_points[vertex] = p - tail - half
			_points[vertex + 1] = p - tail + half
			_points[vertex + 2] = p + half
			_points[vertex + 3] = p - half
			vertex += 4
			if nearest:  # 近景雨滴的亮頭
				var head := direction * HEAD_SIZE
				var head_side := side * HEAD_SIZE
				_points[vertex] = p - head - head_side
				_points[vertex + 1] = p - head + head_side
				_points[vertex + 2] = p + head + head_side
				_points[vertex + 3] = p + head - head_side
				vertex += 4
	# 所有雨絲與亮頭合成一次繪製（每個頂點帶自己的顏色）。
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors)


## 落地漣漪：雨滴落地後 age 秒內，在落點畫一道向外擴散、漸淡的扁橢圓（沒有狀態，位置與時間全由雨滴本身推算）。
func _draw_ripple(x: float, surface: float, age: float) -> void:
	if age > RIPPLE_TIME:
		return
	var t := age / RIPPLE_TIME
	var radius := 1.5 + RIPPLE_RADIUS * t
	var color := Color(Palette.RAIN, RIPPLE_ALPHA * (1.0 - t))
	draw_set_transform(Vector2(x, surface), 0.0, Vector2(1.0, 0.28))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 12, color, 1.0)
	draw_set_transform(Vector2.ZERO)


func _surface_at(x: float) -> float:
	if surface_heights.is_empty():
		return INF
	var column := clampi(int(x / tile_size), 0, surface_heights.size() - 1)
	return surface_heights[column]


func _visible_rect() -> Rect2:
	var inverse := get_viewport().get_canvas_transform().affine_inverse()
	var size := get_viewport().get_visible_rect().size
	var top_left := inverse * Vector2.ZERO
	var bottom_right := inverse * size
	return Rect2(top_left, bottom_right - top_left)


static func _hash01(n: int) -> float:
	var h := (n * 374761393 + 668265263) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float(h % 10007) / 10007.0
