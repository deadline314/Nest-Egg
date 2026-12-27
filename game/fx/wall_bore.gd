class_name WallBore
extends Node2D
## 軌道槍打穿貨櫃時鐵皮上看得到的東西（NE-648）：我們看的是貨櫃的側面，所以破口在兩端的邊上，不在正中間。
## 射進去那一端鐵皮往裡凹；穿出去那一端撕開，幾片短短的鐵皮往外翻；洞裡看得到貨和對面的內壁，側面只有一小段很快變暗的熱痕。
## 蓄力時兩端先燒紅，看得出會從哪裡穿出去。只是畫面，能不能穿由 Terrain.bore 決定。

const HOLES := 4  ## 同時最多留幾個（穿一次是兩個）
const COOL := 1.9  ## 破口的邊從亮到暗幾秒
const STAIN_COOL := 1.3  ## 側面的熱痕幾秒暗掉
const WARM_COOL := 0.5  ## 沒有打出去的時候，燒紅的兩端多久暗掉
const REST := 45.0  ## 破口留多久（秒）
const FADE := 4.0
const TILE := 16.0  ## 牆面一定在格線上：把破口對齊鐵皮的邊
const EMBER := Color(0.5, 0.06, 0.02)
const GLOW := Color(1.1, 0.36, 0.07)
const WHITE_HOT := Color(1.45, 0.95, 0.5)
const STEEL := Color(0.4, 0.42, 0.46)
## 撐破翻出來的鐵皮，由後往前畫；x 離開鐵皮、y 沿著牆。root 從還沒破的角柱（第一個）到洞口裡（第二個），前半段接著角柱，long 翻出來多長，lean 一開始往上下偏多少，curl 到撕口總共捲幾弧度。
## 又短又寬：伸出去不超過洞高的四分之一，撕口參差不齊，沒有尖尾巴。
const FLAPS: Array[Dictionary] = [
	{"root": [-12.4, -3.4], "long": 5.4, "lean": -0.1, "curl": -1.3},
	{"root": [11.6, 4.6], "long": 4.2, "lean": 0.15, "curl": 1.0},
]
const FLAP_STEPS := 6
const FLAP_ACROSS := 9
const MOUTH := Vector2(6.6, 9.8)  ## 破洞往鐵皮裡多深、上下各多高
const MOUTH_POINTS := 19
const WALL := Rect2(16.0, 14.0, 60.0, 50.0)  ## 漆面圖上只有浪板的那一塊（世界像素）
const SQUEEZE := 2.2  ## 捲過去的浪紋擠得比較密
const CARGO := Color(0.42, 0.31, 0.2)

var _holes: Array[Dictionary] = []
var _on: CanvasItem = self  ## 正在畫哪一個節點：冷的鐵皮在每個破口自己的節點上，發亮的部分在這裡
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _along := Vector2.RIGHT
var _heat := 0.0
var _target_behind := false
var _held := false
var _sheet: Texture2D  ## 貨櫃的漆面圖；沒有就只畫顏色（ContainerBox 會報錯）
var _rough := PackedFloat32Array()  ## 蓄力時燒紅的那一塊的毛邊


func _ready() -> void:
	material = LightKit.emissive_material()
	_rough = _roughness()
	if ResourceLoader.exists(ContainerBox.PAINT):
		_sheet = load(ContainerBox.PAINT)
	set_process(false)


## 蓄力時每個物理格呼叫：amount 0～1，behind＝牆後的路上有敵人（穿出去的那一頭更亮）。停止呼叫就慢慢冷掉。
func warm(from: Vector2, to: Vector2, amount: float, behind: bool) -> void:
	_from = from
	_to = to
	_along = (to - from).normalized()
	_heat = maxf(amount, 0.0)
	_target_behind = behind
	_held = true
	set_process(true)


## 打穿了：from 是射進去、to 是穿出去的那一點；paint 是鐵皮的漆色。
func punch(from: Vector2, to: Vector2, paint := STEEL) -> void:
	_along = (to - from).normalized()
	_heat = 0.0
	_held = false
	var box := ContainerBox.covering(get_tree(), (from + to) * 0.5)
	_holes.append(_make(from, -_along, paint, false, box))
	_holes.append(_make(to, _along, paint, true, box))
	while _holes.size() > HOLES:
		(_holes.pop_front()["node"] as Node2D).queue_free()
	set_process(true)
	queue_redraw()


func holes() -> int:
	return _holes.size()


func heat() -> float:
	return _heat


## out 是離開鐵皮的方向。形狀在這裡決定一次，之後每一格畫的都一樣。冷的鐵皮用貨櫃自己的打光，才會跟旁邊的櫃身一起亮、一起暗。
func _make(at: Vector2, out: Vector2, paint: Color, exit: bool, box: ContainerBox) -> Dictionary:
	var face := _face(at, out)
	var node := Node2D.new()
	node.show_behind_parent = true
	node.material = box.material if box != null else material
	var hole := {"at": _on_edge(at, face), "face": face, "exit": exit, "age": 0.0, "rough": _roughness(), "node": node,
			"paint": box.tint() if box != null else paint * GunFx.ambient_shade(), "shade": 1.0 if box != null else GunFx.ambient_shade()}
	node.draw.connect(_draw_hole.bind(hole, false))
	add_child(node)
	return hole


static func _roughness() -> PackedFloat32Array:
	var rough := PackedFloat32Array()
	for i in 24:
		rough.append(randf_range(-1.0, 1.0))
	return rough


## 破口在哪一面：格線離得最近的那一邊；剛好在角上就看子彈主要往哪裡飛。
static func _face(at: Vector2, out: Vector2) -> Vector2:
	var off := (at / TILE).round() * TILE - at
	var flat := absf(off.x) < absf(off.y) if absf(absf(off.x) - absf(off.y)) > 0.5 else absf(out.x) >= absf(out.y)
	return Vector2(signf(out.x), 0.0) if flat and out.x != 0.0 or out.y == 0.0 else Vector2(0.0, signf(out.y))


static func _on_edge(at: Vector2, face: Vector2) -> Vector2:
	var line := (at / TILE).round() * TILE
	return Vector2(line.x, at.y) if face.x != 0.0 else Vector2(at.x, line.y)


func _process(delta: float) -> void:
	var busy := _heat > 0.0
	if not _held:
		_heat = maxf(0.0, _heat - delta / WARM_COOL)
	_held = false
	for hole in _holes:
		var age: float = hole["age"]
		hole["age"] = age + delta
		(hole["node"] as Node2D).modulate.a = clampf((REST - age) / FADE, 0.0, 1.0)
		busy = busy or age < COOL  # 冷掉以後樣子不變，不用重畫
	while not _holes.is_empty() and float(_holes[0]["age"]) >= REST:
		(_holes.pop_front()["node"] as Node2D).queue_free()
	if busy:
		queue_redraw()
	if _heat <= 0.0 and _holes.is_empty():
		set_process(false)


func _draw() -> void:
	for hole in _holes:
		if float(hole["age"]) < COOL:
			_draw_hole(hole, true)
	if _heat > 0.02:
		for end: Array in [[_from, -_along, 0.75], [_to, _along, 1.2 if _target_behind else 0.9]]:
			var face := _face(end[0], end[1])
			_look_from(_on_edge(end[0], face), face)
			_draw_warm(float(end[2]))
	draw_set_transform(Vector2.ZERO)


## 一個破口：glow＝只畫燙的邊，否則畫冷的鐵皮與洞裡。
func _draw_hole(hole: Dictionary, glow: bool) -> void:
	_on = self if glow else hole["node"]
	_look_from(hole["at"], hole["face"])
	if hole["exit"]:
		_draw_exit(hole, glow)
	else:
		_draw_entry(hole, glow)
	_on = self


## 之後畫的東西 +x 都是離開鐵皮；朝左的用翻的，光才會一直從上面來。
func _look_from(at: Vector2, face: Vector2) -> void:
	_on.draw_set_transform(at, 0.0 if face.x != 0.0 else face.angle(), Vector2(-1.0 if face.x < 0.0 else 1.0, 1.0))


## 蓄力：貼著邊的一塊鐵皮從暗紅燒到發亮，三層硬邊，越裡面越小越亮。
func _draw_warm(size: float) -> void:
	for layer: Array in [[0.0, 1.0, Color(EMBER * 0.55, 0.6)], [0.35, 0.68, Color(EMBER, 0.85)], [0.7, 0.4, GLOW]]:
		var grown := clampf((_heat - float(layer[0])) / (1.0 - float(layer[0])), 0.0, 1.0)
		if grown > 0.0:
			var wide := size * float(layer[1]) * grown
			_fill(_blot(_rough, 4.6 * wide, 8.0 * wide), layer[2])


## 射進去：邊上凹一個口，鐵皮往裡折；上唇背光、下唇接到光，再裡面是貨櫃的內壁。
func _draw_entry(hole: Dictionary, glow: bool) -> void:
	var rough: PackedFloat32Array = hole["rough"]
	var paint: Color = hole["paint"]
	var lip: PackedVector2Array = [Vector2(0.4, -8.6 + rough[0]), Vector2(-1.5, -6.6), Vector2(-2.4 + rough[1] * 0.5, -4.9), Vector2(-4.6, -3.4 + rough[2] * 0.4), Vector2(-6.4, -2.0),
			Vector2(-6.8, 1.4), Vector2(-4.6 + rough[3] * 0.5, 2.9), Vector2(-3.1, 4.6 + rough[4] * 0.5), Vector2(-1.4, 6.6), Vector2(0.4, 8.2 + rough[5])]
	if glow:
		_hot_line(lip.slice(3, 7), float(hole["age"]))
		return
	var folded: PackedVector2Array = []  # 鐵皮凹進去後看得到的厚度
	for i in lip.size():
		folded.append(lip[i] + Vector2(-1.7, signf(lip[i].y) * 1.3) * (1.0 - absf(lip[i].y) / 11.0))
	for i in lip.size() - 1:
		_fill([lip[i], lip[i + 1], folded[i + 1], folded[i]], Color(paint * (0.95 if i >= 5 else 0.35), 1.0))
	_draw_inside(lip, hole)


## 穿出去：鐵皮從中間撐破，撕開的幾片短短地往外翻；中間的洞看得到貨櫃裡面。
func _draw_exit(hole: Dictionary, glow: bool) -> void:
	var rough: PackedFloat32Array = hole["rough"]
	var steel := STEEL * 0.75 * float(hole["shade"])
	var hot := clampf(1.0 - float(hole["age"]) / STAIN_COOL, 0.0, 1.0)
	var mouth := _mouth(rough)
	if not glow:
		_draw_inside(mouth, hole)
	var inner := PackedVector2Array()
	var rim := PackedColorArray()
	for i in mouth.size():  # 鐵皮的厚度：下緣朝上接到光，上緣背光；寬窄不一，燙的地方也不一樣燙
		inner.append(mouth[i] - mouth[i].normalized() * maxf(0.05, 0.42 + 0.6 * rough[(i * 5) % 24]))
		rim.append(_torn_edge(steel * lerpf(0.3, 1.25, smoothstep(-0.5, 0.6, mouth[i].y / MOUTH.y)), hot * clampf(0.6 + 0.6 * rough[(i * 7) % 24], 0.0, 1.0), glow))
	for i in mouth.size() - 1:
		_on.draw_primitive([mouth[i], mouth[i + 1], inner[i + 1], inner[i]], [rim[i], rim[i + 1], rim[i + 1], rim[i]], [])
	var turned := 1.0 if rough[23] > 0.0 else -1.0  # 長的那片有時在上、有時在下，兩個洞才不會一樣
	for i in FLAPS.size():
		_draw_flap(FLAPS[i], turned, hole, i * 9, steel, clampf(hot - 0.15, 0.0, 1.0), glow)


## 破洞裡面：對面那片浪板，前面堆著貨。越靠上緣越暗。
func _draw_inside(mouth: PackedVector2Array, hole: Dictionary) -> void:
	var rough: PackedFloat32Array = hole["rough"]
	var shade: float = hole["shade"]
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var from := WALL.position + WALL.size * 0.5 + Vector2(rough[6], rough[7]) * 12.0
	var wall := (hole["paint"] as Color).lerp(STEEL * shade, 0.5)
	for point in mouth:
		colors.append(Color(wall * lerpf(0.72, 1.05, clampf(point.y / MOUTH.y * 0.5 + 0.5, 0.0, 1.0)), 1.0))
		uvs.append(_uv(from + point * 1.6))
	if not Geometry2D.triangulate_polygon(mouth).is_empty():
		_on.draw_polygon(mouth, colors, uvs, _sheet)
	var top := 0.5 + rough[8]
	for box: Array in [[Rect2(-9.0, top + 3.4, 5.4, 12.0), 0.7], [Rect2(-5.0, top, 3.6, 12.0), 0.9]]:
		var rect: Rect2 = box[0]
		var tone := Color(CARGO * 0.85 * shade * float(box[1]), 1.0)
		var tilt := Transform2D(0.1 * rough[int(rect.size.y - rect.position.x) % 24], rect.position)
		var plank := rect.size.y / 8.0
		for i in range(-1, 8):  # 木箱：先鋪底，再一條一條的木板，最上面那條接到光
			var area := Rect2(0.0, plank * i, rect.size.x, plank * 0.8) if i >= 0 else Rect2(Vector2.ZERO, rect.size)
			for piece in Geometry2D.intersect_polygons(tilt * PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]), mouth):
				_fill(piece, Color(tone * (0.5 if i < 0 else 1.15 if i == 0 else 0.85 + 0.15 * rough[i + 9] - 0.05 * i), 1.0))


## 一片翻出來的鐵皮：從洞口邊上一整段彎出來，浪紋和漆跟著捲過去；撕口每一處長短不同，露出一道窄窄的鐵皮厚度，剛撕開時是燙的。
func _draw_flap(flap: Dictionary, turned: float, hole: Dictionary, pick: int, steel: Color, hot: float, glow: bool) -> void:
	var rough: PackedFloat32Array = hole["rough"]
	var paint: Color = hole["paint"]
	var up := float(flap["curl"]) * turned < 0.0  # 往上捲的朝著光
	var from := WALL.position + Vector2(10.0 + 2.0 * pick + 4.0 * rough[pick], 24.0)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var torn := PackedVector2Array()
	var inner := PackedVector2Array()
	for column in FLAP_ACROSS + 1:
		var s := float(column) / FLAP_ACROSS
		var y := lerpf(flap["root"][0], flap["root"][1], s)
		var long := float(flap["long"]) * (0.28 + 0.52 * smoothstep(0.0, 0.4, s) - 0.14 * smoothstep(0.75, 1.0, s) + 0.12 * rough[(pick + column / 3) % 24] + 0.1 * rough[(pick + column * 7) % 24])
		var at := Vector2(-0.2 - smoothstep(0.4, 1.0, s) * (0.6 + 0.5 * absf(rough[(pick + column * 11) % 24])), y)
		for i in FLAP_STEPS + 1:
			var t := float(i) / FLAP_STEPS
			var bent := t * long / float(flap["long"])
			points.append(at * Vector2(1.0, turned))
			uvs.append(_uv(from + Vector2(t * long * SQUEEZE, y)))
			colors.append(Color(paint * ((0.95 if up else 0.8) + (0.4 if up else 0.05) * sin(t * PI) - 0.4 * smoothstep(0.5, 1.0, t)), 1.0))
			if i == FLAP_STEPS:
				torn.append(points[-1])
				inner.append(points[-1].lerp(points[-2], (0.5 + 0.4 * rough[(pick + column * 5) % 24]) / maxf(points[-1].distance_to(points[-2]), 0.5)))
			at += Vector2.from_angle(float(flap["lean"]) + float(flap["curl"]) * bent) * long / FLAP_STEPS
	var indices := PackedInt32Array()
	for column in FLAP_ACROSS:
		for i in FLAP_STEPS:
			var one := column * (FLAP_STEPS + 1) + i
			var other := one + FLAP_STEPS + 1
			indices.append_array([one, one + 1, other + 1, one, other + 1, other])
	if not glow:
		RenderingServer.canvas_item_add_triangle_array(_on.get_canvas_item(), indices, points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), _sheet.get_rid() if _sheet != null else RID())
	var edge := _torn_edge(steel * (1.5 if up else 0.9), hot, glow)
	for i in torn.size() - 1:
		_fill([torn[i], torn[i + 1], inner[i + 1], inner[i]], edge)


## 撕開的鐵皮邊：剛撕開是燙的，冷了才是鐵的顏色。
static func _torn_edge(cold: Color, hot: float, glow: bool) -> Color:
	return Color(_heated(EMBER, hot), minf(1.0, hot * 3.0)) if glow else Color(cold, 1.0)


## 破洞的形狀：貼著邊的半圓，撕得一段長一段短。
static func _mouth(rough: PackedFloat32Array) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for i in MOUTH_POINTS:
		var way := Vector2.from_angle(PI * 0.5 + PI * i / (MOUTH_POINTS - 1.0))
		points.append(way * MOUTH * (1.0 + (0.13 * rough[i] if i % (MOUTH_POINTS - 1) != 0 else 0.0)))
	return points


func _uv(at: Vector2) -> Vector2:
	return at * ContainerBox.PX / _sheet.get_size() if _sheet != null else Vector2.ZERO


## 貼著邊的半圓，邊是毛的；deep 往鐵皮裡、tall 往上下。
static func _blot(rough: PackedFloat32Array, deep: float, tall: float) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for i in 11:
		var way := Vector2.from_angle(PI * 0.5 + PI * i / 10.0)
		points.append(way * Vector2(deep, tall) * (1.0 + (0.22 * rough[10 + i] if i % 10 != 0 else 0.0)))
	return points


## 金屬降溫：白熱→橘→暗紅→原本的顏色。
static func _heated(cold: Color, hot: float) -> Color:
	return cold.lerp(EMBER, smoothstep(0.0, 0.25, hot)).lerp(GLOW, smoothstep(0.2, 0.6, hot)).lerp(WHITE_HOT, smoothstep(0.75, 1.0, hot))


func _hot_line(points: PackedVector2Array, age: float) -> void:
	var hot := clampf(1.0 - age / COOL, 0.0, 1.0)
	if hot > 0.0:
		draw_polyline(points, Color(_heated(EMBER, hot), minf(1.0, hot * 3.0)), 0.6)


func _fill(points: PackedVector2Array, color: Color) -> void:
	var colors: PackedColorArray = [color]
	if not Geometry2D.triangulate_polygon(points).is_empty():
		_on.draw_polygon(points, colors)
