class_name WallPlate
extends Node2D
## 整條背牆畫成一張圖（BG-156）：同一個人一次畫完的牆，取代一格一格拼起來的立面小貼圖。
## 圖切成一塊一塊，只留鏡頭附近的幾塊在記憶體裡。資料由 tools/assets/wall_plate.py 產生。
## 地圖或立面改過、圖對不上時不使用，退回原本的小貼圖並記錄是哪一關。

const DIR := "res://data/environment/wall_plates/"
const ART := "res://art/environment/walls/"
## 每世界像素幾個貼圖點（和立面小貼圖一樣）。
const PX := 4
## 鏡頭外多少世界像素就先載入；再遠 KEEP 才放掉，來回走不會一直重載。
const AHEAD := 128.0
const KEEP := 256.0

## 擺設要調成什麼樣子才和這面牆像同一張畫（PropNode.set_tone）：最亮到哪裡、顏色留幾成、鏽水多重、哪幾件少調一點。
var tone := {}

var _cells: Array[_Cell] = []
var _seen := Rect2()
var _waiting := false


static func exists(level_id: String) -> bool:
	return not level_id.is_empty() and FileAccess.file_exists(DIR + level_id + ".json")


## 沒有這一關的圖、資料壞掉或對不上時回傳 null。
static func open(level_id: String, walls: BackWall) -> WallPlate:
	var path := DIR + level_id + ".json"
	if not exists(level_id):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("cells") is Array:
		push_error("[WallPlate] %s 讀不懂，改用立面小貼圖" % path)
		return null
	if data.get("source") != fingerprint(walls):
		push_warning("[WallPlate] %s 的牆面改過、整張背景還沒重畫，改用立面小貼圖（tools/assets/wall_plate.py）" % level_id)
		return null
	var plate := WallPlate.new()
	plate.name = "WallPlate"
	if data.get("tone") is Dictionary:
		plate.tone = data["tone"]
	for raw: Array in data["cells"]:
		var cell := _Cell.new()
		cell.rect = Rect2(raw[0], raw[1], raw[2], raw[3])
		cell.path = "%s%s/%d_%d.webp" % [ART, level_id, raw[0], raw[1]]
		if not ResourceLoader.exists(cell.path):
			push_error("[WallPlate] 找不到 %s，改用立面小貼圖" % cell.path)
			cell.free()
			plate.free()
			return null
		plate._cells.append(cell)
		plate.add_child(cell)
	var halo := "%s%s/halo.webp" % [ART, level_id]
	if data.get("size") is Array and ResourceLoader.exists(halo):
		plate.add_child(_window_light(load(halo), Vector2(data["size"][0], data["size"][1])))
	return plate


## 亮著的窗把旁邊的牆染上顏色：整條牆一張很小的圖，疊加一次。
static func _window_light(texture: Texture2D, area: Vector2) -> Sprite2D:
	var light := Sprite2D.new()
	light.name = "WindowLight"
	light.texture = texture
	light.centered = false
	light.scale = area / texture.get_size()
	light.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	light.material = LightKit.additive_emissive_material()
	return light


## 牆面的樣子：每一塊立面放在哪裡、用哪張圖。有一處不同，整張背景就要重畫。
static func fingerprint(walls: BackWall) -> String:
	var geometry := walls.geometry
	var parts := PackedStringArray([str(geometry.outdoor.hex_encode()), str(walls.interior_rects)])
	for col in geometry.modules.size():
		for module: Dictionary in geometry.modules[col]:
			parts.append("%s|%s|%s" % [module["rect"], module["path"], module.get("tone", Color.WHITE)])
		if geometry.outdoor[col] == 0:
			for row in geometry.rows:
				parts.append(str(geometry.holes[row * geometry.columns + col]))
	return "\n".join(parts).md5_text().left(16)


## 擺設排在哪裡：它們的影子畫在牆上，搬了東西就要重新切塊（wall_plate.py cut，不用重畫）。
static func arrangement(data: LevelData) -> String:
	return (str(data.load_layout_value("props")) + str(data.load_layout_value("midground"))).md5_text().left(16)


func _ready() -> void:
	Settings.display_changed.connect(_refresh_normals)


func _process(_delta: float) -> void:
	var view := get_viewport().canvas_transform.affine_inverse() * get_viewport().get_visible_rect()
	if view == _seen and not _waiting:
		return
	_seen = view
	_waiting = false
	var loaded := false
	for cell in _cells:
		if cell.texture == null:
			if cell.rect.intersects(view):
				cell.take()
			elif cell.rect.intersects(view.grow(AHEAD)):
				if loaded:
					_waiting = true  # 一格只先載一塊，走路時不會頓
				else:
					cell.take()
					loaded = true
		elif not cell.rect.intersects(view.grow(KEEP)):
			cell.drop()


func _refresh_normals() -> void:
	for cell in _cells:
		if cell.texture != null:
			cell.take()


## 把牆上的一塊挪開 by 再畫一次（短片裡滑開的門）；那一塊有還沒載入的就不畫，回傳 false。
func draw_part(canvas: CanvasItem, area: Rect2, by: Vector2) -> bool:
	var under := _cells.filter(func(cell: _Cell) -> bool: return cell.rect.intersects(area))
	if under.is_empty() or under.any(func(cell: _Cell) -> bool: return cell.texture == null):
		return false
	for cell: _Cell in under:
		var part := cell.rect.intersection(area)
		canvas.draw_texture_rect_region(cell.texture, Rect2(part.position + by, part.size), Rect2((part.position - cell.rect.position) * PX, part.size * PX))
	return true


## 現在在記憶體裡的塊數（量測與測試用）。
func held() -> int:
	return _cells.reduce(func(sum: int, cell: _Cell) -> int: return sum + int(cell.texture != null), 0)


class _Cell:
	extends Node2D

	var rect := Rect2()
	var path := ""
	var texture: CanvasTexture

	func take() -> void:
		texture = CanvasTexture.new()
		texture.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		texture.diffuse_texture = load(path)
		var normal := path.trim_suffix(".webp") + "_n.webp"
		if LitTextures.is_enabled() and ResourceLoader.exists(normal):
			texture.normal_texture = load(normal)
		queue_redraw()

	func drop() -> void:
		texture = null
		queue_redraw()

	func _draw() -> void:
		if texture != null:
			draw_texture_rect(texture, rect, false)
