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
	_engines(suite, scene)
	_acts(suite, scene)
	_beam(suite, scene)
	_leave(suite, scene)
	var tier := LightQuality.tier()
	for wanted: int in [LightQuality.Tier.LOW, LightQuality.Tier.HIGH]:
		Settings.set_light_quality(wanted)
		scene._on_display_changed()
		suite.check(scene._shaft.visible == (wanted == LightQuality.Tier.HIGH), "low quality leaves the light shaft out, high quality draws it")
	Settings.set_light_quality(tier)

	scene.traffic.launch(&"freighter")
	for i in 80:
		scene._step(0.1)
	suite.check(scene.traffic.engine.is_heard(), "a ship over the roof is heard")
	Settings.set_reduce_ui_motion(true)
	scene.stay()
	scene._on_display_changed()
	suite.check(not scene.traffic.engine.is_heard() and scene.traffic.kind == &"", "turning motion off in the middle of a pass stops the ship and its engine")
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
	await _credits(suite)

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


## 每種船有自己的引擎聲：從聽不到開始，中間最大，跟著船左右移，出畫面前就淡完。
static func _engines(suite: TestSuite, scene: TitleScene) -> void:
	var traffic := scene.traffic
	var used: Dictionary[String, bool] = {}
	for id: StringName in TitleTraffic.SHIPS:
		for path: String in TitleTraffic.SHIPS[id]:
			var sounds: Dictionary = traffic.engines.get(path.get_file(), {})
			for part: String in ["far", "near"]:
				suite.check(Sfx.has_sound(StringName(str(sounds.get(part, "")))) and not used.has(sounds.get(part)), "%s has its own %s engine sound" % [path.get_file(), part])
				used[sounds.get(part, "")] = true
	for id: StringName in [&"freighter", &"patrol", &"freighter"]:
		traffic.launch(id)
		var loud: Array[float] = []
		var places: Array[float] = []
		while traffic.kind != &"":
			scene._step(0.05)
			loud.append(db_to_linear(traffic.engine._far.volume_db) if traffic.engine._far.playing else 0.0)
			places.append(traffic.engine.position.x)
		var top := loud.max() as float
		var moved := absf(places[loud.size() - 2] - places[0])
		suite.check(top > 0.0 and loud[0] < top * 0.1 and loud[loud.size() - 3] < top * 0.1 and moved > 200.0 and not traffic.engine.is_heard(),
				"the %s's engine comes up, crosses the screen and is gone before the ship is" % id)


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


## 從結局過來 (ST-99)：選項先不在，凜蹲著等；名單每一組都有名字，跳過以後選項回來、可以操作。
static func _credits(suite: TestSuite) -> void:
	for group: Dictionary in CreditsRoll.read()["groups"]:
		suite.check(not (group["names"] as Array).is_empty() and (group["names"] as Array).all(func(text: String) -> bool: return not text.contains("@")), "the credits thank somebody for %s, without mail addresses" % group["role"]["en"])
	var menu := MainMenu.new()
	menu.credits = true
	suite.runner.add_child(menu)
	await suite.frames(3)
	var roll := menu._credits
	suite.check(roll != null and roll.seconds() > 12.0 and roll.seconds() < 40.0, "the credits run at a pace one can read (%.0f s)" % (roll.seconds() if roll != null else 0.0))
	suite.check(menu._ui.modulate.a < 0.1 and menu.get_viewport().gui_get_focus_owner() == null, "the options wait for the credits")
	var press := InputEventAction.new()
	press.action = &"ui_cancel"
	press.pressed = true
	menu._unhandled_input(press)
	await suite.runner.get_tree().create_timer(CreditsRoll.LEAVE + MainMenu.OPTIONS_IN + 0.3, true, false, true).timeout
	suite.check(menu._credits == null and menu._ui.modulate.a == 1.0 and menu._start_button.modulate.a == 1.0 and menu._menu_list.modulate.a > 0.95 and menu._first_button().has_focus(), "skipping the credits brings the options in, ready to use")
	menu.queue_free()
	await suite.frames(2)
