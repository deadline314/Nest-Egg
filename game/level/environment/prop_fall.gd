extends Node
## 重物被打倒、打掉的落法（NE-662，設計見 design/11-free-assets/PROP_WEIGHT.md）。擺設資料的 impacts 寫哪一種就是哪一種：
## tip：櫃子、點唱機。先晃，然後慢慢傾斜，過了一半才倒，沿著倒下的地方揚一排灰，旁邊的小東西跳一下。
## unhook：掛在牆上的招牌。先掉一邊掛著晃，再打才整塊落地。
## 沒有地方可以倒（旁邊是牆、地面斷了）就只晃不倒。倒了以後的樣子會存檔。

const PropDrawers := preload("res://game/level/environment/prop_drawers.gd")
const GRAVITY := 1300.0
## 倒下的快慢：越大，前半段越慢、最後越快。
const TIP_CURVE := 4.4
const TIP_BOUNCE := 0.05
## 打過要倒的次數的這一部分以後，每一下都看得到它晃。
const ROCKS_AFTER := 0.35
## 招牌釘在離上角多遠的地方（寬的比例）。
const HOOK_INSET := 0.12
const NEAR_SCREEN := 340.0

var kind: StringName
## 倒向、掉下來的是哪一邊；0＝還好好的。
var side := 0.0
## 招牌已經整塊落地。
var down := false

var _impact: PropImpact
var _prop: PropNode
var _spec: Dictionary
var _worn := 0.0
var _tween: Tween
## 倒下時滑出來的抽屜；這件沒有抽屜就是空的。
var _drawers: PropDrawers


func setup(impact: PropImpact, prop: PropNode, p_kind: StringName) -> void:
	kind = p_kind
	name = "PropFall"
	_impact = impact
	_prop = prop
	_spec = PropImpact.spec(kind)


## 又被打了一下。weight：子彈 1，刀和爆炸比較重。
func push(at: Vector2, along: Vector2, weight: float) -> void:
	if down or (kind == &"tip" and side != 0.0):
		return
	_worn += weight
	var enough := _worn >= float(_spec.get("hits", 8))
	if kind == &"tip":
		var way := 1.0 if along.x >= 0.0 else -1.0
		if enough and _has_room(way):
			_tip(way)
		elif _worn >= float(_spec.get("hits", 8)) * ROCKS_AFTER:
			_rock(way)
	elif side == 0.0:
		if enough:
			_let_go(1.0 if _prop.to_local(at).x >= _prop.data.size.x * 0.5 else -1.0)
	elif enough and not _swinging_free():
		_drop_sign()


## 存檔用的一個字；還好好的就是空的。
func saved() -> String:
	return "" if side == 0.0 else "%s:%d" % [kind, int(side) * (2 if down else 1)]


## 讀檔：直接是倒好的樣子，不重演。
func restore(state: int) -> void:
	side = signf(state)
	if side == 0.0:
		return
	if kind == &"tip":
		_open_drawers()
		_lean(PI * 0.5)
		if _drawers != null:
			_drawers.spill(_corner_world(), side)
	elif absi(state) > 1:
		down = true
		var floor_y := _floor_under()
		if is_finite(floor_y):
			_place(Vector2(_center().x, floor_y - _lying_half()), _lying_angle())
	else:
		_hang(_hang_angle())


# --- 櫃子 -----------------------------------------------------------------

func _tip(way: float) -> void:
	side = way
	_kill()
	_play("sound")
	_open_drawers()
	_tween = _start()
	_tween.tween_method(func(t: float) -> void: _lean(PI * 0.5 * sinh(TIP_CURVE * t) / sinh(TIP_CURVE)), 0.0, 1.0, float(_spec.get("seconds", 1.1)))
	_tween.tween_callback(_tipped)
	_tween.tween_method(func(t: float) -> void: _lean(PI * 0.5 - TIP_BOUNCE * sin(PI * t)), 0.0, 1.0, 0.17)


func _tipped() -> void:
	var size := _prop.data.size
	var foot := _corner_world()
	for i in 5:
		Fx.dust(foot + Vector2(side * size.y * (i + 0.5) / 5.0, 0.0), 3, 16.0)
	var middle := foot + Vector2(side * size.y * 0.5, -size.x * 0.5)
	if _impact.on_screen(middle, NEAR_SCREEN):
		Feel.hitstop(float(_spec.get("hitstop", 0.04)))
	_impact.fell(kind, middle, size.y * 0.5)
	if _drawers != null:
		_drawers.spill(foot, side)
		_impact.scatter_papers(foot + Vector2(side * size.y * 0.8, -size.x * 0.6), Vector2(side, 0.0))
	for node in get_tree().get_nodes_in_group(PropImpact.GROUP):
		var other := node as PropImpact
		if other != null and other != _impact:
			other.jolt(middle, size.y * 1.4)


func _open_drawers() -> void:
	_drawers = PropDrawers.attach(_prop, PropImpact.drawers_of(_prop.data.id), side) as PropDrawers


## 倒向 side 那一邊：以那一邊的底角為軸。
func _lean(angle: float) -> void:
	var corner := _corner()
	_prop.rotation = angle * side
	_prop.position = _prop.home + corner - corner.rotated(angle * side)
	if _drawers != null:
		_drawers.slide(angle / (PI * 0.5))


func _rock(way: float) -> void:
	if Settings.get_reduce_ui_motion() or (_tween != null and _tween.is_running()):
		return
	side = way
	_tween = _start()
	_tween.tween_method(func(t: float) -> void:
		side = way
		_lean(0.05 * sin(PI * t) * (1.0 - t * 0.5))
		side = 0.0
	, 0.0, 1.0, 0.32)
	side = 0.0


## 倒下去的那一片地面是平的、沒有斷，中間也沒有牆。
func _has_room(way: float) -> bool:
	var size := _prop.data.size
	side = way
	var foot := _corner_world()
	side = 0.0
	for part: float in [0.35, 0.7, 1.0]:
		var ground := Fx.floor_y_below(foot + Vector2(way * size.y * part, -6.0), 40.0)
		if not is_finite(ground) or absf(ground - foot.y) > 5.0:
			return false
	var ray := PhysicsRayQueryParameters2D.create(foot + Vector2(-way * 2.0, -size.x * 0.5), foot + Vector2(way * size.y, -size.x * 0.5), Layers.WORLD)
	return _prop.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _corner() -> Vector2:
	return Vector2(_prop.data.size.x if side > 0.0 else 0.0, _prop.data.size.y)


func _corner_world() -> Vector2:
	return (_prop.get_parent() as Node2D).to_global(_prop.home + _corner())


# --- 招牌 -----------------------------------------------------------------

## 被打的那一邊先鬆脫，另一邊還掛著：像鐘擺一樣晃到停。
func _let_go(way: float) -> void:
	side = way
	_worn = 0.0
	_kill()
	_play("sound")
	_prop.flutter(0.5, 0.3)
	Fx.sparks(_prop.to_global(Vector2(_prop.data.size.x * (0.5 + 0.4 * side), 2.0)), Palette.WARNING, 4, 90.0, 0.3)
	var rest := _hang_angle()
	if Settings.get_reduce_ui_motion():
		_hang(rest)
		return
	_tween = _start()
	_tween.tween_method(func(t: float) -> void: _hang(rest * (1.0 - exp(-2.0 * t) * cos(7.0 * t))), 0.0, 2.6, 2.6)
	_tween.tween_callback(_hang.bind(rest))


## 剛鬆脫還在往下甩的時候，不會馬上又被同一串子彈打下來。
func _swinging_free() -> bool:
	return _tween != null and _tween.is_running() and _tween.get_total_elapsed_time() < 0.6


func _drop_sign() -> void:
	var floor_y := _floor_under()
	if not is_finite(floor_y):
		return
	down = true
	_kill()
	var from := _center()
	var turned := _prop.global_rotation
	var to_y := floor_y - _lying_half()
	var seconds := sqrt(2.0 * maxf(to_y - from.y, 4.0) / GRAVITY)
	_play("sound")
	_tween = _start()
	_tween.tween_method(func(t: float) -> void: _place(Vector2(from.x, lerpf(from.y, to_y, t * t)), lerp_angle(turned, _lying_angle(), t)), 0.0, 1.0, seconds)
	_tween.tween_callback(func() -> void:
		Fx.dust(Vector2(from.x, floor_y), 3, 18.0)
		_impact.fell(kind, Vector2(from.x, to_y), 14.0))
	# 落地彈一下，一頭先翹起來再躺平。
	_tween.tween_method(func(t: float) -> void: _place(Vector2(from.x, to_y - 3.0 * sin(PI * t)), _lying_angle() + side * 0.09 * sin(PI * t)), 0.0, 1.0, 0.2)


func _hang(angle: float) -> void:
	var hook := Vector2(_prop.data.size.x * (HOOK_INSET if side > 0.0 else 1.0 - HOOK_INSET), 2.0)
	_prop.rotation = angle
	_prop.position = _prop.home + hook - hook.rotated(angle)


## 只剩一邊掛著，重心垂在釘子正下方時的角度。
func _hang_angle() -> float:
	var size := _prop.data.size
	var hook := Vector2(size.x * (HOOK_INSET if side > 0.0 else 1.0 - HOOK_INSET), 2.0)
	return PI * 0.5 - (size * 0.5 - hook).angle()


## 落地後長的那一邊貼著地面。
func _lying_angle() -> float:
	return side * PI * 0.5 if _prop.data.size.y > _prop.data.size.x else 0.0


func _lying_half() -> float:
	return minf(_prop.data.size.x, _prop.data.size.y) * 0.5


func _center() -> Vector2:
	return _prop.to_global(_prop.data.size * 0.5)


func _place(center: Vector2, angle: float) -> void:
	_prop.global_rotation = angle
	_prop.global_position = center - (_prop.data.size * 0.5).rotated(angle)


func _floor_under() -> float:
	return Fx.floor_y_below(_center(), PropImpact.FALL_REACH)


# --- 共用 -----------------------------------------------------------------

func _start() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)


func _kill() -> void:
	if _tween != null:
		_tween.kill()


func _play(field: String) -> void:
	if _spec.has(field):
		Sfx.play(StringName(str(_spec[field])), float(_spec.get("volume", -6.0)))
