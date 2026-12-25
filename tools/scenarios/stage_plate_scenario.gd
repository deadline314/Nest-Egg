class_name StagePlateScenario
extends ScenarioBase
## 照過場的背景（StagePlates）：開那一區，藏起人、雨、介面與擺設本體（光和影子留著），把 rect 那一塊照下來存成舞台的圖，並更新指紋。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --size=3840x2160 --scenario=stage_plate（過場近景會放大到 2.2 倍以上，照小了牆會比人糊）
## 加 --only=<id>,<id> 只照這幾張。

const WEBP_QUALITY := 0.93
## 屋頂信標照格子明滅，照相時會剛好只亮一半：照的時候讓它一直亮。
const BEACON_BLINK := "step(0.0, sin(TIME * beacon_rate * 6.2831 + h * 20.0))"
## 停電的街：entry 的 dark_from（關卡 x）以右，窗和信標都不亮。
const WINDOW_OUT := "	COLOR.a *= mix(1.0, blink, beacon);\n"


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	var quality := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.HIGH)   # 中、低檔的關卡畫在另一層小畫面上，照下來會是空白
	var windows := LightKit.window_life_material().shader
	_expect_blink(windows.code.contains(BEACON_BLINK) and windows.code.contains(WINDOW_OUT))
	windows.code = windows.code.replace(BEACON_BLINK, "1.0").replace(WINDOW_OUT, WINDOW_OUT + "	COLOR.a *= step(world_pos.x, dark_from);\n") \
			.replace("varying vec2 world_pos;", "uniform float dark_from = 1e9;\nvarying vec2 world_pos;")
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StagePlates.DATA_PATH))
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",", false)
	for id: String in file["plates"]:
		if only.is_empty() or only.has(id):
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
	level.configure(_in_light(data, str(entry.get("lighting", ""))))
	add_child(level)
	for life in level.find_children("*", "PropLife", true, false):
		life.queue_free()   # 擺設自己跳的電弧、搖晃的燈（BG-151）照下來會停在那一瞬間
	await settle(30)
	level._lighting._lightning_gap = 1.0e9
	await wait(TITLE_CARD_TIME)
	_hide_entities(entry.get("doors", []))
	if entry.has("dark_from"):
		for walls in level.find_children("*", "BackWall", true, false):
			if (walls as BackWall).window_material() != null:
				(walls as BackWall).window_material().set_shader_parameter(&"dark_from", float(entry["dark_from"]))
			for light in walls.find_children("StreetLight*", "", false, false):
				(light as Node2D).visible = light.position.x < float(entry["dark_from"])
	for lamp in level.find_children("*", "LampSearch", true, false):
		(lamp as LampSearch).hide()   # 掛在哪裡由玩家決定，照下來就會永遠掛在那裡
	# 前景剪影：本體在畫面外，照下來只剩兩根線尾從天空垂下來。
	for node: CanvasItem in [level._rain, level._wet_ground, level._foreground]:
		if is_instance_valid(node):
			node.hide()
	for node in level.find_children("*", "CanvasLayer", true, false):
		if not node is PostProcess:
			(node as CanvasLayer).hide()
	for node in level.find_children("*", "Node2D", true, false):
		if node is LevelBackground._Traffic:
			(node as Node2D).hide()   # 飛行車照下來會停在半空中
	for field: CanvasItem in [Fx._soft, Fx._glow]:
		field.hide()   # 已經冒出來的蒸氣與火花也一樣，照下來就不會動了
	for prop in get_tree().get_nodes_in_group(PropNode.GROUP):
		prop.set_process(false)   # 不再冒新的蒸氣：照下來會變成牆上一團不動的煙
		for part in prop.get_children():
			if part is Sprite2D or part is LocalDrip or part is PropReaction or part is WindowRain:   # 水桶的漣漪、水位尺的刻針、指示燈照下來會變成浮在牆上的記號
				(part as CanvasItem).hide()
	var rect := StageLayers.rect_of(entry["rect"])   # 比 16:9 還寬的（一整條街）照 16:9 拍，再裁出 rect 那一條
	var camera := Camera2D.new()
	camera.position = rect.get_center()
	camera.zoom = Vector2.ONE * (get_viewport().get_visible_rect().size.x / rect.size.x)
	level.add_child(camera)
	level.camera.position_smoothing_enabled = false
	camera.make_current()
	# 邊角壓暗與顆粒是整個畫面的效果，不能印在背景上。
	for effect: StringName in [&"vignette", &"grain"]:
		level._post._material.set_shader_parameter(effect, 0.0)
	await wait(1.0)
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	image.convert(Image.FORMAT_RGB8)
	var strip := mini(image.get_height(), roundi(image.get_width() * rect.size.y / rect.size.x))
	image = image.get_region(Rect2i(0, (image.get_height() - strip) / 2, image.get_width(), strip))
	if _is_blank(image):
		failures += 1
		push_error("[StagePlate] %s 拍到的是一整片同色，沒有存" % id)
		await finish()
		return
	if image.save_webp(ProjectSettings.globalize_path(entry["path"]), true, WEBP_QUALITY) != OK:
		failures += 1
		push_error("[StagePlate] 存不了 %s" % entry["path"])
	image.save_png(out_dir.path_join(id + ".png"))   # 在遠端拍的時候，結果只會帶回輸出資料夾：拿這張轉 webp、照紀錄填 source
	entry["source"] = StagePlates.fingerprint(data)
	print("STAGE_PLATE %s %s %s" % [id, image.get_size(), entry["source"]])
	await finish()


## doors：這些出入口的門要照進去（門是走的人要去的地方，不能只剩一面牆）；提示和其他實體照舊藏起來。
func _hide_entities(doors: Array) -> void:
	for entity: Node in level._entities.get_children():
		var door := entity as Portal
		if door != null and door.data != null and doors.has(String(door.data.id)):
			door._prompt.hide()
			door.open_color = UiStyle.color(&"accent")
			door.mark_glow = 0.9
			door.show_arrow = false
			for light in door.find_children("*", "PointLight2D", false, false):
				(light as PointLight2D).color = door.open_color
			door.queue_redraw()
			door.set_process(false)
		elif entity is CanvasItem:
			(entity as CanvasItem).hide()


## lighting：同一個地方在別的時候的光（七年前的洪水夜）；色彩腳本是照區域 id 記的，換了光就不套。
func _in_light(data: LevelData, path: String) -> LevelData:
	if path.is_empty():
		return data
	var profile := load(path) as LightingProfile if ResourceLoader.exists(path) else null
	if profile == null:
		failures += 1
		push_error("[StagePlate] 沒有這份光影設定：%s" % path)
		return data
	var other := data.duplicate() as LevelData
	other.id = StringName("%s_other_light" % data.id)
	var zones: Array[LightingZone] = []
	for zone in data.lighting_zones:
		var copy := zone.duplicate() as LightingZone
		copy.profile = profile
		zones.append(copy)
	other.lighting_zones = zones
	return other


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
		push_error("[StagePlate] window_life.gdshader 的信標明滅改寫過，照片裡的信標可能只亮一半、停電的窗可能還亮著")
