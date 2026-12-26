extends RefCounted
## 主選單的天光（NE-674）：每一層的圖都在、貨船真的把光擋住再放回來、船和動作都會輪到、
## 凜跳出屋頂才交給轉場、減少動態時不動、選項缺字與筆畫。


static func run(suite: TestSuite) -> void:
	var motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	seed(674)
	var scene := TitleScene.new()
	scene.dress(1.0, "rifle")
	suite.runner.add_child(scene)
	await suite.frames(2)
	suite.check(scene.rin != null and scene.rin.has_rig() and scene.traffic != null, "the city, the roof and Rin are all there")
	_ships(suite, scene)
	_acts(suite, scene)
	_beam(suite, scene)
	_leave(suite, scene)
	var tier := LightQuality.tier()
	for wanted: int in [LightQuality.Tier.LOW, LightQuality.Tier.HIGH]:
		Settings.set_light_quality(wanted)
		scene._on_display_changed()
		suite.check(scene._shaft.visible == (wanted == LightQuality.Tier.HIGH), "low quality leaves the light shaft out, high quality draws it")
	Settings.set_light_quality(tier)

	Settings.set_reduce_ui_motion(true)
	scene.stay()
	scene._on_display_changed()
	var before := [scene.day, scene.rin.at, scene.traffic.kind, scene.details.clock]
	for i in 60:
		scene._step(0.5)
	suite.check(scene.day == 1.0 and [scene.day, scene.rin.at, scene.traffic.kind, scene.details.clock].slice(1) == before.slice(1) and not scene.traffic.visible, "with reduced motion nothing moves and no ship passes")
	var gone := [0]
	scene.departed.connect(func() -> void: gone[0] += 1)
	scene.depart()
	await suite.frames(2)
	suite.check(gone[0] == 1, "with reduced motion leaving does not wait for the jump")
	scene.queue_free()
	await suite.frames(2)
	Settings.set_reduce_ui_motion(motion)

	for key: String in ["resume", "start", "codex", "settings", "quit"]:
		for text: String in MainMenu.COPY[key]:
			for i in text.length():
				suite.check(text[i] == " " or TitleOption.FACE.has_char(text.unicode_at(i)), "the menu font has every letter of %s (%s)" % [text, text[i]])


static func _ships(suite: TestSuite, scene: TitleScene) -> void:
	var traffic := scene.traffic
	for id: StringName in TitleTraffic.SHIPS:
		for path: String in TitleTraffic.SHIPS[id]:
			suite.check(ResourceLoader.exists(path), "ship picture %s" % path)
	for i in 6:   # 兩個方向都要從頭到尾：暗下來、再亮回來
		traffic.launch(&"freighter")
		var darkest := 1.0
		var seconds := 0.0
		while traffic.kind != &"" and seconds < 90.0:
			scene._step(0.1)
			darkest = minf(darkest, scene.day)
			seconds += 0.1
		for j in 30:
			scene._step(0.1)
		suite.check(darkest < 0.35 and traffic.shade == 0.0 and seconds < 60.0, "the freighter takes the light away and gives it back (%.2f after %.0f s)" % [darkest, seconds])
	suite.check(traffic.wait >= 36.0 and traffic.wait <= 70.0, "the next ship is 40 to 70 seconds away")


static func _acts(suite: TestSuite, scene: TitleScene) -> void:
	var rin := scene.rin
	rin._end_act()
	var seen: Dictionary[StringName, bool] = {}
	var steady := true
	var last := {}
	for i in 6000:
		rin._process(0.05)
		seen[rin.act] = true
		for key: StringName in TitleRin.FOLLOW:
			steady = steady and is_finite(rin._values[key]) and absf(rin._values[key] - float(last.get(key, rin._values[key]))) < 6.0
			last[key] = rin._values[key]
	suite.check(seen.size() == 5 and steady, "she puts a hand in the pocket, shoulders the gun, squats, checks the gun and rests in between: %s" % [seen.keys()])
	rin.carry("")
	for i in 40:
		rin._end_act()
		rin.play()
		suite.check(rin.act in [&"crouch"], "without a gun she only does what needs no gun")
	rin.carry("rifle")
	rin._end_act()


static func _beam(suite: TestSuite, scene: TitleScene) -> void:
	scene.rin.wait(100.0)
	scene.traffic.launch(&"patrol")
	var turned := false
	var lit := 0.0
	while scene.traffic.kind != &"":
		scene._step(0.05)
		lit = maxf(lit, scene.rin.spot)
		turned = turned or scene.rin.act == &"look_away"
	suite.check(turned and lit > 0.5, "the patrol boat's lamp crosses her and she turns her face away")
	scene.rin._end_act()


static func _leave(suite: TestSuite, scene: TitleScene) -> void:
	var gone := [0]
	scene.departed.connect(func() -> void: gone[0] += 1)
	var top := scene.rin.home.y
	var seconds := 0.0
	scene.depart()
	while gone[0] == 0 and seconds < 6.0:
		scene.rin._process(0.02)
		top = minf(top, scene.rin.at.y)
		seconds += 0.02
	suite.check(gone[0] == 1 and seconds < 3.2 and top < scene.rin.home.y - 15.0 and not scene.rin.visible, "she runs up, jumps and is gone behind the roof in %.1f s" % seconds)
	scene.stay()
	suite.check(scene.rin.visible and scene.rin.at == scene.rin.home and scene.rin.is_free(), "she is back in her place when the run did not start")
