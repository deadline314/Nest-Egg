class_name LaserFence
extends Node2D
## 雷射柵欄：週期性開關，開啟前兩端的發射口先跳火。
## 應對：抓準關閉的時機通過；同一關卡的柵欄可用 phase 錯開節奏。

const ON_TIME := 1.6
const OFF_TIME := 1.4
const WARN_TIME := 0.45
const DAMAGE := 2
const BEAM_WIDTH := 4.0

var rect := Rect2()
var phase := 0.0

var _time := 0.0
## 所在區域是否有電（電力開關切斷後柵欄停擺）。
var _powered := true
var _hitbox: ContactHitbox
var _fx: TelegraphFx
var _light: PointLight2D


func setup(p_rect: Rect2, p_phase := 0.0) -> void:
	rect = p_rect
	phase = p_phase


func _ready() -> void:
	position = rect.position
	_time = phase
	_hitbox = ContactHitbox.new()
	add_child(_hitbox)
	_hitbox.setup(Combat.Team.ENEMY, DAMAGE, &"laser_fence", Vector2(BEAM_WIDTH + 2.0, rect.size.y),
			Vector2(rect.size.x * 0.5, rect.size.y * 0.5))
	_hitbox.knockback_force = 200.0
	_light = LightKit.create_point_light(Palette.DANGER, rect.size.y * 0.6, 0.0)
	_light.position = Vector2(rect.size.x * 0.5, rect.size.y * 0.5)
	add_child(_light)


func is_on() -> bool:
	return _powered and fmod(_time, ON_TIME + OFF_TIME) < ON_TIME


func _is_warning() -> bool:
	if not _powered:
		return false
	var t := fmod(_time, ON_TIME + OFF_TIME)
	return t >= ON_TIME + OFF_TIME - WARN_TIME


func _physics_process(delta: float) -> void:
	_time += delta
	_powered = PowerGrid.is_powered(self)
	var on := is_on()
	_hitbox.active = on
	_light.energy = 1.2 if on else (0.3 if _is_warning() else 0.0)
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	# 開啟前：兩端的發射口先跳火、越聚越亮；開啟後整條燒起來。
	var x := rect.size.x * 0.5
	var top := to_global(Vector2(x, 4.0))
	var bottom := to_global(Vector2(x, rect.size.y - 4.0))
	if on:
		_fx.hot_beam(top, bottom, 0.95)
		_fx.charge(bottom, 0.8, Palette.DANGER, 8.0)
	elif _is_warning():
		var t := 1.0 - (ON_TIME + OFF_TIME - fmod(_time, ON_TIME + OFF_TIME)) / WARN_TIME
		for end: Vector2 in [top, bottom]:
			var toward := signf(rect.get_center().y - end.y)
			_fx.charge(end, t, Palette.DANGER, 5.0 + 5.0 * t)
			_fx.arc(end + Vector2(-4.0, 0.0), end + Vector2(3.0, toward * (8.0 + rect.size.y * 0.3 * t)), 0.3 + 0.6 * t, Palette.DANGER, 5.0)


func _draw() -> void:
	var x := rect.size.x * 0.5
	# 上下發射器
	GearArt.fit(self, &"emitter", Rect2(x - 5.5, -7.0, 11.0, 14.0))
	GearArt.fit(self, &"emitter", Rect2(x - 5.5, rect.size.y + 7.0, 11.0, -14.0))
