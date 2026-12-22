extends Enemy
## 清掃兵（基礎遠程）
## 行為：巡邏 → 發現玩家 → 紅色瞄準線預兆（前 70% 追蹤、後 30% 鎖定）→ 單發射擊。
## 附近有落地的貨箱隔在自己和玩家之間時（NE-415），先跑到貨箱後面蹲下，冷卻好了才站起來越過箱頂瞄準。
## 應對：瞄準線變亮＝已鎖定，此時蹲下、跳躍或衝刺即可閃開；殘血時近身終結。躲在貨箱後的趁它探頭時打，或繞到同一側。

const RECOVER_TIME := 0.35
const TRACK_RATIO := 0.7
const AIM_LINE_LENGTH := 240.0
## 找掩體的距離（像素）、跑過去的速度倍率、到位的容許誤差。
const COVER_REACH := 150.0
const COVER_RUN_SCALE := 2.2
const COVER_ARRIVE := 4.0
## 探頭時槍口至少高出箱頂多少（像素）；玩家離開這個距離倍率就不躲了。
const PEEK_CLEARANCE := 6.0
const COVER_LEAVE_RANGE_SCALE := 1.6
## 蹲下時身體判定剩下的高度比例：和站姿一樣按骨架外觀縮放，跪姿的身體判定剛好到箱頂，
## 越過箱頂只打得到跟著骨架的頭部判定（打頭或等它探頭）。
const DUCK_HEIGHT_RATIO := 0.72
## 照進場路線上來時（NE-560）：爬、下鐵梯、在平地走的速度；跳上一階時多留的高度。
const CLIMB_SPEED := 74.0
const OVER_SPEED := 52.0
const STAIR_SPEED := 52.0
const ENTER_SPEED := 62.0
const HOP_SPARE := 7.0
const HOP_SPEED_MAX := 170.0
## 在牆外往上爬時整個人排在女兒牆與樓梯後面。
const CLIMB_Z := WorldLayers.BACK_WALL - 1 - WorldLayers.CHARACTER_MAX_Z

var _aim := Vector2.LEFT
var _cooldown := 0.0
var _cover := {}
var _ducked := false
## 進場路線：每一段 {to: 世界座標, kind: climb｜over｜stair｜walk｜hop}，第一段是出發點；走完就照常巡邏。
var _route: Array[Dictionary] = []
var _leg := 1
var _hopping := false
var hold_fire := false
var _front_z := 0


## 加進場景之前呼叫：從路線的起點開始，一段一段走進來。
func enter_by(route: Array[Dictionary]) -> void:
	_route = route
	_leg = 1


## 叫他先別動手：停在原地，不瞄準也不開槍；放開就照常。
func stand_down(value: bool) -> void:
	hold_fire = value
	if value and (fsm.is_in(&"aim") or fsm.is_in(&"cover") or fsm.is_in(&"recover")):
		fsm.transition(&"patrol")


func is_entering() -> bool:
	return _leg < _route.size()


## 被叫來的人在畫面外也照樣走過來，不跟著離玩家太遠的敵人一起休眠。
func _uses_activation_culling() -> bool:
	return _route.is_empty() and super._uses_activation_culling()


func _setup_states() -> void:
	fsm.add(&"patrol", _patrol_tick, _patrol_enter)
	fsm.add(&"cover", _cover_tick, _cover_enter, _cover_exit)
	fsm.add(&"aim", _aim_tick, _aim_enter)
	fsm.add(&"recover", _recover_tick)
	fsm.add(&"climb", _climb_tick, _climb_enter, _climb_exit)
	fsm.add(&"over", _climb_tick, _climb_enter, _climb_exit)
	fsm.add(&"enter", _enter_tick)
	fsm.start(_entry_state() if is_entering() else &"patrol")


func _on_stunned() -> void:
	if fsm.is_in(&"climb") or fsm.is_in(&"over"):
		_stun_left = 0.0  # 還在牆外往上爬，什麼都碰不到他
		return
	fsm.transition(&"recover")


## 回到巡邏就忘掉上一個掩體，之後的射擊從原本的槍口出去。
func _patrol_enter() -> void:
	_cover = {}


func _patrol_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if is_entering():
		_hopping = false
		fsm.transition(_entry_state())  # 路上被打暈：醒來接著走，不留在屋脊後面
		return
	if hold_fire:
		velocity.x = 0.0
		return
	_patrol(data.move_speed)
	# 沒有任何落地貨箱時和原本完全一樣（冷卻好、有令牌才看，不多打射線）。
	if not CoverSpots.is_empty() and (is_alerted() or _can_see_target(data.attack_range, 90.0)) and _find_cover():
		fsm.transition(&"cover")
	elif _cooldown <= 0.0 and _token_free() and _can_see_target(data.attack_range, 90.0):
		fsm.transition(&"aim")


## 有沒有能躲的落地貨箱；找到就記在 _cover。
func _find_cover() -> bool:
	_cover = {}
	var target := _target()
	if target == null or CoverSpots.is_empty() or not is_on_floor():
		return false
	_cover = CoverSpots.spot_behind(global_position, target.global_position.x, COVER_REACH)
	return not _cover.is_empty()


func _cover_enter() -> void:
	_face_target()


func _cover_exit() -> void:
	_set_ducked(false)


func _cover_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	var target := _target()
	# 貨箱沒了、玩家繞到同一側、或玩家走遠了：回去照常巡邏與射擊。
	if target == null or not _find_cover() or global_position.distance_to(target.global_position) > data.attack_range * COVER_LEAVE_RANGE_SCALE:
		fsm.transition(&"patrol")
		return
	var to_spot := float(_cover["x"]) - global_position.x
	if absf(to_spot) > COVER_ARRIVE:
		_set_ducked(false)
		facing = 1 if to_spot > 0.0 else -1
		velocity.x = facing * minf(data.move_speed * COVER_RUN_SCALE, absf(to_spot) / maxf(delta, 0.001))
		return
	velocity.x = 0.0
	_face_target()
	_set_ducked(true)
	if _cooldown <= 0.0 and _token_free() and _peek_sees_target():
		fsm.transition(&"aim")


## 從箱頂上方看不看得到玩家。
func _peek_sees_target() -> bool:
	var target := _target()
	if target == null:
		return false
	var eye := _peek_origin()
	if eye.distance_to(_target_point()) > data.attack_range * ALERT_RANGE_SCALE:
		return false
	var query := PhysicsRayQueryParameters2D.create(eye, _target_point(), Layers.WORLD)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 槍口；在掩體後面時抬到箱頂上方（越過箱子開槍，不會打到自己的掩體）。
func _peek_origin() -> Vector2:
	var muzzle := _muzzle()
	if _cover.is_empty():
		return muzzle
	return Vector2(muzzle.x, minf(muzzle.y, float(_cover["top"]) - PEEK_CLEARANCE))


# ---------------------------------------------------------------------------
# 進場
# ---------------------------------------------------------------------------

func _entry_state() -> StringName:
	var kind := StringName(_route[_leg]["kind"])
	return kind if kind == &"climb" or kind == &"over" else &"enter"


## 走到這一段的終點：換下一段；走完就照常。
func _next_leg() -> void:
	_leg += 1
	_hopping = false
	if is_entering():
		fsm.transition(_entry_state())
		return
	fsm.transition(&"patrol")


## 在牆外往上爬、雙手撐著平台翻上來：人在牆後面，槍揹著，還打不到，也不撞地形。
func _climb_enter() -> void:
	_front_z = z_index
	z_index = CLIMB_Z
	collision_mask = 0
	_set_out_of_reach(true)


func _climb_exit() -> void:
	z_index = _front_z
	collision_mask = Layers.SOLID
	_set_out_of_reach(false)


func _set_out_of_reach(value: bool) -> void:
	hurtbox.enabled = not value
	for entry in _parts:
		(entry["box"] as Hurtbox).enabled = not value
	if contact != null:
		contact.active = not value
	var shadow := get_node_or_null(^"ContactShadow") as CanvasItem
	if shadow != null:
		shadow.visible = not value
	if rig != null:
		rig.set_weapon("" if value else data.rig_weapon)


func _climb_tick(delta: float) -> void:
	_steer_to(_route[_leg]["to"], CLIMB_SPEED if fsm.is_in(&"climb") else OVER_SPEED, delta)


## 直直走向終點，不管重力（鐵梯沒有碰撞）。
func _steer_to(goal: Vector2, speed: float, delta: float) -> void:
	var gap := goal - global_position
	if gap.length() <= speed * delta:
		velocity = Vector2.ZERO
		global_position = goal
		_next_leg()
		return
	velocity = gap.normalized() * speed


func _enter_tick(delta: float) -> void:
	var goal: Vector2 = _route[_leg]["to"]
	var gap := goal.x - global_position.x
	if absf(gap) > 1.0:
		facing = 1 if gap > 0.0 else -1
	match StringName(_route[_leg]["kind"]):
		&"stair":
			if is_on_floor():
				_next_leg()  # 在鐵梯上被打下來：已經站在屋頂上了
			else:
				_steer_to(goal, STAIR_SPEED, delta)
		&"hop":
			_hop_tick(goal)
		_:
			velocity.x = signf(gap) * ENTER_SPEED
			if absf(gap) <= ENTER_SPEED * delta:
				_next_leg()


## 跳上一階或跳下來：高度只夠翻過去，落在終點。
func _hop_tick(goal: Vector2) -> void:
	if _hopping:
		if is_on_floor():
			velocity.x = 0.0
			_hopping = false
			if absf(global_position.y - goal.y) < 8.0:
				_next_leg()  # 沒跳到那一階就再跳一次
			return
		# 起跳時會貼著那一階的側面，水平速度被擋掉；每一格用剩下的滯空時間重算才落得到終點。
		var left := (sqrt(maxf(0.0, velocity.y * velocity.y + 2.0 * _gravity * (goal.y - global_position.y))) - velocity.y) / _gravity
		velocity.x = clampf((goal.x - global_position.x) / maxf(left, 0.05), -HOP_SPEED_MAX, HOP_SPEED_MAX)
		return
	velocity.x = 0.0
	if not is_on_floor() or fsm.time_in_state < 0.12:
		return
	var rise := maxf(0.0, global_position.y - goal.y) + HOP_SPARE
	var up := sqrt(2.0 * _gravity * rise)
	velocity = Vector2(0.0, -up)
	_hopping = true


func _set_ducked(value: bool) -> void:
	if _ducked == value:
		return
	_ducked = value
	if not value:
		_rig_input.crouching = false
	var size := data.body_size
	var height := size.y * (DUCK_HEIGHT_RATIO if value else 1.0)
	hurtbox.resize(Vector2(size.x, height), Vector2(0.0, -height * 0.5))


func _rig_state(input: RigInput) -> void:
	if _ducked:
		input.crouching = true
	if fsm.is_in(&"climb"):
		input.action_t = fposmod(fsm.time_in_state / 0.62, 1.0)  # 兩手輪流往上抓
	var on_stairs := is_entering() and StringName(_route[_leg]["kind"]) == &"stair" and fsm.is_in(&"enter")
	rig.surface_override = &"metal" if on_stairs else &""
	if on_stairs:
		input.on_floor = true  # 鐵梯沒有碰撞，腳照樣一階一階踩


func _aim_enter() -> void:
	velocity.x = 0.0
	_set_ducked(false)
	_face_target()
	_aim = (_target_point() - _peek_origin()).normalized()
	_start_telegraph(data.telegraph_time)


func _aim_tick(_delta: float) -> void:
	velocity.x = 0.0
	if not _is_locked():
		_face_target()
		_aim = (_target_point() - _peek_origin()).normalized()
	if not is_telegraphing():
		_shoot(data.projectile, _aim, _peek_origin())
		fsm.transition(&"recover")


func _recover_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state >= RECOVER_TIME:
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"cover" if _find_cover() else &"patrol")


func _rig_aim() -> Vector2:
	if _ducked:
		return Vector2(facing, 0.8).normalized()  # 蹲在掩體後槍口朝下，不露出槍身
	return _aim if fsm.is_in(&"aim") or fsm.is_in(&"recover") else Vector2(facing, 0.1).normalized()


func _is_locked() -> bool:
	return fsm.time_in_state >= data.telegraph_time * TRACK_RATIO


func _draw_overlay() -> void:
	if not fsm.is_in(&"aim"):
		return
	var locked := _is_locked()
	var color := LightKit.glow(Palette.DANGER, 2.2 if locked else 1.0)
	color.a = 0.85 if locked else 0.3
	var from := to_local(_peek_origin())
	draw_line(from, from + _aim * AIM_LINE_LENGTH, color, 1.5 if locked else 1.0)


func _draw_body(color: Color) -> void:
	var f := float(facing)
	var stride := sin(_anim_time * 10.0) * 2.0 if absf(velocity.x) > 5.0 else 0.0
	draw_line(Vector2(-3, -8), Vector2(-3 + stride, 0), color.darkened(0.4), 3.0)
	draw_line(Vector2(3, -8), Vector2(3 - stride, 0), color.darkened(0.4), 3.0)
	draw_rect(Rect2(-6, -19, 12, 11), color)
	draw_rect(Rect2(-6, -19, 12, 3), color.lightened(0.2))
	draw_circle(Vector2(0, -22), 4.0, color.darkened(0.3))
	var eye := LightKit.glow(Palette.DANGER, 3.0 if is_telegraphing() else 1.6)
	draw_line(Vector2(f * 0.5, -22.5), Vector2(f * 4.0, -22.5), eye, 1.5)
	var shoulder := Vector2(f * 2.0, -15)
	draw_line(shoulder, shoulder + _aim * 9.0 if fsm.is_in(&"aim") else shoulder + Vector2(f * 9.0, 2.0), Palette.TERRAIN_TOP, 3.0)
