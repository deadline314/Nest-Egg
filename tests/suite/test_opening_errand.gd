class_name OpeningErrandSuite
extends TestSuite
## 開場後第一圈（NE-637）：湯票的三種決定、換電池拿到滑步、滑一次收尾、街上還票；沒有湯票什麼都不會發生。

const SHOP := "res://data/levels/ch1_pawnshop.tres"
const STREET := "res://data/levels/ch1_street.tres"


func run() -> void:
	_test_data()
	await _test_no_ticket()
	await _test_walk_through()
	await _test_pawned()
	await _test_skipped_question()
	await _test_handed_back()
	await _test_street_and_call()
	await _test_blade()
	GameState.start_new_run(GameState.difficulties[1])


func _open(path: String, ticket := true, flags: Array[StringName] = []) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	Unlocks.begin_run(false)
	for flag in flags:
		GameState.set_flag(flag, true)
	if ticket:
		StoryItems.acquire(OpeningErrand.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _errand(level: Level) -> OpeningErrand:
	return level.get_node("OpeningErrand") as OpeningErrand


## 等演出結束（無頭測試裡過場直接結束）。
func _settle(until: Callable) -> void:
	for i in 240:
		if until.call():
			return
		await physics_frames(1)


func _test_data() -> void:
	for id in OpeningErrand.scene_ids() + PackedStringArray([OpeningErrand.HANDED_OVER, "ch1_o_ticket", "ch1_o_blade", "ch1_o_guard_note"]):
		check(Story.has_scene(id), "the opening scene exists: %s" % id)
	check(Unlocks.flag_of(&"dash") == OpeningErrand.DASH, "the battery opens the same move the table names")
	var pawned: Array = Story._scenes["ch1_o_pawn"]["steps"].filter(func(step: Dictionary) -> bool: return step.get("speaker") == "shop_ledger")
	check(pawned.size() == 1 and str(pawned[0]["text"]).contains(str(OpeningErrand.PAWN_CREDITS)), "the ledger says what he really paid")
	var options: Array = Story._scenes["ch1_o_counter"]["steps"][-1]["options"]
	check(options.all(func(option: Dictionary) -> bool: return OpeningErrand.ANSWERS.has(StringName(option["target"]))), "every answer is remembered")


func _test_no_ticket() -> void:
	var level := await _open(SHOP, false)
	await physics_frames(20)
	check(not Story.was_seen(OpeningErrand.COUNTER) and not OpeningErrand.decided(), "without the ticket nobody asks about it")
	await end_level(level)


func _test_walk_through() -> void:
	var level := await _open(SHOP)
	await _settle(func() -> bool: return GameState.has_flag(OpeningErrand.DASH))
	check(OpeningErrand.decided() and GameState.has_flag(OpeningErrand.DASH), "the question is answered and the battery is changed")
	check(StoryItems.holds(OpeningErrand.ITEM), "the ticket stays with her unless she pawns it")
	check(not GameState.has_flag(OpeningErrand.DONE), "he waits for her to try it")
	_check_soles(level.player)
	level.player._try_dash(1.0)
	await _settle(func() -> bool: return GameState.has_flag(OpeningErrand.DONE) or Story.was_seen(OpeningErrand.LIT))
	check(Story.was_seen(OpeningErrand.LIT), "one slide and they talk about the light")
	_errand(level)._on_scene_finished(OpeningErrand.LIT)
	for node in level.find_children("*", "Portal", true, false):
		if (node as Portal).data.target_level == STREET:
			check(QuestMapIndex.portal_is_open((node as Portal).data, GameState.world_flags), "and the front door opens")
	await end_level(level)


## 鞋底熄掉再亮回來，亮度和原本一樣。
func _check_soles(player: Player) -> void:
	var foot := player._visual.rig.contact_surface(&"foot_front") as CanvasItem
	var glows := foot.get_children(true).filter(func(node: Node) -> bool: return node is CanvasItem and (node as CanvasItem).material == CharacterRig._glow_shared)
	var before := foot.self_modulate
	check(glows.size() == 1 and glows[0].visible, "with a battery the soles are lit")
	player._visual.light_soles(false)
	check(not glows[0].visible and foot.self_modulate.r < before.r * 0.5, "without one they go dark")
	player._visual.light_soles(true)
	check(glows[0].visible and foot.self_modulate.is_equal_approx(before), "and they come back as bright as before")


func _test_pawned() -> void:
	var level := await _open(SHOP, false)   # 進門時還沒有票，這一圈不會自己往前走
	StoryItems.acquire(OpeningErrand.ITEM, false)
	var errand := _errand(level)
	var before := Progression.credits
	errand._on_scene_finished(&"ch1_o_pawn")
	check(GameState.has_flag(OpeningErrand.PAWNED) and not StoryItems.holds(OpeningErrand.ITEM), "a pawned ticket stays at the shop")
	check(Progression.credits == before + OpeningErrand.PAWN_CREDITS, "he pays what he said")
	errand._on_scene_finished(&"ch1_o_pawn")
	check(Progression.credits == before + OpeningErrand.PAWN_CREDITS, "he pays once")
	await end_level(level)


func _test_skipped_question() -> void:
	var level := await _open(SHOP, false)   # 進門時還沒有票，這一圈不會自己往前走
	StoryItems.acquire(OpeningErrand.ITEM, false)
	var errand := _errand(level)
	await physics_frames(2)
	Story._seen[OpeningErrand.COUNTER] = true
	errand._physics_process(0.0)
	check(GameState.has_flag(OpeningErrand.KEPT) and StoryItems.holds(OpeningErrand.ITEM), "leaving the question open keeps the ticket")
	await end_level(level)


## 上街看到路口被封、回店裡接到鷺的電話，才吃得到飯；路口聽完工作才打開。
func _test_street_and_call() -> void:
	var shut := await _open(STREET, true, [OpeningErrand.RETURNING, OpeningErrand.DASH, OpeningErrand.DONE])
	var gate := _roadblock(shut)
	check(gate != null and not gate.is_open, "the collectors keep the junction closed at first")
	_errand(shut)._on_scene_finished(OpeningErrand.BLOCKED)
	check(GameState.has_flag(OpeningErrand.CHECKED), "seeing the closed junction is remembered")
	await _check_steam(shut)
	check(not Story.scene_available(&"ch1_b_dinner"), "dinner waits for the call")
	await end_level(shut)
	var shop := await spawn_level((load(SHOP) as LevelData).duplicate() as LevelData)
	await _settle(func() -> bool: return GameState.has_flag(&"ch1_prologue_exit"))
	check(Story.was_seen(OpeningErrand.CALL) and GameState.has_flag(&"ch1_prologue_done"), "back at the shop the phone rings")
	check(Story.scene_available(&"ch1_b_dinner"), "and dinner can start")
	await end_level(shop)
	GameState.set_flag(&"ch1_heard_brief", true)
	var open := await spawn_level((load(STREET) as LevelData).duplicate() as LevelData)
	check(_roadblock(open).is_open, "after the job is explained the junction is open")
	check(not Story.scene_available(OpeningErrand.BLOCKED), "and nobody calls it closed any more")
	await end_level(open)


## 破管子的蒸汽：走進去會燙到，滑過去不會。
## 街上拿刀的收帳人倒下，刀就掉在地上。
func _test_blade() -> void:
	var level := await _open(STREET, false, [&"ch1_heard_brief", OpeningErrand.CHECKED])
	check(not Unlocks.has(&"melee"), "she has no blade when she reaches the street")
	var brutes := level.get_tree().get_nodes_in_group(&"enemies").filter(func(node: Node) -> bool: return (node as Enemy).data.id == &"collector_brute")
	check(not brutes.is_empty(), "a collector with a blade stands on the street")
	if not brutes.is_empty():
		(brutes[0] as Enemy).health.take_damage(DamageInfo.create(9999, Combat.Team.PLAYER, &"test"))
		await physics_frames(6)
		check(level.get_tree().get_first_node_in_group(Enemy.UNLOCK_DROP) != null, "his blade falls when he does")
	await end_level(level)


func _check_steam(level: Level) -> void:
	var player := level.player
	for node in level.find_children("*", "SteamValve", true, false):
		var pipe := node as SteamValve
		if pipe.data.leak_damage == 0:
			continue
		var cloud := pipe.screen_rect()
		var left := Vector2(cloud.position.x - 24.0, pipe.global_position.y)
		player.global_position = left
		player.velocity = Vector2.ZERO
		await physics_frames(4)
		var full := player.health.current
		player._try_dash(1.0)
		for i in 60:
			await physics_frames(1)
			if player.global_position.x > cloud.end.x + 12.0:
				break
		check(player.global_position.x > cloud.end.x and player.health.current == full, "a slide goes through the broken pipe unhurt")
		player.global_position = Vector2(cloud.get_center().x, pipe.global_position.y)
		await physics_frames(40)
		check(player.health.current < full, "standing in the steam hurts")
		return
	check(false, "the street has a pipe that keeps leaking")


func _roadblock(level: Level) -> Gate:
	for node in level.find_children("*", "Gate", true, false):
		if (node as Gate).data.open_flag == &"ch1_heard_brief":
			return node as Gate
	return null


func _test_handed_back() -> void:
	var level := await _open(STREET, true, [OpeningErrand.RETURNING])
	var her: NpcActor = runner.get_tree().get_nodes_in_group(NpcActor.GROUP).filter(func(npc: NpcActor) -> bool: return npc.data.id == &"ch1_street_flyer")[0]
	var pick := func() -> StringName:
		return her.data.talks[her.data.pick_talk(3, Story.was_seen, 0, GameState.has_flag, StoryItems.owns)].scene
	check(pick.call() == OpeningErrand.HANDED_OVER, "she is offered her ticket first")
	_errand(level)._on_scene_finished(OpeningErrand.HANDED_OVER)
	check(StoryItems.was_transferred(OpeningErrand.ITEM) and GameState.has_flag(OpeningErrand.RETURNED), "she has it back")
	check(pick.call() != OpeningErrand.HANDED_OVER, "and it is given back once")
	await end_level(level)
