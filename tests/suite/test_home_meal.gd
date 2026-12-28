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
	var auto := Story.auto_skip
	_test_dinner_on_stage()
	_test_jacket_slip()
	for path: String in MEALS:
		await _test_meal(path, MEALS[path][0], MEALS[path][1], MEALS[path][2])
	await _test_esc_still_eats()
	await _test_chapter3_supper()
	Story.auto_skip = auto   # 不還原的話，後面的套件會真的播過場，把人鎖住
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


## 一整頓：碗裡的飯和桌上的菜都變少；她吃飯時換成托碗和拿筷子的手，那兩種握法外觀資料裡都要有。
func _test_dinner_on_stage() -> void:
	var steps: Array = Story._scenes[String(DINNER)]["steps"]
	var states := {}
	for step: Dictionary in steps:
		if step["do"] == "prop":
			states[step["id"]] = step["state"]
	check(states.get("rin_bowl") == "empty" and states.get("k_bowl") == "half" and states.get("dining_table") == "little", "her bowl ends empty and the dishes are nearly gone")
	var rig := CharacterRig.new()
	runner.add_child(rig)
	rig.setup(PlayerVisual.SKIN_ID, "npc")
	var shapes := {}
	for step: Dictionary in steps:
		if step["do"] == "reach" and step.has("shape"):
			shapes[step["shape"]] = rig.set_hand_shape(StringName(step["hand"]), StringName(step["shape"]))
	check(shapes.size() == 3 and shapes.values().all(func(ok: bool) -> bool: return ok), "she eats with a hand made for the bowl and one made for chopsticks: %s" % shapes)
	check(not rig.set_hand_shape(&"front", &"no_such_shape") and rig.set_hand_shape(&"front", &"") and rig.grip_bend(&"hand_front") < 0.0, "an unknown shape is refused and the fist comes back")
	rig.queue_free()
	check(CutsceneChecker.estimate_seconds(Story._scenes[String(DINNER)]) + CutsceneChecker.estimate_seconds(Story._scenes["ch1_b_dinner"]) <= 60.0, "the whole dinner stays under a minute")


## 脫外套（NE-709）：衣服的幾片離開身上，穿回去時全部歸位；沒有的零件要指出來。
func _test_jacket_slip() -> void:
	var actor := CutsceneActor.new()
	runner.add_child(actor)
	actor.setup(&"slip_test", "rin", "", 2.0, "")
	var sleeve := actor.rig.find_children("jacket_sleeve_front_upper", "Sprite2D", true, false)
	sleeve.append_array(actor.rig.find_children("jacket_sleeve_front_upper", "Polygon2D", true, false))
	var part: CanvasItem = sleeve[0]
	var home := [part.get(&"position"), part.get(&"rotation"), part.z_index]
	actor.wear_jacket(false)
	check(actor.slip_parts(["jacket_sleeve_front_upper", "no_such_part"], Vector2(0, 8), 0.2, null, 0.0, -9) == PackedStringArray(["no_such_part"]), "a jacket piece that does not exist is named")
	check(part.visible and part.z_index == -9 and (part.get(&"position") as Vector2).is_equal_approx(home[0] + Vector2(0, 8)), "the sleeve slides down the arm behind her")
	actor.wear_jacket(true)
	check(part.get(&"position") == home[0] and part.get(&"rotation") == home[1] and part.z_index == home[2], "putting the jacket on returns every piece to its place")
	actor.queue_free()


## 老K叫吃飯那兩句按 Esc，飯照樣開始吃；已經因此沒吃到的存檔，找老K說話就吃得到。
func _test_esc_still_eats() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.reset_progress()
	GameState.set_flag(&"ch1_prologue_exit")
	var old_k := load("res://data/npcs/ch1_old_k.tres") as NpcData
	var offered := func() -> bool:
		var index := old_k.pick_talk(3, Story.was_seen, 0, GameState.has_flag)
		return index >= 0 and old_k.talks[index].scene == DINNER
	check(offered.call(), "Old K serves the dinner to anyone who missed it")
	check(Story.play(&"ch1_b_dinner"), "Old K calls her to dinner")
	for scene: StringName in [&"ch1_b_dinner", DINNER]:   # 先略過叫她的兩句，再略過吃飯；等到真的換場才按，機器慢時才不會兩次都按在第一場
		for i in 240:
			if Story._current_cinematic == scene:
				break
			await frames(1)
		await frames(4)
		check(Story._current_cinematic == scene, "%s is there to be skipped" % scene)
		Story.skip_cinematic()
	for i in 240:
		if GameState.has_flag(&"ch1_dinner_done") and not Story.is_cinematic_active():
			break
		await physics_frames(1)  # 等固定的遊戲時間；畫面跑得快慢不定，等格數不準
	check(GameState.has_flag(&"ch1_dinner_done"), "pressing Esc twice still finishes the dinner")
	check(not offered.call(), "and he does not serve it again")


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
