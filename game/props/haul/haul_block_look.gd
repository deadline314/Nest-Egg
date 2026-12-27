extends RefCounted
## HaulBlock 長什麼樣（BG-163、待看 103）：捲門從側面看，竹竿用畫的，曬衣架是一張圖。
## 座標都是世界像素，HaulBlock 先把畫布移到世界原點。moved：0＝站著、1＝正在擋路、2＝躺平在地上。

const RACK := "res://art/environment/scene_props/laundry/laundry__garment_rack.png"
const RACK_SIZE := Vector2(55.5, 60.0)
## 洗衣間的燈很暗：衣服壓灰一階，才不會比人亮。
const RACK_TINT := Color(0.72, 0.74, 0.78)
const INK := Color("12141a")
const STEEL := Color("5b626c")
const STEEL_EDGE := Color("868f9a")
const CANE := Color("8a7a4c")
const CANE_NODE := Color("5c5030")
## 捲門的側面：門片多厚、一片多高、軌道與捲筒箱的寬度、整捲捲滿時多粗。
const CURTAIN := 8.0
const SLAT := 4.0
const RAIL := 13.0
const BOX := Vector2(30.0, 24.0)
const ROLL := Vector2(5.5, 10.0)
const PAINT := Color("5b646e")
const PAINT_LIT := Color("8b96a2")
const PAINT_DARK := Color("3b424b")
const PASSAGE := Color(0.02, 0.025, 0.035, 0.78)
const TAPE := Color("b98a2e")
## 竹竿的腳站在哪（離左緣），沒動、倒下擋路、躺平時各斜幾度（0＝往右躺平，-90＝直立）。
const CANES := [[1.0, -86.0, -58.0, -2.0], [5.0, -88.0, -34.0, -5.0], [9.0, -91.0, -72.0, 0.0], [24.0, -99.0, -140.0, -178.0], [30.0, -103.0, -118.0, -181.0]]


static func draw(block: HaulBlock) -> void:
	var area := block.area
	match block.kind:
		&"shutter": _shutter(block, area, block.gap)
		&"poles": _poles(block, area, block.moved)
		&"rack": _rack(block, area, block.moved)


## 畫完還要留著：畫布只記編號，圖放掉就變一塊白的。
static var _textures := {}

static func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if _textures[path] == null:
			push_error("[HaulBlock] 找不到 %s，擋路的東西改用素面的鐵板" % path)
	return _textures[path]


## 捲門切開來看：牆裡的通道、立在中間的軌道、一片一片接起來的門片、底桿，上面是捲著門片的箱子。
static func _shutter(canvas: HaulBlock, area: Rect2, gap: float) -> void:
	var middle := area.get_center().x
	canvas.draw_rect(area, PASSAGE)
	for x: float in [area.position.x, area.end.x - 2.0]:   # 門洞兩側的包角鐵
		canvas.draw_rect(Rect2(x, area.position.y, 2.0, area.size.y), STEEL)
		canvas.draw_rect(Rect2(x, area.position.y, 0.6, area.size.y), STEEL_EDGE)
	canvas.draw_rect(Rect2(area.position.x, area.end.y - 1.5, area.size.x, 1.5), STEEL)
	var rail := Rect2(middle - RAIL * 0.5, area.position.y, RAIL, area.size.y)
	canvas.draw_rect(rail, INK)
	canvas.draw_rect(rail.grow_individual(-1.0, 0.0, -1.0, 0.0), PAINT_DARK.darkened(0.45))
	for y in range(18, int(area.size.y), 24):   # 鎖在牆上的螺栓
		for x: float in [rail.position.x + 1.6, rail.end.x - 1.6]:
			canvas.draw_circle(Vector2(x, area.position.y + y), 0.7, STEEL_EDGE)
	var box := Rect2(middle - BOX.x * 0.5, area.position.y, BOX.x, BOX.y)
	var bottom := area.end.y - gap
	var at := bottom - 5.0
	while at > box.end.y - SLAT:
		_slat(canvas, middle, at)
		at -= SLAT
	# 底桿：比門片厚，貼一段警示條，底下一條膠條。
	canvas.draw_rect(Rect2(middle - 6.0, bottom - 6.0, 12.0, 5.0), INK)
	canvas.draw_rect(Rect2(middle - 5.2, bottom - 5.4, 10.4, 3.8), TAPE)
	for i in 3:
		var x := middle - 4.4 + i * 3.6
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x, bottom - 1.6), Vector2(x + 1.5, bottom - 1.6), Vector2(x + 2.7, bottom - 5.4), Vector2(x + 1.2, bottom - 5.4)]), INK)
	canvas.draw_rect(Rect2(middle - 4.5, bottom - 1.2, 9.0, 1.2), INK)
	# 拉繩：門開得越高，露出來的越長。
	canvas.draw_line(Vector2(middle + 5.0, bottom - 3.0), Vector2(middle + 5.0, bottom + minf(gap * 0.5, 13.0)), CANE, 1.0)
	_drum(canvas, box, clampf(gap / area.size.y, 0.0, 1.0))


## 一片門片：往外鼓的弧形，上下勾在一起。
static func _slat(canvas: CanvasItem, x: float, y: float) -> void:
	var half := CURTAIN * 0.5
	canvas.draw_rect(Rect2(x - half + 0.8, y, CURTAIN - 1.6, SLAT), PAINT_DARK)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - half + 0.8, y), Vector2(x + half - 0.8, y), Vector2(x + half, y + SLAT * 0.5),
			Vector2(x + half - 0.8, y + SLAT - 0.8), Vector2(x - half + 0.8, y + SLAT - 0.8), Vector2(x - half, y + SLAT * 0.5)]), PAINT)
	canvas.draw_line(Vector2(x - half + 0.6, y + 1.0), Vector2(x - half + 0.6, y + SLAT - 1.0), PAINT_LIT, 0.8)


## 捲筒箱：側板切開一個口，看得到捲起來的門片；門開得越高捲得越粗。
static func _drum(canvas: CanvasItem, box: Rect2, open: float) -> void:
	canvas.draw_rect(box.grow(1.0), INK)
	canvas.draw_rect(box, PAINT_DARK)
	canvas.draw_rect(Rect2(box.position, Vector2(box.size.x, 1.4)), PAINT)
	canvas.draw_rect(Rect2(box.position + Vector2(0.0, box.size.y - 1.2), Vector2(box.size.x, 1.2)), PAINT_DARK.darkened(0.4))
	var hub := box.get_center()
	canvas.draw_circle(hub, ROLL.y + 0.8, INK)
	var size := lerpf(ROLL.x, ROLL.y, open)
	var turn := open * TAU * 3.0
	while size > 2.6:
		canvas.draw_circle(hub, size, PAINT if int(size * 0.5) % 2 == 0 else PAINT_DARK)
		canvas.draw_arc(hub, size, turn, turn + 4.6, 18, PAINT_LIT, 0.6)
		size -= 2.0
	canvas.draw_circle(hub, 2.2, STEEL_EDGE)
	canvas.draw_line(hub, hub + Vector2.from_angle(turn) * 2.0, INK, 0.9)
	for corner: Vector2 in [Vector2(2.4, 3.6), Vector2(box.size.x - 2.4, 3.6), Vector2(2.4, box.size.y - 3.2), Vector2(box.size.x - 2.4, box.size.y - 3.2)]:
		canvas.draw_circle(box.position + corner, 0.8, STEEL_EDGE)


## 曬衣架站在擋路的那幾格右邊，推了往左倒：腳先離地，倒到一半卡在牆邊擋住路，最後整個躺平。
static func _rack(canvas: HaulBlock, area: Rect2, moved: float) -> void:
	var turn := deg_to_rad(-62.0) * minf(moved, 1.0) + deg_to_rad(-26.0) * maxf(moved - 1.0, 0.0)
	canvas.aim(Vector2(area.end.x, area.end.y), turn)
	var texture := _texture(RACK)
	var rect := Rect2(Vector2(0.0, -RACK_SIZE.y), RACK_SIZE)
	if texture != null:
		canvas.draw_texture_rect(texture, rect, false, RACK_TINT)
	else:
		canvas.draw_rect(rect, STEEL)   # 圖不見了也看得出這裡有東西擋著
	canvas.aim(Vector2.ZERO)


static func _poles(canvas: HaulBlock, area: Rect2, moved: float) -> void:
	for cane: Array in CANES:
		var turn: float = lerpf(cane[1], cane[2], moved) if moved <= 1.0 else lerpf(cane[2], cane[3], moved - 1.0)
		var foot := Vector2(area.position.x + float(cane[0]), area.end.y - 1.5)
		var way := Vector2.from_angle(deg_to_rad(turn))
		var tip := foot + way * (area.size.y - 3.0)
		canvas.draw_line(foot, tip, INK, 3.0)
		canvas.draw_line(foot, tip, CANE, 1.8)
		var across := way.orthogonal() * 1.3
		for i in range(1, 6):
			var node := foot.lerp(tip, i / 6.0 + float(cane[0]) * 0.004)
			canvas.draw_line(node - across, node + across, CANE_NODE, 0.9)
