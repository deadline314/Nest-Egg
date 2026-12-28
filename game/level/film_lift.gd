class_name FilmLift
extends Node2D
## 進場短片裡搭玻璃電梯上來的一段（NE-638 玻璃邊緣）：從頭到尾是同一趟，中間不換景。
## 雨裡的城市往下沉、整片雲從頭上壓下來、衝出雲頂看到太陽。出了雲，後面就是關卡自己的天空和城市；
## 鏡頭、電梯和她一起從關卡底下升上來，平台從上面下來，電梯鑽進樓裡，停好開門，她就站在平常進來的門裡。
## 她的身體一直站在門口，降下去的只有看得到的樣子。
## 全部照短片的秒數算。資料：{ride [[秒, 升到多高], …], cloud [雲底, 雲頂] 的高度, doors 門幾秒打開}

const ART := "res://art/environment/scene_props/film/"
const BACKDROP := "res://art/environment/backdrop/"
const WALL := "res://art/environment/facades/street_tower_b%d.png"
const FLOOR := 320.0                       ## 關卡的地面
const VIEW := Rect2(-190, 30, 890, 390)     ## 短片的鏡頭看得到的範圍都要蓋住
## 出了雲之後，鏡頭離平常的位置最多低這麼多：要低到還看不見平台。
const DEEP := 900.0
const LIFT := Vector2(84.0, 112.0)
const LIFT_FLOOR := 102.0                  ## 廂底在圖上多低
const WALL_SIZE := Vector2(64.0, 72.0)
const WALL_ORDER: Array[int] = [0, 2, 3, 1, 4, 3, 0, 4, 2]
const CLOUD := "glass_edge_bank_near"     ## 和關卡腳下的雲海同一張
const SEA := Vector2(964.0, 160.0)
const CLOUD_BODY := Color(0.27, 0.33, 0.43)  ## 那張雲最底下的顏色
## 雲從底到頂疊幾層；同一層左右錯開，看不出是同一張圖。
const DECKS := 26
const DECK_SPEED := 1.25
## 雲頂的幾片雲海：[離地多高, 跟著電梯往下退多快, 左右錯開, 縮放]
const SEAS: Array = [[62.0, 0.42, 90.0, 0.62], [66.0, 0.5, 300.0, 0.85], [70.0, 0.62, 0.0, 1.2], [150.0, 0.76, 420.0, 1.1], [235.0, 0.9, 760.0, 1.2], [320.0, 1.05, 180.0, 1.3]]
const DARK_CLOUD := Color(0.3, 0.33, 0.37)
const PALE_CLOUD := Color(0.8, 0.78, 0.76)
const SUNNY := Color(1.04, 0.95, 0.88)
const RAIN_SKY := Color(0.17, 0.2, 0.225)
const HER_IN_RAIN := Color(0.62, 0.7, 0.86)
const SUN_IN_SKY := Vector2(0.258, 0.337)  ## 太陽在天空那張圖的哪裡
const SLAB_UNDER := 384.0                  ## 平台的底面（關卡最下緣）
const PIER := Rect2(436.0, 398.0, 128.0, 1000.0)
## 全部排在關卡的牆後面：電梯上到平台時，自然被地板和牆擋住。
const HER_Z := WorldLayers.BACK_WALL - 2 - WorldLayers.CHARACTER_MAX_Z
const SCENE_Z := HER_Z + WorldLayers.CHARACTER_MIN_Z - 1
const FRONT_Z := WorldLayers.BACK_WALL - 1
const DROPS := 70
const SILL_OVER := 2.0                     ## 鞋底比門檻再高一點
const TOE_ROOM := 3.0                      ## 往左站一點，前腳的鞋尖才收在門板後面
const OFF_SCREEN := 60.0                   ## 她離開畫面左邊這麼遠（像素）才算看不到
const FLASH := 1.1                         ## 衝出雲頂那一下的亮，幾秒退掉

var _spec: Dictionary
var _level: Level
var _time := 0.0
var _height := 0.0
var _left := 0.0
var _out_at := 0.0
var _top := 0.0      ## 升到多高就是關卡
var _drop := 0.0     ## 鏡頭、電梯和她現在比平常低多少
var _sun := Vector2.ZERO
var _portal: Portal
var _arrived := false
var _sill := 0.0      ## 停好之後她站在電梯的地板上，比門外的地面高這麼多；發光的鞋底才不會露在門板前面
var _seen_off := false   ## 門開過之後鏡頭看風景去了：她已經踩回平常的地面
var _scene: Node2D
var _front: Node2D
var _shine: Node2D
var _art := {}
var _rain: AudioStreamPlayer
var _sight := Node2D.new()   ## 她在看的地方：先是外面的城市，出了雲頂是太陽
var _wind: AudioStreamPlayer


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "lift 要是物件"
	var wrong := AreaFilm._rows_problem(raw.get("ride"), 2, AreaFilm.LENGTH_MAX)
	if wrong != "" or (raw["ride"] as Array).size() < 2:
		return "lift 的 ride %s" % (wrong if wrong != "" else "至少要兩筆")
	if not raw.get("cloud") is Array or not AreaFilm._numbers(raw["cloud"], 2) or raw["cloud"][0] >= raw["cloud"][1]:
		return "lift 的 cloud 要有頭尾兩個數字"
	if not (raw.get("doors") is float or raw.get("doors") is int) or float(raw["doors"]) < float(raw["ride"][-1][0]):
		return "lift 的 doors 要是秒數，而且在電梯停住之後"
	return ""


static func attach(level: Level, spec: Dictionary, portal: Portal) -> FilmLift:
	var lift := FilmLift.new()
	lift.name = "FilmLift"
	lift._spec = spec
	lift._level = level
	lift._portal = portal
	level.add_child(lift)
	return lift


func _ready() -> void:
	if _portal != null:
		_portal.close_door(true)   # 還在底下往上升：門到了才開
		_portal.leaks = false
	_level.player.set_light_share(0.0)
	_left = _level.player.global_position.x - LIFT.x * 0.5
	for picture: String in ["lift_back", "lift_front"]:
		_art[picture] = LitTextures.load_texture(ART + picture + ".png")
	for picture: String in ["sky_haze", "far_skyline_steel", "mid_buildings_steel", CLOUD]:
		_art[picture] = LitTextures.load_texture(BACKDROP + picture + ".webp")
	for i in 5:
		_art[i] = LitTextures.load_texture(WALL % i)
	var step := 0.0
	while step < 20.0 and AreaFilm.sample(_spec["ride"], 1, step) < _spec["cloud"][1]:
		step += 0.05
	_out_at = step
	_top = _spec["ride"][-1][1]
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_level.camera.limit_enabled = false  # 電梯外面那棟樓和平台底下都在關卡外
	add_child(_sight)
	_scene = _canvas(_draw_scene, LightKit.emissive_material(), SCENE_Z)
	_front = _canvas(_draw_front, LightKit.emissive_material(), FRONT_Z)
	_shine = _canvas(_draw_shine, LightKit.additive_emissive_material(), FRONT_Z)
	_level.show_foreground(false)
	_level.player.z_index = HER_Z
	_rain = _loop(&"amb_rain_window")
	_wind = _loop(&"amb_wind")


func _canvas(how: Callable, with: Material, layer: int) -> Node2D:
	var node := Node2D.new()
	node.material = with
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	node.z_as_relative = false
	node.z_index = layer
	node.draw.connect(how)
	add_child(node)
	return node


func _loop(id: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = Ambience.BUS
	player.stream = Sfx.bank().variants(id)[0] as AudioStream
	player.volume_db = -60.0
	add_child(player)
	player.play()
	return player


## 鏡頭要跟著低多少。
func drop() -> float:
	return _drop


## 在雲裡多深：0 還在雨裡，1 出了雲頂。
func _through() -> float:
	return clampf(inverse_lerp(float(_spec["cloud"][0]), float(_spec["cloud"][1]), _height), 0.0, 1.0)


func show_at(time: float) -> void:
	_time = time
	_height = AreaFilm.sample(_spec["ride"], 1, time)
	_drop = clampf(_top - _height, 0.0, DEEP)
	position.y = _drop
	var player := _level.player
	_seen_off = _seen_off or _arrived and player.get_global_transform_with_canvas().origin.x < -OFF_SCREEN
	var in_car := _drop == 0.0 and not _seen_off and _portal != null   # 停好就站上去，那時候還在牆後面
	_sill = maxf(0.0, player.global_position.y - _portal.sill_y() + SILL_OVER) if in_car else 0.0
	player.show_lower(_drop - _sill, -TOE_ROOM if in_car else 0.0)
	player.modulate = Color.WHITE.lerp(HER_IN_RAIN, 1.0 - smoothstep(0.75, 1.0, _through()))
	var sun := _level.sun_at(SUN_IN_SKY)
	_sun = to_local(sun) if sun.is_finite() else Vector2(330.0, 138.0)
	if not _arrived:
		_sight.position = (player.global_position + Vector2(260.0, -10.0)).lerp(_sun, smoothstep(0.1, 1.4, time - _out_at))
	if not player.gun_lowered:
		player.gun_lowered = true
		player.set_watching(true, _sight)
	_rain.volume_db = linear_to_db(maxf(0.001, 1.0 - smoothstep(0.0, 0.25, _through())))
	_wind.volume_db = linear_to_db(maxf(0.001, smoothstep(0.1, 0.6, _through()) * 0.7 * (1.0 - smoothstep(_spec["doors"] - 1.5, _spec["doors"], time))))
	if not _arrived and time >= float(_spec["doors"]):
		_arrive()
	player.set_light_share(_light_share())
	for node: Node2D in [_scene, _front, _shine]:
		node.queue_redraw()


## 電梯停好：她回到平常的圖層，只有門板提到她前面，門往兩邊滑開就看得到她。
func _arrive() -> void:
	_arrived = true
	_level.player.z_index = WorldLayers.PLAYER_Z
	if _portal == null:
		return
	_raise_leaves(true)
	_portal.open_door()


## 她的光透得出多少：門沒開是 0，之後跟著門縫變寬。
func _light_share() -> float:
	if not _arrived:
		return 0.0
	return _portal.door_openness() if _portal != null else 1.0


func _raise_leaves(on: bool) -> void:
	for leaf: NodePath in [^"DoorLeaf", ^"DoorLeafPair"]:
		var node := _portal.get_node_or_null(leaf) as CanvasItem
		if node != null:
			node.z_as_relative = not on
			node.z_index = WorldLayers.FRONT_PROPS if on else 0


func done() -> void:
	if is_instance_valid(_level) and is_instance_valid(_level.camera):
		_level.camera.limit_enabled = true
		_level.show_foreground(true)
	if is_instance_valid(_level) and is_instance_valid(_level.player):
		_level.player.modulate = Color.WHITE
		_level.player.gun_lowered = false
		_level.player.z_index = WorldLayers.PLAYER_Z
		_level.player.show_lower(0.0)
		_level.player.set_light_share(1.0)
	if is_instance_valid(_portal):
		_raise_leaves(false)
		_portal.leaks = true
		_portal.close_door()
	queue_free()


func _draw_scene() -> void:
	var on := _scene
	var bottom: float = _spec["cloud"][0]
	var above := _height > lerpf(bottom, _spec["cloud"][1], 0.5)
	if not above:   # 出了雲就是關卡自己的天空和城市
		on.draw_rect(VIEW, RAIN_SKY)
		on.draw_texture_rect_region(_art["sky_haze"], Rect2(VIEW.position + Vector2(0.0, _height * 0.012), VIEW.size), Rect2(700, 260, 1400, 536), Color(0.8, 0.86, 0.95))
		_city(on, "far_skyline_steel", 392.0 + _height * 0.075, Color(1.5, 1.65, 1.85), 60.0)
		on.draw_rect(VIEW, Color(RAIN_SKY, 0.35))
		_city(on, "mid_buildings_steel", 420.0 + _height * 0.17, Color(1.15, 1.25, 1.4), 330.0)
		_rain_on(on, 0, DROPS, 0.8, Color(0.6, 0.7, 0.82, 0.3))
	_draw_clouds(on)
	if above:
		_draw_under(on)
	_draw_wall(on)
	on.draw_texture_rect(_art["lift_back"], Rect2(Vector2(_left, FLOOR - LIFT_FLOOR), LIFT), false)


func _city(on: Node2D, picture: String, bottom: float, tint: Color, from: float) -> void:
	var city: Texture2D = _art[picture]
	var size := city.get_size() / city.get_width() * 900.0
	if bottom - size.y < VIEW.end.y:
		on.draw_texture_rect(city, Rect2(Vector2(-from, bottom - size.y), size), false, tint)


## 一層層雲往下過去：每一層都是實心的，蓋住它下面的東西，直到雲底為止。雲頂那幾片退得慢，最後變成腳下的雲海。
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
			on.draw_texture_rect(_art[CLOUD], Rect2(x, top, tile.x + 0.5, tile.y), false, tint)
			x += tile.x
	var fill := Rect2(VIEW.position.x, maxf(solid, VIEW.position.y), VIEW.size.x, 0.0)
	fill.end.y = minf(VIEW.end.y, under)
	if fill.size.y > 0.0:
		on.draw_rect(fill, CLOUD_BODY * tint)


## 雲底：同一條雲倒過來。
func _bottom(on: Node2D, under: float) -> void:
	var tint := DARK_CLOUD * 1.1
	tint.a = 1.0
	var x := VIEW.position.x - 200.0
	while x < VIEW.end.x:
		on.draw_set_transform(Vector2(x, under + 60.0), 0.0, Vector2(1.0, -1.0))
		on.draw_texture_rect(_art[CLOUD], Rect2(0.0, 0.0, SEA.x + 0.5, SEA.y), false, tint)
		x += SEA.x
	on.draw_set_transform(Vector2.ZERO)


## 平台底下：一排鋼樑、從這棟樓撐出去的斜撐，和遠一點撐著它的另一棟樓。跟著關卡一起從上面下來。
func _draw_under(on: Node2D) -> void:
	var y := SLAB_UNDER - 5.0 - _drop   # 往上疊一點，和地面底部之間才不會漏光
	if y > VIEW.end.y or y + PIER.size.y < VIEW.position.y:
		return
	var tint := Color(1.7, 1.36, 1.05)
	for column in 2:
		for story in ceili(PIER.size.y / WALL_SIZE.y):
			on.draw_texture_rect(_art[WALL_ORDER[(story * 2 + column * 5) % WALL_ORDER.size()]], Rect2(Vector2(PIER.position.x + WALL_SIZE.x * column, y + 14.0 + story * WALL_SIZE.y), WALL_SIZE + Vector2(0.3, 0.3)), false, Color(tint * 0.8, 1.0))
	var steel := Color(0.16, 0.13, 0.125)
	var lit := Color(0.62, 0.42, 0.28)
	for foot: float in [96.0, 168.0]:
		var from := Vector2(8.0, y + foot)
		var to := Vector2(foot * 1.7, y + 10.0)
		on.draw_line(from, to, steel, 7.0, true)
		on.draw_line(from + Vector2(2.0, 3.0), to + Vector2(2.0, 3.0), lit * 0.7, 1.0, true)
	on.draw_rect(Rect2(0.0, y - 1.0, VIEW.end.x, 15.0), steel)
	on.draw_rect(Rect2(0.0, y + 12.6, VIEW.end.x, 1.4), lit)
	var x := 24.0
	while x < VIEW.end.x:
		on.draw_rect(Rect2(x, y + 1.0, 2.0, 11.0), Color(0.1, 0.085, 0.085))
		x += 48.0
	on.draw_rect(Rect2(_left - 3.0, y - 1.0, LIFT.x + 6.0, 15.4), Color(0.035, 0.03, 0.035))   # 電梯井口


## 電梯貼著上去的那棟樓與軌道。在雲裡只剩淡淡的影子。
func _draw_wall(on: Node2D) -> void:
	var inside := smoothstep(0.0, 0.08, _through()) * (1.0 - smoothstep(0.9, 1.0, _through()))
	var tint := Color(1.25, 1.35, 1.5).lerp(Color(1.7, 1.36, 1.05), smoothstep(0.9, 1.0, _through()))
	tint.a = 1.0 - 0.72 * inside
	var first := floori((_height - (VIEW.end.y - FLOOR)) / WALL_SIZE.y)
	for i in ceili(VIEW.size.y / WALL_SIZE.y) + 2:
		var story := first + i
		var y := FLOOR + _height - (story + 1) * WALL_SIZE.y
		for column in 3:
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
	_shine.draw_texture_rect(LightKit.soft_texture(), Rect2(_sun - Vector2(150.0, 150.0), Vector2(300.0, 300.0)), false, Color(1.0, 0.82, 0.56, 0.3 * up))
	for i in 4:
		var aim := deg_to_rad(118.0 + i * 13.0 + sin(_time * 0.4 + i) * 1.5)
		var wide := deg_to_rad(1.6 + 1.1 * float(i % 2))
		var glow := Color(1.0, 0.84, 0.6, (0.09 if i % 2 == 0 else 0.055) * up)
		var gone := Color(glow, 0.0)
		_shine.draw_polygon([_sun, _sun + Vector2.from_angle(aim - wide) * 420.0, _sun + Vector2.from_angle(aim + wide) * 420.0], [glow, gone, gone])
	if since > 0.0:
		_shine.draw_rect(VIEW, Color(1.0, 0.85, 0.62, 0.2 * pow(maxf(0.0, 1.0 - since / FLASH), 2.0)))
