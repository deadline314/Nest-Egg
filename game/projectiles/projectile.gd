class_name Projectile
extends Area2D
## 子彈：由 ProjectilePool 管理生命週期，請勿自行 queue_free。

signal expired(projectile: Projectile)

const REFLECT_SPEED_SCALE := 1.35
const REFLECT_DAMAGE_SCALE := 2.0
## 反彈子彈的衝擊力（重擊，打得一般敵人硬直）。
const REFLECT_IMPACT := 6.0
## 曳光的長度＝一次曝光（秒）飛過的距離：快的子彈是一道光，慢的只比彈頭長一點；慢動作時曝光跟著變短，看得到彈頭。
const EXPOSURE := 0.032
## 霰彈飛不到這麼遠時算近距離（世界像素）。
const POINT_BLANK := 90.0
## 敵人的子彈慢得可以躲，照同樣的曝光只會是一顆點；拖影拉長，看起來和主角的一樣細長，靠顏色分辨是誰的。
const HOSTILE_EXPOSURE := 0.085
## 長度差不到這麼多（像素）就不重畫。
const STREAK_STEP := 0.4
const HEAVY_STYLES: PackedStringArray = ["rail", "shell", "slug"]
## 打不穿的牆，厚度在這以內背面會震下碎塊（像素）。
const SPALL_DEPTH := 48.0
const SMOKE_INTERVAL := 0.045
## 傷害數字只在重擊（衝擊力達此值）或弱點時顯示。
const HEAVY_NUMBER_IMPACT := 6.0
const MAX_SWEEP_CONTACTS := 24
const CONTACT_ADVANCE := 0.05
## 有外形資料的敵人（NE-599）：子彈看起來就是一條細線，只往外放寬這麼多；看得出一顆的大子彈放寬到它的邊緣內側。
const THIN_RADIUS := 3.0
const THIN_REACH := 0.8
const BALL_INSET := 1.5
const ProjectileArt := preload("res://game/projectiles/projectile_art.gd")

var spec: ProjectileSpec
var team: Combat.Team = Combat.Team.PLAYER
var velocity := Vector2.ZERO
var active := false

var _life := 0.0
var _pierce_left := 0
## 反彈後的傷害倍率與顏色（規格資源是共用的，所以覆寫值存在子彈本身）。
var _damage_scale := 1.0
var _color := Color.WHITE
var _hit_ids: Dictionary[int, bool] = {}
var _shape := CircleShape2D.new()
## 子彈打在牆上的聲響：比開槍小，只有靠聽的敵人會當真。
const WALL_NOISE := 0.45

var _sweep := PhysicsShapeQueryParameters2D.new()
var _sweep_exclude: Array[RID] = []
## 部位路徑檢查（resolve_along）用的射線；只在接觸點落在整體、路徑上可能有部位時才查詢。
var _path_ray := PhysicsRayQueryParameters2D.new()
var _path_exclude: Array[RID] = []
var _path_owner: Hurtbox
## 這一格的路上會碰到誰的身體：[那個人的大框, 那時這一格還剩多少秒, 碰到的骨頭, 碰到的部位]。中間先撞到牆就輪不到他。
var _ahead: Array[Array] = []
## 曳光現在多長、從槍口飛了多遠、電離痕跡從哪裡接著畫；碰到的面朝哪邊（沒有就是 ZERO）。
var _streak := 0.0
var _flown := 0.0
var _look := {}
## 同一槍裡的上一顆鐵砂（電弧拉在兩顆之間）；不帶電就沒有。
var _mate: Projectile
static var _latest: Projectile
static var _latest_frame := -1
var _wake_from := Vector2.INF
## 已經穿過一道牆；剛穿過的那一格到這裡為止，下一格從牆的另一邊繼續飛。
var _bored := false
var _bored_now := false
var _contact_normal := Vector2.ZERO
## 最後打到什麼材質；空的＝還沒打到東西。
var _landed := &""
var _smoke_left := 0.0
## 前面會打中的擺設，飛到了才算（SwayKick.graze）。
var _due: Array[Array] = []
var _went_through := false
## 被鞭子捲住了：不自己飛、不打人，位置由捲住的人帶著走（WhipCatch）。
var _carried := false
## 紙頁（NE-651）：畫面與判定的寬窄都由這張紙決定。
var _sheet: PaperSheets.Sheet


func _init() -> void:
	_sweep.shape = _shape
	_sweep.collide_with_areas = true
	_sweep.collide_with_bodies = true
	_sweep.margin = 0.0
	collision_layer = 0
	monitorable = false
	monitoring = false
	visible = false
	var shape_node := CollisionShape2D.new()
	shape_node.shape = _shape
	add_child(shape_node)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)


func _ready() -> void:
	LightKit.mark_emissive(self)
	set_physics_process(active)


func activate(p_spec: ProjectileSpec, origin: Vector2, direction: Vector2, p_team: Combat.Team, speed_multiplier := 1.0) -> void:
	spec = p_spec
	team = p_team
	global_position = origin
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	velocity = dir * spec.speed * maxf(0.05, speed_multiplier)
	rotation = velocity.angle()
	_life = spec.lifetime
	_pierce_left = spec.pierce
	_hit_ids.clear()
	_due.clear()
	_went_through = false
	_streak = 0.0
	_flown = 0.0
	_smoke_left = 0.0
	_damage_scale = 1.0
	_contact_normal = Vector2.ZERO
	_landed = &""
	_shape.radius = maxf(1.0, spec.radius)
	_look = GunFx.look_for(spec)
	_color = GunFx.shot_color(_look, spec.color)
	_mate = null
	_bored = false
	_bored_now = false
	_carried = false
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_INHERIT
	if _look.has("residue"):
		if _latest_frame == Engine.get_physics_frames() and is_instance_valid(_latest) and is_same(_latest._look, _look):
			_mate = _latest
		_latest = self
		_latest_frame = Engine.get_physics_frames()
	_wake_from = origin if str(_look.get("wake", "")) != "" else Vector2.INF
	_update_mask()
	active = true
	visible = true
	set_physics_process(true)
	set_deferred(&"monitoring", true)
	queue_redraw()
	var pages := PaperSheets.here() if spec.visual_style == "paper" else null
	_sheet = pages.follow(self) if pages != null else null


func deactivate() -> void:
	if not active:
		return
	active = false
	visible = false
	set_physics_process(false)
	set_deferred(&"monitoring", false)
	if _sheet != null:
		var sheet := _sheet
		_sheet = null
		sheet.leave(_contact_normal)
	expired.emit(self)


## 紙被打掉了：子彈結束，紙自己飄下去。
func drop_sheet() -> void:
	_sheet = null
	deactivate()


## 判定的半徑跟著外形變（紙側過去就變窄）。
func set_reach(radius: float) -> void:
	_shape.radius = maxf(1.0, radius)


func carry() -> void:
	_carried = true
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON  # 和鞭梢同一套補間，不然會比鞭梢早一格
	set_deferred(&"monitoring", false)


## 捲著的子彈從 from 丟回去；傷害是一般反彈的 bonus 倍。
func fling(from: Vector2, direction: Vector2, bonus: float) -> void:
	_carried = false
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_INHERIT
	global_position = from
	reset_physics_interpolation()
	_reflect(direction)
	_damage_scale *= bonus
	set_deferred(&"monitoring", true)


func _physics_process(delta: float) -> void:
	if not active or _carried:
		return
	if spec.gravity != 0.0:
		velocity.y += spec.gravity * delta
		rotation = velocity.angle()
	var from := global_position
	_move_swept(delta)
	_leave_traces(from, delta)
	if not active:
		return
	_life -= delta
	if _life <= 0.0:
		_finish(false)


## Sweep the same circle used by Area2D. Trails never participate in collision.
## The bounded contact loop also handles penetration and a new team after a parry.
func _move_swept(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	if _meet_cover(velocity * delta):
		return
	var remaining := delta
	_sweep_exclude.clear()
	_sweep_exclude.append(get_rid())
	_ahead.clear()
	for contact in MAX_SWEEP_CONTACTS:
		if not active or _carried or remaining <= 0.000001:
			return
		_sweep.collision_mask = _collision_mask()
		_sweep.exclude = _sweep_exclude
		_sweep.transform = Transform2D(0.0, global_position)
		_sweep.motion = Vector2.ZERO
		# cast_motion intentionally ignores initial overlaps: resolve these first.
		var hit := space.get_rest_info(_sweep)
		if hit.is_empty():
			var body := _next_body()
			var motion := velocity * (remaining - float(body[1]) if not body.is_empty() else remaining)
			_sweep.motion = motion
			var fractions := space.cast_motion(_sweep)
			if fractions.size() < 2 or fractions[0] >= 1.0:
				global_position += motion
				if body.is_empty():
					return
				remaining = float(body[1])
				_ahead.erase(body)
				_contact_normal = Vector2.ZERO
				_strike(body[0], body[2], body[3])
				continue
			var fraction := minf(1.0, fractions[1] + CONTACT_ADVANCE / maxf(motion.length(), CONTACT_ADVANCE))
			global_position += motion * fraction
			remaining -= motion.length() / maxf(velocity.length(), 0.001) * fraction
			_sweep.transform.origin = global_position
			_sweep.motion = Vector2.ZERO
			hit = space.get_rest_info(_sweep)
			if hit.is_empty():
				# Conservatively stop at the safe point if the physics contact disappears.
				global_position -= motion * (fraction - fractions[0])
				return
		var collider := instance_from_id(int(hit["collider_id"])) as Node2D
		_sweep_exclude.append(hit["rid"])
		_contact_normal = hit["normal"]
		var target := collider as Hurtbox
		if target != null and target.root().outline != null:
			_look_ahead(target, remaining)
		elif collider is Area2D:
			_on_area_entered(collider)
		elif collider != null:
			_on_body_entered(collider)
			if _bored_now:
				_bored_now = false
				return
	# Dense overlap cannot turn into unbounded query work or a head passing through walls.
	deactivate()


## 碰到架在身體前面的武器（NE-629）：在那一點就算打到，不飛過武器才消失。
func _meet_cover(motion: Vector2) -> bool:
	var target := Hurtbox.covered if is_instance_valid(Hurtbox.covered) else null
	if target == null or target.team == team or not target.can_receive():
		return false
	var at: Vector2 = target.cover.call(global_position, motion)
	if not at.is_finite():
		return false
	global_position = at
	_strike(target)
	return true


## 進了某個敵人的大框：算這一格剩下的路會不會真的碰到他的身體，會的話記下來，走到那裡才算命中。
func _look_ahead(target: Hurtbox, remaining: float) -> void:
	if target.team == team or not target.can_receive():
		return
	var outline := target.root().outline
	var at := outline.enter(global_position, velocity * remaining, body_reach())
	if at >= 0.0:
		_ahead.append([target.root(), remaining * (1.0 - at), outline.hit_bone, outline.hit_box])


## 最先會碰到的身體；沒有就是空的。
func _next_body() -> Array:
	var next: Array = []
	for body in _ahead:
		if next.is_empty() or float(body[1]) > float(next[1]):
			next = body
	return next


## 霰彈還沒散開：打在木板上是整塊打斷，不是一個一個小洞。
func point_blank() -> bool:
	return spec.visual_style in ["pellet", "slug"] and _flown < POINT_BLANK


## 打有外形資料的敵人時，子彈從中心往外多寬還算碰到。
func body_reach() -> float:
	return THIN_REACH if _shape.radius <= THIN_RADIUS else _shape.radius - BALL_INSET


## 這一格飛過的路上留下的東西：曳光的長度、火箭的煙、軌道砲的電離痕跡、穿過水面的水花。命中而停下的那一格也要算。
func _leave_traces(from: Vector2, delta: float) -> void:
	var at := global_position
	var muzzle := is_zero_approx(_flown)
	_flown += from.distance_to(at)
	if _reach_scenery(at) and active:
		deactivate()
	else:
		_due.append_array(SwayKick.graze(get_world_2d().direct_space_state, from, at, team == Combat.Team.PLAYER, muzzle, point_blank()))
	if not WaterSurfaces.is_empty():
		var splash := WaterSurfaces.crossing(from, at)
		if splash.is_finite():
			HitFeedback.play(&"water", splash, Vector2.UP, _color)
	if _wake_from.is_finite() and (not active or _wake_from.distance_to(at) >= GunFx.WAKE_STEP):
		GunFx.wake(_look, _wake_from, at, _color)
		_wake_from = at
	if _look.has("residue"):
		GunFx.residue_trail(_look, from, at, _flown, _mate.global_position if is_instance_valid(_mate) and _mate.active else Vector2.INF)
	if spec.visual_style in ProjectileArt.GROUND_WAVES:
		SlamFx.travel(from, at, _flown, spec.visual_style == "quake")
	if not active:
		return
	if spec.smoke_trail and LightQuality.tier() != LightQuality.Tier.LOW:
		_smoke_left -= delta
		if _smoke_left <= 0.0:
			_smoke_left = SMOKE_INTERVAL
			GunFx.trail_smoke(at)
			queue_redraw()  # 尾焰換一張
	var limit := minf(spec.trail_distance, velocity.length() * (HOSTILE_EXPOSURE if team == Combat.Team.ENEMY else EXPOSURE) * Engine.time_scale)
	var streak := clampf(_flown - spec.radius, 0.0, limit)
	if absf(streak - _streak) > STREAK_STEP:
		_streak = streak
		queue_redraw()


## 飛到前面記下的擺設了：打中它。準星就指著它、後面又沒有打得到的人時，子彈停在它身上（回傳 true）；其他時候照樣飛過去。
func _reach_scenery(at: Vector2) -> bool:
	var stops := false
	for i in range(_due.size() - 1, -1, -1):
		var hit := _due[i]
		var point: Vector2 = hit[1]
		if (point - at).dot(velocity) > 0.0:
			continue
		_due.remove_at(i)
		if is_instance_valid(hit[0]):
			SwayKick.touch(hit[0], point, hit[2], hit[3], hit[4], point_blank())
			stops = stops or _rests_on(point)
	return stops


func _rests_on(point: Vector2) -> bool:
	if team != Combat.Team.PLAYER or spec.explosion_radius > 0.0 or spec.pierce > 0 or spec.passes_walls:
		return false
	var toward := velocity.normalized()
	var aimed := PropImpact.aimed_point(self)
	if not aimed.is_finite() or absf((aimed - point).dot(toward)) > 2.0:
		return false
	_path_ray.from = point
	_path_ray.to = point + velocity * _life
	_path_ray.collision_mask = _collision_mask()
	_path_ray.collide_with_areas = true
	_path_ray.collide_with_bodies = false
	_path_ray.exclude = []
	_path_ray.hit_from_inside = true  # 擺設就在敵人身後：子彈已經進了他的範圍，不能停
	var clear := get_world_2d().direct_space_state.intersect_ray(_path_ray).is_empty()
	_path_ray.hit_from_inside = false
	return clear


func _on_area_entered(area: Area2D) -> void:
	if not active:
		return
	var hurtbox := area as Hurtbox
	if hurtbox == null or hurtbox.team == team or not hurtbox.can_receive() or hurtbox.root().outline != null:
		return
	_strike(hurtbox)


## 命中受擊框：造成傷害、格擋或反彈；傷害後依貫穿數決定是否繼續飛。
func _strike(hurtbox: Hurtbox, bone: StringName = &"", part: Hurtbox = null) -> void:
	# 依子彈路徑選部位：身體框先被碰到時，沿著彈道在同一個目標裡找外露的核心或頭部（NE-248）。
	_path_owner = hurtbox.root()
	var entered := hurtbox
	hurtbox = part if part != null else hurtbox.resolve_along(global_position, velocity, 3.0, _is_path_blocked)
	_path_owner = null
	# 回饋的位置：選中的是身體深處的部位時，放在子彈射進那個部位的點，不停在身體邊緣（NE-268）。
	var impact := global_position if hurtbox == entered or part != null else hurtbox.entry_point(global_position, velocity)
	if entered.outline != null and impact == global_position:
		impact += velocity.normalized() * body_reach()  # 火花貼在身體上，不是貼在子彈邊緣
	# 同一發子彈對同一個目標只算一次（頭與身體的受擊框重疊時也一樣）。
	var id := hurtbox.health.get_instance_id() if hurtbox.health != null else hurtbox.get_instance_id()
	if _hit_ids.has(id):
		return
	_hit_ids[id] = true
	if hurtbox.lets_bullets_through:  # 一發只打壞一張紙，不會把排在後面的全部打穿
		if _went_through:
			return
		_went_through = true
	var info := _make_damage()
	info.contact_point = impact
	info.bone = bone
	match hurtbox.receive(info):
		Hurtbox.Result.DAMAGED:
			# 玩家的子彈多疊一層「什麼打中」（子彈、雷射、磁軌…依外觀），敵人的子彈打到玩家由玩家自己的受傷聲負責。
			var flags := {"weak": info.weak_hit, "impact": StringName(spec.visual_style)} if team == Combat.Team.PLAYER else {"weak": info.weak_hit}
			flags["incoming"] = velocity
			flags["heavy"] = _is_heavy()
			flags["cut"] = _cuts()
			var struck := hurtbox.root().get_parent() as Enemy
			if _pierce_left > 0 and struck != null and not hurtbox.lets_bullets_through:
				# 穿出去的那一點在背後：受擊框比身體寬的大個子要從身體中心算，不然噴在他自己身上看不到。
				var along := velocity.normalized()
				var width := struck.data.body_size.x
				flags["through"] = impact + along * maxf(width, (struck.global_position.x - impact.x) * along.x + width * 0.55)
			var surface := HitSurface.of(hurtbox, info)
			if struck != null and surface == HitFeedback.CLOTH:
				flags["cloth"] = struck.skin_color(info)
			flags["inside"] = Spatter.color_in(struck, info.bone)
			flags["opened"] = Spatter.opened(struck, info.bone, surface)
			_landed = HitFeedback.play(surface, struck.spark_point(impact, velocity, info.weak_hit) if struck != null else impact, -velocity.normalized(), spec.color, flags)
			if team == Combat.Team.PLAYER:
				EventBus.hit_confirmed.emit(impact, hurtbox.health.is_dead)
				EventBus.hit_marker.emit(&"kill" if hurtbox.health.is_dead else (&"weak" if info.weak_hit else &"hit"))
				if info.weak_hit or info.get_impact() >= HEAVY_NUMBER_IMPACT:
					EventBus.damage_number.emit(impact, info.amount, &"weak" if info.weak_hit else &"crit", hurtbox.health.get_instance_id())
		Hurtbox.Result.REFLECTED:
			if hurtbox.catcher.is_valid() and hurtbox.catcher.call(self):
				return
			if hurtbox.reflect_from.is_finite():
				global_position = hurtbox.reflect_from
				reset_physics_interpolation()
			_reflect(hurtbox.reflect_direction)
			return
		Hurtbox.Result.BLOCKED:
			# 被格擋：火花反彈、子彈直接消失（即使可貫穿）。擁有者自己播格擋回饋時（玩家的盾）不重複播。
			if not hurtbox.presents_own_guard_feedback:
				_landed = HitFeedback.play(hurtbox.material_id(), impact, -velocity.normalized(), Palette.WHITE, {"ricochet": true, "incoming": velocity})
				Sfx.play(&"enemy_guard_block", -4.0)
			if team == Combat.Team.PLAYER:
				EventBus.hit_marker.emit(&"blocked")
				EventBus.damage_number.emit(impact, 0, &"blocked", hurtbox.health.get_instance_id() if hurtbox.health != null else 0)
			_finish(true)
			return
		_:
			return
	if hurtbox.lets_bullets_through:
		return
	if _pierce_left > 0:
		_pierce_left -= 1
	else:
		_finish(true)


## 從身體接觸點到部位之間是否先有牆（可穿牆的子彈除外）或其他目標的受擊框；同一個目標的整體與部位不算阻擋。
func _is_path_blocked(from: Vector2, to: Vector2) -> bool:
	if from.distance_squared_to(to) < 0.01:
		return false
	_path_exclude.clear()
	_path_exclude.append(get_rid())
	if _path_owner != null:
		_path_exclude.append(_path_owner.get_rid())
		for part in _path_owner.parts:
			_path_exclude.append(part.get_rid())
	_path_ray.from = from
	_path_ray.to = to
	_path_ray.exclude = _path_exclude
	_path_ray.collide_with_areas = true
	_path_ray.collide_with_bodies = not spec.passes_walls
	_path_ray.collision_mask = _collision_mask()
	return not get_world_2d().direct_space_state.intersect_ray(_path_ray).is_empty()


## 命中看起來重不重：軌道槍、砲彈、重彈，還有會打掉部位的。
func _is_heavy() -> bool:
	return spec.breaks_parts or spec.visual_style in HEAVY_STYLES


## 維修用的切割光束：燒出切口，不是打出彈孔。
func _cuts() -> bool:
	return spec.visual_style == "energy" and team == Combat.Team.PLAYER


func _make_damage() -> DamageInfo:
	var info := DamageInfo.create(maxi(1, roundi(spec.damage * _damage_scale)), team, spec.source_id, velocity.normalized() * spec.knockback)
	info.stagger = spec.stagger
	info.origin = global_position
	info.is_projectile = true
	info.went_through = _hit_ids.size() > 1  # 正在打的這一個已經算在裡面
	info.guard_pierce = spec.guard_pierce
	info.launch = spec.launch
	info.wear = spec.wear
	info.point_blank = point_blank()
	if spec.status != null and (spec.status.reach <= 0.0 or _flown <= spec.status.reach):
		info.status = spec.status
	info.heavy = spec.breaks_parts or spec.pierces_wall
	info.breaks_parts = spec.breaks_parts
	if _damage_scale > 1.0:
		info.impact = REFLECT_IMPACT  # 反彈回去的子彈是重擊
	return info


## 撞上實體：一般地形直接消失；可破壞物（有 hit_by_projectile）會受傷，貫穿彈打破後可以繼續飛。
func _on_body_entered(body: Node2D) -> void:
	if not active:
		return
	if body.has_method(&"absorbs_projectile"):
		# 只擋子彈的屏障（蒸汽牆）：子彈被吃掉，不算命中、不冒火花。
		body.call(&"absorbs_projectile", global_position)
		_finish(false)
		return
	if body.has_method(&"hit_by_projectile"):
		var id := body.get_instance_id()
		if _hit_ids.has(id):
			return
		_hit_ids[id] = true
		var info := _make_damage()
		info.contact_point = global_position
		var result: int = body.call(&"hit_by_projectile", info)
		if result == Hurtbox.Result.DAMAGED:
			var box: Variant = body.get(&"hurtbox")
			HitFeedback.play((box as Hurtbox).material_id() if box is Hurtbox else &"", global_position, _surface_normal(), spec.color, {"incoming": velocity})
			if team == Combat.Team.PLAYER:
				EventBus.hit_confirmed.emit(global_position, false)
			if _pierce_left > 0:
				_pierce_left -= 1
				return
	var normal := _surface_normal()
	var contact := global_position - normal * _shape.radius
	if spec.pierces_wall and not _bored and _bore_through(body.get_parent() as Terrain, contact):
		return
	if spec.pierces_wall and not _bored and body.get_parent() is Terrain:
		var back := (body.get_parent() as Terrain).bore(contact, velocity.normalized(), SPALL_DEPTH)
		if back.is_finite():
			GunFx.spall(back, velocity.normalized(), HitFeedback.surface_at(get_tree(), contact - normal * 4.0))
	var look := body.get_node_or_null(^"StruckLook") as StruckLook   # 閘門：是鐵的，不是旁邊的牆
	if look != null:
		look.react(contact, velocity)
	_landed = HitFeedback.play(look.kind if look != null else HitFeedback.surface_at(get_tree(), contact - normal * 4.0), contact, normal, _color.darkened(0.2), {"incoming": velocity, "marks": not body.has_method(&"hit_by_projectile") and (body is StaticBody2D or body is TileMapLayer), "heavy": _is_heavy(), "cut": _cuts()})
	if team == Combat.Team.PLAYER:
		EventBus.world_noise.emit(contact, WALL_NOISE)
	_finish(true)


## 打穿材質准許的牆（NE-648）：從另一邊繼續飛，之後打中第一個東西就停。
func _bore_through(terrain: Terrain, contact: Vector2) -> bool:
	var along := velocity.normalized()
	var out := terrain.bore(contact, along) if terrain != null else Vector2.INF
	if not out.is_finite():
		return false
	_bored = true
	_bored_now = true
	_pierce_left = 0
	if _wake_from.is_finite():
		GunFx.wake(_look, _wake_from, contact, _color)
		_wake_from = out
	var wall := terrain.material_at(contact + along * 4.0)
	var paint: Color = Color(ContainerBox.COLORS.get(wall.id, WallBore.STEEL)) * ContainerBox.LEVEL * 0.7 if wall != null else WallBore.STEEL
	GunFx.bore(contact, out, HitFeedback.surface_at(get_tree(), contact + along * 4.0), _color, paint)
	global_position = out + along * (_shape.radius + 1.0)
	reset_physics_interpolation()
	return true


## 撞到的面朝外的方向；物理沒給（重疊開始）時用來的方向的反向。
func _surface_normal() -> Vector2:
	var back := -velocity.normalized()
	if _contact_normal.length_squared() < 0.25:
		return back
	return _contact_normal if _contact_normal.dot(back) >= 0.0 else -_contact_normal


## 被完美格擋：改由對方陣營擁有，朝指定方向加速飛回，傷害加倍。
func _reflect(direction: Vector2) -> void:
	team = Combat.Team.PLAYER if team == Combat.Team.ENEMY else Combat.Team.ENEMY
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else -velocity.normalized()
	velocity = dir * maxf(velocity.length(), spec.speed) * REFLECT_SPEED_SCALE
	_ahead.clear()
	rotation = velocity.angle()
	_damage_scale = REFLECT_DAMAGE_SCALE
	_color = Palette.CYAN
	_life = spec.lifetime
	_hit_ids.clear()
	_due.clear()
	_went_through = false
	_streak = 0.0
	_flown = 0.0
	_smoke_left = 0.0
	_update_mask()
	queue_redraw()


func _update_mask() -> void:
	set_deferred(&"collision_mask", _collision_mask())


## 子彈會撞到的東西：對方的受擊框、地形，以及只擋子彈的屏障（蒸汽牆）。穿牆的子彈兩者都略過。
func _collision_mask() -> int:
	return Combat.bullet_mask_against(team) | (0 if spec.passes_walls else Layers.WORLD | Layers.SCREEN)


func _finish(impact: bool) -> void:
	if spec.explosion_radius > 0.0 and (impact or spec.explode_on_expire):
		Fx.explosion(global_position, spec.explosion_radius, roundi(spec.explosion_damage * _damage_scale), team, spec.source_id, _color)
	if _look.has("residue"):
		GunFx.residue_end(_look, global_position, _surface_normal(), _landed)
	deactivate()


func _draw() -> void:
	if spec != null:
		ProjectileArt.paint(self, spec, _color, team, _streak)
