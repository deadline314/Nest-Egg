class_name YongAftermath
extends Node2D
## 帳本毀了之後的帳房（NE-607）：書櫃倒下、窗口的燈接觸不良、中間那盞吊燈跟著閃，帳頁散一地留到打完。
## 只是看得到的變化：不擋路、不傷人。資料在 data/bosses/yong.json 的 hooks.shelf、hooks.flicker_prop。

const SHEETS := 84
## 每三張有一張落在上面的平台（底下有平台的話）；從多高往下找。
const PLATFORM_EVERY := 3
const PLATFORM_LOOK := 130.0
const BOOKS := 9
const FALL_TIME := 2.4
const TIP_TIME := 0.62
const REBOUND := 0.26
const LAMP_REACH := 260.0
const SHELF_ART := "res://art/props/yong/shelf_fallen.png"
const SHELF_SIZE := Vector2(69.0, 50.0)
## 倒下的書櫃，圖的最下面 3 像素是滑出來的書；櫃子本身要貼著地。
const SHELF_SINK := 3.0
## 櫃子裡面畫得深，提亮一點才看得出裡面的帳冊。
const SHELF_TINT := Color(1.5, 1.45, 1.45)
const PAGES_ART := "res://art/props/yong/loose_pages.png"
## 四種紙排成兩列兩欄，每格多大（貼圖像素）。
const PAGE_CELL := Vector2(104.0, 68.0)
const BOOKS_ART := "res://art/props/yong/loose_books.png"
## 四種書各在貼圖的哪幾列。
const BOOK_ROWS: Array[Vector2] = [Vector2(0, 24), Vector2(35, 62), Vector2(79, 100), Vector2(110, 136)]

var done := false

var _shelf: PropNode
var _cage: PropNode
var _fallen: Texture2D
var _pages: Texture2D
var _books: Texture2D
var _pivot := Vector2.ZERO
var _floor_y := 0.0
var _time := 0.0
var _tipped := false
var _landed := false
## 每張紙：x 落點、y 落在多高（世界座標）、z 朝向（弧度）、w 何時開始落。
var _sheets: PackedVector4Array = []
var _flick := PackedFloat32Array()


func setup(floor_y: float, left: float, right: float, shelf: PropNode, cage: PropNode) -> void:
	top_level = true
	show_behind_parent = true
	_floor_y = floor_y
	_shelf = shelf
	_cage = cage
	set_physics_process(false)
	_fallen = LitTextures.load_texture(SHELF_ART, Vector2i(SHELF_SIZE) * 8)
	_pages = LitTextures.load_texture(PAGES_ART, Vector2i(PAGE_CELL) * 2)
	_books = LitTextures.load_texture(BOOKS_ART, Vector2i(80, 136))
	var rng := RandomNumberGenerator.new()
	rng.seed = 607
	for i in SHEETS:
		_sheets.append(Vector4(lerpf(left, right, clampf((i + rng.randf_range(-3.0, 3.0)) / SHEETS, 0.0, 1.0)), floor_y + rng.randf_range(-0.6, 2.2), rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, 0.9)))
	if _shelf != null:
		_pivot = _shelf.to_global(_shelf.data.size)


## 弄亂。shown＝false 是重試時從後面接著打：一進來就是亂的。
func wreck(shown := true) -> void:
	if done:
		return
	done = true
	_time = 0.0 if shown else FALL_TIME * 2.0
	_flick = LampFlicker.pattern(&"loose", 0)
	_spoil_lamp()
	if shown:
		Sfx.play(&"yong_papers_fly", 0.0, 0.03, 1)
	set_physics_process(true)
	_tick_shelf(shown)
	queue_redraw()


## 離書櫃最近的吊燈壞掉。
func _spoil_lamp() -> void:
	var lamp := Lamp.nearest(_pivot, LAMP_REACH)
	if lamp != null:
		lamp.use_flicker(&"loose", 607)


func _physics_process(delta: float) -> void:
	if not _landed:
		_find_platforms()
	var falling := _time < FALL_TIME or not _landed
	_landed = true
	_time += delta
	if falling:
		_tick_shelf(true)
		queue_redraw()
	if is_instance_valid(_cage) and _cage.supply > 0.0:
		_cage.supply = maxf(0.05, LampFlicker.calm_level(&"loose", _time, 0.0) if LampFlicker.reduced() else LampFlicker.level_at(_flick, _time, 0))


## 關卡剛建好時射線還打不到東西，所以等第一個物理影格再找平台。
func _find_platforms() -> void:
	var space := get_world_2d().direct_space_state
	for i in range(0, _sheets.size(), PLATFORM_EVERY):
		var sheet := _sheets[i]
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(sheet.x, _floor_y - PLATFORM_LOOK), Vector2(sheet.x, _floor_y - 16.0), Layers.PLATFORM))
		if not hit.is_empty():
			sheet.y = (hit["position"] as Vector2).y + 0.4
			_sheets[i] = sheet


## 以右下角為軸往右倒；落地換成摔散的書櫃，彈一下。
func _tick_shelf(shown: bool) -> void:
	if not is_instance_valid(_shelf):
		return
	var angle := PI * 0.5 * pow(minf(1.0, _time / TIP_TIME), 2.4)
	if _time >= TIP_TIME and not _tipped:
		_tipped = true
		_shelf.hide()
		if shown:
			var side := _pivot + Vector2(_shelf.data.size.y * 0.6, 0.0)
			Fx.dust(side, 12, 90.0)
			Feel.shake_strength(5.0, 0.3, Vector2.DOWN, side)
			Sfx.play(&"yong_furniture_land", -4.0, 0.03, 1)
	_shelf.rotation = angle
	_shelf.global_position = _pivot - _shelf.data.size.rotated(angle)


func _draw() -> void:
	if not done:
		return
	if _tipped:
		var rebound := -0.07 * sin(clampf((_time - TIP_TIME) / REBOUND, 0.0, 1.0) * PI)
		draw_set_transform(_pivot, rebound)
		draw_texture_rect(_fallen, Rect2(Vector2(0.0, SHELF_SINK - SHELF_SIZE.y), SHELF_SIZE), false, SHELF_TINT)
	for i in _sheets.size():
		_draw_sheet(_sheets[i], i)
	if _tipped:
		for i in BOOKS:
			_draw_book(i)
	draw_set_transform(Vector2.ZERO)


func _draw_sheet(sheet: Vector4, i: int) -> void:
	var u := clampf((_time - sheet.w) / (FALL_TIME - 0.9), 0.0, 1.0)
	if u <= 0.0:
		return
	var sway := (1.0 - u) * sin(_time * 5.0 + i)
	var at := Vector2(sheet.x + sway * 14.0, sheet.y - (1.0 - u) * (96.0 + (i % 5) * 9.0))
	var flat := lerpf(1.0, 0.5 if i % 4 == 0 else 0.36, u * u)  # 落地後從側面看是扁的
	draw_set_transform(at, sheet.z * (0.12 + (1.0 - u) * 2.0) + sway * 0.4, Vector2(1.0, flat) * (0.9 + (i * 5 % 7) * 0.1))
	draw_texture_rect_region(_pages, Rect2(-5.0, -3.2, 10.0, 6.4), Rect2(PAGE_CELL * Vector2(i % 2, i / 2 % 2), PAGE_CELL - Vector2(23, 16)), Color.WHITE.darkened((i % 4) * 0.12))


## 從倒下的書櫃裡掉出來的帳冊。
func _draw_book(i: int) -> void:
	var slide := clampf((_time - TIP_TIME) / 0.3, 0.0, 1.0)
	var at := _pivot + Vector2(SHELF_SIZE.x + lerpf(-14.0, 2.0 + (i * 7) % 34, slide), 1.5 - (2.6 if i % 3 == 0 else 0.0) + (i % 2))
	draw_set_transform(at, (0.08 if i % 2 == 0 else -0.1) - (0.35 if i % 3 == 0 else 0.0))
	var rows := BOOK_ROWS[i % BOOK_ROWS.size()]
	var tall := (rows.y - rows.x) / 8.0
	draw_texture_rect_region(_books, Rect2(-5.0, -tall, 10.0, tall), Rect2(0.0, rows.x, 80.0, rows.y - rows.x))
