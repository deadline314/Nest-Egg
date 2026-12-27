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
	counter._hand.pose = CounterHand.Pose.WRITE
	counter._hand.stay_out()
	counter._hand._down = 0.0
	var away := 0.0
	for i in 160:
		counter._scribe(i / 159.0, 14)
		await frames(1)
		counter._hand._process(1.0 / 60.0)
		var pen: Vector2 = counter._pen_at()
		var hand: Vector2 = counter._hand.position
		var gap := hand.distance_to(pen)
		if i > 40:   # 手伸進來以後
			away = maxf(away, gap)
	check(away < 30.0, "the pen stays on the line while she writes (%.1f px)" % away)
	counter.queue_free()
	await end_level(level)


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
