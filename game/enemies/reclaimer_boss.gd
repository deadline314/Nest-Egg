extends Enemy
## 頭目「回收員 RECLAIMER」（機動型＋場地機關型）
## 與監管者的重火力不同：靠位移與場地逼玩家移動。所有招式都有明確預兆：
##   衝刺斬（蹲低、刀刃亮起、地上畫出衝刺路線）→ 衝刺穿過去或跳過；衝完是硬直，傷害加成，趁機輸出
##   瞬移射擊（身體閃爍消失、新位置出現圓圈）→ 圈圈出現的位置就是牠現身的地方，離開並躲開瞄準線
##   電軌通電（舉起雙手、地面黃色虛線）→ 虛線的區段 1 秒後通電，跳上平台或移到沒標記的區段
## 生命低於一半進入第二階段：衝刺連續兩次、電軌多標記一段、節奏加快。
## 腿被打壞（NE-604，data/combat/part_breaks.json）：斷掉一條腿，改用雙手爬過來抓腳踝，不再衝刺、瞬移、通電。
##   爬行（一拉一頓）→ 收手壓低 → 撲抓（跳開或退開）→ 撲空趴著，傷害加成；抓不到上面的人就撐起來開槍。
## 數值：ability_speed = 衝刺速度，ability_time = 衝刺後硬直秒數，ability_damage = 衝刺與電軌傷害，ability_radius = 電軌區段寬度。

## 衝刺前地面震起塵土的長度（像素）。
const DASH_WARNING := 162.0
const INTRO_TIME := 1.4
const OVERLOAD_TEXT: Dictionary[String, String] = {
	"ja": "%sが過負荷になった。",
	"en": "%s is overloading.",
}
const PHASE_SHIFT_TIME := 1.2
const DASH_OVERSHOOT := 70.0
const DASH_MAX_TIME := 1.4
const BLINK_OUT_TIME := 0.55
const BLINK_AIM_TIME := 0.5
const BLINK_SHOTS := 3
const BLINK_SPREAD := 28.0
const VULNERABLE_SCALE := 1.5
const RAIL_WARN := 1.0
const RAIL_LIVE := 1.1
const MIN_STRAFE := 110.0
const MAX_STRAFE := 190.0
const WALL_MARGIN := 24.0
## 趴下來的身體：碰撞框（寬、高）、中心離地、子彈開始細算的範圍（左右各多遠、多高）。
const CRAWL_BODY := Vector2(20, 18)
const CRAWL_REACH := Vector2(58, 48)
## 爬一輪（兩隻手各拉一次）前進多少像素、第一與第二階段每秒爬幾輪。手撐著地的時候身體才往前，手不會滑。
const CRAWL_STRIDE := 34.0
const CRAWL_RATE: Array[float] = [2.1, 2.7]
const GRAB_RANGE := 62.0
const GRAB_HEIGHT := 26.0
const GRAB_WINDUP := 0.55
const GRAB_TIME := 0.34
## 撲出去這麼久手才伸到，之前抓不到人。
const GRAB_REACH_OUT := 0.07
const GRAB_LUNGE := 210.0
## 手抓得到的範圍：身體中心往前多遠、離地多高。
const GRAB_HAND := Vector2(48, 16)
const GRAB_HOLD := 0.35
const GRAB_REST := 0.9
const CRAWL_COOLDOWN := 0.7
## 抓不到人（站在高處、隔著牆）這麼久就撐起來開槍。
const CRAWL_GIVE_UP := 1.6
## 一次能爬上多高的台階、前方多深以內還有地面才往下爬。
const CRAWL_CLIMB := 24.0
const CRAWL_DROP := 160.0
## 停在離人多遠的地方等下一次撲抓：一個手臂外，不直接壓上去。
const CRAWL_KEEP := 42.0
## 貼著牆看不到人時，最多倒著爬這麼久，找得到角度才開槍（秒）。
const CRAWL_BACK := 1.8
## 用手撐著轉過身要多久，這段時間不前進也不出手。
const CRAWL_TURN := 0.3
## 手伸在身體中心前面多遠。
const CRAWL_HANDS := 32.0
const LIMP_SPARKS := 0.4
const DEATH_FALL := 0.6

## 衝刺後的煞車減速度（越大停得越快，不會衝出場地）。
const BRAKE := 4200.0

var _phase := 1
var _arena := Rect2()
var _rails: Array[ElectricRail] = []
var _last_attack: StringName = &""
var _dash_dir := 1
var _dash_target := 0.0
var _dash_count := 0
var _blink_x := 0.0
var _alpha := 1.0
var _vulnerable := false
var _floor_y := 0.0
var _limping := 0.0  ## 快斷的膝蓋下一次冒火花還要幾秒；0＝腿還好好的
var _limp_bone: StringName = &""
var _crawling := false
var _crawl_phase := 0.0
var _grab_wait := 0.0
var _turn_rest := 0.0
var _out_of_reach := 0.0
var _backing := 0.0
var _dead_time := 0.0


## 由關卡在頭目生成後呼叫：頭目只在這個範圍內移動，電軌也鋪在這個範圍。
func set_arena(rect: Rect2) -> void:
	_arena = rect


func is_vulnerable() -> bool:
	return _vulnerable


func _uses_activation_culling() -> bool:
	return false


func can_be_finished() -> bool:
	return false


func _setup_states() -> void:
	collision_mask = Layers.WORLD
	_floor_y = global_position.y
	health.health_changed.connect(_on_boss_health_changed)
	fsm.add(&"intro", _intro_tick)
	fsm.add(&"idle", _idle_tick)
	fsm.add(&"dash_windup", _dash_windup_tick, _dash_windup_enter)
	fsm.add(&"dash", _dash_tick, _dash_enter, _dash_exit)
	fsm.add(&"dash_recover", _dash_recover_tick, _dash_recover_enter, _dash_recover_exit)
	fsm.add(&"blink_out", _blink_out_tick, _blink_out_enter)
	fsm.add(&"blink_aim", _blink_aim_tick, _blink_aim_enter)
	fsm.add(&"rail_windup", _rail_windup_tick, _rail_windup_enter)
	fsm.add(&"phase_shift", _phase_shift_tick, _phase_shift_enter)
	fsm.add(&"leg_break", _leg_break_tick)
	fsm.add(&"crawl", _crawl_tick)
	fsm.add(&"crawl_windup", _crawl_windup_tick, _crawl_windup_enter)
	fsm.add(&"crawl_grab", _crawl_grab_tick, _crawl_grab_enter)
	fsm.add(&"crawl_recover", _crawl_recover_tick, _crawl_recover_enter, _dash_recover_exit)
	fsm.add(&"crawl_aim", _blink_aim_tick, _blink_aim_enter)
	fsm.start(&"intro")
	EventBus.boss_started.emit(data.display_name_for(Story.language), health.max_health)
	Feel.play(&"boss_intro")
	_build_rails.call_deferred()


## 在場地範圍內鋪好電軌（平時隱形，arm() 才會預警與通電）。
func _build_rails() -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var arena := _arena_rect()
	var width := maxf(32.0, data.ability_radius)
	var count := maxi(1, int(arena.size.x / width))
	var step := arena.size.x / count
	for i in count:
		var rail := ElectricRail.new()
		rail.setup(Rect2(arena.position.x + step * i, _floor_y - ElectricRail.HEIGHT, step, ElectricRail.HEIGHT))
		get_parent().add_child(rail)
		_rails.append(rail)


func _arena_rect() -> Rect2:
	if _arena.size.x > 0.0:
		return _arena
	return Rect2(global_position.x - 320.0, 0.0, 640.0, _floor_y)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	# 保險：無論怎麼被擊退或衝刺，都不離開場地範圍。
	var arena := _arena_rect()
	global_position.x = clampf(global_position.x, arena.position.x, arena.end.x)
	if _dying:
		_dead_time += delta
	elif _limping > 0.0 and not _crawling:
		_limping -= delta
		if _limping <= 0.0:
			_limping = LIMP_SPARKS * randf_range(0.7, 1.4)
			_knee_sparks(3)


func _exit_tree() -> void:
	for rail in _rails:
		if is_instance_valid(rail):
			rail.queue_free()
	_rails.clear()


# ---------------------------------------------------------------------------
# 狀態
# ---------------------------------------------------------------------------

func _intro_tick(_delta: float) -> void:
	velocity.x = 0.0
	_face_target()
	if fsm.time_in_state >= INTRO_TIME:
		fsm.transition(&"idle")


## 待機：在玩家附近橫移，保持中距離，時間到就選一個招式。
func _idle_tick(delta: float) -> void:
	_face_target()
	var target := _target()
	var desired := 0.0
	if target != null:
		var dx := target.global_position.x - global_position.x
		var distance := absf(dx)
		if distance < MIN_STRAFE:
			desired = -signf(dx) * data.move_speed
		elif distance > MAX_STRAFE:
			desired = signf(dx) * data.move_speed
		if _near_wall(desired):
			desired = 0.0
	if _limping > 0.0:
		desired *= 0.3 + 0.7 * absf(sin(_anim_time * 7.0))  # 一跛一跛
	velocity.x = move_toward(velocity.x, desired, 500.0 * delta)
	var wait := _scaled_cooldown(data.attack_cooldown) * (1.0 if _phase == 1 else 0.7)
	if fsm.time_in_state >= wait:
		fsm.transition(_choose_attack())


func _choose_attack() -> StringName:
	var options: Array[StringName] = [&"dash_windup", &"blink_out", &"rail_windup"]
	options.erase(_last_attack)
	var choice: StringName = options.pick_random()
	_last_attack = choice
	_dash_count = 0
	return choice


func _near_wall(direction: float) -> bool:
	var arena := _arena_rect()
	return (direction < 0.0 and global_position.x < arena.position.x + WALL_MARGIN) \
			or (direction > 0.0 and global_position.x > arena.end.x - WALL_MARGIN)


func _windup_time() -> float:
	return data.telegraph_time * (1.0 if _phase == 1 else 0.8)


# --- 衝刺斬 ---------------------------------------------------------------

func _dash_windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_start_telegraph(_windup_time() * (0.6 if _dash_count > 0 else 1.0))


func _dash_windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state < _windup_time() * 0.6:
		_face_target()
	if not is_telegraphing():
		fsm.transition(&"dash")


func _dash_enter() -> void:
	var target := _target()
	_dash_dir = facing
	var goal := (target.global_position.x if target != null else global_position.x) + _dash_dir * DASH_OVERSHOOT
	var arena := _arena_rect()
	_dash_target = clampf(goal, arena.position.x + WALL_MARGIN, arena.end.x - WALL_MARGIN)
	if contact != null:
		contact.damage = maxi(data.contact_damage, data.ability_damage)
		contact.source_id = &"reclaimer_dash"
	Fx.dust(global_position, 6, 70.0)
	Sfx.play(&"dash", -3.0, 0.1)


func _dash_exit() -> void:
	if contact != null:
		contact.damage = data.contact_damage
		contact.source_id = data.contact_source_id


func _dash_tick(_delta: float) -> void:
	velocity.x = _dash_dir * data.ability_speed
	if int(fsm.time_in_state * 40.0) % 2 == 0:
		Fx.dust(global_position, 1, 25.0)
	var passed := (_dash_dir > 0 and global_position.x >= _dash_target) or (_dash_dir < 0 and global_position.x <= _dash_target)
	if passed or is_on_wall() or fsm.time_in_state >= DASH_MAX_TIME:
		fsm.transition(&"dash_recover")


## 衝完是硬直：核心外露、受到加成傷害，是輸出的空檔。
func _dash_recover_enter() -> void:
	_vulnerable = true
	hurtbox.damage_scale = VULNERABLE_SCALE
	Feel.play(&"boss_recover_thud")


func _dash_recover_exit() -> void:
	_vulnerable = false
	hurtbox.damage_scale = 1.0


func _dash_recover_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, BRAKE * delta)
	var recover := data.ability_time * (1.0 if _phase == 1 else 0.7)
	if fsm.time_in_state < recover:
		return
	# 第二階段：有機率立刻再衝一次（預兆縮短，但仍有）。
	if _phase >= 2 and _dash_count == 0:
		_dash_count = 1
		fsm.transition(&"dash_windup")
	else:
		_dash_count = 0
		fsm.transition(&"idle")


# --- 瞬移射擊 -------------------------------------------------------------

func _blink_out_enter() -> void:
	velocity.x = 0.0
	_face_target()
	var target := _target()
	var arena := _arena_rect()
	var side := -facing if target != null else 1
	var distance := randf_range(MIN_STRAFE, MAX_STRAFE + 40.0)
	var base := target.global_position.x if target != null else global_position.x
	_blink_x = clampf(base + side * distance, arena.position.x + WALL_MARGIN * 2.0, arena.end.x - WALL_MARGIN * 2.0)
	_start_telegraph(BLINK_OUT_TIME)
	Sfx.play(&"emp", -10.0, 0.2)


func _blink_out_tick(_delta: float) -> void:
	velocity.x = 0.0
	_alpha = lerpf(1.0, 0.15, clampf(fsm.time_in_state / BLINK_OUT_TIME, 0.0, 1.0))
	if fsm.time_in_state >= BLINK_OUT_TIME:
		global_position.x = _blink_x
		Fx.burst(_center(), Palette.WARNING, 12, 130.0, 0.35)
		fsm.transition(&"blink_aim")


func _blink_aim_enter() -> void:
	_alpha = 1.0
	velocity.x = 0.0
	_face_target()
	_start_telegraph(BLINK_AIM_TIME * (1.0 if _phase == 1 else 0.8))


func _blink_aim_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state < BLINK_AIM_TIME * 0.6:
		_face_target()
	if is_telegraphing():
		return
	var spec := data.projectile
	WeaponSystem.fire_spread(spec, _muzzle(), _direction_to_target(), BLINK_SHOTS if _phase == 1 else BLINK_SHOTS + 2,
			BLINK_SPREAD, 0.0, Combat.Team.ENEMY, _projectile_speed_multiplier())
	_rig_input.recoil = 1.0
	Fx.flash_light(_muzzle(), Palette.WARNING, 80.0, 1.8, 0.12)
	Sfx.play(&"shot_spread", -6.0)
	_grab_wait = CRAWL_COOLDOWN
	fsm.transition(&"crawl" if _crawling else &"idle")


# --- 電軌通電 -------------------------------------------------------------

func _rail_windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_start_telegraph(_windup_time() + 0.2)


func _rail_windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if is_telegraphing():
		return
	_arm_rails()
	fsm.transition(&"idle")


## 標記玩家腳下那一段加上隨機幾段（總是留有安全的區段）。
func _arm_rails() -> void:
	if _rails.size() < 2:
		return
	var chosen: Array[int] = []
	var target := _target()
	if target != null:
		chosen.append(_rail_index_at(target.global_position.x))
	var wanted := mini(_rails.size() - 1, 2 if _phase == 1 else 3)
	var tries := 0
	while chosen.size() < wanted and tries < 24:
		tries += 1
		var index := randi() % _rails.size()
		if not chosen.has(index):
			chosen.append(index)
	for index in chosen:
		_rails[index].arm(RAIL_WARN, RAIL_LIVE)


func _rail_index_at(x: float) -> int:
	for i in _rails.size():
		var rect := _rails[i].rect
		if x >= rect.position.x and x < rect.end.x:
			return i
	return clampi(int((x - _arena_rect().position.x) / maxf(1.0, _arena_rect().size.x / _rails.size())), 0, _rails.size() - 1)


# --- 腿斷了：爬行與撲抓（NE-604） ------------------------------------------

func _on_limb_worn(_part: StringName, bone: StringName) -> void:
	_limp_bone = bone
	_limping = LIMP_SPARKS
	_knee_sparks(8)
	Sfx.play(&"leg_worn", -4.0)


func _knee_sparks(count: int) -> void:
	var knee := rig.bone(StringName(_limb_of(_limp_bone) + "_lower")) if rig != null else null
	if knee != null:
		Fx.sparks(knee.global_position, Palette.WARNING, count, 110.0, 0.3)
		Fx.smoke(knee.global_position, 1, 3.0, 0.7, 6.0)


## 斷口滴油。
func _leak(count: int, push := Vector2.ZERO) -> void:
	var stump := rig.bone(StringName(_limb_of(_limp_bone) + "_lower")) if rig != null else null
	if stump != null:
		Fx.oil(stump.global_position, count, push)


## 打中的骨頭屬於哪一條腿。
static func _limb_of(bone: StringName) -> String:
	return "leg_back" if String(bone).contains("back") else "leg_front"


func _on_limb_broken(_part: StringName, bone: StringName, info: DamageInfo) -> void:
	_crawling = true
	_alpha = 1.0
	_grab_wait = CRAWL_COOLDOWN
	for rail in _rails:
		rail.disarm()
	_limp_bone = bone
	_knee_sparks(12)
	_leak(9, Vector2(signf(info.knockback.x) * 60.0, -30.0))
	Feel.play(&"boss_recover_thud")
	Sfx.play(&"leg_break", -2.0)
	if rig != null:
		var stump := rig.break_limb(StringName(_limb_of(bone)), Vector2(signf(info.knockback.x) * 70.0, -120.0))
		if stump != null and hurtbox.outline != null:
			hurtbox.outline.add_items([[stump, StringName(_limb_of(bone) + "_upper")]], data.id)
	_lie_down()
	fsm.transition(&"leg_break")


## 站著的框換成趴著的：子彈照身體的外形算，撞牆、觸碰和粗篩的框也要跟著變矮。
func _lie_down() -> void:
	var middle := Vector2(0.0, -CRAWL_BODY.y * 0.5)
	for node in get_children():
		if node is CollisionShape2D:
			((node as CollisionShape2D).shape as RectangleShape2D).set_deferred(&"size", CRAWL_BODY)
			node.set_deferred(&"position", middle)
	hurtbox.resize(CRAWL_BODY, middle)
	hurtbox.set_reach(Rect2(-CRAWL_REACH.x, -CRAWL_REACH.y, CRAWL_REACH.x * 2.0, CRAWL_REACH.y + 4.0))
	if contact != null:
		contact.resize(CRAWL_BODY, middle)  # 伸出去的手只有撲抓時才傷人


func _center() -> Vector2:
	return super._center() if not _crawling else global_position + Vector2(0.0, -CRAWL_BODY.y * 0.5)


func _muzzle() -> Vector2:
	var hand := rig.bone(&"hand_front") if _crawling and rig != null else null
	return hand.global_position if hand != null else super._muzzle()


func _leg_break_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 1300.0 * delta)
	if fsm.time_in_state >= 0.95:
		fsm.transition(&"crawl")


## 拉一把往前一段：兩次拉之間幾乎停住。過台階用手撐上去；前面沒有地面就停在邊上。
func _crawl_tick(delta: float) -> void:
	var target := _target()
	_grab_wait = maxf(0.0, _grab_wait - delta)
	if target == null:
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
		return
	var offset := target.global_position - global_position
	if _turn_rest <= 0.0 and absf(offset.x) > 10.0:
		var side := facing
		_face_target()
		_turn_rest = CRAWL_TURN if facing != side else 0.0
	if _turn_rest > 0.0:
		_turn_rest -= delta
		velocity.x = 0.0
		return
	var sees := _has_line_of_sight()
	if _backing > 0.0:
		_crawl_back(delta, sees)
		return
	var held_up := absf(offset.x) < (CRAWL_KEEP if sees else 14.0) or _crawl_ends_ahead() or _hands_blocked(CRAWL_CLIMB - 2.0)
	if is_on_floor() and not held_up and _hands_blocked(6.0):
		if test_move(global_transform, Vector2(0.0, -CRAWL_CLIMB)):
			held_up = true
		else:
			velocity.y = -sqrt(2.0 * _gravity * CRAWL_CLIMB)
	var rate := CRAWL_RATE[_phase - 1] * (0.0 if held_up else 1.0)
	var pulled := _crawl_phase
	_crawl_phase = fposmod(_crawl_phase + rate * delta, 1.0)
	if _crawl_phase < pulled:
		_leak(2)
		Sfx.play(&"crawl_pull", -6.0)
	velocity.x = facing * rate * CRAWL_STRIDE * (1.0 - 0.75 * cos(4.0 * PI * _crawl_phase) if is_on_floor() else 1.0)
	var near := absf(offset.x) <= GRAB_RANGE and absf(offset.y) <= GRAB_HEIGHT and sees
	if near and _grab_wait <= 0.0 and is_on_floor():
		fsm.transition(&"crawl_windup")
		return
	_out_of_reach = _out_of_reach + delta if held_up and not near else maxf(0.0, _out_of_reach - delta)
	if _out_of_reach >= CRAWL_GIVE_UP and is_on_floor():
		_out_of_reach = 0.0
		if sees:
			fsm.transition(&"crawl_aim")
		else:
			_backing = CRAWL_BACK


## 倒著推開，直到看得到人；後面是牆或洞就停。
func _crawl_back(delta: float, sees: bool) -> void:
	_backing = maxf(0.0, _backing - delta)
	if sees or _crawl_ends_ahead(-facing):
		_backing = 0.0
		velocity.x = 0.0
		if sees:
			fsm.transition(&"crawl_aim")
		return
	var rate := CRAWL_RATE[_phase - 1] * 0.7
	var pushed := _crawl_phase
	_crawl_phase = fposmod(_crawl_phase - rate * delta, 1.0)
	if _crawl_phase > pushed:
		Sfx.play(&"crawl_pull", -8.0)
	velocity.x = -facing * rate * CRAWL_STRIDE * (1.0 - 0.75 * cos(4.0 * PI * _crawl_phase))


## 往前沒有路：一段距離內都沒有地面（洞、水面以外的深淵），或到了場地邊緣。
func _crawl_ends_ahead(way := facing) -> bool:
	var from := global_position + Vector2(way * (CRAWL_BODY.x * 0.5 + 4.0), -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, CRAWL_DROP), Layers.SOLID)
	return _near_wall(way) or get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 伸出去的手在離地 height 的高度有沒有碰到牆或台階。
func _hands_blocked(height: float) -> bool:
	var from := global_position + Vector2(0.0, -height)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(facing * CRAWL_HANDS, 0.0), Layers.WORLD)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _crawl_windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_start_telegraph(GRAB_WINDUP)
	Sfx.play(&"crawl_windup", -4.0)


func _crawl_windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if not is_telegraphing():
		fsm.transition(&"crawl_grab")


func _crawl_grab_enter() -> void:
	velocity.x = facing * GRAB_LUNGE  # 手推地把上半身送出去，腿拖在地上，人不離地
	Sfx.play(&"melee_swing", -4.0, 0.1)
	Fx.dust(global_position, 4, 50.0)


func _crawl_grab_tick(delta: float) -> void:
	if fsm.time_in_state > GRAB_TIME * 0.6:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	elif _crawl_ends_ahead() and is_on_floor():
		velocity.x = 0.0
	var player := _target() as Player
	if player != null and fsm.time_in_state >= GRAB_REACH_OUT and _grab(player):
		fsm.transition(&"crawl_recover")
	elif fsm.time_in_state >= GRAB_TIME and is_on_floor():
		fsm.transition(&"crawl_recover")


## 抓到腳踝：拖住一下。跳起來、站在高處或衝刺中的人抓不到。
func _grab(player: Player) -> bool:
	var ahead := (player.global_position.x - global_position.x) * facing
	var lift := global_position.y - player.global_position.y
	if ahead < -6.0 or ahead > GRAB_HAND.x or lift > GRAB_HAND.y or lift < -GRAB_HAND.y:
		return false
	var info := DamageInfo.create(data.contact_damage, Combat.Team.ENEMY, &"reclaimer_grab", Vector2(facing * 40.0, 0.0))
	info.origin = _center()
	info.attacker = weakref(self)
	if player.hurtbox.receive(info) != Hurtbox.Result.DAMAGED:
		return false
	player.begin_pull(self, 24.0, GRAB_HOLD)
	Sfx.play(&"melee_hit", -2.0)
	return true


func _crawl_recover_enter() -> void:
	velocity.x = 0.0
	_vulnerable = true
	hurtbox.damage_scale = VULNERABLE_SCALE
	Fx.dust(global_position + Vector2(facing * 20.0, 0.0), 5, 50.0)
	Sfx.play(&"crawl_land", -3.0)


func _crawl_recover_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, BRAKE * delta)
	if fsm.time_in_state >= GRAB_REST:
		_grab_wait = CRAWL_COOLDOWN * (1.0 if _phase == 1 else 0.6)
		fsm.transition(&"crawl")


# --- 階段轉換 -------------------------------------------------------------

func _phase_shift_enter() -> void:
	velocity.x = 0.0
	_alpha = 1.0
	_start_telegraph(PHASE_SHIFT_TIME)
	Feel.play(&"boss_phase_shift")
	Fx.flash_light(_center(), Palette.WARNING, 200.0, 2.5, 0.8)
	var language := Story.language
	EventBus.toast_requested.emit(StoryLocale.optional_text(OVERLOAD_TEXT, language, "%s過載了。") % data.display_name_for(language))
	for rail in _rails:
		rail.disarm()


func _phase_shift_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state >= PHASE_SHIFT_TIME:
		fsm.transition(&"idle")


func _on_boss_health_changed(current: int, maximum: int) -> void:
	EventBus.boss_health_changed.emit(current, maximum)
	if _phase == 1 and current > 0 and current <= maximum / 2:
		_phase = 2
		if fsm.is_in(&"dash") or fsm.is_in(&"dash_recover"):
			_dash_exit()
			hurtbox.damage_scale = 1.0
			_vulnerable = false
		if not _crawling:
			fsm.transition(&"phase_shift")


func _on_stunned() -> void:
	pass


func _play_death() -> void:
	for rail in _rails:
		if is_instance_valid(rail):
			rail.disarm()
	var tween := create_tween()
	if _crawling:
		tween.tween_interval(DEATH_FALL)  # 先看到他趴下去
	for i in 3 if _crawling else 6:
		tween.tween_callback(_death_blast)
		tween.tween_interval(0.22)
	tween.tween_callback(_finish_death)


func _death_blast() -> void:
	var size := CRAWL_BODY if _crawling else data.body_size
	var offset := Vector2(randf_range(-1.0, 1.0) * size.x * 0.6, -randf() * size.y)
	Fx.explosion(global_position + offset, 14.0 if _crawling else 24.0, 0, Combat.Team.PLAYER, &"", Palette.WARNING)


func _finish_death() -> void:
	Fx.flash_light(_center(), Palette.WHITE, 260.0, 3.0, 0.8)
	Fx.burst(_center(), Palette.WARNING, 48, 320.0, 0.8)
	Feel.play(&"boss_death")
	EventBus.boss_defeated.emit()
	queue_free()


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func _show_telegraph() -> void:
	if fsm.is_in(&"blink_out"):
		# 瞬移前：要出現的地方先放電。
		var t := clampf(fsm.time_in_state / BLINK_OUT_TIME, 0.0, 1.0)
		var spot := Vector2(_blink_x, _floor_y)
		var h := data.body_size.y
		telegraph_fx().arc(spot + Vector2(-9, -2), spot + Vector2(5, -h * 0.9), t, Palette.WARNING, 8.0)
		telegraph_fx().arc(spot + Vector2(9, -4), spot + Vector2(-6, -h * 0.7), t, Palette.WARNING, 8.0)
		telegraph_fx().ground(spot + Vector2(-14, 0), spot + Vector2(14, 0), t)
	elif fsm.is_in(&"dash_windup"):
		# 衝刺前：路線上的地面先震起塵土。
		var t := clampf(fsm.time_in_state / maxf(0.01, _windup_time()), 0.0, 1.0)
		telegraph_fx().ground(global_position, global_position + Vector2(facing * DASH_WARNING, 0), 0.25 + 0.75 * t)
	elif fsm.is_in(&"crawl_windup"):
		telegraph_fx().ground(global_position + Vector2(facing * 16.0, 0), global_position + Vector2(facing * (GRAB_RANGE + 10.0), 0), telegraph_progress())
	elif fsm.is_in(&"blink_aim") or fsm.is_in(&"crawl_aim"):
		_aim_beam(_muzzle(), _direction_to_target(), 0.6)
	if _vulnerable:
		var core := to_global(_core_point())
		var pulse := 0.75 + 0.25 * sin(_anim_time * 20.0)
		telegraph_fx().charge(core, pulse, Palette.CYAN, 13.0)
		telegraph_fx().arc(core + Vector2(-8, -6), core + Vector2(8, 6), pulse, Palette.CYAN, 7.0)


func _draw_overlay() -> void:
	if rig != null:
		_draw_blade()


## 骨架外觀：衝刺蓄力時蹲低、刀臂舉到身後，衝刺時前伸；瞬移瞄準時舉槍，電軌預兆時高舉。
func _rig_aim() -> Vector2:
	if fsm.is_in(&"dash_windup"):
		return Vector2(-facing * 0.6, -0.8).normalized()
	if fsm.is_in(&"dash"):
		return Vector2(facing, 0.05).normalized()
	if fsm.is_in(&"blink_aim"):
		return _direction_to_target()
	if fsm.is_in(&"rail_windup"):
		return Vector2(0.0, -1.0)
	return _direction_to_target() if _target() != null else Vector2(facing, 0.9).normalized()


func _rig_state(input: RigInput) -> void:
	input.crouching = fsm.is_in(&"dash_windup")
	input.two_handed = false
	input.dashing = fsm.is_in(&"dash")
	if _crawling:
		# 趴著的動作全寫在專屬動作裡：站著用的走路、踉蹌與倒地都不疊上去。
		input.velocity = Vector2.ZERO
		input.staggered = false
		input.hurt = false
		if _dying:
			input.dead = false
			input.action = &"reclaimer.crawl_death"
			input.action_t = clampf(_dead_time / DEATH_FALL, 0.0, 1.0)
		elif fsm.is_in(&"crawl"):
			input.action_t = _crawl_phase
		elif fsm.is_in(&"leg_break") and _limb_of(_limp_bone) == "leg_back":
			input.action = &"reclaimer.leg_break_back"  # 換成前腿撐著
	if rig != null:
		var tint := Color.WHITE if _phase == 1 else Color(1.0, 0.88, 0.72)
		rig.modulate = Color(tint, _alpha)


## 刀刃接在骨架的前手上；衝刺蓄力與衝刺時發亮。
func _draw_blade() -> void:
	var hand := rig.bone(&"hand_front")
	var forearm := rig.bone(&"arm_front_lower")
	if hand == null or forearm == null:
		return
	var at := to_local(hand.global_position)
	var along := (hand.global_position - forearm.global_position).normalized()
	if not _crawling:
		along = _blade_carry(along)
	# 手壓低時刀刃貼著地面躺平，刀尖不穿進地板。
	var steepest := clampf((-1.0 - at.y) / maxf(1.0, GearArt.length(&"arm_blade")), 0.0, 1.0)
	if is_on_floor() and along.y > steepest:
		along = Vector2((signf(along.x) if along.x != 0.0 else float(facing)) * sqrt(1.0 - steepest * steepest), steepest)
	GearArt.draw(self, &"arm_blade", at, along.angle(), facing < 0, Color(1.0, 1.0, 1.0, _alpha))


func _draw_body(color: Color) -> void:
	var w := data.body_size.x
	var h := data.body_size.y
	var f := float(facing)
	var alpha := _alpha
	var base := color if _phase == 1 else color.lerp(Palette.WARNING, 0.3)
	var c := Color(base, base.a * alpha)
	var crouch := 8.0 if fsm.is_in(&"dash_windup") else 0.0
	var stride := sin(_anim_time * 14.0) * 3.0 if absf(velocity.x) > 20.0 else 0.0
	# 腿
	draw_line(Vector2(-4, -h * 0.4 + crouch), Vector2(-4 + stride, 0), c.darkened(0.5), 4.0)
	draw_line(Vector2(4, -h * 0.4 + crouch), Vector2(4 - stride, 0), c.darkened(0.5), 4.0)
	# 軀幹與長大衣（衝刺時往後飄）
	var coat_back := -f * (14.0 if fsm.is_in(&"dash") else 4.0)
	draw_colored_polygon(PackedVector2Array([Vector2(-w * 0.4, -h * 0.8 + crouch), Vector2(w * 0.4, -h * 0.8 + crouch),
			Vector2(w * 0.35 + coat_back, -h * 0.18), Vector2(-w * 0.35 + coat_back, -h * 0.18)]), c)
	draw_rect(Rect2(-w * 0.45, -h * 0.82 + crouch, w * 0.9, h * 0.12), c.lightened(0.2))
	# 頭盔與橘色單眼視窗
	draw_circle(Vector2(f * 1.0, -h * 0.9 + crouch), 6.0, c.darkened(0.25))
	var eye := LightKit.glow(Palette.WARNING, 3.5 if is_telegraphing() else 1.8)
	eye.a = alpha
	draw_line(Vector2(f * 1.0, -h * 0.91 + crouch), Vector2(f * 7.0, -h * 0.91 + crouch), eye, 2.0)
	# 刀臂：蓄力時舉到身後、衝刺時前伸。
	var shoulder := Vector2(f * 2.0, -h * 0.75 + crouch)
	var tip := shoulder + (Vector2(-f * 10.0, -9.0) if fsm.is_in(&"dash_windup") else (Vector2(f * 18.0, 0.0) if fsm.is_in(&"dash") else Vector2(f * 6.0, 10.0)))
	draw_line(shoulder, tip, Color(Palette.TERRAIN_TOP, alpha), 3.0)
	var blade := LightKit.glow(Palette.WARNING, 3.2 if fsm.is_in(&"dash_windup") or fsm.is_in(&"dash") else 1.4)
	blade.a = alpha
	draw_line(tip, tip + (tip - shoulder).normalized() * 12.0, blade, 2.5)
	# 另一隻手：瞬移瞄準時舉槍、電軌預兆時高舉。
	var off_shoulder := Vector2(-f * 2.0, -h * 0.75 + crouch)
	var off_tip := off_shoulder + (_direction_to_target() * 12.0 if fsm.is_in(&"blink_aim") else (Vector2(0, -14.0) if fsm.is_in(&"rail_windup") else Vector2(-f * 5.0, 9.0)))
	draw_line(off_shoulder, off_tip, Color(Palette.TERRAIN_TOP, alpha), 3.0)
	# 天線
	draw_line(Vector2(0, -h * 0.96 + crouch), Vector2(-f * 4.0, -h * 1.08 + crouch), Color(Palette.TERRAIN_TOP, alpha), 1.5)
	# 核心（硬直時外露）
	var core := Vector2(0, -h * 0.55 + crouch)
	var core_color := LightKit.glow(Palette.CYAN, 3.0 + sin(_anim_time * 20.0)) if _vulnerable else c.darkened(0.55)
	core_color.a = alpha
	draw_circle(core, w * (0.24 if _vulnerable else 0.14), core_color)
