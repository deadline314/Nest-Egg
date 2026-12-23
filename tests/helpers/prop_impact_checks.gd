extends RefCounted
## BG-146：擺設打起來的共用反應——燈打壞變暗、會響的引人、通電傳到水裡、水管漏水、蒸汽擋子彈、吊著的掉下來砸人、
## 紙箱破洞；敵人的子彈只打出碎塊；存檔還原不重播；街道與倉庫每一段路都留著打不壞的燈。

const FLOOR_MAP := "res://tests/fixtures/shootable_lamp_map.json"
const REACTING := ["ch1_street", "ch1_warehouse"]
const ALONG := Vector2(400.0, 0.0)
## 打不壞的燈之間最多隔幾格：一個畫面寬是 40 格。
const TOUGH_GAP := 56


static func run(suite: TestSuite) -> void:
	_check_data(suite)
	var data := LevelData.new()
	data.id = &"prop_impact_test"
	data.layout_path = FLOOR_MAP
	data.legend = {"g": load("res://data/enemies/collector_gunner.tres")}
	var level := await suite.start_level(data)
	var enemy: Enemy
	for node in suite.runner.get_tree().get_nodes_in_group(&"enemies"):
		enemy = node as Enemy
	suite.check(enemy != null, "the test room has an enemy")
	if enemy != null:
		level.player.set_physics_process(false)
		enemy.set_physics_process(false)
		await _check_light_and_bell(suite, level, enemy)
		await _check_power_and_water(suite, level, enemy)
		await _check_hang(suite, level, enemy)
		await _check_chips(suite, level, enemy)
	await suite.end_level(level)
	for id: String in REACTING:
		await _check_area(suite, id)


static func _prop(kinds: PackedStringArray, size := Vector2(24.0, 30.0)) -> PropData:
	var prop := (load("res://data/environment/scene_props/dock_warehouse/dock_warehouse__rotating_beacon.tres") as PropData).duplicate() as PropData
	prop.size = size
	prop.impacts = kinds
	return prop


static func _find_all(level: Level, type: Script) -> Array[Node]:
	return level.find_children("*", "", true, false).filter(func(node: Node) -> bool: return is_instance_of(node, type))


static func _place(level: Level, prop: PropData, at: Vector2) -> PropImpact:
	var node := PropNode.new()
	node.setup(prop, at)
	level.add_child(node)
	return PropImpact.attach(node)


static func _check_data(suite: TestSuite) -> void:
	var broken := _prop(PackedStringArray(["test_missing_kind"]))
	broken.id = &"test_missing_prop_impact"
	suite.check(not broken.validate().is_empty(), "an unknown reaction is reported by the data check")


static func _check_light_and_bell(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var floor_at := enemy.global_position
	var lamp := _place(level, _prop(PackedStringArray(["light", "bell"])), floor_at + Vector2(-60.0, -40.0))
	await suite.physics_frames(2)
	suite.check(not lamp.is_processing() and not lamp.is_physics_processing(), "an object nobody has hit costs nothing per frame")
	var at := lamp.light_point()
	lamp.struck(at, ALONG, false)
	suite.check(not lamp.is_broken(&"light") and not enemy.is_lured(), "enemy fire neither breaks lights nor rings things")
	lamp.struck(at + Vector2(0.0, 40.0), ALONG)
	suite.check(not lamp.is_broken(&"light") and enemy.is_lured(), "a shot well away from the bulb rings it but leaves it lit, and an unaware enemy comes to look")
	SwayKick.graze(level.get_world_2d().direct_space_state, at + Vector2(-60.0, 0.0), at + Vector2(60.0, 0.0))
	suite.check(lamp.is_broken(&"light") and lamp._prop._light != null and not lamp._prop._light.enabled, "a bullet that passes the bulb puts it out")
	suite.check(Lamp.in_shot_out_dark(at), "the spot under a broken light is dark for enemies that have not noticed her")
	var saved: Variant = lamp.capture_state()
	var again := _place(level, lamp.data, lamp._prop.home)
	again.restore_state(saved)
	suite.check(again.is_broken(&"light") and again.state_key() == lamp.state_key(), "a broken light is still broken after coming back")
	lamp._prop.free()
	again._prop.free()
	suite.check(not Lamp.in_shot_out_dark(at), "leaving the area forgets the dark spot")


static func _check_power_and_water(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var foot := enemy.global_position
	var box := _place(level, _prop(PackedStringArray(["power"])), foot + Vector2(-70.0, -30.0))
	var near := _place(level, _prop(PackedStringArray(["puddle"]), Vector2(40.0, 4.0)), foot + Vector2(-20.0, -4.0))
	var far := _place(level, _prop(PackedStringArray(["puddle"]), Vector2(40.0, 4.0)), foot + Vector2(400.0, -4.0))
	await suite.physics_frames(2)
	box.struck(box.global_position + Vector2(5.0, 5.0), ALONG)
	var pool := near.get_child(near.get_child_count() - 1) as LiveWater
	var dry := far.get_child(far.get_child_count() - 1) as LiveWater
	suite.check(pool.state == LiveWater.State.WARNING and dry.state == LiveWater.State.CALM, "a spark warns the nearest water first and leaves water out of reach alone")
	await suite.runner.get_tree().create_timer(PropImpact.CONDUCT_DELAY + 0.1).timeout
	suite.check(pool.is_live(), "then the water goes live")
	pool.calm()
	var pipe := _place(level, _prop(PackedStringArray(["water"])), foot + Vector2(-30.0, -90.0))
	pipe.struck(pipe.global_position, ALONG)
	await suite.frames(3)
	var leaks := _find_all(level, PipeLeak)
	suite.check(leaks.size() == 1 and (leaks[0] as PipeLeak)._water.width > 60.0, "a shot pipe leaks onto the floor and makes a pool")
	for leak: Node in leaks:
		leak.free()
	var vent := _place(level, _prop(PackedStringArray(["steam"])), foot + Vector2(-30.0, -30.0))
	vent.struck(vent.global_position, ALONG)
	vent.struck(vent.global_position, ALONG)
	await suite.frames(3)
	var bursts := _find_all(level, SteamBurst)
	suite.check(bursts.size() == 1 and (bursts[0] as SteamBurst).collision_layer == Layers.SCREEN, "a steam pipe blows one screen of steam that stops bullets, not one per hit")
	for burst: Node in bursts:
		burst.free()
	for part: PropImpact in [box, near, far, pipe, vent]:
		part._prop.free()


static func _check_hang(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var foot := enemy.global_position
	var prop := _prop(PackedStringArray(["hang"]), Vector2(12.0, 60.0))
	var hook := _place(level, prop, foot + Vector2(-6.0, -170.0))
	var before := enemy.health.current
	hook.struck(hook.global_position, ALONG)
	await suite.runner.get_tree().create_timer(1.3).timeout
	suite.check(hook._prop.position.y > hook._prop.home.y + 40.0 and absf(hook._prop.rotation) > 1.4, "a cut chain drops to the floor and falls over")
	suite.check(enemy.health.current < before, "what falls hurts the enemy below")
	var after := enemy.health.current
	var again := _place(level, prop, hook._prop.home)
	again.restore_state(hook.capture_state())
	await suite.frames(3)
	suite.check(absf(again._prop.rotation) > 1.4 and enemy.health.current == after, "restored, it already lies on the floor and hurts nobody")
	hook._prop.free()
	again._prop.free()


static func _check_chips(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var box := _place(level, _prop(PackedStringArray(["box"])), enemy.global_position + Vector2(-60.0, -30.0))
	await suite.physics_frames(2)
	for i in 12:
		box.struck(box.global_position + Vector2(0.0, 14.0), ALONG, false)
	var hole: Vector3 = box._prop._sprite.get_instance_shader_parameter(&"bite")
	suite.check(hole.z > 2.0 and hole.z <= 24.0 * 0.3 + 0.01 and box._litter.size() <= PropImpact.LITTER_MAX, "boxes get a hole that stops growing and leave a few scraps (%.1f px)" % hole.z)
	box._prop.free()


## 真的地圖：每一件會反應的擺設都掛上了，而且一路上都留著打不壞的燈。
static func _check_area(suite: TestSuite, id: String) -> void:
	var level := await suite.start_level(load("res://data/levels/%s.tres" % id) as LevelData)
	var expected := 0
	for node in suite.runner.get_tree().get_nodes_in_group(PropNode.GROUP):
		if node is PropNode and level.is_ancestor_of(node) and not (node as PropNode).data.impacts.is_empty():
			expected += 1
			suite.check(node.get_node_or_null(^"PropImpact") != null, "%s: %s reacts when hit" % [id, (node as PropNode).data.id])
	suite.check(expected >= 20, "%s: most of its objects react (%d)" % [id, expected])
	var columns: Array[float] = []
	for node in _find_all(level, Lamp):
		var lamp := node as Lamp
		suite.check(lamp._prompt == null, "%s: no prompt hangs on the lamp at %.0f" % [id, lamp.global_position.x / 16.0])
		if not lamp.shootable and not lamp.dead:
			columns.append(lamp.global_position.x / 16.0)
	columns.sort()
	var widest := 0.0
	var last := 0.0
	for column in columns:
		widest = maxf(widest, column - last)
		last = column
	widest = maxf(widest, level._layout.width - last)
	suite.check(widest <= TOUGH_GAP, "%s: some light can never be shot out along the whole way (widest gap %.0f of %s)" % [id, widest, columns])
	var key := level._lighting.key_light
	var anchor := Lamp.nearest(key.global_position, 64.0)
	suite.check(anchor != null and key._light.enabled, "%s: the main light comes from a lamp" % id)
	if anchor != null:
		anchor.shoot_out()
		suite.check(not key._light.enabled and not key._back.visible, "%s: the main light goes out with its lamp" % id)
	await suite.end_level(level)
