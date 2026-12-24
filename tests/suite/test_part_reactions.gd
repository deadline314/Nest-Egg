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
			var pose := str(spec.get("pose", ""))
			check(pose.get_slice(".", 0) == id, "%s.%s plays its own poses (%s)" % [id, part, pose])
			for wanted: String in ([pose] if "." in pose else [pose + ".disarmed", pose + ".scoop", pose + ".draw"]):
				check(actions.has(wanted), "%s.%s has the pose %s" % [id, part, wanted])
	check(reactions >= 3, "at least three enemies have a reaction of their own (%d)" % reactions)


func _hit_part(enemy: Enemy, bone: StringName, amount := 1, from := -1.0) -> void:
	var info := hit(amount, true, enemy.global_position + Vector2(60.0 * from, -20.0))
	info.bone = bone
	info.knockback = Vector2(-40.0 * from, 0.0)
	enemy.hurtbox.receive(info)


## 真的從正面朝他握槍的手開一槍。
func _shoot_hand(guard: Enemy) -> void:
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
