extends Node
## 過場舞台的雨（BG-107）：每個有雨的舞台在預設鏡頭下拍連續 4 格與正中央放大，修前修後用同一支工具。
## 過場播放時遊戲樹是暫停的：這支工具也先暫停整棵樹（舞台本身照常處理），確認雨在暫停中照常下。
## 如果有演員可放，另外放一個凜在舞台的地面線上，看遠、中層是不是在她後面。
## 用法（原生 Forward+）：godot --path . res://tools/stage_rain_capture.tscn -- --out=<絕對資料夾> [--tag=after] [--only=舞台 id]
const ViewportCapture := preload("res://tools/viewport_capture.gd")
const FRAMES := 4


func _ready() -> void:
	var out := ""
	var tag := "after"
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		push_error("[stage_rain_capture] 需要 --out= 與原生視窗")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	add_child(LightKit.create_environment())
	var ids: Array[StringName] = []
	for id in StageLibrary.ids():
		var def := StageLibrary.definition(id)
		for layer: Variant in def.get("layers", []):
			if layer is Dictionary and (layer as Dictionary).get("kind") == "rain" and not (layer as Dictionary).has("area"):
				ids.append(id)
				break
	for id in ids:
		if not only.is_empty() and String(id) != only:
			continue
		await _shoot(id, out, tag)
	get_tree().quit()


func _shoot(id: StringName, out: String, tag: String) -> void:
	var stage := StageLibrary.build(id)
	var def := StageLibrary.definition(id)
	var ambient := CanvasModulate.new()
	ambient.color = Color(str(def.get("ambient", "#ffffff")))
	add_child(ambient)
	stage.scale = Vector2.ONE * stage.default_camera_zoom
	stage.position = Vector2(320, 180) - stage.default_camera_pos * stage.default_camera_zoom
	stage.apply_parallax(stage.default_camera_pos)
	add_child(stage)
	get_tree().paused = true
	for i in 45:
		await get_tree().process_frame
	var images: Array[Image] = []
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		images.append(get_viewport().get_texture().get_image())
	get_tree().paused = false
	for i in images.size():
		ViewportCapture.encode(images[i], get_viewport().use_hdr_2d).save_png(out.path_join("BG-107-%s-%s-%d.png" % [id, tag, i]))
	var size := images[0].get_size()
	var crop := images[0].get_region(Rect2i(size / 4, size / 2))
	crop.resize(crop.get_width() * 2, crop.get_height() * 2, Image.INTERPOLATE_NEAREST)
	ViewportCapture.encode(crop, get_viewport().use_hdr_2d).save_png(out.path_join("BG-107-%s-%s-zoom.png" % [id, tag]))
	print("STAGE_RAIN %s %s saved" % [id, tag])
	# 舞台的閃電（BG-102 的同一套曲線，只亮天空層）：序章港區拍 5 個時刻。修前的舞台閃電是全畫面白色疊層，這支工具重現不了，只拍修後。
	if id == &"rainy_harbor" and tag == "after" and stage.has_method(&"set_lightning"):
		var bolt := LightningBolt.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		bolt.plan(rng, LightningBolt.Kind.FAR, false)
		bolt.set_distance(1.0)
		var moments := [bolt._pulse_start[0] * 0.8, bolt._pulse_start[0] + 0.02, bolt._pulse_end[0] + 0.03, bolt._glow_start + 0.05, bolt._glow_start + (bolt.duration - bolt._glow_start) * 0.6]
		for i in moments.size():
			stage.set_lightning(bolt.level_at(float(moments[i])) * bolt.strength, bolt.sky_x)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			ViewportCapture.image(get_viewport()).save_png(out.path_join("BG-107-lightning-%d.png" % i))
		stage.set_lightning(0.0, 0.5)
	stage.queue_free()
	ambient.queue_free()
	for i in 3:
		await get_tree().process_frame
