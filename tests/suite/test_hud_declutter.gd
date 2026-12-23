class_name HudDeclutterSuite
extends TestSuite
## 畫面資訊的減法（NE-510，design/22-living-scenes/HUD_DECLUTTER.md）：
## 規則資料與容錯、互動提示的名額、看板只教一次、戰鬥中不出現非戰鬥資訊、第一章最雜的時刻要讀的字不超過上限、精簡／完整切換。

const STREET := "res://data/levels/ch1_street.tres"
## 修前第一章街道最雜的幾站（ui_clutter 稽核：入口、傳單與路人、倉庫門口的看板與互動提示）。
const STREET_TILES: Array[int] = [8, 20, 196, 204]


func run() -> void:
	var previous: String = Settings.get_hud_density()
	_test_rules_data()
	_test_boards_per_chapter()
	await _test_interaction_budget()
	await _test_board_taught_once()
	await _test_street_budget()
	_test_text_priority()
	await _test_text_priority_in_play()
	await _test_notices_stop_outside_tree()
	Settings.set_hud_density(previous)
	HudRules.combat_override = -1


func _test_rules_data() -> void:
	HudRules.override({})
	check(HudRules.DEFAULTS["default_density"] == HudRules.MINIMAL and HudRules.density() == HudRules.MINIMAL, "the default HUD density is minimal")
	Settings.set_hud_density(HudRules.FULL)
	check(HudRules.value("timer") == true and HudRules.value("objective") == "always" and int(HudRules.value("interaction_prompts")) == 3, "full density keeps the always-on HUD")
	Settings.set_hud_density(HudRules.MINIMAL)
	check(HudRules.value("timer") == false and HudRules.on_change("credits") and int(HudRules.value("interaction_prompts")) == 1, "minimal density hides the timer, shows credits on change and one interaction prompt")
	check(HudRules.limit("max_text_elements") == 3 and HudRules.limit("max_boards_per_chapter") == 3, "the hard limits come from data")
	# 錯的欄位記錄位置並退回預設；不影響其他欄位。
	HudRules.override({"default_density": "minimal", "densities": {"minimal": {"credits": "sometimes", "pickup_rows": "two", "timer": true}},
		"timing": {"on_change_seconds": -1}, "limits": {"max_text_elements": 4}, "_origin": "test_hud_rules_bad"})
	check(HudRules.value("credits") == "on_change" and int(HudRules.value("pickup_rows")) == 2, "invalid density values fall back to the built-in default")
	check(HudRules.value("timer") == true and HudRules.limit("max_text_elements") == 4, "valid fields of a partly broken file still apply")
	check(is_equal_approx(HudRules.timing("on_change_seconds"), 3.0), "a negative timing falls back to the default")
	HudRules.override({})


## 每章教學看板最多幾塊（不同的字算一塊；同一個地點的白天、夜晚版本是同一塊）。超過的章列在 known_failures，等地圖線刪減。
func _test_boards_per_chapter() -> void:
	var per_chapter: Dictionary = {}
	var dir := DirAccess.open("res://data/levels")
	for file in dir.get_files():
		if not file.begins_with("ch") or not file.ends_with(".tres"):
			continue
		var data := load("res://data/levels/" + file) as LevelData
		if data == null:
			continue
		var texts: Dictionary = per_chapter.get_or_add(String(data.chapter), {})
		for hint in data.hints:
			texts[hint] = true
	for chapter: String in per_chapter:
		var count: int = (per_chapter[chapter] as Dictionary).size()
		check(count <= HudRules.limit("max_boards_per_chapter"), "%s has at most %d teaching boards" % [chapter, HudRules.limit("max_boards_per_chapter")])


## 三個互動提示同時在範圍內：精簡只展開最近的一個，完整展開三個。
func _test_interaction_budget() -> void:
	var stage := Node2D.new()
	runner.add_child(stage)
	var player := Node2D.new()
	player.add_to_group(&"player")
	stage.add_child(player)
	var prompts: Array[WorldPrompt] = []
	for i in 3:
		var prompt := WorldPrompt.new()
		prompt.text = "{interact} 測試 %d" % i
		prompt.offset = Vector2(0, -30)
		prompt.radius = 200.0
		var holder := Node2D.new()
		holder.position = Vector2(20.0 + i * 30.0, 0)
		stage.add_child(holder)
		holder.add_child(prompt)
		prompts.append(prompt)
	Settings.set_hud_density(HudRules.MINIMAL)
	await frames(40)
	var shown := prompts.filter(func(p: WorldPrompt) -> bool: return p.is_showing() and p.display_alpha() > 0.5)
	check(shown.size() == 1 and shown[0] == prompts[0], "minimal density shows only the nearest interaction prompt (got %d)" % shown.size())
	Settings.set_hud_density(HudRules.FULL)
	await frames(40)
	shown = prompts.filter(func(p: WorldPrompt) -> bool: return p.is_showing() and p.display_alpha() > 0.5)
	check(shown.size() == 3, "full density shows all three prompts (got %d)" % shown.size())
	Settings.set_hud_density(HudRules.MINIMAL)
	stage.queue_free()
	await frames(2)


## 看板讀過一次（展開滿規定秒數）就記進存檔；離開再回來只亮螢幕。戰鬥中不展開。完整模式每次都展開。
func _test_board_taught_once() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Settings.set_hud_density(HudRules.MINIMAL)
	Settings.set_value(HudRules.TAUGHT_SECTION, "board/%d" % hash("測試看板：按 {jump} 跳。"), false)
	var stage := Node2D.new()
	runner.add_child(stage)
	var player := Node2D.new()
	player.add_to_group(&"player")
	stage.add_child(player)
	var sign := HintSign.new()
	sign.text = "測試看板：按 {jump} 跳。"
	sign.position = Vector2(10, 0)
	stage.add_child(sign)
	var prompt: WorldPrompt = sign._prompt
	HudRules.combat_override = 1
	await frames(20)
	check(not prompt.is_showing() or prompt.display_alpha() < 0.2, "a board does not unfold during combat")
	HudRules.combat_override = 0
	var waited := 0.0
	while waited < HudRules.timing("board_taught_seconds") + 0.6:
		await runner.get_tree().process_frame
		waited += runner.get_process_delta_time()
	check(HudRules.taught(sign.teach_id()), "a board read to the end is remembered")
	check(not GameState.world_flags.keys().any(func(k: Variant) -> bool: return str(k).contains("taught")), "remembering a taught board writes no story flag")
	player.position = Vector2(2000, 0)
	await frames(40)
	player.position = Vector2.ZERO
	await frames(40)
	check(prompt.display_alpha() < 0.2, "a taught board stays dark on the next visit")
	Settings.set_hud_density(HudRules.FULL)
	await frames(40)
	check(prompt.display_alpha() > 0.5, "full density repeats taught boards")
	Settings.set_hud_density(HudRules.MINIMAL)
	HudRules.combat_override = -1
	stage.queue_free()
	await frames(2)


## 第一章街道修前最雜的幾站：要讀的字不超過上限、計時不在畫面上；戰鬥中任務列與信用點收起。
func _test_street_budget() -> void:
	Settings.set_hud_density(HudRules.MINIMAL)
	var level := await start_level(load(STREET) as LevelData)
	level.player.health.setup(999, 0.0)
	level.player.health.grant_invulnerability(100000.0)
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var layout: LevelLayout = level._layout
	var worst := 0
	var worst_at := ""
	var timer_seen := false
	for tile in STREET_TILES:
		level.player.global_position = Vector2(tile * layout.tile_size + 8.0, layout.floor_below(tile, 0) - 2.0)
		level.player.velocity = Vector2.ZERO
		await frames(50)
		var census := ScreenCensus.take(level)
		var texts := ScreenCensus.count(census, "text")
		if texts > worst:
			worst = texts
			worst_at = "%d：%s" % [tile, ", ".join(census.map(func(e: Dictionary) -> String: return str(e["id"])))]
		timer_seen = timer_seen or census.any(func(e: Dictionary) -> bool: return e["id"] == "timer")
	check(worst <= HudRules.limit("max_text_elements"), "chapter one street never shows more than %d text blocks (worst %d at %s)" % [HudRules.limit("max_text_elements"), worst, worst_at])
	check(not timer_seen, "the run timer is off the play screen in minimal density")
	HudRules.combat_override = 1
	Progression.add_credits(5)
	await frames(30)
	var combat := ScreenCensus.take(level)
	var noncombat := combat.filter(func(e: Dictionary) -> bool: return e["id"] in ["objective", "direction", "credits", "board", "talk_cue", "inspect_mark", "lives", "items"])
	check(noncombat.is_empty(), "no non-combat information during combat (found %s)" % str(noncombat.map(func(e: Dictionary) -> String: return str(e["id"]))))
	HudRules.combat_override = 0
	Settings.set_hud_density(HudRules.FULL)
	await frames(30)
	check(ScreenCensus.take(level).any(func(e: Dictionary) -> bool: return e["id"] == "timer"), "full density brings the timer back")
	Settings.set_hud_density(HudRules.MINIMAL)
	HudRules.combat_override = -1
	await end_level(level)


## 文字的先後（NE-591）：資料寫的順序就是出現的順序；講話時只留能並存的；寫錯時退回預設。
func _test_text_priority() -> void:
	HudRules.override({})
	var order: Array = HudRules._rules()["text_priority"]["order"]
	var voice_of := {}
	for voice: int in TextTraffic.NAMES:
		voice_of[TextTraffic.NAMES[voice]] = voice
	check(order.size() == TextTraffic.NAMES.size() and order.all(func(kind: String) -> bool: return voice_of.has(kind)), "every kind of text has its place in the order (%s)" % [order])
	check(HudRules.text_rank("speech") < HudRules.text_rank("interaction") and HudRules.text_rank("interaction") < HudRules.text_rank("challenge") \
			and HudRules.text_rank("challenge") < HudRules.text_rank("object_hint"), "speech, then operation prompts, then challenges, then object hints")
	for upper in order.size():
		for lower in range(upper + 1, order.size()):
			TextTraffic.reset()
			var late := RefCounted.new()
			var early := RefCounted.new()
			TextTraffic.claim(early, voice_of[order[lower]])
			var first := TextTraffic.claim(late, voice_of[order[upper]])
			var second := TextTraffic.claim(early, voice_of[order[lower]])
			check(first and second == HudRules.text_beside(order[upper], order[lower]), "%s comes before %s, even when it arrives later" % [order[upper], order[lower]])
	for kind: String in ["challenge", "object_hint", "board", "ambient"]:
		check(not HudRules.text_beside("speech", kind), "%s waits while somebody speaks" % kind)
	TextTraffic.reset()
	HudRules.override({"text_priority": {"order": ["speech", "speech"], "beside": {"speech": ["nobody"]}, "banner_rows": [], "challenge_settle_seconds": 2.0}, "_origin": "test_hud_rules_bad"})
	check(HudRules.text_rank("board") == order.size() - 1 and HudRules.text_beside("speech", "notice") and not HudRules.banner_rows().is_empty(), "a broken order falls back to the built-in one")
	check(is_equal_approx(HudRules.text_timing("challenge_settle_seconds"), 2.0), "the valid part of it still applies")
	HudRules.override({})


## 市場口：聯絡員講電話時，旁邊有貨箱、電纜與區域挑戰。每一格最多一則對話加一則提示，橫幅不蓋住人。
func _test_text_priority_in_play() -> void:
	var skipping := Story.auto_skip
	Story.auto_skip = false
	var level := await start_level(load("res://data/levels/ch2_market_gate.tres") as LevelData)
	level.player.health.setup(999, 0.0)
	level.player.health.grant_invulnerability(100000.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var caller: Enemy
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		if node.has_signal(&"calling") and (caller == null or (node as Enemy).global_position.x < caller.global_position.x):
			caller = node
	for node in runner.get_tree().get_nodes_in_group(&"enemies"):
		if node != caller:
			node.queue_free()
	var cable := runner.get_tree().get_nodes_in_group(LiveCable.GROUP).reduce(func(near: LiveCable, other: LiveCable) -> LiveCable:
		return other if absf(other.global_position.x - caller.global_position.x) < absf(near.global_position.x - caller.global_position.x) else near) as LiveCable
	caller.set_physics_process(false)
	caller.global_position.x = cable.global_position.x + 60.0
	level.player.teleport_to(Vector2(cable.global_position.x - 20.0, caller.global_position.y))
	level.camera.snap_to_target()
	var hinted := false
	for i in 40:
		await runner.get_tree().process_frame
		hinted = hinted or _hints(level).any(func(hint: Array) -> bool: return hint[0] == TextTraffic.Voice.OBJECT_HINT)
	check(hinted, "the cable explains itself while nobody speaks")
	const CHALLENGE := "區域挑戰：測試"
	EventBus.challenge_notice_requested.emit(CHALLENGE)
	caller.emit_signal(&"calling")
	var spoken := 0.0
	var beside := {}
	var most := 0
	var covering := 0.0
	var reported := false
	var waited := 0.0
	while waited < 14.0 and not (reported and not level.hud.toast_banner.is_showing()):
		await runner.get_tree().process_frame
		waited += runner.get_process_delta_time()
		var hints := _hints(level)
		most = maxi(most, hints.size())
		if level.bubbles().visible_count() > 0:
			spoken += runner.get_process_delta_time()
			for hint: Array in hints:
				if not TextTraffic.beside_speech(hint[0]):
					beside[hint[1]] = true
		var banner := level.hud.toast_banner
		if banner.is_speaking() and banner.modulate.a > 0.5:
			reported = reported or banner.shown_text() == CHALLENGE
			var world := banner.get_viewport().get_canvas_transform().affine_inverse() * Rect2(banner.position, banner.size)
			for body: Node in [level.player, caller]:
				covering = maxf(covering, world.intersection(body.prompt_obstacle_rect()).get_area())
	check(spoken > 1.0, "he says his line (%.1f s)" % spoken)
	check(beside.is_empty(), "no object hint and no challenge while he speaks (%s)" % [beside.keys()])
	check(most <= 1, "never more than one hint at a time (%d)" % most)
	check(reported, "the challenge is announced once it is quiet")
	check(covering <= 0.0, "the banner covers nobody (%.0f)" % covering)
	# 有人走到橫幅底下：橫幅讓開。
	level.hud.show_toast("測試公告")
	await runner.get_tree().process_frame
	var banner := level.hud.toast_banner
	var under := banner.get_viewport().get_canvas_transform().affine_inverse() * (banner.position + banner.size * 0.5)
	caller.global_position = under + Vector2(0.0, caller.data.body_size.y - 6.0)
	await runner.get_tree().create_timer(0.8).timeout
	var world := banner.get_viewport().get_canvas_transform().affine_inverse() * Rect2(banner.position, banner.size)
	check(banner.is_speaking() and not world.intersects(caller.prompt_obstacle_rect()), "a banner moves off somebody's head (%s, %s)" % [world, caller.prompt_obstacle_rect()])
	Story.auto_skip = skipping
	await end_level(level)


## 換區時舊的 HUD 已經離開場景樹但還活著：不再接收公告，也不計算位置；放回來後照常。
func _test_notices_stop_outside_tree() -> void:
	var level := await start_level(PropsSuite.level_data())
	var hud := level.hud
	var parent := hud.get_parent()
	EventBus.challenge_notice_requested.emit("排隊中的挑戰")
	check(not hud._notices.is_empty(), "a challenge waits in the queue")
	parent.remove_child(hud)
	EventBus.toast_requested.emit("離開後的公告")
	EventBus.challenge_notice_requested.emit("離開後的挑戰")
	check(hud._notices.is_empty() and hud.toast_banner.shown_text() != "離開後的公告", "a HUD outside the tree drops its queue and hears no notices")
	parent.add_child(hud)
	EventBus.toast_requested.emit("回來後的公告")
	check(hud.toast_banner.shown_text() == "回來後的公告", "back in the tree it shows notices again")
	await end_level(level)


## 這一格看得到的提示：[種類, 字]。
func _hints(level: Level) -> Array:
	var out := []
	for prompt in PromptLayout.prompts():
		if prompt.voice != TextTraffic.Voice.NONE and prompt.is_showing() and prompt.display_alpha() >= ScreenCensus.VISIBLE_ALPHA:
			out.append([prompt.kind(), prompt.shown_text()])
	var banner := level.hud.toast_banner
	if banner.modulate.a >= ScreenCensus.VISIBLE_ALPHA:
		out.append([banner.voice, banner.shown_text()])
	return out
