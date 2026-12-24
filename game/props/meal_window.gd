class_name MealWindow
extends Node2D
## 遞餐窗（NE-588）：牆上一個小窗，燈亮就是有人在等。拉門往上收，兩隻手捧著空碗伸到檯面上；看不到臉，也沒有名字。
## 節點原點是檯面中央。

enum Stage { DARK, OPENING, OPEN }

const FRAME := Vector2(37.0, 29.5)
## 開口在窗框圖裡的範圍（圖的比例）。
const HOLE := Rect2(0.146, 0.182, 0.704, 0.615)
## 小燈在窗框圖裡的位置（圖的比例）。
const LAMP_AT := Vector2(0.491, 0.133)
## 大小以凜的頭高（約 6.7）為準：手掌長約 0.7 個頭高，碗口寬約 0.7 個頭高。
const BOWL_WIDTH := 4.9
## 碗底離檯面中央多高：擱在窗台上面。
const BOWL_REST := 1.5
const LAMP_LIT := Color("ffcf87")
const OPEN_SECONDS := 0.5

## 每張手的圖裡，碗口在哪裡（圖的比例：中心、半徑）與整張圖畫多寬；沒有登記就用預設。
const MOUTHS := {
	"old": [Vector2(0.481, 0.7), Vector2(0.165, 0.265), 12.6],
	"iv": [Vector2(0.498, 0.77), Vector2(0.145, 0.2), 14.6],
	"young": [Vector2(0.503, 0.71), Vector2(0.145, 0.26), 15.4],
	"bowl": [Vector2(0.497, 0.385), Vector2(0.43, 0.32), BOWL_WIDTH],
}

## 粥的圖一張鋪多寬（世界像素）；比最大的鍋口寬，貼圖才不用重複。
const PORRIDGE_SPAN := 15.0

static var _cache := {}

var person: Dictionary = {}
var stage := Stage.DARK
var taken := false
## 不肯勻的人把碗往回收過一次，之後不再問。
var keeps := false
var amount := 0.0
## 芷姐把這一碗往裡推：正的是她捧出來一點，負的是推進去。
var handed := 0.0

var _goal := 0
var _open := 0.0
var _out := 0.0
var _reach := 0.0
var _shake := 0.0
var _time := 0.0
var _hands: Sprite2D
var _front: Node2D
var _lamp: Node2D


static func art(id: String) -> Texture2D:
	if not _cache.has(id):
		_cache[id] = RigLibrary.optional_texture(MealRound.ART % id)
		if _cache[id] == null:
			push_error("[MealWindow] 缺少圖片 %s" % (MealRound.ART % id))
	return _cache[id]


## 用粥的圖填滿一塊形狀；缺圖就填單色。origin 是圖的中心貼在哪裡（同一碗粥要用同一點，米粒才不會跳）。
static func fill(on: CanvasItem, shape: PackedVector2Array, origin: Vector2, tone := Color.WHITE) -> void:
	if shape.size() < 3 or Geometry2D.triangulate_polygon(shape).is_empty():
		return
	var picture := art("porridge")
	if picture == null:
		on.draw_colored_polygon(shape, MealRound.PORRIDGE * tone)
		return
	var uv := PackedVector2Array()
	for point in shape:
		uv.append((point - origin) / PORRIDGE_SPAN + Vector2(0.5, 0.5))
	on.draw_colored_polygon(shape, tone, uv, picture)


## 粥面：share 是滿的程度，depth 是從滿到空往下沉多少，least 是快空時還剩多寬；被容器前緣擋住的部分不畫。
static func draw_surface(on: CanvasItem, mouth: Vector2, radius: Vector2, share: float, depth: float, tilt := 0.0, least := 0.72) -> void:
	if share <= 0.0:
		return
	var rim := PackedVector2Array()
	var edge := PackedVector2Array()
	var inner := PackedVector2Array()
	var shrink := lerpf(least, 1.0, share)
	var top := mouth + Vector2(0.0, (1.0 - share) * depth)
	for i in 28:
		var angle := TAU * i / 28.0
		var dir := Vector2.from_angle(angle) * radius
		var uneven := 1.0 + (0.035 * sin(angle * 3.0 + 1.0) + 0.025 * sin(angle * 5.0)) * (1.0 - share * 0.6)   # 濃粥的邊不是正圓
		rim.append(mouth + dir)
		edge.append(top + (dir * shrink * uneven).rotated(tilt))
		inner.append(top + (dir * shrink * uneven * 0.92).rotated(tilt) + Vector2(0.0, radius.y * 0.05))
	for shape in Geometry2D.intersect_polygons(rim, edge):   # 貼著容器的一圈在陰影裡
		fill(on, shape, top, Color(0.7, 0.68, 0.64))
	for shape in Geometry2D.intersect_polygons(rim, inner):
		fill(on, shape, top)
	edge.append(edge[0])
	for line in Geometry2D.intersect_polyline_with_polygon(edge, rim):   # 邊緣柔一點，不要鋸齒
		on.draw_polyline(line, MealRound.PORRIDGE * Color(0.7, 0.68, 0.64), radius.y * 0.05, true)
	if share > 0.12:
		var shine := PackedVector2Array()
		for i in 9:
			shine.append(top + (Vector2.from_angle(lerpf(PI * 1.15, PI * 1.5, i / 8.0)) * radius * shrink * 0.7).rotated(tilt))
		for line in Geometry2D.intersect_polyline_with_polygon(shine, rim):  # 快見底時不能亮到鍋子外面
			on.draw_polyline(line, Color(1, 1, 1, 0.16), radius.y * 0.12, true)


func is_empty_room() -> bool:
	return str(person.get("hands", "")) == ""


func is_ready() -> bool:
	return stage == Stage.OPEN and _out >= 1.0


func bowl_mouth() -> Vector2:
	var id := _art_id()
	var place: Array = MOUTHS.get(id, MOUTHS["bowl"])
	var size := _hands_size()
	var at: Vector2 = (place[0] as Vector2) - Vector2(0.5, 0.5)
	if bool(person.get("flip", false)):
		at.x = -at.x
	return _hands.global_position + at * size


func bowl_radius() -> Vector2:
	return ((MOUTHS.get(_art_id(), MOUTHS["bowl"]) as Array)[1] as Vector2) * _hands_size()


func _art_id() -> String:
	return "bowl" if is_empty_room() else str(person["hands"])


func _hands_size() -> Vector2:
	var texture := art(_art_id() if is_empty_room() else "hands_" + _art_id())
	var width := float((MOUTHS.get(_art_id(), MOUTHS["bowl"]) as Array)[2])
	return Vector2(width, width * texture.get_height() / texture.get_width()) if texture != null else Vector2(width, width * 0.7)


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.PROPS + 1
	_hands = Sprite2D.new()
	add_child(_hands)
	if not person.is_empty():
		_hands.texture = art(_art_id() if is_empty_room() else "hands_" + _art_id())
		if _hands.texture != null:
			_hands.scale = _hands_size() / _hands.texture.get_size()
		_hands.flip_h = bool(person.get("flip", false))
	_front = Node2D.new()
	_front.draw.connect(_draw_front)
	add_child(_front)
	_lamp = Node2D.new()
	_lamp.position = Vector2(-FRAME.x * 0.5, -FRAME.y + 3.5) + LAMP_AT * FRAME
	_lamp.draw.connect(_draw_lamp)
	add_child(_lamp)
	LightKit.mark_emissive(_lamp)
	_show()


func open() -> void:
	stage = Stage.OPENING


## 直接擺成送過的樣子（讀檔、已經送完）；amount 0 是碗收走了，燈還亮著。
func settle(given: int) -> void:
	stage = Stage.OPEN
	taken = true
	_open = 1.0 if given > 0 else 0.0
	_out = 1.0 if given > 0 else 0.0
	_goal = given
	amount = given
	if is_node_ready():
		_show()


func pour(given: int) -> void:
	_goal = given
	_reach = 1.0


func take() -> void:
	taken = true


func refuse() -> void:
	keeps = true
	_shake = 1.0


func _physics_process(delta: float) -> void:
	if stage == Stage.DARK or (stage == Stage.OPEN and _open <= 0.0):
		return
	_time += delta
	if stage == Stage.OPENING:
		_open = minf(1.0, _open + delta / OPEN_SECONDS)
		if _open >= 1.0:
			_out = minf(1.0, _out + delta * 3.2)
			if _out >= 1.0:
				stage = Stage.OPEN
	amount = move_toward(amount, float(_goal), delta * 7.0)
	_reach = move_toward(_reach, 0.0, delta * 3.0)
	_shake = move_toward(_shake, 0.0, delta * 1.6)
	_show()


func _show() -> void:
	_hands.visible = _out > 0.0
	# 從暗處伸出來；粥倒進來時碗往下沉一點，收下之後捧近一些，不肯勻的人往回縮。
	var ease_out := smoothstep(0.0, 1.0, _out)
	var pulled := (0.8 if taken else 0.0) + _shake * 1.4
	var sway := sin(_time * 1.3 + position.x) * 0.15
	_hands.position = Vector2(sin(_shake * 18.0) * _shake * 0.6, -_hands_size().y * 0.5 - BOWL_REST + sway - (1.0 - ease_out) * 5.0 - pulled + _reach * 0.4 + handed)
	_hands.modulate = Color(0.12, 0.13, 0.17).lerp(Color.WHITE, ease_out * (0.86 if taken else 1.0))
	queue_redraw()
	_front.queue_redraw()
	_lamp.queue_redraw()


func _hole() -> Rect2:
	var top := Vector2(-FRAME.x * 0.5, -FRAME.y + 3.5)
	return Rect2(top + HOLE.position * FRAME, HOLE.size * FRAME)


## 手的後面：窗裡的暗處與一點暖光。
func _draw() -> void:
	var hole := _hole()
	draw_rect(hole, Color("0d1016"))
	var frame := art("hatch")
	if frame != null:   # 檯面在手的後面
		var box := Rect2(Vector2(-FRAME.x * 0.5, -FRAME.y + 3.5), FRAME)
		var sill := Rect2(0.0, HOLE.end.y, 1.0, 1.0 - HOLE.end.y)
		draw_texture_rect_region(frame, Rect2(box.position + sill.position * box.size, sill.size * box.size), Rect2(sill.position * frame.get_size(), sill.size * frame.get_size()))
	if _lit():
		var glow := Color("6b4a2c")
		draw_polygon(PackedVector2Array([hole.position, hole.position + Vector2(hole.size.x, 0.0), hole.end, Vector2(hole.position.x, hole.end.y)]),
			PackedColorArray([Color(glow, 0.15), Color(glow, 0.15), Color(glow, 0.75), Color(glow, 0.75)]))


## 窗上的小燈：亮起來時往下照出一小片，不做強光。
func _draw_lamp() -> void:
	if not _lit():
		_lamp.draw_circle(Vector2.ZERO, 1.7, Color("15181d"))
		_lamp.draw_circle(Vector2.ZERO, 1.2, Color("3a342c"))
		return
	_lamp.draw_texture_rect(LightKit.soft_texture(), Rect2(-32.0, -32.0, 64.0, 64.0), false, Color(LAMP_LIT, 0.13))
	_lamp.draw_circle(Vector2.ZERO, 1.7, LAMP_LIT.darkened(0.25))
	_lamp.draw_circle(Vector2(0.0, -0.2), 1.1, LAMP_LIT.lightened(0.45))


func _lit() -> bool:
	return stage != Stage.DARK


func _draw_front() -> void:
	if _out > 0.0 and _hands.texture != null:
		var radius := bowl_radius()   # 碗口朝著看的人：粥是碗底的一圈，越多越靠近碗口
		draw_surface(_front, _front.to_local(bowl_mouth()), radius, amount / 8.0, radius.y * 0.3, 0.0, 0.5)
		if not is_empty_room():   # 手臂從窗裡的暗處伸出來
			var hole := _hole()
			var solid := _hands.position.y - _hands_size().y * 0.5 + 0.3
			var dark := Color("0d1016")
			_front.draw_rect(Rect2(hole.position, Vector2(hole.size.x, maxf(0.0, solid - hole.position.y))), dark)
			# HDR 是線性混色，透明度要降得慢，袖子才看得出是一路暗進去的。
			var bands := [[0.0, 1.0], [0.8, 0.97], [2.1, 0.8], [3.4, 0.4], [4.8, 0.0]]
			var from := maxf(solid, hole.position.y)
			for i in bands.size() - 1:
				var top: float = from + bands[i][0]
				var end: float = from + bands[i + 1][0]
				var a := Color(dark, bands[i][1])
				var b := Color(dark, bands[i + 1][1])
				_front.draw_primitive(PackedVector2Array([Vector2(hole.position.x, top), Vector2(hole.end.x, top), Vector2(hole.end.x, end), Vector2(hole.position.x, end)]), PackedColorArray([a, a, b, b]), PackedVector2Array())
	var frame := art("hatch")
	if frame == null:
		return
	var box := Rect2(Vector2(-FRAME.x * 0.5, -FRAME.y + 3.5), FRAME)
	var size := frame.get_size()
	# 窗框四邊；中間那塊是拉門，往上收進框裡。
	for part: Rect2 in [Rect2(0, 0, 1, HOLE.position.y), Rect2(0, HOLE.position.y, HOLE.position.x, HOLE.size.y),
			Rect2(HOLE.end.x, HOLE.position.y, 1.0 - HOLE.end.x, HOLE.size.y)]:
		_front.draw_texture_rect_region(frame, Rect2(box.position + part.position * box.size, part.size * box.size), Rect2(part.position * size, part.size * size))
	if _open < 1.0:
		var left := HOLE.size.y * (1.0 - _open)
		var part := Rect2(HOLE.position.x, HOLE.end.y - left, HOLE.size.x, left)
		_front.draw_texture_rect_region(frame, Rect2(box.position + HOLE.position * box.size, part.size * box.size), Rect2(part.position * size, part.size * size))
