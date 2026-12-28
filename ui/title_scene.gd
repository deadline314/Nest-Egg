class_name TitleScene
extends Node2D
## 主選單的背景「天光」（NE-674）：沉下去的城市中間一條裂縫，天光從那裡照到屋頂，凜站在光的底下。
## 天光自己慢慢變強變弱，雲影、鳥和貨船會把它擋暗，屋頂的亮邊、凜的輪廓、衣服和水都跟著同一個值（day）。
## 圖由 tools/assets/build_title_art.py 與 build_title_ships.py 產生；位置與動作在 data/ui/title_scene.json。
## 設定「減少介面動態」時全部停在原位、沒有船；低畫質沒有光柱。底圖不見時退回原本的城市背景。

signal departed

const DATA_PATH := "res://data/ui/title_scene.json"
const SKY := preload("res://ui/title/title_sky.gdshader")
const ROOF := preload("res://ui/title/title_roof.gdshader")
const SHAFT := preload("res://ui/title/title_shaft.gdshader")
const ART := "res://art/title/"
const VIEW := Vector2(640, 360)
const ART_SIZE := Vector2(1536, 864)
const WINDOWS := 24
const WINDOW_SLOTS := 32
## 光柱的框（場景座標）：從裂縫頂到屋頂。
const SHAFT_AT := Rect2(236, 0, 196, 288)
## 船整艘擋住裂縫時剩多少光。
const UNDER_SHIP := 0.24

var camera: Camera2D
## 天光現在多亮（0～1）。
var day := 1.0
var rin: TitleRin
var traffic: TitleTraffic
var details: TitleDetails

var _data: Dictionary = {}
var _sky := ShaderMaterial.new()
var _roof := ShaderMaterial.new()
var _shaft_material := ShaderMaterial.new()
var _shaft: ColorRect
var _clock := 0.0
var _cloud := 0.0
var _cloud_to := 0.0
var _cloud_wait := 9.0
var _still := false
var _windows := PackedFloat32Array()
var _window_to := PackedFloat32Array()
var _window_wait := 2.0
var _look := {}


func _ready() -> void:
	camera = Camera2D.new()
	camera.position = VIEW * 0.5
	add_child(camera)
	_data = _read()
	for file: String in ["city.webp", "roof.png", "masks.png"]:
		if not ResourceLoader.exists(ART + file):
			push_error("[TitleScene] 找不到 %s，主選單改用城市背景" % (ART + file))
			add_child(LevelBackground.new())
			set_process(false)
			return
	_build()
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()
	_step(0.0)


## 凜的樣子照接續的存檔：衣服破損（生命比例）和手上的槍。加進場景前後都可以給。
func dress(health_ratio: float, weapon_visual: String) -> void:
	_look = {"health": health_ratio, "weapon": weapon_visual}
	if rin != null:
		rin.set_health_ratio(health_ratio)
		rin.carry(weapon_visual)


## 選了「繼續」或「出發」：凜跳下屋頂，跳出去時發出 departed。
func depart() -> void:
	if rin == null or _still:
		departed.emit.call_deferred()
		return
	create_tween().tween_property(traffic.engine, ^"loudness", 0.0, 1.8)
	rin.leave()


## 從結局過來：凜先蹲著，after 秒後站起來。
func wake(after: float) -> void:
	if rin != null and not Settings.get_reduce_ui_motion():
		rin.wake(after)


func stay() -> void:
	if rin != null:
		traffic.engine.loudness = 1.0
		rin.come_back()


func _build() -> void:
	var masks: Texture2D = load(ART + "masks.png")
	_sky.shader = SKY
	_sky.set_shader_parameter(&"masks", masks)
	_sky.set_shader_parameter(&"window_ids", masks)
	_windows.resize(WINDOW_SLOTS)
	_windows.fill(1.0)
	_window_to = _windows.duplicate()
	for i in WINDOWS:   # 一開始就有幾扇是暗的
		if TitleDetails._hash(i + 900) < 0.25:
			_windows[i] = 0.0
			_window_to[i] = 0.0
	_add_picture("city.webp", _sky, -10)
	details = TitleDetails.new()
	details.z_index = -4
	_shaft = ColorRect.new()
	_shaft_material.shader = SHAFT
	_shaft.material = _shaft_material
	_shaft.position = SHAFT_AT.position
	_shaft.size = SHAFT_AT.size
	_shaft.z_index = -6
	_shaft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	traffic = TitleTraffic.new()
	traffic.z_index = -5
	var plan := _dict("traffic")
	traffic.wait = float(plan.get("first", 14.0))
	traffic.every = _pair(plan.get("every"), traffic.every)
	traffic.engines = plan.get("engines") if plan.get("engines") is Dictionary else {}
	traffic.freighter_near.connect(func() -> void: _react(&"look_up"))
	traffic.beam_near.connect(func() -> void: _react(&"look_away"))
	add_child(_shaft)
	add_child(traffic)
	_roof.shader = ROOF
	var poles := PackedVector4Array()
	poles.resize(8)
	var given: Array = _data.get("poles", [])
	for i in mini(8, given.size()):
		var pole: Array = given[i]
		if pole.size() == 4:
			poles[i] = Vector4(float(pole[0]) / ART_SIZE.x, float(pole[1]) / ART_SIZE.x, float(pole[2]) / ART_SIZE.y, float(pole[3]) / ART_SIZE.y)
	_roof.set_shader_parameter(&"poles", poles)
	_add_picture("roof.png", _roof, -1)
	add_child(details)
	rin = TitleRin.new()
	rin.home = _pair(_data.get("home"), rin.home)
	rin.acts = _data.get("acts", []) if _data.get("acts") is Array else []
	rin.holds = _dict("holds")
	rin.landed_beyond.connect(func() -> void: departed.emit())
	add_child(rin)
	traffic.rin_x = rin.home.x
	if not _look.is_empty():
		dress(_look["health"], _look["weapon"])
	var rain := StageRain.new(_dict("rain"))
	rain.z_index = 150
	add_child(rain)


func _add_picture(file: String, material_of: ShaderMaterial, z: int) -> void:
	var picture := Sprite2D.new()
	picture.texture = load(ART + file)
	picture.centered = false
	picture.scale = VIEW / picture.texture.get_size()
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.material = material_of
	picture.z_index = z
	add_child(picture)


func _on_display_changed() -> void:
	_still = Settings.get_reduce_ui_motion()
	_shaft.visible = LightQuality.volumetrics()
	traffic.visible = not _still
	if _still:
		_cloud = 0.0
		traffic.clear()


func _react(id: StringName) -> void:
	if rin.is_free() or rin.act != &"crouch":
		rin.play(id)


func _process(delta: float) -> void:
	_step(minf(delta, 0.1))


func _step(delta: float) -> void:
	var light := 1.0
	if not _still:
		_clock += delta
		_step_cloud(delta)
		_step_windows(delta)
		traffic.step(delta, day)
		light = 0.94 + 0.06 * sin(_clock * 0.23) * sin(_clock * 0.11 + 0.8)
		light *= 1.0 - _cloud
		light *= 1.0 - details.bird_shade
		light *= lerpf(1.0, UNDER_SHIP, traffic.shade)
	day = light
	details.step(delta, day, _still)
	_sky.set_shader_parameter(&"day", day)
	_sky.set_shader_parameter(&"drift", _clock * 0.09)
	_sky.set_shader_parameter(&"clouds", 0.0 if _still else 1.0)
	_sky.set_shader_parameter(&"windows", _windows)
	_shaft_material.set_shader_parameter(&"day", day)
	_shaft_material.set_shader_parameter(&"clock", _clock)
	_roof.set_shader_parameter(&"day", day)
	_roof.set_shader_parameter(&"clock", _clock)
	_roof.set_shader_parameter(&"wind", 0.0 if _still else 1.0)
	var beam := 0.0 if _still else traffic.beam_power
	_roof.set_shader_parameter(&"beam", Vector3(traffic.beam_x / VIEW.x, 0.034, beam))
	rin.day = day
	rin.spot = beam * exp(-pow((traffic.beam_x - rin.at.x) / 22.0, 2.0))


## 偶爾一片雲過去：暗下來幾秒再亮回來。
func _step_cloud(delta: float) -> void:
	_cloud_wait -= delta
	if _cloud_wait <= 0.0:
		_cloud_to = randf_range(0.2, 0.36) if _cloud_to <= 0.0 else 0.0
		_cloud_wait = randf_range(3.0, 5.5) if _cloud_to > 0.0 else randf_range(11.0, 24.0)
	_cloud = lerpf(_cloud, _cloud_to, 1.0 - exp(-0.9 * delta))


## 隔幾秒有一扇窗亮或滅；總有七成亮著。
func _step_windows(delta: float) -> void:
	_window_wait -= delta
	if _window_wait <= 0.0:
		_window_wait = randf_range(1.8, 5.0)
		var pick := randi_range(0, WINDOWS - 1)
		var dark := 0
		for i in WINDOWS:
			dark += int(_window_to[i] <= 0.0)
		_window_to[pick] = 1.0 if _window_to[pick] <= 0.0 or dark > WINDOWS * 0.3 else 0.0
	for i in WINDOWS:
		_windows[i] = move_toward(_windows[i], _window_to[i], delta * 7.0)


func _dict(key: String) -> Dictionary:
	var value: Variant = _data.get(key)
	return value if value is Dictionary else {}


static func _pair(value: Variant, fallback: Vector2) -> Vector2:
	return Vector2(value[0], value[1]) if value is Array and (value as Array).size() == 2 else fallback


static func _read() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary:
		return parsed
	push_error("[TitleScene] %s 讀不出來，主選單用預設的位置與動作" % DATA_PATH)
	return {}
