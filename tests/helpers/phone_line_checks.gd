extends RefCounted
## 電話亭互相傳送 (NE-646)：用真正的 Main 換區流程與真正的存檔走一輪，只把主選單的開場省掉。

const DIRECTORY := "user://ne646-phone-line"
const LEVELS := "res://data/levels/"
const ALLEY := LEVELS + "ch1_booth_alley.tres"
const VAULT := LEVELS + "ch1_vault.tres"
const WAREHOUSE := LEVELS + "ch1_warehouse.tres"
const MARKET_GATE := LEVELS + "ch2_market_gate.tres"
const LEDGER_FRONT := LEVELS + "ch2_ledger_front.tres"
const CHAPTERS: Array[StringName] = [&"ch1_kasa", &"ch2_heron", &"ch3_clearwater", &"ch4_hollow", &"ch6_unmooring"]
const ROUND_TRIPS := 50

## 來回很多次時跳過撥號與掛上的動作時間 (其他步驟照走)，測試才不會花好幾分鐘。
static var _hurry := false


class LineMain extends "res://game/main.gd":
	func _ready() -> void:
		pass


static func run(s: TestSuite) -> void:
	var auto_skip := Story.auto_skip
	var autosave := GameState.story_autosave
	var language := Story.language
	Story.auto_skip = true
	GameState.story_autosave = false
	HudRules.combat_override = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	_test_data(s)
	_test_bad_data(s)
	_test_when_the_line_opens(s)
	await _test_reasons(s)
	await _test_menu_choices(s)
	await _test_blocked_call(s)
	await _test_supplies(s)
	await _test_refused_save(s)
	for chapter in CHAPTERS:
		await _test_chapter_round(s, chapter)
	await _test_fifty_round_trips(s)
	HudRules.combat_override = -1
	HudRules.boss_fight = false
	Story.language = language
	Story.auto_skip = auto_skip
	GameState.story_autosave = autosave
	GameState.clear_checkpoint()


# ---------------------------------------------------------------------------
# 資料
# ---------------------------------------------------------------------------

static func _test_data(s: TestSuite) -> void:
	var registered := {}
	for booth: Dictionary in PhoneLine.booths():
		registered["%s@%s" % [booth["level"], booth["cell"]]] = true
		s.check(PhoneBoothLooks.ids().has(booth["look"]) and PhoneBoothLooks.look(booth["look"])["id"] == booth["look"],
				"%s %s 的亭子樣子 %s 讀得到圖" % [booth["level"], booth["cell"], booth["look"]])
	var found := 0
	for chapter in CHAPTERS:
		var maps := QuestMapIndex.for_chapter(chapter)
		var names := {}
		for path: String in maps.areas:
			var data: LevelData = maps.areas[path]["data"]
			for marker: Dictionary in maps.areas[path]["markers"]:
				if marker["kind"] != "checkpoint":
					continue
				found += 1
				s.check(registered.has("%s@%s" % [path, marker["cell"]]), "%s %s 的電話亭有登記在線路資料裡" % [path, marker["cell"]])
				s.check(data.persistent_world, "%s 是記得住世界的區域，才能傳送" % path)
				for language in StoryLocale.LANGUAGES:
					Story.language = language
					var label := PhoneLine._name(data, PhoneLine.booth(path, marker["cell"]))
					s.check(not label.is_empty() and not names.has(language + label), "%s 的亭子在選單上的名字不重複：%s" % [path, label])
					names[language + label] = true
	Story.language = StoryLocale.SOURCE_LANGUAGE
	s.check(found == registered.size() and found == 16, "每一座能用的電話亭都登記一次，沒有多的 (%d／%d)" % [found, registered.size()])
	for copy: Array in PhoneLine.REASONS.values() + PhoneLinePanel.COPY.values() + [PhoneLine.NO_ROUTE, Checkpoint.COPY["line"]]:
		s.check(copy.size() == 3 and copy.all(func(text: String) -> bool: return not text.strip_edges().is_empty()), "中日英都有字：%s" % copy[0])


static func _test_bad_data(s: TestSuite) -> void:
	var good := {"zh": "等一下。", "ja": "待って。", "en": "Wait."}
	var checked := PhoneLine.validated({
		"lines": {"ok": {"open_flag": ""}, "bad": {}},
		"booths": [{"level": "a", "cell": [1, 2], "look": "x"}, {"level": "a", "cell": [1], "look": "x"}, 3, {"level": "b", "cell": [1, 2], "look": "x", "spot": {"zh": "只有中文"}}],
		"stay": [{"level": "a", "after": "f", "until": "g", "reason": good}, {"level": "a", "after": "f"}]}, "test_area_bad")
	s.check(checked["lines"].size() == 1 and checked["booths"].size() == 1 and checked["stay"].size() == 1, "寫錯的那一筆略過，其他照用")
	s.check(PhoneLine.validated({"lines": 1, "booths": {}, "stay": ""}, "test_area_bad")["booths"].is_empty(), "整段寫錯時當成沒有線路")
	s.check(PhoneBoothLooks.look("no_such_look")["art"] == PhoneBoothLooks.ORIGINAL["art"], "沒有這種樣子時用原本的亭子")
	PhoneBoothLooks.reload()


## 港區三座在第一章結束後 (第二章一開始) 就通；第一章拿到帳冊以前、第三章回程以前還沒通。
static func _test_when_the_line_opens(s: TestSuite) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	s.check(PhoneLine.is_open(&"ch2_heron") and PhoneLine.is_open(&"ch4_hollow"), "第二章與第四章的線一開始就通")
	for pair: Array in [[&"ch1_kasa", &"ch1_supper_done"], [&"ch3_clearwater", &"ch3_trade_overheard"], [&"ch6_unmooring", &"ch6_b10_registered"]]:
		s.check(not PhoneLine.is_open(pair[0]), "%s 的線要等劇情做到" % pair[0])
		GameState.set_flag(pair[1])
		s.check(PhoneLine.is_open(pair[0]), "%s 之後 %s 的線就通了" % [pair[1], pair[0]])
	s.check(not PhoneLine.is_open(&"ch5_ledger") and not PhoneLine.is_open(&""), "沒有寫在線路表裡的章節不能傳送")
	# 一座都沒拿過話筒：線通了也沒有地方可去；拿過的只列同一章的。
	var gate := load(MARKET_GATE) as LevelData
	_open_chapter(&"ch2_heron", false)
	var gate_at := _booth_position(MARKET_GATE)
	s.check(PhoneLine.destinations(gate, gate_at).is_empty(), "沒拿過話筒就沒有地方可去")
	_use_all_booths(&"ch2_heron")
	_use_all_booths(&"ch1_kasa")
	var places := PhoneLine.destinations(gate, gate_at)
	s.check(places.size() == 2 and places.all(func(place: Dictionary) -> bool: return (place["level"] as String).contains("ch2_")),
			"市集入口列出同一章另外兩座，不列自己也不列別章")
	s.check(places.all(func(place: Dictionary) -> bool: return place["name"] == PlaceNames.place(load(place["level"]), Story.language)), "名字就是地圖上的地名")
	GameState.start_new_run(GameState.difficulties[1])
	_use_all_booths(&"ch2_heron")
	places = PhoneLine.destinations(gate, gate_at)
	s.check(places.any(func(place: Dictionary) -> bool: return place["level"] == LEDGER_FRONT and not place["route_open"]), "路還沒通的地方看得到，但標成現在去不了")
	s.check(places.any(func(place: Dictionary) -> bool: return place["level"] != LEDGER_FRONT and place["route_open"]), "走得到的地方可以選")


# ---------------------------------------------------------------------------
# 不能用的情況
# ---------------------------------------------------------------------------

static func _test_reasons(s: TestSuite) -> void:
	var level := await s.start_level(load(LEDGER_FRONT))
	Story.reset_active_presentation(&"test_setup")
	s.check(PhoneLine.block_reason(level) == &"", "平常可以走 (%s)" % PhoneLine.block_reason(level))
	HudRules.combat_override = 1
	s.check(PhoneLine.block_reason(level) == &"fight", "打架中不能走")
	HudRules.combat_override = 0
	HudRules.boss_fight = true
	s.check(PhoneLine.block_reason(level) == &"boss", "頭目戰不能走")
	HudRules.boss_fight = false
	level._arena_triggered = true
	level._layout.boss_spawn = {"resource": null, "position": Vector2.ZERO}
	s.check(PhoneLine.block_reason(level) == &"boss", "戰場鎖上、頭目還沒出來的時候也不能走")
	level._arena_triggered = false
	level._layout.boss_spawn = {}
	# 鎖著的戰鬥房間
	var room := MechanismData.new()
	room.id = &"test_room"
	room.channel = &"test_room"
	room.lock_combat_area = true
	var zone := EncounterZone.new()
	zone.configure(room, Vector2i(3, 3), 16)
	level._entities.add_child(zone)
	s.check(PhoneLine.block_reason(level) == &"", "還沒開打的房間不擋")
	zone.state = &"active"
	s.check(PhoneLine.block_reason(level) == &"locked", "鎖住的房間不能走")
	zone.free()
	var door := level._portals.values()[0] as Portal
	door._shut = true
	s.check(PhoneLine.block_reason(level) == &"locked", "出入口被機關關住時不能走")
	door._shut = false
	# 追逐
	var curtain := LightCurtain.new()
	curtain.configure(load("res://data/props/recycle_curtain.tres"), 16, 400.0)
	level._entities.add_child(curtain)
	s.check(PhoneLine.block_reason(level) == &"", "追逐還沒開始時不擋")
	curtain.phase = LightCurtain.Phase.RUNNING
	s.check(PhoneLine.block_reason(level) == &"chase", "追逐中不能走")
	curtain.free()
	var trial: Node = preload("res://game/props/traversal_trial.gd").new()
	trial.set_physics_process(false)
	trial._phase = trial.Phase.RUNNING
	level.add_child(trial)
	s.check(PhoneLine.block_reason(level) == &"chase", "限時趕路時不能走")
	trial.free()
	# 過場
	var lock := GameplayLock.acquire(level)
	s.check(PhoneLine.block_reason(level) == &"scene", "過場進行中不能走")
	GameplayLock.release(lock)
	level.channel_result_pending = true
	s.check(PhoneLine.block_reason(level) == &"scene", "劇情結果還沒存好時不能走")
	level.channel_result_pending = false
	await s.end_level(level)
	# 劇情要她留下
	level = await s.start_level(load(MARKET_GATE))
	Story.reset_active_presentation(&"test_setup")
	s.check(PhoneLine.block_reason(level) == &"", "市集入口平常可以走")
	GameState.world_flags["ch2_egret_transport_done"] = true
	s.check(PhoneLine.block_reason(level) == &"stay", "在市集入口等鷺的時候不能走")
	var said := {}
	for language in StoryLocale.LANGUAGES:
		Story.language = language
		for reason: StringName in PhoneLine.REASONS.keys() + [&"stay"]:
			var text := PhoneLine.reason_text(reason, MARKET_GATE)
			s.check(not text.is_empty() and text.right(1) in ["。", "."] and not said.has(text), "%s 的原因是一句完整的話：%s" % [reason, text])
			said[text] = true
	Story.language = StoryLocale.SOURCE_LANGUAGE
	GameState.world_flags["ch2_egret_returned"] = true
	s.check(PhoneLine.block_reason(level) == &"", "鷺回來之後就可以走")
	await s.end_level(level)


## 現在不能走：不開選單，照常備份，亭子說一句為什麼。
static func _test_blocked_call(s: TestSuite) -> void:
	var main := await _start(s, &"ch2_heron", LEDGER_FRONT, "blocked")
	var level := main._screen as Level
	var booth := await _dial(s, level)
	await _press_backup(s, booth)
	HudRules.combat_override = 1
	booth = await _dial(s, level, false)
	s.check(booth._panel == null and booth.is_calling() and not s.runner.get_tree().paused, "打架中拿起話筒不開選單")
	await _until(s, func() -> bool: return not booth.is_calling())
	s.check(booth.caption_text().contains(PhoneLine.reason_text(&"fight", LEDGER_FRONT)) and booth.caption_text().contains(Checkpoint.copy_text("refilled")),
			"備份照做，亭子說明現在為什麼不能走 (%s)" % booth.caption_text())
	HudRules.combat_override = 0
	await _finish(s, main)


# ---------------------------------------------------------------------------
# 選單、補給、存檔
# ---------------------------------------------------------------------------

static func _test_menu_choices(s: TestSuite) -> void:
	var main := await _start(s, &"ch2_heron", LEDGER_FRONT, "menu", false)
	var level := main._screen as Level
	# 第一次拿起話筒：和原本一樣直接備份。
	var booth := await _dial(s, level, false)
	s.check(booth._panel == null, "第一次拿起話筒照原本的方式備份")
	await _until(s, func() -> bool: return not booth.is_calling())
	s.check(GameState.has_checkpoint and booth.activated, "第一次撥號有備份")
	QuestMapState.for_run().activate(LEDGER_FRONT, booth.global_position, 16)
	booth = await _dial(s, level, false)
	s.check(booth._panel == null, "只有這一座拿過話筒時沒有選單")
	await _until(s, func() -> bool: return not booth.is_calling())
	_use_all_booths(&"ch2_heron")
	booth = await _dial(s, level)
	var panel := booth._panel
	s.check(panel != null and s.runner.get_tree().paused and panel.place_buttons.size() == 2, "有別的地方可去時開選單，遊戲暫停")
	if panel == null:
		return
	await s.frames(2)
	s.check(panel.backup_button.has_focus(), "一開始停在備份那一列，連按也不會跑到別的地方")
	s.check(panel.place_buttons.all(func(button: Button) -> bool: return not button.disabled and not button.tooltip_text.is_empty()), "走得到的地方都能選，也都有說明")
	# 返回：掛上話筒，什麼都不改。
	level.player.loadout.consume_ammo()
	var before := _belongings(level)
	var checkpoint := [GameState.checkpoint_position, GameState.checkpoint_level_path]
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	panel._unhandled_input(cancel)
	s.check(not s.runner.get_tree().paused and booth.is_calling(), "返回之後遊戲繼續，她把話筒掛上")
	await _until(s, func() -> bool: return not booth.is_calling() and not level.player.is_on_phone())
	s.check(before == _belongings(level) and checkpoint == [GameState.checkpoint_position, GameState.checkpoint_level_path] and main._screen == level,
			"返回不備份、不補彈藥、不換地方")
	# 選備份：和原本的再撥一次一樣。
	booth = await _dial(s, level)
	await _press_backup(s, booth)
	s.check(_belongings(level) != before and booth.caption_text() == Checkpoint.copy_text("refilled"), "選備份就補滿彈藥，字幕和原本一樣")
	await _finish(s, main)


## 傳送不補給；在甲亭補過、傳到乙亭再走回甲亭撥號，也不會再補一次血。
static func _test_supplies(s: TestSuite) -> void:
	var state := QuestMapState.new()
	state.keep_supply("a", Vector2(10, 20))
	state.keep_supply("b", Vector2(30, 40))
	s.check(not state.take_supply("a", Vector2(10, 20)) and not state.take_supply("a", Vector2(10, 20)), "剛補過的那一座走回來再撥幾次都不再補血")
	var saved := state.snapshot()
	var restored := QuestMapState.new()
	restored.restore(saved, null, QuestMapIndex.new(), false)
	s.check(restored.supplied == state.supplied and restored.issues.is_empty(), "補給的紀錄存得進存檔也讀得回來")
	saved["supplied"] = 5
	restored.restore(saved, null, QuestMapIndex.new(), false)
	s.check(restored.supplied.is_empty() and restored.issues.size() == 1, "紀錄壞掉時當成沒有，並說明是哪一欄")
	s.check(state.take_supply("b", Vector2(30, 40)) and state.supplied.is_empty(), "在別的亭子撥號照原本的規則補血")
	var main := await _start(s, &"ch1_kasa", WAREHOUSE, "supply")
	var level := main._screen as Level
	_clear_enemies(level)
	var health := level.player.health
	var booth := await _dial(s, level)
	await _press_backup(s, booth)
	health.current = 3
	await _travel(s, main, VAULT)
	level = main._screen as Level
	health = level.player.health
	s.check(health.current == 3, "走出來的時候生命和出發前一樣 (%d)" % health.current)
	booth = level._booth_at(GameState.checkpoint_position)
	s.check(booth != null and booth.activated and booth._rebirth <= 0.0 and not booth._prompt.text.is_empty(), "走出來的亭子亮著，不演重生的鈴聲")
	booth = await _dial(s, level)
	await _press_backup(s, booth)
	s.check(health.current == 3, "傳送過來的亭子再撥一次只補彈藥，不補血")
	s.check(QuestMapState.for_run().supplied.contains(WAREHOUSE), "記得補給是在哪一座拿的")
	await _finish(s, main)


## 存不進去：留在原地，復原點、生命、彈藥都不變，存檔檔案也不變。
static func _test_refused_save(s: TestSuite) -> void:
	var main := await _start(s, &"ch2_heron", LEDGER_FRONT, "refused")
	var level := main._screen as Level
	var booth := await _dial(s, level)
	await _press_backup(s, booth)
	main._save_run(true)
	var saved := FileAccess.get_file_as_bytes(main._run_store.path)
	var before := _belongings(level)
	var checkpoint := [GameState.checkpoint_position, GameState.checkpoint_level_path, GameState.checkpoint_loadout]
	s.check(DirAccess.make_dir_absolute(main._run_store.path + ".tmp") == OK, "擋住存檔")
	booth = await _dial(s, level)
	_choose(booth, MARKET_GATE)
	await _until(s, func() -> bool: return is_instance_valid(main._destination_save_prompt))
	s.check(main._screen == level and is_instance_valid(main._destination_save_prompt), "存不進去時留在原地並問要不要再試")
	main._clear_destination_failure()
	await _until(s, func() -> bool: return not booth.is_calling() and not level.player.is_on_phone())
	s.check(before == _belongings(level) and checkpoint == [GameState.checkpoint_position, GameState.checkpoint_level_path, GameState.checkpoint_loadout]
			and GameState.pending_booth == GameState.NO_BOOTH and not level._finished, "留在這一區：復原點與身上的東西都沒變，也能繼續玩")
	s.check(saved == FileAccess.get_file_as_bytes(main._run_store.path), "原本的存檔沒有被動到")
	DirAccess.remove_absolute(main._run_store.path + ".tmp")
	await _travel(s, main, MARKET_GATE)
	s.check((main._screen as Level).data.resource_path == MARKET_GATE, "存得進去之後同一座亭子可以再走")
	var run := main._run_store.read()
	s.check(run.get("level") == MARKET_GATE and run.get("state", {}).get("checkpoint_level_path") == MARKET_GATE
			and RunSaveCodec.vector(run["state"]["checkpoint_position"]) == _booth_position(MARKET_GATE), "存檔寫的是走出來的那一座")
	await _finish(s, main)


# ---------------------------------------------------------------------------
# 每一章走一輪、來回五十次
# ---------------------------------------------------------------------------

static func _test_chapter_round(s: TestSuite, chapter: StringName) -> void:
	var stops: Array[Dictionary] = []
	for booth: Dictionary in PhoneLine.booths():
		if QuestMapIndex.for_guidance(chapter).areas.has(booth["level"]):
			stops.append(booth)
	var first: String = stops[0]["level"]
	var main := await _start(s, chapter, first, String(chapter))
	var level := main._screen as Level
	if level == null:
		s.check(false, "%s 進不去 %s" % [chapter, first])
		return
	var booth := await _dial(s, level, false)
	if booth._panel != null:
		await _press_backup(s, booth)
	level.player.loadout.consume_ammo()
	level.player.health.current = maxi(1, level.player.health.current - 2)
	var before := _belongings(level)
	for i in stops.size():
		var stop := stops[(i + 1) % stops.size()]
		var place := "%s %s" % [(stop["level"] as String).get_file(), stop["cell"]]
		await _travel(s, main, stop["level"], _booth_position(stop["level"], stop["cell"]))
		level = main._screen as Level
		var here := _booth_position(stop["level"], stop["cell"])
		s.check(level.data.resource_path == stop["level"] and GameState.checkpoint_position == here and GameState.checkpoint_level_path == stop["level"],
				"%s：傳送到 %s" % [chapter, place])
		s.check(level.player.global_position.distance_to(here) < 24.0 and level.player.is_on_floor() and level.player.state == Player.State.NORMAL,
				"%s：站在 %s 的亭子旁邊，掛上話筒就能動 (差 %s)" % [chapter, place, level.player.global_position - here])
		s.check(_belongings(level) == before, "%s：到 %s 之後子彈、錢、生命都沒變" % [chapter, place])
	await _finish(s, main)


static func _test_fifty_round_trips(s: TestSuite) -> void:
	var main := await _start(s, &"ch1_kasa", WAREHOUSE, "fifty")
	var level := main._screen as Level
	var booth := await _dial(s, level)
	await _press_backup(s, booth)
	level.player.loadout.consume_ammo()
	level.player.health.current -= 2
	Progression.add_credits(37)
	# 打倒一個、打傷一個：來回之後不能多回來，也不能多掉東西。
	var enemies := _enemies(level)
	s.check(enemies.size() >= 2, "倉庫裡有敵人可以數 (%d)" % enemies.size())
	enemies[0].queue_free()
	await s.frames(2)
	var before := _belongings(level)
	var alive := _enemies(level).size()
	var drops := _drops(level)
	var here := _booth_position(WAREHOUSE, Vector2i(5, 48))
	var there := _booth_position(WAREHOUSE, Vector2i(77, 48))
	# 大多是同一張地圖的兩座來回，每十次有一次換成要重建地圖的別區。
	_hurry = true
	for i in ROUND_TRIPS:
		if i % 10 == 9:
			await _travel(s, main, ALLEY)
			await _travel(s, main, WAREHOUSE, here)
		else:
			await _travel(s, main, WAREHOUSE, there)
			await _travel(s, main, WAREHOUSE, here)
	_hurry = false
	level = main._screen as Level
	s.check(_belongings(level) == before, "來回 %d 次之後子彈、錢、生命不變 (%s → %s)" % [ROUND_TRIPS, before, _belongings(level)])
	s.check(_enemies(level).size() == alive, "來回 %d 次之後敵人數量不變 (%d → %d)" % [ROUND_TRIPS, alive, _enemies(level).size()])
	s.check(_drops(level) == drops, "來回 %d 次之後地上的東西不變 (%s → %s)" % [ROUND_TRIPS, drops, _drops(level)])
	s.check(GameState.pending_booth == GameState.NO_BOOTH and not s.runner.get_tree().paused, "來回之後沒有留下暫停或沒走完的換區")
	await _finish(s, main)


# ---------------------------------------------------------------------------
# 共用
# ---------------------------------------------------------------------------

## 線通、門都開、該章的亭子都拿過話筒，從 path 開始玩。
static func _start(s: TestSuite, chapter: StringName, path: String, slot: String, used := true) -> LineMain:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.story_autosave = false
	_open_chapter(chapter, used)
	var main := LineMain.new()
	main._run_store = RunSaveStore.new(DIRECTORY.path_join("%s.json" % slot))
	main._run_store.validator = RunSnapshot.prepare
	main._active_run = true
	main._level_path = path
	s.runner.get_tree().root.add_child(main)
	await main._load_level()
	await s.physics_frames(4)
	Story.reset_active_presentation(&"test_setup")
	return main


static func _finish(s: TestSuite, main: LineMain) -> void:
	await s.frames(2)
	main._run_store.cancel_deferred_write()
	main._active_run = false
	main.queue_free()
	await s.frames(3)
	GameplayLock.set_base_paused(false)


## 把這一章所有門要的旗標與線路的旗標直接寫好 (不觸發劇情)。
static func _open_chapter(chapter: StringName, used: bool) -> void:
	var maps := QuestMapIndex.for_guidance(chapter)
	for path: String in maps.areas:
		for marker: Dictionary in maps.areas[path]["markers"]:
			if marker.has("flag"):
				GameState.world_flags[String(marker["flag"])] = true
			if marker.get("resource") is PortalData and marker["resource"].requires_flag != &"":
				GameState.world_flags[String(marker["resource"].requires_flag)] = true
	for flag: String in ["ledger_disk_obtained", "ch1_supper_done", "ch3_trade_overheard", "ch6_b10_registered", "ch2_egret_returned"]:
		GameState.world_flags[flag] = true
	if used:
		_use_all_booths(chapter)


static func _use_all_booths(chapter: StringName) -> void:
	var maps := QuestMapIndex.for_guidance(chapter)
	for path: String in maps.areas:
		for marker: Dictionary in maps.areas[path]["markers"]:
			if marker["kind"] == "checkpoint":
				QuestMapState.for_run().activate(path, marker["position"], maps.areas[path]["data"].tile_size)


static func _booth_position(path: String, cell := Vector2i(-1, -1)) -> Vector2:
	var data := load(path) as LevelData
	for marker: Dictionary in QuestMapIndex.for_guidance(data.chapter).areas[path]["markers"]:
		if marker["kind"] == "checkpoint" and (cell == Vector2i(-1, -1) or marker["cell"] == cell):
			return marker["position"]
	return Vector2.INF


## 站到這一區復原點 (沒有就第一座) 的亭子旁邊撥號，等到選單打開；expect_panel 為 false 時只等過了那個時間點。
static func _dial(s: TestSuite, level: Level, expect_panel := true) -> Checkpoint:
	var at := GameState.checkpoint_position if GameState.checkpoint_applies(level.data.resource_path) else _booth_position(level.data.resource_path)
	var booth := level._booth_at(at)
	level.player.teleport_to(booth.standing_point(1))
	level.player.velocity = Vector2.ZERO
	await s.physics_frames(4)
	await _until(s, func() -> bool: return level.player.is_on_floor() and level.player.state == Player.State.NORMAL and not GameplayLock.is_locked() and not booth.is_calling())
	var started := booth.start_call(level.player)
	s.check(started, "%s 的亭子可以撥號 (state %d)" % [level.data.id, level.player.state])
	if _hurry:
		# 跳過動作時間，撥號的短暫無敵也變短了；測的是傳送，不是倉庫裡的打鬥。
		level.player.health.grant_invulnerability(10.0)
		level.player.skip_phone_call(Checkpoint.T_DIAL)
	await _until(s, func() -> bool: return booth._asked or not booth.is_calling())
	if expect_panel:
		s.check(booth._panel != null, "%s 拿起話筒會問要不要去別的地方 (%s)" % [level.data.id, booth._line_note])
	return booth


static func _press_backup(s: TestSuite, booth: Checkpoint) -> void:
	if booth._panel != null:
		booth._panel.backup_button.pressed.emit()
	await _until(s, func() -> bool: return not booth.is_calling())


static func _choose(booth: Checkpoint, path: String, at := Vector2.INF) -> void:
	if booth._panel == null:
		return
	for i in booth._panel.places.size():
		var place := booth._panel.places[i]
		if place["level"] == path and (at == Vector2.INF or place["position"] == at):
			booth._panel.place_buttons[i].pressed.emit()
			return
	push_error("選單上沒有 %s %s" % [path, at])


static func _travel(s: TestSuite, main: LineMain, path: String, at := Vector2.INF) -> void:
	var source := main._screen as Level
	var booth := await _dial(s, source)
	_choose(booth, path, at)
	var arrived := func() -> bool:
		var level := main._screen as Level
		if _hurry and is_instance_valid(level) and is_instance_valid(level.player) and GameState.checkpoint_level_path == path:
			level.player.skip_phone_call(0.99)
		return is_instance_valid(level) and level.is_initialized() and level.data.resource_path == path and not main._route_preparing \
				and (at == Vector2.INF or GameState.checkpoint_position == at) and not level.player.is_on_phone() and level.player.is_on_floor()
	await _until(s, arrived)
	s.check(arrived.call(), "從 %s 走到 %s" % [source.data.id if is_instance_valid(source) else &"", path.get_file()])
	Story.reset_active_presentation(&"test_setup")


static func _until(s: TestSuite, done: Callable, limit := 600) -> void:
	for i in limit:
		if done.call():
			return
		await s.physics_frames(1)


static func _belongings(level: Level) -> Array:
	return [level.player.health.current, Progression.credits, level.player.checkpoint_snapshot()]


static func _enemies(level: Level) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node in level.entities():
		if node is Enemy and not node.is_dying() and not node.is_queued_for_deletion():
			result.append(node)
	return result


static func _clear_enemies(level: Level) -> void:
	for enemy in _enemies(level):
		enemy.queue_free()


## 地上撿得到的東西各有幾個。
static func _drops(level: Level) -> Dictionary:
	var result := {}
	for node in level.entities():
		if node is Pickup and not node.is_queued_for_deletion():
			var kind := str((node.get_script() as Script).get_global_name())
			result[kind] = int(result.get(kind, 0)) + 1
	return result
