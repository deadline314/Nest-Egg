class_name OpaqueCover
extends RefCounted
## 地圖上哪些格子已經被不透明的東西（實心地面、背牆）完全蓋住（NE-581）：後面的東西畫了也看不到。
## LevelBackground 用它把遠景裁到真的看得見的範圍；室內整面都是牆時，遠景完全不畫。
## 只在關卡建立時算一次；查詢只做整數加減，沒有配置。

var _width := 0
var _height := 0
var _tile := 16.0
## 左上角到 (x, y) 為止沒被蓋住的格子數（二維前綴和，每列 _width + 1 個）。
var _open := PackedInt32Array()


## walls＝背牆實際蓋住的不透明範圍（BackWallGeometry.support_rects）。
func _init(layout: LevelLayout, walls: Array[Rect2]) -> void:
	_width = layout.width
	_height = layout.height
	_tile = float(layout.tile_size)
	var covered := PackedByteArray()
	covered.resize(_width * _height)
	for y in _height:
		for x in _width:
			if layout.cell(x, y) == LevelBuilder.SOLID:
				covered[y * _width + x] = 1
	for wall in _merged(walls):
		for y in range(maxi(ceili(wall.position.y / _tile - 0.001), 0), mini(floori(wall.end.y / _tile + 0.001), _height)):
			for x in range(maxi(ceili(wall.position.x / _tile - 0.001), 0), mini(floori(wall.end.x / _tile + 0.001), _width)):
				covered[y * _width + x] = 1
	var stride := _width + 1
	_open.resize(stride * (_height + 1))
	for y in _height:
		for x in _width:
			_open[(y + 1) * stride + x + 1] = _open[y * stride + x + 1] + _open[(y + 1) * stride + x] - _open[y * stride + x] + 1 - covered[y * _width + x]


## 上下相接的牆併成一塊：接縫不一定落在格線上，分開看時接縫那一格兩邊都算沒蓋滿。
static func _merged(walls: Array[Rect2]) -> Array[Rect2]:
	var sorted := walls.duplicate()
	sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y if is_equal_approx(a.position.x, b.position.x) else a.position.x < b.position.x)
	var result: Array[Rect2] = []
	for wall: Rect2 in sorted:
		if not wall.has_area():
			continue
		if not result.is_empty():
			var last := result[-1]
			if is_equal_approx(last.position.x, wall.position.x) and is_equal_approx(last.size.x, wall.size.x) and wall.position.y <= last.end.y + 0.01:
				last.end.y = maxf(last.end.y, wall.end.y)
				result[-1] = last
				continue
		result.append(wall)
	return result


## view（世界座標）裡沒被蓋住的格子的外框，向外取整到格線；全部蓋住時回傳空的矩形。地圖以外算沒蓋住。
func open_rect(view: Rect2) -> Rect2:
	var from := Vector2i((view.position / _tile).floor())
	var to := Vector2i((view.end / _tile).ceil())
	if from.x < 0 or from.y < 0 or to.x > _width or to.y > _height:
		return Rect2(Vector2(from) * _tile, Vector2(to - from) * _tile)
	if _count(from.x, from.y, to.x, to.y) == 0:
		return Rect2()
	while _count(from.x, from.y, from.x + 1, to.y) == 0:
		from.x += 1
	while _count(to.x - 1, from.y, to.x, to.y) == 0:
		to.x -= 1
	while _count(from.x, from.y, to.x, from.y + 1) == 0:
		from.y += 1
	while _count(from.x, to.y - 1, to.x, to.y) == 0:
		to.y -= 1
	return Rect2(Vector2(from) * _tile, Vector2(to - from) * _tile)


func _count(x0: int, y0: int, x1: int, y1: int) -> int:
	var stride := _width + 1
	return _open[y1 * stride + x1] - _open[y0 * stride + x1] - _open[y1 * stride + x0] + _open[y0 * stride + x0]
