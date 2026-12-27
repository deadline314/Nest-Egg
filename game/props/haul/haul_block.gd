class_name HaulBlock
extends Node2D
## 後巷裡可以動手擋老鬼的東西（NE-559）：鐵捲門、竹竿、曬衣架。
## 捲門要按住 LIFT_SECONDS 抬到蹲得過去的高度，過去之後按一下拉下來；沒拉下來的話他走到門下會自己頂上去。
## 竹竿和曬衣架推倒之後擋他幾秒，之後躺平在地上。從這一段重來時全部復原（mend）。
## 佔住的格子由搬運戰拿去算他走得到哪裡，這裡不知道他的存在。

const Look := preload("res://game/props/haul/haul_block_look.gd")
const TILE := 16.0
const REACH := Vector2(30.0, 40.0)
## 種類 → 推倒之後擋他幾秒；捲門拉下來就一直擋著。
const STAYS := {&"shutter": 0.0, &"poles": 5.0, &"rack": 5.0}

const LIFT_SECONDS := 1.1
## 抬起來的高度：她蹲著剛好過得去（兩格），門片底桿在這上面一點。
const HALF_OPEN := 36.0
## 他頂上去之後的高度；門片升降多快（每秒像素）。
const WAY_UP := 72.0
const RISE_SPEED := 150.0
const FALL_SPEED := 420.0
## 推倒的東西從站著到倒下要幾秒。
const MOVE_SECONDS := 0.3

signal changed

var id := ""
var kind: StringName
var cells: Array[Vector2i] = []
## 給 haul_block_look.gd 畫的：佔住的那一塊、倒到哪裡（見那邊的說明）、門片底下空了幾像素。
var area := Rect2()
var moved := 0.0
var gap := 0.0

var _used := false
var _left := 0.0
var _lifted := 0.0
var _raised := false
var _let_go := true       ## 上一次按的鍵放開了沒：抬起來的那一下不會接著把門拉下來
var _shoved := false
var _body: StaticBody2D
var _shape: RectangleShape2D
var _shape_node: CollisionShape2D
var _prompt: WorldPrompt
var _texts: PackedStringArray


## 捲門有兩句提示：拉下來、抬起來；其他的只有一句。
func setup(spec: Dictionary, prompt: String, raise_prompt := "") -> void:
	id = str(spec["id"])
	kind = StringName(str(spec["kind"]))
	var box: Array = spec["cells"]   # [x0, x1, y0, y1]
	for x in range(int(box[0]), int(box[1]) + 1):
		for y in range(int(box[2]), int(box[3]) + 1):
			cells.append(Vector2i(x, y))
	area = Rect2(Vector2(int(box[0]), int(box[2])) * TILE, Vector2(int(box[1]) - int(box[0]) + 1, int(box[3]) - int(box[2]) + 1) * TILE)
	position = Vector2(area.get_center().x, area.end.y)
	if spec.has("use"):
		position = Vector2((float(spec["use"][0]) + 0.5) * TILE, float(spec["use"][1]) * TILE)
	_texts = [prompt, raise_prompt]
	if kind == &"shutter":
		_body = StaticBody2D.new()
		_body.top_level = true
		_body.collision_layer = Layers.WORLD
		_shape = RectangleShape2D.new()
		_shape_node = CollisionShape2D.new()
		_shape_node.shape = _shape
		_body.add_child(_shape_node)
		add_child(_body)
	_prompt = WorldPrompt.new()
	_prompt.offset = Vector2(0, -54)
	_prompt.reach_check = in_reach
	add_child(_prompt)
	mend()


func in_reach() -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	return player != null and _near(player.global_position)


func _near(at: Vector2) -> bool:
	var off := absf(at.x - position.x)
	if absf(at.y - position.y) > REACH.y:
		return false
	if kind == &"shutter":
		return off < area.size.x * 0.5 + REACH.x and (not _raised or off > area.size.x * 0.5 + 6.0)   # 人在門下不拉
	return not _used and off < REACH.x


func try_use(at: Vector2) -> bool:
	if not _near(at) or kind == &"shutter" and not (_raised and _let_go):
		return false
	if kind == &"shutter":
		_raised = false
		_let_go = false
		_lifted = 0.0
	else:
		_used = true
		_left = STAYS[kind]
	_refresh()
	return true


## 按著的時候每一格呼叫；抬到頂的那一格回傳 true。
func lift(at: Vector2, delta: float) -> bool:
	if kind != &"shutter" or _raised or not _let_go or not _near(at):
		return false
	_lifted += delta * 1.5   # 抵掉同一格往下滑的那一份
	if _lifted < LIFT_SECONDS:
		return false
	_raised = true
	_let_go = false
	_refresh()
	return true


## 他在 x 的地方：走到抬起來的捲門下面，伸手頂上去。
func shove(x: float) -> void:
	_shoved = _raised and absf(x - area.get_center().x) < area.size.x * 0.5 + 24.0


## 這幾格現在是什麼；空字串＝照地圖。
func tile() -> String:
	if kind == &"shutter":
		return "" if _raised else "#"
	return "#" if _left > 0.0 else ""


## 回到原來的樣子。
func mend() -> void:
	_used = false
	_raised = false
	_shoved = false
	_left = 0.0
	_lifted = 0.0
	moved = 0.0
	gap = 0.0
	_fit_body()
	_refresh()


func _refresh() -> void:
	_prompt.text = _texts[1] if kind == &"shutter" and not _raised else _texts[0]
	changed.emit()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if kind == &"shutter":
		_run_shutter(delta)
		return
	var goal := 0.0 if not _used else (1.0 if _left > 0.0 else 2.0)
	if not is_equal_approx(moved, goal):
		moved = move_toward(moved, goal, delta / MOVE_SECONDS)
		if is_equal_approx(moved, 1.0):
			Fx.dust(area.get_center() + Vector2(0.0, area.size.y * 0.5), 5, 70.0)
			Sfx.play(&"haul_set_down", 0.0)
		queue_redraw()
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_refresh()


func _run_shutter(delta: float) -> void:
	if not Input.is_action_pressed(&"interact"):
		_let_go = true
	if not _raised:
		_lifted = maxf(0.0, _lifted - delta * 0.5)
	var goal := (WAY_UP if _shoved else HALF_OPEN) if _raised else HALF_OPEN * _lifted / LIFT_SECONDS
	if is_equal_approx(gap, goal):
		return
	var was := gap
	gap = move_toward(gap, goal, delta * (RISE_SPEED if goal > gap else FALL_SPEED))
	if was > 0.0 and gap <= 0.0:
		Fx.dust(Vector2(area.get_center().x, area.end.y), 6, 80.0)
		Feel.shake(1.6, 0.14, Vector2.DOWN, area.get_center())
	_fit_body()
	queue_redraw()


## 擋路的那一塊跟著門片的底走。
func _fit_body() -> void:
	if _body == null:
		return
	_shape.size = Vector2(Look.CURTAIN, maxf(area.size.y - gap, 1.0))
	_shape_node.position = Vector2(area.get_center().x, area.position.y + _shape.size.y * 0.5)


## 把畫布移到世界座標的 at（畫的東西都用世界像素）。
func aim(at: Vector2, turn := 0.0) -> void:
	draw_set_transform(at - position, turn)


func _draw() -> void:
	aim(Vector2.ZERO)
	Look.draw(self)
