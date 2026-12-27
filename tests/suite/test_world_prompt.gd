class_name WorldPromptSuite
extends TestSuite
## 世界提示自動錯開（NE-120）：同時顯示的提示不重疊、不蓋住人物，被推開的提示滑過去，沒人靠近時不運算。


func run() -> void:
	# 這份測的是排版機制（多個提示同時展開時怎麼排），用完整的介面資訊量；精簡模式的名額由 HudDeclutterSuite 測。
	var density: String = Settings.get_hud_density()
	Settings.set_hud_density(HudRules.FULL)
	await _run_all()
	Settings.set_hud_density(density)


func _run_all() -> void:
	_test_solver()
	_test_bounded_solver()
	_test_edge_row_fallback()
	_test_floor_limit()
	_test_leader_geometry()
	_test_chapter_one_hint_language()
	await _test_hint_sign()
	_test_object_glint()
	await _test_leader_world_transform()
	await _test_toast_reading_space()
	await _test_motion_safety()
	await _test_nodes()
	await _test_one_leaves_before_next()
	await _test_leaving_keeps_its_place()
	await _test_npc_obstacle()
	await _test_aim_obstacle()
	await _test_modal_suppression()
	await _test_keycaps()
	await _test_screen_edge()
	await _test_dead_player_suppression()
	await _test_long_text()
	await _test_framing_bounds()
	await _test_far_prompt_rests()
	await _test_shown_once()


## 離玩家很遠的提示不每格算，走近時照樣立刻展開（NE-581）。
func _test_far_prompt_rests() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var walker := Node2D.new()
	stage.add_child(walker)
	var asked := [0]
	var prompt := _spawn_prompt(stage, 2000.0, "{interact} 查看")
	prompt._player_ref = weakref(walker)
	prompt.reach_check = func() -> bool:
		asked[0] += 1
		return walker.position.x > 1960.0
	for i in 120:
		prompt._process(1.0 / 60.0)
	check(asked[0] > 0 and asked[0] <= 40, "a prompt far from the player only looks up now and then (%d of 120 frames)" % asked[0])
	var late := 0
	while walker.position.x <= 2000.0:
		walker.position.x += 8.0
		prompt._process(1.0 / 60.0)
		if walker.position.x > 1960.0 and prompt.display_alpha() <= 0.0:
			late += 1
	check(late == 0 and prompt.display_alpha() > 0.0, "it opens on the very frame a fast player comes into reach (%d frames late)" % late)
	walker.position.x = 0.0
	for i in 60:
		prompt._process(1.0 / 60.0)
	prompt._rest_left = WorldPrompt.REST_TIME.y
	walker.position.x = 2000.0
	prompt._process(1.0 / 60.0)
	check(prompt.layout_requested() and prompt.display_alpha() > 0.0, "it wakes on the same frame when the player is put next to it")
	stage.queue_free()
	await frames(2)


## 教學提示只有字（NE-622）：不在街上立一台螢幕，字在站著的人頭頂上面。
func _test_hint_sign() -> void:
	var sign := HintSign.new()
	sign.text = "{jump} 跳躍"
	runner.add_child(sign)
	await frames(2)
	check(sign.get_child_count() == 1 and sign.get_child(0) is WorldPrompt, "a hint is only its text, without a stand")
	check(sign._prompt.offset.y <= -60.0, "the text of a hint sits above a standing person")
	sign.queue_free()
	await frames(1)


## 物件的提示每位玩家只看一次（NE-625）：讀完就記住；自己先做到了也算會了；沒填 once 的每次都出現。
func _test_shown_once() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	Settings.set_hud_density(HudRules.MINIMAL)
	var words := "測試用的提示。"
	HudRules.forget_taught(WorldPrompt.teach_id(words))
	var prompt := _spawn_prompt(stage, 0.0, words)
	prompt.once = words
	await frames(2)
	for i in 30:
		prompt._process(1.0 / 60.0)
	check(prompt.display_alpha() >= 0.99 and not HudRules.taught(WorldPrompt.teach_id(words)), "the first time the hint is shown, a glance does not count")
	prompt.reach_check = func() -> bool: return false   # 被別的提示蓋掉
	prompt._process(1.0)
	prompt.reach_check = func() -> bool: return true
	for i in 45:
		prompt._process(1.0 / 60.0)
	check(HudRules.taught(WorldPrompt.teach_id(words)) and prompt.display_alpha() > 0.0, "reading it to the end is remembered without cutting it off")
	for i in 4:
		prompt._process(HudRules.timing("board_taught_seconds"))
	check(prompt.display_alpha() <= 0.0, "a hint that has been read goes away even if she stays beside it")
	HudRules.forget_taught(WorldPrompt.teach_id(words))
	prompt.reach_check = func() -> bool: return false
	prompt._process(1.0)
	prompt.reach_check = func() -> bool: return true
	prompt._process(1.0)
	check(prompt.display_alpha() > 0.0, "an unread hint is offered again")
	HudRules.combat_override = 1
	prompt._process(1.0)
	check(prompt.display_alpha() <= 0.0, "a one-time hint leaves the screen when a fight starts")
	HudRules.combat_override = 0
	prompt._process(1.0)
	check(prompt.display_alpha() > 0.0, "an unread hint comes back after the fight")
	HudRules.combat_override = -1
	HudRules.mark_taught(WorldPrompt.teach_id(words))
	prompt.reach_check = func() -> bool: return false
	prompt._process(1.0)
	prompt.reach_check = func() -> bool: return true
	prompt._process(1.0)
	check(prompt.display_alpha() <= 0.0 and not prompt.layout_requested(), "the second visit shows nothing")
	prompt.once = ""
	prompt._process(1.0)
	check(prompt.layout_requested(), "a hint without the mark is offered every time")
	HudRules.forget_taught(WorldPrompt.teach_id(words))
	prompt.once = words
	prompt.enabled = false
	check(HudRules.taught(WorldPrompt.teach_id(words)), "using the object before reading counts as knowing it")
	HudRules.forget_taught(WorldPrompt.teach_id(words))
	stage.queue_free()
	await frames(2)


## 互動點的反光落在它說的那件擺設上（NE-622）。
func _test_object_glint() -> void:
	var desk := Rect2(0, 60, 90, 40)
	var box := Rect2(20, 40, 30, 20)
	var on_wall := Rect2(200, 10, 80, 50)
	var props: Array[Rect2] = [desk, box, on_wall]
	check(NpcActor.mark_point(Vector2(30, 100), props) == box.get_center() - Vector2(30, 100), "the glint picks the box on the desk before the desk")
	check(NpcActor.mark_point(Vector2(240, 100), props) == on_wall.get_center() - Vector2(240, 100), "the glint rises to a thing on the wall")
	check(NpcActor.mark_point(Vector2(500, 100), props) == NpcActor.GLINT_AT, "without furniture the glint keeps its usual height")


func _test_chapter_one_hint_language() -> void:
	var booth := load("res://data/levels/ch1_booth_alley.tres") as LevelData
	var source := booth.hints[0]
	var en := HintSign.localized_text(source, "en")
	var ja := HintSign.localized_text(source, "ja")
	check(en.begins_with("{interact} ") and ja.begins_with("{interact} ") and en != source and ja != source, "the authored booth hint has two translations with live input tokens")
	check(HintSign.localized_text(source, "zh") == source and HintSign.localized_text("An older sign", "ja") == "An older sign", "default and uncatalogued hint text remain usable")


func _test_framing_bounds() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var stage := Node2D.new()
	runner.add_child(stage)
	var viewport := runner.get_viewport()
	var full := viewport.get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, viewport.get_visible_rect().size)
	var token := Story.framing.acquire(stage)
	var prompt := _spawn_prompt(stage, full.get_center().x, "靠近電話亭後，按確認鍵保存目前的進度。")
	(prompt.get_parent() as Node2D).position.y = full.position.y + 6.0
	await frames(2)
	prompt._process(1.0)
	var safe := viewport.get_canvas_transform().affine_inverse() * Story.framing.safe_rect()
	var shown := Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size)
	check(prompt.is_showing() and safe.encloses(shown), "a top-edge world invitation stays below actual cinematic framing")
	Story.framing.release(token)
	Settings.set_reduce_ui_motion(previous_motion)
	stage.queue_free()
	await frames(2)


func _test_bounded_solver() -> void:
	var bounds := Rect2(0, 0, 200, 100)
	var rects: Array[Rect2] = [Rect2(4, 4, 120, 20), Rect2(20, 4, 120, 20)]
	var obstacles: Array[Rect2] = [Rect2(124, 0, 76, 35)]
	var nudges := PromptLayout.solve(rects, obstacles, PromptLayout.GAP, bounds).duplicate()
	var valid := _overlap_free(rects, nudges)
	for i in rects.size():
		var shown := Rect2(rects[i].position + nudges[i], rects[i].size)
		valid = valid and bounds.encloses(shown) and not shown.intersects(obstacles[0].grow(PromptLayout.OBSTACLE_MARGIN))
	check(valid, "crowded top-edge prompts find free positions inside both screen edges")


## 上面沒有空位時寧可不顯示，也不放到地面下（下緣最低只能到 floors）。
func _test_floor_limit() -> void:
	var bounds := Rect2(0, 0, 100, 200)
	var rects: Array[Rect2] = [Rect2(0, 60, 100, 20)]
	var obstacles: Array[Rect2] = [Rect2(0, 0, 100, 84)]
	var free := PromptLayout.solve(rects, obstacles, PromptLayout.GAP, bounds)[0]
	check(free.y > 0.0, "without a floor a blocked prompt moves below its object")
	PromptLayout.solve(rects, obstacles, PromptLayout.GAP, bounds, false, PackedFloat32Array([84.0]))
	check(PromptLayout._fits[0] == 0, "a prompt never moves below the walkable floor")


func _test_edge_row_fallback() -> void:
	# The original booth-alley camera at 120% UI scale has a gap above both signs
	# between the normal rows. Both invitations and the central character must fit.
	var bounds := Rect2(102.33347, 187.2303, 325.3334, 179.5)
	var rects: Array[Rect2] = [Rect2(281.66687, 230, 146, 63), Rect2(293.66687, 209, 134, 40)]
	var obstacles: Array[Rect2] = [
		Rect2(350.6316, 227.0928, 36.97919, 20.3125),
		Rect2(323.5313, 268.1436, 10.9375, 10.9375),
		Rect2(344.3816, 244.2803, 42.70837, 8.333328),
		Rect2(373.3335, 187.397, 52.08334, 11.97917),
		Rect2(368.1252, 194.6886, 57.29169, 8.333328),
		Rect2(104.5835, 323.8553, 68.75002, 40.625),
		Rect2(384.075, 257.2928, 33.84998, 71.56247),
	]
	var nudges := PromptLayout.solve(rects, obstacles, PromptLayout.GAP, bounds)
	check(PromptLayout._fits == PackedByteArray([1, 1]), "crowded safe edges have room for both the booth and its tutorial")
	var tutorial := Rect2(rects[0].position + nudges[0], rects[0].size)
	var booth := Rect2(rects[1].position + nudges[1], rects[1].size)
	var clear := bounds.encloses(tutorial) and bounds.encloses(booth) and not tutorial.intersects(booth)
	for obstacle in obstacles:
		clear = clear and not booth.intersects(obstacle.grow(PromptLayout.OBSTACLE_MARGIN))
	check(clear and is_equal_approx(booth.position.y, bounds.position.y), "the actual edge gap preserves the reading surfaces and both cards")
	PromptLayout.solve(rects, obstacles, PromptLayout.GAP, bounds, true)
	check(PromptLayout._fits == PackedByteArray([1, 0]), "callers requesting a fixed row never move vertically")
	var no_room: Array[Rect2] = [bounds]
	PromptLayout.solve(rects, no_room, PromptLayout.GAP, bounds)
	check(PromptLayout._fits == PackedByteArray([0, 0]), "an edge cannot cover an occupied viewport")


func _test_long_text() -> void:
	var scale := Settings.get_ui_text_scale()
	var stage := Node2D.new()
	runner.add_child(stage)
	var camera := Camera2D.new()
	camera.zoom = Vector2(4, 4)
	stage.add_child(camera)
	camera.make_current()
	await frames(2)
	var viewport := runner.get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, viewport.get_visible_rect().size)
	for source: String in ["在電話亭備份，死了會從最近的電話亭醒來，沿原路繼續前進。", "Back up at the telephone booth, then continue through the warehouse without losing your progress.", "電話ボックスでバックアップしてから、倉庫の奥へ進んでください。"]:
		var prompt := _spawn_prompt(stage, view.get_center().x, source)
		prompt._process(1.0)
		check(prompt._display_text == source and prompt.base_rect().size.x <= view.size.x * 0.6 and prompt._box.size.y > 15.0, "long world text wraps without shortening its complete source: " + source)
		prompt.get_parent().queue_free()
		await frames(2)
	var taught := _spawn_prompt(stage, view.get_center().x, "先在電話亭按 {interact} 備份，補滿彈藥後按 {reload} 換彈再出發。")
	taught.keycaps = true
	Settings.set_ui_text_scale(1.2)
	taught._process(1.0)
	var caps := taught._segments.filter(func(segment: Dictionary) -> bool: return segment["cap"])
	var fits := caps.size() == 2 and taught.base_rect().size.x <= view.size.x * 0.6
	for segment in taught._segments:
		fits = fits and segment["x"] >= 0.0 and segment["x"] + segment["w"] <= taught._box.size.x - WorldPrompt.PADDING.x * 2.0 + 0.5
	check(fits, "large teaching text keeps both whole keycaps inside its wrapped box")
	Settings.set_ui_text_scale(scale)
	stage.queue_free()
	await frames(2)


func _test_modal_suppression() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var prompt := _spawn_prompt(stage, 0.0, "{interact} 交談")
	prompt._process(1.0)
	check(prompt.is_showing(), "reachable interaction is visible before a modal starts")
	var lock := GameplayLock.acquire(stage)
	prompt._process(1.0)
	check(not prompt.is_showing() and prompt._alpha == 0.0, "a modal hides the invitation instead of advertising a blocked interaction")
	GameplayLock.release(lock)
	prompt._process(1.0)
	check(prompt.is_showing(), "releasing modal control restores the actual reachable invitation")
	stage.queue_free()
	await frames(2)


## 倒下之後死亡畫面接手：教學與互動提示不再對倒地的主角顯示（NE-228）。
func _test_dead_player_suppression() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var player := FakePlayer.new()
	player.add_to_group(&"player")
	stage.add_child(player)
	var prompt := _spawn_prompt(stage, 0.0, "移動 {move_left}/{move_right}")
	prompt._process(1.0)
	check(prompt.is_showing(), "a living player still sees the nearby tutorial prompt")
	player.dead = true
	prompt._process(1.0)
	prompt._process(1.0)
	check(not prompt.is_showing(), "a dead player is not invited to move, jump or interact")
	player.dead = false
	prompt._process(1.0)
	check(prompt.is_showing(), "the prompt returns after the player is back on their feet")
	stage.queue_free()
	await frames(2)


class FakePlayer extends Node2D:
	var dead := false

	func is_dead() -> bool:
		return dead


func _rect(x: float, y := 0.0, w := 60.0, h := 15.0) -> Rect2:
	return Rect2(x, y, w, h)


func _overlap_free(rects: Array[Rect2], nudges: PackedVector2Array) -> bool:
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if Rect2(rects[i].position + nudges[i], rects[i].size).intersects(Rect2(rects[j].position + nudges[j], rects[j].size)):
				return false
	return true


func _test_solver() -> void:
	var one: Array[Rect2] = [_rect(0.0)]
	check(PromptLayout.solve(one, []).duplicate()[0] == Vector2.ZERO, "單獨一個提示不動")
	var apart: Array[Rect2] = [_rect(0.0), _rect(100.0)]
	var nudges := PromptLayout.solve(apart, []).duplicate()
	check(nudges[0] == Vector2.ZERO and nudges[1] == Vector2.ZERO, "不重疊的提示都不動")
	var stacked: Array[Rect2] = [_rect(0.0), _rect(10.0), _rect(20.0), _rect(30.0)]
	nudges = PromptLayout.solve(stacked, []).duplicate()
	check(_overlap_free(stacked, nudges), "四個重疊的提示排開後互不重疊")
	check(nudges[0] == Vector2.ZERO, "最左邊的提示留在原位")
	check(nudges[1].y < 0.0 and nudges[2].y < nudges[1].y, "重疊的提示先上下錯開（往上一格一格疊）")
	# 人物（障礙）在原位上方時改往旁邊讓開，不蓋住人物。
	var body := Rect2(20.0, -40.0, 24.0, 56.0)
	var blocked: Array[Rect2] = [_rect(10.0, -10.0)]
	var obstacles: Array[Rect2] = [body]
	nudges = PromptLayout.solve(blocked, obstacles).duplicate()
	check(not Rect2(blocked[0].position + nudges[0], blocked[0].size).intersects(body), "提示不蓋住人物")
	# 已經排好的結果，再算一次一樣（不會因重算而抖動）。
	var again := PromptLayout.solve(stacked, []).duplicate()
	var first := PromptLayout.solve(stacked, []).duplicate()
	check(again == first, "同樣的輸入每次排出同樣的結果")


## ST-16／BG-22：教學提示把 {動作} 畫成按鍵帽，鍵鼠與手把各自顯示目前的綁定；NE-511 起一般提示也是（關掉 keycaps 才是純文字）。
func _test_keycaps() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var was_gamepad := InputBindings.using_gamepad
	var device := InputBindings.active_device
	InputBindings._set_device(false)
	var plain := _spawn_prompt(stage, 0.0, "{interact} 交談")
	var taught := _spawn_prompt(stage, 200.0, "換彈按 {reload}；落下要按住 {move_down} 再按 {jump}。")
	taught.keycaps = true
	await frames(1)
	check(plain._segments.any(func(segment: Dictionary) -> bool: return segment["cap"] and segment["text"] == InputBindings.primary_label(&"interact")), "ordinary prompts draw the same keycap as teaching prompts")
	var caps := taught._segments.filter(func(segment: Dictionary) -> bool: return segment["cap"])
	check(caps.size() == 3 and caps[0]["text"] == InputBindings.primary_label(&"reload"), "each action in a teaching prompt becomes its own keycap (%s)" % [caps])
	var texts := taught._segments.filter(func(segment: Dictionary) -> bool: return not segment["cap"]).map(func(segment: Dictionary) -> String: return segment["text"])
	check(texts == ["換彈按", "；落下要按住", "再按", "。"], "the words around the keycaps keep their order: %s" % [texts])
	var widths_fit := true
	for segment in taught._segments:
		widths_fit = widths_fit and segment["x"] + segment["w"] <= taught._box.size.x - WorldPrompt.PADDING.x * 2.0 + 0.5
	check(widths_fit, "the keycaps and words fit inside the prompt box")
	# ST-66：兩句以上的教學看板在句號處換行，句尾的句號不單獨掉到下一行。
	check(WorldPrompt.sentences("{reload} 換彈。想從平台往下跳，按住 {move_down} 再按 {jump}。") == PackedStringArray(["{reload} 換彈。", "想從平台往下跳，按住 {move_down} 再按 {jump}。"])
			and WorldPrompt.sentences("{reload} reloads. Hold {move_down} and press {jump}.") == PackedStringArray(["{reload} reloads.", "Hold {move_down} and press {jump}."])
			and WorldPrompt.sentences("{interact} 交談") == PackedStringArray(["{interact} 交談"]),
			"teaching prompts split into sentences at full stops, never after the last one")
	var two := _spawn_prompt(stage, 400.0, "{reload} 換彈。想從平台往下跳，按住 {move_down} 再按 {jump}。")
	two.keycaps = true
	await frames(1)
	var second_start: Array = two._segments.filter(func(segment: Dictionary) -> bool: return segment["text"].begins_with("想從平台"))
	check(not second_start.is_empty() and second_start[0]["x"] == 0.0 and second_start[0]["y"] > 0.0,
			"the second sentence of a teaching board starts its own line")
	var lone_marks := two._segments.filter(func(segment: Dictionary) -> bool: return not segment["cap"] and segment["text"].length() <= 1 and segment["x"] == 0.0)
	check(lone_marks.is_empty(), "a trailing full stop never sits alone at the start of a line: %s" % [two._segments])
	var keyboard_label: String = caps[0]["text"] if not caps.is_empty() else ""
	InputBindings._set_device(true, 0)
	await frames(1)
	var pad_caps := taught._segments.filter(func(segment: Dictionary) -> bool: return segment["cap"])
	check(not pad_caps.is_empty() and pad_caps[0]["text"] == InputBindings.primary_label(&"reload") and pad_caps[0]["text"] != keyboard_label,
			"picking up a gamepad switches the keycaps to gamepad buttons")
	InputBindings._set_device(was_gamepad, device)
	stage.queue_free()
	await frames(2)


## BG-22：鏡頭停在地圖邊上時，靠邊看板的文字往畫面內推，不被畫面切掉；指回看板的細線照常畫。
func _test_screen_edge() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var viewport := runner.get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, viewport.get_visible_rect().size)
	var edge := _spawn_prompt(stage, view.position.x + 2.0, "按 {interact} 在電話亭備份，死了會從最近的電話亭醒來。")
	# 推移是逐影格緩動：機器忙時影格時間長短不一，等到滑進畫面（最多約三秒）再判斷，而不是固定等幾格。
	var shown := Rect2()
	for i in 180:
		await frames(1)
		shown = Rect2(edge.base_rect().position + edge._nudge, edge.base_rect().size)
		if shown.position.x - edge.edge_reach() >= view.position.x + PromptLayout.SCREEN_MARGIN - 0.5:
			break
	# ST-66：底板左右淡出的翼也要在畫面內，否則看起來像框被切掉。
	check(edge.base_rect().position.x < view.position.x and edge.edge_reach() > 0.0
			and shown.position.x - edge.edge_reach() >= view.position.x + PromptLayout.SCREEN_MARGIN - 0.5,
			"a prompt at the screen edge slides fully on screen, plate wings included (box %s, wing %.1f, view %s)" % [shown, edge.edge_reach(), view])
	stage.queue_free()
	await frames(2)


func _spawn_prompt(parent: Node2D, x: float, text: String) -> WorldPrompt:
	var prompt := WorldPrompt.new()
	prompt.text = text
	prompt.offset = Vector2(0, -30)
	prompt.reach_check = func() -> bool: return true
	var holder := Node2D.new()
	holder.position = Vector2(x, 0)
	parent.add_child(holder)
	holder.add_child(prompt)
	return prompt


func _test_nodes() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var prompts: Array[WorldPrompt] = [
		_spawn_prompt(stage, 0.0, "{interact} 撥號備份"), _spawn_prompt(stage, 14.0, "{interact} 補給"),
		_spawn_prompt(stage, 28.0, "{interact} 拾取武器"),
	]
	await frames(30)
	var rects: Array[Rect2] = []
	for prompt in prompts:
		rects.append(Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size))
	var free := true
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			free = free and not rects[i].intersects(rects[j])
	check(free, "同一處三個提示實際顯示時自動排開、不重疊")
	var leader_shown := false
	for prompt in prompts:
		leader_shown = leader_shown or prompt._nudge.length() > 1.0
	check(leader_shown, "被推開的提示有移動（並畫出指回自己物件的細線）")
	# 條件不成立就不顯示，也不參與排版。
	for prompt in prompts:
		prompt.reach_check = func() -> bool: return false
	await frames(40)
	var hidden := true
	for prompt in prompts:
		hidden = hidden and prompt._alpha <= 0.0 and not prompt.is_showing()
	check(hidden, "離開互動範圍後提示淡出，不再參與排版")
	PromptLayout.update()
	check(PromptLayout._active.is_empty(), "沒有提示在顯示時不做排版運算")
	stage.queue_free()
	await frames(2)
	check(PromptLayout._prompts.is_empty(), "提示離開場景時取消登記")


## 換一句的時候，前一句收完下一句才出來。
func _test_one_leaves_before_next() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var first := _spawn_prompt(stage, 0.0, "第一句")
	var second := _spawn_prompt(stage, 14.0, "第二句")
	second.reach_check = func() -> bool: return false
	await frames(30)
	var shown := first.display_alpha() >= 1.0
	first.reach_check = func() -> bool: return false
	second.reach_check = func() -> bool: return true
	var together := false
	for i in 40:
		await frames(1)
		together = together or (first.display_alpha() > 0.0 and second.display_alpha() > 0.0)
	check(shown and not together and second.display_alpha() >= 1.0, "the next prompt waits until the previous one has faded out")
	# 停在淡出途中的提示不能一直擋著下一句。
	second.reach_check = func() -> bool: return false
	await frames(3)
	second.process_mode = Node.PROCESS_MODE_DISABLED
	first.reach_check = func() -> bool: return true
	await frames(30)
	check(first.display_alpha() >= 1.0, "a prompt that stopped processing does not hold back the next one")
	stage.queue_free()
	await frames(2)


## 兩個同時展開、已經錯開的提示：其中一個淡出時，另一個不能提早滑回去疊在還看得到的字上（倉庫的日誌說明與拉桿）。
func _test_leaving_keeps_its_place() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	stage.position.y = 180.0   # 離開畫面邊緣：靠邊的提示本來就會被推回畫面內
	var note := _spawn_prompt(stage, 300.0, "水閘管理員留下的日誌")
	var lever := _spawn_prompt(stage, 306.0, "拉動鐵門旁的拉桿")
	await frames(40)
	var apart := note.display_alpha() >= 1.0 and lever.display_alpha() >= 1.0 and not _shown_rect(note).intersects(_shown_rect(lever))
	note.reach_check = func() -> bool: return false
	var worst := 0.0
	for i in 40:
		await frames(1)
		if note.display_alpha() > 0.0:
			worst = maxf(worst, _shown_rect(note).intersection(_shown_rect(lever)).get_area())
	check(apart and worst <= 0.0, "a prompt does not slide over one that is still fading out (overlap %.1f)" % worst)
	await frames(60)
	check(note.display_alpha() <= 0.0 and lever._nudge.length() < 1.0, "it goes back to its own place once the other one is gone (alpha %.2f, moved %.1f)" % [note.display_alpha(), lever._nudge.length()])
	stage.queue_free()
	await frames(2)


func _shown_rect(prompt: WorldPrompt) -> Rect2:
	return Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size)


## 人物登記為障礙：旁邊物件的提示不蓋住人物，自己的提示用「按互動鍵有效」的範圍顯示。
func _test_npc_obstacle() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var holder := Node2D.new()
	stage.add_child(holder)
	var npc_rect := Rect2(-12.0, -56.0, 24.0, 56.0)
	PromptLayout.add_obstacle(holder, func() -> Rect2: return Rect2(holder.global_position + npc_rect.position, npc_rect.size))
	var prompt := _spawn_prompt(stage, 6.0, "{interact} 撥號備份")
	prompt.offset = Vector2(0, -20)
	prompt.position = prompt.offset
	await frames(30)
	var shown := Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size)
	check(not shown.intersects(npc_rect), "提示不蓋住旁邊的人物")
	stage.queue_free()
	await frames(2)
	check(PromptLayout._obstacles.is_empty(), "人物離開場景時取消障礙登記")


func _test_aim_obstacle() -> void:
	var level := await start_level(PropsSuite.level_data())
	var crosshair := level.hud.crosshair
	var viewport := level.get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	var prompt := _spawn_prompt(level, view.get_center().x, "{melee} 近戰")
	var holder := prompt.get_parent() as Node2D
	holder.global_position.y = view.get_center().y + 36.0
	level.player.set_physics_process(false)
	level.player.aim_point = prompt.base_rect().get_center()
	await frames(20)
	var blocked := crosshair.prompt_obstacle_rect()
	var placed := Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size)
	check(blocked.intersects(prompt.base_rect()) and prompt.is_showing() and not blocked.intersects(placed),
		"a real visible aiming reticle and world invitation leave each other readable")
	check(crosshair.prompt_obstacle_rect().has_point(level.player.aim_point), "world prompt placement preserves the actual aim point")
	level.hud.hide()
	await frames(2)
	check(not crosshair.prompt_obstacle_rect().has_area(), "a hidden HUD does not reserve invisible aiming space")
	await end_level(level)


func _test_leader_geometry() -> void:
	var spans: Array[Vector2] = []
	var obstacles: Array[Rect2] = [Rect2(-2, 4, 4, 2)]
	PromptLayout.clip_leader_segments(Vector2.ZERO, Vector2(0, 10), obstacles, spans, 0.5)
	check(spans == [Vector2.ZERO, Vector2(0, 3.5), Vector2(0, 6.5), Vector2(0, 10)], "leader keeps both original-end spans and removes the status plate plus actual half-stroke clearance")
	obstacles = [Rect2(6, -1, 2, 2), Rect2(2, -1, 3, 2), Rect2(4, -1, 3, 2)]
	PromptLayout.clip_leader_segments(Vector2.ZERO, Vector2(10, 0), obstacles, spans)
	check(spans == [Vector2.ZERO, Vector2(2, 0), Vector2(8, 0), Vector2(10, 0)], "unsorted overlapping body/status obstacles merge as a union without hiding unblocked endpoints")
	obstacles = [Rect2(-1, 2, 2, 3)]
	PromptLayout.clip_leader_segments(Vector2(0, 10), Vector2.ZERO, obstacles, spans)
	check(spans == [Vector2(0, 10), Vector2(0, 5), Vector2(0, 2), Vector2.ZERO], "reverse and parallel-axis leader retains direction and the real target")
	obstacles = [Rect2(0, 0, 0, 5), Rect2(NAN, 0, 2, 2), Rect2(20, 20, 2, 2)]
	var count := PromptLayout.clip_leader_segments(Vector2.ZERO, Vector2(0, 10), obstacles, spans)
	var misses := count == 2 and spans.slice(0, count) == [Vector2.ZERO, Vector2(0, 10)]
	obstacles = [Rect2(-1, -1, 2, 12)]
	count = PromptLayout.clip_leader_segments(Vector2.ZERO, Vector2(0, 10), obstacles, spans)
	var covered := count == 0
	count = PromptLayout.clip_leader_segments(Vector2.ZERO, Vector2.ZERO, [], spans)
	check(misses and covered and count == 0, "invalid/empty/missing obstacles do not cut valid line; full coverage and zero-length line produce no false span")


func _test_leader_world_transform() -> void:
	var stage := Node2D.new()
	stage.position = Vector2(20, -7)
	stage.rotation = 0.3
	stage.scale = Vector2(2, 1.5)
	runner.add_child(stage)
	var prompt := _spawn_prompt(stage, 0, "{interact} 補給")
	var owner := Node.new()
	stage.add_child(owner)
	var start := prompt._leader.to_global(Vector2(0, -30))
	var target := prompt._leader.to_global(Vector2.ZERO)
	var middle := start.lerp(target, 0.5)
	PromptLayout.add_obstacle(owner, func() -> Rect2: return Rect2(middle - Vector2(3, 3), Vector2(6, 6)))
	var spans: Array[Vector2] = []
	var count := PromptLayout.leader_segments(start, target, spans, 1.0)
	var clipped := count == 4 and spans[0].is_equal_approx(start) and spans[3].is_equal_approx(target)
	var roundtrip := clipped and prompt._leader.to_local(spans[0]).is_equal_approx(Vector2(0, -30)) \
			and prompt._leader.to_local(spans[3]).is_equal_approx(Vector2.ZERO)
	stage.queue_free()
	await frames(2)
	count = PromptLayout.leader_segments(start, target, spans)
	check(roundtrip and count == 2 and spans.slice(0, count) == [start, target] and PromptLayout._obstacles.is_empty(), "real transformed leader cuts registered world obstacle; owner removal restores original line and target without stale cuts")


func _test_motion_safety() -> void:
	var previous_motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(false)
	var stage := Node2D.new()
	runner.add_child(stage)
	var camera := Camera2D.new()
	camera.position = Vector2(400, 400)
	camera.zoom = Vector2(2, 2)
	stage.add_child(camera)
	camera.make_current()
	await frames(2)
	var view := runner.get_viewport().get_canvas_transform().affine_inverse() * runner.get_viewport().get_visible_rect()
	var center := view.get_center()
	var actor := Rect2(center - Vector2(12, 56), Vector2(24, 56))
	var obstacle := Node.new()
	stage.add_child(obstacle)
	PromptLayout.add_obstacle(obstacle, func() -> Rect2: return actor)
	var holder := Node2D.new()
	holder.position = center
	stage.add_child(holder)
	var prompt := WorldPrompt.new()
	prompt.text = "靠近查看"
	prompt.offset = Vector2(0, -20)
	prompt.reach_check = func() -> bool: return true
	holder.add_child(prompt)
	var initial_clear := true
	for i in 8:
		prompt._process(1.0 / 60.0)
		initial_clear = initial_clear and not Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size).intersects(actor)
	check(initial_clear, "a newly appearing invitation avoids the actor on every fade-in frame")
	# Same-frame layout delivery: both endpoints are valid, but the straight path crosses the actor.
	PromptLayout.update()
	prompt._nudge = Vector2(-60, 0)
	prompt.set_nudge_target(Vector2(60, 0))
	var crossing_clear := true
	for i in 32:
		prompt._process(1.0 / 60.0)
		crossing_clear = crossing_clear and not Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size).intersects(actor)
	check(crossing_clear and prompt._nudge == Vector2(60, 0), "safe endpoints never animate the text rectangle through the actor between them")
	prompt.set_nudge_target(Vector2(80, 0))
	prompt._process(1.0 / 60.0)
	check(prompt._nudge.x > 60.0 and prompt._nudge.x < 80.0, "an unobstructed already-visible invitation still slides at its normal speed")
	Settings.set_reduce_ui_motion(true)
	PromptLayout.update()
	prompt.set_nudge_target(Vector2(100, 0))
	prompt._process(1.0 / 60.0)
	check(prompt._nudge == Vector2(100, 0), "reduced interface motion places world text directly at its safe target")
	Settings.set_reduce_ui_motion(previous_motion)
	stage.queue_free()
	await frames(2)


func _test_toast_reading_space() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var layer := CanvasLayer.new()
	stage.add_child(layer)
	var ui := UiKit.full_rect_root(layer)
	var banner := UiBanner.new()
	banner.position = Vector2(220, 112)
	banner.center_x = 320
	ui.add_child(banner)
	banner.show_text("有人守著保險箱。", UiBanner.Kind.INFO, 0.4)
	await frames(2)
	var inverse := runner.get_viewport().get_canvas_transform().affine_inverse()
	var toast := inverse * (banner.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, banner.size))
	var holder := Node2D.new()
	stage.add_child(holder)
	var prompt := WorldPrompt.new()
	prompt.text = "保險箱裡的一片資料盤，拿到後從上層通道離開。"
	prompt.reach_check = func() -> bool: return false
	holder.add_child(prompt)
	holder.global_position += toast.get_center() - prompt.base_rect().get_center()
	prompt.reach_check = func() -> bool: return true
	PromptLayout.invalidate()
	var readable := true
	for i in 12:
		await frames(1)
		toast = inverse * (banner.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, banner.size))
		if banner.is_showing() and prompt._alpha > 0.01 and prompt._layout_allowed:
			readable = readable and not Rect2(prompt.base_rect().position + prompt._nudge, prompt.base_rect().size).intersects(toast)
	check(readable, "a sliding HUD notification and actual world text never share visible pixels")
	for i in 90:
		if not banner.is_showing() and prompt._alpha > 0.5:
			break
		await frames(1)
	check(not banner.is_showing() and prompt._alpha > 0.5 and prompt.enabled, "world reading remains eligible and returns after a temporary HUD notification")
	stage.queue_free()
	await frames(2)
