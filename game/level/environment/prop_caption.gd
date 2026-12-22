class_name PropCaption
extends Node2D
## 看板上由遊戲畫的直排字（BG-140）：字、範圍與顏色在 PropData 的 caption*。貼圖上不畫字，才不會缺筆畫、放大也清楚。
## 只畫一次；亮暗由 PropNode 依供電與閃爍調 modulate。

## 用幾倍大的字級畫再縮回來：鏡頭放大之後筆畫仍然清楚。
const SHARP := 6
## 行距（字寬的倍數）。
const COLUMN_STEP := 1.25

var _columns: PackedStringArray
var _area: Rect2
var _color := Color.WHITE


## 掛到擺設上；資料不對就記錄並不畫字。
static func attach(prop: Node2D, data: PropData, flip: bool) -> PropCaption:
	var problem := data.caption_problem()
	if not problem.is_empty():
		push_error("[PropCaption] %s 的看板字不畫：%s" % [data.id, problem])
		return null
	var node := PropCaption.new()
	node.name = "Caption"
	node._columns = data.caption
	node._area = data.caption_rect
	node._color = data.caption_color
	if flip:  # 圖左右翻，字的位置跟著翻，字本身不翻
		node._area.position.x = data.size.x - data.caption_rect.end.x
	LightKit.mark_emissive(node)
	prop.add_child(node)
	return node


## 一個字多大：放得進範圍的最大值。
static func letter_size(columns: PackedStringArray, area: Rect2) -> float:
	var longest := 1
	for column in columns:
		longest = maxi(longest, column.length())
	return minf(area.size.y / longest, area.size.x / (1.0 + COLUMN_STEP * (columns.size() - 1)))


func _draw() -> void:
	var font := UiKit.font()
	var side := letter_size(_columns, _area)
	var points := maxi(1, int(side * SHARP))
	var drop := (font.get_ascent(points) - font.get_descent(points)) * 0.5
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / SHARP)
	for index in _columns.size():
		var x := _area.end.x - side * (0.5 + COLUMN_STEP * index)
		for row in _columns[index].length():
			var letter := _columns[index][row]
			var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
			var at := Vector2(x, _area.position.y + side * (row + 0.5)) * SHARP + Vector2(-width * 0.5, drop)
			draw_string(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, points, _color)
