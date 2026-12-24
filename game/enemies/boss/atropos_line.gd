class_name AtroposLine
extends Node2D
## 停電之後裁沿著衝的那條線（NE-609）：一頭在她手上，一頭釘在凜的另一邊。線在哪個高度，她就從哪個高度過來。
## 判定範圍也在這裡，線畫在哪、會打到哪是同一份數字。

enum Shape { HIGH, LOW, BOTH }

## 每一種線的高度（離地）；兩條的時候上下都有。
const HEIGHTS := {Shape.HIGH: [36.0], Shape.LOW: [9.0], Shape.BOTH: [36.0, 9.0]}
## 會打到的高度（從哪裡到哪裡，離地）：高的蹲下去從底下過，低的跳過去，兩條一起只能衝過去。
const REACH := {Shape.HIGH: Vector2(32.0, 120.0), Shape.LOW: Vector2(0.0, 30.0), Shape.BOTH: Vector2(0.0, 120.0)}
const WIDTH := 24.0

var shape := Shape.HIGH
var nail: AtroposNail
var active := false

var _start := Vector2.ZERO
var _charge := 0.0
var _anim := 0.0
var _pluck := 0.0
var _points := PackedVector2Array()
var _ghost := PackedVector2Array()
var _shine := PackedColorArray()
var _dim := PackedColorArray()


func _init() -> void:
	name = "Line"
	top_level = true
	z_index = WorldLayers.ABOVE_CHARACTERS
	material = AtroposFrame.wire_material()
	_points.resize(AtroposFrame.POINTS)
	_ghost.resize(AtroposFrame.POINTS)
	_shine.resize(AtroposFrame.POINTS)
	_dim.resize(AtroposFrame.POINTS)


func setup(low: float, high: float) -> void:
	global_position = Vector2.ZERO
	nail = AtroposNail.new()
	nail.low = low
	nail.high = high
	add_child(nail)


func cast(kind: Shape, hand: Vector2, to: Vector2) -> void:
	shape = kind
	active = true
	_pluck = 1.0
	_charge = 0.0
	nail.rod_height = (HEIGHTS[kind] as Array)[0]
	nail.throw(hand, to)
	Sfx.play(&"atropos_nail_throw", 0.0, 0.05, 1)


## 她現在的位置與出手前進行到幾成（0～1）。
func follow(from: Vector2, charge: float) -> void:
	_start = from
	_charge = charge


func stow() -> void:
	active = false
	nail.stow()
	queue_redraw()


## 她經過 x 的那一刻會打到的範圍（世界座標）。
func strike_rect(x: float, floor_y: float) -> Rect2:
	var reach: Vector2 = REACH[shape]
	return Rect2(x - WIDTH * 0.5, floor_y - reach.y, WIDTH, reach.y - reach.x)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_anim += delta
	_pluck = move_toward(_pluck, 0.25, delta * 1.6)
	queue_redraw()


func _draw() -> void:
	if not active or not nail.is_set():
		return
	for height: float in HEIGHTS[shape]:
		var to := nail.global_position + Vector2(0.0, -height)
		AtroposFrame.paint_wire(self, Vector2(_start.x, nail.global_position.y - height), to, lerpf(4.0, 0.3, _charge), _pluck, 0.25 + 0.75 * _charge, 1.0,
				_anim + height, _points, _ghost, _shine, _dim)
