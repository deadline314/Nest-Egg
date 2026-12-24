class_name TetheredDog
extends Node2D
## 繞著柱子走的看門狗（ST-90 的 2-1）：鍊子每繞一圈就短一截，牠離柱子愈來愈近，最後被扯住；反方向走就一圈一圈鬆開。
## 狗用看門狗原本的骨架（PartCreature），這裡只管牠走到哪、在柱子前面還是後面，並畫柱子與鍊子。由 StreetAct 擺放與帶動。

const WIDE := 46.0      # 鍊子全放開時，牠離柱子多遠
const TIGHT := 24.0     # 繞滿時
const POLE_WIDTH := 4.0
const POLE_HEIGHT := 74.0
const HOOK := 27.0      # 鍊子繞在柱子上的高度
const COLLAR := Vector2(24.0, -31.0)   # 頸圈在腳底中心的哪裡（面向右）

## 圖層（相對於柱子）：狗的零件佔 -3～3。窗子裡的東西全部要排在街上的角色後面，所以排得很緊：狗在後 < 柱子 < 牽牠的人 < 狗在前。
const LAYER := WorldLayers.ENTITY_BEHIND - 3
const PERSON_LAYER := 5
const AHEAD := 22
const BEHIND := -4

## 繞了幾圈（可以有小數）；走的方向由變化的正負決定。
var turns := 0.0
## 繞滿的圈數。
var full := 3.0
## 牽著牠的人的手（世界座標）；INF＝沒有人牽。
var leash := Vector2.INF
## 解開之後牠走到哪（離柱子多遠）；INF＝還拴著。
var loose_x := INF

var _dog := PartCreature.new()
var _behind := Node2D.new()
var _front := Node2D.new()
var _state := &"idle"
var _facing := 1
var _x := 0.0


func _ready() -> void:
	_behind.draw.connect(_draw_behind)
	_front.z_index = AHEAD + 3
	_front.draw.connect(_draw_front)
	add_child(_behind)
	add_child(_dog)
	add_child(_front)
	if not _dog.setup("watchdog"):
		push_error("[TetheredDog] 看門狗的外觀讀不到，只畫柱子")
	settle(0.0)


## 直接到繞了幾圈的樣子（開演前、已經演過）。
func settle(to: float) -> void:
	turns = to
	leash = Vector2.INF
	loose_x = INF
	_x = _spot().x
	_dog.position.x = _x
	_state = &"idle"


func show_state(state: StringName) -> void:
	_state = state


## 牠現在在柱子前面（靠鏡頭這一側）嗎。
func is_in_front() -> bool:
	return loose_x != INF or sin(turns * TAU) >= 0.0


func facing() -> int:
	return _facing


## 頸圈的世界位置。
func collar() -> Vector2:
	return _dog.global_position + Vector2(COLLAR.x * _facing, COLLAR.y)


func _spot() -> Vector2:
	if loose_x != INF:
		return Vector2(loose_x, 0.0)
	var reach := lerpf(WIDE, TIGHT, clampf(turns / full, 0.0, 1.0))
	return Vector2(-cos(turns * TAU) * reach, 0.0)


func _physics_process(delta: float) -> void:
	var before := _x
	_x = _spot().x
	var speed := (_x - before) / maxf(delta, 0.0001)
	var moving := absf(speed) > 3.0
	if moving:
		_facing = 1 if speed > 0.0 else -1
	_dog.position.x = _x
	_dog.z_index = AHEAD if is_in_front() else BEHIND
	_dog.animate(delta, _state, Vector2(speed, 0.0), _facing)
	_behind.queue_redraw()
	_front.queue_redraw()
	queue_redraw()


## 柱子和繞在上面的鍊子。
func _draw() -> void:
	draw_set_transform(Vector2.ZERO, -PI * 0.5)
	GearArt.draw_rail(self, 0.0, POLE_HEIGHT, 0.0, POLE_WIDTH)
	draw_set_transform(Vector2.ZERO, 0.0)
	if loose_x != INF:
		return
	for i in ceili(turns):
		var y := -HOOK - 3.0 * i
		GearArt.draw_chain(self, Vector2(-POLE_WIDTH * 0.5 - 0.6, y + 1.2), Vector2(POLE_WIDTH * 0.5 + 0.6, y - 1.2), 1.0)


func _draw_behind() -> void:
	if not is_in_front():
		_draw_free(_behind)


func _draw_front() -> void:
	if is_in_front():
		_draw_free(_front)


## 從柱子到頸圈；有人牽著就先經過他的手。
func _draw_free(canvas: Node2D) -> void:
	var from := Vector2(0.0, -HOOK - 3.0 * maxf(0.0, ceilf(turns) - 1.0))
	var neck := to_local(collar())
	var taut := turns >= full - 0.05 and _state != &"idle"
	if leash.is_finite():
		if loose_x == INF:
			GearArt.draw_chain(canvas, from, to_local(leash), 7.0)
		GearArt.draw_chain(canvas, to_local(leash), neck, 3.0)
	else:
		GearArt.draw_chain(canvas, from, neck, 0.0 if taut else lerpf(12.0, 3.0, clampf(turns / full, 0.0, 1.0)))
