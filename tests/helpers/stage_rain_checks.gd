extends RefCounted
## BG-107：過場舞台的雨用和關卡同一套（StageRain）。舊的舞台資料照舊讀並換算；遠、中層在演員後面；
## 過場時遊戲樹是暫停的，雨照常下；插畫裡的傘與舞台上的 RainShelter 下面不落雨、傘緣滴水；壞資料記錄並略過。
## 壞資料的內容含 test_staged_bad，執行器會忽略它的錯誤輸出。

const FRAME := 1.0 / 60.0


static func run(suite: TestSuite) -> void:
	# 舊欄位換算：140 滴＝中雨；opacity、wind 照舊。
	var legacy := StageLayers.create({"kind": "rain", "count": 70, "opacity": 0.3, "wind": 0.2}, "BG-107 legacy fields") as StageRain
	suite.check(legacy != null and is_equal_approx(legacy.amount, RainLayer.REFERENCE_RAIN * 0.5) and is_equal_approx(legacy.opacity, 0.3) and is_equal_approx(legacy.wind, 0.2),
			"old stage rain fields still work: count becomes rain strength, opacity and wind carry over")
	legacy.free()
	var flow := StageLayers.create({"kind": "rain", "area": [10, 20, 0.6, 5], "count": 4, "wind": 0}, "BG-107 local flow")
	suite.check(flow is StageLayers._Rain, "a local water flow (tap, leak) keeps its own small effect")
	flow.free()
	# 每一個有雨的舞台都換成同一套。
	var rainy := 0
	for id in StageLibrary.ids():
		for layer: Variant in StageLibrary.definition(id).get("layers", []):
			if layer is Dictionary and (layer as Dictionary).get("kind") == "rain" and not (layer as Dictionary).has("area"):
				rainy += 1
	suite.check(rainy >= 7, "the rainy stages are found (%d)" % rainy)
	var stage := StageLibrary.build(&"ch2_rooftop_tea")
	suite.runner.add_child(stage)
	var rain: StageRain = null
	for node in stage.front.get_children():
		if node is StageRain:
			rain = node
	suite.check(rain != null and rain.get_meta(&"kind", "") == "rain", "the rooftop tea stage draws the shared rain and the rain switch still finds it")
	if rain == null:
		stage.queue_free()
		return
	suite.check(rain.layer_node(0).z_index < 0 and rain.layer_node(1).z_index < 0 and rain.layer_node(2).z_index == 0,
			"far and mid rain drop behind the actors, near rain stays in front")
	suite.check(rain.layer_node(0).multimesh.instance_count > 0 and rain.get_child_count() == RainLayer.LAYERS.size() + 1, "each rain layer is one fixed set of drops plus one droplet pool (no node per drop)")
	# 過場時遊戲樹暫停：舞台照常處理，雨照常下。
	var clock := rain.clock()
	suite.runner.get_tree().paused = true
	await suite.frames(4)
	var moving := rain.clock() > clock
	suite.runner.get_tree().paused = false
	suite.check(moving, "stage rain keeps falling while a cutscene pauses the game")
	# 插畫裡的傘：傘下不落雨、傘緣滴水。
	suite.check(rain.painted_shelters.size() == 1, "the painted umbrella over the tea table is a shelter")
	rain._update(FRAME)
	suite.check(rain._stop_count == 1 and is_equal_approx(rain._stops[0].z, 112.0), "the shader gets the umbrella, so no streak falls below it")
	var drips := int(rain._droplets.spawned[&"drip"])
	for i in 180:
		rain._update(FRAME)
	suite.check(int(rain._droplets.spawned[&"drip"]) - drips >= 6, "water runs off the umbrella's rim")
	# 演員手上的傘（RainShelter 掛在舞台裡的任何東西上）也擋雨。
	var held := RainShelter.new()
	held.width = 30.0
	held.drip_mode = RainShelter.DripMode.RIM
	stage.actors.add_child(held)
	held.position = Vector2(500, 150)
	rain._update(FRAME)
	var found := false
	for i in rain._stop_count:
		found = found or (rain._stops[i].x < 500.0 and rain._stops[i].y > 500.0)
	suite.check(rain._stop_count == 2 and found, "an umbrella held on stage shelters the rain too")
	held.free()
	# 撐開的傘的圖（prop_handling.json 的 rain_shelter）：舞台上用到就自動掛擋雨面。
	var umbrella := StageLayers.create({"kind": "sprite", "path": "res://art/environment/scene_props/suo_boat/suo_boat__boat_umbrella.png", "pos": [400, 100], "source_width": 324, "scale": 0.2}, "BG-107 umbrella")
	stage.front.add_child(umbrella)
	rain._update(FRAME)
	var covered := false
	for i in rain._stop_count:
		covered = covered or (absf(rain._stops[i].x - 400.8) < 0.5 and absf(rain._stops[i].y - 464.0) < 0.5 and absf(rain._stops[i].z - 109.0) < 0.5)
	suite.check(umbrella.find_children("*", "RainShelter", false, false).size() == 1 and covered, "an open umbrella picture on stage shelters the rain under its canopy")
	umbrella.free()
	PropHandling.rules()["test_staged_bad_umbrella.png"] = {"rain_shelter": [{"x": [9, 1], "top": 3}, {"x": [1, 9], "top": 2}]}
	var spans := PropHandling.rain_shelters({"path": "res://test_staged_bad_umbrella.png"})
	PropHandling.rules().erase("test_staged_bad_umbrella.png")
	suite.check(spans.size() == 1 and is_equal_approx(spans[0]["x0"], 1.0), "a broken umbrella shelter span is logged and skipped, the good one kept")
	# 演員的臉：近層雨絲在臉上淡掉（雨不從臉上劃過）；遠、中層在演員後面，不用。
	var before := rain.faces().size()
	var actor := CutsceneActor.new()
	stage.actors.add_child(actor)
	actor.setup(&"rain_face", "rin", "", 3.9, "")
	actor.position = Vector2(300, 300)
	for i in 3:
		actor._process(FRAME)
	rain._update(FRAME)
	var faces := rain.faces()
	var head := rain.to_local(actor.rig.bone(&"head").global_position) if actor.rig != null else Vector2.INF
	var face := faces[faces.size() - 1] if faces.size() > before else Vector4(INF, INF, 0.0, 0.0)
	suite.check(faces.size() == before + 1 and face.z > 3.0 and Vector2(face.x, face.y).distance_to(head) < face.z and face.y < head.y,
			"each actor's face is a clear circle around the head for the near rain (%s, head %s)" % [face, head])
	suite.check(int(rain._materials[2].get_shader_parameter(&"face_count")) == faces.size() and rain._materials[0].get_shader_parameter(&"face_count") == null,
			"only the near layers in front of the actors keep off faces")
	actor.visible = false
	rain._update(FRAME)
	suite.check(rain.faces().size() == before, "a hidden actor has no face circle")
	stage.queue_free()
	# 減少動態：沒有最近的長雨絲、數量少一些。
	var reduce := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var calm := StageRain.new({"rain": 0.55})
	suite.runner.add_child(calm)
	suite.check(calm.shown_drops(3) == 0 and calm.shown_drops(2) < calm.layer_node(2).multimesh.instance_count, "reduced motion: no long near-camera streaks and fewer drops")
	calm.free()
	Settings.set_reduce_ui_motion(reduce)
	# 壞資料：記錄並略過那一把傘，雨照常下。
	var bad := StageRain.parse_shelters([{"x": [9, 1], "top": 5, "note": "test_staged_bad"}, {"x": [1, 9], "top": 5, "drip": "rim"}])
	suite.check(bad.size() == 1 and is_equal_approx(bad[0].x, 1.0), "a broken shelter entry is logged and skipped, the good one kept")
	suite.check(StageRain.parse_shelters("test_staged_bad").is_empty(), "a broken shelter list leaves the stage without shelters instead of failing")
	await suite.frames(1)
