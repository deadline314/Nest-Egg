class_name FilmFlood
extends Node2D
## 進場短片裡的一次潰水（NE-638 裝卸場）：對開的大鐵門先滲水、被撞響兩下，門閂斷了往兩邊滑開，水帶著紙箱衝出來，往右漫過整條貨道再退掉。
## 整段照短片的秒數算，跳到哪一秒都是同一個樣子。演完留下散在地上的紙箱和淺淺一層水，之後每次進這一區都在（AreaFilm.leave_traces）。
## 資料：{door 門中間是第幾格, at 第幾秒衝開, close 第幾秒開始關上, ground 地面在第幾列}

const WATER := preload("res://game/level/film_flood_water.gd")
const CARTONS := "res://art/environment/scene_props/film/flood_cartons.png"
const CARTON_KINDS := 6
const CARTON := Vector2(28.0, 22.0)  ## 一格在世界裡多大
const FACADES := "res://art/environment/facades/"
const CLOSED: Array[String] = ["street_dock_g0.png", "street_dock_g1.png"]
const OPENED: Array[String] = ["street_dock_g5.png", "street_dock_g6.png"]
const TILE := 16.0
## 牆面圖是世界的幾倍大；每扇門在圖上佔的範圍（左、右各一張），門往外滑多遠。
const PIXELS := 4.0
const LEAVES: Array[Rect2] = [Rect2(56, 56, 200, 296), Rect2(0, 56, 200, 296)]
const HALF := 50.0
## 開著那張圖的門洞裡有一根柱子，擋在貨出來的路上：用旁邊的牆蓋掉。
const POST := Rect2(34, 74, 34, 272)
const BARE := Vector2(100, 74)
const SLIDE := 43.0
const BURST := 0.24
const SHUT := 1.5
## 衝開之前門被撞的時刻（離衝開幾秒）。
const KNOCKS: Array[float] = [-1.75, -0.8]

const STAY := 46     ## 退水以後留在畫面上的紙箱
const LEFT := 12     ## 其中往左漂的
const PASSING := 90  ## 一路沖到鏡頭外的
const SETTLE := 1.9
const FALL := 190.0
## 留在地上的紙箱被跑過去的人踢到：滑一小段、歪一下；離原地最多這麼遠。
const KICK := 0.55
const KICK_FROM := 60.0
const KICK_SLOWS := 5.0
const STRAY := 40.0
## 踩在留下的水裡：每一步濺幾顆水珠、落地濺幾顆；水面只算鏡頭附近這麼寬。
const STEP_DROPS := 3
const LAND_DROPS := 9
const AROUND := 60.0

var _spec: Dictionary
var _time := 0.0
var _resting := false
var _middle := 0.0
var _ground := 0.0
var _art: Texture2D
var _cartons: Array[Dictionary] = []
var _water: WATER
var _doors: Node2D
var _panels: Array[Texture2D] = []
var _corner := Vector2.ZERO
var _splashed := -1.0
var _plate: WallPlate
var _whole := Vector2.ZERO
var _wading := false
var _falling := 0.0


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "flood 要是物件"
	for key: String in ["door", "at", "close", "ground"]:
		if not raw.get(key) is float:
			return "flood 要有 %s（數字）" % key
	return "" if raw["at"] < raw["close"] else "flood 的 close 要在 at 之後"


static func create(spec: Dictionary) -> FilmFlood:
	var flood := FilmFlood.new()
	flood.name = "FilmFlood"
	flood._spec = spec
	flood._middle = float(spec["door"]) * TILE
	flood._ground = float(spec["ground"]) * TILE
	flood.z_index = WorldLayers.ENTITY_BEHIND - 1
	flood.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	flood._art = LitTextures.load_texture(CARTONS)
	flood._scatter()
	return flood


func _fill() -> void:
	_water = WATER.new()
	_water.middle = _middle
	_water.half = HALF
	_water.line_y = _ground
	_water.floor_y = _ground + 2.0
	_water.surface = 10.0
	_water.daylight = 0.5
	_water.view = Vector2(_middle - HALF - _water.FAR_LEFT - 24.0, _middle + HALF + _water.FAR_RIGHT + 24.0)
	add_child(_water)
	var behind := _layer(WorldLayers.TERRAIN + 1)
	_water.setup(behind, _layer(WorldLayers.ABOVE_CHARACTERS))
	_water.set_plain(LightQuality.tier() == LightQuality.Tier.LOW)
	_water.body_x = -9999.0


## 開演：接上牆面的門與水。
func open(walls: BackWall) -> void:
	_fill()
	if walls == null:
		return
	_plate = walls.plate
	var column := int((float(_spec["door"]) - 1.0) / BackWall.PANEL_TILES)
	var modules: Array = walls.geometry.modules[column] if column < walls.geometry.modules.size() else []
	if modules.is_empty() or str(modules[0]["path"]).get_file() != CLOSED[0]:
		push_error("[AreaFilm] 第 %s 格的牆面不是大滑門，短片裡門不會開" % _spec["door"])
		return
	_corner = (modules[0]["rect"] as Rect2).position
	for picture in CLOSED + OPENED:
		_panels.append(walls.lit_texture(FACADES + picture, Vector2i(16, 16)))
	_doors = Node2D.new()
	_doors.draw.connect(_draw_doors)
	walls.add_child(_doors)
	var glow := walls.get_node_or_null(^"FacadeGlow")
	if glow != null:
		walls.move_child(_doors, glow.get_index())


func _layer(z: int) -> Node2D:
	var layer := Node2D.new()
	layer.z_as_relative = false
	layer.z_index = z
	add_child(layer)
	return layer


func show_at(time: float, delta: float) -> void:
	_time = time
	var since := time - float(_spec["at"])
	_water.since = since
	if since > KNOCKS[0] and since < 1.4 and since - _splashed > 0.05 or _splashed > since:
		_splashed = since
		if since < 0.0:   # 水從門縫擠出來
			_water.splash(Vector2(_middle + randf_range(-3.0, 3.0), _ground - randf_range(4.0, 30.0)), randf_range(-50.0, 50.0), 1)
		else:
			_water.splash(Vector2(_middle + randf_range(-HALF, HALF), _ground - _water.depth_at(_middle)), randf_range(-140.0, 200.0), 3)
	_water.advance(delta, get_viewport_transform().get_scale().y / get_viewport_rect().size.y)
	queue_redraw()
	if _doors != null:
		_doors.queue_redraw()


## 水退到只剩淺淺一層、門關好，紙箱停在最後的地方。
func rest() -> void:
	_resting = true
	if _water == null:
		_fill()
	_water.since = INF
	_whole = _water.view
	if not EventBus.footfall.is_connected(_stepped):
		EventBus.footfall.connect(_stepped)
	if is_instance_valid(_doors):
		_doors.queue_free()
	_cartons = _cartons.filter(func(carton: Dictionary) -> bool: return carton["stays"])
	queue_redraw()


func _physics_process(delta: float) -> void:
	var level := get_parent() as Level
	if not _resting or level == null or not is_instance_valid(level.player):
		return
	var player := level.player
	_wade(player)
	var kicks := player.is_on_floor() and absf(player.velocity.x) > KICK_FROM and absf(player.global_position.y - _ground) < CARTON.y
	var moved := false
	for carton in _cartons:
		if kicks and absf(float(carton["to"]) - player.global_position.x) < 7.0 and carton["slide"] == 0.0 and absf(float(carton["to"]) - float(carton["home"])) < STRAY:
			carton["slide"] = player.velocity.x * KICK * float(carton["lane"])
			Sfx.play(&"prop_box_hit", -12.0, 0.12)
		if carton["slide"] != 0.0:
			moved = true
			carton["to"] += float(carton["slide"]) * delta
			carton["slide"] *= exp(-KICK_SLOWS * delta)
			if absf(carton["slide"]) < 2.0:
				carton["slide"] = 0.0
	if moved:
		queue_redraw()


## 留在地上的水：只算鏡頭看得到的那一段，整灘在鏡頭外就停著。
func _process(delta: float) -> void:
	if not _resting or _water == null:
		return
	var seen := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	var from := maxf(_whole.x, snappedf(seen.position.x - AROUND, WATER.STEP))
	var to := minf(_whole.y, snappedf(seen.end.x + AROUND, WATER.STEP))
	var shows := to - from > WATER.STEP and seen.end.y > _ground - AROUND and seen.position.y < _ground + AROUND
	for layer: Node2D in [_water._back, _water._front]:
		layer.visible = shows
	if shows:
		_water.view = Vector2(from, to)
		_water.advance(delta, get_viewport().get_canvas_transform().get_scale().y / get_viewport_rect().size.y)


## 她踩在水裡：腳步變成水聲，跳下來濺得比較大。只有聲音和水花，不影響跑跳。
func _wade(player: Player) -> void:
	var depth := _water.depth_at(player.global_position.x) if absf(player.global_position.y - _ground) < 4.0 else 0.0
	var wading := depth > 1.0
	if wading and not _wading and _falling > 120.0:
		_water.splash(Vector2(player.global_position.x, _ground - depth), player.velocity.x * 0.4, LAND_DROPS)
		Sfx.play(&"land_wet", -6.0)
	if wading != _wading:
		_wading = wading
		player.surface_override = &"wet" if wading else &""
	_falling = player.velocity.y
	_water.body_x = player.global_position.x if wading else -9999.0


func _stepped(at: Vector2, loudness: float) -> void:
	if _wading:
		_water.splash(Vector2(at.x, _ground - _water.depth_at(at.x)), randf_range(-70.0, 70.0) * loudness, STEP_DROPS)


func resting_places() -> Array:
	return _cartons.filter(func(carton: Dictionary) -> bool: return carton["stays"]).map(func(carton: Dictionary) -> float: return carton["to"])


## 每次都一樣的亂數：讀檔、再訪時紙箱在同一個地方。
func _scatter() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 638
	for i in STAY + PASSING:
		var stays := i < STAY
		var side := -1.0 if i < LEFT or not stays and i % 9 == 0 else 1.0
		var share := dice.randf_range(0.02, 0.8) if side < 0.0 else dice.randf_range(0.0, 0.42) if stays else dice.randf_range(0.62, 0.95)
		var far: float = WATER.FAR_LEFT if side < 0.0 else WATER.FAR_RIGHT
		_cartons.append({
			"stays": stays, "kind": dice.randi_range(0, CARTON_KINDS - 1), "flip": dice.randf() < 0.5, "lane": dice.randf(),
			"from": _middle + dice.randf_range(-0.8, 0.8) * HALF, "to": _middle + side * (HALF * dice.randf_range(0.3, 1.0) + far * share),
			"slide": 0.0, "high": dice.randf_range(0.0, 46.0), "late": dice.randf_range(0.02, 1.5) * (1.0 if stays else 0.75), "size": dice.randf_range(0.62, 0.92),
			"lean": dice.randf_range(-0.05, 0.05), "spin": dice.randf_range(-2.6, 2.6), "phase": dice.randf() * TAU})
	for carton in _cartons:
		carton["home"] = carton["to"]
	_cartons.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["lane"] < b["lane"])


func _draw() -> void:
	if _art == null:
		return
	for carton in _cartons:
		var moved := INF if _resting else _time - float(_spec["at"]) - float(carton["late"])
		if moved >= 0.0:
			_draw_carton(self, carton, moved)


func _draw_carton(on: Node2D, carton: Dictionary, moved: float) -> void:
	var size: Vector2 = CARTON * float(carton["size"])
	var there := 1.0 - exp(-moved / SETTLE)
	var x := lerpf(carton["from"], carton["to"], there)
	var floor_at: float = _ground + float(carton["lane"]) * 1.5
	var bottom := floor_at
	var angle: float = carton["lean"]
	var depth := 0.0
	if _resting:
		angle += clampf(float(carton["slide"]) * 0.0025, -0.2, 0.2)
	else:
		depth = _water.depth_at(x)
		var afloat := clampf((depth - WATER.LEFT) / 9.0, 0.0, 1.0)
		# 從門裡堆著的高度掉下來，碰到水面就浮著；不會比門還高。
		bottom = minf(minf(floor_at, _ground - depth + size.y * 0.4), _ground - float(carton["high"]) + FALL * moved * moved)
		angle += float(carton["spin"]) * exp(-moved / 0.8) + sin(_time * 2.6 + float(carton["phase"])) * 0.16 * afloat
	var reach := absf(cos(angle)) * size.y + absf(sin(angle)) * size.x
	var tone := lerpf(0.5, 0.74, carton["lane"])
	if depth <= WATER.LEFT + 0.1 and moved > 1.0:
		on.draw_texture_rect(LightKit.soft_texture(), Rect2(x - size.x * 0.62, floor_at - 2.5, size.x * 1.24, 5.0), false, Color(0.0, 0.0, 0.0, 0.5))
	on.draw_set_transform(Vector2(x, bottom - reach * 0.5), angle, Vector2(-1.0 if carton["flip"] else 1.0, 1.0))
	on.draw_texture_rect_region(_art, Rect2(-size * 0.5, size), Rect2(float(carton["kind"]) * _art.get_width() / CARTON_KINDS, 0.0, float(_art.get_width()) / CARTON_KINDS, _art.get_height()), Color(tone, tone * 0.98, tone * 1.04))
	on.draw_set_transform(Vector2.ZERO)


## 門開了多少（0～1）。關上是被配重拉回去：越來越快，撞上之後彈開一點點。
func opened() -> float:
	var since := _time - float(_spec["at"])
	if since <= 0.0:
		return 0.0
	var back := (_time - float(_spec["close"])) / SHUT
	if back >= 1.0:
		return 0.05 * exp(-(back - 1.0) * 6.0) * absf(sin((back - 1.0) * 9.0))
	var burst := clampf(since / BURST, 0.0, 1.0)
	return (1.0 - pow(1.0 - burst, 3.0) + 0.04 * sin(minf(since * 9.0, PI)) * float(burst >= 1.0)) * (1.0 - pow(clampf(back, 0.0, 1.0), 2.0))


## 被水撞的那一下，兩扇門往外凸一點。
func _knocked() -> float:
	var push := 0.0
	for at in KNOCKS:
		var since := _time - float(_spec["at"]) - at
		if since > 0.0:
			push += exp(-since * 9.0) * absf(sin(since * 38.0)) * 2.2
	return push


func _draw_doors() -> void:
	var apart := opened() * SLIDE
	var gap := maxf(apart, _knocked() if apart <= 0.0 else 0.0)
	if gap < 0.1:
		return
	for i in 2:
		var home := Rect2(_corner + Vector2(i * PIXELS * TILE, 0.0) + LEAVES[i].position / PIXELS, LEAVES[i].size / PIXELS)
		var inner := LEAVES[i]
		inner.size.x = gap * PIXELS
		if i == 0:
			inner.position.x = LEAVES[i].end.x - inner.size.x
		_doors.draw_texture_rect_region(_panels[2 + i], Rect2(home.position + (inner.position - LEAVES[i].position) / PIXELS, inner.size / PIXELS), inner)
		var post := POST.intersection(inner)
		if i == 1 and post.has_area():
			_doors.draw_texture_rect_region(_panels[3], Rect2(home.position + (post.position - LEAVES[1].position) / PIXELS, post.size / PIXELS), Rect2(BARE + post.position - POST.position, post.size))
	if not _resting and apart > 0.0:
		for carton in _cartons:   # 還堆在門裡、沒被沖出來的
			if _time - float(_spec["at"]) < float(carton["late"]) and absf(float(carton["from"]) - _middle) < apart - CARTON.x * 0.4:
				_draw_stacked(carton)
	for i in 2:
		var leaf := Rect2(_corner + Vector2(i * PIXELS * TILE, 0.0) + LEAVES[i].position / PIXELS, LEAVES[i].size / PIXELS)
		var slid := Vector2(gap * (-1.0 if i == 0 else 1.0), 0.0)
		if _plate == null or not _plate.draw_part(_doors, leaf, slid):   # 地圖那面牆整張重畫過：門板就是牆上那一扇，不換圖
			_doors.draw_texture_rect_region(_panels[i], Rect2(leaf.position + slid, leaf.size), LEAVES[i])


func _draw_stacked(carton: Dictionary) -> void:
	var size: Vector2 = CARTON * float(carton["size"])
	_doors.draw_texture_rect_region(_art, Rect2(Vector2(float(carton["from"]) - size.x * 0.5, _ground - float(carton["high"]) - size.y), size),
			Rect2(float(carton["kind"]) * _art.get_width() / CARTON_KINDS, 0.0, float(_art.get_width()) / CARTON_KINDS, _art.get_height()), Color(0.36, 0.36, 0.42))
