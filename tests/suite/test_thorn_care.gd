class_name ThornCareSuite
extends ThornSuite
## 打完以後看護來接棘的母親（NE-566、NE-567）：斷了線就扶她進屋；棘自己按掉復原就只留著門；缺資料時頭目戰照常。

const LIMIT := 60 * 60

var _said: Array[StringName] = []


func run() -> void:
	Story.scene_started.connect(_on_said)
	await _test_cut()
	await _test_refused()
	_test_missing_data()
	Story.scene_started.disconnect(_on_said)


func _on_said(id: StringName, _mode: StringName) -> void:
	_said.append(id)


func _start() -> ThornCare:
	await _open()
	_said.clear()
	_level.player.health.setup(5000, 0.1)
	_place(25.0)
	check(await wait_state(_boss, &"idle", 240), "Thorn wakes when the player comes near")
	return _boss.chair.care


func _test_cut() -> void:
	var care := await _start()
	check(care != null and is_instance_valid(care.mother) and care.mother._actor.pose == &"sit" and care.carer != null and not care.carer.visible, "she sits in the chair and nobody else is there during the fight")
	check(care._lip != null and care._lip.z_index > care.mother._actor.z_index and care._lip.modulate.a == 1.0, "the front edge of the ring is drawn in front of her shoes")
	check(care._open_door == null, "the door behind her is shut and dark before he comes")
	_boss.cut_box.opened.emit()
	await physics_frames(60)
	check(GameState.get_flag(ThornBoss.END_FLAG) == "cut_before" and not care.is_playing(), "the caregiver waits until the ladder is open")
	_place(60.0)
	GameState.set_flag(ThornCare.RESOLVED)
	var stairs: Array = care._spec["stairs"]
	var took := INF  # 她離開椅子那一刻，她的手離他的掌心多遠
	var side := Vector2(INF, -INF)  # 並肩走時兩人隔多遠
	var arm := 0.0  # 並肩走時他托著的手離她的前臂多遠
	var down := Vector2(INF, 0.0)  # 她踩下第一階時他在前面多遠、朝哪邊
	var led := 0.0  # 牽著下樓時兩隻手分開多遠
	var sat_again := false
	var clear := false  # 她走進去時門板已經完全收到旁邊
	for i in LIMIT:
		await physics_frames(1)
		if GameState.has_flag(ThornCare.SEEN):
			break
		var her := care.mother
		var him := care.carer
		if her._actor.pose != &"sit" and took == INF:
			took = her.palm(&"front").distance_to(him.palm(&"front"))
		sat_again = sat_again or took != INF and her._actor.pose == &"sit"
		if not her.is_strolling():
			continue
		var error := absf(her.global_position.y + care._sill.get(her, 0.0) - care._floor_at(her.global_position.x))
		if error > 1.0:
			check(false, "her feet are on the floor on the way (%.1f off at %.0f)" % [error, her.global_position.x])
			break
		if care._holds.has("%s:back" % him.name):
			var gap := her.global_position.x - him.global_position.x
			side = Vector2(minf(side.x, gap), maxf(side.y, gap))
			arm = maxf(arm, him.palm(&"front").distance_to(her.global_position + ThornCare.UNDER_ARM))
		elif her.global_position.x > float(stairs[0]) and care._holds.has("%s:front" % her.name):
			if down.x == INF:
				down = Vector2(him.global_position.x - her.global_position.x, him.facing_now())
			led = maxf(led, her.palm(&"front").distance_to(him.palm(&"front")))
		if care._walled == her:
			clear = is_instance_valid(care._open_door) and care._leaf_open >= 1.0
	check(GameState.has_flag(ThornCare.SEEN), "she is taken inside within a minute")
	check(_said.filter(func(id: StringName) -> bool: return String(id).contains("_care_")) == [ThornCare.ASK, ThornCare.WORRY, ThornCare.ANSWER], "the three lines come in order (%s)" % [_said])
	check(took < 3.0, "she gets up only after her hand is in his (%.1f apart)" % took)
	check(not sat_again, "she never drops back into a sitting pose on the way")
	check(side.x > 14.0 and side.y < 20.0 and arm < 4.0, "he walks half a step behind with a gap between them and his hand under her arm (%s, %.1f off)" % [side, arm])
	check(down.x > 20.0 and down.y < 0.0 and led < 4.0, "he goes down first, turns round and holds her hand on the steps (%s, %.1f apart)" % [down, led])
	check(clear, "the door stands wide open when she walks in")
	await physics_frames(2)
	check(not is_instance_valid(care.mother) and not is_instance_valid(care.carer) and care._sunk >= 1.0, "both are inside and the glass is down")
	check(care._open_door == null or care._open_door.is_queued_for_deletion(), "he shuts the door behind them")
	var player := _level.player
	_place(float(stairs[1]) / TILE + 2.0)
	await physics_frames(20)
	for goal: float in [float(stairs[0]) - 30.0, float(stairs[1]) + 30.0]:   # 凜自己走上這幾階、再走下來
		var key := &"move_left" if goal < player.global_position.x else &"move_right"
		var way := signf(goal - player.global_position.x)
		var off := 0
		Input.action_press(key)
		for i in 240:
			if (goal - player.global_position.x) * way <= 0.0:
				break
			await physics_frames(1)
			off += 0 if player.is_on_floor() else 1
		Input.action_release(key)
		await physics_frames(12)
		check((goal - player.global_position.x) * way <= 0.0 and off == 0 and absf(player.global_position.y - care._floor_at(player.global_position.x)) < 2.5,   # 兩個演員在椅子前面站得比地板前緣低 2 像素
				"Rin walks over the steps without a jump (%s, %d frames off the ground)" % [player.global_position, off])
	await end_level(_level)
	await _open()
	GameState.set_flag(ThornCare.SEEN)
	var later := ThornCare.new()
	_level.add_child(later)
	check(later.setup(_boss.chair._chair, _level, _boss.pattern.hooks, &"cut_before") and later.mother == null and later.carer == null, "she is not back in the chair when the roof is loaded again")
	await end_level(_level)


func _test_refused() -> void:
	var care := await _start()
	_boss.fsm.transition(&"released")  # 不讓他打人
	care.ended(&"refused")
	_place(60.0)
	GameState.set_flag(ThornCare.RESOLVED)
	for i in LIMIT:
		await physics_frames(1)
		if GameState.has_flag(ThornCare.SEEN):
			break
	await physics_frames(2)
	check(_said.has(ThornCare.LEAVE_BE) and not _said.has(ThornCare.ASK), "when Thorn ended it himself the caregiver only leaves the door open (%s)" % [_said])
	check(is_instance_valid(care.mother) and care.mother._actor.pose == &"sit" and care._sunk == 0.0 and not is_instance_valid(care.carer), "she stays in her chair and he goes back to the door")
	check(is_instance_valid(care._open_door), "the door is left open for her")
	await end_level(_level)


func _test_missing_data() -> void:
	var care := ThornCare.new()
	check(not care.setup(null, null, {}, &""), "without a chair or positions nothing is placed and nothing breaks")
	care.free()
