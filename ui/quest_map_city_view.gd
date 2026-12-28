class_name QuestMapCityView
extends Control
## 世界地圖上的城市示意圖（NE-673）：畫地面、水、路和每個地方的線稿。去過的是實線、所在的換顏色、只知道有的是斷斷續續的線、不知道的不畫；
## 第一次去過的，由下往上畫起來一次；路上有一點光走向目標（「減少閃爍」「減少介面動態」時都停住）。
## 沒有線稿的地方畫成方塊。名字和選取由 QuestMapCanvas 放在上面。

## 頁面打開多久才開始畫、一個外框畫多久（秒）。
const REVEAL_WAIT := 0.4
const REVEAL_TIME := 0.7
## 斜屋頂的高度與右邊高出來的那一階（示意圖上的長度）。
const GABLE := 8.0
const STEP := Vector2(0.45, 11.0)
## 填色只有淡淡一層（畫面以線性色彩混合，看起來比數字亮很多）。
const FILL := 0.02
const FILL_HERE := 0.055
const FILL_KNOWN := 0.004
const WAVE := Vector2(11.0, 1.5)
const WAVE_ROWS := 3
## 線稿一張三格：去過的線、只知道有的線、底色。
enum Frame { LINES, KNOWN, BODY }
const FRAMES := 3.0
const RIN := preload("res://art/city_map/rin.webp")
## 凜的圖有多大、腳底在圖上哪裡（示意圖上的長度）。
const RIN_SIZE := Vector2(14.0, 18.0)
const RIN_FEET := Vector2(7.0, 17.0)
## 手畫的路：每隔多遠一點、飄多少。
const STEP_LENGTH := 5.0
const DRIFT := 0.35
## 路上的光：一秒走多遠、尾巴多長、走完停多久。
const LIGHT_SPEED := 70.0
const LIGHT_TAIL := 34.0
const LIGHT_PIECES := 8
const LIGHT_REST := 1.6
## 所在的地方背後那片光多大（倍）、一次明暗多久（秒）。
const HALO := Vector2(1.5, 2.4)
const BREATH := 3.2

var _city: CityMap
var _area := Rect2()
var _shown: Array[int] = []
var _visited: Array[int] = []
var _here := -1
var _chosen := -1
## 每個地方的外框（畫面座標，頭尾相接）。
var _outlines: Array[PackedVector2Array] = []
## 每個地方的線稿，沒有就是 null。
var _art: Array[Texture2D] = []
var _roads: Array[PackedVector2Array] = []
var _road_colors: PackedColorArray = []
var _routes: Array[PackedVector2Array] = []
var _halo := TextureRect.new()
var _light := Control.new()
var _time := 0.0
## 正在畫外框的地方 → 已經過了幾秒。
var _reveal: Dictionary[int, float] = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo.show_behind_parent = true
	_halo.stretch_mode = TextureRect.STRETCH_SCALE
	_halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_halo.texture = _soft_spot()
	add_child(_halo)
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light.draw.connect(_draw_light)
	add_child(_light)


static func _soft_spot() -> GradientTexture2D:
	var spot := GradientTexture2D.new()
	spot.gradient = Gradient.new()
	spot.gradient.set_color(0, Color.WHITE)
	spot.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	spot.gradient.add_point(0.4, Color(1.0, 1.0, 1.0, 0.42))
	spot.gradient.add_point(0.7, Color(1.0, 1.0, 1.0, 0.1))
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.width = 128
	spot.height = 128
	return spot


## here：所在的地方；fresh：這次才第一次去過的地方；roads、road_colors：路（已經是畫面座標）；routes：光走的路（示意圖座標）。
## 畫面重排時再呼叫一次不會打斷正在畫的外框。
func show_city(city: CityMap, area: Rect2, shown: Array[int], visited: Array[int], here: int, fresh: Array[int], roads: Array[PackedVector2Array], road_colors: PackedColorArray, routes: Array[PackedVector2Array]) -> void:
	if city != _city:
		_city = city
		_reveal.clear()
	_area = area
	_shown = shown
	_visited = visited
	_here = here
	_chosen = -1
	_outlines.clear()
	_art.clear()
	for place in city.places:
		_outlines.append(_on_screen(outline(place["rect"], place["shape"])))
		var picture: Texture2D = null
		if not str(place["art"]).is_empty():
			picture = RigLibrary.optional_texture(place["art"])
			if picture == null:
				push_error("[QuestMapCityView] 讀不到 %s 的線稿 %s，改畫方塊" % [place["id"], place["art"]])
		_art.append(picture)
	_roads.clear()
	for i in roads.size():
		_roads.append(drift(roads[i], i))
	_road_colors = road_colors.duplicate()
	_routes.clear()
	for route in routes:
		_routes.append(_on_screen(route.duplicate()))
	_halo.visible = here >= 0
	if here >= 0:
		var factor := area.size.x / city.size.x
		var rect: Rect2 = city.places[here]["rect"]
		_halo.size = Vector2(maxf(rect.size.x, 70.0) * HALO.x, clampf(rect.size.y, 44.0, 70.0) * HALO.y) * factor
		_halo.position = area.position + (Vector2(rect.get_center().x, rect.end.y - minf(rect.size.y, 60.0) * 0.5)) * factor - _halo.size * 0.5
		_halo.modulate = Color(QuestMapCanvas.HERE, _breath())
	_light.queue_redraw()
	if not UiFx.calm():
		for index in fresh:
			_reveal[index] = -REVEAL_WAIT
	queue_redraw()


func choose(index: int) -> void:
	_chosen = index
	queue_redraw()


func is_revealing() -> bool:
	return not _reveal.is_empty()


## 方塊的外框，從左上順時針繞一圈回到起點。
static func outline(rect: Rect2, shape: String) -> PackedVector2Array:
	var points := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y)])
	match shape:
		"gable":
			points = PackedVector2Array([rect.position + Vector2(0.0, GABLE), Vector2(rect.get_center().x, rect.position.y), Vector2(rect.end.x, rect.position.y + GABLE)])
		"step":
			var corner := rect.position + Vector2(rect.size.x * STEP.x, 0.0)
			points = PackedVector2Array([rect.position + Vector2(0.0, STEP.y), corner + Vector2(0.0, STEP.y), corner, Vector2(rect.end.x, rect.position.y)])
	points.append_array([rect.end, Vector2(rect.position.x, rect.end.y), points[0]])
	return points


func _on_screen(points: PackedVector2Array) -> PackedVector2Array:
	var factor := _area.size.x / _city.size.x
	for i in points.size():
		points[i] = _area.position + points[i] * factor
	return points


## 手畫的線：每隔一小段一點，慢慢飄；頭尾不動。
static func drift(points: PackedVector2Array, seed_value: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var walked := seed_value * 37.0
	for i in points.size() - 1:
		var along := points[i + 1] - points[i]
		var count := maxi(1, int(along.length() / STEP_LENGTH))
		var side := along.normalized().orthogonal()
		for k in count:
			var at := walked + along.length() * k / count
			result.append(points[i] + along * k / count + side * (DRIFT * (sin(at * 0.09) + 0.6 * sin(at * 0.23 + seed_value)) if i + k > 0 else 0.0))
		walked += along.length()
	result.append(points[-1])
	return result


func _breath() -> float:
	return 0.3 + (0.0 if UiFx.calm() else 0.07 * sin(_time * TAU / BREATH))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not UiFx.calm():
		_time += delta
		_halo.modulate.a = _breath()
		if not _routes.is_empty():
			_light.queue_redraw()
	if _reveal.is_empty():
		return
	for index: int in _reveal.keys():
		_reveal[index] += delta
		if _reveal[index] >= REVEAL_TIME:
			_reveal.erase(index)
	queue_redraw()


func _draw() -> void:
	if _city == null:
		return
	var muted := UiStyle.color(&"muted")
	if not _city.ground.is_empty():
		draw_polyline(_on_screen(PackedVector2Array([Vector2(_city.ground[0], _city.ground[2]), Vector2(_city.ground[1], _city.ground[2])])), Color(muted, 0.5), 1.0, true)
	if not _city.water.is_empty():
		_draw_water(Color(muted, 0.55))
	for i in _roads.size():
		_draw_road(_roads[i], _road_colors[i])
	for index in _shown:
		if _art[index] == null:
			_draw_place(index)
		else:
			_draw_art(index)
	for i in _roads.size():
		if _road_colors[i] == QuestMapCanvas.WORLD_BLOCKED:
			_draw_cross(_roads[i])
	if _here >= 0 and _art[_here] != null:
		var factor := _area.size.x / _city.size.x
		draw_texture_rect(RIN, Rect2(_area.position + ((_city.places[_here]["rin"] as Vector2) - RIN_FEET) * factor, RIN_SIZE * factor), false, Color(1.0, 0.92, 0.95))


## 過得去的路是一筆實線；過不去的是紅色長虛線，還沒確認的是斷斷續續的淡線。
func _draw_road(points: PackedVector2Array, color: Color) -> void:
	if color == QuestMapCanvas.WORLD_OPEN:
		draw_polyline(points, Color(color, color.a * 0.25), 1.8, true)
		draw_polyline(points, color, 1.1, true)
		return
	var blocked := color == QuestMapCanvas.WORLD_BLOCKED
	for i in points.size() - 1:
		if (i % 3 != 2) if blocked else ((i * 7) % 5 != 0):
			draw_line(points[i], points[i + 1], color, 1.1 if blocked else 0.7, true)


## 過不去的叉，放在路的正中間。
func _draw_cross(points: PackedVector2Array) -> void:
	var middle := part_of(points, 0.5)[-1]
	draw_circle(middle, 5.0, UiStyle.color(&"panel").darkened(0.5))
	for side: float in [-1.0, 1.0]:
		draw_polyline(drift(PackedVector2Array([middle + Vector2(-3.6, -3.6 * side), middle + Vector2(3.6, 3.6 * side)]), 3), QuestMapCanvas.WORLD_BLOCKED, 1.8, true)


func _draw_art(index: int) -> void:
	var chosen := index == _chosen
	var drawn := smoothstep(0.0, REVEAL_TIME, _reveal[index]) if _reveal.has(index) else 1.0 if index in _visited else 0.0
	if drawn < 1.0:
		_draw_frame(index, Frame.KNOWN, 0.0, 1.0 - drawn, Color(UiStyle.color(&"muted"), 1.0 if chosen else 0.72))
	if drawn > 0.0:
		var color := QuestMapCanvas.HERE if index == _here else UiStyle.color(&"data")
		_draw_frame(index, Frame.BODY, 1.0 - drawn, 1.0, Color.WHITE)
		_draw_frame(index, Frame.LINES, 1.0 - drawn, 1.0, color)
		if chosen:
			_draw_frame(index, Frame.LINES, 1.0 - drawn, 1.0, color, Vector2(0.4, 0.3))


## 畫線稿的一格，只畫 top～bottom（0～1）這一段。
func _draw_frame(index: int, frame: Frame, top: float, bottom: float, color: Color, shift := Vector2.ZERO) -> void:
	var picture := _art[index]
	var cell := Vector2(picture.get_width() / FRAMES, picture.get_height())
	var rect: Rect2 = _city.places[index]["art_rect"]
	var factor := _area.size.x / _city.size.x
	draw_texture_rect_region(picture, Rect2(_area.position + (rect.position + Vector2(0.0, rect.size.y * top)) * factor + shift, Vector2(rect.size.x, rect.size.y * (bottom - top)) * factor),
			Rect2(cell.x * frame, cell.y * top, cell.x, cell.y * (bottom - top)), color)


## 路上的光：頭最亮，尾巴慢慢暗。
func _draw_light() -> void:
	if UiFx.calm():
		return
	for route in _routes:
		var length := 0.0
		for i in route.size() - 1:
			length += route[i].distance_to(route[i + 1])
		var head := fmod(_time * LIGHT_SPEED, length + LIGHT_TAIL + LIGHT_REST * LIGHT_SPEED)
		for i in LIGHT_PIECES:
			var share := (i + 1.0) / LIGHT_PIECES
			var from := head - LIGHT_TAIL * (1.0 - float(i) / LIGHT_PIECES)
			var to := head - LIGHT_TAIL * (1.0 - share)
			if to > 0.0 and from < length:
				_light.draw_line(_at(route, maxf(from, 0.0)), _at(route, minf(to, length)), Color(0.88, 1.0, 0.94, share * share * 0.9), 0.8 + share * 0.9, true)
		if head < length:
			_light.draw_circle(_at(route, head), 1.4, Color.WHITE, true, -1.0, true)


## 沿著折線走 distance 之後在哪裡。
static func _at(points: PackedVector2Array, distance: float) -> Vector2:
	for i in points.size() - 1:
		var step := points[i].distance_to(points[i + 1])
		if step >= distance:
			return points[i].move_toward(points[i + 1], distance)
		distance -= step
	return points[-1]


func _draw_place(index: int) -> void:
	var points := _outlines[index]
	var chosen := index == _chosen
	var width := (1.5 if index == _here else 1.0) + (1.0 if chosen else 0.0)
	var drawn := smoothstep(0.0, REVEAL_TIME, _reveal[index]) if _reveal.has(index) else 1.0 if index in _visited else 0.0
	var color := QuestMapCanvas.HERE if index == _here else UiStyle.color(&"data")
	draw_colored_polygon(points.slice(0, -1), Color(color if drawn > 0.0 else UiStyle.color(&"muted"), (FILL_HERE if index == _here else FILL) * drawn + FILL_KNOWN + (FILL if chosen else 0.0)))
	if drawn < 1.0:
		for i in points.size() - 1:
			draw_dashed_line(points[i], points[i + 1], Color(UiStyle.color(&"muted"), 0.8 if chosen else 0.55), width, 4.0, true, true)
	if drawn > 0.0:
		draw_polyline(part_of(points, drawn), color, width, true)


## 折線的前一段：share 是 0～1。
static func part_of(points: PackedVector2Array, share: float) -> PackedVector2Array:
	if share >= 1.0:
		return points
	var length := 0.0
	for i in points.size() - 1:
		length += points[i].distance_to(points[i + 1])
	var left := length * share
	var result := PackedVector2Array([points[0]])
	for i in points.size() - 1:
		var step := points[i].distance_to(points[i + 1])
		if step >= left:
			result.append(points[i].move_toward(points[i + 1], left))
			break
		left -= step
		result.append(points[i + 1])
	return result


func _draw_water(color: Color) -> void:
	var right := _city.water[1]
	for row in WAVE_ROWS:
		var x := _city.water[0] + row * WAVE.x * 0.5
		var points := PackedVector2Array()
		while x + WAVE.x <= right:
			for i in 6:
				points.append(Vector2(x + WAVE.x * i / 6.0, _city.water[2] + row * 6.0 - sin(PI * i / 6.0) * WAVE.y))
			x += WAVE.x
		if points.size() > 1:
			draw_polyline(_on_screen(points), color, 0.7, true)
