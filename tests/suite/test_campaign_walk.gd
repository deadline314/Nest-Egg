class_name CampaignWalkSuite
extends TestSuite
## 整場走查 (tests/helpers/campaign_walk.gd)：從新遊戲走到第六章結尾，順序打亂、略過過場、按 Esc 都不能卡住，
## 照畫面上的目標走也走得到。另外一條一條守住 2026-12 流程檢查修好的問題 (CONTINUITY_REVIEW_2026-12.md)。

# changed-test-inputs: data/levels/*.tres data/levels/*.json data/npcs/*.tres data/story/*.json data/story_items/*.tres

const NextResult := preload("res://tests/helpers/next_result_checks.gd")
const GOAL := &"ch6_counter_care_done"
## 走法固定種子，失敗時用 tools/campaign_walk.tscn --first=<種子> --seeds=1 --journal 重走。
const WANDERS: Array[Dictionary] = [
	{"name": "watching everything", "seed": 101, "viewing": CampaignWalk.Viewing.WATCH},
	{"name": "the skip-cutscenes setting", "seed": 301, "viewing": CampaignWalk.Viewing.SETTING},
	{"name": "pressing Esc on half the scenes", "seed": 1301, "viewing": CampaignWalk.Viewing.ESC},
]
const WANDER_STEPS := 150


func run() -> void:
	_test_paused_questions()
	await _test_esc_keeps_the_chain()
	_test_dispatch_order()
	_test_papers_can_be_read_again()
	_test_chapter_exit_goal()
	_test_written_flags_are_declared()
	await _test_chapter_cards_stay_in_the_world()
	await _test_the_last_chapter_ends_in_credits()
	_test_weapons_reach_a_workbench()
	_test_shop_doors_agree()
	for entry in WANDERS:
		await _test_wander(entry)
	await _test_quest_guidance()
	GameState.start_new_run(GameState.difficulties[1])
	Story.reset_progress()


## 亂走一段再把剩下的做完：走得到結尾、沒有丟掉的結果、沒有按了沒反應的人與物。
func _test_wander(entry: Dictionary) -> void:
	var walk := CampaignWalk.new()
	walk.viewing = entry["viewing"]
	walk.begin(entry["seed"])
	walk.wander(WANDER_STEPS, GOAL)
	await frames(1)
	var arrived := walk.finish(GOAL)
	check(arrived, "the whole campaign can be finished in any order, %s (seed %d): open %s, last %s" % [
			entry["name"], entry["seed"], walk.open_main_steps(), walk.journal.slice(-8)])
	check(walk.problems.is_empty(), "no scene loses its results, %s: %s" % [entry["name"], walk.problems])
	var strange := GameState.world_flags.keys().filter(func(flag: String) -> bool: return not GameState.flag_defaults.has(flag))
	check(strange.is_empty(), "every flag written on the way is declared, so results can still be saved, %s: %s" % [entry["name"], strange])
	check(walk.silent.is_empty(), "everyone who shows a prompt answers, %s: %s" % [entry["name"], walk.silent.keys()])
	await frames(1)


## 只看畫面右上角的目標走：每一刻都有目標，走到標記就做得成。
func _test_quest_guidance() -> void:
	for walk_seed: int in [5002, 5102]:
		var walk := CampaignWalk.new()
		walk.begin(walk_seed)
		var arrived := walk.follow_quests(GOAL)
		check(arrived and walk.guidance.is_empty(), "following the shown goal alone finishes the campaign (seed %d): %s" % [walk_seed, walk.guidance.keys()])
		await frames(1)


## 第一章：在阿梨的吧台選「先不點」，下次再談要再問一次。
func _test_paused_questions() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var menu: Dictionary = Story._scenes["ch1_t_ali_1"]
	check(Story.offers_choice(menu) and Story._asks_again(menu), "Pear's menu is asked again until she has an answer")
	check(not Story._asks_again(Story._scenes["ch2_t_s06_close"]), "a finished talk is not asked again")


## 第二章：付了四十塊之後按 Esc，後面的對答照樣接著播；舊存檔停在這裡的，再跟阿梨或利息說話就接得回來。
func _test_esc_keeps_the_chain() -> void:
	Story._scenes["test_paid"] = {"mode": "animated", "then": "test_close", "results": [{"kind": "flag", "id": "test_paid_done", "value": true}], "steps": [{"do": "wait", "time": 30.0}]}
	Story._scenes["test_close"] = {"mode": "animated", "results": [{"kind": "flag", "id": "test_close_done", "value": true}], "steps": [{"do": "wait", "time": 0.05}]}
	GameState.start_new_run(GameState.difficulties[1])
	Story.reset_progress()
	var auto := Story.auto_skip
	Story.auto_skip = false
	check(Story.play(&"test_paid", false), "the paid scene starts")
	await frames(4)
	Story.skip_cinematic()
	for i in 240:
		if GameState.has_flag(&"test_close_done") and not Story.is_cinematic_active():
			break
		await frames(1)
	check(GameState.has_flag(&"test_paid_done") and GameState.has_flag(&"test_close_done"), "Esc after a payment still plays the part that records the rest")
	Story.auto_skip = auto
	Story.reset_progress()
	for id: String in ["test_paid", "test_close"]:
		Story._scenes.erase(id)
	for path: String in ["res://data/npcs/ch2_ali_market.tres", "res://data/npcs/ch2_vig.tres"]:
		var npc := load(path) as NpcData
		var scene := func(flags: Array) -> StringName:
			var index := npc.pick_talk(0, func(_id: StringName) -> bool: return false, 0, func(flag: StringName) -> bool: return flags.has(flag), func(_id: StringName) -> bool: return false)
			return npc.talks[index].scene if index >= 0 else &""
		check(scene.call([&"ch2_evidence_receipt"]) == &"ch2_t_s06_invite", "%s picks up an old save that paid but never heard the end" % npc.id)
		check(scene.call([&"ch2_evidence_receipt", &"ch2_market_contact_done"]) != &"ch2_t_s06_invite", "%s does not repeat the invitation afterwards" % npc.id)


## 第三章：先看了公開報表，芷姐還是收得到送完的午飯。
func _test_dispatch_order() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [&"ch3_clinic_access", &"ch3_meal_started", &"ch3_meal_served", &"ch3_public_report_taken"]:
		GameState.set_flag(flag)
	var results: Dictionary = Story._scenes["ch3_t_c08_result"]
	check(StoryOutcomes.operations(results).any(func(op: Dictionary) -> bool: return op.get("id") == "ch3_public_report_taken"), "the lunch hand-in still also gives the public report")
	var reachable := false
	for id: String in Story._scenes:
		var scene: Dictionary = Story._scenes[id]
		if scene.get("mode") == "dispatch" and scene.get("routes", []).any(func(route: Dictionary) -> bool: return route.get("target") == "ch3_t_c08_result"):
			reachable = reachable or Story.resolve_dispatch(StringName(id)) == &"ch3_t_c08_result"
	check(reachable, "reading the public report first does not lock the lunch hand-in")


## 牆上的紙、桌上的本子：看過還能再看。
func _test_papers_can_be_read_again() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch5_ye_offer_declined")   # 稽查通知在葉來過之後才貼上
	for entry: Array in [["ch4_dispatch_ward_scarf", "ch4_ward_scarf_seen"], ["ch5_dispatch_door_notice", "ch5_inspection_notice_read"]]:
		check(Story.has_scene(StringName(entry[0])), "%s exists" % entry[0])
		var first := Story.resolve_dispatch(StringName(entry[0]))
		GameState.set_flag(StringName(entry[1]))
		check(first != &"" and Story.resolve_dispatch(StringName(entry[0])) == first, "%s can be read again" % entry[0])
	GameState.set_flag(&"ch5_carrot_note_read")
	Story.outcomes.refresh_derived()
	check(Story.resolve_dispatch(&"ch6_dispatch_old_k_notebook") != &"", "Old K's notebook opens in chapter six even after the carrot page was read in chapter five")


## 一章的主線做完、下一段在另一章的區域：目標指向通往那裡的門。
func _test_chapter_exit_goal() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for entry: Array in [[&"ch4_hollow", "ch4_pawnshop_homecoming_seen", "res://data/levels/ch4_pawnshop.tres"], [&"ch5_paymaster", "ch5_ledger_broadcast_requested", "res://data/levels/ch5_phone_alley.tres"]]:
		var maps := QuestMapIndex.for_chapter(entry[0])
		var goal := ChapterExitGoal.find(maps, String(entry[0]), {entry[1]: true})
		var step := QuestCatalog.current_step(goal, {entry[1]: true}) if not goal.is_empty() else {}
		check(step.get("location", {}).get("level", "") == entry[2] and not str(step.get("title", "")).is_empty() and not str(step.get("title", "")).contains("{"),
				"the end of %s points to the way on: %s" % [entry[0], step])
		check(ChapterExitGoal.find(maps, String(entry[0]), {}).is_empty(), "the way on from %s stays unmentioned until it is open" % entry[0])


## 第四、五、六章的章末畫面 (ST-85、ST-86)：播一次、不結束關卡；播到一半離開的補播，早就走到下一章的不補。
func _test_chapter_cards_stay_in_the_world() -> void:
	for entry: Array in [["ch4_pawnshop", &"ch4_pawnshop_homecoming_seen", &""], ["ch5_phone_alley", &"ch5_ledger_broadcast_requested", &""]]:
		var data := load("res://data/levels/%s.tres" % entry[0]) as LevelData
		var seen := StringName(ChapterCard.SEEN % data.chapter)
		check(data.chapter_card_flag == entry[1] and data.outro_scene == entry[2] and data.complete_on_flag == &"", "%s ends its chapter without leaving the level" % entry[0])
		check(Story.chapter_info(data.chapter).has("end_title"), "%s has the words for its end card" % data.chapter)
		GameState.start_new_run(GameState.difficulties[1])
		Story.reset_progress()
		if data.intro_scene != &"":
			Story._seen[data.intro_scene] = true
		var level := await spawn_level(data)
		var completed := [false]
		level.completed.connect(func() -> void: completed[0] = true)
		check(await _chapter_card(level) == null, "no end card in %s before the last step" % entry[0])
		GameState.set_flag(entry[1])
		var card := await _chapter_card(level)
		check(card != null and card._lock_token != 0 and not GameState.has_flag(seen), "the last step in %s brings up the end card" % entry[0])
		var door: StringName = level._portals.keys()[0]
		await end_level(level)

		level = await spawn_level(data)
		card = await _chapter_card(level)
		check(card != null, "leaving %s in the middle of the card shows it again" % entry[0])
		if card != null:
			card._elapsed = ChapterCard.SKIP_AFTER
			card.hold = 0.0
			card._tween.kill()
			card._done()
			await card.finished
		await frames(3)
		check(GameState.has_flag(seen) and not completed[0] and not level._finished and not runner.get_tree().paused, "after the card the player is back in %s" % entry[0])
		await end_level(level)
		level = await spawn_level(data)
		check(await _chapter_card(level) == null, "the end card of %s comes only once" % entry[0])
		if entry[0] == "ch4_pawnshop":
			await NextResult.run(self, level, &"ch4_home_meal", -1, &"ch4_kept_plate_finished", seen)
		await end_level(level)
		if entry[0] == "ch5_phone_alley":
			level = await spawn_level(load("res://data/levels/ch6_harbor_plaza.tres"))
			await NextResult.run(self, level, &"ch6_plaza_intercom", 0, &"ch6_su_approach_confirmed", seen)
			await end_level(level)

		GameState.clear_flag(seen)
		GameState.pending_portal = door
		level = await spawn_level(data)
		card = await _chapter_card(level)
		check(card == null, "an old save that walks back into %s does not get the card again" % entry[0])
		await end_level(level)


## 第六章沒有章末畫面 (ST-99)：陪老K坐完接最後一支短片，再請 Main 開主選單跑名單；只有一次，中途離開回來會補。
func _test_the_last_chapter_ends_in_credits() -> void:
	var data := load("res://data/levels/ch6_pawnshop.tres") as LevelData
	var info := Story.chapter_info(data.chapter)
	var film := StringName(str(info.get("credits_scene", "")))
	var seen := StringName(ChapterCard.SEEN % data.chapter)
	check(data.chapter_card_flag == GOAL and data.outro_scene == &"ch6_t_ending_shop" and not info.has("end_title") and Story.has_scene(film), "chapter six ends with its film, not with an end card")
	GameState.start_new_run(GameState.difficulties[1])
	Story.reset_progress()
	if data.intro_scene != &"":
		Story._seen[data.intro_scene] = true
	var asked := [0]
	var level := await spawn_level(data)
	level.credits_requested.connect(func() -> void: asked[0] += 1)
	check(await _chapter_card(level) == null and asked[0] == 0, "no credits before the last step")
	GameState.set_flag(GOAL)
	check(await _chapter_card(level) == null and asked[0] == 1 and Story.was_seen(data.outro_scene) and Story.was_seen(film) and GameState.has_flag(seen), "the last step plays the ending and the film, then asks for the credits")
	await end_level(level)
	level = await spawn_level(data)
	level.credits_requested.connect(func() -> void: asked[0] += 1)
	check(await _chapter_card(level) == null and asked[0] == 1, "coming back to the shop later is just the shop")
	await end_level(level)
	GameState.clear_flag(seen)
	Story._seen.erase(film)
	level = await spawn_level(data)
	await _chapter_card(level)
	check(Story.was_seen(film) and GameState.has_flag(seen), "a save that left before the film gets the film and the credits")
	await end_level(level)


## 遊戲會寫進存檔的旗標都要登記：少一個，寫下它之後的每一個劇情結果都存不進去 (StoryResultPlan)。
func _test_written_flags_are_declared() -> void:
	var written: Dictionary[String, String] = {String(preload("res://game/enemies/supper_guard.gd").DOWN): "the noodle guard"}
	for flag: StringName in [RecorderLoop.KEPT, RecorderLoop.RETURNING, RecorderLoop.PAWNED, RecorderLoop.RETURNED, RecorderLoop.LENT]:
		written[String(flag)] = "the recorder"
	for path: String in Story._chapters:
		if Story.chapter_info(StringName(path)).has("end_title") or Story.chapter_info(StringName(path)).has("credits_scene"):
			written[ChapterCard.SEEN % path] = "the end card of %s" % path
	for file in DirAccess.get_files_at(StreetAct.DIR):
		written[StreetAct.flag(StreetAct.DIR.path_join(file))] = file
	for item: StoryItemData in StoryItems.catalog():
		written[String(item.acquire_flag)] = "item %s" % item.id
	for file in ResourceLoader.list_directory("res://data/minigames"):
		if file.ends_with(".tres"):   # 旁邊的 json 是畫面用的資料，不是一個小遊戲
			var game := load("res://data/minigames".path_join(file)) as MinigameData
			written[String(game.done_flag())] = file
	for file in ResourceLoader.list_directory("res://data/levels"):
		var data := load("res://data/levels".path_join(file)) as LevelData if file.ends_with(".tres") else null
		if data == null:
			continue
		for table: Dictionary in [data.channel_done_flags, data.channel_cleared_flags]:
			for channel: Variant in table:
				written[String(table[channel])] = file
		for table: Dictionary in [data.channel_done_extra_flags, data.channel_cleared_extra_flags]:
			for channel: Variant in table:
				for flag: String in table[channel]:
					written[flag] = file
	written.erase("")
	for flag in written:
		check(GameState.flag_defaults.has(flag), "%s (%s) is declared, or no story result can be saved after it" % [flag, written[flag]])


func _chapter_card(level: Level) -> ChapterCard:
	await frames(12)
	for node in level.get_children():
		if node is ChapterCard:
			return node
	return null


## 拿得到的槍都改得到：每一把章節武器，同一章或之後都還有櫃台可以買補給和改裝 (原本第三章起整個遊戲沒有商店)。
func _test_weapons_reach_a_workbench() -> void:
	var chapters: Array[String] = []
	for path: String in Story.CHAPTER_PATHS:
		chapters.append(path.get_file().get_basename())
	var last_bench := -1
	var grants: Dictionary[String, int] = {}
	for i in chapters.size():
		var maps := QuestMapIndex.for_chapter(StringName(chapters[i]))
		for path: String in maps.areas:
			for spawn: Dictionary in (maps.areas[path]["layout"] as LevelLayout).spawns:
				if spawn["resource"] is ShopData and (spawn["resource"] as ShopData).workbench:
					last_bench = i
				elif spawn["resource"] is WeaponGrantData:
					grants["%s in %s" % [(spawn["resource"] as WeaponGrantData).resource_path.get_file(), path.get_file()]] = i
	check(not grants.is_empty(), "chapter weapons are placed on the maps")
	for grant in grants:
		check(grants[grant] <= last_bench, "%s can still be modified at a counter afterwards" % grant)


## 第五章：店裡的線索沒照完，前門和後門都不放行 (原本後門沒鎖，繞得過去，阿梨再把人叫回來)。
func _test_shop_doors_agree() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var maps := QuestMapIndex.for_chapter(&"ch5_paymaster")
	var doors := 0
	for spawn: Dictionary in (maps.areas["res://data/levels/ch5_pawnshop.tres"]["layout"] as LevelLayout).spawns:
		var portal := spawn["resource"] as PortalData
		if portal == null:
			continue
		doors += 1
		check(not QuestMapIndex.portal_is_open(portal, {}) and not portal.locked_text_for(StoryLocale.SOURCE_LANGUAGE).is_empty()
				and QuestMapIndex.portal_is_open(portal, {"ch5_shop_searched": true}), "%s waits for the lamp search and says so" % portal.id)
	check(doors == 2, "the chapter five pawnshop has a front and a back door")
