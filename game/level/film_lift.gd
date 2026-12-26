class_name FilmLift
extends Node2D
## 進場短片裡搭玻璃電梯上來的一段（NE-638 玻璃邊緣）：她站在關卡裡平常進來的位置，四周先蓋上一片會動的景：
## 雨裡的城市往下沉、整片雲從頭上壓下來、衝出雲頂看到太陽，電梯停住時這片景淡掉，她已經站在關卡裡。
## 全部照短片的秒數算。資料：{ride [[秒, 升到多高], …], cloud [雲底, 雲頂] 的高度, fade [秒, 秒] 這片景淡掉的頭尾}

const ART := "res://art/environment/scene_props/film/"
const BACKDROP := "res://art/environment/backdrop/"
const WALL := "res://art/environment/facades/street_tower_b%d.png"
const FLOOR := 320.0                       ## 關卡的地面
const VIEW := Rect2(-130, 40, 830, 370)     ## 短片的鏡頭看得到的範圍都要蓋住
const LIFT := Vector2(84.0, 112.0)
const LIFT_FLOOR := 102.0                  ## 廂底在圖上多低
const WALL_SIZE := Vector2(64.0, 72.0)
const WALL_ORDER: Array[int] = [0, 2, 3, 1, 4, 3, 0, 4, 2]
const SEA := Vector2(512.0, 160.0)
## 雲從底到頂疊幾層；同一層左右錯開，看不出是同一張圖。
const DECKS := 12
const DECK_SPEED := 1.25
## 雲頂的三片雲海：[離地多高, 跟著電梯往下退多快, 左右錯開, 縮放]
const SEAS: Array = [[62.0, 0.24, 90.0, 0.62], [66.0, 0.33, 300.0, 0.85], [70.0, 0.46, 0.0, 1.2]]
const DARK_CLOUD := Color(0.26, 0.285, 0.32)
const PALE_CLOUD := Color(0.62, 0.6, 0.58)
const SUNNY := Color(0.98, 0.7, 0.5)
const SKY_TINT := Color(0.98, 0.7, 0.46)
const RAIN_SKY := Color(0.17, 0.2, 0.225)
const HER_IN_RAIN := Color(0.62, 0.7, 0.86)
const SUN := Vector2(330.0, 138.0)
const DROPS := 70
const FLASH := 1.1                         ## 衝出雲頂那一下的亮，幾秒退掉

var _spec: Dictionary
var _level: Level
var _time := 0.0
var _height := 0.0
var _left := 0.0
var _out_at := 0.0
var _scene: CanvasGroup
var _front: Node2D
var _shine: Node2D
var _art := {}
var _hidden: Array[CanvasItem] = []
var _near := {}
var _rain: AudioStreamPlayer
var _sight := Node2D.new()   ## 她在看的地方：先是外面的城市，出了雲頂是太陽
var _wind: AudioStreamPlayer


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "lift 要是物件"
	var wrong := AreaFilm._rows_problem(raw.get("ride"), 2, AreaFilm.LENGTH_MAX)
	if wrong != "" or (raw["ride"] as Array).size() < 2:
		return "lift 的 ride %s" % (wrong if wrong != "" else "至少要兩筆")
	for key: String in ["cloud", "fade"]:
		if not raw.get(key) is Array or not AreaFilm._numbers(raw[key], 2) or raw[key][0] >= raw[key][1]:
			return "lift 的 %s 要有頭尾兩個數字" % key
	return ""


static func attach(level: Level, spec: Dictionary) -> FilmLift:
	var lift := FilmLift.new()
	lift.name = "FilmLift"
	lift._spec = spec
	lift._level = level
	level.add_child(lift)
	return lift


func _ready() -> void:
	_left = _level.player.global_position.x - LIFT.x * 0.5
	for picture: String in ["cloud_sea", "lift_back", "lift_front"]:
		_art[picture] = LitTextures.load_texture(ART + picture + ".png")
	for picture: String in ["sky_haze", "sky_blue_clouds", "far_skyline_steel", "mid_buildings_steel"]:
		_art[picture] = LitTextures.load_texture(BACKDROP + picture + ".webp")
	for i in 5:
		_art[i] = LitTextures.load_texture(WALL % i)
	var step := 0.0
	while step < 20.0 and AreaFilm.sample(_spec["ride"], 1, step) < _spec["cloud"][1]:
		step += 0.05
	_out_at = step
	# 關卡自己的燈、主光與近前景先藏起來，跟著這片景淡掉時才出來。
	if is_instance_valid(_level._lighting.key_light):
		_hidden.append(_level._lighting.key_light)
	for node in _level.find_children("*", "", true, false):
		if node is Lamp:
			_hidden.append(node)
		elif node is NearForeground or node is ForegroundLayer:
			_near[node] = node.z_index   # 剪影不吃透明度，改成墊在這片景後面
			node.z_index = WorldLayers.ENTITY_BEHIND - 1
	_level.camera.limit_enabled = false  # 她站在關卡最左邊，電梯外面那棟樓在關卡外
	add_child(_sight)
	_scene = CanvasGroup.new()
	_scene.fit_margin = 0.0
	_scene.z_as_relative = false
	_scene.z_index = WorldLayers.ENTITY_BEHIND
	add_child(_scene)
	_canvas(_scene, _draw_scene, LightKit.emissive_material())
	_front = _canvas(self, _draw_front, LightKit.emissive_material())
	_front.z_as_relative = false
	_front.z_index = WorldLayers.FRONT_PROPS + 1
	_shine = _canvas(self, _draw_shine, LightKit.additive_emissive_material())
	_shine.z_as_relative = false
	_shine.z_index = WorldLayers.FRONT_PROPS + 2
	_rain = _loop(&"amb_rain_window")
	_wind = _loop(&"amb_wind")


func _canvas(under: Node, how: Callable, with: Material) -> Node2D:
	var node := Node2D.new()
	node.material = with
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	node.draw.connect(how)
	under.add_child(node)
	return node


func _loop(id: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = Ambience.BUS
	player.stream = Sfx.bank().variants(id)[0] as AudioStream
	player.volume_db = -60.0
	add_child(player)
	player.play()
	return player


## 這片景還蓋住多少（1＝全部，0＝已經在關卡裡）。
func cover() -> float:
	return 1.0 - smoothstep(float(_spec["fade"][0]), float(_spec["fade"][1]), _time)


## 在雲裡多深：0 還在雨裡，1 出了雲頂。
func _through() -> float:
	return clampf(inverse_lerp(float(_spec["cloud"][0]), float(_spec["cloud"][1]), _height), 0.0, 1.0)


func show_at(time: float) -> void:
	_time = time
	_height = AreaFilm.sample(_spec["ride"], 1, time)
	var left := cover()
	var player := _level.player
	_scene.self_modulate.a = left
	_front.modulate.a = left
	_shine.modulate.a = left
	_tone(left)
	player.modulate = Color.WHITE.lerp(HER_IN_RAIN, left * (1.0 - smoothstep(0.75, 1.0, _through())))
	_sight.position = (player.global_position + Vector2(260.0, -10.0)).lerp(SUN, smoothstep(0.1, 1.4, time - _out_at))
	if not player.gun_lowered:
		player.gun_lowered = true
		player.set_watching(true, _sight)
	_rain.volume_db = linear_to_db(maxf(0.001, left * (1.0 - smoothstep(0.0, 0.25, _through()))))
	_wind.volume_db = linear_to_db(maxf(0.001, left * smoothstep(0.1, 0.6, _through()) * 0.7))
	for node in _scene.get_children():
		(node as Node2D).queue_redraw()
	_front.queue_redraw()
	_shine.queue_redraw()


func _tone(left: float) -> void:
	for node in _hidden:
		if is_instance_valid(node):
			node.modulate.a = 1.0 - left


func done() -> void:
	if is_instance_valid(_level) and is_instance_valid(_level.camera):
		_level.camera.limit_enabled = true
	if is_instance_valid(_level) and is_instance_valid(_level.player):
		_level.player.modulate = Color.WHITE
		_level.player.gun_lowered = false
		_tone(0.0)
	for node: Variant in _near:
		if is_instance_valid(node):
			node.z_index = _near[node]
	queue_free()


func _draw_scene() -> void:
	var on := _scene.get_child(0) as Node2D
	var bottom: float = _spec["cloud"][0]
	var above := _height > lerpf(bottom, _spec["cloud"][1], 0.5)
	if above:
		var sky: Texture2D = _art["sky_blue_clouds"]
		var size := sky.get_size() / sky.get_width() * 1365.0
		var sun := Vector2(size.x * 0.479, size.y * 0.273)
		on.draw_rect(VIEW, Color(0.149, 0.43, 0.85) * SKY_TINT)
		on.draw_texture_rect(sky, Rect2(SUN - sun, size), false, SKY_TINT)
	else:
		on.draw_rect(VIEW, RAIN_SKY)
		on.draw_texture_rect_region(_art["sky_haze"], Rect2(VIEW.position + Vector2(0.0, _height * 0.012), VIEW.size), Rect2(700, 260, 1400, 536), Color(0.8, 0.86, 0.95))
		_city(on, "far_skyline_steel", 392.0 + _height * 0.075, Color(1.5, 1.65, 1.85), 60.0)
		on.draw_rect(VIEW, Color(RAIN_SKY, 0.35))
		_city(on, "mid_buildings_steel", 420.0 + _height * 0.17, Color(1.15, 1.25, 1.4), 330.0)
		_rain_on(on, 0, DROPS, 0.8, Color(0.6, 0.7, 0.82, 0.3))
	_draw_clouds(on)
	_draw_wall(on)
	on.draw_texture_rect(_art["lift_back"], Rect2(Vector2(_left, FLOOR - LIFT_FLOOR), LIFT), false)


func _city(on: Node2D, picture: String, bottom: float, tint: Color, from: float) -> void:
	var city: Texture2D = _art[picture]
	var size := city.get_size() / city.get_width() * 900.0
	if bottom - size.y < VIEW.end.y:
		on.draw_texture_rect(city, Rect2(Vector2(-from, bottom - size.y), size), false, tint)


## 一層層雲往下過去：每一層都是實心的，蓋住它下面的東西，直到雲底為止。雲頂那三片退得慢，最後變成腳下的雲海。
func _draw_clouds(on: Node2D) -> void:
	var low: float = _spec["cloud"][0]
	var high: float = _spec["cloud"][1]
	var under := FLOOR - (low - _height) * DECK_SPEED   # 雲底現在在畫面哪裡
	if under < VIEW.position.y:
		return
	for sea: Array in SEAS:
		_deck(on, float(sea[0]) + (_height - high) * float(sea[1]), under, SUNNY, sea[2], sea[3])
	for i in range(DECKS - 1, -1, -1):
		var share := float(i) / DECKS
		_deck(on, FLOOR - (lerpf(low + 160.0, high, share) - _height) * DECK_SPEED, under, DARK_CLOUD.lerp(PALE_CLOUD, share), i * 137.0, 0.9 + 0.3 * float(i % 3))
	if under < VIEW.end.y + SEA.y:
		_bottom(on, under)


func _deck(on: Node2D, top: float, under: float, tint: Color, shift: float, size: float) -> void:
	if top > VIEW.end.y or top > under:
		return
	var tile := SEA * size
	var solid := top + tile.y - 2.0
	if solid > VIEW.position.y:
		var x := VIEW.position.x - fposmod(shift + _time * 5.0, tile.x)
		while x < VIEW.end.x:
			on.draw_texture_rect(_art["cloud_sea"], Rect2(x, top, tile.x + 0.5, tile.y), false, tint)
			x += tile.x
	var fill := Rect2(VIEW.position.x, maxf(solid, VIEW.position.y), VIEW.size.x, 0.0)
	fill.end.y = minf(VIEW.end.y, under)
	if fill.size.y > 0.0:
		on.draw_rect(fill, Color(0.651, 0.698, 0.78) * tint)


## 雲底：同一條雲倒過來。
func _bottom(on: Node2D, under: float) -> void:
	var tint := DARK_CLOUD * 1.1
	tint.a = 1.0
	var x := VIEW.position.x - 200.0
	while x < VIEW.end.x:
		on.draw_set_transform(Vector2(x, under + 60.0), 0.0, Vector2(1.0, -1.0))
		on.draw_texture_rect(_art["cloud_sea"], Rect2(0.0, 0.0, SEA.x + 0.5, SEA.y), false, tint)
		x += SEA.x
	on.draw_set_transform(Vector2.ZERO)


## 電梯貼著上去的那棟樓與軌道。在雲裡只剩淡淡的影子。
func _draw_wall(on: Node2D) -> void:
	var inside := smoothstep(0.0, 0.08, _through()) * (1.0 - smoothstep(0.9, 1.0, _through()))
	var tint := Color(1.25, 1.35, 1.5).lerp(Color(1.7, 1.36, 1.05), smoothstep(0.9, 1.0, _through()))
	tint.a = 1.0 - 0.72 * inside
	var first := floori((_height - (VIEW.end.y - FLOOR)) / WALL_SIZE.y)
	for i in ceili(VIEW.size.y / WALL_SIZE.y) + 2:
		var story := first + i
		var y := FLOOR + _height - (story + 1) * WALL_SIZE.y
		for column in 2:
			on.draw_texture_rect(_art[WALL_ORDER[posmod(story + column * 4, WALL_ORDER.size())]], Rect2(_left - 6.0 - WALL_SIZE.x * (column + 1), y, WALL_SIZE.x + 0.3, WALL_SIZE.y + 0.3), false, tint)
		on.draw_rect(Rect2(_left - 8.0, y + 30.0, 10.0, 4.0), Color(0.09, 0.1, 0.12) * tint)
	for x: float in [_left - 6.0, _left - 1.5]:
		on.draw_rect(Rect2(x, VIEW.position.y, 2.0, VIEW.size.y), Color(0.12, 0.135, 0.16) * tint)
		on.draw_rect(Rect2(x, VIEW.position.y, 0.6, VIEW.size.y), Color(0.42, 0.47, 0.54) * tint)
	on.draw_rect(Rect2(_left + LIFT.x * 0.5 - 1.0, VIEW.position.y, 2.0, FLOOR - LIFT_FLOOR - VIEW.position.y + 2.0), Color(0.07, 0.08, 0.1))


func _draw_front() -> void:
	_front.draw_texture_rect(_art["lift_front"], Rect2(Vector2(_left, FLOOR - LIFT_FLOOR), LIFT), false)
	if _through() <= 0.0:
		_rain_on(_front, 500, 26, 1.5, Color(0.72, 0.82, 0.94, 0.34))
	elif _through() < 1.0:   # 雲絲貼著玻璃刷過去
		for i in 7:
			var y := fposmod(_height * 1.7 + i * 97.0, VIEW.size.y + 80.0) + VIEW.position.y - 40.0
			var wide := 180.0 + 70.0 * float(i % 3)
			_front.draw_texture_rect(LightKit.soft_texture(), Rect2(-40.0 + float((i * 173) % 560), y, wide, 34.0), false, Color(DARK_CLOUD.lerp(PALE_CLOUD, _through()) * 1.15, 0.34))


## 雨絲：電梯往上走，看起來落得更快、更直。
func _rain_on(on: Node2D, from: int, count: int, size: float, tint: Color) -> void:
	var rise := (_height - AreaFilm.sample(_spec["ride"], 1, _time - 0.05)) / 0.05
	var fall := Vector2(-70.0, 520.0 + rise) * size
	for i in range(from, from + count):
		var phase := _hash(i) + _time * fall.y / VIEW.size.y * (0.85 + 0.3 * _hash(i + 900))
		var at := Vector2(VIEW.position.x + _hash(i * 3 + floori(phase) * 7) * (VIEW.size.x + 80.0), VIEW.position.y + fposmod(phase, 1.0) * VIEW.size.y)
		on.draw_line(at, at + fall * 0.03, tint, 0.8 * size)


static func _hash(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + 4.1414) * 43758.5453, 1.0)


## 會加亮的：雨裡是車廂的頂燈，出了雲是太陽、斜照進來的光、剛衝出來那一下。
func _draw_shine() -> void:
	var rain := 1.0 - smoothstep(0.7, 1.0, _through())
	if rain > 0.0:
		_shine.draw_texture_rect(LightKit.soft_texture(), Rect2(_left - 26.0, FLOOR - LIFT_FLOOR - 24.0, LIFT.x + 52.0, 130.0), false, Color(1.0, 0.78, 0.5, 0.16 * rain))
	var since := _time - _out_at
	if since < -0.4:
		return
	var up := smoothstep(-0.4, 0.5, since)
	_shine.draw_texture_rect(LightKit.soft_texture(), Rect2(SUN - Vector2(150.0, 150.0), Vector2(300.0, 300.0)), false, Color(1.0, 0.82, 0.56, 0.3 * up))
	for i in 4:
		var aim := deg_to_rad(118.0 + i * 13.0 + sin(_time * 0.4 + i) * 1.5)
		var wide := deg_to_rad(1.6 + 1.1 * float(i % 2))
		var glow := Color(1.0, 0.84, 0.6, (0.09 if i % 2 == 0 else 0.055) * up)
		var gone := Color(glow, 0.0)
		_shine.draw_polygon([SUN, SUN + Vector2.from_angle(aim - wide) * 420.0, SUN + Vector2.from_angle(aim + wide) * 420.0], [glow, gone, gone])
	if since > 0.0:
		_shine.draw_rect(VIEW, Color(1.0, 0.85, 0.62, 0.2 * pow(maxf(0.0, 1.0 - since / FLASH), 2.0)))
