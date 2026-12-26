class_name OpeningErrandSuite
extends TestSuite
## 開場後第一圈（NE-637）：湯票的三種決定、換電池拿到滑步、滑一次收尾、街上還票；沒有湯票什麼都不會發生。

const SHOP := "res://data/levels/ch1_pawnshop.tres"
const STREET := "res://data/levels/ch1_street.tres"
const ALLEY := "res://data/levels/ch1_booth_alley.tres"


func run() -> void:
	_test_data()
	await _test_no_ticket()
	await _test_walk_through()
	await _test_pawned()
	await _test_skipped_question()
	await _test_handed_back()
	await _test_street_and_call()
	await _test_blade()
	await _test_beaten_stay_down()
	await _test_first_booth()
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
	await _check_waiting(level)
	level.player._try_dash(1.0)
	await _settle(func() -> bool: return GameState.has_flag(OpeningErrand.DONE) or Story.was_seen(OpeningErrand.LIT))
	check(Story.was_seen(OpeningErrand.LIT), "one slide and they talk about the light")
	_errand(level)._on_scene_finished(OpeningErrand.LIT)
	for node in level.find_children("*", "Portal", true, false):
		if (node as Portal).data.target_level == STREET:
			check(QuestMapIndex.portal_is_open((node as Portal).data, GameState.world_flags), "and the front door opens")
			check((node as Portal).data.farewell_scene == &"ch1_b_street_in" and Story.has_scene(&"ch1_b_street_in"), "he asks about the umbrella at the door")
	await end_level(level)


## 換完電池兩個人都在剛才坐著的櫃台邊；還沒滑過時提示會再出現，推門由老K開口。
func _check_waiting(level: Level) -> void:
	var errand := _errand(level)
	check(absf(level.player.global_position.x - OpeningErrand.STOOL) < 4.0, "she gets up where she sat (%.0f)" % level.player.global_position.x)
	check(errand._old_k != null and absf(errand._old_k.global_position.x - OpeningErrand.BENCH) < 4.0, "and he is still at the counter")
	var step := QuestCatalog.current_step(_quest("ch1_opening_box"), GameState.world_flags)
	check(step.get("complete_flag", "") == String(OpeningErrand.DONE), "the task asks for one slide (%s)" % step.get("title", ""))
	level.hud.clear_context_hint(level.hud._hint_token)
	errand._hint_left = 0.0
	errand._wait_for_slide(0.0)
	check(str(level.hud._hint_template).contains("{dash}"), "the hint comes back until she slides (%s)" % level.hud._hint_template)
	var doors := level._portals.values().filter(func(portal: Portal) -> bool: return portal.data.requires_flag == OpeningErrand.SHOP_OPEN)
	check(doors.size() == 2 and doors.all(func(portal: Portal) -> bool: return portal.refusal_scene == OpeningErrand.TRY_FIRST), "both locked doors let him answer")


func _quest(id: String) -> Dictionary:
	var catalog := QuestCatalog.new()
	catalog.load_story_sources()
	return catalog.find(id)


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
		var blade := level.get_tree().get_first_node_in_group(Enemy.UNLOCK_DROP) as WeaponPickup
		check(blade != null, "his blade falls when he does")
		if blade != null:
			var told: Array = []
			var hear := func(slot: int, hint: String) -> void: told.append([slot, hint])
			EventBus.weapon_acquired.connect(hear)
			var gun := level.player.loadout.active_weapon()
			blade._apply(level.player)
			EventBus.weapon_acquired.disconnect(hear)
			check(level.player.loadout.active_weapon() == gun, "picking up a blade keeps the gun in her hand")
			check(told.size() == 1 and str(told[0][1]).contains("{weapon_next}") and told[0][0] == level.player.loadout.find_slot(&"melee_blade"), "and says how to change to it (%s)" % [told])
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


## 同一晚打倒過的人不會又站起來：真的從街道走進巷子再走回來。
func _test_beaten_stay_down() -> void:
	var level := await _open(STREET, false, [OpeningErrand.DASH, OpeningErrand.DONE])
	var standing := level.get_tree().get_nodes_in_group(&"enemies").size()
	var fallen: Array = level.get_tree().get_nodes_in_group(&"enemies").slice(0, 2)
	for enemy: Enemy in fallen:
		enemy.health.take_damage(DamageInfo.create(9999, Combat.Team.PLAYER, &"test"))
	await physics_frames(6)
	level._save_area_state(0.0)
	await end_level(level)
	# 中間回店裡、上屋頂聽完工作，還存檔讀檔過一次。
	for flag: StringName in [&"ch1_prologue_exit", &"ch1_dinner_done", &"ch1_heard_brief"]:
		GameState.set_flag(flag, true)
	for path: String in [SHOP, "res://data/levels/ch1_rooftop.tres"]:
		await end_level(await spawn_level((load(path) as LevelData).duplicate() as LevelData))
	GameState.area_states = JSON.parse_string(JSON.stringify(GameState.area_states))
	var again := await spawn_level((load(STREET) as LevelData).duplicate() as LevelData)
	var now := again.get_tree().get_nodes_in_group(&"enemies").size()
	check(now == standing - fallen.size(), "the beaten ones stay down on the way back (%d -> %d)" % [standing, now])
	await end_level(again)


## 街上沒有電話亭：第一次死掉登記旁邊巷子那一座；開場的屋頂還走不到那裡，留在原地重來。
func _test_first_booth() -> void:
	var level := await _open(STREET, false, [OpeningErrand.DASH, OpeningErrand.DONE])
	Story.outcomes.refresh_derived()
	level.data = load(STREET)   # 複製出來的資料沒有路徑，查不到從這裡走得到哪裡
	check(level._register_nearest_checkpoint(), "the first death on the street finds a phone booth")
	check(GameState.checkpoint_level_path == ALLEY and GameState.checkpoint_position.x > 0.0, "it is the one in the alley (%s %s)" % [GameState.checkpoint_level_path, GameState.checkpoint_position])
	await end_level(level)
	var roof := await _open("res://data/levels/ch1_opening_roof.tres", false)
	roof.data = load("res://data/levels/ch1_opening_roof.tres")
	check(not roof._register_nearest_checkpoint() and not GameState.has_checkpoint, "a fall on the first roof does not skip the shop")
	await end_level(roof)
