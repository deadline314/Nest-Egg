class_name LoadoutGun
extends Node2D
## 選單裡的一把武器（NE-665）：一張大圖沿接縫分成幾塊，拆開時一塊一塊滑出去；換零件的動作和手上的槍同一套（PartSwap）。
## 座標就是大圖的像素（原點在圖的左上角）；大圖只在這裡有參照，選單關掉就放掉。接縫在 data/ui/loadout_stage.json。

const DIR := "res://art/items/menu/%s.png"
## 零件自己的圖（檔名是零件 id），左上角對齊那個位置最左上的一點；沒有就畫槍身原本那一塊。
const PART_DIR := "res://art/items/menu/parts/%s.png"
## 槍自己的零件有單獨的圖時的檔名（外觀_位置），和零件拿掉以後露出來的接頭（外觀_位置_seat）。
const OWN := "%s_%s"
const SEAT := "%s_%s_seat"
const RIM := preload("res://ui/inventory/loadout/loadout_rim.gdshader")
## 一塊滑出去多久、下一塊晚多久。
const SLIDE := 0.2
## 拆下來再裝上去幾秒；大圖看得清楚，比手上的慢一點。
const SWAP_TIME := 0.9
const STAGGER := 0.05
const BODY := &""
## 裝到底時槍身跟著頓一下：大圖像素、多快停下來。
const KICK := 5.0
const KICK_SETTLE := 14.0
const LAMP := Color(0.98, 0.93, 0.85)
## 拆下來的零件最多離開多遠（大圖像素）：長的零件才不會飛過旁邊的清單。
const FAR := 170.0
## 已經拆開的時候只要再離開幾成：上面還有名字。
const OPEN_REACH := 0.35
const CUTS := "res://data/ui/weapon_cuts.json"
## 短於這樣的切面不出插榫；長過這樣就做成軌道。
const TONGUE_MIN := 34.0
const TONGUE_RAIL := 230.0
## 攤在墊布上時每一塊歪幾度（照接縫的順序輪）。
const TURNS: Array[float] = [2.4, -1.3, 1.7, -5.0]

## 攤在櫃台的墊布上（NE-614）：每一塊有自己的影子，拆開時各歪一點點。
var laid := false

var _texture: Texture2D
var _look := ""
var _cuts: Array = []  # 哪些邊是切面（data/ui/weapon_cuts.json，工具算的）
var _seams: Dictionary = {}  # 位置 -> 接縫資料
var _cells: Dictionary[StringName, Array] = {}  # 位置（BODY＝槍身）-> Array[Rect2]
var _corners: Dictionary[StringName, Vector2] = {}  # 位置最左上的一點
var _parts: Dictionary[StringName, PartSwap] = {}  # 位置 -> 裝著什麼、正在換到哪裡
var _art: Dictionary[StringName, Texture2D] = {}  # 零件 id -> 圖，選單開著才留著
var _open := 0.0
var _open_to := 0.0
var _pried := 0.0  # 重鑄時刀身和護手分開多少
var _notches := 0
var _kick := Vector2.ZERO
## 正在畫影子時的顏色。
var _ink := Color.TRANSPARENT
static var _cuts_of: Dictionary = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var rim := ShaderMaterial.new()
	rim.shader = RIM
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
	_cuts = _all_cuts().get(look, []) if not _seams.is_empty() else []
	_parts.clear()
	_open = 0.0
	_cut()
	for slot in _cells:
		_load_art(OWN % [look, slot])
		_load_art(SEAT % [look, slot])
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
		_parts[slot].time = SWAP_TIME
	_parts[slot].to(id)
	if not animate or Settings.get_reduce_ui_motion():
		_parts[slot].finish()
	if id != &"" and not _art.has(id):
		_load_art(id)
	queue_redraw()


func _load_art(id: StringName) -> void:
	var path := PART_DIR % id
	_art[id] = load(path) if ResourceLoader.exists(path) else null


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
	return _lay(slot) * _vector(seam.get("part_at", {}).get(String(id), seam["at"]))


func side(slot: StringName) -> String:
	return _seams.get(String(slot), {}).get("side", "top")


func _open_time() -> float:
	return SLIDE + STAGGER * maxi(0, _seams.size() - 1)


func _process(delta: float) -> void:
	var goal := _open_to * _open_time()
	var moving := not is_equal_approx(_open, goal)
	_open = move_toward(_open, goal, delta)
	for slot in _parts:
		var beat := _parts[slot].tick(delta)
		if beat == PartSwap.Beat.SEATED:
			_kick = -RigLibrary.vec2(PartSwap.move_of(slot, _parts[slot].shown())["from"]) * KICK
		moving = beat != PartSwap.Beat.NONE or _parts[slot].is_moving() or moving
	if _kick != Vector2.ZERO:
		_kick = Vector2.ZERO if _kick.length() < 0.2 else _kick * exp(-KICK_SETTLE * delta)
		moving = true
	if moving:
		queue_redraw()


func _offset(slot: StringName) -> Vector2:
	var seam: Dictionary = _seams.get(String(slot), {})
	if seam.is_empty():
		return Vector2.ZERO
	var order := _seams.keys().find(String(slot))
	return _vector(seam["slide"]) * maxf(ease(clampf((_open - order * STAGGER) / SLIDE, 0.0, 1.0), 0.3), _pried if slot == &"blade" else 0.0)


## 這一塊現在擺在哪裡、歪多少（繞著自己的中心）。
func _lay(slot: StringName) -> Transform2D:
	var turn := 0.0
	if laid and slot != BODY:
		turn = deg_to_rad(TURNS[_seams.keys().find(String(slot)) % TURNS.size()]) * _open / _open_time()
	var middle := piece(slot).get_center()
	return Transform2D(turn, middle + _offset(slot)) * Transform2D(0.0, -middle)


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
	if laid:
		var unit := _unit()
		for tap in MatShadow.taps():
			_ink = MatShadow.ink(tap)
			for slot in _cells:
				draw_set_transform_matrix(_place(slot).translated(Vector2(tap.x, tap.y) * unit))
				_draw_piece(slot, _parts[slot].shown() if _parts.has(slot) else &"", Vector2.ZERO, _seen(slot))
		_ink = Color.TRANSPARENT
		draw_set_transform(Vector2.ZERO)
	draw_set_transform(_kick)
	_draw_cells(BODY, Vector2.ZERO, 1.0)
	for slot in _cells:
		var stub: Texture2D = _art.get(StringName(SEAT % [_look, slot]))
		if stub != null and _apart(slot) > 0.0:
			var seat := _vector(_seams[String(slot)]["seat"])
			draw_texture(stub, seat, _tint(1.0))
	for slot in _order():
		draw_set_transform_matrix(_place(slot).translated(_kick))
		_draw_piece(slot, _parts[slot].shown() if _parts.has(slot) else &"", Vector2.ZERO, _seen(slot))
	draw_set_transform(Vector2.ZERO)


## 由後往前：管子穿過槍口的夾環，槍口最後畫。
func _order() -> Array[StringName]:
	var order := slots()
	if order.has(&"muzzle"):
		order.erase(&"muzzle")
		order.append(&"muzzle")
	return order


## 這一塊離開槍身幾成（切面和接頭這時候才看得到）。
func _apart(slot: StringName) -> float:
	var swap: PartSwap = _parts.get(slot)
	return maxf(minf(1.0, _open / _open_time() * 2.0), minf(1.0, swap.away() * 8.0) if swap != null and swap.is_moving() else 0.0)


## 這一塊這一格畫在哪裡：正在拆裝時沿著自己的軸線離開。影子用同一個位置，零件走了影子就跟著走。
func _place(slot: StringName) -> Transform2D:
	var swap: PartSwap = _parts.get(slot)
	if swap == null or not swap.is_moving():
		return _lay(slot)
	var whole := piece(slot)
	var away := swap.offset(whole.size).limit_length(FAR) * lerpf(1.0, OPEN_REACH, _open / _open_time())
	return _lay(slot).translated(away)


func _seen(slot: StringName) -> float:
	return _parts[slot].alpha() if _parts.has(slot) and _parts[slot].is_moving() else 1.0


## 一個位置在圖上佔多大；零件的圖有的留白很多，離開多遠都照原本那一塊算。
func piece(slot: StringName) -> Rect2:
	var whole := Rect2()
	for cell: Rect2 in _cells.get(slot, []):
		whole = cell if not whole.has_area() else whole.merge(cell)
	return whole if whole.has_area() else Rect2(Vector2.ZERO, size())


func _draw_piece(slot: StringName, id: StringName, at: Vector2, alpha: float) -> void:
	var art: Texture2D = _art.get(id if id != &"" else StringName(OWN % [_look, slot]))
	if art != null:
		draw_texture(art, _corners[slot] + at, _tint(alpha))  # 自己的圖有自己的輪廓，切面線的高度是照原本那一塊算的，不能畫上去
	else:
		_draw_cells(slot, at, alpha)


func _draw_cells(slot: StringName, at: Vector2, alpha: float) -> void:
	var apart := _apart(slot)
	if apart > 0.0:
		for cut: Array in _cuts:
			if cut[8] and cut[6] == String(slot) and _art.get(StringName(SEAT % [_look, slot])) == null and _art.get(StringName(SEAT % [_look, cut[7]])) == null:
				_draw_tongue(cut, at, _tint(alpha * apart))
	for cell: Rect2 in _cells[slot]:
		draw_texture_rect_region(_texture, Rect2(cell.position + at, cell.size), cell, _tint(alpha))
	_draw_edges(slot, at, alpha)
	var notch: Array = _seams.get(String(slot), {}).get("notch", [])
	if notch.size() == 5 and _ink.a == 0.0:
		_draw_notches(notch, at, alpha)


## 這一塊的切面；槍身的切面跟著從那裡離開的零件一起出現。
func _draw_edges(slot: StringName, at: Vector2, alpha: float) -> void:
	if _ink.a > 0.0:
		return
	for cut: Array in _cuts:
		var mine: bool = cut[6] == String(slot)
		if not mine and cut[7] != String(slot):
			continue
		var apart := maxf(_apart(StringName(cut[6])), _apart(StringName(cut[7])))
		if apart > 0.0:
			_draw_edge(cut, 1.0 if mine else -1.0, at, _tint(alpha * apart))


## 切面收一道暗邊、裡面一線磨亮的金屬，才不像被剪斷。out 是從這一塊往外的方向（1 或 -1 乘上資料裡的方向）。
func _draw_edge(cut: Array, out: float, at: Vector2, tint: Color) -> void:
	var a := Vector2(cut[0], cut[1]) + at
	var b := Vector2(cut[2], cut[3]) + at
	var inward := Vector2(cut[4], cut[5]) * -out
	var dark := maxf(5.0, 1.5 * _unit())
	draw_line(a + inward * dark * 0.5, b + inward * dark * 0.5, Color(0.035, 0.035, 0.04) * tint, dark, true)
	var along := (b - a).normalized() * 7.0
	inward *= dark + _unit() * 0.5
	draw_line(a + along + inward, b - along + inward, Color(0.5, 0.47, 0.42, 0.4) * tint, maxf(2.0, _unit()), true)


## 插進另一塊的那一截：這塊零件自己的材質往外翻過去，壓暗、縮一圈、削角；長的切面做成矮軌加前後兩個卡榫。
func _draw_tongue(cut: Array, at: Vector2, tint: Color) -> void:
	var a := Vector2(cut[0], cut[1])
	var b := Vector2(cut[2], cut[3])
	var out := Vector2(cut[4], cut[5])
	var along := (b - a).normalized()
	var long := a.distance_to(b)
	if long < TONGUE_MIN:
		return
	var inset := minf(long * 0.16, 26.0)
	if long < TONGUE_RAIL:
		_draw_lug(a + along * inset, b - along * inset, out, clampf(long * 0.3, 14.0, 34.0), at, tint)
		return
	for from: float in [0.13, 0.76]:
		var start := a + along * long * from
		_draw_lug(start, start + along * minf(long * 0.11, 58.0), out, 40.0, at, tint)
	_draw_lug(a + along * inset * 0.5, b - along * inset * 0.5, out, 15.0, at, tint)


func _draw_lug(a: Vector2, b: Vector2, out: Vector2, deep: float, at: Vector2, tint: Color) -> void:
	var along := (b - a).normalized()
	var bevel := minf(deep * 0.45, 9.0)
	var shape := PackedVector2Array([a, a + out * (deep - bevel), a + along * bevel + out * deep, b - along * bevel + out * deep, b + out * (deep - bevel), b])
	if _ink.a > 0.0:
		draw_colored_polygon(Transform2D(0.0, at) * shape, tint)
		return
	var uvs := PackedVector2Array()
	for point in shape:
		uvs.append((point - out * (2.0 * (point - a).dot(out) + 7.0)) / size())
	var placed := Transform2D(0.0, at) * shape
	draw_colored_polygon(placed, Color(0.07, 0.07, 0.075) * tint)
	draw_colored_polygon(placed, Color(0.62, 0.62, 0.64) * tint, uvs, _texture)
	draw_line(placed[2] - out * 4.5, placed[3] - out * 4.5, Color(0.55, 0.52, 0.47, 0.45) * tint, maxf(2.0, _unit()), true)
	draw_polyline(placed, Color(0.03, 0.03, 0.035) * tint, maxf(4.0, 1.3 * _unit()), true)
	if deep >= 26.0 and a.distance_to(b) > 34.0:   # 插銷孔
		var hole := (placed[0] + placed[5]) * 0.5 + out * deep * 0.55
		draw_circle(hole, 6.0, Color(0.02, 0.02, 0.02) * tint, true, -1.0, true)


## 畫面上一個像素是大圖的幾個像素：縮小時線才不會斷成一截一截。
func _unit() -> float:
	return 1.0 / maxf(0.001, get_global_transform().get_scale().x)


static func _all_cuts() -> Dictionary:
	if _cuts_of.is_empty():
		_cuts_of = RigLibrary.load_json(CUTS)
	return _cuts_of


## 畫影子時整塊是影子的顏色；攤在檯燈下偏暖。
func _tint(alpha: float) -> Color:
	if _ink.a > 0.0:
		return Color(_ink, _ink.a * alpha)
	return Color(1.0, 1.0, 1.0, alpha) * (LAMP if laid else Color.WHITE)


## 刻痕：[第一道 x, 上緣 y, 高, 寬, 間隔]；一道暗槽，右邊留一點反光，微微斜。
func _draw_notches(notch: Array, at: Vector2, alpha: float) -> void:
	for i in _notches:
		var top := at + Vector2(notch[0] + i * notch[4], notch[1])
		var down := Vector2(-notch[3] * 0.8, notch[2])
		var wide := Vector2(notch[3], 0.0)
		draw_colored_polygon(PackedVector2Array([top, top + wide, top + wide * 0.85 + down, top + wide * 0.15 + down]), Color(0.02, 0.02, 0.025, 0.92 * alpha))
		draw_colored_polygon(PackedVector2Array([top + wide, top + wide * 1.5, top + wide * 1.2 + down, top + wide * 0.85 + down]), Color(0.62, 0.6, 0.62, 0.75 * alpha))


static func _vector(raw: Array) -> Vector2:
	return Vector2(raw[0], raw[1])
