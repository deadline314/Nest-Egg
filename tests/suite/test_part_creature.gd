class_name PartCreatureSuite
extends TestSuite
## 零件式生物（PartCreature，NE-99／NE-100）：每份資料都建得起來、各狀態外觀不同且沒有 NaN、每格移動量有限、
## 壞資料不會崩潰（缺貼圖、缺父零件、不存在的狀態）、有 show 的狀態只顯示指定零件、瞄準與槍口跟著轉。

const CREATURES: Array[String] = ["drone", "searchlight_drone", "repair_drone", "bomber", "shock_hound", "turret", "mimic", "watchdog"]
const DT := 1.0 / 60.0
const MAX_STEP := 6.0


func run() -> void:
	_test_all_build_and_states()
	_test_smooth_motion()
	_test_hound_leaps_with_its_legs()
	_test_show_and_aim()
	_test_optional_lighting()
	_test_hit_flash_brightness()
	_test_bad_data_is_safe()


func _test_optional_lighting() -> void:
	var source := LightingProfile.new()
	var enabled := LightingProfile.new()
	enabled.creature_floor = 0.6
	var mixed := LightingProfile.new()
	check(source.creature_floor == 0.0, "old profiles leave creature lighting disabled")
	LightingProfile.blend_into(mixed, source, enabled, 0.5)
	check(is_equal_approx(mixed.creature_floor, 0.3), "optional creature floor follows real zone interpolation")
	var creature := _make("drone")
	var originals: Array[Dictionary] = []
	for part in creature._parts:
		var sprite: Sprite2D = part.sprite
		originals.append({"material": sprite.material, "tint": sprite.self_modulate, "texture": sprite.texture})
	creature.set_lighting(0.0, 0.5)
	check(creature._light_material == null, "default zero allocates no material")
	for i in creature._parts.size():
		var sprite: Sprite2D = creature._parts[i].sprite
		check(sprite.material == originals[i].material and sprite.self_modulate == originals[i].tint,
			"default zero preserves material and authored tint: %d" % i)
	creature.set_lighting(2.4, 0.608)
	var cached := creature._light_material
	check(cached != null and cached.shader == PartCreature.LIGHT_SHADER, "enabled creatures use existing normal-aware capped lighting")
	for tick in 120: creature.set_lighting(2.4, 0.608)
	check(creature._light_material == cached, "unchanged frames retain one instance material")
	creature.flash()
	var flash := creature.modulate
	creature.set_lighting(3.0, 0.4)
	check(creature.modulate == flash and creature._flash_left > 0.0, "lighting keeps the authored flash and parent tint")
	var sprite: Sprite2D = creature._parts[0].sprite
	var foreign := ShaderMaterial.new()
	foreign.shader = preload("res://art/shaders/dissolve.gdshader")
	var effect_tint := Color(1, 0.2, 0.1, 0.6)
	sprite.material = foreign
	sprite.self_modulate = effect_tint
	creature.set_lighting(4.0, 0.32)
	check(sprite.material == foreign and sprite.self_modulate == effect_tint, "foreign dissolve and tint keep ownership")
	sprite.material = originals[0].material
	sprite.self_modulate = originals[0].tint
	creature.set_lighting(4.0, 0.32)
	check(sprite.material == cached and sprite.self_modulate.r > effect_tint.r, "effect release resumes lighting without a zone change")
	var last_lit := sprite.self_modulate
	sprite.material = foreign
	creature.set_lighting(0.0, 0.5)
	check(sprite.material == foreign and sprite.self_modulate == last_lit, "area exit leaves active dissolve untouched")
	sprite.material = originals[0].material
	creature.set_lighting(0.0, 0.5)
	check(not creature._lighting_pending, "deferred area-exit restoration finishes after dissolve")
	for i in creature._parts.size():
		var part: Sprite2D = creature._parts[i].sprite
		check(part.material == originals[i].material and part.self_modulate == originals[i].tint and part.texture == originals[i].texture,
			"area round trip restores exact material, tint and normal texture: %d" % i)
	creature.queue_free()


func _test_hit_flash_brightness() -> void:
	var watchdog := _make("watchdog")
	var drone := _make("drone")
	var previous := Settings.get_reduce_flashes()
	Settings.set_reduce_flashes(false)
	watchdog.flash()
	drone.flash()
	check(is_equal_approx(watchdog.modulate.r, 1.12), "the pale watchdog armor uses its authored flash brightness")
	check(is_equal_approx(drone.modulate.r, PartCreature.FLASH_BRIGHTNESS), "a creature without an override keeps normal flash brightness")
	Settings.set_reduce_flashes(true)
	watchdog.flash()
	drone.flash()
	check(is_equal_approx(watchdog.modulate.r, 1.03)
		and is_equal_approx(drone.modulate.r, lerpf(1.0, PartCreature.FLASH_BRIGHTNESS, Settings.flash_scale())),
		"the reduced flash setting dims authored and default creature flashes")
	watchdog._update_flash(0.1)
	check(watchdog.modulate == Color.WHITE, "after the flash the creature restores its original tint")
	Settings.set_reduce_flashes(previous)
	watchdog.queue_free()
	drone.queue_free()


func _make(id: String) -> PartCreature:
	var creature := PartCreature.new()
	runner.get_tree().root.add_child(creature)
	check(creature.setup(id), "part creature builds: %s" % id)
	return creature


func _snapshot(creature: PartCreature) -> PackedVector2Array:
	var points := PackedVector2Array()
	for part_name in creature.part_names():
		points.append(creature.joint_of(part_name).global_position)
		points.append(Vector2(creature.joint_of(part_name).global_rotation, creature.joint_of(part_name).visible as float))
	return points


func _test_all_build_and_states() -> void:
	for id in CREATURES:
		var data := RigLibrary.load_json(PartCreature.PATH % id)
		var states: Array = (data.get("states", {}) as Dictionary).keys()
		check(states.size() >= 2, "%s has states" % id)
		var creature := _make(id)
		var looks: Dictionary = {}
		for state in states:
			for i in 90:
				creature.animate(DT, StringName(state), Vector2(60.0, 0.0), 1, 0.0)
			var snap := _snapshot(creature)
			var finite := true
			for p in snap:
				finite = finite and is_finite(p.x) and is_finite(p.y)
			check(finite, "%s/%s finite" % [id, state])
			looks[str(snap)] = true
		check(looks.size() >= maxi(2, states.size() - 2), "%s states look different (%d of %d)" % [id, looks.size(), states.size()])
		creature.queue_free()


func _test_smooth_motion() -> void:
	for id in CREATURES:
		var data := RigLibrary.load_json(PartCreature.PATH % id)
		var states: Array = (data.get("states", {}) as Dictionary).keys()
		var creature := _make(id)
		var last := _snapshot(creature)
		var worst := 0.0
		for n in 240:
			creature.animate(DT, StringName(states[(n / 20) % states.size()]), Vector2(70.0, 0.0), 1, 0.0)
			var now := _snapshot(creature)
			for i in range(0, now.size(), 2):
				worst = maxf(worst, now[i].distance_to(last[i]))
			last = now
		check(worst <= MAX_STEP, "%s moves smoothly (max step %.2f px)" % [id, worst])
		creature.queue_free()


func _test_hound_leaps_with_its_legs() -> void:
	var hound := _make("shock_hound")
	var dt := 1.0 / 60.0
	for i in 60:
		hound.animate(dt, &"growl", Vector2.ZERO, 1)
	var ground := _paw(hound, "rear").y
	var crouched := _reach(hound, "rear")
	var lifted := 0.0
	for i in 9:
		hound.animate(dt, &"spring", Vector2.ZERO, 1)
		lifted = maxf(lifted, ground - _paw(hound, "rear").y)
	check(lifted < 0.6, "the hound's hind paws stay on the ground while the legs push (%.2f px up)" % lifted)
	check(_reach(hound, "rear") > crouched + 0.12 and ground - _paw(hound, "front").y > 3.0, "it leaves the ground with the hind legs stretched and the front paws up (%.2f, crouched %.2f)" % [_reach(hound, "rear"), crouched])
	for i in 25:
		hound.animate(dt, &"pounce", Vector2(240.0, -190.0 + 900.0 * i * dt), 1)
	var speed := 240.0
	var travelled := 0.0
	var stood := INF
	var slid := 0.0
	var landed := {}
	for i in 40:
		travelled += speed * dt
		hound.animate(dt, &"recover", Vector2(speed, 0.0), 1)
		speed = maxf(0.0, speed - 2800.0 * dt)
		for group: String in ["front", "rear"]:
			if not landed.has(group) and ground - _paw(hound, group).y < 0.6:
				landed[group] = i
		if landed.has("front") and i > 8:
			stood = travelled + _paw(hound, "front").x if stood == INF else stood
			slid = maxf(slid, absf(travelled + _paw(hound, "front").x - stood))
	check(int(landed.get("front", 99)) < int(landed.get("rear", 99)) and landed.has("rear"), "the front paws land first, the hind paws follow (%s)" % landed)
	check(slid < 0.8, "the front paws hold the spot they landed on (%.2f px)" % slid)
	hound.queue_free()


func _paw(creature: PartCreature, group: String) -> Vector2:
	return (creature._motion._to_host(_leg_joint(creature, group, "foot")) as Transform2D).origin


## 腿伸直了幾成：髖到腳的距離除以整條腿的長度。
func _reach(creature: PartCreature, group: String) -> float:
	var length := 0.0
	var joint := _leg_joint(creature, group, "foot")
	var top := _leg_joint(creature, group, "upper")
	while joint != top:
		length += joint.position.length()
		joint = joint.get_parent() as Node2D
	return (creature._motion._to_host(top) as Transform2D).origin.distance_to(_paw(creature, group)) / length


func _leg_joint(creature: PartCreature, group: String, key: String) -> Node2D:
	for leg: Dictionary in creature._motion._legs:
		if leg["group"] == group:
			return creature._motion._joint(leg[key])
	return null


func _test_show_and_aim() -> void:
	var mimic := _make("mimic")
	for i in 60:
		mimic.animate(DT, &"idle")
	check(mimic.joint_of("closed").visible and not mimic.joint_of("open").visible, "mimic idle shows only the closed crate")
	for i in 60:
		mimic.animate(DT, &"exposed")
	check(not mimic.joint_of("closed").visible and mimic.joint_of("open").visible, "mimic exposed shows only the open crate")
	mimic.queue_free()
	var turret := _make("turret")
	for i in 5:
		turret.animate(DT, &"track", Vector2.ZERO, 1, 0.0)
	var level := turret.muzzle_global("barrel")
	for i in 5:
		turret.animate(DT, &"track", Vector2.ZERO, 1, -0.6)
	var raised := turret.muzzle_global("barrel")
	check(raised.y < level.y - 4.0, "turret muzzle rises with aim")
	turret.kick()
	turret.animate(DT, &"track", Vector2.ZERO, 1, 0.0)
	check(turret.muzzle_global("barrel").distance_to(level) > 0.5, "turret barrel recoils when kicked")
	turret.queue_free()


func _test_bad_data_is_safe() -> void:
	var missing := PartCreature.new()
	runner.get_tree().root.add_child(missing)
	check(not missing.setup("no_such_creature"), "missing creature data returns false")
	missing.animate(DT, &"idle")
	missing.queue_free()
	var drone := _make("drone")
	for i in 10:
		drone.animate(DT, &"no_such_state", Vector2.ZERO, -1, 0.0)
	check(is_finite(drone.joint_of("body").position.x), "unknown state falls back safely")
	drone.queue_free()
