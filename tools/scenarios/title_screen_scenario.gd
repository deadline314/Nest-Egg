class_name TitleScreenScenario
extends ScenarioBase
## 主選單（NE-674）：從 Main 開啟，照順序看到凜的動作、貨船、巡邏艇，最後按「繼續」跳下屋頂進遊戲。
##   預設約 63 秒，給錄影用　--stills：中、日、英三種語言的選單與難度頁、減少動態、低畫質、貨船擋光、探照燈
##   --poses：鏡頭推到凜身上，每個動作拍幾格　--cost：一格要多少顯示卡與處理器時間（要用真的顯示卡跑）
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=title_screen [--stills|--poses|--cost]

const RUN := "user://title_screen/slot.json"
## 影片的順序：第幾秒、做什麼。
const PLAN := [[1.0, &"ship", &"freighter"], [2.6, &"act", &"check"], [27.0, &"act", &"crouch"], [38.0, &"act", &"pocket"], [44.0, &"focus", 1], [44.6, &"focus", 2], [45.6, &"focus", 0],
	[47.5, &"ship", &"patrol"], [53.0, &"act", &"shoulder"], [57.5, &"end", 0]]
const POSES := {
	&"pocket": [0.45, 0.75, 1.0, 1.2, 1.4, 1.65, 1.9, 2.6, 5.0, 9.4, 9.8, 10.1, 10.4, 10.7, 11.2], &"shoulder": [0.2, 0.45, 0.7, 1.1, 2.6, 6.0, 8.6, 8.9], &"crouch": [0.5, 0.9, 1.5, 3.0, 7.2, 9.3, 10.0],
	&"check": [0.3, 0.8, 1.8, 2.9, 3.5, 3.9, 4.3, 5.2, 5.5, 6.2], &"look_up": [0.8, 3.0, 10.0], &"look_away": [0.15, 0.25, 0.4, 0.9, 1.9],
}


func run() -> void:
	Settings.use_storage("user://title_screen_settings.cfg")  # 不改使用者自己的設定檔
	Settings.set_reduce_ui_motion(false)
	Story.auto_skip = false
	seed(674)
	var args := OS.get_cmdline_user_args()
	if args.has("--stills"):
		await _stills()
	elif args.has("--poses"):
		await _poses()
	elif args.has("--cost"):
		await _cost()
	else:
		await _play()
	await finish()


func _play() -> void:
	# 先放一份存檔，主選單才有「繼續」
	GameState.start_new_run(GameState.difficulties[1])
	var store := RunSaveStore.new(RUN)
	store.write(RunSnapshot.capture("res://data/levels/ch1_pawnshop.tres", {"health": 6, "position": [100, 160]}), true)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set("_run_store", RunSaveStore.new(RUN))
	add_child(main)
	for i in 600:
		if main.get("_screen") is MainMenu:
			break
		await settle(1)
	var menu := main.get("_screen") as MainMenu
	if menu == null or menu._continue_button == null:
		failures += 1
		push_error("[TitleScreen] Main 沒有開出有「繼續」的主選單")
		return
	var scene := menu._scene
	scene.rin.wait(100.0)
	scene.traffic.wait = 200.0
	scene.details.next_flock = 38.0
	var clock := 0.0
	for step: Array in PLAN:
		await wait(float(step[0]) - clock)
		clock = float(step[0])
		match step[1]:
			&"ship":
				scene.traffic.launch(step[2])
			&"act":
				while not scene.rin.is_free():
					await wait(0.1)
					clock += 0.1
				scene.rin.play(step[2])
			&"focus":
				(menu._tags[step[2]] as Control).grab_focus()
	menu._continue_button.pressed.emit()
	await wait(6.0)


func _stills() -> void:
	var language := Story.language
	for id: String in ["zh", "ja", "en"]:
		Story.set_language(id)
		var menu := await _menu()
		capture("menu_%s" % id)
		menu._open_difficulty()
		await wait(0.4)
		capture("difficulty_%s" % id)
		await _close(menu)
	Story.set_language(language)
	var under := await _menu()
	under._scene.traffic.launch(&"freighter")
	for i in 7:
		await wait(2.0)
		capture("freighter_%d" % i)
	under._scene.traffic._done()
	await wait(1.5)
	under._scene.traffic.launch(&"patrol")
	for i in 7:
		await wait(0.95)
		capture("patrol_%d" % i)
	await _close(under)
	Settings.set_reduce_ui_motion(true)
	var still := await _menu()
	capture("reduced_motion")
	await _close(still)
	Settings.set_reduce_ui_motion(false)
	Settings.set_light_quality(LightQuality.Tier.LOW)
	var low := await _menu()
	capture("low_quality")
	await _close(low)


func _poses() -> void:
	var menu := await _menu()
	var scene := menu._scene
	menu._ui.visible = false
	scene.rin.wait(100.0)
	scene.traffic.wait = 1000.0
	scene.camera.zoom = Vector2.ONE * 4.2
	scene.camera.position = scene.rin.home - Vector2(0.0, 30.0)
	await wait(1.2)
	capture("stand")
	for id: StringName in POSES:
		scene.rin.play(id)
		var clock := 0.0
		for at: float in POSES[id]:
			await wait(at - clock)
			clock = at
			capture("%s_%03d" % [id, roundi(at * 100.0)])
		while not scene.rin.is_free():
			await wait(0.1)
	scene.camera.zoom = Vector2.ONE * 2.6
	scene.depart()
	for i in 26:
		await wait(0.1)
		capture("leave_%02d" % i)
	await _close(menu)


func _cost() -> void:
	const FRAMES := 300
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var menu := await _menu()
	menu._scene.traffic.launch(&"freighter")
	await wait(9.0)
	for shown: bool in [true, false]:   # 第二輪把景藏起來，差的就是景的份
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


func _menu() -> MainMenu:
	var menu := MainMenu.new()
	menu.continue_available = true
	menu.continue_level = "res://data/levels/ch1_street.tres"
	add_child(menu)
	await wait(2.4)
	return menu


func _close(menu: MainMenu) -> void:
	menu.queue_free()
	await settle(3)
