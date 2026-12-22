extends RefCounted
## NE-578：依主角缺少的東西掉補給、頭目散出較多堆錢、掉落物落在撿得到的地方、寫錯的資料退回預設值。

static func run(s: EnemySuiteBase) -> void:
	_choices(s)
	_broken_data(s)
	_every_enemy_pays(s)
	await _in_level(s)
	SupplyDrops._config = {}
	SupplyDrops._streak = 0


## 十次擊敗裡掉了幾次（roll 由 0.05 到 0.95 平均分布）。
static func _count(wanted: Dictionary, on_ground: Array = [], difficulty: StringName = &"standard") -> Dictionary:
	var got := {}
	for i in 10:
		SupplyDrops._streak = 0
		var kind := SupplyDrops.choose(wanted, 0.12, false, difficulty, on_ground, 0.05 + i * 0.1)
		got[kind] = got.get(kind, 0) + 1
	return got


static func _choices(s: EnemySuiteBase) -> void:
	s.check(_count({}) == {&"": 10}, "nothing is missing: only money")
	var hurt := _count({&"health": 0.57})
	var fine := _count({&"health": 0.1})
	s.check(hurt.get(&"health", 0) >= 4 and hurt[&"health"] > fine.get(&"health", 0) + 2, "low health drops repairs clearly more often (%s, %s)" % [hurt, fine])
	s.check(_count({&"health": 0.3, &"ammo": 0.8, &"med_injector": 0.15}).keys().all(func(id: StringName) -> bool: return id in [&"ammo", &""]), "the most urgent need comes first")
	s.check(_count({&"health": 0.9}, [&"health"]) == {&"": 10}, "no second pack while one is still on the ground")
	s.check(_count({&"health": 0.57}, [], &"assist").get(&"health", 0) > _count({&"health": 0.57}, [], &"hardcore").get(&"health", 0), "difficulty changes how often")
	SupplyDrops._streak = 0
	var misses := 0
	while SupplyDrops.choose({&"health": 0.5}, 0.0, false, &"standard", [], 0.6) == &"" and misses < 20:
		misses += 1
	s.check(misses > 0 and misses < 5 and SupplyDrops._streak == 0, "going without raises the chance until it drops, then it starts over (%d misses)" % misses)


static func _broken_data(s: EnemySuiteBase) -> void:
	var rules := SupplyDrops.checked({"health": {"below": 0.6, "weight": "x"}, "need_chance": -4, "items": 3}, SupplyDrops.DEFAULTS, "test_bad_cutscene_drops")
	s.check(rules["health"] == {"below": 0.6, "weight": 1.0} and rules["need_chance"] == 0.7 and rules["items"] == SupplyDrops.DEFAULTS["items"], "wrong values fall back one by one")
	SupplyDrops._config = {}
	s.check(SupplyDrops.config().size() == SupplyDrops.DEFAULTS.size(), "the shipped data is complete")


static func _every_enemy_pays(s: EnemySuiteBase) -> void:
	for file in DirAccess.get_files_at("res://data/enemies"):
		var data := load("res://data/enemies/" + file.trim_suffix(".remap")) as EnemyData
		s.check(data == null or (data.credit_value > 0) != (data.no_credits_reason != ""), "%s drops credits, or its data says why not" % file)


static func _in_level(s: EnemySuiteBase) -> void:
	await s.open_level(10.0)
	var level := s.level
	var player := level.player
	player.health.setup(10, 0.0)
	for id: StringName in [&"med_injector", &"shield_cell"]:
		while player.consumables.count(id) == 0:
			player.consumables.add(ConsumableBag.find(id))
	player.loadout.reset(load("res://data/weapons/rifle.tres"))
	s.check(SupplyDrops.needs(player).is_empty(), "a full player needs nothing (%s)" % [SupplyDrops.needs(player)])
	player.loadout.set_ammo(player.loadout.active_slot, 3, 0)
	s.check(SupplyDrops.needs(player).keys() == [&"ammo"], "an empty magazine pouch asks for ammo")
	var boss := s.spawn("res://data/enemies/warden.tres", 60.0)
	boss.set_physics_process(false)  # 只看掉落，不讓它打人
	boss._try_drop(false)
	await s.physics_frames(2)
	var piles: Array[Pickup] = []
	var ammo: AmmoPickup = null
	for node in level._entities.get_children() + level.get_children():
		if node is CreditPickup and (node as CreditPickup)._tossed:
			piles.append(node)
		elif node is AmmoPickup:
			ammo = node
	var total := piles.reduce(func(sum: int, pile: CreditPickup) -> int: return sum + pile.value, 0) as int
	s.check(piles.size() <= 3 and total == boss.data.credit_value, "a boss leaves at most three piles that add up to its credits (%d piles, %d)" % [piles.size(), total])
	s.check(ammo != null and ammo.rest_position() != ammo.position, "a boss always leaves the supply she needs; a save records where it lands")
	await s.physics_frames(40)
	for pile in piles + ([ammo] if ammo != null else []):
		s.check(absf(pile.global_position.y - s.FLOOR_Y) < 1.0 and level.is_item_spot(pile.global_position), "%s lands on open ground (%s)" % [pile.get_class(), pile.global_position])
	if ammo != null:
		player.teleport_to(ammo.global_position + Vector2(36.0, 0.0))
		await s.physics_frames(40)
		s.check(not is_instance_valid(ammo) and player.loadout.reserve_in(player.loadout.active_slot) == 11, "it comes to her when she is near and fills the weapon in hand (%d)" % player.loadout.reserve_in(player.loadout.active_slot))
	var wall := CreditPickup.new()
	player.teleport_to(Vector2(200.0, s.FLOOR_Y))
	await s.physics_frames(20)
	Pickup.toss(level, wall, Vector2(-400.0, s.FLOOR_Y - 10.0), -30.0)
	await s.physics_frames(40)
	s.check(wall.global_position.distance_to(player.global_position) < 60.0 if is_instance_valid(wall) else true, "with no ground under it, it lands where she last stood")
	await _story_money(s, level, player)
	await s.end_level(level)


## 劇情付錢的頭目：錢先散在地上，結算時飛過來，總共只加一次。
static func _story_money(s: EnemySuiteBase, level: Level, player: Player) -> void:
	for node in level._entities.get_children() + level.get_children():
		if node is CreditPickup:
			node.free()
	var janus := s.spawn("res://data/enemies/grunt.tres", 60.0)
	janus.set_physics_process(false)  # 只看掉落，不讓它打人
	janus.data = janus.data.duplicate()
	janus.data.story_credits = &"ch3_gate_disabled"
	var payment := load("res://data/story_transactions/ch3_gate_disabled.tres") as StoryTransactionData
	var before := Progression.credits
	janus._drop_story_reward()
	await s.physics_frames(40)
	var piles := func() -> Array[Node]: return (level._entities.get_children() + level.get_children()).filter(func(node: Node) -> bool: return node is CreditPickup and node.paid_by == payment.id)
	var shown: Array[Node] = piles.call()
	s.check(shown.size() == 3 and shown.reduce(func(sum: int, pile: CreditPickup) -> int: return sum + pile.value, 0) == payment.credits_delta, "the money the story pays is on the ground (%d piles)" % shown.size())
	player.teleport_to(shown[0].global_position)
	await s.physics_frames(20)
	s.check(piles.call().size() == 3 and Progression.credits == before, "it cannot be picked up before the story settles it")
	s.check(level._capture_loose().all(func(entry: Dictionary) -> bool: return entry["kind"] != "credit"), "a save does not turn it into real money")
	player.teleport_to(player.global_position + Vector2(-300.0, 0.0))
	Progression.apply_story_transaction(payment)
	await s.physics_frames(120)
	s.check(piles.call().is_empty() and Progression.credits == before + payment.credits_delta, "settling sends it to her and pays once (%d)" % (Progression.credits - before))
	janus._drop_story_reward()
	await s.physics_frames(4)
	s.check(piles.call().is_empty(), "money already paid does not appear again")
