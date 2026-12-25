class_name QuestMapCityView
extends Control
## 世界地圖上的城市示意圖（NE-673）：只負責畫方塊、地面和水。去過的是實線、所在的換顏色、沒去過的是虛線；
## 第一次去過的，外框一筆畫起來。水面慢慢動；「減少閃爍」「減少介面動態」或低光影品質時停住。
## 名字、連線和選取由 QuestMapCanvas 畫在上面。

## 頁面打開多久才開始畫、一個外框畫多久（秒）。
const REVEAL_WAIT := 0.4
const REVEAL_TIME := 0.7
## 水會動時每秒重畫幾次；畫外框時每影格畫。
const IDLE_FPS := 15.0
## 斜屋頂的高度與右邊高出來的那一階（示意圖上的長度）。
const GABLE := 8.0
const STEP := Vector2(0.45, 11.0)
const WAVE := Vector2(11.0, 2.0)
const WAVE_ROWS := 2

var _city: CityMap
var _area := Rect2()
var _visited: Array[int] = []
var _here := -1
var _chosen := -1
## 每個地方的外框（畫面座標，頭尾相接）。
var _outlines: Array[PackedVector2Array] = []
## 正在畫外框的地方 → 已經過了幾秒。
var _reveal: Dictionary[int, float] = {}
var _time := 0.0
var _idle := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true


## here：所在的地方；fresh：這次才第一次去過的地方。畫面重排時再呼叫一次不會打斷正在畫的外框。
func show_city(city: CityMap, area: Rect2, visited: Array[int], here: int, fresh: Array[int]) -> void:
	if city != _city:
		_city = city
		_reveal.clear()
	_area = area
	_visited = visited
	_here = here
	_chosen = -1
	_outlines.clear()
	for place in city.places:
		_outlines.append(_on_screen(outline(place["rect"], place["shape"])))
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


func _process(delta: float) -> void:
	if _city == null or not is_visible_in_tree():
		return
	_time += delta
	for index: int in _reveal.keys():
		_reveal[index] += delta
		if _reveal[index] >= REVEAL_TIME:
			_reveal.erase(index)
	_idle += delta
	if is_revealing() or (not _city.water.is_empty() and UiFx.flowing() and _idle >= 1.0 / IDLE_FPS):
		_idle = 0.0
		queue_redraw()


func _draw() -> void:
	if _city == null:
		return
	var muted := UiStyle.color(&"muted")
	if not _city.ground.is_empty():
		draw_polyline(_on_screen(PackedVector2Array([Vector2(_city.ground[0], _city.ground[2]), Vector2(_city.ground[1], _city.ground[2])])), Color(muted, 0.5), 1.0, true)
	if not _city.water.is_empty():
		_draw_water(Color(muted, 0.55))
	for index in _outlines.size():
		_draw_place(index)


func _draw_place(index: int) -> void:
	var points := _outlines[index]
	var chosen := 0.12 if index == _chosen else 0.0
	var drawn := smoothstep(0.0, REVEAL_TIME, _reveal[index]) if _reveal.has(index) else 1.0 if index in _visited else 0.0
	var color := QuestMapCanvas.HERE if index == _here else UiStyle.color(&"data")
	draw_colored_polygon(points.slice(0, -1), Color(color if drawn > 0.0 else UiStyle.color(&"muted"), (0.2 if index == _here else 0.12) * drawn + 0.03 + chosen))
	if drawn < 1.0:
		for i in points.size() - 1:
			draw_dashed_line(points[i], points[i + 1], Color(UiStyle.color(&"muted"), 0.55 + chosen * 2.0), 1.0, 4.0, true, true)
	if drawn > 0.0:
		draw_polyline(part_of(points, drawn), color, 1.5 if index == _here else 1.0, true)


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
		var drift := sin(_time * 0.8 + row * 2.0) * 2.0
		var x := _city.water[0] + row * WAVE.x * 0.5 + drift
		var points := PackedVector2Array()
		while x + WAVE.x <= right:
			for i in 6:
				points.append(Vector2(x + WAVE.x * i / 6.0, _city.water[2] + row * 6.0 - sin(PI * i / 6.0) * WAVE.y))
			x += WAVE.x
		if points.size() > 1:
			draw_polyline(_on_screen(points), color, 1.0, true)
