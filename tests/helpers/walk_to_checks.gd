extends RefCounted
## 過場裡交給玩家走的一段（walk_to，NE-685）：沒走到不會往下，走到才有提示，按了才接下去；越靠近門滴水聲越大。

const STEPS := [
	{"do": "scene", "id": "ch1_pawnshop_shop_dawn", "pos": [60, 256.5], "zoom": 1.4, "fade": 0},
	{"do": "actor", "id": "rin", "kind": "rin", "pos": [200, 292], "facing": -1, "scale": 2.0, "pose": "idle"},
	{"do": "play", "game": "walk_to", "id": "rin", "to": 62, "range": [-128, 330], "text": "在櫃台收好回執。", "prompt": "收好回執",
		"hear": {"x": -133, "near": 4.0, "far": -1.0, "reach": 460}},
	{"do": "wait", "time": 30.0},
]


static func run(s: TestSuite) -> void:
	s.check(CutsceneChecker.validate("walk_to", {"steps": STEPS}, {}).is_empty(), "交給玩家走的步驟寫得對")
	var parts := [{"do": "wait", "time": 5.0}, STEPS[2], {"do": "wait", "time": 7.0}, STEPS[2], {"do": "wait", "time": 6.0}]
	s.check(is_equal_approx(CutsceneChecker.estimate_seconds({"steps": parts}), 7.0), "中間交給玩家的場景，秒數量的是連續只能看的最長一段")
	for broken: Dictionary in [{"range": [100, 330]}, {"range": [5]}, {"hear": {"x": 1}}]:
		s.check(not CutscenePlayable.problem((STEPS[2] as Dictionary).merged(broken, true)).is_empty(), "寫錯的 %s 會被抓到" % [broken])
	var player := CutscenePlayer.new()
	s.runner.add_child(player)
	player.play(&"walk_to_fixture", {"steps": STEPS})
	await s.frames(30)
	var game := player._playable
	s.check(game != null and not game.finished, "輪到玩家時會停下來等")
	if game != null:
		var rin := player.actor_named(&"rin")
		var far_away := player._drip_db
		Input.action_press(&"interact")
		await s.frames(4)
		Input.action_release(&"interact")
		s.check(not game.finished and game._prompt.text.is_empty(), "離得遠時按了沒有用，也沒有提示")
		Input.action_press(&"move_left")
		for frame in 400:
			if absf(rin.position.x - 62.0) <= 10.0:
				break
			await s.frames(1)
		Input.action_release(&"move_left")
		await s.motion(0.5)
		s.check(absf(rin.position.x - 62.0) <= 22.0 and rin.facing == -1 and rin.pose == &"idle", "放開按鍵就站住（%.0f）" % rin.position.x)
		s.check(not game.finished and not game._prompt.text.is_empty(), "走到櫃台才出現提示")
		s.check(player._drip_db > far_away, "離門近了滴水聲比較大（%.1f → %.1f）" % [far_away, player._drip_db])
		Input.action_press(&"interact")
		await s.frames(3)
		Input.action_release(&"interact")
		for frame in 60:
			if player._playable == null:
				break
			await s.frames(1)
		s.check(player._playable == null and rin.pose != &"walk", "按了等她站穩就接著演")
	player.cancel()
	await s.frames(3)
