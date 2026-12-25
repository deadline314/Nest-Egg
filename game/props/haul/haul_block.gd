class_name HaulBlock
extends Node2D
## 後巷裡可以動手擋他的東西（NE-559）：鐵捲門、竹竿、雨棚的積水、推車，擋幾秒；門閂、摺梯與卡住的捲門打開後一直留著。
## 捲門要按住 LIFT_SECONDS 才抬得起來，中途放手會往下滑。
## 每樣只能用一次。佔住的格子由搬運戰拿去算他走得到哪裡，這裡不知道他的存在。

const Look := preload("res://game/props/haul/haul_block_look.gd")
const TILE := 16.0
const REACH := Vector2(30.0, 40.0)
## 種類 → [擋幾秒（0＝一直留著）, 用過之後那幾格變成什麼, 凜自己過不過得去]
const KINDS := {
	&"shutter": [5.0, "#", false],
	&"poles": [5.0, "#", true],
	&"water": [5.0, "#", true],
	&"cart": [5.0, "#", true],
	&"bolt": [0.0, ".", false],
	&"lift": [0.0, ".", false],
	&"ladder": [0.0, "=", false],
}

const LIFT_SECONDS := 1.5
## 從原本的樣子變成用過的樣子要幾秒。
const MOVE_SECONDS := 0.3
## 停在坡上的推車自己滑下去：越滑越快，到坡底才擋得住人。
const SLIDE_SECONDS := 0.95
const LEVELS_OUT := 14.0
const WHEEL := 4.5

signal changed

var id := ""
var kind: StringName
var cells: Array[Vector2i] = []
var used := false

var lifted := 0.0

## 給 haul_block_look.gd 畫的：佔住的那一塊、推車還沒推的時候停在哪（世界像素、斜幾弧度）、動到哪裡（見那邊的說明）。
var area := Rect2()
var rest := Vector2.ZERO
var rest_tilt := 0.0
var moved := 0.0

var _left := 0.0
var _body: StaticBody2D


func setup(spec: Dictionary, prompt: String) -> void:
	id = str(spec["id"])
	kind = StringName(str(spec["kind"]))
	var box: Array = spec["cells"]   # [x0, x1, y0, y1]
	for x in range(int(box[0]), int(box[1]) + 1):
		for y in range(int(box[2]), int(box[3]) + 1):
			cells.append(Vector2i(x, y))
	position = Vector2((float(spec["use"][0]) + 0.5) * TILE, float(spec["use"][1]) * TILE)
	area = Rect2(Vector2(int(box[0]), int(box[2])) * TILE, Vector2(int(box[1]) - int(box[0]) + 1, int(box[3]) - int(box[2]) + 1) * TILE)
	var parked: Array = spec.get("rest", [(float(box[0]) + float(box[1]) + 1.0) * 0.5, int(box[3]) + 1, 0.0])   # [欄, 列, 斜幾度]
	rest = Vector2(float(parked[0]), float(parked[1])) * TILE
	rest_tilt = deg_to_rad(float(parked[2]))
	_body = StaticBody2D.new()
	_body.top_level = true
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(area.size.x, 6.0) if kind == &"ladder" else area.size
	shape.shape = rect
	shape.position = Vector2(area.get_center().x, area.position.y + 3.0) if kind == &"ladder" else area.get_center()
	shape.one_way_collision = kind == &"ladder"
	_body.add_child(shape)
	add_child(_body)
	var words := WorldPrompt.new()
	words.text = prompt
	words.offset = Vector2(0, -54)
	words.reach_check = in_reach
	add_child(words)
	_apply()


func in_reach() -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	return not used and player != null and _near(player.global_position)


func _near(at: Vector2) -> bool:
	return not used and absf(at.x - position.x) < REACH.x and absf(at.y - position.y) < REACH.y


func try_use(at: Vector2) -> bool:
	if kind == &"lift" or not _near(at):
		return false
	restore()
	_left = float(KINDS[kind][0])
	_apply()
	return true


## 已經用過：讀檔時不再擋路，但打開的門與放下的梯子還在。
func restore() -> void:
	used = true
	_apply()


## 按著的時候每一格呼叫；抬到頂回傳 true。
func lift(at: Vector2, delta: float) -> bool:
	if kind != &"lift" or not _near(at):
		return false
	lifted += delta * 1.5   # 抵掉同一格往下滑的那一份
	queue_redraw()
	if lifted < LIFT_SECONDS:
		return false
	restore()
	return true


func _physics_process(delta: float) -> void:
	if kind == &"lift" and not used and lifted > 0.0:
		lifted = maxf(0.0, lifted - delta * 0.5)
	_move(delta)
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_apply()


## 這幾格現在是什麼；空字串＝照地圖。
func tile() -> String:
	if kind in [&"bolt", &"lift"]:
		return "." if used else "#"
	if kind == &"ladder":
		return "=" if used else "."
	return "#" if _left > 0.0 and not is_sliding() else ""


func is_sliding() -> bool:
	return rest_tilt != 0.0 and used and moved < 1.0


## 推車現在在哪裡、車身斜幾弧度、輪子轉了幾弧度。
func cart_at() -> Vector2:
	var there := Vector2(area.get_center().x, area.end.y)
	var out := minf(moved, 1.0)
	var x := lerpf(rest.x, there.x, out * out if rest_tilt != 0.0 else out)
	return Vector2(x, minf(there.y, rest.y + (x - rest.x) * tan(rest_tilt)))


func cart_turn() -> float:
	var bottom := rest.x + (area.end.y - rest.y) / tan(rest_tilt) if rest_tilt != 0.0 else rest.x
	return rest_tilt * (1.0 - smoothstep(bottom - LEVELS_OUT, bottom + LEVELS_OUT, cart_at().x))


func wheel_turn() -> float:
	return (cart_at().x - rest.x) / WHEEL


func _apply() -> void:
	var solid := tile() in ["#", "="] and not bool(KINDS[kind][2])
	_body.collision_layer = 0 if not solid else (Layers.PLATFORM if kind == &"ladder" else Layers.WORLD)
	changed.emit()
	queue_redraw()


func _move(delta: float) -> void:
	var goal := lifted / LIFT_SECONDS * 0.8 if kind == &"lift" and not used else float(used)
	if used and _left <= 0.0:
		match kind:
			&"shutter": goal = 0.0
			&"poles": goal = 2.0
	if not is_equal_approx(moved, goal):
		var sliding := is_sliding()
		moved = move_toward(moved, goal, delta / (SLIDE_SECONDS if sliding else MOVE_SECONDS))
		if sliding and not is_sliding():
			Fx.dust(cart_at(), 6, 80.0)
			Sfx.play(&"haul_set_down", 2.0)
			_apply()
		queue_redraw()
	elif kind == &"water" and _left > 0.0:
		queue_redraw()


## 把畫布移到世界座標的 at（畫的東西都用世界像素）。
func aim(at: Vector2, turn := 0.0) -> void:
	draw_set_transform(at - position, turn)


func _draw() -> void:
	aim(Vector2.ZERO)
	Look.draw(self)
