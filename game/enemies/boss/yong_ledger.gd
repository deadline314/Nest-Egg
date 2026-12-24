class_name YongLedger
extends Node2D
## 阿勇腰上的帳本（NE-607）：打中他的每一發夾進一張紙籤，夾幾張看得到；闔上時紙先一張張浮起來，再照數飛回去。
## 只管筆數與外觀；什麼時候記、什麼時候還由 yong_boss.gd 決定。帳本的圖還沒交，先用程式畫。

signal changed(entries: int)

const ProjectileArt := preload("res://game/projectiles/projectile_art.gd")
const LEATHER := Color(0.23, 0.13, 0.1)
const LEATHER_EDGE := Color(0.42, 0.26, 0.17)
const PAGES := Color(0.78, 0.72, 0.58)
const TAB := Color(0.86, 0.3, 0.2)
## 同一瞬間打中好幾顆（散彈）只算一筆（秒）。
const WRITE_REST := 0.05
## 浮起來的紙離腳底多高、兩排各隔多遠（像素）。
const RISE_HEIGHT := 58.0
const RISE_GAP := Vector2(13.0, 12.0)
const ROW := 5

var cap := 10
var entries := 0
## 浮起來幾張；飛出去一張少一張。
var risen := 0
var gone := false
var page: ProjectileSpec

var _boss: YongBoss
var _rest := 0.0
var _time := 0.0


func setup(boss: YongBoss, p_cap: int, p_page: ProjectileSpec) -> void:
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


func _set_entries(value: int) -> void:
	if value == entries:
		return
	entries = value
	changed.emit(entries)


## 帳本散了：封皮掉下去，夾著的紙飛散。
func scatter() -> void:
	gone = true
	Fx.shards(book_at(), PAGES, 8, 150.0, 1.1, 5.0)
	Fx.shards(book_at(), LEATHER_EDGE, 3, 90.0, 0.9, 6.0)
	Sfx.play(&"yong_ledger_scatter", 0.0, 0.0, 1)
	clear()


func book_at() -> Vector2:
	if _boss.holds_book():
		return _boss.hands_at() + Vector2(-_boss.facing * 5.0, -1.0)  # 攤開的書比手寬，往身體這邊收
	var hip := _boss.anchor_node(&"hip")
	return (hip.global_position if hip != null else _boss.global_position + Vector2(0, -_boss.data.body_size.y * 0.55)) + Vector2(_boss.facing * 2.0, 2.0)


## 浮在他身邊的第 i 張紙的位置（世界座標）：一排五張，從中間往兩邊排。
func page_at(i: int) -> Vector2:
	var row := i / ROW
	var column := i % ROW
	var side := float((column + 1) / 2) * (1.0 if column % 2 == 1 else -1.0)
	return _boss.global_position + Vector2(side * RISE_GAP.x + (row % 2) * RISE_GAP.x * 0.5, -RISE_HEIGHT - row * RISE_GAP.y + sin(_time * 5.0 + i * 1.7) * 1.5)


func _physics_process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	_time += delta
	visible = _boss != null and not _boss.is_dying()
	queue_redraw()


func _draw() -> void:
	if _boss == null:
		return
	if not gone:
		_draw_book()
	if _boss.fsm.is_in(&"reading"):  # 她遞給他的那張單子
		draw_set_transform(_boss.hands_at() + Vector2(0, -2), -0.2 * _boss.facing)
		draw_colored_polygon(PackedVector2Array([Vector2(-4, -5), Vector2(4, -4.6), Vector2(4.4, 4.6), Vector2(-3.6, 5)]), PAGES)
		draw_line(Vector2(-1.5, 2.6), Vector2(2.6, 2.2), LEATHER, 0.9)
		draw_set_transform(Vector2.ZERO)
	if page == null:
		return
	for i in risen:
		draw_set_transform(page_at(i), sin(_time * 3.0 + i) * 0.35)
		ProjectileArt.paint(self, page, page.color, Combat.Team.ENEMY, 0.0)
	draw_set_transform(Vector2.ZERO)


func _draw_book() -> void:
	draw_set_transform(book_at(), 0.12 * _boss.facing, Vector2(_boss.facing, 1.0))
	if _boss.holds_book():
		draw_colored_polygon(PackedVector2Array([Vector2(-1, 4), Vector2(1, -4), Vector2(9, -7), Vector2(17, -5), Vector2(15, 3), Vector2(7, 2)]), LEATHER)
		draw_colored_polygon(PackedVector2Array([Vector2(1, 2.4), Vector2(2.4, -4), Vector2(9, -6), Vector2(15.4, -4.4), Vector2(14, 1.8), Vector2(7, 0.8)]), PAGES)
		draw_line(Vector2(9, -6), Vector2(7, 0.8), LEATHER_EDGE, 0.7)
		var turn := fmod(_time * 5.0, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(9, -6), Vector2(7, 0.8), Vector2(lerpf(14, 1, turn), 1.0 - 5.0 * sin(turn * PI)), Vector2(lerpf(15.4, 2.4, turn), -4.5 - 6.0 * sin(turn * PI))]), PAGES.lightened(0.15))
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-5, -6), Vector2(4.5, -6.6), Vector2(5.6, 5.4), Vector2(-4.6, 6.2)]), PAGES)
		draw_colored_polygon(PackedVector2Array([Vector2(-5.6, -5.4), Vector2(3.6, -6), Vector2(4.6, 6), Vector2(-5, 6.8)]), LEATHER)
		draw_polyline(PackedVector2Array([Vector2(-5.6, -5.4), Vector2(3.6, -6), Vector2(4.6, 6)]), LEATHER_EDGE, 0.8)
		draw_line(Vector2(-5.3, 0.6), Vector2(4.1, 0.0), LEATHER_EDGE, 1.2)
	for i in entries:
		var u := (float(i) + 0.5) / float(cap)
		var from := Vector2(lerpf(-5.0, 4.0, u), -5.6)
		var lean := lerpf(-0.6, 0.6, u)
		draw_line(from, from + Vector2(sin(lean), -cos(lean)) * (4.5 + (i % 3)), TAB, 1.1)
	draw_set_transform(Vector2.ZERO)
