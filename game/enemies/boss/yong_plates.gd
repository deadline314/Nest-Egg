class_name YongPlates
extends Node2D
## 帳房地上的結帳台（NE-607）：同一時間只亮一塊，亮到有人站上去結完為止，隔一會兒換另一塊。他還過一次帳（闔上過一次帳本）之後才開始亮。
## 阿勇自己走路會在亮著的那塊旁邊停下來；衝過來時煞不住。鐵板嵌在地板的邊上，亮的那塊縫裡透光。

const HALF := 20.0
const REST := 4.0
## 他離多遠才會亮（不會亮在他腳下）。
const CLEAR := 56.0
const SIZE := Vector2(48.0, 6.0)
const ART: PackedStringArray = ["res://art/props/yong/plate.png", "res://art/props/yong/plate_lit.png"]
const LAMP := Color(0.8, 0.92, 1.0)

var lit := -1
var running := false

var _spots: PackedVector2Array = []
var _next := 0
var _rest := 1.0
var _light: PointLight2D
var _art: Array[Texture2D] = []


func setup(spots: PackedVector2Array) -> void:
	_spots = spots
	top_level = true
	show_behind_parent = true
	for path in ART:
		_art.append(LitTextures.load_texture(path, Vector2i(SIZE) * 8))
	_light = LightKit.create_point_light(LAMP, 62.0, 0.0)
	add_child(_light)


func spot(i: int) -> Vector2:
	return _spots[i]


## 腳踩在亮著的那一塊上。
func holds(x: float) -> bool:
	return lit >= 0 and absf(x - _spots[lit].x) <= HALF


## 再往 direction 走一步就會踩上去（已經在上面的不算）。
func is_next_to(x: float, direction: float, margin := 14.0) -> bool:
	return lit >= 0 and not holds(x) and holds(x + direction * margin)


## 結完了：熄掉，等一下換下一塊。
func settle() -> void:
	lit = -1
	_rest = REST
	queue_redraw()


func stop() -> void:
	running = false
	settle()


func tick(delta: float, boss_x: float) -> void:
	if _light == null:
		return
	_light.energy = move_toward(_light.energy, 0.75 if lit >= 0 else 0.0, delta * 3.0)
	if not running or lit >= 0 or _spots.is_empty():
		return
	_rest -= delta
	if _rest > 0.0 or absf(boss_x - _spots[_next].x) < CLEAR:
		return
	lit = _next
	_next = (_next + 1) % _spots.size()
	_light.global_position = _spots[lit] + Vector2(0, -8)
	Sfx.play(&"yong_plate_lit", 0.0)
	queue_redraw()


func _draw() -> void:
	for i in _spots.size():
		var at := _spots[i]
		draw_texture_rect(_art[1 if i == lit else 0], Rect2(at + Vector2(-SIZE.x * 0.5, -1.0), SIZE), false, LightKit.glow(Color.WHITE, 1.7) if i == lit else Color.WHITE)
