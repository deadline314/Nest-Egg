extends RefCounted
## 標題畫面的雨夜當舖（NE-674）：每一層的圖都在、兩個人不同時動、推近不拍到圖外、櫥窗照存檔擺東西、減少動態時不動。


static func run(suite: TestSuite) -> void:
	var motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var data := TitleScene._read()
	var item: Dictionary = data["window_items"][0]
	var bare := await _open(suite, {})
	var full := await _open(suite, {item["flag"]: true})
	suite.check(full._art.get_child_count() == bare._art.get_child_count() + 1 and bare._art.get_child_count() == (data["layers"] as Array).size() - 1,
			"every layer is drawn, and what was pawned is in the window only once the save says so")
	bare.queue_free()

	var seen: Dictionary[StringName, bool] = {}
	var alone := true
	var steady := true
	for i in 3000:
		full._process(0.1)
		seen[full._act] = true
		var busy := TitleScene.ACTS.keys().filter(func(id: StringName) -> bool: return full.act_amount(id) > 0.0)
		alone = alone and busy.size() <= 1
		for lamp in (data["lamps"] as Array).size():
			steady = steady and full.lamp_level(lamp) >= 0.8 and full.lamp_level(lamp) <= 1.0
	suite.check(alone and seen.size() == TitleScene.ACTS.size() + 1, "she looks up, he nods and moves his hand, never two at once, with pauses between")
	suite.check(steady, "the lamps only dip a little")

	var corner := full._art.position
	var far := corner + TitleScene._point(data["canvas"], Vector2.ZERO) * full._art.scale
	var inside := true
	for i in 21:
		full.push(i / 20.0)
		var half := TitleScene.VIEW * 0.5 / full.camera.zoom.x
		var from := full.camera.position - half
		var to := full.camera.position + half
		inside = inside and from.x >= corner.x - 0.01 and from.y >= corner.y - 0.01 and to.x <= far.x + 0.01 and to.y <= far.y + 0.01
	suite.check(inside and full.camera.zoom.x > 1.2, "the push towards the window never shows past the edge of the picture")

	Settings.set_reduce_ui_motion(true)
	var rin: ShaderMaterial = full._people["rin"]["material"]
	var before: Array = [rin.get_shader_parameter(&"turn"), rin.get_shader_parameter(&"rise"), rin.get_shader_parameter(&"sway")]
	for i in 50:
		full._process(0.2)
	suite.check(before == [rin.get_shader_parameter(&"turn"), rin.get_shader_parameter(&"rise"), rin.get_shader_parameter(&"sway")] and full.lamp_level(0) == 1.0,
			"with reduced motion the people and the lamps stay still")
	full.queue_free()
	await suite.frames(2)
	Settings.set_reduce_ui_motion(motion)


static func _open(suite: TestSuite, flags: Dictionary) -> TitleScene:
	var scene := TitleScene.new()
	scene.flags = flags
	suite.runner.add_child(scene)
	await suite.frames(2)
	return scene
