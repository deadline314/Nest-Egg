class_name MeleeWeaponsSuite
extends EnemySuiteBase
## 近戰武器（NE-117）：武器是資料（.tres 指向 data/melee/<id>.json）；判定只在出招區間、同一目標只算一次、
## 距離與死角、電量消耗與充電、任兩把有取捨、武器欄與背包能顯示、既有槍械不受影響。

const WEAPONS: Array[String] = ["melee_dagger", "melee_blade", "melee_maul", "melee_glaive", "melee_whip"]

## 已經有閃避接攻擊與空中招的武器。
const LINKED_WEAPONS: Array[String] = ["melee_blade", "melee_dagger", "melee_maul", "melee_glaive", "melee_whip"]

# Observe the real process-mode transition. A short stop can begin and
# end between physics_frame samples when a host frame runs long.
class GuardHitstopObserver extends Node:
	var started := false
	var released := false

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DISABLED and Fx.is_frozen(get_parent()):
			started = true
		elif what == NOTIFICATION_ENABLED and started:
			released = true


class ReleasePoseObserver extends Node:
	var player: Player
	var frames: Array[Dictionary] = []
	var active_ticks := 0
	func _physics_process(_delta: float) -> void:
		if player.melee.hold_mode != "sustain":
			return
		if player.melee.phase == MeleeModule.Phase.ACTIVE:
			active_ticks += 1
		frames.append({"tick":Engine.get_physics_frames(), "phase":player.melee.phase, "progress":player.melee.pose_progress(), "visible":player._visual._input.action_t})


func run() -> void:
	_test_growth_contract()
	_test_data()
	_test_maul_drawing()
	_test_balance()
	_test_step_counts()
	_test_attack_poses()
	_test_loadout()
	await _test_reflective_held_materials()
	_test_sweep_bounds()
	await _test_reach_and_dead_zone()
	await _test_stops_in_body()
	await _test_bodies_apart()
	await _test_single_hit_and_windows()
	await _test_charge()
	await _test_ui()
	await _test_gun_unchanged()
	await _test_real_shot_preflight()
	await _test_interruptions()
	await _test_blocked_contact()
	await _test_held_input()
	await _test_sustain_release_pose()
	await _test_late_target_hitstop()
	await _test_combo_flow()
	await _test_material_grip()
	await _test_optional_tails()
	await _test_frozen_paid_tail_refusal()
	await _test_command_paths()
	await _test_refusals_and_extra_interruptions()
	await _test_paid_cancels_and_facing()
	await _test_weapon_guard_transition()
	await _test_guard_with_weapon()
	await _test_maul_guard()
	await _test_glaive_guard()
	await _test_dagger_slip()
	await _test_dagger_guard()
	await _test_blade_guard()
	await _test_whip_guard()
	await _test_whip_catch()
	await _test_tail_contacts()
	await _test_whiff_and_reduced_feedback()
	await _test_multi_target_hitstop()
	_test_link_data()
	await _test_dash_and_air_links()
	await _test_evade_windows()
	await _test_elbow_after_spin()
	await _test_lunge_room()
	await _test_dagger_combo()
	await _test_motion_quality()
	AimInput.using_gamepad = false


func _test_sweep_bounds() -> void:
	var box := Hurtbox.new()
	runner.add_child(box)
	box.setup(Combat.Team.ENEMY, null, Vector2(8, 4))
	var sweep = preload("res://core/melee_contact_sweep.gd").new()
	sweep._valid = true
	sweep.previous = PackedVector2Array([Vector2(-12, -1), Vector2(-12, 1), Vector2(-12, 0)])
	sweep.current = PackedVector2Array([Vector2(12, -1), Vector2(12, 1), Vector2(12, 0)])
	var crossed: Vector2 = sweep.contact(box)
	check(crossed.is_finite() and box.contains_point(crossed), "a weapon passing through a target between frames still hits")
	check(not (sweep.contact(box, 0.0, 0.1) as Vector2).is_finite()
			and not (sweep.contact(box, 0.9, 1.0) as Vector2).is_finite(), "clipped attack windows exclude both false endpoints")
	var edge := Vector2(4, 2)
	sweep.current.fill(edge)
	sweep.previous.fill(edge)
	check(sweep.contact(box) == edge, "an exact contact at the corner remains inclusive")
	box.transform = Transform2D(0.4, Vector2(-1.1, 0.8), -0.25, Vector2(57, -18))
	var center := box.center()
	sweep.current.fill(center)
	sweep.previous.fill(center)
	check(sweep.contact(box) == center, "moved, mirrored and skewed parts are checked in their current position")
	box.transform = Transform2D(Vector2.RIGHT, Vector2(1.0, 0.00000001), Vector2.ZERO)
	check(not box.contact_bounds().has_area(), "near-singular bounds defer to the detailed contact calculation")
	box.remove_child(box._shape_node)
	box._shape_node.free()
	box._shape_node = null
	check(not (sweep.contact(box) as Vector2).is_finite(), "a lost collision shape fails safely")
	box.queue_free()


## id 後面接「:招式組」就是換成那一組招式的同一把武器（重鑄過的）。
func _weapon(id: String) -> WeaponData:
	var weapon := load("res://data/weapons/melee/%s.tres" % id.get_slice(":", 0)) as WeaponData
	if id.contains(":"):
		weapon = weapon.duplicate() as WeaponData
		weapon.melee_profile = id.get_slice(":", 1)
	return weapon


## Public releases at different moments must start recovery at the pose
## actually drawn, rather than teleporting to the end of the active path.
func _test_sustain_release_pose() -> void:
	await open_level(10.0)
	var player := level.player
	for side in [-1, 1]:
		for release_tick in [30, 45, 60]:
			player._interrupt_melee()
			player.loadout.reset(_weapon("melee_glaive"))
			player._melee_cooldown_left = 0.0
			place_player(10.0)
			player.facing = side
			player.aim_dir = Vector2(side, 0)
			AimInput.using_gamepad = true
			AimInput._last_stick_dir = Vector2(side, 0)
			var observer := ReleasePoseObserver.new()
			observer.player = player
			observer.process_physics_priority = 100000
			runner.add_child(observer)
			PadInput.press(&"melee")
			for guard in 240:
				await physics_frames(1)
				if observer.active_ticks >= release_tick:
					break
			var active_duration := float(player.melee.attack.get("active", 1.0))
			PadInput.release(&"melee")
			await physics_frames(30)
			var transitions := 0
			var continuous := true
			var frames := observer.frames
			for i in range(1, frames.size()):
				var a: Dictionary = frames[i-1]
				var b: Dictionary = frames[i]
				if a.phase == MeleeModule.Phase.ACTIVE and b.phase == MeleeModule.Phase.RECOVERY:
					transitions += 1
					var step := 1.0 / 60.0 * (MeleeModule.POSE_RECOVERY_FROM-MeleeModule.POSE_ACTIVE_FROM) / active_duration
					continuous = continuous and absf(float(b.progress)-float(b.visible)) < 0.00001 and absf(float(b.progress)-float(a.progress)) <= step+0.0001
			check(observer.active_ticks >= release_tick and transitions == 1 and continuous,
					"releasing the real held glaive at tick %d preserves the last published pose (side %d)" % [release_tick, side])
			observer.queue_free()
			await physics_frames(2)
	AimInput.using_gamepad = false
	await end_level(level)


func _test_maul_drawing() -> void:
	var weapon := _weapon("melee_maul")
	var grip_offset := Vector2.ZERO
	for part: Dictionary in RigLibrary.character("rin").get("parts", []):
		if part.get("name") == "hand_front":
			grip_offset = RigLibrary.vec2(part.get("grip_offset"))
	var shaft_reaches_head := false
	var grip_crosses_authored_palm := false
	var head_materials: Array[Color] = []
	for segment in MeleeArt.segments(weapon):
		var a: Vector2 = segment.a
		var b: Vector2 = segment.b
		if segment.c == MeleeArt.STEEL and is_zero_approx(a.y) and is_zero_approx(b.y):
			shaft_reaches_head = a.x <= 0.0 and b.x >= weapon.melee_length * 0.82
		if segment.c == MeleeArt.GRIP:
			grip_crosses_authored_palm = a.x < grip_offset.x and b.x > grip_offset.x
		if not segment.glow and minf(a.x, b.x) > weapon.melee_length * 0.73 and not head_materials.has(segment.c):
			head_materials.append(segment.c)
	check(shaft_reaches_head, "the maul shaft visibly extends into the head instead of barely meeting its edge")
	check(grip_crosses_authored_palm, "the maul grip runs across the authored palm position, not only behind the wrist")
	check(head_materials.size() >= 3, "the maul head has separate non-emissive body, bevel and hydraulic detail")
	print("NE236_MAUL_DRAWING ", JSON.stringify({"shaft_reaches_head":shaft_reaches_head, "grip_crosses_authored_palm":grip_crosses_authored_palm, "head_materials":head_materials.size()}))


func _test_data() -> void:
	for id in WEAPONS:
		var weapon := _weapon(id)
		check(weapon != null and weapon.is_melee() and weapon.is_valid(), "%s is a valid melee weapon" % id)
		if weapon == null:
			continue
		var errors := MeleeData.set_of(weapon).validate()
		check(errors.is_empty(), "%s melee data has no errors: %s" % [id, ", ".join(errors)])
		check(not weapon.description.is_empty() and not weapon.short_name.is_empty(), "%s has a one-line description" % id)
		check(WeaponSounds.name_for(weapon.id, &"empty") != &"", "%s falls back to the default empty-click sound" % id)
		check(WeaponSystem.fire(weapon, Vector2.ZERO, Vector2.RIGHT, Combat.Team.PLAYER) == 0, "%s fires no bullets" % id)
	var bad := WeaponData.new()
	bad.melee_profile = "test_no_such_attack"
	var fallback := MeleeData.set_of(bad).attack("whatever")
	check(float(fallback["windup"]) > 0.0, "a missing profile falls back to safe defaults instead of crashing")


## 速度、威力、距離、衝擊力四軸：任兩把都要各有勝負，沒有哪一把全面勝過其他。
func _test_balance() -> void:
	var stats: Dictionary = {}
	for id in WEAPONS:
		var set := MeleeData.set_of(_weapon(id))
		var first := set.attack(str(set.combo()[0]))
		var impact := 0.0
		for attack_id: Variant in set.combo():
			impact = maxf(impact, float(set.attack(str(attack_id))["impact"]))
		stats[id] = {"speed": -float(first["windup"]), "dps": set.damage_per_second(), "reach": set.max_range(), "impact": impact}
	for a in WEAPONS:
		for b in WEAPONS:
			if a >= b:
				continue
			var a_wins := 0
			var b_wins := 0
			for axis: String in ["speed", "dps", "reach", "impact"]:
				if float(stats[a][axis]) > float(stats[b][axis]):
					a_wins += 1
				elif float(stats[a][axis]) < float(stats[b][axis]):
					b_wins += 1
			check(a_wins > 0 and b_wins > 0, "%s and %s trade off (wins %d vs %d)" % [a, b, a_wins, b_wins])
	check(float(stats["melee_dagger"]["speed"]) > float(stats["melee_blade"]["speed"]), "the dagger starts swinging fastest")
	check(float(stats["melee_whip"]["reach"]) > float(stats["melee_glaive"]["reach"]) and float(stats["melee_glaive"]["reach"]) > float(stats["melee_blade"]["reach"]), "whip reaches farther than the glaive, glaive farther than the blade")
	check(float(stats["melee_maul"]["impact"]) > float(stats["melee_blade"]["impact"]), "the maul hits hardest")
	var stagger := MeleeData.set_of(_weapon("melee_maul")).attack("smash")
	check(int(stagger["stagger"]) >= 3 and float(stagger["impact"]) >= 9.0, "the maul can stagger enemies (impact tier)")


func _test_loadout() -> void:
	var loadout := Loadout.new()
	loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	loadout.equip(_weapon("melee_blade"))
	loadout.equip(_weapon("melee_whip"))
	check(loadout.weapon_in(1).id == &"melee_blade" and loadout.active_weapon().id == &"melee_whip", "melee weapons are picked up and equipped like guns")
	loadout.select(1)
	check(loadout.active_weapon().id == &"melee_blade", "a melee weapon can be switched to")
	var restored := Loadout.new()
	restored.restore(loadout.snapshot(), load("res://data/weapons/pistol.tres") as WeaponData)
	check(restored.find_slot(&"melee_whip") >= 0 and restored.active_weapon().id == &"melee_blade", "the loadout snapshot keeps melee weapons")


## 瞄準方向固定（模擬手把右搖桿），不受測試環境的滑鼠位置影響。
## 會轉圈的招式收完、站著不動：畫出來的手肘就在姿勢算出來的地方，不留著轉圈的擺法折到背後；槍套不換腿（NE-653）。
func _test_elbow_after_spin() -> void:
	for id in WEAPONS:
		var moves := MeleeData.set_of(_weapon(id))
		for move: String in moves.combo().filter(func(key: String) -> bool: return moves.live_attack(key).has("spin")):
			for face in [1, -1]:
				await open_level(10.0)
				var player := _arm(id)
				_aim(player, Vector2(face, 0.0))
				await physics_frames(12)
				check(player._start_melee_attack(false), "%s 出得了招" % id)
				player.melee.attack = moves.live_attack(move)
				var turn := player._visual.rig.turn
				var strayed := 0
				for i in 240:
					await physics_frames(1)
					if turn.is_spinning() and cos(turn._angle[RigTurn.Group.HIP]) > 0.0:
						strayed += int(not turn._holster.is_empty() and turn._holster[0].transform != turn._holster_rest[0])
					if not player.melee.is_active():
						break
				check(strayed == 0, "%s %s 轉回來之後槍套還在原本那條腿上（%d 格掛錯）" % [id, move, strayed])
				await physics_frames(30)
				var rig := player._visual.rig
				for side: StringName in [&"front", &"back"]:
					var elbow := StringName("arm_%s_lower" % side)
					var off := rig.to_local(rig.bone(elbow).global_position).distance_to((rig.animator as HumanoidAnimator).bone_pos(elbow))
					var out := ElbowChecks.excess(rig, side)
					check(off < 1.0 and out <= 0.0, "%s %s 朝%s 收招後站著，%s手肘離姿勢 %.1f 像素、露出背後 %.2f" % [id, move, "右" if face > 0 else "左", "前" if side == &"front" else "後", off, out])
				await end_level(level)


func _aim(player: Player, dir: Vector2) -> void:
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = dir.normalized()
	player.aim_dir = dir.normalized()
	player.facing = 1 if dir.x >= 0.0 else -1


func _arm(weapon_id: String) -> Player:
	var player := level.player
	player.loadout.equip(_weapon(weapon_id))
	_aim(player, Vector2.RIGHT)
	player._melee_cooldown_left = 0.0
	return player


func _test_reflective_held_materials() -> void:
	await open_level(10.0)
	for id in WEAPONS:
		var player := _arm(id)
		for facing: int in [1, -1]:
			_aim(player, Vector2(facing, 0))
			await physics_frames(4)
			var rig := player._visual.rig
			var held := player._visual.melee_held()
			var base := held.get_node("ReflectiveBase") as Sprite2D
			var art := MeleeArt.art(_weapon(id))
			check(held.is_visible_in_tree() and base.texture == art["lit_texture"] and base.material == rig._light_material,
				"lighting: %s/%d held base uses actual hand material and lit texture" % [id, facing])
			check(held.material == LightKit.emissive_material() and base.show_behind_parent,
				"lighting: %s/%d glow stays separate and above the reflective base" % [id, facing])
			check(base.global_position.distance_to(held._origin) < 0.001
				and (base.global_transform.basis_xform(Vector2(base.texture.get_width(), 0)) - held._direction * (art["size"] as Vector2).x * held._shortened).length() < 0.001,
				"lighting: %s/%d splitting passes preserves true grip and blade direction/length" % [id, facing])
			var material := base.material
			await physics_frames(2)
			check(base.material == material and rig._attachments.size() == 2, "lighting: swapping weapons reuses the same two bindings (the base and the part inside a body)")
	await end_level(level)


## 輕型接得最快、重型較慢（NE-236、NE-653）：起手最快的武器，連段裡平均一下最短；單擊最重的段數不比它多。段數含付費尾招。
func _test_step_counts() -> void:
	var steps: Dictionary = {}
	var pace: Dictionary = {}
	var windup: Dictionary = {}
	var impact: Dictionary = {}
	for id in WEAPONS:
		var set := MeleeData.set_of(_weapon(id))
		steps[id] = set.combo(true).size()
		windup[id] = float(set.attack(str(set.combo()[0]))["windup"])
		var heaviest := 0.0
		for attack_id: Variant in set.combo(true):
			heaviest = maxf(heaviest, float(set.attack(str(attack_id), str(attack_id) == set.extension_attack()).get("impact", 0.0)))
		impact[id] = heaviest
		var seconds := 0.0
		for attack_id: Variant in set.combo():
			var move := set.attack(str(attack_id))
			seconds += float(move["windup"]) + float(move["active"]) + float(move["cancel_after"])
		pace[id] = seconds / set.combo().size()
	var fastest: String = WEAPONS[0]
	var hardest: String = WEAPONS[0]
	for id in WEAPONS:
		fastest = id if float(windup[id]) < float(windup[fastest]) else fastest
		hardest = id if float(impact[id]) > float(impact[hardest]) else hardest
	for id in WEAPONS:
		check(float(pace[fastest]) <= float(pace[id]), "the fastest weapon (%s) strikes at least as often as %s (every %.2f s vs %.2f s)" % [fastest, id, pace[fastest], pace[id]])
	# 大錘是拖行上撩、整圈橫掃、翻身砸地三招再加尾招（NE-653），靠每一招的時間拉開節奏，不靠招數。
	check(int(steps[hardest]) <= int(steps[fastest]), "the hardest-hitting weapon (%s) has no more steps than the fastest (%d vs %d)" % [hardest, steps[hardest], steps[fastest]])
	check(float(windup[hardest]) >= float(windup[fastest]) * 3.0, "the hardest-hitting weapon (%s) winds up at least three times as long as the fastest (%.2f vs %.2f)" % [hardest, windup[hardest], windup[fastest]])


## 每一招（含付費尾招）都有自己的角色動作，關鍵格對齊招式三段：前搖結束（0.4）、出招結束（0.7）、收招結束（1.0），
## 而且出招前後的姿勢不同（真的有揮出去），不是同一個姿勢停著（NE-237）。
func _test_attack_poses() -> void:
	var actions: Dictionary = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH).get("actions", {})
	for id in WEAPONS:
		var set := MeleeData.set_of(_weapon(id))
		for attack_id: Variant in set.combo(true):
			var attack := set.attack(str(attack_id), str(attack_id) == set.extension_attack())
			var action_id := PlayerVisual.MELEE_ACTION_PREFIX + str(attack.get("pose", ""))
			var action: Dictionary = actions.get(action_id, {})
			# 每一招有自己的姿勢：前搖裡有預備的關鍵格、出招段裡有出手的關鍵格，最後在 1.0 收回；兩格的姿勢不同（NE-488 起不再是固定的 0.4／0.7 樣板）。
			var windup := {}
			var strike := {}
			var ends := false
			for key: Variant in action.get("keys", []):
				var t := float((key as Dictionary).get("t", -1.0))
				if t > 0.0 and t < MeleeModule.POSE_ACTIVE_FROM:
					windup = (key as Dictionary).get("bones", {})
				elif t >= MeleeModule.POSE_ACTIVE_FROM and t <= MeleeModule.POSE_RECOVERY_FROM and strike.is_empty():
					strike = (key as Dictionary).get("bones", {})
				ends = ends or is_equal_approx(t, 1.0)
			check(not windup.is_empty() and not strike.is_empty() and ends and str(windup) != str(strike),
					"%s/%s has its own %s with windup, strike and recovery keys" % [id, attack_id, action_id])


## 揮空不冒充命中、減特效仍讀得出命中（NE-236／NE-237）：每把近戰武器對空揮一次——沒有命中聲、命中標記、頓幀；
## 再把震動關掉、打開「減少閃光」，打到人一樣有命中聲、命中標記與扣血。
func _test_whiff_and_reduced_feedback() -> void:
	var shake_before := Settings.get_feel_scale("shake")
	var flashes_before := Settings.get_reduce_flashes()
	var heard: Array[StringName] = []
	var markers: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	var mark := func(kind: StringName) -> void: markers.append(kind)
	Sfx.sound_played.connect(listen)
	EventBus.hit_marker.connect(mark)
	for id in WEAPONS:
		for reduced: bool in [false, true]:
			Settings.set_feel_scale("shake", 0.0 if reduced else shake_before)
			Settings.set_reduce_flashes(reduced)
			await open_level(10.0)
			var player := _arm(id)
			var set := MeleeData.set_of(_weapon(id))
			var hit_sound := StringName(str((set.attack(str(set.combo()[0])).get("sounds", {}) as Dictionary).get("hit", "melee_hit")))
			await physics_frames(3)
			# 對空揮：前方沒有人。
			heard.clear()
			markers.clear()
			var stops := int(Feel.counters.get("hitstops", 0)) + int(Feel.counters.get("freezes", 0))
			player._try_melee()
			for i in 200:
				if player._melee_phase == Player.MeleePhase.NONE:
					break
				await physics_frames(1)
			var stops_after := int(Feel.counters.get("hitstops", 0)) + int(Feel.counters.get("freezes", 0))
			check(not heard.has(hit_sound) and markers.is_empty() and stops_after == stops,
					"%s whiff fakes no hit (reduced %s): sounds %s markers %s stops %d" % [id, reduced, heard, markers, stops_after - stops])
			# 打到人：命中聲、命中標記、扣血、擊退都在。
			var enemy := _dummy(maxf(24.0, set.max_range() * 0.6))
			await physics_frames(3)
			player._melee_cooldown_left = 0.0
			heard.clear()
			markers.clear()
			var before := enemy.health.current
			var pushed := 0.0
			player._try_melee()
			# 這一下接在剛才那一下後面，是連段的下一段：每一段有自己的命中聲（NE-261），要聽的是這一段的。
			hit_sound = StringName(str((player._melee_attack.get("sounds", {}) as Dictionary).get("hit", hit_sound)))
			for i in 200:
				pushed = maxf(pushed, absf(enemy.velocity.x))
				if player._melee_phase == Player.MeleePhase.NONE:
					break
				await physics_frames(1)
			# 輕擊只閃白不推人（NE-102），所以看命中聲、命中標記與扣血；推開的距離只記錄。
			check(heard.has(hit_sound) and not markers.is_empty() and enemy.health.current < before,
					"%s hit still reads with reduced effects %s: sounds %s markers %s damage %d push %.0f" % [id, reduced, heard, markers, before - enemy.health.current, pushed])
			await end_level(level)
	Sfx.sound_played.disconnect(listen)
	EventBus.hit_marker.disconnect(mark)
	Settings.set_feel_scale("shake", shake_before)
	Settings.set_reduce_flashes(flashes_before)


## 一揮打到好幾個目標，全畫面頓幀最多一次（NE-237）：不會因為目標多就疊出很長的停頓。
func _test_multi_target_hitstop() -> void:
	await open_level(10.0)
	var player := _arm("melee_maul")
	var set := MeleeData.set_of(_weapon("melee_maul"))
	var reach := set.max_range()
	for offset: float in [reach * 0.4, reach * 0.55, reach * 0.7]:
		_dummy(offset)
	await physics_frames(3)
	var hitstops := int(Feel.counters.get("hitstops", 0))
	player._try_melee()
	for i in 200:
		if player._melee_phase == Player.MeleePhase.NONE:
			break
		await physics_frames(1)
	await physics_frames(2)
	var added := int(Feel.counters.get("hitstops", 0)) - hitstops
	check(added <= 1, "one swing through three targets stops the whole screen at most once (%d)" % added)
	await end_level(level)


func _dummy(offset_px: float) -> Enemy:
	var enemy := spawn(GRUNT_PATH, 10.0)
	enemy.position = Vector2(level.player.global_position.x + offset_px, FLOOR_Y)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.health.setup(999, 0.0)
	return enemy


## 揮一次（step = 1 就接到連段第二下）並等到收招結束，回傳目標損失的生命。
func _swing_at(weapon_id: String, offset_px: float, aim := Vector2.RIGHT, step := 0) -> int:
	await open_level(10.0)
	var player := _arm(weapon_id)
	_aim(player, aim)
	var enemy := _dummy(offset_px)
	await physics_frames(3)
	var before := enemy.health.current
	player._try_melee()
	if step > 0:
		# 第一下揮完再接：回傳的是到這一段為止的傷害。
		await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.NONE, 200)
		check(enemy.health.current == before, "%s: the first swing passes a foe %d px away" % [weapon_id, offset_px])
		player._try_melee()
		check(player._melee_index == step, "%s: the next press is step %d" % [weapon_id, step])
	var frames_left := 200
	while player._melee_phase != Player.MeleePhase.NONE and frames_left > 0:
		await physics_frames(1)
		frames_left -= 1
	var lost := before - enemy.health.current
	enemy.queue_free()
	await physics_frames(3)
	await end_level(level)
	return lost


func _test_reach_and_dead_zone() -> void:
	check(await _swing_at("melee_dagger", 80.0) == 0, "the dagger cannot reach 80 px")
	check(await _swing_at("melee_dagger", 14.0) > 0, "the dagger hits at close range")
	check(await _swing_at("melee_glaive", 50.0) > 0, "the glaive hits at 50 px")
	check(await _swing_at("melee_glaive", 14.0) == 0, "the glaive has a dead zone up close")
	check(await _swing_at("melee_glaive", 36.0, Vector2.RIGHT, 1) > 0, "the second glaive swing catches a foe the thrust runs past (36 px)")
	check(await _swing_at("melee_whip", 85.0) > 0, "the whip hits at 85 px")
	check(await _swing_at("melee_whip", 18.0) == 0, "the whip cannot hit at point-blank range")
	check(await _swing_at("melee_blade", 85.0) == 0, "the blade cannot reach 85 px")


## 刺中時尖端停在身體裡面一點點，伸進去的那一截排在那個人後面；刺空、收招之後照原本的樣子（NE-677）。
func _test_stops_in_body() -> void:
	for id: String in ["melee_glaive", "melee_dagger"]:
		await open_level(10.0)
		var player := _arm(id)
		var held := player._visual.melee_held()
		var hand := func() -> Vector2: return player._visual.rig.bone(&"hand_front").global_transform * player._visual.rig.hand_grip_offset(&"hand_front")
		var gaps: Array[Vector2] = []  # 刺空、刺中：尖端離身體中心最遠多少（往前為正）
		for foes: int in [0, 1, 2]:
			player.melee.end(false)
			player.global_position.x = 160.0
			player.velocity = Vector2.ZERO
			await physics_frames(20)
			var victims: Array[Enemy] = []
			for i in foes:
				victims.append(_dummy((50.0 if id == "melee_glaive" else 14.0) + i * 12.0))
			await physics_frames(3)
			player.melee.cooldown_left = 0.0
			player.melee.try_attack()
			var stuck := 0
			var worst := -INF
			var layered := true
			var farthest := -INF
			var held_on := true
			for tick in 40:
				await physics_frames(1)
				if not player.melee.is_active():
					break
				farthest = maxf(farthest, held.drawn_tip().x - player.global_position.x)
				var buried := held.get_node("Buried") as Sprite2D
				if buried.modulate.a == 0.0:
					continue
				stuck += 1
				var last := victims[-1]
				worst = maxf(worst, held.drawn_tip().x - last.global_position.x)
				for victim in victims:
					layered = layered and buried.z_index < victim.z_index + WorldLayers.CHARACTER_MIN_Z
				held_on = held_on and absf((hand.call() - held.hold().origin).dot(held.blade_direction().orthogonal())) < 0.6
			var name := "%s against %d" % [id, foes]
			gaps.append(Vector2(farthest, worst))
			if foes == 0:
				check(stuck == 0, "stop in body: %s, nothing is hidden when it misses" % name)
				continue
			check(player.melee.landed or stuck > 0, "stop in body: %s, the strike lands" % name)
			check(stuck >= 6, "stop in body: %s, the tip stays in for a moment (%d ticks)" % [name, stuck])
			check(worst < victims[-1].data.body_size.x * 0.5, "stop in body: %s, the tip never comes out of the back (%.1f)" % [name, worst])
			check(layered, "stop in body: %s, the part inside is drawn behind everyone it went into" % name)
			check(held_on, "stop in body: %s, the shaft stays in the front hand" % name)
			for victim in victims:
				check(victim.health.current < 999, "stop in body: %s, everyone in reach is still hurt" % name)
				victim.queue_free()
			await physics_frames(30)
			check((held.get_node("Buried") as Sprite2D).modulate.a == 0.0 and not (held.get_node("ReflectiveBase") as Sprite2D).region_enabled, "stop in body: %s, the whole weapon is back afterwards" % name)
		var heavy := _dummy(50.0 if id == "melee_glaive" else 14.0)
		heavy.data.knockback_scale = 0.05
		heavy.data.move_speed = 0.001
		player.melee.end(false)
		await physics_frames(3)
		var stood := heavy.global_position.x
		player.melee.cooldown_left = 0.0
		player.melee.try_attack()
		await physics_frames(40)
		var moved := heavy.global_position.x - stood
		check(moved > 2.0 and moved < 6.0, "stop in body: %s, someone very heavy still gives a small step (%.1f)" % [id, moved])
		check(gaps[0].x > gaps[1].x, "stop in body: %s, a miss reaches further than a hit (%s)" % [id, gaps])
		# 整個人連手後面都蓋住時，照身體的框算，武器不會整把不見
		var box := heavy.hurtbox
		var from := box.global_position - Vector2(30.0, 0.0)
		var plain := MeleeBite.surface(box, from, Vector2.RIGHT, 60.0)
		box.outline.add_strand(func(out: PackedVector2Array) -> float:
			out.append_array([from - Vector2(30.0, 0.0), from + Vector2(20.0, 0.0)])
			return 4.0)
		var covered := MeleeBite.surface(box, from, Vector2.RIGHT, 60.0)
		check(plain > 0.0 and covered > 0.0 and covered < INF, "stop in body: %s, something loose behind the hand does not hide the weapon (%.1f, %.1f)" % [id, plain, covered])
		await end_level(level)


## 貼著人出刀：被打中的人被頂開，兩個身體不疊在一起；打到的點都在主角前面，不會在她身後。
func _test_bodies_apart() -> void:
	await open_level(10.0)
	var player := _arm("melee_dagger")
	var foe := _dummy(14.0)
	foe.data.move_speed = 0.001
	player.health.grant_invulnerability(9.0, false)  # 貼著敵人本來就會受傷
	var contacts: Array[float] = []
	foe.hurtbox.hit_received.connect(func(info: DamageInfo) -> void: contacts.append(info.contact_point.x - player.global_position.x))
	await physics_frames(3)
	player.melee.try_attack()
	await physics_frames(20)
	var gap := foe.global_position.x - player.global_position.x
	var clear := float(player.melee.attack.get("clear", MeleeModule.BODY_GAP)) + foe.data.body_size.x * 0.5
	check(gap > clear - 2.0, "bodies apart: a stab pushes someone standing on top of her out to the point of the blade (%.1f)" % gap)
	foe.global_position.x = player.global_position.x + 14.0
	contacts.clear()
	player.melee.end(false)
	player.melee.cooldown_left = 0.0
	var slash := player.melee.set_in_use.combo().find("flurry")
	player.melee.index = slash - 1
	player.melee.combo_left = 1.0
	player.melee.try_attack()
	await physics_frames(12)
	check(player.melee.index == slash and not contacts.is_empty() and contacts.min() > 0.0, "bodies apart: the slash that starts behind her lands in front of her (%s)" % [contacts])
	await end_level(level)


func _test_single_hit_and_windows() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	var enemy := _dummy(24.0)
	await physics_frames(3)
	var before := enemy.health.current
	player._try_melee()
	check(enemy.health.current == before, "the wind-up deals no damage")
	var attack: Dictionary = player._melee_attack
	var guard := 0
	while player._melee_phase != Player.MeleePhase.NONE and guard < 120:
		await physics_frames(1)
		guard += 1
	check(before - enemy.health.current == int(attack["damage"]), "a sweeping swing hits the same target only once (%d damage)" % (before - enemy.health.current))
	# 出招區間內才走進範圍的目標也算（持續判定），但出招結束後走進來的不算。
	enemy.queue_free()  # 命中會讓玩家頓幀；第二次揮擊只留下要測的目標
	await physics_frames(2)
	var late := _dummy(120.0)
	await physics_frames(3)
	player._melee_cooldown_left = 0.0
	player._melee_combo_left = 0.0
	player._try_melee()
	while player._melee_phase == Player.MeleePhase.WINDUP:
		await physics_frames(1)
	late.global_position.x = player.global_position.x + 24.0
	var late_contacts: Array[DamageInfo] = []
	var late_phases: Array[int] = []
	var late_contact_valid: Array[bool] = []
	var observe_late := func(info: DamageInfo) -> void:
		late_contacts.append(info)
		late_phases.append(player.melee.phase)
		late_contact_valid.append(info.contact_point.is_finite() and late.hurtbox.contains_point(info.contact_point, 1.0))
	late.hurtbox.hit_received.connect(observe_late)
	while player._melee_phase != Player.MeleePhase.NONE:
		await physics_frames(1)
	check(late_contacts.size() == 1 and late_phases == [MeleeModule.Phase.ACTIVE]
			and late_contact_valid == [true]
			and 999 - late.health.current == int(attack["damage"]),
			"a target stepping in during the active window is hit once at a real visible contact before recovery")
	late.hurtbox.hit_received.disconnect(observe_late)
	var hp_after := late.health.current
	late.global_position.x = player.global_position.x + 20.0
	await physics_frames(6)
	check(late.health.current == hp_after, "nothing is hit after the active window ends")
	late.queue_free()
	await physics_frames(3)
	await end_level(level)


func _test_charge() -> void:
	await open_level(10.0)
	var player := _arm("melee_maul")
	var weapon := player.loadout.active_weapon()
	var swings := 0
	for i in weapon.magazine_size + 2:
		player._melee_cooldown_left = 0.0
		player._melee_combo_left = 0.0
		player._try_melee()
		if player._melee_phase != Player.MeleePhase.NONE:
			swings += 1
		player._end_melee()
		await physics_frames(2)
	check(swings == weapon.magazine_size, "the maul swings %d times then needs charging (swung %d)" % [weapon.magazine_size, swings])
	check(player.loadout.is_reloading(), "an empty charge starts recharging")
	await physics_frames(int(weapon.reload_time * 60.0) + 20)
	check(player.loadout.mag_in(player.loadout.active_slot) == weapon.magazine_size, "the charge is full again after recharging")
	var free := _arm("melee_blade")
	check(not free.loadout.active_weapon().has_magazine(), "a charge-free blade never runs out")
	await physics_frames(3)
	await end_level(level)


func _test_ui() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	player.loadout.equip(_weapon("melee_maul"))
	var bar := WeaponBar.new()
	level.add_child(bar)
	bar.update_from(player.loadout)
	check(bar.row_count() == Loadout.slot_limit() and bar.row_state(1) == AmmoIcons.State.FULL, "the weapon bar shows melee weapons")
	for id in WEAPONS:
		var weapon := _weapon(id)
		check(MeleeArt.item_icon(weapon).get_size() == Vector2(MeleeArt.ITEM_SIZE), "%s has a card icon" % id)
		check(AmmoIcons.for_weapon(weapon).get_size() == Vector2(MeleeArt.AMMO_SIZE), "%s has a weapon-bar icon" % id)
	await _check_purchased_readouts(player)
	bar.queue_free()
	await physics_frames(3)
	await end_level(level)


func _check_purchased_readouts(player: Player) -> void:
	var inventory := level._inventory
	var page := inventory._pages[inventory.page_index(LoadoutPage)] as LoadoutPage
	for id: String in WEAPONS:
		var weapon := _weapon(id)
		var profile := MeleeData.set_of(weapon)
		var upgrade := Progression.find_upgrade(profile.extension_upgrade())
		player.loadout.reset(weapon)
		inventory.open()
		await frames(3)
		check(page._weapon_stats.text.get_slice("\n", 0) == "連段　%d 招" % profile.combo().size(),
				"%s inventory reports the base moves before acquiring the technique" % id)
		inventory.close()
		Progression.add_credits(upgrade.cost)
		check(Progression.buy_upgrade(weapon, upgrade), "%s progression buys the actual optional technique" % id)
		inventory.open()
		await frames(3)
		check(page._weapon_stats.text.get_slice("\n", 0) == "連段　%d 招" % (profile.combo().size() + 1),
				"%s inventory includes its newly available move" % id)
		inventory.close()


func _test_gun_unchanged() -> void:
	await open_level(10.0)
	var player := level.player
	_aim(player, Vector2.RIGHT)
	check(not player.holds_melee_weapon(), "the starting pistol is not a melee weapon")
	var enemy := _dummy(24.0)
	await physics_frames(3)
	var before := enemy.health.current
	player._try_melee()
	var guard := 0
	while player._melee_phase != Player.MeleePhase.NONE and guard < 120:
		await physics_frames(1)
		guard += 1
	check(before - enemy.health.current == int(MeleeData.attack(str(MeleeData.combo()[0]))["damage"]), "the melee key with a gun still uses the default light slash")
	var mag := player.loadout.mag_in(player.loadout.active_slot)
	player._fire_cooldown_left = 0.0
	player._try_fire()
	check(player.loadout.mag_in(player.loadout.active_slot) == mag - 1, "the pistol still fires")
	enemy.queue_free()
	await physics_frames(3)
	await end_level(level)


## 實際裝備與傷害事件：不能把舊招式／buffer 帶到新武器或復原後。
func _test_interruptions() -> void:
	await open_level(10.0)
	var player := _arm("melee_maul")
	player._try_melee()
	player._try_melee()
	player.loadout.select(0)
	check(player._melee_phase == Player.MeleePhase.NONE and player._melee_buffer_left == 0.0 and player._melee_index == -1,
		"switching weapons immediately discards the old melee attack and buffer")
	check(player._melee_cooldown_left > 0.0, "switching cannot erase an unpaid windup/recovery")
	var ammo := player.loadout.mag_in(0)
	player._try_fire()
	check(player.loadout.mag_in(0) == ammo, "switching to a gun cannot bypass unpaid melee recovery")
	player = _arm("melee_blade")
	player._try_melee()
	player._try_melee()
	var incoming := DamageInfo.create(1, Combat.Team.ENEMY, &"test", Vector2.LEFT)
	incoming.ignore_invulnerability = true
	player.health.take_damage(incoming)
	check(player._melee_phase == Player.MeleePhase.NONE and player._melee_buffer_left == 0.0 and player._melee_combo_left == 0.0,
		"ordinary damage immediately interrupts melee and removes the continuation")
	Fx.thaw_all()
	player._melee_cooldown_left = 0.0
	player._try_melee()
	player._try_melee()
	player.health.kill(incoming)
	check(player._melee_phase == Player.MeleePhase.NONE and player._melee_buffer_left == 0.0 and player._melee_index == -1,
		"death immediately clears the attack and its queued input")
	check(not player._try_melee(), "dead players cannot start or buffer melee through the public command")
	await end_level(level)


func _test_blocked_contact() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	var enemy := _dummy(24.0)
	enemy.hurtbox.guard = func(_info: DamageInfo) -> int: return Hurtbox.Guard.BLOCK
	await physics_frames(3)
	var before := enemy.health.current
	var shown := HitFeedback.played_count
	player._try_melee()
	var ticks := 0
	while player._melee_phase != Player.MeleePhase.RECOVERY and ticks < 120:
		await physics_frames(1)
		ticks += 1
	check(HitFeedback.played_count == shown + 1, "a blocked cut rings and sparks once, so she can tell it did not simply miss")
	check(enemy.health.current == before and not player._melee_landed and not player._melee_feedback_done,
		"a blocked contact is not damage, a hit cancel, or melee hit feedback")
	check(player._melee_hit_ids.size() == 1, "a blocked target is contacted only once per swing")
	await end_level(level)


## action_press 是輪詢路徑合成輸入，並非實體手把；兩個近戰按鍵的 hold 規則相同。
func _test_held_input() -> void:
	for id in WEAPONS:
		for action: StringName in [&"melee", &"shoot"]:
			await open_level(10.0)
			var player := _arm(id)
			Progression.add_credits(1000)
			Progression.buy_upgrade(player.loadout.active_weapon(), Progression.find_upgrade(MeleeData.set_of(player.loadout.active_weapon()).extension_upgrade()))
			var offset := 50.0 if id == "melee_glaive" else 72.0 if id == "melee_whip" else 20.0
			var enemy := _dummy(offset)
			await physics_frames(3)
			PadInput.press(action)
			var advanced := false
			var starts := 0
			var previous_phase := Player.MeleePhase.NONE
			for tick in 180:
				enemy.global_position.x = player.global_position.x + offset
				await physics_frames(1)
				advanced = advanced or player._melee_index > 0 and not player.melee.attack.get("yank", false)  # 鞭子按太久會自己拉，那是長按的後半
				if player._melee_phase == Player.MeleePhase.WINDUP and previous_phase != Player.MeleePhase.WINDUP:
					starts += 1
				previous_phase = player._melee_phase
			PadInput.release(action)
			check(enemy.health.current < 999, "%s hold %s includes real landed contacts" % [id, action])
			check(not advanced, "%s holding %s never selects an unrequested later/heavy attack" % [id, action])
			check(starts > 1, "%s holding %s repeats the short first attack after full recovery" % [id, action])
			await end_level(level)


## 第三物件必須真的持續跑 physics，不能只檢查它不在 freeze 名單。
class PhysicsPulse extends Node:
	var ticks := 0
	func _physics_process(_delta: float) -> void:
		ticks += 1


## 自然 ACTIVE sweep：不手動判定、不提前 thaw；晚進的真 Hurtbox 保留自身受擊反應。
func _test_late_target_hitstop() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	var first := _dummy(24.0)
	var late := _dummy(150.0)
	var unrelated := PhysicsPulse.new()
	level.add_child(unrelated)
	var late_hits: Array[Dictionary] = []
	late.health.damaged.connect(func(info: DamageInfo) -> void:
		late_hits.append({"frame": Engine.get_physics_frames(), "amount": info.amount,
			"velocity_x": late.velocity.x, "velocity_y": late.velocity.y,
			"flash": late._flash_left, "flinch": late._flinch_left, "stun": late._stun_left,
			"true_attacker": info.attacker != null and info.attacker.get_ref() == player,
			"freeze_attacker": info.freeze_attacker, "third_ticks": unrelated.ticks,
			"phase": player._melee_phase}))
	await physics_frames(3)
	player._try_melee()
	var guard := 120
	while not player._melee_feedback_done and guard > 0:
		await physics_frames(1)
		guard -= 1
	await level.get_tree().process_frame
	check(player._melee_landed and first.health.current < 999, "the first natural sweep target receives damage and contact feedback")
	check(player._melee_phase == Player.MeleePhase.ACTIVE, "the second Hurtbox enters while the real attack is ACTIVE")
	var pause: Array = Fx._frozen.get(player, [])
	check(not pause.is_empty(), "the first real contact actually pauses the attacker")
	var maximum_ms := int(ceil(0.1 * Settings.get_feel_scale("hitstop") * Feel.preset_scale("hitstop") * 1000.0)) + 10
	check(pause.is_empty() or int(pause[0]) - Time.get_ticks_msec() <= maximum_ms, "first target freeze has a finite configured bound")
	var third_before := unrelated.ticks
	var before := late.health.current
	late.global_position.x = player.global_position.x + 24.0
	guard = 120
	while late_hits.is_empty() and player._melee_phase != Player.MeleePhase.NONE and guard > 0:
		await physics_frames(1)
		guard -= 1
	await level.get_tree().process_frame
	check(late_hits.size() == 1 and late.health.current < before, "natural ACTIVE physics sweeps damage the late real Hurtbox")
	if not late_hits.is_empty():
		var hit := late_hits[0]
		check(not is_zero_approx(float(hit["velocity_x"])), "the late enemy receives nonzero actual knockback")
		check(float(hit["flash"]) > 0.0 or float(hit["flinch"]) > 0.0 or float(hit["stun"]) > 0.0, "the late enemy keeps its own actual hit reaction")
		check(bool(hit["true_attacker"]) and not bool(hit["freeze_attacker"]), "the late hit retains the real attacker without requesting another attacker freeze")
		check(int(hit["phase"]) == Player.MeleePhase.ACTIVE, "late damage originates from the naturally running ACTIVE phase")
	check(not Fx._frozen.has(player) and player.is_physics_processing(), "the attacker runs after its first contact pause and is not refrozen by the late enemy")
	check(not Fx._frozen.has(unrelated) and unrelated.ticks > third_before, "the unrelated third object actually advances physics during contact pauses")
	guard = 120
	while player._melee_phase != Player.MeleePhase.NONE and guard > 0:
		await physics_frames(1)
		guard -= 1
	check(player._melee_phase == Player.MeleePhase.NONE and late_hits.size() == 1, "the complete natural swing recovers and damages the late target exactly once")
	if not late_hits.is_empty():
		check(before - late.health.current == int(late_hits[0]["amount"]), "late health loss equals the one real damage event")
	print("NE236_NATURAL_LATE_HIT ", JSON.stringify({"first_health": first.health.current,
		"first_pause_deadline": pause[0] if not pause.is_empty() else -1, "late_before": before, "late_after": late.health.current, "hits": late_hits,
		"third_before": third_before, "third_after": unrelated.ticks, "attacker_frozen": Fx._frozen.has(player)}))
	await end_level(level)


func _test_growth_contract() -> void:
	var saved := Progression.snapshot()
	Progression.reset_run()
	Progression.add_credits(1000)
	for id in WEAPONS:
		var weapon := _weapon(id)
		var set := MeleeData.set_of(weapon)
		var upgrade := Progression.find_upgrade(set.extension_upgrade())
		check(upgrade != null and upgrade.validate().is_empty(), "%s has a valid catalog technique" % id)
		if upgrade == null:
			continue
		check(upgrade.applies_to(weapon) and not upgrade.applies_to(load("res://data/weapons/pistol.tres")) and not upgrade.applies_to(_weapon(WEAPONS[(WEAPONS.find(id) + 1) % WEAPONS.size()])), "%s technique applies only to its own weapon" % id)
		var before := Progression.credits
		check(Progression.buy_upgrade(weapon, upgrade) and Progression.credits == before - upgrade.cost, "%s purchase pays the exact catalog price" % id)
		check(not Progression.buy_upgrade(weapon, upgrade) and Progression.credits == before - upgrade.cost, "%s duplicate purchase is rejected without spending" % id)
		var tuned := Progression.tuned(weapon)
		check(tuned.fire_interval == weapon.fire_interval and tuned.magazine_size == weapon.magazine_size, "%s unlock is not a passive damage/charge buff" % id)
		check(upgrade.description.contains("再按") and upgrade.description.contains("護盾"), "%s technique explains optional input and energy" % id)
	var prices := EconomyReport.price_list()
	check(prices.required == 570 and prices.optional == 540 and prices.upgrades == 910 and prices.optional_list.size() == 5, "optional technique costs remain visible without raising the original 570-credit required budget")
	print("NE237_ECONOMY ",JSON.stringify(prices))
	var bought := Progression.snapshot()
	var install := Progression.prepare_install(bought)
	print("NE237_INSTALL_CONTRACT ", install.get("error", "accepted"))
	check(not install.has("error") or str(install.get("error", "")).contains("unknown weapon"), "strict install accepts the melee catalog or reports the explicit NE-230 missing-catalog dependency")
	Progression.reset_run()
	Progression.restore(bought)
	for id in WEAPONS:
		check(Progression.has_upgrade(_weapon(id), MeleeData.set_of(_weapon(id)).extension_upgrade()), "%s snapshot restores the unlock (not a real exit/resume test)" % id)
	var foreign := bought.duplicate(true)
	foreign.upgrades.melee_blade = ["technique_dagger"]
	check(Progression.prepare_install(foreign).has("error"), "strict install rejects a technique saved under the wrong weapon")
	Progression.reset_run()
	var first := Progression.find_upgrade(&"technique_dagger")
	check(not Progression.buy_upgrade(_weapon(WEAPONS[0]), first) and Progression.credits == 0, "insufficient credits do not buy or spend")
	Progression.restore(saved)


## 按一下，走到連招的第 step 下（收招中按的要等下一格才接）。
func _tap_step(player: Player, step: int) -> bool:
	if player._melee_index == step and player.melee.is_active():
		return true  # 打到人自己接上來的那一下，不用按
	if not player._try_melee():
		return false
	await _until(func() -> bool: return player._melee_index == step, 5)
	return player._melee_index == step


## 連段裡有「打到人才接」的招式時，面前要站一個人才做得完整套。
func _give_someone_to_hit(set: MeleeSet) -> void:
	if set.combo().any(func(move: String) -> bool: return set.attack(move).get("auto", false)):
		_dummy(30.0)


## 等這一下做完；打到人會自己接下一下的，等到接上去為止。
func _finish_swing(player: Player) -> void:
	var ticks := 240
	var step := player._melee_index
	while player._melee_phase != Player.MeleePhase.NONE and player._melee_index == step and ticks > 0:
		await physics_frames(1)
		ticks -= 1
	check(ticks > 0, "the actual melee action finishes within four seconds")


## 熱刃連段（NE-597）：收招時按了下一下，畫面從餘勢直接接下一刀的預備，不回持刀姿勢；沒按才走完收招回到持刀。
func _test_combo_flow() -> void:
	await open_level(10.0)
	var trace := []
	for chained: bool in [true, false]:
		var player := _arm("melee_blade")
		await physics_frames(12)
		var visual := player._visual
		player._try_melee()
		var last := visual._melee_held.angle()
		var biggest := 0.0
		var returned := false
		var links := 0
		for i in 160:
			if chained and player.melee.phase == MeleeModule.Phase.RECOVERY and player.melee.index < 2:
				player._try_melee()
			var before := player.melee.index
			await physics_frames(1)
			if not player.melee.is_active():
				break
			if player.melee.index > before:
				links += 1
			var turned := absf(angle_difference(last, visual._melee_held.angle()))
			last = visual._melee_held.angle()
			if player.melee.phase != MeleeModule.Phase.ACTIVE and (links > 0 or player.melee.phase == MeleeModule.Phase.RECOVERY):
				biggest = maxf(biggest, turned)
				returned = returned or (player.melee.index < 2 and visual._input.action_t > 0.95)
		trace.append([links, returned, biggest])
		player._end_melee()
		await physics_frames(20)
	check(trace[0][0] == 2 and not trace[0][1], "熱刃連按三下，刀不回持刀姿勢就接下一刀：%s" % [trace[0]])
	check(trace[1][0] == 0 and trace[1][1], "熱刃只按一下，收招會走完回到持刀姿勢：%s" % [trace[1]])
	check(trace[0][2] < 0.9, "熱刃接刀的時候刀不跳格（一格最多轉 %.2f 弧度）" % trace[0][2])
	_test_link_turns(_arm("melee_maul").melee)
	await end_level(level)


## 大錘接第三招前一刻才按：上一格剛換招、下一格又換一次，錘子不能多轉整圈。
func _test_link_turns(melee: MeleeModule) -> void:
	var moves := MeleeData.set_of(_weapon("melee_maul"))
	var flow := MeleeFlow.new()
	flow.move = moves.attack("whirl")
	flow._offset = Vector3.ZERO
	for i in 3:
		flow.progress = 0.8 + i * 0.01
		flow.path(melee, 1.0 / 60.0)
	flow.move = moves.attack("slam")
	flow._linked = true
	var swept := 0.0
	var last := flow._shown.x
	for i in 25:
		flow.progress = lerpf(0.0, 0.4, i / 24.0)
		if i < 2:
			flow._offset = Vector3.INF
		flow.path(melee, 1.0 / 60.0)
		if i > 0:
			swept += absf(flow._shown.x - last)
		last = flow._shown.x
	check(swept < TAU, "大錘接第三招時手臂不多繞圈（共掃過 %.1f 弧度）" % swept)


## 熱刃砍在不同東西上（NE-597）：硬的把刀彈回來、軟的咬住，傷害與時間不變；刀光從蓄力的位置就看得到；砍到牆一招一次。
func _test_material_grip() -> void:
	var seen := {}
	for material: StringName in [&"flesh", &"armor"]:
		await open_level(10.0)
		var player := _arm("melee_blade")
		var target := _dummy(24.0)
		target.hurtbox.hit_material = material
		for part in target.hurtbox.parts:
			part.hit_material = material
		await physics_frames(12)
		player._try_melee()
		var ticks := 0
		var lag := 0.0
		var wake := 0.0
		while player.melee.is_active() and ticks < 120:
			await physics_frames(1)
			ticks += 0 if Fx.is_frozen(player) else 1
			if player.melee.landed:
				var held := player._visual.melee_held()
				var path := player.melee.path_now()
				if player.melee.phase == MeleeModule.Phase.ACTIVE and not path.is_empty():
					lag = maxf(lag, absf(held.lag_from(path[0] + path[2])))
				for strip in player._visual._wakes:
					for i in range(2, strip._points.size(), 2):
						wake = maxf(wake, strip._points[0].distance_to(strip._points[i]))
		seen[material] = [999 - target.health.current, ticks, lag, wake]
		await end_level(level)
	check(seen[&"flesh"][0] == seen[&"armor"][0] and absi(seen[&"flesh"][1] - seen[&"armor"][1]) <= 1, "材質只改手感，傷害和招式長度一樣：%s" % [seen])
	check(seen[&"armor"][2] > 0.15, "砍在護甲上刀會被彈開：%s" % [seen])
	check(seen[&"flesh"][3] > 25.0, "打中時看得到整道刀光：%s" % [seen])
	check(HitFeedback.melee_grip(&"flesh").get("freeze", 1.0) > HitFeedback.melee_grip(&"armor").get("freeze", 1.0), "砍進肉裡停得比護甲久")
	await open_level(10.0)
	var player := _arm("melee_blade")
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(16.0, 120.0)
	wall.add_child(shape)
	level.add_child(wall)
	wall.global_position = player.global_position + Vector2(26.0, -50.0)
	await physics_frames(12)
	var before := HitFeedback.played_count
	player._try_melee()
	await _until(func() -> bool: return not player.melee.is_active(), 120)
	check(HitFeedback.played_count == before + 1, "熱刃砍進牆裡，一刀一次火花和刮痕（%d 次）" % (HitFeedback.played_count - before))
	await end_level(level)


func _test_optional_tails() -> void:
	for id in WEAPONS:
		await open_level(10.0)
		var player := _arm(id)
		var weapon := player.loadout.active_weapon()
		var set := MeleeData.set_of(weapon)
		Progression.add_credits(1000)
		check(Progression.buy_upgrade(weapon, Progression.find_upgrade(set.extension_upgrade())), "%s tail bought through public progression" % id)
		var chain := set.combo(true)
		_give_someone_to_hit(set)
		await physics_frames(3)
		for index in chain.size():
			var before_guard := player.guard
			check(await _tap_step(player, index), "%s explicit tap selects step %d" % [id, index])
			var attack: Dictionary = player._melee_attack
			check(is_equal_approx(before_guard - player.guard, float(attack.guard_cost)), "%s step %d pays its real guard cost" % [id, index])
			if index == chain.size() - 1:
				check(float(attack.cancel_after) == float(attack.recovery) and float(attack.guard_cost) > 0.0, "%s optional tail must pay full recovery and energy" % id)
				player._try_melee() # 不能借尾招循環 buffer 取消。
			await _finish_swing(player)
		check(player._melee_index == -1 and player._melee_buffer_left == 0.0, "%s terminal action clears continuation and cannot loop" % id)
		await end_level(level)
	# 有電量的錘：缺護盾的尾招拒絕不先消耗電量。
	await open_level(10.0)
	var player := _arm("melee_maul")
	Progression.add_credits(1000)
	Progression.buy_upgrade(player.loadout.active_weapon(), Progression.find_upgrade(&"technique_maul"))
	for step in MeleeData.set_of(player.loadout.active_weapon()).combo().size():
		player._try_melee()
		await _finish_swing(player)
	player.guard = 29.0
	player._guard_regen_delay_left = 10.0
	var charge := player.loadout.mag_in(player.loadout.active_slot)
	check(not player._try_melee() and player.guard == 29.0 and player.loadout.mag_in(player.loadout.active_slot) == charge, "insufficient tail energy rejects atomically before charge spending")
	check(player._melee_phase == Player.MeleePhase.NONE and player._melee_index == -1 and player._melee_commands.remaining() == 0.0, "energy refusal clears the chain and command")
	await end_level(level)


func _event_tap(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _test_command_paths() -> void:
	for event_path in [false, true]:
		await open_level(10.0)
		var player := _arm("melee_blade")
		if event_path:
			_event_tap(&"melee")
		else:
			PadInput.press(&"melee")
		await physics_frames(2)
		PadInput.release(&"melee")
		print("COMMAND_DIAG event=", event_path, " phase=", player._melee_phase, " index=", player._melee_index, " pending=", player._melee_commands.remaining())
		check(player._melee_phase != Player.MeleePhase.NONE and player._melee_index == 0, "event=%s starts exactly one first swing" % event_path)
		var ticks := 120
		while player._melee_phase != Player.MeleePhase.RECOVERY and ticks > 0:
			await physics_frames(1)
			ticks -= 1
		# 揮空收招末端才點按，防止超過短 buffer。
		while player._melee_time < float(player._melee_attack.recovery) - 0.08:
			await physics_frames(1)
		if event_path:
			_event_tap(&"shoot")
		else:
			PadInput.press(&"shoot")
		await physics_frames(2)
		PadInput.release(&"shoot")
		ticks = 40
		while player._melee_index == 0 and ticks > 0:
			await physics_frames(1)
			ticks -= 1
		check(player._melee_index == 1, "event=%s second input starts the second swing once" % event_path)
		await _finish_swing(player)
		check(player._melee_index == 1, "event=%s event/poll dedup does not fabricate a third tap" % event_path)
		await end_level(level)
	# 真正的 mapped JoypadButton 事件，合成而非實體手把。
	await open_level(10.0)
	var player := _arm("melee_blade")
	var joy: InputEventJoypadButton
	for binding in InputMap.action_get_events(&"melee"):
		if binding is InputEventJoypadButton:
			joy = binding.duplicate()
			break
	check(joy != null, "melee has an actual mapped controller button")
	if joy != null:
		joy.pressed = true
		Input.parse_input_event(joy)
		await level.get_tree().process_frame
		await level.get_tree().process_frame
		await physics_frames(2)
		joy = joy.duplicate()
		joy.pressed = false
		Input.parse_input_event(joy)
		check(player._melee_index == 0 and player._melee_phase != Player.MeleePhase.NONE, "synthetic mapped controller event starts the same first swing")
	await end_level(level)
	# 局部凍結仍接受短點按；長凍結的 command 到期不能保存到恢復之後。
	await open_level(10.0)
	player = _arm("melee_blade")
	player._try_melee()
	Fx.freeze([player], MeleeData.buffer_time() + 0.15)
	_event_tap(&"melee")
	await level.get_tree().process_frame
	check(player._melee_commands.remaining() > 0.0 and player.process_mode == Node.PROCESS_MODE_DISABLED, "input child receives a tap while actual Fx freezes the attacker")
	var expiry := Time.get_ticks_msec() + int(MeleeData.buffer_time() * 1000.0) + 30
	while Time.get_ticks_msec() < expiry:
		await level.get_tree().process_frame
	print("FROZEN_BUFFER_DIAG remaining=",player._melee_commands.remaining()," time=",Time.get_ticks_msec())
	check(player._melee_commands.remaining() == 0.0, "buffer expires by monotonic time while the parent is frozen")
	Fx.thaw_all()
	await _finish_swing(player)
	check(player._melee_index == 0, "an expired frozen command cannot advance the chain")
	await end_level(level)


func _test_refusals_and_extra_interruptions() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	player._try_melee()
	player.mount_vehicle(null)
	check(player._melee_phase == Player.MeleePhase.WINDUP, "an invalid mount request does not erase the paid swing")
	PadInput.press(&"block")
	player._update_blocking()
	check(not player.is_blocking and player._melee_phase == Player.MeleePhase.WINDUP, "guard cannot cancel the unpaid windup")
	PadInput.release(&"block")
	player._try_melee()
	check(player.begin_phone_call(1), "a grounded player can use the real phone command")
	check(player._melee_phase == Player.MeleePhase.NONE and player._melee_commands.remaining() == 0.0, "phone entry clears the active action and command")
	check(not player._try_melee(), "phone state rejects melee")
	await end_level(level)
	await open_level(10.0)
	player = _arm("melee_blade")
	player._try_melee()
	player._try_melee()
	player._guard_break()
	check(player._melee_phase == Player.MeleePhase.NONE and player._melee_index == -1 and not player._try_melee(), "guard break clears action and rejects staggered commands")
	await end_level(level)
	await open_level(10.0)
	player = _arm("melee_blade")
	var vehicle := Vehicle.new()
	vehicle.configure(load("res://data/vehicles/bulwark.tres"))
	level.add_child(vehicle)
	player._try_melee()
	player._try_melee()
	player.mount_vehicle(vehicle)
	check(player.state == Player.State.MOUNTED and player._melee_phase == Player.MeleePhase.NONE and player._melee_commands.remaining() == 0.0 and not player._try_melee(), "valid vehicle mount interrupts and mounted input is rejected")
	player.dismount_vehicle(false)
	player._melee_cooldown_left = 0.0
	player._try_melee()
	var token := GameplayLock.acquire(level)
	_event_tap(&"melee")
	check(player._melee_commands.remaining() == 0.0 and player._melee_phase == Player.MeleePhase.NONE and not player._try_melee(), "real gameplay lock clears input and refuses both event and direct paths")
	GameplayLock.release(token)
	level.get_tree().paused = true
	_event_tap(&"melee")
	check(player._melee_commands.remaining() == 0.0 and not player._try_melee(), "paused input refuses event and direct paths")
	level.get_tree().paused = false
	player.loadout.select(0)
	player._melee_cooldown_left = 0.0
	player._try_melee()
	var ammo := player.loadout.mag_in(0)
	player._try_fire()
	check(player.loadout.mag_in(0) == ammo, "direct gun command cannot cancel melee windup")
	await end_level(level)


## Actual physics owns raising/cancelling and projectile contact. No direct guard,
## contact query, phase advancement, hitstop release or altered weapon timings.
func _test_weapon_guard_transition() -> void:
	var reaches := {"melee_dagger":14.0, "melee_blade":24.0, "melee_maul":20.0, "melee_glaive":50.0, "melee_whip":70.0}
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	for id in WEAPONS:
		for face in [1, -1]:
			for outcome in ["block", "parry", "rear"]:
				await open_level(10.0)
				var player := _arm(id)
				for arg in OS.get_cmdline_user_args():
					if arg.begins_with("--weapon-guard-evidence-out="):
						# Software rendering can consume 4.2 wall seconds before the
						# real presentation tween has finished. Await its real signal.
						for child in level.get_children():
							if child is LocationMarker:
								await child.finished
				_aim(player, Vector2(face, 0.0))
				var target := _dummy(float(reaches[id]) * face)
				var stop := GuardHitstopObserver.new()
				player.add_child(stop)
				await physics_frames(3)
				var label := "%s face=%d %s" % [id, face, outcome]
				var by_weapon := not player.melee.guard_move().is_empty()  # 用武器擋：連段等著，擋的時候可以出刀
				if player.melee.guard_move().has("tap") and outcome != "parry":
					target.queue_free()
					stop.queue_free()
					await end_level(level)
					continue  # 按一下就過的格擋沒有「一直舉著」，另外在 _test_whip_guard
				check(player._try_melee(), label + " begins a paid real swing")
				var attack := player._melee_attack.duplicate(true)
				var ticks := 180
				while not player.is_melee_cancellable() and ticks > 0:
					await physics_frames(1)
					ticks -= 1
				var hitstop_seen := stop.started and stop.released
				stop.queue_free()
				check(ticks > 0 and hitstop_seen and target.health.current == 999 - int(attack.damage)
					and (player._melee_landed or (player._melee_phase == Player.MeleePhase.NONE and float(attack.cancel_after) >= float(attack.recovery))),
					label + " naturally lands and pays through local hitstop to its cancel window")
				# The return recipient is a different real Enemy, not a mocked receive().
				target.queue_free()
				var recipient := _dummy(100.0 * face)
				var return_hits: Array[int] = []
				recipient.health.damaged.connect(func(info: DamageInfo) -> void: return_hits.append(info.amount))
				await physics_frames(2)
				_guard_input(face < 0, true)
				ticks = 60
				while not player.is_blocking and ticks > 0:
					await physics_frames(1)
					ticks -= 1
				check(ticks > 0 and player._melee_phase == Player.MeleePhase.NONE and (player._melee_index == -1 or by_weapon)
					and player._melee_commands.remaining() == 0.0, label + " real held block cancels only after payment and clears the old chain")
				if outcome != "parry":
					ticks = 60
					while player._block_time <= player.parry_window_length() + 0.03 and ticks > 0:
						await physics_frames(1)
						ticks -= 1
					check(ticks > 0 and player.is_blocking and not player.is_parry_window(), label + " naturally reaches the normal guard window")
				var hp := player.health.current
				var energy := player.guard
				var damage_hits: Array[int] = []
				player.health.damaged.connect(func(info: DamageInfo) -> void: damage_hits.append(info.amount))
				var side: int = -face if outcome == "rear" else face
				var shot := ProjectilePool.spawn(spec, player.global_position + Vector2(side * 20.0, -22.0), Vector2(-side, 0.0), Combat.Team.ENEMY)
				check(shot != null, label + " spawns through the real projectile pool")
				ticks = 240
				var reflected := false
				while shot != null and shot.active and ticks > 0:
					await physics_frames(1)
					reflected = reflected or shot.team == Combat.Team.PLAYER
					ticks -= 1
				check(ticks > 0, label + " contact and any return flight naturally finish")
				if outcome == "parry":
					var returned := roundi(spec.damage * 2 * float(player.melee.guard_move().get("counter", 1.0)))
					check(reflected and return_hits == [returned] and recipient.health.current == 999 - returned,
						label + " window reflects a real projectile into exactly one doubled-damage enemy hit")
					check(player.health.current == hp and damage_hits.is_empty() and is_equal_approx(player.guard, energy),
						label + " parry preserves player health and energy")
				elif outcome == "block":
					check(not reflected and return_hits.is_empty() and player.health.current == hp and damage_hits.is_empty()
						and is_equal_approx(energy - player.guard, spec.damage * player.tuning.guard_cost_per_damage),
						label + " late front contact spends exactly guard cost without health damage or return hit")
				else:
					check(not reflected and return_hits.is_empty() and damage_hits == [spec.damage] and player.health.current == hp - spec.damage
						and is_equal_approx(player.guard, energy), label + " rear contact deals one health hit without spending directional guard")
				if by_weapon:
					_guard_input(face < 0, false)
					await end_level(level)
					continue
				var charge := player.loadout.mag_in(player.loadout.active_slot)
				var contact_hp := player.health.current
				var contact_guard := player.guard
				# Both production command paths must refuse a tap while the shield is held.
				_event_tap(&"melee")
				PadInput.press(&"shoot")
				await physics_frames(2)
				PadInput.release(&"shoot")
				check(player._melee_commands.remaining() == 0.0 and player._melee_phase == Player.MeleePhase.NONE
					and player.loadout.mag_in(player.loadout.active_slot) == charge, label + " event melee and polled shoot cannot queue or spend through a held shield")
				await _guard_capture(id, face, outcome, player)
				_guard_input(face < 0, false)
				await physics_frames(18)
				check(player._melee_phase == Player.MeleePhase.NONE and player._melee_index == -1
					and player.loadout.mag_in(player.loadout.active_slot) == charge, label + " lowering shield cannot replay a refused or old combo")
				print("NE236_WEAPON_GUARD ", JSON.stringify({"weapon":id, "face":face, "outcome":outcome, "input":"event" if face < 0 else "poll",
					"natural_hitstop":hitstop_seen, "health_before":hp, "health_after":contact_hp, "guard_before":energy,
					"guard_after":contact_guard, "reflected":reflected, "return_hits":return_hits, "player_hits":damage_hits,
					"pending":player._melee_commands.remaining(), "final_index":player._melee_index}))
				await end_level(level)
		if not MeleeData.set_of(_weapon(id)).guard().is_empty():
			continue  # 用武器擋的收招規則在 _test_guard_with_weapon
		# A held shield during a miss cannot erase windup, active or full recovery.
		await open_level(10.0)
		var player := _arm(id)
		check(player._try_melee(), id + " whiff starts naturally")
		var recovery := float(player._melee_attack.recovery)
		_guard_input(false, true)
		var ticks := 180
		var recovery_frames := 0
		var early_shield := false
		while player._melee_phase != Player.MeleePhase.NONE and ticks > 0:
			early_shield = early_shield or player.is_blocking
			if player._melee_phase == Player.MeleePhase.RECOVERY:
				recovery_frames += 1
			await physics_frames(1)
			ticks -= 1
		await physics_frames(2)
		check(ticks > 0 and not early_shield and recovery_frames >= int(recovery * 60.0) - 1,
			id + " held shield never cancels a whiff before its real full recovery (%d frames)" % recovery_frames)
		check(player.is_blocking and player._melee_index == -1 and player._melee_commands.remaining() == 0.0,
			id + " natural completion raises shield and clears the expired swing")
		print("NE236_GUARD_WHIFF ", JSON.stringify({"weapon":id, "recovery_seconds":recovery, "recovery_frames":recovery_frames,
			"early_shield":early_shield, "blocking":player.is_blocking, "index_on_raise":player._melee_index}))
		_guard_input(false, false)
		await physics_frames(2)
		_event_tap(&"melee")
		await physics_frames(2)
		check(player._melee_index == 0, id + " a new tap immediately after lowering begins a fresh first swing, not the old missed chain")
		print("NE236_GUARD_FRESH_TAP ", JSON.stringify({"weapon":id, "phase":player._melee_phase, "index":player._melee_index}))
		await _finish_swing(player)
		await physics_frames(3)
		await end_level(level)


func _guard_input(event_path: bool, pressed: bool) -> void:
	if event_path:
		var event := InputEventAction.new()
		event.action = &"block"
		event.pressed = pressed
		Input.parse_input_event(event)
	else:
		if pressed:
			PadInput.press(&"block")
		else:
			PadInput.release(&"block")


func _guard_capture(id: String, face: int, outcome: String, player: Player) -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--weapon-guard-evidence-out="):
			continue
		var out := arg.trim_prefix("--weapon-guard-evidence-out=")
		DirAccess.make_dir_recursive_absolute(out)
		var camera := runner.get_viewport().get_camera_2d()
		camera.set_physics_process(false)
		camera.zoom = Vector2.ONE * 3.4
		camera.global_position = player.global_position + Vector2(face * 26.0, -34.0)
		camera.reset_smoothing()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := preload("res://tools/viewport_capture.gd").image(runner.get_viewport())
		var name := "NE-236-weapon-guard-%s-%s-%s.png" % [id, "left" if face < 0 else "right", outcome]
		check(image.save_png(out.path_join(name)) == OK, "native guard capture saves " + name)
		print("NE236_GUARD_CAPTURE ", JSON.stringify({"image":name, "renderer":RenderingServer.get_current_rendering_method(),
			"adapter":RenderingServer.get_video_adapter_name(), "width":image.get_width(), "height":image.get_height(),
			"zoom":str(camera.zoom), "blocking":player.is_blocking, "block_time":player._block_time,
			"health":player.health.current, "guard":player.guard, "phase":player._melee_phase}))


## 用手上的武器格擋（NE-628）：規則和臂盾一樣，子彈從武器上彈回去，從連段接進來也接得回去。
## 這一格手臂有多彆扭：(手肘最多彎幾度, 手肘高過下巴多少, 握柄與前臂的夾角)。人的手肘彎到約 150 度，手腕往後折到握柄與前臂約 145 度。
func _arm_strain(visual: PlayerVisual, hands: int) -> Vector3:
	var strain := Vector3(0.0, -INF, 0.0)
	for side: String in ["front", "back"].slice(0, hands):
		var shoulder := visual.rig.bone(StringName("arm_%s_upper" % side)).global_position
		var elbow := visual.rig.bone(StringName("arm_%s_lower" % side)).global_position
		var wrist := visual.rig.bone(StringName("hand_" + side)).global_position
		strain.x = maxf(strain.x, rad_to_deg(absf((elbow - shoulder).angle_to(wrist - elbow))))
		strain.y = maxf(strain.y, ArmLimits.elbow_over(elbow, visual.rig.bone(&"head").global_position, Vector2.UP))
		strain.z = maxf(strain.z, rad_to_deg(absf((wrist - elbow).angle_to(visual.rig.bone(StringName("hand_" + side)).global_transform.x))))  # 轉圓的時候桿子在手裡轉，手腕不跟著轉整圈
	return strain


func _test_guard_with_weapon() -> void:
	for id in WEAPONS:
		var move := MeleeData.set_of(_weapon(id)).guard()
		if move.is_empty() or move.has("tap"):
			continue
		var held_pose := MeleeMove.path_at(move, MeleeGuard.RAISED)
		for edge: float in [MeleeGuard.STRUCK, MeleeGuard.COUNTER]:
			check(MeleeMove.path_at(move, edge) == held_pose, "%s 格擋的每一段都從架好的樣子開始與結束" % id)
		for face in [1, -1]:
			await open_level(10.0)
			var player := _arm(id)
			_aim(player, Vector2(face, 0.0))
			await physics_frames(12)  # 進場時已經放鬆站好（NE-705），刀尖朝下，是最遠的起點
			var visual := player._visual
			var label := "%s 朝%s" % [id, "右" if face > 0 else "左"]
			PadInput.press(&"block")
			var step := 0.0
			var last := visual.melee_held().angle()
			for i in 20:
				await physics_frames(1)
				step = maxf(step, absf(angle_difference(last, visual.melee_held().angle())))
				last = visual.melee_held().angle()
			check(player.is_blocking and player.melee.guard.is_shown() and not visual._input.shield_forward and visual._shield.extension <= 0.0,
					label + " 架起武器，臂盾不出現")
			check(step < 0.75, label + " 架起來不跳格（一格最多 %.2f 弧度）" % step)
			check(visual.rig.second_hand_on_weapon == (MeleeMove.hands(move) == 2), label + " 兩隻手都握著")
			var blade := visual.melee_held()
			var hit := DamageInfo.create(1, Combat.Team.ENEMY, &"guard_with_weapon", Vector2(-face * 100.0, 0.0))
			hit.is_projectile = true
			var energy := player.guard
			check(player._guard(hit) == Hurtbox.Guard.BLOCK and is_equal_approx(energy - player.guard, player.tuning.guard_cost_per_damage) and player.melee.guard.part == MeleeGuard.Part.STRUCK,
					label + " 擋下來扣一樣的體力，人被震一下")
			var strain := Vector3(0.0, -INF, 0.0)
			for i in 14:
				await physics_frames(1)
				strain = strain.max(_arm_strain(visual, MeleeMove.hands(move)))
			hit.origin = player.global_position + Vector2(-face * 60.0, -20.0)
			hit.knockback = Vector2(face * 100.0, 0.0)
			check(player._guard(hit) == Hurtbox.Guard.NONE, label + " 背後擋不到")
			hit.knockback = Vector2(-face * 100.0, 0.0)
			PadInput.release(&"block")
			await physics_frames(50)
			check(not player.melee.guard.is_shown(), label + " 放開就收回來")
			PadInput.press(&"block")
			await physics_frames(5)
			check(player._guard(hit) == Hurtbox.Guard.REFLECT and player.melee.guard.part == MeleeGuard.Part.COUNTER, label + " 完美格擋有反擊的動作")
			var from := player.hurtbox.reflect_from
			var hilt := blade.guard_from()
			var tip := blade.guard_to()
			var held := true
			for i in 30:
				await physics_frames(1)
				strain = strain.max(_arm_strain(visual, MeleeMove.hands(move)))
				held = held and visual.rig.second_hand_on_weapon == (MeleeMove.hands(move) == 2)
			check(held, label + " 反擊時兩隻手沒有鬆開")
			check(strain.x <= 150.0 and strain.y <= 0.0 and strain.z <= 145.0, label + " 手臂彎得出來（手肘 %.0f 度、高過下巴 %.1f、手腕 %.0f 度）" % [strain.x, strain.y, strain.z])
			check(from.is_finite() and Geometry2D.get_closest_point_to_segment(from, hilt, tip).distance_to(from) < 0.5,
					label + " 子彈從武器上彈出去：%s" % [from])
			# 真的飛一發過來：停在武器上，不是飛到身上才消失；離身體還有一段時，完美格擋照飛到身上的時間算。
			await physics_frames(50)
			var middle := blade.guard_from().lerp(blade.guard_to(), 0.7)
			var brow := player.global_position.y - 36.0
			if middle.y < brow:  # 長桿的上半截高過頭，那裡的子彈本來就打不到人
				middle = blade.guard_from().lerp(blade.guard_to(), inverse_lerp(blade.guard_from().y, blade.guard_to().y, brow))
			var shot := ProjectilePool.spawn(load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec, middle + Vector2(face * 40.0, 0.0), Vector2(-face, 0.0), Combat.Team.ENEMY)
			energy = player.guard
			for i in 40:
				if not shot.active:
					break
				await physics_frames(1)
			check(not shot.active and player.guard < energy and Geometry2D.get_closest_point_to_segment(shot.global_position, blade.guard_from(), blade.guard_to()).distance_to(shot.global_position) < 2.0,
					label + " 子彈停在武器上：%s" % [shot.global_position - middle])
			check(player._cover(player.global_position + Vector2(-face * 60.0, -20.0), Vector2(face * 100.0, 0.0)) == Vector2.INF, label + " 背後來的不算碰到武器")
			player._block_time = player.parry_window_length() - 0.01
			player._cover_early = 0.05
			check(player._guard(hit) == Hurtbox.Guard.BLOCK, label + " 完美格擋的時機照飛到身上那一刻算")
			await physics_frames(20)
			PadInput.release(&"block")
			await physics_frames(50)
			# 連段：收招能閃避的那一刻就能架，擋完接第二刀。
			if MeleeData.set_of(_weapon(id)).combo(false).size() < 2:  # 鞭子買了延伸招才有第二下
				Progression.add_credits(1000)
				Progression.buy_upgrade(_weapon(id), Progression.find_upgrade(MeleeData.set_of(_weapon(id)).extension_upgrade()))
			player._try_melee()
			PadInput.press(&"block")
			var early := false
			for i in 150:
				early = early or (player.is_blocking and player.melee.phase in [MeleeModule.Phase.WINDUP, MeleeModule.Phase.ACTIVE])
				if player.is_blocking:
					break
				await physics_frames(1)
			check(player.is_blocking and not early and player.melee.index == 0, label + " 前搖與出招照樣付完，收招中架起來")
			await physics_frames(50)
			last = blade.angle()
			step = 0.0
			_event_tap(&"melee")
			for i in 4:
				await physics_frames(1)
				step = maxf(step, absf(angle_difference(last, blade.angle())))
				last = blade.angle()
			check(player.melee.is_active() and player.melee.index == 1 and not player.is_blocking, label + " 擋著的時候出刀，接第二刀")
			check(step < 0.75, label + " 從架勢直接出刀，武器不跳格（一格最多 %.2f 弧度）" % step)
			PadInput.release(&"block")
			await end_level(level)
	await open_level(10.0)
	PadInput.press(&"block")
	await physics_frames(12)
	check(level.player.is_blocking and level.player._visual._input.shield_forward and not level.player.melee.guard.is_shown(), "拿槍照舊用臂盾")
	PadInput.release(&"block")
	await end_level(level)


## 大錘格擋（NE-654）：三格內架好、站定時踩開、擋下一擊整個人往後滑而腳不走路；完美格擋錘頭打出去、面前的人飛走。
func _test_maul_guard() -> void:
	for face in [1, -1]:
		await open_level(10.0)
		var player := _arm("melee_maul")
		_aim(player, Vector2(face, 0.0))
		var foe := _dummy(26.0 * face)
		foe.data.move_speed = 0.001
		await physics_frames(12)
		var visual := player._visual
		var held := visual.melee_held()
		var side := "右" if face > 0 else "左"
		PadInput.press(&"block")
		await physics_frames(4)
		check(player.melee.guard.part == MeleeGuard.Part.HOLD, "大錘朝%s 三格內架好" % side)
		await physics_frames(26)
		var head := held.guard_from().lerp(held.guard_to(), 0.5)
		var chest := visual.rig.bone(&"arm_front_upper").global_position
		check((head.x - chest.x) * face > 4.0 and absf(head.y - chest.y) < 8.0, "大錘朝%s 錘頭立在肩膀前面：%s" % [side, head - chest])
		check(absf(held.guard_from().y - held.guard_to().y) > 7.0, "大錘朝%s 錘頭是立著的" % side)
		check(visual._feet_now.x > 4.0 and visual._feet_now.y < -4.0, "大錘朝%s 兩腳一前一後踩開" % side)
		var hit := DamageInfo.create(1, Combat.Team.ENEMY, &"maul_guard", Vector2(-face * 120.0, 0.0))
		hit.attacker = weakref(foe)
		hit.origin = foe.global_position + Vector2(0.0, -24.0)
		var from := player.global_position.x
		var stood := true
		var marks := Fx.sprites().alive_count()
		check(player.hurtbox.receive(hit) == Hurtbox.Result.BLOCKED, "大錘朝%s 擋下來" % side)
		for i in 20:
			await physics_frames(1)
			stood = stood and visual._input.melee_stance
		var slid: float = (from - player.global_position.x) * face
		check(slid > 5.0 and slid < 20.0 and stood, "大錘朝%s 被震得往後滑 %.1f 像素，腳踩死" % [side, slid])
		check(Fx.sprites().alive_count() >= marks + 4, "大錘朝%s 滑過的地上留下鞋印" % side)
		check(not foe._flight.active, "大錘朝%s 一般格擋不會把人頂飛" % side)
		PadInput.release(&"block")
		await physics_frames(50)
		PadInput.press(&"block")
		await physics_frames(5)
		hit.origin = foe.global_position + Vector2(0.0, -24.0)
		player.hurtbox.receive(hit)
		var ram := 0.0
		var flew := false
		for i in 240:  # 完美格擋的停頓照真實時間算，等到飛出去、錘頭收回來為止
			await physics_frames(1)
			if flew and ram > 8.0 and held.ram <= 0.0:
				break
			ram = maxf(ram, held.ram)
			flew = flew or foe._flight.active
		check(ram > 8.0, "大錘朝%s 完美格擋時活塞把錘頭推出去 %.1f 像素" % [side, ram])
		check(flew and (foe.global_position.x - player.global_position.x) * face > 40.0, "大錘朝%s 完美格擋把面前的人頂飛" % side)
		PadInput.release(&"block")
		await end_level(level)


## 戰戟的格擋（NE-654）：桿子一直在身前轉，擋的是整面圓；完美格擋時停住、桿尾踩地、戟頭往前指；放開就停。
func _test_glaive_guard() -> void:
	for face in [1, -1]:
		await open_level(10.0)
		var player := _arm("melee_glaive")
		_aim(player, Vector2(face, 0.0))
		await physics_frames(12)
		var visual := player._visual
		var held := visual.melee_held()
		var side := "右" if face > 0 else "左"
		PadInput.press(&"block")
		await physics_frames(4)
		check(player.melee.guard.part == MeleeGuard.Part.HOLD, "戰戟朝%s 三格內架好" % side)
		await physics_frames(12)
		var apart := 0.0
		var swung := 0.0
		var first := held.angle()
		for i in 60:
			await physics_frames(1)
			swung = maxf(swung, absf(angle_difference(first, held.angle())))
			var rear := visual.rig.bone(&"hand_back").global_transform * visual.rig.shaft_grip_offset(&"hand_back")
			apart = maxf(apart, absf((rear - held.hold().origin).dot(held.blade_direction().orthogonal())))
		check(swung < 0.1, "戰戟朝%s 架著不轉（最多偏 %.2f 弧度）" % [side, swung])
		check(apart < 1.0, "戰戟朝%s 後手在桿子上（離 %.2f 像素）" % [side, apart])
		var spread := visual.rig.bone(&"hand_front").global_position.distance_to(visual.rig.bone(&"hand_back").global_position)
		check(spread > 11.0, "戰戟朝%s 兩手相距約一個肩寬（%.1f 像素）" % [side, spread])
		var across := held.blade_direction()
		check(across.y < -0.6 and across.x * face > 0.2, "戰戟朝%s 斜橫在身前" % side)
		PadInput.release(&"block")
		await physics_frames(50)
		var foe := await _blow_meets(player, face, "戰戟朝%s" % side)
		var hands: float = (held.hold().origin.x - player.global_position.x) * face
		var out: float = hands
		PadInput.release(&"block")
		await physics_frames(50)
		foe.fsm.transition(&"patrol")
		await _wait_until(func() -> bool: return foe.fsm.is_in(&"windup") and foe._telegraph_left < 0.06, 300)
		PadInput.press(&"block")
		await _wait_until(func() -> bool: return player.melee.guard.part == MeleeGuard.Part.COUNTER, 30)
		var before := foe.global_position.x
		for i in 40:
			await physics_frames(1)
			out = maxf(out, (held.hold().origin.x - player.global_position.x) * face)
		check(out - hands > 3.0, "戰戟朝%s 完美格擋時兩手往前推（多伸 %.1f 像素）" % [side, out - hands])
		check((foe.global_position.x - before) * face > 12.0, "戰戟朝%s 完美格擋把人推開 %.0f 像素" % [side, (foe.global_position.x - before) * face])
		PadInput.release(&"block")
		await end_level(level)


## 等到條件成立，最多等幾格。
func _wait_until(done: Callable, limit: int) -> void:
	for i in limit:
		if done.call():
			return
		await physics_frames(1)


## 押運手真的打過來，她架著：武器碰在一起、停在那裡，棍子不穿過身體。回傳打人的那一個。
func _blow_meets(player: Player, face: int, label: String) -> StrikeEnemy:
	var foe := spawn("res://data/enemies/ch2_escort.tres", 10.0) as StrikeEnemy
	foe.position = Vector2(player.global_position.x + 64.0 * face, FLOOR_Y)
	foe.data = foe.data.duplicate()
	foe.data.behavior_params = foe.data.behavior_params.duplicate()
	foe.data.behavior_params.erase("cart")
	foe.data.attack_cooldown = 0.5
	foe.health.setup(999, 0.0)
	foe.spec.merge({"start_range": 38.0, "advance": 0.0}, true)
	PadInput.press(&"block")
	await _wait_until(func() -> bool: return player.melee.guard.part == MeleeGuard.Part.STRUCK, 300)
	var held := player._visual.melee_held()
	var gap := 0.0
	var deep := INF
	var frames := 0
	await physics_frames(6)  # 打低的要先把刀尖翻下去：第五格到位，多留一格
	while foe.is_blow_held() and frames < 7:
		var line := foe.incoming_weapon()
		var near := Geometry2D.get_closest_points_between_segments(held.hold().origin, held.drawn_tip(), line[0], line[1])
		gap = maxf(gap, near[0].distance_to(near[1]))
		deep = minf(deep, (line[1].x - player._visual.rig.bone(&"arm_front_upper").global_position.x) * face)
		frames += 1
		await physics_frames(1)
	check(frames >= 6 and gap < 3.0, "%s 兩件武器碰在一起停著（%d 格，最多離 %.1f 像素）" % [label, frames, gap])
	check(deep > 0.0, "%s 棍子沒有穿過身體（尖端在肩膀前 %.1f 像素）" % [label, deep])
	return foe


## 匕首第四下（NE-653）：站不穩的人滑得到他背後、轉過身再刺；站穩的人、頭目、背後是牆的都滑不過去，改成往前刺。
## 站得很近時往前踏，停在他身前：碰到身體會受傷、連段被彈斷。
func _test_lunge_room() -> void:
	for face in [1, -1]:
		await open_level(10.0)
		var player := _arm("melee_dagger")
		_aim(player, Vector2(face, 0.0))
		var foe := _dummy(17.0 * face)
		foe.health.setup(999, 0.0)
		await physics_frames(2)
		var hurt := player.health.current
		player._start_melee_attack(false)
		var nearest := INF
		for i in 12:
			await physics_frames(1)
			nearest = minf(nearest, absf(foe.global_position.x - player.global_position.x))
		check(nearest > 13.0 and player.health.current == hurt, "站得很近往前踏，停在他身前（最近 %.1f）" % nearest)
		await end_level(level)


## 匕首連段：第三下打到人才自己接上背刺，揮空就從頭來；正反握都用到，在手裡轉刀時握把不離開掌心，打完轉回正握。
func _test_dagger_combo() -> void:
	for face in [1, -1]:
		for foe in [true, false]:
			await open_level(10.0)
			var player := _arm("melee_dagger")
			_aim(player, Vector2(face, 0.0))
			if foe:
				var target := _dummy(30.0 * face)
				target.health.setup(999, 0.0)
				target.data.move_speed = 0.001  # 打完不會自己走過來撞她
			await physics_frames(12)
			var set := MeleeData.set_of(player.loadout.active_weapon())
			var wanted: Array = set.combo()
			var plain := wanted.filter(func(id: String) -> bool: return not set.attack(id).get("auto", false))
			var seen: Array[String] = []
			var hurt := player.health.current
			var turned := Vector2(INF, -INF)
			var off := 0.0
			player._start_melee_attack(false)
			for i in 420:
				if foe and i > 100 and i < 260 and not player.melee.is_active():
					player.melee.commands.queue_command()  # 打完再打一輪：這時兩個人站得很近
					player._start_melee_attack(false)
				await physics_frames(1)
				var id := player.melee.pose().trim_prefix("mono_dagger_")
				if i > 260 and not player.melee.is_active():
					break
				if not id.is_empty() and (seen.is_empty() or seen[-1] != id):
					seen.append(id)
				if player.melee.is_active():
					var rig := player._visual.rig
					var turn := absf(wrapf(player._visual._input.melee_hand_turn, -PI, PI))
					turned = Vector2(minf(turned.x, turn), maxf(turned.y, turn))
					off = maxf(off, player._visual.melee_hold().origin.distance_to(rig.bone(&"hand_front").global_transform * rig.hand_grip_offset(&"hand_front")))
					if i < 260 and not (foe and player.melee._next_follows()):
						player.melee.commands.queue_command()
			var side := "匕首連段朝%s%s" % ["右" if face > 0 else "左", "打到人" if foe else "揮空"]
			check(seen.slice(0, wanted.size()) == wanted if foe else seen.slice(0, plain.size() + 1) == plain + [plain[0]], "%s：出的招是 %s" % [side, seen])
			check(turned.x < 0.1 and turned.y > PI - 0.1, "%s：正握、反握都用到（轉了 %.2f～%.2f）" % [side, turned.x, turned.y])
			check(player.health.current == hurt, "%s：踏步不會撞上他的身體受傷" % side)
			check(off < 1.0, "%s：轉刀時握把不離開掌心（最多 %.2f）" % [side, off])
			check(absf(wrapf(player._visual._input.melee_hand_turn, -PI, PI)) < 0.05, "%s：打完轉回正握" % side)
			await end_level(level)


func _test_dagger_slip() -> void:
	for face in [1, -1]:
		for blocked in ["", "steady", "wall", "boss"]:
			await open_level(10.0)
			var player := _arm("melee_dagger")
			_aim(player, Vector2(face, 0.0))
			var enemy := _dummy(24.0 * face)
			enemy.data.is_boss = blocked == "boss"
			if blocked != "steady":
				enemy.stun(9.0)
			if blocked == "wall":
				var wall := StaticBody2D.new()
				wall.collision_layer = Layers.WORLD
				var box := CollisionShape2D.new()
				box.shape = RectangleShape2D.new()
				(box.shape as RectangleShape2D).size = Vector2(8.0, 120.0)
				wall.add_child(box)
				level.add_child(wall)
				wall.global_position = enemy.global_position + Vector2(20.0 * face, -60.0)
			await physics_frames(12)
			var side := "%s %s" % ["右" if face > 0 else "左", blocked]
			var step := player.melee._step(MeleeData.set_of(player.loadout.active_weapon()), "slip")
			check(step == ("slip" if blocked.is_empty() else "drive"), "匕首朝%s 第四下出的是 %s" % [side, step])
			if not blocked.is_empty():
				await end_level(level)
				continue
			player.melee.commands.consume()
			check(player._start_melee_attack(false), "匕首朝%s 出得了招" % side)
			player.melee.attack = player.melee.set_in_use.live_attack("slip")
			player.slip.start(enemy, float(player.melee.attack["windup"]))
			var health := enemy.health.current
			var sunk := 0.0
			var last := player.global_position.x
			var fastest := 0.0
			for i in 90:
				await physics_frames(1)
				fastest = maxf(fastest, absf(player.global_position.x - last))
				last = player.global_position.x
				for bone: StringName in [&"foot_front", &"foot_back"]:
					sunk = maxf(sunk, player._visual.rig.bone(bone).global_position.y - player.global_position.y)
			check((player.global_position.x - enemy.global_position.x) * face > 15.0 and player.facing == -face, "匕首朝%s 滑到對方背後並轉過身" % side)
			check(health - enemy.health.current == 4, "匕首朝%s 背後那刀 4 點（實際 %d）" % [side, health - enemy.health.current])
			check(fastest < 8.0 and sunk < 1.0, "匕首朝%s 是滑過去的，不是閃過去（一格最多 %.1f 像素），腳不陷進地裡（%.1f）" % [side, fastest, sunk])
			await end_level(level)


## 匕首的格擋（NE-654）：反手、低身、另一隻手扣住手腕；抓準近身攻擊就滑到對方背後，背對背。
func _test_dagger_guard() -> void:
	for face in [1, -1]:
		await open_level(10.0)
		var player := _arm("melee_dagger")
		_aim(player, Vector2(face, 0.0))
		var enemy := _dummy(26.0 * face)
		await physics_frames(12)
		var visual := player._visual
		var held := visual.melee_held()
		var side := "右" if face > 0 else "左"
		var stood := visual.rig.bone(&"hip").global_position.y
		PadInput.press(&"block")
		await physics_frames(4)
		check(player.melee.guard.part == MeleeGuard.Part.HOLD, "匕首朝%s 三格內架好" % side)
		await physics_frames(12)
		check(held.blade_direction().y < -0.6 and visual.rig.bone(&"hip").global_position.y - stood > 3.0, "匕首朝%s 刀立在身前、重心壓低" % side)
		var apart := visual.rig.bone(&"hand_back").global_position.distance_to(visual.rig.bone(&"hand_front").global_position)
		check(apart < 6.0, "匕首朝%s 另一隻手扣在握刀的手腕（離 %.1f 像素）" % [side, apart])
		PadInput.release(&"block")
		await physics_frames(50)
		PadInput.press(&"block")
		await physics_frames(5)
		var hit := DamageInfo.create(1, Combat.Team.ENEMY, &"dagger_guard", Vector2(-face * 100.0, 0.0))
		hit.attacker = weakref(enemy)
		hit.origin = enemy.global_position + Vector2(0.0, -24.0)
		player.hurtbox.receive(hit)
		var was := Vector2.ZERO
		for i in 60:
			was = visual.rig.bone(&"hip").global_position
			await physics_frames(1)
			if player.facing == -face:
				break
		var jump := visual.rig.bone(&"hip").global_position.distance_to(was)
		check(jump < 2.5, "匕首朝%s 轉身那一格身體不跳（%.1f 像素）" % [side, jump])
		await physics_frames(5)
		check(held.blade_direction().x * -face > 0.9, "匕首朝%s 轉過來後刀指著他" % side)
		await physics_frames(40)
		check((player.global_position.x - enemy.global_position.x) * face > 15.0 and player.facing == -face, "匕首朝%s 完美格擋後在對方背後，面對他的背" % side)
		PadInput.release(&"block")
		await end_level(level)
	var strikes: Dictionary = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"]
	var keys: Array = strikes["ch2_escort.windup"]["keys"].slice(-2) + strikes["ch2_escort.strike"]["keys"]
	for blow: float in [-0.3, 0.0, 0.45]:
		await open_level(10.0)
		var player := _arm("melee_dagger")
		_aim(player, Vector2.RIGHT)
		await physics_frames(12)
		for key: Dictionary in keys:
			key["bones"]["arm_front_upper"] = float(key["bones"]["arm_front_upper"]) + blow
		await _blow_meets(player, 1, "匕首接%s的一棍" % {-0.3: "打高", 0.0: "平打", 0.45: "打低"}[blow])
		for key: Dictionary in keys:
			key["bones"]["arm_front_upper"] = float(key["bones"]["arm_front_upper"]) - blow
		PadInput.release(&"block")
		await end_level(level)


## 熱刃雙手格擋（NE-654）：左手一路扶著刀柄；棍子停在刀身上，不先穿過頭；反擊 0.6 秒後就能閃開或接下一刀。
func _test_blade_guard() -> void:
	var actions: Dictionary = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"]
	var keys: Array = actions["ch2_escort.windup"]["keys"].slice(-2) + actions["ch2_escort.strike"]["keys"]
	for face in [1, -1]:
		for blow: float in [-0.3, 0.0, 0.45]:
			await open_level(10.0)
			var player := _arm("melee_blade")
			_aim(player, Vector2(face, 0.0))
			await physics_frames(12)
			for key: Dictionary in keys:
				key["bones"]["arm_front_upper"] = float(key["bones"]["arm_front_upper"]) + blow
			var label := "熱刃朝%s接%s的一棍" % ["右" if face > 0 else "左", {-0.3: "打高", 0.0: "平打", 0.45: "打低"}[blow]]
			var foe := await _blow_meets(player, face, label)
			PadInput.release(&"block")
			await physics_frames(50)
			foe.fsm.transition(&"patrol")
			var close := INF
			var loose := 0
			var visual := player._visual
			await _wait_until(func() -> bool: return foe.fsm.is_in(&"windup") and foe._telegraph_left < 0.06, 300)
			PadInput.press(&"block")
			var left := -1.0
			var spent := 0.0
			var clock := -1.0
			for i in 400:
				await physics_frames(1)
				var line := foe.incoming_weapon()
				if not line.is_empty() and not player.melee.is_active():
					var brow := visual.rig.bone(&"head").global_position + Vector2(0.0, -5.0)
					close = minf(close, Geometry2D.get_closest_point_to_segment(brow, line[0], line[1]).distance_to(brow))
				loose += int(not visual.rig.second_hand_on_weapon)
				if player.melee.is_active() and left < 0.0:
					PadInput.release(&"block")  # 一直按著會在能閃開的那一刻架起來
					if clock != player.melee.time:  # 頓幀不算
						spent += player.get_physics_process_delta_time()
					clock = player.melee.time
					if player.melee.can_evade():
						left = spent
				if left >= 0.0:
					break
			for key: Dictionary in keys:
				key["bones"]["arm_front_upper"] = float(key["bones"]["arm_front_upper"]) - blow
			check(close > 7.0, "%s 剛架起來棍子也不穿過頭（最近 %.1f 像素）" % [label, close])
			check(loose == 0, "%s 左手一直扶著刀柄（放開 %d 格）" % [label, loose])
			check(left > 0.0 and left < 0.65, "%s 反擊 %.2f 秒後就能閃開" % [label, left])
			PadInput.release(&"block")
			await end_level(level)


## 鞭子的格擋（NE-654）：按一下只有一次機會，按住沒有用；抓準就捲走丟回最近那個開槍的人。
func _test_whip_guard() -> void:
	var spec := load("res://data/projectiles/grunt_shot.tres") as ProjectileSpec
	for face in [1, -1]:
		await open_level(10.0)
		var player := _arm("melee_whip")
		_aim(player, Vector2(face, 0.0))
		var side := "右" if face > 0 else "左"
		var tap := float(player.melee.guard_move()["tap"])
		var near := _dummy(110.0 * face)
		var far := _dummy(150.0 * face)
		await physics_frames(12)
		var hp := player.health.current

		PadInput.press(&"block")
		await physics_frames(2)
		check(player.is_blocking and player.is_parry_window(), "鞭子朝%s 按下就甩出去" % side)
		var ticks := 60
		while player.is_blocking and ticks > 0:
			await physics_frames(1)
			ticks -= 1
		check(ticks > 0 and player._block_time <= player.parry_window_length() + 0.05, "鞭子朝%s 按住不放也只擋一次的時間" % side)
		PadInput.release(&"block")
		await physics_frames(2)
		PadInput.press(&"block")
		await physics_frames(2)
		check(not player.is_blocking, "鞭子朝%s 甩空後馬上再按擋不了" % side)
		PadInput.release(&"block")
		var stood := player.global_position
		player._try_dash(0.0)
		check(player.state == Player.State.DASH, "鞭子朝%s 甩空後可以翻滾" % side)
		await _until(func() -> bool: return player.state == Player.State.NORMAL)
		player.global_position = stood
		player.velocity = Vector2.ZERO
		_aim(player, Vector2(face, 0.0))
		await physics_frames(int(tap * 60.0))

		var energy := player.guard
		var hits := {near: [], far: []}
		for foe: Enemy in hits:
			foe.health.damaged.connect(func(info: DamageInfo) -> void: hits[foe].append(info.amount))
		PadInput.press(&"block")
		await physics_frames(3)
		check(player.is_blocking, "鞭子朝%s 過了一會又可以擋" % side)
		var shots: Array[Projectile] = []
		for height in [-22.0, -26.0]:
			shots.append(ProjectilePool.spawn(spec, player.global_position + Vector2(face * 24.0, height), Vector2(-face, 0.0), Combat.Team.ENEMY))
		PadInput.release(&"block")
		var carried := false
		for i in 240:  # 停頓照真實時間算
			await physics_frames(1)
			carried = carried or player.whip_catch.is_holding()
			if not (hits[near] as Array).is_empty():
				break
		check(carried and player.health.current == hp and is_equal_approx(player.guard, energy), "鞭子朝%s 兩發一起捲走，不受傷也不耗格擋" % side)
		check(hits[near] == [spec.damage * 3] and (hits[far] as Array).is_empty(), "鞭子朝%s 只丟回最近的人，是一般反彈的 1.5 倍：%s" % [side, hits.values()])
		await physics_frames(60)

		near.data.move_speed = 0.001
		near.global_position.x = player.global_position.x + 60.0 * face
		var hit := DamageInfo.create(1, Combat.Team.ENEMY, &"whip_guard", Vector2(-face * 120.0, 0.0))
		hit.attacker = weakref(near)
		hit.origin = near.global_position + Vector2(0.0, -24.0)
		PadInput.press(&"block")
		await physics_frames(3)
		check(player.hurtbox.receive(hit) == Hurtbox.Result.BLOCKED and near.is_stunned(), "鞭子朝%s 接下近身的一下，對方踉蹌" % side)
		PadInput.release(&"block")
		await physics_frames(40)
		var gap: float = (near.global_position.x - player.global_position.x) * face
		check(gap > 38.0 and gap < 60.0, "鞭子朝%s 把人拉到面前，不會拉進她身體裡：%.0f 像素" % [side, gap])

		await physics_frames(40)
		PadInput.press(&"block")
		await physics_frames(20)
		check(player.hurtbox.receive(hit) == Hurtbox.Result.DAMAGED and player.health.current == hp - 1, "鞭子朝%s 按住擋不下晚到的一下" % side)
		PadInput.release(&"block")
		await end_level(level)


## 鞭子連招的「捲住 → 拉」（NE-653）：瞄準哪裡就纏哪裡，結果各不相同；沒捲到東西就從第一下重來。
func _test_whip_catch() -> void:
	var cases := [["腳", &"grunt", WhipCatch.Grip.FOOT, 0.55], ["手", &"grunt", WhipCatch.Grip.HAND, 0.0], ["頭", &"grunt", WhipCatch.Grip.HEAD, -0.2], ["身體", &"collector_brute", WhipCatch.Grip.BODY, 0.1], ["頭目的腳", &"grunt", WhipCatch.Grip.FOOT, 0.55]]
	for case: Array in cases:
		await open_level(10.0)
		var player := _arm("melee_whip")
		var foe := spawn("res://data/enemies/%s.tres" % case[1], player.global_position.x / 16.0 + 4.5)
		foe.data = foe.data.duplicate()
		foe.data.detect_range = 0.0
		foe.data.attack_range = 0.0
		foe.data.move_speed = 0.001  # 留在原地，但還是推得動的人
		foe.data.is_boss = case[0] == "頭目的腳"
		foe.health.setup(999, 0.0)
		await physics_frames(12)
		_aim(player, Vector2.from_angle(case[3]))
		var gap := foe.global_position.x - player.global_position.x
		PadInput.press(&"melee")
		await _until(func() -> bool: return player.whip_catch.is_wrapped(), 120)
		check(player.whip_catch.is_wrapped() and player.whip_catch.grip == case[2], "鞭子瞄準%s 就纏在那裡（%d，%s）" % [case[0], player.whip_catch.grip, player.whip_catch._bone])
		var charge := player.loadout.mag_in(player.loadout.active_slot)
		await physics_frames(50)
		check(player.whip_catch.is_wrapped() and player.melee.attack.get("coil", false) and (foe.data.is_boss or foe.is_stunned()), "鞭子%s 按著就一直捲住他" % case[0])
		PadInput.release(&"melee")
		await _until(func() -> bool: return player.melee.attack.get("yank", false), 5)
		check(player.melee.attack.get("yank", false) and player.whip_catch.is_wrapped() and player.loadout.mag_in(player.loadout.active_slot) == charge, "鞭子%s 放開就拉，不多花電" % case[0])
		var adrift := 0.0  # 圈離被捲的地方最遠多少（含命中停頓那幾格）
		for i in 400:
			await level.get_tree().process_frame
			if not player.whip_catch.is_wrapped():
				break
			if Fx.is_frozen(player):
				adrift = maxf(adrift, player._visual.melee_held()._coil.distance_to(player.whip_catch.snag_point()))
		check(not player.whip_catch.is_wrapped(), "鞭子%s 拉完就鬆開" % case[0])
		check(adrift < 3.0, "鞭子%s 停頓時圈留在他身上（最遠 %.1f px）" % [case[0], adrift])
		await physics_frames(24)
		var after := foe.global_position.x - player.global_position.x
		if foe.data.is_boss:
			check(foe._flight.pose() == &"" and foe.dragged_left > 0.0, "鞭子拉不動頭目，只讓他慢下來")
			await end_level(level)
			continue
		match case[2]:
			WhipCatch.Grip.FOOT:
				check(foe._flight.pose() != &"" and after > gap - 10.0, "纏住腳：絆倒在原地（%.0f → %.0f）" % [gap, after])
			WhipCatch.Grip.HAND:
				check(foe.reaction != null and foe.get_parent().get_children().any(func(node: Node) -> bool: return node is DroppedWeapon), "纏住手：武器被扯掉")
			WhipCatch.Grip.HEAD:
				check(foe._flight.pose() != &"" and after < gap - 10.0 and after > 30.0, "纏住頭：被扯過來（%.0f → %.0f）" % [gap, after])
			WhipCatch.Grip.BODY:
				check(after < gap - 10.0 and after > 30.0, "纏住身體：兩個人靠近，不疊在一起（%.0f → %.0f）" % [gap, after])
		await end_level(level)

	await open_level(10.0)
	var player := _arm("melee_whip")
	_aim(player, Vector2.RIGHT)
	var can := Throwable.new()
	can.configure(load("res://data/throwables/pipe.tres") as ThrowableData)
	can.position = player.global_position + Vector2(70.0, -2.0)
	level._entities.add_child(can)
	await physics_frames(12)
	PadInput.press(&"melee")
	await _until(func() -> bool: return player.whip_catch.is_wrapped(), 120)
	check(player.whip_catch.grip == WhipCatch.Grip.THING, "前面沒有人時捲地上的東西")
	PadInput.release(&"melee")
	await _until(func() -> bool: return player.carry.held == can, 90)
	check(player.carry.held == can, "拉一下，東西到她手上")
	can.queue_free()
	player.carry.drop()
	await end_level(level)

	await open_level(10.0)
	player = _arm("melee_whip")
	_aim(player, Vector2.RIGHT)
	PadInput.press(&"melee")
	await _until(func() -> bool: return player.melee.hold_mode == "grab", 120)
	await _until(func() -> bool: return not player.melee.is_active(), 90)
	check(not player.melee.is_active(), "什麼都沒捲到就收回來")
	await physics_frames(20)
	check(not player.melee.is_active(), "還按著也不會一直重甩")
	PadInput.release(&"melee")
	await physics_frames(3)
	player._try_melee()
	check(player.melee_pose() == "mono_whip_lash", "放開再按，從連招第一下開始（%s）" % player.melee_pose())
	await end_level(level)

	await open_level(10.0)
	player = _arm("melee_whip")
	var held := _dummy(72.0)
	await physics_frames(3)
	PadInput.press(&"melee")
	await _until(func() -> bool: return player.whip_catch.is_wrapped(), 120)
	await _until(func() -> bool: return player.melee.attack.get("yank", false), 120)
	check(player.melee.attack.get("yank", false) and is_instance_valid(held), "一直按著，時間到了自己拉")
	PadInput.release(&"melee")
	await end_level(level)


func _test_paid_cancels_and_facing() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	var enemy := _dummy(20.0)
	await physics_frames(3)
	player._try_melee()
	var direction := player._melee_direction(player._melee_attack)
	_aim(player, Vector2.LEFT)
	await physics_frames(1)
	check(player.facing == 1 and player._melee_direction(player._melee_attack).is_equal_approx(direction), "aim changes during windup do not rotate the paid swing")
	var ticks := 120
	while not player.is_melee_cancellable() and ticks > 0:
		await physics_frames(1)
		ticks -= 1
	check(player._melee_landed and ticks > 0, "locked original-facing swing lands and reaches its paid cancel window")
	PadInput.press(&"block")
	player._update_blocking()
	PadInput.release(&"block")
	check(player.is_blocking and player._melee_phase == Player.MeleePhase.NONE and player._melee_index == 0 and player._melee_commands.remaining() == 0.0, "guard at a paid cancel window ends the old action and keeps the chain for a weapon that blocks")
	await end_level(level)
	await open_level(10.0)
	player = level.player # 槍械的預設近戰，有真命中後才准許射擊取消。
	_aim(player, Vector2.RIGHT)
	enemy = _dummy(20.0)
	await physics_frames(3)
	player._try_melee()
	ticks = 120
	while not player.is_melee_cancellable() and ticks > 0:
		await physics_frames(1)
		ticks -= 1
	var ammo := player.loadout.mag_in(0)
	player._try_fire()
	check(player.loadout.mag_in(0) == ammo - 1 and player._melee_phase == Player.MeleePhase.NONE and player._melee_index == -1, "gun fire after a landed paid cancel consumes ammo and clears the melee chain")
	await end_level(level)
	await open_level(10.0)
	player = _arm("melee_maul")
	enemy = _dummy(20.0)
	enemy._is_finishable = true
	await physics_frames(3)
	var charge := player.loadout.mag_in(player.loadout.active_slot)
	check(player._try_melee() and player.state == Player.State.NORMAL and player.loadout.mag_in(player.loadout.active_slot) == charge - 1, "armed melee never replaces a paid swing with a free nearby finisher")
	var info := DamageInfo.create(999, Combat.Team.ENEMY, &"test")
	player.health.kill(info)
	_event_tap(&"melee")
	await level.get_tree().process_frame
	check(player._melee_commands.remaining() == 0.0 and not player._try_melee(), "dead state rejects buffered event and direct commands")
	await end_level(level)


func _test_tail_contacts() -> void:
	var offsets := [20.0, 24.0, 24.0, 50.0, 72.0]
	for id in WEAPONS:
		await open_level(10.0)
		var player := _arm(id)
		var weapon := player.loadout.active_weapon()
		var set := MeleeData.set_of(weapon)
		Progression.add_credits(1000)
		Progression.buy_upgrade(weapon, Progression.find_upgrade(set.extension_upgrade()))
		if set.combo().any(func(move: String) -> bool: return set.attack(move).get("auto", false)):
			player._try_melee()  # 這裡只看尾招：前面打到人才接的那一下直接當作做完
			player.melee.end(true)
			player.melee.chain = set.combo(true)
			player.melee.index = set.combo().size() - 1
			player.melee.combo_left = 1.0
			player.melee.cooldown_left = 0.0
		else:
			for step in set.combo().size():
				await _tap_step(player, step)
				await _finish_swing(player)
		var target := _dummy(offsets[WEAPONS.find(id)])
		var far := _dummy(220.0)
		var close: Enemy
		if id in ["melee_glaive", "melee_whip"]:
			close = _dummy(14.0)
		await physics_frames(3)
		check(player._try_melee() and player._melee_index == set.combo().size(), "%s actual tail starts for contact testing" % id)
		var expected := int(player._melee_attack.damage)
		var contacts: Array = []
		target.health.damaged.connect(func(info: DamageInfo) -> void:
			var window: Dictionary = MeleeMove.hits(player.melee.attack)[player.melee.hit_window]
			contacts.append({"phase": player.melee.phase, "at": float(window["at"]), "end": float(window["at"]) + float(window["length"]), "resolved_to": player.melee._contact_current, "point": info.contact_point}))
		var limit := 240
		while contacts.is_empty() and player._melee_phase in [Player.MeleePhase.WINDUP, Player.MeleePhase.ACTIVE] and limit > 0:
			await physics_frames(1)
			limit -= 1
		check(limit > 0 and player._melee_landed and contacts.size() == 1 and contacts[0]["phase"] == Player.MeleePhase.ACTIVE
				and contacts[0]["resolved_to"] >= contacts[0]["at"] - MeleeMove.EPSILON and contacts[0]["resolved_to"] <= contacts[0]["end"] + MeleeMove.EPSILON
				and (contacts[0]["point"] as Vector2).is_finite(), "%s tail deals damage only at its actual active window" % id)
		if player._melee_phase == Player.MeleePhase.ACTIVE:
			player._melee_hit_pass()
		await _finish_swing(player)
		check(999 - target.health.current == expected, "%s entire sweep plus repeated query hits a HealthComponent exactly once" % id)
		check(far.health.current == 999, "%s tail cannot hit a distant target" % id)
		if is_instance_valid(close):
			check(close.health.current == 999, "%s optional tail preserves its close dead zone" % id)
		await end_level(level)


## Real callers, not direct pool/fire substitutes. No frame runs between corruption
## and the attempt, so every observable side effect belongs to that one attempt.
func _test_real_shot_preflight() -> void:
	await open_level(10.0)
	var player := level.player
	var vehicle := Vehicle.new()
	vehicle.configure((load("res://data/vehicles/bulwark.tres") as VehicleData).duplicate(true))
	level._entities.add_child(vehicle)
	var sounds := [0]
	var on_sound := func(_id: StringName) -> void: sounds[0] += 1
	Sfx.sound_played.connect(on_sound)
	var saved_marks := InputFeel._marks.duplicate()
	for fault: String in ["spec_nan", "spec_huge", "spec_damage", "spec_style", "spec_identity", "missing_spec", "sound", "direction", "bloom", "combined_spread", "rate_nan", "rate_zero", "rate_huge"]:
		var weapon := (load("res://data/weapons/rifle.tres") as WeaponData).duplicate(true)
		weapon.id = StringName("test_no_such_weapon_preflight_" + fault)
		weapon.projectile = weapon.projectile.duplicate() # External resources are not deep-cloned by duplicate(true).
		weapon.recoil = 64.0 # Valid test data makes accidental recoil observable.
		player.loadout.reset(weapon)
		weapon = player.loadout.active_weapon()
		player.velocity = Vector2.ZERO
		player._visual._input.recoil = 0.0
		player._fire_cooldown_left = 0.0
		player._melee_cooldown_left = 0.0
		player.aim_dir = Vector2.RIGHT
		player.aim_bloom = 0.0
		player.cyber.debug_set_ability(null)
		match fault:
			"spec_nan": weapon.projectile.speed = NAN
			"spec_huge": weapon.projectile.speed = 1e308
			"spec_damage": weapon.projectile.damage = 2147483647
			"spec_style": weapon.projectile.visual_style = "test_no_such_style"
			"spec_identity": weapon.projectile.source_id = &""
			"missing_spec": weapon.projectile = null
			"sound": weapon.fire_sound = &"test_no_such_sound"
			"direction": player.aim_dir = Vector2(NAN, 0.0)
			"bloom": player.aim_bloom = NAN
			"combined_spread":
				weapon.random_spread_degrees = 360.0
				player.aim_bloom = 1.0
			"rate_nan", "rate_zero", "rate_huge":
				var ability := CyberAbilityData.new()
				ability.magnitude = NAN if fault == "rate_nan" else (-1.0 if fault == "rate_zero" else 1e308)
				player.cyber.debug_set_ability(ability)
				player.cyber._active_left = 1.0
		InputFeel.mark(&"shoot")
		var before := _shot_state(player, vehicle, sounds[0])
		var bloom_before := player.aim_bloom
		player._try_fire()
		var after := _shot_state(player, vehicle, sounds[0])
		for key: String in before:
			check(before[key] == after[key], "real Player rejects %s before %s changes" % [fault, key])
		check((is_nan(bloom_before) and is_nan(player.aim_bloom)) or bloom_before == player.aim_bloom, "real Player rejects %s before bloom changes" % fault)
		print("NE237_SHOT_PREFLIGHT ", JSON.stringify({"caller":"Player", "fault":fault, "before":before, "after":after}))
		# Player-only bloom/overclock inputs are not vehicle inputs.
		if fault not in ["bloom", "combined_spread", "rate_nan", "rate_zero", "rate_huge"]:
			player.velocity = Vector2.ZERO # Isolate this caller from the preceding rejected-shot red.
			vehicle.data.weapon = weapon
			vehicle.aim_dir = player.aim_dir
			vehicle._fire_cooldown = 0.0
			before = _shot_state(player, vehicle, sounds[0])
			vehicle._try_fire()
			after = _shot_state(player, vehicle, sounds[0])
			for key: String in before:
				check(before[key] == after[key], "real Vehicle rejects %s before %s changes" % [fault, key])
			print("NE237_SHOT_PREFLIGHT ", JSON.stringify({"caller":"Vehicle", "fault":fault, "before":before, "after":after}))
		player.velocity = Vector2.ZERO
		player.aim_dir = Vector2.RIGHT
		player.aim_bloom = 0.0
		player.cyber.debug_set_ability(null)
		vehicle.aim_dir = Vector2.RIGHT
	# Exhaustion is graceful degradation of an accepted shot, not unsafe data.
	var valid := (load("res://data/weapons/rifle.tres") as WeaponData).duplicate(true)
	player.loadout.reset(valid)
	vehicle.data.weapon = valid
	for i in ProjectilePool.MAX_SIZE:
		ProjectilePool.spawn(valid.projectile, Vector2(160.0, 280.0), Vector2.RIGHT, Combat.Team.PLAYER)
	check(ProjectilePool.active_count() == ProjectilePool.MAX_SIZE, "the real projectile pool is exhausted for the valid-shot control")
	var mag := player.loadout.mag_in(player.loadout.active_slot)
	var sound_before: int = sounds[0]
	player._fire_cooldown_left = 0.0
	player._try_fire()
	check(player.loadout.mag_in(player.loadout.active_slot) == mag - valid.ammo_per_shot and player._fire_cooldown_left == valid.fire_interval, "a valid full-pool Player shot still pays ammo and cooldown")
	check(sounds[0] > sound_before and player._visual._input.recoil == 1.0, "a valid full-pool Player shot retains accepted feedback")
	sound_before = sounds[0]
	vehicle._fire_cooldown = 0.0
	vehicle._try_fire()
	check(vehicle._fire_cooldown == valid.fire_interval and sounds[0] > sound_before, "a valid full-pool Vehicle shot retains cooldown and feedback")
	check(ProjectilePool.active_count() == ProjectilePool.MAX_SIZE, "full-pool caller controls do not exceed the work/storage budget")
	Sfx.sound_played.disconnect(on_sound)
	InputFeel._marks = saved_marks
	await end_level(level)


func _shot_state(player: Player, vehicle: Vehicle, sound_count: int) -> Dictionary:
	return {"mag":player.loadout.mag_in(player.loadout.active_slot), "cooldown":player._fire_cooldown_left,
		"velocity":player.velocity, "visual_recoil":player._visual._input.recoil,
		"vehicle_cooldown":vehicle._fire_cooldown,
		"sounds":sound_count, "particles":Fx.particle_count(), "projectiles":ProjectilePool.active_count(),
		"muzzle_marks":WeaponSystem._last_muzzle_fx.duplicate(), "input_marks":InputFeel._marks.duplicate(), "input_samples":InputFeel.samples}


## The paid role belongs to the frozen chain, even if live definitions or their
## extension label are edited after the preceding real action has finished.
func _test_frozen_paid_tail_refusal() -> void:
	for id: String in ["melee_dagger", "melee_maul"]:
		for fault: String in ["guard_cost", "cancel_after", "missing_tail", "role_relabel"]:
			await open_level(10.0)
			var player := _arm(id)
			var weapon := player.loadout.active_weapon()
			var set := MeleeData.set_of(weapon)
			Progression.add_credits(1000)
			check(Progression.buy_upgrade(weapon, Progression.find_upgrade(set.extension_upgrade())), "%s/%s unlocks a real optional tail" % [id, fault])
			var base_count := set.combo().size()
			var tail_id := str(set.combo(true).back())
			_give_someone_to_hit(set)
			await physics_frames(3)
			for step in base_count:
				check(await _tap_step(player, step), "%s/%s naturally executes preceding step %s" % [id, fault, step])
				await _finish_swing(player)
			check(player._melee_chain.size() == base_count + 1 and str(player._melee_chain.back()) == tail_id, "%s/%s has the paid tail in its frozen chain" % [id, fault])
			var live := set.live_attack(tail_id)
			var saved_tail := live.duplicate(true)
			var saved_extension: Dictionary = (set._data.extension as Dictionary).duplicate(true)
			match fault:
				"guard_cost": live[String("guard_cost")] = 0.0
				"cancel_after": live[String("cancel_after")] = 0.0
				"missing_tail": (set._data.attacks as Dictionary).erase(tail_id)
				"role_relabel":
					live[String("guard_cost")] = 0.0
					(set._data.extension as Dictionary)[String("attack")] = str(set.combo()[0])
			var original_path := set.path
			set.path += "/test_no_such_attack_live_tail" # Label only this deliberate, post-load negative control.
			var charge := player.loadout.mag_in(player.loadout.active_slot)
			var guard_before := player.guard
			var input_before := InputFeel.samples
			check(not player._try_melee(), "%s/%s refuses a corrupted frozen paid tail, never a free fallback" % [id, fault])
			check(player._melee_phase == Player.MeleePhase.NONE and player._melee_index == -1 and player._melee_chain.is_empty(), "%s/%s refusal clears only the stale continuation" % [id, fault])
			check(player.guard == guard_before and player.loadout.mag_in(player.loadout.active_slot) == charge and InputFeel.samples == input_before, "%s/%s refuses before guard, charge or input resolution" % [id, fault])
			check(player._melee_commands.remaining() == 0.0 and player._melee_buffer_left == 0.0, "%s/%s leaves no buffered free tail" % [id, fault])
			print("NE237_FROZEN_TAIL ", JSON.stringify({"weapon":id,"fault":fault,"tail":tail_id,"phase":player._melee_phase,"guard_before":guard_before,"guard_after":player.guard,"charge_before":charge,"charge_after":player.loadout.mag_in(player.loadout.active_slot)}))
			# Restore authoritative cached JSON before any await or next fixture.
			set.path = original_path
			(set._data.attacks as Dictionary)[tail_id] = saved_tail
			set._data[String("extension")] = saved_extension
			player._end_melee(false)
			check(set.validate().is_empty(), "%s/%s restores the original valid live definition" % [id, fault])
			var fallback := set.attack("test_no_such_attack_base_move")
			check(not fallback.is_empty() and float(fallback.guard_cost) == 0.0 and float(fallback.windup) > 0.0, "normal missing-base fallback is still a safe light attack")
			await end_level(level)


## 近戰動作品質（NE-488）：每一招在真的遊戲裡從待機出手播完再待機，逐格量（tests/helpers/melee_motion_checks.gd）——
## 刃尖最快在出招段、出手時不停住再走、骨盆有轉、頭比胸穩、踩地的腳不滑、收招接回待機不跳、握點在掌心（雙手武器後手在桿上）；
## 朝左朝右都量。再用三個故意改壞的對照證明同一套檢查抓得到：手的路徑每個關鍵點都停住、握點移開、骨盆不轉。
const MOTION_WEAPONS: Array[String] = ["melee_dagger", "melee_blade", "melee_glaive", "melee_maul", "melee_whip"]


## 閃避與空中接招的資料（NE-237）：每把武器兩招都有、名稱對得到、格式完整；寫錯時檢查要指出是哪一欄。
func _test_link_data() -> void:
	for id in LINKED_WEAPONS:
		var set := MeleeData.set_of(_weapon(id))
		check(set.link_moves().size() == MeleeSet.LINKS.size(), "%s has its own move out of a dash and in the air" % id)
	var raw: Dictionary = (load("res://data/melee/thermal_blade.json") as JSON).data.duplicate(true)
	raw["links"] = {"dash": "cut_1", "roof": "fall_cut"}
	raw["attacks"]["cut_1"]["evade_after"] = 9.0
	raw["attacks"]["lunge"]["evade_windup"] = true
	var problems := MeleeSet.definition_problems(raw, "test")
	for text: String in ["test/links/dash must be its own move", "test/links/roof unknown", "test/attacks/cut_1/evade_after", "test/attacks/lunge/evade fields"]:
		check(_mentions(problems, text), "broken link data is reported: %s" % text)


func _until(condition: Callable, limit := 90) -> int:
	var frames := 0
	while not condition.call() and frames < limit:
		await physics_frames(1)
		frames += 1
	return frames


func _test_dash_and_air_links() -> void:
	for id in LINKED_WEAPONS:
		await open_level(10.0)
		var player := _arm(id)
		# 按鍵緩衝平常用真實時間；電腦很忙時一格拖很久，按鍵會先過期。
		player.melee.commands.set_script(preload("res://tests/helpers/melee_physics_clock.gd"))
		player.melee.commands.player = player
		var set := MeleeData.set_of(_weapon(id))
		await physics_frames(3)
		# 閃避一開始就按近戰：閃避先走，尾段才出手，出的是閃避接攻擊那一招；之後接連段第二下。
		player._try_dash(1.0)
		_event_tap(&"melee")
		check(player.state == Player.State.DASH and player._melee_phase == Player.MeleePhase.NONE, "%s: an early press does not cut the dash short" % id)
		var waited: int = await _until(func() -> bool: return player._melee_phase != Player.MeleePhase.NONE, 20)
		check(waited < 14 and player.melee_pose() == str(set.attack(set.link("dash"))["pose"]) and player._melee_index == 0,
				"%s: the press comes out as the dash move at the end of the dash (%d frames)" % [id, waited])
		await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.RECOVERY)
		while player._melee_phase == Player.MeleePhase.RECOVERY and player._melee_time < float(player._melee_attack["recovery"]) - 0.08:
			await physics_frames(1)
		if set.combo().size() > 1:
			_event_tap(&"melee")
			await _until(func() -> bool: return player._melee_index == 1, 20)
			check(player._melee_index == 1 and player.melee_pose() == str(set.attack(str(set.combo()[1]))["pose"]), "%s: the dash move leads into the second step of the combo" % id)
		await _finish_swing(player)
		await physics_frames(int(set.combo_window() * 60.0) + 5)
		# 敵人就在前面：到打得到的距離就出手，不會穿過他才揮。
		var reach := float(set.attack(set.link("dash"))["range"])
		for far: float in [0.75, 1.3]:
			player.loadout.reset(_weapon(id))
			player._dash_cooldown_left = 0.0
			player._melee_cooldown_left = 0.0
			player.facing = 1
			var near := _dummy(reach * far)
			await physics_frames(2)
			var near_hp := near.health.current
			player._try_dash(1.0)
			_event_tap(&"melee")
			await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.ACTIVE, 40)
			check(player.global_position.x < near.global_position.x, "%s: a dash into a foe %d px away strikes before running through it" % [id, reach * far])
			await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.RECOVERY, 40)
			check(near.health.current < near_hp or near.is_dying(), "%s: the dash move hits a foe %d px away" % [id, reach * far])
			near.queue_free()
			await _finish_swing(player)
			await physics_frames(int(set.combo_window() * 60.0) + 5)
		# 跳起來按近戰：空中招；輕招只托一次，重招舉著落到地面才打出去。
		player.loadout.reset(_weapon(id))
		player._melee_cooldown_left = 0.0
		player.velocity.y = -player.tuning.jump_velocity
		await physics_frames(4)
		player._coyote_left = 0.0  # 真的起跳會清掉這段時間；這裡是直接給速度
		_event_tap(&"melee")
		await _until(func() -> bool: return player._melee_phase != Player.MeleePhase.NONE, 10)
		var air := set.attack(set.link("air"))
		check(player.melee_pose() == str(air["pose"]), "%s: a press in the air is the air move" % id)
		if id == "melee_blade":
			# 蓄勢收膝、雙手握刀。
			var rig: CharacterRig = player._visual.rig
			await _until(func() -> bool: return player.melee_pose_progress() > 0.34)
			check(rig.bone(&"leg_front_lower").rotation > 1.2 and rig.second_hand_on_weapon, "%s: the air cut tucks the knees with both hands on the blade" % id)
		if air.has("plunge"):
			var early := [false]
			await _until(func() -> bool:
				early[0] = early[0] or (player._melee_phase == Player.MeleePhase.ACTIVE and not player.is_on_floor())
				return player._melee_phase == Player.MeleePhase.ACTIVE)
			check(player.is_on_floor() and not early[0], "%s: the plunge strikes on landing, not in the air" % id)
		elif air.has("lift"):
			await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.ACTIVE)
			check(player.velocity.y <= -float(air["lift"]) + 40.0, "%s: the first air swing holds the body up" % id)
			player._end_melee(false)
			player.velocity.y = 100.0
			player._try_melee()
			await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.ACTIVE or player.is_on_floor())
			check(player.velocity.y > 0.0 or player.is_on_floor(), "%s: a second air swing cannot hover" % id)
		await _until(func() -> bool: return player.is_on_floor())
		if id == "melee_blade":
			var bent := [0.0]
			await _until(func() -> bool:
				bent[0] = maxf(bent[0], player._visual.rig.animator._land_x)
				return bent[0] > 0.6, 20)
			check(bent[0] > 0.6, "%s: the landing after the air cut bends the knees (%.2f)" % [id, bent[0]])
		await _finish_swing(player)
		await end_level(level)


## 取消點（NE-237）：揮空也有閃避的時間點，但不能更早；命中後換槍可以馬上開火，揮空換槍照樣要等。
func _test_evade_windows() -> void:
	await open_level(10.0)
	var player := _arm("melee_blade")
	await physics_frames(3)
	player._try_melee()
	await physics_frames(1)
	player._try_dash(-1.0)
	check(player.state == Player.State.DASH and player._melee_phase == Player.MeleePhase.NONE, "a light swing can be dodged out of during its windup")
	await _until(func() -> bool: return player.state == Player.State.NORMAL)
	await physics_frames(40)
	player._try_melee()
	var after := float(player._melee_attack["evade_after"])
	await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.ACTIVE)
	player._try_dash(1.0)
	check(player.state != Player.State.DASH and player._dash_buffer_left > 0.0, "a dodge pressed during the strike waits")
	var spent := [0.0]
	await _until(func() -> bool:
		if player._melee_phase == Player.MeleePhase.RECOVERY:
			spent[0] = player._melee_time
		return player.state == Player.State.DASH)
	check(player.state == Player.State.DASH and spent[0] >= after - 0.04, "a miss lets the buffered dodge out at its own point (%.2f of %.2f)" % [spent[0], after])
	await end_level(level)
	for hit: bool in [true, false]:
		await open_level(10.0)
		player = _arm("melee_blade")
		if hit:
			_dummy(20.0)
		await physics_frames(3)
		player._try_melee()
		await _until(func() -> bool: return player._melee_phase == Player.MeleePhase.RECOVERY and player.melee.can_evade())
		player.loadout.select(0)
		check((player._melee_cooldown_left <= 0.0) == hit, "switching to the gun after a %s" % ("hit costs nothing more" if hit else "miss still pays the rest"))
		Fx.thaw_all()
		if hit:
			var visual := player._visual
			await physics_frames(1)
			_aim(player, Vector2.RIGHT)
			visual.set_weapon_visual(player.visual_id_of_active_weapon())
			visual.firing_muzzle()
			var barrel := visual.rig.weapon_root().global_transform.x.normalized()
			check(absf(barrel.angle()) < 0.12, "the first shot after a melee hit leaves a raised gun (%.2f rad off)" % barrel.angle())
		await end_level(level)


func _test_motion_quality() -> void:
	await open_level(10.0)
	# 一個畫面只跑一個物理步：每一格都取得到樣，速度與跳格才量得準（和逐格量測工具相同）。
	var steps_before := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	for id: String in MOTION_WEAPONS + ["melee_blade:thermal_blade_10"]:
		var set := MeleeData.set_of(_weapon(id))
		var moves: Array = set.combo(true)
		if not set.hold().is_empty():
			moves.append(str(set.hold()["attack"]))
		if not set.link("dash").is_empty():
			moves.append(set.link("dash"))
		for move: Variant in moves:
			for facing: int in [1, -1]:
				var result := await _motion_trace(id, set, str(move), facing, "")
				check(result.is_empty(), "%s/%s facing %d moves cleanly %s" % [id, move, facing, result])
	# 故意改壞的對照：同一招、同一套量法，要失敗並說出是哪一項。
	var set := MeleeData.set_of(_weapon("melee_blade"))
	var linear := await _motion_trace("melee_blade", set, "cut_1", 1, "linear")
	check(_mentions(linear, "hand path stops and restarts"), "a path that stops at every key is caught: %s" % linear)
	var off := await _motion_trace("melee_blade", set, "cut_1", 1, "grip-off")
	check(_mentions(off, "off the palm"), "a grip moved off the palm is caught: %s" % off)
	var stiff := await _motion_trace("melee_blade", set, "cut_1", 1, "no-hip")
	check(_mentions(stiff, "pelvis turns only"), "a swing without the pelvis is caught: %s" % stiff)
	Engine.max_physics_steps_per_frame = steps_before
	await end_level(level)


func _mentions(problems: PackedStringArray, text: String) -> bool:
	for line in problems:
		if line.contains(text):
			return true
	return false


func _motion_trace(id: String, set: MeleeSet, move: String, facing: int, negative: String) -> PackedStringArray:
	var player := _arm(id)
	player._interrupt_melee()
	player.loadout.reset(_weapon(id))  # 每一招都從滿電開始（錘與鞭每揮耗電）
	player._melee_combo_left = 0.0
	player.velocity = Vector2.ZERO
	player.facing = facing
	_aim(player, Vector2(facing, 0))
	MeleeMotionChecks.from_same_stance(player)
	await physics_frames(40)
	var origin := player.global_position
	var frames: Array = [MeleeMotionChecks.sample(player, "idle", -1.0, origin, facing)]
	if not player._start_melee_attack(false):
		return PackedStringArray(["did not start"])
	player._melee_attack = MeleeMotionChecks.in_place(set.attack(move, move == set.extension_attack()))
	var attack: Dictionary = player._melee_attack
	if negative == "linear":
		MeleeMotionChecks.stop_every_key(attack)
	var follow_end := MeleeMotionChecks.follow_end(attack)
	var tail := 0
	var guard := 0
	while (player.melee_pose_progress() >= 0.0 or tail < 20) and guard < 300:
		await runner.get_tree().physics_frame
		await runner.get_tree().process_frame
		guard += 1
		if player.melee_pose_progress() < 0.0:
			tail += 1
		var held := player._visual.melee_held()
		if negative == "grip-off":
			held._origin += held._direction * 3.0
		var frame := MeleeMotionChecks.sample(player, MeleeMotionChecks.phase_of(player.melee_pose_progress(), follow_end), player.melee_pose_progress(), origin, facing)
		if negative == "no-hip":
			frame["bones"]["hip"] = 0.0
		frames.append(frame)
	player.facing = 1
	_aim(player, Vector2.RIGHT)
	var summary := MeleeMotionChecks.summarize(frames)
	summary["path_stops"] = MeleeMotionChecks.path_stops(attack)
	summary["spins"] = attack.has("spin")
	if attack.has("lift"):
		summary["sink"] = 0.0  # 輕武器的空中招在這裡是站著量的，砍到腳下是本來的動作；落地才砸的招照樣檢查
	return MeleeMotionChecks.problems(summary, MeleeMove.hits(attack).size(), MeleeMove.hands(attack) == 2, 0.0 if attack.get("yank", false) else float(attack["range"]),
			str((attack["trail"] as Dictionary).get("style")) == "lash")
