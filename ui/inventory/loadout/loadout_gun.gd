class_name LoadoutGun
extends Node2D
## 選單裡的一把武器（NE-665）：一張大圖沿接縫分成幾塊，拆開時一塊一塊滑出去；換零件的動作和手上的槍同一套（PartSwap）。
## 座標就是大圖的像素（原點在圖的左上角）；大圖只在這裡有參照，選單關掉就放掉。接縫在 data/ui/loadout_stage.json。

const DIR := "res://art/items/menu/%s.png"
## 零件自己的圖（檔名是零件 id），左上角對齊那個位置最左上的一點；沒有就畫槍身原本那一塊。
const PART_DIR := "res://art/items/menu/parts/%s.png"
const RIM := preload("res://ui/inventory/loadout/loadout_rim.gdshader")
## 一塊滑出去多久、下一塊晚多久。
const SLIDE := 0.2
const STAGGER := 0.05
const BODY := &""
const UNLIT := 0.62
## 拆下來的零件最多離開多遠（大圖像素）：長的零件才不會飛過旁邊的清單。
const FAR := 150.0
## 已經拆開的時候只要再離開幾成：上面還有名字。
const OPEN_REACH := 0.35

## 選到的位置；空的＝全部一樣亮。
var focus: StringName = &""
## 沒選到的部分多亮。
var unlit := UNLIT

var _texture: Texture2D
var _look := ""
var _seams: Dictionary = {}  # 位置 -> 接縫資料
var _cells: Dictionary[StringName, Array] = {}  # 位置（BODY＝槍身）-> Array[Rect2]
var _corners: Dictionary[StringName, Vector2] = {}  # 位置最左上的一點
var _parts: Dictionary[StringName, PartSwap] = {}  # 位置 -> 裝著什麼、正在換到哪裡
var _art: Dictionary[StringName, Texture2D] = {}  # 零件 id -> 圖，選單開著才留著
var _open := 0.0
var _open_to := 0.0
var _pried := 0.0  # 重鑄時刀身和護手分開多少
var _notches := 0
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


func look() -> String:
	return _look


## 換一把武器，回傳樣子有沒有換；沒有大圖時用背包圖示頂著。
func show_weapon(weapon: WeaponData, seams: Dictionary) -> bool:
	_set_notches(weapon)
	var look := look_of(weapon)
	if look == _look:
		return false
	_look = look
	_seams = seams
	var path := DIR % look
	_texture = load(path) if ResourceLoader.exists(path) else null
	if _texture == null and weapon != null:
		push_warning("[LoadoutGun] 沒有大圖 %s，先用背包圖示" % path)
		_texture = ItemIcons.for_weapon_hd(weapon)
		_seams = {}
	_parts.clear()
	_open = 0.0
	_cut()
	return true


## 每升一級，握柄上多一道刻痕；重鑄之後從頭刻起（NE-655）。
func _set_notches(weapon: WeaponData) -> void:
	var level := MeleeForge.level_of(weapon)
	var count := posmod(level, MeleeForge.STEP) if level >= MeleeForge.STEP else maxi(0, level - 1)
	if count != _notches:
		_notches = count
		queue_redraw()


## 重鑄用：刀身燒紅多少、敲下去多亮。
func heat(amount: float, flash: float) -> void:
	var rim := material as ShaderMaterial
	var blade := span(&"blade")
	rim.set_shader_parameter(&"heated", Vector2(blade.position.x, blade.end.x) / size().x)
	rim.set_shader_parameter(&"heat", amount)
	rim.set_shader_parameter(&"flash", flash)


## 重鑄用：刀身和護手分開多少（1＝拆開時的距離）。
func pry(amount: float) -> void:
	if amount != _pried:
		_pried = amount
		queue_redraw()


## 一個位置在圖上佔哪一塊；沒有接縫資料就是整張圖。
func span(slot: StringName) -> Rect2:
	var rects: Array = _seams.get(String(slot), {}).get("rects", [])
	if rects.is_empty():
		return Rect2(Vector2.ZERO, size())
	return Rect2(rects[0][0], rects[0][1], rects[0][2] - rects[0][0], rects[0][3] - rects[0][1])


## 散熱孔在圖上從哪到哪（比例）；沒有就是零。
func vents() -> Vector2:
	return _vector(_seams.get("blade", {}).get("vents", [0, 0]))


func size() -> Vector2:
	return _texture.get_size() if _texture != null else Vector2(1, 1)


func slots() -> Array[StringName]:
	var found: Array[StringName] = []
	for slot: String in _seams:
		found.append(StringName(slot))
	return found


## 這個位置裝上 id（空的＝槍原本的那一塊）。
func fit(slot: StringName, id: StringName, animate := false) -> void:
	if not _parts.has(slot):
		_parts[slot] = PartSwap.new(slot, id)
	_parts[slot].to(id)
	if not animate or Settings.get_reduce_ui_motion():
		_parts[slot].finish()
	if id != &"" and not _art.has(id):
		var path := PART_DIR % id
		_art[id] = load(path) if ResourceLoader.exists(path) else null
	queue_redraw()


func is_swapping() -> bool:
	return _parts.values().any(func(swap: PartSwap) -> bool: return swap.is_moving())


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
	var id := _parts[slot].shown() if _parts.has(slot) else &""
	return _vector(seam.get("part_at", {}).get(String(id), seam["at"])) + _offset(slot)


func side(slot: StringName) -> String:
	return _seams.get(String(slot), {}).get("side", "top")


func _open_time() -> float:
	return SLIDE + STAGGER * maxi(0, _seams.size() - 1)


func _process(delta: float) -> void:
	var goal := _open_to * _open_time()
	var moving := not is_equal_approx(_open, goal)
	_open = move_toward(_open, goal, delta)
	for slot in _parts:
		moving = _parts[slot].tick(delta) != PartSwap.Beat.NONE or _parts[slot].is_moving() or moving
	for slot: StringName in _cells:
		var to := 1.0 if focus == &"" or slot == focus else unlit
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
	return _vector(seam["slide"]) * maxf(ease(clampf((_open - order * STAGGER) / SLIDE, 0.0, 1.0), 0.3), _pried if slot == &"blade" else 0.0)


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
		var swap: PartSwap = _parts.get(slot)
		if swap == null or not swap.is_moving():
			_draw_piece(slot, &"" if swap == null else swap.shown(), _offset(slot), 1.0)
			continue
		var whole := piece(slot)
		var middle := whole.get_center().y
		draw_set_transform(Vector2(0.0, middle * (1.0 - swap.squash())), 0.0, Vector2(1.0, swap.squash()))
		_draw_piece(slot, swap.shown(), _offset(slot) + swap.offset(whole.size).limit_length(FAR) * lerpf(1.0, OPEN_REACH, _open / _open_time()), swap.alpha())
		draw_set_transform(Vector2.ZERO)


## 一個位置在圖上佔多大；零件的圖有的留白很多，離開多遠都照原本那一塊算。
func piece(slot: StringName) -> Rect2:
	var whole := Rect2()
	for cell: Rect2 in _cells.get(slot, []):
		whole = cell if not whole.has_area() else whole.merge(cell)
	return whole if whole.has_area() else Rect2(Vector2.ZERO, size())


func _draw_piece(slot: StringName, id: StringName, at: Vector2, alpha: float) -> void:
	var art: Texture2D = _art.get(id)
	if art != null:
		var light: float = _bright.get(slot, 1.0)
		draw_texture(art, _corners[slot] + at, Color(light, light, light, alpha))
	else:
		_draw_cells(slot, at, alpha)


func _draw_cells(slot: StringName, at: Vector2, alpha: float) -> void:
	var light: float = _bright.get(slot, 1.0)
	for cell: Rect2 in _cells[slot]:
		draw_texture_rect_region(_texture, Rect2(cell.position + at, cell.size), cell, Color(light, light, light, alpha))
	var notch: Array = _seams.get(String(slot), {}).get("notch", [])
	if notch.size() == 5:
		_draw_notches(notch, at, light, alpha)


## 刻痕：[第一道 x, 上緣 y, 高, 寬, 間隔]；一道暗槽，右邊留一點反光，微微斜。
func _draw_notches(notch: Array, at: Vector2, light: float, alpha: float) -> void:
	for i in _notches:
		var top := at + Vector2(notch[0] + i * notch[4], notch[1])
		var down := Vector2(-notch[3] * 0.8, notch[2])
		var wide := Vector2(notch[3], 0.0)
		draw_colored_polygon(PackedVector2Array([top, top + wide, top + wide * 0.85 + down, top + wide * 0.15 + down]), Color(0.02, 0.02, 0.025, 0.92 * alpha))
		draw_colored_polygon(PackedVector2Array([top + wide, top + wide * 1.5, top + wide * 1.2 + down, top + wide * 0.85 + down]), Color(0.62 * light, 0.6 * light, 0.62 * light, 0.75 * alpha))


static func _vector(raw: Array) -> Vector2:
	return Vector2(raw[0], raw[1])
