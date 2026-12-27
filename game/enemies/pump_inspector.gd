class_name PumpInspector
extends Enemy
## 抽水巡檢器（第三章泵室與夾層，NE-272）：貼地巡檢的排水機，發現玩家就沿地面短距離衝撞。
## 行為：巡邏 → 預兆（衝撞的路線在地上亮起，越亮越近出發）→ 沿亮起的路線衝到底 → 煞停喘息（反擊空檔）→ 巡邏。
## 路線在預兆開始時決定，碰到牆或地面斷掉就停在前面，不會衝下平台；玩家站上上橋或照護步道就不會被撞。
## 背後的閥門破了（NE-649）：沒有壓力，衝不動，改成站定了往前噴一股水把人往後推；走過和噴到的地方留下水灘。
##       水灘平常沒事，垂著探頭的絕緣巡檢器掃過去才會通電。
## 應對：看到地上亮線就跳過或往旁邊讓開，也可以舉盾擋；煞停喘息時從背後打。
## 數值：attack_range＝開始預兆的距離、telegraph_time＝地面亮多久、ability_radius＝衝撞距離、
##       ability_speed＝衝撞速度、ability_damage＝衝撞傷害、ability_time＝煞停喘息的秒數。
## 外觀：零件式外觀（資料的 creature_skin）；載入失敗時退回程式繪製的貼地機身。

## 預兆路線往前探地面的間隔（像素）與能爬的落差；玩家要在差不多同一層才會出招。
const PROBE_STEP := 8.0
const PROBE_DROP := 10.0
const SAME_FLOOR := 40.0
const RAM_TIMEOUT := 1.2
const SOURCE_RAM := &"pump_inspector_ram"
## 巡邏只在出生點左右這麼遠（像素）：留在戰鬥區裡，不晃進電話亭、門禁前室這些安全區。
const PATROL_RANGE := 80.0
## 噴水：多近才噴、噴幾秒、管口在哪裡（面向前方、離地）、水柱多粗、把人往後推多快。
const JET_RANGE := 92.0
const JET_SECONDS := 1.1
const NOZZLE := Vector2(14.0, 9.0)
const JET_THICK := 14.0
const JET_PUSH := Vector2(230.0, -60.0)
const SOURCE_JET := &"pump_inspector_jet"
const DRIBBLE_EVERY := 0.11
## 水灘：每走幾像素漏一灘、多寬、幾秒乾、同時最多幾灘；通電時主角與敵人各受多少傷。
const SPILL_EVERY := 46.0
const SPILL_WIDTH := 38.0
const SPILL_SECONDS := 12.0
const SPILLS := 4
const SPILL_DAMAGE := 1
const SPILL_ENEMY_DAMAGE := 3

var _cooldown := 0.4
var _dry := false
var _jet: WaterJet
## 水柱打主角的與打他自己同伴的。
var _jet_hits: Array[ContactHitbox] = []
var _spills: Array[SpilledWater] = []
var _spilled_at := INF
var _dribble_in := 0.0
var _ram_end_x := 0.0
## 衝撞會走過的地面，一段一段的轉折點：斜坡上亮線要貼著坡。
var _ram_path := PackedVector2Array()
var _floor_ray := PhysicsRayQueryParameters2D.new()
var _wall_ray := PhysicsRayQueryParameters2D.new()


func _setup_states() -> void:
	fsm.add(&"patrol", _patrol_tick)
	fsm.add(&"windup", _windup_tick, _windup_enter)
	fsm.add(&"ram", _ram_tick, _ram_enter, _ram_exit)
	fsm.add(&"recover", _recover_tick, _recover_enter)
	fsm.add(&"brace", _brace_tick, _brace_enter)
	fsm.add(&"spray", _spray_tick, _spray_enter, _spray_exit)
	fsm.start(&"patrol")


## 被打出硬直時取消衝撞（預兆中被打斷也算）。
func _on_stunned() -> void:
	if fsm.is_in(&"windup") or fsm.is_in(&"ram") or fsm.is_in(&"brace") or fsm.is_in(&"spray"):
		fsm.transition(&"recover")


func _patrol_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	var offset := global_position.x - _home.x
	if absf(offset) >= PATROL_RANGE and signf(offset) == float(facing) and _alert_left <= 0.0 and not is_lured():
		facing = -facing
	_patrol(data.move_speed)
	if _dry and absf(global_position.x - _spilled_at) >= SPILL_EVERY:
		_spilled_at = global_position.x
		_spill(global_position)
	var target := _target()
	if _cooldown > 0.0 or target == null or not _token_free():
		return
	if absf(target.global_position.y - global_position.y) > SAME_FLOOR:
		return
	if _can_see_target(JET_RANGE if _dry else data.attack_range, SAME_FLOOR):
		fsm.transition(&"brace" if _dry else &"windup")


func _windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_ram_end_x = _plan_ram()
	_start_telegraph(data.telegraph_time)
	Sfx.play(&"beep", -10.0)


func _windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if not is_telegraphing():
		fsm.transition(&"ram")


func _ram_enter() -> void:
	if contact != null:
		contact.damage = maxi(data.contact_damage, data.ability_damage)
		contact.source_id = SOURCE_RAM
	Fx.dust(global_position, 6, 70.0)
	Sfx.play(&"dash", -5.0)


func _ram_exit() -> void:
	if contact != null:
		contact.damage = data.contact_damage
		contact.source_id = data.contact_source_id


## 衝到預兆畫出的終點就停；撞牆、地面斷掉或逾時也停，不會滑出亮線。
func _ram_tick(delta: float) -> void:
	var remaining := (_ram_end_x - global_position.x) * facing
	if remaining <= 1.0 or is_on_wall() or fsm.time_in_state > RAM_TIMEOUT or (is_on_floor() and _is_ledge_ahead()):
		velocity.x = 0.0  # 停在亮線終點：煞停不滑出預兆畫的路線
		fsm.transition(&"recover")
		return
	velocity.x = facing * minf(data.ability_speed, remaining / maxf(delta, 0.0001))
	if int(fsm.time_in_state * 30.0) % 3 == 0:
		Fx.dust(global_position, 1, 24.0)


func _recover_enter() -> void:
	Fx.sparks(global_position + Vector2(facing * data.body_size.x * 0.5, -4), Palette.WARNING, 5, 110.0, 0.25, Vector2(-facing, -0.4))


func _recover_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, data.ability_speed * 3.0 * delta)
	if fsm.time_in_state >= data.ability_time:
		_face_target()
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"patrol")


## 閥門破了就一直破著：離開再回來還是只會噴水。
func habit() -> int:
	return 1 if _dry else 0


func restore_habit(_habit: int) -> void:
	_dry = true
	if _wear != null:
		_wear.already_broken(&"valve")
	_cooldown = maxf(_cooldown, 0.5)
	if _jet_hits.is_empty():
		for team: Combat.Team in [Combat.Team.ENEMY, Combat.Team.PLAYER]:
			_jet_hits.append(_make_jet_hit(team))


func _make_jet_hit(team: Combat.Team) -> ContactHitbox:
	var box := ContactHitbox.new()
	add_child(box)
	box.setup(team, 1, SOURCE_JET, Vector2(8.0, JET_THICK))
	box.knockback_override = JET_PUSH
	box.active = false
	box.spares = func(other: Hurtbox) -> bool: return is_ancestor_of(other)
	if team == Combat.Team.PLAYER:
		box.launch = LaunchData.new()
		box.launch.speed = JET_PUSH.x
		box.launch.lift = -JET_PUSH.y
	return box


func _nozzle() -> Vector2:
	return global_position + Vector2(facing * NOZZLE.x, -NOZZLE.y)


## 站定、機身往後坐，管口先滴水再噴。
func _brace_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_dribble_in = 0.0
	_start_telegraph(data.telegraph_time)
	Sfx.play(&"vent", -12.0, 0.1)


func _brace_tick(delta: float) -> void:
	velocity.x = 0.0
	_dribble_in -= delta
	if _dribble_in <= 0.0:
		_dribble_in = DRIBBLE_EVERY
		Fx.splash(global_position + Vector2(facing * randf_range(NOZZLE.x, NOZZLE.x + 6.0), -1.0))
	if not is_telegraphing():
		fsm.transition(&"spray")


func _spray_enter() -> void:
	_wall_ray.from = global_position + Vector2(0.0, -NOZZLE.y)
	_wall_ray.to = _nozzle() + Vector2(facing * WaterJet.SPEED, 0.0)
	_wall_ray.collision_mask = Layers.WORLD
	var wall := get_world_2d().direct_space_state.intersect_ray(_wall_ray)
	_jet = WaterJet.new()
	_jet.setup(facing, NOZZLE.y, absf((wall["position"] as Vector2).x - _nozzle().x) if not wall.is_empty() else INF)
	add_child(_jet)
	_jet.global_position = _nozzle()
	for box in _jet_hits:
		box.repeat_every = JET_SECONDS * 2.0  # 一次噴水每個人只算一下
	Sfx.play(&"vent", -4.0, 0.05)


func _spray_tick(_delta: float) -> void:
	velocity.x = 0.0
	var reach := maxf(1.0, _jet.length())
	var nearest := INF
	for box in _jet_hits:
		for area in box.get_overlapping_areas():
			if area is Hurtbox and not is_ancestor_of(area):
				nearest = minf(nearest, maxf(4.0, absf(area.global_position.x - _nozzle().x) - 4.0))
		box.resize(Vector2(reach, JET_THICK), Vector2(facing * (NOZZLE.x + reach * 0.5), -NOZZLE.y))
		box.active = true
	_jet.block(nearest)
	if fsm.time_in_state >= JET_SECONDS:
		_spill(Vector2(_jet.landing().x, global_position.y))
		fsm.transition(&"recover")


func _spray_exit() -> void:
	for box in _jet_hits:
		box.active = false
	if is_instance_valid(_jet):
		_jet.shut()
	_jet = null


func _physics_process(delta: float) -> void:
	if _jet != null and is_dying():
		_spray_exit()
	super(delta)


## 在腳下留一灘水：旁邊已經有就讓那灘晚點乾；太多就讓最舊的先乾。懸在平台邊外的不留。
func _spill(at: Vector2) -> void:
	_spills = _spills.filter(func(water: Variant) -> bool: return is_instance_valid(water))
	for water in _spills:
		if absf(water.global_position.x - at.x) < SPILL_WIDTH * 0.8:
			water.top_up(SPILL_SECONDS)
			return
	for side: float in [-0.5, 0.5]:
		if not _ground_under(at.x + SPILL_WIDTH * side - global_position.x):
			return
	if _spills.size() >= SPILLS:
		(_spills.pop_front() as SpilledWater).dry_up()
	_spills.append(SpilledWater.spill(get_parent(), at, SPILL_WIDTH, SPILL_SECONDS, SPILL_DAMAGE, SPILL_ENEMY_DAMAGE))


## 衝撞的終點：沿面向往前每 PROBE_STEP 探一次，遇到牆或腳下沒有地面（落差大於 PROBE_DROP）就停在前一格。
func _plan_ram() -> float:
	var space := get_world_2d().direct_space_state
	var half := data.body_size.x * 0.5
	var reach := maxf(PROBE_STEP, data.ability_radius)
	var end := global_position.x
	var travelled := PROBE_STEP
	var foot := global_position.y
	_ram_path = PackedVector2Array([Vector2(end + facing * half, foot)])
	while travelled <= reach:
		var x := global_position.x + facing * travelled
		_wall_ray.from = Vector2(end + facing * half, foot - 6.0)
		_wall_ray.to = Vector2(x + facing * half, foot - 6.0)
		_wall_ray.collision_mask = Layers.SOLID
		if not space.intersect_ray(_wall_ray).is_empty():
			break
		_floor_ray.from = Vector2(x + facing * half, foot - 6.0)
		_floor_ray.to = Vector2(x + facing * half, foot + PROBE_DROP)
		_floor_ray.collision_mask = Layers.WORLD
		var ground := space.intersect_ray(_floor_ray)
		if ground.is_empty():
			break
		end = x
		foot = (ground["position"] as Vector2).y
		_extend_path(Vector2(end + facing * half, foot))
		travelled += PROBE_STEP
	return end


## 同一個坡度只留頭尾兩點，亮線才是連著的一整條。
func _extend_path(at: Vector2) -> void:
	var count := _ram_path.size()
	if count >= 2 and is_equal_approx((at.y - _ram_path[-1].y) / (at.x - _ram_path[-1].x), (_ram_path[-1].y - _ram_path[-2].y) / (_ram_path[-1].x - _ram_path[-2].x)):
		_ram_path[-1] = at
	else:
		_ram_path.append(at)


## 預兆：衝撞路線在地上亮起（紅＝會撞到你），越接近出發越亮、越往前延伸；終點有一道短停止線。
func _show_telegraph() -> void:
	if fsm.is_in(&"brace"):
		telegraph_fx().glint(_nozzle(), 1.0 - clampf(_telegraph_left / maxf(0.01, data.telegraph_time), 0.0, 1.0), Palette.WARNING)
		return
	if not fsm.is_in(&"windup"):
		return
	# 衝撞的路線：地面從腳前一路震到牠會停下的地方。
	var t := 1.0 - clampf(_telegraph_left / maxf(0.01, data.telegraph_time), 0.0, 1.0)
	var start := global_position.x + facing * data.body_size.x * 0.5
	var end := _ram_end_x + facing * data.body_size.x * 0.5
	var lit := absf(end - start) * minf(1.0, 0.35 + t)
	for i in range(1, _ram_path.size()):
		var from := _ram_path[i - 1]
		var left := lit - absf(from.x - start)
		if left <= 0.0:
			break
		telegraph_fx().ground(from, from.lerp(_ram_path[i], minf(1.0, left / absf(_ram_path[i].x - from.x))), 0.3 + 0.7 * t)
	telegraph_fx().glint(_eye_point(), t, Palette.WARNING)


## 外觀載入失敗時的程式繪製：低矮的抽水機身、前方吸水嘴與紅色感測眼。
func _draw_body(color: Color) -> void:
	var f := float(facing)
	var w := data.body_size.x
	var h := data.body_size.y
	draw_rect(Rect2(-w * 0.5, -h, w, h - 3.0), color)
	draw_rect(Rect2(-w * 0.5, -h, w, 2.0), color.lightened(0.3))
	draw_rect(Rect2(f * w * 0.5 - (6.0 if f > 0.0 else 0.0), -h * 0.45, 6.0, h * 0.3), color.darkened(0.35))
	for i in 3:
		draw_circle(Vector2(-w * 0.35 + i * w * 0.35, -2.0), 2.0, color.darkened(0.5))
	var eye := LightKit.glow(Palette.DANGER, 3.0 if is_telegraphing() else 1.4)
	draw_circle(Vector2(f * w * 0.3, -h + 4.0), 1.5, eye)


## 登場：壓低車身空轉，輪子往後甩出一點水霧，前燈亮起來。
func _act_out(pose: StringName, t: float, _delta: float) -> void:
	if pose != &"windup":
		return
	telegraph_fx().glint(_eye_point(), minf(1.0, t * 1.4), Palette.WARNING)
	if Engine.get_physics_frames() % 9 == 0:
		Fx.dust(global_position + Vector2(-facing * data.body_size.x * 0.4, 0.0), 2, 46.0)
