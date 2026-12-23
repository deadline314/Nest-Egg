class_name StagePlateScenario
extends ScenarioBase
## 照過場的背景（StagePlates）：開那一區，藏起人、雨、介面與擺設本體（光和影子留著），把 rect 那一塊照下來存成舞台的圖，並更新指紋。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --size=3840x2160 --scenario=stage_plate（過場近景會放大到 2.2 倍以上，照小了牆會比人糊）

const WEBP_QUALITY := 0.93
## 屋頂信標照格子明滅，照相時會剛好只亮一半：照的時候讓它一直亮。
const BEACON_BLINK := "step(0.0, sin(TIME * beacon_rate * 6.2831 + h * 20.0))"


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	var quality := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.HIGH)   # 中、低檔的關卡畫在另一層小畫面上，照下來會是空白
	var windows := LightKit.window_life_material().shader
	_expect_blink(windows.code.contains(BEACON_BLINK))
	windows.code = windows.code.replace(BEACON_BLINK, "1.0")
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StagePlates.DATA_PATH))
	for id: String in file["plates"]:
		await _shoot(id, file["plates"][id])
	var out := FileAccess.open(StagePlates.DATA_PATH, FileAccess.WRITE)
	out.store_string(JSON.stringify(file, " ", false).replace(".0,", ",").replace(".0\n", "\n") + "\n")
	out.close()
	Settings.set_light_quality(quality)
	print("STAGE_PLATE failures=%d" % failures)


func _shoot(id: String, entry: Dictionary) -> void:
	var data := load("res://data/levels/%s.tres" % entry["level"]) as LevelData
	if entry.get("source") == StagePlates.fingerprint(data) and FileAccess.file_exists(entry["path"]):
		return   # 那一區沒有改過，照片還是對的；要重照就刪掉那張圖
	GameState.start_new_run(GameState.difficulties[1])
	for flag: String in entry.get("flags", []):
		GameState.set_flag(StringName(flag))   # 這場戲時那一區的樣子（例如架子已經搬到扶手旁，暖燈跟著過去）
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	level._lighting._lightning_gap = 1.0e9
	await wait(TITLE_CARD_TIME)
	level._entities.hide()
	for lamp in level.find_children("*", "LampSearch", true, false):
		(lamp as LampSearch).hide()   # 掛在哪裡由玩家決定，照下來就會永遠掛在那裡
	for node: CanvasItem in [level._rain, level._wet_ground]:
		if is_instance_valid(node):
			node.hide()
	for node in level.find_children("*", "CanvasLayer", true, false):
		if not node is PostProcess:
			(node as CanvasLayer).hide()
	for field: CanvasItem in [Fx._soft, Fx._glow]:
		field.hide()   # 已經冒出來的蒸氣與火花也一樣，照下來就不會動了
	for prop in get_tree().get_nodes_in_group(PropNode.GROUP):
		prop.set_process(false)   # 不再冒新的蒸氣：照下來會變成牆上一團不動的煙
		for part in prop.get_children():
			if part is Sprite2D or part is LocalDrip or part is PropReaction or part is WindowRain:   # 水桶的漣漪、水位尺的刻針、指示燈照下來會變成浮在牆上的記號
				(part as CanvasItem).hide()
	var rect := StageLayers.rect_of(entry["rect"])
	var camera := Camera2D.new()
	camera.position = rect.get_center()
	camera.zoom = Vector2.ONE * (get_viewport().get_visible_rect().size.x / rect.size.x)
	level.add_child(camera)
	level.camera.position_smoothing_enabled = false
	camera.make_current()
	# 邊角壓暗與色差是整個畫面的效果，不能印在背景上。
	for effect: StringName in [&"vignette", &"aberration", &"grain"]:
		level._post._material.set_shader_parameter(effect, 0.0)
	await wait(1.0)
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	image.convert(Image.FORMAT_RGB8)
	if _is_blank(image):
		failures += 1
		push_error("[StagePlate] %s 拍到的是一整片同色，沒有存" % id)
		await finish()
		return
	if image.save_webp(ProjectSettings.globalize_path(entry["path"]), true, WEBP_QUALITY) != OK:
		failures += 1
		push_error("[StagePlate] 存不了 %s" % entry["path"])
	entry["source"] = StagePlates.fingerprint(data)
	print("STAGE_PLATE %s %s %s" % [id, image.get_size(), entry["source"]])
	await finish()


## 整張幾乎同一個顏色：關卡沒有畫出來。
static func _is_blank(image: Image) -> bool:
	var small := image.duplicate() as Image
	small.resize(32, 18, Image.INTERPOLATE_TRILINEAR)
	var darkest := 1.0
	var brightest := 0.0
	for i in 32 * 18:
		var value := small.get_pixel(i % 32, i / 32).get_luminance()
		darkest = minf(darkest, value)
		brightest = maxf(brightest, value)
	return brightest - darkest < 0.03


func _expect_blink(found: bool) -> void:
	if not found:
		failures += 1
		push_error("[StagePlate] window_life.gdshader 的信標明滅改寫過，照片裡的信標可能只亮一半")
