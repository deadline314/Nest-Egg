class_name LoadoutGun
extends Node2D
## 選單裡的一把武器（NE-665）：一張大圖沿接縫分成幾塊，拆開時一塊一塊滑出去，換零件時舊的退出、新的裝上。
## 座標就是大圖的像素（原點在圖的左上角）；大圖只在這裡有參照，選單關掉就放掉。接縫在 data/ui/loadout_stage.json。

const DIR := "res://art/items/menu/%s.png"
## 零件自己的圖（檔名是零件 id），左上角對齊那個位置最左上的一點；沒有就畫槍身原本那一塊。
const PART_DIR := "res://art/items/menu/parts/%s.png"
const RIM := preload("res://ui/inventory/loadout/loadout_rim.gdshader")
## 一塊滑出去多久、下一塊晚多久。
const SLIDE := 0.2
const STAGGER := 0.05
const SWAP := 0.42
## 換零件時退出去的距離是拆開時的幾倍。
const SWAP_REACH := 2.4
const BODY := &""

## 選到的位置；空的＝全部一樣亮。
var focus: StringName = &""

var _texture: Texture2D
var _look := ""
var _seams: Dictionary = {}  # 位置 -> 接縫資料
var _cells: Dictionary[StringName, Array] = {}  # 位置（BODY＝槍身）-> Array[Rect2]
var _corners: Dictionary[StringName, Vector2] = {}  # 位置最左上的一點
var _parts: Dictionary[StringName, PartData] = {}
var _old: Dictionary[StringName, PartData] = {}
var _art: Dictionary[StringName, Texture2D] = {}  # 零件 id -> 圖，選單開著才留著
var _swap: Dictionary[StringName, float] = {}
var _open := 0.0
var _open_to := 0.0
var _bright: Dictionary[StringName, float] = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var rim := ShaderMaterial.new()
	rim.shader = RIM
	rim.set_shader_parameter(&"lit", UiStyle.color(&"glow_a"))
	rim.set_shader_parameter(&"shaded", UiStyle.color(&"glow_c"))
	material = rim


static func look_of(weapon: WeaponData) -> String:
	return "" if weapon == null else weapon.melee_profile if weapon.is_melee() else weapon.visual_id


## 換一把武器；沒有大圖時用背包圖示頂著。
func show_weapon(weapon: WeaponData, seams: Dictionary) -> void:
	var look := look_of(weapon)
	if look == _look:
		return
	_look = look
	_seams = seams
	var path := DIR % look
	_texture = load(path) if ResourceLoader.exists(path) else null
	if _texture == null and weapon != null:
		push_warning("[LoadoutGun] 沒有大圖 %s，先用背包圖示" % path)
		_texture = ItemIcons.for_weapon_hd(weapon)
		_seams = {}
	_parts.clear()
	_old.clear()
	_swap.clear()
	_open = 0.0
	_cut()


func size() -> Vector2:
	return _texture.get_size() if _texture != null else Vector2(1, 1)


func slots() -> Array[StringName]:
	var found: Array[StringName] = []
	for slot: String in _seams:
		found.append(StringName(slot))
	return found


func fit(slot: StringName, part: PartData, animate := false) -> void:
	if _parts.get(slot) == part and _parts.has(slot):
		return
	if animate and not Settings.get_reduce_ui_motion():
		_old[slot] = _parts.get(slot)
		_swap[slot] = 0.0
	_parts[slot] = part
	if part != null and not _art.has(part.id):
		var path := PART_DIR % part.id
		_art[part.id] = load(path) if ResourceLoader.exists(path) else null
	_cut()


func open(on: bool, at_once := false) -> void:
	_open_to = 1.0 if on else 0.0
	if at_once or Settings.get_reduce_ui_motion():
		_open = _open_to * _open_time()
	queue_redraw()


## 連線的端點，跟著滑出去的那一塊走。
func anchor(slot: StringName) -> Vector2:
	var seam: Dictionary = _seams.get(String(slot), {})
	if seam.is_empty():
		return size() * 0.5
	var part: PartData = _parts.get(slot)
	return _vector(seam.get("part_at", {}).get("" if part == null else String(part.id), seam["at"])) + _offset(slot)


func side(slot: StringName) -> String:
	return _seams.get(String(slot), {}).get("side", "top")


func _open_time() -> float:
	return SLIDE + STAGGER * maxi(0, _seams.size() - 1)


func _process(delta: float) -> void:
	var goal := _open_to * _open_time()
	var moving := not is_equal_approx(_open, goal)
	_open = move_toward(_open, goal, delta)
	for slot: StringName in _swap.keys():
		moving = true
		_swap[slot] += delta / SWAP
		if _swap[slot] >= 1.0:
			_swap.erase(slot)
			_old.erase(slot)
	for slot: StringName in _cells:
		var to := 1.0 if focus == &"" or slot == focus else 0.62
		if not is_equal_approx(_bright.get(slot, 1.0), to):
			_bright[slot] = move_toward(_bright.get(slot, 1.0), to, delta * 5.0)
			moving = true
	if moving:
		queue_redraw()


func _offset(slot: StringName) -> Vector2:
	var seam: Dictionary = _seams.get(String(slot), {})
	if seam.is_empty():
		return Vector2.ZERO
	var order := _seams.keys().find(String(slot))
	return _vector(seam["slide"]) * ease(clampf((_open - order * STAGGER) / SLIDE, 0.0, 1.0), 0.3)


## 照接縫把整張圖切成格子，每一格歸給一個位置，剩下的是槍身。裝著的零件自己有圖時，那一塊就不畫。
func _cut() -> void:
	_cells = {BODY: []}
	var xs: Array[float] = [0.0, size().x]
	var ys: Array[float] = [0.0, size().y]
	var owned: Array[Array] = []
	for slot: String in _seams:
		_cells[StringName(slot)] = []
		_corners[StringName(slot)] = Vector2.INF
		for raw: Array in _seams[slot]["rects"]:
			var rect := Rect2(raw[0], raw[1], raw[2] - raw[0], raw[3] - raw[1]).intersection(Rect2(Vector2.ZERO, size()))
			_corners[StringName(slot)] = _corners[StringName(slot)].min(rect.position)
			owned.append([StringName(slot), rect])
			for x: float in [rect.position.x, rect.end.x]:
				if x not in xs:
					xs.append(x)
			for y: float in [rect.position.y, rect.end.y]:
				if y not in ys:
					ys.append(y)
	xs.sort()
	ys.sort()
	for j in ys.size() - 1:
		for i in xs.size() - 1:
			var cell := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			var owner_slot := BODY
			for entry in owned:
				if (entry[1] as Rect2).has_point(cell.get_center()):
					owner_slot = entry[0]
			_cells[owner_slot].append(cell)
	queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	_draw_cells(BODY, Vector2.ZERO, 1.0)
	for slot in _cells:
		if slot == BODY:
			continue
		var at := _offset(slot)
		if not _swap.has(slot):
			_draw_piece(slot, _parts.get(slot), at, 1.0)
			continue
		# 前四成時間舊的退出去，後面新的裝上。
		var away := _vector(_seams[String(slot)]["slide"]) * SWAP_REACH
		var done := _swap[slot]
		if done < 0.4:
			_draw_piece(slot, _old.get(slot), at + away * ease(done / 0.4, 2.0), 1.0 - done / 0.4)
		else:
			var into := (done - 0.4) / 0.6
			_draw_piece(slot, _parts.get(slot), at + away * (1.0 - ease(into, 0.25)), minf(1.0, into * 2.5))


func _draw_piece(slot: StringName, part: PartData, at: Vector2, alpha: float) -> void:
	var art: Texture2D = null if part == null else _art.get(part.id)
	if art != null:
		var light: float = _bright.get(slot, 1.0)
		draw_texture(art, _corners[slot] + at, Color(light, light, light, alpha))
	else:
		_draw_cells(slot, at, alpha)


func _draw_cells(slot: StringName, at: Vector2, alpha: float) -> void:
	var light: float = _bright.get(slot, 1.0)
	for cell: Rect2 in _cells[slot]:
		draw_texture_rect_region(_texture, Rect2(cell.position + at, cell.size), cell, Color(light, light, light, alpha))


static func _vector(raw: Array) -> Vector2:
	return Vector2(raw[0], raw[1])
