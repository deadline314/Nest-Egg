extends RefCounted
## BG-146：擺設打起來的共用反應——燈打壞變暗、會響的引人、通電傳到水裡、水管漏水、蒸汽擋子彈、吊著的掉下來砸人、
## 紙箱破洞；敵人的子彈只打出碎塊；存檔還原不重播；街道與倉庫每一段路都留著打不壞的燈。

const FLOOR_MAP := "res://tests/fixtures/shootable_lamp_map.json"
const REACTING := ["ch1_street", "ch1_warehouse"]
const ALONG := Vector2(400.0, 0.0)
## 打不壞的燈之間最多隔幾格：一個畫面寬是 40 格。
const TOUGH_GAP := 56
const BICYCLE := "anchor_phone_booth/anchor_phone_booth__leaning_bicycle"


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
		await _check_living(suite, level)
		await _check_outline(suite, level)
		await _check_falls(suite, level, enemy)
		await _check_drawers(suite, level, enemy)
		_check_wood(suite, level, enemy)
		await _check_facilities(suite, level, enemy)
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
	_check_every_prop_is_sorted(suite)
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


## 等到條件成立，最多 5 秒。電腦忙的時候一格可能很長，固定等幾分之一秒再看會錯過。
static func _until(suite: TestSuite, condition: Callable) -> void:
	var limit := Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < limit:
		await suite.runner.get_tree().process_frame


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
	await _until(suite, func() -> bool: return pool.is_live())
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
	var solid := _prop(PackedStringArray(["box"]))
	solid.id = &"dock_warehouse__wrapped_pallets"  # 借一件整張都是實心的外形：彈孔只留在輪廓裡
	var box := _place(level, solid, enemy.global_position + Vector2(-60.0, -30.0))
	await suite.physics_frames(2)
	for i in 12:
		box.struck(box.global_position + Vector2(12.0, 14.0), ALONG, false)
	var hole: Vector4 = box._prop._sprite.get_instance_shader_parameter(&"mark_a")
	suite.check(box._marks.size() == 1 and hole.z <= float(PropImpact.spec(&"box")["hole"]) * PropImpact.MARK_GROWS + 0.01 and box._litter.size() <= PropImpact.LITTER_MAX,
			"shooting one spot tears it a little wider, it never becomes a big black hole (%.1f px)" % hole.z)
	for i in 12:
		box.struck(box.global_position + Vector2(3.0 + i * 1.6, 24.0), ALONG, false)
	suite.check(box._marks.size() == PropImpact.MARKS_MAX, "a box keeps a few separate marks and no more")
	var kinds := {}
	for kind: StringName in [&"wood", &"metal", &"box", &"stone", &"paper", &"sand", &"brick", &"tile"]:
		var thing := _place(level, _prop(PackedStringArray([kind])), enemy.global_position + Vector2(-60.0, -30.0))
		thing.struck(thing.global_position + Vector2(12.0, 14.0), ALONG, false)
		thing.struck(thing.global_position + Vector2(12.0, 22.0), ALONG, true, true, true)
		thing.blast(thing.global_position, 60.0)
		suite.check(thing._marks.size() == 2 and roundi(thing._marks[1].w) == roundi(thing._marks[0].w) + PropImpact.BLADE, "%s: a shot leaves a hole, a blade leaves a cut, a blast leaves neither" % kind)
		kinds[roundi(thing._marks[0].w)] = true
		var again := _place(level, thing.data, thing._prop.home)
		again.restore_state(thing.capture_state())
		suite.check(again._marks.size() == 2 and again._marks[1].distance_to(thing._marks[1]) < 0.02, "%s: the marks come back as they were" % kind)
		thing._prop.free()
		again._prop.free()
	suite.check(kinds.size() == 8, "every material is marked in its own way")
	# 攤車的棚子和檯面之間是空的：從那裡飛過的子彈不會在空中留下洞。
	var cart := _place(level, load("res://data/environment/scene_props/harbor_street/harbor_street__fish_cart.tres"), enemy.global_position + Vector2(-60.0, -80.0))
	var stack := _place(level, load("res://data/environment/scene_props/dock_warehouse/dock_warehouse__wrapped_pallets.tres"), enemy.global_position + Vector2(-60.0, -80.0))
	for thing: PropImpact in [cart, stack]:
		for y in range(5, 100, 5):
			for x in [20, 45, 52, 70]:
				thing._marks.clear()
				thing.struck(thing._prop.to_global(Vector2(x, y) * 0.01 * thing.data.size), ALONG, false)
				for mark in thing._marks:
					suite.check(PropImpact.is_solid(thing.data.id, Vector2(mark.x, mark.y), true), "%s: a mark at %.2f, %.2f sits on the thing itself, not on a gap painted black" % [thing.data.id, mark.x, mark.y])
					suite.check(thing != stack or (PropImpact.SCARS[roundi(mark.w)] == &"wood") == (mark.y >= 0.885 or (mark.y >= 0.455 and mark.y < 0.575)), "the pallets splinter and the boxes tear (%.2f)" % mark.y)
					suite.check(thing != stack or not (Rect2(0.47, 0.0, 0.105, 0.455).has_point(Vector2(mark.x, mark.y)) or Rect2(0.455, 0.575, 0.1, 0.31).has_point(Vector2(mark.x, mark.y))), "nothing is torn in the gap between two stacks (%.2f, %.2f)" % [mark.x, mark.y])
	stack._prop.free()
	cart._marks.clear()
	cart.struck(cart._prop.to_global(Vector2(0.5, 0.33) * cart.data.size), ALONG, false)
	suite.check(cart._marks.is_empty(), "a shot through the open middle of the cart leaves no hole in the air")
	box._prop.free()


## 每一件擺設都寫了是什麼做的（BG-151）：反應照這個鋪，漏了一件就沒有反應。
static func _check_every_prop_is_sorted(suite: TestSuite) -> void:
	var truths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment/prop_reality.json"))
	var missing: Dictionary[String, String] = {}
	for file in DirAccess.get_files_at("res://data/levels"):
		if not file.begins_with("ch") or not file.ends_with("_map.json"):
			continue
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + file))
		for entry: Dictionary in map.get("props", []):
			if (truths.get(entry["id"], {}) as Dictionary).get("made_of", []).is_empty():
				missing[entry["id"]] = file
	suite.check(missing.is_empty(), "every object on the maps says what it is made of %s" % missing)


## 只改樣子的幾種：跳電、布、吊著的、螢幕、玻璃；平常自己動、被打到都有，而且不影響敵人。
static func _check_living(suite: TestSuite, level: Level) -> void:
	var at := level.player.global_position + Vector2(-40.0, -80.0)
	var arcs := Fx._arcs as ArcField
	var mast := _place(level, _prop(PackedStringArray(["arc", "light"]), Vector2(8.0, 60.0)), at)
	mast._prop.remove_child(mast)
	mast.free()
	mast = PropImpact.attach(level.get_child(level.get_child_count() - 1) as PropNode, false)
	suite.check(mast._kinds == ([&"arc"] as Array[StringName]), "where scenery does not react, only the harmless kinds are there")
	var before := arcs.alive_count()
	suite.check(mast.can_stir(Rect2(at, Vector2(10.0, 10.0))) and not mast.can_stir(Rect2(at + Vector2(900.0, 0.0), Vector2(10.0, 10.0))), "only what is on screen moves on its own")
	mast.stir()
	suite.check(arcs.alive_count() > before and not mast.can_stir(Rect2(at, Vector2(10.0, 10.0))), "the live metal arcs by itself, then rests for a while")
	mast._stir_at = 0
	before = arcs.alive_count()
	mast.struck(at, ALONG, true, true)
	suite.check(arcs.alive_count() > before and mast._prop._surge == 0.0 and not mast.can_stir(Rect2(at, Vector2(10.0, 10.0))), "cutting it lets the charge out: it goes dark and stays quiet for a moment")
	mast._stir_at = 0
	mast._prop.supply = 0.0
	suite.check(not mast.can_stir(Rect2(at, Vector2(10.0, 10.0))), "nothing arcs while the power is out")
	mast._prop.free()

	var lamp_data := (load("res://data/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__hanging_lantern.tres") as PropData)
	var lamp := _place(level, lamp_data, at)
	var hook := lamp._prop.to_global(Vector2(lamp_data.size.x * 0.5, 0.0))
	var light := lamp._prop._light.global_position
	lamp.struck(hook, ALONG)
	SwayKick.touch(lamp, hook, ALONG, true, false)
	await suite.runner.get_tree().create_timer(0.35).timeout
	suite.check(absf(lamp._prop.rotation) > 0.05 and lamp._prop.to_global(Vector2(lamp_data.size.x * 0.5, 0.0)).distance_to(hook) < 0.1
			and lamp._prop._light.global_position.distance_to(light) > 1.0, "a hit lantern swings from its hook and its light swings with it (%.2f)" % lamp._prop.rotation)
	suite.check(not lamp.is_broken(&"light"), "a hit by the hook leaves the lantern lit")
	lamp.struck(lamp.light_point(), ALONG)
	suite.check(lamp.is_broken(&"light") and lamp._prop._glow_sprite.self_modulate.get_luminance() < 0.3 and lamp._prop._sprite.get_instance_shader_parameter(&"unlit") == 1.0,
			"a hit in the middle puts the lantern out, and it looks out")
	lamp._prop.free()

	var tv := _place(level, load("res://data/environment/scene_props/neon_market/neon_market__tv_stack_stall.tres"), at)
	var first := tv._prop.to_global(tv.data.screens[5].get_center() * tv.data.size)
	tv.struck(first, ALONG)
	suite.check(tv._dead_screens == 0 and tv._marks.size() == 1, "the first shot cracks a screen but it comes back")
	tv.struck(first, ALONG)
	suite.check(tv._dead_screens == 1 << 5 and tv._prop.lit_share < 1.0, "the second kills only that one, and its share of the light")
	var again := _place(level, tv.data, tv._prop.home)
	again.restore_state(tv.capture_state())
	suite.check(again._dead_screens == tv._dead_screens and again._marks.size() == 1 and again._marks[0].distance_to(tv._marks[0]) < 0.02, "after coming back the same screen is dark and the crack is where it was")
	tv._prop.free()
	again._prop.free()

	await _check_small_reactions(suite, level, at)

	var window := _place(level, _prop(PackedStringArray(["glass"]), Vector2(60.0, 40.0)), at)
	for i in 9:
		window.struck(window._prop.to_global(Vector2(6.0 + 24.0 * (i % 3), 5.0 + 14.0 * (i / 3))), ALONG, false)
	suite.check(window._marks.size() == PropImpact.MARKS_MAX, "glass keeps a few separate cracks and no more")
	window._prop.free()

	var front := _place(level, _prop(PackedStringArray(["glass"]), Vector2(40.0, 40.0)), at)
	var behind := _place(level, _prop(PackedStringArray(["metal"]), Vector2(60.0, 60.0)), at - Vector2(10.0, 10.0))
	await suite.physics_frames(2)
	var hits := behind._hits
	SwayKick.graze(level.get_world_2d().direct_space_state, at + Vector2(-60.0, 20.0), at + Vector2(120.0, 20.0))
	suite.check(front._marks.size() == 1 and behind._hits > hits, "one bullet marks both things that hang in front of each other")
	front._prop.free()
	behind._prop.free()


## NE-662：判定照圖的輪廓。空的地方穿過去不算，鏡像的也對得上；準星指著它時子彈停在那一點，沒指著就飛過去。
static func _check_outline(suite: TestSuite, level: Level) -> void:
	var at := level.player.global_position + Vector2(60.0, -150.0)
	var space := level.get_world_2d().direct_space_state
	var rack_data := load("res://data/environment/scene_props/dock_warehouse/dock_warehouse__pallet_rack.tres") as PropData
	for flipped: bool in [false, true]:
		var node := PropNode.new()
		node.setup(rack_data, at, flipped)
		level.add_child(node)
		var rack := PropImpact.attach(node)
		await suite.physics_frames(2)
		var bay := Vector2(24.0 if flipped else 76.0, 46.0)  # 中間那一層只有一邊放著箱子
		PropImpact.swept(space, node.to_global(Vector2(50.0, 16.0)), Vector2(40.0, 16.0), ALONG)
		PropImpact.swept(space, node.to_global(Vector2(100.0 - bay.x, 44.0)), Vector2(20.0, 8.0), ALONG)
		suite.check(rack._hits == 0, "a blade that only crosses the empty bays of a rack does not hit it (mirrored: %s)" % flipped)
		PropImpact.swept(space, node.to_global(bay), Vector2(20.0, 8.0), ALONG)
		suite.check(rack._hits == 1, "a blade that reaches the crate on the shelf does (mirrored: %s)" % flipped)
		node.free()
	var corner := _place(level, load("res://data/environment/scene_props/%s.tres" % BICYCLE) as PropData, at)
	await suite.physics_frames(2)
	SwayKick.graze(space, at + Vector2(-10.0, 14.0), at + Vector2(14.0, -10.0))
	suite.check(corner._hits == 0, "a bullet through the empty corner beside the handlebars misses the bicycle")
	corner._prop.free()

	var spec := ProjectileSpec.new()
	spec.speed = 900.0
	var was_gamepad := AimInput.using_gamepad
	AimInput.using_gamepad = false  # 有準星才停得住；前面的套件可能留著手把
	for aimed: bool in [true, false]:
		var box := _place(level, _prop(PackedStringArray(["metal"]), Vector2(40.0, 40.0)), at)
		var spot := at + Vector2(20.0, 20.0)
		level.player.aim_point = spot if aimed else at + Vector2(300.0, 20.0)
		var bullet := Projectile.new()
		level.add_child(bullet)
		bullet.activate(spec, at + Vector2(-60.0, 20.0), Vector2.RIGHT, Combat.Team.PLAYER)
		await suite.physics_frames(12)
		suite.check(box._hits == 1 and bullet.active != aimed, "a bullet %s" % ("stops on the thing the crosshair is on" if aimed else "aimed past a thing marks it and flies on"))
		if aimed:
			suite.check(box._marks.size() == 1 and box._prop.to_global(Vector2(box._marks[0].x, box._marks[0].y) * box.data.size).distance_to(spot) < 3.0, "and its mark is where the crosshair is")
		bullet.free()
		box._prop.free()
	var behind := Hurtbox.new()
	level.add_child(behind)
	behind.global_position = at + Vector2(20.0, 20.0)
	behind.setup(Combat.Team.ENEMY, null, Vector2(60.0, 60.0))
	var shot := Projectile.new()
	level.add_child(shot)
	shot.activate(spec, at + Vector2(-60.0, 20.0), Vector2.RIGHT, Combat.Team.PLAYER)
	level.player.aim_point = behind.global_position
	await suite.physics_frames(1)
	suite.check(not shot._rests_on(behind.global_position), "a bullet never stops on scenery that an enemy is standing in front of")
	shot.free()
	behind.free()
	AimInput.using_gamepad = was_gamepad


## NE-662：櫃子打久了才慢慢倒、旁邊是牆就不倒；招牌先掉一邊掛著，再打才落地；都不震畫面，存檔後還是倒著。
## 檔案櫃倒下，抽屜往地面那一邊滑出來，紙撒在地上；讀檔回來也是。
static func _check_drawers(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var data := load("res://data/environment/scene_props/factory_office/factory_office__filing_cabinet.tres") as PropData
	var floor_y := Fx.floor_y_below(enemy.global_position + Vector2(-60.0, -20.0), 200.0)
	for way: float in [1.0, -1.0]:
		var cabinet := _place(level, data, Vector2(enemy.global_position.x - 110.0, floor_y - data.size.y))
		cabinet.restore_state("tip:%d||0" % int(way))
		await suite.frames(3)
		var fall := cabinet._fall
		var drawers: Array = fall._drawers._drawers if fall != null and fall._drawers != null else []
		suite.check(drawers.size() == 3, "the filing cabinet lies there with its three drawers")
		for drawer: Array in drawers:
			var mover := drawer[0] as Node2D
			var shut := fall._drawers.to_global((drawer[5] as Rect2).get_center())
			suite.check(mover.global_position.y > shut.y + 0.5 and absf(mover.global_position.x - shut.x) < 0.5, "a drawer has slid towards the floor (%.1f px)" % (mover.global_position.y - shut.y))
		cabinet._prop.free()


## 木頭：彈孔、近距離霰彈打斷的板子、刀口是三種樣子；同一發霰彈只斷一塊；洞落在一塊木板上，不在鐵角上。
static func _check_wood(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var wood := _place(level, _prop(PackedStringArray(["wood"]), Vector2(48.0, 48.0)), enemy.global_position + Vector2(-60.0, -50.0))
	for i in 6:
		wood.struck(wood._prop.to_global(Vector2(10.0 + i * 5.0, 14.0)), ALONG, true, false, false, true)
	var split := wood._marks.filter(func(mark: Vector4) -> bool: return roundi(mark.w) in [PropImpact.SPLIT + 1, PropImpact.BITE + 1])
	suite.check(split.size() == 1 and wood._marks.size() == 1, "six pellets at close range split one board, they do not drill six holes")
	wood._prop.free()
	# 紙箱、水泥、磚、磁磚：近距離霰彈撕開一大片，也只有一片。
	for kind: StringName in [&"box", &"stone", &"brick", &"tile"]:
		var thing := _place(level, _prop(PackedStringArray([kind]), Vector2(48.0, 48.0)), enemy.global_position + Vector2(-60.0, -50.0))
		for i in 6:
			thing.struck(thing._prop.to_global(Vector2(10.0 + i * 5.0, 14.0)), ALONG, true, false, false, true)
		suite.check(thing._marks.size() == 1 and roundi(thing._marks[0].w) == PropImpact.SNAPPED + PropImpact.SCARS.find(kind), "%s: six pellets at close range tear one big piece" % kind)
		thing._prop.free()
	# 打在木板的上緣：缺口落在邊上，不是板子中間多一個洞。
	var bench := _place(level, load("res://data/environment/scene_props/sunlit_district/sunlit_district__white_bench.tres"), enemy.global_position + Vector2(-60.0, -50.0))
	bench.struck(bench._prop.to_global(Vector2(0.6, 0.08) * bench.data.size), ALONG, true, false, false, true)
	suite.check(bench._marks.size() == 1 and roundi(bench._marks[0].w) == PropImpact.BITE + 1 and bench._marks[0].y < 0.08, "a blast at the top edge of a bench bites a piece out of that edge")
	bench._prop.free()
	# 裂縫牆：子彈、霰彈、刀各留一種。
	var wall := Breakable.new()
	wall.configure(load("res://data/props/cracked_wall.tres") as BreakableData, Vector2i(20, 20), 16)
	level._entities.add_child(wall)
	for how in 3:
		var info := DamageInfo.create(1, Combat.Team.PLAYER, &"check")
		info.contact_point = wall.to_global(Vector2(-7.0, -20.0 - 12.0 * how))
		info.is_projectile = how < 2
		info.point_blank = how == 1
		wall._scar_from(info)
	suite.check(wall._scars.map(func(scar: Vector4) -> int: return int(scar.w)) == [0, PropImpact.SNAPPED, PropImpact.BLADE], "a cracked wall keeps a hole, a torn piece and a cut")
	wall.free()
	var pellet := ProjectilePool.spawn(load("res://data/projectiles/spread_pellet.tres"), enemy.global_position + Vector2(0.0, -300.0), Vector2.RIGHT, Combat.Team.PLAYER)
	var near := pellet._make_damage().point_blank
	pellet._flown = Projectile.POINT_BLANK + 1.0
	suite.check(near and not pellet._make_damage().point_blank, "only a pellet that has not flown far snaps boards")
	pellet.deactivate()
	var crate := Breakable.new()
	crate.configure(load("res://data/props/ch1_crate.tres") as BreakableData, Vector2i(20, 20), 16)
	level._entities.add_child(crate)
	suite.check(crate._scars.size() == 1 and roundi(crate._scars[0].w) == PropImpact.OLD_CRACK + 1, "a whole crate shows one old crack")
	var map := (load("res://art/environment/fixtures/breakable_crate_boards.png") as Texture2D).get_image()
	for how: int in [0, PropImpact.BLADE, PropImpact.SNAPPED]:
		for i in 60:
			crate._scars.clear()
			crate._add_scar(Vector2(0.05 + 0.1 * (i % 10), 0.08 + 0.17 * floorf(i / 10.0)), how)
			var scar := crate._scars[0]
			suite.check(map.get_pixel(int(scar.x * map.get_width()), int(scar.y * map.get_height())).r > 0.0 and int(roundf(scar.w)) == how + 1, "style %d at %.2f, %.2f sits on a board" % [how, scar.x, scar.y])
	crate.free()


static func _check_falls(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var tree := suite.runner.get_tree()
	var floor_y := Fx.floor_y_below(enemy.global_position + Vector2(-60.0, -20.0), 200.0)
	var size := Vector2(20.0, 44.0)
	var cabinet := _place(level, _prop(PackedStringArray(["tip"]), size), Vector2(enemy.global_position.x - 110.0, floor_y - size.y))
	await suite.physics_frames(2)
	var shakes := int(Feel.counters.get("shakes", 0))
	var middle := cabinet._prop.to_global(size * 0.5)
	for i in 8:
		cabinet.struck(middle, ALONG)
	suite.check(cabinet._fall.side == 0.0, "a cabinet takes a few shots before it goes over")
	cabinet.struck(middle, ALONG)
	await tree.create_timer(0.55).timeout
	var half := cabinet._prop.rotation
	suite.check(half > 0.01 and half < PI * 0.2, "it leans slowly at first (%.2f)" % half)
	await tree.create_timer(1.0).timeout
	var lowest := maxf(cabinet._prop.to_global(size).y, cabinet._prop.to_global(Vector2(size.x, 0.0)).y)
	suite.check(is_equal_approx(cabinet._prop.rotation, PI * 0.5) and absf(lowest - floor_y) < 1.0, "and ends up flat on the ground, away from the shooter")
	suite.check(int(Feel.counters.get("shakes", 0)) == shakes, "a falling cabinet does not shake the screen")
	var again := _place(level, cabinet.data, cabinet._prop.home)
	again.restore_state(cabinet.capture_state())
	await tree.process_frame
	suite.check(is_equal_approx(again._prop.rotation, cabinet._prop.rotation) and again._prop.position.distance_to(cabinet._prop.position) < 0.5, "it is still lying there after coming back")
	cabinet._prop.free()
	again._prop.free()

	var stuck := _place(level, _prop(PackedStringArray(["tip"]), size), Vector2(enemy.global_position.x - 110.0, floor_y - size.y))
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	var block := CollisionShape2D.new()
	block.shape = RectangleShape2D.new()
	(block.shape as RectangleShape2D).size = Vector2(10.0, 60.0)
	wall.add_child(block)
	wall.position = stuck._prop.position + Vector2(size.x + 14.0, size.y - 30.0)
	level.add_child(wall)
	await suite.physics_frames(2)
	for i in 12:
		stuck.struck(middle, ALONG)
	suite.check(stuck._fall.side == 0.0, "a cabinet beside a wall only rocks")
	stuck._prop.free()
	wall.free()

	var board_size := Vector2(24.0, 36.0)
	var sign := _place(level, _prop(PackedStringArray(["unhook"]), board_size), Vector2(enemy.global_position.x - 110.0, floor_y - 110.0))
	await suite.physics_frames(2)
	for i in 4:
		sign.struck(sign._prop.to_global(Vector2(20.0, 18.0)), ALONG)
	await tree.create_timer(0.8).timeout
	suite.check(sign._fall.side == 1.0 and not sign._fall.down and sign._prop.rotation > 0.2, "a sign first drops on the side that was hit and hangs from the other")
	for i in 4:
		sign.struck(sign._prop.to_global(Vector2(12.0, 18.0)), ALONG)
	await tree.create_timer(1.2).timeout
	var center := sign._prop.to_global(board_size * 0.5)
	suite.check(sign._fall.down and absf(center.y + board_size.x * 0.5 - floor_y) < 1.0, "hit again, it comes down and lies on the ground")
	sign._prop.free()


## 紙、葉子、水、熱氣、小東西、有電的：打了看得到，隔一下才再來一次，東西最後回到原位。
static func _check_small_reactions(suite: TestSuite, level: Level, at: Vector2) -> void:
	for kind: StringName in [&"paper", &"plant", &"liquid", &"oil"]:
		var thing := _place(level, _prop(PackedStringArray([kind])), at)
		var pool := DebrisPool.near(thing._prop)
		pool._alive.fill(0)
		pool._active = 0
		PropImpact._chip_ready_at = 0
		thing.struck(at + Vector2(12.0, 15.0), ALONG, false)
		suite.check(pool.active_count() > 0, "%s: something comes off when it is hit" % kind)
		var first := pool.active_count()
		thing.struck(at + Vector2(12.0, 15.0), ALONG, false)
		suite.check(pool.active_count() <= first + (2 if kind == &"paper" else 0), "%s: a burst of fire does not make it rain (%d)" % [kind, pool.active_count()])
		thing._prop.free()
	var pool := DebrisPool.near(level.player)
	pool._alive.fill(0)
	pool._active = 0
	pool.spawn(at, Vector2(60.0, -90.0), at.y + 50.0, 5.0, Color.WHITE, DebrisPool.Look.SHEET)
	pool.spawn(at, Vector2(60.0, -90.0), at.y + 50.0, 1.0, Color.WHITE, DebrisPool.Look.DROP)
	await suite.runner.get_tree().create_timer(0.75).timeout
	suite.check(pool.active_count() == 1, "a drop is gone when it lands, a sheet of paper is still in the air")
	var cup := PropNode.new()
	cup.setup(_prop(PackedStringArray(["loose", "surge", "vapor", "hot"]), Vector2(14.0, 14.0)), at, false, true)
	level.add_child(cup)
	var part := PropImpact.attach(cup, false)
	part.struck(at + Vector2(7.0, 7.0), ALONG, false)
	await _until(suite, func() -> bool: return cup.position.y < at.y - 0.5)
	suite.check(cup.position.y < at.y - 0.5, "a small thing jumps when it is hit")
	await _until(suite, func() -> bool: return part._hop == null or not part._hop.is_running())
	suite.check(cup.position.is_equal_approx(at) and is_zero_approx(cup.rotation), "and lands exactly where it stood")
	cup.free()


## 設施（電話亭、鎖住的閘門、升降平台）打了有反應，功能不受影響。
static func _check_facilities(suite: TestSuite, level: Level, enemy: Enemy) -> void:
	var at := enemy.global_position + Vector2(80.0, 0.0)
	var booth := Checkpoint.new()
	booth.position = at
	level._entities.add_child(booth)
	var look := booth.get_node("StruckLook") as StruckLook
	var area := look.get_node("HitArea")
	SwayKick.touch(area, at + Vector2(0.0, -30.0), ALONG, true, false)
	suite.check(look.marks() == 1 and booth._swing > 0.0, "a shot marks the phone booth and swings the handset")
	SwayKick.touch(area, at + Vector2(0.0, -60.0), ALONG, true, false)
	suite.check(look.marks() == 1, "pellets of one shot count once")
	suite.check(not booth.activated, "shooting the booth does not use it")
	booth.free()
	var data := MechanismData.new()
	data.size_tiles = Vector2i(1, 4)
	var gate := Gate.new()
	gate.configure(data, Vector2i.ZERO, 16)
	gate.position = at
	level._entities.add_child(gate)
	look = gate.get_node("StruckLook") as StruckLook
	var hits := [0]
	look.struck.connect(func(_at: Vector2, _along: Vector2) -> void: hits[0] += 1)
	look.grazed(at + Vector2(0.0, -20.0), ALONG, false)
	suite.check(hits[0] == 0, "a bullet reaches a gate as a wall, not twice")
	look.grazed(at + Vector2(0.0, -20.0), ALONG, true)
	suite.check(hits[0] == 1, "a blade rattles a closed gate")
	gate.open(true)
	look._ready_at = 0
	look.grazed(at + Vector2(0.0, -20.0), ALONG, true)
	suite.check(hits[0] == 1, "an open gate has nothing to hit")
	gate.free()
	var lift := Lift.new()
	data.size_tiles = Vector2i(2, 1)
	lift.configure(data, Vector2i.ZERO, 16)
	lift.position = at
	level._entities.add_child(lift)
	look = lift.get_node("StruckLook") as StruckLook
	look.grazed(at + Vector2(0.0, 3.0), ALONG, false)
	await _until(suite, func() -> bool: return lift._art.offset.y != 0.0)
	suite.check(lift._art.offset.y != 0.0 or Settings.get_reduce_ui_motion(), "a shot jolts the lift deck")
	await _until(suite, func() -> bool: return not look.is_processing())
	suite.check(lift._art.offset.is_zero_approx(), "and it settles where it was")
	lift.free()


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
