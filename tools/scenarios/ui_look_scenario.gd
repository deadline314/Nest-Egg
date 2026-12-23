extends ScenarioBase
## 選單樣式的短片與截圖（NE-611）：暫停、背包、選擇難度，每個都有打開、換選項、換分頁、確認。
## 樣式用 --ui-look=<data/ui/ui_style.json 的 looks 名稱> 換；不加就是目前的樣式。
## 錄影：godot --path . --write-movie <檔.avi> --fixed-fps 60 --resolution 1280x720 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=ui_look --ui-look=neon
## 每段開始時印出 UI_LOOK <名稱> <第幾格>，剪片時從第一段的格數開始。加 --calm 看「減少閃爍」開啟的樣子。
## 加 --measure 不錄影，只量選單開著時每格的顯示卡時間（高、低光影品質各一次）。

const LEVEL := "res://data/levels/ch1_street.tres"


func run() -> void:
	var original := preload("res://tools/scenarios/ui_clutter_scenario.gd").isolate_settings("user://ui-audit-settings.cfg")
	if "--calm" in OS.get_cmdline_user_args():
		Settings.set_reduce_flashes(true)
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	level._next_story_trigger = level._layout.story_triggers.size()
	await clear_enemies()
	player.loadout.equip(load("res://data/weapons/spread.tres"))
	Progression.credits = 420
	await wait(6.0)
	if "--measure" in OS.get_cmdline_user_args():
		await _measure()
		await finish()
		Settings.use_storage(original)
		return
	await _pause()
	await _bag()
	level.queue_free()
	await settle(4)
	await _difficulty()
	_mark("end")
	await finish()
	Settings.use_storage(original)


func _mark(section: String) -> void:
	print("UI_LOOK %s %d" % [section, Engine.get_frames_drawn()])


func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for quality: int in [LightQuality.Tier.HIGH, LightQuality.Tier.LOW]:
		Settings.set_light_quality(quality)
		for page: Node in [level._pause_menu, level._inventory]:
			page.call(&"open")
			await wait(1.0)
			var gpu: Array[float] = []
			for i in 600:
				await get_tree().process_frame
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			gpu.sort()
			print("UI_COST quality=%d %s gpu %.3f/%.3f ms" % [quality, page.name, gpu[300], gpu[570]])
			page.call(&"close")
			await wait(0.3)


func _pause() -> void:
	_mark("pause")
	await wait(0.25)
	level._pause_menu.open()
	await wait(0.95)
	for action: StringName in [&"ui_down", &"ui_down", &"ui_down"]:
		await _tap(action)
		await wait(0.32)
	capture("look_pause")
	await _tap(&"ui_accept")
	await wait(0.75)
	await _tap(&"inventory_next_tab")
	await wait(0.6)
	await _tap(&"ui_cancel")
	await wait(0.35)
	level._pause_menu.close()
	await wait(0.15)


func _bag() -> void:
	_mark("bag")
	var bag: InventoryScreen = level._inventory
	bag.open()
	await wait(0.9)
	await _tap(&"ui_down")
	await wait(0.4)
	await _tap(&"inventory_next_tab")
	await wait(0.7)
	await _tap(&"ui_down")
	await wait(0.4)
	capture("look_bag")
	await _tap(&"ui_accept")
	await wait(0.8)
	await _tap(&"inventory_next_tab")
	await wait(0.8)
	bag.close()
	await wait(0.2)


func _difficulty() -> void:
	var menu := MainMenu.new()
	add_child(menu)
	await wait(0.4)
	_mark("difficulty")
	await _tap(&"ui_accept")
	await wait(0.9)
	await _tap(&"ui_right")
	await wait(0.45)
	await _tap(&"ui_left")
	await wait(0.45)
	capture("look_difficulty")
	await _tap(&"ui_accept")
	await wait(0.5)
	await _tap(&"ui_down")
	await wait(0.35)
	await _tap(&"ui_accept")
	await wait(0.8)
	menu.queue_free()
	await settle(2)


## 送出真的輸入事件（Input.action_press 只改按住狀態，介面收不到）。
func _tap(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await settle(1)
