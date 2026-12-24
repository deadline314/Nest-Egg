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
const ROLL_BACK_TIME := 0.7
const ROLL_SPEED := 9.0
## 肚子朝上時左右晃多少（弧度）、翻回來時頭比身體早轉多少、身體彈起多高。
const ROCK := 0.24
const TWIST := 1.0
const ROLL_HOP := 1.5
## 圖上的腳底離貼著的表面還差多少。
const SEAT := 2.2
## 躺著時背比肚子厚，往上抬這麼多，背才貼在地上而不是陷進去。
const LIE := 2.4
const CORPSE_LIES := 1.1

var _surface := SurfaceWalker.new()
var _cooldown := 0.8
var _patrol_left := 3.0
var _leap_velocity := Vector2.ZERO
var _attached := false
var _moving := false
var _flipped_time := FLIPPED_TIME
var _roll := 0.0  ## 繞身體長軸：0＝腳朝下、PI＝肚子朝上
var _death_floor := 0.0  ## 屍體會落在哪個高度；還沒到之前四肢還在抓
var _spin := 0.0  ## 從牆上鬆手時，身體還留著牆的角度，往下掉時才慢慢轉平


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


## 死了身體還在動：掉下來時四肢在抓，落地才攤開。
func _physics_process(delta: float) -> void:
	super(delta)
	if _dying:
		_drive_creature(delta)


func _creature_state() -> StringName:
	if _dying:
		return &"fall" if _death_floor - global_position.y > 2.0 else &"dead"
	if fsm.is_in(&"fall"):
		return &"fall"
	if fsm.is_in(&"flipped"):
		return &"righting" if _righting() > 0.0 else &"flipped"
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
	_let_go()
	var hop := -90.0 if _attached and _surface.normal.y < -0.5 else 0.0
	_leap_velocity = Vector2(signf(info.knockback.x) * 30.0 if hop != 0.0 else _surface.normal.x * 30.0, hop)
	_attached = false
	_moving = false
	fsm.transition(&"fall")
	Sfx.play(&"rattle", -8.0, 0.1)


## 鬆手那一刻的樣子不能跳：倒掛著的本來就是肚子朝上（頭換一邊），在牆上的先留著牆的角度。
func _let_go() -> void:
	if not _attached:
		return
	if _surface.normal.y > 0.5:
		facing = -facing
		_roll = PI
	else:
		_spin = _surface.angle()
	_surface.dir = facing


## 翻回來翻了幾成；還躺著是 0。
func _righting() -> float:
	return clampf((fsm.time_in_state - _flipped_time + ROLL_BACK_TIME) / ROLL_BACK_TIME, 0.0, 1.0) if fsm.is_in(&"flipped") else 0.0


## 死了就抓不住：從原來的地方掉下來，肚子朝上躺一下才淡出。
func _play_death() -> void:
	_let_go()
	var on_floor := _attached and _surface.normal.y < -0.5
	_attached = false
	var land := global_position
	var hit := _surface.land(get_world_2d().direct_space_state, global_position, global_position + Vector2(0.0, 400.0))
	if not on_floor and not hit.is_empty():
		land = hit["position"]
	_death_floor = land.y
	var fall := sqrt(2.0 * maxf(0.0, land.y - global_position.y) / _gravity)
	_death_tween = create_tween()
	_death_tween.tween_property(self, "global_position", land, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_death_tween.tween_interval(CORPSE_LIES)
	_death_tween.tween_property(self, "modulate:a", 0.0, CORPSE_FADE)
	_death_tween.tween_callback(queue_free)
	_register_corpse()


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
## 翻身不轉圖：身體繞長軸滾，尾巴先甩，頭和前腳先著地，後半身再跟過來。
func _drive_creature(delta: float) -> void:
	if creature == null:
		return
	var righting := _righting()
	if _dying or fsm.is_in(&"fall") or fsm.is_in(&"flipped"):
		_roll = move_toward(_roll, PI, ROLL_SPEED * delta)
	else:
		_roll = 0.0
	_spin = move_toward(_spin, 0.0, ROLL_SPEED * 0.6 * delta)
	var turned := smoothstep(0.12, 0.9, righting)
	creature.roll = _roll + PI * turned
	if fsm.is_in(&"flipped") and not _dying:
		creature.roll += ROCK * sin(fsm.time_in_state * 6.0) * (1.0 - smoothstep(0.0, 0.12, righting))
	creature.roll_twist = TWIST * sin(PI * righting)
	var lying := _roll / PI * (1.0 - turned) if _dying or fsm.is_in(&"flipped") else 0.0
	var angle := (_surface.angle() if _attached else 0.0) + _spin
	var params := _body_kick_params()
	creature.extra_rotation = angle * float(facing) + float(params[1])
	creature.extra_position = params[0] + Vector2(0.0, SEAT - LIE * lying - ROLL_HOP * sin(PI * turned)).rotated(angle * float(facing))
	creature.extra_scale = params[2]
	if fsm.is_in(&"windup"):
		creature.extra_position -= Vector2.RIGHT.rotated(angle) * float(facing) * WINDUP_PULL * telegraph_progress()
	creature.set_wear(data.color.lerp(Color.WHITE, 1.0))
	creature.animate(delta, _creature_state(), Vector2(float(_moving) * data.move_speed, 0.0), facing, 0.0)
	# 判定框的長邊跟著表面：在牆上時寬高對調。
	var vertical := absf(_surface.normal.x) > 0.5
	var size := Vector2(data.body_size.y, data.body_size.x) if vertical else data.body_size
	hurtbox.resize(size, Vector2.ZERO)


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
