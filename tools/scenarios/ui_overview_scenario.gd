extends ScenarioBase
## 一次拍完所有選單（NE-611），看一套樣式是不是到處都一樣：暫停、背包、改裝、地圖、設定、商店、死亡、存檔，再加任務、圖鑑、結算、難度。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=ui_overview --ui-look=duet [--calm] [--low] [--big] [--language=en]
## --calm 是「減少閃爍」開啟，--low 是低光影品質，--big 是文字放到最大。

const LEVEL := "res://data/levels/ch1_street.tres"


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	var arguments := OS.get_cmdline_user_args()
	Settings.set_reduce_flashes("--calm" in arguments)
	if "--low" in arguments:
		Settings.set_light_quality(LightQuality.Tier.LOW)
	Settings.set_ui_text_scale(1.2 if "--big" in arguments else 1.0)
	for argument in arguments:
		if argument.begins_with("--language="):
			Story.set_language(argument.trim_prefix("--language="))
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for flag: StringName in [&"ch1_prologue_exit", &"ch1_dinner_done", &"ch1_heard_brief"]:
		GameState.set_flag(flag)
	GameState.pending_portal = &"street_home"
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	player.loadout.equip(load("res://data/weapons/spread.tres"))
	Progression.credits = 420
	await wait(4.0)
	await _pause_pages()
	await _bag_pages()
	await _shop()
	await _prompts()
	var death := DeathScreen.new()
	death.setup(DefeatCodex.unlock(&"grunt_shot", Story.language), true)
	await _shot(death, "death", 1.2)
	level.queue_free()
	await settle(4)
	var victory := VictoryScreen.new()
	victory.chapter = &"ch1_kasa"
	await _shot(victory, "victory", 2.6)
	await _title()
	await finish()
	Settings.use_storage(original)


func _pause_pages() -> void:
	var pause: PauseMenu = level._pause_menu
	pause.open()
	await wait(0.9)
	capture("pause")
	for page: String in ["quests", "region", "world"]:
		pause._open_navigation(page)
		await wait(0.8)
		capture(page)
		pause._navigation.go_back()
		await wait(0.2)
	pause._open_settings()
	var pages := pause._settings._tabs.get_tab_count()
	for i in pages:
		await wait(0.6)
		capture("settings_%d" % i)
		if i < pages - 1:
			pause._settings._tabs.current_tab = i + 1
	pause._settings.close()
	await wait(0.2)
	var codex := CodexScreen.new()
	await _shot(codex, "codex", 0.8, pause._root)
	pause.close()
	await wait(0.2)


func _bag_pages() -> void:
	var bag: InventoryScreen = level._inventory
	bag.open()
	for i in bag._pages.size():
		await wait(0.9)
		capture("bag_%d" % i)
		if i < bag._pages.size() - 1:
			bag.select_tab(i + 1)
	bag.close()
	await wait(0.3)


func _shop() -> void:
	var station := ShopStation.new()
	station.configure(load("res://data/shops/supply.tres"), Vector2i(player.global_position / 16.0))
	station.position = player.global_position
	level._entities.add_child(station)
	await wait(0.3)
	station._open()
	await wait(0.9)
	capture("shop")
	station._screen.close()
	await wait(0.3)
	station.queue_free()


func _prompts() -> void:
	for id: String in ["destination_save", "radio_save", "controller_recovery", "run_overwrite"]:
		await _shot((load("res://ui/%s_prompt.gd" % id) as GDScript).new(), id, 0.7, null, "save_" if id != "controller_recovery" else "")


func _title() -> void:
	var menu := MainMenu.new()
	add_child(menu)
	await wait(1.6)
	capture("menu")
	menu._show_page(menu._difficulty_page)
	menu._cards[1].grab_focus()
	await wait(0.7)
	capture("difficulty")
	menu.queue_free()
	await settle(2)


## 開一頁、等它進場完、拍下來、收掉。
func _shot(page: Node, title: String, seconds: float, host: Node = null, prefix := "") -> void:
	var layer: Node = host
	if layer == null:
		layer = CanvasLayer.new()
		(layer as CanvasLayer).layer = UiLayers.DEATH
		add_child(layer)
	layer.add_child(page)
	await wait(seconds)
	capture(prefix + title)
	page.queue_free()
	if host == null:
		layer.queue_free()
	await wait(0.2)
