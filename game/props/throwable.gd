class_name Throwable
extends CharacterBody2D
## 可撿起來丟的場景物件（NE-254）：靜置 → 被拿著 → 飛行 → 落地（或碎掉、爆炸）。外觀、重量、傷害與爆炸都來自 ThrowableData。
## 飛行時每個物理影格先沿路徑掃一次敵人的受擊框，再用 move_and_collide 撞地形（兩者都是掃掠，不會穿牆或卡進地形）；
## 單向平台只在往下掉時接住。油桶：丟出後撞到東西就爆；放在地上被打壞時先燒 fuse 秒（閃紅光、地面的塵土震到爆炸範圍那麼寬）再爆。
## 不擋玩家與敵人的路；玩家的子彈、近戰與爆炸打得到它（受擊框屬於敵方陣營，所以敵人的子彈不會誤觸）。原點在底邊中點。

signal finished(throwable: Throwable)

enum State { REST, HELD, FLYING, GONE }

const GROUP := &"throwables"
## 落地時速度低於這個就停下來躺著；碎掉需要的撞擊速度。
const SETTLE_SPEED := 60.0
const BREAK_SPEED := 160.0
const GROUND_FRICTION := 900.0
const MAX_FALL_SPEED := 700.0
const MAX_FLIGHT_TIME := 4.0
const PROMPT_RADIUS := 26.0
const DROP_HINTS: Dictionary[String, String] = {
	"ja": "{interact} 置く",
	"en": "{interact} Put down",
}

var data: ThrowableData
var state: State = State.REST
## 誰丟的（陣營決定打得到誰）；靜置時是 ENEMY 陣營的受擊框，讓玩家打得到。
var team: Combat.Team = Combat.Team.PLAYER
var health: HealthComponent
var hurtbox: Hurtbox

var _fuse_left := -1.0
var _fuse_fx: TelegraphFx
var _fuse_fire: FireFx
var _flight_time := 0.0
var _spin := 0.0
var _hit_ids: Dictionary[int, bool] = {}
var _sweep := PhysicsShapeQueryParameters2D.new()
var _sweep_shape := RectangleShape2D.new()
var _terrain_collision := KinematicCollision2D.new()
var _contact_ray := PhysicsRayQueryParameters2D.new()
var _prompt: WorldPrompt
## 靠近時的提示；空白就用資料裡的那一句。
var pickup_hint := ""
## 有人拿過或撞飛過：會響的東西只在這之後落地才響，擺在那裡的不會自己叫。
var touched := false
var _flash := 0.0
var _emission: _Emission
var _body_art: Sprite2D
var _body_id: StringName


func configure(p_data: ThrowableData) -> void:
	data = p_data


func _ready() -> void:
	if data == null:
		push_error("[Throwable] 未指定 ThrowableData，已移除。")
		queue_free()
		return
	for problem in data.validate():
		push_error("[Throwable] %s" % problem)
	collision_layer = 0
	collision_mask = Layers.SOLID
	_contact_ray.collision_mask = Layers.WORLD
	_contact_ray.hit_from_inside = true
	var shape := RectangleShape2D.new()
	shape.size = data.size
	var node := CollisionShape2D.new()
	node.shape = shape
	node.position = Vector2(0, -data.size.y * 0.5)
	add_child(node)
	_sweep_shape.size = data.size
	_sweep.shape = _sweep_shape
	_sweep.collide_with_areas = true
	_sweep.collide_with_bodies = false
	if data.max_health > 0:
		health = HealthComponent.new()
		add_child(health)
		health.setup(data.max_health, 0.0)
		health.damaged.connect(_on_damaged)
		health.died.connect(_on_destroyed)
		hurtbox = Hurtbox.new()
		add_child(hurtbox)
		hurtbox.setup(Combat.Team.ENEMY, health, data.size + Vector2(4, 4), Vector2(0, -data.size.y * 0.5))
		hurtbox.hit_material = &"metal" if data.look in [ThrowableData.Look.BARREL, ThrowableData.Look.PIPE] else &"wood"
	if pickup_hint.is_empty():
		pickup_hint = data.hint_for(Story.language)
	if not pickup_hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = pickup_hint
		_prompt.radius = PROMPT_RADIUS
		_prompt.offset = Vector2(0, -data.size.y - 10.0)
		_prompt.reach_check = _pickup_prompt_reachable
		_prompt.interaction_owner = self
		add_child(_prompt)
	add_to_group(GROUP)
	_emission = _Emission.new()
	_emission.name = "Emission"
	_emission.prop = self
	LightKit.mark_emissive(_emission)
	add_child(_emission)
	_body_id = FixtureArt.throwable_body(data.look)
	if _body_id != &"":
		_body_art = FixtureArt.attach(self, _body_id, Vector2(-data.size.x * 0.5, -data.size.y), data.size)


## 能收進身上的東西改寫這裡：收好回傳 true，就不舉起來。
func stow() -> bool:
	return false


func can_pick_up() -> bool:
	return state == State.REST and _fuse_left < 0.0 and is_on_floor()


## Offer exactly the object that the real interact handler would pick.
func _pickup_prompt_reachable() -> bool:
	if not can_pick_up():
		return false
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.carry == null:
		return false
	var offset := global_position - player.global_position
	if absf(offset.x) > PlayerCarry.PICK_RANGE_X + data.size.x * 0.5 or absf(offset.y) > PlayerCarry.PICK_RANGE_Y:
		return false
	return player.carry.available_pickup() == self


func world_center() -> Vector2:
	return center_at(global_transform)


## The collision rectangle is centered above the bottom-origin in local space.
func center_at(pose: Transform2D) -> Vector2:
	return pose * Vector2(0, -data.size.y * 0.5)


# ---------------------------------------------------------------------------
# 拿著與丟出（由 PlayerCarry 呼叫）
# ---------------------------------------------------------------------------

func pick_up(carrier: PlayerCarry = null) -> void:
	state = State.HELD
	touched = true
	velocity = Vector2.ZERO
	_set_targetable(false)
	if _prompt != null:
		_prompt.enabled = carrier != null
		_prompt.interaction_owner = carrier
		if carrier != null:
			_prompt.text = StoryLocale.optional_text(DROP_HINTS, Story.language, "{interact} 放下")
			_prompt.reach_check = carrier.drop_prompt_available


## 拿著時跟著玩家的手（世界座標，底邊中點）。
func hold_at(point: Vector2) -> void:
	global_position = point


## 放下：輕輕落在 point（玩家腳前），回到靜置。
func put_down(point: Vector2) -> void:
	# Reuse the full body and terrain rules instead of teleporting into nearby walls.
	move_and_collide(point - global_position)
	velocity = Vector2.ZERO
	_to_rest()


## 丟出：從 origin 以 launch_velocity 飛出，陣營決定打得到誰。
func launch(origin: Vector2, launch_velocity: Vector2, p_team: Combat.Team) -> void:
	global_position = origin
	velocity = launch_velocity
	team = p_team
	state = State.FLYING
	touched = true
	_flight_time = 0.0
	_spin = signf(launch_velocity.x) * (6.0 if data.look != ThrowableData.Look.BARREL else 3.0)
	_hit_ids.clear()
	_set_targetable(false)
	if _prompt != null:
		_prompt.enabled = false
		_prompt.interaction_owner = null
	Sfx.play(&"melee_swing_heavy" if data.throw_speed < 360.0 else &"melee_swing", -6.0)


# ---------------------------------------------------------------------------
# 物理
# ---------------------------------------------------------------------------

var _drawn_state := State.GONE


func _physics_process(delta: float) -> void:
	if state == State.GONE or state == State.HELD:
		return
	# 位置由節點帶著走；只有閃白、引信與狀態會改變畫的內容（NE-581）
	var changed := _flash > 0.0 or _fuse_left >= 0.0 or state != _drawn_state
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
	if _fuse_left >= 0.0:
		_tick_fuse(delta)
		if state == State.GONE:
			return
	if state == State.FLYING:
		_fly(delta)
	else:
		_rest(delta)
	if not changed and state == _drawn_state:
		return
	_drawn_state = state
	queue_redraw()
	if _emission != null:
		_emission.queue_redraw()


func _rest(delta: float) -> void:
	velocity.y = minf(velocity.y + data.gravity * delta, MAX_FALL_SPEED)
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, GROUND_FRICTION * delta)
	move_and_slide()


func _fly(delta: float) -> void:
	_flight_time += delta
	velocity.y = minf(velocity.y + data.gravity * delta, MAX_FALL_SPEED)
	rotation += _spin * delta
	var motion := velocity * delta
	# A hurtbox beyond the first wall is outside this frame's reachable path.
	# Reuse the body's actual terrain test so one-way platforms keep their rules.
	var reachable := _terrain_collision.get_travel() if test_move(global_transform, motion, _terrain_collision) else motion
	var target := _sweep_targets(reachable)
	if not target.is_empty():
		global_position += reachable * float(target["fraction"])
		_strike(target["hurtbox"])
		return
	var collision := move_and_collide(motion)
	if collision != null:
		_bounce(collision)
	elif _flight_time > MAX_FLIGHT_TIME:
		_to_rest()


## 沿這一步的路徑找第一個打得到的受擊框（掃掠，不會穿過）。回傳 {fraction, hurtbox} 或空字典。
func _sweep_targets(motion: Vector2) -> Dictionary:
	if data.damage <= 0 and not data.is_explosive():
		return {}   # 拿來引人、不是拿來砸人的東西，從敵人旁邊飛過去
	_sweep.collision_mask = Combat.bullet_mask_against(team)
	var pose := global_transform
	pose.origin = center_at(pose)
	_sweep.transform = pose
	var space := get_world_2d().direct_space_state
	_sweep.motion = Vector2.ZERO
	# cast_motion ignores initial overlaps, including contact caused by this step's spin.
	var first := {}
	for pass_index in 2:
		var fraction := 0.0
		if pass_index == 1:
			_sweep.motion = motion
			var fractions := space.cast_motion(_sweep)
			if fractions.size() < 2 or fractions[1] >= 1.0:
				return {}
			fraction = fractions[1]
			pose.origin += motion * fraction
			_sweep.transform = pose
			_sweep.motion = Vector2.ZERO
		for hit in space.intersect_shape(_sweep, 16):
			var box := hit["collider"] as Hurtbox
			if box == null or box.team == team or not box.can_receive():
				continue
			var id := box.health.get_instance_id() if box.health != null else box.get_instance_id()
			if _hit_ids.has(id) or (hurtbox != null and box.root() == hurtbox):
				continue
			var at := fraction
			if box.root().outline != null:
				at = _reaches_body(box.root().outline, pose, motion * (1.0 - fraction))
				if at < 0.0:
					continue  # 只碰到框，這一步的路上碰不到身體
				at = lerpf(fraction, 1.0, at)
			if pass_index == 0:
				_contact_ray.from = world_center()
				_contact_ray.to = box.center()
				if not space.intersect_ray(_contact_ray).is_empty():
					continue
			if first.is_empty() or at < float(first["fraction"]):
				first = {"fraction": at, "hurtbox": box}
		if not first.is_empty():
			return first
	return {}


## 這一步的路上走了幾成會碰到身體（中心與四個角各自往前走，飛得再快也不會從兩格之間穿過去）；碰不到是 -1。
func _reaches_body(outline: BodyOutline, pose: Transform2D, motion: Vector2) -> float:
	if outline.contact(pose * _sweep_corners()).is_finite():
		return 0.0
	var nearest := -1.0
	var points := pose * _sweep_corners()
	points.append(pose.origin)
	for point in points:
		var at := outline.enter(point, motion)
		if at >= 0.0 and (nearest < 0.0 or at < nearest):
			nearest = at
	return nearest


## 掃掠用的方塊的四個角（中心在原點）。
func _sweep_corners() -> PackedVector2Array:
	var half := _sweep_shape.size * 0.5
	return PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])


## 打中敵人（或丟回來時打中玩家）：傷害、擊退、衝擊；之後彈開往下掉。油桶直接爆炸。
func _strike(box: Hurtbox) -> void:
	var root := box.root()
	_hit_ids[root.health.get_instance_id() if root.health != null else root.get_instance_id()] = true
	if data.is_explosive():
		_explode()
		return
	var direction := velocity.normalized()
	var info := DamageInfo.create(data.damage, team, data.source_id, Vector2(signf(direction.x) * data.knockback, -data.knockback * 0.35))
	info.impact = data.impact
	info.origin = world_center()
	var part := root.resolve_along(world_center(), velocity)
	var result := part.receive(info)
	var material := part.material_id()
	HitFeedback.play(material, world_center(), -direction, data.color, {"weak": info.weak_hit, "ricochet": result == Hurtbox.Result.BLOCKED})
	if result == Hurtbox.Result.DAMAGED and team == Combat.Team.PLAYER:
		EventBus.hit_confirmed.emit(world_center(), part.health.is_dead)
		EventBus.hit_marker.emit(&"kill" if part.health.is_dead else (&"weak" if info.weak_hit else &"hit"))
	Feel.shake_strength(2.0 + data.impact * 0.3, 0.12)
	if data.breaks_on_impact:
		_break()
		return
	velocity = Vector2(-velocity.x * 0.25, -60.0)
	_spin *= -0.5


func _bounce(collision: KinematicCollision2D) -> void:
	var normal := collision.get_normal()
	var speed := velocity.length()
	if data.is_explosive():
		_explode()
		return
	if data.breaks_on_impact and speed > BREAK_SPEED:
		_break()
		return
	HitFeedback.play(&"concrete", world_center(), normal, data.color.darkened(0.2))
	Sfx.play(&"mat_metal" if data.look in [ThrowableData.Look.BARREL, ThrowableData.Look.PIPE] else &"mat_wood", -10.0)
	velocity = velocity.bounce(normal) * data.bounce
	if normal.y < -0.6 and velocity.length() < SETTLE_SPEED:
		_to_rest()


func _to_rest() -> void:
	state = State.REST
	rotation = 0.0  # 平躺落地（判定框左右對稱，轉正不會穿地；鐵管不會斜插在地上）
	team = Combat.Team.PLAYER
	velocity.y = maxf(velocity.y, 0.0)
	_spin = 0.0
	_set_targetable(true)
	if _prompt != null:
		_prompt.text = pickup_hint
		_prompt.reach_check = _pickup_prompt_reachable
		_prompt.interaction_owner = self
		_prompt.enabled = true


func _set_targetable(on: bool) -> void:
	if hurtbox != null:
		hurtbox.enabled = on


# ---------------------------------------------------------------------------
# 受損、碎掉、爆炸
# ---------------------------------------------------------------------------

func _on_damaged(_info: DamageInfo) -> void:
	_flash = 0.12
	FixtureArt.damage(_body_art, _body_id, health.ratio(), data.size)
	Fx.impact(world_center(), Vector2.UP, data.color.lightened(0.3), 4)
	queue_redraw()
	if _emission != null:
		_emission.queue_redraw()


## 被打壞：會爆炸的先點燃引信（預兆），其他直接碎掉。
func _on_destroyed(_info: DamageInfo) -> void:
	if state == State.GONE:
		return
	if data.is_explosive():
		if _fuse_left < 0.0:
			_fuse_left = data.fuse
			Sfx.play(&"ignite", -4.0)
	else:
		_break.call_deferred()


func _tick_fuse(delta: float) -> void:
	_fuse_left -= delta
	_show_fuse()
	if int(_fuse_left * 20.0) % 2 == 0:
		Fx.sparks(global_position + Vector2(0, -data.size.y), Palette.WARNING, 1, 80.0, 0.2, Vector2.UP, 0.8, 0.0)
	if _fuse_left <= 0.0:
		_explode()


## 引信燒著：桶口越噴越急的火，加上震到爆炸範圍那麼寬的塵土，看得到會炸到哪。
func _show_fuse() -> void:
	if _fuse_left < 0.0:
		return
	if _fuse_fx == null:
		_fuse_fx = TelegraphFx.attach(self)
	var t := 1.0 - clampf(_fuse_left / maxf(0.01, data.fuse), 0.0, 1.0)
	var top := to_global(Vector2(0.0, -data.size.y))
	if _fuse_fire == null:
		_fuse_fire = FireFx.attach(self)
	_fuse_fire.flare(top, top + Vector2.UP * lerpf(8.0, 20.0, t), 0.5 + 0.5 * t, 4.0)
	var reach := Vector2(data.explosion_radius, 0.0)
	_fuse_fx.ground(global_position - reach, global_position + reach, 0.4 + 0.6 * t)


func is_fuse_lit() -> bool:
	return _fuse_left >= 0.0


## 還在手上就被打碎：碎片從那個高度噴出來，殘骸落在 floor_y 的地上。
func smash(floor_y: float) -> void:
	Fx.burst(world_center(), data.color, 10, 160.0, 0.4)
	global_position.y = floor_y
	_break()


func _break() -> void:
	if state == State.GONE:
		return
	Fx.burst(world_center(), data.color, 10, 160.0, 0.4)
	Fx.dust(global_position, 4, 50.0)
	Sfx.play(&"crate_break", -6.0)
	FixtureArt.rubble(self, _body_id, data.size)
	_finish()


## 爆炸：同時傷害敵人與玩家（油桶不認人），也會引爆旁邊的油桶（打壞它們，各自燒引信）。
func _explode() -> void:
	if state == State.GONE:
		return
	var center := world_center()
	FixtureArt.rubble(self, _body_id, data.size)
	Fx.explosion(center, data.explosion_radius, data.explosion_damage, Combat.Team.PLAYER, data.source_id, Palette.WARNING)
	Fx.explosion(center, data.explosion_radius, data.explosion_damage, Combat.Team.ENEMY, data.source_id, Palette.WARNING)
	Fx.spill_fire(center, data.explosion_radius)
	_finish()


func _finish() -> void:
	state = State.GONE
	_fuse_left = -1.0
	_set_targetable(false)
	set_physics_process(false)
	visible = false
	collision_mask = 0
	finished.emit(self)
	queue_free()


# ---------------------------------------------------------------------------
# 外觀（程式繪製；暗處也看得出「可以撿」與「會爆」）
# ---------------------------------------------------------------------------

func _draw() -> void:
	if data == null:
		return
	var rect := Rect2(Vector2(-data.size.x * 0.5, -data.size.y), data.size)
	match data.look:
		ThrowableData.Look.CRATE:
			if _body_art == null:
				draw_rect(rect, data.color.darkened(0.35))
				draw_rect(rect.grow(-2.0), data.color)
				draw_line(rect.position + Vector2(2, 2), rect.end - Vector2(2, 2), data.color.darkened(0.5), 1.5)
		ThrowableData.Look.BARREL:
			if _body_art == null:
				var body := data.color
				draw_rect(rect, body.darkened(0.3))
				draw_rect(Rect2(rect.position + Vector2(1, 0), Vector2(rect.size.x * 0.35, rect.size.y)), body)
				for fraction in [0.22, 0.78]:
					var y: float = rect.position.y + rect.size.y * fraction
					draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), body.darkened(0.55), 1.5)
				var c := rect.get_center()
				var s := minf(rect.size.x, rect.size.y) * 0.24
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, s * 0.8), c + Vector2(-s, s * 0.8)]), Palette.WARNING.darkened(0.1))
		ThrowableData.Look.PIPE:
			if _body_art == null:
				_draw_pipe(rect)
		ThrowableData.Look.CHUNK:
			if _body_art == null:
				draw_colored_polygon(PackedVector2Array([rect.position + Vector2(1, 2), Vector2(rect.end.x - 2, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]), data.color)



## 一截拆下來的水管（BG-144）：圓管上亮下暗、左端一圈法蘭、右端看得到管口，中間兩塊鏽。
func _draw_pipe(rect: Rect2) -> void:
	var ink := data.color.darkened(0.82)
	var rust := Color(0.36, 0.2, 0.12)
	var tube := rect.grow_individual(-1.0, -0.6, -1.0, -0.4)
	draw_rect(tube, ink)
	for band: Array in [[0.12, 0.2, data.color.darkened(0.15)], [0.32, 0.3, data.color.darkened(0.42)], [0.62, 0.24, data.color.darkened(0.64)]]:
		draw_rect(Rect2(tube.position.x, tube.position.y + tube.size.y * float(band[0]), tube.size.x, tube.size.y * float(band[1])), band[2])
	for patch: Vector2 in [Vector2(0.3, 0.12), Vector2(0.62, 0.2)]:
		draw_rect(Rect2(tube.position.x + tube.size.x * patch.x, tube.position.y + tube.size.y * 0.3, tube.size.x * patch.y, tube.size.y * 0.5), rust)
	draw_rect(Rect2(rect.position.x, rect.position.y, 2.4, rect.size.y), ink)
	draw_rect(Rect2(rect.position.x + 0.5, rect.position.y + 0.5, 1.4, rect.size.y - 1.0), data.color.darkened(0.3))
	draw_set_transform(Vector2(tube.end.x, tube.get_center().y), 0.0, Vector2(0.45, 1.0))
	draw_circle(Vector2.ZERO, tube.size.y * 0.5, data.color.darkened(0.3))
	draw_circle(Vector2.ZERO, tube.size.y * 0.5 - 0.7, ink)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Two smooth pulses per second; reduced flashes retains a steady warning.
func fuse_light_energy() -> float:
	if _fuse_left < 0.0:
		return 1.4
	if Settings.get_reduce_flashes():
		return 2.0
	return 2.0 + 0.6 * sin((data.fuse - _fuse_left) * TAU * 2.0)


## Status light and warnings retain their own unshaded canvas, never the metal/wood body.
class _Emission:
	extends Node2D
	var prop: Throwable

	func _draw() -> void:
		if prop.data == null:
			return
		var rect := Rect2(Vector2(-prop.data.size.x * 0.5, -prop.data.size.y), prop.data.size)
		if prop.data.look == ThrowableData.Look.BARREL:
			draw_rect(Rect2(Vector2(-1.5, rect.position.y - 2.0), Vector2(3, 2)), LightKit.glow(Palette.DANGER, prop.fuse_light_energy()))
		# 可撿的提示：上緣一條細亮線（與可破壞物的語言一致）。
		if prop.state == State.REST and prop.data.look not in [ThrowableData.Look.PIPE, ThrowableData.Look.CHUNK, ThrowableData.Look.OWN]:   # 圓管和水泥塊的上緣不是平的，不壓一條直線
			draw_line(rect.position, Vector2(rect.end.x, rect.position.y), Color(Palette.TERRAIN_TOP, 0.8), 1.0)
		if prop._flash > 0.0:
			draw_rect(rect, Color(1, 1, 1, 0.5))
