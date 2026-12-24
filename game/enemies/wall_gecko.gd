extends Enemy
## 攀牆者（第二章夾層區、電力室，攀附）：貼著地面、牆壁與天花板爬行的壁虎，攻擊角度從四面八方來。
## 行為：沿著表面巡邏（繞過牆角、轉到牆上和天花板）→ 發現玩家後停住蹲伏、尾巴甩動（預兆 0.6 秒）→ 朝玩家撲出（拋物線）→ 落在任何碰到的表面上，緩衝一下。
## 應對：看到蹲伏就移動；撲空落地後有硬直，是輸出空檔。倒掛在天花板時最危險，要先看頭頂。
## 移動不走物理引擎的碰撞，而是 SurfaceWalker 的貼附幾何；身體整個隨表面旋轉。

const RADIUS := 5.0
## 撲出去之前身體往後縮多少像素。
const WINDUP_PULL := 4.0
const LEAP_TIME := 0.38
const LAND_TIME := 0.5
const RETURN_PATROL := 3.5
const MAX_AIR_TIME := 1.2
## 被打到鬆手：摔下來肚子朝上躺多久、翻過來要多久、每秒翻幾弧度。
const FLIPPED_TIME := 1.8
const ROLL_BACK_TIME := 0.35
const ROLL_SPEED := 9.0
## 身體的輪廓離支點多遠：頭尾、背、肚子（翻身時算要抬多高）。
const HALF_LENGTH := 13.0
const BACK := 9.0
const BELLY := 2.75

var _surface := SurfaceWalker.new()
var _cooldown := 0.8
var _patrol_left := 3.0
var _leap_velocity := Vector2.ZERO
var _attached := false
var _moving := false
var _flipped_time := FLIPPED_TIME
var _roll := 0.0


func _setup_states() -> void:
	collision_mask = 0  # 自己用射線貼表面移動，不和地形做碰撞推擠
	_surface.radius = RADIUS
	fsm.add(&"patrol", _patrol_tick, _patrol_enter)
	fsm.add(&"windup", _windup_tick, _windup_enter)
	fsm.add(&"leap", _leap_tick, _leap_enter)
	fsm.add(&"land", _land_tick, _land_enter)
	fsm.add(&"fall", _leap_tick)
	fsm.add(&"flipped", _flipped_tick, _flipped_enter, _flipped_exit)
	fsm.start(&"patrol")
	hurtbox.resize(data.body_size, Vector2.ZERO)
	if contact != null:
		contact.resize(data.body_size * 0.8, Vector2.ZERO)


## 原點就是身體中心（不是腳底）。
func _center() -> Vector2:
	return global_position


func _muzzle() -> Vector2:
	return global_position


func _creature_state() -> StringName:
	if _dying:
		return &"dead"
	if fsm.is_in(&"fall") or fsm.is_in(&"flipped"):
		return &"crawl"  # 腳在空中亂划
	if fsm.is_in(&"patrol"):
		return &"crawl" if velocity.length() > 4.0 or _moving else &"idle"
	return super()


func _ensure_attached() -> void:
	if _attached:
		return
	var space := get_world_2d().direct_space_state
	# 關卡把牠放在地板線上時，從那裡出發的射線只碰得到隔壁地磚的側面：先看腳下是不是地板。
	var hit := _surface.land(space, global_position + Vector2(0.0, -RADIUS), global_position + Vector2(0.0, 1.0))
	if hit.is_empty():
		hit = _surface.attach(space, global_position, 40.0)
	if not hit.is_empty():
		global_position = hit["position"]
		_surface.normal = hit["normal"]
		_attached = true


func _patrol_enter() -> void:
	_patrol_left = RETURN_PATROL * randf_range(0.7, 1.3)


func _patrol_tick(delta: float) -> void:
	velocity = Vector2.ZERO
	_ensure_attached()
	_cooldown = maxf(0.0, _cooldown - delta)
	_patrol_left -= delta
	if _attached:
		var before := global_position
		global_position = _surface.advance(get_world_2d().direct_space_state, global_position, data.move_speed * delta)
		_moving = global_position.distance_to(before) > 0.01
		if _patrol_left <= 0.0:
			_surface.reverse()
			_patrol_left = RETURN_PATROL * randf_range(0.7, 1.3)
	facing = _surface.dir
	if _attached and _cooldown <= 0.0 and _token_free() and _distance_to_target() <= data.attack_range and _has_line_of_sight():
		fsm.transition(&"windup")


func _windup_enter() -> void:
	_moving = false
	_start_telegraph(data.telegraph_time)


func _windup_tick(_delta: float) -> void:
	velocity = Vector2.ZERO
	if not is_telegraphing():
		fsm.transition(&"leap")


## 拋物線撲向玩家：在 LEAP_TIME 內從現在的位置飛到玩家身上，重力 900。
func _leap_enter() -> void:
	var offset := _target_point() - global_position
	_leap_velocity = Vector2(offset.x / LEAP_TIME, offset.y / LEAP_TIME - 0.5 * _gravity * LEAP_TIME)
	_leap_velocity = _leap_velocity.limit_length(data.ability_speed * 1.6)
	_attached = false
	facing = 1 if _leap_velocity.x >= 0.0 else -1
	_surface.dir = facing


func _leap_tick(delta: float) -> void:
	velocity = Vector2.ZERO
	_leap_velocity.y += _gravity * delta
	var next := global_position + _leap_velocity * delta
	var hit := _surface.land(get_world_2d().direct_space_state, global_position, next + _leap_velocity.normalized() * RADIUS)
	if fsm.is_in(&"fall") and not hit.is_empty() and (hit["normal"] as Vector2).y > -0.5:
		_leap_velocity.x = 0.0  # 抓不住了，碰到牆或天花板也只會沿著往下掉
		return
	if not hit.is_empty():
		global_position = hit["position"]
		_surface.normal = hit["normal"]
		_attached = true
		Fx.dust(global_position - _surface.normal * RADIUS, 3, 8.0)
		fsm.transition(&"land" if fsm.is_in(&"leap") else &"flipped")
		return
	global_position = next
	if fsm.time_in_state >= MAX_AIR_TIME and fsm.is_in(&"leap"):
		fsm.transition(&"land")


## 爪子抓不住了（NE-610）：從牆上、天花板掉下來，在地上就被掀翻；肚子朝上躺著划，過一會才翻回來。
func _on_limb_broken(_part: StringName, _bone: StringName, info: DamageInfo) -> void:
	_flipped_time = maxf(FLIPPED_TIME, take_over())
	if not fsm.is_in(&"leap"):
		_ensure_attached()  # 要從貼著的地方開始掉，才不會掉進地板裡
	var hop := -90.0 if _attached and _surface.normal.y < -0.5 else 0.0
	_leap_velocity = Vector2(signf(info.knockback.x) * 30.0 if hop != 0.0 else _surface.normal.x * 30.0, hop)
	_attached = false
	_moving = false
	fsm.transition(&"fall")
	Sfx.play(&"rattle", -8.0, 0.1)


func _flipped_enter() -> void:
	Sfx.play(&"land_metal", -8.0, 0.1)
	if contact != null:
		contact.active = false


func _flipped_tick(_delta: float) -> void:
	velocity = Vector2.ZERO
	if fsm.time_in_state >= _flipped_time:
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"patrol")


func _flipped_exit() -> void:
	if contact != null:
		contact.active = true


func _land_enter() -> void:
	_cooldown = _scaled_cooldown(data.attack_cooldown)
	_ensure_attached()


func _land_tick(_delta: float) -> void:
	velocity = Vector2.ZERO
	if fsm.time_in_state >= LAND_TIME:
		fsm.transition(&"patrol")


func _on_stunned() -> void:
	if fsm.is_in(&"windup"):
		fsm.transition(&"patrol")


## 身體整個隨表面旋轉（背朝外）：樣式在零件動畫器上疊一個旋轉；面向翻轉時旋轉方向跟著翻。
func _drive_creature(delta: float) -> void:
	if creature == null:
		return
	var on_back := fsm.is_in(&"fall") or fsm.is_in(&"flipped") and fsm.time_in_state < _flipped_time - ROLL_BACK_TIME
	_roll = move_toward(_roll, PI if on_back and not _dying else 0.0, ROLL_SPEED * delta)
	var angle := (_surface.angle() if _attached else 0.0) + _roll
	var params := _body_kick_params()
	creature.extra_position = params[0] + Vector2(0.0, -_roll_lift())
	creature.extra_rotation = angle * float(facing) + float(params[1])
	creature.extra_scale = params[2]
	if fsm.is_in(&"windup"):
		creature.extra_position -= Vector2.RIGHT.rotated(angle) * float(facing) * WINDUP_PULL * telegraph_progress()
	creature.set_wear(data.color.lerp(Color.WHITE, 1.0))
	creature.animate(delta, _creature_state(), Vector2(float(_moving) * data.move_speed, 0.0), facing, 0.0)
	# 判定框的長邊跟著表面：在牆上時寬高對調。
	var vertical := absf(_surface.normal.x) > 0.5
	var size := Vector2(data.body_size.y, data.body_size.x) if vertical else data.body_size
	hurtbox.resize(size, Vector2.ZERO)


## 翻身時身體要抬高多少，背和頭尾才不會轉進地板裡。
func _roll_lift() -> float:
	if _roll <= 0.0:
		return 0.0
	return maxf(0.0, HALF_LENGTH * absf(sin(_roll)) + maxf(BELLY * cos(_roll), -BACK * cos(_roll)) - RADIUS)


## 撲之前：眼睛亮起來，爪子摳緊表面，灰一直被刨起來，越接近撲出越多；身體往後縮（_drive_creature）。
func _show_telegraph() -> void:
	if not fsm.is_in(&"windup"):
		return
	var t := telegraph_progress()
	telegraph_fx().glint(_eye_point(), 0.35 + 0.65 * t, _eye_color(), 5.0 + 2.5 * t)
	if _surface.normal.y < -0.5:
		var feet := global_position - _surface.normal * RADIUS
		telegraph_fx().ground(feet + Vector2(-11.0, 0.0), feet + Vector2(11.0, 0.0), 0.3 + 0.6 * t, _eye_color())
	if Engine.get_physics_frames() % (9 if t < 0.5 else 5) == 0:
		var along := _surface.normal.orthogonal()
		var claw := global_position - _surface.normal * RADIUS + along * (7.0 if randf() < 0.5 else -7.0)
		Fx.dust(claw, 2 + roundi(t), 9.0)


func _draw_body(color: Color) -> void:
	draw_rect(Rect2(-data.body_size * 0.5, data.body_size), color)
