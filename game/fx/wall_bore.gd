class_name WallBore
extends Node2D
## 軌道槍打穿貨櫃時鐵皮上看得到的東西（NE-648）：我們看的是貨櫃的側面，所以破口在兩端的邊上，不在正中間。
## 射進去那一端鐵皮往裡凹；穿出去那一端撕開、一片一片往外翻；側面只有被震凸的稜和一小段很快變暗的熱痕。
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
const VOID := Color(0.012, 0.012, 0.016)
const LINE := Color(0.05, 0.05, 0.07)
const STEEL := Color(0.4, 0.42, 0.46)
## 翻開的鐵片，由後往前畫；x 離開鐵皮、y 沿著牆。root 還連在牆上、crease 折線、torn 撕開的邊（從折線的內側繞到外側）。
const FLAPS: Array[Dictionary] = [
	{"root": [Vector2(0.0, -10.6), Vector2(0.0, -3.4)], "crease": [Vector2(3.0, -11.4), Vector2(5.6, -5.2)],
		"torn": [Vector2(8.4, -7.4), Vector2(7.0, -9.6), Vector2(8.2, -12.0), Vector2(5.6, -12.2), Vector2(5.2, -15.4), Vector2(2.6, -13.2)]},
	{"root": [Vector2(0.0, 10.2), Vector2(0.0, 3.2)], "crease": [Vector2(4.0, 10.4), Vector2(6.4, 4.4)],
		"torn": [Vector2(9.6, 5.6), Vector2(8.4, 8.0), Vector2(10.2, 10.4), Vector2(6.8, 10.8), Vector2(6.6, 13.8), Vector2(3.6, 12.0)]},
	{"root": [Vector2(0.0, -4.6), Vector2(0.0, 1.4)], "crease": [Vector2(4.6, -5.0), Vector2(5.0, 0.6)],
		"torn": [Vector2(7.4, 1.0), Vector2(8.2, -0.8), Vector2(11.0, -1.6), Vector2(8.6, -3.2), Vector2(9.4, -5.8), Vector2(6.4, -5.6)]},
]

var _holes: Array[Dictionary] = []
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _along := Vector2.RIGHT
var _heat := 0.0
var _target_behind := false
var _held := false
var _rough := PackedFloat32Array()  ## 蓄力時燒紅的那一塊的毛邊


func _ready() -> void:
	material = LightKit.emissive_material()
	_rough = _roughness()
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
	_holes.append(_make(from, -_along, paint, false, from.distance_to(to)))
	_holes.append(_make(to, _along, paint, true, from.distance_to(to)))
	while _holes.size() > HOLES:
		_holes.pop_front()
	set_process(true)
	queue_redraw()


func holes() -> int:
	return _holes.size()


func heat() -> float:
	return _heat


## out 是離開鐵皮的方向。形狀在這裡決定一次，之後每一格畫的都一樣。
func _make(at: Vector2, out: Vector2, paint: Color, exit: bool, reach: float) -> Dictionary:
	var face := _face(at, out)
	return {"at": _on_edge(at, face), "face": face, "paint": paint, "exit": exit, "age": 0.0, "reach": reach, "rough": _roughness()}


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
		busy = busy or age < COOL or age > REST - FADE  # 冷掉以後樣子不變，不用重畫
	_holes = _holes.filter(func(hole: Dictionary) -> bool: return hole["age"] < REST)
	if busy:
		queue_redraw()
	if _heat <= 0.0 and _holes.is_empty():
		set_process(false)


func _draw() -> void:
	for hole in _holes:
		var fade := clampf((REST - float(hole["age"])) / FADE, 0.0, 1.0)
		_look_from(hole["at"], hole["face"])
		if hole["exit"]:
			_draw_exit(hole, fade)
		else:
			_draw_entry(hole, fade)
	if _heat > 0.02:
		for end: Array in [[_from, -_along, 0.75], [_to, _along, 1.2 if _target_behind else 0.9]]:
			var face := _face(end[0], end[1])
			_look_from(_on_edge(end[0], face), face)
			_draw_warm(float(end[2]))
	draw_set_transform(Vector2.ZERO)


## 之後畫的東西 +x 都是離開鐵皮；朝左的用翻的，光才會一直從上面來。
func _look_from(at: Vector2, face: Vector2) -> void:
	draw_set_transform(at, 0.0 if face.x != 0.0 else face.angle(), Vector2(-1.0 if face.x < 0.0 else 1.0, 1.0))


## 蓄力：貼著邊的一塊鐵皮從暗紅燒到發亮，三層硬邊，越裡面越小越亮。
func _draw_warm(size: float) -> void:
	for layer: Array in [[0.0, 1.0, Color(EMBER * 0.55, 0.6)], [0.35, 0.68, Color(EMBER, 0.85)], [0.7, 0.4, GLOW]]:
		var grown := clampf((_heat - float(layer[0])) / (1.0 - float(layer[0])), 0.0, 1.0)
		if grown > 0.0:
			var wide := size * float(layer[1]) * grown
			_fill(_blot(_rough, 4.6 * wide, 8.0 * wide), layer[2])


## 射進去：邊上凹一個口，上唇背光、下唇接到光，最裡面是洞，洞口一小圈亮。
func _draw_entry(hole: Dictionary, fade: float) -> void:
	var rough: PackedFloat32Array = hole["rough"]
	var paint := Color(hole["paint"] as Color) * GunFx.ambient_shade()
	_draw_ridge(hole, 14.0, fade)
	var lip: PackedVector2Array = [Vector2(0.4, -8.6 + rough[0]), Vector2(-1.5, -6.6), Vector2(-2.4 + rough[1] * 0.5, -4.9), Vector2(-4.6, -3.4 + rough[2] * 0.4), Vector2(-6.4, -2.0),
			Vector2(-6.8, 1.4), Vector2(-4.6 + rough[3] * 0.5, 2.9), Vector2(-3.1, 4.6 + rough[4] * 0.5), Vector2(-1.4, 6.6), Vector2(0.4, 8.2 + rough[5])]
	var folded: PackedVector2Array = []  # 鐵皮凹進去後看得到的厚度
	for i in lip.size():
		folded.append(lip[i] + Vector2(-1.7, signf(lip[i].y) * 1.3) * (1.0 - absf(lip[i].y) / 11.0))
	_fill(_grow(folded, 0.5), Color(LINE, fade))
	for i in lip.size() - 1:
		_fill([lip[i], lip[i + 1], folded[i + 1], folded[i]], Color(paint * (1.5 if i >= 5 else 0.55), fade))
	_fill(lip, Color(VOID, fade))
	_hot_line(lip.slice(3, 7), float(hole["age"]), fade)


## 穿出去：鐵皮撕成幾片往外翻，越靠邊翻得越開，看得到捲起來的側影；根部是黑的洞。
func _draw_exit(hole: Dictionary, fade: float) -> void:
	var rough: PackedFloat32Array = hole["rough"]
	var paint := Color(hole["paint"] as Color) * GunFx.ambient_shade()
	var steel := STEEL * GunFx.ambient_shade()
	var age: float = hole["age"]
	_draw_ridge(hole, 14.0, fade)
	_draw_ridge(hole, 21.0, fade)
	_fill(_blot(rough, 6.5, 9.0), Color(Color(0.03, 0.02, 0.02).lerp(EMBER, 0.7 * clampf(1.0 - age / STAIN_COOL, 0.0, 1.0)), 0.6 * fade))
	_fill(_blot(rough, 4.4, 9.6), Color(VOID, fade))
	var turned := 1.0 if rough[23] > 0.0 else -1.0  # 同一組鐵片上下翻，兩個洞才不會一樣
	for i in FLAPS.size():
		_draw_flap(FLAPS[i], turned, rough, i * 7, paint, steel, clampf(0.85 - age / STAIN_COOL, 0.0, 1.0), fade)


## 一片翻開的鐵：折線以內背光，折過去的那一面接到光，折角露出外面的漆；剛撕開的邊是燙的。
func _draw_flap(flap: Dictionary, turned: float, rough: PackedFloat32Array, pick: int, paint: Color, steel: Color, hot: float, fade: float) -> void:
	var size := 1.0 + rough[pick % 24] * 0.08
	var root: PackedVector2Array = []
	for point: Vector2 in flap["root"]:
		root.append(Vector2(point.x, point.y * turned))
	var crease: PackedVector2Array = []
	for i in 2:
		crease.append(_shaken(flap["crease"][i], turned, rough, pick + i * 2, 0.5) * size)
	var torn: PackedVector2Array = [crease[1]]
	for i in 6:
		torn.append(_shaken(flap["torn"][i], turned, rough, pick + 5 + i * 2, 0.8) * size)
	torn.append(crease[0])
	var up := root[0].y < 0.0
	var outline := PackedVector2Array([root[0], root[1]]) + torn
	outline.append(root[0])
	draw_polyline(outline, Color(LINE, fade), 1.2)
	_fill([root[0], root[1], crease[1], crease[0]], Color(steel * (0.8 if up else 0.62), fade))
	_fill(torn, Color(steel * (1.4 if up else 1.1), fade))
	_fill([crease[0], torn[6], torn[5], crease[0].lerp(crease[1], 0.25)], Color(paint * (1.5 if up else 1.0), fade))
	draw_line(crease[0], crease[1], Color(steel * (1.9 if up else 1.5), fade), 0.4)
	if hot > 0.0:
		for i in range(1, 6):
			if rough[(pick + i * 3) % 24] > -0.15:  # 只有幾段撕口是燙的
				draw_line(torn[i], torn[i + 1], Color(_heated(EMBER, hot), minf(1.0, hot * 3.0) * fade), 0.3 + 0.4 * hot)


static func _shaken(point: Vector2, turned: float, rough: PackedFloat32Array, pick: int, much: float) -> Vector2:
	return Vector2(point.x + rough[pick % 24] * much, (point.y + rough[(pick + 1) % 24] * much) * turned)


## 側面的浪板被震得鼓起來的一條稜：繞著破口彎，亮的一邊朝破口。
func _draw_ridge(hole: Dictionary, away: float, fade: float) -> void:
	if away > float(hole["reach"]) * 0.45:
		return
	var rough: PackedFloat32Array = hole["rough"]
	var paint := Color(hole["paint"] as Color) * GunFx.ambient_shade()
	var steps := 8
	var lit: PackedVector2Array = []
	var crest: PackedVector2Array = []
	var dark: PackedVector2Array = []
	for i in steps + 1:
		var t := float(i) / steps * 2.0 - 1.0
		var way := Vector2.from_angle(PI + t * 0.62)
		var at := way * (away + rough[(i + int(away)) % 24] * 0.5) * Vector2(1.0, 0.95)
		var thick := 1.0 - t * t
		lit.append(at - way * 0.9 * thick)
		crest.append(at)
		dark.append(at + way * 1.7 * thick)
	dark.reverse()
	var ridge := crest.duplicate()
	ridge.reverse()
	_fill(crest + dark, Color(0.0, 0.0, 0.0, 0.5 * fade))
	_fill(lit + ridge, Color(paint * 1.25, 0.85 * fade))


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


func _hot_line(points: PackedVector2Array, age: float, fade: float) -> void:
	var hot := clampf(1.0 - age / COOL, 0.0, 1.0)
	if hot > 0.0:
		draw_polyline(points, Color(_heated(EMBER, hot), minf(1.0, hot * 3.0) * fade), 0.6)


func _fill(points: PackedVector2Array, color: Color) -> void:
	var colors: PackedColorArray = [color]
	if not Geometry2D.triangulate_polygon(points).is_empty():
		draw_polygon(points, colors)


## 描邊：同一個形狀往外長一點。
static func _grow(points: PackedVector2Array, by: float) -> PackedVector2Array:
	var grown := Geometry2D.offset_polygon(points, by)
	return grown[0] if not grown.is_empty() else points
