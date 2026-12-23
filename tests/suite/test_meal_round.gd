class_name MealRoundSuite
extends TestSuite
## 三份飯，十一個人（NE-588）：燈一盞一盞亮、倒多倒少都走得完、鍋子空了有人補、讀檔接著送、舊存檔不必重做。

const CLINIC := "res://data/levels/ch3_clinic.tres"
const SPEC := "res://data/meal_round/clinic.json"


func run() -> void:
	_test_data()
	await _test_greedy_round()
	await _test_careful_round()
	await _test_old_saves()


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
	level.player.global_position = Vector2(meal.windows[i].position.x - 16.0, 320.0)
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
		await frames(int(MealRound.SCOOP_SECONDS * 60.0) + 4)
	return true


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
	# 站在搆得到的最遠處舀：碗上方那一刻，手要握著勺子
	level.player.global_position.x = meal.windows[0].position.x - MealRound.REACH.y + 1.0
	await frames(20)
	meal._use_window(0)
	await frames(int(MealRound.SCOOP_SECONDS * 60.0 * 0.75))
	check(meal._scooping != null and rig.hand_contact_global(&"front").distance_to(meal.ladle_tip()) < 12.0, "her hand is on the ladle over the bowl")
	await frames(30)
	for i in 3:
		check(await _give(level, meal, i, 8), "bowl %d takes a whole portion" % (i + 1))
		check(_lit(meal) == i + 1, "only one lamp comes on at a time")
	check(meal.pot == 0 and meal.bowls == PackedInt32Array([8, 8, 8]), "three full bowls empty the pot")
	_stand_at(level, meal, 3)
	await frames(120)
	check(_lit(meal) == 4 and meal._window_prompt(3) == meal._text("scrape"), "a fourth lamp is on and the pot is empty")
	# 回頭勻：婆婆自己推出來兩勺，貼膠布的人不給。
	_stand_at(level, meal, 0)
	await frames(10)
	meal._use_window(0)
	await frames(40)
	check(meal.bowls[0] == 6 and meal.pot == 2, "the first bowl gives two ladles back")
	_stand_at(level, meal, 1)
	await frames(10)
	meal._use_window(1)
	await frames(10)
	check(meal.bowls[1] == 8 and not meal._window_ready(1), "the second person keeps the bowl and is not asked again")
	check(await _give(level, meal, 3, 2), "what came back feeds the fourth person")
	_stand_at(level, meal, 4)
	await frames(120)
	meal._use_window(4)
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
	check(not level.player.is_noncombat_room() and is_equal_approx(level.player.load_scale, 1.0), "her hands are free again")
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
