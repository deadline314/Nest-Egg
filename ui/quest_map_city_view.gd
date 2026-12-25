class_name QuestMapCityView
extends Control
## 世界地圖上的城市側面圖（NE-673）：只負責畫圖。沒去過的地方是暗的輪廓；第一次去過的，燈一盞一盞亮起來。
## 電話亭微微閃、麵攤冒煙、水面反光晃動；「減少閃爍」「減少介面動態」或低光影品質時全部停住。
## 名字、連線和選取由 QuestMapCanvas 畫在上面。

## 以下長度都是圖上的像素：四周融進背景的寬度、亮燈的地方往外暈開多少、選到的地方亮幾倍。
const EDGE := 14.0
const LIGHT_SPILL := 5.0
const CHOSEN_LIGHT := 1.7
const CHOSEN_SPILL := 1.5
## 一盞燈照亮的範圍。
const LAMP_REACH := 9.0
## 亮燈的節奏（秒）：頁面打開多久才開始、前後兩盞差多久、一盞閃幾下到全亮、燈都亮了之後整棟浮現多久。
const REVEAL_WAIT := 0.4
const LAMP_GAP := 0.32
const LAMP_TIME := 0.3
const HOUSE_TIME := 0.7
## 會動的東西每秒重畫幾次；亮燈時每影格畫。
const IDLE_FPS := 15.0
const WATER_STRIP := 3.0
const STEAM_PUFFS := 4

static var _puff: GradientTexture2D

var _city: CityMap
var _dark: Texture2D
var _lit: Texture2D
var _area := Rect2()
var _visited: Array[int] = []
var _chosen := -1
## 正在亮起來的地方 → 已經過了幾秒。
var _reveal: Dictionary[int, float] = {}
var _time := 0.0
var _idle := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## fresh：這次才第一次亮起來的地方。畫面重排時再呼叫一次不會打斷正在亮的燈。
func show_city(city: CityMap, area: Rect2, visited: Array[int], fresh: Array[int]) -> void:
	if city != _city:
		_city = city
		_dark = _picture(city.dark_path)
		_lit = _picture(city.lit_path)
		_reveal.clear()
	_area = area
	_visited = visited
	_chosen = -1
	if not UiFx.calm():
		for index in fresh:
			_reveal[index] = -REVEAL_WAIT
	queue_redraw()


func choose(index: int) -> void:
	_chosen = index
	queue_redraw()


func is_lighting_up() -> bool:
	return not _reveal.is_empty()


func _picture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
	if texture == null:
		push_error("[QuestMapCityView] 讀不到城市側面圖：%s" % path)
	return texture


func _process(delta: float) -> void:
	if _city == null or not is_visible_in_tree():
		return
	_time += delta
	for index: int in _reveal.keys():
		_reveal[index] += delta
		if _reveal[index] >= _reveal_time(index):
			_reveal.erase(index)
	_idle += delta
	if is_lighting_up() or (UiFx.flowing() and _idle >= 1.0 / IDLE_FPS):
		_idle = 0.0
		queue_redraw()


func _reveal_time(index: int) -> float:
	return _city.places[index]["lamps"].size() * LAMP_GAP + LAMP_TIME + HOUSE_TIME


func _draw() -> void:
	if _city == null:
		return
	if _dark == null or _lit == null:
		_draw_outlines()
		return
	_part(_dark, Rect2(Vector2.ZERO, _city.size), -EDGE)
	for index in _visited:
		_draw_visited(index)
	if _chosen >= 0:
		if _chosen in _visited:
			_part(_lit, _city.places[_chosen]["rect"], CHOSEN_SPILL, _house_light(_chosen), CHOSEN_LIGHT)
		else:
			_part(_dark, _city.places[_chosen]["rect"], CHOSEN_SPILL, 1.0, CHOSEN_LIGHT)
	if UiFx.flowing():
		for index in _visited:
			if not _reveal.has(index):
				_draw_motion(_city.places[index])


func _draw_visited(index: int) -> void:
	if _reveal.has(index):
		var lamps: PackedVector2Array = _city.places[index]["lamps"]
		for i in lamps.size():
			var age := (_reveal[index] - i * LAMP_GAP) / LAMP_TIME
			_part(_lit, Rect2(lamps[i], Vector2.ZERO).grow(LAMP_REACH * 0.4), LAMP_REACH, _lamp_light(age))
	_part(_lit, _city.places[index]["light"], LIGHT_SPILL, _house_light(index))


## 燈亮起來的樣子：先閃一下、暗掉，再慢慢亮滿。
static func _lamp_light(age: float) -> float:
	if age <= 0.0:
		return 0.0
	return 0.7 if age < 0.2 else 0.1 if age < 0.4 else smoothstep(0.4, 1.0, age)


func _house_light(index: int) -> float:
	return smoothstep(0.0, HOUSE_TIME, _reveal[index] - _reveal_time(index) + HOUSE_TIME) if _reveal.has(index) else 1.0


func _draw_motion(place: Dictionary) -> void:
	var flicker: Rect2 = place["flicker"]
	if flicker.has_area():
		# 平常只有一點點起伏，隔幾秒暗一下。
		var dip := 0.22 if fmod(_time, 5.3) < 0.09 or absf(fmod(_time, 5.3) - 0.22) < 0.05 else 0.0
		_part(_dark, flicker, 2.0, 0.05 + 0.04 * sin(_time * 7.0) + dip)
	var light: Rect2 = place["light"]
	var y := maxf(_city.water, light.position.y)
	while _city.water > 0.0 and y + WATER_STRIP <= minf(light.end.y, _city.size.y - EDGE):
		var sway := Vector2(sin(_time * 1.3 + y * 0.8) * 0.8, 0.0)
		_strip(Rect2(light.position.x, y, light.size.x, WATER_STRIP), sway, 1.12 + 0.18 * sin(_time * 0.9 + y * 1.7 + light.position.x))
		y += WATER_STRIP
	var steam: Vector2 = place["steam"]
	if steam != Vector2.ZERO:
		for i in STEAM_PUFFS:
			var life := fposmod(_time * 0.22 + float(i) / STEAM_PUFFS, 1.0)
			var at := steam + Vector2(sin(life * 5.0 + i * 1.9) * 1.6, -9.0 * life)
			var spot := Rect2(at, Vector2.ZERO).grow(1.6 + 3.2 * life)
			draw_texture_rect(_puff_texture(), Rect2(_area.position + spot.position * _factor(), spot.size * _factor()), false, Color(0.92, 0.94, 1.0, 0.24 * sin(PI * life)))


static func _puff_texture() -> GradientTexture2D:
	if _puff == null:
		_puff = GradientTexture2D.new()
		_puff.width = 32
		_puff.height = 32
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.gradient = Gradient.new()
		_puff.gradient.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	return _puff


## 還沒有圖或讀不到：只畫輪廓，照樣能用。
func _draw_outlines() -> void:
	for index in _city.places.size():
		var place: Rect2 = _city.places[index]["rect"]
		draw_rect(Rect2(_area.position + place.position * _factor(), place.size * _factor()),
			UiStyle.color(&"panel").lerp(UiStyle.color(&"line"), (0.35 if index in _visited else 0.1) + (0.2 if index == _chosen else 0.0)))


func _factor() -> float:
	return _area.size.x / _city.size.x


## 亮燈圖的一條橫帶，取圖的位置挪一點點，看起來像水在晃。
func _strip(area: Rect2, sway: Vector2, light: float) -> void:
	var pixels := _lit.get_size() / _city.size
	draw_texture_rect_region(_lit, Rect2(_area.position + area.position * _factor(), area.size * _factor()),
		Rect2((area.position + sway) * pixels, area.size * pixels), Color(light, light, light, 0.85))


## 畫圖的其中一塊，邊緣漸淡：feather 為正往外淡出（燈光暈開）、為負往內淡出（整張圖融進背景）。
func _part(picture: Texture2D, area: Rect2, feather: float, alpha := 1.0, light := 1.0) -> void:
	if alpha <= 0.0:
		return
	var outer := area.grow(maxf(0.0, feather)).intersection(Rect2(Vector2.ZERO, _city.size))
	var inner := area.grow(minf(0.0, feather))
	var xs := [outer.position.x, inner.position.x, inner.end.x, outer.end.x]
	var ys := [outer.position.y, inner.position.y, inner.end.y, outer.end.y]
	for row in 3:
		for column in 3:
			var points := PackedVector2Array()
			var spots := PackedVector2Array()
			var colors := PackedColorArray()
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := column + corner.x
				var y := row + corner.y
				var at := Vector2(xs[x], ys[y])
				points.append(_area.position + at * _factor())
				spots.append(at / _city.size)
				colors.append(Color(light, light, light, alpha if x in [1, 2] and y in [1, 2] else 0.0))
			if absf(points[2].x - points[0].x) > 0.01 and absf(points[2].y - points[0].y) > 0.01:
				draw_primitive(points, colors, spots, picture)
