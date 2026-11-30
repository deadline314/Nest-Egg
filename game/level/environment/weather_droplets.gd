class_name WeatherDroplets
extends MultiMeshInstance2D
## 天氣自己的固定大小水滴池（BG-104）：落地水花、角色肩頭的小水花、棚緣與傘緣的滴水。
## 不用共用的戰鬥特效粒子池（Fx），所以下大雨時不會搶走子彈與爆炸的粒子。
## 每一顆是一個 MultiMesh 實例，輪流覆寫最舊的那一顆；產生時只寫一次實例資料，軌跡在著色器算，不每影格配置。
## 時鐘是自己的（暫停時不走），所以暫停時水花停在半空。

const SHADER := preload("res://game/level/environment/weather_droplets.gdshader")
const CAPACITY := 256
const GRAVITY := 900.0
## 落地水花：幾顆小水珠往上彈、一圈扁圈。
const SPLASH_DROPS := 2
const SPLASH_SPEED := Vector2(25.0, 70.0)
const SPLASH_LIFE := 0.28
const SPLASH_RING := 3.0
const SPLASH_ALPHA := 0.42
## 肩頭水花：更小、更少。
const SHOULDER_SPEED := Vector2(15.0, 40.0)
const SHOULDER_LIFE := 0.2
const SHOULDER_ALPHA := 0.32
## 滴水：一顆往下掉的水珠，落點一圈小扁圈。
const DRIP_SIZE := 1.2
const DRIP_ALPHA := 0.5
const DRIP_RING := 2.2

var _next := 0
var _clock := 0.0
## 產生過幾次（測試用：無頭模式讀不回實例資料）。
var spawned := {&"splash": 0, &"shoulder": 0, &"drip": 0}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "WeatherDroplets"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = RainLayer.unit_quad()
	mm.instance_count = CAPACITY
	for i in CAPACITY:
		mm.set_instance_transform_2d(i, Transform2D.IDENTITY)
		mm.set_instance_color(i, Color(0, 0, 0, 0))
		mm.set_instance_custom_data(i, Color(0, 0, -100.0, 1.0))
	multimesh = mm
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	shader_material.set_shader_parameter(&"gravity", GRAVITY)
	shader_material.set_shader_parameter(&"water_color", Color(Palette.RAIN.lightened(0.15), 1.0))
	material = shader_material
	z_as_relative = false
	z_index = WorldLayers.RAIN_NEAR
	_rng.randomize()


func _ready() -> void:
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, Rect2(-1.0e6, -1.0e6, 2.0e6, 2.0e6))


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_clock += delta
	(material as ShaderMaterial).set_shader_parameter(&"clock", _clock)


func clock() -> float:
	return _clock


## 雨滴落在 at（地面、欄杆、棚頂）：一圈扁圈與兩顆往上彈的小水珠。strength 0～1 決定亮度。
func splash(at: Vector2, strength := 1.0) -> void:
	_emit(at, Vector2.ZERO, SPLASH_LIFE * 0.8, -SPLASH_RING, SPLASH_ALPHA * strength * 0.8)
	for i in SPLASH_DROPS:
		var angle := _rng.randf_range(-PI * 0.85, -PI * 0.15)
		var speed := _rng.randf_range(SPLASH_SPEED.x, SPLASH_SPEED.y)
		_emit(at, Vector2.from_angle(angle) * speed, SPLASH_LIFE, 0.9, SPLASH_ALPHA * strength)
	spawned[&"splash"] += 1


## 雨打在角色的肩頭或頭頂：一兩顆很小的水珠。
func shoulder(at: Vector2) -> void:
	for i in 2:
		var angle := _rng.randf_range(-PI * 0.9, -PI * 0.1)
		_emit(at, Vector2.from_angle(angle) * _rng.randf_range(SHOULDER_SPEED.x, SHOULDER_SPEED.y), SHOULDER_LIFE, 0.7, SHOULDER_ALPHA)
	spawned[&"shoulder"] += 1


## 從 at 滴下一滴水，落到 ground_y（世界 y）時在那裡留一圈小扁圈。ground_y 是 INF 時只掉一段就淡掉。
func drip(at: Vector2, ground_y: float) -> void:
	var fall := ground_y - at.y if is_finite(ground_y) else 120.0
	if fall <= 1.0:
		return
	var time := sqrt(2.0 * fall / GRAVITY)
	_emit(at, Vector2.ZERO, time, DRIP_SIZE, DRIP_ALPHA)
	if is_finite(ground_y):
		_emit(Vector2(at.x, ground_y), Vector2.ZERO, 0.22, -DRIP_RING, DRIP_ALPHA * 0.7, time)
	spawned[&"drip"] += 1


func _emit(at: Vector2, velocity: Vector2, life: float, size: float, alpha: float, delay := 0.0) -> void:
	var i := _next
	_next = (_next + 1) % CAPACITY
	multimesh.set_instance_custom_data(i, Color(at.x, at.y, _clock + delay, size))
	multimesh.set_instance_color(i, Color(velocity.x, velocity.y, life, alpha))
