class_name PumpSump
extends Node2D
## 泵室的集水槽（NE-638）：牆上的大葉輪與槽裡的水。平常就在關卡裡：水是滿的，轉過排水輪（flag）之後葉輪轉起來、水降到低線。
## 進場短片照秒數推它（show_at），演完回到平常的樣子（rest）。
## 資料：{rotor [格, 格] 葉輪中心, pit [格, 格] 槽的左右, floor 槽底在第幾列, brim 地面在第幾列, full 與 low 水面在第幾列, flag,
##   ride [[秒, 水面第幾列, 葉輪前抬高多少, 水多亂, 每秒轉幾圈, 燈多亮], …], trip 第幾秒漏電跳掉, panel [格, 格] 電從哪裡下來,
##   back [秒, 秒] 倒灌的浪從左邊推到右邊}

const WATER := preload("res://game/level/pump_sump_water.gd")
const ART := "res://art/environment/scene_props/film/pump_%s.png"
const TILE := 16.0
const SIZE := 148.0
const LAMP := Vector2(0.0, -58.0)          ## 照著葉輪的那盞燈
const WARM := Color(1.0, 0.86, 0.66)
const REST_LIGHT := 0.4
const DRAIN_TIME := 3.6                    ## 玩家轉開排水輪，水幾秒降到低線
const SPIN := 1.1
const ARC := Color(0.55, 0.9, 1.0)
const ARC_TIME := 1.15                     ## 電在水面上跑多久
const ARC_EVERY := 0.05

var _spec: Dictionary
var _water: WATER
var _turn := 0.4
var _speed := 0.0
var _row := 0.0
var _filming := false
var _arc_in := 0.0
var _pit := Vector2.ZERO
var _middle := Vector2.ZERO
var _rotor: Sprite2D
var _light: PointLight2D
var _bulb: Node2D
var _screen: VisibleOnScreenNotifier2D
var _hum: AudioStreamPlayer2D


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "pump 要是物件"
	for key: String in ["rotor", "pit", "panel", "back"]:
		if not raw.get(key) is Array or not AreaFilm._numbers(raw[key], 2):
			return "pump 的 %s 要是兩個數字" % key
	for key: String in ["floor", "brim", "full", "low", "trip"]:
		if not raw.get(key) is float:
			return "pump 要有 %s（數字）" % key
	if not raw.get("flag") is String:
		return "pump 要有 flag"
	var wrong := AreaFilm._rows_problem(raw.get("ride"), 6, AreaFilm.LENGTH_MAX)
	return "pump 的 ride %s" % wrong if wrong != "" else "" if not (raw["ride"] as Array).is_empty() else "pump 的 ride 不能是空的"


## 這一關只有一個；短片和平常用的是同一個。
static func install(level: Level, spec: Dictionary) -> PumpSump:
	var there := level.get_node_or_null(^"PumpSump") as PumpSump
	if there != null:
		return there
	var sump := PumpSump.new()
	sump.name = "PumpSump"
	sump._spec = spec
	level.add_child(sump)
	return sump


func _ready() -> void:
	_pit = Vector2(_spec["pit"][0], _spec["pit"][1]) * TILE
	_middle = Vector2(_spec["rotor"][0], _spec["rotor"][1]) * TILE
	var wheel := _layer(WorldLayers.DECOR)
	_picture(wheel, "throat")
	_rotor = _picture(wheel, "rotor")
	_picture(wheel, "ring")
	_bulb = Node2D.new()
	_bulb.position = _middle
	_bulb.material = LightKit.additive_emissive_material()
	_bulb.draw.connect(_draw_bulb)
	wheel.add_child(_bulb)
	_light = LightKit.create_point_light(WARM, 190.0, REST_LIGHT, false, false)
	_light.position = _middle + LAMP
	add_child(_light)
	_water = WATER.new()
	_water.view = _pit
	_water.middle = _middle.x
	_water.floor_y = float(_spec["floor"]) * TILE
	_water.brim = float(_spec["brim"]) * TILE
	_water.above = 14.0
	_water.surface = 6.0
	_water.swell = 0.6
	_water.sight = 2.4
	_water.daylight = 0.95
	add_child(_water)
	_water.setup(_layer(WorldLayers.TERRAIN + 1), _layer(WorldLayers.ABOVE_CHARACTERS))
	_screen = VisibleOnScreenNotifier2D.new()
	_screen.rect = Rect2(_pit.x, _water.brim - SIZE, _pit.y - _pit.x, SIZE + 60.0)
	add_child(_screen)
	_hum = AudioStreamPlayer2D.new()
	_hum.bus = Ambience.BUS
	_hum.stream = Sfx.bank().variants(&"amb_generator")[0] as AudioStream
	_hum.position = _middle
	_hum.max_distance = 700.0
	_hum.volume_db = -60.0
	add_child(_hum)
	Settings.display_changed.connect(_refresh_quality)
	_refresh_quality()
	GameState.flag_changed.connect(_on_flag)
	rest()


func _enter_tree() -> void:
	WaterSurfaces.add(self)


func _exit_tree() -> void:
	WaterSurfaces.remove(self)


func _layer(z: int) -> Node2D:
	var layer := Node2D.new()
	layer.z_as_relative = false
	layer.z_index = z
	add_child(layer)
	return layer


func _picture(under: Node2D, part: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = LitTextures.load_texture(ART % part)
	sprite.position = _middle
	sprite.scale = Vector2.ONE * SIZE / maxf(1.0, sprite.texture.get_width() if sprite.texture != null else SIZE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	under.add_child(sprite)
	return sprite


func _refresh_quality() -> void:
	_water.set_plain(LightQuality.tier() == LightQuality.Tier.LOW)


func _is_low() -> bool:
	return GameState.has_flag(StringName(_spec["flag"]))


func _on_flag(flag: StringName, _value: Variant) -> void:
	if flag == StringName(_spec["flag"]) and not _filming and _is_low():
		Sfx.play(&"power_up", -6.0)


func water_span() -> Vector2:
	return _pit


func surface_y() -> float:
	return _row * TILE


## 平常的樣子：水面在該在的高度，葉輪停著。
func rest() -> void:
	_filming = false
	_row = float(_spec["low"] if _is_low() else _spec["full"])
	_speed = 0.0
	_water.heave = 0.0
	_water.rough = 0.0
	_water.crest_x = INF
	_light.energy = REST_LIGHT
	_hum.stop()


func show_at(time: float, delta: float) -> void:
	_filming = true
	var ride: Array = _spec["ride"]
	_row = AreaFilm.sample(ride, 1, time)
	_water.heave = AreaFilm.sample(ride, 2, time)
	_water.rough = AreaFilm.sample(ride, 3, time)
	_speed = AreaFilm.sample(ride, 4, time)
	_light.energy = REST_LIGHT + AreaFilm.sample(ride, 5, time)
	var back: Array = _spec["back"]
	var pushed := inverse_lerp(float(back[0]), float(back[1]), time)
	_water.crest_x = lerpf(_pit.x + 10.0, _pit.y + 30.0, pushed) if pushed > 0.0 and pushed < 1.0 else INF
	_water.crest_power = sin(clampf(pushed, 0.0, 1.0) * PI) * 0.9
	_discharge(time - float(_spec["trip"]), delta)
	if _water.rough > 0.45 and not _water._calm and randf() < delta * 26.0:   # 葉輪打起來的水花
		var x := _middle.x + randf_range(-60.0, 60.0)
		_water.splash(Vector2(x, _water.surface_at(x)), randf_range(-60.0, 60.0), 1)
	_move(delta)


## 電從配電盤下來，沿著水面一路竄到葉輪。
func _discharge(since: float, delta: float) -> void:
	if since < 0.0 or since > ARC_TIME:
		return
	_arc_in -= delta
	if _arc_in > 0.0:
		return
	var soft := Settings.get_reduce_flashes()
	_arc_in = ARC_EVERY * (2.5 if soft else 1.0)
	var panel := Vector2(_spec["panel"][0], _spec["panel"][1]) * TILE
	var edge := _pit.y - 6.0
	var into := Vector2(edge, _water.surface_at(edge))
	var front := lerpf(edge, _pit.x + 10.0, minf(1.0, since / 0.45))
	if since < ARC_TIME * 0.6:
		Fx.arc(panel, into, ARC, 0.1, 1.8, 0.16, 1)
	for i in 3:
		var x := randf_range(front, edge)
		var to := maxf(front, x - randf_range(18.0, 46.0))
		Fx.arc(Vector2(x, _water.surface_at(x) - 1.0), Vector2(to, _water.surface_at(to) - 1.0), ARC, 0.11, 1.3, 0.3, 0)
	if front < _middle.x and randf() < 0.5:
		Fx.arc(Vector2(_middle.x + randf_range(-30.0, 30.0), _water.surface_at(_middle.x)), _middle + Vector2(randf_range(-30.0, 30.0), randf_range(-40.0, 20.0)), ARC, 0.1, 1.4, 0.25, 1)
	Fx.flash_light(Vector2(lerpf(front, edge, 0.5), into.y - 10.0), ARC, 190.0, 0.25 if soft else 0.7, 0.12, 0.05)


func _process(delta: float) -> void:
	if _filming:
		return
	var goal := float(_spec["low"] if _is_low() else _spec["full"])
	var gap := goal - _row
	_speed = move_toward(_speed, SPIN if absf(gap) > 0.02 else 0.0, delta * 0.9)
	_row = move_toward(_row, goal, delta * absf(float(_spec["low"]) - float(_spec["full"])) / DRAIN_TIME * clampf(_speed / SPIN, 0.0, 1.0))
	_water.rough = clampf(_speed / SPIN, 0.0, 1.0) * 0.5
	_water.heave = -7.0 * _water.rough
	_light.energy = REST_LIGHT + 0.5 * clampf(_speed / SPIN, 0.0, 1.0)
	if _screen.is_on_screen():
		_move(delta)


func _move(delta: float) -> void:
	_turn = fposmod(_turn + _speed * delta * TAU, TAU)
	_rotor.rotation = _turn
	_water.line_y = _row * TILE
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var wading := player != null and player.global_position.x > _pit.x and player.global_position.x < _pit.y and player.global_position.y > surface_y()
	_water.body_x = player.global_position.x if wading else -9999.0   # 遠到畫不出來
	_water.advance(delta, get_viewport().get_canvas_transform().get_scale().y / get_viewport_rect().size.y)
	_bulb.queue_redraw()
	if _speed > 0.02:
		if not _hum.playing:
			_hum.play()
		_hum.pitch_scale = clampf(0.45 + _speed * 0.4, 0.45, 1.2)
		_hum.volume_db = linear_to_db(clampf(_speed * 0.8, 0.001, 1.0))
	elif _hum.playing:
		_hum.stop()


## 軸承蓋上的燈：水滿著是紅的，轉的時候是琥珀色，降到低線是綠的。
func _draw_bulb() -> void:
	var color := Color(1.0, 0.62, 0.2) if _speed > 0.05 else Color(0.35, 0.95, 0.6) if _is_low() else Color(1.0, 0.22, 0.14)
	_bulb.draw_texture_rect(LightKit.soft_texture(), Rect2(-9.0, -9.0, 18.0, 18.0), false, Color(color, 0.35))
	_bulb.draw_texture_rect(LightKit.soft_texture(), Rect2(-3.0, -3.0, 6.0, 6.0), false, color)
