class_name CorpseLedge
extends RefCounted
## 倒在平台邊緣的身體（NE-589）：骨盆在平台外就整個滑出去往下掉；骨盆還在平台上就往內挪一點，懸空的頭和手腳往下垂。
## 只在倒到一半與躺定時各看一次腳下的邊緣，不做物理模擬；門檻在 art/rigs/death_sets.json 的 ledge。

const CHECKS: PackedFloat32Array = [0.5, 1.0]  # 倒下進行到這些比例時看一次邊緣
const REACH := 44  # 從骨盆往兩側最遠看幾像素
const STEP := 4
const NO_EDGE := 1000.0
const PROBE := 6.0  # 腳底上下各多少像素內有地面就算踩得到
const NUDGE_SPEED := 40.0
const WALL_SPEED := 110.0  # 倒在牆邊時，身體從牆裡滑出來最多多快
const WALL_HEIGHT := 8.0  # 腳底上方多高有東西擋著就算牆
const WALL_ROOM := 5.0  # 骨頭的關節離牆至少這麼遠（頭的半徑）
const TIP_ROOM := 40.0  # 離地剩這麼多像素時開始把身體轉回水平

var _age := 0.0
var _checks := 0
var _slide := 0.0  # 往哪一側滑出去（-1、1）；0＝沒有
var _falling := false
var _nudge := 0.0  # 還要往平台內挪幾像素（有正負）
var _nudged := false
var _walls := Vector2(-INF, INF)  # 兩側的牆（世界 x）
var _walls_seen := false
var _edges := Vector2(-INF, INF)  # 撐得住的範圍（世界 x）；INF＝還沒看或看不到邊緣


static func tuning(key: String, fallback: float) -> float:
	var ledge: Variant = RigLibrary.load_json(HumanoidAnimator.DEATH_SETS).get("ledge")
	return float((ledge as Dictionary).get(key, fallback)) if ledge is Dictionary else fallback


## 每個物理步在移動之前呼叫：改 body 的水平速度，並把邊緣與傾斜寫進 input 給動畫用。
func tick(delta: float, body: CharacterBody2D, rig: CharacterRig, input: RigInput) -> void:
	var fall := rig.fall_time()
	if fall <= 0.0:
		return
	_age += delta
	var tip := 0.0
	if not body.is_on_floor():
		_checks = 0
		_edges = Vector2(-INF, INF)
		_walls_seen = false
		_falling = _slide != 0.0
		if _falling:
			tip = tuning("tip", 0.9) * _room_below(body) / TIP_ROOM
	else:
		if _falling:
			_falling = false
			_slide = 0.0
		if _slide == 0.0 and _checks < CHECKS.size() and _age >= fall * CHECKS[_checks]:
			_checks += 1
			_look(body, rig)
		if _slide != 0.0:
			body.velocity.x = _slide * tuning("slide_speed", 90.0)
			tip = tuning("tip", 0.9) * 0.5
		elif _nudge != 0.0:
			var step := clampf(_nudge, -NUDGE_SPEED * delta, NUDGE_SPEED * delta)
			body.velocity.x = step / delta
			_nudge -= step
		if _slide == 0.0:
			_clear_walls(delta, body, rig)
	var side := _slide if tip > 0.0 else signf(input.death_tip) * input.facing
	input.death_tip = move_toward(input.death_tip, tip * side * input.facing, 6.0 * delta)
	_write_edges(rig, input)


## 倒在牆邊（NE-593）：頭或腳快要伸進牆裡時，身體往外滑開，像順著牆滑下來。
func _clear_walls(delta: float, body: CharacterBody2D, rig: CharacterRig) -> void:
	if not _walls_seen:
		_walls_seen = true
		_walls = Vector2(_wall(body, -1), _wall(body, 1))
	if is_inf(_walls.x) and is_inf(_walls.y):
		return
	var span := _span(rig)
	var out := maxf(0.0, _walls.x + WALL_ROOM - span.x) - maxf(0.0, span.y - _walls.y + WALL_ROOM)
	if out != 0.0:
		body.velocity.x = clampf(out / delta, -WALL_SPEED, WALL_SPEED)


## 往一側看身體長度內的牆，回傳牆面的世界 x；沒有就是無限遠。
func _wall(body: CharacterBody2D, side: int) -> float:
	var from := body.global_position - Vector2(0.0, WALL_HEIGHT)
	var hit := _ray(body, from, from + Vector2(side * REACH, 0.0), false)
	return side * INF if hit.is_empty() else (hit["position"] as Vector2).x


## 頭和兩腳最左與最右的世界 x。
func _span(rig: CharacterRig) -> Vector2:
	var span := Vector2(INF, -INF)
	for bone: StringName in [&"head", &"foot_front", &"foot_back"]:
		if rig.has_bone(bone):
			var x := rig.bone(bone).global_position.x
			span = Vector2(minf(span.x, x), maxf(span.y, x))
	return span


## 世界座標的邊緣換成骨架座標（面向左時左右互換）。
func _write_edges(rig: CharacterRig, input: RigInput) -> void:
	input.death_ledge = RigInput.NO_LEDGE
	for edge: float in [_edges.x, _edges.y]:
		if not is_finite(edge):
			continue
		var x := rig.to_local(Vector2(edge, 0.0)).x
		if (edge == _edges.x) == (input.facing > 0):
			input.death_ledge.x = x
		else:
			input.death_ledge.y = x


func _look(body: CharacterBody2D, rig: CharacterRig) -> void:
	var hip := rig.bone(&"hip").global_position.x
	var from := NAN
	for x: float in [hip, body.global_position.x, body.global_position.x - 8.0, body.global_position.x + 8.0]:
		if _supported(body, x):
			from = x
			break
	if is_nan(from):
		return
	_edges = Vector2(_edge(body, from, -1), _edge(body, from, 1))
	if hip < _edges.x or hip > _edges.y:
		_slide = -1.0 if hip < _edges.x else 1.0
		return
	if _nudged:
		return
	_nudged = true
	var span := _span(rig)
	# 兩頭都懸空的窄平台不挪：挪了只會讓另一頭更出去。
	if (span.x < _edges.x) != (span.y > _edges.y):
		_nudge = tuning("nudge", 5.0) * (1.0 if span.x < _edges.x else -1.0)


## 往一側走到沒有地面為止，回傳邊緣的世界 x（精確到 1 像素）；看得到的範圍內都有地面就回傳無限遠。
func _edge(body: CharacterBody2D, from: float, side: int) -> float:
	var reached := 0
	while _supported(body, from + side * (reached + STEP)):
		reached += STEP
		if reached >= REACH:
			return side * INF
	while _supported(body, from + side * (reached + 1)):
		reached += 1
	return from + side * reached


## 牆裡面也算有東西撐著，頭手才不會在牆邊往下垂。
func _supported(body: CharacterBody2D, x: float) -> bool:
	var at := Vector2(x, body.global_position.y)
	return not _ray(body, at + Vector2(0.0, -PROBE), at + Vector2(0.0, PROBE)).is_empty()


func _room_below(body: CharacterBody2D) -> float:
	var hit := _ray(body, body.global_position, body.global_position + Vector2(0.0, TIP_ROOM))
	return TIP_ROOM if hit.is_empty() else (hit["position"] as Vector2).y - body.global_position.y


func _ray(body: CharacterBody2D, from: Vector2, to: Vector2, from_inside := true) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, Layers.SOLID)
	query.hit_from_inside = from_inside
	return body.get_world_2d().direct_space_state.intersect_ray(query)
