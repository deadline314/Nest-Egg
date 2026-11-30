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
