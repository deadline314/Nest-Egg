class_name TitleScreenScenario
extends ScenarioBase
## 標題畫面（NE-674）：從 Main 開啟主選單，照玩家的操作按新遊戲、選難度、出發，一直到開場的屋頂出現。
##   預設約 20 秒，給錄影用　--stills：改拍中、日、英三種語言的選單與難度頁、當過湯票的櫥窗、減少動態、推到底的樣子
##   --cost：量標題畫面一格要多少顯示卡與處理器時間（要用真的顯示卡跑）
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=title_screen [--stills|--cost]

func run() -> void:
	Settings.use_storage("user://title_screen_settings.cfg")  # 不改使用者自己的設定檔
	Settings.set_reduce_ui_motion(false)
	Story.auto_skip = false
	if OS.get_cmdline_user_args().has("--stills"):
		await _stills()
	elif OS.get_cmdline_user_args().has("--cost"):
		await _cost()
	else:
		await _play()
	await finish()


func _play() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set("_run_store", RunSaveStore.new("user://title_screen/slot.json"))
	add_child(main)
	for i in 600:
		if main.get("_screen") is MainMenu:
			break
		await settle(1)
	var menu := main.get("_screen") as MainMenu
	if menu == null:
		failures += 1
		push_error("[TitleScreen] Main 沒有開出主選單")
		return
	# 不等隨機間隔：先讓凜抬頭看一次，再讓老K低頭。
	menu._scene._rest = 1.2
	menu._scene._next_act = &"look"
	await wait(7.0)
	menu._scene._rest = 0.0
	menu._scene._next_act = &"hand"
	await wait(4.0)
	menu._start_button.pressed.emit()
	await wait(2.2)
	menu._confirm_button.pressed.emit()
	await wait(6.0)


func _stills() -> void:
	var language := Story.language
	for id: String in ["zh", "ja", "en"]:
		Story.set_language(id)
		var menu := await _menu({})
		capture("menu_%s" % id)
		menu._open_difficulty()
		await wait(0.4)
		capture("difficulty_%s" % id)
		await _close(menu)
	Story.set_language(language)
	var pawned := await _menu({"ch1_ticket_pawned": true})
	pawned._scene._next_act = &"look"
	pawned._scene._rest = 0.0
	await wait(1.6)
	capture("window_pawned_looking_up")
	pawned._ui.visible = false
	pawned._scene.push(1.0)
	await wait(0.3)
	capture("pushed_in")
	await _close(pawned)
	Settings.set_reduce_ui_motion(true)
	var still := await _menu({})
	capture("reduced_motion")
	await _close(still)
	Settings.set_reduce_ui_motion(false)


func _cost() -> void:
	const FRAMES := 300
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var menu := await _menu({})
	for shown: bool in [true, false]:   # 第二輪把街景藏起來，差的就是街景的份
		menu._scene.visible = shown
		await wait(0.5)
		var gpu := 0.0
		var cpu := 0.0
		for i in FRAMES:
			await settle(1)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(view)
		print("TITLE_COST scene=%s size=%s gpu=%.3fms cpu=%.3fms draws=%d" % [shown, get_viewport().get_visible_rect().size, gpu / FRAMES, cpu / FRAMES,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	await _close(menu)


func _menu(flags: Dictionary) -> MainMenu:
	var menu := MainMenu.new()
	menu.continue_available = true
	menu.continue_level = "res://data/levels/ch1_street.tres"
	menu.progress_flags = flags
	add_child(menu)
	await wait(1.2)
	return menu


func _close(menu: MainMenu) -> void:
	menu.queue_free()
	await settle(3)
