class_name RainLayer
extends Node2D
## 雨（BG-103，設計見 design/22-living-scenes/WEATHER.md 第 3.2 節）。
## 四層雨絲＋一層雨幕，由遠到近：
##   雨幕  背景樓群之前、立面之後的一層淡斜紋（遠方也在下雨），只在地面線以上
##   遠、中 細、短、慢、淡，畫在角色與敵人後面（它們本來就在角色後面），傾斜只有風的 45%／70%
##   近    畫在角色前面、子彈與危險預兆後面；落地有漣漪；主角附近變淡
##   薄紗  極少、極長、極快、極淡的幾條（離鏡頭最近、像被拉長的雨），在近層同一個圖層，減少動態與低畫質時不畫
## 每一滴是一個 MultiMesh 實例：種子、速度、長度在建立時寫進實例資料（同一層裡各差約 ±25%），位置全部在著色器算；
## CPU 每影格只更新幾個參數與「畫幾滴」，不重建、不配置。雨滴停在每一欄最上面的地表（屋頂、棚頂），所以有屋頂的地方不下雨。
## 雨勢、風與陣風由天氣資料決定（Weather）：雨勢決定畫幾滴與淡淡的亮度差並緩慢起伏；陣風是隨機時刻開始、2～5 秒緩起緩落的一陣。
## 「減少介面動態」：沒有陣風、雨勢不起伏、數量降到 REDUCED_MOTION_SCALE、不畫薄紗。
## 畫質：低＝沒有遠層、雨幕與薄紗，數量一半；中＝數量 70%。
## 雨和世界的接觸（BG-104）：雨停在地表、擋雨面（RainShelter：棚子、雨棚、傘）與水面上；水花、肩頭水花、棚緣滴水走天氣自己的
## 水滴池（WeatherDroplets）；水窪的漣漪跟著雨勢（PropNode.set_puddle_rain）、窗上的雨（WindowRain）跟著雨勢與風，離開關卡時歸零。

const DROPS_SHADER := preload("res://game/level/environment/rain_drops.gdshader")
const SHEET_SHADER := preload("res://game/level/environment/rain_sheet.gdshader")

## 每一層：數量（中雨時）、速度（像素／秒）、長度與寬度（像素）、亮度、傾斜比例（相對近層）、圖層。
## near＝畫在角色前面；ripples＝落地畫漣漪；head＝前端加亮；veil＝薄紗（減少動態與低畫質不畫）；far＝低畫質不畫。
const LAYERS := [
	{"name": "far", "count": 90, "speed": 380.0, "length": 5.0, "width": 0.6, "alpha": 0.13, "slant": 0.45, "far": true},
	{"name": "mid", "count": 70, "speed": 560.0, "length": 9.0, "width": 0.8, "alpha": 0.2, "slant": 0.7},
	{"name": "near", "count": 40, "speed": 860.0, "length": 14.0, "width": 1.1, "alpha": 0.32, "slant": 1.0, "near": true, "ripples": true, "head": 0.5},
	{"name": "veil", "count": 6, "speed": 1250.0, "length": 34.0, "width": 1.4, "alpha": 0.07, "slant": 1.0, "near": true, "veil": true},
]
const NEAR_LAYER := 2
## 同一層裡速度與長度的變化範圍（倍率）。
const SPEED_RANGE := Vector2(0.78, 1.22)
const LENGTH_RANGE := Vector2(0.72, 1.3)
## 雨循環範圍比畫面多出的邊（像素），雨絲不會在畫面邊緣突然出現。
const MARGIN := Vector2(48.0, 48.0)
## 雨的時鐘每這麼多秒繞回一次（著色器用 32 位元浮點數，數字不能無限長大）。
const CLOCK_WRAP := 600.0
## 風造成的水平飄移（相對下落速度的比例）：沒有天氣資料時用這兩個值。
const WIND := 0.16
const GUST_AMOUNT := 0.55
## 陣風：每一段 GUST_SLOT 秒裡最多一陣，GUST_CHANCE 的機會出現，每陣 GUST_TIME 秒緩起緩落。
const GUST_SLOT := 9.0
const GUST_CHANCE := 0.75
const GUST_TIME := Vector2(2.0, 5.0)
const GUST_CALM := 0.5
## LAYERS 的數量與亮度對應的雨勢（中雨）；雨勢 1 時每層最多是這個數量的 1 / REFERENCE_RAIN 倍。
const REFERENCE_RAIN := 0.55
## 雨勢最小時的亮度倍率（小雨淡一點；雨大時只變密、不變亮，近層不會比原本搶眼）。
const LIGHT_ALPHA_MIN := 0.6
## 雨勢起伏的兩個週期（秒）：疊起來沒有明顯的規律，又慢到不會被看成閃爍。
const SWING_PERIODS := Vector2(97.0, 151.0)
const REDUCED_MOTION_SCALE := 0.6
const QUALITY_SCALE: Dictionary[int, float] = {LightQuality.Tier.LOW: 0.5, LightQuality.Tier.MEDIUM: 0.7, LightQuality.Tier.HIGH: 1.0}
## 主角附近（這個半徑內）近層的雨絲降到 PLAYER_DIM 的亮度。
const PLAYER_RADIUS := 48.0
const PLAYER_DIM := 0.6
## 落地漣漪（只有近層）：持續秒數、最大半徑與亮度。
const RIPPLE_TIME := 0.12
const RIPPLE_RADIUS := 5.0
const RIPPLE_ALPHA := 0.22
const SPLASHES_PER_SECOND := 40.0
## 雨和世界的接觸（BG-104）：同時交給著色器的擋雨面與水面上限、欄杆頂分到的水花比例、
## 肩頭水花每人每秒幾個（小雨～大雨）與位置、棚緣滴水點的間距與週期（秒，中雨時）、傘緣滴水的週期。
const MAX_STOPS := 16
const RAILING_SHARE := 0.2
const SHOULDER_RATE := Vector2(1.0, 3.0)
const SHOULDER_HALF := 6.0
const HEAD_HEIGHT := 50.0
const DRIP_SPACING := 9.0
const DRIP_PERIOD := Vector2(0.6, 1.8)
const RIM_PERIOD := Vector2(0.3, 0.55)
## 欄杆頂（近前景的欄杆條）與水面（玩法線的水體元件：water_span() -> Vector2 左右、surface_y(x) -> float）的群組。
const SPLASH_LINE_GROUP := &"rain_splash_lines"
const WATER_GROUP := &"water_level"
## 雨幕：中雨時的亮度、流動速度與傾斜（相對風）。
const SHEET_ALPHA := 0.06
const SHEET_SLANT := 0.3
## 白天雨幕的亮度倍率與顏色（陰天的灰白水氣）。
const DAY_SHEET_GAIN := 2.2
const DAY_SHEET_COLOR := Color(0.82, 0.86, 0.9)
## 雨霧讓地面霧最多濃到光影設定的 1 + FOG_BOOST_MAX 倍。
const FOG_BOOST_MAX := 0.5
## 燈下的雨絲最多亮多少（相對原本的亮度）。
const LAMP_LIFT := 0.5

## 天氣（Weather.settings_for 的欄位）：雨勢、起伏、基準風、陣風比例。
var rain := REFERENCE_RAIN
var swing := 0.0
var wind := WIND
var gust := GUST_AMOUNT
## 雨霧（Weather 的 haze，BG-105）：雨勢 × haze 讓地面霧變濃（光影控制器讀 fog_boost）。
var haze := 0.0
## 白天（色彩腳本的時段）：陰天裡細雨絲看不太到，雨勢改由雨幕的灰霧與地面落點表現（雨幕較濃、偏灰白）。
var daylight := false
## 雨聲、風聲由天氣播放（BG-106，WeatherAudio）：天氣表上的正式區域才開；其他（舊關卡、試聽台）照光影區段的環境音。
var weather_audio := false

## 每一欄地表的高度（像素）。由關卡設定；INF 代表沒有地面。
var surface_heights := PackedFloat32Array()
var tile_size := 16
## 街道地面上緣的世界 y：雨幕只畫在它上面。
var ground_y := INF

var _time := 0.0
## 風的累積飄移量（風速隨時間變化，所以位置要累加而不是用時間乘風速）。
var _drift := 0.0
var _splash_budget := 0.0
var _shoulder_budget := 0.0
var _drip_clock := 0.0
var _droplets: WeatherDroplets
var _audio: WeatherAudio
var _stops := PackedVector4Array()
var _stop_count := 0
var _sent_stops := PackedVector4Array()
var _sent_count := -1
var _actors: Array[Node2D] = []
var _railings: Array[Node] = []
var _waters: Array[Node] = []
var _no_nodes: Array[Node] = []
var _groups_refresh_at := 0.0
var _layers: Array[MultiMeshInstance2D] = []
var _materials: Array[ShaderMaterial] = []
var _shown := PackedInt32Array()
var _sheet: Sprite2D
var _sheet_material: ShaderMaterial
var _surfaces: ImageTexture
var _player: Node2D
var _reduce_motion := false
var _quality := 1.0
var _volumetrics := true


## 現在場景裡的雨（沒有下雨的地方是 null）。
static var _falling: RainLayer


## 這一點現在淋得到雨嗎：有在下、頭上沒有屋頂與擋雨面。
static func falls_on(point: Vector2) -> bool:
	return is_instance_valid(_falling) and _falling.current_rain() > 0.0 and _falling._surface_at(point.x) >= point.y \
			and RainShelter.roof_above(point.x, point.y) == INF


func _enter_tree() -> void:
	_falling = self


func _ready() -> void:
	_build_surfaces()
	_build_layers()
	_build_sheet()
	_stops.resize(MAX_STOPS)
	_droplets = WeatherDroplets.new()
	add_child(_droplets)
	if weather_audio:
		enable_audio()
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()
	_update(0.0)


## 套用天氣資料（Weather.settings_for 的結果）。要在加入場景樹之前呼叫（每層的實例數在 _ready 依它決定）。
func configure(weather: Dictionary) -> void:
	rain = float(weather.get("rain", REFERENCE_RAIN))
	swing = float(weather.get("swing", 0.0))
	wind = float(weather.get("wind", WIND))
	gust = float(weather.get("gust", GUST_AMOUNT))
	haze = float(weather.get("haze", 0.0))


## 現在的雨勢（含緩慢的起伏）。
func current_rain() -> float:
	if _reduce_motion:
		return rain * REDUCED_MOTION_SCALE
	var wave := 0.6 * sin(_time * TAU / SWING_PERIODS.x) + 0.4 * sin(_time * TAU / SWING_PERIODS.y + 1.3)
	return clampf(rain + swing * wave, 0.0, 1.0)


## 現在的風（含陣風）；近層用全部，中、遠層再乘上自己的傾斜比例。
func current_wind() -> float:
	return _wind()


## 某一層這一影格畫了幾滴（測試用）。
func shown_drops(layer_index: int) -> int:
	return _shown[layer_index]


## 某一層的實例總數（建立後固定，測試用）。
func capacity_of(layer_index: int) -> int:
	return _layers[layer_index].multimesh.instance_count


## 某一層的節點（測試與量測用）。
func layer_node(layer_index: int) -> MultiMeshInstance2D:
	return _layers[layer_index]


func sheet_node() -> Sprite2D:
	return _sheet


func _on_display_changed() -> void:
	_reduce_motion = Settings.get_reduce_ui_motion()
	_volumetrics = LightQuality.volumetrics()
	_quality = QUALITY_SCALE.get(LightQuality.tier(), 1.0)


## 每層的實例數：依這一區最大的雨勢（雨勢＋起伏）在 _ready 建一次，之後只改畫幾滴，不重建也不增長。
func _capacity(layer: Dictionary) -> int:
	return ceili(float(layer["count"]) * clampf(rain + swing, 0.0, 1.0) / REFERENCE_RAIN - 0.001)


func _visible_count(index: int, amount: float) -> int:
	var layer: Dictionary = LAYERS[index]
	if bool(layer.get("far", false)) and not _volumetrics:
		return 0
	if bool(layer.get("veil", false)) and (_reduce_motion or not _volumetrics):
		return 0
	# 上限是建立時的實例數（之後雨勢資料再變大也不超過，網格不增長）。
	var capacity := _layers[index].multimesh.instance_count if index < _layers.size() else _capacity(layer)
	return mini(capacity, roundi(float(layer["count"]) * amount / REFERENCE_RAIN * _quality))


## 地表高度表：一張一列的浮點貼圖，著色器用它決定每一滴停在哪裡。
func _build_surfaces() -> void:
	var columns := surface_heights.size()
	if columns == 0:
		return
	var image := Image.create(columns, 1, false, Image.FORMAT_RF)
	for x in columns:
		var height := surface_heights[x]
		image.set_pixel(x, 0, Color(height if is_finite(height) else 1.0e9, 0.0, 0.0))
	_surfaces = ImageTexture.create_from_image(image)


func _build_layers() -> void:
	var quad := unit_quad()
	for index in LAYERS.size():
		var layer: Dictionary = LAYERS[index]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_2D
		multimesh.use_custom_data = true
		multimesh.mesh = quad
		multimesh.instance_count = _capacity(layer)
		for i in multimesh.instance_count:
			var variation := drop_variation(index, i)
			multimesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
			multimesh.set_instance_custom_data(i, Color(_hash01(i * 7 + index * 1013), _hash01(i * 13 + index * 7919 + 5), variation.x, variation.y))
		var node := MultiMeshInstance2D.new()
		node.name = "Rain%s" % String(layer["name"]).capitalize()
		node.multimesh = multimesh
		node.z_as_relative = false
		node.z_index = WorldLayers.RAIN_NEAR if bool(layer.get("near", false)) else WorldLayers.RAIN_FAR
		var material := ShaderMaterial.new()
		material.shader = DROPS_SHADER
		material.set_shader_parameter(&"speed", float(layer["speed"]))
		material.set_shader_parameter(&"length_px", float(layer["length"]))
		material.set_shader_parameter(&"width_px", float(layer["width"]))
		material.set_shader_parameter(&"rain_color", Color(Palette.RAIN, 1.0))
		material.set_shader_parameter(&"head_boost", float(layer.get("head", 0.0)))
		material.set_shader_parameter(&"column_width", float(tile_size))
		material.set_shader_parameter(&"columns", surface_heights.size())
		if _surfaces != null:
			material.set_shader_parameter(&"surfaces", _surfaces)
		if bool(layer.get("near", false)):
			material.set_shader_parameter(&"player_dim", PLAYER_DIM)
			material.set_shader_parameter(&"player_radius", PLAYER_RADIUS)
		if bool(layer.get("ripples", false)):
			material.set_shader_parameter(&"ripple_time", RIPPLE_TIME)
			material.set_shader_parameter(&"ripple_radius", RIPPLE_RADIUS)
			material.set_shader_parameter(&"ripple_alpha", RIPPLE_ALPHA)
		node.material = material
		add_child(node)
		# 位置在著色器裡算，畫布的剔除範圍要蓋住整個世界，不然鏡頭離原點遠時整層被剔掉。
		RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(), true, Rect2(-1.0e6, -1.0e6, 2.0e6, 2.0e6))
		_layers.append(node)
		_materials.append(material)
		_shown.append(0)


## 第 index 層第 i 滴的速度與長度倍率（固定不變）：同一層裡各差約 ±25%；越快的雨滴拖得越長（動態模糊），再加一點自己的變化。
static func drop_variation(index: int, i: int) -> Vector2:
	var speed := lerpf(SPEED_RANGE.x, SPEED_RANGE.y, _hash01(i * 31 + index * 977 + 11))
	var length := clampf(speed * lerpf(0.85, 1.15, _hash01(i * 17 + index * 499 + 3)), LENGTH_RANGE.x, LENGTH_RANGE.y)
	return Vector2(speed, length)


## 一個 0～1 的四邊形：UV.x 橫過雨絲、UV.y 從尾到頭。
static func unit_quad() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_sheet() -> void:
	_sheet = Sprite2D.new()
	_sheet.name = "RainSheet"
	_sheet.texture = LevelBackground.white_texture()
	_sheet.centered = false
	_sheet.z_as_relative = false
	_sheet.z_index = WorldLayers.RAIN_SHEET
	_sheet_material = ShaderMaterial.new()
	_sheet_material.shader = SHEET_SHADER
	_sheet_material.set_shader_parameter(&"rain_color", DAY_SHEET_COLOR if daylight else Color(Palette.RAIN, 1.0))
	_sheet_material.set_shader_parameter(&"ground_y", ground_y if is_finite(ground_y) else 1.0e9)
	_sheet.material = _sheet_material
	add_child(_sheet)


## 目前的風（含陣風）：基準風乘上陣風。陣風由時間決定（沒有狀態，暫停與重來都一樣）：
## 每 GUST_SLOT 秒一段，段裡有 GUST_CHANCE 的機會在隨機時刻起一陣，持續 GUST_TIME 秒，緩起緩落；
## 每一陣都在自己那一段裡、前後各留 GUST_CALM 秒，兩陣不會接成一長陣。
func _wind() -> float:
	if _reduce_motion:
		return wind
	return wind * (1.0 + gust * gust_level(_time))


## 某個時刻的陣風強度（0～1）。
static func gust_level(time: float) -> float:
	var k := floori(time / GUST_SLOT)
	if _hash01(k * 3 + 101) > GUST_CHANCE:
		return 0.0
	var length := lerpf(GUST_TIME.x, GUST_TIME.y, _hash01(k * 5 + 7))
	var start := float(k) * GUST_SLOT + GUST_CALM + _hash01(k * 11 + 3) * (GUST_SLOT - length - GUST_CALM * 2.0)
	var t := (time - start) / length
	if t <= 0.0 or t >= 1.0:
		return 0.0
	return lerpf(0.5, 1.0, _hash01(k * 13 + 29)) * pow(sin(PI * t), 2.0)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_time += delta
	var wind_now := _wind()
	_drift = fposmod(_drift + wind_now * delta, CLOCK_WRAP)
	var amount := current_rain()
	var view := _visible_rect()
	var origin := view.position - MARGIN
	var area := view.size + MARGIN * 2.0
	var clock := fposmod(_time, CLOCK_WRAP)
	var brightness := clampf(LIGHT_ALPHA_MIN + (1.0 - LIGHT_ALPHA_MIN) * amount / REFERENCE_RAIN, LIGHT_ALPHA_MIN, 1.0)
	# 燈下的雨絲亮一點（BG-105）：畫面附近亮著的場景光，低畫質不算。
	var lamp_count := WeatherLights.update(get_tree(), view) if is_inside_tree() and LightQuality.tier() != LightQuality.Tier.LOW else 0
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node2D if is_inside_tree() else null
	var player_at := _player.global_position + Vector2(0.0, -20.0) if is_instance_valid(_player) else Vector2(-1.0e6, -1.0e6)
	for index in LAYERS.size():
		var layer: Dictionary = LAYERS[index]
		var count := _visible_count(index, amount)
		if count != _shown[index]:
			_shown[index] = count
			_layers[index].multimesh.visible_instance_count = count
		_layers[index].visible = count > 0
		if count == 0:
			continue
		var slant := float(layer["slant"])
		var material := _materials[index]
		material.set_shader_parameter(&"view_origin", origin)
		material.set_shader_parameter(&"tile", area)
		material.set_shader_parameter(&"clock", clock)
		material.set_shader_parameter(&"drift", _drift * slant)
		material.set_shader_parameter(&"direction", Vector2(wind_now * slant, 1.0).normalized())
		material.set_shader_parameter(&"alpha", float(layer["alpha"]) * brightness)
		if bool(layer.get("near", false)):
			material.set_shader_parameter(&"player_position", player_at)
		material.set_shader_parameter(&"lights", WeatherLights.positions)
		material.set_shader_parameter(&"light_colors", WeatherLights.colors)
		material.set_shader_parameter(&"light_count", lamp_count)
	_sheet.visible = _volumetrics and amount > 0.0
	if _sheet.visible:
		_sheet.position = view.position
		_sheet.scale = view.size
		_sheet_material.set_shader_parameter(&"origin", view.position)
		_sheet_material.set_shader_parameter(&"size", view.size)
		_sheet_material.set_shader_parameter(&"clock", clock)
		_sheet_material.set_shader_parameter(&"slant", wind_now * SHEET_SLANT)
		_sheet_material.set_shader_parameter(&"alpha", SHEET_ALPHA * clampf(amount / REFERENCE_RAIN, 0.0, 1.6) * (DAY_SHEET_GAIN if daylight else 1.0))
	_update_stops(view)
	# 擋雨面與水面沒變就不重設（大部分時間只有鏡頭在動，棚子不動）。
	if _stop_count != _sent_count or _stops != _sent_stops:
		_sent_count = _stop_count
		_sent_stops = _stops.duplicate()
		for material in _materials:
			material.set_shader_parameter(&"stops", _stops)
			material.set_shader_parameter(&"stop_count", _stop_count)
	PropNode.set_puddle_rain(amount / REFERENCE_RAIN)
	WindowRain.set_weather(WindowRain.level_material(), amount, wind_now, clock, _reduce_motion)
	if _audio != null:
		_audio.update(delta, amount, wind_now, _player.global_position if is_instance_valid(_player) else Vector2.ZERO, is_instance_valid(_player))
	_update_contact(delta, amount, view)


## 這一影格畫面附近的擋雨面與水面，寫進固定大小的陣列交給著色器（超過 MAX_STOPS 的忽略）。
func _update_stops(view: Rect2) -> void:
	_stop_count = 0
	var reach := view.grow(MARGIN.x)
	for shelter in RainShelter.active():
		var s := shelter.span()
		if s.y < reach.position.x or s.x > reach.end.x or s.z > reach.end.y:
			continue
		if _stop_count >= MAX_STOPS:
			break
		_stops[_stop_count] = Vector4(s.x, s.y, s.z, 0.0)
		_stop_count += 1
	if not is_inside_tree():
		return
	for node in _waters:
		if not is_instance_valid(node) or _stop_count >= MAX_STOPS or not node.has_method(&"water_span") or not node.has_method(&"surface_y"):
			continue
		var span: Vector2 = node.call(&"water_span")
		if span.y < reach.position.x or span.x > reach.end.x:
			continue
		var y := float(node.call(&"surface_y", (span.x + span.y) * 0.5))
		if is_finite(y):
			_stops[_stop_count] = Vector4(span.x, span.y, y, 1.0)
			_stop_count += 1


## 雨落下來第一個碰到的高度：地表、擋雨面頂、水面（取最高的）。
func landing_at(x: float) -> float:
	var y := _surface_at(x)
	for i in _stop_count:
		var stop := _stops[i]
		if x >= stop.x and x <= stop.y and stop.z < y:
			y = stop.z
	return y


## 水花、肩頭水花、棚緣滴水。全部走天氣自己的水滴池（WeatherDroplets），不用戰鬥特效的粒子。
func _update_contact(delta: float, amount: float, view: Rect2) -> void:
	if _droplets == null or amount <= 0.0:
		return
	var heavy := amount / REFERENCE_RAIN
	# 落地水花：地面、棚頂、水面；高畫質再分一部分到欄杆頂上。
	# 中畫質照設計不減量（地面、棚頂），只有低畫質減半。
	_splash_budget += SPLASHES_PER_SECOND * heavy * (0.5 if LightQuality.tier() == LightQuality.Tier.LOW else 1.0) * delta
	_refresh_groups()
	var railings := _railings if _quality >= 1.0 else _no_nodes
	while _splash_budget >= 1.0:
		_splash_budget -= 1.0
		var x := randf_range(view.position.x, view.end.x)
		var y := landing_at(x)
		if not railings.is_empty() and randf() < RAILING_SHARE:
			var line: Vector3 = railings[randi() % railings.size()].call(&"splash_line")
			if line.y > view.position.x and line.x < view.end.x:
				x = randf_range(maxf(line.x, view.position.x), minf(line.y, view.end.x))
				y = line.z if line.z < landing_at(x) + 0.5 else landing_at(x)
		if y > view.position.y and y < view.end.y:
			_droplets.splash(Vector2(x, y), 1.0)
	# 角色肩頭（高畫質、沒有減少動態）：站在雨裡的主角與場景人物，每人每秒約 1～3 個。
	if _quality >= 1.0 and not _reduce_motion:
		_shoulder_budget += lerpf(SHOULDER_RATE.x, SHOULDER_RATE.y, clampf(heavy - 0.5, 0.0, 1.0)) * delta
		if _shoulder_budget >= 1.0:
			_shoulder_budget -= 1.0
			for actor in _actors_in_rain(view):
				if randf() < 0.85:
					var side := randf_range(-1.0, 1.0)
					_droplets.shoulder(actor.global_position + Vector2(side * SHOULDER_HALF, -HEAD_HEIGHT + absf(side) * 6.0))
	# 棚緣與傘緣滴水：每個滴水點有自己不規則的週期，雨越大滴得越快（用累積的「滴水時鐘」判斷，不保存每個點的狀態）。
	var before := _drip_clock
	_drip_clock += delta * clampf(heavy, 0.25, 1.8)
	for shelter in RainShelter.active():
		if shelter.drip_mode == RainShelter.DripMode.NONE:
			continue
		var s := shelter.span()
		if s.y < view.position.x or s.x > view.end.x or s.z > view.end.y or _surface_at((s.x + s.y) * 0.5) < s.z:
			continue  # 畫面外，或在屋頂底下（室內）
		var key := shelter.get_instance_id() % 9973
		var drip_y := s.z + shelter.drip_drop
		var rim := shelter.drip_mode == RainShelter.DripMode.RIM
		var points := 2 if rim else maxi(2, int((s.y - s.x) / DRIP_SPACING))
		for k in points:
			var u := (float(k) + 0.5 + (_hash01(key * 31 + k * 7) - 0.5) * 0.6) / float(points)
			var x := (s.x + 1.0 if k == 0 else s.y - 1.0) if rim else lerpf(s.x, s.y, u)
			var period := lerpf(RIM_PERIOD.x, RIM_PERIOD.y, _hash01(key + k * 13)) if rim else lerpf(DRIP_PERIOD.x, DRIP_PERIOD.y, _hash01(key + k * 13))
			var phase := _hash01(key * 7 + k * 29)
			var cycle := floorf(_drip_clock / period + phase)
			if cycle != floorf(before / period + phase):
				# 每一滴的位置與起點高度都差一點，前緣不會排成整齊的一排亮點。
				var jitter := _hash01(int(cycle) * 17 + k * 3 + key)
				var at := Vector2(x + (jitter - 0.5) * 3.0, drip_y + _hash01(int(cycle) * 5 + k + key) * 1.5)
				_droplets.drip(at, _ground_below(at.x, at.y))


## 欄杆與水面每秒重新找一次（它們跟著關卡生成，不每影格查群組）。
func _refresh_groups() -> void:
	if _time < _groups_refresh_at or not is_inside_tree():
		return
	_groups_refresh_at = _time + 1.0
	_railings = get_tree().get_nodes_in_group(SPLASH_LINE_GROUP)
	_waters = get_tree().get_nodes_in_group(WATER_GROUP)


## x 這一欄、y 以下第一個落點（地表或水面；不算擋雨面本身）。
func _ground_below(x: float, y: float) -> float:
	var ground := _surface_at(x)
	for i in _stop_count:
		var stop := _stops[i]
		if stop.w > 0.5 and x >= stop.x and x <= stop.y and stop.z > y and stop.z < ground:
			ground = stop.z
	return ground if ground > y else INF


## 站在雨裡（頭上沒有屋頂與擋雨面）、在畫面內的主角與場景人物。
func _actors_in_rain(view: Rect2) -> Array[Node2D]:
	_actors.clear()
	for group: StringName in [&"player", NpcActor.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var actor := node as Node2D
			if actor == null or not actor.is_visible_in_tree() or not view.has_point(actor.global_position):
				continue
			if actor is NpcActor and ((actor as NpcActor).data == null or (actor as NpcActor).data.kind != NpcData.Kind.PERSON):
				continue
			var head := actor.global_position.y - HEAD_HEIGHT
			if _surface_at(actor.global_position.x) < head or RainShelter.roof_above(actor.global_position.x, head) < INF:
				continue
			_actors.append(actor)
	return _actors


func _surface_at(x: float) -> float:
	if surface_heights.is_empty():
		return INF
	var column := clampi(int(x / tile_size), 0, surface_heights.size() - 1)
	return surface_heights[column]


func _visible_rect() -> Rect2:
	if not is_inside_tree():
		return Rect2(0, 0, 640, 360)
	var inverse := get_viewport().get_canvas_transform().affine_inverse()
	var size := get_viewport().get_visible_rect().size
	var top_left := inverse * Vector2.ZERO
	var bottom_right := inverse * size
	return Rect2(top_left, bottom_right - top_left)


static func _hash01(n: int) -> float:
	var h := (n * 374761393 + 668265263) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float(h % 10007) / 10007.0


func _exit_tree() -> void:
	if _falling == self:
		_falling = null
	PropNode.set_puddle_rain(0.0)
	WindowRain.reset_level()


## 天氣自己的水滴池（測試與量測用）。
func droplets() -> WeatherDroplets:
	return _droplets


## 雨霧讓地面霧變濃多少（0～FOG_BOOST_MAX）：當下雨勢 × 天氣的 haze。光影控制器每影格讀。
func fog_boost() -> float:
	return clampf(current_rain() * haze, 0.0, 1.0) * FOG_BOOST_MAX


## 打開天氣的聲音（已經開了就沿用）。正式區域在生成時打開；聲音實驗室的「雨聲與遮蔽」情境也用它。
func enable_audio() -> WeatherAudio:
	if _audio == null:
		_audio = WeatherAudio.new()
		_audio.rain = self
		add_child(_audio)
	return _audio


## 天氣的聲音（測試與光影控制器的雷聲用）。
func audio() -> WeatherAudio:
	return _audio
