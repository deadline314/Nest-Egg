class_name SkyWalk
extends Node2D
## 玻璃邊緣的吊掛步道（NE-708）：橋墩上的桅杆、吊著玻璃橋面的鋼索、扯斷的鋼索、風向袋、腳下的雲海，還有陣風。
## 橋面本身是地圖上的平台（stands 的 glass_walk），這裡找出它們，畫撐住它們的東西；掉下去就沒命。
## 陣風一段一段的：先是風向袋飄起來、雲變快（omen 秒），接著才真的吹（blow 秒），每 every 秒一次。蹲低就吹不動。

const TILE := 16.0
const CLOUD := "res://art/environment/backdrop/glass_edge_bank_near.webp"
const UNDER := "res://art/environment/backdrop/glass_edge_bank_under.webp"
const SEA := Vector2(512.0, 85.0)
const DECK := "glass_walk"
const STEEL := Color("#4d545c")
const LIT := Color("#d9b48a")
const DARK := Color("#1b1f25")
const CABLE := Color("#2a2f36")
const FLAG := Color("#a4472f")
const PALE := Color("#c9b79f")
## 風向袋分幾節。
const SOCK := 9
## 雲海由遠到近：[比 clouds 高多少, 顏色, 縮放, 每秒飄多少]
const DECKS: Array = [[-34.0, Color(1.3, 1.5, 1.86), 0.9, 5.0]]
## 最前面那一層在人的前面，整張地圖底下都有：人掉進雲裡就看不見了。
const FRONT: Array = [2.0, Color(1.38, 1.62, 2.04), 1.25, 15.0]
const DEEP_ROWS := 5
const DEEP_STEP := 52.0
const UNDER_DROP := 56.0
## 平常的微風；有預兆時風向袋飄到幾成。
const BREEZE := 0.16
const OMEN := 0.62
## 鏡頭在步道上可以多往下看多少。
const LOOK_DOWN := 56.0
const STREAKS := 16
const HINT := {"zh": "{move_down} 蹲低就不會被風吹走", "ja": "{move_down} しゃがめば風に飛ばされない", "en": "{move_down} Crouch so the wind can't push you"}

## 現在的風：正的往右吹，1 是吹得最大的時候。風向袋、斷索、雲都跟著它。
var wind := BREEZE
## 真的在推人的力道（像素／秒），沒有陣風時是 0。
var push := 0.0

var _spec: Dictionary
var _level: Level
var _span := Vector2.ZERO
var _decks: Array[Rect2] = []
var _cloud: Texture2D
var _under: Texture2D
var _sea: Node2D
var _front: Node2D
var _air: Node2D
var _sound: AudioStreamPlayer
var _prompt: WorldPrompt
var _time := 0.0
var _drift := 0.0
var _gust := -1
var _clock := 0.0
var _round := 0
var _floor_limit := 0
var _low := 0.0


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "skywalk 要是物件"
	for key: String in ["span", "hint"]:
		if not raw.get(key) is Array or not AreaFilm._numbers(raw[key], 2):
			return "skywalk 的 %s 要是兩個數字" % key
	for key: String in ["top", "floor", "clouds", "every", "omen", "blow", "force"]:
		if not raw.get(key) is float:
			return "skywalk 要有 %s（數字）" % key
	if raw["every"] <= raw["omen"] + raw["blow"] or raw["omen"] < 0.8:
		return "skywalk 的 every 要比 omen 加 blow 長，omen 至少 0.8 秒"
	if not raw.get("masts") is Array or raw["masts"].is_empty() or not AreaFilm._numbers(raw["masts"], raw["masts"].size()):
		return "skywalk 的 masts 要有至少一根桅杆的欄"
	if not raw.get("gusts") is Array:
		return "skywalk 要有 gusts"
	for gust: Variant in raw["gusts"]:
		if not gust is Dictionary or not gust.get("span") is Array or not AreaFilm._numbers(gust["span"], 2) or gust["span"][0] >= gust["span"][1] \
				or not gust.get("ways") is Array or gust["ways"].is_empty() or not gust["ways"].all(func(way: Variant) -> bool: return way == 1.0 or way == -1.0):
			return "skywalk 的 gusts 每一段要有 span（左、右）和 ways（1 往右、-1 往左）"
	return ""


## 這一關只有一個；短片和平常用的是同一個。
static func install(level: Level, spec: Dictionary) -> SkyWalk:
	var there := level.get_node_or_null(^"SkyWalk") as SkyWalk
	if there != null:
		return there
	var walk := SkyWalk.new()
	walk.name = "SkyWalk"
	walk._spec = spec
	walk._level = level
	level.add_child(walk)
	return walk


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_as_relative = false
	z_index = WorldLayers.DECOR
	_span = Vector2(_spec["span"][0], _spec["span"][1]) * TILE
	for stand in _level._stands:
		if stand.kind == DECK:
			_decks.append(stand.rect)
	_decks.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	if _decks.is_empty():
		push_error("[SkyWalk] %s 沒有 %s，步道只剩桅杆" % [_level.data.id, DECK])
	_cloud = LitTextures.load_texture(CLOUD)
	_under = LitTextures.load_texture(UNDER)
	_sea = _layer(WorldLayers.BACK_WALL, _draw_sea)
	_front = _layer(WorldLayers.ABOVE_CHARACTERS, _draw_front)
	_air = _layer(WorldLayers.ABOVE_CHARACTERS, _draw_air)
	_sound = AudioStreamPlayer.new()
	_sound.bus = Ambience.BUS
	_sound.stream = Sfx.bank().variants(&"amb_wind")[0] as AudioStream
	_sound.volume_db = -60.0
	add_child(_sound)
	_prompt = WorldPrompt.new()
	_prompt.text = str(HINT.get(Story.language, HINT["zh"]))
	_prompt.once = HINT["zh"]
	_prompt.radius = 56.0
	_prompt.offset = Vector2(0.0, -84.0)
	var spot := Node2D.new()   # 提示的位置由它自己算，要有一個站在那裡的父節點
	spot.position = Vector2(_spec["hint"][0], _spec["hint"][1]) * TILE
	add_child(spot)
	spot.add_child(_prompt)
	for node in _level._entities.get_children():
		if node is Checkpoint:
			(node as Checkpoint).on_the_way = true


func _layer(z: int, paint: Callable) -> Node2D:
	var node := Node2D.new()
	node.z_as_relative = false
	node.z_index = z
	node.light_mask = 0
	node.draw.connect(paint.bind(node))
	add_child(node)
	return node


func _exit_tree() -> void:
	_let_go()


func _let_go() -> void:
	push = 0.0
	if _level != null and is_instance_valid(_level.player):
		_level.player.wind = 0.0


func _physics_process(delta: float) -> void:
	var player := _level.player
	if not is_instance_valid(player):
		return
	player.deadly_fall = true
	var here := -1
	for i in (_spec["gusts"] as Array).size():
		var span: Array = _spec["gusts"][i]["span"]
		if player.global_position.x >= (float(span[0]) - 5.0) * TILE and player.global_position.x <= (float(span[1]) + 2.0) * TILE:
			here = i
	if here != _gust:
		_gust = here
		_clock = 0.0
		_round = 0
	var aim := BREEZE
	push = 0.0
	if here >= 0:
		_clock += delta
		if _clock >= float(_spec["every"]):
			_clock = 0.0
			_round += 1
		var ways: Array = _spec["gusts"][here]["ways"]
		var way := float(ways[_round % ways.size()])
		var calm := float(_spec["every"]) - float(_spec["omen"]) - float(_spec["blow"])
		if _clock >= calm + float(_spec["omen"]):
			aim = way
			var span: Array = _spec["gusts"][here]["span"]
			if player.global_position.x > float(span[0]) * TILE and player.global_position.x < float(span[1]) * TILE:
				push = way * float(_spec["force"])
		elif _clock >= calm:
			aim = way * OMEN
	wind = move_toward(wind, aim, delta * 2.4)
	player.wind = push


func _process(delta: float) -> void:
	_time += delta
	_drift += delta * (signf(wind) + wind * 9.0)
	_look_down(delta)
	var loud := smoothstep(0.3, 1.0, absf(wind))
	_sound.volume_db = lerpf(-60.0, -7.0, pow(loud, 0.4))
	_sound.pitch_scale = lerpf(0.85, 1.25, loud)
	if loud > 0.0 and not _sound.playing:
		_sound.play()
	elif loud <= 0.0 and _sound.playing:
		_sound.stop()
	for node: Node2D in [self, _sea, _front, _air]:
		node.queue_redraw()


## 走上步道時鏡頭放低一點，看得到腳下的雲。
func _look_down(delta: float) -> void:
	if _level.camera == null or not is_instance_valid(_level.player):
		return
	if _floor_limit == 0:
		_floor_limit = _level.camera.limit_bottom
	var x := _level.player.global_position.x
	_low = move_toward(_low, 1.0 if x > _span.x - 3.0 * TILE and x < _span.y + TILE else 0.0, delta * 0.9)
	_level.camera.limit_bottom = _floor_limit + int(LOOK_DOWN * smoothstep(0.0, 1.0, _low))


func _draw_sea(on: Node2D) -> void:
	for deck: Array in DECKS:
		_clouds(on, deck, _span.x - 8.0, _span.y + 8.0)


func _draw_front(on: Node2D) -> void:
	_clouds(on, FRONT, _span.x, _span.y)
	# 進場短片搭電梯從底下上來，才看得到雲有多寬多厚：左右補滿，往下疊幾層，最底下一層是雲底。
	var here := _level.camera.get_screen_center_position().y if _level.camera != null else 0.0
	var tint := Color(FRONT[1], smoothstep(350.0, 400.0, here))
	if tint.a <= 0.0:
		return
	var right := float(_level._layout.width) * TILE
	_clouds(on, [FRONT[0], tint, FRONT[2], FRONT[3]], 0.0, _span.x)
	_clouds(on, [FRONT[0], tint, FRONT[2], FRONT[3]], _span.y, right)
	for i in range(1, DEEP_ROWS):
		_clouds(on, [float(FRONT[0]) + i * DEEP_STEP, tint, FRONT[2], float(FRONT[3]) + i * 3.0], 0.0, right)
	_clouds(on, [float(FRONT[0]) + (DEEP_ROWS - 1) * DEEP_STEP + UNDER_DROP, tint, FRONT[2], FRONT[3]], 0.0, right, _under)


func _clouds(on: Node2D, deck: Array, left: float, right: float, art := _cloud) -> void:
	var size := SEA * float(deck[2])
	var y := float(_spec["clouds"]) * TILE + float(deck[0])
	var pixels := art.get_size()
	var x := left - fposmod(-_drift * float(deck[3]) + float(deck[0]) * 3.7, size.x)   # 每一層錯開，同一朵雲不會排成一直線
	while x < right:
		var from := maxf(x, left)
		var to := minf(x + size.x, right)
		if to > from:
			on.draw_texture_rect_region(art, Rect2(from, y, to - from, size.y), Rect2((from - x) / size.x * pixels.x, 0.0, (to - from) / size.x * pixels.x, pixels.y), deck[1])
		x += size.x


## 風裡被扯開的雲絲：只有起風時才有，跟著風的方向跑。
func _draw_air(on: Node2D) -> void:
	var strength := smoothstep(0.4, 1.0, absf(wind))
	if strength <= 0.0 or _level.camera == null:
		return
	var view := _level.camera.get_screen_center_position()
	for i in STREAKS:
		var speed := 260.0 + 37.0 * (i % 7)
		var x := fposmod(i * 173.0 + _time * speed * signf(wind) - view.x, 760.0) - 380.0 + view.x
		var y := view.y - 150.0 + fposmod(i * 61.0, 270.0)
		var long := 26.0 + 9.0 * (i % 5)
		var line := PackedVector2Array()
		var fade := PackedColorArray()
		for k in 7:
			var t := k / 6.0
			line.append(Vector2(x + (t - 0.5) * long, y + sin(t * 3.0 + i + _time * 2.0) * 2.4))
			fade.append(Color(1.0, 0.88, 0.76, sin(t * PI) * 0.2 * strength))
		on.draw_polyline_colors(line, fade, 1.1, true)


func _draw() -> void:
	var top := float(_spec["top"]) * TILE
	var floor_y := float(_spec["floor"]) * TILE
	var masts: Array = _spec["masts"]
	var head := top + 10.0
	for i in _decks.size():
		var deck := _decks[i]
		for x: float in [deck.position.x + 5.0, deck.end.x - 5.0]:
			_cable(Vector2(_nearest(masts, x) * TILE, head), Vector2(x, deck.position.y + 8.0), 1.8)
		if i + 1 < _decks.size() and i % 2 == 0:   # 橋面缺掉的地方，鋼索也斷了
			var gap := (deck.end.x + _decks[i + 1].position.x) * 0.5
			_loose(Vector2(_nearest(masts, gap) * TILE, head), gap)
	for end: float in [_span.x - 4.0, _span.y + 4.0]:   # 兩頭拉回樓邊的主索
		_cable(Vector2(_nearest(masts, end) * TILE, top + 4.0), Vector2(end, floor_y), 2.8)
	_cable(Vector2(float(masts[0]) * TILE, top + 4.0), Vector2(float(masts[-1]) * TILE, top + 4.0), 2.8, 34.0)
	for x: float in masts:
		_mast(x * TILE, top, floor_y)


static func _nearest(masts: Array, x: float) -> float:
	var best := float(masts[0])
	for each: float in masts:
		if absf(each * TILE - x) < absf(best * TILE - x):
			best = each
	return best


func _cable(from: Vector2, to: Vector2, width: float, sag := 5.0) -> void:
	var line := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		line.append(from.lerp(to, t) + Vector2(0.0, sin(t * PI) * (sag + sin(_time * 17.0 + from.x + to.x) * absf(wind) * 1.3)))
	draw_polyline(line, CABLE, width, true)
	draw_polyline(line, Color(LIT, 0.4), width * 0.35, true)


## 扯斷的鋼索：從桅杆垂下來，被風帶著擺。
func _loose(from: Vector2, x: float) -> void:
	var side := signf(x - from.x)
	var line := PackedVector2Array()
	var at := from
	var angle := side * 0.5
	for i in 14:
		line.append(at)
		angle = lerpf(angle, wind * 1.1 + sin(_time * 2.2 + x - i * 0.35) * (0.05 + absf(wind) * 0.12), 0.28)
		at += Vector2(sin(angle), cos(angle)) * 8.0
	draw_polyline(line, CABLE, 1.8, true)


func _mast(x: float, top: float, floor_y: float) -> void:
	for part: Array in [[5.0, 3.0, DARK], [4.0, 2.2, STEEL]]:
		draw_colored_polygon(PackedVector2Array([Vector2(x - part[1], top), Vector2(x + part[1], top), Vector2(x + part[0], floor_y), Vector2(x - part[0], floor_y)]), part[2])
	draw_line(Vector2(x - 1.6, top + 2.0), Vector2(x - 3.2, floor_y), LIT, 1.0, true)
	for i in range(1, 5):
		var y := lerpf(top, floor_y, i / 5.0)
		draw_line(Vector2(x - 4.4, y), Vector2(x + 4.4, y), DARK, 2.0)
	draw_circle(Vector2(x, top + 8.0), 5.5, DARK)
	draw_circle(Vector2(x, top + 8.0), 3.6, STEEL)
	_flag(Vector2(x, lerpf(top, floor_y, 0.42)))


## 風向袋，掛在看得到的高度：沒風時垂著，風來之前先鼓起來。
func _flag(at: Vector2) -> void:
	var way := 1.0 if wind >= 0.0 else -1.0
	var lift := smoothstep(0.05, 0.85, absf(wind))
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	var point := at + Vector2(9.0 * way, 0.0)
	draw_line(at, point + Vector2(0.0, -5.0), DARK, 1.6, true)
	for i in SOCK + 1:
		var t := float(i) / SOCK
		var angle := lerpf(1.35, 0.04, lift) + sin(_time * lerpf(1.6, 12.0, lift) - i * 0.8) * lerpf(0.05, 0.3, lift) * t
		var along := Vector2(cos(angle) * way, sin(angle))
		var across := Vector2(-along.y, along.x) * lerpf(lerpf(3.4, 5.4, lift), 2.4, t)
		upper.append(point - across * way)
		lower.append(point + across * way)
		point += along * 5.0
	for i in SOCK:
		var band := FLAG if i / 2 % 2 == 0 else PALE
		var middle := upper[i].lerp(lower[i], 0.45)
		var next := upper[i + 1].lerp(lower[i + 1], 0.45)
		draw_colored_polygon(PackedVector2Array([upper[i], upper[i + 1], next, middle]), band.lightened(0.16))
		draw_colored_polygon(PackedVector2Array([middle, next, lower[i + 1], lower[i]]), band.darkened(0.22))
	draw_line(upper[0], lower[0], DARK, 1.6, true)
	draw_polyline(upper, DARK, 0.7, true)
	draw_polyline(lower, DARK, 0.7, true)
