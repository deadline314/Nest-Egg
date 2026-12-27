class_name LaunchedBody
extends RefCounted
## 被重彈轟飛的身體（NE-593）：從離開地面到停下來，移動由它接手，活著的和剛倒下的都一樣。
## 撞牆會受傷並停住，撞到別人會把對方也撞飛，飛出平台就照重力掉下去，掉出地圖就算打倒。力道在 LaunchData。

const HEAVY_POISE := 9.0  # 韌性到這裡的人轟不飛，只後退一步
const HIT_SPEED := 150.0  # 低於這個速度撞上東西不算撞
const AIR_DRAG := 120.0
const HOVER_DRAG := 520.0  # 飄著的機械沒有重力，自己慢下來
const SLIDE_DRAG := 900.0
const STOP_SPEED := 30.0
const REBOUND := 45.0
const REACH := 4.0
const MIN_ACROSS := 0.35  # 幾乎往正上或正下打時，至少留這麼多水平方向
const SLAM_SOURCE := &"wall_slam"
const FALL_SOURCE := &"launch_fall"
const THUD_SOUND := &"melee_hit_heavy"
const SLAM_SOUND := &"melee_maul_hit_heavy"
const LAND_SOUND := &"land"
const SLAM_MARK := {"cell": "rupture", "size": 40.0}  # 牆上凹裂的痕跡，跟彈痕一樣慢慢淡掉
const FLY_POSE_TIME := 0.45
const HANG_POSE_TIME := 0.62
const WALL_POSE_TIME := 0.42  # 貼上牆、頭與手腳甩上去、整個人鬆掉往下滑
const DUST := Color(0.62, 0.6, 0.57, 0.5)
const CHIPS := Color(1.0, 0.96, 0.9)

var active := false
## 被機器手臂夾著提在半空（NE-707）：不是在飛，只是姿勢一樣。
var held := false
## 起飛的地方：掉出地圖的人，身上的錢與補給留在這裡。
var origin := Vector2.ZERO

var _body: Enemy
var _launch: LaunchData
var _before := Vector2.ZERO
var _top := 0.0
var _landed := false
var _slammed := false
var _struck: Array[Enemy] = []
var _pose: StringName = &""
var _pose_time := 0.0


func _init(body: Enemy) -> void:
	_body = body


static func can_throw(data: EnemyData) -> bool:
	return not data.is_boss and data.knockback_scale > 0.0 and data.move_speed > 0.0 and data.poise < HEAVY_POISE


## power 是相對於 LaunchData.speed 的力道（被撞到的人比直接被打中的飛得慢）。
func begin(launch: LaunchData, direction: Vector2, power := 1.0) -> void:
	var way := direction.normalized() if direction.length_squared() > 0.0001 else Vector2(-_body.facing, 0.0)
	if absf(way.x) < MIN_ACROSS:
		way.x = MIN_ACROSS * (signf(way.x) if way.x != 0.0 else -float(_body.facing))
	# 已經往同一邊飛得更快的人，被後面較弱的一撞（追上來的推車）不會慢下來。
	if active and _body.velocity.x * signf(way.x) >= absf(way.x) * launch.speed * power:
		return
	_launch = launch
	if not active:
		origin = _body.global_position
		_struck.clear()
	active = true
	_landed = false
	_slammed = false
	_top = _body.global_position.y
	_pose_time = 0.0
	_pose = &"thrown.back" if way.x * _body.facing < 0.0 else &"thrown.front"
	_body.velocity = Vector2(way.x, way.y * 0.5) * launch.speed * power
	if _body.data.uses_gravity:
		_body.velocity.y = minf(_body.velocity.y, 0.0) - launch.lift * power


## 身體的姿勢（art/rigs/action_poses.json）：飛的時候受力的地方帶頭、頭與手腳拖在後面，撞牆時背先貼上去再滑下來，
## 著地之後跪著；沒有就是空的。
func pose() -> StringName:
	if held and not _body.is_dying():
		return &"thrown.hang"
	if _pose == &"" or _body.is_dying():
		return &""
	if not active or _landed:
		return &"thrown.down"
	if _slammed:
		return &"thrown.wall_back" if _pose == &"thrown.back" else &"thrown.wall_front"
	return _pose


func pose_progress() -> float:
	if held:   # 兩手抓著爪子亂踢
		return fposmod(Engine.get_physics_frames() / 60.0 / HANG_POSE_TIME, 1.0)
	if active and _landed:
		return 0.0
	return clampf(_pose_time / ((WALL_POSE_TIME if _slammed else FLY_POSE_TIME) if active else maxf(0.1, _launch.down_time)), 0.0, 1.0)


## 停頓中只有姿勢往前走（NE-598）：剛被打中的人在停頓裡就彎起來，撞牆那一下手腳在停頓裡甩上牆。
func tick_pose(delta: float) -> void:
	if active and not _landed:
		_pose_time += delta


## 每個物理格推進姿勢的時間；站起來了就沒有姿勢。
func tick(delta: float) -> void:
	_pose_time += delta
	if not active and _pose != &"" and _pose_time >= _launch.down_time:
		_pose = &""


## 移動之前：只有阻力，重力由身體自己加。
func before_move(delta: float) -> void:
	if not _body.data.uses_gravity:
		_body.velocity = _body.velocity.move_toward(Vector2.ZERO, HOVER_DRAG * delta)
	else:
		var sliding := _body.is_on_floor() and _body.velocity.y >= 0.0
		_body.velocity.x = move_toward(_body.velocity.x, 0.0, (SLIDE_DRAG if sliding else AIR_DRAG) * delta)
	_before = _body.velocity


func after_move() -> void:
	_top = minf(_top, _body.global_position.y)
	if absf(_before.x) >= HIT_SPEED:
		if not _slammed and _body.is_on_wall() and _body.get_wall_normal().x * _before.x < 0.0:
			_slam_wall()
		else:
			_strike_others()
	if _body.data.uses_gravity:
		if _body.is_on_floor():
			_land()
		elif _body.global_position.y > _fall_limit():
			active = false
			_body.fall_out(origin)
			return
	if _body.velocity.length() < STOP_SPEED and (_body.is_on_floor() or not _body.data.uses_gravity):
		active = false
		_pose_time = 0.0
		_body.launch_ended(_launch.down_time)


func _slam_wall() -> void:
	_slammed = true
	_pose_time = 0.0
	var away := -signf(_before.x)
	var size := _body.data.body_size
	var at := _body.global_position + Vector2(-away * size.x * 0.5, -size.y * 0.6)
	var surface := HitFeedback.surface_at(_body.get_tree(), at - Vector2(away * 6.0, 0.0))
	HitFeedback.play(surface, at, Vector2(away, -0.2), Color(0.7, 0.68, 0.64), {"incoming": _before})
	var chips := at + Vector2(away * 5.0, -4.0)  # 往看得見的那一側掉，不被牆擋住
	Fx.shards(chips, CHIPS, 16, 170.0, 1.0, 5.0)
	Fx.smoke(chips, 7, 12.0, 0.9, 16.0, DUST)
	GunFx.mark(SLAM_MARK, at, Vector2(away, 0.0))
	Sfx.play_named(SLAM_SOUND, 0.0, 0.72)
	Feel.play(&"wall_slam", {"targets": [_body], "dir": Vector2(-away, 0.0), "origin": at})
	_hurt(_launch.wall_damage, SLAM_SOURCE, away)  # 牆把人頂回來：往外倒，不倒進牆裡
	_body.velocity = Vector2(away * REBOUND, minf(0.0, _before.y) * 0.3)


func _strike_others() -> void:
	var size := _body.data.body_size
	var box := Rect2(_body.global_position - Vector2(size.x * 0.5, size.y), size).grow(REACH)
	for node in _body.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _body or other.is_dying() or _struck.has(other):
			continue
		var other_size := other.data.body_size
		if not box.intersects(Rect2(other.global_position - Vector2(other_size.x * 0.5, other_size.y), other_size)):
			continue
		_struck.append(other)
		if signf(other.global_position.x - _body.global_position.x) != -signf(_before.x):  # 已經飛過去的不算
			_strike(other)


func _strike(other: Enemy) -> void:
	var info := DamageInfo.create(maxi(1, _launch.body_damage), Combat.Team.PLAYER, SLAM_SOURCE, _before.normalized() * 100.0)
	info.origin = _body.global_position
	info.launch = _launch
	info.launch_power = absf(_before.x) / maxf(1.0, _launch.speed) * _launch.pass_on
	info.contact_point = (_body.global_position + other.global_position) * 0.5 - Vector2(0.0, _body.data.body_size.y * 0.5)
	other.hurtbox.receive(info)
	Fx.smoke(info.contact_point, 1, 4.0, 0.5, 7.0, DUST)
	Sfx.play_named(THUD_SOUND, -6.0, 0.95)
	_hurt(_launch.body_damage, SLAM_SOURCE)
	_body.velocity = Vector2(_before.x * _launch.pass_on, _before.y) if can_throw(other.data) \
			else Vector2(-signf(_before.x) * REBOUND, 0.0)


func _land() -> void:
	if _landed:
		return
	_landed = true
	Fx.dust(_body.global_position, 4, 60.0)
	Sfx.play_named(LAND_SOUND, -3.0, 0.8)
	if _body.global_position.y - _top >= _launch.fall_height:
		_hurt(_launch.fall_damage, FALL_SOURCE)


## 撞擊的傷害算玩家的；盾與無敵時間擋不住自己的體重。
func _hurt(amount: int, source: StringName, way := signf(_before.x)) -> void:
	if _body.is_dying() or amount <= 0:
		return
	var kept := _body.velocity
	var info := DamageInfo.create(amount, Combat.Team.PLAYER, source, Vector2(way * 100.0, 0.0))
	info.origin = _body.global_position - Vector2(way * 20.0, 0.0)
	info.ignore_invulnerability = true
	info.bypass_guard = true
	if _body.health.take_damage(info) and _body.is_dying():
		EventBus.hit_marker.emit(&"kill")
	_body.velocity = kept


func _fall_limit() -> float:
	var player := _body.get_tree().get_first_node_in_group(&"player") as Player
	return player.fall_limit_y if player != null else INF
