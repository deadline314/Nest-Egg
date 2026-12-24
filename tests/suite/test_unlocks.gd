class_name UnlocksSuite
extends TestSuite
## 功能照進度一樣一樣開放（NE-636）：資料表、有沒有的判斷、舊存檔補回。

const FIRST := "res://data/levels/ch1_pawnshop.tres"
const BLADE := "res://data/weapons/melee/melee_blade.tres"
const RIFLE := "res://data/weapons/rifle.tres"
const LANGUAGES: Array[String] = ["zh", "ja", "en"]


func run() -> void:
	var saved := GameState.world_flags.duplicate(true)
	_test_table()
	_test_broken_rows()
	_test_has()
	_test_old_saves()
	_test_everything()
	await _test_moves()
	await _test_bag_pages()
	await _test_training()
	await _test_menu_option()
	GameState.start_new_run(GameState.difficulties[1])
	GameState.world_flags = saved


func _test_table() -> void:
	var rows := Unlocks.rows()
	check(rows.size() >= 5, "the unlock table loads (%d rows)" % rows.size())
	check(GameState.flag_defaults.get(String(Unlocks.MODE_FLAG)) is String, "how this run unlocks things is declared, so a new game can save story results")
	var flags := {}
	for id in rows:
		var row := rows[id]
		var dropped_by := String(row["dropped_by"])
		check(dropped_by.is_empty() or ResourceLoader.exists("res://data/enemies/%s.tres" % dropped_by), "%s: the enemy that drops it exists" % id)
		check(row["action"] == "" or InputMap.has_action(row["action"]), "%s names a real key" % id)
		check(row["drop_line"] == &"" or not Story.resolved_lines(row["drop_line"]).is_empty(), "%s: what is said when it drops is a real scene" % id)
		check(not flags.has(row["flag"]), "%s has its own flag" % id)
		flags[row["flag"]] = true
		check(GameState.flag_defaults.get(String(row["flag"])) is bool, "%s: %s is declared, so a story result can still be saved after it is set" % [id, row["flag"]])
		check(row["weapon"] == "" or load(row["weapon"]) is WeaponData, "%s: its weapon loads" % id)
		for flag: String in row["passed"]:
			check(GameState.flag_defaults.get(flag) is bool, "%s: %s is a flag the story really writes" % [id, flag])
		if not row["hint"].is_empty():
			for language in LANGUAGES:
				var hint := StoryLocale.optional_text(row["translations"], language, row["hint"])
				check(Hud._valid_hint(hint, 12.0), "%s shows a hint the HUD accepts (%s): %s" % [id, language, hint])
				check(language == "zh" or hint != row["hint"], "%s is translated to %s" % [id, language])


func _test_broken_rows() -> void:
	var path := "user://ne636-unlocks.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"unlocks": [3, {"id": "a"}, {"id": "a", "flag": "f"}, {"id": "a", "flag": "g"}, {"id": "b", "flag": "h", "weapon": "res://no.tres"}, {"id": "c", "flag": "i", "passed": 1}]}')
	file.close()
	check(Unlocks.load_rows(path, false).keys() == [&"a"], "broken rows are skipped one by one")
	check(Unlocks.load_rows("user://ne636-missing.json", false).is_empty(), "a missing table does not stop the game")
	DirAccess.remove_absolute(path)


func _test_has() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	check(Unlocks.has(&"dash") and Unlocks.has(&"block"), "a save from before the table keeps every move it had")
	check(not Unlocks.has(&"air_jump"), "the double jump still has to be earned in such a save")
	Unlocks.begin_run(false)
	for id in Unlocks.rows():
		var row := Unlocks.row_of(id)
		check(Unlocks.has(id) != row["gated"], "a new run starts without %s only when a level hands it out" % id)
		GameState.set_flag(row["flag"], true, false)
		check(Unlocks.has(id), "%s is there once its flag is set" % id)
	GameState.start_new_run(GameState.difficulties[1])
	Unlocks.begin_run(false)
	GameState.keep_weapon(load(RIFLE) as WeaponData, null)
	check(Unlocks.has(&"rifle"), "picking up a weapon records it")


func _save(flags: Dictionary, weapons: Array = []) -> Dictionary:
	GameState.start_new_run(GameState.difficulties[1])
	var loadout := {} if weapons.is_empty() else {"version": 2, "weapons": weapons, "mag": weapons.map(func(_w: String) -> int: return 1), "reserve": weapons.map(func(_w: String) -> int: return 1), "active": 0}
	var raw := RunSnapshot.capture(FIRST, {"position": [-1, -1], "health": 5, "world": {}, "loadout": loadout})
	raw["story"]["flags"].merge(flags, true)
	return RunSnapshot.prepare(raw).get("data", {})


func _test_old_saves() -> void:
	var early := _save({"ch1_dinner_done": true})
	check(Unlocks.catch_up(early).is_empty() and early["story"]["flags"].get("ability_dash") == false, "a save that has not got there is left alone")
	# 第三章的舊存檔：第一章走過的全部補回，第三章還沒走完的不提前給。
	var late := _save({"ch1_street_route_open": true, "watchdog_defeated": true, "ledger_disk_obtained": true, "ch1_disk_delivered": true, "ch2_heron_closed": true},
			["res://data/weapons/pistol.tres", RIFLE])
	var notices := Unlocks.catch_up(late)
	var flags: Dictionary = late["story"]["flags"]
	for id in [&"dash", &"melee", &"block", &"rifle", &"air_jump", &"shotgun"]:
		check(flags.get(String(Unlocks.flag_of(id))) == true, "a chapter three save has %s" % id)
	check(flags.get(String(Unlocks.flag_of(&"laser"))) == false, "a weapon the save has not reached is not handed out early")
	var weapons: Array = late["runtime"]["loadout"]["weapons"]
	check(weapons.has(BLADE) and weapons.count(RIFLE) == 1, "missing weapons come back, held ones are not doubled: %s" % [weapons])
	check(late["state"]["checkpoint_loadout"]["weapons"].has(BLADE), "going back to the checkpoint keeps the restored weapon")
	check(notices.size() == 2, "the player is told about each weapon that came back: %s" % [notices])
	check(RunSnapshot.prepare(JSON.parse_string(JSON.stringify(late))).has("data"), "the caught-up save is still a valid save")
	check(Unlocks.catch_up(late).is_empty(), "catching up happens once")
	var full := _save({"ch1_street_route_open": true}, ["res://data/weapons/pistol.tres", RIFLE, "res://data/weapons/spread.tres",
			"res://data/weapons/laser.tres", "res://data/weapons/railgun.tres", "res://data/weapons/smg.tres"])
	var before: Array = full["runtime"]["loadout"]["weapons"].duplicate()
	Unlocks.catch_up(full)
	check(full["runtime"]["loadout"]["weapons"] == before, "full weapon slots are not overwritten")


func _test_everything() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Unlocks.begin_run(true)
	for id in Unlocks.rows():
		check(Unlocks.has(id), "an open run starts with %s" % id)
		var weapon := Unlocks.weapon_of(id)
		check(weapon == null or GameState.checkpoint_loadout["weapons"].has(weapon.resource_path), "an open run starts holding %s" % id)
	check(Unlocks.has_page(&"weapons") and Unlocks.has_page(&"status"), "every bag page is there")


## 還沒拿到時按下去：不動作、有一小下反應、不跳字；拿到的那一刻就能用。
func _test_moves() -> void:
	for id in [&"dash", &"melee", &"block"]:
		Unlocks.row_of(id)["gated"] = true
	var level := await start_level(PropsSuite.level_data())
	Unlocks.begin_run(false)
	var player := level.player
	await physics_frames(20)
	check(not Hud.controls_hint().contains("格擋") and Hud.controls_hint().contains("射擊"), "the controls list only names moves the player has: %s" % Hud.controls_hint())
	check(not Unlocks.knows("{block} 舉盾") and Unlocks.knows("{jump} 跳"), "a sign about a missing move stays away")
	for action: StringName in [&"dash", &"melee", &"block"]:
		player._dry_fire_left = 0.0
		Input.action_press(action)
		await physics_frames(3)
		check(player.state == Player.State.NORMAL and not player.is_blocking and not player.melee.is_active(), "%s does nothing before it is found" % action)
		check(player._dry_fire_left > 0.0, "%s answers with a small motion and an empty click" % action)
		Input.action_release(action)
		await physics_frames(3)
	GameState.set_flag(&"ability_dash")
	check(level.hud._hint_template.contains("{dash}"), "the slide is explained the moment it is found")
	player._try_dash(1.0)
	check(player.state == Player.State.DASH, "the slide works right away")
	await physics_frames(40)
	GameState.set_flag(&"ability_block")
	Input.action_press(&"block")
	await physics_frames(3)
	check(player.is_blocking, "blocking works once the forearm plate is found")
	Input.action_release(&"block")
	await physics_frames(3)
	var brute := level._create_enemy(load("res://data/enemies/collector_brute.tres") as EnemyData)
	brute.position = player.global_position + Vector2(90, 0)
	level._entities.add_child(brute)
	await physics_frames(2)
	Story.restore_progress([])
	Story.auto_skip = false
	brute.health.take_damage(DamageInfo.create(999, Combat.Team.PLAYER, &"test"))
	await physics_frames(4)
	check(level._bubble_anchor("blade_collector") == brute and Story.bubbles_showing(), "the man who falls complains about his blade from where he lies")
	check(not level.get_tree().paused and not GameplayLock.is_locked(), "his line does not stop her")
	Story.auto_skip = true
	var drops := level.get_tree().get_nodes_in_group(Enemy.UNLOCK_DROP)
	check(drops.size() == 1 and (drops[0] as WeaponPickup).weapon.resource_path == BLADE, "the first collector with a blade drops it")
	if not drops.is_empty():
		(drops[0] as WeaponPickup)._apply(player)
	check(Unlocks.has(&"melee") and player.holds_melee_weapon() and Unlocks.drop_of(&"collector_brute") == &"", "picking the blade up is enough, and it drops once")
	Input.action_press(&"melee")
	await physics_frames(3)
	check(player.melee.is_active(), "the blade swings")
	Input.action_release(&"melee")
	await end_level(level)
	Unlocks._loaded = false


## 背包的分頁跟著拿到的東西長出來，左右切換跳過還沒有的。
func _test_bag_pages() -> void:
	for id in [&"melee", &"mods", &"implants"]:
		Unlocks.row_of(id)["gated"] = true
	var level := await start_level(PropsSuite.level_data())
	Unlocks.begin_run(false)
	var bag := level._inventory
	bag.open()
	await frames(2)
	check(_open_pages(bag) == ["StatusPage"] or _open_pages(bag) == ["StoryItemsPage", "StatusPage"], "a new bag only has what she carries: %s" % [_open_pages(bag)])
	check(bag._page_open(bag._current), "the bag opens on a page that is there")
	bag.close()
	await frames(2)
	level.player.consumables.add(ConsumableBag.catalog()[0])
	bag.open()
	await frames(2)
	check(_open_pages(bag).has("ConsumablesPage") and not _open_pages(bag).has("WeaponsPage"), "the first supply brings its page")
	bag.select_tab(bag.page_index(StatusPage))
	bag._step_tab(1)
	check(bag._current == bag.page_index(ConsumablesPage), "switching pages skips the ones that are not there")
	bag.close()
	await frames(2)
	GameState.keep_weapon(load(RIFLE) as WeaponData, null)
	bag.open()
	await frames(2)
	check(_open_pages(bag).has("WeaponsPage"), "the first new weapon brings the weapon page")
	bag.close()
	await end_level(level)
	Unlocks._loaded = false  # 重讀資料表，還原上面改過的 gated


func _open_pages(bag: InventoryScreen) -> Array:
	var names := []
	for i in bag._pages.size():
		check(bag._tab_buttons[i].visible == bag._page_open(i), "the category list matches the pages")
		if bag._page_open(i):
			names.append(String((bag._pages[i].get_script() as Script).get_global_name()))
	return names


## 序章的訓練站：沒學到的動作不擋路；學到的照樣要練。
func _test_training() -> void:
	var level := await start_level(PropsSuite.level_data())
	Unlocks.begin_run(false)
	for id in [&"dash", &"melee", &"block"]:
		Unlocks.row_of(id)["gated"] = true
	GameState.set_flag(&"ability_dash", true, false)
	var stations: Array[TrainingStation] = []
	for file in ["ch1_training_dummy", "ch1_training_trainer", "ch1_training_dash"]:
		var station := TrainingStation.new()
		station.data = load("res://data/props/%s.tres" % file) as TrainingData
		station.position = level.player.position + Vector2(300, 0)
		level._entities.add_child(station)
		stations.append(station)
	await physics_frames(20)
	check(not GameState.has_flag(&"ch1_prologue_melee_done"), "a station still waits for the one before it")
	GameState.set_flag(&"ch1_prologue_trainer_reached", true, false)
	await physics_frames(40)
	check(GameState.has_flag(&"ch1_prologue_melee_done") and GameState.has_flag(&"ch1_prologue_guard_done"), "the dummy and the trainer do not hold her up before she has the moves")
	check(stations[2].is_active() and not GameState.has_flag(&"ch1_prologue_dash_done"), "a move she has is still practised")
	check(not Story.was_seen(&"ch1_p04_melee"), "nothing is said about practice that did not happen")
	await end_level(level)
	Unlocks._loaded = false


## 「一開始就全部都有」玩完一次才出現；F5 的開關兩邊都切得動。
func _test_menu_option() -> void:
	var real := WatchedScenes.path
	WatchedScenes.path = "user://ne636-watched.cfg"
	DirAccess.remove_absolute(WatchedScenes.path)
	for finished in [false, true]:
		if finished:
			WatchedScenes.mark(Unlocks.FINISHED_ONCE)
		var menu := MainMenu.new()
		runner.add_child(menu)
		await frames(3)
		check((menu._everything_toggle != null) == finished, "the option shows only after one playthrough (%s)" % finished)
		if finished:
			menu._open_difficulty()
			await frames(2)
			menu._everything_toggle.button_pressed = true
			check(menu.everything, "turning the option on is what the new run gets")
			check(not menu._everything_toggle.get_global_rect().intersects(menu._difficulty_legend.get_global_rect()), "the option does not cover the key legend")
		menu.queue_free()
		await frames(2)
	DirAccess.remove_absolute(WatchedScenes.path)
	WatchedScenes.path = real
	GameState.start_new_run(GameState.difficulties[1])
	Unlocks.begin_run(true)
	var level := await spawn_level(PropsSuite.level_data())
	check(level.player.loadout.find_slot(&"melee_blade") >= 0 and level.player.loadout.active_weapon() != null, "an open run really starts with the weapons in hand")
	DevMenu._build()
	Unlocks.row_of(&"railgun")["gated"] = true
	GameState.set_flag(Unlocks.flag_of(&"railgun"), false, false)
	DevMenu.toggle_unlocks()
	check(not Unlocks.has(&"railgun"), "the F5 switch goes back to step by step")
	DevMenu.toggle_unlocks()
	check(Unlocks.has(&"railgun"), "and to everything")
	await end_level(level)
