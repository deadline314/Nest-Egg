class_name MealRoundSuite
extends TestSuite
## 三份飯，十一個人（NE-588）：燈一盞一盞亮、倒多倒少都走得完、鍋子空了有人補、讀檔接著送、舊存檔不必重做。

const CLINIC := "res://data/levels/ch3_clinic.tres"
const SPEC := "res://data/meal_round/clinic.json"


func run() -> void:
	_test_data()
	await _test_feet_when_she_stops()
	await _test_greedy_round()
	await _test_careful_round()
	await _test_old_saves()
	await _test_gatekeeper_takes_the_bowl()


func _test_data() -> void:
	var spec := MealRound.read(SPEC)
	check(not spec.is_empty(), "the round's data loads")
	check((spec["people"] as Array).size() == 11, "eleven people for three portions")
	for prompt: Dictionary in (spec["prompts"] as Dictionary).values():
		check(prompt.has("zh") and prompt.has("en") and prompt.has("ja"), "every prompt has three languages")
	check(MealRound.parse_bowls("3,1,8", 11, 8) == PackedInt32Array([3, 1, 8]), "saved bowls read back")
	for broken: String in ["unset", "", "3,x", "9", "0", "1,1,1,1,1,1,1,1,1,1,1,1"]:
		check(MealRound.parse_bowls(broken, 11, 8).is_empty(), "a broken save starts over: %s" % broken)


func _open() -> Level:
	var data := (load(CLINIC) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _round(level: Level) -> MealRound:
	return level.get_node_or_null("MealRound") as MealRound


func _begin() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch3_clinic_access")
	GameState.set_flag(MealRound.STARTED)


func _stand_at(level: Level, meal: MealRound, i: int) -> void:
	level.player.global_position = Vector2(meal.windows[i].position.x - MealRound.STEP_IN, 320.0)
	level.player.velocity = Vector2.ZERO


func _lit(meal: MealRound) -> int:
	return meal.windows.filter(func(window: MealWindow) -> bool: return window.stage != MealWindow.Stage.DARK).size()


## 站到第 i 扇前面，等碗伸出來，舀 count 勺；拿不到就回傳 false。
func _give(level: Level, meal: MealRound, i: int, count: int) -> bool:
	_stand_at(level, meal, i)
	for n in 300:
		if meal._window_ready(i):
			break
		await frames(1)
	for n in count:
		if not meal._window_ready(i):
			return n > 0
		meal._use_window(i)
		await _until_done(meal)
	return true


func _until_done(meal: MealRound) -> void:
	for n in 300:
		if meal._scooping == null:
			return
		await frames(1)
	check(false, "a ladle never came back to the pot")


## 看一整勺：手一直握著柄、不高過下巴、不貼在臉前，手肘低於肩膀，另一隻手扶著鍋邊。
func _watch_scoop(level: Level, meal: MealRound, i: int, what: String) -> void:
	var rig: CharacterRig = (level.player._visual as PlayerVisual).rig
	var off_grip := 0.0
	var chin := INF
	var ahead := INF
	var elbow := INF
	var rim := 0.0
	var moved := 0.0
	var last := Vector2.INF
	meal._use_window(i)
	for n in 300:
		await runner.get_tree().physics_frame
		if meal._scooping == null:
			break
		if meal._hands < 1.0:
			continue
		var hand := rig.hand_contact_global(&"front")
		off_grip = maxf(off_grip, hand.distance_to(meal._grip_of(meal.ladle_pose())))
		chin = minf(chin, hand.y - rig.bone(&"head").global_position.y)
		ahead = minf(ahead, hand.x - rig.bone(&"head").global_position.x)
		elbow = minf(elbow, rig.bone(&"arm_front_lower").global_position.y - rig.bone(&"arm_front_upper").global_position.y)
		rim = maxf(rim, rig.hand_contact_global(&"back").distance_to(meal._pot_mouth() + Vector2(-7.4, 0.5)))
		if last.is_finite():
			moved = maxf(moved, (hand - last).length())
		last = hand
	check(off_grip < 3.0, "%s: her hand stays on the ladle (%.1f)" % [what, off_grip])
	check(chin > 0.0, "%s: the hand never rises above her chin (%.1f)" % [what, chin])
	check(ahead > 5.0, "%s: the hand works in front of her, not in her face (%.1f)" % [what, ahead])
	check(elbow > 1.0, "%s: the elbow stays below the shoulder (%.1f)" % [what, elbow])
	check(rim < 3.0, "%s: the other hand holds the pot (%.1f)" % [what, rim])
	check(moved < 3.0, "%s: the hand never jumps (%.1f px in one frame)" % [what, moved])


## 推車時跨步，停下來 0.3 秒之後兩腳收到肩膀底下；放開推車才回到平常的站距。
func _test_feet_when_she_stops() -> void:
	_begin()
	var level := await _open()
	var meal := await _start(level)
	var rig: CharacterRig = (level.player._visual as PlayerVisual).rig
	var shoulders := rig.bone(&"arm_front_upper").global_position.distance_to(rig.bone(&"arm_back_upper").global_position)
	var apart := func() -> float: return absf(rig.bone(&"foot_front").global_position.x - rig.bone(&"foot_back").global_position.x)
	var stride := 0.0
	for turn in 2:
		var key: StringName = &"move_right" if turn == 0 else &"move_left"
		Input.action_press(key)
		for n in 50:
			await frames(1)
			stride = maxf(stride, apart.call())
		Input.action_release(key)
		for n in 60:
			await frames(1)
			if absf(level.player.velocity.x) < 1.0:
				break
		await frames(18)
		check(apart.call() <= shoulders * 1.3, "stopping brings her feet under her shoulders (%.1f apart, shoulders %.1f)" % [apart.call(), shoulders])
	check(stride > shoulders * 2.0, "pushing the cart is a real stride (%.1f)" % stride)
	meal.let_go()
	await frames(40)
	check(apart.call() > shoulders * 1.3, "away from the cart she stands as before (%.1f)" % apart.call())
	await end_level(level)


func _start(level: Level) -> MealRound:
	var meal := _round(level)
	level.player.global_position = Vector2(808.0, 320.0)
	await frames(20)
	check(GameState.has_flag(MealRound.AWAKE), "Sister Zhi comes in once Rin is near the corridor")
	check(meal._grip_ready() and _lit(meal) == 0, "the cart waits and no lamp is on yet")
	meal.take()
	return meal


func _test_greedy_round() -> void:
	_begin()
	var level := await _open()
	var meal := await _start(level)
	check(level.player.is_noncombat_room() and level.player.load_scale < 1.0, "both hands are on a heavy cart")
	var talkers := runner.get_tree().get_nodes_in_group(NpcActor.GROUP).filter(func(node: Node) -> bool: return node is NpcActor and (node as NpcActor).interaction_available())
	check(talkers.is_empty(), "nobody else asks for the button while she pushes it")
	await frames(90)
	var rig: CharacterRig = (level.player._visual as PlayerVisual).rig
	var bar := Vector2(meal._handle_x(), MealRound.FLOOR_Y - MealRound.CART_SIZE.y)
	for hand: StringName in [&"front", &"back"]:
		check(rig.hand_contact_global(hand).distance_to(bar) < 4.0, "her %s hand stays on the push bar" % hand)
	Input.action_press(&"move_left")
	await frames(24)
	bar = Vector2(meal._handle_x(), MealRound.FLOOR_Y - MealRound.CART_SIZE.y)
	check(level.player.facing == 1 and level.player.velocity.x < -5.0 and rig.hand_contact_global(&"front").distance_to(bar) < 5.0, "pulling the cart back she walks backwards with her hands on it")
	Input.action_release(&"move_left")
	# 站得太遠或太近，車都會自己推到剛好的距離
	for at: float in [MealRound.REACH.y - 1.0, MealRound.REACH.x + 1.0]:
		level.player.global_position.x = meal.windows[0].position.x - at
		level.player.velocity = Vector2.ZERO
		await frames(90)
		check(absf(meal._off(0)) < 2.0, "from %.0f px away the cart rolls to where the bowl is over the pot (%.1f)" % [at, meal._off(0)])
	await _watch_scoop(level, meal, 0, "giving")
	check(meal.bowls == PackedInt32Array([1]), "one press is one ladle")
	# 還沒舀完又按一次：接著再舀一勺，不會白按
	meal._use_window(0)
	await frames(40)
	meal._use_window(0)
	await _until_done(meal)
	check(meal.bowls == PackedInt32Array([3]), "a press in the middle of a ladle is kept (%s)" % meal.bowls)
	check(await _give(level, meal, 0, 5), "bowl 1 takes a whole portion")
	for i in range(1, 3):
		check(await _give(level, meal, i, 7), "bowl %d takes a whole portion" % (i + 1))
		await _watch_scoop(level, meal, i, "ladle %d of the pot" % (i * 8 + 8))
		check(_lit(meal) == i + 1, "only one lamp comes on at a time")
	check(meal.pot == 0 and meal.bowls == PackedInt32Array([8, 8, 8]), "three full bowls empty the pot")
	_stand_at(level, meal, 3)
	await frames(120)
	check(_lit(meal) == 4 and meal._window_prompt(3) == meal._text("scrape"), "a fourth lamp is on and the pot is empty")
	# 芷姐跟在後面：不能搭話時頭上沒有泡泡，停在送過的窗旁輪流做三件事，伸手的都真的碰到。
	var chores := {}
	var bubble := false
	var worst := 0.0
	for i in 1500:
		await frames(1)
		bubble = bubble or meal._nurse._marks_visible()
		if meal._chore == &"" or meal._chore_time < 1.0:
			continue
		chores[meal._chore] = true
		if meal._chore != &"pot":
			var want: Vector2 = meal._chore_window.bowl_mouth() + MealRound.HANDED_AT if meal._chore == &"hand" else meal._chore_window.global_position
			worst = maxf(worst, meal._nurse._actor.hand_contact_global(&"front").distance_to(want))
		if chores.size() == MealRound.CHORES.size():
			break
	check(chores.size() == MealRound.CHORES.size(), "Sister Zhi hands the bowl, leans on the sill and looks at the pot %s" % [chores.keys()])
	check(worst < 8.0, "her hand is on what she works at (%.1f)" % worst)
	check(not bubble, "no talk bubble hangs over her while Rin's hands are on the cart")
	# 回頭勻：婆婆自己推出來兩勺，貼膠布的人不給。
	_stand_at(level, meal, 0)
	await frames(10)
	await _watch_scoop(level, meal, 0, "taking back")
	check(meal.bowls[0] == 6 and meal.pot == 2, "the first bowl gives two ladles back")
	_stand_at(level, meal, 1)
	await frames(10)
	meal._use_window(1)
	await frames(10)
	check(meal.bowls[1] == 8 and not meal._window_ready(1), "the second person keeps the bowl and is not asked again")
	check(await _give(level, meal, 3, 2), "what came back feeds the fourth person")
	_stand_at(level, meal, 4)
	await frames(120)
	await _watch_scoop(level, meal, 4, "scraping")
	check(GameState.has_flag(MealRound.SHARED) and meal.pot == 7, "scraping the pot brings out Sister Zhi's own lunch")
	# 讀檔：從第五扇接著送。
	var saved := GameState.story_progress_snapshot()
	await end_level(level)
	GameState.restore_story_progress(JSON.parse_string(JSON.stringify(saved)))
	level = await _open()
	meal = _round(level)
	check(meal.bowls == PackedInt32Array([6, 8, 8, 2]) and _lit(meal) == 4 and meal.pot == 7, "coming back keeps every bowl and what is left in the pot")
	level.player.global_position = Vector2(meal._handle_x(), 320.0)
	await frames(10)
	meal.take()
	for i in range(4, 11):
		check(await _give(level, meal, i, 1), "person %d still gets something" % (i + 1))
	await frames(60)
	check(GameState.has_flag(MealRound.SERVED) and not meal.held, "after the bowl nobody takes, the round is done")
	check(GameState.get_flag(MealRound.FULLEST) == "iv", "she remembers whose bowl was too full")
	check(_lit(meal) == 11, "eleven lamps are on")
	check(level.player.is_noncombat_room() and is_equal_approx(level.player.load_scale, 1.0), "her hands are free again and the gun stays put away")
	level.player.global_position.x = 1520.0
	await frames(4)
	check(not level.player.is_noncombat_room(), "beside the cracked wall she can use it")
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c08_result", "Sister Zhi has the papers ready")
	await end_level(level)


func _test_careful_round() -> void:
	_begin()
	var level := await _open()
	var meal := await _start(level)
	for i in 11:
		check(await _give(level, meal, i, 2), "two ladles for person %d" % (i + 1))
	level.player.global_position.x -= 60.0
	await frames(60)
	check(GameState.has_flag(MealRound.SERVED) and not GameState.has_flag(MealRound.SHARED), "small bowls reach everyone from one pot")
	check(GameState.get_flag(MealRound.FULLEST) == "none", "nobody's bowl was too full")
	await end_level(level)


## 老賈先轉頭跟左邊的凜說話，拿到碗以後轉回桌前捧起來：上身不折到桌上，兩手都在碗邊。
func _test_gatekeeper_takes_the_bowl() -> void:
	_begin()
	for name in [&"ch3_janus_disabled", &"ch3_janus_aftercare_done"]:
		GameState.set_flag(name)
	var data := (load("res://data/levels/ch3_gate_hall.tres") as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	var level := await spawn_level(data)
	var found := runner.get_tree().get_nodes_in_group(NpcActor.GROUP).filter(func(node: Node) -> bool: return node is NpcActor and (node as NpcActor).data != null and (node as NpcActor).data.id == &"ch3_gatekeeper")
	var jia := found[0] as NpcActor
	level.player.global_position = jia.global_position + Vector2(-24.0, 0.0)
	await frames(60)
	check(jia._actor.facing == -1, "he turns to Rin while his hands are empty")
	check(level.player.is_noncombat_room() and not level.hud.crosshair.visible, "with the rack stopped there is nothing left to shoot, so the gun is away beside his desk")
	GameState.set_flag(&"ch3_jia_fed")
	await frames(130)
	var bowl := jia._actor.get_node("Held_front") as Node2D
	check(jia._actor.facing == jia.data.facing, "with the bowl he faces the desk again")
	for hand: StringName in [&"front", &"back"]:
		check(jia._actor.rig.bone(&"hand_" + hand).global_position.distance_to(bowl.global_position) < 4.0, "his %s hand is on the bowl" % hand)
	var head := jia._actor.rig.bone(&"head").global_position - jia.global_position
	check(head.y < -33.0 and absf(head.x) < 5.0, "he sits upright over the bowl %s" % head)
	await end_level(level)


func _test_old_saves() -> void:
	_begin()
	GameState.set_flag(MealRound.DONE)
	var level := await _open()
	var meal := _round(level)
	check(_lit(meal) == 11 and not meal._can_act(), "an old save with the receipt finds the lamps on and nothing to redo")
	await end_level(level)
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch3_clinic_access")
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c05_lunch_ask", "an old save in the middle of the papers is asked to help first")
	GameState.start_new_run(GameState.difficulties[1])
