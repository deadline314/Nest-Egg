class_name WaterSurfaces
extends RefCounted
## 場上的水面清單：子彈穿過時濺起水花（NE-579）。水體在進出場景樹時登記，要有 water_span() -> Vector2（左右）與 surface_y() -> float。

static var _nodes: Array[Node2D] = []


static func add(node: Node2D) -> void:
	if not node.has_method(&"water_span") or not node.has_method(&"surface_y"):
		push_error("[WaterSurfaces] %s 缺少 water_span 或 surface_y，不登記" % node.get_path())
		return
	if not _nodes.has(node):
		_nodes.append(node)


static func remove(node: Node2D) -> void:
	_nodes.erase(node)


static func all() -> Array[Node2D]:
	return _nodes


static func is_empty() -> bool:
	return _nodes.is_empty()


## 從 from 到 to 往下穿過哪一片水面；沒有就回傳 Vector2.INF。
static func crossing(from: Vector2, to: Vector2) -> Vector2:
	if to.y <= from.y:
		return Vector2.INF
	for node in _nodes:
		var y := float(node.call(&"surface_y"))
		if from.y >= y or to.y < y:
			continue
		var at := from.lerp(to, (y - from.y) / (to.y - from.y))
		var span: Vector2 = node.call(&"water_span")
		if at.x >= span.x and at.x <= span.y:
			return at
	return Vector2.INF
