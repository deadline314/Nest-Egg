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
	GameState.start_new_run(GameState.difficulties[1])
	GameState.world_flags = saved


func _test_table() -> void:
	var rows := Unlocks.rows()
	check(rows.size() >= 5, "the unlock table loads (%d rows)" % rows.size())
	check(GameState.flag_defaults.get(String(Unlocks.MODE_FLAG)) is String, "how this run unlocks things is declared, so a new game can save story results")
	var flags := {}
	for id in rows:
		var row := rows[id]
		check(not flags.has(row["flag"]), "%s has its own flag" % id)
		flags[row["flag"]] = true
		check(GameState.flag_defaults.get(String(row["flag"])) is bool, "%s: %s is declared, so a story result can still be saved after it is set" % [id, row["flag"]])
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
