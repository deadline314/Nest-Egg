class_name EnvironmentSuite
extends TestSuite
## 環境美術元件庫（NE-39）：材質、立面、道具、背景層的數量與規格、缺圖容錯、區段選材、道具生成。
## 缺圖測試用的路徑含 test_missing_prop，執行器會忽略它的錯誤輸出。


func run() -> void:
	_test_materials()
	_test_facades()
	_test_props()
	_test_lit_coverage()
	_test_backdrop()
	_test_theme()
	_test_platform_deck_structure()
	_test_deck_looks()
	_test_container_boxes()
	_test_missing_texture()
	_test_sky()
	_test_backdrop_depth()
	_test_backdrop_landmark()
	await _test_backdrop_motion_nodes()
	_test_backdrop_import_scale()
	_test_trees()
	_test_prop_animation()
	await _test_local_water_flow()
	await _test_kettle_steam_anchor()
	_test_foreground()
	await _test_level_with_environment()
	await _test_level_without_environment()
	_test_chapter_one()
	await _test_contact_shadow()
	_test_shadow_lean()
	_test_ground_face()
	_test_wall_shadow_floors()
	_test_opaque_cover()
	await _test_removed_prop_shadow()
	await _test_leaving_takes_the_jacket()
	await _test_prop_grounding()
	await _test_sway_kick()
	await _test_key_light()
	await _test_near_foreground()
	await _test_midground_and_haze()
	await _test_ground_section()
	_test_floor_lips()
	_test_standing_edges()
	_test_color_script()
	_test_story_times()
	_test_common_props()
	_test_fixture_art()
	await preload("res://tests/helpers/scene_lighting_checks.gd").run(self)
	await preload("res://tests/helpers/weather_checks.gd").run(self)
	await preload("res://tests/helpers/lightning_checks.gd").run(self)
	await preload("res://tests/helpers/rain_contact_checks.gd").run(self)
	await preload("res://tests/helpers/wet_ground_checks.gd").run(self)
	await preload("res://tests/helpers/weather_audio_checks.gd").run(self)
	await preload("res://tests/helpers/living_props_checks.gd").run(self)
	await preload("res://tests/helpers/wall_plate_checks.gd").run(self)
	await preload("res://tests/helpers/prop_impact_checks.gd").run(self)
	preload("res://tests/helpers/visual_clutter_checks.gd").run(self)
	await preload("res://tests/helpers/window_rain_checks.gd").run(self)
	await _test_training_art()
	await _test_prop_reaction()
	await _test_local_drip()
	await _test_lamp_fixtures()
	await _test_lamp_flicker()
	await _test_wall_shadows()
	await _test_enemy_glow()
	await _test_melee_art()
	await _test_melee_grip()
	await _test_soft_whip()
	preload("res://tests/helpers/soft_whip_native_checks.gd").run(self)
	await _test_texture_release()
	_test_import_policy("res://art/environment")


func _test_import_policy(directory: String) -> void:
	for child in DirAccess.get_directories_at(directory):
		_test_import_policy(directory.path_join(child))
	for file in DirAccess.get_files_at(directory):
		if not file.ends_with(".import"):
			continue
		var path := directory.path_join(file)
		var config := ConfigFile.new()
		check(config.load(path) == OK, "環境匯入設定可讀：%s" % path)
		# 整條牆的大圖（BG-156）用顯示卡壓縮，其他環境圖無損。
		var packed := (directory + "/").contains("/walls/")
		check(config.get_value("params", "compress/mode", -1) == (2 if packed else 0), "環境使用%s匯入：%s" % ["顯示卡壓縮" if packed else "無損", file])
		check(not config.get_value("params", "mipmaps/generate", true), "環境 linear／nearest 取樣不配置未用 mipmaps：%s" % file)
		if directory.ends_with("materials"):
			check(config.get_value("params", "process/size_limit", -1) == 0, "區域取樣／視差層保留尺寸：%s" % file)


func _png_size(path: String) -> Vector2i:
	var tex := load(path) as Texture2D
	return Vector2i(tex.get_size()) if tex != null else Vector2i.ZERO


func _test_materials() -> void:
	var list := ResourceCatalog.load_dir("res://data/environment/materials", TerrainMaterialData, "EnvSuite")
	check(list.size() >= 10, "地形材質至少 10 種（%d）" % list.size())
	for res in list:
		var m := res as TerrainMaterialData
		check(m.validate().is_empty(), "材質 %s 的三張貼圖與法線都存在" % m.id)
		var body := _png_size(m.body)
		var top := _png_size(m.top)
		var side := _png_size(m.side)
		check(_png_size(TerrainMaterialData.normal_path(m.body)) == body, "材質 %s 底色與法線同尺寸" % m.id)
		check(top.y == roundi(m.top_height * m.texture_scale), "材質 %s 頂面高度符合頂面倍率" % m.id)
		check(side.x == roundi(m.side_width * m.texture_scale), "材質 %s 側邊寬度符合側邊倍率" % m.id)
		if m.body_texture_scale == 0:
			check(body.x == body.y and body.x % m.texture_scale == 0 and body.x >= 64 and body.x <= 768, "材質 %s 本體符合正方貼圖規格（%s）" % [m.id, body])
			check(top.x == body.x and side.y == body.y, "材質 %s 頂面和側邊週期對齊方形本體" % m.id)
		else:
			var density := int(m.effective_body_scale())
			check(body.x > body.y and body.x <= 1536 and body.x * body.y <= 393216 and body.y >= 64, "材質 %s 長幅本體符合尺寸上限（%s）" % [m.id, body])
			check(body.x % density == 0 and body.y % density == 0, "材質 %s 長幅本體以整數世界像素重複" % m.id)

	var asphalt_ids: Array[StringName] = [&"asphalt", &"plaza_asphalt", &"street_asphalt", &"street_asphalt_platform"]
	var authored: Array[StringName] = []
	var atlas := "res://art/environment/materials/asphalt_body.png"
	for res in list:
		var material := res as TerrainMaterialData
		if material.body != atlas:
			continue
		authored.append(material.id)
		check(material.body_texture_scale == 4 and material.texture_scale == 8, "柏油本體與頂面各自用原尺寸")
	for id in asphalt_ids:
		check(id in authored, "柏油變體 %s 沿用共用的不規則圖案" % id)
	var chapter_two := load("res://data/environment/themes/chapter2.tres") as EnvironmentTheme
	var courtyard := chapter_two.zone_at(232)
	check(courtyard.interior == atlas and courtyard.interior_scale == 4, "中庭從世界座標取樣同一幅長圖案")
	check(_png_size(atlas) == Vector2i(1536, 256), "柏油本體在 384 × 64 世界像素內分散裂紋")


func _test_facades() -> void:
	var list := ResourceCatalog.load_dir("res://data/environment/facades", FacadeData, "EnvSuite")
	check(list.size() >= 6, "建築立面至少 6 種（%d）" % list.size())
	for res in list:
		var f := res as FacadeData
		check(f.validate().is_empty(), "立面 %s 的模組貼圖都存在" % f.id)
		for group: Array in [[f.ground, f.ground_height, "一樓"], [f.body, f.body_height, "標準樓層"], [f.cap, f.cap_height, "女兒牆"]]:
			for path: String in group[0]:
				var size := Vector2(_png_size(path))
				check(size.x >= FacadeData.MODULE_WIDTH * 4.0 and size.x <= 1024.0, "立面 %s %s模組寬度至少 4 倍解析度且不超過 1024（%s）" % [f.id, group[2], size])
				check(absf(size.x / size.y - FacadeData.MODULE_WIDTH / float(group[1])) < 0.03, "立面 %s %s模組長寬比是 %d:%d（%s）" % [f.id, group[2], int(FacadeData.MODULE_WIDTH), int(group[1]), path.get_file()])
		# 主角用得到大小的樓（BG-124）可以整棟沒開燈（停業的店、圍牆）；寫了 lights 的一樓一定看得到那盞燈。
		if is_equal_approx(f.body_height, FacadeData.BODY_HEIGHT) and not f.open_air:
			check(Array(f.body).any(func(path: String) -> bool: return ResourceLoader.exists(FacadeData.glow_path(path))), "立面 %s 有自發光層" % f.id)
		for lit: String in f.lights:
			var lamp := f.lights[lit]
			check(Array(f.ground).any(func(path: String) -> bool: return path.get_file().get_basename() == lit and ResourceLoader.exists(FacadeData.glow_path(path))), "立面 %s 會照到街上的 %s 看得到燈" % [f.id, lit])
			check(lamp.y > 0.0 and lamp.y < f.ground_height and lamp.z > 0.0, "立面 %s 的 %s 燈在一樓的高度內（%s）" % [f.id, lit, lamp])
		check(f.open_air or ResourceLoader.exists(f.body[0].get_basename() + "_n.png"), "立面 %s 有法線貼圖" % f.id)


func _test_props() -> void:
	var list := PropLibrary.all()
	check(list.size() >= 30, "道具至少 30 種（%d）" % list.size())
	var glowing := 0
	var platforms := 0
	var categories: Dictionary[StringName, int] = {}
	for prop in list:
		check(prop.validate().is_empty(), "道具 %s 資料與貼圖完整" % prop.id)
		var tex := Vector2(_png_size(prop.texture))
		check(tex.x >= prop.size.x * PropData.TEXTURE_SCALE - 1.0 and tex.y >= prop.size.y * PropData.TEXTURE_SCALE - 1.0, "道具 %s 貼圖至少是邏輯大小的 4 倍（%s）" % [prop.id, tex])
		check(maxf(tex.x, tex.y) <= 1024.0, "道具 %s 貼圖不超過 1024 像素" % prop.id)
		check(absf(tex.x / tex.y - prop.size.x / prop.size.y) < 0.03 * prop.size.x / prop.size.y, "道具 %s 貼圖長寬比與邏輯大小一致" % prop.id)
		if prop.has_glow:
			glowing += 1
		if prop.platform.size.x > 0.0:
			platforms += 1
		categories[prop.category] = categories.get(prop.category, 0) + 1
	check(glowing >= 15, "有自發光層的道具至少 15 種（%d）" % glowing)
	check(platforms >= 2, "有可站平台的道具至少 2 種（逃生梯、雨棚…）")
	for category in [&"rooftop", &"street", &"cargo", &"facility", &"hangar"]:
		check(categories.get(category, 0) >= 3, "道具分類 %s 至少 3 種" % category)
	check(PropLibrary.find(&"water_tower") != null, "可用 id 取得道具資料")
	check(PropLibrary.find(&"no_such_prop") == null, "找不到的道具回傳 null 而不是崩潰")


## 統一光影整合（NE-66）：每個道具（共用庫與各場景包）都有法線貼圖，標示有自發光的都真的有；
## 共用庫的道具載入後是帶法線的受光貼圖，不會退成不受光的平面。
func _test_lit_coverage() -> void:
	var props: Array[PropData] = []
	props.append_array(PropLibrary.all())
	for dir in DirAccess.get_directories_at("res://data/environment/scene_props"):
		for file in DirAccess.get_files_at("res://data/environment/scene_props/" + dir):
			if file.ends_with(".tres"):
				var prop := load("res://data/environment/scene_props/%s/%s" % [dir, file]) as PropData
				if prop != null:
					props.append(prop)
	var no_normal: PackedStringArray = []
	var no_glow: PackedStringArray = []
	for prop in props:
		var normal_path := RigLibrary.companion_normal_path(prop.texture)
		if not ResourceLoader.exists(normal_path):
			no_normal.append(String(prop.id))
		elif prop.texture.get_extension() == "tres":
			var diffuse := load(prop.texture) as AtlasTexture
			if diffuse != null:
				var normal := load(normal_path) as AtlasTexture
				var same_slice := (
					normal != null and normal.atlas != null and diffuse.atlas != null
					and normal.region == diffuse.region and normal.filter_clip == diffuse.filter_clip
					and normal.atlas.get_size() == diffuse.atlas.get_size()
				)
				check(same_slice, "道具 %s 的法線與色圖使用相同的裁切範圍" % prop.id)
		if prop.has_glow and not ResourceLoader.exists(prop.glow_path()):
			no_glow.append(String(prop.id))
	check(props.size() >= 100, "道具資料（共用庫＋場景包）至少 100 件（%d）" % props.size())
	check(no_normal.is_empty(), "所有道具都有法線貼圖，沒有不受光的平面（缺：%s）" % ", ".join(no_normal))
	check(no_glow.is_empty(), "標示有自發光的道具都有自發光層（缺：%s）" % ", ".join(no_glow))
	var flat: PackedStringArray = []
	for prop in PropLibrary.all():
		var texture := LitTextures.load_texture(prop.texture, Vector2i(prop.size) * PropData.TEXTURE_SCALE)
		if not (texture is CanvasTexture and (texture as CanvasTexture).normal_texture != null):
			flat.append(String(prop.id))
	check(flat.is_empty(), "共用庫道具載入後都是帶法線的受光貼圖（平面：%s）" % ", ".join(flat))


func _test_backdrop() -> void:
	for id in EnvGallery.BACKDROP_IDS:
		var path := EnvGallery.backdrop_path(id)
		var width := _png_size(path).x
		check(width >= 1280 and width <= 4096 and width % 640 == 0, "背景層 %s 寬是 640 邏輯像素的整數倍解析度（%d）" % [id, width])
		check(ResourceLoader.exists(path.get_basename() + "_glow." + path.get_extension()), "背景層 %s 有窗光層" % id)


func _test_theme() -> void:
	var theme := EnvGallery.theme()
	check(theme.validate().is_empty(), "畫廊主題通過檢查：%s" % ", ".join(theme.validate()))
	check(theme.zone_at(0) == theme.zones[0], "第 0 欄屬於第一個區段")
	check(theme.zone_at(EnvGallery.ZONE_TILES) == theme.zones[1], "區段依起點切換")
	check(theme.zone_at(9999) == theme.zones[theme.zones.size() - 1], "超出範圍沿用最後一個區段")
	var bad := EnvironmentTheme.new()
	check(not bad.validate().is_empty(), "沒有區段的主題會被指出")
	var zone := EnvZone.new()
	zone.label = "壞掉的區段"
	bad.zones.append(zone)
	check("\n".join(bad.validate()).contains("壞掉的區段"), "缺材質的區段會指出名稱")


func _test_missing_texture() -> void:
	var prop := PropData.new()
	prop.id = &"test_missing_prop"
	prop.texture = "res://art/environment/props/test_missing_prop.png"
	prop.size = Vector2(16, 16)
	check("\n".join(prop.validate()).contains("test_missing_prop.png"), "缺圖時檢查會指出具體路徑")
	var node := PropNode.new()
	node.setup(prop, Vector2(10, 10))
	runner.add_child(node)
	check(is_instance_valid(node) and node.get_child_count() >= 1, "缺圖的道具仍然建立（顯示替代圖）")
	node.queue_free()
	var material := TerrainMaterialData.new()
	material.id = &"test_missing_prop_material"
	check(not material.validate().is_empty(), "缺貼圖的材質會被指出")


## 照片天空（NE-60）：第一章主題有天空、貼圖規格正確；缺圖時退回程式天空而不是崩潰。
func _test_sky() -> void:
	var theme := load("res://data/environment/themes/chapter1.tres") as EnvironmentTheme
	check(theme != null and theme.validate().is_empty(), "第一章主題（含天空）通過檢查")
	check(theme.sky != null, "第一章主題指定了照片天空")
	var tex := Vector2(_png_size(theme.sky.texture))
	check(tex.x >= 2048.0 and tex.x <= 4096.0 and tex.y >= 200.0, "天空貼圖是左右環繞的長條，寬 2048～4096（%s）" % tex)
	var control := LevelBackground.new()
	runner.add_child(control)
	var with_sky := LevelBackground.new()
	with_sky.sky = theme.sky
	runner.add_child(with_sky)
	check(with_sky.get_child_count() == control.get_child_count() + 1, "有天空時多一層視差天空")
	var broken := BackdropLayer.new()
	broken.texture = "res://art/environment/backdrop/test_missing_prop_sky.webp"
	check("
".join(broken.validate()).contains("test_missing_prop_sky.webp"), "缺天空貼圖時檢查會指出具體路徑")
	var fallback := LevelBackground.new()
	fallback.sky = broken
	runner.add_child(fallback)
	check(fallback.get_child_count() == control.get_child_count(), "缺天空貼圖時退回程式天空，不多也不少一層")
	for node in [control, with_sky, fallback]:
		node.queue_free()


## 遠景自己會動、層與層之間有霧色（BG-65）：漂移寫在資料裡、越遠霧越濃、近景沒有霧、低畫質不畫霧、壞資料當成不動。
func _test_backdrop_depth() -> void:
	var far := BackdropLayer.new()
	far.scroll_scale = 0.12
	var mid := BackdropLayer.new()
	mid.scroll_scale = 0.26
	var near := BackdropLayer.new()
	near.scroll_scale = 0.5
	check(far.haze_strength() > mid.haze_strength() and mid.haze_strength() > 0.0 and is_zero_approx(near.haze_strength()),
			"farther layers sit behind more haze and the near layer has none")
	check(far.haze_strength() <= BackdropLayer.AUTO_HAZE_MAX, "automatic haze never hides a layer")
	mid.haze = 0.0
	check(is_zero_approx(mid.haze_strength()), "a layer can switch its haze off in data")
	mid.haze = 0.5
	check(is_equal_approx(mid.haze_strength(), 0.5), "an explicit haze value wins over the automatic one")
	var broken := BackdropLayer.new()
	broken.drift = NAN
	broken.haze = NAN
	check(is_zero_approx(broken.drift_speed()) and is_zero_approx(broken.haze_strength()) and not broken.validate().is_empty(),
			"broken drift or haze data falls back to a still, clear layer and is reported")

	var theme := load("res://data/environment/themes/chapter1.tres") as EnvironmentTheme
	check(theme.sky != null and not is_zero_approx(theme.sky.drift_speed()), "the chapter one sky drifts on its own")
	var background := LevelBackground.new()
	background.backdrop = theme.backdrop
	background.sky = theme.sky
	runner.add_child(background)
	var drifting := 0
	var hazes := 0
	for layer in background.get_children():
		var parallax := layer as Parallax2D
		if parallax == null:
			continue
		drifting += 1 if not is_zero_approx(parallax.autoscroll.x) else 0
		for child in parallax.get_children():
			hazes += 1 if child.name == &"Haze" else 0
	check(drifting >= 1, "a layer with drift keeps moving while the camera is still")
	check(hazes == background.haze_count() and hazes >= 1 and hazes < theme.backdrop.size(),
			"haze sits in front of the far layers only (%d of %d)" % [hazes, theme.backdrop.size()])
	var previous_quality := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.LOW)
	var hidden := true
	for layer in background.get_children():
		for child in layer.get_children():
			if child.name == &"Haze":
				hidden = hidden and not (child as CanvasItem).visible
	check(hidden, "low quality keeps the drift but drops the haze")
	Settings.set_light_quality(previous_quality)
	background.queue_free()


## 廣場的天際線看得見廣播站的雙白燈（BG-138）：整區只有一座，燈常亮，走到哪一段都在畫面裡。
func _test_backdrop_landmark() -> void:
	var theme := load("res://data/environment/themes/ch6_harbor_plaza.tres") as EnvironmentTheme
	var marks: Array[BackdropLayer] = []
	for layer in theme.backdrop:
		if layer.landmark:
			marks.append(layer)
	check(marks.size() == 1, "the plaza skyline has exactly one landmark, the station lamps")
	if marks.is_empty():
		return
	var travel := 68.0 * 16.0 - 640.0
	check(marks[0].landmark_x < 620.0 and marks[0].landmark_x - travel * marks[0].scroll_scale > 20.0, "the station lamps stay on screen across the whole plaza")
	var background := LevelBackground.new()
	background.backdrop = marks
	runner.add_child(background)
	var found := false
	for node in background.get_children():
		var picture := node.get_child(0) as Sprite2D if node is Parallax2D and node.get_child_count() > 1 else null
		if picture == null or picture.texture == null or picture.texture.resource_path != marks[0].texture:
			continue
		found = true
		check((node as Parallax2D).repeat_size.is_zero_approx() and is_equal_approx(picture.position.x, marks[0].landmark_x), "a landmark is drawn once at its own place")
		check((node.get_child(1) as Sprite2D).material != LightKit.window_life_material(), "the lamps of a landmark do not flicker like windows")
	check(found, "the landmark is drawn")
	background.queue_free()


## 遠景會動的東西不再每影格重畫（BG-66）：車流、探照燈、信標各自是畫一次的子節點，每影格只改位置、角度或大小。
func _test_backdrop_motion_nodes() -> void:
	var background := LevelBackground.new()
	runner.add_child(background)
	await frames(2)
	var traffic: Node2D
	var lights: Node2D
	var tower: Node2D
	for layer in background.get_children():
		for child in layer.get_children():
			if child is LevelBackground._Traffic:
				traffic = child
			elif child is LevelBackground._Searchlights:
				lights = child
			elif child is LevelBackground._Arcology:
				tower = child
	check(traffic != null and lights != null and tower != null, "the procedural backdrop still has traffic, searchlights and the tower")
	if traffic == null or lights == null or tower == null:
		background.queue_free()
		return
	check(traffic.get_child_count() == LevelBackground._Traffic.LANES.size() and lights.get_child_count() == 2
			and tower.get_child_count() == LevelBackground._Arcology.BEACONS.size(), "each moving element is its own draw-once node")
	var lane := traffic.get_child(0) as Node2D
	var beam := lights.get_child(0) as Node2D
	var beacon := tower.get_child(0) as Node2D
	var lane_x := lane.position.x
	var beam_angle := beam.rotation
	var wrapped := true
	var beacon_ok := true
	for i in 40:
		await frames(1)
		for node: Node2D in traffic.get_children():
			wrapped = wrapped and node.position.x >= -LevelBackground.PATTERN_WIDTH - 0.01 and node.position.x < 0.01
		beacon_ok = beacon_ok and beacon.scale.x >= 2.0 / LevelBackground._Arcology.BEACON_RADIUS - 0.001 and beacon.scale.x <= 1.001
	check(not is_equal_approx(lane.position.x, lane_x) and wrapped, "traffic lanes scroll by moving their node and stay within one pattern width")
	check(not is_equal_approx(beam.rotation, beam_angle) and absf(beam.rotation) <= 0.56, "searchlight beams sweep by rotating their node")
	check(beacon_ok, "beacons pulse by scaling between two and three pixels")
	check(traffic.process_mode == Node.PROCESS_MODE_INHERIT and lights.process_mode == Node.PROCESS_MODE_INHERIT and tower.process_mode == Node.PROCESS_MODE_INHERIT,
			"backdrop motion follows the tree pause instead of running while paused")
	background.queue_free()
	await frames(1)


## 樹木與植被（NE-64）：數量、前景樹、搖動用共用著色器、不增加每影格開銷、第一章有擺放。
func _test_trees() -> void:
	var trees: Array[PropData] = []
	for prop in PropLibrary.all():
		if prop.category == &"nature":
			trees.append(prop)
	check(trees.size() >= 6, "樹與植被至少 6 種（%d）" % trees.size())
	var swaying := 0
	var front := 0
	for prop in trees:
		check(prop.validate().is_empty(), "植物 %s 資料與貼圖完整" % prop.id)
		check(ResourceLoader.exists(prop.texture.get_basename() + "_n.png"), "植物 %s 有法線貼圖" % prop.id)
		if prop.sway > 0.0:
			swaying += 1
		if prop.layer == PropData.Layer.FRONT:
			front += 1
	check(swaying >= 4, "會被風吹動的植物至少 4 種（%d）" % swaying)
	check(front >= 1, "至少有一種前景植物")
	var swaying_prop := PropLibrary.find(&"tree_island")
	var first := PropNode.new()
	first.setup(swaying_prop, Vector2(10, 10))
	runner.add_child(first)
	var second := PropNode.new()
	second.setup(swaying_prop, Vector2(200, 10))
	runner.add_child(second)
	var sprite_a := first.get_child(0) as Sprite2D
	var sprite_b := second.get_child(0) as Sprite2D
	check(sprite_a.material is ShaderMaterial, "會搖動的植物用著色器搖動")
	check(sprite_a.material == sprite_b.material, "同幅度的植物共用同一份材質（數量多也不增加配置）")
	check(not first.is_processing(), "搖動由著色器處理，沒有每影格腳本")
	first.queue_free()
	second.queue_free()
	var level_map: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/level_01_map.json")).get("props", [])
	var placed := 0
	for entry: Dictionary in level_map:
		var prop := PropLibrary.find(StringName(entry["id"]))
		if prop != null and prop.category == &"nature":
			placed += 1
	check(placed >= 6, "第一章地圖擺了植物（%d）" % placed)


## 道具動畫（NE-62／63）：懸掛物搖擺、窗光生命、螢幕掃描、蒸汽，全部走共用著色器或事件，不多配置、不加每影格腳本。
func _test_prop_animation() -> void:
	var hanging := 0
	var life := 0
	var scan := 0
	var steam := 0
	for prop in PropLibrary.all():
		hanging += 1 if prop.sway_hang or prop.sway_loose else 0
		life += 1 if prop.glow_life else 0
		scan += 1 if prop.glow_scan > 0.0 else 0
		steam += 1 if prop.steam else 0
		if prop.sway_hang:
			check(prop.sway > 0.0, "懸掛物 %s 有設定搖動幅度" % prop.id)
		if prop.glow_life or prop.glow_scan > 0.0:
			check(prop.has_glow, "道具 %s 的光影動畫需要自發光層" % prop.id)
	check(hanging >= 3 and life >= 4 and scan >= 3 and steam >= 1, "有動畫的道具：懸掛 %d、窗光生命 %d、螢幕掃描 %d、蒸汽 %d" % [hanging, life, scan, steam])

	var base := PropLibrary.find(&"street_lamp")
	var swing := base.duplicate() as PropData
	swing.sway = 1.5
	swing.sway_hang = true
	var plain := base.duplicate() as PropData
	plain.sway = 1.5
	var a := PropNode.new()
	a.setup(swing, Vector2(10, 10))
	runner.add_child(a)
	var b := PropNode.new()
	b.setup(swing, Vector2(90, 10))
	runner.add_child(b)
	var c := PropNode.new()
	c.setup(plain, Vector2(170, 10))
	runner.add_child(c)
	var sprite_a := a.get_child(0) as Sprite2D
	check(sprite_a.material == (b.get_child(0) as Sprite2D).material, "同設定的懸掛物共用同一份搖動材質")
	check(sprite_a.material != (c.get_child(0) as Sprite2D).material, "懸掛與直立的搖動材質不同")
	check(bool((sprite_a.material as ShaderMaterial).get_shader_parameter(&"hang")), "懸掛物的材質是頂端固定")
	var glow_a := a.get_child(1) as Sprite2D
	check(glow_a.material is ShaderMaterial, "搖動的道具，自發光層跟著一起搖")
	for node: Node in [a, b, c]:
		node.queue_free()

	var lively := base.duplicate() as PropData
	lively.glow_life = true
	lively.sway = 0.0
	var d := PropNode.new()
	d.setup(lively, Vector2(10, 10))
	runner.add_child(d)
	check((d.get_child(1) as Sprite2D).material == LightKit.window_life_material(), "窗光生命的道具自發光層用共用的窗光材質")
	d.queue_free()
	var scanning := base.duplicate() as PropData
	scanning.glow_scan = 0.4
	scanning.sway = 0.0
	var e := PropNode.new()
	e.setup(scanning, Vector2(10, 10))
	runner.add_child(e)
	var f := PropNode.new()
	f.setup(scanning, Vector2(90, 10))
	runner.add_child(f)
	check((e.get_child(1) as Sprite2D).material is ShaderMaterial and (e.get_child(1) as Sprite2D).material == (f.get_child(1) as Sprite2D).material, "螢幕掃描的道具共用同一份材質")
	e.queue_free()
	f.queue_free()
	var vent := base.duplicate() as PropData
	vent.steam = true
	var g := PropNode.new()
	g.setup(vent, Vector2(10, 10))
	runner.add_child(g)
	check(g.is_processing(), "冒蒸汽的道具會處理")
	var has_gate := false
	for child in g.get_children():
		has_gate = has_gate or child is VisibleOnScreenNotifier2D
	check(has_gate, "蒸汽只在畫面內發射（有螢幕範圍偵測）")
	g.queue_free()


## 近景（NE-61）：貼圖剪影條左右鏡像排滿一段、缺圖退回程式剪影不崩潰。
func _test_foreground() -> void:
	var layer := ForegroundLayer.new()
	runner.add_child(layer)
	var sprites := 0
	for child in layer._static.get_children():
		sprites += 1 if child is Sprite2D else 0
	check(sprites >= 4, "近景剪影由貼圖條組成（%d 個精靈）" % sprites)
	check(layer._static._add_strip("res://art/test_missing_prop_fg.webp", 0.0, false) == false, "前景貼圖缺失時回報失敗並退回程式剪影")
	layer.queue_free()


func _test_level_with_environment() -> void:
	var data := EnvGallery.level_data("props")
	var level := await start_level(data)
	var expected := data.load_props().size()
	var props := 0
	var platforms := 0
	var static_props := 0
	for node in level.find_children("*", "PropNode", true, false):
		props += 1
		var prop := node as PropNode
		if prop.data.platform.size.x > 0.0:
			platforms += 1
		if not prop.data.has_glow and prop.data.light_radius <= 0.0 and not prop.data.steam:  # 蒸汽要計時，所以會處理
			static_props += 1
			check(not prop.is_processing(), "靜態道具 %s 不跑每影格更新" % prop.data.id)
	check(props == expected, "地圖的道具清單全部生成（%d / %d）" % [props, expected])
	check(platforms >= 2, "有平台的道具帶單向碰撞")
	check(static_props >= 5, "多數道具沒有每影格開銷（%d）" % static_props)
	var terrain := level.find_child("Terrain", true, false) as Terrain
	check(terrain != null and terrain.get_child_count() > 3, "地形以材質分塊建立")
	var one_way := false
	for body in level.find_children("*", "StaticBody2D", true, false):
		for child in body.get_children():
			if child is CollisionShape2D and (child as CollisionShape2D).one_way_collision and body.get_parent() is PropNode:
				one_way = true
	check(one_way, "道具平台是單向碰撞")
	await end_level(level)

	var gallery := EnvGallery.level_data("materials")
	var level2 := await start_level(gallery)
	check(is_instance_valid(level2.player), "材質畫廊關卡可以進入")
	await frames(10)
	await end_level(level2)


func _test_level_without_environment() -> void:
	var data := LevelData.new()
	data.id = &"env_legacy"
	data.layout_path = EnvGallery.PROPS_MAP
	check(data.environment == null, "沒有指定環境時維持原本的繪製")
	var level := await start_level(data)
	check(is_instance_valid(level.player), "沒有環境主題的關卡照常運作")
	await end_level(level)


## 擺設的接地陰影（BG-63）：站在地上的才有、寬度跟著實際接觸範圍、畫一次不跑每影格。
func _test_prop_grounding() -> void:
	var crate := PropData.new()
	crate.id = &"grounding_probe_crate"
	crate.size = Vector2(32.0, 24.0)
	var rect := Rect2(100.0, 296.0, 32.0, 24.0)
	var prints := PropGrounding.footprints(crate, rect)
	check(prints.size() == 2, "a grounded prop gets a soft body shadow plus a contact core")
	if prints.size() == 2:
		var body: Rect2 = prints[0]["rect"]
		var core: Rect2 = prints[1]["rect"]
		check(is_equal_approx(body.position.y, 320.0 - ShadowPaint.LIP) and is_equal_approx(body.end.y, 320.0 + ShadowPaint.LIP),
				"the shadow of a prop covers the lit edge of the floor and nothing below it")
		check(body.position.x < rect.position.x and body.end.x > rect.end.x and body.size.x <= rect.size.x + PropGrounding.MAX_SPREAD * 2.0,
				"the body shadow is slightly wider than the prop, within the spread limit")
		check(is_equal_approx(core.position.x, rect.position.x) and is_equal_approx(core.end.x, rect.end.x), "the core covers the contact span")
		check(float(prints[0]["alpha"]) < ContactShadow.BASE_ALPHA and float(prints[1]["alpha"]) < ContactShadow.BASE_ALPHA, "prop shadows stay lighter than character shadows")
	var tall := PropData.new()
	tall.id = &"grounding_probe_tall"
	tall.size = Vector2(32.0, 96.0)
	var tall_prints := PropGrounding.footprints(tall, Rect2(100.0, 224.0, 32.0, 96.0))
	check(not tall_prints.is_empty() and not prints.is_empty() and float(tall_prints[0]["alpha"]) > float(prints[0]["alpha"]),
			"taller props sit in a slightly deeper shadow")
	var off := PropData.new()
	off.id = &"grounding_probe_off"
	off.size = Vector2(32.0, 24.0)
	off.ground_shadow = false
	check(PropGrounding.footprints(off, rect).is_empty(), "a prop can opt out in its data")
	off.ground_shadow = true
	off.ripple = true
	check(PropGrounding.footprints(off, rect).is_empty(), "puddles get no shadow")
	off.ripple = false
	off.layer = PropData.Layer.FRONT
	check(PropGrounding.footprints(off, rect).is_empty(), "foreground props get no shadow")
	off.layer = PropData.Layer.BACK
	off.size = Vector2(32.0, 4.0)
	check(PropGrounding.footprints(off, Rect2(100.0, 316.0, 32.0, 4.0)).is_empty(), "flat floor pieces get no shadow")
	check(PropGrounding.footprints(null, rect).is_empty() and PropGrounding.footprints(crate, Rect2(NAN, 0.0, 32.0, 24.0)).is_empty(),
			"missing or broken data yields no shadow instead of an error")
	# 有登記接觸段的擺設：鏡像時接觸段跟著鏡像。
	var spans := ScenerySupport.ground_spans(&"ac_unit")
	var mirrored := ScenerySupport.ground_spans(&"ac_unit", true)
	check(spans.size() == 2 and mirrored.size() == 2 and is_equal_approx(mirrored[0].x, 1.0 - spans[0].y),
			"registered contact spans are mirrored with the prop")
	check(ScenerySupport.ground_spans(&"grounding_probe_unregistered") == PackedVector2Array([Vector2(0.0, 1.0)]),
			"an unregistered prop touches the ground along its whole base")

	var data := EnvGallery.level_data("props")
	var level := await start_level(data)
	var grounding := level.find_child("PropGrounding", true, false) as PropGrounding
	check(grounding != null and grounding.shadow_count() > 0, "the level draws grounding shadows for its standing props")
	if grounding != null:
		check(not grounding.is_processing() and not grounding.is_physics_processing(), "grounding shadows have no per-frame cost")
		check(grounding.z_index > WorldLayers.TERRAIN and grounding.z_index < WorldLayers.ENTITY_BEHIND,
				"grounding shadows sit above the terrain and below pickups and characters")
		var layout := LevelBuilder.parse(data)
		var floating := 0
		for area in grounding.shadow_rects():
			var column := int(floor(area.get_center().x / layout.tile_size))
			var row := int(floor((area.position.y + ShadowPaint.LIP + 1.0) / layout.tile_size))
			if layout.cell(column, row) not in ["#", "=", "~"]:
				floating += 1
		check(floating == 0, "every grounding shadow lies on a supporting surface (%d floating)" % floating)
		var wall_mounted := 0
		for entry in data.load_props():
			if str(entry.get("support", "ground")) != "ground":
				wall_mounted += 1
		check(grounding.shadow_count() <= (level.find_children("*", "PropNode", true, false).size() - wall_mounted) * 6,
				"wall-mounted and hanging props add no shadows")
	await end_level(level)


## 擺設融入場景的共用處理（BG-124）：會動不會動的都有；最低畫質不處理外框；站在地上的才有底部的髒污；自己有火的燈不跟供電。
func _check_prop_blend(moving: Sprite2D, still: Sprite2D) -> void:
	var tier := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	Settings.display_changed.emit()
	for sprite: Sprite2D in [moving, still]:
		var material := sprite.material as ShaderMaterial
		check(material != null and "PROP_BLEND(" in material.shader.code and float(material.get_shader_parameter(&"rim")) > 0.0, "every prop is drawn with the shared blend")
	Settings.set_light_quality(LightQuality.Tier.LOW)
	Settings.display_changed.emit()
	check(is_zero_approx(float((still.material as ShaderMaterial).get_shader_parameter(&"rim"))), "the lowest quality skips the outline work")
	Settings.set_light_quality(tier)
	Settings.display_changed.emit()
	var crate := PropLibrary.find(&"crates_stack")
	var grime: Array[float] = []
	for standing in [true, false]:
		var node := PropNode.new()
		node.setup(crate, Vector2(-6000.0, -5000.0), false, standing)
		runner.add_child(node)
		var amount: Variant = (node.get_child(0) as Sprite2D).get_instance_shader_parameter(&"stand_px")
		grime.append(float(amount) if amount != null else 0.0)
		node.queue_free()
	check(grime[0] > 0.0 and is_zero_approx(grime[1]), "only a prop standing on the ground gets a dirty foot (%s)" % [grime])


## 會搖的擺設被帶動（BG-64）：穿過與爆炸會多擺一下再回彈停下，幅度有上限，靜止時不處理，「減少動態」時不加。
func _test_sway_kick() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var base := PropLibrary.find(&"street_lamp")
	var swing := base.duplicate() as PropData
	swing.sway = 1.5
	swing.sway_hang = true
	var still := base.duplicate() as PropData
	still.sway = 0.0
	var holder := Node2D.new()
	runner.add_child(holder)
	holder.position = Vector2(-6000.0, -6000.0)
	var prop := PropNode.new()
	prop.setup(swing, Vector2(100.0, 100.0))
	holder.add_child(prop)
	var rigid := PropNode.new()
	rigid.setup(still, Vector2(300.0, 100.0))
	holder.add_child(rigid)
	var kick := prop.find_child("SwayKick", false, false) as SwayKick
	check(kick != null and rigid.find_child("SwayKick", false, false) == null, "only props that sway can be pushed")
	if kick == null:
		holder.queue_free()
		Settings.set_reduce_ui_motion(previous_motion)
		return
	check(kick.is_resting() and is_zero_approx(kick.offset()), "an untouched prop does no per-frame work")
	check(kick.process_mode == Node.PROCESS_MODE_INHERIT, "a pushed prop pauses with the game")
	check(kick.collision_layer == Layers.SWAYING and not kick.monitorable and (kick.collision_mask & Layers.WORLD) == 0,
			"the push sensor is not a collider: it blocks nothing and ignores terrain")
	var sprite := prop.get_child(0) as Sprite2D
	check(sprite.material == PropNode.body_material(swing, sprite.texture), "a pushable prop still shares one material per kind")
	_check_prop_blend(sprite, rigid.get_child(0) as Sprite2D)

	kick.push(0.3)
	var light_peak := await _sway_peak(kick)
	check(light_peak > 0.2 and kick.is_resting() and is_zero_approx(kick.offset()), "a light push swings the prop and it settles back to rest")
	check(is_zero_approx(float(sprite.get_instance_shader_parameter(SwayKick.KICK_PARAM))), "no offset is left on the sprite after it settles")
	kick.push(1.0)
	var full_peak := await _sway_peak(kick)
	check(full_peak > light_peak * 1.5, "a faster pass swings it further than a slow one (%.2f vs %.2f)" % [full_peak, light_peak])
	for i in 30:
		kick.push(2.0)
	var stacked_peak := await _sway_peak(kick)
	check(stacked_peak <= SwayKick.MAX_OFFSET + 0.001 and kick.is_resting(), "repeated pushes stay within the limit and still settle")

	var runner_body := CharacterBody2D.new()
	runner_body.velocity = Vector2(-SwayKick.FULL_SPEED, 0.0)
	holder.add_child(runner_body)
	kick.body_entered.emit(runner_body)
	check(await _sway_first_move(kick) < 0.0, "a body passing leftward pushes the prop to the left")
	await _sway_peak(kick)
	runner_body.queue_free()

	var center := prop.global_position + swing.size * 0.5
	kick.blast(center + Vector2(-30.0, 0.0), 40.0)
	check(await _sway_first_move(kick) > 0.0, "an explosion on the left throws the prop to the right")
	var near_peak := maxf(await _sway_peak(kick), absf(kick.offset()))
	kick.blast(center + Vector2(-100.0, 0.0), 40.0)
	var far_peak := await _sway_peak(kick)
	check(far_peak > 0.0 and far_peak < near_peak, "a farther explosion pushes less (%.2f vs %.2f)" % [far_peak, near_peak])
	kick.blast(center + Vector2(-40.0 * SwayKick.BLAST_REACH - 10.0, 0.0), 40.0)
	check(kick.is_resting(), "an explosion out of reach does nothing")
	Fx.explosion(center + Vector2(20.0, 0.0), 40.0, 0, Combat.Team.PLAYER, &"test_sway_kick")
	await frames(2)
	check(not kick.is_resting() or Fx._container == null, "a real explosion reaches the props around it")
	await _sway_peak(kick)

	var space := prop.get_world_2d().direct_space_state
	SwayKick.graze(space, center - Vector2(200.0, 0.0), center + Vector2(200.0, 0.0))
	check(await _sway_first_move(kick) > 0.0, "a bullet flying past pushes the prop the way it flies")
	await _sway_peak(kick)
	SwayKick.graze(space, center, center + Vector2(200.0, 0.0))
	check(kick.is_resting(), "the same bullet does not push it again on its way out")
	SwayKick.graze(space, center - Vector2(200.0, 200.0), center - Vector2(0.0, 200.0))
	check(kick.is_resting(), "a bullet that misses moves nothing")

	Settings.set_reduce_ui_motion(true)
	kick.push(1.0)
	check(kick.is_resting(), "reduce motion keeps only the wind sway")
	Settings.set_reduce_ui_motion(previous_motion)
	kick.push(NAN)
	check(kick.is_resting(), "a broken push value is ignored")
	var none: Array[CanvasItem] = []
	var one: Array[CanvasItem] = [sprite]
	check(SwayKick.attach(prop, none, Rect2(0, 0, 10, 10), 1.0) == null and SwayKick.attach(prop, one, Rect2(0, 0, 10, 10), NAN) == null
			and SwayKick.attach(prop, one, Rect2(0, 0, 0, 10), 1.0) == null, "invalid sway data builds no sensor and keeps the prop")
	holder.queue_free()
	await frames(2)


## 等擺設開始移動，回傳第一個不是零的位移（正＝往右）；遊戲時間被放慢時多等幾格，不靠固定影格數。
func _sway_first_move(kick: SwayKick) -> float:
	for i in 300:
		if not is_zero_approx(kick.offset()) or kick.is_resting():
			break
		await frames(1)
	return kick.offset()


## 等擺設回彈到停下，回傳過程中離原位最遠的距離（像素）；太久沒停就記一筆失敗。
func _sway_peak(kick: SwayKick) -> float:
	var peak := 0.0
	for i in 900:
		peak = maxf(peak, absf(kick.offset()))
		if kick.is_resting():
			return peak
		await frames(1)
	check(false, "a pushed prop comes to rest within a few seconds")
	return peak


## 第一章（NE-40）：六個區段的主題、道具擺放不遮住敵人與危險物、不卡進地形、覆蓋區的材質存在。
func _test_chapter_one() -> void:
	var data := load("res://data/levels/level_01.tres") as LevelData
	check(data.environment != null, "第一章指定了環境主題")
	check(data.environment.validate().is_empty(), "第一章環境主題通過檢查：%s" % ", ".join(data.environment.validate()))
	var labels: PackedStringArray = []
	for zone in data.environment.zones:
		labels.append(zone.label)
	for expected in ["屋頂巷弄", "霓虹市集", "貨運站", "設施入口", "停電走廊", "頭目機庫"]:
		check(labels.has(expected), "第一章有「%s」區段" % expected)
	var layout := LevelBuilder.parse(data)
	var props := data.load_props()
	check(props.size() >= 60, "第一章擺了足夠的道具（%d）" % props.size())
	var categories: Dictionary[StringName, int] = {}
	var danger: Array[Rect2] = []
	for cells in layout.spike_rects + layout.laser_rects:
		danger.append(layout.cells_to_pixels(cells))
	var enemy_boxes: Array[Rect2] = []
	for spawn in layout.spawns:
		enemy_boxes.append(Rect2(spawn["position"] + Vector2(-14, -44), Vector2(28, 44)))
	var solids: Array[Rect2] = []
	for cells in layout.solid_rects:
		solids.append(layout.cells_to_pixels(cells))
	var unresolved := 0
	for entry in props:
		var prop := PropLibrary.find(StringName(str(entry["id"])), data.environment.prop_dir)
		if prop == null:
			unresolved += 1
			continue
		categories[prop.category] = categories.get(prop.category, 0) + 1
		var placed := PropPlacement.resolve(entry, prop, layout)
		if placed.is_empty():
			unresolved += 1
			continue
		var rect: Rect2 = placed["rect"]
		if prop.layer == PropData.Layer.FRONT:
			for box in enemy_boxes:
				check(not rect.intersects(box), "前層道具 %s（第 %d 欄）不遮住敵人" % [prop.id, int(entry["x"])])
			for hazard in danger:
				check(not rect.intersects(hazard), "前層道具 %s（第 %d 欄）不遮住危險物" % [prop.id, int(entry["x"])])
		if prop.platform.size.x > 0.0:
			var platform := Rect2(rect.position + prop.platform.position, prop.platform.size)
			for solid in solids:
				check(not platform.intersects(solid), "道具 %s 的平台（第 %d 欄）沒有卡進地形" % [prop.id, int(entry["x"])])
	check(unresolved == 0, "第一章所有道具都找得到資料且站得到地表（%d 個有問題）" % unresolved)
	for category in [&"rooftop", &"street", &"cargo", &"facility", &"hangar"]:
		check(categories.get(category, 0) >= 3, "第一章用到 %s 類道具" % category)
	for region in data.load_regions():
		var path := "res://data/environment/materials/%s.tres" % region["material"]
		check(ResourceLoader.exists(path), "覆蓋區材質 %s 存在" % region["material"])
		var solid_cells := 0
		for y in range(int(region["y0"]), int(region["y1"]) + 1):
			for x in range(int(region["x0"]), int(region["x1"]) + 1):
				if layout.cell(x, y) == LevelBuilder.SOLID:
					solid_cells += 1
		check(solid_cells > 0, "覆蓋區 %s（%d,%d）蓋在實心格上" % [region["material"], int(region["x0"]), int(region["y0"])])


func _test_backdrop_import_scale() -> void:
	var layer := BackdropLayer.new()
	layer.texture_scale = 4
	layer.source_width = 128
	var texture := ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	check(is_equal_approx(layer.pixel_scale(texture) * texture.get_width(), 32.0), "視差背景縮小匯入後仍保持原本世界寬度")
	layer.source_width = 0
	check(is_equal_approx(layer.pixel_scale(texture), 0.25), "舊背景資料未記錄來源尺寸時保留原倍率")
	check(is_equal_approx(StageLayers.sprite_scale({"source_width": 128, "scale": 0.25}, texture) * texture.get_width(), 32.0), "舞台縮圖不改家具世界寬度")
	check(is_equal_approx(StageLayers.sprite_scale({"scale": 0.25}, texture), 0.25), "舊舞台資料保留原倍率")


func _test_local_water_flow() -> void:
	var source := load("res://data/environment/scene_props/anchor_phone_booth/anchor_phone_booth__gutter_downpipe.tres") as PropData
	check(source != null and source.local_flow_valid(), "電話亭水流來源與承接面有效")
	if source == null:
		return
	var prop := PropNode.new()
	prop.setup(source, Vector2(80, 80), true)
	runner.add_child(prop)
	var flow: Node = prop.get_node("LocalWaterFlow")
	check(flow != null and flow._materials.size() == 2, "base 與 glow 各一局部材質，不新增貼圖粒子")
	check((prop.get_child(0) as Sprite2D).flip_h and prop._glow_sprite.flip_h, "base 與 glow 同步鏡像，shader 沿來源 UV 選區")
	prop.scale = Vector2(2, 2)
	check(prop.steam_world_position().is_equal_approx(prop.to_global(Vector2(source.size.x - source.steam_offset.x, source.steam_offset.y))), "噴口座標支援鏡像與父縮放")
	# Headless suite cameras vary after other suites. Isolate the pause clock
	# from asynchronous visibility notifications; real visibility is exercised
	# by the chapter rendering probe and its ten zone transitions.
	for child in prop.get_children():
		if child is VisibleOnScreenNotifier2D:
			child.queue_free()
	await _motion_process_frames(2)
	flow.on_screen = true
	await _motion_process_frames(3)
	var clock: float = flow.clock
	runner.get_tree().paused = true
	await _motion_process_frames(3)
	check(is_equal_approx(flow.clock, clock), "真 SceneTree 暫停停止水流時鐘")
	runner.get_tree().paused = false
	flow.on_screen = true
	await _motion_process_frames(3)
	print("BG25_TEST_RESUME before=%f after=%f" % [clock, flow.clock])
	check(flow.clock > clock, "恢復後水流繼續")
	flow.on_screen = false
	clock = flow.clock
	await _motion_process_frames(3)
	check(is_equal_approx(flow.clock, clock), "離開視野停止局部時計")
	var weak: WeakRef = weakref(flow)
	prop.queue_free()
	await _motion_process_frames(2)
	check(weak.get_ref() == null, "切區釋放局部元件與材質")
	var bad := source.duplicate() as PropData
	bad.flow_region = Rect2(-1, 0, 1, 1)
	check(not bad.local_flow_valid() and not bad.validate().is_empty(), "損毀 UV 被驗證攔下")
	var fallback := PropNode.new()
	fallback.setup(bad, Vector2.ZERO)
	runner.add_child(fallback)
	check(not fallback.has_node("LocalWaterFlow"), "無效區域退回靜態原圖")
	fallback.queue_free()
	await _motion_process_frames(2)


func _motion_process_frames(count: int) -> void:
	for frame in count:
		await runner.get_tree().process_frame


func _test_kettle_steam_anchor() -> void:
	var data := load("res://data/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__kettle_stove.tres") as PropData
	check(data.steam and data.steam_offset.is_equal_approx(Vector2(1.5, 7.5)), "壺嘴蒸汽從左側真出氣口開始")
	check(data.steam_spread_valid() and is_equal_approx(data.steam_spread, 0.25), "小壺嘴不沿用排水孔的寬散布")
	for mirrored in [false, true]:
		var prop := PropNode.new()
		prop.setup(data, Vector2(120, 60), mirrored)
		prop.scale = Vector2(1.5, 2)
		runner.add_child(prop)
		var x: float = data.size.x - 1.5 if mirrored else 1.5
		check(prop.steam_world_position().is_equal_approx(prop.to_global(Vector2(x, 7.5))), "壺嘴接點與鏡像縮放本體相同")
		check(is_equal_approx(prop._steam_spread, 0.25), "壺嘴實體採用局部半徑")
		prop.queue_free()
	await _motion_process_frames(2)
	var bad := data.duplicate() as PropData
	bad.steam_spread = NAN
	check(not bad.steam_spread_valid() and not bad.validate().is_empty(), "損毀散布資料被驗證攔下")
	var fallback := PropNode.new()
	fallback.setup(bad, Vector2.ZERO)
	runner.add_child(fallback)
	check(is_equal_approx(fallback._steam_spread, 2.0), "非法散布退回既有預設")
	fallback.queue_free()
	await _motion_process_frames(2)


## 角色腳下的接觸陰影（BG-29）：落在實際的支撐面上；離地越高越散越淡；太高或腳下沒有地就不畫；
## 站在邊緣時不懸空；上層有地板時不穿到下一層。
func _test_contact_shadow() -> void:
	var world := Node2D.new()
	runner.add_child(world)
	world.position = Vector2(-4000.0, -4000.0)
	var upper := _shadow_floor(world, Rect2(0.0, 100.0, 200.0, 16.0))
	var lower := _shadow_floor(world, Rect2(0.0, 300.0, 400.0, 16.0))
	var body := Node2D.new()
	world.add_child(body)
	body.position = Vector2(100.0, 100.0)
	var shadow := ContactShadow.attach(body, 12.0)
	await physics_frames(3)
	var grounded := shadow.world_rect()
	check(shadow.is_cast() and absf(grounded.position.y - (world.position.y + 100.0 - ContactShadow.SURFACE_LIP)) < 0.5,
			"contact shadow lies on the floor under the feet")
	check(grounded.size.x > 20.0 and is_equal_approx(grounded.end.y, world.position.y + 100.0 + ShadowPaint.LIP), "grounded shadow spans the footprint and ends at the front edge of the floor")
	body.position = Vector2(100.0, 40.0)
	await physics_frames(3)
	var raised := shadow.world_rect()
	check(shadow.is_cast() and raised.size.x > grounded.size.x + 1.0 and shadow._strength < 0.8 and is_equal_approx(raised.position.y, grounded.position.y),
			"jumping keeps the shadow on the same floor, wider and fainter")
	body.position = Vector2(100.0, 100.0 - ContactShadow.MAX_DROP - 20.0)
	await physics_frames(3)
	check(not shadow.is_cast(), "no shadow when the floor is farther than the maximum drop")
	body.position = Vector2(198.0, 100.0)
	await physics_frames(3)
	var edge := shadow.world_rect()
	check(shadow.is_cast() and edge.end.x <= world.position.x + 200.0 + 4.0 and edge.size.x < grounded.size.x - 4.0,
			"standing on a ledge keeps the shadow on the ledge instead of hanging in the air")
	check(absf(edge.position.y - grounded.position.y) < 0.5, "a shadow on the upper floor does not fall through to the floor below")
	body.position = Vector2(300.0, 290.0)
	await physics_frames(3)
	check(shadow.is_cast() and absf(shadow.world_rect().position.y - (world.position.y + 300.0 - ContactShadow.SURFACE_LIP)) < 0.5,
			"the shadow follows the character onto the lower floor")
	body.position = Vector2(600.0, 100.0)
	await physics_frames(3)
	check(not shadow.is_cast(), "no shadow over a pit")
	body.position = Vector2(100.0, 100.0)
	await physics_frames(3)
	check(shadow.is_cast() and shadow.world_rect().is_equal_approx(grounded),
			"returning from a pit reacquires the same support and footprint")
	shadow.half_width = 24.0
	await physics_frames(3)
	check(shadow.world_rect().size.x > grounded.size.x * 1.9,
			"a wider pose updates the existing support probes and footprint")
	var light := LightKit.create_point_light(Color.WHITE, 100.0, 1.0)
	light.position = body.position + Vector2(40.0, -20.0)
	world.add_child(light)
	ContactShadow._lights_frame = -1
	shadow._light_timer = 0.0
	await physics_frames(20)
	check(shadow._shift < 0.0 and shadow._shift_alpha > 0.0, "a nearby right-hand scene light shifts contact shadow left")
	light.enabled = false
	shadow._light_timer = 0.0
	await physics_frames(20)
	check(is_zero_approx(shadow._shift), "a disabled scene light no longer shifts the contact shadow")
	# 開槍與爆炸的閃光：亮著的那幾格影子立刻跟著它走，滅了就回去。
	light.add_to_group(LightKit.FLASH_LIGHTS)
	light.remove_from_group(LightKit.SCENE_LIGHTS)
	light.position = body.position + Vector2(-40.0, -20.0)
	light.enabled = true
	await physics_frames(2)
	check(shadow._shift > 0.0, "a flash on the left throws the shadow to the right at once")
	light.enabled = false
	await physics_frames(20)
	check(is_zero_approx(shadow._shift), "the shadow of a flash is gone with the flash")
	# 台階：每一階畫在自己的高度，往背光側拖出去的影子不會懸在缺口上。
	var step := _shadow_floor(world, Rect2(200.0, 112.0, 60.0, 16.0))
	body.position = Vector2(196.0, 100.0)
	shadow.half_width = 12.0
	await physics_frames(3)
	check(shadow._spans.size() == 2 and is_equal_approx(shadow._spans[1].z - shadow._spans[0].z, 12.0), "on a step each part of the shadow lies on its own surface")
	check(shadow._spans.size() == 2 and absf(shadow._spans[0].y - 4.0) < 0.6, "the shadow on a step ends exactly at its edge instead of darkening the wall beside it: %s" % [shadow._spans])
	# 跳起來時身體的一側擦過旁邊的平台：影子仍然留在正下方的地面。
	var beside := [_shadow_floor(world, Rect2(700.0, 200.0, 200.0, 16.0)), _shadow_floor(world, Rect2(800.0, 120.0, 60.0, 16.0))]
	body.position = Vector2(794.0, 100.0)
	await physics_frames(3)
	check(Array(shadow._spans).any(func(span: Vector3) -> bool: return absf(span.z - 100.0) < 1.0 and span.x < -11.0 and span.y > 11.0),
			"jumping past a platform keeps the shadow on the ground right below: %s" % [shadow._spans])
	for floor_body: Node in beside:
		floor_body.queue_free()
	check(ContactShadow.air_strength(0.0) == 1.0 and ContactShadow.air_strength(0.7) >= 0.45 and ContactShadow.air_strength(1.0) == 0.0,
			"the shadow of a jump stays visible up to its highest point and fades out at the end")
	step.queue_free()
	upper.queue_free()
	lower.queue_free()
	world.queue_free()


## 穿著外套走出當舖，衣帽架的紀錄就清掉，回去還能再掛一次（NE-570）。出店門的每一區都要清；浴室不清。
func _test_leaving_takes_the_jacket() -> void:
	const HUNG := &"ch6_jacket_hung"
	var shop := load("res://data/levels/ch6_pawnshop.tres") as LevelData
	for portal: PortalData in shop.legend.values().filter(func(entry: Variant) -> bool: return entry is PortalData):
		var next := load(portal.target_level) as LevelData
		check(next.jacket_off_flag == HUNG or next.jacket_taken_flag == HUNG, "%s knows about the jacket on the rack" % next.id)
	var before: bool = GameState.has_flag(HUNG)
	GameState.set_flag(HUNG, true, false)
	var bath: Level = await spawn_level(load("res://data/levels/ch6_pawnshop_bath.tres"))
	check(GameState.has_flag(HUNG), "the jacket stays on the rack while she is in the bathroom")
	await end_level(bath)
	GameState.set_flag(HUNG, true, false)
	var alley: Level = await spawn_level(load("res://data/levels/ch5_back_alley.tres"))
	check(not GameState.has_flag(HUNG), "outside she is wearing it, so the rack is empty")
	await end_level(alley)
	check(preload("res://game/story_result_sources.gd").repeatable("ch6_t_jacket_hang", Story._scenes, Story._scene_sources), "she can hang it up again")
	GameState.set_flag(HUNG, before, false)


## 會依劇情拿掉的擺設（病床）自己帶著陰影：不在整區那一份裡，東西一藏起來影子也不見（BG-141）。
func _test_removed_prop_shadow() -> void:
	var relayed_before := GameState.has_flag(&"ali_call_relayed")
	GameState.set_flag(&"ali_call_relayed", true, false)  # 床要等電話轉接過才會出現
	GameState.set_flag(&"ch6_lamp_bed_moved", false, false)
	var level: Level = await spawn_level(load("res://data/levels/ch6_ward_reception.tres"))
	var bed := level.find_child("nursing_ward__ward_bed", true, false) as PropNode
	check(bed != null, "the ward has the bed")
	if bed != null:
		var carried: Array[Node] = bed.get_children().filter(func(child: Node) -> bool: return child is PropGrounding.Carried)
		check(carried.size() == 1 and (carried[0] as CanvasItem).is_visible_in_tree(), "the bed carries its own shadow")
		GameState.set_flag(&"ch6_lamp_bed_moved", true, false)
		await frames(2)
		check(carried.size() == 1 and not (carried[0] as CanvasItem).is_visible_in_tree(), "no shadow stays on the floor after the bed is gone")
	GameState.set_flag(&"ch6_lamp_bed_moved", false, false)
	GameState.set_flag(&"ali_call_relayed", relayed_before, false)
	await end_level(level)


## 被牆與地面完全蓋住的遠景不畫（NE-581）：上下相接的牆當成一整塊，地圖以外一律照畫。
func _test_opaque_cover() -> void:
	var layout := LevelLayout.new()
	layout.rows = PackedStringArray(["........", "........", "........", "########"])
	layout.width = 8
	layout.height = 4
	var walls: Array[Rect2] = [Rect2(0.0, 24.0, 64.0, 40.0), Rect2(0.0, 0.0, 64.0, 24.0)]
	var cover := OpaqueCover.new(layout, walls)
	check(not cover.open_rect(Rect2(4.0, 4.0, 56.0, 56.0)).has_area(), "nothing behind a closed wall is drawn")
	check(cover.open_rect(Rect2(32.0, 0.0, 64.0, 64.0)) == Rect2(64.0, 0.0, 32.0, 48.0), "only the part beside the wall and above the ground is drawn")
	check(cover.open_rect(Rect2(-8.0, 0.0, 40.0, 40.0)).position.x < 0.0, "outside the map the backdrop stays")


## 牆上的影子只落在投影的人站的那塊地板上（BG-141）：每一格記著底下最近的地面，平台那一格看到的是下一層。
func _test_wall_shadow_floors() -> void:
	var layout := LevelLayout.new()
	layout.rows = PackedStringArray(["....", ".==.", "....", "####"])
	layout.width = 4
	layout.height = 4
	var image := WallShadows.floor_map(layout).get_image()
	check(image.get_size() == Vector2i(4, 4), "the floor map has one pixel per map cell")
	check(is_equal_approx(image.get_pixel(1, 0).r, 16.0) and is_equal_approx(image.get_pixel(0, 0).r, 48.0), "above a platform the floor is the platform, beside it the ground")
	check(is_equal_approx(image.get_pixel(1, 1).r, 48.0) and is_equal_approx(image.get_pixel(1, 2).r, 48.0), "under a platform the floor is the ground below")
	check(WallShadows.floor_map(null).get_image().get_pixel(0, 0).r >= WallShadows.NO_FLOOR, "without a map nothing cuts the shadows")


## 燈越低影子拖得越長，正上方的燈不拖，照不到或在腳下的燈沒有影子。
## 走道下方的補光：環境越亮補得越少、亮材質補得比暗材質少；光源貼圖攤成兩個通道後亮度不變。
func _test_ground_face() -> void:
	check(GroundFace.fill_for(0.1) > GroundFace.fill_for(0.4) and is_zero_approx(GroundFace.fill_for(0.8)), "the ground front is lifted only where the zone is dark")
	var gains: Array[float] = []
	for level: float in [0.15, 0.6]:
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(Color(level, level, level))
		gains.append(GroundFace.gain_for("test://%s" % level, ImageTexture.create_from_image(image)))
	check(gains[0] > gains[1] * 5.0 and gains[0] <= GroundFace.MAX_GAIN, "a bright floor material is lifted far less than a dark one: %s" % [gains])
	var light := LightKit.light_texture().gradient
	var soft := LightKit.soft_texture().gradient
	for at: float in [0.0, 0.25, 0.5, 0.8, 0.95]:
		var sampled := light.sample(at)
		check(absf(sampled.r * sampled.a - soft.sample(at).a) < 0.02, "a light keeps its brightness at %.2f of its reach" % at)


func _test_shadow_lean() -> void:
	var feet := Vector2(0.0, 0.0)
	var overhead := ShadowPaint.lean(Vector2(0.0, -80.0), 200.0, 1.0, feet)
	var side := ShadowPaint.lean(Vector2(-60.0, -80.0), 200.0, 1.0, feet)
	var low := ShadowPaint.lean(Vector2(-60.0, -40.0), 200.0, 1.0, feet)
	check(is_zero_approx(overhead.x) and overhead.y > 0.0, "a lamp straight above leaves the shadow at the feet")
	check(side.x > 5.0 and low.x > side.x and low.x <= ShadowPaint.MAX_LEAN, "a lower lamp throws a longer shadow away from it")
	check(ShadowPaint.lean(Vector2(0.0, -300.0), 200.0, 1.0, feet) == Vector2.ZERO and ShadowPaint.lean(Vector2(10.0, 30.0), 200.0, 1.0, feet) == Vector2.ZERO,
			"a lamp out of reach or below the feet throws no shadow")


func _shadow_floor(parent: Node2D, rect: Rect2) -> StaticBody2D:
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = Layers.WORLD
	floor_body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var node := CollisionShape2D.new()
	node.shape = shape
	node.position = rect.get_center()
	floor_body.add_child(node)
	parent.add_child(floor_body)
	return floor_body


## 關卡固定物件的貼圖（BG-21）：六張都讀得到、依世界尺寸縮放或平鋪；缺圖時回傳 null 讓物件退回簡單畫法。
func _test_fixture_art() -> void:
	FixtureArt.clear_cache()
	for id: StringName in [&"door_steel", &"ladder_segment", &"switch_box_on", &"switch_box_off", &"breakable_wall", &"gate_shutter"]:
		check(FixtureArt.texture(id) != null, "fixture texture loads: " + String(id))
	var holder := Node2D.new()
	runner.add_child(holder)
	var door := FixtureArt.attach(holder, &"door_steel", Vector2(-14.0, -48.0), Vector2(28.0, 48.0))
	check(door != null and door.show_behind_parent and (door.texture.get_size() * door.scale).is_equal_approx(Vector2(28.0, 48.0)),
			"a fixture sprite is scaled to its world size and sits behind its owner")
	var ladder := FixtureArt.attach(holder, &"ladder_segment", Vector2(-10.0, -152.0), Vector2(20.0, 152.0), true)
	check(ladder != null and ladder.region_enabled and ladder.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED
			and (ladder.region_rect.size * ladder.scale).is_equal_approx(Vector2(20.0, 152.0)), "a tiled fixture repeats at its native density")
	FixtureArt.resize(ladder, Vector2(20.0, 40.0), true)
	check((ladder.region_rect.size * ladder.scale).is_equal_approx(Vector2(20.0, 40.0)), "a tiled fixture can be resized")
	RigLibrary.texture(FixtureArt.FOLDER + "test_missing_prop_fixture.png")
	check(FixtureArt.attach(holder, &"test_missing_prop_fixture", Vector2.ZERO, Vector2(8.0, 8.0)) == null,
			"a missing fixture texture returns null even when the shared cache has a placeholder")
	holder.queue_free()
	FixtureArt.clear_cache()


## 序章訓練器材的圖（BG-37）：四種器材都有圖、底部貼在腳底、大小對主角身高合理；被打中會晃再停下來；
## 訓練器的手臂後拉、朝玩家那一邊出手、再收回；沒有對應資料的種類回傳 null，訓練站退回簡單畫法。
func _test_training_art() -> void:
	TrainingArt.clear_cache()
	var holder := Node2D.new()
	runner.add_child(holder)
	var hero_height := 58.0
	for key: String in ["target", "dummy", "trainer", "dash_line"]:
		var art := TrainingArt.build(holder, key)
		check(art != null and art.show_behind_parent, "training art builds behind its station: " + key)
		if art == null:
			continue
		var body := art.get_child(0) as PropNode
		check(body != null and body.data != null and absf(body.position.y + body.data.size.y) < 0.01
				and absf(body.position.x + body.data.size.x * 0.5) < 0.01, "training art stands on the station's feet: " + key)
		check(body != null and body.data.size.y > hero_height * 0.75 and body.data.size.y < hero_height * 1.25,
				"training equipment is about as tall as the hero: " + key)
		check(art.lamp_at.y < -body.data.size.y * 0.5, "the state lamp sits on the upper half of the equipment: " + key)
		check(not art.is_processing(), "idle training art does not run every frame: " + key)
	var target := TrainingArt.build(holder, "target")
	target.hit(1.0)
	check(target.is_processing(), "a hit starts the sway")
	var peak := 0.0
	for i in 240:
		await runner.get_tree().process_frame
		if target.rotation < peak - 0.01:
			break
		peak = maxf(peak, target.rotation)
	check(peak > deg_to_rad(2.0) and peak < deg_to_rad(15.0), "a hit from the left tips the target to the right within its limit (peak %.3f rad)" % peak)
	for i in 240:
		if not target.is_processing():
			break
		await runner.get_tree().process_frame
	check(not target.is_processing() and target.rotation == 0.0, "the sway settles upright and stops updating")
	# 掉格時（一格 0.25 秒）彈簧不能算爆：幅度仍在上限內，最後一樣停下來。
	target.hit(-1.0)
	var worst := 0.0
	for i in 40:
		target._process(0.25)
		worst = maxf(worst, absf(target.rotation))
	check(worst < deg_to_rad(15.0) and target.rotation == 0.0 and not target.is_processing(),
			"the sway stays bounded and settles even with very long frames (worst %.3f rad)" % worst)
	var trainer := TrainingArt.build(holder, "trainer")
	var left := trainer.get_node_or_null("ArmLeft") as Node2D
	var right := trainer.get_node_or_null("ArmRight") as Node2D
	check(left != null and right != null and is_equal_approx(left.rotation, -right.rotation) and right.rotation > 0.0,
			"the trainer has two mirrored arms hanging at rest")
	if left != null and right != null:
		var rest := right.rotation
		trainer.set_arm_phase(&"warn")
		for i in 90:
			await runner.get_tree().process_frame
		check(right.rotation < 0.0 and is_equal_approx(left.rotation, -right.rotation), "both arms pull back and up during the warning")
		var pulled := right.rotation
		trainer.set_arm_phase(&"strike", -1)
		for i in 30:
			await runner.get_tree().process_frame
		check(absf(left.rotation) < absf(pulled) * 0.5 and is_equal_approx(right.rotation, rest),
				"the strike swings the arm on the player's side and the other arm returns to rest")
		trainer.set_arm_phase(&"rest")
		for i in 120:
			if not trainer.is_processing():
				break
			await runner.get_tree().process_frame
		check(not trainer.is_processing() and is_equal_approx(left.rotation, -rest), "the arms return to rest and stop updating")
	check(TrainingArt.build(holder, "reach") == null and TrainingArt.build(holder, "test_missing_kind") == null,
			"a kind without art returns null so the station keeps its simple drawing")
	for id: StringName in [&"training_range__steel_target", &"training_range__striker_arm"]:
		var prop := PropLibrary.find(id, TrainingArt.DEFAULT_PACK)
		var original := prop.texture
		var children := holder.get_child_count()
		prop.texture = "res://art/environment/test_missing_prop_training.png"
		RigLibrary.texture(prop.texture)
		var missing := TrainingArt.build(holder, "target" if id == &"training_range__steel_target" else "trainer")
		prop.texture = original
		check(missing == null and holder.get_child_count() == children,
				"missing body or arm texture keeps the original station drawing without partial nodes: " + String(id))
	holder.queue_free()
	TrainingArt.clear_cache()


## 來電的電話亭（NE-569）：沒有來電時燈熄著、沒有聲音；來電時燈亮、鈴聲跟著亭子；接過就都停。
func _check_booth_ring(holder: Node2D) -> void:
	var calls := &"ch6_broadcast_settled"
	var answered := &"ch6_shen_call_answered"
	for flag: StringName in [calls, answered]:
		GameState.set_flag(flag, false, false)
	var booth := PropReaction.attach(holder, "ch6_booth_ring", Vector2(23.8, 75.0))
	var rings := func() -> bool: return Ambience.prop_loops.has_emitter(&"phone", booth)
	check(booth != null and not booth._lamp_lit() and not booth._light.visible and not rings.call(), "a booth without a call is dark and quiet")
	GameState.set_flag(calls, true, false)
	check(booth._lamp_lit() and booth._light.visible and rings.call(), "the incoming call lights the telephone and rings from the booth")
	GameState.set_flag(answered, true, false)
	check(not booth._lamp_lit() and not booth._light.visible and not rings.call(), "answering stops the light and the ringing")
	for flag: StringName in [calls, answered]:
		GameState.set_flag(flag, false, false)


## 擺設依劇情旗標換樣子（NE-240）：交接櫃的燈依交盤進度換色；玩家在場時回執才一格一格送出來，
## 進關卡時旗標已成立就直接是結果、不重播；回執被拿走就不見；不存在的反應回傳 null，擺設照常。
func _test_prop_reaction() -> void:
	PropReaction.clear_cache()
	var delivered := &"ch1_disk_delivered"
	var taken := &"ch1_disk_receipt_taken"
	var had_delivered := GameState.has_flag(delivered)
	var had_taken := GameState.has_flag(taken)
	GameState.set_flag(delivered, false, false)
	GameState.set_flag(taken, false, false)
	var holder := Node2D.new()
	runner.add_child(holder)
	_check_pump_panel_lamp(holder)
	_check_booth_ring(holder)
	var size := Vector2(19.5, 57.0)
	var reaction := PropReaction.attach(holder, "handoff_cabinet", size)
	check(reaction != null, "the handoff cabinet reaction is defined")
	if reaction != null:
		await runner.get_tree().process_frame
		var waiting := reaction._lamp_color()
		check(waiting.b > waiting.r and not reaction._paper_shown and reaction.is_processing(),
				"before the hand-in the cabinet lamp is blue and breathing, with no paper")
		check(Rect2(Vector2.ZERO, size).has_point(reaction._lamp_at) and Rect2(Vector2.ZERO, size).has_point(reaction._paper_at),
				"the lamp and the paper slot sit on the cabinet")
		# 動作做到一半先看得到結果（NE-686）；那段演出不在了就照旗標還原。
		reaction.preview(delivered)
		check(reaction._paper_shown and not GameState.has_flag(delivered) and reaction._lamp_color().r > reaction._lamp_color().b, "the cabinet reacts before the result is saved")
		reaction._preview_request = -1
		await runner.get_tree().process_frame
		await runner.get_tree().process_frame
		check(not reaction._paper_shown and reaction._preview.is_empty() and reaction._lamp_color().b > reaction._lamp_color().r, "a cancelled hand-in puts the cabinet back to waiting")
		GameState.set_flag(delivered, true, false)
		check(reaction._paper_shown and reaction._paper_progress == 0.0 and reaction._lamp_color().r > reaction._lamp_color().b,
				"handing the disk in while the player is there starts feeding the receipt and turns the lamp amber")
		for i in 240:
			if reaction._paper_progress >= 1.0:
				break
			await runner.get_tree().process_frame
		check(reaction._paper_progress >= 1.0 and not reaction.is_processing(), "the receipt finishes feeding and the cabinet stops updating")
		var carrier := Node2D.new()
		holder.add_child(carrier)
		var outsider := Node2D.new()
		holder.add_child(outsider)
		var original_tip := reaction.paper_tip_global()
		var paper := reaction.claim_paper(carrier)
		check(paper != null and paper == reaction._paper_visual and paper.get_parent() == carrier,
				"taking the receipt transfers the exact visible strip, without making a second paper")
		check(reaction.claim_paper(outsider) == null and not reaction.paper_ready(), "another carrier cannot steal an owned receipt")
		reaction.return_paper(outsider)
		check(paper.get_parent() == carrier, "non-owner cleanup cannot return someone else's receipt")
		paper.global_position += Vector2(10, -3)
		reaction.return_paper(carrier)
		check(paper.get_parent() == reaction and reaction.paper_tip_global().distance_to(original_tip) < 0.001 and paper.visible,
				"cancel returns the same strip to its actual outlet and restores its transform")
		check(GameState.has_flag(delivered) and not GameState.has_flag(taken), "visual receipt ownership never completes the inventory result")
		GameState.set_flag(taken, true, false)
		check(not reaction._paper_shown and reaction._lamp_color().g > reaction._lamp_color().r, "taking the receipt removes the paper and turns the lamp green")
		GameState.set_flag(taken, false, false)
		var reentered := PropReaction.attach(holder, "handoff_cabinet", size)
		await runner.get_tree().process_frame
		check(reentered._paper_shown and reentered._paper_progress >= 1.0 and not reentered.is_processing(),
				"entering the area after the hand-in shows the receipt already out, without replaying the feed")
		var mirrored := PropReaction.attach(holder, "handoff_cabinet", size, true)
		check(is_equal_approx(mirrored._lamp_at.x, size.x - reaction._lamp_at.x), "a mirrored prop mirrors the lamp position")
	check(PropReaction.attach(holder, "test_missing_prop_reaction", size) == null, "an unknown reaction returns null and leaves the prop alone")
	# 被推走的床：玩家在場時整件不見才響一次（三件擺設共用一個 id），進來時已經不在就安靜。
	var gone := &"ch6_lamp_bed_moved"
	var relayed := &"ali_call_relayed"
	var flags_before := [GameState.has_flag(relayed), GameState.has_flag(gone)]
	GameState.set_flag(relayed, true, false)
	GameState.set_flag(gone, false, false)
	var heard: Array[StringName] = []
	var listen := func(sound: StringName) -> void: heard.append(sound)
	Sfx.sound_played.connect(listen)
	Sfx._limit_times.clear()
	var bed: Array[Node2D] = []
	for i in 3:
		bed.append(Node2D.new())
		holder.add_child(bed[i])
		PropReaction.attach(bed[i], "ch6_lamp_bed", size)
	check(bed.all(func(prop: Node2D) -> bool: return prop.visible) and heard.is_empty(), "the bed stands there without a sound")
	GameState.set_flag(gone, true, false)
	check(bed.all(func(prop: Node2D) -> bool: return not prop.visible) and heard.count(&"bed_roll_away") == 1, "taking the bed away is heard once: %s" % [heard])
	Sfx._limit_times.clear()
	heard.clear()
	bed.append(Node2D.new())
	holder.add_child(bed[3])
	PropReaction.attach(bed[3], "ch6_lamp_bed", size)
	check(not bed[3].visible and heard.is_empty(), "entering after the bed is gone stays quiet")
	Sfx.sound_played.disconnect(listen)
	for prop in bed:
		prop.queue_free()
	GameState.set_flag(relayed, flags_before[0], false)
	GameState.set_flag(gone, flags_before[1], false)
	# 換樣子：旗標成立時原本那一件藏起來、換上另一件，底邊對齊；旗標取消換回來。資料用現成的兩件擺設臨時湊一筆。
	var swap_flag := &"test_prop_reaction_swap"
	GameState.set_flag(swap_flag, false, false)
	PropReaction._table = {"test_swap": {"swap": {"flag": String(swap_flag), "prop": "clinic__water_dispenser", "pack": "res://data/environment/scene_props/clinic"}},
			"test_swap_bad": {"swap": {"flag": String(swap_flag), "prop": "test_missing_prop_swap", "pack": "res://data/environment/scene_props/clinic"}}}
	PropReaction._table_loaded = true
	var base_data := PropLibrary.find(&"clinic__report_cabinet", "res://data/environment/scene_props/clinic")
	var alt_data := PropLibrary.find(&"clinic__water_dispenser", "res://data/environment/scene_props/clinic")
	var base := PropNode.new()
	base.setup(base_data, Vector2.ZERO)
	holder.add_child(base)
	var swap := PropReaction.attach(base, "test_swap", base_data.size)
	await runner.get_tree().process_frame
	var base_sprite := base.get_child(0) as Sprite2D
	check(swap != null and not swap.is_swapped() and base_sprite.visible and not swap._swap_node.visible, "before the flag the original prop is shown")
	GameState.set_flag(swap_flag, true, false)
	check(swap.is_swapped() and not base_sprite.visible and swap._swap_node.visible, "the flag swaps the prop for the other one")
	check(is_equal_approx(swap._swap_node.position.y + alt_data.size.y, base_data.size.y), "the swapped prop stands on the same bottom edge")
	GameState.set_flag(swap_flag, false, false)
	check(not swap.is_swapped() and base_sprite.visible and not swap._swap_node.visible, "clearing the flag swaps it back")
	# 本來就隱藏的子節點（例如被光影品質關掉的那一層）換過去再換回來都維持隱藏。
	var kept_hidden := Node2D.new()
	kept_hidden.visible = false
	base.add_child(kept_hidden)
	GameState.set_flag(swap_flag, true, false)
	GameState.set_flag(swap_flag, false, false)
	check(not kept_hidden.visible and base_sprite.visible, "swapping back restores only what the swap hid")
	var broken := PropReaction.attach(base, "test_swap_bad", base_data.size)
	check(broken != null and broken._swap_node == null, "a swap that names a missing prop is skipped and the original stays")
	# 掛在同一個高度往下延伸（收起的外梯換成放下的）、再位移幾個像素（打開的門板往左多出一塊）；鏡像時位移反過來。
	PropReaction._table = {"test_swap_top": {"swap": {"flag": String(swap_flag), "prop": "clinic__water_dispenser",
			"pack": "res://data/environment/scene_props/clinic", "align": "top", "offset": [-3.0, 2.0]}},
			"test_dial": {"dial": {"flag": String(swap_flag), "at": [0.5, 0.5], "turn_seconds": 0.2}}, "test_missing_prop_dial": {"dial": {"at": [0.5, 0.5]}}}
	var hung := PropReaction.attach(base, "test_swap_top", base_data.size)
	var hung_mirrored := PropReaction.attach(base, "test_swap_top", base_data.size, true)
	await runner.get_tree().process_frame
	check(hung._swap_node.position.is_equal_approx(Vector2(-3.0, 2.0)), "a top-aligned swap hangs from the same top edge, moved by its offset")
	check(is_equal_approx(hung_mirrored._swap_node.position.x, base_data.size.x - alt_data.size.x + 3.0), "a mirrored swap mirrors the offset")
	# 開度指針：進關卡時旗標已成立就直接在轉完的位置；玩家在場時才成立就慢慢轉過去，轉完不再每格更新。
	var dial := PropReaction.attach(base, "test_dial", base_data.size)
	await runner.get_tree().process_frame
	check(is_zero_approx(dial.dial_progress()) and not dial.is_processing(), "the dial rests at its start while the flag is off")
	GameState.set_flag(swap_flag, true, false)
	check(dial.is_processing() and dial.dial_progress() < 1.0, "setting the flag while the player is there starts the dial turning")
	dial._process(0.1)
	check(dial.dial_progress() > 0.2 and dial.dial_progress() < 1.0, "the dial turns gradually")
	dial._process(0.5)
	check(is_equal_approx(dial.dial_progress(), 1.0) and not dial.is_processing(), "the dial stops at the end and stops updating")
	var dial_loaded := PropReaction.attach(base, "test_dial", base_data.size)
	await runner.get_tree().process_frame
	check(is_equal_approx(dial_loaded.dial_progress(), 1.0), "entering with the flag already set shows the dial already turned")
	var dial_bad := PropReaction.attach(base, "test_missing_prop_dial", base_data.size)
	check(dial_bad != null and dial_bad._dial.is_empty(), "a dial without a flag is skipped")
	GameState.set_flag(swap_flag, false, false)
	holder.queue_free()
	# 關卡地圖寫到的每個反應都在資料裡，換樣子的另一件擺設也找得到（少一筆就指出是哪一關哪一件）。
	PropReaction.clear_cache()
	var missing: PackedStringArray = []
	for file in DirAccess.get_files_at("res://data/levels"):
		if not file.ends_with("_map.json"):
			continue
		var map: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + file))
		if not map is Dictionary or not map.get("props") is Array:
			continue
		for entry: Variant in map["props"]:
			if not entry is Dictionary or not entry.has("react"):
				continue
			var spec := PropReaction._spec(str(entry["react"]))
			var swap_spec: Variant = spec.get("swap")
			if spec.is_empty() or (swap_spec is Dictionary and PropLibrary.find(StringName(str(swap_spec.get("prop", ""))), str(swap_spec.get("pack", ""))) == null):
				missing.append("%s:%s→%s" % [file, entry.get("id", ""), entry["react"]])
	check(missing.is_empty(), "every prop reaction named by a level map exists and its swap prop is found %s" % [missing])
	GameState.set_flag(delivered, had_delivered, false)
	GameState.set_flag(taken, had_taken, false)
	PropReaction.clear_cache()


func _check_pump_panel_lamp(holder: Node2D) -> void:
	var isolated := &"ch3_wet_branch_isolated"
	var powered := &"ch3_lift_powered"
	var had_isolated := GameState.has_flag(isolated)
	var had_powered := GameState.has_flag(powered)
	GameState.set_flag(isolated, false, false)
	GameState.set_flag(powered, false, false)
	var closed := load("res://data/environment/scene_props/sluice_hall/sluice_hall__branch_panel_closed.tres") as PropData
	var panel := PropNode.new()
	panel.setup(closed, Vector2.ZERO)
	holder.add_child(panel)
	var reaction := PropReaction.attach(panel, "pump_branch_panel", closed.size)
	check(reaction != null, "the authored pump panel owns a reaction")
	if reaction != null:
		check(not reaction.is_swapped() and reaction._lamp_color().is_equal_approx(Color("#ffb23f")),
			"before isolation the panel stays closed and amber")
		GameState.set_flag(isolated, true, false)
		check(reaction.is_swapped() and reaction._lamp_color().is_equal_approx(Color("#448ada"))
			and not reaction.is_processing(), "an isolated branch shows a steady blue light without claiming the main is powered")
		GameState.set_flag(powered, true, false)
		check(reaction.is_swapped() and reaction._lamp_color().is_equal_approx(Color("#36a06d"))
			and not reaction.is_processing(), "only main power shows a steady green light")
		check(is_equal_approx(reaction._lamp_at.y, 18.0), "the indicator sits on the existing casing display")
		panel.queue_free()
	GameState.set_flag(isolated, had_isolated, false)
	GameState.set_flag(powered, had_powered, false)


## 滴水（BG-25）：出水口在承接面上方才有效；水滴由上往下、越落越快，落到水面後濺開再等下一滴；
## 暫停時停住；資料不對就保留靜態圖。
func _test_local_drip() -> void:
	var bucket := load("res://data/environment/scene_props/pawnshop_front/pawnshop_front__leak_bucket.tres") as PropData
	check(bucket != null and bucket.has_drip() and bucket.drip_valid(), "the leak bucket declares a valid drip")
	var barrel := load("res://data/environment/scene_props/rooftop/rooftop__rain_collecting_barrel.tres") as PropData
	check(barrel != null and barrel.has_local_flow() and barrel.local_flow_valid() and not barrel.ripple,
			"the rain barrel uses a local water column instead of rippling the whole image")
	var bad := PropData.new()
	bad.size = Vector2(20, 40)
	bad.drip_period = 1.5
	bad.drip_from = Vector2(0.5, 0.8)
	bad.drip_to = Vector2(0.5, 0.2)
	check(not bad.drip_valid(), "a drip whose mouth is below its surface is rejected")
	bad.drip_from = Vector2(0.5, 0.1)
	bad.drip_to = Vector2(0.5, 0.9)
	bad.drip_period = 0.2
	check(not bad.drip_valid(), "a drip faster than one drop cycle is rejected")
	bad.drip_period = 1.6
	bad.drip_to = Vector2(0.5, 5.0)
	check(bad.drip_valid(), "a burst pipe high on the wall may drip onto the floor below the picture")
	var tall := LocalDrip.new()
	tall.setup(bad, false)
	tall.clock = LocalDrip.FALL_TIME
	check(tall.stage() == &"fall", "a longer drop takes longer to land")
	tall.free()
	var node := PropNode.new()
	node.setup(bucket, Vector2(-5000.0, -5000.0))
	runner.add_child(node)
	var drip := node.get_node_or_null("LocalDrip") as LocalDrip
	check(drip != null, "the bucket gets a drip component")
	if drip != null:
		var from := bucket.drip_from * bucket.size
		var to := bucket.drip_to * bucket.size
		drip.clock = 0.0
		check(drip.stage() == &"fall" and drip.drop_position().is_equal_approx(from), "a drop starts at the pipe mouth")
		drip.clock = LocalDrip.FALL_TIME * 0.5
		var half := drip.drop_position()
		check(half.y > from.y and half.y < (from.y + to.y) * 0.5, "the drop accelerates: halfway in time is less than halfway down")
		drip.clock = LocalDrip.FALL_TIME + 0.01
		check(drip.stage() == &"splash" and drip.drop_position().is_equal_approx(to), "the drop splashes on the water surface")
		drip.clock = LocalDrip.FALL_TIME + LocalDrip.SPLASH_TIME + 0.05
		check(drip.stage() == &"wait", "then it waits for the next drop")
		# 滴水由 _process 更新；等待真正的畫面更新，避免物理追趕 tick 尚未繪製就斷言。
		drip.on_screen = false
		var parked := drip.clock
		await _motion_process_frames(3)
		check(is_equal_approx(drip.clock, parked), "an off-screen drip does not advance")
		drip.on_screen = true
		await _motion_process_frames(3)
		check(not is_equal_approx(drip.clock, parked), "an on-screen drip advances")
		runner.get_tree().paused = true
		var frozen := drip.clock
		await _motion_process_frames(3)
		check(is_equal_approx(drip.clock, frozen), "the drip stops while the game is paused")
		runner.get_tree().paused = false
	node.queue_free()
	var broken := PropNode.new()
	var broken_data := bucket.duplicate() as PropData
	broken_data.drip_to = Vector2(1.5, 0.9)   # 承接面在貼圖外側
	broken.setup(broken_data, Vector2(-5000.0, -5000.0))
	runner.add_child(broken)
	check(broken.get_node_or_null("LocalDrip") == null, "invalid drip data keeps the static image")
	broken.queue_free()


## 場景燈具（BG-36）：款式資料、依周圍環境挑款、每一盞燈都有支撐、缺資料時退回安全預設。
func _test_lamp_fixtures() -> void:
	var problems := LampFixtures.problems()
	check(problems.is_empty(), "燈具款式資料有效：%s" % ", ".join(problems))
	var ids := LampFixtures.ids()
	check(ids.size() >= 10, "至少有十款燈具（%d）" % ids.size())
	var mounts := {}
	for id: StringName in ids:
		mounts[LampFixtures.fixture(id)["mount"]] = true
		var prop := LampFixtures.prop(id)
		check(prop != null and prop.has_glow and prop.size.y >= 6.0 and prop.size.y <= 64.0,
				"燈具 %s 有圖、有發光部位，高度在合理範圍" % id)
	check(mounts.size() == LampFixtures.MOUNTS.size(), "四種安裝方式都有燈具（%d）" % mounts.size())
	# 挑款：只挑周圍裝得上的；相鄰的燈輪流換款；指定的都裝不上就用備用款；什麼支撐都沒有就不給燈具。
	var wanted := PackedStringArray(["tube_batten", "highbay_pendant", "bulkhead_wall"])
	var only_wall := {&"ceiling": false, &"wall": true, &"pole": false, &"ground": false}
	var only_ceiling := {&"ceiling": true, &"wall": false, &"pole": false, &"ground": false}
	check(LampFixtures.pick(wanted, only_wall, 0, 0) == &"bulkhead_wall", "只有牆的地方挑壁掛的款式")
	check(LampFixtures.pick(wanted, only_ceiling, 0, 0) != LampFixtures.pick(wanted, only_ceiling, 1, 0), "相鄰兩盞燈用不同款")
	check(LampFixtures.pick(wanted, only_ceiling, 3, 5) == LampFixtures.pick(wanted, only_ceiling, 3, 5), "同一盞燈每次挑到同一款")
	var only_pole := {&"ceiling": false, &"wall": false, &"pole": true, &"ground": false}
	var ceiling_only_kinds := PackedStringArray(["tube_batten", "led_panel"])
	check(LampFixtures.fixture(LampFixtures.pick(ceiling_only_kinds, only_pole, 0, 0)).get("mount") == &"pole", "指定的款式都裝不上時改用立桿的備用款")
	# 可以掛在桿子上的款式：沒有天花板也沒有牆時改掛在桿子上，周圍有原本的支撐時用原本的。
	var lantern := LampFixtures.fixture(&"led_lantern")
	check(LampFixtures.mount_for(lantern, only_pole) == &"pole" and LampFixtures.mount_for(lantern, only_ceiling) == &"ceiling",
			"燈籠沒有天花板時掛在桿子上，有天花板時吊在天花板")
	check(LampFixtures.mount_for(LampFixtures.fixture(&"tube_batten"), only_pole) == &"", "日光燈不能掛在桿子上")
	check(LampFixtures.pick(PackedStringArray(["led_lantern", "neon_tube_bracket"]), only_pole, 0, 0)
			!= LampFixtures.pick(PackedStringArray(["led_lantern", "neon_tube_bracket"]), only_pole, 1, 0), "戶外相鄰兩盞桿子上的燈用不同款")
	var hung := Lamp.new()
	hung.floor_y = 200.0
	hung.use_fixture(&"led_lantern", only_pole)
	check(hung.mount() == &"pole" and hung.is_supported() and not is_zero_approx(hung.support_offset_x()), "掛在桿子上的燈籠有桿子接到地面，桿子在燈的旁邊")
	hung.settle(func(_x: float) -> float: return INF)
	check(not hung.is_supported(), "桿子兩側都沒有地面時回報沒有支撐")
	hung.free()
	var on_wall := Lamp.new()
	on_wall.use_fixture(&"bulkhead_wall")
	check(not on_wall.is_supported(), "壁掛的燈背後沒有牆時回報沒有支撐")
	on_wall.use_fixture(&"gooseneck_sign", {&"wall": true})
	var seat := on_wall._seat_offset_x()
	on_wall.settle(Callable(), func(at: Vector2) -> bool: return signf(at.x) != signf(seat))
	check(on_wall.flipped and signf(on_wall._seat_offset_x()) != signf(seat), "牆剛好到燈座那一側為止時，壁掛的燈翻到有牆的那一側")
	on_wall.settle(Callable(), func(_at: Vector2) -> bool: return false)
	check(on_wall.flipped, "兩側都沒有牆時維持原樣")
	on_wall.free()
	check(LampFixtures.pick(wanted, {}, 0, 0) == &"", "沒有任何支撐時不給燈具")
	# 不存在的款式：燈照樣亮，只是沒有燈具圖。
	var bare := Lamp.new()
	bare.use_fixture(&"test_missing_prop_lamp")
	runner.get_tree().root.add_child(bare)
	await frames(1)
	check(bare.fixture_id == &"" and bare._light != null and bare._art == null, "不存在的燈具款式退回只有光的安全預設")
	bare.queue_free()
	# 停電：燈具的發光部位跟著熄滅、本體變暗；復電後恢復。
	var previous_power := LightKit.lamp_power
	LightKit.lamp_power = 1.0
	var powered := Lamp.new()
	powered.ceiling_y = -40.0
	powered.use_fixture(&"highbay_pendant")
	var tree := runner.get_tree()
	tree.root.add_child(powered)
	# Lamp._process 在繪製更新執行。兩個物理步可能落在同一次更新前。
	await tree.process_frame
	await tree.process_frame
	var lit_glow := powered._glow != null and powered._glow.visible
	# 光跟著燈具走：顏色以燈具為主（工礦吊燈是暖色，不是區段預設的青色），光池是區段基準乘上燈具的比例。
	var pendant := LampFixtures.fixture(&"highbay_pendant")
	check(powered.light_color.r > powered.light_color.b and is_equal_approx(powered.light_radius, powered.radius * float(pendant["radius"]))
			and is_equal_approx(powered._light.energy, powered.energy * float(pendant["energy"])), "光的顏色、光池與亮度跟著燈具走")
	LightKit.lamp_power = 0.0
	await tree.process_frame
	await tree.process_frame
	check(lit_glow and not powered._glow.visible and powered._art.self_modulate.r < 0.99, "停電時燈具的發光部位熄滅、本體變暗")
	LightKit.lamp_power = 1.0
	await tree.process_frame
	await tree.process_frame
	check(powered._glow.visible, "復電後燈具的發光部位恢復")
	# 白天（供電只剩兩成多）路燈多半熄了，攤子自己的燈照樣亮；停電時一樣會熄（BG-149）。
	powered._power_threshold = 0.9
	LightKit.lamp_power = 0.25
	await tree.process_frame
	await tree.process_frame
	var street_dark := not powered._glow.visible
	powered.by_day = true
	await tree.process_frame
	await tree.process_frame
	var stall_lit := powered._glow.visible
	LightKit.lamp_power = 0.0
	await tree.process_frame
	await tree.process_frame
	check(street_dark and stall_lit and not powered._glow.visible, "攤子自己的燈白天也亮，停電才熄")
	powered.queue_free()
	LightKit.lamp_power = previous_power
	# 每份光影設定的燈風格只用存在的款式。
	for file in DirAccess.get_files_at("res://data/lighting"):
		if file.ends_with(".tres"):
			var profile := load("res://data/lighting/" + file) as LightingProfile
			if profile != null and profile.lamp_style != null:
				check(profile.lamp_style.validate().is_empty() and profile.lamp_style.fixtures.size() >= 2,
						"%s 的燈風格至少兩款燈具而且都存在" % file)
	# 第一章每一區：每一盞燈都有燈具與支撐；有兩盞以上的區域至少兩款。
	for file in DirAccess.get_files_at("res://data/levels"):
		if not file.begins_with("ch1_") or not file.ends_with(".tres"):
			continue
		var level := await start_level(load("res://data/levels/" + file) as LevelData)
		var kinds := {}
		var lamps := 0
		var loose := PackedStringArray()
		var tallest := 0.0
		var soft := true
		var closed_gate_occluders: Array[LightOccluder2D] = []
		for node: Node in level.find_children("*", "Node2D", true, false):
			if node is Gate and not node.is_open and node.is_visible_in_tree():
				for child: Node in node.get_children():
					if child is LightOccluder2D and child.occluder != null:
						closed_gate_occluders.append(child)
		var obscured := PackedStringArray()
		for node: Node in level.find_children("*", "Node2D", true, false):
			var lamp := node as Lamp
			if lamp == null:
				continue
			lamps += 1
			kinds[lamp.fixture_id] = true
			if not lamp.dead:
				for occluder in closed_gate_occluders:
					if Geometry2D.is_point_in_polygon(occluder.to_local(lamp.global_position), occluder.occluder.polygon):
						obscured.append("%s (%d, %d)" % [lamp.fixture_id, int(lamp.position.x / 16.0), int(lamp.position.y / 16.0)])
			if lamp.fixture_id == &"" or not lamp.is_supported():
				loose.append("(%d, %d)" % [int(lamp.position.x / 16.0), int(lamp.position.y / 16.0)])
			# 桿子不能太高：約 4 公尺（主角身高的兩倍多），不是三倍高的電線桿。
			if lamp.mount() == &"pole" or lamp.mount() == &"ground":
				tallest = maxf(tallest, lamp.support_floor_y - lamp.position.y)
			var lamp_shaft := lamp._shaft
			soft = soft and (lamp_shaft == null or not lamp_shaft.crisp)
		check(loose.is_empty(), "%s 的每一盞燈都有燈具與支撐（共 %d 盞；沒有的在 %s）" % [file, lamps, ", ".join(loose)])
		check(lamps < 2 or kinds.size() >= 2, "%s 的燈至少兩款（%d 盞、%d 款）" % [file, lamps, kinds.size()])
		check(tallest <= Level.LAMP_POLE_MAX, "%s 的燈桿不超過 %d 像素（最高 %d）" % [file, int(Level.LAMP_POLE_MAX), int(tallest)])
		check(soft, "%s 場景燈的光錐是柔邊" % file)
		check(obscured.is_empty(), "%s 的亮燈不在關閉閘門的遮光體內：%s" % [file, ", ".join(obscured)])
		await end_level(level)


## 閃爍的燈（BG-35）：三種狀態、供電狀況、光敏安全（一秒內亮暗變化不超過 3 次）、「減少閃光」、電流聲。
func _test_lamp_flicker() -> void:
	check(LampFlicker.problems().is_empty(), "燈的閃法資料有效：%s" % ", ".join(LampFlicker.problems()))
	check(LampFlicker.change_limit() <= LampFlicker.MAX_CHANGES_PER_SECOND and LampFlicker.MAX_CHANGES_PER_SECOND == 3, "亮暗變化的上限是每秒 3 次")
	check(LampFlicker.states().has(&"loose") and LampFlicker.states().has(&"dying"), "有接觸不良與快壞了兩種會閃的狀態")
	for state: StringName in LampFlicker.states():
		check(LampFlicker.pattern_count(state) > 0, "狀態 %s 有閃法" % state)
		for index in LampFlicker.pattern_count(state):
			check(LampFlicker.worst_window(LampFlicker.pattern(state, index)) <= 3, "狀態 %s 的第 %d 條閃法一秒內亮暗變化不超過 3 次" % [state, index])
	check(LampFlicker.worst_window(LampFlicker._parse_pattern("amamamamamamamamamam")) > 3, "每秒閃五次的閃法會被檢查擋下")
	check(LampFlicker._parse_pattern("mmM1").is_empty(), "不是小寫字母的閃法不採用")
	check(LampFlicker.darkest(&"dying") < 0.2 and LampFlicker.buzz(&"dying") > 0.0 and is_zero_approx(LampFlicker.buzz(&"loose")), "快壞的燈多半是暗的而且有電流聲，接觸不良的沒有")
	# 供電狀況：電力不足的區域大部分的燈會閃；穩定的區域與不認得的供電狀況都不閃。
	var counts := {}
	for ordinal in 10:
		var state := LampFlicker.state_for(&"low", ordinal)
		counts[state] = int(counts.get(state, 0)) + 1
	check(int(counts.get(&"loose", 0)) + int(counts.get(&"dying", 0)) > 5 and counts.has(&"loose") and counts.has(&"dying"),
			"電力不足的區域大部分的燈接觸不良或快壞了（%s）" % str(counts))
	check(LampFlicker.state_for(&"stable", 3) == LampFlicker.STABLE and LampFlicker.state_for(&"test_missing_prop_supply", 0) == LampFlicker.STABLE,
			"穩定的區域與不認得的供電狀況都不閃")
	var worn := LampStyle.new()
	worn.flicker_chance = 0.05
	var steady := LampStyle.new()
	steady.flicker_chance = 0.01
	var forced := LampStyle.new()
	forced.supply = &"low"
	check(worn.supply_id() == &"worn" and steady.supply_id() == LampFlicker.STABLE and forced.supply_id() == &"low", "供電狀況可以指定，沒指定時依老舊程度決定")
	forced.supply = &"test_missing_prop_supply"
	check(not forced.validate().is_empty(), "燈風格用了不存在的供電狀況會被資料檢查抓到")

	# 同一盞燈每次進關卡的閃法相同；不同的燈不一定相同。
	var first := await _flicker_lamp(&"loose", 4242)
	var again := await _flicker_lamp(&"loose", 4242)
	check(first.flicker_state == &"loose" and first._pattern == again._pattern and first._pattern_offset == again._pattern_offset, "同一盞燈每次進關卡的閃法相同")
	again.queue_free()
	var reduce_before := Settings.get_reduce_flashes()
	Settings.set_reduce_flashes(false)
	await frames(1)
	var run := _simulate_lamp(first, 20.0)
	check(run["worst"] <= 3 and run["worst"] >= 1 and run["low"] < 0.6 and run["high"] > 0.95,
			"接觸不良的燈會暗下來再亮回去，一秒內亮暗變化不超過 3 次（最多 %d 次，%.2f～%.2f）" % [run["worst"], run["low"], run["high"]])
	check(run["glow_follows"] and run["shaft_follows"], "燈閃的時候，光錐與燈具的發光部位跟著一起變化")
	var dying := await _flicker_lamp(&"dying", 99)
	run = _simulate_lamp(dying, 20.0)
	check(run["worst"] <= 3 and run["dark_share"] > 0.6 and run["high"] > 0.6,
			"快壞的燈多半是暗的、偶爾亮起來，一秒內亮暗變化不超過 3 次（最多 %d 次，暗的時間占 %.0f%%）" % [run["worst"], run["dark_share"] * 100.0])
	check(dying.buzz_level() > 0.0 and is_zero_approx(first.buzz_level()), "快壞的燈有電流聲，接觸不良的沒有")
	# 火花：只有快壞的燈有，從暗的突然亮起來那一下才掉；沒有火花在飛的時候不處理。
	check(dying._sparks != null and first._sparks == null and dying._spark_count > 0 and not dying._sparks.is_processing() == not dying._sparks.is_active(),
			"快壞的燈亮起來時掉火花（20 秒內 %d 次），接觸不良的燈沒有" % dying._spark_count)
	check(is_equal_approx(LampBuzz.nearness(0.0), 1.0) and LampBuzz.nearness(LampBuzz.RANGE * 0.5) < 0.3
			and is_zero_approx(LampBuzz.nearness(LampBuzz.RANGE)) and is_zero_approx(LampBuzz.nearness(LampBuzz.RANGE * 3.0)),
			"電流聲離燈越遠越小，超過範圍聽不到")
	# 幾乎全暗的時候不投影（省成本、不佔投影名額），亮回來的那一格就恢復。
	Lamp.flicker_hold = 0.0
	_simulate_lamp(dying, 0.5)
	var dark_shadow := dying._light.shadow_enabled or bool(dying._light.get_meta(LightKit.META_WANTS_SHADOW, false))
	Lamp.flicker_hold = 1.0
	_simulate_lamp(dying, 0.5)
	Lamp.flicker_hold = -1.0
	check(not dark_shadow and dying._light.shadow_enabled and bool(dying._light.get_meta(LightKit.META_WANTS_SHADOW, false)),
			"快壞的燈暗著的時候不投影，亮起來時影子跟著回來")
	# 「減少閃光」：改成緩慢的明暗起伏，沒有突然的變化。
	Settings.set_reduce_flashes(true)
	await frames(1)
	var sparks_before := dying._spark_count
	_simulate_lamp(dying, 0.5)  # 切換設定的那一下先走完
	_simulate_lamp(first, 0.5)
	run = _simulate_lamp(dying, 20.0)
	check(run["worst"] <= 1 and run["max_step"] < 0.03 and run["high"] - run["low"] > 0.1,
			"減少閃光打開時快壞的燈改成緩慢起伏（一秒內最多 %d 次明顯變化、相鄰兩格最多差 %.3f）" % [run["worst"], run["max_step"]])
	run = _simulate_lamp(first, 20.0)
	check(run["worst"] <= 1 and run["max_step"] < 0.03, "減少閃光打開時接觸不良的燈也改成緩慢起伏")
	check(dying._spark_count == sparks_before, "減少閃光打開時不掉火花")
	Settings.set_reduce_flashes(reduce_before)
	await frames(1)
	# 量測用的固定亮度：停在最暗的那一刻。
	Lamp.flicker_hold = 0.0
	run = _simulate_lamp(dying, 1.0)
	Lamp.flicker_hold = -1.0
	check(run["high_end"] < 0.2, "量測時可以把會閃的燈固定在最暗的那一刻")
	# 停電時沒有電流聲；穩定的燈與會脈動的警示燈不閃。
	LightKit.lamp_power = 0.0
	dying._process(0.016)
	check(is_zero_approx(dying.buzz_level()), "停電時快壞的燈沒有電流聲")
	LightKit.lamp_power = 1.0
	var stable := await _flicker_lamp(LampFlicker.STABLE, 7)
	run = _simulate_lamp(stable, 5.0)
	check(run["worst"] == 0 and is_equal_approx(run["low"], 1.0), "穩定的燈不受影響")
	var beacon := Lamp.new()
	beacon.pulse_hz = 0.5
	beacon.use_flicker(&"dying", 5)
	check(beacon.flicker_state == LampFlicker.STABLE, "會脈動的警示燈不再疊上閃爍")
	beacon.free()
	for lamp: Lamp in [first, dying, stable]:
		lamp.queue_free()

	# 第一章：倉庫與倉庫深處電力不足，大部分亮著的燈會閃，而且有電流聲；街道與安全區維持穩定。
	for file: String in ["ch1_warehouse.tres", "ch1_vault.tres", "ch1_street.tres", "ch1_pawnshop.tres", "ch1_lounge.tres",
			"ch1_rooftop.tres", "ch1_booth_alley.tres", "ch1_stall.tres", "ch1_pawnshop_dawn.tres"]:
		var level := await start_level(load("res://data/levels/" + file) as LevelData)
		var lit := 0
		var unstable := 0
		for node: Node in level.find_children("*", "Node2D", true, false):
			var lamp := node as Lamp
			if lamp != null and not lamp.dead:
				lit += 1
				unstable += int(lamp.flicker_state != LampFlicker.STABLE)
		var buzz := level.find_child("LampBuzz", true, false) as LampBuzz
		if file in ["ch1_warehouse.tres", "ch1_vault.tres"]:
			check(lit >= 2 and unstable * 2 > lit, "%s 電力不足：亮著的 %d 盞燈裡有 %d 盞會閃" % [file, lit, unstable])
			check(buzz != null and buzz._player != null, "%s 有快壞的燈的電流聲" % file)
		else:
			check(unstable == 0 and buzz == null, "%s 的燈維持穩定（%d 盞裡 %d 盞會閃）" % [file, lit, unstable])
		await end_level(level)


## 一盞指定狀態的燈（吊在天花板的工礦吊燈），已加入場景、停掉自動更新，由測試手動推進。
func _flicker_lamp(state: StringName, seed_value: int) -> Lamp:
	var lamp := Lamp.new()
	lamp.ceiling_y = -40.0
	lamp.floor_y = 120.0
	lamp.use_fixture(&"highbay_pendant")
	lamp.use_flicker(state, seed_value)
	runner.get_tree().root.add_child(lamp)
	await frames(1)
	lamp.set_process(false)
	return lamp


## 手動推進一盞燈 seconds 秒（每秒 60 格）。回傳：worst＝任何一秒內亮度明顯變化的最多次數（從上一個轉折點往反方向走了門檻以上才算一次）、
## low／high＝最暗與最亮的比例、high_end＝最後一格的比例、max_step＝相鄰兩格最大的變化、dark_share＝比例低於 0.3 的時間占比、
## glow_follows／shaft_follows＝燈具的發光部位與光錐有沒有跟著亮度走。
func _simulate_lamp(lamp: Lamp, seconds: float) -> Dictionary:
	var dt := 1.0 / 60.0
	var threshold := LampFlicker.change_threshold()
	var value := lamp._light.energy / lamp.light_energy
	var ref := value
	var dir := 0
	var events: Array[float] = []
	var low := value
	var high := value
	var max_step := 0.0
	var dark := 0
	var glow_follows := true
	var shaft_follows := true
	var total := int(seconds / dt)
	for frame in total:
		var previous := value
		lamp._process(dt)
		value = lamp._light.energy / lamp.light_energy
		low = minf(low, value)
		high = maxf(high, value)
		max_step = maxf(max_step, absf(value - previous))
		dark += int(value < 0.3)
		glow_follows = glow_follows and lamp._glow != null and lamp._glow.visible == (value > 0.01)
		shaft_follows = shaft_follows and is_equal_approx(lamp._shaft.intensity, clampf(value, 0.0, 1.5))
		if dir == 0:
			if absf(value - ref) >= threshold:
				dir = 1 if value > ref else -1
				ref = value
				events.append(float(frame) * dt)
		elif (value - ref) * float(dir) > 0.0:
			ref = value
		elif absf(value - ref) >= threshold:
			dir = -dir
			ref = value
			events.append(float(frame) * dt)
	var worst := 0
	var start := 0
	for last in events.size():
		while events[last] - events[start] > 1.0:
			start += 1
		worst = maxi(worst, last - start + 1)
	return {"worst": worst, "low": low, "high": high, "high_end": value, "max_step": max_step, "dark_share": float(dark) / float(total),
		"glow_follows": glow_follows, "shaft_follows": shaft_follows}


## 牆上的影子（BG-34）：角色與離牆站著的擺設依光源在背牆上投影；低品質關閉；不累積資源。
func _test_wall_shadows() -> void:
	check(LightQuality.SETTINGS[LightQuality.Tier.LOW]["wall_shadow_lights"] == 0, "光影品質低不在牆上投影（只留腳下的接觸陰影）")
	check(LightQuality.SETTINGS[LightQuality.Tier.MEDIUM]["wall_shadow_lights"] > 0
			and LightQuality.SETTINGS[LightQuality.Tier.HIGH]["wall_shadow_lights"] >= LightQuality.SETTINGS[LightQuality.Tier.MEDIUM]["wall_shadow_lights"]
			and LightQuality.SETTINGS[LightQuality.Tier.HIGH]["wall_shadow_lights"] <= WallShadows.MAX_LIGHTS, "中、高品質投影的燈數在上限內")
	var saved_quality := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	var level := await start_level(load("res://data/levels/ch1_warehouse.tres") as LevelData)
	var shadows := level.find_child("WallShadows", true, false) as WallShadows
	check(shadows != null and shadows.is_enabled() and shadows.visible, "有背牆的關卡在高品質下有牆上的影子")
	if shadows == null:
		Settings.set_light_quality(saved_quality)
		await end_level(level)
		return
	check(shadows.z_index > WorldLayers.BACK_WALL and shadows.z_index < WorldLayers.PROPS and shadows.z_index < WorldLayers.CHARACTER_MIN_Z,
			"影子畫在背牆之上、擺設與角色之下（不會蓋住角色、子彈與介面）")
	check(level.player.is_in_group(WallShadows.CASTER_GROUP), "主角會在牆上投影")
	var enemies := runner.get_tree().get_nodes_in_group(&"enemies")
	# 有腳下接觸陰影的敵人（站在地上的）都會在牆上投影；飛行與固定在牆上的敵人沒有接觸陰影，也不投影。
	var grounded := 0
	var all_cast := true
	for node: Node in enemies:
		var has_contact := node.find_child("ContactShadow", false, false) != null
		grounded += int(has_contact)
		all_cast = all_cast and node.is_in_group(WallShadows.CASTER_GROUP) == has_contact
	check(grounded > 0 and all_cast, "站在地上的敵人會在牆上投影（%d 個裡有 %d 個）" % [enemies.size(), grounded])
	# 輪廓圖只看得到會投影的東西：主角的零件在投影用的顯示層上，接觸陰影、場景燈與背牆不在。
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	var parts := level.player.find_children("*", "Sprite2D", true, false)
	var flagged := not parts.is_empty()
	for part: Node in parts:
		flagged = flagged and ((part as CanvasItem).visibility_layer & WallShadows.CASTER_LAYER) != 0
	check(flagged and (level.player.visibility_layer & WallShadows.CASTER_LAYER) != 0, "主角的零件（%d 個）會畫進輪廓圖" % parts.size())
	var contact := level.player.find_child("ContactShadow", true, false) as CanvasItem
	check(contact != null and (contact.visibility_layer & WallShadows.CASTER_LAYER) == 0, "腳下的接觸陰影不會被當成身體投到牆上")
	var prompt := WorldPrompt.new()
	prompt.text = "投影測試"
	level.player.add_child(prompt)
	shadows._flagged.erase(level.player.get_instance_id())
	shadows._flag_casters(level.player.global_position)
	check((prompt.visibility_layer & WallShadows.CASTER_LAYER) == 0
			and (prompt._leader.visibility_layer & WallShadows.CASTER_LAYER) == 0,
			"人物身上的互動提示與指示線不會被投到背牆")
	prompt.queue_free()
	# 人多的時候只有離畫面中央最近的幾個投影；人散開之後每個人的影子都回來。
	var crowd: Array[Enemy] = []
	for index in WallShadows.MAX_PEOPLE + 3:
		var extra := level._create_enemy(load("res://data/enemies/sweeper.tres") as EnemyData)
		extra.position = level.player.position + Vector2(2000.0 + index * 100.0, 0.0)
		level._entities.add_child(extra)
		crowd.append(extra)
	shadows._flag_casters(level.player.global_position)
	var casting := 0
	for node: Node in runner.get_tree().get_nodes_in_group(WallShadows.CASTER_GROUP):
		casting += int(node is CollisionObject2D and ((node as CanvasItem).visibility_layer & WallShadows.CASTER_LAYER) != 0)
	check(casting == WallShadows.MAX_PEOPLE and (level.player.visibility_layer & WallShadows.CASTER_LAYER) != 0
			and (crowd[-1].visibility_layer & WallShadows.CASTER_LAYER) == 0, "人多時只有最近的 %d 個投影（%d 個）" % [WallShadows.MAX_PEOPLE, casting])
	shadows._flag_casters(crowd[-1].global_position)
	check((crowd[-1].visibility_layer & WallShadows.CASTER_LAYER) != 0 and (level.player.visibility_layer & WallShadows.CASTER_LAYER) == 0,
			"鏡頭移過去之後，換成那裡的人投影")
	for extra in crowd:
		extra.free()
	shadows._flag_casters(level.player.global_position)
	var stray := 0
	for node: Node in level.find_children("*", "Node2D", true, false):
		if (node is Lamp or node is BackWall) and ((node as CanvasItem).visibility_layer & WallShadows.CASTER_LAYER) != 0:
			stray += 1
	check(stray == 0, "場景燈與背牆不會畫進輪廓圖")
	check(shadows.active_lights() <= LightQuality.wall_shadow_lights(), "投影的燈不超過品質上限（%d 盞）" % shadows.active_lights())
	var silhouette := shadows.silhouette()
	check(silhouette != null and silhouette.get_size().x > 0.0 and silhouette.get_size().x <= runner.get_viewport().size.x * WallShadows.RESOLUTION + 1.0,
			"輪廓圖是低解析度的")
	# 影子每一格都跟著人（NE-657）：有燈在投影時，不管影格多短，每一格都要求重畫輪廓圖，用的是這一格的鏡頭。
	var redrawn := 0
	for step in 6:
		shadows._viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		shadows._process(0.001)
		redrawn += int(shadows._viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	var view := shadows.get_viewport()
	var drawn_at := Transform2D(0.0, Vector2.ONE * WallShadows.RESOLUTION, 0.0, Vector2.ZERO) * view.get_final_transform() * view.get_canvas_transform()
	check(shadows.active_lights() > 0 and redrawn == 6 and shadows._viewport.canvas_transform.is_equal_approx(drawn_at), "牆上的影子每一格都重畫，不跳格（6 格畫了 %d 格）" % redrawn)
	# 燈熄滅（停電）：熄滅的燈不再投影。
	var lit_before := shadows.active_lights()
	LightKit.lamp_power = 0.0
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	var dark_lamp_casting := false
	for light: PointLight2D in shadows._chosen:
		if light != null and is_instance_valid(light) and light.get_parent() is Lamp and not light.enabled and shadows.active_lights() >= lit_before and lit_before > 0:
			dark_lamp_casting = true
	check(shadows.active_lights() <= lit_before and not dark_lamp_casting, "燈熄滅後不再投影（%d → %d 盞）" % [lit_before, shadows.active_lights()])
	LightKit.lamp_power = 1.0
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	# 任何登記在場景裡的光（敵人身上的燈、擺設的燈）都會讓角色投影：在主角旁邊放一盞很亮的，它會被選進投影的燈。
	var carried := LightKit.create_point_light(Color(1.0, 0.4, 0.3), 160.0, 3.0)
	level._world.add_child(carried)
	carried.global_position = level.player.global_position + Vector2(40.0, -30.0)
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	check(shadows._chosen.has(carried), "敵人或擺設身上的光也會讓角色在牆上投影")
	var carried_index := shadows._chosen.find(carried)
	if carried_index >= 0:
		carried.position += Vector2(16.0, -8.0)
		carried.energy = 0.6
		shadows._since_scan = 0.0
		shadows._process(0.0)
		var at := carried.global_position
		var value: Vector4 = shadows._material.get_shader_parameter(WallShadows.LIGHT_PARAMS[carried_index])
		check(Vector2(value.x, value.y).is_equal_approx(at) and is_equal_approx(value.w, 0.5),
				"光源移動與明暗改變時，牆影參數不會留在上一格")
	carried.enabled = false
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	check(not shadows._chosen.has(carried), "那盞光關掉之後不再投影")
	carried.queue_free()
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	# 離牆站著的擺設會投影，其他擺設不會。
	var casting_props := 0
	var wrong_props := 0
	var self_shaded := PackedStringArray()
	for node: Node in level.find_children("*", "Node2D", true, false):
		var prop := node as PropNode
		if prop != null and prop.data != null:
			casting_props += int(prop.is_in_group(WallShadows.CASTER_GROUP))
			wrong_props += int(prop.is_in_group(WallShadows.CASTER_GROUP) != (prop.data.wall_shadow and prop.data.light_radius <= 0.0))
			if not prop.find_children("*", "LightOccluder2D", true, false).is_empty():
				self_shaded.append(String(prop.data.id))
	check(casting_props > 0 and wrong_props == 0, "標了會投影的擺設在牆上有影子（%d 件），其他擺設與自己會發光的擺設沒有" % casting_props)
	check(self_shaded.is_empty(), "擺設不掛遮光體，不會把自己和背後的牆蓋黑（%s）" % ", ".join(self_shaded))
	# 暫停：不畫影子，輪廓圖也不更新。
	shadows.suspended = true
	await frames(2)
	check(not shadows.visible and not shadows.is_processing() and shadows._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"暫停時不畫影子、輪廓圖不更新")
	shadows.suspended = false
	check(shadows.visible and shadows.is_processing(), "恢復後繼續投影")
	# 光影品質低：整個關掉，輪廓圖放掉。
	Settings.set_light_quality(LightQuality.Tier.LOW)
	await frames(3)
	check(not shadows.is_enabled() and not shadows.visible and shadows.find_child("Silhouettes", false, false) == null, "光影品質低時牆上沒有影子，輪廓圖也放掉")
	check(contact.is_inside_tree(), "光影品質低時腳下的接觸陰影還在")
	Settings.set_light_quality(LightQuality.Tier.MEDIUM)
	await frames(int(WallShadows.RESCAN * 60.0) + 30)
	check(shadows.is_enabled() and shadows.active_lights() <= LightQuality.wall_shadow_lights(), "光影品質中重新開啟，投影的燈數依中品質的上限")
	Settings.set_light_quality(saved_quality)
	await end_level(level)
	# 沒有背牆：不建立輪廓圖、不處理。
	var bare := WallShadows.new()
	bare.setup([] as Array[Rect2])
	runner.get_tree().root.add_child(bare)
	await frames(2)
	check(not bare.is_enabled() and not bare.visible and not bare.is_processing(), "沒有背牆的地方不投影")
	bare.queue_free()
	# 反覆進出關卡：節點數不累積。
	var counts: Array[int] = []
	for round_index in 4:
		var again := await start_level(load("res://data/levels/ch1_warehouse.tres") as LevelData)
		await frames(20)
		await end_level(again)
		await frames(4)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	check(counts[3] <= counts[1], "反覆進出關卡後節點數不累積（%s）" % str(counts))


## 敵人自帶的光（NE-259）：只靠敵人資料；光色表示狀態；跟著頭走；死亡時熄滅；一般敵人不帶燈。
func _test_enemy_glow() -> void:
	var glowing := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/enemies"):
		if not file.ends_with(".tres"):
			continue
		var enemy_data := load("res://data/enemies/" + file) as EnemyData
		if enemy_data == null:
			continue
		if enemy_data.light_radius > 0.0:
			glowing.append(String(enemy_data.id))
			check(enemy_data.validate().is_empty() and enemy_data.light_energy > 0.0 and enemy_data.light_part != &"",
					"帶燈的敵人 %s 的光資料有效，而且指定了跟著哪個零件" % enemy_data.id)
	check(glowing.has("watchdog") and glowing.has("heavy_gunner"), "看門狗與重裝兵自帶光源（帶燈的有：%s）" % ", ".join(glowing))
	for plain: String in ["sweeper", "collector_gunner", "collector_brute", "grunt"]:
		check(not glowing.has(plain), "一般敵人 %s 不帶燈" % plain)
	var bad := EnemyData.new()
	bad.behavior = (load("res://data/enemies/sweeper.tres") as EnemyData).behavior
	bad.light_radius = -5.0
	check(not bad.validate().is_empty(), "光的半徑是負的會被資料檢查抓到")

	var level := await start_level(load("res://data/levels/ch1_warehouse.tres") as LevelData)
	for node: Node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await frames(2)
	var feet := level.player.global_position + Vector2(80.0, 0.0)
	var heavy := _glow_enemy(level, "heavy_gunner", feet)
	var sweeper := _glow_enemy(level, "sweeper", feet + Vector2(60.0, 0.0))
	await frames(3)
	var glow := heavy.find_child("EnemyGlow", false, false) as EnemyGlow
	check(glow != null and sweeper.find_child("EnemyGlow", false, false) == null, "重裝兵身上有光，清掃兵沒有")
	if glow == null:
		await end_level(level)
		return
	var light := glow.light()
	check(light != null and light.is_in_group(LightKit.SCENE_LIGHTS), "敵人的光登記在場景光源裡（由光源預算管理、也會讓角色在牆上投影）")
	# 光跟著頭：位置在頭骨附近，面向反過來時跟著換邊。
	var head := heavy.rig.bone(&"head") if heavy.rig != null else null
	check(head != null and glow.global_position.distance_to(head.global_position) < 16.0, "光的位置跟著頭")
	var side_before := glow.global_position.x - head.global_position.x if head != null else 0.0
	heavy.facing = -heavy.facing
	# 骨架在畫面更新時才翻面：機器忙的時候幾個物理影格可能擠在同一個畫面影格，等到它翻過去為止。
	var side_after := side_before
	for i in 60:
		await frames(1)
		side_after = glow.global_position.x - head.global_position.x if head != null else 0.0
		if signf(side_after) != signf(side_before):
			break
	check(head != null and signf(side_before) != signf(side_after) and not is_zero_approx(side_before), "轉身後光跟著換到另一邊")
	glow._place()
	check(glow.global_position.is_equal_approx(head.global_position + Vector2(heavy.data.light_offset.x * float(heavy.facing), heavy.data.light_offset.y)),
			"人形骨架光源維持既有世界像素偏移")
	# 三種狀態：平常是自己的顏色；發現主角變亮；準備攻擊轉成紅色預兆、更亮。
	heavy._alert_left = 0.0
	heavy._telegraph_left = 0.0
	glow._process(1.0)
	var calm_state := glow.state()
	var calm_level := glow.level()
	var calm_color := light.color
	heavy._alert_left = 5.0
	glow._process(1.0)
	var alert_state := glow.state()
	var alert_level := glow.level()
	var alert_color := light.color
	heavy._telegraph_left = 5.0
	glow._process(1.0)
	glow._process(1.0)
	check(calm_state == &"calm" and alert_state == &"alert" and glow.state() == &"telegraph", "光的狀態跟著敵人：平常、發現主角、準備攻擊")
	check(alert_level > calm_level * 1.3 and glow.level() > alert_level, "發現主角時變亮，準備攻擊時更亮（%.2f → %.2f → %.2f）" % [calm_level, alert_level, glow.level()])
	check(calm_color.is_equal_approx(heavy.data.light_color) and alert_color.is_equal_approx(heavy.data.light_color)
			and light.color.r > 0.9 and light.color.b < calm_color.b - 0.2, "平常與發現主角是它自己的顏色，準備攻擊轉成紅色預兆")
	heavy._alert_left = 0.0
	heavy._telegraph_left = 0.0
	# 死亡：光在死亡演出內熄滅。
	var info := DamageInfo.new()
	info.amount = 99999
	info.team = Combat.Team.PLAYER
	heavy.health.kill(info)
	var faded := false
	for step in 90:
		await frames(1)
		if not is_instance_valid(heavy) or not is_instance_valid(light) or not light.enabled or light.energy <= 0.02:
			faded = true
			break
	check(faded, "敵人死亡後光在 1.5 秒內熄滅")
	# 只靠資料就能讓別的敵人帶燈：複製清掃兵的資料、填上光，就有光；找不到指定的零件時退回腳底的位置並記錄，不會壞。
	var lit_data := (load("res://data/enemies/sweeper.tres") as EnemyData).duplicate() as EnemyData
	lit_data.light_radius = 60.0
	lit_data.light_part = &"test_missing_prop_bone"
	lit_data.light_offset = Vector2(4.0, -30.0)
	var custom := level._create_enemy(lit_data)
	custom.position = feet + Vector2(120.0, -2.0)
	level._entities.add_child(custom)
	await frames(3)
	var custom_glow := custom.find_child("EnemyGlow", false, false) as EnemyGlow
	check(custom_glow != null and custom_glow.light() != null and custom_glow.position.is_equal_approx(Vector2(4.0 * float(custom.facing), -30.0)),
			"只填資料就能讓敵人帶燈；找不到零件時用相對於腳底的位置")
	# 6 個帶燈的敵人：同時亮著的燈數不超過光影品質的上限。
	for index in 6:
		_glow_enemy(level, "heavy_gunner", feet + Vector2(20.0 + 26.0 * float(index), 0.0))
	await frames(6)
	level._light_budget.refresh()
	check(level._light_budget.active_lights <= LightQuality.max_lights(), "6 個帶燈的敵人時，同時亮著的燈不超過上限（%d／%d）" % [level._light_budget.active_lights, LightQuality.max_lights()])
	await _test_creature_glow_anchor(level, feet + Vector2(160.0, 0.0))
	await end_level(level)


## 來源眼點不是關節原點；真貼圖座標在翻面、轉頭和非單位縮放後仍須對齊。
func _test_creature_glow_anchor(level: Level, feet: Vector2) -> void:
	var enemy := _glow_enemy(level, "watchdog", feet)
	await frames(3)
	var glow := enemy.find_child("EnemyGlow", false, false) as EnemyGlow
	var head := enemy.creature.joint_of("head") if enemy.creature != null else null
	var sprite := head.get_child(0) as Sprite2D if head != null else null
	check(glow != null and sprite != null, "看門狗光源掛在正式頭部零件")
	if glow == null or sprite == null:
		return
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var body := head.get_parent() as Node2D
	# PartCreature 關節是遊戲像素；只有 Sprite2D 自身有來源貼圖的 0.08 縮放。
	check(sprite.scale.is_equal_approx(Vector2.ONE * 0.08), "眼點來源貼圖縮放只換算一次")
	for face in [-1, 1]:
		for angle in [-0.35, 0.0, 0.4]:
			enemy.facing = face
			enemy.creature.scale = Vector2(float(face) * 1.3, 0.8)
			body.rotation = 0.17
			body.scale = Vector2(0.9, 1.1)
			body.z_index = 3
			head.rotation = angle
			head.scale = Vector2(1.2, 0.75)
			head.z_index = 2
			enemy.creature.z_index = -1
			glow._searched = false
			glow._place()
			var eye := sprite.to_global(sprite.offset + Vector2(160.5, 63.5))
			var corner := sprite.to_global(sprite.offset + Vector2(163.0, 66.0))
			check(glow.global_position.distance_to(eye) < 0.001, "光源跟隨真眼點：face%d angle%.2f" % [face, angle])
			check(glow.to_global(enemy.data.light_mark * 0.5).distance_to(corner) < 0.001,
					"眼標記範圍隨零件旋轉與縮放，不蓋住整張臉：face%d angle%.2f" % [face, angle])
			check(glow.z_index == 5, "眼標記高於整條父鏈的頭部繪製層：face%d angle%.2f" % [face, angle])

	head.free()
	glow._place()
	var fallback := Vector2(enemy.data.light_offset.x * float(enemy.facing), enemy.data.light_offset.y)
	check(glow.transform.is_equal_approx(Transform2D(0.0, fallback)) and glow.z_index == 1,
			"零件已釋放時恢復腳底偏移與預設繪製層，不保留舊旋轉縮放")


func _glow_enemy(level: Level, id: String, feet: Vector2) -> Enemy:
	var enemy_data := (load("res://data/enemies/%s.tres" % id) as EnemyData).duplicate() as EnemyData
	enemy_data.detect_range = 0.0
	enemy_data.attack_range = 0.0
	enemy_data.move_speed = 0.0
	var enemy := level._create_enemy(enemy_data)
	enemy.position = feet - Vector2(0.0, 2.0)
	level._entities.add_child(enemy)
	enemy.health.setup(999, 0.0)
	return enemy


## 近戰武器的圖與刃光（NE-260）：五把都有圖；握把位置與長度不變；手上、背包、掉落物同一套；刃光是真的光。
func _test_melee_art() -> void:
	MeleeArt.clear_cache()
	var blade_weapon: WeaponData = null
	for id: String in ["melee_blade", "melee_dagger", "melee_glaive", "melee_maul", "melee_whip"]:
		var weapon := load("res://data/weapons/melee/%s.tres" % id) as WeaponData
		if id == "melee_blade":
			blade_weapon = weapon
		var entry := MeleeArt.art(weapon)
		check(not entry.is_empty() and entry.get("texture") != null and entry.get("glow") != null, "%s 有圖與發光層" % id)
		if entry.is_empty():
			continue
		var size: Vector2 = entry["size"]
		var grip: Vector2 = entry["grip"]
		check(grip.x > 0.0 and grip.x < size.x * 0.7 and grip.y > 0.0 and grip.y < size.y, "%s 的握把在圖裡面（手握的位置對得上）" % id)
		# 握把在原點、刃尖朝 +x：圖的右端要落在原本線條的長度附近（鞭子的圖只有握把，細線仍然用線段畫到原本的長度）。
		if weapon.melee_shape != "whip":
			var tip := size.x - grip.x
			check(absf(tip - weapon.melee_length) <= weapon.melee_length * 0.15 + 2.0, "%s 的長度和原本一樣（圖 %.1f、原本 %.1f）" % [id, tip, weapon.melee_length])
		var spec := MeleeArt.light_spec(weapon)
		check(float(spec.get("radius", 0.0)) > 0.0 and float(spec.get("energy", 0.0)) > 0.0 and float(spec.get("swing", 0.0)) >= 1.0
				and float(spec.get("at", -1.0)) >= 0.0 and float(spec.get("at", -1.0)) <= maxf(weapon.melee_length, size.x), "%s 有刃光的設定，光在刀身上" % id)
		check(MeleeArt.item_icon(weapon).get_size() == Vector2(MeleeArt.ITEM_SIZE) and MeleeArt.ammo_icon(weapon).get_size() == Vector2(MeleeArt.AMMO_SIZE),
				"%s 的背包卡片與武器欄圖示大小不變" % id)
		check(not ItemIcons.world(id).is_empty(), "%s 掉在場景裡有圖" % id)
	# 沒有圖的武器退回線條，不會壞。
	var odd := blade_weapon.duplicate() as WeaponData
	odd.id = &"test_missing_prop_melee"
	check(MeleeArt.art(odd).is_empty() and MeleeArt.light_spec(odd).is_empty() and not MeleeArt.segments(odd).is_empty()
			and MeleeArt.item_icon(odd).get_size() == Vector2(MeleeArt.ITEM_SIZE), "沒有圖的近戰武器退回線條，沒有刃光")

	# 刃光：拿在手上有一小圈；揮動時變亮；減少閃光時變亮得比較少；換成槍就熄滅。
	var reduce_before := Settings.get_reduce_flashes()
	Settings.set_reduce_flashes(false)
	var level := await start_level(load("res://data/levels/ch1_warehouse.tres") as LevelData)
	for node: Node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var player := level.player
	player.loadout.reset(blade_weapon)
	await frames(40)
	var blade := player.find_child("BladeLight", true, false) as BladeLight
	check(blade != null, "主角身上有刃光元件")
	if blade != null:
		var idle := blade.energy()
		check(idle > 0.05 and blade.light().is_in_group(LightKit.SCENE_LIGHTS) and blade.light().color.is_equal_approx(blade_weapon.color),
				"拿著熱能長刀時有刃光，顏色是武器的顏色，而且是登記在場景裡的光（%.2f）" % idle)
		var hold := player._visual.melee_hold()
		check(blade.global_position.distance_to(hold.origin) <= blade_weapon.melee_length + 2.0 and blade.global_position.distance_to(hold.origin) > 2.0,
				"刃光在刀身上，不在手上也不在身體上")
		var swing := await _swing_peak(player, blade)
		check(swing > idle * 1.25, "揮動時刃光變亮（%.2f → %.2f）" % [idle, swing])
		Settings.set_reduce_flashes(true)
		await frames(40)
		var calm_swing := await _swing_peak(player, blade)
		check(calm_swing < swing * 0.95 and calm_swing >= idle * 0.95, "減少閃光打開時揮動沒有那麼亮（%.2f，原本 %.2f）" % [calm_swing, swing])
		Settings.set_reduce_flashes(false)
		player._interrupt_melee()
		player.loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
		await frames(60)
		check(blade.energy() <= 0.01, "換成槍之後刃光熄滅")
	Settings.set_reduce_flashes(reduce_before)
	await end_level(level)


## 揮一刀，回傳過程中刃光最亮的亮度。
func _swing_peak(player: Player, blade: BladeLight) -> float:
	player._interrupt_melee()
	player._melee_cooldown_left = 0.0
	await frames(30)
	var peak := 0.0
	if not player._try_melee():
		return peak
	for step in 40:
		await frames(1)
		peak = maxf(peak, blade.energy())
	player._interrupt_melee()
	return peak


## 近戰武器握在手裡（NE-275）：前手握拳、握把在掌心；不出招時有自己的拿法、整把在地面以上；
## 雙手武器另一隻手握在桿上；揮動時武器不是和前臂綁死（會落後、會多甩一點），收招後回到拿法。
func _test_melee_grip() -> void:
	var level := await start_level(load("res://data/levels/ch1_warehouse.tres") as LevelData)
	for node: Node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var player := level.player
	var visual := player._visual
	var rig := visual.rig
	var held := visual.melee_held()
	check(held != null and held.get_parent() == rig, "近戰武器排在骨架裡（才能畫在握拳的手指後面）")
	var hand_sprite := rig.find_children("hand_front", "Sprite2D", true, false)[0] as Sprite2D
	# 瞄準固定朝右（用搖桿的瞄準方向），整段測試不會自己轉身。
	var gamepad_before := AimInput.using_gamepad
	var stick_before := AimInput._last_stick_dir
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	var two_handed := {"melee_blade": true, "melee_glaive": true, "melee_maul": true}
	for id: String in ["melee_blade", "melee_dagger", "melee_glaive", "melee_maul", "melee_whip"]:
		var weapon := load("res://data/weapons/melee/%s.tres" % id) as WeaponData
		player._interrupt_melee()
		player.loadout.reset(weapon)
		player.facing = 1
		player.aim_dir = Vector2.RIGHT
		visual._combat_hold = INF  # 全程待戰：平時武器會放低（NE-584），收招後要和出招前比同一種拿法。
		await physics_frames(40)
		var hold := visual.melee_hold()
		var hand := rig.bone(&"hand_front")
		check(rig.hand_grip_offset(&"hand_front") != Vector2.ZERO, "%s：前手換成握拳的手" % id)
		check(held.is_visible_in_tree() and held.z_index == hand_sprite.z_index and held.get_index() == 0, "%s：武器和前手同一層、比前手早畫（手指蓋在握把上）" % id)
		check(hold.origin.distance_to(hand.global_transform * rig.hand_grip_offset(&"hand_front")) < 0.01 and hold.origin.distance_to(hand.global_position) < 6.0,
				"%s：握把在掌心的握點上" % id)
		var along := (hand.global_position - rig.bone(&"arm_front_lower").global_position).normalized()
		check(absf(along.angle_to(hold.x)) > 0.15, "%s：不出招時有自己的拿法，不是筆直沿著前臂（差 %.2f 弧度）" % [id, absf(along.angle_to(hold.x))])
		var entry := MeleeArt.art(weapon)
		var size: Vector2 = entry["size"]
		var grip: Vector2 = entry["grip"]
		var floor_y := player.global_position.y
		for crouch: bool in [false, true]:
			player.is_crouching = crouch
			await physics_frames(30)
			hold = visual.melee_hold()
			var lowest := maxf((hold.origin + hold.x * (size.x - grip.x)).y, (hold.origin - hold.x * grip.x).y) + size.y * 0.5
			check(lowest <= floor_y + 0.01, "%s：%s時整把武器在地面以上（最低點離地 %.1f）" % [id, "蹲下" if crouch else "站著", floor_y - lowest])
		player.is_crouching = false
		await physics_frames(20)
		check(rig.second_hand_on_weapon == two_handed.has(id), "%s：%s" % [id, "另一隻手握在桿上" if two_handed.has(id) else "單手武器，另一隻手不去握"])
		if two_handed.has(id):
			var back_hand := rig.bone(&"hand_back")
			var shaft := held.second_grip()
			check((back_hand.global_transform * rig.hand_grip_offset(&"hand_back")).distance_to(shaft) < 2.5, "%s：後手的掌心在桿上（差 %.1f）" % [id,
					(back_hand.global_transform * rig.hand_grip_offset(&"hand_back")).distance_to(shaft)])
		# 站著不動時武器是靜止的，不會每一格左右抖。
		var still_low := INF
		var still_high := -INF
		for step in 12:
			await physics_frames(1)
			still_low = minf(still_low, held.angle())
			still_high = maxf(still_high, held.angle())
		check(still_high - still_low < 0.03, "%s：站著不動時武器不抖（12 格內角度變化 %.3f 弧度）" % [id, still_high - still_low])
		# 揮一下：過程中武器和前臂的夾角會變（落後或多甩），握把始終在掌心；收招後回到原本的拿法。
		var rest := held.angle()
		player._melee_cooldown_left = 0.0
		var spread_low := INF
		var spread_high := -INF
		var off_palm := 0.0
		if player._try_melee():
			for step in 240:
				await physics_frames(1)
				if player._melee_phase == Player.MeleePhase.NONE:
					break
				hold = visual.melee_hold()
				along = (hand.global_position - rig.bone(&"arm_front_lower").global_position).normalized()
				var gap := along.angle_to(hold.x) * float(player.facing)
				spread_low = minf(spread_low, gap)
				spread_high = maxf(spread_high, gap)
				off_palm = maxf(off_palm, hold.origin.distance_to(hand.global_transform * rig.hand_grip_offset(&"hand_front")))
		check(spread_high - spread_low > 0.08, "%s：揮動時武器不是和前臂綁死（夾角變化 %.2f 弧度）" % [id, spread_high - spread_low])
		check(off_palm < 0.01, "%s：揮動的每一格握把都在掌心" % id)
		await physics_frames(50)
		check(absf(angle_difference(rest, held.angle())) < 0.12, "%s：收招後回到原本的拿法（差 %.2f 弧度）" % [id, angle_difference(rest, held.angle())])
	player.loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	await physics_frames(10)
	check(not held.visible and not rig.second_hand_on_weapon, "換成槍之後近戰武器收起來，後手不再去握")
	AimInput.using_gamepad = gamepad_before
	AimInput._last_stick_dir = stick_before
	await end_level(level)


## 軟鞭（NE-276）：鞭身從頭到尾是同一條在模擬的繩子——整招沒有一格變成直尺、也不會一格跳直；
## 出招那一刻鞭梢在招式的最遠點附近；彎從握把往鞭梢傳；垂著時不鑽地；收起來再拿出來不會彈；被打斷照樣落下。
func _test_soft_whip() -> void:
	var level := await start_level(load("res://data/levels/ch1_warehouse.tres") as LevelData)
	for node: Node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var player := level.player
	var held := player._visual.melee_held()
	var gamepad_before := AimInput.using_gamepad
	var stick_before := AimInput._last_stick_dir
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	var weapon := load("res://data/weapons/melee/melee_whip.tres") as WeaponData
	player.loadout.reset(weapon)
	player.facing = 1
	player.aim_dir = Vector2.RIGHT
	# 平時手垂在身側，鞭身從較低的地方垂下來，要兩秒多才完全靜下來。
	await physics_frames(150)
	var whip := held.whip()
	check(whip != null and whip.is_laid(), "拿著鞭類武器時有一條在模擬的鞭身")
	if whip == null:
		await end_level(level)
		return
	var floor_y := player.global_position.y
	var hold := player._visual.melee_hold()
	check(whip.node(0).distance_to(hold.origin) < 8.0, "鞭身接在握把的出線口上（離掌心 %.1f）" % whip.node(0).distance_to(hold.origin))
	check(whip.tip().y > hold.origin.y + 6.0 and whip.tip().y <= floor_y + 0.01, "垂著時鞭梢在手的下方、不鑽進地板（鞭梢離地 %.1f）" % (floor_y - whip.tip().y))
	var still := whip.tip()
	await physics_frames(20)
	check(whip.tip().distance_to(still) < 1.5, "站著不動時鞭身靜下來，不一直抖（20 格移動 %.2f）" % whip.tip().distance_to(still))
	# 甩一下，逐格量。
	var attack := MeleeData.set_of(weapon).attack("lash")
	player._melee_cooldown_left = 0.0
	var straight_max := 0.0
	var jump_max := 0.0
	var previous := whip.straightness()
	var tip_gap := INF
	var wave_seen := false
	var below_floor := 0.0
	var root_gap := 0.0
	var seen_active := false
	var bow_min := INF
	check(player._try_melee(), "甩得出去")
	for step in 110:
		await physics_frames(1)
		var now := whip.straightness()
		straight_max = maxf(straight_max, now)
		if player._melee_phase != Player.MeleePhase.NONE:
			jump_max = maxf(jump_max, now - previous)
		previous = now
		hold = player._visual.melee_hold()
		root_gap = maxf(root_gap, whip.node(0).distance_to(hold.origin))
		for index in SoftWhip.NODES:
			below_floor = maxf(below_floor, whip.node(index).y - floor_y)
		var reach_point := player.global_position + Vector2(0.0, -Player.BODY_SIZE.y * 0.55) + Vector2.RIGHT * float(attack["range"])
		if player._melee_phase == Player.MeleePhase.ACTIVE:
			seen_active = true
			tip_gap = minf(tip_gap, whip.tip().distance_to(reach_point))
			# 鞭梢到位的這幾格，鞭身離「握把到鞭梢的直線」最遠的那一節有多遠（佔鞭身長度的比例）：是弧，不是直線。
			var chord := whip.tip() - whip.node(0)
			var bow := 0.0
			for index in SoftWhip.NODES:
				bow = maxf(bow, absf((whip.node(index) - whip.node(0)).cross(chord.normalized())))
			bow_min = minf(bow_min, bow / maxf(1.0, whip.length()))
		elif player._melee_phase == Player.MeleePhase.WINDUP:
			# 甩到一半：靠握把的那幾節已經在握把前面，靠鞭梢的那幾節還在握把後面。
			var near := whip.node(4).x - whip.node(0).x
			var far := whip.node(SoftWhip.NODES - 1).x - whip.node(0).x
			if near > 2.0 and far < -2.0:
				wave_seen = true
	check(seen_active and tip_gap <= float(attack["range"]) * 0.15, "出招時鞭梢到了招式的最遠點附近（最近 %.1f，招式距離 %s）" % [tip_gap, attack["range"]])
	check(straight_max < 0.99, "整招沒有任何一格變成一把尺（最直 %.3f）" % straight_max)
	check(bow_min >= 0.04, "鞭梢到位的每一格鞭身都是弧形（離直線最遠的一節至少是鞭身長度的 %.3f）" % bow_min)
	# 甩出去本來就快（前搖只有十個影格），這個數字只是記錄：招式期間每一格最多變直多少。
	print("SOFT_WHIP straightness max %.3f, largest one-frame straightening during the move %.3f, bow at reach %.3f, tip gap %.1f" % [straight_max, jump_max, bow_min, tip_gap])
	check(wave_seen, "甩出去時彎從握把往鞭梢傳（握把那端已朝前、鞭梢還在後面）")
	check(below_floor <= 0.01 and root_gap < 8.0, "整招鞭身不鑽進地板、握把端一直接在手上（低於地面 %.2f、離掌心 %.1f）" % [below_floor, root_gap])
	check(whip.tip().y > player._visual.melee_hold().origin.y and whip.length() < float(attack["range"]) * 0.6, "收招後鞭身落下、線收回去（長度 %.0f）" % whip.length())
	# 甩到一半被打斷：鞭身照樣落下，不停在半空。
	player._melee_cooldown_left = 0.0
	player._try_melee()
	await physics_frames(8)
	player._interrupt_melee()
	await physics_frames(70)
	check(whip.tip().y > player._visual.melee_hold().origin.y + 4.0, "甩到一半被打斷，鞭身落下來")
	# 換武器收起來，再拿出來不會從舊位置彈過來。
	player.loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	await physics_frames(6)
	check(not whip.is_laid(), "換成槍，鞭身收起來")
	player.global_position.x += 160.0
	player.loadout.reset(weapon)
	await physics_frames(3)
	hold = player._visual.melee_hold()
	check(whip.is_laid() and whip.tip().distance_to(hold.origin) < float(attack["range"]) * 0.5, "換了位置再拿出來，鞭身在手邊重新垂好（鞭梢離手 %.0f）" % whip.tip().distance_to(hold.origin))
	player.loadout.reset(load("res://data/weapons/pistol.tres") as WeaponData)
	AimInput.using_gamepad = gamepad_before
	AimInput._last_stick_dir = stick_before
	await end_level(level)


## 釋放用不到的環境貼圖（BG-32）：資料檢查不把過場舞台圖留在記憶體；沒有人在用的環境貼圖會被放掉、有人在用的不會；
## 預載只留現在這個區域的鄰居用得到的。
func _test_texture_release() -> void:
	var stage_image := "res://art/environment/stages/white_room.webp"
	var prop_image := "res://art/environment/props/ac_unit_big.png"
	check(ResourceLoader.exists(stage_image) and ResourceLoader.exists(prop_image), "測試用的兩張環境貼圖存在")
	TextureRelease.release_now()
	# 只問大小：不留在快取裡。
	var size := RigLibrary.texture_size(stage_image)
	check(size.x > 0.0 and not RigLibrary.cached_texture_paths().has(stage_image), "只問大小不會把貼圖留在快取（%s）" % size)
	check(RigLibrary.texture_size("res://art/environment/stages/no_such_stage.webp") == Vector2.ZERO, "不存在的貼圖大小是零，不報錯")
	# 劇本與過場的資料檢查跑完，快取裡沒有任何過場的整張舞台或場景圖。
	var problems := Story.validate()
	var pinned := PackedStringArray()
	for path in RigLibrary.cached_texture_paths():
		if path.contains("/environment/stages/") or path.contains("/environment/scenes/"):
			pinned.append(path)
	check(pinned.is_empty(), "資料檢查之後快取裡沒有過場舞台圖（留下 %d 張；檢查本身回報 %d 個問題）" % [pinned.size(), problems.size()])
	# 有人在用的不放、沒人用的放掉；放掉之後再要用會重新載入。
	var holder := Sprite2D.new()
	holder.texture = RigLibrary.texture(stage_image)
	TextureRelease.release_now()
	check(RigLibrary.cached_texture_paths().has(stage_image), "還有節點在用的貼圖不會被放掉")
	holder.texture = null
	check(TextureRelease.release_now() >= 1 and not RigLibrary.cached_texture_paths().has(stage_image), "沒有人在用了就放掉")
	var reloads := RigLibrary.reloads_after_release
	holder.texture = RigLibrary.texture(stage_image)
	check(holder.texture != null and RigLibrary.reloads_after_release == reloads + 1, "放掉之後再要用會重新載入，而且有計數")
	holder.texture = null
	# 受光貼圖（有法線的擺設）也一樣。
	var lit := LitTextures.load_texture(prop_image)
	holder.texture = lit
	lit = null
	TextureRelease.release_now()
	check(LitTextures._cache.has(prop_image), "還在用的受光貼圖不會被放掉")
	holder.texture = null
	TextureRelease.release_now()
	check(not LitTextures._cache.has(prop_image) and not LitTextures._normals.has(prop_image) and not RigLibrary.cached_texture_paths().has(prop_image),
			"沒有人在用的受光貼圖連同法線一起放掉")
	holder.free()
	# 真的關卡：釋放之後，背牆畫過的立面貼圖都還在（背牆是用繪製指令畫的，自己沒留著就會被放掉、整面牆變白）。
	var level := await start_level(load("res://data/levels/ch1_street.tres") as LevelData)
	await frames(4)
	TextureRelease.release_now()
	var walls := level.find_children("*", "BackWall", true, false)
	var missing := 0
	var drawn := 0
	for wall: BackWall in walls:
		for path: String in wall._held:
			if wall._held[path] == null:
				continue
			drawn += 1
			if wall._held[path].get_width() <= 0:
				missing += 1
	check(not walls.is_empty() and drawn > 20 and missing == 0, "釋放之後背牆的 %d 張貼圖都還在（不見 %d 張）" % [drawn, missing])
	await end_level(level)
	# 角色零件不在範圍裡：只放環境貼圖。
	var part := "res://art/characters/rin/parts/head.png"
	RigLibrary.texture(part)
	TextureRelease.release_now()
	check(RigLibrary.cached_texture_paths().has(part), "角色零件不會被放掉（只放環境貼圖）")
	# 預載只留現在這個區域用得到的。
	AssetPrefetch.clear()
	AssetPrefetch._remember(stage_image, load(stage_image) as Texture2D)
	AssetPrefetch._remember(prop_image, load(prop_image) as Texture2D)
	AssetPrefetch._retain_only(PackedStringArray([prop_image]))
	check(AssetPrefetch._cache.has(prop_image) and not AssetPrefetch._cache.has(stage_image) and AssetPrefetch._cache_bytes == AssetPrefetch._cache_sizes[prop_image],
			"換區域後，預載裡不屬於新區域的貼圖放掉，用量跟著扣掉")
	AssetPrefetch.clear()
	await frames(1)

func _test_platform_deck_structure() -> void:
	var layout := LevelLayout.new()
	layout.width = 28
	layout.height = 9
	layout.rows = PackedStringArray([
		".........#..................",
		"............................",
		"............................",
		"..=......=.........====....=",
		"............................",
		"............................",
		"............................",
		"...................####.....",
		"............................",
	])
	layout.platform_rects.assign([
		Rect2i(2, 3, 1, 1), Rect2i(9, 3, 1, 1), Rect2i(19, 3, 4, 1), Rect2i(27, 3, 1, 1),
	])
	var walls := BackWallGeometry.new()
	walls.support_rects.append(Rect2(0, 40, 100, 70))
	var terrain := Terrain.new()
	terrain.wall_geometry = walls
	terrain.build(layout)

	var platforms := terrain.get_node("Platforms") as StaticBody2D
	check(platforms.collision_layer == Layers.PLATFORM and platforms.get_child_count() == 4,
			"decorative supports add no platform collision bodies")
	for shape: CollisionShape2D in platforms.get_children():
		var bounds := shape.shape as RectangleShape2D
		check(shape.one_way_collision and bounds.size.y == 6.0 and shape.position.y - bounds.size.y * 0.5 == 48.0,
				"the landing line and thin one-way shape still match the original cells")

	var deck := terrain._platform_decks
	check(deck._decks_by_chunk[0].has(Rect2(304, 48, 64, 6)) and deck._decks_by_chunk[1].has(Rect2(304, 48, 64, 6)),
			"a deck spanning two chunks retains a continuous deck and shared boundary")
	var left_mounts: Array = deck._supports_by_chunk.get(0, [])
	var right_mounts: Array = deck._supports_by_chunk.get(1, [])
	check(left_mounts.size() == 3 and right_mounts.size() == 1, "each visible anchor is owned by exactly one chunk")
	if left_mounts.size() == 3 and right_mounts.size() == 1:
		var wall_mount: Variant = left_mounts[0]
		var ceiling_mount: Variant = left_mounts[1]
		var post: Variant = left_mounts[2]
		var support_kind := Terrain.PlatformDeck.SupportKind
		check(wall_mount.kind == support_kind.WALL and wall_mount.end > wall_mount.top, "wall hardware covers the bracket's actual mount")
		check(ceiling_mount.kind == support_kind.HANGER and ceiling_mount.end == 16.0, "a hanger meets the underside of the solid overhead")
		check(post.kind == support_kind.POST and post.end == 112.0, "a post meets the top of solid ground")
		# 甲板上下都沒有看得到的結構時不畫支撐（NE-462：不再有吊到畫面外的細黑桿）。
		for mount: Variant in right_mounts:
			check(not (mount.kind == support_kind.HANGER and mount.end == 0.0), "a span with no visible structure gets no rod running out of frame")
	terrain.free()


## 每種地方自己的架子（BG-160）：資料裡寫的主題和圖都在；沒寫的用鋼架。
func _test_deck_looks() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DeckLook.PATH))
	for id: String in data["maps"]:
		var theme := load("res://data/environment/themes/%s.tres" % id) as EnvironmentTheme
		var look := DeckLook.for_theme(theme)
		check(look != null, "the racks of %s have their own look" % id)
		if look != null:
			look.load_art(func(path: String) -> Texture2D: return LitTextures.load_texture(path, Vector2i(64, 64)))
			var size := look._texture.get_size() / DeckLook.PX
			for piece: Rect2 in [DeckLook.RUN, DeckLook.LEFT, DeckLook.RIGHT, DeckLook.BRACE, DeckLook.FOOT, DeckLook.CAP, DeckLook.POST, DeckLook.HANGER, DeckLook.STAIN]:
				check(Rect2(Vector2.ZERO, size).encloses(piece), "rack piece %s is on the picture of %s" % [piece, id])
	check(DeckLook.for_theme(null) == null, "a place without its own racks keeps the steel ones")
	# 後面有牆的鎖在牆上，柱子只在兩端、而且不擋在樓的前面（BG-160）。
	for id: String in data["maps"]:
		var level := load("res://data/levels/%s.tres" % id) as LevelData
		var layout := LevelBuilder.parse(level)
		var walls := BackWallGeometry.new()
		walls.setup(layout, hash(level.id), level.environment)
		var racks: Array[Rect2] = []
		for cells in layout.platform_rects:
			racks.append(layout.cells_to_pixels(cells))
		var deck := Terrain.PlatformDeck.new()
		deck.build(layout, level.environment, walls, racks)
		var steel := Terrain.PlatformDeck.new()
		steel.build(layout, null, walls, racks)
		var props: Array = deck._supports_by_chunk.values().reduce(func(all: Array, some: Array) -> Array: return all + some, [])
		var steel_props: Array = steel._supports_by_chunk.values().reduce(func(all: Array, some: Array) -> Array: return all + some, [])
		for rack in racks:
			var under := func(prop: Variant) -> bool: return is_equal_approx(prop.top, rack.position.y + Terrain.PlatformDeck.BEAM_DEPTH - 1.0) and prop.x >= rack.position.x and prop.x <= rack.end.x
			check(props.any(under) or not steel_props.any(under), "the rack at %s in %s is still held up" % [rack.position, id])
			check(props.filter(func(prop: Variant) -> bool: return prop.kind == Terrain.PlatformDeck.SupportKind.POST and under.call(prop)).size() <= 2, "the rack at %s in %s stands on two posts at most" % [rack.position, id])
		for prop: Variant in props:
			if prop.kind == Terrain.PlatformDeck.SupportKind.POST and walls.is_near(prop.x):
				check(not walls.covers(Rect2(prop.x, prop.end - 2.0, 1.0, 1.0)), "the post at %d in %s goes down behind the house" % [prop.x, id])


## 貨櫃（BG-161）：任何長短都剛好拼滿、沒有一塊被拉長；同一張地圖的兩個同色貨櫃不一樣；太窄的不畫成貨櫃。
func _test_container_boxes() -> void:
	for size: Vector2 in [Vector2(96, 48), Vector2(64, 80), Vector2(48, 48), Vector2(64, 48), Vector2(48, 80), Vector2(96, 32)]:
		var box := ContainerBox.create(Rect2(Vector2(32, 16), size), &"container_red", 0)
		var other := ContainerBox.create(Rect2(Vector2(32, 16), size), &"container_red", 1)
		check(box != null and other != null, "a %s container can be drawn" % size)
		if box == null or other == null:
			continue
		var x := 0.0
		var on_sheet := true
		for column in box.columns():
			check(is_equal_approx(column.x, x), "the parts of a %s container meet at %.1f" % [size, x])
			on_sheet = on_sheet and column.y >= 0.0 and (column.y + column.z) * ContainerBox.PX <= box._paint.get_width()
			x += column.z
		check(is_equal_approx(x, size.x) and on_sheet, "the parts fill a %s container without stretching" % size)
		check(box._flip != other._flip and box._color != other._color, "two containers on one map differ")
		box.free()
		other.free()
	check(ContainerBox.create(Rect2(0, 0, 16, 288), &"container_rust", 0) == null, "a one-tile column stays plain sheet metal")


## 主光（BG-67）：資料壞掉時不加主光；遮住程度變化夠慢；兩個狀態看得出差別；光暈在角色後面、漫射在前面且不加亮；
## 輪廓光跟主光同色；「減少動態」時固定；低畫質只留照亮表面的光；光柱照到地面為止。
func _test_key_light() -> void:
	check(KeyLightData.parse(null, "test_key_light_bad") == null, "an area without key_light has no key light")
	check(KeyLightData.parse({"x": 3, "y": 2}, "test_key_light_bad") != null, "a key light needs only its position; everything else has a default")
	var bad_samples: Array = [[1, 2], {"y": 2}, {"x": 3, "y": 2, "color": [2.0, 0.0, 0.0]}, {"x": 3, "y": 2, "occlusion": [0.9, 0.1]},
		{"x": 3, "y": 2, "period": 2}, {"x": 3, "y": 2, "front_wash": 0.9}, {"x": 3, "y": 2, "shafts": {"count": "many"}}, {"x": "left", "y": 2}]
	for sample: Variant in bad_samples:
		check(KeyLightData.parse(sample, "test_key_light_bad") == null, "broken key light data is rejected: %s" % [sample])
	var level_data := load("res://data/levels/ch3_glass_edge.tres") as LevelData
	var data := KeyLightData.parse(level_data.load_layout_value("key_light"), "ch3_glass_edge")
	check(data != null, "the chapter 3 sunlit area has a key light")
	if data == null:
		return
	# 不會被當成閃爍：遮住程度每秒最多變化 0.06，實際取樣也不超過；兩個極端都會出現。
	check(data.max_rate() < 0.06, "the key light changes slowly (%.3f per second)" % data.max_rate())
	var worst := 0.0
	var low := 1.0
	var high := 0.0
	for i in 4000:
		var t := float(i) * 0.05
		worst = maxf(worst, absf(data.occlusion_at(t + 0.05) - data.occlusion_at(t)) / 0.05)
		low = minf(low, data.occlusion_at(t))
		high = maxf(high, data.occlusion_at(t))
	check(worst <= data.max_rate() + 0.0001, "sampled change (%.4f/s) stays under the stated limit" % worst)
	check(low < data.occlusion_min + 0.1 and high > data.occlusion_max - 0.1, "both the open and the covered state happen (%.2f..%.2f)" % [low, high])

	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_quality := Settings.get_light_quality()
	Settings.set_reduce_ui_motion(false)
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	var level := await start_level(level_data)
	var key := level.find_child("KeyLight", true, false) as KeyLight
	check(key != null, "the sunlit area spawns its key light")
	if key != null:
		check(key._back.z_index == WorldLayers.KEY_LIGHT_BACK and WorldLayers.KEY_LIGHT_BACK < WorldLayers.TERRAIN and not key._back.z_as_relative, "the halo and shafts are drawn behind every character and behind the walkway, so the ground edge stays readable")
		var last_prop := -1
		for node in level.get_node("World").get_children():
			if node is PropNode:
				last_prop = maxi(last_prop, node.get_index())
		check(key.get_index() > last_prop, "the key light is added after every background prop, so its glow lies over them on the same layer")
		check(key._sheen.z_index == WorldLayers.KEY_LIGHT_SHEEN and WorldLayers.KEY_LIGHT_SHEEN > WorldLayers.TERRAIN and WorldLayers.KEY_LIGHT_SHEEN < WorldLayers.CHARACTERS_BOTTOM, "the floor sheen sits on the ground, under the characters")
		check(key._front.z_index == WorldLayers.KEY_LIGHT_FRONT and WorldLayers.KEY_LIGHT_FRONT > WorldLayers.CHARACTERS_TOP and WorldLayers.KEY_LIGHT_FRONT < WorldLayers.PROJECTILES, "the faint wash is in front of the characters and behind bullets")
		# BG-70：光暈與光柱用一般混合，顏色不超過 1，不會超過泛光門檻去洗淡上層的提示與氣泡；光心不是純白。
		var glow_material := key._back.material as CanvasItemMaterial
		check(glow_material != null and glow_material.blend_mode == CanvasItemMaterial.BLEND_MODE_MIX, "the halo and shafts blend toward the light colour instead of adding light, so they never bloom over prompts")
		var core := key.core_color()
		check(core.r <= 1.0 and core.g <= 1.0 and core.b <= 1.0 and minf(core.g, core.b) < 0.95, "the brightest part of the halo is warm, not pure white (%s)" % core)
		check(WorldLayers.KEY_LIGHT_FRONT < WorldLayers.ABOVE_CHARACTERS and WorldLayers.KEY_LIGHT_FRONT < WorldLayers.WORLD_PROMPTS and WorldLayers.KEY_LIGHT_FRONT < WorldLayers.MAP_BUBBLES, "prompts, map bubbles and overhead markers are drawn above every key light layer")
		var wash_material := key._front.material as CanvasItemMaterial
		check(wash_material != null and wash_material.blend_mode == CanvasItemMaterial.BLEND_MODE_MIX, "the wash in front of characters only tints (normal blend), so it cannot brighten hair to white")
		KeyLight.forced_occlusion = 0.1
		key._process(0.0)
		var open_radius := key.halo_radius()
		var open_shafts := key.shaft_strength()
		var open_energy := key._light.energy
		KeyLight.forced_occlusion = 0.9
		key._process(0.0)
		check(open_radius > key.halo_radius() * 1.5, "the halo shrinks when the light is covered (%.0f -> %.0f)" % [open_radius, key.halo_radius()])
		check(key.shaft_strength() > open_shafts * 2.0, "shafts stand out when the light is covered (%.2f -> %.2f)" % [open_shafts, key.shaft_strength()])
		check(key._light.energy < open_energy, "the surface light dims when covered")
		KeyLight.forced_occlusion = -1.0
		await frames(2)
		check(level._lighting._rim_light.color.is_equal_approx(key.data.color), "the rim light takes the key light's colour")
		var landed := 0
		for i in key.shaft_starts.size():
			if key.shaft_landed[i] == 1:
				landed += 1
				var land := key.global_position + key.shaft_starts[i] + key.shaft_direction * key.shaft_lengths[i]
				var floor_y: float = level._layout.surface_heights[clampi(int(land.x / level._layout.tile_size), 0, level._layout.surface_heights.size() - 1)]
				check(land.y <= floor_y + 4.0, "shaft %d stops at the floor (%.0f vs %.0f)" % [i, land.y, floor_y])
		check(landed > 0, "at least one shaft reaches the floor")
		Settings.set_reduce_ui_motion(true)
		key._process(7.0)
		var held := key.occlusion
		key._process(13.0)
		check(is_equal_approx(held, key.occlusion) and is_equal_approx(held, key.data.middle_occlusion()), "with reduced motion the key light holds still at its middle state")
		Settings.set_light_quality(LightQuality.Tier.LOW)
		key._process(0.0)
		check(not key._back.visible and not key._front.visible and key._light.enabled and key._light.visible, "low quality drops the halo and shafts but keeps the surface light")
	Settings.set_reduce_ui_motion(previous_motion)
	Settings.set_light_quality(previous_quality)
	await end_level(level)


## 近前景（BG-68）：每一個寫了 near_foreground 的區域，排出來的每一件都只到小腿以下或頭頂以上（戰鬥範圍更矮、不垂掛）；
## 零件庫完整；壞資料略過並記錄；畫在角色之上、子彈與提示之下；三個畫質都畫；「減少動態」時垂掛物不動。
func _test_near_foreground() -> void:
	var library := NearForeground.library()
	check(library.size() >= 4, "the near-foreground library has pieces (%d)" % library.size())
	for id: String in library:
		var piece: Dictionary = library[id]
		if piece.get("strip", false) == true:
			check(str(piece.get("anchor", "")) == "bottom" and typeof(piece.get("rise")) in [TYPE_INT, TYPE_FLOAT] and typeof(piece.get("depth")) in [TYPE_INT, TYPE_FLOAT], "near-foreground strip %s is a walkway-edge shape with a rise and depth" % id)
		else:
			check(str(piece.get("anchor", "")) in ["bottom", "top"] and RigLibrary.optional_texture(str(piece.get("texture", ""))) != null, "near-foreground piece %s has an anchor and an existing texture" % id)
	var flat := func(_x: float) -> float: return 320.0
	check(NearForeground.plan("rows", flat, PackedFloat32Array(), 16.0, "test_near_foreground_bad").is_empty(), "a broken near_foreground entry draws nothing")
	check(NearForeground.plan([{"anchor": "side", "pieces": ["fence"]}, {"anchor": "bottom", "pieces": ["no_such_piece"]}], flat, PackedFloat32Array(), 16.0, "test_near_foreground_bad").is_empty(), "unknown anchors and pieces are skipped")
	var greedy := NearForeground.plan([{"anchor": "bottom", "pieces": ["fence"], "rise": 60, "spacing": [10, 20], "from": 0, "to": 60}], flat, PackedFloat32Array(), 16.0, "test_near")
	check(not greedy.is_empty() and greedy.all(func(e: Dictionary) -> bool: return (e["rect"] as Rect2).position.y >= 320.0 - NearForeground.CALF_RISE), "a walkway row asking to rise 60 px is held at calf height")
	var fight := NearForeground.plan([{"anchor": "top", "pieces": ["cables"], "spacing": [10, 20], "from": 0, "to": 40}], flat, PackedFloat32Array([160.0, 480.0]), 16.0, "test_near")
	check(fight.is_empty(), "nothing hangs over a combat section")
	var checked := 0
	for level_data: LevelData in ResourceCatalog.load_dir("res://data/levels", LevelData, "EnvironmentSuite"):
		var rows: Variant = level_data.load_layout_value("near_foreground")
		if rows == null:
			continue
		var layout := LevelBuilder.parse(level_data)
		var surface := func(x: float) -> float: return layout.surface_heights[clampi(int(x / layout.tile_size), 0, layout.surface_heights.size() - 1)]
		var enemy_x := PackedFloat32Array()
		for spawn in layout.spawns:
			if spawn["resource"] is EnemyData:
				enemy_x.append((spawn["position"] as Vector2).x)
		var placements := NearForeground.plan(rows, surface, enemy_x, float(layout.tile_size), level_data.id, layout.ground_y, layout.stand_heights, layout.reachable_items())
		var items := layout.reachable_items()
		check(not placements.is_empty(), "%s places some near foreground" % level_data.id)
		checked += 1
		# BG-71：擺的東西合位置——高架段（走道比地面高很多、底下是空的）只有橋面下的結構與矮樁，有地面的外緣才有欄杆與花台邊。
		for entry in placements:
			if entry.get("strip", false) != true:
				continue
			var rect: Rect2 = entry["rect"]
			var floor_at_strip := float(surface.call(rect.position.x + 1.0))
			var on_deck := floor_at_strip < layout.ground_y - NearForeground.DECK_RISE
			if entry["id"] in ["deck_beam", "curb_bollards"]:
				check(on_deck, "%s %s at x=%.0f is only used on an elevated walkway" % [level_data.id, entry["id"], rect.position.x])
			elif entry["id"] in ["railing", "planter_edge"]:
				check(not on_deck, "%s %s at x=%.0f is only used where there is ground below" % [level_data.id, entry["id"], rect.position.x])
		for entry in placements:
			var rect: Rect2 = entry["rect"]
			var floor_low := INF
			var probe := rect.position.x - NearForeground.MAX_DRIFT
			while probe <= rect.end.x + NearForeground.MAX_DRIFT:
				floor_low = minf(floor_low, float(surface.call(probe)))
				probe += layout.tile_size * 0.5
			var combat := false
			for x in enemy_x:
				combat = combat or (x > rect.position.x - NearForeground.COMBAT_REACH and x < rect.end.x + NearForeground.COMBAT_REACH)
			if entry["anchor"] == "bottom":
				var limit := NearForeground.COMBAT_RISE if combat else NearForeground.CALF_RISE
				check(rect.position.y >= floor_low - limit - 0.01, "%s %s at x=%.0f stays below calf height (top %.0f, floor %.0f, limit %.0f)" % [level_data.id, entry["id"], rect.position.x, rect.position.y, floor_low, limit])
			else:
				check(not combat and rect.end.y <= floor_low - NearForeground.head_room() + 0.01, "%s %s at x=%.0f hangs above head height outside combat (bottom %.0f, floor %.0f)" % [level_data.id, entry["id"], rect.position.x, rect.end.y, floor_low])
			# NE-462／NE-550：不只最上面那條走道——每一個站位（下層地面、橋面底下）的頭部高度都不能有近前景；
			# 底座自己站的那條走道可以露出小腿高。
			var own := float(surface.call(rect.position.x + 1.0)) if entry["anchor"] == "bottom" else INF
			var hit := ""
			var probe_x := rect.position.x
			while probe_x <= rect.end.x and hit.is_empty():
				for feet: float in layout.stand_heights(probe_x):
					if absf(feet - own) > NearForeground.FLAT_TOLERANCE and rect.position.y < feet and rect.end.y > feet - NearForeground.head_room():
						hit = "feet %.0f at x=%.0f" % [feet, probe_x]
				probe_x += layout.tile_size * 0.5
			check(hit.is_empty(), "%s %s (%s) stays out of every standing spot's head height (%s)" % [level_data.id, entry["id"], rect, hit])
			var covered := ""
			for item: Rect2 in items:
				if rect.intersects(item):
					covered = str(item)
			check(covered.is_empty(), "%s %s (%s) leaves pickups and interactables uncovered (%s)" % [level_data.id, entry["id"], rect, covered])
	check(checked >= 2, "at least two areas use the near foreground (%d)" % checked)
	var glass_layout := LevelBuilder.parse(load("res://data/levels/ch3_glass_edge.tres") as LevelData)
	var glass := NearForeground.plan((load("res://data/levels/ch3_glass_edge.tres") as LevelData).load_layout_value("near_foreground"),
			func(x: float) -> float: return glass_layout.surface_heights[clampi(int(x / glass_layout.tile_size), 0, glass_layout.surface_heights.size() - 1)],
			PackedFloat32Array(), float(glass_layout.tile_size), "ch3_glass_edge", glass_layout.ground_y)
	var planter_length := 0.0
	for entry in glass:
		if entry.get("id") == "planter_edge":
			planter_length += (entry["rect"] as Rect2).size.x
	var open_air: Array = AreaFilm.read(AreaFilm.DIR + "/ch3_glass_edge.json")["skywalk"]["span"]  # 步道底下是雲，沒有花台（NE-708）
	check(planter_length > (glass_layout.pixel_size().x - (float(open_air[1]) - float(open_air[0])) * glass_layout.tile_size) * 0.6, "the sunlit edge has one continuous planter edge tying its bushes together (%.0f px)" % planter_length)
	check(WorldLayers.NEAR_FOREGROUND > WorldLayers.CHARACTERS_TOP and WorldLayers.NEAR_FOREGROUND < WorldLayers.PROJECTILES and WorldLayers.NEAR_FOREGROUND < WorldLayers.WORLD_PROMPTS, "the near foreground is in front of characters but behind bullets and prompts")

	var previous_motion := Settings.get_reduce_ui_motion()
	var previous_quality := Settings.get_light_quality()
	Settings.set_reduce_ui_motion(false)
	Settings.set_light_quality(LightQuality.Tier.LOW)
	var level := await start_level(load("res://data/levels/ch3_glass_edge.tres") as LevelData)
	var near := level.find_child("NearForeground", true, false) as NearForeground
	check(near != null and near.visible and near.get_child_count() > 0, "the near foreground is drawn on low quality too")
	if near != null:
		check(near.z_index == WorldLayers.NEAR_FOREGROUND and not near.z_as_relative, "the near foreground uses its own layer")
		check(near.swaying_count() > 0, "hanging pieces sway with the wind and react to passing characters")
		var swaying := near._materials.filter(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter(&"hang") == true)
		check(not swaying.is_empty() and swaying.all(func(m: ShaderMaterial) -> bool: return is_zero_approx(float(m.get_shader_parameter(&"amplitude")))), "low quality keeps the hanging pieces still")
		Settings.set_light_quality(LightQuality.Tier.HIGH)
		check(swaying.any(func(m: ShaderMaterial) -> bool: return float(m.get_shader_parameter(&"amplitude")) > 0.0), "high quality lets the wind move the hanging pieces")
		Settings.set_reduce_ui_motion(true)
		check(swaying.all(func(m: ShaderMaterial) -> bool: return is_zero_approx(float(m.get_shader_parameter(&"amplitude")))), "reduced motion keeps the hanging pieces still")
		var before := (near.get_child(0) as Node2D).position.x
		near._last_camera_x = INF
		near._process(0.0)
		check(absf(NearForeground.drift_at(1000.0, 400.0)) <= NearForeground.MAX_DRIFT and NearForeground.drift_at(1000.0, 400.0) > 0.0, "the near foreground runs a little ahead of the walkway when the camera moves right")
		check(is_finite(before), "near-foreground pieces have a position")
	Settings.set_reduce_ui_motion(previous_motion)
	Settings.set_light_quality(previous_quality)
	await end_level(level)


## 色帶第 at 個頂點起的那一條直線（霧頂、平順後的地面、地面）在高度 y 有多濃。
func _fog_at(fog: FogLayer, at: int, y: float) -> float:
	if y <= fog._points[at].y:
		return 0.0
	return fog._colors[at + 1].a * clampf(inverse_lerp(fog._points[at].y, fog._points[at + 1].y, y), 0.0, 1.0)


## 中景與立面空氣感（BG-69）：中景依規則排、不重疊不擋實體、密度有上限且戰鬥範圍更少、站在地上；
## 立面霧只在室外、低畫質隱藏；有主光的區段窗光往主光色靠，沒有主光的區段不改。
func _test_midground_and_haze() -> void:
	# 地面霧只貼在有空間的地面上：鏡頭中央落在岩層裡時，不能在岩石中間畫一片霧（BG-114）。
	var mist := FogLayer.new()
	mist.layout = LevelBuilder.parse(load("res://data/levels/ch1_street.tres") as LevelData)
	var in_rock := 0
	for column in mist.layout.width:
		for row in range(1, mist.layout.height):
			var floor_y := mist._floor_at((column + 0.5) * mist.layout.tile_size, row * mist.layout.tile_size)
			if floor_y != INF and mist.layout.cell(column, int(floor_y / mist.layout.tile_size) - 1) == LevelBuilder.SOLID:
				in_rock += 1
	check(in_rock == 0, "ground mist never lies inside solid ground (%d spots)" % in_rock)
	# 屋頂邊緣的霧要淡出；矮台階與牆邊不用（BG-141）。
	var roof := FogLayer.new()
	roof.layout = LevelBuilder.parse(load("res://data/levels/ch1_rooftop.tres") as LevelData)
	var size := float(roof.layout.tile_size)
	var open_ends := 0
	var wrong := 0
	for column in range(1, roof.layout.width - 1):
		var here := roof._floor_at((column + 0.5) * size, 0.0)
		if here == INF:
			continue
		for side: int in [-1, 1]:
			var beside: float = (column + side + 0.5) * size
			var gap: bool = roof._floor_at(beside, 0.0) - here > FogLayer.LOW_STEP and roof.layout.cell(column + side, int(here / size) - 1) != LevelBuilder.SOLID
			open_ends += int(gap)
			wrong += int(roof._drops_off(beside, here, 0.0) != gap)
	check(open_ends > 0 and wrong == 0, "ground mist fades where the roof ends (%d ends, %d wrong)" % [open_ends, wrong])
	roof.free()
	# 台階上的霧接得起來：同一條格線的左右兩邊，同一個高度一樣濃（NE-559）。
	var stairs := FogLayer.new()
	stairs.layout = LevelBuilder.parse(load("res://data/levels/ch5_basement_stair.tres") as LevelData)
	var seams := 0
	var steps_met := 0
	for row: int in [18, 24]:
		stairs._build_band(58, 80, row * 16.0, 16.0, Color.WHITE)
		for i in range(3, stairs._points.size() - 3, 6):
			if not is_equal_approx(stairs._points[i].x, stairs._points[i + 3].x):
				continue
			var higher := minf(stairs._points[i + 2].y, stairs._points[i + 5].y)
			if absf(stairs._points[i + 2].y - stairs._points[i + 5].y) > FogLayer.LOW_STEP:
				continue
			steps_met += int(not is_equal_approx(stairs._points[i + 2].y, stairs._points[i + 5].y))
			for y in range(int(higher) - 70, int(higher), 7):
				seams += int(absf(_fog_at(stairs, i, y) - _fog_at(stairs, i + 3, y)) > 0.02)
	check(steps_met > 5 and seams == 0, "ground mist on stairs has no upright edges (%d steps, %d seams)" % [steps_met, seams])
	# 站在長斜坡中間：上坡那一端找不到地面，霧在那裡要淡到沒有，不是切成一條直邊。
	var hills := 0
	var cut := 0
	for slope in stairs.layout.slopes:
		if absf(slope.w - slope.y) < 128.0:
			continue
		var first := int(slope.x / 16.0) - 4
		stairs._build_band(first, int(slope.z / 16.0) + 4, (slope.y + slope.w) * 0.5, 16.0, Color.WHITE)
		if not stairs._points.is_empty() and stairs._points[0].x > first * 16.0:
			hills += 1
			cut += int(stairs._colors[1].a > 0.01)
	check(hills > 0 and cut == 0, "ground mist fades out up a long slope (%d slopes, %d cut off)" % [hills, cut])
	stairs.free()
	# 鏡頭左緣剛過格線、兩邊地面高度不同時，會剩下不到 0.1 像素寬的色帶，引擎切不出三角形。
	# 霧層要略過這一條；沒略過時輸出會多一行「Invalid polygon data」，測試腳本把它算成失敗。
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	runner.add_child(view)
	view.add_child(mist)
	var tile := float(mist.layout.tile_size)
	var sliver_found := false
	for row in range(2, mist.layout.height - 2):
		var from_y := row * tile
		for column in range(1, mist.layout.width):
			var floor_before := mist._floor_at((column - 0.5) * tile, from_y)
			if floor_before == INF or is_equal_approx(floor_before, mist._floor_at((column + 0.5) * tile, from_y)):
				continue
			view.canvas_transform = Transform2D(0.0, Vector2(-(column * tile - 0.001), -(from_y + FogLayer.FLOOR_SEARCH_ABOVE - view.size.y * 0.5)))
			var left := (view.canvas_transform.affine_inverse() * Vector2.ZERO).x
			sliver_found = Geometry2D.triangulate_polygon(PackedVector2Array([Vector2(left, floor_before - FogLayer.BAND_HEIGHT),
					Vector2(column * tile, floor_before - FogLayer.BAND_HEIGHT), Vector2(column * tile, floor_before), Vector2(left, floor_before)])).is_empty()
			if sliver_found:
				break
		if sliver_found:
			break
	check(sliver_found, "the test camera leaves a ground mist band too thin for the engine to triangulate")
	mist.queue_redraw()
	await frames(3)
	view.queue_free()
	var checked := 0
	for level_data: LevelData in ResourceCatalog.load_dir("res://data/levels", LevelData, "EnvironmentSuite"):
		var spec: Variant = level_data.load_layout_value("midground")
		if spec == null:
			continue
		checked += 1
		var layout := LevelBuilder.parse(level_data)
		var dirs := level_data.environment.prop_dirs() if level_data.environment != null else PackedStringArray([PropLibrary.DEFAULT_DIR])
		var entity_x := PackedFloat32Array()
		var enemy_x := PackedFloat32Array()
		for spawn in layout.spawns:
			entity_x.append((spawn["position"] as Vector2).x)
			if spawn["resource"] is EnemyData:
				enemy_x.append((spawn["position"] as Vector2).x)
		var taken: Array[Rect2] = []
		for entry in level_data.load_props():
			var prop := PropLibrary.find_in(StringName(str(entry["id"])), dirs)
			var placed := PropPlacement.resolve(entry, prop, layout) if prop != null else {}
			if not placed.is_empty():
				taken.append(placed["rect"])
		var walls := BackWallGeometry.new()
		walls.setup(layout, hash(level_data.id), level_data.environment)
		var planned := Midground.plan(spec, layout, dirs, taken, entity_x, enemy_x, level_data.id, walls)
		check(planned.size() >= 3, "%s places some mid-ground pieces (%d)" % [level_data.id, planned.size()])
		if (spec as Dictionary).has("at"):
			check(planned.size() == (spec["at"] as Array).size(), "%s places every mid-ground piece it names (%d of %d)" % [level_data.id, planned.size(), (spec["at"] as Array).size()])
		var rects: Array[Rect2] = []
		for entry in planned:
			var prop := PropLibrary.find_in(StringName(str(entry["id"])), dirs)
			var rect: Rect2 = PropPlacement.resolve(entry, prop, layout)["rect"]
			check(ScenerySupport.has_ground(layout, rect, prop.id), "%s mid-ground %s at column %d stands on the ground" % [level_data.id, entry["id"], entry["x"]])
			check(walls.covers(rect), "%s mid-ground %s at column %d stands against the facade" % [level_data.id, entry["id"], entry["x"]])
			for other in taken:
				check(not rect.intersects(other), "%s mid-ground %s at column %d does not overlap a placed prop" % [level_data.id, entry["id"], entry["x"]])
			for x in entity_x:
				check(x <= rect.position.x - Midground.ENTITY_CLEAR or x >= rect.end.x + Midground.ENTITY_CLEAR, "%s mid-ground %s at column %d keeps clear of the entity at x=%.0f" % [level_data.id, entry["id"], entry["x"], x])
			rects.append(rect)
		for rect in rects:
			var combat := false
			for x in enemy_x:
				combat = combat or (x > rect.position.x - Midground.COMBAT_REACH and x < rect.end.x + Midground.COMBAT_REACH)
			var nearby := 0
			for other in rects:
				nearby += 1 if absf(other.get_center().x - rect.get_center().x) < Midground.VIEW_WIDTH * 0.5 else 0
			check(nearby <= (Midground.MAX_PER_VIEW_COMBAT + 1 if combat else Midground.MAX_PER_VIEW + 1), "%s mid-ground density around x=%.0f stays under the cap (%d)" % [level_data.id, rect.position.x, nearby])
	check(checked >= 2, "at least two areas have a mid-ground (%d)" % checked)
	check(Midground.plan({"pieces": ["no_such_prop"]}, LevelBuilder.parse(load("res://data/levels/ch3_glass_edge.tres") as LevelData), PackedStringArray([PropLibrary.DEFAULT_DIR]), [] as Array[Rect2], PackedFloat32Array(), PackedFloat32Array(), "test_midground_bad").is_empty(), "a mid-ground made of unknown props places nothing")
	check(Midground.plan({"pieces": ["vending_machine"], "spacing": [200, 300], "at": [["trash_can", 4]]}, LevelBuilder.parse(load("res://data/levels/ch3_glass_edge.tres") as LevelData), PackedStringArray([PropLibrary.DEFAULT_DIR]), [] as Array[Rect2], PackedFloat32Array(), PackedFloat32Array(), "test_midground_bad").is_empty(), "a mid-ground that names a piece it does not list places nothing")

	var previous_quality := Settings.get_light_quality()
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	var level := await start_level(load("res://data/levels/ch3_glass_edge.tres") as LevelData)
	var haze := level.find_child("FacadeHaze", true, false) as FacadeHaze
	check(haze != null and haze.visible and haze.band_count() > 0, "the sunlit edge has facade haze on high quality")
	if haze != null:
		check(haze.z_index == WorldLayers.BACK_WALL and haze.get_index() == level.get_node("World").get_children().find(level._back_wall) + 1, "the facade haze lies right on the facade, under rails, signs and props")
		Settings.set_light_quality(LightQuality.Tier.LOW)
		check(not haze.visible, "low quality drops the facade haze")
		Settings.set_light_quality(LightQuality.Tier.HIGH)
	var windows := level._back_wall.window_material()
	# 玻璃邊的街是一棟一棟排好的（BG-154），窗光的顏色已經成組，主光不再改它（BG-114）。
	check(windows != null and windows != LightKit.window_life_material() and windows.get_shader_parameter(&"key_mix") == null, "windows on a fully arranged street keep the colours they were given, on their own material")
	check(is_zero_approx(float(LightKit.window_life_material().get_shader_parameter(&"key_mix") if LightKit.window_life_material().get_shader_parameter(&"key_mix") != null else 0.0)), "the shared window material elsewhere keeps its own colours")
	var tinted := 0
	for node in level.get_tree().get_nodes_in_group(PropNode.GROUP):
		if node.has_meta(Midground.META):
			tinted += 1
			var prop := (node as PropNode).data
			var shown := Midground.albedo_of(prop) * (node as CanvasItem).modulate.get_luminance()
			check(shown <= Midground.TARGET_ALBEDO + 0.01, "mid-ground %s is drawn darker than characters (albedo %.2f x tint %.2f)" % [prop.id, Midground.albedo_of(prop), (node as CanvasItem).modulate.get_luminance()])
	check(tinted >= 3, "mid-ground pieces are drawn a step darker (%d)" % tinted)
	await end_level(level)
	var yard := await start_level(load("res://data/levels/ch2_loading.tres") as LevelData)
	var yard_windows := yard._back_wall.window_material()
	var lean: Variant = yard_windows.get_shader_parameter(&"key_mix") if yard_windows != null else null
	check(lean != null and float(lean) > 0.5, "facade windows elsewhere lean toward the key light colour")
	await end_level(yard)
	var plain := await start_level(load("res://data/levels/level_01.tres") as LevelData)
	var plain_windows := plain._back_wall.window_material() if plain._back_wall != null else null
	check(plain_windows == null or is_zero_approx(float(plain_windows.get_shader_parameter(&"key_mix") if plain_windows.get_shader_parameter(&"key_mix") != null else 0.0)), "an area without a key light keeps its window colours")
	await end_level(plain)
	Settings.set_light_quality(previous_quality)


## 地面剖面（BG-72）：壞資料不畫並記錄；向陽區有剖面、蓋住大部分走道下方；畫在地形之後（同一層）、角色之下；靜止不重畫。
func _test_ground_section() -> void:
	var layout := LevelBuilder.parse(load("res://data/levels/ch3_glass_edge.tres") as LevelData)
	for bad: Variant in [[1, 2], {"fade": 3.0}, {"piles": [4, 2]}, {"pipes": "often"}]:
		var probe := GroundSection.new()
		check(not probe.setup(layout, bad, "test_ground_section_bad", Color.WHITE, Color.WHITE), "broken ground_section data draws nothing: %s" % [bad])
		probe.free()
	# 有自己材質的覆蓋區（倉庫地上的貨櫃）不畫剖面：剖面從貨櫃下面的地面才開始（NE-462）。
	var warehouse := LevelBuilder.parse(load("res://data/levels/ch1_warehouse.tres") as LevelData)
	var container := Rect2i(14, 46, 6, 3)
	var tile := float(warehouse.tile_size)
	for with_cover: bool in [false, true]:
		var probe := GroundSection.new()
		if with_cover:
			probe.covered = [container]
		probe.setup(warehouse, {"style": "interior", "start": 14}, "test_ground_section_cover", Color.WHITE, Color.WHITE)
		var over_container := false
		for run: Rect2 in probe._runs:
			if run.position.y < container.end.y * tile and run.end.x > container.position.x * tile and run.position.x < container.end.x * tile:
				over_container = true
		check(over_container != with_cover, "the ground section %s the warehouse container at x=14 when %s" % ["skips" if with_cover else "covers", "its region is passed" if with_cover else "no region is passed"])
		probe.free()
	# 街道往上走的兩面高牆與往下的兩面都貼擋土牆，不是一片死黑（BG-156）。
	var street := LevelBuilder.parse(load("res://data/levels/ch1_street.tres") as LevelData)
	var faces := {}
	for face in GroundSection.find_faces(street):
		faces[face["x"]] = face["right"]
	check(faces.get(64) == false and faces.get(120) == true and faces.get(152) == false and faces.get(183) == true, "the street's raised ground shows a wall on each side: %s" % [faces])
	# 每一種材質都畫得出來（BG-140）：名字寫錯會被退回，不會安靜地變成鋼構。
	for style: String in GroundSection.STYLES:
		var probe := GroundSection.new()
		check(probe.setup(layout, {"style": style}, "test_ground_section_style", Color.WHITE, Color.WHITE) and probe.run_count() > 0, "ground section style %s draws" % style)
		probe.free()
	# 同一條地面切成好幾塊來畫，每一塊的水管都要一樣粗、一樣高（BG-162）。
	var mains := GroundSection.new()
	mains.setup(warehouse, {"style": "mains", "start": 14, "fade_depth": 260}, "test_ground_section_mains", Color.WHITE, Color.WHITE)
	for run: Rect2 in mains._runs:
		var pipes := mains._main_pipes(Rect2(run.position, Vector2(GroundSection.CHUNK, run.size.y)))
		check(pipes.size() > 0 and pipes == mains._main_pipes(Rect2(run.position + Vector2(GroundSection.CHUNK, 0.0), Vector2(40.0, run.size.y))),
				"the mains under one ground join from piece to piece (%d pipes)" % pipes.size())
	mains.free()
	var level := await start_level(load("res://data/levels/ch3_glass_edge.tres") as LevelData)
	var section := level.find_child("GroundSection", true, false) as GroundSection
	check(section != null and section.run_count() > 0, "the sunlit edge has a ground section below its walkway")
	if section != null:
		var world := level.get_node("World")
		check(section.z_index == WorldLayers.TERRAIN and section.get_index() > world.get_node("Terrain").get_index(), "the ground section lies on the terrain, below props, characters and the near foreground")
		var covered := 0.0
		for run in section._runs:
			covered += run.size.x
			check(run.position.y >= level._layout.surface_heights[clampi(int(run.position.x / level._layout.tile_size), 0, level._layout.surface_heights.size() - 1)] + section.start - 0.01, "the section starts below the walkway edge, which stays as it was")
		var banks := 0.0  # 走道兩頭的樓；中間的橋墩是一件東西，有自己的圖
		for column in level._layout.width:
			if GroundSection._solid(level._layout, column, level._layout.height - 1):
				banks += level._layout.tile_size
		check(banks > 0.0 and covered >= banks * 0.9, "the section covers the ground at both ends of the walkway (%.0f of %.0f px)" % [covered, banks])
		check(not section.is_processing(), "the ground section is drawn once and never redrawn")
	await end_level(level)


## 地板的亮邊是材質的反光（BG-141）：每種材質都不亮到發光、不是鮮豔的介面色；明暗沿線固定變化，一個區塊只送一次。
func _test_floor_lips() -> void:
	for file in DirAccess.get_files_at("res://data/environment/materials"):
		if not file.ends_with(".tres"):
			continue
		var lip := (load("res://data/environment/materials/" + file) as TerrainMaterialData).edge_color
		check(maxf(lip.r, maxf(lip.g, lip.b)) <= 1.0, "%s: the floor lip does not glow" % file)
		check(not file.begins_with("facility") or lip.s < 0.4, "%s: the floor lip has the colour of steel, not of the interface" % file)
	var least := 1.0
	var most := 0.0
	for x in range(0, 900, 3):
		var wear := TerrainEdges.wear_at(x, 320.0)
		least = minf(least, wear)
		most = maxf(most, wear)
	check(least >= TerrainEdges.WEAR_LOW and most <= 1.0 and most - least > 0.3, "the lip is worn unevenly along the floor (%.2f to %.2f)" % [least, most])
	check(absf(TerrainEdges.wear_at(511.99, 320.0) - TerrainEdges.wear_at(512.01, 320.0)) < 0.01, "neighbouring chunks meet without a jump")


## 站得上去的東西照著燈亮（BG-166）：地面的邊自己亮；貨櫃與架子的邊、架子本體要有燈才亮；玻璃橋面自己亮。
func _test_standing_edges() -> void:
	for id: String in ["ch1_warehouse", "ch3_glass_edge"]:
		var data := load("res://data/levels/%s.tres" % id) as LevelData
		var layout := LevelBuilder.parse(data)
		var terrain := Terrain.new()
		terrain.build(layout, data.environment, data.load_regions(), StandLook.of_level(data, layout))
		var ground := terrain.get_node("Edges") as TerrainEdges
		var things := terrain.get_node("StandEdges") as TerrainEdges
		check(ground.emissive and not things.emissive, "%s: only the ground edge glows by itself" % id)
		for layer: String in ["StandEdges", "DeckSupports", "Decks"]:
			for chunk in terrain.get_node(layer).get_children():
				check((chunk as CanvasItem).material == terrain._lit_only, "%s: %s waits for a lamp" % [id, layer])
		var boxes: Array[Rect2] = []
		for region in data.load_regions():
			if str(region["material"]).begins_with("container"):
				boxes.append(layout.cells_to_pixels(Rect2i(int(region["x0"]), int(region["y0"]), int(region["x1"]) - int(region["x0"]) + 1, int(region["y1"]) - int(region["y0"]) + 1)))
		for box in boxes:
			check(not ground._solid_tops.any(func(rect: Rect2) -> bool: return rect.intersects(box)), "%s: the container at %s has no glowing edge" % [id, box.position])
		if id == "ch3_glass_edge":
			check(ground._platform_tops.is_empty() and things._platform_tops.is_empty() and not layout.platform_rects.is_empty(), "the hanging decks and piers have their bright edge in the picture, no line is drawn over it")
		else:
			check(ground._platform_tops.is_empty() and not boxes.is_empty(), "every rack in %s waits for a lamp" % id)
		terrain.free()


## 色彩腳本（BG-74）：每個寫到的區域都存在；套用後環境光與暗部色的亮度不變、邊緣光是主光色；向陽區樣板不變；
## 第一到第四章有光影的區域都有腳本；沒有腳本的區域原樣回傳。
func _test_color_script() -> void:
	ColorScript.reload()
	var ids := ColorScript.area_ids()
	check(ids.size() >= 30, "the colour script covers the chapter areas (%d)" % ids.size())
	var worst := 0.0
	for id in ids:
		var path := "res://data/levels/%s.tres" % id
		if not ResourceLoader.exists(path):
			check(false, "colour script area %s is a real level" % id)
			continue
		var level_data := load(path) as LevelData
		check(String(level_data.id) == id, "colour script key %s matches the level id" % id)
		var entry := ColorScript.entry_for(StringName(id))
		var scripted := ColorScript.apply_zones(StringName(id), level_data.lighting_zones)
		for i in scripted.size():
			var before := level_data.lighting_zones[i].profile
			check(scripted[i].profile != before, "%s zone %d is scripted on a copy, the shared profile is untouched" % [id, i])
			# 色彩部分（不含時段）只換色相、不改亮度；時段的明暗由 _test_story_times 檢查（BG-79）。
			var after := before.duplicate() as LightingProfile
			ColorScript.apply(after, entry)
			worst = maxf(worst, absf(after.ambient_color.get_luminance() - before.ambient_color.get_luminance()))
			worst = maxf(worst, absf(after.shadow_tint.get_luminance() - before.shadow_tint.get_luminance()))
			worst = maxf(worst, absf(after.background_tint.get_luminance() - before.background_tint.get_luminance()))
			worst = maxf(worst, absf(after.fog_color.get_luminance() - before.fog_color.get_luminance()))
			check(after.rim_color.is_equal_approx(Color(entry["key"], before.rim_color.a)), "%s zone %d uses the scripted key colour for the rim" % [id, i])
	check(worst < 0.002, "the colour script keeps ambient, shadow, background and fog brightness (worst change %.4f)" % worst)
	# 向陽區樣板：腳本就是它原本的顏色，套上去外觀不變。
	var glass := load("res://data/levels/ch3_glass_edge.tres") as LevelData
	var template := ColorScript.apply_zones(&"ch3_glass_edge", glass.lighting_zones)[0].profile
	var original := glass.lighting_zones[0].profile
	var drift := 0.0
	for pair: Array in [[template.ambient_color, original.ambient_color], [template.shadow_tint, original.shadow_tint], [template.rim_color, original.rim_color], [template.background_tint, original.background_tint], [template.fog_color, original.fog_color]]:
		var a: Color = pair[0]
		var b: Color = pair[1]
		drift = maxf(drift, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
	check(drift < 0.03, "the sunlit template looks the same with its colour script (max channel change %.3f)" % drift)
	# 第一到第四章有光影的區域都要有腳本。
	var missing := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/levels"):
		if not file.ends_with(".tres") or not (file.begins_with("ch1_") or file.begins_with("ch2_") or file.begins_with("ch3_") or file.begins_with("ch4_")):
			continue
		var data := load("res://data/levels/" + file) as LevelData
		if data != null and not data.lighting_zones.is_empty() and not ids.has(file.get_basename()):
			missing.append(file.get_basename())
	check(missing.is_empty(), "every chapter 1-4 area with lighting has a colour script (missing: %s)" % ", ".join(missing))
	# 沒有腳本的區域原樣回傳。
	var zones: Array[LightingZone] = glass.lighting_zones
	check(ColorScript.apply_zones(&"no_such_area", zones) == zones, "an area without a script keeps its lighting as is")


## 光影符合劇情時段（BG-79）：色彩腳本每區的時段和故事線的時段表一致（表改了這裡會提醒）；
## 白天室外的天空比夜晚室外亮、白天室外的場景燈很弱；夜景的主光一定是燈或月光，燈的主光附近一定有燈，光暈與光柱在上限內。
## BG-80：共用小物件包每一區都找得到（主題不用列它），包裡的擺設都有圖與法線。
func _test_common_props() -> void:
	var common := PropLibrary.all(EnvironmentTheme.COMMON_PROP_DIR)
	check(common.size() >= 6, "the shared small-props pack has the story props (%d)" % common.size())
	for prop in common:
		check(str(prop.id).begins_with("common__"), "%s in the shared pack uses the common__ prefix" % prop.id)
		check(ResourceLoader.exists(prop.texture) and ResourceLoader.exists(prop.texture.trim_suffix(".png") + "_n.png"), "%s has its picture and normal map" % prop.id)
	var theme := load("res://data/environment/themes/ch4_pawnshop.tres") as EnvironmentTheme
	check(not theme.extra_prop_dirs.has(EnvironmentTheme.COMMON_PROP_DIR), "ch4_pawnshop does not list the shared pack itself")
	check(PropLibrary.find_in(&"common__register_note", theme.prop_dirs()) != null, "an area finds a shared-pack prop without listing the pack")
	# BG-81：presence 反應（識別證問過護理員才出現、撿起就不見，NE-455）；白天的招牌與會發光的擺設降到一半以下，夜裡不變。
	var asked := &"sq9_badge_asked"
	var found := &"sq9_badge_found"
	var had_asked := GameState.has_flag(asked)
	var had_found := GameState.has_flag(found)
	GameState.set_flag(asked, false, false)
	GameState.set_flag(found, false, false)
	var badge := Node2D.new()
	runner.add_child(badge)
	check(PropReaction.attach(badge, "staff_badge_found", Vector2(3.4, 8.1)) != null, "the dropped badge has a presence reaction")
	check(not badge.visible, "the badge stays hidden until the nurse has asked for it")
	GameState.set_flag(asked, true, false)
	check(badge.visible, "the dropped badge shows once asked, before it is picked up")
	GameState.set_flag(found, true, false)
	check(not badge.visible, "the badge disappears once it is picked up")
	GameState.set_flag(asked, had_asked, false)
	GameState.set_flag(found, had_found, false)
	badge.queue_free()
	var day := LightingProfile.new()
	ColorScript.apply_time(day, ColorScript.time_preset("day"))
	check(day.emissive_scale <= 0.5 and day.neon_energy <= 0.5, "daytime neon signs and glowing props are at half strength or less (%.2f, %.2f)" % [day.emissive_scale, day.neon_energy])
	var night := LightingProfile.new()
	ColorScript.apply_time(night, ColorScript.time_preset("night"))
	check(is_equal_approx(night.emissive_scale, 1.0), "night keeps glowing props at full strength")


func _test_story_times() -> void:
	ColorScript.reload()
	var table := _story_time_table()
	check(table.size() >= 40, "the story time table lists the areas (%d)" % table.size())
	for id in ColorScript.area_ids():
		if not table.has(id):
			check(false, "colour script area %s is in the story time table" % id)
			continue
		var expected: PackedStringArray = table[id]
		var actual := ColorScript.times_of(StringName(id))
		check(actual == expected, "%s follows the story time table (table %s, colour script %s)" % [id, expected, actual])
	var day_sky := INF
	var night_sky := 0.0
	for id in ColorScript.area_ids():
		var data := load("res://data/levels/%s.tres" % id) as LevelData
		var time := ColorScript.entry_for(StringName(id)).get("time", "undecided") as String
		var zones := ColorScript.apply_zones(StringName(id), data.lighting_zones)
		for zone in zones:
			if not ColorScript.is_outdoor(StringName(id), zone.profile.id):
				continue
			var sky := zone.profile.background_tint.get_luminance()
			if time == "day":
				day_sky = minf(day_sky, sky)
				check(zone.profile.lamp_power <= 0.3, "%s: outdoor lamps are mostly off in the day (lamp power %.2f)" % [id, zone.profile.lamp_power])
			elif time == "night":
				night_sky = maxf(night_sky, sky)
				check(zone.profile.lamp_power >= 0.99, "%s: outdoor lamps are on at night" % id)
		var raw: Variant = data.load_layout_value("key_light")
		if raw != null and time == "night":
			var key := KeyLightData.parse(raw, id)
			check(key != null and key.source in ["lamp", "moon"], "%s: a night key light comes from a lamp or the moon" % id)
			if key != null and key.source == "lamp":
				var layout := LevelBuilder.parse(data)
				var near := false
				for lamp in layout.lamps:
					near = near or lamp.distance_to(key.tile * float(layout.tile_size)) <= KeyLightData.LAMP_REACH * layout.tile_size
				check(near, "%s: the lamp key light has a lamp on screen to come from" % id)
		if raw != null and time == "day" and ColorScript.entry_for(StringName(id)).get("outdoor_zones", []) is String:
			check(false, "%s: an outdoor day area uses skylight, not a key light" % id)
	check(day_sky > night_sky, "outdoor day skies are brighter than outdoor night skies (darkest day %.2f, brightest night %.2f)" % [day_sky, night_sky])
	# 燈的主光：光暈太大、光柱斜而長都不收。
	var oversize := KeyLightData.parse({"source": "lamp", "x": 1, "y": 1, "halo_radius": 300, "shafts": {"count": 5, "angle": 30, "length": 400}}, "test_key_light_bad_lamp")
	check(oversize == null, "a lamp key light with a sky-sized halo and long slanted shafts is refused")


## 故事線的時段表（STORY_CONSTRAINTS.md「每區的時間與天氣」）：區域 id → 依序的時段（括號裡的補充不算）。
static func _story_time_table() -> Dictionary:
	var result := {}
	var text := FileAccess.get_file_as_string("res://design/22-living-scenes/STORY_CONSTRAINTS.md")
	var in_section := false
	var words := [["清晨", "dawn"], ["凌晨", "dawn"], ["天亮", "dawn"], ["早上", "day"], ["白天", "day"], ["傍晚", "dusk"], ["黃昏", "dusk"], ["夜", "night"]]
	var paren := RegEx.create_from_string("（[^）]*）")
	for line in text.split("
"):
		if line.begins_with("## 每區的時間與天氣"):
			in_section = true
			continue
		if in_section and line.begins_with("## "):
			break
		if not in_section or not line.begins_with("| ch"):
			continue
		var cells := line.strip_edges().trim_prefix("|").split("|")
		var when := paren.sub(cells[1].strip_edges(), "", true)
		var found: Array = []
		for pair: Array in words:
			var at := when.find(pair[0])
			while at >= 0:
				found.append([at, pair[1]])
				at = when.find(pair[0], at + 1)
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var times := PackedStringArray()
		for item: Array in found:
			if not times.has(item[1]):
				times.append(item[1])
		if times.is_empty():
			times.append("undecided")
		var ident := cells[0].strip_edges().split(" ")[0]
		for part in ident.split("／"):
			result[part if part.begins_with("ch") else "ch4_factory_" + part] = times
	return result
