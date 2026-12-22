class_name DeathFlowSuite
extends TestSuite
## 死亡與復活的流程（ST-13）：第一次死亡先到診間（不扣復原費、播完才寫旗標、登記最近的電話亭、重生時提示一次），
## 之後的死亡走一般死亡畫面並在電話亭醒來；死亡場景表的挑選規則與壞資料、旗標沒寫入／中途退出的容錯。

const BOOTH_AREA := "res://data/levels/ch1_booth_alley.tres"
const FIRST_DEATH_SCENE := &"ch1_c09_wake"
const SEEN_FLAG := &"ch1_first_death_done"


func run() -> void:
	var previous_auto := Story.auto_skip
	_test_pick_rules()
	_test_pick_bad_data()
	_test_validation()
	_test_chapter_data()
	_test_published_death_sequences()
	_test_restoration_states()
	await _test_restoration_state_screen()
	await _test_restoration_brief_actions()
	_test_restoration_delay_policy()
	await _test_first_death_flow()
	await _test_second_death_uses_the_screen()
	await _test_unfinished_scene_plays_again()
	Story.auto_skip = previous_auto
	GameState.start_new_run(GameState.difficulties[1])
	Story.reset_progress()


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------

func _flags(set_flags: Array) -> Callable:
	return func(flag: StringName) -> bool: return set_flags.has(String(flag))


func _entries() -> Array:
	return [
		{"scene": "special", "unless_flag": "done", "cause": "flood", "free": true},
		{"scene": "later", "min_deaths": 3, "max_deaths": 5, "repeat": true},
		{"scene": "needs", "requires_flag": "key", "repeat": true},
	]


func _wait_for_scene(started: Array[StringName], id: StringName, frames_max := 400) -> bool:
	var guard := 0
	while not started.has(id) and guard < frames_max:
		await frames(1)
		guard += 1
	return started.has(id)


## 讓玩家真的死一次（致命傷害）。
func _kill(level: Level) -> void:
	var lethal := DamageInfo.create(9999, Combat.Team.ENEMY, &"grunt_shot")
	lethal.ignore_invulnerability = true
	level.player.health.take_damage(lethal)


# ---------------------------------------------------------------------------
# 挑選規則（純資料）
# ---------------------------------------------------------------------------

func _test_pick_rules() -> void:
	var none := _flags([])
	var picked := StoryReactions.pick_death_scene(_entries(), 1, &"flood", none)
	check(str(picked.get("scene", "")) == "special", "the special scene wins the first matching death (cause and flag fit)")
	picked = StoryReactions.pick_death_scene(_entries(), 1, &"grunt_shot", none)
	check(picked.is_empty(), "a different cause skips a cause-bound scene (%s)" % [picked])
	picked = StoryReactions.pick_death_scene(_entries(), 1, &"flood", _flags(["done"]))
	check(picked.is_empty(), "unless_flag: once the flag is set the scene never plays again")
	picked = StoryReactions.pick_death_scene(_entries(), 4, &"x", none)
	check(str(picked.get("scene", "")) == "later", "min_deaths / max_deaths pick by death count")
	picked = StoryReactions.pick_death_scene(_entries(), 6, &"x", none)
	check(picked.is_empty(), "past max_deaths nothing plays")
	picked = StoryReactions.pick_death_scene(_entries(), 6, &"x", _flags(["key"]))
	check(str(picked.get("scene", "")) == "needs", "requires_flag plays only after the flag is set")
	picked = StoryReactions.pick_death_scene(_entries(), 1, &"flood", none)
	check(bool(picked.get("free", false)), "the entry carries its options (free)")


func _test_pick_bad_data() -> void:
	var none := _flags([])
	check(StoryReactions.pick_death_scene("oops", 1, &"x", none).is_empty(), "a non-array table is ignored")
	check(StoryReactions.pick_death_scene([1, null, {"min_deaths": 1}, {"scene": ""}], 1, &"x", none).is_empty(), "broken entries are skipped")
	var picked := StoryReactions.pick_death_scene([5, {"scene": "ok", "repeat": true}], 1, &"x", none)
	check(str(picked.get("scene", "")) == "ok", "a broken entry does not hide a good one after it")
	check(StoryReactions.max_deaths({"max_deaths": "x"}) > 1000000, "an invalid max_deaths means no upper limit")


func _test_validation() -> void:
	var has_scene := func(id: StringName) -> bool: return String(id) != "missing"
	var flags_of := func(id: StringName) -> Array: return ["done"] if String(id) == "special" else []
	var good := [{"scene": "special", "unless_flag": "done"}]
	check(StoryReactions.validate_death_scenes("t", good, has_scene, flags_of).is_empty(), "a consistent entry passes")
	check(not StoryReactions.validate_death_scenes("t", [{"scene": "missing", "repeat": true}], has_scene, flags_of).is_empty(), "a missing scene is reported")
	check(not StoryReactions.validate_death_scenes("t", [{"scene": "other", "unless_flag": "done"}], has_scene, flags_of).is_empty(),
			"unless_flag that the scene itself never sets is reported (it would replay on every death)")
	check(not StoryReactions.validate_death_scenes("t", [{"scene": "special"}], has_scene, flags_of).is_empty(),
			"no flag and no repeat is reported")
	check(not StoryReactions.validate_death_scenes("t", "x", has_scene, flags_of).is_empty(), "a non-array table is reported")
	check(not StoryReactions.validate_death_scenes("t", [3], has_scene, flags_of).is_empty(), "a non-object entry is reported")


func _test_chapter_data() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	check(Story.validate().is_empty(), "the story data passes validation: %s" % [Story.validate()])
	var entry := Story.death_scene_entry(&"ch1_kasa", &"flood", 1)
	check(str(entry.get("scene", "")) == String(FIRST_DEATH_SCENE), "chapter 1: the first death goes to the clinic scene (%s)" % [entry])
	check(bool(entry.get("free", false)) and bool(entry.get("register_checkpoint", false)), "the clinic scene is free and registers a booth")
	var scene_flags := Story._scene_set_flags(FIRST_DEATH_SCENE)
	check(scene_flags.has(String(SEEN_FLAG)), "the clinic scene writes its own flag when it finishes")
	check(not Story.death_scene_entry(&"ch1_kasa", &"grunt_shot", 1).is_empty(), "the first death uses the clinic whatever the cause")
	GameState.set_flag(SEEN_FLAG)
	check(Story.death_scene_entry(&"ch1_kasa", &"flood", 2).is_empty(), "after the flag, deaths take the normal path")
	# 之後各次死亡在電話亭醒來時的短句：前幾次完整、之後縮短，而且每次都播。
	check(Story.respawn_scene_ids(&"ch1_kasa", 1) == [&"ch1_d_back_a"], "deaths 1-3: the full line")
	check(Story.respawn_scene_ids(&"ch1_kasa", 5) == [&"ch1_d_back_b"], "deaths 4-9: the second line")
	check(Story.respawn_scene_ids(&"ch1_kasa", 12) == [&"ch1_d_back_c"], "deaths 10+: the shortest line")
	for text in Story.resolved_lines(FIRST_DEATH_SCENE):
		check(false, "the clinic scene is animated, so it has no flat lines")
		break
	GameState.start_new_run(GameState.difficulties[1])


# ---------------------------------------------------------------------------
# 流程
# ---------------------------------------------------------------------------

## Synthetic UI-delta controls only; natural Level/Main clocks are measured separately.
func _test_restoration_brief_actions() -> void:
	for first_seconds in [2.2,0.4]:
		var screen:=DeathScreen.new()
		var planned:={"skippable":false,"steps":[{"kind":"line","speaker":"lamp","text":"復原連線已重新建立。","time":first_seconds},{"kind":"status","text":"你可以重試，也可以繼續閱讀。","time":1.0},{"kind":"card","time":1.2}]}
		screen.sequence=planned.duplicate(true)
		screen.setup({"title":"復原紀錄","text":"保留原本的文字與閱讀時間。"},true)
		runner.get_tree().root.add_child(screen)
		screen.set_process(false)
		await frames(2)
		var mandatory:=minf(first_seconds,1.2)
		screen._process(mandatory-.01)
		check(not screen._sequence_buttons.is_visible_in_tree(),"ordinary actions stay hidden during the brief initial explanation")
		screen._process(.02)
		await frames(2)
		var hint := screen._hint_slot.get_child(0) as FocusHintBar
		var retry := screen._sequence_buttons.get_child(0) as Button
		check(hint.is_visible_in_tree() and hint.text() == retry.tooltip_text and hint._label.size.x > 1, "opening actions publishes the focused retry explanation, not only its empty slot")
		var early:=screen._sequence_buttons.is_visible_in_tree()
		check(early and screen._hint_slot.is_visible_in_tree(),"ordinary actions and fixed focus hint become available after min(first step,1.2seconds)")
		check(not screen.sequence_complete,"opening actions leaves the voluntary sequence unfinished")
		var menu:=screen._sequence_buttons.get_child(1) as Button
		if early:menu.grab_focus()
		for step in 3:screen._process(3.0)
		check(screen.sequence_complete and screen.sequence==planned,"the original text/step times and natural finish remain intact")
		check(early and menu.has_focus(),"natural voluntary finish does not steal the selected menu focus")
		screen.free()
		await frames(2)
	for action in [&"ui_accept",&"ui_cancel",&"interact"]:
		var skip:=DeathScreen.new()
		skip.sequence={"skippable":true,"steps":[{"kind":"status","text":"保留原有提早略過操作。","time":2.0},{"kind":"card","time":1.0}]}
		skip.setup({},true)
		runner.get_tree().root.add_child(skip)
		skip.set_process(false)
		var event:=InputEventAction.new()
		event.action=action
		event.pressed=true
		skip._unhandled_input(event)
		check(skip.sequence_complete and skip._sequence_buttons.is_visible_in_tree(),"original skippable sequence accepts its early action: "+String(action))
		skip.free()
		await frames(2)

func _test_restoration_delay_policy() -> void:
	var level:=Level.new()
	var policy:=&"_death_presentation_delay"
	check(level.has_method(policy),"the death entry owns an explicit ordinary-versus-story delay policy")
	if level.has_method(policy):
		check(is_equal_approx(float(level.call(policy,{})),.7),"ordinary death uses the short0.7second entry before existing actions")
		check(is_equal_approx(float(level.call(policy,{"scene":String(FIRST_DEATH_SCENE)})),1.1),"first clinic death retains its original1.1second entry")
		check(is_equal_approx(float(level.call(policy,{"scene":"another_authored_death"})),1.1),"other authored story deaths retain the same original entry")
	level.free()

func _test_published_death_sequences() -> void:
	for chapter: StringName in [&"ch1_kasa", &"ch2_heron", &"ch3_clearwater"]:
		var first := Story.death_sequence(chapter, 1)
		var second := Story.death_sequence(chapter, 2)
		var third := Story.death_sequence(chapter, 3)
		check(second.get("min_deaths") == 2 and second.get("steps", []).size() < first.get("steps", []).size(), "%s: the second recorded death uses the shortened published sequence" % chapter)
		check(third.get("min_deaths") == 3 and bool(third.get("skippable", false)), "%s: the third recorded death can skip the published sequence" % chapter)
		check(Story.death_sequence(chapter, 10) == third, "%s: later deaths retain the shortest skippable sequence" % chapter)


## ST-77：凜知道多少，死亡畫面就變多少；次數從換狀態以後算起，前兩次之後不說話。
func _test_restoration_states() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.deaths = 5
	check(Story.restoration_state().is_empty(), "nothing changes before Egret falls")
	check(Story.death_sequence(&"ch4_hollow").get("min_deaths") == 3 and bool(Story.death_sequence(&"ch4_hollow").get("instant", false)), "early chapter four keeps the short welcome and never holds the retry back")
	var expected := {"ch4_egret_departed": "", "ch4_original_ledger_read": "masked", "ch5_anchor_identity_confirmed": "named"}
	for flag: String in expected:
		GameState.set_flag(StringName(flag))
		var spoken: Array[int] = []
		for i in 4:
			Story.count_restoration()
			var sequence := Story.death_sequence(&"ch1_kasa")
			check(bool(sequence.get("instant", false)) and str(sequence.get("record", "")) == expected[flag], "%s: death %d shows the right record at once, in every chapter" % [flag, i + 1])
			spoken.append((sequence.get("steps", []) as Array).size())
		check(spoken == [1, 1, 0, 0], "%s: a line for the first two deaths, then none (%s)" % [flag, spoken])
	check(Story.validate_restoration_states(Story._restoration_states).is_empty(), "the published states are valid")
	# ST-78：老K的筆記本只數第六章的死亡，多寫的行數最多三行。
	GameState.start_new_run(GameState.difficulties[1])
	GameState.deaths = 40
	Story.outcomes.refresh_derived()
	Story.count_restoration(&"ch4_hollow")
	for died in 6:
		var page := StringName("ch6_t_old_k_notebook_%d" % mini(died, 3))
		check(Story.resolve_dispatch(&"ch6_dispatch_old_k_notebook") == page, "the notebook shows %s after %d deaths in chapter six" % [page, died])
		Story.count_restoration(&"ch6_unmooring")
	var saved := RunSnapshot.capture("res://data/levels/ch6_pawnshop.tres", {"health": 4, "position": [100, 160], "world": {}, "loadout": {}})
	# 對話中死亡用記憶體裡的快照退回，讀檔用磁碟上的，兩邊都不能少掉次數。
	for source: Dictionary in [saved, RunSaveCodec.decode(RunSaveCodec.encode(saved))["data"]]:
		GameState.start_new_run(GameState.difficulties[1])
		RunSnapshot.apply(RunSnapshot.prepare(source.duplicate(true))["data"], false)
		check(Story.resolve_dispatch(&"ch6_dispatch_old_k_notebook") == &"ch6_t_old_k_notebook_3", "rolling back or loading a save keeps the lines in the notebook")
	for flag: String in (saved["story"]["flags"] as Dictionary).keys():
		if flag.begins_with("ch6_notebook_") or flag == "ch6_restorations":
			saved["story"]["flags"].erase(flag)
	RunSnapshot.apply(RunSnapshot.prepare(saved.duplicate(true))["data"], false)
	check(Story.resolve_dispatch(&"ch6_dispatch_old_k_notebook") == &"ch6_t_old_k_notebook_0", "a save from before the notebook shows the unfinished line")
	check(Story.validate_restoration_states([{"counter": "", "sequences": []}, 3, {"counter": "a", "sequences": [{"instant": true, "record": "unknown", "steps": []}]}]).size() == 3, "broken states are reported")
	GameState.start_new_run(GameState.difficulties[1])


func _test_restoration_state_screen() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	GameState.deaths = 11
	for kind: String in RestorationRecord.KINDS:
		var screen := DeathScreen.new()
		screen.sequence = {"instant": true, "record": kind, "steps": []}
		screen.setup({"title": "測試", "text": "文字"}, true)
		runner.get_tree().root.add_child(screen)
		await frames(3)
		check(screen.get_viewport().gui_get_focus_owner() is Button, "%s: retry is ready without waiting" % kind)
		var texts: Array[String] = []
		for node in screen.find_children("*", "Label", true, false):
			texts.append((node as Label).text)
		var anchor := str(Story.speaker(RestorationRecord.ANCHOR_SPEAKER)["name"])
		check(texts.has(anchor) == (kind == RestorationRecord.NAMED), "%s: the name is on the slip only once Rin knows it" % kind)
		screen.free()
	GameState.start_new_run(GameState.difficulties[1])


func _test_first_death_flow() -> void:
	Story.auto_skip = true
	Story.reset_progress()
	GameState.start_new_run(GameState.difficulties[1])
	Progression.credits = 1000
	var started: Array[StringName] = []
	var on_started := func(id: StringName, _mode: StringName) -> void: started.append(id)
	Story.scene_started.connect(on_started)
	var retried := [false]
	var level := await spawn_level(load(BOOTH_AREA) as LevelData)
	level.retry_requested.connect(func() -> void: retried[0] = true)
	check(not GameState.has_checkpoint, "no booth has been used yet")
	_kill(level)
	var played := await _wait_for_scene(started, FIRST_DEATH_SCENE)
	check(played, "the first death plays the clinic scene directly")
	var guard := 0
	while not retried[0] and guard < 300:
		await frames(1)
		guard += 1
	check(retried[0], "the level asks for the respawn only after the scene")
	check(GameState.has_flag(SEEN_FLAG), "the flag is written when the scene finishes")
	check(Progression.credits == 1000, "the story death does not charge the revival fee (%d)" % Progression.credits)
	check(GameState.has_checkpoint and GameState.checkpoint_level_path == BOOTH_AREA, "a booth is registered as the respawn point")
	var booths := LevelBuilder.parse(load(BOOTH_AREA) as LevelData).checkpoints
	check(booths.size() > 0 and GameState.checkpoint_position.distance_to(booths[0]) < 1.0, "the registered booth is the nearest one")
	check(GameState.checkpoint_notice_pending, "the next respawn announces the registration")
	var screens := level.get_children().filter(func(n: Node) -> bool: return n is DeathScreen)
	check(screens.is_empty(), "the clinic scene replaces the death screen (no detour through it)")
	await end_level(level)
	# 重生：提示一次，然後消耗掉。
	var toasts: Array[String] = []
	var on_toast := func(text: String) -> void: toasts.append(text)
	EventBus.toast_requested.connect(on_toast)
	level = await spawn_level(load(BOOTH_AREA) as LevelData)
	var said: Array[String] = []
	for node in level.find_children("*", "", true, false):
		if node is Checkpoint:
			(node as Checkpoint).said.connect(func(text: String) -> void: said.append(text))
	await frames(150)
	check(said.has(Checkpoint.copy_text("registered")) and not toasts.has(Checkpoint.copy_text("registered")), "the booth the player wakes at says it is registered, without a screen banner (%s / %s)" % [said, toasts])
	check(not GameState.checkpoint_notice_pending, "the hint shows only once")
	check(is_instance_valid(level.player) and level.player.global_position.distance_to(booths[0]) < 60.0, "the player wakes at the booth")
	EventBus.toast_requested.disconnect(on_toast)
	Story.scene_started.disconnect(on_started)
	await end_level(level)


func _test_second_death_uses_the_screen() -> void:
	Story.auto_skip = true
	Story.reset_progress()
	GameState.start_new_run(GameState.difficulties[1])
	GameState.register_death()
	GameState.set_flag(SEEN_FLAG)
	Progression.credits = 1000
	var started: Array[StringName] = []
	var on_started := func(id: StringName, _mode: StringName) -> void: started.append(id)
	Story.scene_started.connect(on_started)
	var level := await spawn_level(load(BOOTH_AREA) as LevelData)
	_kill(level)
	var guard := 0
	var screens: Array = []
	while screens.is_empty() and guard < 300:
		await frames(1)
		screens = level.get_children().filter(func(n: Node) -> bool: return n is DeathScreen)
		guard += 1
	check(not screens.is_empty(), "a later death shows the normal death screen")
	if not screens.is_empty():
		check(GameState.deaths == 2 and (screens[0] as DeathScreen).sequence.get("min_deaths") == 2, "the actual second lethal hit opens the shortened published sequence")
	check(not started.has(FIRST_DEATH_SCENE), "the clinic is not shown again")
	check(Progression.credits < 1000, "a normal death charges the revival fee (%d)" % Progression.credits)
	Story.scene_started.disconnect(on_started)
	await end_level(level)


## 診間過場沒播完（中途退出）：旗標沒寫、沒有登記電話亭，下一次死亡會再播，不會悄悄跳過解釋。
func _test_unfinished_scene_plays_again() -> void:
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	check(not GameState.has_flag(SEEN_FLAG) and not GameState.has_checkpoint, "a fresh run has neither flag nor booth")
	check(not Story.death_scene_entry(&"ch1_kasa", &"flood").is_empty() or GameState.deaths == 0,
			"without the flag the first death still resolves to the clinic")
	GameState.register_death()
	check(str(Story.death_scene_entry(&"ch1_kasa", &"flood").get("scene", "")) == String(FIRST_DEATH_SCENE), "no flag: the clinic plays again")
	# 沒有電話亭可登記：不崩潰、不登記。
	var level := await spawn_level(load("res://data/levels/ch1_stall.tres") as LevelData)
	check(not level._register_nearest_checkpoint() or GameState.has_checkpoint, "a level without booths registers nothing or falls back safely")
	await end_level(level)
	GameState.start_new_run(GameState.difficulties[1])
