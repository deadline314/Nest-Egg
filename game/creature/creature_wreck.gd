class_name CreatureWreck
extends RefCounted
## 零件式生物失去動力之後的身體（NE-659）：機身有重量，慢慢栽下去；翅膀、推進器、手臂、砲管、腿掛在各自的關節上，
## 掉的時候被風往上帶，落地後垂下來，碰到地板就靠著地板。整張圖不會打轉，每一片各動各的。
## 只管姿勢；往哪裡掉、什麼時候算落地由 EnemyWreck 決定。
## 資料是 art/creatures/<id>.json 的 wreck：
##   tip、rest       掉的時候、躺在地上時機身歪多少（弧度，正＝前端朝下）；either: true 時往被打壞的那一側歪
##   cut             動力幾秒內完全沒了：這段時間還撐著一點，會拍的零件越拍越弱
##   hang            {seconds, at: [x, y], tilt}：先剩一個夾子掛著晃這麼久才掉
##   parts{}         會垂下來的零件：axis＝圖裡它從關節往哪個方向伸（弧度，朝上 -1.57、朝下 1.57、朝前 0、朝後 3.14）、
##                   min／max＝離原本的角度最多轉多少、air＝風吃得動幾成、flap＝[幅度, 每秒幾下]、off＝落地快過這個速度就斷開
## 其餘（weight、fall、slide、hold、damage）是移動用的，見 EnemyWreck。

const GRAVITY := 900.0
const DRAG := 0.011  # 風的力道＝速度平方乘這個；大約每秒 290 像素時和重量相等
const MOST_FORCE := 2600.0
const DAMPING := 3.4
const AIR_DAMPING := 5.0
const TIP_PULL := 16.0
const TIP_KICK := 1.2
const TIP_DAMPING := 3.2
const GROUND_PULL := 90.0
const GROUND_DAMPING := 12.0
const HANG_PULL := 70.0
const HANG_DAMPING := 2.6
const FLOOR_STEP := 0.07
const FLOOR_TRIES := 20
const STILL := 0.25  # 每秒轉不到這麼多弧度就算停了
const NEARLY := 0.02
const SOFT_STOP := 2.0  # 轉到底時比這個慢就停住，快的才彈回來
const TOPPLE := 4.0  # 落地那一震：朝上豎著的零件往自己歪的那邊倒

var power := 1.0  ## 還剩多少動力
var landed := false

var _creature: PartCreature
var _spec: Dictionary
var _limp: Array[Dictionary] = []
var _solid: Array[Dictionary] = []  # 不會垂的那幾片：靠它們著地
var _tilt := 0.0
var _tilt_speed := 0.0
var _side := 1.0
var _pivot := Vector2.ZERO
var _offset := Vector2.ZERO
var _hang_left := 0.0
var _time := 0.0
var _velocity := Vector2.ZERO


## broken＝剛被打壞的零件（馬上垂下來）；kick＝被往哪一邊打（面向座標，+1 往前）。
func _init(creature: PartCreature, spec: Dictionary, broken: StringName, kick: float) -> void:
	_creature = creature
	_spec = spec
	var limp: Dictionary = spec.get("parts", {})
	for part: Dictionary in creature.parts_now():
		var points := PackedVector2Array()
		var sprite := part["sprite"] as CanvasItem  # 會彎的身體是網格（Polygon2D），點已經是關節座標
		var to_joint := Transform2D(0.0, part["still_offset"])
		if sprite is Polygon2D:
			to_joint = to_joint.scaled(part["still_scale"])
		for shape: PackedVector2Array in BodyOutline.shapes_of(BodyOutline.source_of(sprite.texture)):
			points.append_array(to_joint * shape)
		var entry := {"name": str(part["name"]), "joint": part["joint"], "sprite": sprite, "points": points, "rest": float(part["rest_rot"])}
		if not limp.has(entry["name"]):
			_solid.append(entry)
			continue
		entry.merge(limp[entry["name"]])
		var far := 4.0
		for point in points:
			far = maxf(far, (sprite.get_transform() * point).length())
		entry["length"] = far * 0.6
		entry["speed"] = 0.0
		entry["dead"] = not entry.has("flap") or entry["name"] == String(broken)
		_limp.append(entry)
	var hang: Dictionary = spec.get("hang", {})
	_hang_left = float(hang.get("seconds", 0.0))
	_side = signf(kick) if kick != 0.0 and bool(spec.get("either", false)) else 1.0
	if bool(spec.get("either", false)):
		var hit := creature.joint_of(String(broken))
		_side = signf(hit.position.x) if hit != null and hit.position.x != 0.0 else _side
	_pivot = RigLibrary.vec2(hang.get("at")) * Vector2(_side if bool(spec.get("either", false)) else 1.0, 1.0) if _hang_left > 0.0 else _middle()
	_tilt = creature.lean_now()
	_offset = creature.offset_now() - (_pivot - _pivot.rotated(_tilt))
	_tilt_speed = (_side * absf(kick) if bool(spec.get("either", false)) else kick) * TIP_KICK


func hanging() -> bool:
	return _hang_left > 0.0


## 一格：velocity 是世界速度（面向座標），gap 是原點離地板多高（沒有地板是 INF）。回傳機身陷進地板多深（還沒碰到是負的）。
func tick(delta: float, velocity: Vector2, gap: float) -> float:
	_time += delta
	var cut := float(_spec.get("cut", 0.0))
	power = 0.0 if landed or cut <= 0.0 else clampf(1.0 - _time / cut, 0.0, 1.0)
	if _hang_left > 0.0:
		_hang_left -= delta
		if _hang_left <= 0.0:
			_let_go()
	_tip(delta)
	var force := (Vector2(0.0, GRAVITY) - (velocity - _velocity) / maxf(delta, 0.001)).limit_length(MOST_FORCE)
	_velocity = velocity
	for part in _limp:
		_swing(part, delta, force, velocity)
	_place()
	var low := -INF
	for part in _limp:
		_rest_on_floor(part, gap)
		low = maxf(low, _low(part))  # 讓不開的就撐著機身
	for part in _solid:
		low = maxf(low, _low(part))
	return low - gap


## 砸到地：還掛著的零件跟著一震，速度夠快的斷開。回傳斷開的零件名稱。
func land(speed: float) -> PackedStringArray:
	landed = true
	_tilt_speed *= 0.3
	var off := PackedStringArray()
	for part in _limp:
		part["dead"] = true
		var up := Vector2.from_angle(_way(part))
		if up.y < 0.0:
			part["speed"] = float(part["speed"]) + TOPPLE * signf(up.x)
		if part.has("off") and speed >= float(part["off"]) and (part["joint"] as Node2D).visible:
			off.append(part["name"])
	return off


func still() -> bool:
	return absf(_tilt_speed) < STILL and absf(_goal() - _tilt) < NEARLY and _limp.all(func(part: Dictionary) -> bool: return absf(float(part["speed"])) < STILL)


## 機身中心（面向座標）。
func center() -> Vector2:
	return _creature.offset_now() + _middle().rotated(_tilt)


func tilt() -> float:
	return _tilt


func _middle() -> Vector2:
	for part in _solid:
		if (part["sprite"] as CanvasItem).is_visible_in_tree():
			return (part["joint"] as Node2D).position
	return Vector2.ZERO


## 最後一個夾子也鬆了：從掛著的那個姿勢開始掉，不跳一格。
func _let_go() -> void:
	var before := _offset + _pivot - _pivot.rotated(_tilt)
	_pivot = _middle()
	_offset = before - (_pivot - _pivot.rotated(_tilt))


## 機身要歪到哪裡。
func _goal() -> float:
	if _hang_left > 0.0:
		return -_side * float((_spec["hang"] as Dictionary).get("tilt", 0.3))
	return _side * (float(_spec.get("rest", 0.0)) if landed else float(_spec.get("tip", 0.0)) * (1.0 - power))


func _tip(delta: float) -> void:
	var pull := HANG_PULL if _hang_left > 0.0 else GROUND_PULL if landed else TIP_PULL
	var damping := HANG_DAMPING if _hang_left > 0.0 else GROUND_DAMPING if landed else TIP_DAMPING
	_tilt_speed += ((_goal() - _tilt) * pull - _tilt_speed * damping) * delta
	_tilt += _tilt_speed * delta


func _swing(part: Dictionary, delta: float, force: Vector2, velocity: Vector2) -> void:
	var joint := part["joint"] as Node2D
	if not bool(part["dead"]):
		if power <= 0.0 and float(_spec.get("cut", 0.0)) > 0.0 and not bool(_spec.get("keeps_flapping", false)):
			part["dead"] = true
		else:
			var flap: Array = part["flap"]
			var turn := TAU * float(flap[1]) * _time
			var share := 1.0 if bool(_spec.get("keeps_flapping", false)) else maxf(power, 0.2)
			joint.rotation = lerp_angle(joint.rotation, float(part["rest"]) + float(flap[0]) * share * sin(turn), 0.6)
			return
	var air := float(part.get("air", 0.0))
	var pull := force - velocity * velocity.length() * DRAG * air
	var way := Vector2.from_angle(_way(part))
	var speed := float(part["speed"])
	speed += way.cross(pull) / float(part["length"]) * delta
	speed -= speed * minf(1.0, (DAMPING + AIR_DAMPING * air) * delta)
	var turned := joint.rotation - float(part["rest"]) + speed * delta
	var held := clampf(turned, float(part.get("min", -PI)), float(part.get("max", PI)))
	if held != turned:
		speed = speed * -0.25 if absf(speed) > SOFT_STOP else 0.0
	joint.rotation = float(part["rest"]) + held
	part["speed"] = speed


## 這個零件現在往哪個方向伸（面向座標）。
func _way(part: Dictionary) -> float:
	var joint := part["joint"] as Node2D
	return _tilt + _parent_turn(joint) + joint.rotation + float(part.get("axis", PI * 0.5))


func _parent_turn(joint: Node2D) -> float:
	var turn := 0.0
	var above := joint.get_parent() as Node2D
	while above != null and above != _creature and above.get_parent() != _creature:
		turn += above.rotation
		above = above.get_parent() as Node2D
	return turn


func _place() -> void:
	_creature.place_root(_offset + _pivot - _pivot.rotated(_tilt), _tilt)


## 碰到地板的零件往上讓，不穿進地裡：兩邊都試，轉得少的那邊；都讓不開就停在最高的地方。
func _rest_on_floor(part: Dictionary, gap: float) -> void:
	var joint := part["joint"] as Node2D
	var least := _low(part)
	if least <= gap or not joint.visible:
		return
	var from := joint.rotation
	var best := from
	var rest := float(part["rest"])
	for i in range(1, FLOOR_TRIES + 1):
		for way: float in [1.0, -1.0]:
			joint.rotation = from + way * i * FLOOR_STEP
			if joint.rotation - rest < float(part.get("min", -PI)) or joint.rotation - rest > float(part.get("max", PI)):
				continue
			var low := _low(part)
			if low < least:
				least = low
				best = joint.rotation
			if low <= gap:
				break
		if least <= gap:
			break
	joint.rotation = best
	if least <= gap:
		_settle_on(part, gap, signf(best - from))
	if landed:
		part["speed"] = 0.0
	elif signf(float(part["speed"])) != signf(best - from):
		part["speed"] = float(part["speed"]) * -0.2


## 剛好碰到地板的那個角度：不留一格一格的跳動。
func _settle_on(part: Dictionary, gap: float, way: float) -> void:
	var joint := part["joint"] as Node2D
	var clear := joint.rotation
	var into := clear - way * FLOOR_STEP
	for i in 5:
		joint.rotation = (clear + into) * 0.5
		if _low(part) <= gap:
			clear = joint.rotation
		else:
			into = joint.rotation
	joint.rotation = clear


## 這一片最低的地方（面向座標的 y，越大越低）。
func _low(part: Dictionary) -> float:
	var sprite := part["sprite"] as CanvasItem
	if not sprite.is_visible_in_tree():
		return -INF
	var at := _creature.get_global_transform().affine_inverse() * sprite.get_global_transform()
	var low := -INF
	for point: Vector2 in part["points"]:
		low = maxf(low, at.x.y * point.x + at.y.y * point.y + at.origin.y)
	return low
