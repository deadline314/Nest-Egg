class_name FilmShops
extends Node2D
## 進場短片裡的一排店（NE-638 市集）：鐵門一扇接一扇拉起、店裡的燈亮，之後又一間一間熄掉。
## 每一間是 [從左邊數第幾格, 幾秒開始拉, 拉到多高（1＝全開）, 幾秒熄燈]；是哪一種店看那一格牆面用的圖。
## 掛在 BackWall 底下，和牆面受同樣的光；演完整個拿掉，留下的就是平常的店。

const TILE := 16.0
const ART := "res://art/environment/facades/"
## 牆面圖是世界的幾倍大。
const PIXELS := 4.0
const RAISE := 0.75
const LIGHT_UP := 0.35
const GO_DARK := 0.22
const LAMP := Color(1.0, 0.7, 0.4)
const LAMP_STRENGTH := 0.1
## 店裡的貨被燈照亮多少：把那一塊牆面用燈的顏色再加一次，亮的是東西，不是一層霧。
const GOODS := Color(1.55, 1.1, 0.65)
## 門口的燈籠與雨棚只分到一部分，越往上越暗。
const FRONT_SHARE := 0.55
const FRONT_FADE := 7.0
const SPILL_STRENGTH := 0.2
const RIM := Color(0.05, 0.05, 0.055)
## 開口（牆面圖的像素）：左、上、右、下。和 art_src/environment/stall_shutter/build.py 同一組數字。
const SHOPS := {
	"street_stall_g0.png": {"open": Rect2(72, 40, 380, 248), "front": "stall_front_a.png"},
	"street_stall_g2.png": {"open": Rect2(50, 62, 396, 244), "front": "stall_front_b.png"},
	"street_stall_g4.png": {"open": Rect2(40, 40, 412, 238), "front": "stall_front_c.png"},
}

## 紅燈籠的正中央（牆面圖的像素）：店門口的一串，和樓上陽台外面那一串。門拉起來之後一顆接一顆亮。
const LANTERNS := {
	"stall_front_a.png": [Vector2(15, 93)],
	"stall_front_b.png": [],
	"stall_front_c.png": [Vector2(10, 66), Vector2(70, 78), Vector2(148, 86), Vector2(230, 89), Vector2(305, 86), Vector2(374, 78)],
	"street_stall_b2.png": [Vector2(70, 112), Vector2(141, 114), Vector2(182, 128), Vector2(228, 133)],
	"street_stall_b3.png": [Vector2(34, 130), Vector2(92, 114), Vector2(151, 103), Vector2(205, 86)],
}
const LANTERN_AFTER := 0.45
const LANTERN_STEP := 0.09
const LANTERN_CORE := Color(1.0, 0.42, 0.2, 0.55)
const LANTERN_HALO := Color(1.0, 0.3, 0.14, 0.16)

var _shops: Array[Dictionary] = []
var _time := 0.0
var _lamps := Node2D.new()
var _spill := Node2D.new()
var _fronts := Node2D.new()
var _shutter: Texture2D


static func attach(walls: BackWall, rows: Array) -> FilmShops:
	var shops := FilmShops.new()
	shops.name = "FilmShops"
	shops._claim(walls, rows)
	walls.add_child(shops)
	var ambient := walls.get_node_or_null(^"FacadeGlow")
	if ambient != null:
		walls.move_child(shops, ambient.get_index())  # 牆面的窗光與環境光照樣加在上面，顏色才接得上
	return shops


func _claim(walls: BackWall, rows: Array) -> void:
	_shutter = walls.lit_texture(ART + "stall_shutter.png", Vector2i(16, 16))
	for row: Array in rows:
		var col := int(float(row[0]) / BackWall.PANEL_TILES)
		var modules: Array = walls.geometry.modules[col] if col < walls.geometry.modules.size() else []
		var look: Dictionary = SHOPS.get(str(modules[0]["path"]).get_file(), {}) if not modules.is_empty() else {}
		if look.is_empty():
			push_error("[AreaFilm] 第 %d 格的牆面不是一間店的左半邊，短片裡少這一扇門" % int(row[0]))
			continue
		var corner := (modules[0]["rect"] as Rect2).position
		var open: Rect2 = look["open"]
		var goods: Array = []
		for beside in 2:
			var parts: Array = walls.geometry.modules[col + beside] if col + beside < walls.geometry.modules.size() else []
			if not parts.is_empty():
				goods.append([walls.lit_texture(str(parts[0]["path"]), Vector2i(16, 16)), parts[0]["rect"]])
		var front_at := Vector2(corner.x + open.position.x / PIXELS, corner.y)
		var lanterns: Array[Vector2] = []
		for at: Vector2 in LANTERNS[look["front"]]:
			lanterns.append(front_at + at / PIXELS)
		for beside in 2:
			for module: Dictionary in walls.geometry.modules[col + beside] if col + beside < walls.geometry.modules.size() else []:
				for at: Vector2 in LANTERNS.get(str(module["path"]).get_file(), []):
					lanterns.append((module["rect"] as Rect2).position + at / PIXELS)
		_shops.append({
			"lanterns": lanterns, "goods": goods,
			"open": Rect2(corner + open.position / PIXELS, open.size / PIXELS),
			"front": walls.lit_texture(ART + str(look["front"]), Vector2i(16, 16)), "front_at": front_at,
			"ground": (modules[0]["rect"] as Rect2).end.y, "up": float(row[1]), "to": float(row[2]), "dark": float(row[3])})


func _ready() -> void:
	for lamp: Node2D in [_lamps, _spill, _fronts]:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		lamp.material = add
		add_child(lamp)
	_lamps.show_behind_parent = true
	_lamps.draw.connect(_draw_lamps)
	_fronts.draw.connect(_draw_fronts)
	_spill.z_as_relative = false
	_spill.z_index = WorldLayers.KEY_LIGHT_SHEEN
	_spill.draw.connect(_draw_spill)


func show_at(time: float) -> void:
	_time = time
	queue_redraw()
	_lamps.queue_redraw()
	_fronts.queue_redraw()
	_spill.queue_redraw()


## 0＝關著、1＝全開：先頓一下，再一口氣捲上去，到頂時彈一小下。
func raised(shop: Dictionary) -> float:
	var t := clampf((_time - float(shop["up"])) / RAISE, 0.0, 1.0)
	return float(shop["to"]) * (1.0 - pow(1.0 - t, 2.2)) * (1.0 + 0.06 * sin(t * PI))


## 燈有多亮：門一離地就亮，熄的時候閃一下才滅。
func lit(shop: Dictionary) -> float:
	var on := clampf((_time - float(shop["up"]) - 0.1) / LIGHT_UP, 0.0, 1.0)
	var off := clampf((_time - float(shop["dark"])) / GO_DARK, 0.0, 1.0)
	return on * (1.0 if off <= 0.0 else 0.0 if off >= 1.0 or (off > 0.3 and off < 0.55) else 0.6)


func _draw() -> void:
	for shop in _shops:
		var open: Rect2 = shop["open"]
		var hung := open.size.y * clampf(1.0 - raised(shop), 0.0, 1.0)
		if hung > 0.5:
			var size := Vector2(open.size.x, hung) * PIXELS
			var from := Vector2(0.0, maxf(0.0, _shutter.get_height() - size.y))
			draw_texture_rect_region(_shutter, Rect2(open.position, Vector2(open.size.x, hung)), Rect2(from, Vector2(_shutter.get_width(), size.y)))
			draw_rect(Rect2(open.position + Vector2(0.0, hung - 1.5), Vector2(open.size.x, 1.5)), RIM)
		var front: Texture2D = shop["front"]
		draw_texture_rect(front, Rect2(shop["front_at"], front.get_size() / PIXELS), false)


func _draw_lamps() -> void:
	var soft := LightKit.soft_texture()
	for shop in _shops:
		var glow := lit(shop)
		if glow > 0.0:
			var open: Rect2 = shop["open"]
			for part: Array in shop["goods"]:
				var shown := open.intersection(part[1])
				if shown.has_area():
					_lamps.draw_texture_rect_region(part[0], shown, Rect2((shown.position - part[1].position) * PIXELS, shown.size * PIXELS), Color(GOODS, glow))
			var from := Rect2(soft.get_size() * Vector2(0.12, 0.3), soft.get_size() * Vector2(0.76, 0.62))
			_lamps.draw_texture_rect_region(soft, open, from, Color(LAMP, LAMP_STRENGTH * glow))


## 掛在門口的燈籠和雨棚下緣也照得到店裡的燈；少了這一層，燈籠會變成一塊黑影。
func _draw_fronts() -> void:
	for shop in _shops:
		var glow := lit(shop)
		if glow > 0.0:
			var front: Texture2D = shop["front"]
			var from: Vector2 = shop["front_at"]
			var size := front.get_size() / PIXELS
			var edge := (shop["open"] as Rect2).position.y - from.y
			var warm := Color(GOODS * FRONT_SHARE, glow)
			_front_band(front, from, size, 0.0, edge, Color(warm, 0.0), warm)
			_front_band(front, from, size, edge, size.y, warm, warm)
		var lanterns: Array[Vector2] = shop["lanterns"]
		for i in lanterns.size():
			var on := glow * clampf((_time - float(shop["up"]) - LANTERN_AFTER - i * LANTERN_STEP) / LANTERN_STEP, 0.0, 1.0)
			if on > 0.0:
				for halo in 2:
					var size := Vector2(34.0, 34.0) if halo else Vector2(9.0, 11.0)
					var tone := LANTERN_HALO if halo else LANTERN_CORE
					_fronts.draw_texture_rect(LightKit.soft_texture(), Rect2(lanterns[i] - size * 0.5, size), false, Color(tone, tone.a * on))


func _front_band(front: Texture2D, from: Vector2, size: Vector2, top: float, bottom: float, upper: Color, lower: Color) -> void:
	# 左右兩端淡掉，雨棚上才不會看到燈光切齊的一條直線。
	var stops := [0.0, FRONT_FADE, size.x - FRONT_FADE, size.x]
	for i in 3:
		var left_on := 0.0 if i == 0 else 1.0
		var right_on := 0.0 if i == 2 else 1.0
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for corner: Vector2 in [Vector2(stops[i], top), Vector2(stops[i + 1], top), Vector2(stops[i + 1], bottom), Vector2(stops[i], bottom)]:
			points.append(from + corner)
			uvs.append(corner / size)
		_fronts.draw_polygon(points, PackedColorArray([Color(upper, upper.a * left_on), Color(upper, upper.a * right_on), Color(lower, lower.a * right_on), Color(lower, lower.a * left_on)]), uvs, front)


## 燈光落在濕的路面上：門開多高就照出來多少。
func _draw_spill() -> void:
	var soft := LightKit.soft_texture()
	for shop in _shops:
		var glow := lit(shop) * raised(shop)
		if glow > 0.0:
			var open: Rect2 = shop["open"]
			_spill.draw_texture_rect_region(soft, Rect2(open.position.x - 6.0, float(shop["ground"]), open.size.x + 12.0, 9.0),
					Rect2(Vector2(0.0, soft.get_height() * 0.5), soft.get_size() * Vector2(1.0, 0.5)), Color(LAMP, SPILL_STRENGTH * glow))
