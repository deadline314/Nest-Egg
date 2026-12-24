class_name PipeLeak
extends Node2D
## 打破的水管漏水（BG-146）：水從破口落到地上，積成一灘會導電的水，過一陣子水小了就乾掉。
## 原點在破口。水灘就是 LiveWater，附近通電的東西被打到時會傳過來。

const GROW_SECONDS := 0.9
const FADE_SECONDS := 1.6
const SPLASH_EVERY := 0.12
const COLOR := Color(0.46, 0.6, 0.68, 0.5)
const HIGHLIGHT := Color(0.58, 0.7, 0.78, 0.36)
## 破口下面還連在一起的那一小段（世界像素）、水珠的條數與落下的加速度。
const NECK := 22.0
const STRANDS := 48
const GRAVITY := 620.0
## 兩個破口至少隔這麼遠：一發子彈穿過並排的兩根水管只漏一處。
const APART := 60.0
const GROUP := &"pipe_leak"

var _height := 0.0
var _seconds := 0.0
var _time := 0.0
var _splash_in := 0.0
var _water: LiveWater
var _line := PackedVector2Array()


func setup(height: float, width: float, seconds: float, damage: int) -> void:
	_height = height
	_seconds = seconds
	_line.resize(STRANDS * 2)
	add_to_group(GROUP)
	z_index = WorldLayers.ENTITY_BEHIND
	_water = LiveWater.new()
	_water.position = Vector2(0.0, height)
	add_child(_water)
	_water.setup(width, damage, &"live_cable")
	_water.scale.x = 0.05
	Ambience.prop_loops.add(self, &"pipe_leak")


## 水現在多大（0～1）。
func flow() -> float:
	return clampf(_time / 0.25, 0.0, 1.0) * clampf((_seconds - _time) / FADE_SECONDS, 0.0, 1.0)


func _process(delta: float) -> void:
	_time += delta
	if _time >= _seconds and not _water.is_live():
		queue_free()
		return
	_water.scale.x = maxf(0.05, minf(_time / GROW_SECONDS, 1.0))
	_water.modulate.a = clampf((_seconds - _time) / FADE_SECONDS, 0.0, 1.0)
	if _time >= _seconds - FADE_SECONDS:
		Ambience.prop_loops.remove(self, &"pipe_leak")
	_splash_in -= delta
	if _splash_in <= 0.0 and flow() > 0.2:
		_splash_in = SPLASH_EVERY
		Fx.splash(global_position + Vector2(randf_range(-4.0, 4.0), _height - 1.0))
	queue_redraw()


## 水從破口出來是一股，往下越快越細，掉一小段就散成一條條水珠：看得出是在往下掉，不是一根柱子。
func _draw() -> void:
	var thick := flow()
	if thick <= 0.01:
		return
	var sway := 0.0 if Settings.get_reduce_ui_motion() else sin(_time * 7.0) * 0.5
	var neck := minf(NECK, _height)
	draw_colored_polygon(PackedVector2Array([Vector2(-1.3 * thick, 0.0), Vector2(1.3 * thick, 0.0), Vector2(sway + 0.5, neck), Vector2(sway - 0.5, neck)]), Color(COLOR, COLOR.a * thick))
	var fall := sqrt(2.0 * _height / GRAVITY)
	for i in STRANDS:
		var seed_x := fposmod(sin(float(i) * 12.9898) * 437.585, 1.0)
		var t := fposmod(_time + fall * (float(i) + seed_x) / STRANDS, fall)
		var y := 0.5 * GRAVITY * t * t
		if y < neck * 0.6 or seed_x > thick:
			continue
		var x := (seed_x - 0.5) * lerpf(1.6, 9.0, y / _height) + sway
		_line[i * 2] = Vector2(x, y)
		_line[i * 2 + 1] = Vector2(x, minf(_height, y + 1.0 + GRAVITY * t * lerpf(0.006, 0.02, fposmod(seed_x * 7.3, 1.0))))
	draw_multiline(_line, Color(HIGHLIGHT, HIGHLIGHT.a * thick), 0.9)
	_line.fill(Vector2.ZERO)
