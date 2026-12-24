class_name AtroposFrame
extends Node2D
## 裁拉的線（NE-609）：兩根釘子之間一上一下兩條細鋼線。拉緊之後上面那條甩到地上，夾在中間的東西都不見。
## 這裡只管線在哪裡、繃得多緊、什麼時候甩；誰在裡面、留下什麼由 AtroposBoss 決定。
## 她被打倒時線還是會走完：已經上緊了，停不下來。

signal slammed

enum State { STOWED, SETTING, TAUT, FALLING, DOWN }

const POINTS := 25
const FALL_TIME := 0.13
const DOWN_TIME := 0.42
## 下面那條線離地多高。
const LOW_WIRE := 5.0
const WIRE := Color(0.72, 0.78, 0.86)
const HOT := Color(1.35, 1.12, 0.78)
## 兩根釘子最近能靠多近。
const NARROWEST := 26.0

var state := State.STOWED
var nails: Array[AtroposNail] = []
## 從拉線到甩下來總共幾秒；最後 commit 秒她兩手都在線上，走不開。
var span := 3.0
var commit := 0.9

## 線纏在她身上：釘子被扯住，推不動。
var snagged := false:
	set(value):
		snagged = value
		for nail in nails:
			nail.held = value

var _t := 0.0
var _anim := 0.0
var _pluck := 0.0
var _points := PackedVector2Array()
var _ghost := PackedVector2Array()
var _shine := PackedColorArray()
var _dim := PackedColorArray()
var _last := Vector2.ZERO
var _creaked := false


func _init() -> void:
	name = "Frame"
	top_level = true
	z_index = WorldLayers.ABOVE_CHARACTERS
	material = wire_material()
	_points.resize(POINTS)
	_ghost.resize(POINTS)
	_shine.resize(POINTS)
	_dim.resize(POINTS)


func setup(hooks: Dictionary, low: float, high: float) -> void:
	global_position = Vector2.ZERO
	for i in 2:
		var nail := AtroposNail.new()
		nail.name = "Nail%d" % i
		nail.low = low
		nail.high = high
		nail.bullet_push = float(hooks.get("nail_bullet_push", nail.bullet_push))
		nail.melee_push = float(hooks.get("nail_melee_push", nail.melee_push))
		add_child(nail)
		nails.append(nail)


## 兩根釘子從 hand 射到地上的 left 與 right。
func cast(hand: Vector2, left: float, right: float, floor_y: float, seconds: float, hold: float) -> void:
	state = State.SETTING
	span = seconds
	commit = hold
	_t = 0.0
	_pluck = 1.0
	_creaked = false
	nails[0].throw(hand, Vector2(clampf(left, nails[0].low, nails[0].high), floor_y))
	nails[1].throw(hand, Vector2(clampf(right, nails[1].low, nails[1].high), floor_y))
	Sfx.play(&"atropos_nail_throw", 0.0, 0.05, 1)


func is_busy() -> bool:
	return state in [State.SETTING, State.TAUT, State.FALLING]


func is_taut() -> bool:
	return state == State.TAUT


## 還剩幾秒甩下來。
func time_left() -> float:
	return maxf(0.0, span - _t) if state == State.TAUT or state == State.SETTING else 0.0


func is_committed() -> bool:
	return state == State.FALLING or state == State.TAUT and time_left() <= commit


## 線圍住的範圍（世界座標）。
func area() -> Rect2:
	var left := minf(nails[0].global_position.x, nails[1].global_position.x)
	var right := maxf(nails[0].global_position.x, nails[1].global_position.x)
	return Rect2(left, nails[0].global_position.y - AtroposNail.ROD, right - left, AtroposNail.ROD)


func contains_x(x: float, margin := 0.0) -> bool:
	var rect := area()
	return x > rect.position.x + margin and x < rect.end.x - margin


func stow() -> void:
	state = State.STOWED
	visible = false
	for nail in nails:
		nail.stow()


func _physics_process(delta: float) -> void:
	if state == State.STOWED:
		return
	visible = true
	_anim += delta
	_t += delta
	_pluck = move_toward(_pluck, 0.0, delta * 1.3)
	match state:
		State.SETTING:
			if nails[0].is_set() and nails[1].is_set():
				state = State.TAUT
				_pluck = 1.0
				_last = Vector2(nails[0].global_position.x, nails[1].global_position.x)
		State.TAUT:
			_keep_apart()
			var now := Vector2(nails[0].global_position.x, nails[1].global_position.x)
			if now != _last:
				_pluck = 1.0
				_last = now
			if not _creaked and time_left() <= commit:
				_creaked = true
				_pluck = maxf(_pluck, 0.6)
				Sfx.play(&"atropos_line_tighten", 0.0, 0.0, 1)
			if time_left() <= 0.0:
				state = State.FALLING
				_t = 0.0
				Sfx.play(&"atropos_line_release", 0.0, 0.04, 2)
				for nail in nails:
					nail.drop()
		State.FALLING:
			if _t >= FALL_TIME:
				state = State.DOWN
				_t = 0.0
				_hit_floor()
				slammed.emit()
		State.DOWN:
			if _t >= DOWN_TIME:
				stow()
	queue_redraw()


## 釘子可以互相推近，不能換邊。
func _keep_apart() -> void:
	var gap := nails[1].global_position.x - nails[0].global_position.x
	if gap < NARROWEST:
		var push := (NARROWEST - gap) * 0.5
		nails[0].global_position.x = maxf(nails[0].low, nails[0].global_position.x - push)
		nails[1].global_position.x = minf(nails[1].high, nails[1].global_position.x + push)


func _hit_floor() -> void:
	var rect := area()
	var count := clampi(int(rect.size.x / 26.0), 3, 7)
	for i in count:
		Fx.dust(Vector2(rect.position.x + rect.size.x * (i + 0.5) / count, rect.end.y), 2, 60.0)
	Feel.shake_strength(3.0, 0.16)
	Sfx.play(&"atropos_line_hit", 0.0, 0.03, 2)


## 地上的灰先浮起來：寬度就是會不見的範圍。
func show_dust(fx: TelegraphFx) -> void:
	if state != State.TAUT:
		return
	var rect := area()
	var t := clampf(_t / span, 0.0, 1.0)
	fx.ground(Vector2(rect.position.x, rect.end.y), rect.end, 0.2 + 0.75 * t * t, Palette.WARNING)


func _draw() -> void:
	if nails.size() < 2 or not (nails[0].state in [AtroposNail.State.SET, AtroposNail.State.DROPPED]) or nails[0].state != nails[1].state:
		return
	var rect := area()
	var tight := clampf(_t / span, 0.0, 1.0) if state == State.TAUT else 1.0
	var glow := smoothstep(0.0, 1.0, 1.0 - time_left() / commit) if state == State.TAUT and time_left() < commit else (1.0 if state == State.FALLING else 0.0)
	var upper := 0.0
	match state:
		State.FALLING:
			var fall := clampf(_t / FALL_TIME, 0.0, 1.0)
			upper = fall * fall * (AtroposNail.ROD - 2.0)
		State.DOWN:
			glow = maxf(0.0, 1.0 - _t / 0.16)
			upper = AtroposNail.ROD - 2.0
	var a := nails[0].top() if state == State.TAUT or state == State.SETTING else Vector2(rect.position.x, rect.position.y + upper)
	var b := nails[1].top() if state == State.TAUT or state == State.SETTING else Vector2(rect.end.x, rect.position.y + upper)
	var fade := 1.0 if state != State.DOWN else clampf(1.0 - _t / DOWN_TIME, 0.0, 1.0)
	_wire(a, b, lerpf(9.0, 0.6, sqrt(tight)), glow, fade, 0.0)
	_wire(Vector2(rect.position.x, rect.end.y - LOW_WIRE), Vector2(rect.end.x, rect.end.y - LOW_WIRE), lerpf(3.0, 0.2, tight), glow * 0.5, fade, 1.7)


## 停電時也看得到線上的反光：不跟著場景的燈變暗。
static func wire_material() -> CanvasItemMaterial:
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return unlit


## 一條真的細鋼線：自己垂著、被撥一下會抖（抖得快時看到的是上下兩道殘影），反光沿著線慢慢走。
func _wire(from: Vector2, to: Vector2, sag: float, glow: float, fade: float, phase: float) -> void:
	paint_wire(self, from, to, sag, _pluck, glow, fade, _anim + phase, _points, _ghost, _shine, _dim)


static func paint_wire(canvas: CanvasItem, from: Vector2, to: Vector2, sag: float, pluck: float, glow: float, fade: float, time: float,
		points: PackedVector2Array, ghost: PackedVector2Array, shine: PackedColorArray, dim: PackedColorArray) -> void:
	if from.distance_squared_to(to) < 4.0:
		return
	var count := points.size()
	var normal := (to - from).normalized().orthogonal()
	var shake := pluck * pluck * 2.6 + glow * 0.5
	var spot := fposmod(time * (0.45 + 0.9 * glow), 1.4) - 0.2
	var second := fposmod(time * (0.45 + 0.9 * glow) + 0.63, 1.4) - 0.2
	for i in count:
		var u := float(i) / (count - 1)
		var hang := from.lerp(to, u) + Vector2(0.0, 4.0 * sag * u * (1.0 - u))
		var wave := (sin(u * PI) * sin(time * 71.0) + 0.45 * sin(u * TAU) * sin(time * 113.0)) * shake
		points[i] = hang + normal * wave
		ghost[i] = hang - normal * wave * 0.8
		# 鋼索是絞的：平常只看得到一節一節的暗光，反光跑過的地方才亮。
		var twist := 0.72 + 0.28 * sin(i * 2.6)
		var glint := maxf(exp(-pow((u - spot) / 0.055, 2.0)), 0.6 * exp(-pow((u - second) / 0.04, 2.0)))
		var tone := WIRE.darkened(0.45 - 0.2 * glow).lerp(HOT, clampf(glint + glow * 0.12, 0.0, 1.0))
		shine[i] = Color(tone, clampf((0.5 + 0.2 * glow) * twist + 0.6 * glint, 0.0, 1.0) * fade)
		dim[i] = Color(tone, 0.22 * minf(1.0, shake) * fade)
	if shake > 0.3:
		canvas.draw_polyline_colors(ghost, dim, 0.8, true)
	canvas.draw_polyline_colors(points, shine, 0.8 + 0.2 * glow, true)
