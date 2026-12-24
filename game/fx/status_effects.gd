class_name StatusEffects
extends RefCounted
## 沾在一個人身上的燒和電（NE-641），誰都能用：帶著受擊框的主人建一個，在自己的物理格呼叫 tick，被打中時呼叫 take。
## 同一種再沾一次只把時間補滿。停下來的效果對同一個人越用越短（STOP_SCALE），過了 FORGET 秒沒再發生才恢復。

## 要停下來時通知主人：stop(種類, 幾秒)。
signal stopped(kind: HitStatusData.Kind, seconds: float)

const RAIN_SPEED := 3.0
const MACHINE_BURN := 0.4
const STOP_SCALE: Array[float] = [1.0, 0.5, 0.25, 0.0]
const FORGET := 6.0
## 電對人沒有用：只看得到一下電花。
const TINGLE := 0.3
const CRACKLE := 0.09
## 最後這幾秒火越燒越小。
const FADE := 1.0
## 身上的火多大：看得到人在做什麼。
const FLAME := 0.45
const MACHINE_MATERIALS: Array[StringName] = [&"metal", &"glass"]

## 不會停下來（頭目）。
var steady := false

var _host: Node2D
var _box: Hurtbox
var _rig: CharacterRig
var _kinds: Dictionary[HitStatusData.Kind, Dictionary] = {}
var _stops := 0
var _calm := 0.0
var _fire: FireFx
var _crackle_left := 0.0


func _init(host: Node2D, box: Hurtbox, rig: CharacterRig = null) -> void:
	_host = host
	_box = box
	_rig = rig


func has(kind: HitStatusData.Kind) -> bool:
	return left(kind) > 0.0


func left(kind: HitStatusData.Kind) -> float:
	return _kinds[kind]["left"] if _kinds.has(kind) else 0.0


func is_machine() -> bool:
	return _box.material_id() in MACHINE_MATERIALS


## share 是還剩幾成時間（被盾擋下時）；jumped＝從別台機器跳過來的電，不再往下跳。
func take(status: HitStatusData, info: DamageInfo, share := 1.0, jumped := false) -> void:
	var seconds := status.seconds * share
	var works := true
	if status.kind == HitStatusData.Kind.BURN and is_machine():
		seconds *= MACHINE_BURN
	elif status.kind == HitStatusData.Kind.SHOCK and not is_machine() and not (status.wet_people and RainLayer.falls_on(_box.center())):
		works = false
		seconds = minf(seconds, TINGLE)
	if seconds <= 0.0:
		return
	var fresh := not has(status.kind)
	var due := 0.0 if fresh else float(_kinds[status.kind]["due"])
	_kinds[status.kind] = {"left": maxf(seconds, left(status.kind)), "data": status, "damage": status.damage if works else 0, "due": due, "team": info.team, "source": info.source_id}
	if fresh and status.jump > 0.0 and not jumped:
		_jump(status, info)
	if fresh and works and status.stop_time > 0.0 and not steady:
		var scale := STOP_SCALE[mini(_stops, STOP_SCALE.size() - 1)]
		_stops += 1
		_calm = 0.0
		if scale > 0.0:
			stopped.emit(status.kind, status.stop_time * scale)


## 電跳到最近的另一台機器。
func _jump(status: HitStatusData, info: DamageInfo) -> void:
	var from := _box.center()
	var nearest: Enemy = null
	var best := status.jump
	for node in _host.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _host or other.is_dying() or not other.status_effects().is_machine():
			continue
		var away := other._center().distance_to(from)
		if away < best:
			nearest = other
			best = away
	if nearest != null:
		Fx.arc(from, nearest._center(), Palette.CYAN, 0.18)
		nearest.status_effects().take(status, info, 1.0, true)


func clear() -> void:
	_kinds.clear()


func tick(delta: float) -> void:
	_calm += delta
	if _calm >= FORGET:
		_stops = 0
	for kind: HitStatusData.Kind in _kinds.keys():
		var now := _kinds[kind]
		var data: HitStatusData = now["data"]
		var speed := RAIN_SPEED if kind == HitStatusData.Kind.BURN and RainLayer.falls_on(_box.center()) else 1.0
		now["due"] += now["damage"] / data.seconds * minf(delta, now["left"] / speed)
		now["left"] -= delta * speed
		if kind == HitStatusData.Kind.BURN:
			if _fire == null:
				_fire = FireFx.attach(_host)
			_fire.cling(_box.contact_bounds(), _host.get(&"velocity"), FLAME * clampf(now["left"] / FADE, 0.0, 1.0), _rig)
		else:
			_crackle(delta)
		if now["left"] <= 0.0:
			_kinds.erase(kind)
		if now["due"] >= 0.999:
			now["due"] -= 1.0
			_hurt(now)
			if _box.health.is_dead:
				_kinds.clear()
				return


## 身上的電花：短短幾段，貼著身體。
func _crackle(delta: float) -> void:
	_crackle_left -= delta
	if _crackle_left > 0.0:
		return
	_crackle_left = CRACKLE * randf_range(0.7, 1.6) * (3.0 if Settings.get_reduce_flashes() else 1.0)
	var area := _box.contact_bounds()
	var at := area.position + area.size * Vector2(randf_range(0.1, 0.9), randf_range(0.1, 0.9))
	var to := (at + Vector2(randf_range(-9.0, 9.0), randf_range(-12.0, 12.0))).clamp(area.position, area.end)
	var floor_y := _host.global_position.y - 3.0  # 不掉到地板下面
	Fx.arc(Vector2(at.x, minf(at.y, floor_y)), Vector2(to.x, minf(to.y, floor_y)), Palette.CYAN, 0.1, 1.0, 0.35, 0)


func _hurt(now: Dictionary) -> void:
	var info := DamageInfo.create(1, now["team"], now["source"])
	info.origin = _host.global_position
	info.contact_point = _box.center()
	info.impact = 0.0
	info.over_time = true
	_box.health.take_damage(info)
