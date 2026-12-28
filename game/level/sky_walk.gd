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
## 桅杆的一節、風向袋：跟吊台、橋墩同一批原畫（assets_src/generated/glass_edge）。
const MAST := "res://art/environment/backdrop/glass_edge_mast.webp"
const SOCK_ART := "res://art/environment/backdrop/glass_edge_sock.webp"
## 一節多大；鋼柱的中線離圖的左邊多遠（右邊是梯子）。
const MAST_SIZE := Vector2(12.6, 41.2)
const MAST_MIDDLE := 5.9
const SOCK_SIZE := Vector2(45.5, 11.4)
## 夕陽照在這些圖上的亮度。
const SUN := Color(1.24, 1.28, 1.34)
const PLATE := Color("#5d6a70")
const INK := Color("#15121a")
const ROPE := Color("#534542")
const ROPE_LIT := Color("#947663")
## 絞紋每隔多遠一道；鋼索扣在橋面左端、右端往內多遠（圖上扣環的位置）。
const STRAND := 1.6
const HOOKS := Vector2(7.7, 8.7)
## 風向袋分幾節彎。
const SOCK := 9
## 雲海由遠到近：[比 clouds 高多少, 顏色, 縮放, 每秒飄多少]
const DECKS: Array = [[-34.0, Color(1.35, 1.59, 1.92), 0.9, 5.0]]
## 最前面那一層在人的前面，整張地圖底下都有：人掉進雲裡就看不見了。
const FRONT: Array = [2.0, Color(1.48, 1.78, 2.16), 1.25, 15.0]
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
var _mast_art: Texture2D
var _sock_art: Texture2D
var _sock_uvs := PackedVector2Array()
var _sock_faces := PackedInt32Array()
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
	_mast_art = LitTextures.load_texture(MAST)
	_sock_art = LitTextures.load_texture(SOCK_ART)
	for i in SOCK + 1:
		_sock_uvs.append_array([Vector2(float(i) / SOCK, 0.0), Vector2(float(i) / SOCK, 1.0)])
		if i < SOCK:
			_sock_faces.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2])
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
		for x: float in [deck.position.x + HOOKS.x, deck.end.x - HOOKS.y]:
			_cable(Vector2(_nearest(masts, x) * TILE, head), Vector2(x, deck.position.y - 3.4), 1.3, 1.2)
		if i + 1 < _decks.size() and i % 2 == 0:   # 橋面缺掉的地方，鋼索也斷了
			var gap := (deck.end.x + _decks[i + 1].position.x) * 0.5
			_loose(Vector2(_nearest(masts, gap) * TILE, head), gap)
	for end: float in [_span.x - 4.0, _span.y + 4.0]:   # 兩頭拉回樓邊的主索
		_cable(Vector2(_nearest(masts, end) * TILE, top + 4.0), Vector2(end, floor_y), 1.9)
	_cable(Vector2(float(masts[0]) * TILE, top + 4.0), Vector2(float(masts[-1]) * TILE, top + 4.0), 1.9, 34.0)
	for x: float in masts:
		_tower(x * TILE, top, floor_y)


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
	_rope(line, width)


## 一條鋼索：深色的邊、索身、朝太陽那一側的亮邊，再加一股一股的絞紋。
func _rope(line: PackedVector2Array, width: float) -> void:
	var body := width * 0.62
	draw_polyline(line, INK, width, true)
	draw_polyline(line, ROPE, body, true)
	var strands := PackedVector2Array()
	var sunny := PackedVector2Array()
	var left_over := 0.0
	for i in line.size() - 1:
		var step := line[i + 1] - line[i]
		var length := step.length()
		var along := step / maxf(length, 0.01)
		var side := Vector2(along.y, -along.x)
		if side.x > 0.0:
			side = -side
		sunny.append(line[i] + side * body * 0.3)
		if i == line.size() - 2:
			sunny.append(line[i + 1] + side * body * 0.3)
		var at := left_over
		while at < length:
			var middle := line[i] + along * at
			strands.append(middle + side * body * 0.5 - along * 0.4)
			strands.append(middle - side * body * 0.5 + along * 0.4)
			at += STRAND
		left_over = at - length
	draw_polyline(sunny, ROPE_LIT, width * 0.22, true)
	draw_multiline(strands, Color(INK, 0.55), width * 0.17)


## 扯斷的鋼索：從桅杆垂下來，被風帶著擺；斷口的鋼絲散開。
func _loose(from: Vector2, x: float) -> void:
	var side := signf(x - from.x)
	var line := PackedVector2Array()
	var at := from
	var angle := side * 0.5
	for i in 14:
		line.append(at)
		angle = lerpf(angle, wind * 1.1 + sin(_time * 2.2 + x - i * 0.35) * (0.05 + absf(wind) * 0.12), 0.28)
		at += Vector2(sin(angle), cos(angle)) * 8.0
	_rope(line, 1.3)
	for spread: float in [-0.5, -0.15, 0.3]:
		draw_line(line[-1], line[-1] + Vector2(sin(angle + spread), cos(angle + spread)) * 5.0, INK, 0.45, true)


## 桅杆：一節一節接上去的鋼柱（圖從接縫到接縫），頂上是鋼索繞過的滑輪。
func _tower(x: float, top: float, floor_y: float) -> void:
	var y := floor_y
	var left := x - MAST_MIDDLE
	while y > top:
		var part := minf(1.0, (y - top) / MAST_SIZE.y)
		var size := _mast_art.get_size()
		draw_texture_rect_region(_mast_art, Rect2(left, y - MAST_SIZE.y * part, MAST_SIZE.x, MAST_SIZE.y * part),
				Rect2(0.0, size.y * (1.0 - part), size.x, size.y * part), SUN)
		y -= MAST_SIZE.y
	var hub := Vector2(x, top + 8.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 5.4, top + 13.0), Vector2(x - 4.4, top - 1.0), Vector2(x + 4.4, top - 1.0), Vector2(x + 5.4, top + 13.0)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 4.6, top + 12.2), Vector2(x - 3.8, top - 0.2), Vector2(x + 3.8, top - 0.2), Vector2(x + 4.6, top + 12.2)]), PLATE)
	draw_circle(hub, 6.6, INK)
	draw_circle(hub, 5.8, PLATE)
	draw_circle(hub, 4.2, INK)
	draw_circle(hub, 3.7, PLATE.darkened(0.25))
	draw_circle(hub, 1.4, ROPE_LIT)
	draw_arc(hub, 5.3, PI * 0.85, PI * 1.6, 12, ROPE_LIT, 0.7, true)
	_windsock(Vector2(x, lerpf(top, floor_y, 0.42)))


## 風向袋，掛在看得到的高度：沒風時垂著，風來之前先鼓起來。整張圖順著風彎，從吊環開始。
func _windsock(at: Vector2) -> void:
	var ring := at + Vector2(12.0, 0.0)
	for bar: Array in [[at + Vector2(3.5, 0.0), ring], [at + Vector2(3.5, 6.0), ring + Vector2(-1.0, 0.6)]]:
		draw_line(bar[0], bar[1], INK, 1.3, true)
		draw_line(bar[0], bar[1], PLATE, 0.7, true)
	var way := 1.0 if wind >= 0.0 else -1.0
	var lift := smoothstep(0.0, 0.85, absf(wind))
	var points := PackedVector2Array()
	var middle := ring
	for i in SOCK + 1:
		var t := float(i) / SOCK
		var angle := sqrt(lift) * 1.53 * way + sin(_time * lerpf(1.6, 12.0, lift) - i * 0.8) * lerpf(0.05, 0.3, lift) * t
		var along := Vector2(sin(angle), cos(angle))
		var across := Vector2(along.y, -along.x) * way * SOCK_SIZE.y * 0.5 * lerpf(0.82, 1.0, lift)
		points.append(middle + across)
		points.append(middle - across)
		middle += along * SOCK_SIZE.x / SOCK
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _sock_faces, points, PackedColorArray([SUN]), _sock_uvs,
			PackedInt32Array(), PackedFloat32Array(), _sock_art.get_rid())
