class_name HabitLevelsSuite
extends EnemySuiteBase
## 換了打法的敵人在正式關卡裡（NE-649）：站在他們真正的位置上把東西打壞，主角在兩邊來回，
## 不會卡進牆裡、不會掉出地圖、打得死，要清場的區域會算清；受的傷也不比打壞之前多。

const LEVELS := {
	"ch1_street": ["drone"],
	"ch1_vault": ["drone"],
	"ch1_warehouse": ["drone"],
	"ch2_loading": ["ch2_escort"],
	"ch2_market_gate": ["ch2_escort"],
	"ch4_factory_approach": ["shield_rusher"],
}
## 打哪裡、一下多重、最多幾下。
const BREAKS := {"drone": [&"wing_near", 3, 1], "ch2_escort": [&"hand_front", 3, 1], "shield_rusher": [&"", 1, 14]}
const REACH := 90.0
const WATCH := 420
const PER_LEVEL := 2


func run() -> void:
	for id: String in LEVELS:
		await _test_level(id, LEVELS[id])
	for id in ["ch2_escort", "shield_rusher"]:
		await _test_rough_ground(id)
	for id: String in BREAKS:
		await _test_room_opens(id)
	await _test_plain_way()
	await _test_hurts_no_more()


func _break(enemy: Enemy) -> void:
	var how: Array = BREAKS[String(enemy.data.id)]
	for i in int(how[2]):
		if enemy.reaction != null or enemy.is_dying():
			return
		var info := hit(int(how[1]), false, enemy.global_position + Vector2(60.0 * enemy.facing, -20.0))
		info.bone = how[0]
		enemy.hurtbox.receive(info)
		await physics_frames(2)


## 那一邊站得住人的地面；沒有就 INF。
func _ground(from: Vector2) -> Vector2:
	var ray := PhysicsRayQueryParameters2D.create(from + Vector2(0.0, -30.0), from + Vector2(0.0, 200.0), Layers.SOLID)
	var found := level.get_world_2d().direct_space_state.intersect_ray(ray)
	return found["position"] if not found.is_empty() and (found["position"] as Vector2).y > from.y - 28.0 else Vector2.INF


func _in_wall(at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at
	query.collision_mask = Layers.WORLD
	return not level.get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


func _test_level(id: String, kinds: Array) -> void:
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""  # 開場劇情在播的時候沒有人會動
	level = await start_level(data)
	level.player.health.setup(9999, 0.0)
	await physics_frames(10)
	var found: Array[Enemy] = []
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and String((node as Enemy).data.id) in kinds:
			found.append(node)
	check(not found.is_empty(), "%s has somebody who changes his way of fighting" % id)
	for enemy in found.slice(0, PER_LEVEL):
		await _fight(id, enemy)
	await end_level(level)


func _fight(id: String, enemy: Enemy) -> void:
	var what := "%s %s at %s" % [id, enemy.data.id, Vector2i(enemy.global_position / 16.0)]
	var home := enemy.global_position
	var zones := runner.get_tree().get_nodes_in_group(WorldState.GROUP).filter(func(node: Node) -> bool: return node is EncounterZone and (node as EncounterZone)._zone_world_rect().has_point(home))
	for zone: EncounterZone in zones:
		zone.begin()
	enemy.health.setup(60, 0.0)
	await _break(enemy)
	check(enemy.reaction != null or enemy.habit() != 0, "%s: something breaks" % what)
	var stuck := 0
	var span := Vector2(INF, -INF)
	var lowest := -INF
	for i in WATCH:
		if not is_instance_valid(enemy) or enemy.is_dying():
			break
		if i % 140 == 0:
			for side: float in ([1.0, -1.0] if i % 280 == 0 else [-1.0, 1.0]):
				var at := _ground(enemy.global_position + Vector2(REACH * side, 0.0))
				if at.is_finite() and not _in_wall(at + Vector2(0.0, -20.0)):
					level.player.global_position = at
					level.player.velocity = Vector2.ZERO
					break
		await physics_frames(1)
		if not is_instance_valid(enemy):
			break
		stuck += 1 if _in_wall(enemy._center()) else 0
		span = Vector2(minf(span.x, enemy.global_position.x), maxf(span.y, enemy.global_position.x))
		lowest = maxf(lowest, enemy.global_position.y)
	var alive := is_instance_valid(enemy) and not enemy.is_dying()
	print("HABIT %s home=%s x=%.0f..%.0f lowest=%.0f stuck=%d alive=%s zones=%d" % [what, home, span.x, span.y, lowest, stuck, alive, zones.size()])
	check(stuck < 6, "%s: never stuck inside a wall (%d steps)" % [what, stuck])
	check(not runner.get_tree().paused and not Story.is_cinematic_active(), "%s: nothing is holding the level still" % what)
	check(lowest < home.y + 400.0, "%s: stays on the map (%.0f, from %.0f)" % [what, lowest, home.y])
	if String(enemy.data.id if is_instance_valid(enemy) else &"") != "drone":
		check(not alive or span.y - span.x > 20.0, "%s: he still gets about (%.0f px)" % [what, span.y - span.x])
	if alive:
		enemy.hurtbox.receive(lethal())
		await physics_frames(3)
		check(not is_instance_valid(enemy) or enemy.is_dying(), "%s: he can be finished" % what)
	for zone: EncounterZone in zones:
		for other in zone._members:
			var member := (other as WeakRef).get_ref() as Enemy
			if is_instance_valid(member) and not member.is_dying():
				member.hurtbox.receive(lethal())
		await physics_frames(60)
		check(zone.living_members() == 0 and zone.state != &"active" or not zone.data.reinforcements.is_empty(), "%s: the area counts as cleared (%s, %d left)" % [what, zone.state, zone.living_members()])


func _block(at: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = size
	body.add_child(shape)
	body.position = at + Vector2(size.x * 0.5, size.y * 0.5)
	level._entities.add_child(body)


## 牆邊、平台邊緣、台階：主角貼著牆、懸在台子外面或站在台階上，他追到那裡為止；回到他面前，他照樣打得到她。
func _test_rough_ground(id: String) -> void:
	const TALL := 64.0
	for place: String in ["wall", "ledge", "step"]:
		await open_level(4.0)
		var top := FLOOR_Y
		var here := 24.0  # 他站的欄；牆在 30、台子的邊在 28、台階在 28
		if place == "ledge":
			top -= TALL
			_block(Vector2(17.0 * 16.0, top), Vector2(11.0 * 16.0, TALL))
		elif place == "step":
			_block(Vector2(28.0 * 16.0, FLOOR_Y - 16.0), Vector2(16.0 * 2.0, 16.0))
		await physics_frames(2)
		var enemy := spawn("res://data/enemies/%s.tres" % id, here, top)
		enemy.facing = 1
		enemy.health.setup(500, 0.0)
		level.player.health.setup(9999, level.player.tuning.hurt_invulnerability)
		place_player(27.0, top)
		await physics_frames(10)
		await _break(enemy)
		var edge := 480.0 if place == "wall" else 448.0
		var touched := 0
		var stuck := 0
		var lowest := -INF
		for i in 480:
			place_player(29.0, top if place != "step" else FLOOR_Y - 16.0)
			await physics_frames(1)
			var cart: Variant = enemy.get(&"cart")
			var front := maxf(enemy.global_position.x, (cart as HandCart).global_position.x if is_instance_valid(cart) else 0.0)
			touched += 1 if edge - front < 40.0 else 0
			stuck += 1 if _in_wall(enemy._center()) else 0
			lowest = maxf(lowest, enemy.global_position.y)
		var before := level.player.health.current
		var trace := PackedStringArray()
		for i in 600:
			place_player(21.0, top)
			await physics_frames(1)
			if i % 40 == 0:
				var at: Variant = enemy.get(&"cart")
				trace.append("%s/%s x%.0f f%d cart %s" % [enemy.fsm.current, enemy.reaction._phase if enemy.reaction != null else &"-", enemy.global_position.x, enemy.facing, "%.0f s%d" % [(at as HandCart).global_position.x, (at as HandCart).side] if is_instance_valid(at) else "-"])
		var hurt := before - level.player.health.current
		print("HABIT_GROUND %s %s touched=%d stuck=%d lowest=%.0f top=%.0f hurt=%d at=%.0f" % [id, place, touched, stuck, lowest, top, hurt, enemy.global_position.x])
		check(touched > 0, "%s, %s: he goes right up to it" % [id, place])
		check(stuck == 0 and lowest < top + 3.0, "%s, %s: he does not end up inside it or over the edge (%d, %.0f)" % [id, place, stuck, lowest - top])
		if hurt == 0:
			print("HABIT_TRACE ", " | ".join(trace))
		check(hurt > 0, "%s, %s: he comes back for her and still reaches her" % [id, place])
		await end_level(level)


## 要清場的地方：換了打法之後才倒下，閘門照開，擊殺和賞金都只算一次。
func _test_room_opens(id: String) -> void:
	await open_level(20.0)
	var data := MechanismData.new()
	data.id = &"habit_room"
	data.kind = MechanismData.Kind.ENCOUNTER
	data.channel = &"habit_room"
	data.size_tiles = Vector2i(20, 8)
	data.max_lock_seconds = 90.0
	data.lock_combat_area = true
	var enemy := spawn("res://data/enemies/%s.tres" % id, 24.0, FLOOR_Y - (70.0 if id == "drone" else 0.0))
	var bounty := enemy.data.credit_value
	var zone := EncounterZone.new()
	zone.configure(data, Vector2i(20, 20), 16)
	zone.position = Vector2(20.0 * 16.0, FLOOR_Y)
	zone.spawner = level._spawn_reinforcement
	level._entities.add_child(zone)
	var gate_data := MechanismData.new()
	gate_data.id = &"habit_gate"
	gate_data.kind = MechanismData.Kind.GATE
	gate_data.channel = data.channel
	gate_data.size_tiles = Vector2i(1, 8)
	gate_data.arena_gate = true
	gate_data.lock_combat_area = true
	var gate := Gate.new()
	gate.configure(gate_data, Vector2i(9, 20), 16)
	gate.position = Vector2(9.0 * 16.0, FLOOR_Y)
	level._entities.add_child(gate)
	await physics_frames(20)
	check(not gate.is_open, "%s: the room is shut while he stands" % id)
	var wallet := Progression.credits
	var kills: Array[StringName] = []
	var note := func(kind: StringName, _finisher: bool) -> void: kills.append(kind)
	EventBus.enemy_killed.connect(note)
	await _break(enemy)
	await physics_frames(150)
	if is_instance_valid(enemy) and not enemy.is_dying():
		check(not gate.is_open, "%s: breaking something does not open the room" % id)
		enemy.hurtbox.receive(lethal())
	for i in 300:
		if gate.is_open:
			break
		await physics_frames(1)
	await physics_frames(30)
	EventBus.enemy_killed.disconnect(note)
	check(gate.is_open, "%s: the room opens once he is down" % id)
	check(kills == [StringName(id)], "%s: he counts as one kill (%s)" % [id, kills])
	var paid := Progression.credits - wallet
	for pile: CreditPickup in level.find_children("*", "CreditPickup", true, false):
		paid += 0 if pile.collected else pile.value
	check(paid == bounty, "%s: his bounty is paid once (%d of %d)" % [id, paid, bounty])
	await end_level(level)


## 不去打那個地方也行：從背後打身體，用掉的還是原本那麼多生命。
func _test_plain_way() -> void:
	await open_level(4.0)
	for id: String in BREAKS:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 24.0, FLOOR_Y - (70.0 if id == "drone" else 0.0))
		enemy.set_physics_process(false)
		await physics_frames(2)
		var life := enemy.data.max_health
		var spent := 0
		while not enemy.is_dying() and spent < life * 2:
			var info := hit(1, false, enemy.global_position + Vector2(-60.0 * enemy.facing, -20.0))
			info.bone = &"chest"
			enemy.hurtbox.receive(info)
			spent += 1
		check(spent == life and enemy.habit() == 0, "%s: hitting the body alone takes his usual life (%d of %d)" % [id, spent, life])
	await end_level(level)


## 主角站著不動十五秒：打壞之後受的傷不比打壞之前多。
func _test_hurts_no_more() -> void:
	await open_level(20.0)
	for id: String in BREAKS:
		var hurt: Array[int] = []
		for broken: bool in [false, true]:
			var enemy := spawn("res://data/enemies/%s.tres" % id, 40.0, FLOOR_Y - (90.0 if id == "drone" else 0.0))
			enemy.facing = -1
			enemy.health.setup(500, 0.0)
			place_player(34.0)
			level.player.health.setup(9999, level.player.tuning.hurt_invulnerability)
			await physics_frames(10)
			if broken:
				await _break(enemy)
			var hits := 0
			var log := PackedStringArray()
			var note := func(info: DamageInfo) -> void: log.append("%s:%d" % [info.source_id, info.amount])
			level.player.health.damaged.connect(note)
			var last := level.player.health.current
			for i in 900:
				await physics_frames(1)
				hits += maxi(0, last - level.player.health.current)
				last = level.player.health.current
				place_player(34.0)
			hurt.append(hits)
			level.player.health.damaged.disconnect(note)
			print("HABIT_HURT %s broken=%s %s" % [id, broken, " ".join(log)])
			if is_instance_valid(enemy):
				if is_instance_valid(enemy.get(&"cart")):
					(enemy.get(&"cart") as Node).queue_free()
				enemy.queue_free()
			for cart in level.find_children("*", "HandCart", true, false):
				cart.queue_free()
			ProjectilePool.clear_in_radius(level.player.global_position, 5000.0, Combat.Team.ENEMY)
			await physics_frames(3)
		print("HABIT_HURT %s before=%d after=%d" % [id, hurt[0], hurt[1]])
		check(hurt[0] > 0, "%s does hurt her before anything is broken" % id)
		check(hurt[1] <= hurt[0] + 1, "%s hurts her no more once broken (%d, was %d)" % [id, hurt[1], hurt[0]])
	await end_level(level)
