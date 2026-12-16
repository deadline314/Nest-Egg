class_name WindowRainScenario
extends WetGroundScenario
## 窗上的雨（BG-108，原生 Forward+）：沿用濕地面的固定鏡頭與固定雨時鐘，鏡頭對準室內的雨窗，主角站在窗下。
## 修前＝同一格把窗上的雨關掉（修前的程式在窗上什麼都不畫，畫面其他部分相同）。
## 每區存連續 4 格、窗的放大 2 倍，修後另外存一格閃電主閃時的窗（遊戲暫停中拍）。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=window_rain [--tag=before]

const WINDOWS := [["ch4_ward_lamp_bay", &"nursing_ward__rain_window_wide"], ["ch2_ledger_office", &"ch2_medic_transport__vent_window"]]


func run() -> void:
	prefix = "BG-108"
	var tag := "after"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for spot: Array in WINDOWS:
		await _shoot(str(spot[0]), tag, spot[1])
		await finish()
	print("WINDOW_RAIN failures=%d" % failures)


func _prepare(_level: Level, prop: Node2D, tag: String) -> void:
	var window := prop.get_node_or_null(^"WindowRain") as CanvasItem
	if window == null:
		failures += 1
		push_error("[WindowRainScenario] %s 沒有掛窗上的雨" % prop.name)
	elif tag == "before":
		window.visible = false


func _after(images: Array[Image], prop: Node2D, id: String, tag: String) -> void:
	var window := prop.get_node_or_null(^"WindowRain") as Node2D
	if window == null:
		return
	var viewport := get_viewport()
	var to_screen := viewport.get_final_transform() * viewport.get_canvas_transform()
	var glass: Vector2 = window.get(&"size")
	var a := to_screen * (window.global_position - Vector2(12, 12))
	var b := to_screen * (window.global_position + glass + Vector2(12, 12))
	var crop := Rect2i(Vector2i(a), Vector2i(b - a)).intersection(Rect2i(Vector2i.ZERO, images[0].get_size()))
	for index in [0, images.size() - 1]:
		var zoom := images[index].get_region(crop)
		zoom.resize(crop.size.x * 2, crop.size.y * 2, Image.INTERPOLATE_NEAREST)
		_save(zoom, "%s-%s-%s-window-%d" % [prefix, id, tag, index])
	if tag != "after":
		return
	# 閃電主閃那一刻，遊戲暫停中（暫停選單）：窗外亮、窗上的雨停在原處。
	get_tree().paused = true
	WindowRain.set_level_flash(0.9)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var lit := viewport.get_texture().get_image().get_region(crop)
	lit.resize(crop.size.x * 2, crop.size.y * 2, Image.INTERPOLATE_NEAREST)
	_save(lit, "%s-%s-after-window-flash" % [prefix, id])
	WindowRain.set_level_flash(0.0)
	get_tree().paused = false
