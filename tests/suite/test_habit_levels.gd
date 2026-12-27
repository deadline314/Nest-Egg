class_name HabitLevelsSuite
extends EnemySuiteBase
## 換了打法的敵人在正式關卡裡（NE-649）：站在他們真正的位置上把東西打壞，主角在兩邊來回，
## 不會卡進牆裡、不會掉出地圖、打得死，要清場的區域會算清；受的傷也不比打壞之前多。

const LEVELS := {
	"ch1_street": ["drone", "collector_brute"],
	"ch1_vault": ["drone"],
	"ch1_warehouse": ["drone", "collector_brute"],
	"ch2_loading": ["ch2_escort"],
	"ch2_market_gate": ["ch2_escort"],
	"ch3_pump": ["pump_inspector", "insulation_inspector"],
	"ch3_mezzanine": ["pump_inspector", "insulation_inspector"],
	"ch4_factory_approach": ["shield_rusher"],
}
## 打哪裡、一下多重、最多幾下、從背後打。
const BREAKS := {"drone": [&"wing_near", 3, 1], "ch2_escort": [&"hand_front", 3, 1], "shield_rusher": [&"", 1, 14],
	"pump_inspector": [&"body", 3, 1, true], "insulation_inspector": [&"probe", 3, 1], "collector_brute": [&"hip", 3, 1]}
## 在空中的敵人離地多高。
const UP := {"drone": 70.0, "insulation_inspector": 70.0}
## 原本的動作就會越過平台邊緣（被漏氣推著走、撲過去），不檢查邊緣。
const FALLS_OFF := ["pump_inspector", "collector_brute"]
const REACH := 90.0
const WATCH := 420
const PER_LEVEL := 2  ## 每種最多試幾隻


func run() -> void:
	for id: String in LEVELS:
		await _test_level(id, LEVELS[id])
	for id in ["ch2_escort", "shield_rusher", "pump_inspector", "collector_brute"]:
		await _test_rough_ground(id)
	for id: String in BREAKS:
		await _test_room_opens(id)
	await _test_water_and_power()
	await _test_leaking_pouch()
	await _test_plain_way()
	await _test_hurts_no_more()


func _break(enemy: Enemy) -> void:
	var how: Array = BREAKS[String(enemy.data.id)]
	for i in int(how[2]):
		if enemy.reaction != null or enemy.is_dying():
			return
		var info := hit(int(how[1]), false, enemy.global_position + Vector2(60.0 * enemy.facing * (-1.0 if how.size() > 3 else 1.0), -20.0))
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


## 打完一台會把同一場戰鬥的人都清掉；輪到的那一台已經倒下，就重開這一關再打它，名單上的每一台都真的打過。
func _test_level(id: String, kinds: Array) -> void:
	var standing := await _open_level(id, kinds)
	for kind: String in kinds:
		var fought := 0
		var count := mini((standing[kind] as Array).size(), PER_LEVEL)
		for n in count:
			if not is_instance_valid(standing[kind][n]) or (standing[kind][n] as Enemy).is_dying():
				await end_level(level)
				standing = await _open_level(id, kinds)
			await _fight(id, standing[kind][n])
			fought += 1
		print("HABIT COUNT %s %s %d" % [id, kind, fought])
		check(fought > 0, "%s: at least one %s was really fought" % [id, kind])
	await end_level(level)


## 開一關，回傳每一種敵人在這一關的名單（每次開都同一個順序）。
func _open_level(id: String, kinds: Array) -> Dictionary:
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""  # 開場劇情在播的時候沒有人會動
	level = await start_level(data)
	level.player.health.setup(9999, 0.0)
	await physics_frames(10)
	var standing := {}
	for kind: String in kinds:
		standing[kind] = runner.get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool: return node is Enemy and String((node as Enemy).data.id) == kind)
	return standing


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
	if is_instance_valid(enemy) and not String(enemy.data.id) in ["drone", "collector_brute"]:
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


## 往右上的坡道：從 left 走到 left + size.x 升高 size.y，上面再接一段平台。
func _ramp(left: Vector2, size: Vector2, flat: float) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	shape.shape = ConvexPolygonShape2D.new()
	(shape.shape as ConvexPolygonShape2D).points = PackedVector2Array([Vector2.ZERO, Vector2(size.x, -size.y), Vector2(size.x + flat, -size.y), Vector2(size.x + flat, 0.0)])
	body.add_child(shape)
	body.position = left
	level._entities.add_child(body)


## 牆邊、平台邊緣、台階、斜坡：主角貼著牆、懸在台子外面或站在台階上，他追到那裡為止；回到他面前，他照樣打得到她。
func _test_rough_ground(id: String) -> void:
	const TALL := 64.0
	for place: String in (["wall", "step", "slope"] if id in FALLS_OFF else ["wall", "ledge", "step", "slope"]):
		await open_level(4.0)
		var top := FLOOR_Y
		var here := 24.0  # 他站的欄；牆在 30、台子的邊在 28、台階在 28
		if place == "ledge":
			top -= TALL
			_block(Vector2(17.0 * 16.0, top), Vector2(11.0 * 16.0, TALL))
		elif place == "step":
			_block(Vector2(28.0 * 16.0, FLOOR_Y - 16.0), Vector2(16.0 * 2.0, 16.0))
		elif place == "slope":
			_ramp(Vector2(24.0 * 16.0, FLOOR_Y), Vector2(48.0, 24.0), 48.0)
		await physics_frames(2)
		var enemy := spawn("res://data/enemies/%s.tres" % id, here - (3.0 if place == "slope" else 0.0), top)
		enemy.facing = 1
		enemy.health.setup(500, 0.0)
		level.player.health.setup(9999, level.player.tuning.hurt_invulnerability)
		place_player(27.0, top - (24.0 if place == "slope" else 0.0))
		await physics_frames(10)
		await _break(enemy)
		var edge := 480.0 if place == "wall" else 448.0
		var up: float = {"step": 16.0, "slope": 24.0}.get(place, 0.0)
		var highest := INF
		var touched := 0
		var stuck := 0
		var lowest := -INF
		for i in 480:
			place_player(29.0, top - up)
			await physics_frames(1)
			var cart: Variant = enemy.get(&"cart")
			var front := maxf(enemy.global_position.x, (cart as HandCart).global_position.x if is_instance_valid(cart) else 0.0)
			touched += 1 if edge - front < 40.0 else 0
			stuck += 1 if _in_wall(enemy._center()) else 0
			lowest = maxf(lowest, enemy.global_position.y)
			highest = minf(highest, enemy.global_position.y)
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
		if place == "slope":
			check(highest < top - up + 4.0, "%s, slope: he goes all the way up it (%.0f)" % [id, top - highest])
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
	var enemy := spawn("res://data/enemies/%s.tres" % id, 24.0, FLOOR_Y - float(UP.get(id, 0.0)))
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


## 漏水的抽水機和拖著探頭的巡檢器：水自己不傷人，探頭掃到才通電，站在裡面的敵人和主角都會被電；跳起來就沒事。
func _test_water_and_power() -> void:
	await open_level(20.0)
	level.player.health.setup(9999, 0.0)
	var pump := spawn("res://data/enemies/pump_inspector.tres", 28.0) as PumpInspector
	pump.health.setup(500, 0.0)
	await physics_frames(5)
	await _break(pump)
	for i in 400:
		place_player(pump.global_position.x / 16.0 - 4.5)
		await physics_frames(1)
		if pump.fsm.is_in(&"spray"):
			break
	check(pump.fsm.is_in(&"spray"), "with the valve gone the pump sprays instead of ramming")
	var before := level.player.global_position.x
	await physics_frames(30)
	check(absf(level.player.global_position.x - before) > 8.0, "the water pushes her back (%.0f px)" % absf(level.player.global_position.x - before))
	await physics_frames(60)
	var pools := level.find_children("*", "SpilledWater", true, false)
	check(not pools.is_empty() and pools.size() <= PumpInspector.SPILLS + 1, "it leaves water on the floor (%d)" % pools.size())
	pump.queue_free()
	for pool in pools:
		pool.queue_free()
	await physics_frames(3)
	var inspector := spawn("res://data/enemies/insulation_inspector.tres", 20.0, FLOOR_Y - 70.0) as InsulationInspector
	inspector.health.setup(500, 0.0)
	var water := SpilledWater.spill(level._entities, Vector2(20.0 * 16.0, FLOOR_Y), 60.0, 60.0, 1, 3)
	var mate := spawn("res://data/enemies/grunt.tres", 20.5)
	mate.health.setup(200, 0.0)
	mate.set_physics_process(false)
	place_player(14.0)
	await physics_frames(60)
	check(mate.health.current == 200 and not water.is_live(), "water alone hurts nobody")
	await _break(inspector)
	var drags := 0
	var warned := 0
	var live := 0
	for i in 700:
		place_player(14.0)
		await physics_frames(1)
		drags += 1 if inspector.fsm.is_in(&"drag") else 0
		warned += 1 if water.state == LiveWater.State.WARNING else 0
		live += 1 if water.is_live() else 0
	print("HABIT_WATER drags=%d warned=%d live=%d mate=%d floor_gap=%.1f" % [drags, warned, live, 200 - mate.health.current, inspector.probe_height_above_floor()])
	check(drags > 60, "with the probe gone it drags it along the floor (%d steps)" % drags)
	check(warned >= 10 and live > 0, "the water shivers first, then carries the current (%d, %d)" % [warned, live])
	check(200 - mate.health.current >= 3, "whoever stands in it is shocked, friends too (%d)" % (200 - mate.health.current))
	check(inspector.probe_height_above_floor() < 8.0 and inspector.probe_height_above_floor() > 0.0, "the probe lies on the floor (%.1f)" % inspector.probe_height_above_floor())
	mate.queue_free()
	level.player.health.setup(9999, 0.0)
	for i in 500:  # 一直跳在探頭上面
		place_player(20.0, FLOOR_Y - 26.0)
		await physics_frames(1)
	check(level.player.health.current == 9999, "above the probe and the water nothing reaches her (%d)" % (9999 - level.player.health.current))
	await end_level(level)


## 腰包破了的打手：每一刀掉一疊，自己彎腰撿回來；身上和地上的錢加起來一直是原本的賞金。
func _test_leaking_pouch() -> void:
	await open_level(20.0)
	level.player.health.setup(9999, 0.0)
	var brute := spawn("res://data/enemies/collector_brute.tres", 26.0)
	brute.health.setup(500, 0.0)
	await physics_frames(5)
	await _break(brute)
	var wallet := Progression.credits
	var dropped := 0
	var grabs := 0
	var turned := 0
	var wrong := 0
	var most := 0
	var was := &""
	for i in 1500:
		place_player(20.0)
		await physics_frames(1)
		var lying := 0
		for pile: CreditPickup in level.find_children("*", "CreditPickup", true, false):
			lying += 0 if pile.collected or pile.is_queued_for_deletion() else pile.value
		dropped += 1 if lying > most and most > 0 else 0
		most = lying
		wrong += 1 if lying + Progression.credits - wallet + brute.credits_moved != 0 else 0
		var now: StringName = brute.reaction._phase if brute.reaction != null else &""
		if now == &"grab" and was != &"grab":
			grabs += 1
			turned += 1 if brute.facing > 0 else 0
		was = now
	print("HABIT_POUCH dropped=%d grabs=%d turned=%d wrong=%d" % [dropped, grabs, turned, wrong])
	check(brute.habit() == 1 and dropped > 0, "every cut shakes more money loose (%d times)" % dropped)
	check(grabs >= 2, "and he bends down for it (%d times)" % grabs)
	check(turned > 0, "with his back to her when it lies behind him (%d of %d)" % [turned, grabs])
	check(wrong < 5, "what he carries and what lies there is always his bounty (%d steps off)" % wrong)
	var again := spawn("res://data/enemies/collector_brute.tres", 40.0)
	await physics_frames(3)
	var whole := again.rig.contact_part(&"cash_pouch").texture
	again.restore_habit(1)
	check(again.rig.contact_part(&"cash_pouch").texture != whole and again.habit() == 1, "coming back later his pouch is still torn")
	await end_level(level)


## 不去打那個地方也行：從背後打身體，用掉的還是原本那麼多生命。
func _test_plain_way() -> void:
	await open_level(4.0)
	for id: String in BREAKS:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 24.0, FLOOR_Y - float(UP.get(id, 0.0)))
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
			var enemy := spawn("res://data/enemies/%s.tres" % id, 37.0 if id == "insulation_inspector" else 40.0, FLOOR_Y - (90.0 if id == "drone" else float(UP.get(id, 0.0))))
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
