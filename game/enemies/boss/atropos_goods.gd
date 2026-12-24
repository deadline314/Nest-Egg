class_name AtroposGoods
extends Node2D
## 工作廊裡一疊等著清掉的貨（NE-609）：擋子彈、站得上去。線甩下來時只剩線外面的部分，切口就在線的邊上。
## 只剩一截的那一疊，裁會回來把它做完；每疊只有一次。

const SLIVER := 5.0

## 切剩的貨有多少（0～1）才算「做到一半」。
const HALF := Vector2(0.12, 0.88)

var size := Vector2(48.0, 32.0)
## 還剩哪幾段（自己的座標，左右界）。
var spans: Array[Vector2] = []
var revisited := false

var _texture: Texture2D
var _region := Rect2()
var _body: StaticBody2D


## entry：x（世界座標的中心）、size、texture、region（沒寫＝整張）。資料不對就記錯誤並回傳 false。
func setup(entry: Dictionary, floor_y: float, where: String) -> bool:
	var path := str(entry.get("texture", ""))
	var extent: Variant = entry.get("size", [])
	if not ResourceLoader.exists(path, "Texture2D") or not extent is Array or (extent as Array).size() != 2:
		push_error("[AtroposGoods] %s 需要存在的 texture 與兩個數字的 size（目前 %s、%s），這疊貨不擺" % [where, path, extent])
		return false
	_texture = load(path) as Texture2D
	size = Vector2(extent[0], extent[1]).max(Vector2(8.0, 8.0))
	var region: Variant = entry.get("region", [])
	_region = Rect2(region[0], region[1], region[2], region[3]) if region is Array and (region as Array).size() == 4 else Rect2(Vector2.ZERO, _texture.get_size())
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 2
	global_position = Vector2(float(entry.get("x", 0.0)) - size.x * 0.5, floor_y)
	spans = [Vector2(0.0, size.x)]
	_body = StaticBody2D.new()
	_body.collision_layer = Layers.WORLD
	_body.collision_mask = 0
	add_child(_body)
	_rebuild()
	return true


func body() -> StaticBody2D:
	return _body


func is_gone() -> bool:
	return spans.is_empty()


## 還剩幾成。
func ratio() -> float:
	var left := 0.0
	for span in spans:
		left += span.y - span.x
	return left / size.x


func is_half_done() -> bool:
	return not revisited and ratio() > HALF.x and ratio() < HALF.y


## 剩下的部分佔的左右界（世界座標）。
func bounds() -> Vector2:
	return Vector2(global_position.x + spans[0].x, global_position.x + spans[-1].y) if not spans.is_empty() else Vector2(global_position.x, global_position.x)


## 線夾掉 from 到 to（世界 x）之間的部分；回傳有沒有切到。
func erase(from: float, to: float) -> bool:
	var a := from - global_position.x
	var b := to - global_position.x
	var kept: Array[Vector2] = []
	var cut := false
	for span in spans:
		if b <= span.x or a >= span.y:
			kept.append(span)
			continue
		cut = true
		_crumble(maxf(a, span.x), minf(b, span.y))
		if a - span.x > SLIVER:
			kept.append(Vector2(span.x, a))
		if span.y - b > SLIVER:
			kept.append(Vector2(b, span.y))
	if cut:
		spans = kept
		_rebuild()
	return cut


func _crumble(from: float, to: float) -> void:
	var middle := global_position + Vector2((from + to) * 0.5, -size.y * 0.35)
	Fx.shards(middle, Color(0.42, 0.33, 0.25), clampi(int((to - from) / 6.0), 3, 8), 120.0, 0.7, 4.0)
	Fx.smoke(middle, clampi(int((to - from) / 14.0), 2, 4), (to - from) * 0.4, 0.8, 12.0, Color(0.36, 0.34, 0.32, 0.5))


func _rebuild() -> void:
	for child in _body.get_children():
		child.queue_free()
	for span in spans:
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(span.y - span.x, size.y)
		shape.shape = box
		shape.position = Vector2((span.x + span.y) * 0.5, -size.y * 0.5)
		_body.add_child.call_deferred(shape)
	queue_redraw()


func _draw() -> void:
	for span in spans:
		var u := span.x / size.x
		var part := Rect2(_region.position + Vector2(u * _region.size.x, 0.0), Vector2((span.y - span.x) / size.x * _region.size.x, _region.size.y))
		draw_texture_rect_region(_texture, Rect2(span.x, -size.y + 1.0, span.y - span.x, size.y), part)
		# 切口：剛切開的斷面比較亮。
		for edge: float in [span.x, span.y]:
			if edge > 0.5 and edge < size.x - 0.5:
				draw_line(Vector2(edge, -size.y + 2.5), Vector2(edge, 0.0), Color(0.78, 0.7, 0.58, 0.75), 0.8, true)
