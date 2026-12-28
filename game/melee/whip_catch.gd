class_name WhipCatch
extends RefCounted
## 連招的捲住與拉（NE-653）：纏在哪裡決定拉的結果，見 Grip。
## 鞭子的完美格擋（NE-654）：鞭梢捲住打過來的東西，帶著轉半圈再丟回去。
## 子彈跟著鞭梢走，丟出去才重新飛；同一鞭捲到好幾發時只留第一發，其餘消失，丟向離玩家最近的那個開槍的人，倍率只算一次。
## 近戰的人被捲住拿武器的手，她退一步收鞭，他往前撲倒。鞭梢走到哪裡由 MeleeHeld 照這裡的進度畫。

## 反擊動作進行到幾成時放手。
const THROW_AT := 0.62
## 捲到人時從第幾成開始往回扯、扯到離她多近就停（兩個人的身體不疊在一起）；她自己往後退的速度。
const YANK_FROM := 0.3
const YANK_NEAR := 44.0
const STEP_BACK := 170.0
## 被扯倒的人離地多高（往上的速度）、起飛到跪下大約幾秒（算進踉蹌的時間，總共和其他武器一樣長）。
const YANK_LIFT := 60.0
const YANK_FALL := 0.4
## 連招捲住的是哪裡（NE-653）：拉的時候各有不同結果。
enum Grip { NONE, HAND, FOOT, HEAD, BODY, THING }
## 捲住的人停多久（等著被拉）；拉到第幾成放開；腳、頭、身體被拉之後多久站得起來。
const WRAP_STUN := 0.7
const STUN_AGAIN := 24  # 按著不放時每幾個物理格再定住他一次
## 走開到招式距離的幾倍就繃不住，直接拉。
const STRETCH := 1.35
const LET_GO := 0.64
const DOWN := {Grip.FOOT: 1.5, Grip.HEAD: 1.3, Grip.BODY: 0.35}
const DRAG_SPEED := Vector2(60.0, 148.0)  # 到 150 就會撞傷旁邊的人（LaunchedBody.HIT_SPEED）
const TRIP_SPEED := 45.0
const TRIP_LIFT := 95.0
const DRAG_LIFT := 110.0
## 準星離他拿武器的手這麼近就算纏手（像素）。
const HAND_NEAR := 9.0
## 拉不動的人：換她自己過去的速度；頭目不動，只慢下來幾秒。
const HAUL_SPEED := 160.0
const HAUL_LIFT := 80.0
const HAUL_NEAR := 54.0
const BOSS_DRAG := 2.5
## 場景裡的東西要在鞭子甩過去的方向上（弧度）。
const THING_ARC := 0.9
## 鞭子在各處繞的圈多大（半寬、半高）。
const RINGS := {Grip.HAND: Vector2(2.2, 0.8), Grip.FOOT: Vector2(3.0, 1.0), Grip.HEAD: Vector2(3.4, 1.1), Grip.BODY: Vector2(8.0, 1.8), Grip.THING: Vector2(5.0, 1.4)}

## 沿著子彈來的方向往回找，偏離這麼多弧度以內的敵人算開槍的人。
const SHOOTER_ARC := 0.45

var _bullet: Projectile
var _thrower: Enemy
## 被捲住的近戰敵人（鞭梢黏在他身上直到放手）。
var snagged: Enemy
var _host: Player
var _pull := 0.0
var grip := Grip.NONE
var _bone: StringName = &"hand_front"
var _thing: Node2D
var _tug_tick := -1  # 哪一個物理格打中「拉」的（-1＝沒有等著拉）
var _ray := PhysicsRayQueryParameters2D.new()


func _init(host: Player) -> void:
	_host = host
	_ray.collision_mask = Layers.WORLD


func is_holding() -> bool:
	return is_instance_valid(_bullet) or is_instance_valid(snagged)


## 受擊框把要反彈的子彈交過來；回傳 true 表示由這裡接手。
func take(bullet: Projectile) -> bool:
	if _host.melee.guard_move().get("tap") == null:
		return false
	var shooter := _shooter_of(bullet)
	if is_instance_valid(_bullet):
		if shooter != null and (_thrower == null or _far(shooter) < _far(_thrower)):
			_thrower = shooter
		bullet.deactivate()
		return true
	_bullet = bullet
	_thrower = shooter
	bullet.carry()
	return true


## 鞭梢纏在他哪裡：拿武器的手；沒有手的纏在身上。
func snag_point() -> Vector2:
	if grip == Grip.THING:
		return _center_of(_thing)
	if snagged.rig != null and snagged.rig.has_bone(_bone):
		return snagged.rig.bone(_bone).global_position
	return snagged.global_position + Vector2(0.0, -snagged.data.body_size.y * 0.6)


## 纏住的地方朝哪裡（圈要繞著它）：前臂的方向；沒有手的當作直的身體。
func snag_axis() -> Vector2:
	if grip != Grip.THING and snagged.rig != null and snagged.rig.has_bone(_bone):
		var bone := snagged.rig.bone(_bone)
		var along := bone.global_position - (bone.get_parent() as Node2D).global_position
		if along.length_squared() > 1.0:
			return along.normalized()
	return Vector2.DOWN


func ring_size() -> Vector2:
	return RINGS[Grip.HAND if grip == Grip.NONE else grip]


func _center_of(thing: Node2D) -> Vector2:
	return (thing as Throwable).world_center() if thing is Throwable else thing.global_position + Vector2(0.0, -MechanismSwitch.REACH.y * 0.5)


## 連招的「捲住」還纏著東西。
func is_wrapped() -> bool:
	return is_instance_valid(_thing) if grip == Grip.THING else grip != Grip.NONE and is_instance_valid(snagged) and not snagged.is_dying()


## 捲住打中的人：纏在準星指著的那個部位上。
func wrap(enemy: Enemy, way: Vector2) -> void:
	if is_wrapped() or enemy.is_dying():
		return
	snagged = enemy
	grip = Grip.BODY
	_bone = &"chest"
	var outline := enemy.hurtbox.outline
	if outline != null:
		var from := _host.aim_origin()  # 和準星同一個起點
		var hit := String(outline.bone_at(from + way * absf(enemy.global_position.x - from.x) / maxf(0.2, absf(way.x))))
		if hit.begins_with("leg_") or hit.begins_with("foot_"):
			grip = Grip.FOOT
			_bone = &"foot_front"
		elif hit in ["head", "neck"]:
			grip = Grip.HEAD
			_bone = &"neck" if enemy.rig != null and enemy.rig.has_bone(&"neck") else &"head"
		elif enemy.breaks_at(&"hand_front") and absf((enemy.rig.bone(&"hand_front").global_position - from).cross(way)) < HAND_NEAR:
			grip = Grip.HAND
			_bone = &"hand_front"
	if not enemy.data.is_boss:
		enemy.stun(WRAP_STUN)
		enemy.bound = true


## 前面沒有人時捲場景裡的東西：撿得起來的，或開關。中間隔著牆的不算。
func wrap_thing(from: Vector2, way: Vector2, reach: float) -> bool:
	_thing = null
	var best := reach
	for group: StringName in [Throwable.GROUP, MechanismSwitch.GROUP]:
		for node in _host.get_tree().get_nodes_in_group(group):
			var thing := node as Node2D
			var to := _center_of(thing) - from
			if to.length() > best or absf(way.angle_to(to)) > THING_ARC or thing is Throwable and not (thing as Throwable).can_pick_up():
				continue
			_ray.from = from
			_ray.to = from + to
			if _host.get_world_2d().direct_space_state.intersect_ray(_ray).is_empty():
				best = to.length()
				_thing = thing
	grip = Grip.THING if _thing != null else Grip.NONE
	return _thing != null


## 拉場景裡的東西：撿得起來的飛到她手上，開關直接扳動。
func take_thing() -> bool:
	if grip != Grip.THING or not is_wrapped():
		return false
	if _thing is Throwable:
		_host.carry.pick(_thing as Throwable)
	else:
		(_thing as MechanismSwitch).toggle()
	_release()
	return true


## 按著不放時每格問一次：還在鞭子的長度內就繼續定住他。
func stays_tight(reach: float) -> bool:
	if grip != Grip.THING and not snagged.data.is_boss and Engine.get_physics_frames() % STUN_AGAIN == 0:
		snagged.stun(WRAP_STUN)
	return snag_point().distance_to(_host.global_position) < reach * STRETCH


func wrapped_box() -> Array[Hurtbox]:
	var boxes: Array[Hurtbox] = []
	if is_wrapped() and grip != Grip.THING:
		boxes.append(snagged.hurtbox)
	return boxes


## 拉的那一下打在纏住的地方；纏在拿武器的手上就把武器扯掉，往她這邊掉。
func mark(info: DamageInfo) -> void:
	info.bone = _bone
	info.breaks_parts = grip == Grip.HAND
	info.knockback.x = signf(_host.global_position.x - snagged.global_position.x) * absf(info.knockback.x)


## 拉的結果：腳→絆倒；頭→扯過來暈一下；身體→拉到面前，太重的換她過去；頭目只慢下來。
func pull_in() -> void:
	_tug_tick = Engine.get_physics_frames()  # 命中頓幀結束才真的拉動，不然人先彈開、鞭梢還停在原地


func _tug() -> void:
	_tug_tick = -1
	var gap := _host.global_position.x - snagged.global_position.x
	if snagged.data.is_boss:
		snagged.dragged_left = BOSS_DRAG
	elif grip == Grip.HAND:
		return
	elif not LaunchedBody.can_throw(snagged.data):
		if grip == Grip.BODY and absf(gap) > HAUL_NEAR:
			_host.begin_pull(snagged, HAUL_SPEED, (absf(gap) - HAUL_NEAR) / HAUL_SPEED)
			_host.velocity.y = minf(_host.velocity.y, -HAUL_LIFT)  # 雙腳離地被帶過去，不在地上拖著腳
	elif grip == Grip.FOOT:
		_send(snagged, -signf(gap), TRIP_SPEED, TRIP_LIFT, DOWN[grip])
	else:
		_send(snagged, signf(gap), clampf(_drag_speed(absf(gap) - YANK_NEAR), DRAG_SPEED.x, DRAG_SPEED.y), DRAG_LIFT, DOWN[grip])


func _release() -> void:
	if is_instance_valid(snagged):
		snagged.bound = false
	grip = Grip.NONE
	_tug_tick = -1
	_bone = &"hand_front"
	_thing = null
	snagged = null


## 捲住的東西什麼時候鬆開：沒接著拉、被打斷、對方倒了，或已經拉完。
func _tick_wrap() -> void:
	var melee := _host.melee
	if not is_wrapped() or not melee.is_active() or not (melee.attack.get("coil", false) or melee.attack.get("yank", false) and melee.pose_progress() < LET_GO):
		_release()
	elif grip != Grip.THING:
		if _tug_tick >= 0 and Engine.get_physics_frames() > _tug_tick:
			_tug()
		_stop_near()
		if melee.attack.get("yank", false) and _tug_tick < 0 and _host._visual.melee_held().whip().falls_short(snag_point()):
			_release()  # 武器扯掉、腳扯倒之後手還在往後收：繩子不會變長，從他身上滑開


func snag(enemy: Enemy, pull: float) -> void:
	_release()
	snagged = enemy
	_pull = pull
	_host.velocity.x -= _host.aim_dir.x * STEP_BACK


## 每個物理格一次：u 是反擊動作的進度（0～1，不在反擊中是 -1），tip 是鞭梢的位置。
func tick(u: float, tip: Vector2) -> void:
	if grip != Grip.NONE:
		_tick_wrap()
		return
	if u >= 0.0 and u < THROW_AT:
		if is_instance_valid(_bullet):
			_bullet.global_position = _bullet.global_position.lerp(tip, minf(1.0, 0.3 + u * 4.0))  # 碰到的是鞭身，幾格內滑到鞭梢
		if is_instance_valid(snagged) and u >= YANK_FROM and _pull > 0.0:
			if LaunchedBody.can_throw(snagged.data):  # 頭目和太重的人扯不動，只有踉蹌
				_send(snagged, signf(_host.global_position.x - snagged.global_position.x), _pull, YANK_LIFT, maxf(0.2, _host.tuning.parry_stun - YANK_FALL))
			_pull = 0.0
	if is_instance_valid(snagged):
		_stop_near()
	if u >= 0.0 and u < THROW_AT:
		return
	if u < 0.0:
		snagged = null
	if is_instance_valid(_bullet):
		_throw(tip)
	_bullet = null
	_thrower = null


## 飛起來那一段加上落地滑行，剛好走完 distance 的速度。
func _drag_speed(distance: float) -> float:
	var flying := 2.0 * DRAG_LIFT / float(ProjectSettings.get_setting("physics/2d/default_gravity", 900.0))
	return LaunchedBody.SLIDE_DRAG * (sqrt(flying * flying + 2.0 * maxf(0.0, distance) / LaunchedBody.SLIDE_DRAG) - flying)


## 被扯到她面前就停，兩個人的身體不疊在一起。
func _stop_near() -> void:
	var gap := _host.global_position.x - snagged.global_position.x
	if absf(gap) < YANK_NEAR and snagged.velocity.x * gap > 0.0:
		snagged.velocity.x = 0.0


func _send(enemy: Enemy, way: float, speed: float, lift: float, down: float) -> void:
	var launch := LaunchData.new()
	launch.speed = speed
	launch.lift = lift
	launch.down_time = down
	enemy.thrown(launch, way)


func _throw(tip: Vector2) -> void:
	var way := _host.aim_dir
	var bonus := float(_host.melee.guard_move().get("counter", 1.0))
	if is_instance_valid(_thrower) and _thrower.health.current > 0:
		way = _thrower.global_position + Vector2(0.0, -_thrower.data.body_size.y * 0.6) - tip
		if _thrower.data.is_boss:  # 頭目照其他武器的倍率算
			bonus = 1.0
	_bullet.fling(tip, way, bonus)


func _shooter_of(bullet: Projectile) -> Enemy:
	var best: Enemy = null
	for node in _host.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.health == null or enemy.health.current <= 0:
			continue
		var to := enemy.global_position + Vector2(0.0, -enemy.data.body_size.y * 0.5) - bullet.global_position
		if absf(to.angle_to(-bullet.velocity)) < SHOOTER_ARC and (best == null or _far(enemy) < _far(best)):
			best = enemy
	return best


func _far(enemy: Enemy) -> float:
	return enemy.global_position.distance_squared_to(_host.global_position)
