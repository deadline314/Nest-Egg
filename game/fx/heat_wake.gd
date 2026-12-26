class_name HeatWake
extends Node2D
## 熱刃劃過之後留在空氣裡的熱（NE-597）：沿著刀尖真的走過的弧畫一道，亮一下、冷成暗紅、碎掉。
## 畫在世界座標；一道一次繪製，陣列重複使用。

const SHADER := preload("res://game/fx/heat_wake.gdshader")
const SAMPLES := 12
## 弧線每一小段最多轉幾弧度，切多細才看不出折角。
const STEP := 0.12
const STEPS_MAX := 24
## 貼著刀尖那一端多厚（像素）。
const THICKNESS := 5.5
const ALONG_FULL := 256.0
## 整個人轉一圈的橫斬：刀從身體前面掃過，側面看是一道扁的弧，中間往下多少（1＝和刀一樣長）。
const SPIN_DEPTH := 0.36
const QUAD: Array[int] = [0, 1, 2, 1, 3, 2]

var _grips := PackedVector2Array()
var _blades := PackedVector2Array()  # 刃的角度、刃尖離握把多遠
var _count := 0
var _spun := false
var _tick := -1
var _age := 0.0
var _life := 0.0
var _points := PackedVector2Array()
var _uvs := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	z_as_relative = false
	_grips.resize(SAMPLES)
	_blades.resize(SAMPLES)
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER
	visible = false


## 新的一刀：seconds 秒後完全冷掉。spun＝轉身橫斬，弧從身體前面過。
func begin(seconds: float, z: int, spun := false) -> void:
	_spun = spun
	global_transform = Transform2D.IDENTITY
	z_index = z
	_count = 0
	_age = 0.0
	_life = maxf(0.01, seconds)


## 這個物理格刀在哪：握把、刃的方向、刃尖離握把多遠。
func add(grip: Vector2, direction: Vector2, length: float) -> void:
	if _count == SAMPLES or not (grip.is_finite() and direction.is_finite() and is_finite(length)):
		return
	_grips[_count] = grip
	var angle := direction.angle()
	if _count > 0:
		var last := _blades[_count - 1].x
		angle = last + angle_difference(last, angle)  # 角度接續著算，不會繞遠路
		if _spun and signf(cos(angle)) != signf(cos(last)) and sin((angle + last) * 0.5) < 0.0:
			angle -= signf(angle - last) * TAU  # 從一側換到另一側：走靠近鏡頭的下半圈
	_blades[_count] = Vector2(angle, length)
	_count += 1
	_tick = Engine.get_physics_frames()


func is_alive() -> bool:
	return _count > 1 and _age < _life


## head：畫面走到最後兩格之間的哪裡（0～1），刀光不會跑到刀的前面。
func advance(delta: float, head: float) -> void:
	_age += delta
	visible = is_alive()
	if visible:
		_build(head if _tick == Engine.get_physics_frames() else 1.0)
		queue_redraw()


func _build(head: float) -> void:
	_points.clear()
	_uvs.clear()
	_colors.clear()
	_indices.clear()
	var traveled := 0.0
	var last := Vector2.INF
	for i in range(1, _count):
		var before := maxi(0, i - 2)
		var after := mini(_count - 1, i + 1)
		var steps := clampi(ceili(absf(_blades[i].x - _blades[i - 1].x) / STEP), 1, STEPS_MAX)
		var end := head if i == _count - 1 else 1.0
		for s in range(0 if i == 1 else 1, steps + 1):
			var w := end * float(s) / steps
			# 前後各看一格，轉彎的地方才是弧線，不會在每一格的交界折一下。
			var grip := _grips[i - 1].cubic_interpolate(_grips[i], _grips[before], _grips[after], w)
			var blade := _blades[i - 1].cubic_interpolate(_blades[i], _blades[before], _blades[after], w)
			var along := Vector2.from_angle(blade.x)
			var length := blade.y * (lerpf(1.0, SPIN_DEPTH, absf(sin(blade.x))) if _spun else 1.0)
			var tip := grip + along * length
			if last.is_finite():
				traveled += last.distance_to(tip)
			last = tip
			_points.append(tip)
			_points.append(grip + along * maxf(0.0, length - THICKNESS))
			_uvs.append(Vector2(traveled, 0.0))
			_uvs.append(Vector2(traveled, 1.0))
	if traveled < 1.0:
		_points.clear()
		return
	var tint := Color(minf(1.0, traveled / ALONG_FULL), 0.0, 0.0, clampf(_age / _life, 0.0, 1.0))
	for i in _points.size():
		_uvs[i].x /= traveled
		_colors.append(tint)
	for i in range(0, _points.size() - 2, 2):
		for corner in QUAD:
			_indices.append(i + corner)


func _draw() -> void:
	if _points.size() >= 4:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors, _uvs)
