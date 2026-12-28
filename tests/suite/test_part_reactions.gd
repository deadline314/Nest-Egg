class_name PartReactionSuite
extends EnemySuiteBase
## 打中敵人身上特定的東西（NE-610）：守衛的槍掉了會去撿、狙擊手的瞄準鏡碎了就瞄不準、噴火兵的管線破了被火推著轉。
## 每一種只發生一次、演完照常打、死了會收乾淨；掉在地上的槍不是掉落物。

const SNIPER_PATH := "res://data/enemies/sniper.tres"
const FLAMER_PATH := "res://data/enemies/flamer.tres"
const PISTOL_SHOT := "res://data/projectiles/pistol_shot.tres"


func run() -> void:
	_test_data()
	await _test_gun_fetched()
	await _test_gun_kicked()
	await _test_dazed_as_long()
	await _test_scope()
	await _test_fuel_jet()
	await _test_dies_midway()
	await _test_every_reaction_runs_once()
	await _test_visor()
	await _test_shield_feet()
	await _test_bag()
	await _test_gas()
	await _test_phone()
	await _test_cloak()
	await _test_cash()
	await _test_cash_kept()
	await _test_chain()
	await _test_cart()
	await _test_cart_spares_owner()
	await _test_cart_ram()
	await _test_shield_throw()
	await _test_habit_kept()
	await _test_shot_through()
	await _test_rotor()
	await _test_shock_reaches_the_pack()
	await _test_turret_shoots_its_own()
	await _test_rail_cannon_falls()
	await _test_machines_go_limp()
	await _test_machines_turn()
	await _test_mimic_jams()
	await _test_gecko_falls()
	await _test_worm_sac()
	await _test_serpent_beached()
	await _test_waist_gear()
	await _test_cloth_and_heads()
	await _test_weapon_marks()
	await _test_spatter()


## 每一筆都要真的演得出來：反應存在、動作存在而且是他自己的。
func _test_data() -> void:
	var enemies: Dictionary = RigLibrary.load_json(PartWear.PATH)["enemies"]
	var actions: Dictionary = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"]
	var reactions := 0
	for id: String in enemies:
		for part: String in enemies[id]:
			var spec: Dictionary = enemies[id][part].get("reaction", {})
			if spec.is_empty():
				continue
			reactions += 1
			check(ResourceLoader.exists(PartReaction.DIR % spec.get("kind", "")), "%s.%s names a reaction that exists (%s)" % [id, part, spec.get("kind", "")])
			for sound: Array in spec.get("sounds", []):
				check(Sfx.has_sound(StringName(str(sound[1]))), "%s.%s plays a sound that exists (%s)" % [id, part, sound[1]])
			var pose := str(spec.get("pose", ""))
			if pose.is_empty():
				continue  # 沒有專屬動作的（機器照平常走路、無人機整台打轉）
			var needs := ["cart_hold", "cart_ready", "cart_push", "startle"] if spec["kind"] == "ram_cart" else ["disarmed", "scoop", "draw"]
			for wanted: String in ([pose] if "." in pose else needs.map(func(part: String) -> String: return pose + "." + part)):
				check(actions.has(wanted), "%s.%s has the pose %s" % [id, part, wanted])
	check(reactions >= 3, "at least three enemies have a reaction of their own (%d)" % reactions)


func _hit_part(enemy: Enemy, bone: StringName, amount := 1, from := -1.0) -> void:
	var info := hit(amount, true, enemy.global_position + Vector2(60.0 * from, -20.0))
	info.bone = bone
	info.knockback = Vector2(-40.0 * from, 0.0)
	enemy.hurtbox.receive(info)


## 真的從正面朝他握槍的手開兩槍：手要挨兩點傷害槍才會掉。
func _shoot_hand(guard: Enemy) -> void:
	for i in 2:
		if guard.held_weapon == "":
			return
		shoot_from(guard.rig.bone(&"hand_front").global_position + Vector2(guard.facing * 70.0, 0.0), Vector2(-guard.facing, 0.0), PISTOL_SHOT)
		await physics_frames(14)


func _gun() -> DroppedWeapon:
	for node in level._entities.get_children():
		if node is DroppedWeapon and not node.is_queued_for_deletion():
			return node
	return null


func _test_gun_fetched() -> void:
	await open_level(6.0)
	var guard := spawn(GRUNT_PATH, 18.0)
	guard.facing = -1
	await physics_frames(20)
	guard.set("_route", [{}, {}] as Array[Dictionary])
	_hit_part(guard, &"hand_front", 2)
	check(guard.held_weapon == "smg" and guard.reaction == null, "a guard still climbing in keeps his gun")
	guard.set("_route", [] as Array[Dictionary])
	guard.health.setup(guard.data.max_health, 0.0)
	await physics_frames(40)
	var pickups := level._entities.find_children("*", "Pickup", true, false).size()
	await _shoot_hand(guard)
	check(guard.held_weapon == "" and guard.rig.weapon_def().is_empty() and _gun() != null, "a shot in the gun hand knocks the gun out of it")
	check(guard.reaction != null and not guard.is_dying(), "he is alive and busy with his gun")
	var gap := INF
	var frames := 0
	while guard.held_weapon == "" and frames < 300:
		var gun := _gun()
		if gun != null:
			gap = guard.rig.bone(&"hand_front").global_position.distance_to(gun.grip_point())
		await physics_frames(1)
		frames += 1
	check(guard.held_weapon == "smg" and _gun() == null, "he picks the same gun up again after %d frames" % frames)
	check(gap < 4.0, "his hand is on the gun when he takes it (%.1f px away)" % gap)
	check(frames > 60, "losing the gun buys the player at least a second (%d frames)" % frames)
	await physics_frames(60)
	check(guard.reaction == null, "he goes back to fighting")
	check(await wait_state(guard, &"aim", 420), "he aims again afterwards")
	_hit_part(guard, &"hand_front")
	check(guard.held_weapon == "smg" and _gun() == null, "it only happens once for each guard")
	check(level._entities.find_children("*", "Pickup", true, false).size() == pickups, "the gun on the floor is not loot")
	await end_level(level)


func _test_gun_kicked() -> void:
	await open_level(6.0)
	var guard := spawn(GRUNT_PATH, 14.0)
	guard.facing = -1
	await physics_frames(20)
	_hit_part(guard, &"hand_front", 2)
	for i in 90:
		await physics_frames(1)
		if _gun() != null and _gun().is_resting():
			break
	var before := _gun().global_position.x
	level.player.global_position = _gun().global_position + Vector2(0.0, 0.0)
	level.player.velocity = Vector2(140.0, 0.0)
	_gun()._watch_feet()
	check(_gun().velocity.x > 100.0, "running over the gun kicks it away")
	await physics_frames(40)
	check(_gun() == null or _gun().global_position.x > before + 40.0, "the kicked gun slides away from where it lay")
	for i in 420:
		await physics_frames(1)
		if guard.held_weapon != "":
			break
		var gun := _gun()
		if gun != null and gun.is_resting() and absf(gun.global_position.x - guard.global_position.x) < 40.0:
			gun.velocity = Vector2(200.0, -90.0)
			gun._resting = false
	check(guard.held_weapon == "pistol", "a guard who cannot reach his gun draws a pistol (%s)" % guard.held_weapon)
	await physics_frames(60)
	place_player(6.0)
	check(await wait_state(guard, &"aim", 600), "he fights on with the pistol")
	check(guard._muzzle().distance_to(guard.rig.muzzle_global()) < 0.1, "his shots leave from the pistol")
	await end_level(level)


## 打特別的地方不會讓他更快恢復：同一下讓他撐不住時，至少和平常站不穩一樣久。
func _test_dazed_as_long() -> void:
	await open_level(6.0)
	var guard := spawn(GRUNT_PATH, 18.0)
	await physics_frames(20)
	_hit_part(guard, &"hand_front", 2)
	check(guard.can_be_finished(), "the same hit still leaves him open to a finisher")
	var frames := 0
	while guard.reaction != null and guard.reaction._phase == &"hurt" and frames < 200:
		await physics_frames(1)
		frames += 1
	check(frames >= int(guard.data.stagger_duration * 60.0) - 2, "he stays helpless as long as before (%d frames)" % frames)
	await end_level(level)


func _test_scope() -> void:
	await open_level(8.0)
	var sniper := spawn(SNIPER_PATH, 24.0) as Sniper
	sniper.facing = -1
	check(await wait_state(sniper, &"sweep", 400), "the sniper starts aiming")
	await physics_frames(20)
	var scope := sniper.weapon_part_point(&"scope")
	check(scope.is_finite(), "his scope is a part of its own")
	shoot_from(scope + Vector2(-90.0, 16.0), Vector2(90.0, -16.0).normalized(), PISTOL_SHOT)  # 主角站著往上打，子彈先擦過他扶槍的手
	await physics_frames(12)
	check(sniper.scope_broken and sniper.reaction != null, "a bullet through the scope breaks it")
	check(sniper.held_weapon == "sniper_scope_broken" and RigLibrary.weapon("sniper_scope_broken").get("size") == RigLibrary.weapon("sniper").get("size"), "and one can see it on the rifle")
	check(not sniper.weapon_part_point(&"scope").is_finite(), "a broken scope no longer stops bullets")
	var from := sniper.global_position.x
	for i in 300:
		await physics_frames(1)
		if sniper.reaction == null:
			break
	check(sniper.reaction == null and absf(sniper.global_position.x - from) > 40.0, "he moves somewhere else (%.0f px)" % absf(sniper.global_position.x - from))
	place_player(8.0)
	level.player.health.setup(999, 0.0)
	check(await wait_state(sniper, &"lock", 900), "he still tries to shoot")
	var lines: Array[float] = []
	while sniper.fsm.is_in(&"lock"):
		lines.append(sniper.aim_direction().angle())
		await physics_frames(1)
	var still := 0
	for i in range(lines.size() - 1, 0, -1):
		if absf(lines[i] - lines[i - 1]) > 0.0001:
			break
		still += 1
	check(still >= 15, "the line stops moving before he fires (%d frames)" % still)
	var widest := 0.0
	for line in lines:
		widest = maxf(widest, absf(line - lines[-1]))
	check(widest > 0.03, "until then the line shakes (%.3f rad)" % widest)
	await physics_frames(60)
	check(level.player.health.current == level.player.health.max_health, "a player who stands still is not hit")
	await end_level(level)


func _test_fuel_jet() -> void:
	await open_level(6.0)
	var flamer := spawn(FLAMER_PATH, 40.0) as Flamer
	var friend := spawn(GRUNT_PATH, 43.0)
	flamer.facing = -1
	await physics_frames(5)
	var before := flamer.health.current
	flamer.tank.hurtbox.receive(hit(1))
	check(flamer.reaction != null and flamer.has_tank(), "a hit on the tank that does not blow it up bursts the line")
	var turns := 0
	var way := flamer.facing
	var moved := 0.0
	for i in 400:
		var x := flamer.global_position.x
		await physics_frames(1)
		moved += absf(flamer.global_position.x - x)
		turns += 1 if flamer.facing != way else 0
		way = flamer.facing
		if flamer.reaction == null:
			break
	check(flamer.reaction == null and turns >= 2, "the burning fuel turns him around (%d times)" % turns)
	check(moved > 50.0, "and pushes him along (%.0f px)" % moved)
	check(not is_instance_valid(friend) or friend.is_dying() or friend.health.current < friend.health.max_health, "his own people get burned")
	check(flamer.health.current == before, "his own fire does not hurt him")
	check(flamer.find_children("*", "ContactHitbox", false, false).filter(func(box: ContactHitbox) -> bool: return box.active and box != flamer.contact).is_empty(), "no flame is left burning")
	flamer.tank.hurtbox.receive(hit(1))
	check(not flamer.has_tank(), "the next hit still blows the tank up")
	await physics_frames(60)
	await end_level(level)


func _test_dies_midway() -> void:
	await open_level(6.0)
	var guard := spawn(GRUNT_PATH, 18.0)
	var flamer := spawn(FLAMER_PATH, 40.0) as Flamer
	await physics_frames(10)
	_hit_part(guard, &"hand_front", 2)
	flamer.tank.hurtbox.receive(hit(1))
	await physics_frames(20)
	var kills: Array[StringName] = []
	var note := func(id: StringName, _finisher: bool) -> void: kills.append(id)
	EventBus.enemy_killed.connect(note)
	guard.hurtbox.receive(lethal())
	flamer.hurtbox.receive(lethal())
	EventBus.enemy_killed.disconnect(note)
	check(guard.is_dying() and flamer.is_dying() and guard.reaction == null and flamer.reaction == null, "an enemy can die in the middle of it")
	check(kills == [&"grunt", &"flamer"], "each one counts as one kill (%s)" % [kills])
	check(_gun() != null and not _gun().wanted, "nobody comes back for a dead man's gun")
	await physics_frames(DroppedWeapon.LEFT_BEHIND * 60 + 20)
	check(_gun() == null, "the gun is cleared away")
	await end_level(level)


func _leftovers(enemy: Enemy) -> int:
	return enemy.find_children("*", "ContactHitbox", false, false).filter(
			func(box: ContactHitbox) -> bool: return box.active and box != enemy.contact and not box.is_queued_for_deletion()).size()


## 每一種敵人都真的演一遍：開始、演完、照常打，再打同一個地方不會重來。
func _test_every_reaction_runs_once() -> void:
	var enemies: Dictionary = RigLibrary.load_json(PartWear.PATH)["enemies"]
	await open_level(6.0)
	for id: String in enemies:
		for part: String in enemies[id]:
			var entry: Dictionary = enemies[id][part]
			var kind := str((entry.get("reaction", {}) as Dictionary).get("kind", ""))
			if kind in ["", "drop_gun", "broken_scope", "fuel_jet", "crash_down", "limp_flight", "ram_cart"] or id == "mimic":
				continue  # 這幾種在自己的測試裡
			var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
			enemy.health.setup(500, 0.0)
			enemy.facing = -1
			await physics_frames(20)
			var bone := StringName(str((entry["bones"] as Array)[0]))
			var needed := maxi(1, roundi(enemy.data.max_health * float(entry["health"])))
			var side := -enemy.facing if entry.get("behind", false) else enemy.facing  # 子彈從哪一側來
			if entry.get("behind", false):
				_hit_part(enemy, bone, needed, enemy.facing)
				check(enemy.reaction == null, "%s.%s only breaks from behind" % [id, part])
			enemy.velocity = Vector2.ZERO
			_hit_part(enemy, bone, needed, side)
			check(enemy.reaction != null, "%s.%s sets off its reaction" % [id, part])
			var frames := 0
			while enemy.reaction != null and frames < 480:
				await physics_frames(1)
				frames += 1
			check(enemy.reaction == null and frames > 20, "%s.%s plays to its end (%d frames)" % [id, part, frames])
			check(_leftovers(enemy) == 0, "%s.%s leaves nothing behind that hurts" % [id, part])
			_hit_part(enemy, bone, needed, side)
			check(enemy.reaction == null, "%s.%s happens only once" % [id, part])
			enemy.queue_free()
			await physics_frames(2)
	await end_level(level)


func _test_visor() -> void:
	await open_level(10.0)
	var guard := spawn("res://data/enemies/elite_grunt.tres", 20.0)
	guard.health.setup(99, 0.0)
	guard.facing = -1
	var closed := guard.rig.contact_part(&"head").texture
	await physics_frames(20)
	var seen := level.player.global_position
	_hit_part(guard, &"head", 2)
	place_player(34.0)  # 主角換到他背後
	level.player.health.setup(999, 0.0)
	var way := 0
	while guard.reaction != null:
		await physics_frames(1)
		if guard.reaction != null and guard.reaction._phase == &"spray":
			way = guard.facing
	check(way == -1 and seen.x < guard.global_position.x, "blinded, he sprays the place where he last saw her")
	await physics_frames(30)
	check(level.player.health.current == 999, "she is not hit once she has moved")
	check(guard.rig.contact_part(&"head").texture != closed, "his visor stays up, cracked")
	await end_level(level)


## 盾只遮到膝蓋：打小腿和腳擋不住，打身體照樣擋得住。
func _test_shield_feet() -> void:
	await open_level(8.0)
	var guard := spawn("res://data/enemies/shield_rusher.tres", 18.0)
	guard.facing = -1
	await physics_frames(20)
	var before := guard.health.current
	var shoot := func(bone: StringName, amount: int) -> void:
		var info := hit(amount, false, guard.global_position + Vector2(-60.0, -20.0))
		info.is_projectile = true
		info.bone = bone
		info.knockback = Vector2(40.0, 0.0)
		guard.hurtbox.receive(info)
	shoot.call(&"chest", 1)
	shoot.call(&"leg_front_upper", 1)
	check(guard.health.current == before, "the shield still stops a shot at the body or the thigh")
	shoot.call(&"foot_front", 2)
	check(guard.health.current < before and guard.reaction != null, "a shot at the feet under the shield trips him")
	shoot.call(&"chest", 1)
	check(guard.health.current < before - 2, "while he stumbles the shield does not cover him")
	guard.health.setup(500, 0.0)
	while guard.reaction != null:
		await physics_frames(1)
	var hand := guard.rig.bone(&"hand_back")
	var lowest := -INF
	var held := hand.global_position.y
	for frame in 20:
		await physics_frames(1)
		lowest = maxf(lowest, hand.global_position.y - held)
	check(lowest < 6.0, "the shield goes straight back up, it does not drop first (%.1f px)" % lowest)
	await end_level(level)


func _test_bag() -> void:
	await open_level(4.0)
	var mortar := spawn("res://data/enemies/mortar.tres", 40.0)
	mortar.facing = -1
	await physics_frames(10)
	_hit_part(mortar, &"hip", 2)
	var friend := spawn(GRUNT_PATH, 40.0 - 90.0 / 16.0)
	var life := friend.health.current
	var own := mortar.health.current
	for i in 160:
		await physics_frames(1)
	check(not is_instance_valid(friend) or friend.is_dying() or friend.health.current < life, "the bag goes off next to whoever stands there")
	check(is_instance_valid(mortar) and mortar.health.current == own, "he got rid of it in time")
	await end_level(level)


func _test_gas() -> void:
	await open_level(4.0)
	var sweeper := spawn("res://data/enemies/sweeper.tres", 38.0)
	sweeper.facing = 1
	await physics_frames(10)
	sweeper.facing = 1
	var friend := spawn(GRUNT_PATH, 44.0)
	var life := friend.health.current
	var from := sweeper.global_position.x
	_hit_part(sweeper, &"chest", 1)
	check(sweeper.reaction != null, "the bottle on his back bursts when he is shot from behind")
	var thrown := false
	for i in 150:
		await physics_frames(1)
		thrown = thrown or is_instance_valid(friend) and friend._flight.active
	check(sweeper.global_position.x > from + 80.0, "the gas pushes him forward (%.0f px)" % (sweeper.global_position.x - from))
	check(not is_instance_valid(friend) or friend.is_dying() or friend.health.current < life, "he hurts whoever is in the way")
	check(thrown, "and knocks him off his feet")
	await end_level(level)


func _test_phone() -> void:
	await open_level(12.0)
	var caller := spawn("res://data/enemies/collector_caller.tres", 22.0)
	caller.facing = -1
	check(await wait_state(caller, &"call", 400), "he picks up the phone")
	await physics_frames(10)
	var phone := caller.weapon_part_point(&"phone")
	check(phone.is_finite(), "the phone is a part of its own")
	var count := level.get_tree().get_nodes_in_group(&"enemies").size()
	_hit_part(caller, &"phone", 1)
	check(caller.reaction != null and not caller.fsm.is_in(&"call"), "a hit on the phone cuts him off")
	await physics_frames(600)
	check(caller.get("calls_made") >= 1 and level.get_tree().get_nodes_in_group(&"enemies").size() <= count, "nobody comes")
	await end_level(level)


func _credits_on_floor() -> Array:
	return level.find_children("*", "CreditPickup", true, false).filter(func(pile: CreditPickup) -> bool: return not pile.is_queued_for_deletion() and pile.cell == Vector2i(-1, -1))


## 腰包破了：掉出來的錢是他自己賞金的一部分，同伴撿走的還在同伴身上，打倒兩個人之後總數不變。
func _test_cash() -> void:
	await open_level(4.0)
	var brute := spawn("res://data/enemies/collector_brute.tres", 36.0)
	var mate := spawn("res://data/enemies/collector_gunner.tres", 40.0)
	var far := spawn("res://data/enemies/collector_gunner.tres", 43.0)
	for one: Enemy in [brute, mate, far]:
		one.facing = -1
		one.health.setup(99, 0.0)
	await physics_frames(15)
	var pouch := brute.rig.contact_part(&"cash_pouch")
	var whole := pouch.texture
	_hit_part(brute, &"hip", 2)
	check(brute.reaction != null and pouch.texture != whole, "the pouch on his belt tears open")
	check(mate.reaction != null and far.reaction != null, "the others in the gang look at the money")
	await physics_frames(3)
	var spilled := 0
	for pile: CreditPickup in _credits_on_floor():
		spilled += pile.value
	check(spilled > 0 and brute.credits_moved == -spilled, "the money comes out of his own bounty (%d)" % spilled)
	await physics_frames(300)
	check(mate.credits_moved > 0 and far.credits_moved == 0, "only the nearest one goes to pick some up (%d)" % mate.credits_moved)
	check(brute.reaction == null and mate.reaction == null and far.reaction == null, "then they all go on fighting")
	var left := 0
	for pile: CreditPickup in _credits_on_floor():
		left += pile.value
	check(brute.data.credit_value + brute.credits_moved + mate.credits_moved + left == brute.data.credit_value, "not one credit is made or lost")
	await end_level(level)


## 錢掉過的人，離開再回來、存檔讀檔後身上只剩剩下的，不能一直拿。
func _test_cash_kept() -> void:
	var warehouse := load("res://data/levels/ch1_warehouse.tres") as LevelData
	level = await start_level(warehouse)
	var key := ""
	for one: String in level._tracked:
		if one.begins_with("collector_brute@"):
			key = one
	check(key != "", "the warehouse has a brute with a pouch")
	if key == "":
		await end_level(level)
		return
	var brute := level._tracked[key] as Enemy
	_hit_part(brute, &"hip", maxi(1, brute.health.max_health / 2))
	await physics_frames(2)
	var moved := brute.credits_moved
	check(moved < 0, "his pouch spills (%d of %d)" % [moved, brute.data.credit_value])
	level._tracked["habit_probe"] = spawn("res://data/enemies/shield_rusher.tres", 20.0)
	(level._tracked["habit_probe"] as Enemy).restore_habit(4)
	check(level.run_snapshot()["area"]["damage"].get(Level.HABIT + "habit_probe") == 4, "a save remembers what else has been broken")
	(level._tracked["habit_probe"] as Enemy).free()
	level._tracked.erase("habit_probe")
	check(level.run_snapshot()["area"]["damage"].get(Level.PURSE + key) == brute.data.credit_value + moved, "a save in the middle of the area remembers what he has left")
	level.call(&"_save_area_state", 0.0)
	await end_level(level)
	level = await spawn_level(warehouse)
	brute = level._tracked[key] as Enemy
	check(brute.credits_moved == moved, "coming back does not fill his pouch again (%d)" % brute.credits_moved)
	for i in 2:
		brute.reaction = null
		PartReaction.start(brute, {"kind": "spill_cash", "share": 0.8, "piles": 3}, hit(1, true, brute.global_position + Vector2(-60.0, -20.0)))
	check(brute.data.credit_value + brute.credits_moved == 0, "and he never drops more than he has (%d left)" % (brute.data.credit_value + brute.credits_moved))
	await end_level(level)


func _test_chain() -> void:
	await open_level(4.0)
	var gunner := spawn("res://data/enemies/collector_gunner.tres", 36.0)
	gunner.facing = -1
	await physics_frames(15)
	var worn := gunner.rig.contact_part(&"neck_chain")
	_hit_part(gunner, &"neck", 1)
	await physics_frames(20)
	var hand := gunner.rig.bone(&"hand_back")
	var held := hand.get_children().filter(func(item: Node) -> bool: return item is Sprite2D and (item as Sprite2D).texture == worn.texture)
	check(not worn.visible and held.size() == 1, "the chain breaks and he has it in his hand")
	check(gunner.reaction != null, "he does not shoot while he is busy with it")
	await physics_frames(90)
	check(gunner.reaction == null and not hand.get_children().any(func(item: Node) -> bool: return item is Sprite2D and (item as Sprite2D).texture == worn.texture), "he puts it away and goes on")
	await end_level(level)


## 推車：打煞車桿一發就滑走，撞倒路上的敵人；押運手追過去。沒打中煞車的要打鬆整車貨才會滑。
func _test_cart() -> void:
	await open_level(4.0)
	var escort := spawn("res://data/enemies/ch2_escort.tres", 34.0)
	escort.facing = 1
	await physics_frames(10)
	var cart: HandCart = escort.get(&"cart")
	check(cart != null, "his handcart stands next to him")
	if cart == null:
		await end_level(level)
		return
	var unhurt := escort.health.current
	shoot_from(cart.global_position + Vector2(50.0, -30.0), Vector2.LEFT, PISTOL_SHOT)
	await physics_frames(14)
	check(escort.health.current < unhurt and not cart.rolling, "the boxes do not take a shot meant for the man behind them")
	cart._hurtbox.health.setup(HandCart.TOUGH, 0.0)
	var grunt := spawn(GRUNT_PATH, 41.0)
	var life := grunt.health.current
	var from := cart.global_position.x
	var info := hit(1, true, cart.global_position + Vector2(-60.0, -8.0))
	info.contact_point = cart.global_position + Vector2(0.0, -30.0)
	cart._hurtbox.receive(info)
	check(not cart.rolling, "one shot into the boxes does not set it off")
	info = hit(1, true, cart.global_position + Vector2(-60.0, -8.0))
	info.contact_point = cart.brake_point()
	info.knockback = Vector2(100.0, 0.0)
	cart._hurtbox.receive(info)
	check(cart.rolling and escort.reaction != null, "one shot at the brake does, and he goes after it")
	await physics_frames(150)
	check(cart.global_position.x > from + 40.0, "it rolls away (%.0f px)" % (cart.global_position.x - from))
	check(not is_instance_valid(grunt) or grunt.is_dying() or grunt.health.current < life, "it runs down whoever is in the way")
	await physics_frames(240)
	check(escort.reaction == null and absf(cart.velocity.x) < 1.0, "in the end it stands still and he fights on")
	await end_level(level)


## 車往主人那邊滑，也不會把他自己撞飛。
func _test_cart_spares_owner() -> void:
	await open_level(4.0)
	var escort := spawn("res://data/enemies/ch2_escort.tres", 34.0)
	escort.facing = 1
	await physics_frames(10)
	var cart: HandCart = escort.get(&"cart")
	check(cart != null, "his handcart stands next to him")
	if cart == null:
		await end_level(level)
		return
	escort.global_position.x = cart.global_position.x - 50.0
	var unhurt := escort.health.current
	var info := hit(1, true, cart.global_position + Vector2(60.0, -8.0))
	info.contact_point = cart.brake_point()
	info.knockback = Vector2(-100.0, 0.0)
	cart._hurtbox.receive(info)
	var thrown := false
	for i in 60:
		await physics_frames(1)
		thrown = thrown or escort._flight.active
	check(cart.rolling and cart.global_position.x < escort.global_position.x + 20.0, "the cart rolls to where he stands")
	check(not thrown and escort.health.current == unhurt, "his own cart does not run him down")
	await end_level(level)


## 押運手的棍子被打掉（NE-649）：改推手推車撞人，同伴也會被撞飛；煞車桿一斷，車就沒了，只剩空手。
func _test_cart_ram() -> void:
	await open_level(4.0)
	var escort := spawn("res://data/enemies/ch2_escort.tres", 28.0)
	escort.facing = -1
	await physics_frames(10)
	var cart: HandCart = escort.get(&"cart")
	check(cart != null, "his handcart stands next to him")
	if cart == null:
		await end_level(level)
		return
	level.player.global_position.x = escort.global_position.x - 150.0
	level.player.health.setup(99, 0.0)
	_hit_part(escort, &"hand_front", 3, escort.facing)
	check(escort.reaction != null and bool(escort.get(&"_disarmed")), "the baton is knocked out of his hand")
	var grunt := spawn(GRUNT_PATH, 23.0)
	grunt.set_physics_process(false)  # 只站在路上，不開槍
	var life := grunt.health.current
	var unhurt := level.player.health.current
	var fastest := 0.0
	var apart := 0.0
	for i in 480:
		await physics_frames(1)
		fastest = maxf(fastest, absf(cart.velocity.x))
		if escort.reaction != null and escort.reaction._phase == &"ram":
			apart = maxf(apart, absf(cart.handle_point().x - escort.global_position.x))
		if level.player.health.current < unhurt:
			break
	check(cart._hurtbox.health.current == HandCart.TOUGH, "pushing the cart does not damage the cart itself")
	check(fastest > 120.0 and not cart.rolling, "he runs at her behind the cart (%.0f px/s)" % fastest)
	check(apart < 20.0, "his hands stay on the handle (%.1f px)" % apart)
	check(level.player.health.current < unhurt, "the cart hits her")
	check(_hurt(grunt, life), "and whoever of his own is in the way")
	var info := hit(1, true, cart.global_position + Vector2(-60.0, -8.0))
	info.contact_point = cart.brake_point()
	info.knockback = Vector2(100.0, 0.0)
	cart._hurtbox.receive(info)
	await physics_frames(90)
	check(cart.rolling and escort.reaction == null and escort.get(&"cart").rolling, "without the brake he has no cart, and fights with his fists")
	check(float(escort.get(&"spec")["reach"]) < 20.0, "his bare hands do not reach as far")
	await end_level(level)


## 換了打法的人，離開再回來還是換過的打法（NE-649）：每種各記自己的數字，照數字還原。
func _test_habit_kept() -> void:
	await open_level(4.0)
	level.player.global_position.x = 40.0
	for one: Array in [["drone", &"wing_near", 3], ["ch2_escort", &"hand_front", 3], ["shield_rusher", &"", 5], ["shield_rusher", &"", 7], ["shield_rusher", &"", 9],
			["pump_inspector", &"body", 3], ["insulation_inspector", &"probe", 3], ["collector_brute", &"hip", 3]]:
		var path := "res://data/enemies/%s.tres" % one[0]
		var first := spawn(path, 28.0)
		first.facing = -1
		await physics_frames(10)
		check(first.habit() == 0, "%s starts out whole" % one[0])
		for i in (int(one[2]) if one[1] == &"" else 1):
			var info := hit(1 if one[1] == &"" else int(one[2]), false, first.global_position + Vector2(60.0 * first.facing * (-1.0 if one[0] == "pump_inspector" else 1.0), -20.0))
			info.bone = one[1]
			first.hurtbox.receive(info)
		if one[0] in ["pump_inspector", "insulation_inspector", "collector_brute"]:
			await physics_frames(150)  # 演完才換
		var kept := first.habit()
		check(kept > 0, "%s has something to remember (%d)" % [one[0], kept])
		if is_instance_valid(first.get(&"cart")):
			(first.get(&"cart") as Node).queue_free()
		first.queue_free()
		await physics_frames(2)
		var again := spawn(path, 28.0)
		again.restore_habit(kept)
		await physics_frames(20)
		check(again.habit() == kept, "%s comes back the way he was left (%d, then %d)" % [one[0], kept, again.habit()])
		if one[0] in ["drone", "ch2_escort"]:
			check(again.reaction != null, "%s goes on with his other way of fighting" % one[0])
		elif kept == 9:
			check(not again.call(&"_guard_active"), "his shield is still gone")
		if is_instance_valid(again.get(&"cart")):
			(again.get(&"cart") as Node).queue_free()
		again.queue_free()
		await physics_frames(2)
	await end_level(level)


## 鎮暴員的盾（NE-649）：燈先閃、再熄，打爛了就丟過來，之後空手一次兩拳；總生命沒有少。
func _test_shield_throw() -> void:
	await open_level(4.0)
	var rusher := spawn("res://data/enemies/shield_rusher.tres", 28.0)
	rusher.facing = -1
	level.player.global_position.x = rusher.global_position.x - 130.0
	level.player.health.setup(99, 0.0)
	await physics_frames(4)
	var life := rusher.health.current
	var whole: Texture2D = rusher.get(&"_carried").texture
	var cracked: Texture2D = null
	var shots := 0
	while rusher.reaction == null and shots < 20:
		shots += 1
		rusher.hurtbox.receive(hit(1, false, rusher.global_position + Vector2(60.0 * rusher.facing, -20.0)))
		if shots == 7:
			cracked = rusher.get(&"_carried").texture
			check(cracked != whole, "the shield cracks before it gives")
		await physics_frames(1)
	check(shots == 9 and rusher.health.current == life, "it takes nine shots and costs him no life (%d)" % shots)
	var unhurt := level.player.health.current
	var flew := false
	var lit := false
	for i in 120:
		await physics_frames(1)
		flew = flew or not level.find_children("*", "ThrownShield", true, false).is_empty()
		for debris: RigDebris in level.find_children("*", "RigDebris", true, false):
			var sprite: Sprite2D = debris.get(&"_sprite")
			lit = lit or (sprite.texture == cracked and sprite.material != null)
	check(lit, "the shield that bounces off her is lit like the one he held, not blown out")
	check(flew and level.player.health.current < unhurt, "he throws the broken shield at her")
	check(rusher.rig.contact_surface(&"riot_shield") == null and not rusher.call(&"_guard_active"), "and has nothing to hide behind any more")
	level.player.global_position.x = rusher.global_position.x - 60.0
	unhurt = level.player.health.current
	var states := {}
	for i in 240:
		await physics_frames(1)
		states[rusher.fsm.current] = true
	check(rusher.held_weapon == "", "his gun is gone from his other hand")
	check(states.has(&"fists") and states.has(&"punch") and not states.has(&"charge"), "then he comes with his fists (%s)" % [states.keys()])
	check(level.player.health.current < unhurt, "and they land")
	await end_level(level)


func _test_cloak() -> void:
	await open_level(4.0)
	var stalker := spawn("res://data/enemies/stalker.tres", 34.0)
	stalker.health.setup(99, 0.0)
	await physics_frames(90)
	var hidden := stalker.rig.modulate.a
	_hit_part(stalker, &"hip", 1)
	check(stalker.get("cloak_torn"), "a hit in the back of the coat tears the cloak")
	await physics_frames(60)
	var brightest := 0.0
	for i in 120:
		await physics_frames(1)
		brightest = maxf(brightest, stalker.rig.modulate.a)
	check(brightest > hidden + 0.2, "he keeps flickering into view (%.2f, before %.2f)" % [brightest, hidden])
	await end_level(level)


## 從正面下方瞄翅膀、從正面瞄刀臂和尾巴：身體擋在前面也算打中那個部位；瞄身體別的地方不算。
func _test_shot_through() -> void:
	for scene: Array in [["drone", &"wing_near", 60.0], ["shaft_bat", &"wing_near", 60.0], ["shock_hound", &"tail", 0.0], ["slasher", &"arm_front_lower", 0.0]]:
		await open_level(4.0)
		var foe := spawn("res://data/enemies/%s.tres" % scene[0], 24.0, FLOOR_Y - float(scene[2]))
		foe.facing = -1
		await physics_frames(6)
		foe.set_physics_process(false)
		foe.health.setup(50, 0.0)
		var joint := foe.anchor_node(scene[1])
		var aim: Vector2 = joint.global_position
		for art in joint.get_children():
			if art is Sprite2D and art.visible:
				aim = art.to_global(art.get_rect().get_center())
		var from := Vector2(foe.global_position.x - 90.0, minf(aim.y + float(scene[2]) * 0.6, FLOOR_Y - 6.0))
		for shot in 8:
			if foe.reaction != null or foe._wreck != null:
				break
			shoot_from(from, (aim - from).normalized(), PISTOL_SHOT)
			await physics_frames(14)
		check(foe.reaction != null or foe._wreck != null, "%s: shots aimed at %s break it even with the body in the way (life %d)" % [scene[0], scene[1], foe.health.current])
		var other := spawn("res://data/enemies/%s.tres" % scene[0], 32.0, FLOOR_Y - float(scene[2]))
		other.facing = -1
		await physics_frames(6)
		check(other.hurtbox.outline.crosses(PackedStringArray([scene[1]]), other.global_position + Vector2(-60.0, 40.0), Vector2(120.0, 0.0)) == &"", "%s: a path that misses the part does not count" % scene[0])
		await end_level(level)


## 旋翼壞了：監視蜂歪著飛，撞到東西才摔爛，只算倒一隻；探照燈照舊直接掉下來。
func _test_rotor() -> void:
	await open_level(4.0)
	var drone := spawn("res://data/enemies/drone.tres", 38.0, FLOOR_Y - 110.0)
	await physics_frames(5)
	var kills: Array[StringName] = []
	var note := func(id: StringName, _finisher: bool) -> void: kills.append(id)
	EventBus.enemy_killed.connect(note)
	_hit_part(drone, &"wing_far", 2)
	check(drone.reaction != null and not drone.is_dying(), "a broken rotor does not kill it yet")
	check(drone.health.current >= 1, "the shot that takes the rotor always leaves it some life")
	await physics_frames(60)
	check(is_instance_valid(drone) and not drone.is_dying() and drone.creature.state == &"limp" and absf(drone.creature.extra_rotation) > 0.2, "it stays up, flying lopsided")
	drone.reaction._go(&"dive", &"limp_dive")
	drone.reaction.set(&"_dive", Vector2.DOWN)
	for i in 120:
		await physics_frames(1)
		if not is_instance_valid(drone) or drone.is_dying():
			break
	EventBus.enemy_killed.disconnect(note)
	check(kills == [&"drone"], "it goes to pieces on the floor and counts as one kill (%s)" % [kills])
	var lamp := spawn("res://data/enemies/searchlight_drone.tres", 38.0, FLOOR_Y - 110.0) as SearchlightDrone
	await physics_frames(5)
	_hit_part(lamp, &"thruster_near", 2)
	await physics_frames(12)
	check(lamp.is_dying() and lamp._pool.enabled and not lamp._player_in_beam(), "a falling searchlight's lamp swings loose for a moment")
	await physics_frames(70)
	check(not is_instance_valid(lamp) or not lamp._pool.enabled, "and goes dark")
	await end_level(level)


func _hurt(enemy: Variant, life: int) -> bool:
	return not is_instance_valid(enemy) or (enemy as Enemy).is_dying() or (enemy as Enemy).health.current < life


## 電到靠得近的同伴，遠的不會；維修機燒壞之後不再幫人補護盾。
func _test_shock_reaches_the_pack() -> void:
	await open_level(4.0)
	var hound := spawn("res://data/enemies/shock_hound.tres", 38.0)
	var near := spawn("res://data/enemies/shock_hound.tres", 40.5)
	var far := spawn("res://data/enemies/shock_hound.tres", 48.0)
	await physics_frames(3)
	var life := near.health.current
	_hit_part(hound, &"tail", 2)
	check(_hurt(near, life) and not _hurt(far, life), "the tail's charge jumps to the dog next to it, not to the far one")
	var drone := spawn("res://data/enemies/repair_drone.tres", 60.0, FLOOR_Y - 60.0)
	await physics_frames(3)
	_hit_part(drone, &"arm_near", 1)
	await physics_frames(120)
	spawn(GRUNT_PATH, 61.0)
	await physics_frames(3)
	check(is_instance_valid(drone) and drone.reaction == null and drone.call(&"_find_ally") == null, "a repair drone with a burnt arm shields nobody any more")
	await end_level(level)


func _test_turret_shoots_its_own() -> void:
	await open_level(10.0)
	level.player.health.setup(999, 0.0)
	var turret := spawn("res://data/enemies/turret.tres", 24.0)
	turret.facing = -1
	var friend := spawn(GRUNT_PATH, 28.0)
	friend.health.setup(50, 0.0)
	await physics_frames(5)
	_hit_part(turret, &"barrel", 4)
	check(turret.reaction != null, "a bent barrel sets the turret off")
	var towards := 0
	while is_instance_valid(turret) and turret.reaction != null:
		await physics_frames(1)
		for shot in ProjectilePool.container().get_children():
			if shot is Projectile and (shot as Projectile).visible and (shot as Projectile).team == Combat.Team.PLAYER and (shot as Projectile).velocity.x < 0.0:
				towards += 1
	check(_hurt(friend, 50), "it shoots its own people")
	check(towards == 0, "and never towards her (%d)" % towards)
	await end_level(level)


## 夾子斷了：砲直直掉下來，軌道留在上面，壓到下面的人，只算倒一隻。
func _test_rail_cannon_falls() -> void:
	await open_level(4.0)
	var cannon := spawn("res://data/enemies/rail_cannon.tres", 38.0, FLOOR_Y - 100.0)
	var under := spawn(GRUNT_PATH, 38.0)
	under.health.setup(50, 0.0)
	var hits: Array[DamageInfo] = []
	under.health.damaged.connect(func(info: DamageInfo) -> void: hits.append(info))
	await physics_frames(5)
	var kills: Array[StringName] = []
	var note := func(id: StringName, _finisher: bool) -> void: kills.append(id)
	EventBus.enemy_killed.connect(note)
	_hit_part(cannon, &"slider", 4)
	for i in 120:
		under.global_position.x = 38.0 * 16.0  # 他會走動，按住他站在砲的正下方
		await physics_frames(1)
	EventBus.enemy_killed.disconnect(note)
	check(kills == [&"rail_cannon"], "the cannon comes off its rail and is wrecked once (%s)" % [kills])
	check(hits.size() == 1 and hits[0].amount < 10, "whoever stands under it is hit, once (%s)" % [hits.map(func(info: DamageInfo) -> String: return "%s %d" % [info.source_id, info.amount])])
	await end_level(level)


## 沒有骨架的機器被打死（NE-659）：零件各自垂下，不是整張圖打轉或壓扁；停下來時貼著地板，不陷不浮。
func _test_machines_go_limp() -> void:
	const PoseReport := preload("res://tools/creature_pose_report.gd")
	const FALLING := {"drone": 80.0, "shaft_bat": 70.0, "searchlight_drone": 90.0, "repair_drone": 70.0, "swarm_bee": 60.0, "rail_cannon": 100.0}
	const STANDING := ["bomber", "mimic", "shock_hound"]
	const FIXED := ["turret", "pump_inspector"]
	await open_level(4.0)
	for id: String in FALLING.keys() + STANDING + FIXED:
		var foe := spawn("res://data/enemies/%s.tres" % id, 38.0, FLOOR_Y - float(FALLING.get(id, 0.0)))
		await physics_frames(20)
		var stood := PoseReport.lowest_now(foe.creature) - (FLOOR_Y - foe.global_position.y)
		var rests := {}
		for part in foe.creature.part_names():
			rests[part] = foe.creature.joint_of(part).rotation
		foe.hurtbox.receive(hit(999, true, foe.global_position + Vector2(-60.0, -8.0)))
		check(foe._wreck != null, "%s goes limp" % id)
		var moved := {}
		var deepest := INF
		var whole := 0.0
		var last := 0.0
		for i in 300:
			await physics_frames(1)
			if not is_instance_valid(foe) or foe._wreck == null or foe._wreck.done:
				break
			last = PoseReport.lowest_now(foe.creature) + (FLOOR_Y - foe.global_position.y)
			deepest = minf(deepest, last)
			whole = maxf(whole, absf(foe._wreck.tilt()))
			for part: String in rests:
				if not foe.creature.joint_of(part).visible or absf(foe.creature.joint_of(part).rotation - rests[part]) > 0.12:
					moved[part] = true
		check(is_instance_valid(foe) and foe._wreck.done, "%s comes to rest" % id)
		check(foe.scale == Vector2.ONE and foe.rotation == 0.0 and whole < 1.35, "%s is not one picture spinning or squashed (%.2f)" % [id, whole])
		check(foe.creature.modulate.v < (0.45 if id == "bomber" else 0.8), "%s goes dark once it is dead (%.2f)" % [id, foe.creature.modulate.v])
		check(id == "swarm_bee" or not moved.is_empty(), "%s: parts hang on their own (%s)" % [id, moved.keys()])
		if not id in FIXED:
			check(deepest > minf(-2.0, stood - 1.5) and last < 2.5, "%s lies on the floor, not in it (deepest %.1f, at rest %.1f, stood %.1f)" % [id, deepest, last, stood])
		if is_instance_valid(foe):
			foe.queue_free()
	await end_level(level)


## 轉身（NE-659）：身體收窄再打開，頭先轉過去；轉到一半又轉回來不跳格。
func _test_machines_turn() -> void:
	await open_level(4.0)
	for scene: Array in [["drone", "head"], ["shaft_bat", ""], ["searchlight_drone", ""], ["repair_drone", ""], ["swarm_bee", ""], ["bomber", ""], ["shock_hound", "head"],
			["wall_gecko", "head"], ["turret", "head"], ["pump_inspector", ""], ["insulation_inspector", ""], ["rail_cannon", "barrel"]]:
		var foe := spawn("res://data/enemies/%s.tres" % scene[0], 38.0, FLOOR_Y - 60.0)
		foe.set_physics_process(false)
		var body := foe.creature
		var state: StringName = foe.call(&"_creature_state")
		for i in 5:
			body.animate(1.0 / 60.0, state, Vector2.ZERO, 1)
		check(is_equal_approx(body.scale.x, 1.0), "%s starts facing right (%.2f)" % [scene[0], body.scale.x])
		var steps := 0
		var head_at := 999
		var body_at := 999
		while steps < 60 and (steps == 0 or body.is_turning()):
			body.animate(1.0 / 60.0, state, Vector2.ZERO, -1)
			steps += 1
			if body.scale.x < 0.0:
				body_at = mini(body_at, steps)
			if scene[1] != "" and body.joint_of(scene[1]).get_global_transform().determinant() < 0.0:
				head_at = mini(head_at, steps)
		check(steps >= 7 and steps <= 30, "%s takes a moment to turn (%d steps)" % [scene[0], steps])
		check(is_equal_approx(body.scale.x, -1.0) and is_equal_approx(body.transform.x.y, 0.0), "%s ends up facing left, upright" % scene[0])
		if scene[1] != "":
			check(head_at < body_at, "%s: the %s leads (%d, body %d)" % [scene[0], scene[1], head_at, body_at])
			var lead := body.joint_of(scene[1])
			check(lead.scale.is_equal_approx(Vector2.ONE) and is_zero_approx(lead.skew), "%s: the %s ends square with the body" % scene)
		foe.queue_free()
	# 砲管朝天的時候轉身：左右變窄，砲管不會縮短、也不會倒過來指著地。
	var turret := spawn("res://data/enemies/turret.tres", 38.0)
	turret.set_physics_process(false)
	var barrel := turret.creature.joint_of("barrel")
	var least := INF
	var thin := INF
	var leap := 0.0
	var pointed := Vector2.ZERO
	for i in 30:
		turret.creature.animate(1.0 / 60.0, &"idle", Vector2.ZERO, 1 if i < 5 else -1, -1.4)
		least = minf(least, -barrel.global_transform.basis_xform(Vector2.RIGHT).y)
	check(least > 0.9, "a barrel held up stays up and full length through the turn (%.2f)" % least)
	for i in 60:
		turret.creature.animate(1.0 / 60.0, &"idle", Vector2.ZERO, -1 if i < 30 else 1, -1.0)
		var along := barrel.global_transform.basis_xform(Vector2.RIGHT)
		thin = minf(thin, absf(barrel.global_transform.determinant()) / along.length())
		if i > 25:
			leap = maxf(leap, absf(pointed.angle_to(along)))
		pointed = along
	check(thin > 0.95, "and it stays as thick as it was (%.2f)" % thin)
	check(leap < 0.45, "it sweeps through the middle instead of jumping to the other side (%.2f rad in one step)" % leap)
	turret.creature.animate(1.0 / 60.0, &"idle", Vector2.ZERO, 1, -1.4)
	turret.creature.finish_turn(1)
	check(barrel.scale.is_equal_approx(Vector2.ONE) and is_zero_approx(barrel.skew) and absf(barrel.rotation) < 0.2, "a turn cut short leaves the barrel straight")
	turret.queue_free()
	await end_level(level)


func _test_mimic_jams() -> void:
	await open_level(4.0)
	var mimic := spawn("res://data/enemies/mimic.tres", 38.0)
	await physics_frames(3)
	mimic.hurtbox.receive(hit(3, false, mimic.global_position + Vector2(-60.0, -8.0)))
	check(mimic.reaction == null and mimic.health.current == mimic.data.max_health, "a closed box cannot be broken")
	_hit_part(mimic, &"open", 3)
	check(mimic.reaction != null and mimic.call(&"_creature_state") == &"shake_open", "hit in the open lid, it jams open")
	await physics_frames(200)
	check(mimic.reaction == null, "it works loose again")
	await end_level(level)


## 在天花板上被打到鬆手：掉到地上、肚子朝上躺著，之後翻回來照常爬。
func _test_gecko_falls() -> void:
	const PoseReport := preload("res://tools/creature_pose_report.gd")
	await open_level(4.0)
	var gecko := spawn("res://data/enemies/wall_gecko.tres", 38.0, FLOOR_Y - 5.0)
	gecko.health.setup(50, 0.0)
	await physics_frames(20)
	var stands := PoseReport.lowest_now(gecko.creature)
	gecko.global_position.y -= 70.0
	(gecko.get("_surface") as SurfaceWalker).normal = Vector2.DOWN
	_hit_part(gecko, &"body", 2)
	check(gecko.fsm.is_in(&"fall"), "it loses its grip")
	check(await wait_state(gecko, &"flipped", 90) and gecko.global_position.y > FLOOR_Y - 12.0, "it lands on the floor")
	check(not gecko.contact.active, "lying on its back it hurts nobody")
	var landing := INF
	for i in 60:
		if i < 12 or i % 4 == 0:
			landing = minf(landing, PoseReport.lowest_now(gecko.creature) - stands)
		await physics_frames(1)
	check(landing > -2.0, "it lands on the floor and not in it (%.1f px)" % landing)
	check(absf(gecko.creature.roll - PI) < 0.4 and absf(wrapf(gecko.creature.extra_rotation, -PI, PI)) < 0.2, "belly up, rolled about its spine and not the picture turned (%.2f, %.2f)" % [gecko.creature.roll, gecko.creature.extra_rotation])
	check(gecko.creature.joint_of("leg_near_front").scale.y < 0.0, "its legs point up")
	var off := Vector2(INF, -INF)
	for i in 120:
		if not gecko.fsm.is_in(&"flipped"):
			break
		if i % 4 == 0:
			var gap := PoseReport.lowest_now(gecko.creature) - stands
			off = Vector2(minf(off.x, gap), maxf(off.y, gap))
		await physics_frames(1)
	check(off.x > -2.0 and off.y < 3.0, "on its back and rolling over it stays on the floor, not in it (%.1f to %.1f px)" % [off.x, off.y])
	check(await wait_state(gecko, &"patrol", 120), "it gets back on its feet")
	await physics_frames(30)
	check(gecko.creature.roll == 0.0 and gecko.creature.joint_of("leg_near_front").scale.y > 0.0 and gecko.contact.active, "and crawls on as before")
	var other := spawn("res://data/enemies/wall_gecko.tres", 34.0, FLOOR_Y)  # 關卡把牠放在地板線上
	other.health.setup(50, 0.0)
	_hit_part(other, &"body", 2)
	await physics_frames(60)
	check(other.fsm.is_in(&"flipped") and absf(other.global_position.y - (FLOOR_Y - 5.0)) < 1.0, "one placed on the floor line does not fall through it (%.1f)" % (other.global_position.y - FLOOR_Y))
	await end_level(level)


func _test_worm_sac() -> void:
	await open_level(3.0)
	level.player.health.setup(999, 0.0)
	var worm := spawn("res://data/enemies/buoy_worm.tres", 26.0)
	worm.health.setup(50, 0.0)
	await physics_frames(3)
	_hit_part(worm, &"body", 3)
	check(not worm.get("sac_burst"), "a worm that is not swollen does not burst")
	place_player(20.0)
	check(await wait_state(worm, &"swell", 600), "it swells up to spit")
	var friend := spawn(GRUNT_PATH, worm.global_position.x / 16.0 + 1.0)
	await physics_frames(2)
	var life := friend.health.current
	_hit_part(worm, &"body", 3)
	await physics_frames(3)
	check(worm.get("sac_burst") and _hurt(friend, life), "hit while swollen, the acid goes over its neighbour")
	var spat := false
	for i in 400:
		await physics_frames(1)
		spat = spat or worm.fsm.is_in(&"spit")
	check(not spat, "it never spits again")
	await end_level(level)


func _test_serpent_beached() -> void:
	await open_level(20.0)
	level.player.health.setup(999, 0.0)
	var serpent := spawn("res://data/enemies/cloud_serpent.tres", 24.0)
	serpent.health.setup(50, 0.0)
	check(await wait_state(serpent, &"erupt", 900), "the serpent jumps out of the ground")
	await physics_frames(12)
	serpent.set_physics_process(false)
	for shot in 6:
		if serpent.fsm.is_in(&"beached"):
			break
		var head: Vector2 = serpent.hurtbox.parts[0].center()
		shoot_from(head + Vector2(-60.0, -6.0), Vector2(60.0, 6.0).normalized(), PISTOL_SHOT)
		await physics_frames(10)
	serpent.set_physics_process(true)
	check(serpent.fsm.is_in(&"beached"), "shot in the head in the air it goes limp")
	await physics_frames(70)
	check(serpent.fsm.is_in(&"beached") and serpent.hurtbox.enabled and not serpent.contact.active, "it lies on the ground, open to anything")
	check(serpent.worm.joint_position(0).y - serpent.worm.joint_position(4).y > -1.0, "its head lies down with the rest of it (%.1f above the neck)" % (serpent.worm.joint_position(4).y - serpent.worm.joint_position(0).y))
	check(await wait_state(serpent, &"lurk", 200) and not serpent.hurtbox.enabled, "then it digs itself in again")
	await end_level(level)


## 同一個守衛身上，手套、褲子、肩甲噴的不一樣；腰上的電器只壞一次，打在肩膀上不會壞（NE-658）。
func _test_waist_gear() -> void:
	var errors := HitSurface.validate()
	check(errors.is_empty(), "hit surfaces have no errors: %s" % ", ".join(errors))
	await open_level(10.0)
	var guard := spawn("res://data/enemies/grunt.tres", 20.0)
	guard.health.setup(99, 0.0)
	guard.facing = -1
	await physics_frames(20)
	for entry: Array in [[&"hand_front", &"cloth"], [&"arm_front_upper", &"armor"], [&"leg_front_upper", &"cloth"], [&"leg_front_lower", &"armor"]]:
		var info := hit(1, true, guard.global_position)
		info.bone = entry[0]
		check(HitSurface.of(guard.hurtbox, info) == entry[1], "%s is %s" % entry)
	_strike_at(guard, guard.global_position - Vector2(0.0, 36.0) * guard.rig.body_scale())
	check(guard._broken_gear == null, "a hit on the shoulder leaves the gear on his waist alone")
	var item := HitSurface.gear(guard.data.rig_skin)
	var host := guard.rig.contact_surface(StringName(str(item["part"])))
	var waist := BrokenGear.spot(host, item)
	_strike_at(guard, waist)
	var arcs := Fx._arcs.alive_count()
	var broken := guard._broken_gear
	check(broken != null and broken.global_position.distance_to(waist) < 3.0, "a hit on the gear breaks it open where it sits")
	broken._process(0.02)  # 一道電只亮不到 0.1 秒，等真的影格會等過頭
	check(Fx._arcs.alive_count() > arcs, "electricity crawls out of it")
	_strike_at(guard, waist)
	check(guard._broken_gear == broken and guard.find_children("*", "BrokenGear", true, false).size() == 1, "a second hit does not break it again")
	await end_level(level)


func _strike_at(guard: Enemy, at: Vector2, bone := &"") -> void:
	var info := hit(1, true, at + Vector2(60.0, 0.0))
	info.contact_point = at
	info.bone = bone
	info.is_projectile = true
	info.knockback = Vector2(-20.0, 0.0)
	guard.hurtbox.receive(info)


## 打在布上：那片圖凹一下、彈回來、留下破口，布屑是衣服的顏色；打在臉上不冒火花；頭上的火花貼著畫出來的輪廓（NE-658、NE-675）。
func _test_cloth_and_heads() -> void:
	await open_level(10.0)
	var person := spawn("res://data/enemies/ch2_bill_thrower.tres", 20.0)
	person.health.setup(99, 0.0)
	person.facing = -1
	await physics_frames(20)
	person.set_physics_process(false)
	var thigh := person.hurtbox.closest_point(person.rig.bone(&"leg_front_upper").global_position + Vector2(-30.0, 6.0))
	var skin := person.hurtbox.outline.skin_at(thigh, &"leg_front_upper")
	var node: CanvasItem = skin["node"]
	var size := ((node.get(&"texture") as CanvasTexture).diffuse_texture if node.get(&"texture") is CanvasTexture else node.get(&"texture") as Texture2D).get_size()
	check(Rect2(Vector2.ZERO, size).grow(4.0).has_point(skin["pixel"]), "the shot lands on the picture of the trousers (%s of %s)" % [skin["pixel"], size])
	check(skin["color"] != Color.GRAY, "the trousers have a colour of their own (%s)" % skin["color"])
	_strike_at(person, thigh, &"leg_front_upper")  # 手就垂在旁邊，要指名打的是腿
	await frames(3)
	var shape: Vector3 = node.get_instance_shader_parameter(&"dent_shape")
	check(shape.x > 0.0 and shape.y > 0.0 and shape.y < shape.x and absf(shape.z) > 0.01, "cloth dents where it was hit (%s)" % shape)
	await physics_frames(45)
	shape = node.get_instance_shader_parameter(&"dent_shape")
	check(absf(shape.z) < 0.02 and shape.y > 0.0, "it springs back and keeps a small tear (%s)" % shape)
	check(not HitFeedback.throws_sparks(&"flesh") and not HitFeedback.throws_sparks(&"cloth") and HitFeedback.throws_sparks(&"armor"), "flesh and cloth throw no sparks, armour does")
	for path in ["res://data/enemies/grunt.tres", "res://data/enemies/warden.tres"]:
		var guard := spawn(path, 26.0)
		await physics_frames(20)
		var knee := guard.rig.bone(&"leg_front_lower").global_position
		check((guard.hurtbox.outline.skin_at(knee, &"leg_front_upper")["also"] as Array).has(guard.hurtbox.outline.skin_at(knee, &"leg_front_lower")["node"]), "at the knee the mark goes through both pieces (%s)" % path)
		var head := guard.rig.contact_part(&"head")
		var face := head.global_transform * head.get_rect()
		for way: float in [1.0, -1.0]:
			var from := Vector2(face.get_center().x - way * 60.0, face.get_center().y)
			var touch := from + Vector2(way * 120.0, 0.0) * guard.hurtbox.outline.enter(from, Vector2(way * 120.0, 0.0))
			var spark := guard.spark_point(touch, Vector2(way, 0.0), true)
			check(spark.distance_to(touch) <= Enemy.SPARK_CLEAR + 0.1, "sparks on his helmet stay on it (%s, %.1f away)" % [guard.data.id, spark.distance_to(touch)])
		# 每一個高度打一槍：子彈停下的地方真的碰得到身體，不會停在尖角旁邊的空中。
		var worst := 0.0
		for up in range(2, int(guard.data.body_size.y)):
			var from := guard.global_position + Vector2(-60.0, -up)
			var went := guard.hurtbox.outline.enter(from, Vector2(120.0, 0.0), Projectile.THIN_REACH)
			if went >= 0.0:
				worst = maxf(worst, guard.hurtbox.outline.distance_to(from + Vector2(120.0 * went, 0.0)))
		check(worst > 0.0 and worst <= Projectile.THIN_REACH + 0.1, "bullets stop on the body of %s, not in the air beside it (%.1f px off at worst)" % [guard.data.id, worst])
		guard.queue_free()
	await end_level(level)


## 每把近戰武器留下的痕跡（NE-679）：切口、洞、鞭痕掛在打中的骨頭上、不畫到身體外面、自己收掉；碎屑和灰只噴粒子。
func _test_weapon_marks() -> void:
	var used := {}
	for id in ["melee_blade", "melee_dagger", "melee_glaive", "melee_maul", "melee_whip"]:
		var kind := MeleeData.set_of(load("res://data/weapons/melee/%s.tres" % id) as WeaponData).mark()
		check(MeleeMark.KINDS.has(kind) and not used.has(kind), "%s leaves a mark of its own (%s)" % [id, kind])
		used[kind] = true
	await open_level(10.0)
	var guard := spawn("res://data/enemies/grunt.tres", 20.0)
	guard.health.setup(99, 0.0)
	guard.facing = -1
	await physics_frames(20)
	var chest := guard.rig.bone(&"chest").global_position
	var at := guard.hurtbox.closest_point(chest + Vector2(-30.0, -4.0))
	var chips := Fx.sprites().alive_count()
	for kind in ["dust"]:
		MeleeMark.leave(kind, guard, at, Vector2.RIGHT, Vector2.RIGHT, &"cloth", Color.ORANGE, Color.GRAY)
	check(_marks(guard).is_empty() and Fx.sprites().alive_count() > chips, "dust flies off without a mark on the body")
	for kind in ["cut", "dots", "welt", "through"]:
		MeleeMark.leave(kind, guard, at, Vector2.RIGHT, Vector2.RIGHT, &"cloth", Color.ORANGE, Color.GRAY)
		var mark: MeleeMark = _marks(guard).back()
		var outside := 0
		for shape in mark.opening():
			for point in shape:
				outside += 0 if guard.hurtbox.closest_point(point).distance_to(point) < 1.5 else 1
		check(outside == 0, "the %s stays on the body (%d points off)" % [kind, outside])
	for i in MeleeMark.MOST + 3:
		MeleeMark.leave("cut", guard, at, Vector2.RIGHT, Vector2.RIGHT, &"cloth", Color.ORANGE, Color.GRAY)
	await frames(2)
	check(_marks(guard).size() == MeleeMark.MOST, "old marks make room for new ones (%d)" % _marks(guard).size())
	await _test_bleeding(guard, at)
	await end_level(level)


## 兩道血一粗一細、不碰在一起；粗的流到那隻手（或衣服）的最低處，血就從那裡滴下去。
func _check_runs(guard: Enemy, cut: MeleeMark) -> void:
	var runs: Array = cut._slits[0]["runs"]
	check(runs.size() == 2 and runs[0]["look"]["top"] > runs[1]["look"]["top"], "one cut bleeds in a thick run and a thin one")
	var lines := runs.map(func(run: Dictionary) -> Array: return run["path"].map(BodyOutline.stuck))
	var apart := INF
	for point: Vector2 in lines[1]:
		for other: Vector2 in lines[0]:
			apart = minf(apart, point.distance_to(other))
	check(apart > 1.0, "the two runs keep apart (%.1f px)" % apart)
	if not String(cut._bone).begins_with("arm"):
		return
	var low := -INF
	for face in guard.hurtbox.outline.faces():
		if String(face["bone"]).begins_with(MeleeMark._limb(cut._bone)):
			low = maxf(low, (face["box"] as Rect2).end.y)
	check(low - lines[0].back().y < 4.0, "the thick run ends at the lowest part of the arm (%.1f px above it)" % (low - lines[0].back().y))


## 傷口：護甲沒打穿不流；布的傷口會流血並滴在地上；血關掉就只剩裂口；只有會燒的刀砍金屬才燒紅。
func _test_bleeding(guard: Enemy, at: Vector2) -> void:
	for old in _marks(guard):
		old.free()
	var heavy := spawn("res://data/enemies/heavy_gunner.tres", 28.0)
	heavy.facing = -1
	await physics_frames(10)
	var plated := heavy.hurtbox.closest_point(heavy.rig.bone(&"chest").global_position + Vector2(-40.0, 0.0))
	MeleeMark.leave("cut", heavy, plated, Vector2(0.8, 0.6), Vector2.RIGHT, &"armor", Color.ORANGE, Color.GRAY, true)
	var plate: MeleeMark = _marks(heavy).back()
	check(plate._ember != null and not plate._bleeds(), "a burning blade leaves a hot dry crack in armour that still holds")
	heavy.queue_free()
	guard = spawn("res://data/enemies/sweeper.tres", 24.0)
	guard.health.setup(99, 0.0)
	guard.facing = -1
	await physics_frames(10)
	at = guard.hurtbox.closest_point(guard.rig.bone(&"chest").global_position + Vector2(-30.0, 0.0))
	MeleeMark.leave("cut", guard, at, Vector2(0.8, 0.6), Vector2.RIGHT, &"cloth", Color.ORANGE, Color.GRAY, true)
	var cut: MeleeMark = _marks(guard).back()
	check(cut._ember == null and cut._bleeds(), "the same blade does not make cloth glow, and the cut bleeds")
	var calm := cut._wanted_flow()
	guard.health.current = 10
	check(cut._wanted_flow() > calm, "it runs harder when little health is left")
	Fx.spatter()._life.fill(0.0)
	var most := 0
	for i in 240:
		await physics_frames(1)
		most = maxi(most, Fx.spatter().flying())
	check(is_instance_valid(cut) and most > 0, "after two seconds it drips on the ground and the cut stays (%d drops)" % most)
	_check_runs(guard, cut)
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", false)
	await frames(2)
	check(not cut._bled, "with blood turned off only the torn cloth is left")
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", true)


func _marks(enemy: Enemy) -> Array[Node]:
	return enemy.find_children("*", "MeleeMark", true, false)


## 每種敵人噴自己的東西；護甲沒打穿只有火花；同一瞬間只噴一次；血可以在設定裡關掉（NE-691）。
func _test_spatter() -> void:
	var errors := Spatter.validate()
	check(errors.is_empty(), "what comes out of enemies has no errors: %s" % ", ".join(errors))
	for entry: Array in [["collector_caller", "blood"], ["mortar", "blood"], ["shock_hound", "oil"], ["watchdog", "oil"], ["wall_gecko", "ichor"], ["cloud_jelly", "gel"], ["mimic", ""]]:
		var data := load("res://data/enemies/%s.tres" % entry[0]) as EnemyData
		check(Spatter.fluid_of(data) == entry[1], "%s has %s inside (%s)" % [entry[0], entry[1], Spatter.fluid_of(data)])
	var slasher := load("res://data/enemies/slasher.tres") as EnemyData
	check(Spatter.fluid_of(slasher, &"arm_front_lower") == "oil" and Spatter.fluid_of(slasher, &"head") == "blood", "his blade arms leak oil, the rest of him bleeds")
	await open_level(10.0)
	var field := Fx.spatter()
	var person := spawn("res://data/enemies/collector_caller.tres", 20.0)
	var guard := spawn("res://data/enemies/grunt.tres", 26.0)
	for foe: Enemy in [person, guard]:
		foe.health.setup(99, 0.0)
		foe.facing = -1
	await physics_frames(20)
	_strike_at(guard, guard.global_position - Vector2(0.0, 36.0), &"arm_front_upper")
	check(field.flying() == 0, "armour that holds only sparks")
	check(not Spatter.opened(guard, &"arm_front_upper", &"armor"), "armour that holds only rings")
	guard.health.current = 40
	_strike_at(guard, guard.global_position - Vector2(0.0, 36.0), &"arm_front_upper")
	check(field.flying() > 0, "once it is beaten through he bleeds")
	check(Spatter.opened(guard, &"arm_front_upper", &"armor") and not Spatter.opened(guard, &"hip", &"cloth"), "and the plate has flesh under it, the cloth sounds as before")
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	HitFeedback.play(&"armor", guard.global_position, Vector2.LEFT, Color.WHITE)
	var whole := heard.duplicate()
	await runner.get_tree().create_timer(0.2).timeout
	heard.clear()
	HitFeedback.play(&"armor", guard.global_position, Vector2.LEFT, Color.WHITE, {"opened": true})
	Sfx.sound_played.disconnect(listen)
	check(whole == [&"mat_armor"] and heard == [&"mat_armor", &"mat_flesh"], "steel stays on top, flesh comes in under it (%s, %s)" % [whole, heard])
	field._size.fill(0.8)
	await physics_frames(90)
	var before := field.stains().size()
	check(before > 0 and field.flying() == 0, "what flew has landed and left marks (%d)" % before)
	_strike_at(person, person.global_position - Vector2(0.0, 36.0), &"chest")
	var first := field.flying()
	check(first >= 3 and first <= 11, "a light hit throws a few drops (%d)" % first)
	_strike_at(person, person.global_position - Vector2(0.0, 30.0), &"chest")
	check(field.flying() == first, "pellets of one shot do not each add their own")
	for i in Spatter.DROPS:
		if field._life[i] > 0.0:
			check(field._pos[i].x < person.global_position.x, "it leaves on the far side of the shot")
			break
	await physics_frames(90)
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", false)
	_strike_at(person, person.global_position - Vector2(0.0, 36.0), &"chest")
	check(field.flying() == 0, "with blood off nothing red flies")
	var hound := spawn("res://data/enemies/shock_hound.tres", 32.0)
	hound.health.setup(99, 0.0)
	await physics_frames(5)
	_strike_at(hound, hound.hurtbox.center())
	check(field.flying() > 0, "machines still leak oil")
	var gecko := spawn("res://data/enemies/wall_gecko.tres", 64.0)
	check(Spatter.color_in(gecko, &"") == Spatter._fluids["ichor"]["color"] and Spatter.color_in(null, &"") == HitFeedback.BLOOD, "the puff at the wound has the colour of what is inside")
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", true)
	await end_level(level)
	await _test_stains()


## 落在哪裡就貼在哪裡：斜坡順著斜、平台邊不伸出去、牆上貼著牆；有數量上限；會乾掉。
func _test_stains() -> void:
	await open_level(10.0)
	var field := Fx.spatter()
	var at := Vector2(40.0 * 16.0, FLOOR_Y - 200.0)
	var ground := StaticBody2D.new()
	ground.collision_layer = Layers.WORLD
	for outline: PackedVector2Array in [
			PackedVector2Array([Vector2(0, 0), Vector2(80, 40), Vector2(80, 60), Vector2(0, 60)]),
			PackedVector2Array([Vector2(120, 0), Vector2(180, 0), Vector2(180, 60), Vector2(120, 60)])]:
		var shape := CollisionPolygon2D.new()
		shape.polygon = outline
		ground.add_child(shape)
	ground.position = at
	level.add_child(ground)
	await physics_frames(3)
	var blood: Dictionary = Spatter._fluids["blood"]
	field._burst_out(at + Vector2(140.0, -6.0), at + Vector2(150.0, 12.0), Vector2(0.5, 0.85).normalized(), 3, 200.0, blood)
	var under := range(Spatter.DROPS).filter(func(i: int) -> bool: return field._life[i] > 0.0 and field._pos[i].y > at.y)
	check(field.flying() == 3 and under.is_empty(), "a shot that comes out into the floor splashes off it (%d under)" % under.size())
	field._life.fill(0.0)
	field._throw(at + Vector2(40.0, 0.0), Vector2(0.0, 60.0), blood)
	field._throw(at + Vector2(179.2, -20.0), Vector2(0.0, 60.0), blood)
	field._throw(at + Vector2(100.0, 30.0), Vector2(400.0, -60.0), blood)
	field._size.fill(0.8)
	await physics_frames(40)
	var stains := field.stains()
	check(stains.size() == 3, "slope, edge and wall each keep one (%d)" % stains.size())
	for stain in stains:
		var local: Vector2 = stain["at"] - at
		if local.x < 90.0:
			check(absf(absf((stain["along"] as Vector2).angle_to(Vector2(80.0, 40.0))) - PI * 0.5) > 1.5, "on the slope it lies along the slope (%s)" % stain["along"])
		elif stain["wall"]:
			check(absf(local.x - 120.0) < 0.5, "on the wall it sticks to the wall (%s)" % local)
		else:
			check(local.x + float(stain["half"]) <= 180.7, "it does not hang over the edge (%.1f)" % (local.x + float(stain["half"])))
	for i in Spatter.STAINS * 2:
		field._throw(at + Vector2(125.0 + randf() * 50.0, -6.0), Vector2(0.0, 80.0), blood)
		field._size.fill(0.8)
		if i % 20 == 0:
			await physics_frames(12)
	await physics_frames(20)
	check(field.stains().size() <= Spatter.STAINS, "there is a limit to how many stay (%d)" % field.stains().size())
	field._process(float(blood["stays"]))
	check(field.stains().is_empty(), "they dry up and are gone")
	await end_level(level)
