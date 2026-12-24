extends RefCounted
## BG-113：場景部件的小動態與反應——熱氣、局部擺動、被擦過會晃、貓抬頭與縮起來、濕地上的腳步水花；
## 資料寫錯退回靜止；立面的霧只蓋在建築的輪廓裡。測試用的壞資料 id 都是 test_missing_prop 開頭（執行器會忽略它的錯誤輸出）。

const STALL := "res://data/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__%s.tres"


static func run(suite: TestSuite) -> void:
	_check_data(suite)
	_check_broken_data(suite)
	await _check_nudge(suite)
	await _check_cat(suite)
	await _check_stall(suite)
	_check_haze(suite)
	_check_stage(suite)


static func _prop(id: String) -> PropData:
	return load(STALL % id) as PropData


static func _check_data(suite: TestSuite) -> void:
	for id in ["ali_noodle_cart", "noodle_bowls_table", "cat_box_bed", "stool_stack", "shop_shutter_dawn", "hanging_lantern", "dawn_string_lights"]:
		suite.check(_prop(id).validate().is_empty(), "%s has valid motion data (%s)" % [id, ", ".join(_prop(id).validate())])
	var pot := _prop("ali_noodle_cart")
	var bowls := _prop("noodle_bowls_table")
	suite.check(pot.steam_wisps.size() * pot.steam_wisp_strength * pot.steam_wisp_size.x > 1.5 * bowls.steam_wisp_strength * bowls.steam_wisp_size.x * 2.0,
			"the boiling pot gives off clearly more steam than the bowls")


static func _check_broken_data(suite: TestSuite) -> void:
	var broken := _prop("ali_noodle_cart").duplicate() as PropData
	broken.id = &"test_missing_prop_parts"
	var bad: Array[Rect2] = [Rect2(0.8, 0.1, 0.5, 0.2)]
	broken.sway_parts = bad
	suite.check(not broken.validate().is_empty() and PropNode.part_sway_material(broken) == null, "a sway part outside the picture is reported and the prop stays still")
	var cat := _prop("cat_box_bed").duplicate() as PropData
	cat.id = &"test_missing_prop_cat"
	cat.texture = _prop("stool_stack").texture
	var node := PropNode.new()
	node.setup(cat, Vector2.ZERO)
	suite.runner.add_child(node)
	suite.check(not cat.validate().is_empty() and node.find_child("Critter", false, false) == null and node.get_child_count() > 0, "an animal with missing pictures is reported and stays asleep")
	node.free()


## 椅子被擦過會晃、會停；沒有風的時候完全不動。
static func _check_nudge(suite: TestSuite) -> void:
	var node := PropNode.new()
	node.setup(_prop("stool_stack"), Vector2.ZERO)
	suite.runner.add_child(node)
	var kick := node.find_child("SwayKick", false, false) as SwayKick
	var sprite := node.get_child(0) as Sprite2D
	suite.check(kick != null and is_zero_approx(float((sprite.material as ShaderMaterial).get_shader_parameter(&"amplitude"))), "the stacked chairs have no wind of their own but can be brushed")
	if kick != null:
		kick.push(0.4)
		var peak := 0.0
		for i in 240:
			kick._process(1.0 / 60.0)
			peak = maxf(peak, absf(kick.offset()))
		suite.check(peak > 1.5 and kick.is_resting(), "brushing the chairs rocks them visibly and they settle (%.1f px)" % peak)
	node.free()
	await suite.frames(1)


static func _check_cat(suite: TestSuite) -> void:
	var node := PropNode.new()
	node.setup(_prop("cat_box_bed"), Vector2.ZERO)
	suite.runner.add_child(node)
	var cat := node.find_child("Critter", false, false) as PropCritter
	suite.check(cat != null, "the cat in the box reacts")
	if cat != null:
		var sprite := node.get_child(0) as Sprite2D
		var asleep := sprite.texture
		suite.check(cat.mood == PropCritter.Mood.SLEEP and not cat.is_processing(), "the cat sleeps and costs nothing while nobody is near")
		cat._on_body_entered(null)
		suite.check(cat.mood == PropCritter.Mood.ALERT and sprite.texture != asleep and not cat.is_processing(), "the cat lifts its head when the player comes near")
		EventBus.world_noise.emit(cat.global_position + Vector2(PropCritter.NOISE_RADIUS + 10.0, 0.0), 1.0)
		suite.check(cat.mood == PropCritter.Mood.ALERT, "a shot far away does not scare the cat")
		EventBus.world_noise.emit(cat.global_position + Vector2(40.0, 0.0), 1.0)
		suite.check(cat.mood == PropCritter.Mood.HIDE, "a shot nearby makes the cat hide in the box")
		cat._on_body_exited(null)
		cat._process(PropCritter.HIDE_SECONDS + 0.1)
		suite.check(cat.mood == PropCritter.Mood.ALERT, "the cat looks out again when it is quiet")
		cat._process(PropCritter.LOOK_SECONDS + 0.1)
		suite.check(cat.mood == PropCritter.Mood.SLEEP and sprite.texture == asleep and not cat.is_processing(), "then it goes back to sleep")
	node.free()
	await suite.frames(1)


## 麵攤：濕地上的一步濺起水花，雨棚下的乾地不會；減少動態時呼吸與局部擺動停住、水花不加。
static func _check_stall(suite: TestSuite) -> void:
	var level := await suite.start_level(load("res://data/levels/ch1_stall.tres") as LevelData)
	var wet := level._wet_ground
	var drops := level._rain.droplets()
	var before := int(drops.spawned[&"splash"])
	var wet_x := 12.5 * 16.0
	EventBus.footfall.emit(Vector2(wet_x, wet.wet_line_at(wet_x)), 1.0)
	suite.check(int(drops.spawned[&"splash"]) == before + 1, "a step on the wet ground splashes")
	EventBus.footfall.emit(Vector2(wet_x, wet.wet_line_at(wet_x) - 40.0), 1.0)
	suite.check(int(drops.spawned[&"splash"]) == before + 1, "a step that is not on the wet line does not")
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	EventBus.footfall.emit(Vector2(wet_x, wet.wet_line_at(wet_x)), 1.0)
	var parts := PropNode.part_sway_material(_prop("ali_noodle_cart"))
	suite.check(int(drops.spawned[&"splash"]) == before + 1 and is_zero_approx(float(parts.get_shader_parameter(&"motion"))), "reduced motion stops the cloth and the extra splashes")
	Settings.set_reduce_ui_motion(reduce)
	suite.check(is_equal_approx(float(parts.get_shader_parameter(&"motion")), 0.0 if reduce else 1.0), "turning reduced motion off starts them again")
	await suite.end_level(level)


## 霧照立面貼圖的透明度畫：有立面貼圖的欄，每一塊霧都對到一張貼圖，不會有整欄的實心長方形。
static func _check_haze(suite: TestSuite) -> void:
	var data := load("res://data/levels/ch1_rooftop.tres") as LevelData
	var layout := LevelBuilder.parse(data)
	var walls := BackWall.new()
	walls.setup(layout, 1, data.environment)
	var haze := FacadeHaze.new()
	haze.setup(walls, float(layout.tile_size * BackWall.PANEL_TILES), FacadeHaze.DEFAULT_STRENGTH)
	var solid := 0
	for piece in haze._pieces:
		solid += 1 if str(piece["path"]).is_empty() else 0
	suite.check(haze.band_count() > 0 and solid == 0, "rooftop haze follows the buildings' silhouettes (%d pieces, %d plain boxes)" % [haze.band_count(), solid])
	haze.free()
	walls.free()
	# 港區街道：遠處的店屋照樣罩霧，近處那棟樓只留一點（BG-144；市集整條改成近處的樓，BG-154）。
	data = load("res://data/levels/ch2_harbor_street.tres") as LevelData
	layout = LevelBuilder.parse(data)
	walls = BackWall.new()
	walls.setup(layout, 1, data.environment)
	haze = FacadeHaze.new()
	haze.setup(walls, float(layout.tile_size * BackWall.PANEL_TILES), FacadeHaze.DEFAULT_STRENGTH)
	var near := 0
	var wrong := 0
	for piece in haze._pieces:
		var is_near := walls.geometry.is_near((piece["rect"] as Rect2).get_center().x)
		near += 1 if is_near else 0
		wrong += 1 if is_equal_approx(float(piece["share"]), 1.0) == is_near else 0
	suite.check(near > 0 and near < haze.band_count() and wrong == 0, "near harbour buildings stand in front of the haze over the far shop houses (%d near of %d, %d wrong)" % [near, haze.band_count(), wrong])
	# 高低差大的那一側要補側牆，側牆落在比較矮的隔壁那一欄（BG-154）。
	var hanging := 0
	for side: Dictionary in walls.geometry.bare_sides:
		var centre := (side["rect"] as Rect2).get_center().x
		var beside := walls.geometry.visible_roof[int(centre / float(layout.tile_size * BackWall.PANEL_TILES))]
		hanging += 1 if side["roof"] < INF and beside <= side["roof"] else 0
	suite.check(not walls.geometry.bare_sides.is_empty() and hanging == 0, "tall buildings beside lower ones show a side wall (%d pieces, %d on the wrong side)" % [walls.geometry.bare_sides.size(), hanging])
	haze.free()
	walls.free()


## 過場舞台：同一張圖自動有同樣的動態，不用改舞台資料；資料寫錯的圖維持靜止。
static func _check_stage(suite: TestSuite) -> void:
	var market := "res://art/environment/scenes/neon_market.webp"
	suite.check(not ArtMotion.for_image(market).is_empty() and ResourceLoader.exists(market), "%s says which part of the picture moves" % market.get_file())
	var layer := StageLayers.create({"kind": "sprite", "path": market, "pos": [0, 0], "scale": 0.5, "source_width": 1536}, "living props") as Sprite2D
	var material := layer.material as ShaderMaterial
	suite.check(material != null and int(material.get_shader_parameter(&"part_count")) >= 10 and int(material.get_shader_parameter(&"flicker_count")) >= 4, "the painted lanterns sway and the painted neon flickers on every stage that uses the picture")
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	suite.check(is_zero_approx(float(material.get_shader_parameter(&"motion"))), "reduced motion holds the lanterns and the neon still")
	Settings.set_reduce_ui_motion(reduce)
	layer.free()
	var table := StageLayers.create({"kind": "sprite", "path": "res://art/environment/props/shop_table.png", "pos": [0, 0], "source_width": 275}, "living props") as Sprite2D
	suite.check(table.find_children("SteamWisp*", "", false, false).size() == 2, "the teapot and the cup on the shared tea table steam on stage")
	table.free()
	var tea := "res://art/environment/scene_props/rooftop/rooftop__torn_umbrella_tea.png"
	var cup := StageLayers.create({"kind": "sprite", "path": tea, "source_width": 364, "region": [123, 203, 35, 47], "pos": [0, 0], "scale": 0.49}, "living props") as Sprite2D
	var umbrella := StageLayers.create({"kind": "sprite", "path": tea, "source_width": 364, "region": [0, 0, 364, 203], "pos": [0, 0], "scale": 0.49}, "living props") as Sprite2D
	var wisps := cup.find_children("SteamWisp*", "", false, false)
	suite.check(wisps.size() == 1 and umbrella.find_children("SteamWisp*", "", false, false).is_empty() and Rect2(Vector2.ZERO, cup.region_rect.size).has_point((wisps[0] as Node2D).position - cup.offset),
			"a picture cut into pieces gives its steam only to the piece that holds the cup, so it moves with the cup")
	cup.free()
	umbrella.free()
	var kettle := StageLayers.create({"kind": "steam", "id": "kettle_steam", "pos": [252, 150], "size": [14, 30], "visible": false}, "living props")
	suite.check(kettle is SteamWisp and not kettle.visible and str(kettle.get_meta(&"prop_id")) == "kettle_steam" and kettle.position == Vector2(252, 150), "a stage can place steam of its own and switch it with the story")
	kettle.free()
	suite.check(not StageLayers.prop_state_problem({"kind": "steam", "pos": [0, 0], "size": [14, 900]}).is_empty(), "stage steam with an impossible size is refused")
	ArtMotion.use_table({"res://a.webp": {"size": [100, 100], "sway": [[90, 0, 20, 10]], "sway_px": 2.0}, "res://b.webp": {"size": [100, 100], "flicker": [[0, 0, 10, 10]]}}, "test_missing_prop_art_motion")
	suite.check(ArtMotion.for_image("res://a.webp").is_empty() and not ArtMotion.for_image("res://b.webp").is_empty(), "a picture whose motion data is wrong is reported and stays still, the others still move")
	ArtMotion.reload()
