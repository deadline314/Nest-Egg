class_name GunShoveSuite
extends EnemySuiteBase
## 她貼到槍口前面時（NE-678）：每一種拿長槍的敵人停火、收槍、用槍身推開；推得到、擋得住、不會比貼著開槍更痛。


func run() -> void:
	await _test_every_long_gun()
	await _test_parried()
	await _test_too_hot_to_shove()
	await _test_hurts_no_more()
	await _test_no_light_on_chest()
	await _test_gun_stays_in_hand()


## 還留在身上、會傷人的推擊範圍。
func _shoves(enemy: Enemy) -> int:
	return enemy.find_children("*", "ContactHitbox", false, false).filter(
			func(box: ContactHitbox) -> bool: return box.active and box != enemy.contact and not box.is_queued_for_deletion()).size()


func _shove_rules() -> Dictionary:
	return RigLibrary.load_json(GunShove.PATH)["enemies"]


## 站著、貼在他面前的她：每一格都放回離他 gap 像素的地方。
func _crowd(enemy: Enemy, gap: float) -> void:
	level.player.global_position = enemy.global_position + Vector2(enemy.facing * gap, 0.0)
	level.player.velocity = Vector2.ZERO


## 貼到槍口前面（NE-678）：每一種拿長槍的都停火、收槍、把她推開；槍口從頭到尾不在她身體裡，手不離開槍。
func _test_every_long_gun() -> void:
	var actions: Dictionary = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"]
	await open_level(20.0)
	for id: String in _shove_rules():
		var rule := GunShove.rule_for(StringName(id))
		check(not rule.is_empty() and actions.has(rule.get("pose", "")), "%s has a shove of his own" % id)
		check(float(rule["windup"]) >= MIN_TELEGRAPH, "%s shows the shove early enough to block" % id)
		var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
		enemy.health.setup(500, 0.0)
		enemy.facing = -1
		place_player(24.0)
		await physics_frames(90)  # 先讓他舉槍、開始打
		ProjectilePool.clear_in_radius(level.player.global_position, 5000.0, Combat.Team.ENEMY)
		var held := _hands_off(enemy)
		var reach := absf(enemy.rig.muzzle_global().x - enemy.global_position.x)
		var where: Array[String] = []
		_crowd(enemy, 26.0)
		var began := -1
		var pushed := -1
		var inside := 0
		var shots := 0
		var loose := 0.0
		var before := level.player.health.current
		for i in 150:
			await physics_frames(1)
			if began < 0 and enemy.reaction is GunShove:
				began = i
			if pushed < 0 and level.player.health.current < before:
				pushed = i
			var body := _her_body()
			var muzzle := enemy.rig.muzzle_global()
			if i > 10 and body.has_point(muzzle):
				inside += 1
				where.append("%d:%s:%s" % [i, enemy.reaction._phase if enemy.reaction != null else enemy.fsm.current, (muzzle - enemy.global_position).round()])
			if enemy.reaction is GunShove:
				shots += _shots_in(body.grow(4.0))
				if i > 10:
					loose = maxf(loose, _hands_off(enemy))
			if pushed < 0:
				_crowd(enemy, 26.0)
		print("SHOVE %s began=%d pushed=%d inside=%d shots=%d hands=%.2f (aiming %.2f) gap=%.0f reach=%.0f %s" % [id, began, pushed, inside, shots, loose, held, absf(level.player.global_position.x - enemy.global_position.x), reach, where])
		check(began >= 0 and began <= 6, "%s stops shooting and draws the gun in at once (frame %d)" % [id, began])
		check(pushed > roundi(float(rule["windup"]) * 60.0), "%s pushes only after the wind-up (frame %d)" % [id, pushed])
		check(inside == 0, "%s never has the muzzle inside her (%d frames)" % [id, inside])
		check(shots == 0, "%s never fires a bullet from inside her (%d)" % [id, shots])
		check(loose < held + 1.5, "%s keeps both hands on the gun (%.2f px)" % [id, loose])
		check(absf(level.player.global_position.x - enemy.global_position.x) > 40.0, "%s really moves her away" % id)
		place_player(3.0)
		var frames := 0
		while enemy.reaction != null and frames < 180:
			await physics_frames(1)
			frames += 1
		check(enemy.reaction == null and _shoves(enemy) == 0, "%s goes back to his gun when she has left" % id)
		enemy.queue_free()
		ProjectilePool.clear_in_radius(level.player.global_position, 5000.0, Combat.Team.ENEMY)
		await physics_frames(2)
	await end_level(level)


func _her_body() -> Rect2:
	return Rect2(level.player.global_position - Vector2(6.0, 44.0), Vector2(12.0, 44.0))


func _shots_in(area: Rect2) -> int:
	return ProjectilePool.container().get_children().filter(
			func(shot: Node) -> bool: return shot is Projectile and shot.active and shot.team == Combat.Team.ENEMY and area.has_point(shot.global_position)).size()


## 兩隻手離槍上的握點最遠幾像素。
func _hands_off(enemy: Enemy) -> float:
	var def := RigLibrary.weapon(enemy.data.rig_weapon)
	var held := enemy.rig.weapon_root()
	var foregrip := held.to_global((RigLibrary.vec2(def["foregrip"]) - RigLibrary.vec2(def["grip"])) * float(def["texture_scale"]))
	return maxf(_palm(enemy, &"hand_front").distance_to(held.global_position), _palm(enemy, &"hand_back").distance_to(foregrip))


func _palm(enemy: Enemy, hand: StringName) -> Vector2:
	return enemy.rig.bone(hand).to_global(enemy.rig.closed_grip_offset(&"front" if hand == &"hand_front" else &"back"))


## 推過來時格擋：不受傷，他站不穩，重槍手的裝甲也因此打開。
func _test_parried() -> void:
	await open_level(20.0)
	var pad := AimInput.using_gamepad
	AimInput.using_gamepad = true
	for id: String in ["collector_heavy", "heavy_gunner", "grunt"]:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
		enemy.health.setup(500, 0.0)
		enemy.facing = -1
		_crowd(enemy, 26.0)
		var player := level.player
		var before := player.health.current
		var stunned := false
		for i in 150:
			var shove := enemy.reaction as GunShove
			if shove != null and shove._phase == &"push":
				PadInput.press(&"block")
			AimInput._last_stick_dir = Vector2(-enemy.facing, 0.0)
			await physics_frames(1)
			if enemy._stun_left > 0.0:
				stunned = true
				break
			_crowd(enemy, 26.0)
		PadInput.release(&"block")
		var inside := 0
		for i in 60:
			await physics_frames(1)
			inside += int(_her_body().has_point(enemy.rig.muzzle_global()))
		check(inside == 0, "%s's gun does not swing down into her while he staggers (%d frames)" % [id, inside])
		check(stunned and enemy.reaction == null and player.health.current == before, "%s loses his footing when the shove is parried" % id)
		check(_shoves(enemy) == 0, "%s's shove is over once it is parried" % id)
		if enemy is HeavyGunner and enemy.data.behavior_params.get("front_armor", true):
			check(enemy._guard(hit(1, false, player.global_position + Vector2(0.0, -24.0))) == Hurtbox.Guard.NONE, "%s's armour lets her blade through while he staggers" % id)
		enemy.queue_free()
		await physics_frames(30)
	AimInput.using_gamepad = pad
	await end_level(level)


## 槍管過熱、裝甲打開時不推人，那是她的機會；槍照樣收著，不插在她身上。
func _test_too_hot_to_shove() -> void:
	await open_level(20.0)
	for id: String in ["collector_heavy", "heavy_gunner"]:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
		enemy.health.setup(500, 0.0)
		enemy.facing = -1
		place_player(24.0)
		await physics_frames(60)
		enemy.fsm.transition(&"vent")
		var inside := 0
		var stayed := true
		for i in 60:
			_crowd(enemy, 26.0)
			await physics_frames(1)
			stayed = stayed and enemy.reaction == null and enemy.fsm.is_in(&"vent")
			if i > 10:
				inside += int(_her_body().has_point(enemy.rig.muzzle_global()))
		check(stayed, "%s stays open while his gun cools, even with her in his face" % id)
		check(inside == 0, "%s keeps the hot muzzle out of her (%d frames)" % [id, inside])
		enemy.queue_free()
		await physics_frames(2)
	await end_level(level)


## 站著不動八秒：被推比被貼著開槍受的傷不會多。八種全部量過十五秒，前後相差不超過一次；這裡只留最慢和最準的兩種。
func _test_hurts_no_more() -> void:
	await open_level(20.0)
	for id: String in ["collector_heavy", "sniper"]:
		var hurt: Array[int] = []
		for with_shove: bool in [false, true]:
			var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
			enemy.health.setup(500, 0.0)
			enemy.facing = -1
			if not with_shove:
				enemy._shove_rule = {}
			level.player.health.setup(999, level.player.tuning.hurt_invulnerability)
			level.player.global_position = enemy.global_position + Vector2(-26.0, 0.0)
			var hits := 0
			var last := level.player.health.current
			for i in 480:
				await physics_frames(1)
				if level.player.health.current < last:
					hits += last - level.player.health.current
				last = level.player.health.current
			hurt.append(hits)
			enemy.queue_free()
			ProjectilePool.clear_in_radius(level.player.global_position, 5000.0, Combat.Team.ENEMY)
			await physics_frames(2)
		print("SHOVE_HURT %s before=%d after=%d" % [id, hurt[0], hurt[1]])
		check(hurt[1] <= hurt[0] + 1, "%s hurts her no more than he used to (%d, was %d)" % [id, hurt[1], hurt[0]])
	await end_level(level)


## 身上（頭以下）現在畫著幾塊預警的光。
func _chest_lights(enemy: Enemy) -> int:
	var fx := enemy._telegraph_fx
	if fx == null:
		return 0
	var chest := Rect2(enemy.global_position + Vector2(-16.0, -enemy.data.body_size.y * 0.8), Vector2(32.0, enemy.data.body_size.y * 0.7))
	var found := 0
	for quad in fx._shown:
		var middle := (fx._corners[quad * 4] + fx._corners[quad * 4 + 2]) * 0.5
		found += int(chest.has_point(middle) and fx._tints[quad].a > 0.02)
	return found


## 槍一收、被打斷、死掉，槍上的光立刻熄：不留在胸口像著火。
func _test_no_light_on_chest() -> void:
	await open_level(20.0)
	for id: String in ["grunt", "heavy_gunner", "collector_heavy"]:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
		enemy.health.setup(500, 0.0)
		enemy.facing = -1
		place_player(24.0)
		for i in 400:
			await physics_frames(1)
			if enemy.get("_heat") == null and enemy.is_telegraphing() or enemy.get("_heat") != null and enemy.get("_heat") > 0.6:
				break
		var lit := 0
		for i in 60:
			_crowd(enemy, 26.0)
			await physics_frames(1)
			lit += int(i > 1 and enemy.reaction is GunShove and _chest_lights(enemy) > 0)
		check(enemy.reaction is GunShove and lit == 0, "%s has no light on his chest while the gun is drawn in (%d frames)" % [id, lit])
		enemy.reaction.stop()
		enemy.reaction = null
		for how: String in ["stunned", "killed"]:
			enemy._start_telegraph(1.0)
			enemy.telegraph_fx().charge(enemy._muzzle(), 1.0)
			enemy.telegraph_fx().show_now()
			check(enemy.telegraph_fx().is_showing(), "%s's warning is lit" % id)
			if how == "stunned":
				enemy.stun(0.5)
			else:
				enemy._on_died(null)
			check(not enemy.telegraph_fx().is_showing() and not enemy._telegraph_light.enabled, "%s's warning is out the moment he is %s" % [id, how])
		enemy.queue_free()
		await physics_frames(2)
	await end_level(level)


## 專屬動作淡入淡出時（彈鏈被打壞），槍跟著前手走。
func _test_gun_stays_in_hand() -> void:
	await open_level(20.0)
	for id: String in ["heavy_gunner", "collector_heavy"]:
		var enemy := spawn("res://data/enemies/%s.tres" % id, 38.0)
		enemy.health.setup(500, 0.0)
		enemy.facing = -1
		place_player(24.0)
		await physics_frames(90)
		var belt: Dictionary = RigLibrary.load_json(PartWear.PATH)["enemies"][id]["belt"]["reaction"]
		PartReaction.start(enemy, belt, null)
		var loose := 0.0
		for i in 200:
			await physics_frames(1)
			loose = maxf(loose, _palm(enemy, &"hand_front").distance_to(enemy.rig.weapon_root().global_position))
		print("BELT %s %.2f px" % [id, loose])
		check(loose < 1.5, "%s never lets go of the gun while he fixes the belt (%.2f px)" % [id, loose])
		enemy.queue_free()
		await physics_frames(2)
	await end_level(level)
