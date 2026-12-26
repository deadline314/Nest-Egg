class_name StreetCrash
extends Node2D
## 港區街道當舖門口的一排小攤（NE-638）：進場短片裡被收帳的卡車撞穿，之後就是壞的。還沒演過時攤子好好的。
## 整段照短片的秒數算（show_at），跳到哪一秒都是同一個樣子；演完（rest）只剩散在地上的東西，掉在路邊的招牌偶爾漏電，跑過去會踢到小件的。
## 資料：{road 地面在第幾列, truck [[秒, 車頭在第幾格], …] 往左開, stalls [{art, col 中間, wide 寬幾像素, lamp [右, 離地] 攤上的燈, fallen [第幾格, 離地] 被撞掉以後燈泡滾到哪裡，還微微亮著}, …] 從先被撞到的排起,
##   parts {名稱: [x, y, 寬, 高]} 零件在圖上的哪裡, scale 圖上一點是世界的幾像素,
##   pieces [{part, stall 哪一攤, from [離攤子中間, 離地], to 落在第幾格, lean 躺著的角度, rest 躺著時中心離地（可不寫）, high 飛多高, turns 轉幾圈, late, air 飛幾秒, slide 落地後再滑幾格, roll 圓的東西滾幾秒, kick}, …],
##   sign 哪一件是招牌（pieces 第幾個）, wind [人站在第幾格, 幾張傳單], slips [[哪一攤, 落在第幾格, 離地, 飄幾秒], …] 攤子上的催收單}

const ART := "res://art/environment/scene_props/street_crash/"
const TILE := 16.0
const TRUCK_SIZE := Vector2(152.0, 74.0)
const WHEELS: Array[Vector2] = [Vector2(0.267, 0.871), Vector2(0.694, 0.871)]  ## 輪子中心在車子圖上的比例
const WHEEL := 9.5
const HEADLAMP := Vector2(17.8, 23.0)                ## 離車頭、離地
const BEAM := Vector2(120.0, 34.0)
const WARM := Color(1.0, 0.86, 0.62)
const SIGN := Color(1.0, 0.82, 0.56)
const LAMP_REACH := 70.0
const BOUNCE := 0.24                                  ## 落地後彈一下幾秒
const SLIDE := 0.75
const ZAP_EVERY := Vector2(4.0, 9.0)
const ZAP := 0.35
const HEAR := 260.0
const KICK := 0.5
const KICK_FROM := 60.0
const KICK_SLOWS := 5.0
const STRAY := 26.0
const GRAVITY := 300.0
const LOOKS_AFTER := 0.5                              ## 車開走以後她再看它幾秒
const BUFFET := Vector3(110.0, 40.0, 0.9)             ## 車頭離她這麼近開始縮、車頭離她這麼近縮到底、車尾過去後幾秒站直
const DRAFT := 300.0                                 ## 車子帶起來的風（像素／秒）
const LOOKS_DOWN := 5.4                               ## 看完腳邊的招牌，抬頭看整條街
const PAPER := Vector2(5.0, 3.6)
const FLYER := Color(0.74, 0.76, 0.74)
const SLIP := Color(0.62, 0.13, 0.12)

var _spec: Dictionary
var _level: Level
var _time := INF
var _filming := false
var _wrecked := false
var _road := 0.0
var _art: Texture2D
var _glow_art: Texture2D                             ## 同一張圖，不帶法線，畫發光用
var _stalls: Array[Dictionary] = []
var _pieces: Array[Dictionary] = []
var _papers: Array[Dictionary] = []
var _truck: Node2D
var _truck_art: Texture2D
var _glow: Node2D
var _beam: PointLight2D
var _sign_light: PointLight2D
var watched := Node2D.new()                          ## 短片裡凜看著哪裡：車開過來、開過去，再看滑到腳邊的招牌
var _next_zap := 3.0
var _zap := -1.0


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "crash 要是物件"
	if not raw.get("road") is float or not raw.get("scale") is float:
		return "crash 要有 road、scale（數字）"
	for key: String in ["truck", "stalls", "pieces"]:
		if not raw.get(key) is Array or raw[key].is_empty():
			return "crash 要有 %s" % key
	var last := -INF
	for row: Variant in raw["truck"]:
		if not row is Array or not AreaFilm._numbers(row, 2) or row[0] <= last:
			return "crash 的 truck 每一筆要是 [秒, 格]，秒數由小到大"
		last = row[0]
	for stall: Variant in raw["stalls"]:
		if not stall is Dictionary or not stall.get("col") is float or not stall.get("wide") is float or not ResourceLoader.exists(ART + str(stall.get("art")) + ".png"):
			return "crash 的 stalls 要有 art（存在的圖）、col、wide"
	for i: int in raw["pieces"].size():
		var piece: Variant = raw["pieces"][i]
		if not piece is Dictionary or not raw.get("parts", {}).get(piece.get("part")) is Array or not piece.get("from") is Array or not piece.get("to") is float \
				or not AreaFilm._index(piece.get("stall"), raw["stalls"]):
			return "crash 的 pieces 第 %d 筆要有 part（parts 裡有的）、stall、from、to" % i
	return "" if AreaFilm._index(raw.get("sign"), raw["pieces"]) else "crash 的 sign 要是 pieces 的第幾個"


static func install(level: Level, spec: Dictionary) -> StreetCrash:
	var there := level.get_node_or_null(^"StreetCrash") as StreetCrash
	if there != null:
		return there
	var crash := StreetCrash.new()
	crash.name = "StreetCrash"
	crash._spec = spec
	crash._level = level
	crash._wrecked = AreaFilm.seen(level.data.id)
	level.add_child(crash)
	return crash


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.ENTITY_BEHIND - 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_road = float(_spec["road"]) * TILE
	_art = LitTextures.load_texture(ART + "pieces.png")
	_glow_art = load(ART + "pieces.png")
	for row: Dictionary in _spec["stalls"]:
		var stall := row.duplicate()
		stall["x"] = float(row["col"]) * TILE
		stall["picture"] = LitTextures.load_texture(ART + str(row["art"]) + ".png")
		stall["hit"] = _reached(stall["x"] + float(row["wide"]) * 0.5)
		if row.has("lamp"):
			stall["light"] = LightKit.create_point_light(WARM, LAMP_REACH, 0.0, false, false)
			stall["light"].position = Vector2(stall["x"] + row["lamp"][0], _road - row["lamp"][1])
			add_child(stall["light"])
		_stalls.append(stall)
	for row: Dictionary in _spec["pieces"]:
		var piece := row.duplicate()
		var region: Array = _spec["parts"][row["part"]]
		piece["region"] = Rect2(region[0], region[1], region[2], region[3])
		piece["size"] = Vector2(region[2], region[3]) * float(_spec["scale"])
		piece["end"] = float(row["to"]) * TILE
		piece["home"] = piece["end"]
		piece["push"] = 0.0
		piece["lean"] = deg_to_rad(row.get("lean", 0.0))
		_pieces.append(piece)
	add_child(watched)
	_scatter_papers()
	_glow = _add_layer(_draw_glow, WorldLayers.ABOVE_CHARACTERS, LightKit.additive_emissive_material())
	_sign_light = LightKit.create_point_light(SIGN, LAMP_REACH, 0.0, false, false)
	add_child(_sign_light)
	_refresh()


func _add_layer(drawer: Callable, z: int, look: Material) -> Node2D:
	var layer := Node2D.new()
	layer.z_as_relative = false
	layer.z_index = z
	layer.material = look
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.draw.connect(drawer)
	add_child(layer)
	return layer


## 每次都一樣的亂數：讀檔、再訪時紙在同一個地方。
func _scatter_papers() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 638
	for row: Array in _spec.get("slips", []):
		var stall := _stalls[int(row[0])]
		_papers.append({"at": stall["hit"] + 0.05, "from": Vector2(stall["x"], -20.0), "far": float(stall["x"]) - float(row[1]) * TILE, "up": float(row[2]), "high": 26.0 + 14.0 * float(row[3]),
				"air": float(row[3]), "phase": dice.randf() * TAU, "lean": dice.randf_range(-0.3, 0.3), "color": SLIP})
	if not _spec.has("wind"):
		return
	var from := float(_spec["wind"][0]) * TILE
	for i in int(_spec["wind"][1]):
		_papers.append({"at": _reached(from + 10.0) + dice.randf_range(0.0, 0.25), "from": Vector2(from + dice.randf_range(-6.0, 6.0), -dice.randf_range(28.0, 36.0)),
				"far": dice.randf_range(30.0, 150.0), "high": dice.randf_range(12.0, 44.0), "air": dice.randf_range(2.2, 4.2), "phase": dice.randf() * TAU, "lean": dice.randf_range(-0.12, 0.12), "up": 0.6, "color": FLYER})


## 車頭開到 x 是第幾秒。
func _reached(x: float) -> float:
	var path: Array = _spec["truck"]
	for i in range(1, path.size()):
		if float(path[i][1]) * TILE <= x:
			return remap(x, float(path[i - 1][1]) * TILE, float(path[i][1]) * TILE, path[i - 1][0], path[i][0])
	return path[-1][0]


func truck_at(time: float) -> float:
	var path: Array = _spec["truck"]
	for i in range(1, path.size()):
		if time <= float(path[i][0]):
			return remap(maxf(time, path[i - 1][0]), path[i - 1][0], path[i][0], path[i - 1][1], path[i][1]) * TILE
	return float(path[-1][1]) * TILE


func show_at(time: float, _delta: float) -> void:
	if not _filming:
		_filming = true
		_wrecked = false
		_truck_art = LitTextures.load_texture(ART + "truck.png")
		_truck = _add_layer(_draw_truck, WorldLayers.FRONT_PROPS, null)
		_beam = LightKit.create_point_light(WARM, 150.0, 0.0, false, false)
		add_child(_beam)
	_time = time
	if is_instance_valid(_level.player):
		_level.player.buffeted = _buffet(_level.player.global_position.x)
	_refresh()


## 車子從她面前擦過去：車頭快到時往門板靠、縮一下，車身經過時頭髮和外套被風帶著走，車尾過去才站直。
func _buffet(x: float) -> Vector2:
	var nose := truck_at(_time)
	if not _driving() and nose > x:
		return Vector2.ZERO
	var past := _time - _reached(x - TRUCK_SIZE.x)
	var gone := smoothstep(0.0, BUFFET.z, past)
	return Vector2(-DRAFT * smoothstep(30.0, -40.0, nose - x) * (1.0 - gone), smoothstep(BUFFET.x, BUFFET.y, nose - x) * (1.0 - gone))


func rest() -> void:
	if _filming and is_instance_valid(_level.player):
		_level.player.buffeted = Vector2.ZERO
	_filming = false
	_wrecked = true
	_time = INF
	for node: Node in [_truck, _beam]:
		if is_instance_valid(node):
			node.queue_free()
	_refresh()


func _refresh() -> void:
	for stall in _stalls:
		if stall.has("light"):
			var there := _bulb(stall)
			stall["light"].position = Vector2(there.x, there.y)
			stall["light"].energy = there.z * 0.55
	if _filming and is_instance_valid(_beam):
		_beam.position = Vector2(truck_at(_time) - 46.0, _road - 26.0)
		_beam.energy = 1.0 if _driving() else 0.0
		_truck.queue_redraw()
		var fallen: Dictionary = _pieces[int(_spec["sign"])]
		var gone := _time > float(_spec["truck"][-1][0]) + LOOKS_AFTER
		watched.position = Vector2(_stalls[0]["x"], _road - 30.0) if _time > float(_spec["truck"][-1][0]) + LOOKS_DOWN else _place(fallen)[0] if gone else Vector2(truck_at(_time) + TRUCK_SIZE.x * 0.4, _road - 30.0)
	_sign_light.position = _place(_pieces[int(_spec["sign"])])[0]
	_sign_light.energy = (0.6 if _broken(_stalls[int(_pieces[int(_spec["sign"])]["stall"])]) else 0.25) * sign_power()
	_glow.queue_redraw()
	queue_redraw()


## 攤子的燈泡在哪裡、多亮（z）。
func _bulb(stall: Dictionary) -> Vector3:
	var home := Vector2(float(stall["x"]) + float(stall["lamp"][0]), _road - float(stall["lamp"][1]))
	if not _broken(stall):
		return Vector3(home.x, home.y, 1.0)
	if not stall.has("fallen"):
		return Vector3(home.x, home.y, 0.0)
	var end := Vector2(float(stall["fallen"][0]) * TILE, _road - float(stall["fallen"][1]))
	var share := 1.0 if _wrecked else clampf((_time - float(stall["hit"])) / 0.7, 0.0, 1.0)
	var at := home.lerp(end, share) - Vector2(0.0, 80.0 * share * (1.0 - share))
	return Vector3(at.x, at.y, 0.6 if share >= 1.0 else 0.25 + 0.75 * absf(sin(share * 21.0)))


func _driving() -> bool:
	return _time >= float(_spec["truck"][0][0]) and _time <= float(_spec["truck"][-1][0])


func _broken(stall: Dictionary) -> bool:
	return _wrecked or _filming and _time >= float(stall["hit"])


## 招牌有多亮：好的時候一直亮；被撞之後一路閃，停下來再撐幾下就暗了，平常偶爾漏電閃一下。
func sign_power() -> float:
	var piece := _pieces[int(_spec["sign"])]
	var stall := _stalls[int(piece["stall"])]
	if not _broken(stall):
		return 1.0
	if _filming:
		var since := _time - float(stall["hit"])
		var left := clampf(1.0 - (since - 3.4) / 2.2, 0.0, 1.0)
		return left * (1.0 if sin(since * 31.0) + sin(since * 13.7) > -0.5 else 0.12)
	return 0.0 if _zap < 0.0 else (1.0 - _zap / ZAP) * (0.9 if sin(_zap * 90.0) > -0.2 else 0.1)


func _physics_process(delta: float) -> void:
	if _filming or not _wrecked or not is_instance_valid(_level.player):
		return
	var player := _level.player
	var piece := _pieces[int(_spec["sign"])]
	if _zap >= 0.0:
		_zap += delta
		_zap = -1.0 if _zap > ZAP else _zap
		_refresh()
	else:
		_next_zap -= delta
		if _next_zap <= 0.0:
			_next_zap = randf_range(ZAP_EVERY.x, ZAP_EVERY.y)
			if absf(player.global_position.x - float(piece["end"])) < HEAR:
				_zap = 0.0
				Fx.sparks(_place(piece)[0], SIGN, 5, 90.0, 0.3, Vector2.UP, 1.2)
				Sfx.play(&"zap", -20.0, 0.1)
	_kick(player, delta)


func _kick(player: Player, delta: float) -> void:
	var kicks := player.is_on_floor() and absf(player.velocity.x) > KICK_FROM and absf(player.global_position.y - _road) < 20.0
	var moved := false
	for piece in _pieces:
		if not piece.get("kick", false):
			continue
		if kicks and piece["push"] == 0.0 and absf(float(piece["end"]) - player.global_position.x) < 7.0 and absf(float(piece["end"]) - float(piece["home"])) < STRAY:
			piece["push"] = player.velocity.x * KICK
			Sfx.play(&"prop_box_hit", -14.0, 0.15)
		if piece["push"] != 0.0:
			moved = true
			piece["end"] += float(piece["push"]) * delta
			piece["push"] *= exp(-KICK_SLOWS * delta)
			if absf(piece["push"]) < 2.0:
				piece["push"] = 0.0
	if moved:
		queue_redraw()


## 一件東西現在在哪裡、轉到幾度。飛出去、落地彈一下、再往前滑著停下來。
func _place(piece: Dictionary) -> Array:
	var size: Vector2 = piece["size"]
	var lean: float = piece["lean"]
	var lies := (absf(cos(lean)) * size.y + absf(sin(lean)) * size.x) * 0.5
	var rest_up := float(piece.get("rest", lies))
	var stall := _stalls[int(piece["stall"])]
	var from := Vector2(float(stall["x"]) + float(piece["from"][0]), float(piece["from"][1]))
	var to: float = piece["end"]
	var since := INF if not _filming else _time - float(stall["hit"]) - float(piece.get("late", 0.0))
	if not _broken(stall):
		return [Vector2(from.x, _road - from.y), 0.0]
	var air := float(piece.get("air", 0.6))
	var landing := to + float(piece.get("slide", 0.0)) * TILE
	var wide := size.x * 0.5
	var slides := float(piece.get("roll", SLIDE))
	if since < air:
		var share := maxf(since, 0.0) / air
		var up := lerpf(from.y, rest_up, share) + 4.0 * float(piece.get("high", 20.0)) * share * (1.0 - share)
		var x := lerpf(from.x, landing, share)
		return [Vector2(x, _road - maxf(up, minf(size.x, size.y) * 0.4)), (x - to) / wide if piece.has("roll") else share * (lean + TAU * float(piece.get("turns", 0.0)))]
	var after := since - air
	var hop := 0.0 if after > BOUNCE else sin(after / BOUNCE * PI)
	var gone := 1.0 - pow(1.0 - clampf(after / slides, 0.0, 1.0), 2.0)
	var there := lerpf(landing, to, gone)
	return [Vector2(there, _road - rest_up - hop * minf(6.0, float(piece.get("high", 20.0)) * 0.14)), (there - to) / wide if piece.has("roll") else lean + hop * 0.16]


func _draw() -> void:
	for i in _stalls.size():
		var stall := _stalls[i]
		if not _broken(stall):
			_draw_stall(stall)
	for paper in _papers:
		if float(paper["up"]) < 2.0:
			_draw_paper(paper)
	for piece in _pieces:
		if _broken(_stalls[int(piece["stall"])]):
			_draw_piece(piece)
	for paper in _papers:   # 落在東西上面的
		if float(paper["up"]) >= 2.0:
			_draw_paper(paper)


func _draw_stall(stall: Dictionary) -> void:
	var picture: Texture2D = stall["picture"]
	var size := Vector2(stall["wide"], float(stall["wide"]) * picture.get_height() / picture.get_width())
	draw_texture_rect(LightKit.soft_texture(), Rect2(float(stall["x"]) - size.x * 0.55, _road - 2.5, size.x * 1.1, 5.0), false, Color(0.0, 0.0, 0.0, 0.5))
	var rattle := 0.0
	if _filming:   # 車子靠近，攤子先抖起來
		rattle = smoothstep(1.2, 0.0, float(stall["hit"]) - _time) * sin(_time * 74.0) * 0.5
	draw_texture_rect(picture, Rect2(Vector2(float(stall["x"]) - size.x * 0.5 + rattle, _road - size.y), size), false)


func _draw_piece(piece: Dictionary) -> void:
	var there := _place(piece)
	var size: Vector2 = piece["size"]
	var at: Vector2 = there[0]
	if _road - at.y < size.length() * 0.5 + 1.0:
		draw_texture_rect(LightKit.soft_texture(), Rect2(at.x - size.x * 0.55, _road - 2.0, size.x * 1.1, 4.0), false, Color(0.0, 0.0, 0.0, 0.45))
	draw_set_transform(at, there[1], Vector2(-1.0 if piece.get("flip", false) else 1.0, 1.0))
	draw_texture_rect_region(_art, Rect2(-size * 0.5, size), piece["region"])
	draw_set_transform(Vector2.ZERO)


## 傳單被車子帶起來，左右飄著落下。
func _draw_paper(paper: Dictionary) -> void:
	var since := INF if _wrecked else _time - float(paper["at"])
	if since < 0.0 or not (_filming or _wrecked):
		return
	var share := clampf(since / float(paper["air"]), 0.0, 1.0)
	var start: Vector2 = paper["from"]
	var gone := 1.0 - pow(1.0 - share, 2.6)
	var up := lerpf(-start.y, paper["up"], share) + 4.0 * float(paper["high"]) * share * pow(1.0 - share, 1.6)
	var sway := sin(share * 9.0 + float(paper["phase"]))
	var flat := lerpf(absf(cos(share * 14.0 + float(paper["phase"]))), 0.16, smoothstep(0.86, 1.0, share))
	var at := Vector2(start.x - float(paper["far"]) * gone + sway * 7.0 * (1.0 - share), _road - up)
	draw_set_transform(at, lerpf(sway * 0.8, float(paper["lean"]), smoothstep(0.8, 1.0, share)), Vector2(1.0, maxf(flat, 0.16)))
	var ink := (paper["color"] as Color).darkened(0.55)
	draw_rect(Rect2(-PAPER * 0.5, PAPER), paper["color"])
	draw_line(Vector2(-1.6, -0.7), Vector2(1.6, -0.7), ink, 0.4)
	draw_line(Vector2(-1.6, 0.6), Vector2(0.8, 0.6), ink, 0.4)
	draw_set_transform(Vector2.ZERO)


func _draw_truck() -> void:
	if not _driving() or _truck_art == null:
		return
	var nose := truck_at(_time)
	var jolt := 0.0
	for stall in _stalls:   # 每撞一攤，車頭往上彈一下
		var since := _time - float(stall["hit"])
		if since > 0.0:
			jolt += exp(-since * 7.0) * sin(since * 26.0)
	var rumble := sin(_time * 47.0) * 0.35
	var pivot := Vector2(nose + TRUCK_SIZE.x * WHEELS[1].x, _road + 4.0)
	_truck.draw_texture_rect(LightKit.soft_texture(), Rect2(nose - 4.0, _road + 0.5, TRUCK_SIZE.x + 8.0, 7.0), false, Color(0.0, 0.0, 0.0, 0.7))
	_truck.draw_set_transform(pivot + Vector2(0.0, rumble), jolt * 0.045)
	_truck.draw_texture_rect(_truck_art, Rect2(Vector2(nose, _road + 4.0 - TRUCK_SIZE.y) - pivot, TRUCK_SIZE), false)
	_truck.draw_set_transform(Vector2.ZERO)
	for i in WHEELS.size():
		_draw_wheel(i, Vector2(nose, _road + 4.0 - TRUCK_SIZE.y) + WHEELS[i] * TRUCK_SIZE, nose)
	# 輪子把路上的水甩起來。
	for i in 26:
		var own := fposmod(sin(float(i) * 12.99) * 43758.5, 1.0)
		var age := fposmod(_time * 2.6 + own, 1.0) * 0.42
		var wheel := WHEELS[i % 2] * TRUCK_SIZE
		var speed := Vector2(40.0 + 110.0 * own, -50.0 - 60.0 * fposmod(own * 7.3, 1.0))
		var at := Vector2(nose + wheel.x + 8.0, _road + 3.0) + speed * age + Vector2(0.0, GRAVITY * 0.5 * age * age)
		if at.y < _road + 5.0:
			_truck.draw_line(at, at - (speed + Vector2(0.0, GRAVITY * age)) * 0.03, Color(0.62, 0.72, 0.84, 0.6 * (1.0 - age / 0.42)), 0.7)


func _draw_wheel(which: int, at: Vector2, nose: float) -> void:
	var middle := WHEELS[which]
	var reach := Vector2(WHEEL, WHEEL) / TRUCK_SIZE
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var turn := nose / WHEEL
	for i in 24:
		var way := Vector2.from_angle(TAU * i / 24.0)
		points.append(at + way.rotated(turn) * WHEEL)
		uvs.append(middle + way * reach)
	_truck.draw_colored_polygon(points, Color.WHITE, uvs, _truck_art)


func _draw_glow() -> void:
	if _filming and _driving():
		var lamp := Vector2(truck_at(_time) + HEADLAMP.x, _road - HEADLAMP.y)
		_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(lamp - Vector2.ONE * 13.0, Vector2.ONE * 26.0), false, Color(WARM, 0.55))
		_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(lamp - Vector2.ONE * 3.5, Vector2.ONE * 7.0), false, Color(WARM, 0.9))
		var end := lamp + Vector2(-BEAM.x, BEAM.y * 0.22)
		for side: float in [-0.6, 0.6]:   # 中間亮、上下兩邊淡掉
			_glow.draw_polygon(PackedVector2Array([lamp, end, end + Vector2(0.0, BEAM.y * side), lamp + Vector2(0.0, 5.0 * side)]),
					PackedColorArray([Color(WARM, 0.26), Color(WARM, 0.0), Color(WARM, 0.0), Color(WARM, 0.0)]))
	for stall in _stalls:
		if stall.has("fallen") and _broken(stall):
			var bulb := _bulb(stall)
			for row: Array in [[7.0, 0.22], [1.5, 1.0]]:
				var reach: float = row[0]
				_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(Vector2(bulb.x, bulb.y) - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false, Color(WARM, float(row[1]) * bulb.z))
	var power := sign_power()
	if power <= 0.0:
		return
	var piece := _pieces[int(_spec["sign"])]
	var there := _place(piece)
	var size: Vector2 = piece["size"]
	_glow.draw_set_transform(there[0], there[1])
	_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(-size * Vector2(0.75, 1.3), size * Vector2(1.5, 2.6)), false, Color(SIGN, 0.09 * power))
	_glow.draw_texture_rect_region(_glow_art, Rect2(-size * 0.5, size), piece["region"], Color(SIGN, 0.2 * power))
	_glow.draw_set_transform(Vector2.ZERO)
