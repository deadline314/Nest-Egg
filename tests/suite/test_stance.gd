class_name StanceSuite
extends EnemySuiteBase
# changed-test-inputs: art/motion/*.json art/shaders/character_light.gdshader game/rig/humanoid_animator.gd game/rig/stance_audit.gd
## 敵人站得穩不穩（NE-627）：每一份有腳的敵人資料、每一種站著的樣子，量鞋底、兩腳張開、重心與膝蓋；
## 站久了腳不滑、身體在呼吸；站在平台邊、牆邊腳不踩空；重的站得寬、低的真的低。

const SECONDS := 5.0
const SLIDE := 0.1
const GUNNER := "res://data/enemies/heavy_gunner.tres"


func run() -> void:
	_test_every_stance()
	_test_breathing_does_not_slide()
	_test_everyone_has_their_own_stance()
	_test_audit_catches_the_old_stance()
	_test_walk_and_stop()
	_test_stops_by_stepping()
	await _test_edges_and_walls()
	await _test_things_are_in_the_hand()


func _test_every_stance() -> void:
	for data in StanceAudit.enemies():
		for pose: String in StanceAudit.POSES:
			var rig := StanceAudit.dress(runner, data)
			if rig == null:
				continue
			StanceAudit.stand(rig, data, pose)
			var problems := StanceAudit.problems(StanceAudit.measure(rig, data.rig_weapon), rig)
			check(problems.is_empty(), "%s stands firmly while %s: %s" % [data.id, pose, ", ".join(problems)])
			var bent := rig.bone_order().filter(func(bone: StringName) -> bool: return absf(rig.bone(bone).transform.determinant() - 1.0) > 0.0001)
			check(bent.is_empty(), "%s only turns and moves his bones while %s, never scales them: %s" % [data.id, pose, bent])
			if pose == "calm":
				var turned := float((rig.animator._motion["idle"] as Dictionary)["turn_out"])
				var drawn: Variant = (rig.body_items().filter(func(item: Array) -> bool: return item[1] == &"foot_back")[0][0] as CanvasItem).get_instance_shader_parameter(&"turned_width")
				check(is_equal_approx(1.0 if drawn == null else float(drawn), turned), "%s has his back foot drawn turned out (%s, wanted %.2f)" % [data.id, drawn, turned])
			rig.queue_free()


func _test_breathing_does_not_slide() -> void:
	for data in StanceAudit.enemies():
		var rig := StanceAudit.dress(runner, data)
		if rig == null:
			continue
		var input := StanceAudit.stand(rig, data, "ready")
		var w := StanceAudit.watch(rig, input, data.rig_weapon, SECONDS)
		var slide := maxf(w["slide"][0], w["slide"][1])
		check(slide <= SLIDE and w["sole"].x >= -StanceAudit.SOLE_GAP and w["sole"].y <= StanceAudit.SOLE_GAP,
				"%s keeps both feet where they are for %d s (slides %.2f px, soles %.2f to %.2f)" % [data.id, SECONDS, slide, w["sole"].x, w["sole"].y])
		check((w["hip"] as Rect2).size.length() > 0.1, "%s breathes and shifts its weight while standing (%s)" % [data.id, (w["hip"] as Rect2).size])
		check(w["balance"].x >= StanceAudit.BALANCE.x and w["balance"].y <= StanceAudit.BALANCE.y, "%s never tips over its feet (%.2f to %.2f)" % [data.id, w["balance"].x, w["balance"].y])
		rig.queue_free()


func _test_everyone_has_their_own_stance() -> void:
	var stances := {}
	for id: String in ["grunt", "heavy_gunner", "slasher", "collector_gunner", "collector_brute"]:
		var data := load("res://data/enemies/%s.tres" % id) as EnemyData
		var rig := StanceAudit.dress(runner, data)
		StanceAudit.stand(rig, data, "calm")
		var r := StanceAudit.measure(rig, data.rig_weapon)
		stances[id] = {"spread": r["spread"] / (absf(rig.rest(&"hip").y) * rig.body_scale()), "balance": r["balance"], "lean": r["lean"], "knee": maxf(r["knee"][0], r["knee"][1])}
		rig.queue_free()
	var guard: Dictionary = stances["grunt"]
	check(stances["heavy_gunner"]["spread"] > guard["spread"] * 1.2 and stances["heavy_gunner"]["knee"] < 25.0, "the heavy gunner stands wide on nearly straight legs (%s)" % stances)
	check(absf(guard["balance"] - 0.5) < 0.08, "a guard keeps his weight in the middle (%.2f)" % guard["balance"])
	check(stances["collector_gunner"]["balance"] < guard["balance"] - 0.06, "a debt collector rests on his back leg (%.2f)" % stances["collector_gunner"]["balance"])
	check(stances["slasher"]["lean"] > guard["lean"] + 8.0, "the slasher leans forward (%s)" % stances)


## 走路停下：兩隻腳輪流踏到站姿，貼著地的腳不能在地上拖；收到一半又起步也不能一格跳過去。
func _test_stops_by_stepping() -> void:
	for id: String in ["grunt", "slasher", "collector_gunner", "heavy_gunner"]:
		var data := load("res://data/enemies/%s.tres" % id) as EnemyData
		var rig := StanceAudit.dress(runner, data)
		var input := StanceAudit.stand(rig, data, "calm")
		var dragged := 0.0
		var jumped := 0.0
		for run: int in 6:  # 停在不同的步伐相位；單數次收到一半就再起步
			var was: Array[Vector2] = []
			for frame in 150:
				var walking := frame < 90 + run * 7 or run % 2 == 1 and frame >= 96 + run * 7
				input.velocity = Vector2(data.move_speed if walking else 0.0, 0.0)
				rig.global_position.x += input.velocity.x / 60.0
				rig.animate(1.0 / 60.0, input)
				var now: Array[Vector2] = []
				for foot in StanceAudit.FEET:
					var low := Vector2(0.0, -INF)
					for point in StanceAudit.sole_points(rig, foot):
						low = point if point.y > low.y else low
					now.append(Vector2(rig.animator.bone_pos(foot).x, low.y))
				if frame >= 90 + run * 7 and not walking:
					var ground := maxf(now[0].y, now[1].y)
					for i in 2:
						if was[i].y > ground - 0.3 and now[i].y > ground - 0.3:
							dragged = maxf(dragged, absf(now[i].x - was[i].x))
				if frame > 60:
					for i in 2:
						jumped = maxf(jumped, absf(now[i].x - was[i].x) * rig.body_scale() - data.move_speed / 60.0)
				was = now
		check(dragged <= 0.5, "%s: a foot on the ground stays put while he comes to a stop (moved %.2f px in one frame)" % [id, dragged])
		check(jumped <= 5.0, "%s: no foot jumps when he stops or sets off again (%.1f px in one frame)" % [id, jumped])
		rig.queue_free()


## 對照：把腳放開（原本的站法）一定要量得出問題，不然這個檢查沒有用。
func _test_audit_catches_the_old_stance() -> void:
	var data := load(GUNNER) as EnemyData
	var rig := StanceAudit.dress(runner, data)
	rig.animator._motion = rig.animator._motion.duplicate(true)  # 動作資料大家共用，不能改到別人
	(rig.animator._motion["idle"] as Dictionary)["pin_feet"] = false
	StanceAudit.stand(rig, data, "aim")
	check(StanceAudit.problems(StanceAudit.measure(rig, data.rig_weapon), rig).size() >= 3, "the audit rejects the stance the gunner used to have")
	rig.queue_free()


## 走一段再停下：身體高度一格不會跳，停好之後兩腳都踩著。
func _test_walk_and_stop() -> void:
	for data in StanceAudit.enemies():
		var rig := StanceAudit.dress(runner, data)
		if rig == null:
			continue
		var input := StanceAudit.stand(rig, data, "ready")
		var last := rig.animator.bone_pos(&"hip").y
		var jump := 0.0
		for i in 150:
			input.velocity.x = data.move_speed if i > 5 and i < 70 else 0.0
			rig.animate(StanceAudit.DT, input)
			jump = maxf(jump, absf(rig.animator.bone_pos(&"hip").y - last))
			last = rig.animator.bone_pos(&"hip").y
		var problems := StanceAudit.problems(StanceAudit.measure(rig, data.rig_weapon), rig)
		check(problems.is_empty(), "%s stands firmly again after a walk: %s" % [data.id, ", ".join(problems)])
		check(jump <= 1.0, "%s starts and stops without a jump of the hips (%.2f px in one frame)" % [data.id, jump])
		rig.queue_free()


## 真的敵人站在平台邊、貼著牆：前腳收回來，整隻鞋都在地上、不穿進牆裡；腳下看得到影子，跳起來就變淡。
func _test_edges_and_walls() -> void:
	await open_level(3.0)
	for path: String in [GRUNT_PATH, GUNNER]:
		var id := path.get_file().get_basename()
		var half := (load(path) as EnemyData).body_size.x * 0.5
		var ledge := await _posted(path, Vector2(66.0 * 16.0 - 3.0, 12.0 * 16.0))
		check(_foremost(ledge) <= 66.0 * 16.0 + 0.6 and ledge.is_on_floor(), "%s keeps the front foot on the platform (%.1f past the edge)" % [id, _foremost(ledge) - 66.0 * 16.0])
		check(_soles_down(ledge), "%s still has both soles down at the edge" % id)
		ledge.queue_free()
		var wall := await _posted(path, Vector2(30.0 * 16.0 - half - 0.5, FLOOR_Y))
		check(_foremost(wall) <= 30.0 * 16.0 + 0.6, "%s does not put a foot into the wall (%.1f in)" % [id, _foremost(wall) - 30.0 * 16.0])
		wall.queue_free()
		var open := await _posted(path, Vector2(16.0 * 16.0, FLOOR_Y))
		var shadow := open.get_node(^"ContactShadow") as ContactShadow
		check(shadow.is_cast() and shadow._has_feet and minf(ShadowPaint.foot_weight(shadow._feet[0].y), ShadowPaint.foot_weight(shadow._feet[1].y)) > 0.95,
				"%s has a dark shadow under each foot while standing" % id)
		var sole := ContactShadow.FOOT_HALF * shadow._bulk()
		var between := ShadowPaint._bell(clampf(0.5 - absf(shadow._feet[0].x - shadow._feet[1].x) * 0.25 / sole, 0.0, 1.0))
		check(between < 0.5, "%s shows ground between the two feet instead of one long line (%.2f)" % [id, between])
		var standing := shadow._surface
		open.set_physics_process(false)
		open.position.y -= 30.0
		await physics_frames(20)
		check(shadow._surface > standing + 20.0 and shadow.is_cast(), "%s leaves the shadow on the floor when off the ground" % id)
		open.queue_free()
		await frames(2)
	await end_level(level)


## 手上拿的東西：握點落在拳頭裡，畫在身體前面、前臂與手指後面。
func _test_things_are_in_the_hand() -> void:
	await open_level(4.0)
	var holders := 0
	for data in StanceAudit.enemies():
		var enemy := spawn(data.resource_path, 24.0)
		await frames(3)
		if enemy._held_art != null:
			holders += 1
			var fist := enemy.rig.contact_part(&"hand_front")
			var grip := fist.to_local(enemy.to_global(enemy._hand_point()))
			check(fist.get_rect().grow(-2.0).has_point(grip), "%s holds it inside the fist (%s in %s)" % [data.id, grip, fist.get_rect()])
			var torso := enemy.rig.contact_surface(&"torso")
			check(enemy._held_art.z_index < fist.z_index and (torso == null or enemy._held_art.z_index > torso.z_index), "%s: the fingers cover what it holds and the body does not" % data.id)
		enemy.queue_free()
		await frames(1)
	check(holders >= 9, "everyone who holds something has it drawn in the hand (%d)" % holders)
	await end_level(level)


func _posted(path: String, at: Vector2) -> Enemy:
	var enemy := spawn(path, at.x / 16.0, at.y)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.move_speed = 0.01
	enemy.facing = 1
	await physics_frames(50)
	enemy.facing = 1
	await physics_frames(50)
	return enemy


func _foremost(enemy: Enemy) -> float:
	var far := -INF
	for foot in StanceAudit.FEET:
		for point in StanceAudit.sole_points(enemy.rig, foot):
			far = maxf(far, enemy.rig.to_global(point / enemy.rig.body_scale()).x)
	return far


func _soles_down(enemy: Enemy) -> bool:
	var r := StanceAudit.measure(enemy.rig, enemy.data.rig_weapon)
	return maxf(absf(r["sole"][0]), absf(r["sole"][1])) <= StanceAudit.SOLE_GAP
