class_name YongLedger
extends Node2D
## 阿勇腰上的帳本（NE-607）：打中他的每一發夾進一張紙籤，夾幾張看得到；闔上時紙先一張張浮起來，再照數飛回去。
## 只管筆數與外觀；什麼時候記、什麼時候還由 yong_boss.gd 決定。帳本的圖還沒交，先用程式畫。

signal changed(entries: int)

const LEATHER_EDGE := Color(0.42, 0.26, 0.17)
const PAGES := Color(0.78, 0.72, 0.58)
const TAB := Color(0.62, 0.17, 0.13)
## 同一瞬間打中好幾顆（散彈）只算一筆（秒）。
const WRITE_REST := 0.05
## 浮起來的紙離腳底多高、兩排各隔多遠（像素）。
const RISE_HEIGHT := 58.0
const RISE_GAP := Vector2(17.0, 15.0)
const ROW := 5
## 在身體和腿（到 3）前面、在前面那隻手（8）後面：掛在腰上看得到整本，不會只露出紙邊。
const LAYER := 4
const ART := {"closed": "res://art/props/yong/ledger.png", "open": "res://art/props/yong/ledger_open.png", "torn": "res://art/props/yong/ledger_torn.png"}
const SLIP := preload("res://art/items/icons/doc_paid_slip_hd.png")
## 撕掉一半之後，紙飄到她身後多遠；那一邊沒有這麼寬就都留在他這邊（像素）。
const FAR := 118.0
const FAR_MIN := 72.0
## 飛出來之前三張先在他前面排好（NE-693）：排在頭的高度就蹲，排在腳邊就跳。離地多高（像素）。
## 後飛的排前面一點，飛起來三張差不多齊，一下就過去；離她至少 LINE_ROOM，她貼著他站也來得及動。
const WAVE := 3
const HIGH: Array[float] = [42.0, 38.0, 45.0]
const LOW: Array[float] = [9.0, 13.0, 6.0]
const LINE_FRONT := 20.0
const LINE_ROOM := 48.0
const LINE_GAP := 5.0
## 她站得比他高或低時，飛的路線最多斜多少（弧度）。
const LINE_TILT := 0.6

var cap := 10
var entries := 0
## 浮起來幾張；飛出去一張少一張。
var risen := 0
var gone := false
## 撕掉一半了：接下來還的紙會從她前後兩邊飛來。
var torn := false
var page: ProjectileSpec

var _boss: YongBoss
var _rest := 0.0
## 闔著、攤開、撕掉一半的帳本。
var _art: Dictionary[String, Texture2D] = {}
var _time := 0.0
## 飄過去多少（0～1）、飄到哪裡、哪一邊。
var _cross := 0.0
var _far := Vector2.ZERO
var _side := 1.0
## 浮起來的紙，順序和 page_at 一樣。
var _pages: Array[PaperSheets.Sheet] = []
## 排好要飛的那一波：第一張的編號（-1 是還沒排）、地面上的起點、往哪裡飛、是不是貼著地。
var _line := -1
var _line_at := Vector2.ZERO
var _low := false
var _line_front := LINE_FRONT
var heading := Vector2.RIGHT


func setup(boss: YongBoss, p_cap: int, p_page: ProjectileSpec) -> void:
	for key: String in ART:
		_art[key] = LitTextures.load_texture(ART[key], Vector2i(96, 112))
	_boss = boss
	cap = clampi(p_cap, 1, 20)
	page = p_page
	top_level = true


## 記一筆；滿了、剛記過、帳本不在了就不記。
func write() -> bool:
	if gone or _rest > 0.0 or entries >= cap:
		return false
	_rest = WRITE_REST
	_set_entries(entries + 1)
	Sfx.play(&"yong_ledger_write", 0.0, 0.1)
	return true


## 清掉一筆（結帳時翻一頁、還回去一張）。
func strike_off() -> void:
	_set_entries(maxi(0, entries - 1))


func clear() -> void:
	risen = 0
	_set_entries(0)


## 要還的那一張：先告訴子彈就是它，回傳它現在飄在哪裡。
func take_page() -> Vector2:
	risen -= 1
	strike_off()
	if _line >= 0:
		var from := page_at(risen)
		if not _pages.is_empty():
			PaperSheets.here().offered = _pages.pop_back()
		return from
	var sheet: PaperSheets.Sheet = _pages.pop_back() if not _pages.is_empty() else null
	if sheet == null:
		return page_at(risen)
	PaperSheets.here().offered = sheet
	return sheet.at


## 接下來那一波排成一排，從現在起方向就不改了。her 是她腳下的地面。
func line_up(her: Vector2, low: bool) -> void:
	_line = (risen - 1) / WAVE * WAVE
	_line_at = _boss.global_position if _stays(_line) else _far
	_low = low and not torn  # 兩邊都有紙的時候都從頭上過，不會一邊要蹲、另一邊要跳
	var side := 1.0 if her.x >= _line_at.x else -1.0
	var rise := her.y - _line_at.y
	var tilt := 0.0 if absf(rise) < 8.0 else clampf(atan2(rise, absf(her.x - _line_at.x)), -LINE_TILT, LINE_TILT)
	heading = Vector2(side * cos(tilt), sin(tilt))
	_line_front = LINE_FRONT
	keep_room(her.x)


## 她在紙排好以後才衝到他旁邊：還沒飛的紙往後讓，不從她身上飛出來；同一波只退不進，才不會散開。已經到另一邊就不用讓。
func keep_room(her_x: float) -> void:
	var gap := (her_x - _line_at.x) * signf(heading.x)
	if gap > 0.0:
		_line_front = minf(_line_front, gap - LINE_ROOM)


func is_lined_up() -> bool:
	return _line >= 0 and risen > _line


## 他出手的風：吹得到身邊還飄著的紙。
func fan(push: Vector2) -> void:
	var sheets := PaperSheets.here()
	if sheets != null:
		sheets.gust(_boss.hands_at(), 90.0, push)


## 飄著的紙被打掉：少還一張。
func _lose_page(sheet: PaperSheets.Sheet) -> void:
	_pages.erase(sheet)
	risen = maxi(0, risen - 1)
	strike_off()


## 浮起來幾張就從帳本裡抽幾張；停下來的收回帳本。
func _tend_pages() -> void:
	var sheets := PaperSheets.here()
	if sheets == null or page == null:
		return
	while _pages.size() < risen:
		var sheet := sheets.draw_out(book_at(), page_at(_pages.size()))
		sheet.on_broken = _lose_page
		_pages.append(sheet)
	while _pages.size() > risen:
		sheets.put_back(_pages.pop_back(), book_at())
	for i in _pages.size():
		_pages[i].goal = page_at(i)


func _scatter_pages(amount: int, speed: float) -> void:
	var sheets := PaperSheets.here()
	if sheets != null:
		sheets.burst(book_at(), amount, speed)


func _exit_tree() -> void:
	for sheet in _pages:
		sheet.on_broken = Callable()
	_pages.clear()


func _set_entries(value: int) -> void:
	if value == entries:
		return
	entries = value
	changed.emit(entries)


## 第一次結帳結到撐不住：撕掉半本，紙飛出來，剩下的他抓著繼續記。
func tear() -> void:
	torn = true
	_scatter_pages(6, 130.0)
	Sfx.play(&"yong_ledger_scatter", -3.0, 0.03, 1)


## 闔上之前（t 從 0 到 1）：一半的紙從她頭上飄到她身後停住，看得到才飛。
func cross_over(t: float, her: Vector2, left: float, right: float) -> void:
	if not torn:
		return
	if t < 0.1:
		_side = 1.0 if her.x >= _boss.global_position.x else -1.0
	var x := clampf(her.x + _side * FAR, left, right)
	_far = Vector2(x, _boss.global_position.y) if absf(x - her.x) >= FAR_MIN else _boss.global_position
	_cross = smoothstep(0.1, 0.5, t)


## 帳本散了：封皮掉下去，夾著的紙飛散。
func scatter() -> void:
	gone = true
	_scatter_pages(9, 150.0)
	Fx.shards(book_at(), LEATHER_EDGE, 3, 90.0, 0.9, 6.0)
	Sfx.play(&"yong_ledger_scatter", 0.0, 0.0, 1)
	clear()


func book_at() -> Vector2:
	if _boss.holds_book():
		return _boss.hands_at() + Vector2(_boss.facing, -5.0)  # 手托著書的下緣
	var hip := _boss.anchor_node(&"hip")
	return (hip.global_position if hip != null else _boss.global_position + Vector2(0, -_boss.data.body_size.y * 0.55)) + Vector2(_boss.facing * 5.0, 3.0)


## 浮在他身邊的第 i 張紙的位置（世界座標）：一排五張，從中間往兩邊排。
func page_at(i: int) -> Vector2:
	if _line >= 0 and i >= _line and i < _line + WAVE:
		var slot := _line + WAVE - 1 - i
		return _line_at + heading * (_line_front + slot * LINE_GAP) + Vector2.UP * (LOW if _low else HIGH)[slot]
	var here := _spot(i, _boss.global_position)
	if _stays(i):
		return here
	return here.lerp(_spot(i, _far), _cross) - Vector2(0.0, sin(_cross * PI) * 24.0)


## 這一張留在他身邊；不是的話飄到她身後。
func _stays(i: int) -> bool:
	return not torn or (i / WAVE) % 2 == 1


func _spot(i: int, center: Vector2) -> Vector2:
	var row := i / ROW
	var column := i % ROW
	var side := float((column + 1) / 2) * (1.0 if column % 2 == 1 else -1.0)
	return center + Vector2(side * RISE_GAP.x + (row % 2) * RISE_GAP.x * 0.5, -RISE_HEIGHT - row * RISE_GAP.y)


func _physics_process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	_time += delta
	visible = _boss != null and not _boss.is_dying()
	z_index = _layer()
	if risen <= 0:
		_line = -1
	_tend_pages()
	queue_redraw()


func _draw() -> void:
	if _boss == null:
		return
	if not gone:
		_draw_book()
	if _boss.fsm.is_in(&"reading"):  # 她遞給他的那張單子
		draw_set_transform(_boss.hands_at() + Vector2(0, -2), -0.2 * _boss.facing)
		draw_texture_rect(SLIP, Rect2(-7.0, -7.0, 14.0, 14.0), false)
		draw_set_transform(Vector2.ZERO)


func _draw_book() -> void:
	draw_set_transform(book_at(), 0.12 * _boss.facing, Vector2(_boss.facing, 1.0))
	if _boss.holds_book():
		draw_texture_rect(_art["open"], Rect2(-9.0, -7.0, 18.0, 14.0), false)
		var turn := fmod(_time * 5.0, 1.0) * PI  # 一頁一頁翻過去
		draw_colored_polygon(PackedVector2Array([Vector2(0, -1.0), Vector2(0, 5.0), Vector2(cos(turn) * 7.6, 3.4 - sin(turn) * 5.0), Vector2(cos(turn) * 6.4, -3.6 - sin(turn) * 6.0)]), PAGES)
	else:
		draw_texture_rect(_art["torn" if torn else "closed"], Rect2(-6.0, -7.0, 12.0, 14.0), false)
	for i in entries:
		var u := (float(i) + 0.5) / float(cap)
		var from := Vector2(lerpf(-5.0, 4.4, u), -2.0 if _boss.holds_book() else -4.6)
		var up := Vector2.UP.rotated(lerpf(-0.3, 0.3, u))
		var top := from + up * (2.6 + (i * 2 % 3) * 0.9)
		draw_line(from, top, PAGES.darkened(0.08 * (i % 3)), 0.8)
		draw_line(top, top + up * 1.3, TAB, 0.8)  # 紙籤頭是紅的
	draw_set_transform(Vector2.ZERO)


## top_level 的節點不跟著阿勇的圖層走，要自己加上他現在的那一層。
func _layer() -> int:
	return clampi((_boss.z_index if _boss != null else 0) + LAYER, RenderingServer.CANVAS_ITEM_Z_MIN, RenderingServer.CANVAS_ITEM_Z_MAX)
