class_name CollectorRoundSuite
extends TestSuite
## 跟著收帳人走一圈（NE-587）：雨大時跑不會被發現、雨小時要停；被發現只退回上一攤；讀檔接著走；舊存檔不必重做。

const MARKET := "res://data/levels/ch2_market.tres"
const LOADING := "res://data/levels/ch2_loading.tres"
const ROOF := 431.0


func run() -> void:
	_test_data()
	_test_sides_of_a_hand()
	await _test_listening()
	await _test_roof()
	await _test_taking_the_list()
	await _test_feet()
	await _test_keeping_pace()
	await _test_whole_round()
	await _test_resume_and_old_saves()
	await _test_hand_over()


## 靠鏡頭的手看到手背，紙前面是四根手指（約圖的一半）；遠側的手看到手心，紙前面只有拇指。
func _test_sides_of_a_hand() -> void:
	for hand: StringName in [&"front", &"back"]:
		var way := CollectorRound._way(&"pinch", hand)
		check(_covers(CollectorRound.ART % str(way["over"]), CollectorRound.ART % str(way.get("art", "pinch"))) == (hand == &"front"), "the collector's %s hand has the right fingers in front of the paper" % hand)
	for case: Array in [["old_k", "hand_front"], ["old_k_robe", "hand_front"], ["rin", "hand_back"],
			["old_k", "hand_back"], ["yong", "hand_back"], ["collector_gunner", "hand_back"], ["flyer_mother", "hand_back"]]:
		var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/characters/%s/character.json" % case[0]))
		for part: Dictionary in look["parts"]:
			if part["name"] == case[1]:
				var pinch: Dictionary = part["grip_shapes"]["pinch"]
				var path := func(key: String) -> String: return ("res://art/characters/%s/" % case[0] + str(look["textures"][pinch[key]]["file"])).simplify_path()
				check(_covers(path.call("over"), path.call("texture")) == (case[1] == "hand_front"), "%s has the right fingers in front of the paper" % case[0])


func _covers(over: String, whole: String) -> bool:
	var solid := func(path: String) -> int:
		var image := (load(path) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		var count := 0
		for y in image.get_height():
			for x in image.get_width():
				count += int(image.get_pixel(x, y).a > 0.5)
		return count
	return solid.call(over) > solid.call(whole) * 0.38   # 四根手指約佔整隻手的一半（手腕留在後面那一片），拇指約四分之一


func _test_data() -> void:
	for level: String in [MARKET, LOADING]:
		var path := (load(level) as LevelData).collector_round
		check(not CollectorRound.read(path).is_empty(), "%s: the round's data loads" % level)
		for id in CollectorRound.scene_ids(path):
			check(Story._scenes.has(id), "the scene %s exists" % id)
	var spec := CollectorRound.read((load(MARKET) as LevelData).collector_round)
	for leg: Dictionary in spec["stops"]:
		check(str(leg["npc"]).is_empty() or ResourceLoader.exists("res://data/npcs/%s.tres" % leg["npc"]), "stop %s has a person" % leg["flag"])


func _start(flags: Array = [], where := 480.0) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(CollectorRound.STARTED)
	for flag: StringName in flags:
		GameState.set_flag(flag)
	var data := (load(MARKET) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	var level := await spawn_level(data)
	level.player.global_position = Vector2(where, ROOF)
	await frames(6)
	return level


func _round(level: Level) -> CollectorRound:
	return level.get_node_or_null("CollectorRound") as CollectorRound


## 站到利息上方的雨棚，並把天氣直接切到要測的時候。
func _quiet(level: Level, round: CollectorRound) -> void:
	round.state = CollectorRound.State.WALK
	round.sky = CollectorRound.Downpour.QUIET
	round._sky_time = 0.0
	round._noise = 0.0
	round._loud_noise = false
	level.player.global_position = Vector2(round._at() + 40.0, ROOF)
	level.player.velocity = Vector2.ZERO


func _test_listening() -> void:
	var level := await _start()
	var round := _round(level)
	check(round != null and round.state != CollectorRound.State.OFF, "the collector sets out once his business with Rin is over")
	if round == null or round.state == CollectorRound.State.OFF:
		await end_level(level)
		return
	_quiet(level, round)
	await frames(50)
	var shown := level.get_viewport().get_canvas_transform().affine_inverse() * level.get_viewport_rect()
	check(shown.encloses(Rect2(level.player.global_position + Vector2(-12, -70), Vector2(24, 70))) and shown.encloses(Rect2(round._npc.global_position + Vector2(-12, -58), Vector2(24, 64))), "Rin and Interest are both in the picture from head to foot")
	check(level.get_viewport_rect().size.y / shown.size.y > 1.45, "and the picture is close enough to follow him")
	check(level.player.is_noncombat_room() and not level.hud.crosshair.visible and not level.hud.instruments.occupied_rects().has("weapon"), "no gun, no crosshair and no ammunition on this street")
	check(round._npc.has_meta(MapBubbles.LISTENED), "what he says is written as large as what is said to Rin")
	check(round.caught == 0, "standing still in the quiet is safe")
	PadInput.press(&"move_down")
	await frames(20)
	_quiet(level, round)
	var from := level.player.global_position.x
	PadInput.press(&"move_right")
	await frames(50)
	PadInput.release(&"move_right")
	PadInput.release(&"move_down")
	check(round.caught == 0 and level.player.global_position.x > from + 15.0, "so is creeping along crouched")
	await frames(20)
	_quiet(level, round)
	round._was_airborne = false
	PadInput.press(&"move_right")
	await frames(40)
	PadInput.release(&"move_right")
	check(round.caught == 1 and round.state == CollectorRound.State.CAUGHT, "running in the quiet is heard")
	check(not level.player.is_dead() and round.stop == 0 and level.get_tree().get_nodes_in_group(&"enemies").is_empty(), "being heard starts no fight")
	round.state = CollectorRound.State.WALK
	round.sky = CollectorRound.Downpour.LOUD
	round._sky_time = 0.0
	level.player.global_position = Vector2(round._at() + 40.0, ROOF)
	PadInput.press(&"move_right")
	await frames(40)
	PadInput.release(&"move_right")
	check(round.caught == 1, "running in the loud rain is not heard")
	await end_level(level)


## 雨棚上會響的東西與缺口（NE-663）：罐子雨再大也聽得到、蹲著過就沒事；鐵皮只有雨小時才聽得到，蹲著也一樣；缺口跳得過去。
func _test_roof() -> void:
	var level := await _start([&"ch2_round_window", &"ch2_round_banyan"], 1185.0)
	var round := _round(level)
	var spec: Dictionary = round._spec["clutter"]
	var can := Vector2(float(spec["cans"][2][0]), ROOF)
	var stand := func(at: Vector2, sky: CollectorRound.Downpour) -> void:
		_quiet(level, round)
		round._npc.global_position.x = can.x - 60.0
		round.sky = sky
		round._was_airborne = false
		level.player.global_position = at
	PadInput.press(&"move_down")
	await frames(20)
	stand.call(can - Vector2(14.0, 0.0), CollectorRound.Downpour.LOUD)
	PadInput.press(&"move_right")
	await frames(80)
	PadInput.release(&"move_right")
	PadInput.release(&"move_down")
	check(round.caught == 0 and level.player.global_position.x > can.x + 9.0, "creeping past an empty can leaves it standing")
	await frames(20)
	stand.call(can - Vector2(20.0, 0.0), CollectorRound.Downpour.LOUD)
	PadInput.press(&"move_right")
	await frames(40)
	PadInput.release(&"move_right")
	check(round.caught == 1, "kicking it over is heard even in the loud rain")
	var sheet := Vector2((float(spec["sheets"][0][0]) + float(spec["sheets"][0][1])) * 0.5, ROOF)
	stand.call(sheet, CollectorRound.Downpour.QUIET)
	await frames(30)
	check(round.caught == 1 and round._roof.underfoot != null, "standing still on the tin sheet is safe")
	PadInput.press(&"move_down")
	await frames(20)
	stand.call(sheet, CollectorRound.Downpour.QUIET)
	PadInput.press(&"move_right")
	await frames(24)
	PadInput.release(&"move_right")
	PadInput.release(&"move_down")
	check(round.caught == 2, "creeping on it in the quiet is heard")
	stand.call(Vector2(1262.0, ROOF), CollectorRound.Downpour.LOUD)
	round._npc.global_position.x = 1300.0
	await frames(10)
	PadInput.press(&"move_right")
	await frames(12)
	PadInput.press(&"jump")
	await frames(50)
	PadInput.release(&"jump")
	PadInput.release(&"move_right")
	await frames(20)
	check(level.player.global_position.x > 1344.0 and round._on_roof(), "the gap in the awning can be jumped (%s)" % level.player.global_position)
	await end_level(level)


## 拿名單：帳本在另一隻手或夾在腋下；從職員遞出來到夾進帳本，紙每一格都捏在手指上，不會跳位置。
func _test_taking_the_list() -> void:
	var level := await _start()
	var round := _round(level)
	round.state = CollectorRound.State.WALK
	round.sky = CollectorRound.Downpour.LOUD
	round._sky_time = 0.0
	round._npc.global_position.x = float(round._stops[0]["x"])
	level.player.global_position = Vector2(float(round._stops[0]["x"]) - 60.0, ROOF)
	round._tuck_book()
	var lean := 0.0
	var loose := 0.0
	var jump := 0.0
	var seen := 0
	var with_book := true
	var was := Vector2.INF
	var moved := 0
	var clerk := round._find("ch2_rent_window")
	var until := Engine.get_physics_frames() + 900
	while Engine.get_physics_frames() < until:
		await level.get_tree().create_timer(0.0).timeout   # 計時器在每個人的 _process 之後才響：量到的就是畫出來的
		if round.state != CollectorRound.State.BUSINESS or not round._items.has("list"):
			if seen > 0:
				break
			continue
		var list: Sprite2D = round._items["list"]
		if not list.visible:
			continue
		seen += 1
		var held: Dictionary = round._held["list"]
		var way := CollectorRound._way(&"pinch", held["hand"])
		var pressed: Vector2 = (way["tip"] - way["pin"]) * round._hand_size(held["who"]) / CollectorRound.PAPER_SIZE  # 拇指壓著的那一點
		loose = maxf(loose, list.to_global(pressed).distance_to(round._grip(held["who"], held["hand"])))
		var middle := list.to_global(CollectorRound.PAPER_MIDDLE - CollectorRound.PAPER_PIN)
		if was != middle:   # 機器忙的時候畫面更新一次會跨好幾格，除以跨過的格數
			if was.is_finite():
				jump = maxf(jump, was.distance_to(middle) / maxi(1, Engine.get_physics_frames() - moved))
			was = middle
			moved = Engine.get_physics_frames()
		with_book = with_book and (round._items.has("ledger") or round._npc.contact_part(&"hand_back").get_meta(&"fingers", &"") == &"ledger_hand")
		if round._time > 4.8 and round._time < 5.9:
			lean = maxf(lean, absf(round._npc._actor.rig.bone(&"chest").rotation))
	check(seen > 200 and loose < 0.6, "the paper is between somebody's fingers in every frame (%d frames, %.2f px off)" % [seen, loose])
	check(jump < 2.5, "it never jumps (%.2f px in one frame)" % jump)
	check(with_book, "the ledger is in his other hand or under his arm all the time")
	check(lean < 0.16, "he reads it standing up straight (%.2f)" % lean)
	check(clerk != null and clerk.is_visible_in_tree() and clerk.data.window.has_area(), "somebody sits behind the window")
	await end_level(level)


## 他出發、雨小時停下來抬頭、再出發：身體往前移，腳就要跟著換。
func _test_feet() -> void:
	var level := await _start()
	var round := _round(level)
	var watch := StepsWatch.new()
	level.add_child(watch)
	level.player.global_position = Vector2(round._at() - 40.0, ROOF)
	round.state = CollectorRound.State.WALK
	round.sky = CollectorRound.Downpour.LOUD
	round._sky_time = 0.0
	await runner.get_tree().create_timer(1.6).timeout
	var first := round._at()
	round.sky = CollectorRound.Downpour.FADE
	round._sky_time = 0.0
	for i in 600:
		if round.sky == CollectorRound.Downpour.LOUD:
			break
		await frames(1)
	await runner.get_tree().create_timer(1.6).timeout
	check(round.caught == 0 and round._at() > first + 30.0, "he sets off again after listening (%.0f -> %.0f)" % [first, round._at()])
	check(watch.slides.is_empty(), "his feet take turns both times: %s" % "；".join(watch.slides))
	await end_level(level)


## 按住方向鍵就用他的步子走在後面（NE-597）：身體每一格走得一樣遠，不是跑兩步停一下。
func _test_keeping_pace() -> void:
	var level := await _start()
	var round := _round(level)
	_quiet(level, round)
	round.sky = CollectorRound.Downpour.LOUD
	level.player.global_position.x = round._at() - 20.0
	PadInput.press(&"move_right")
	await frames(40)
	var hip := level.player._visual.rig.bone(&"hip")
	await runner.get_tree().physics_frame
	var last := hip.global_position.x
	var pace := float(round._spec["speed"]) / Engine.physics_ticks_per_second
	var worst := 0.0
	for i in 60:
		await runner.get_tree().physics_frame
		worst = maxf(worst, absf(hip.global_position.x - last - pace) / pace)
		last = hip.global_position.x
	check(worst <= 0.1, "holding the key follows him at his own even pace (each frame within %.0f%%)" % (worst * 100.0))
	level.player.global_position.x = round._at() - CollectorRound.PACE.y - 60.0
	await frames(16)
	check(level.player.velocity.x > pace * Engine.physics_ticks_per_second * 1.8, "when he is far ahead she runs to catch up (%.0f)" % level.player.velocity.x)
	PadInput.release(&"move_right")
	_quiet(level, round)
	level.player.global_position.x = round._at() - 20.0
	PadInput.press(&"move_right")
	await frames(40)
	PadInput.release(&"move_right")
	check(round.caught == 1, "walking upright in the quiet is heard as well")
	await end_level(level)


## 每一站直接把他放到定點：做完該做的事、寫旗標，最後把雨與鏡頭還回去。
func _test_whole_round() -> void:
	var level := await _start()
	var round := _round(level)
	var rain := round._rain_was.x
	for i in round._stops.size():
		round.state = CollectorRound.State.WALK
		round.sky = CollectorRound.Downpour.LOUD
		round._sky_time = 0.0
		round._npc.halt()
		round._npc.global_position.x = float(round._stops[i]["x"])
		level.player.global_position = Vector2(float(round._stops[i]["x"]) - 60.0, ROOF)
		for step in 30:
			if round.stop > i:
				break
			await frames(40)
		check(GameState.has_flag(StringName(str(round._stops[i]["flag"]))), "stop %d is finished and kept" % i)
	check(round.state == CollectorRound.State.OFF and is_equal_approx(round._rain.rain, rain), "afterwards the rain is as before")
	check(not round._npc.occupied, "and he can be spoken to again")
	check(level.player.is_noncombat_room(), "the gun does not jump into her hand when the round ends")
	await end_level(level)


func _test_resume_and_old_saves() -> void:
	var level := await _start([&"ch2_round_window", &"ch2_round_banyan"], 1185.0)
	var round := _round(level)
	check(round.stop == 2 and absf(round._at() - 1185.0) < 60.0, "coming back starts from the last stall he finished")
	await end_level(level)
	level = await _start([&"ch2_evidence_collection"])
	round = _round(level)
	check(round.state == CollectorRound.State.OFF and GameState.has_flag(&"ch2_round_done"), "a save that already has the book does not walk the round")
	await end_level(level)
	level = await _start()
	round = _round(level)
	var hung := func(on: CollectorRound) -> int: return on.find_children("*", "Sprite2D", false, false).size()
	check(hung.call(round) == 0, "no receipt hangs before anyone has dealt with Interest")
	GameState.set_flag(&"ch2_evidence_receipt")
	check(hung.call(round) == 1, "his stub is on the desk as soon as Rin has her copy")
	await end_level(level)
	level = await _start([&"ch2_evidence_receipt"])
	round = _round(level)
	check(hung.call(round) == 1, "and it is still there after coming back")
	await end_level(level)
	level = await _start([&"ch2_round_done", CollectorRound.AFTER], 700.0)
	round = _round(level)
	check(round.find_children("*", "Sprite2D", false, false).size() == 4, "after the audit the stamped receipts hang outside")
	level.player.global_position = Vector2(round._at() - 60.0, 575.0)
	await frames(30)
	check(round._npc.is_strolling(), "and Interest walks off when Rin comes near")
	await end_level(level)


func _test_hand_over() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch2_evidence_collection")
	var skip := Story.auto_skip
	Story.auto_skip = true
	var data := (load(LOADING) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	var level := await spawn_level(data)
	for step in 20:
		if GameState.has_flag(&"ch2_market_reconciled"):
			break
		await frames(20)
	check(GameState.has_flag(&"ch2_market_reconciled"), "with the book in hand the way north opens, also for older saves")
	Story.auto_skip = skip
	await end_level(level)
