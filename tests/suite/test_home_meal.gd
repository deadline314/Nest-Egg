class_name HomeMealSuite
extends TestSuite
## 回家吃飯（NE-683）：坐下來吃完生命補滿、桌上那份收掉；跳過也一樣補；同一頓不能再補一次，讀檔也不補。

const DINNER := &"ch1_b_dinner_food"
const MEALS := {
	"res://data/levels/ch1_pawnshop.tres": [&"ch1_b_dinner", &"ch1_dinner_done", &"ch1_prologue_exit"],
	"res://data/levels/ch2_pawnshop.tres": [&"ch2_t_home_meal", &"ch2_home_meal_eaten", &"ch2_morning_settled"],
	"res://data/levels/ch4_pawnshop.tres": [&"ch4_t_home_meal", &"ch4_kept_plate_finished", &"ch4_pawnshop_homecoming_seen"],
}


func run() -> void:
	_test_dinner_on_stage()
	for path: String in MEALS:
		await _test_meal(path, MEALS[path][0], MEALS[path][1], MEALS[path][2])
	await _test_chapter3_supper()
	GameState.start_new_run(GameState.difficulties[1])


func _open(path: String, flags: Array[StringName]) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	Story.reset_progress()
	for flag in flags:
		if flag != &"":
			GameState.set_flag(flag, true)
		if flag == &"ch2_morning_settled":   # 早上結帳那場同時記一筆收據，留飯要看到收據才開
			Progression.apply_story_transaction(load("res://data/story_transactions/ch1_commission_settled.tres"))
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _tray(level: Level) -> PropNode:
	for node: Node in runner.get_tree().get_nodes_in_group(PropNode.GROUP):
		if node is PropNode and level.is_ancestor_of(node) and (node as PropNode).data.id == HomeMeal.TRAY:
			return node
	return null


## 一整頓：碗裡的飯和桌上的菜都變少，碗蓋住托著它的手。
func _test_dinner_on_stage() -> void:
	var steps: Array = Story._scenes[String(DINNER)]["steps"]
	var states := {}
	for step: Dictionary in steps:
		if step["do"] == "prop":
			states[step["id"]] = step["state"]
	check(states.get("rin_bowl") == "empty" and states.get("k_bowl") == "half" and states.get("dining_table") == "little", "her bowl ends empty and the dishes are nearly gone")
	check(steps.any(func(step: Dictionary) -> bool: return step["do"] == "prop_hold" and step["id"] == "rin_bowl" and step.get("over_hand", false)), "the bowl is drawn over the hand that holds it")
	check(CutsceneChecker.estimate_seconds(Story._scenes[String(DINNER)]) + CutsceneChecker.estimate_seconds(Story._scenes["ch1_b_dinner"]) <= 60.0, "the whole dinner stays under a minute")


func _test_meal(path: String, scene: StringName, eaten: StringName, ready: StringName) -> void:
	var level := await _open(path, [ready])
	var health := level.player.health
	var tray := _tray(level)
	check(tray != null and tray.visible, "%s: a meal waits on the table" % path)
	health.current = 1
	Story.auto_skip = true   # 跳過也一樣補滿
	check(Story.play(scene, false), "%s: she sits down to eat" % scene)
	for i in 60:
		if health.current == health.max_health:
			break
		await physics_frames(1)
	Story.auto_skip = false
	check(GameState.has_flag(eaten) and health.current == health.max_health, "%s: skipping the meal still fills her health" % scene)
	check(tray != null and not tray.visible, "%s: the eaten meal is off the table" % scene)
	health.current = 1
	GameState.set_flag(eaten, true)
	await physics_frames(3)
	check(health.current == 1, "%s: the same meal cannot heal twice" % scene)
	await end_level(level)
	level = await _open(path, [ready, eaten])
	level.player.health.current = 1
	await physics_frames(3)
	tray = _tray(level)
	check(level.player.health.current == 1 and tray != null and not tray.visible, "%s: coming back after loading finds an empty table and no second heal" % path)
	await end_level(level)


## 第三章的早飯和晚飯本來就在桌邊演，吃完也補滿；桌上有紙牌的那份留著給她看。
func _test_chapter3_supper() -> void:
	var level := await _open("res://data/levels/ch3_pawnshop.tres", [])
	level.player.health.current = 1
	GameState.set_flag(&"ch3_home_supper_done", true)
	await physics_frames(3)
	check(level.player.health.current == level.player.health.max_health and _tray(level).visible, "supper in chapter three fills her health")
	await end_level(level)
