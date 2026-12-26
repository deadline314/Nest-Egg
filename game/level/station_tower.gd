class_name StationTower
extends Node2D
## 港區廣場看得到的廣播塔，和它帶動的喇叭（NE-638）：廣場的喇叭桿，以及後面屋頂上的幾支。喇叭有電時紅燈亮著。
## 進場短片照秒數推它（show_at）：喇叭都沒電；閃電打中塔頂，電從塔沿著屋頂一支一支傳過來，喇叭念出名字，念到一半又沒聲音。
## 平常打雷時，有時會打在塔上，廣場的喇叭跟著沙一聲，把號角裡的雨水震出來。
## 資料：{roofs [欄, …] 屋頂上的喇叭, roofline 屋頂在第幾列, strike 第幾秒打中, wake [秒, 秒] 從塔傳到廣場,
##   words [秒, …] 念名字的時刻, cut 第幾秒斷掉}

const TOWER := "res://art/environment/backdrop/broadcast_tower.png"
const POLE_ID := &"harbor_plaza__loudspeaker_pole"
const POLE := "res://art/environment/scene_props/harbor_plaza/harbor_plaza__loudspeaker_pole.png"
const TILE := 16.0
const POLE_SIZE := Vector2(22.9, 108.0)
const POLE_LAMP := Vector2(14.6, 9.6)                ## 桿子上那顆紅燈
const HORNS: Array[Array] = [[Vector2(1.6, 4.2), -1.0], [Vector2(2.4, 12.6), -1.0], [Vector2(21.4, 4.8), 1.0], [Vector2(21.4, 13.8), 1.0]]
const ROOF_SIZE := 0.42                              ## 屋頂上的喇叭在後面，看起來比較小
const ROOF_SHOWS := 20.0                             ## 露出屋頂多高
const ROOF_TINT := Color(0.42, 0.46, 0.56)
const LIT := Color(1.0, 0.16, 0.12)
const POLE_GLOW := Color(1.0, 0.62, 0.55)
const POLE_REACH := 64.0
const POLE_ENERGY := 0.8
const CHANNEL := Color(0.8, 0.88, 1.0)
const TALL := 260.0                                  ## 閃電從塔頂往上畫多高
const TURNS := 5                                     ## 折幾輪，愈多愈碎
const DARK := 0.9                                    ## 被打中之後塔上的燈暗多久
const DROPS := 9
const DROP_LIFE := 0.55
const FALL := 260.0

var _spec: Dictionary
var _level: Level
var _lamps: Array[Dictionary] = []                   ## 從塔往廣場排：{at, size, wake}
var _pole := Vector2.ZERO                           ## 廣場那支喇叭桿的左上角
var _pole_own: CanvasItem                            ## 桿子圖上自己的小燈
var _glow: Node2D
var _drops: Node2D
var _pole_light: PointLight2D                       ## 那顆紅燈照在號角上的光
var _bolt: Node2D                                    ## 掛在塔那一層背景底下，跟著它動
var _tower_lamps: CanvasItem
var _top := Vector2.ZERO
var _branches: Array[PackedVector2Array] = []
var _filming := false
var _time := 0.0
var _struck := -1.0                                  ## 打中之後幾秒；負的＝沒有
var _shaken := -1.0
var _strength := 1.0
var _said := 0
var _was_level := 0.0


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "tower 要是物件"
	if not raw.get("wake") is Array or not AreaFilm._numbers(raw["wake"], 2):
		return "tower 的 wake 要是兩個數字"
	for key: String in ["roofs", "words"]:
		if not raw.get(key) is Array or raw[key].is_empty() or not AreaFilm._numbers(raw[key], raw[key].size()):
			return "tower 的 %s 要是幾個數字" % key
	for key: String in ["roofline", "strike", "cut"]:
		if not raw.get(key) is float or float(raw[key]) <= 0.0:
			return "tower 要有 %s（大於 0 的數字）" % key
	if raw["strike"] >= raw["wake"][0] or raw["wake"][0] >= raw["wake"][1] or raw["wake"][1] >= raw["words"][0] or raw["words"][-1] >= raw["cut"]:
		return "tower 的順序要是 strike、wake、words、cut"
	return ""


static func install(level: Level, spec: Dictionary) -> StationTower:
	var there := level.get_node_or_null(^"StationTower") as StationTower
	if there != null:
		return there
	var tower := StationTower.new()
	tower.name = "StationTower"
	tower._spec = spec
	tower._level = level
	level.add_child(tower)
	return tower


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.BACK_WALL - 1              # 屋頂上的喇叭在樓的後面，只露出上半截
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var post := PropNode.find(get_tree(), POLE_ID)
	if post == null:
		push_error("[StationTower] %s 沒有擺 %s" % [_level.data.id, POLE_ID])
	else:
		_pole = post.home
		_pole_own = post._glow_sprite
	var roofs: Array = _spec["roofs"].duplicate()
	roofs.sort_custom(func(a: float, b: float) -> bool: return absf(a * TILE - _pole.x) > absf(b * TILE - _pole.x))   # 遠的先有電，最後才到廣場
	for i in roofs.size():
		var at := Vector2(float(roofs[i]) * TILE, float(_spec["roofline"]) * TILE - ROOF_SHOWS)
		_lamps.append({"at": at + POLE_LAMP * ROOF_SIZE, "size": 0.7, "wake": lerpf(_spec["wake"][0], _spec["wake"][1], float(i) / roofs.size())})
	_lamps.append({"at": _pole + POLE_LAMP, "size": 1.0, "wake": float(_spec["wake"][1])})
	_glow = _add_layer(_draw_lamps, LightKit.additive_emissive_material())
	_drops = _add_layer(_draw_drops, null)
	_pole_light = LightKit.create_point_light(POLE_GLOW, POLE_REACH, 0.0, false, false)
	_pole_light.position = _pole + POLE_LAMP
	add_child(_pole_light)
	_bolt = Node2D.new()
	_bolt.material = LightKit.additive_emissive_material()
	_bolt.draw.connect(_draw_bolt)
	_find_tower()
	rest()


func _add_layer(drawer: Callable, look: Material) -> Node2D:
	var layer := Node2D.new()
	layer.z_as_relative = false
	layer.z_index = WorldLayers.ABOVE_CHARACTERS
	layer.material = look
	layer.draw.connect(drawer)
	add_child(layer)
	return layer


func _find_tower() -> void:
	for node in _level.find_children("*", "Parallax2D", true, false):
		var picture := node.get_child(0) as Sprite2D if node.get_child_count() > 0 else null
		if picture != null and picture.texture != null and picture.texture.resource_path == TOWER:
			_top = picture.position + Vector2(picture.texture.get_width() * 0.5, 24.0) * picture.scale
			if node.get_child_count() > 1:
				_tower_lamps = node.get_child(1) as CanvasItem
			node.add_child(_bolt)
			return
	push_error("[StationTower] %s 的背景沒有 %s，閃電不畫" % [_level.data.id, TOWER])
	add_child(_bolt)
	_bolt.visible = false


func rest() -> void:
	_filming = false
	_time = INF
	_refresh()


func show_at(time: float, delta: float) -> void:
	if not _filming:
		_filming = true
		_said = 0
	_time = time
	if _struck < 0.0 and time >= float(_spec["strike"]) and _said == 0:
		_said = 1
		_level.strike_on_cue()
		_hit()
	while _said > 0 and _said <= _spec["words"].size() and time >= float(_spec["words"][_said - 1]):
		_said += 1
		_shaken = 0.0
		_strength = 1.0
	_advance(delta)


func _process(delta: float) -> void:
	if _filming:
		return
	var level := _level.lightning_level()
	if level > 0.0 and _was_level == 0.0 and randf() < 0.5:
		strike()
	_was_level = level
	if _struck >= 0.0 or _shaken >= 0.0:
		_advance(delta)


## 平常的一次：天空亮的同時打在塔上，喇叭沙一聲。
func strike() -> void:
	_hit()
	_shaken = 0.0
	_strength = 0.5
	if absf(_level.player.global_position.x - _pole.x) < 420.0:
		Sfx.play(&"radio_on", -10.0, 0.05, 0, 0.8)


func _hit() -> void:
	_struck = 0.0
	_branches.clear()
	var from := _top + Vector2(randf_range(-70.0, 70.0), -TALL)
	var main := _jagged(from, _top, 0.2)
	_branches.append(main)
	for i in 4:
		var start := int(main.size() * randf_range(0.2, 0.75))
		var out := main[start] + Vector2(randf_range(24.0, 70.0) * (1.0 if randf() < 0.5 else -1.0), randf_range(34.0, 80.0))
		_branches.append(_jagged(main[start], out, 0.24))


static func _jagged(from: Vector2, to: Vector2, sway: float) -> PackedVector2Array:
	var points := PackedVector2Array([from, to])
	for turn in TURNS:
		var finer := PackedVector2Array()
		for i in points.size() - 1:
			var side := (points[i + 1] - points[i]).orthogonal()
			finer.append(points[i])
			finer.append((points[i] + points[i + 1]) * 0.5 + side * randf_range(-sway, sway))
		finer.append(points[-1])
		points = finer
	return points


func _advance(delta: float) -> void:
	if _struck >= 0.0:
		_struck += delta
		if _struck > DARK + 0.4:
			_struck = -1.0
	if _shaken >= 0.0:
		_shaken += delta
		if _shaken > DROP_LIFE:
			_shaken = -1.0
	_refresh()


func _refresh() -> void:
	if is_instance_valid(_tower_lamps):
		_tower_lamps.modulate.a = 1.0 if _struck < 0.0 else smoothstep(DARK, DARK + 0.35, _struck)
	_pole_light.energy = POLE_ENERGY * _power(_lamps[-1])
	if is_instance_valid(_pole_own):
		_pole_own.modulate.a = _power(_lamps[-1])
	for layer: Node2D in [_glow, _drops, _bolt]:
		if is_instance_valid(layer):
			layer.queue_redraw()


## 這一支現在有沒有電（0～1）。
func _power(lamp: Dictionary) -> float:
	if _time > 1000.0:
		return 1.0
	return smoothstep(0.0, 0.12, _time - float(lamp["wake"])) * (1.0 - smoothstep(0.0, 0.5, _time - float(_spec["cut"])))


func _draw() -> void:
	var art := LitTextures.load_texture(POLE)
	var shown := Vector2(1.0, ROOF_SHOWS / (POLE_SIZE.y * ROOF_SIZE))
	for column: float in _spec["roofs"]:
		draw_texture_rect_region(art, Rect2(column * TILE, float(_spec["roofline"]) * TILE - ROOF_SHOWS, POLE_SIZE.x * ROOF_SIZE, ROOF_SHOWS + 6.0),
				Rect2(Vector2.ZERO, art.get_size() * Vector2(1.0, (ROOF_SHOWS + 6.0) / ROOF_SHOWS * shown.y)), ROOF_TINT)


func _draw_lamps() -> void:
	for lamp in _lamps:
		var power := _power(lamp)
		if power <= 0.0:
			continue
		for row: Array in [[5.5, 0.16], [1.6, 1.0]]:
			var reach := float(row[0]) * float(lamp["size"])
			_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(lamp["at"] - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false, Color(LIT, float(row[1]) * power))


## 每念一個字，號角口的雨水被震出來。
func _draw_drops() -> void:
	if _shaken < 0.0:
		return
	var left := 1.0 - _shaken / DROP_LIFE
	for horn in HORNS:
		for i in DROPS:
			var own := absf(sin(float(i) * 12.9 + (horn[0] as Vector2).y * 3.1))
			var speed := Vector2(float(horn[1]) * (26.0 + 62.0 * own), -34.0 + 46.0 * fposmod(own * 7.7, 1.0)) * _strength
			var at: Vector2 = _pole + horn[0] + Vector2(0.0, 3.4 * (fposmod(own * 5.3, 1.0) - 0.5)) + speed * _shaken + Vector2(0.0, FALL * 0.5 * _shaken * _shaken)
			var now := speed + Vector2(0.0, FALL * _shaken)
			_drops.draw_line(at, at - now * 0.018, Color(0.72, 0.8, 0.9, 0.75 * left), 0.55)


func _draw_bolt() -> void:
	if _struck < 0.0 or _branches.is_empty():
		return
	var bright := _level.lightning_level()
	if bright <= 0.0:
		return
	for i in _branches.size():
		var share := 1.0 if i == 0 else 0.45
		_bolt.draw_polyline(_branches[i], Color(CHANNEL, 0.1 * bright * share), 7.0 * share)
		_bolt.draw_polyline(_branches[i], Color(CHANNEL, 0.22 * bright * share), 3.2 * share)
		_bolt.draw_polyline(_branches[i], LightKit.glow(Color(CHANNEL, bright * share), 1.15), 1.1 * share, true)
	_bolt.draw_texture_rect(LightKit.soft_texture(), Rect2(_top - Vector2.ONE * 26.0, Vector2.ONE * 52.0), false, Color(CHANNEL, 0.22 * bright))
