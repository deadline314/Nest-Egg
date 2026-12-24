class_name UnlocksScenario
extends ScenarioBase
## 功能照進度開放（NE-636）：新遊戲頁「一開始就全部都有」、剛開始的背包、拿到第一把新武器後的背包。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=unlocks


func run() -> void:
	WatchedScenes.path = "user://ne636-shot.cfg"
	WatchedScenes.mark(Unlocks.FINISHED_ONCE)
	var menu := MainMenu.new()
	add_child(menu)
	await settle(30)
	menu._open_difficulty()
	await settle(60)
	menu._everything_toggle.button_pressed = true
	await settle(20)
	capture("NE-636-new-game")
	menu.queue_free()
	DirAccess.remove_absolute(WatchedScenes.path)
	await settle(10)
	GameState.start_new_run(GameState.difficulties[1])
	Unlocks.begin_run(false)
	for id in [&"dash", &"melee", &"block", &"mods", &"implants"]:
		Unlocks.row_of(id)["gated"] = true
	Story.auto_skip = true
	level = Level.new()
	level.configure(load("res://data/levels/ch1_street.tres") as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	await _bag("NE-636-bag-start")
	player.consumables.add(ConsumableBag.catalog()[0])
	GameState.keep_weapon(Unlocks.weapon_of(&"melee"), player.loadout.weapon_in(Loadout.PRIMARY))
	player.loadout.equip(Unlocks.weapon_of(&"melee"))
	await _bag("NE-636-bag-later")
	await finish()


func _bag(name_: String) -> void:
	level._inventory.open()
	await settle(60)
	capture(name_)
	level._inventory.close()
	await settle(20)
