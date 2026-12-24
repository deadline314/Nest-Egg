class_name Flamer
extends Enemy
## 火焰兵（重裝近距離）
## 行為：逼近玩家到火焰的射程內，停下點火——噴口亮起、火舌逐漸變長（預兆，頭上有驚嘆號）——
##       然後朝面向方向噴射一段時間，噴射時緩慢前進；噴完收火，有一段空檔。
##       背後掛著燃料罐：打中夠多次會爆炸，傷到附近所有人（包含牠自己）。
## 應對：保持距離（火舌只有固定的長度）；繞到背後或在背後遠距離射擊燃料罐，爆炸傷害很高；
##       用格擋擋火焰（完美格擋會讓牠暈眩）；收火的空檔是輸出的機會。
## 數值：attack_range = 火焰長度（從槍口算起；點火距離再加上槍口到身體的距離），telegraph_time = 點火預熱，ability_time = 噴射秒數，
##       ability_speed = 噴射時前進速度，contact_damage = 火焰每次命中的傷害，ability_damage = 燃料罐能承受的攻擊次數，
##       projectile = 燃料罐爆炸規格（explosion_radius、explosion_damage 對敵人、damage 對玩家、source_id 死因）。

const FLAME_HEIGHT := 24.0
## 火焰碰撞盒的最短長度，避免貼牆時縮成零。
const MIN_FLAME_LENGTH := 8.0
const RECOVER_TIME := 0.8
const APPROACH_RATIO := 0.85
const IGNITE_RANGE_RATIO := 1.0
## 燃料罐的位置（背後）：和身體的受擊框留 3 像素空隙，子彈從背後來會先打中罐子而不是身體。
const TANK_OFFSET := Vector2(16.0, -28.0)
## 槍口離身體的大約距離：火焰長度從槍口算起，點火與逼近的距離要把它算進去。
const MUZZLE_OFFSET := 30.0
const FLAME_COLOR := Color(1.0, 0.5, 0.12)
const SOUND_INTERVAL := 0.22
## 火衝到最遠要這麼久：會燒到的範圍跟著看得到的火前緣一起長。
const RAMP_TIME := 0.3
## 收火：油路裡剩下的油在噴口嗆兩下（開始、結束的秒數），只有一小截，不傷人。
const SPUTTERS: Array[Vector2] = [Vector2(0.3, 0.35), Vector2(0.46, 0.49)]
const SPUTTER_REACH := 22.0
const EMBER_TIME := 0.35
## 火碰到人時往身體裡多吃進幾像素，看起來是貼著身體散開。
const BODY_SINK := 2.0
const CLING_SECONDS := 1.0
const LIGHT_ENERGY := 1.1

var tank: FuelTank
var flame_length := 0.0

var _cooldown := 0.6
var _flame_box: ContactHitbox
var _flame_light: PointLight2D
var _fire: FireFx
var _flicker := 1.0
var _flicker_left := 0.0
## 剛燒過的人身上的小火苗還剩幾秒。
var _cling_left := 0.0
var _sound_left := 0.0
var _burn_progress := 0.0


func _setup_states() -> void:
	fsm.add(&"patrol", _patrol_tick)
	fsm.add(&"ignite", _ignite_tick, _ignite_enter)
	fsm.add(&"burn", _burn_tick, _burn_enter, _burn_exit)
	fsm.add(&"recover", _recover_tick)
	fsm.start(&"patrol")


func _ready() -> void:
	super._ready()
	if data == null:
		return
	_flame_box = ContactHitbox.new()
	add_child(_flame_box)
	_flame_box.setup(Combat.Team.ENEMY, maxi(1, data.contact_damage), &"flamer_burn", Vector2(data.attack_range, FLAME_HEIGHT))
	_flame_box.active = false
	_flame_light = LightKit.create_point_light(FLAME_COLOR, 90.0, 0.0, false, false)
	_flame_light.enabled = false
	add_child(_flame_light)
	_fire = FireFx.attach(self)
	tank = FuelTank.new()
	add_child(tank)
	tank.setup(maxi(1, data.ability_damage), data.projectile)
	tank.follow(facing, TANK_OFFSET)
	tank.exploded.connect(_on_tank_exploded)
	tank.health.damaged.connect(_on_tank_hit)


func has_tank() -> bool:
	return tank != null and is_instance_valid(tank) and not tank.is_exploded


func is_burning() -> bool:
	return fsm.is_in(&"burn")


func _on_stunned() -> void:
	if fsm.is_in(&"ignite") or fsm.is_in(&"burn"):
		_stop_flame()
		fsm.transition(&"recover")


func _on_defeated(_info: DamageInfo) -> void:
	_stop_flame()
	if tank != null and is_instance_valid(tank) and not tank.is_exploded:
		tank.hurtbox.enabled = false
		tank.visible = false


## 長彈穿過身體打到背後的罐子（NE-648）。
func _on_hit(info: DamageInfo) -> void:
	if not info.breaks_parts or not has_tank() or not info.contact_point.is_finite():
		return
	var end := info.contact_point + info.knockback.normalized() * THROUGH_BODY
	if Geometry2D.segment_intersects_circle(info.contact_point, end, tank.world_center(), FuelTank.SIZE.y * 0.5) >= 0.0:
		var pierced := DamageInfo.create(1, info.team, info.source_id, info.knockback)
		pierced.breaks_parts = true
		pierced.contact_point = tank.world_center()
		tank.hurtbox.receive(pierced)


## 罐子挨了一下還沒爆：管線破了（part_breaks.json 的 tank，NE-610）。
func _on_tank_hit(info: DamageInfo) -> void:
	if _wear == null or is_dying() or tank.health.current <= 0:
		return
	info.bone = &"tank"
	_wear_part(info)


## 燃料罐爆炸：牠被炸得暈眩（爆炸傷害已由爆炸本身造成）。
func _on_tank_exploded(_tank: FuelTank) -> void:
	if is_dying():
		return
	_stop_flame()
	if reaction != null:
		reaction._finish()
	stun(data.stagger_duration)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if tank != null and is_instance_valid(tank):
		tank.follow(facing, TANK_OFFSET, rig.turn.upper_width() if rig != null and rig.turn != null else 1.0)
	_cling_left = maxf(0.0, _cling_left - delta)
	var target := _target() as Player
	if _cling_left > 0.0 and target != null:
		_fire.cling(target.hurtbox.contact_bounds(), target.velocity, _cling_left / CLING_SECONDS, target.rig())


# ---------------------------------------------------------------------------
# 狀態
# ---------------------------------------------------------------------------

func _patrol_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if not _can_see_target(data.detect_range, 70.0):
		_patrol(data.move_speed)
		return
	_face_target()
	var distance := _distance_to_target()
	var reach := data.attack_range + MUZZLE_OFFSET
	if distance > reach * APPROACH_RATIO and not (is_on_floor() and _is_ledge_ahead()):
		velocity.x = facing * data.move_speed
	else:
		velocity.x = 0.0
	if _cooldown <= 0.0 and _token_free() and distance <= reach * IGNITE_RANGE_RATIO:
		fsm.transition(&"ignite")


func _ignite_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_start_telegraph(data.telegraph_time)
	Sfx.play(&"ignite", -4.0)
	_flame_light.enabled = true


func _ignite_tick(delta: float) -> void:
	velocity.x = 0.0
	var t := clampf(fsm.time_in_state / maxf(0.05, data.telegraph_time), 0.0, 1.0)
	# 先是噴口一小截藍火，越燒越旺，中間斷一下才整股噴出來。
	flame_length = 0.0 if t > 0.86 else lerpf(5.0, data.attack_range * 0.3, t * t)
	if flame_length > 0.0:
		_short_jet(flame_length)
	_flame_light.global_position = _muzzle() + Vector2(facing * 10.0, 0)
	_flame_light.energy = (0.25 + 0.45 * t) * _flicker_scale(delta)
	if not is_telegraphing():
		fsm.transition(&"burn")


func _burn_enter() -> void:
	_burn_progress = 0.0
	_sound_left = 0.0
	_flame_box.active = true


func _burn_exit() -> void:
	flame_length = 0.0
	_flame_box.active = false


func _burn_tick(delta: float) -> void:
	_burn_progress = clampf(fsm.time_in_state / maxf(0.1, data.ability_time), 0.0, 1.0)
	var blocked := is_on_wall() or (is_on_floor() and _is_ledge_ahead())
	velocity.x = 0.0 if blocked else facing * data.ability_speed
	# 火舌先衝出去，再維持；被牆擋住就截短。
	var reach := data.attack_range * clampf(fsm.time_in_state / RAMP_TIME, 0.2, 1.0)
	var wall := _clip_to_wall(data.attack_range)
	flame_length = minf(reach, wall)
	_feed_fire(reach, wall)
	var length := maxf(MIN_FLAME_LENGTH, flame_length)
	var origin := to_local(_muzzle())
	_flame_box.resize(Vector2(length, FLAME_HEIGHT), origin + Vector2(facing * (length * 0.5), 0.0))
	_flame_light.global_position = _muzzle() + Vector2(facing * length * 0.5, 0)
	_flame_light.energy = LIGHT_ENERGY * _flicker_scale(delta)
	_sound_left -= delta
	if _sound_left <= 0.0:
		_sound_left = SOUND_INTERVAL
		Sfx.play(&"flame", -9.0, 0.1)
		Fx.embers(_muzzle() + Vector2(facing * length * randf_range(0.5, 0.9), -4.0), FLAME_COLOR, 2, 60.0, 0.6, 6.0)
	if fsm.time_in_state >= data.ability_time:
		fsm.transition(&"recover")


func _recover_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	var glow := 1.0 - fsm.time_in_state / EMBER_TIME
	_flame_light.enabled = glow > 0.0
	_flame_light.energy = LIGHT_ENERGY * 0.6 * maxf(0.0, glow) * _flicker_scale(delta)
	for sputter in SPUTTERS:
		if fsm.time_in_state >= sputter.x and fsm.time_in_state < sputter.y:
			_short_jet(SPUTTER_REACH)
	if fsm.time_in_state >= RECOVER_TIME:
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"patrol")


func _stop_flame() -> void:
	flame_length = 0.0
	if _flame_box != null:
		_flame_box.active = false
	if _flame_light != null:
		_flame_light.enabled = false


## 點火和收火時噴嘴前的一小截，燒不到人；貼著牆也不穿過去。
func _short_jet(reach: float) -> void:
	var wall := _clip_to_wall(reach + 12.0)
	_fire.jet(_muzzle(), Vector2(facing, 0.0), minf(reach, wall), INF, FireFx.Stop.NONE, wall if wall < reach + 12.0 else INF)


## 把這一格的火交給 FireFx：燒到人就在身前散開、包過去，燒到牆就沿牆攤開。會燒到的範圍不變，看到的火也停在同一個地方。
func _feed_fire(reach: float, wall: float) -> void:
	var from := _muzzle()
	var stop := wall
	var kind := FireFx.Stop.WALL if wall < data.attack_range else FireFx.Stop.NONE
	var target := _target() as Player
	if target != null:
		var body := target.hurtbox.contact_bounds()
		var near := (body.position.x if facing > 0 else body.end.x) - from.x
		if near * facing > -body.size.x and near * facing < stop and absf(body.get_center().y - from.y) < (body.size.y + FLAME_HEIGHT) * 0.5:
			stop = maxf(4.0, near * facing + BODY_SINK)
			kind = FireFx.Stop.BODY
			_cling_left = CLING_SECONDS
	_fire.jet(from, Vector2(facing, 0.0), reach, stop, kind, wall if wall < data.attack_range else INF, data.attack_range)


## 火光的明暗：每隔幾格跳一次，不是平滑的脈動；減少閃光時幾乎不動。
func _flicker_scale(delta: float) -> float:
	_flicker_left -= delta
	if _flicker_left <= 0.0:
		_flicker_left = FireFx.FRAME_TIME
		_flicker = lerpf(1.0, randf_range(0.78, 1.12), Settings.flash_scale())
	return _flicker


## 火焰沿面向方向的實際長度：碰到牆就截斷。
func _clip_to_wall(reach: float) -> float:
	var from := _muzzle()
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(facing * reach, 0.0), Layers.WORLD)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return reach if hit.is_empty() else from.distance_to(hit["position"])


func _rig_aim() -> Vector2:
	return Vector2(facing, 0.04).normalized()


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func _draw_body(color: Color) -> void:
	# 骨架載入失敗時的備用外觀：圓厚的身形與橘色護目鏡。
	var f := float(facing)
	var h := data.body_size.y
	draw_line(Vector2(-4, -h * 0.4), Vector2(-4, 0), color.darkened(0.45), 4.0)
	draw_line(Vector2(4, -h * 0.4), Vector2(4, 0), color.darkened(0.45), 4.0)
	draw_rect(Rect2(-8, -h * 0.82, 16, h * 0.46), color.darkened(0.2))
	draw_circle(Vector2(0, -h * 0.9), 6.0, color.darkened(0.3))
	draw_circle(Vector2(f * 3.0, -h * 0.9), 2.0, LightKit.glow(FLAME_COLOR, 2.0))
