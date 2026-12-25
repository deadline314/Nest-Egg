extends RefCounted
## HaulBlock 長什麼樣（BG-163）：捲門、鐵門用地圖上其他閘門的同一組圖，推車用押運手那一台；竹竿、積水、摺梯用畫的。
## 座標都是世界像素，HaulBlock 先把畫布移到世界原點。moved：0＝還沒動過、1＝正在擋路或已經打開、2＝倒在地上（只有竹竿）。

const DOOR := "res://art/environment/scene_props/door_parts/door_parts__%s.png"
const CART := "res://art/props/handcart/%s.png"
const CART_PIXEL := 0.0625
const INK := Color("12141a")
const STEEL := Color("5b626c")
const STEEL_EDGE := Color("868f9a")
const CANE := Color("8a7a4c")
const CANE_NODE := Color("5c5030")
const WATER := Color(0.42, 0.55, 0.66, 0.55)
## 閘門的圖是乾淨的藍色；這條巷子的門舊得多。
const WORN := Color(0.72, 0.66, 0.62)
const HOUSING := 9.0
## 竹竿的腳站在哪（離左緣），沒動、倒下擋路、躺平時各斜幾度（0＝往右躺平，-90＝直立）。
const CANES := [[1.0, -86.0, -58.0, -2.0], [5.0, -88.0, -34.0, -5.0], [9.0, -91.0, -72.0, 0.0], [24.0, -99.0, -140.0, -178.0], [30.0, -103.0, -118.0, -181.0]]


static func draw(block: HaulBlock) -> void:
	var area := block.area
	match block.kind:
		&"shutter": _shutter(block, area, block.moved, false)
		&"lift": _shutter(block, area, 1.0 - block.moved, block.moved < 0.05)
		&"bolt": _bolted(block, area, block.moved)
		&"poles": _poles(block, area, block.moved)
		&"water": _water(block, area, block.moved)
		&"cart": _cart(block, area, block.moved)
		&"ladder": _ladder(block, area, block.moved)


## 畫完還要留著：畫布只記編號，圖放掉就變一塊白的。
static var _textures := {}

static func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if _textures[path] == null:
			push_error("[HaulBlock] 找不到 %s，擋路的東西改用素面的鐵板" % path)
	return _textures[path]


static func _put(canvas: CanvasItem, path: String, rect: Rect2, tint := WORN) -> void:
	var texture := _texture(path)
	if texture != null:
		canvas.draw_texture_rect(texture, rect, false, tint)
	else:
		canvas.draw_rect(rect, STEEL * tint)   # 圖不見了也看得出這裡有東西擋著


## 捲門：兩側導軌、上面的捲軸箱、門片、底桿。卡住的那種底桿歪一邊，門片撞凹。
static func _shutter(canvas: HaulBlock, area: Rect2, shut: float, stuck: bool) -> void:
	var top := area.position.y + HOUSING
	var tall := (area.size.y - HOUSING) * shut
	var bar := area.size.x * 46.0 / 160.0
	for x: float in [area.position.x, area.end.x - 2.5]:
		canvas.draw_rect(Rect2(x, area.position.y, 2.5, area.size.y), INK)
		canvas.draw_rect(Rect2(x + 0.75, area.position.y, 0.75, area.size.y), STEEL)
	var tile := _texture(DOOR % "shutter_tile")
	if tall > bar:
		var curtain := Rect2(area.position.x + 1.0, top, area.size.x - 2.0, tall - bar + 1.0)
		if tile != null:
			var texel := tile.get_width() / curtain.size.x
			var high := minf(curtain.size.y * texel, tile.get_height())
			canvas.draw_texture_rect_region(tile, curtain, Rect2(0.0, tile.get_height() - high, tile.get_width(), high), WORN)
		else:
			canvas.draw_rect(curtain, STEEL * WORN)
	var lean := 0.07 if stuck else 0.0
	canvas.aim(Vector2(area.position.x + 1.0, top + maxf(tall - bar, 0.0) - lean * area.size.x), lean)
	_put(canvas, DOOR % "shutter_bar", Rect2(0.0, 0.0, area.size.x - 2.0, bar))
	canvas.aim(Vector2.ZERO)
	_put(canvas, DOOR % "housing", Rect2(area.position.x - 2.0, area.position.y, area.size.x + 4.0, HOUSING))


## 從另一邊閂住的鐵門：閂先滑開，門板再升上去（跟地圖上的門閂門一樣）。
static func _bolted(canvas: HaulBlock, area: Rect2, open: float) -> void:
	var slab := _texture(DOOR % "bulkhead")
	var top := area.position.y + HOUSING
	var left := (area.size.y - HOUSING) * (1.0 - smoothstep(0.35, 1.0, open))
	if left > 0.5:
		var door := Rect2(area.position.x, top, area.size.x, left)
		if slab != null:
			var shown := slab.get_height() * left / (area.size.y - HOUSING)
			canvas.draw_texture_rect_region(slab, door, Rect2(0.0, slab.get_height() - shown, slab.get_width(), shown), WORN)
		else:
			canvas.draw_rect(door, STEEL * WORN)
		var bolt := top + left * 0.5
		var slide := -9.0 * smoothstep(0.0, 0.35, open)
		canvas.draw_rect(Rect2(area.end.x, bolt - 4.0, 5.0, 8.0), INK)
		canvas.draw_rect(Rect2(area.end.x + 0.75, bolt - 3.25, 3.5, 6.5), STEEL)
		_put(canvas, DOOR % "bolt", Rect2(area.position.x + 1.0 + slide, bolt - 2.0, 24.0, 4.0), Color.WHITE)
	_put(canvas, DOOR % "housing", Rect2(area.position.x - 2.0, area.position.y, area.size.x + 4.0, HOUSING))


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


## 大棚中間兜著的一包水；踢開之後倒下來一整片。
static func _water(canvas: HaulBlock, area: Rect2, moved: float) -> void:
	var middle := area.get_center().x
	var brim := area.position.y + 1.0
	var deep := lerpf(13.0, 3.0, minf(moved, 1.0))
	if canvas.used and canvas.tile() == "":
		deep = 3.0
	var bag := PackedVector2Array([Vector2(middle - 22.0, brim)])
	for i in range(0, 13):
		var t := i / 12.0
		bag.append(Vector2(lerpf(middle - 20.0, middle + 20.0, t), brim + sin(t * PI) * deep))
	bag.append(Vector2(middle + 22.0, brim))
	canvas.draw_colored_polygon(bag, Color("2f3f3c"))
	canvas.draw_polyline(bag.slice(1, 14), INK, 1.2)
	canvas.draw_polyline(bag.slice(3, 12), Color(0.5, 0.6, 0.64, 0.5), 0.6)
	if canvas.tile() != "#":
		return
	var time := Time.get_ticks_msec() * 0.001
	var fall := area.end.y - brim - deep
	for i in 14:
		var x := middle + (fmod(i * 7.3, 26.0) - 13.0)
		var at := fmod(time * 2.6 + i * 0.37, 1.0)
		var from := brim + deep + fall * maxf(at - 0.38, 0.0)
		canvas.draw_line(Vector2(x, from), Vector2(x, brim + deep + fall * at), WATER, 1.0 + fmod(i * 0.7, 1.4))
	canvas.draw_line(Vector2(middle - 17.0, area.end.y - 0.8), Vector2(middle + 17.0, area.end.y - 0.8), WATER, 1.6)


static func _cart(canvas: HaulBlock, _area: Rect2, moved: float) -> void:
	var at := canvas.cart_at()
	var turn := canvas.cart_turn()
	canvas.aim(at, turn)
	_put(canvas, CART % "cart", Rect2(-20.0, -44.0, 40.0, 44.0), Color(0.8, 0.8, 0.82))
	for x: float in [-13.5, 14.0]:
		canvas.aim(at + Vector2(x, -4.5).rotated(turn), turn + canvas.wheel_turn())
		_put(canvas, CART % "wheel", Rect2(-4.5, -4.5, 9.0, 9.0), Color(0.8, 0.8, 0.82))
	canvas.aim(at, turn)
	if moved < 0.05 and canvas.rest_tilt != 0.0:   # 停在坡上：輪子前面塞一塊木頭
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(18.0, 0.0), Vector2(18.0, -4.5), Vector2(25.0, 0.0)]), CANE_NODE)
	canvas.aim(Vector2.ZERO)


## 一截鐵梯，從右端的鉸鏈往左放平。
static func _ladder(canvas: HaulBlock, area: Rect2, moved: float) -> void:
	var hinge := Vector2(area.end.x, area.position.y + 2.5)
	canvas.aim(hinge, -PI * 0.5 * (1.0 + minf(moved, 1.0)))
	canvas.draw_rect(Rect2(0.0, -2.5, area.size.x, 5.0), INK)
	canvas.draw_rect(Rect2(0.5, -1.75, area.size.x - 1.0, 3.5), STEEL)
	canvas.draw_rect(Rect2(0.5, 0.9, area.size.x - 1.0, 0.8), STEEL_EDGE)   # 轉過來之後的上緣
	for x in range(5, int(area.size.x) - 2, 7):
		canvas.draw_rect(Rect2(x, -1.0, 2.0, 2.0), INK)
	canvas.aim(Vector2.ZERO)
	canvas.draw_circle(hinge, 2.6, INK)
	canvas.draw_circle(hinge, 1.5, STEEL_EDGE)
