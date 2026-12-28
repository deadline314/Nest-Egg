class_name SlipLoopSuite
extends TestSuite
## 寫著「清」的單子（NE-614）：在櫃台上壓平才讀得到字；還、當、留各自改變一件事。

const SHOP := "res://data/levels/ch2_pawnshop.tres"
const MARKET := "res://data/levels/ch2_market.tres"
const ROOF := "res://data/levels/ch2_rooftop.tres"
const DOOR := "res://data/levels/ch2_ledger_front.tres"


func run() -> void:
	_test_data()
	await _test_paper()
	await _test_counter()
	await _test_hands()
	await _test_return()
	await _test_lend()
	await _test_doorman()
	await _test_vig()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SlipLoop.PATH))


func _open(path: String, choice := "") -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch2_brief_done", true)
	StoryItems.acquire(SlipLoop.ITEM, false)
	if choice != "":
		GameState.set_flag(SlipLoop.CHOICE, choice)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _loop(level: Level) -> SlipLoop:
	return level.get_node_or_null("SlipLoop") as SlipLoop


func _test_data() -> void:
	var spec := _spec()
	check(SlipLoop.check(spec) == "", "the slip's data is complete")
	for text: Dictionary in (spec["prompts"] as Dictionary).values():
		check(text.has("zh") and text.has("en") and text.has("ja"), "every slip text has three languages")
	var broken := spec.duplicate(true)
	broken["weights"].pop_back()
	check(SlipLoop.check(broken).begins_with("weights"), "too few things to weigh it down is named")
	for id in SlipLoop.scene_ids() + PackedStringArray(SlipLoop.TOLD.keys() + SlipLoop.RECEIVERS.keys() + SlipLoop.SHOWN_TO.keys() + [SlipLoop.DOORMAN]):
		check(Story.has_scene(id), "the slip scene exists: %s" % id)
	# 帶著單子去問利息：付錢那一段照舊從他原本的分流進去，看過單子以後也回到分流。
	var vig := load("res://data/npcs/ch2_vig.tres") as NpcData
	var kept := func(scene: StringName) -> bool: return scene == &"ch2_t_slip_keep"
	var talk := func(flags: Array) -> StringName:
		return vig.talks[vig.pick_talk(0, kept, 0, func(flag: StringName) -> bool: return flag in flags)].scene
	check(talk.call([]) == &"ch2_dispatch_vig", "paying Interest still starts from his own conversation while the slip is in her pocket")
	check(talk.call([&"ch2_market_contact_done"]) == &"ch2_t_slip_vig", "once that is settled she shows him the slip")
	check(talk.call([&"ch2_market_contact_done", &"ch2_slip_vig_seen"]) == &"ch2_dispatch_vig", "and only once")


## 沒壓住的角會捲回來；四個角都壓住才是平的，壓在字上面就讀不到。
func _test_paper() -> void:
	var slip := CurlingSlip.new()
	runner.add_child(slip)
	var held: Array[Vector2] = []
	for corner in CurlingSlip.CORNERS:
		held.append(corner)
	for i in 4:
		check(slip.goal_of(i, []) > slip.goal_of(i, held), "corner %d stays down only while something is on it" % i)
	check(slip.goal_of(3, [held[2]]) >= slip.goal_of(3, []) - 0.01, "a weight on one corner does not hold the other one")
	slip.queue_free()
	await physics_frames(1)


func _test_counter() -> void:
	var level := await _open(SHOP)
	var loop := _loop(level)
	check(loop != null and loop._spot != null, "a slip nobody has read yet can still be looked at on the counter")
	level.player.global_position.x = (float(_spec()["stand"][0]) + float(_spec()["stand"][1])) * 0.5
	await physics_frames(20)
	check(loop._can_look(), "standing at the counter is enough")
	loop._on_decided(&"keep")
	check(SlipLoop.carried() and not loop._can_look(), "a kept slip goes with her and is not offered again")
	await end_level(level)


## 手和東西：夾著的時候手指一直在東西上；印章平躺、茶杯留下水漬；手放太快，輕的東西被推開但還壓得住；寫字時筆尖不離開那一行。
func _test_hands() -> void:
	var level := await _open(SHOP)
	var counter := SlipCounter.new()
	counter.configure(_spec(), level.player)
	runner.add_child(counter)
	while not counter.pressing:
		await frames(1)
	for still: Node in [counter, counter._hand] + counter.weights:
		still.set_process(false)   # 每一步都固定走 1/60 秒，不看這台電腦多快
	var by_id: Dictionary[String, CounterWeight] = {}
	for i in counter.weights.size():
		by_id[_spec()["weights"][i]["id"]] = counter.weights[i]
	var loose := 0.0
	for move: Array in [["stamp", 1, false], ["teacup", 2, false], ["bell", 3, true]]:
		var thing := by_id[move[0]]
		counter.reach = thing.position
		counter._pick_up(counter.nearest())
		check(counter.holding == thing, "the hand takes the %s" % move[0])
		for i in 90:
			if i == 60:
				counter._pace = 999.0 if move[2] else 0.0
				counter.put_down()
			elif counter._step == SlipCounter.Step.CARRY:
				thing.position = thing.position.lerp(counter.corner_at(move[1]), 0.15)
			counter._go_on(1.0 / 60.0)
			counter.slip.weigh(_feet(counter))
			counter.slip.step(1.0 / 60.0)
			thing._process(1.0 / 60.0)
			counter._hand._process(1.0 / 60.0)
			if i > 24 and i < 62:
				loose = maxf(loose, counter._hand.goal.distance_to(thing.hold_at()))
		check(counter._step == SlipCounter.Step.FREE and counter.slip.goal_of(move[1], _feet(counter)) == 0.0, "the %s holds its corner down" % move[0])
	check(loose < 3.0, "the fingers stay on what they carry (%.1f px)" % loose)
	check(absf(by_id["stamp"]._lay) > 1.0, "the stamp lies on its side, not on its ink")
	check(counter._sheet.rings.size() == 1, "the cup leaves one ring of tea")
	for corner in CurlingSlip.CORNERS:
		var at := counter.slip.position + counter.slip.on_table(corner)
		check(at.y > 116.0 and at.y < 294.0, "the slip lies inside the stitches of the mat (%.0f)" % at.y)
		check(counter.slip.to_local_flat(at).distance_to(corner) < 0.1, "a place on the counter maps back to the same place on the paper")
	counter._book.lines = PackedStringArray(["舊單子一張　榕伯的　凜拿去還"])
	counter._hand.set_process(false)
	_check_hand(counter._hand)
	counter._book.inked.connect(counter._follow_pen)
	counter._book.pen = PenInk.new()
	var away := 0.0
	for i in 60:
		counter._book.written = i / 59.0
		await frames(1)
		away = maxf(away, counter._hand.goal.distance_to(counter._pen_at()))
	check(away < 0.5, "the nib is where the ink ends (%.1f px)" % away)
	counter._book.pen.free()
	counter.queue_free()
	await end_level(level)


## 手指真的在彎：捏的時候慢慢合到一起；寫字的時候手指伸縮，手腕動得比筆尖少。
func _check_hand(hand: CounterHand) -> void:
	hand._down = 0.0
	hand.follows = null
	hand.pose = CounterHand.Pose.PINCH
	hand.spread = 1.0
	for i in 60:
		hand._process(1.0 / 60.0)
	var gap := func() -> float: return hand._shape().index.distance_to(hand._shape().thumb) * CounterHand.SCALE_DOWN
	var wide: float = gap.call()
	hand.spread = 0.0
	var frames_to_close := 0
	while gap.call() > 4.0 and frames_to_close < 60:
		hand._process(1.0 / 60.0)
		frames_to_close += 1
	check(wide > 18.0 and gap.call() < 4.0 and frames_to_close >= 5, "the thumb and the finger close on the paper over several frames (%.0f px open, %d frames)" % [wide, frames_to_close])
	hand.goal = Vector2(320, 180)
	for wanted: CounterHand.Pose in [CounterHand.Pose.PRESS, CounterHand.Pose.PINCH]:
		var before := hand.pose
		var ticks := 0
		hand.pose = wanted
		while hand.pose == before and ticks < 60:
			hand._process(1.0 / 60.0)
			ticks += 1
		check(hand.pose == wanted and hand.position.y - CounterHand.TOUCH[wanted].y * CounterHand.SCALE_DOWN > CounterScreen.VIEW.y, "she turns her hand over below the screen (%.0f)" % hand.position.y)
		while not hand.settled() and ticks < 120:
			hand._process(1.0 / 60.0)
			ticks += 1
		check(ticks < 30 and hand.position.distance_to(hand.goal) < 1.0, "and it is back where she points in %d frames" % ticks)
	hand.pose = CounterHand.Pose.WRITE
	hand.height = 0.06
	var bends: Array[float] = []
	var wrists := PackedVector2Array()
	for i in 180:
		hand.reach_to(Vector2(300, 200) + Vector2(cos(i * 0.35) * 4.0, sin(i * 0.35) * 5.0))
		hand._process(1.0 / 60.0)
		if i > 90:
			bends.append(hand._hands[1]._parts[&"index_mid"].rotation - hand._hands[1]._parts[&"index"].rotation)
			wrists.append(hand.transform * (hand._hands[1].transform * HandRig.WRIST))
	var drift := 0.0
	for wrist in wrists:
		drift = maxf(drift, wrist.distance_to(wrists[0]))
	check(bends.max() - bends.min() > 0.25, "the index finger bends while she writes (%.2f rad)" % (bends.max() - bends.min()))
	check(drift < 5.0, "the wrist moves less than the nib (%.1f px of 10)" % drift)
	_check_pen_pick_up(hand)
	_check_strokes()
	var reached := HandRig.bend(Vector2.ZERO, Vector2(80, 60), 70.0, 60.0, 1.0)
	check(absf(reached.length() - 70.0) < 0.1 and absf(reached.distance_to(Vector2(80, 60)) - 60.0) < 0.1, "both bones keep their length when the finger reaches")


## 從桌上拿起筆，到筆尖碰到紙：手不會跳，兩根手指一直貼著筆桿。
func _check_pen_pick_up(hand: CounterHand) -> void:
	var desk := Node2D.new()
	runner.add_child(desk)
	hand.lay_pen(desk, Vector2(300, 240), 0.35)
	hand.pose = CounterHand.Pose.PINCH
	hand.spread = 0.08
	hand.goal = hand.pen_grip()
	for i in 60:
		hand._process(1.0 / 60.0)
	hand._let_lie(false)
	var palm := func() -> Vector2: return hand.transform * (hand._hands[1].transform * HandRig.KNUCKLE)
	var last: Vector2 = palm.call()
	hand._change_grip(CounterHand.Pose.WRITE, desk.position + hand.pen_at.origin)
	var jump := 0.0
	var loose := 0.0
	for i in 40:
		hand.pen_up = minf(1.0, i / 22.0)
		hand.height = 0.06 + 0.39 * hand.pen_up
		hand.goal += Vector2(0.4, -2.0)
		hand._process(1.0 / 60.0)
		jump = maxf(jump, last.distance_to(palm.call()))
		last = palm.call()
		var parts := hand._hands[1]._parts
		for pad: Vector2 in [parts[&"index_tip"].transform * HandRig.INDEX_PAD, parts[&"thumb_tip"].transform * HandRig.THUMB_PAD]:
			loose = maxf(loose, absf((hand._held().affine_inverse() * pad).y) * CounterHand.SCALE_DOWN)
	check(jump < 7.0, "the hand does not jump when it picks the pen up (%.1f px in one frame)" % jump)
	check(loose < 4.5, "the finger and the thumb stay on the pen while she picks it up (%.1f px)" % loose)
	hand.pen_on = null
	hand._lying.clear()
	desk.free()


## 「十」寫成兩劃：橫的從左到右、提筆、直的從上到下，每一點墨都會寫到。
func _check_strokes() -> void:
	var wide := PenInk.BOX.x
	var bytes := PackedByteArray()
	bytes.resize(wide * PenInk.BOX.y * 4)
	var dots := 0
	for y in PenInk.BOX.y:
		for x in wide:
			if (absi(y - 22) <= 1 and x > 8 and x < 38) or (absi(x - 23) <= 1 and y > 6 and y < 42):
				bytes[(y * wide + x) * 4 + 3] = 255
				dots += 1
	var ink := PenInk.new()
	ink._walk("十", bytes, 0, wide)
	var strokes: Array[PackedVector2Array] = [PackedVector2Array()]
	for point in ink._paths["十"]:
		if point.z > 0.0:
			if not strokes[-1].is_empty():
				strokes.append(PackedVector2Array())
		else:
			strokes[-1].append(Vector2(point.x, point.y))
	var painted := 0
	for cells: Array in ink._cells["十"]:
		painted += cells.size()
	check(strokes.size() == 2 and strokes.all(func(stroke: PackedVector2Array) -> bool: return stroke[-1].x + stroke[-1].y > stroke[0].x + stroke[0].y + 20.0),
			"a cross is written in two strokes, each to its end (%s)" % [strokes.map(func(stroke: PackedVector2Array) -> int: return stroke.size())])
	check(painted == dots, "every bit of ink is written (%d of %d)" % [painted, dots])
	ink.free()


func _feet(counter: SlipCounter) -> Array[Vector2]:
	var feet: Array[Vector2] = [CurlingSlip.CORNERS[0]]
	for weight in counter.weights:
		if weight != counter.holding:
			feet.append(counter.slip.to_local_flat(weight.position))
	return feet


func _npc(id: StringName) -> NpcActor:
	for npc: NpcActor in runner.get_tree().get_nodes_in_group(NpcActor.GROUP):
		if npc.data.id == id:
			return npc
	return null


func _test_return() -> void:
	var level := await _open(MARKET, "return")
	var loop := _loop(level)
	var him := _npc(&"ch2_banyan")
	level.player.global_position = him.global_position + Vector2(-54.0, 0.0)
	level.player.facing = -1
	await physics_frames(30)
	loop._on_scene_started(SlipLoop.HANDED_BACK, &"dialogue")
	await physics_frames(4)
	check(is_instance_valid(loop._hands) and loop._hands._body.visible, "Rin holds the slip out while they talk")
	check(level.player.facing == 1, "and she faces him")
	loop._on_scene_finished(SlipLoop.HANDED_BACK)
	var loose := 0.0
	for i in 90:
		await physics_frames(1)
		var paper := loop._hands._body.global_position
		loose = maxf(loose, minf(paper.distance_to(loop._hands._rig().hand_contact_global(&"front")), paper.distance_to(him.palm(&"front"))))
	check(loose < 9.0, "the paper is always in one of the two hands (%.1f)" % loose)
	level.player.set_noncombat_room(false)
	check(level.player.is_noncombat_room(), "letting go of something does not draw the gun where she keeps it away")
	check(StoryItems.was_transferred(SlipLoop.ITEM) and GameState.has_flag(SlipLoop.RETURNED), "Banyan has his slip back")
	check(absf(loop._hands._body.global_position.x - him.global_position.x) < 14.0, "it ends up in his hand")
	check(not level.player.is_watching(), "then Rin has her hands back")
	await end_level(level)


func _test_lend() -> void:
	var level := await _open(ROOF, "sell")
	var loop := _loop(level)
	var before := Progression.credits
	loop._on_scene_finished(SlipLoop.LENT_OUT)
	check(GameState.has_flag(SlipLoop.LENT) and Progression.credits == before + int(_spec()["sell_credits"]), "Egret pays for the loan")
	loop._on_scene_finished(SlipLoop.LENT_OUT)
	check(Progression.credits == before + int(_spec()["sell_credits"]), "she pays only once")
	await end_level(level)


func _test_doorman() -> void:
	var level := await _open(DOOR, "keep")
	var loop := _loop(level)
	var man := level.place_enemy(load("res://data/enemies/ch2_escort.tres") as EnemyData, Vector2(36.5, 20))
	level.player.global_position.x = float(_spec()["door"]["at"])
	await physics_frames(20)
	check(loop._can_show(), "the slip can be shown to the men at the door")
	level.player.aim_dir = Vector2.RIGHT
	loop._show_at_door()
	await physics_frames(3)
	check(level.player.facing == -1 and absf(level.player.aim_dir.y) < 0.5, "she turns straight to him, not over her own head")
	check(not loop._can_show(), "it is shown once")
	await physics_frames(200)
	check(not level.player.is_noncombat_room() and not is_instance_valid(loop._hands), "she puts it away again")
	check(man.waves_through and StoryItems.holds(SlipLoop.ITEM), "they let her pass and she keeps the slip")
	level.player.global_position.x = man.global_position.x - 40.0
	await physics_frames(60)
	check(not man.is_engaged(), "the man beside the door leaves her alone")
	man.health.take_damage(DamageInfo.create(1, Combat.Team.PLAYER, &"test"))
	await physics_frames(60)
	check(man.is_engaged(), "hitting him ends the arrangement")
	await end_level(level)


## 拿給利息看：說話時單子舉在手上，說完收回去，東西還是她的。
func _test_vig() -> void:
	var level := await _open(MARKET, "keep")
	var loop := _loop(level)
	level.player.global_position.x = _npc(&"ch2_vig").global_position.x - 30.0
	loop._on_scene_started(&"ch2_t_slip_vig", &"animated")
	await physics_frames(40)
	check(is_instance_valid(loop._hands) and loop._hands.out_amount > 0.95 and loop._hands._body.visible, "the slip is in her hand while Interest looks at it")
	loop._on_scene_finished(&"ch2_t_slip_vig")
	await physics_frames(40)
	check(not is_instance_valid(loop._hands) and StoryItems.holds(SlipLoop.ITEM), "and she puts it away again")
	await end_level(level)
