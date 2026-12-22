class_name ArcField
extends Node2D
## 電弧／閃電：每道弧會跳動、會分岔，外觀由戰鬥共用的電弧決定；全部弧共用這一個節點與固定容量，不產生新節點。用法：emit_arc(從, 到, 顏色, 壽命, 粗細, 抖動, 分支數)。

const CAPACITY := 48
const REJITTER := 1.0 / 30.0

var _from := PackedVector2Array()
var _to := PackedVector2Array()
var _color := PackedColorArray()
var _life := PackedFloat32Array()
var _max_life := PackedFloat32Array()
var _width := PackedFloat32Array()
var _jag := PackedFloat32Array()
var _branches := PackedInt32Array()
var _seed := PackedInt32Array()
var _cursor := 0
var _alive := 0
var _tick := 0.0
var _frame_seed := 0


func _ready() -> void:
	LightKit.mark_emissive(self)
	_from.resize(CAPACITY)
	_to.resize(CAPACITY)
	_color.resize(CAPACITY)
	_life.resize(CAPACITY)
	_life.fill(0.0)
	_max_life.resize(CAPACITY)
	_width.resize(CAPACITY)
	_jag.resize(CAPACITY)
	_branches.resize(CAPACITY)
	_seed.resize(CAPACITY)
	material = TelegraphFx.shared_material()  # 和預警、招式的電弧是同一種東西（NE-580）
	light_mask = 0


func emit_arc(from: Vector2, to: Vector2, color: Color, life := 0.18, width := 1.6, jag := 0.14, branches := 1) -> void:
	if _life.is_empty():
		return
	var i := _cursor
	_cursor = (_cursor + 1) % CAPACITY
	if _life[i] <= 0.0:
		_alive += 1
	_from[i] = from
	_to[i] = to
	_color[i] = color
	_life[i] = life
	_max_life[i] = maxf(0.02, life)
	_width[i] = width
	_jag[i] = jag
	_branches[i] = branches
	_seed[i] = randi()


func alive_count() -> int:
	return _alive


func _process(delta: float) -> void:
	if _alive <= 0:
		return
	var alive := 0
	for i in CAPACITY:
		if _life[i] <= 0.0:
			continue
		_life[i] -= delta
		if _life[i] > 0.0:
			alive += 1
	_alive = alive
	_tick -= delta
	if _tick <= 0.0:
		_tick = REJITTER
		_frame_seed += 1
	queue_redraw()


func _draw() -> void:
	if _alive <= 0:
		return
	for i in CAPACITY:
		if _life[i] <= 0.0:
			continue
		var fade := clampf(_life[i] / _max_life[i] * 1.6, 0.0, 1.0)
		var span := _to[i] - _from[i]
		TelegraphFx.paint_arc(self, _from[i], _to[i], fade, _color[i], _spread(i, span.length()))
		for b in _branches[i]:
			# 分岔的位置與方向由這道弧自己的編號決定，每次重新抖動換一次。
			var roll := hash(_seed[i] + b * 7919 + _frame_seed / 3)
			var at := _from[i] + span * (0.25 + 0.5 * float(roll % 100) / 100.0)
			var out := span.rotated(-0.9 if roll % 2 == 0 else 0.9) * (0.25 + 0.2 * float(roll % 37) / 37.0)
			TelegraphFx.paint_arc(self, at, at + out, fade * 0.5, _color[i], _spread(i, out.length()))


## 抖動的半寬（像素）：長的弧擺得開，短的弧也留得下光暈。
func _spread(i: int, length: float) -> float:
	return clampf(length * _jag[i] * 1.4 + _width[i] * 2.0, 4.0, 16.0)
