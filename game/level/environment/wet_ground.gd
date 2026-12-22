class_name WetGround
extends Node2D
## 濕地面（BG-105，設計見 design/22-living-scenes/WEATHER.md 第 3.4 節）：走道頂面的反光線、燈與霓虹在濕地上拉長的倒影、
## 高畫質時角色與場景在濕地上的淡淡倒映。強度是天氣資料的地面濕度（wet），雨停了也可以是濕的。
## 有屋頂的欄（室內）與擋雨面底下是乾的；水面（玩法線的水體元件，RainLayer.WATER_GROUP）照當下的高度算。
## 一張跟著鏡頭的方塊加一個著色器；CPU 每影格只更新鏡頭範圍、時鐘、附近的光源（WeatherLights）與擋雨面。
## 畫在所有角色之後（倒映要讀到角色），走道頂面以下那一條，角色不會站在那裡。
## 畫質：高＝反光線＋倒影（打碎、晃動）＋倒映；中＝反光線＋倒影（不打碎）；低＝只有反光線（不受燈加亮）。
## 減少動態：倒影不晃。

const SHADER := preload("res://game/level/environment/wet_ground.gdshader")
## 倒映的亮度（高畫質）與倒影的亮度（相對燈的顏色 × 能量；和燈本身比起來永遠低於一半）。
const REFLECT := 0.16
const STREAK := 0.38
const SHEEN := 0.06
const BAND := 24.0
## 倒映的比例：1＝等比（像鏡子），角色腳下的倒影看得出是腳；大於 1 會把上方更多的畫面壓進這一條。
const SQUASH := 1.0

## 地面濕度 0～1（Weather 的 wet）。
var wetness := 0.85
var surface_heights := PackedFloat32Array()
var covered_columns := PackedByteArray()
var tile_size := 16
## 雨（有的話）：擋雨面與水面的清單由它維護，這裡直接讀。
var rain: RainLayer

## 不倒映的版本：同一份程式碼，只是不讀畫面。
static var _plain: Shader

var _material := ShaderMaterial.new()
var _copy: BackBufferCopy
var _clock := 0.0
var _tier := LightQuality.Tier.HIGH
var _reduce_motion := false


func _ready() -> void:
	name = "WetGround"
	z_as_relative = false
	z_index = WorldLayers.RAIN_NEAR
	_material.shader = SHADER
	_material.set_shader_parameter(&"wetness", wetness)
	_material.set_shader_parameter(&"band", BAND)
	_material.set_shader_parameter(&"squash", SQUASH)
	_material.set_shader_parameter(&"sheen", SHEEN)
	_material.set_shader_parameter(&"rain_color", Color(Palette.RAIN, 1.0))
	_material.set_shader_parameter(&"column_width", float(tile_size))
	_material.set_shader_parameter(&"columns", surface_heights.size())
	_material.set_shader_parameter(&"surfaces", _surface_texture())
	material = _material
	# 倒映要讀到「角色已經畫好」的畫面：在這一層前面複製一次畫面（只有高畫質需要）。
	_copy = BackBufferCopy.new()
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_copy.show_behind_parent = true  # 在這一層畫之前複製
	add_child(_copy)
	Settings.display_changed.connect(_on_display_changed)
	_on_display_changed()
	EventBus.footfall.connect(_on_footfall)


## 主角踩在濕的地面上濺起一點水花（BG-113）；用天氣自己的水滴池，乾的地方、減少動態時沒有。
func _on_footfall(world_position: Vector2, loudness: float) -> void:
	if _reduce_motion or not is_instance_valid(rain) or rain.droplets() == null:
		return
	if absf(wet_line_at(world_position.x) - world_position.y) > 3.0:
		return
	rain.droplets().splash(world_position, 1.0 + loudness)


## 頂面高度表；有屋頂的欄寫成 -10（著色器當作乾的）。
func _surface_texture() -> ImageTexture:
	var columns := surface_heights.size()
	var image := Image.create(maxi(1, columns), 1, false, Image.FORMAT_RF)
	for x in columns:
		var covered := x < covered_columns.size() and covered_columns[x] == 1
		var height := surface_heights[x]
		image.set_pixel(x, 0, Color(-10.0 if covered else (height if is_finite(height) else 1.0e9), 0.0, 0.0))
	return ImageTexture.create_from_image(image)


static func _plain_shader() -> Shader:
	if _plain == null:
		_plain = Shader.new()
		_plain.code = SHADER.code.replace("shader_type canvas_item;", "shader_type canvas_item;\n#define NO_REFLECTION")
	return _plain


func _on_display_changed() -> void:
	_tier = LightQuality.tier()
	_reduce_motion = Settings.get_reduce_ui_motion()
	var high := _tier == LightQuality.Tier.HIGH
	_material.shader = SHADER if high else _plain_shader()
	_material.set_shader_parameter(&"reflect_strength", REFLECT if high else 0.0)
	_material.set_shader_parameter(&"streak_strength", STREAK if _tier != LightQuality.Tier.LOW else 0.0)
	_material.set_shader_parameter(&"break_up", 1.0 if high else 0.0)
	_material.set_shader_parameter(&"wobble", 0.0 if _reduce_motion else 1.0)
	if is_instance_valid(_copy):
		_copy.visible = high
	elif _copy != null:
		_copy = null


func _process(delta: float) -> void:
	_clock = fposmod(_clock + delta, 600.0)
	var viewport := get_viewport()
	var to_screen := viewport.get_final_transform() * viewport.get_canvas_transform()
	var inverse := viewport.get_canvas_transform().affine_inverse()
	var size := viewport.get_visible_rect().size
	var top_left := inverse * Vector2.ZERO
	var view := Rect2(top_left, inverse * size - top_left)
	var strip := wet_strip(view)
	position = Vector2(view.position.x, strip.x)
	scale = Vector2(view.size.x, maxf(strip.y - strip.x, 0.001))
	_material.set_shader_parameter(&"origin", position)
	_material.set_shader_parameter(&"size", scale)
	_fit_copy()
	_material.set_shader_parameter(&"clock", _clock)
	_material.set_shader_parameter(&"pixels_per_unit", absf(to_screen.get_scale().y))
	var count := WeatherLights.update(get_tree(), view) if _tier != LightQuality.Tier.LOW else 0
	_material.set_shader_parameter(&"lights", WeatherLights.positions)
	_material.set_shader_parameter(&"light_colors", WeatherLights.colors)
	_material.set_shader_parameter(&"light_count", count)
	if is_instance_valid(rain):
		_material.set_shader_parameter(&"stops", rain._stops)
		_material.set_shader_parameter(&"stop_count", rain._stop_count)
	else:
		_material.set_shader_parameter(&"stop_count", 0)


## 畫面上的濕地面從哪個 y 到哪個 y（含往下的 BAND）；沒有濕地時兩個值一樣。
func wet_strip(view: Rect2) -> Vector2:
	var top := INF
	var bottom := -INF
	if not surface_heights.is_empty():
		var last := surface_heights.size() - 1
		for column in range(clampi(int(floor(view.position.x / tile_size)), 0, last), clampi(int(floor(view.end.x / tile_size)), 0, last) + 1):
			if column < covered_columns.size() and covered_columns[column] == 1:
				continue
			top = minf(top, surface_heights[column])
			if is_finite(surface_heights[column]):
				bottom = maxf(bottom, surface_heights[column])
	if is_instance_valid(rain):
		# 水面會升降，另外算。
		for index in rain._stop_count:
			if rain._stops[index].w > 0.5:
				top = minf(top, rain._stops[index].z)
				bottom = maxf(bottom, rain._stops[index].z)
	top = clampf(top, view.position.y, view.end.y)
	return Vector2(top, clampf(bottom + BAND, top, view.end.y))


## 倒映只需要濕地那一條和它上方 BAND 以內的畫面，不必整張複製。
## 衝擊波也讀同一份複製，它出現時才複製整張。
func _fit_copy() -> void:
	if not is_instance_valid(_copy) or not _copy.visible:
		return
	var ring := Fx._rings.any(func(each: ShockRing) -> bool: return is_instance_valid(each) and each.visible)
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if ring else BackBufferCopy.COPY_MODE_RECT
	var above := (BAND * SQUASH + 4.0) / scale.y
	_copy.rect = Rect2(0.0, -above, 1.0, 1.0 + above)


func _draw() -> void:
	# 一個 1×1 的方塊，放大成那一條的大小（著色器用 origin 與 size 換算世界座標）。
	draw_rect(Rect2(Vector2.ZERO, Vector2.ONE), Color.WHITE)


## 濕的話，x 這一欄的反光線在哪個 y；乾的（室內、擋雨面下、沒有地面）回傳 INF。給測試與其他系統查詢。
func wet_line_at(x: float) -> float:
	if surface_heights.is_empty() or wetness <= 0.0:
		return INF
	var column := clampi(int(floor(x / tile_size)), 0, surface_heights.size() - 1)
	if column < covered_columns.size() and covered_columns[column] == 1:
		return INF
	var s := surface_heights[column]
	if RainShelter.top_at(x) < s:
		return INF
	return s
