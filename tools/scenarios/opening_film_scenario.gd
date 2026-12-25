class_name OpeningFilmScenario
extends ScenarioBase
## 開場動畫（ST-89）：拍幾格，或照固定格率整支播一遍給錄影用。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=opening_film --at=0.5,3,7.2 [--film=notebook] [--lang=ja]
##   錄影：不寫 --at，外面加 --write-movie <檔案.avi> --fixed-fps 60；--from=秒 --to=秒 只錄一段；開始和結束是第幾格會印出來，前後多的格子要剪掉。
##   量成本：--cost，照真的速度播，逐鏡印出顯示卡時間的中位數與最長的一格，加 --low 量低階畫質；上限看 data/release/render_budget.json（要用真的顯示卡跑）。


func run() -> void:
	var language := argument("lang")
	if not language.is_empty():
		Story.language = language
	if OS.get_cmdline_user_args().has("--low"):
		Settings.use_storage("user://opening_film_cost.cfg")   # 不改玩家自己的設定
		Settings.set_light_quality(LightQuality.Tier.LOW)
	var stage := CanvasLayer.new()
	stage.layer = 100
	add_child(stage)
	var id := argument("film")
	var film := Film.open(id if not id.is_empty() else "opening")
	film.scale = Vector2.ONE * (get_viewport().get_visible_rect().size.x / FilmShot.FRAME.x)
	stage.add_child(film)
	var at := argument("at")
	if not at.is_empty():
		for t in at.split_floats(","):
			film.show_at(t)
			await settle(2)
			capture("film_%05.2f" % t)
		return
	if OS.get_cmdline_user_args().has("--cost"):
		await _cost(film)
		return
	var t := float(argument("from"))
	var to := argument("to")
	var until := float(to) if not to.is_empty() else film.length()
	print("FILM_FRAMES from ", Engine.get_frames_drawn())
	while t < until:
		film.show_at(t)
		await get_tree().process_frame
		t += get_process_delta_time()
	print("FILM_FRAMES to ", Engine.get_frames_drawn())


func _cost(film: Film) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	film.visible = false
	await _cost_of(film, "（什麼都沒畫）", 0.0, 1.0)
	film.visible = true
	var start := 0.0
	for shot: Dictionary in film.shots:
		await _cost_of(film, shot["id"], start, float(shot["seconds"]))
		start += float(shot["seconds"])


func _cost_of(film: Film, label: String, start: float, seconds: float) -> void:
	var view := get_viewport().get_viewport_rid()
	var gpu: Array[float] = []
	var longest := 0.0
	var stuck := 0.0
	var t := 0.0
	while t < seconds:
		film.show_at(start + t)
		await get_tree().process_frame
		t += get_process_delta_time()
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
		if get_process_delta_time() * 1000.0 > longest:
			longest = get_process_delta_time() * 1000.0
			stuck = t
	gpu.sort()
	print("FILM_COST %s GPU %.3f ms (p95 %.3f) longest frame %.1f ms at %.2f s" % [label, gpu[gpu.size() / 2], gpu[int(gpu.size() * 0.95)], longest, stuck])


static func argument(id: String) -> String:
	for raw in OS.get_cmdline_user_args():
		if raw.begins_with("--%s=" % id):
			return raw.get_slice("=", 1)
	return ""
