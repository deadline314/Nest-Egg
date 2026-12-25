class_name CutsceneSuite
extends TestSuite
## 過場動畫系統（NE-38）：資料檢查、所有步驟播放、跳過、損毀資料容錯、暫停還原、與 Story 整合。
## 故意損毀的演出 id 含 test_bad_cutscene，執行器會忽略它們的錯誤輸出。

const GOOD_SCENE := {
	"mode": "animated",
	"steps": [
		{"do": "scene", "id": "test_room", "fade": 0.1},
		{"do": "letterbox", "on": true, "time": 0.1, "wait": true},
		{"do": "camera", "pos": [300, 170], "zoom": 1.1, "time": 0.2, "wait": true},
		{"do": "actor", "id": "rin", "kind": "rin", "pos": [120, 290], "weapon": "rifle", "pose": "idle"},
		{"do": "actor", "id": "k", "portrait": "res://art/portraits/old_k.png", "pos": [260, 290], "facing": -1},
		{"do": "move", "id": "rin", "to": [200, 290], "time": 0.2, "pose": "walk", "wait": true},
		{"do": "face", "id": "rin", "dir": -1},
		{"do": "pose", "id": "rin", "pose": "squat"},
		{"do": "say", "speaker": "rin", "text": "多少。", "auto": 0.05},
		{"do": "say", "speaker": "old_k", "text": "你鞋帶散了。", "style": "whisper", "auto": 0.05},
		{"do": "fx", "kind": "shake", "strength": 3, "time": 0.1},
		{"do": "fx", "kind": "flash", "time": 0.1},
		{"do": "fx", "kind": "noise", "time": 0.1},
		{"do": "fx", "kind": "tint", "color": "#ff0033", "alpha": 0.2, "time": 0.1},
		{"do": "sfx", "id": "ui_confirm"},
		{"do": "narrate", "lines": ["凌晨 3 點 12 分起暫停降雨"], "time": 0.1},
		{"do": "title", "text": "第一章　雨夜", "sub": "沉港市", "time": 0.1},
		{"do": "remove", "id": "k"},
		{"do": "wait", "time": 0.1},
		{"do": "fade", "to": 1.0, "time": 0.1},
	],
}

var _finished_ids: Array[StringName] = []
## 演出結束時已執行的步驟數（播放器結束後就釋放了，所以在結束訊號裡記下來）。
var _steps_done: Dictionary[StringName, int] = {}


func run() -> void:
	await preload("res://tests/helpers/gameplay_lock_owner_checks.gd").run(self)
	await preload("res://tests/helpers/stage_rain_checks.gd").run(self)
	await preload("res://tests/helpers/opening_film_checks.gd").run(self)
	await preload("res://tests/helpers/walk_to_checks.gd").run(self)
	preload("res://tests/helpers/story_contract_catalog_checks.gd").run(self)
	preload("res://tests/helpers/story_contract_io_checks.gd").run(self)
	preload("res://tests/helpers/story_contract_migration_checks.gd").run(self)
	await preload("res://tests/helpers/story_contract_lifetime_checks.gd").run(self)
	preload("res://tests/helpers/story_contract_passive_context_checks.gd").run(self)
	await preload("res://tests/helpers/stage_move_clock_checks.gd").run(self)
	await preload("res://tests/helpers/seated_move_checks.gd").run(self)
	await preload("res://tests/helpers/seated_move_checks.gd").dispatch(self)
	await preload("res://tests/helpers/seated_move_checks.gd").stuck(self)
	preload("res://tests/helpers/world_prop_action_checks.gd").run(self)
	preload("res://tests/helpers/world_paper_reach_checks.gd").run(self)
	preload("res://tests/helpers/world_wheel_reach_checks.gd").run(self)
	preload("res://tests/helpers/world_support_reach_checks.gd").run(self)
	preload("res://tests/helpers/world_place_reach_checks.gd").run(self)
	preload("res://tests/helpers/stage_grip_rotation_checks.gd").run(self)
	preload("res://tests/helpers/stage_part_binding_checks.gd").run(self)
	preload("res://tests/helpers/meal_world_state_checks.gd").run(self)
	await preload("res://tests/helpers/meal_choreography_checks.gd").run(self)
	preload("res://tests/helpers/cutscene_prop_action_checks.gd").run(self)
	await preload("res://tests/helpers/reach_completion_checks.gd").run(self)
	await preload("res://tests/helpers/kitchen_choreography_checks.gd").run(self)
	await _test_pawnshop_towel_contact()
	_test_paid_choice_lists_balance()
	await _test_bed_payment_checks_credits_first()
	await preload("res://tests/helpers/s13_transport_checks.gd").run(self)
	preload("res://tests/helpers/stage_prop_parent_checks.gd").run(self)
	preload("res://tests/helpers/stage_prop_hold_checks.gd").run(self)
	preload("res://tests/helpers/stage_prop_binding_checks.gd").run(self)
	preload("res://tests/helpers/stage_sprite_geometry_checks.gd").run(self)
	preload("res://tests/helpers/cutscene_reach_checks.gd").run(self)
	await preload("res://tests/helpers/dialogue_trigger_edge_checks.gd").run(self)
	preload("res://tests/helpers/dialogue_trigger_edge_checks.gd").check_following_radio(self)
	preload("res://tests/helpers/stage_prop_state_checks.gd").run(self)
	preload("res://tests/helpers/stage_drip_checks.gd").run(self)
	preload("res://tests/helpers/story_batch_preflight_checks.gd").run(self)
	await _test_entrance_during_reveal()
	await preload("res://tests/helpers/cut_entrance_checks.gd").run(self)
	_test_story_condition_boundary()
	_test_story_fact_boundary()
	_test_story_derived_boundary()
	await _test_story_features()
	await _test_story_custody()
	await _test_story_runtime()
	_test_result_payload_validation()
	_test_checker()
	await _test_seat_contacts()
	await _test_umbrella_handling()
	_test_held_prop_sizes()
	_test_turned_away_lines()
	await _test_accessories_stay_on()
	_test_stages()
	await _test_initial_stage_fade()
	await _test_gallery_initial_stage_fade()
	await _test_play_all_steps()
	await _test_narration_is_read_not_shouted()
	await _test_camera_steps_closer_and_back()
	await _test_skip()
	await _test_broken_data()
	await _test_missing_stage()
	await _test_pause_restored()
	await _test_story_integration()
	await _test_overlay_and_layers()
	await _test_stand_up_returns_to_the_floor()
	_test_walk_matches_stage_motion()
	_test_stage_lighting_is_independent()
	await _test_lock_lifecycle()
	await _test_gameplay_input_lock()
	await _test_skip_covered_transition()
	await _test_framing_lifecycle()
	await _test_choice_panel_layout()
	await _test_resumed_boss_cancel()
	await _test_saved_arena_initialization()
	_test_real_data()
	await preload("res://tests/helpers/resume_physics_scope_checks.gd").run(self)
	await preload("res://tests/helpers/grain_accessibility_checks.gd").run(self)


func _test_pawnshop_towel_contact() -> void:
	var settle: Dictionary = Story.audit_data()["scenes"]["ch2_t_s01_settle"]
	var authored: Array = Story.without_first_time(settle)["steps"]
	var said := func(steps: Array) -> int: return steps.filter(func(step: Dictionary) -> bool: return step.get("do") == "say").size()
	check(said.call(settle["steps"]) == said.call(authored) + 3 and authored[-1] == settle["steps"][-1],
			"Rin asks about his wet trousers only the first time; the money and the choice stay the same (ST-97)")
	var reach := authored.find_custom(func(step: Dictionary) -> bool:
		return step.get("do") == "reach" and step.get("id") == "k" and step.get("prop") == "towel")
	var push := authored.find_custom(func(step: Dictionary) -> bool:
		return step.get("do") == "prop_move" and step.get("id") == "towel")
	check(reach >= 0 and push > reach, "the settlement defines Old K's towel reach followed by the push")
	if reach < 0 or push <= reach:
		return
	var steps := authored.slice(0, push + 1)
	var point := Vector2(steps[reach]["to"][0], steps[reach]["to"][1])
	steps.append({"do": "wait", "time": 0.3})
	var player := CutscenePlayer.new()
	runner.get_tree().root.add_child(player)
	player.play(&"ch2_t_s01_settle", {"steps": steps})
	var sampled := 0
	var worst := 0.0
	var binding: StagePropBinding
	for _frame in 240:
		await frames(1)
		# Match the rendered prop and contact after the actor and stage finish processing.
		await runner.get_tree().create_timer(0.0, true, false, true).timeout
		if not is_instance_valid(player):
			break
		if player.steps_run < push:
			continue
		var actor: CutsceneActor = player._actors[&"k"]
		if binding == null:
			binding = StagePropBinding.new(player._stage.prop_node("towel"), point)
		var parent := actor.get_parent() as Node2D
		var target := parent.to_global(binding.stage_point(parent))
		worst = maxf(worst, target.distance_to(actor.hand_contact_global(&"front")))
		sampled += 1
		if player.steps_run > push:
			break
	check(sampled > 5 and worst < 2.0,
			"Old K keeps his palm on the towel through the entire push (%.2f px, %d samples)" % [worst, sampled])
	if is_instance_valid(player):
		player.cancel()
	await frames(1)


## A malformed result must not be silently filtered after a real payment.
func _test_result_payload_validation() -> void:
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_defaults := GameState.flag_defaults.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_progress := Progression.snapshot()
	const ID := "test_bad_cutscene_result_payload"
	const PAID := {"kind": "transaction", "id": "ch1.revival_meal.paid"}
	GameState.flag_defaults["test_result_payload_done"] = false
	GameState.flag_defaults["test_result_payload_count"] = 0
	var cases: Array[Dictionary] = [
		{"label": "results object", "scene": {"results": {"unexpected": true}, "set_flags": ["test_result_payload_done"]}},
		{"label": "results scalar", "scene": {"results": 7, "set_flags": ["test_result_payload_done"]}},
		{"label": "scalar entry", "scene": {"results": [PAID, 7]}},
		{"label": "null entry", "scene": {"results": [PAID, null]}},
		{"label": "array entry", "scene": {"results": [PAID, []]}},
		{"label": "array flag", "scene": {"results": [PAID, {"kind": "flag", "id": "test_result_payload_done", "value": []}]}},
		{"label": "null flag", "scene": {"results": [PAID, {"kind": "flag", "id": "test_result_payload_done", "value": null}]}},
		{"label": "wrong boolean type", "scene": {"results": [PAID, {"kind": "flag", "id": "test_result_payload_done", "value": "yes"}]}},
		{"label": "wrong integer type", "scene": {"results": [PAID, {"kind": "flag", "id": "test_result_payload_count", "value": true}]}},
		{"label": "empty result id", "scene": {"results": [PAID, {"kind": "flag", "id": ""}]}},
		{"label": "numeric result id", "scene": {"results": [PAID, {"kind": "flag", "id": 123}]}},
		{"label": "set_flags scalar", "scene": {"results": [PAID], "set_flags": "not-a-list"}},
		{"label": "empty set_flags id", "scene": {"results": [PAID], "set_flags": [""]}},
		{"label": "numeric set_flags id", "scene": {"results": [PAID], "set_flags": [123]}},
		{"label": "set_flags integer default", "scene": {"results": [PAID], "set_flags": ["test_result_payload_count"]}},
	]
	for entry in cases:
		Progression.reset_run()
		Progression.add_credits(400)
		check(Progression.apply_story_transaction(Story.outcomes.transaction(&"ch1.revival_meal.order")).get("applied", false), "payload fixture establishes a real open bill")
		GameState.world_flags = previous_flags.duplicate(true)
		Story._scenes[ID] = entry["scene"]
		var before := var_to_bytes([GameState.world_flags, StoryItems.snapshot(), Progression.snapshot()])
		var problems := Story.outcomes.validate_scene(ID, entry["scene"], Story.has_scene)
		check(not problems.is_empty(), "malformed %s is reported during content validation" % entry["label"])
		var applied := Story._apply_scene_results(StringName(ID))
		check(not applied["ok"] and str(applied.get("where", "")).contains(ID), "malformed %s is refused before commit with its scene location" % entry["label"])
		check(before == var_to_bytes([GameState.world_flags, StoryItems.snapshot(), Progression.snapshot()]), "malformed %s preserves money, receipts, items and flags exactly" % entry["label"])
	# A valid real payment still writes its receipt and all supported scalar types.
	Progression.reset_run()
	Progression.add_credits(400)
	Progression.apply_story_transaction(Story.outcomes.transaction(&"ch1.revival_meal.order"))
	GameState.world_flags = previous_flags.duplicate(true)
	Story._scenes[ID] = {"results": [PAID, {"kind": "flag", "id": "test_result_payload_done"}, {"kind": "flag", "id": "test_result_payload_count", "value": 2.0}]}
	check(Story.outcomes.validate_scene(ID, Story._scenes[ID], Story.has_scene).is_empty(), "valid boolean and JSON integer-compatible values pass content validation")
	check(Story._apply_scene_results(StringName(ID))["ok"] and Progression.credits == 200 and GameState.has_flag(&"test_result_payload_done") and GameState.get_flag(&"test_result_payload_count") == 2.0, "valid payment, receipt and typed results still commit")
	Story._scenes.erase(ID)
	GameState.flag_defaults = previous_defaults
	GameState.world_flags = previous_flags
	StoryItems.restore(previous_items)
	Progression.restore(previous_progress)


func _test_saved_arena_initialization() -> void:
	Story.auto_skip = true
	var data := (load("res://data/levels/level_01.tres") as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.boss_scene = &""
	data.show_chapter_card = false
	var original := await start_level(data)
	original._start_boss_fight()
	# The boss delay runs on simulation time, which can lag wall time on a loaded runner.
	var spawn_timeout := runner.get_tree().create_timer(Level.BOSS_SPAWN_DELAY + 1.0)
	while not original._boss_spawned and spawn_timeout.time_left > 0.0:
		await runner.get_tree().process_frame
	check(original._arena_triggered and original._boss_spawned and original.camera != null, "normal new arena initializes camera before boss lock and spawn")
	var runtime := original.run_snapshot()
	var boss_resource: String = original._layout.boss_spawn["resource"].resource_path
	await end_level(original)
	var restored := Level.new()
	restored.configure(data)
	restored.configure_resume(runtime)
	runner.get_tree().root.add_child(restored)
	await frames(4)
	check(restored._arena_triggered and restored._boss_spawned and restored.camera != null, "saved active arena restores lock only after camera ready")
	var bosses := 0
	for entry: Dictionary in restored._capture_enemies():
		if entry["resource"] == boss_resource:
			bosses += 1
	check(bosses == 1, "saved active arena restores exactly its existing boss without spawning another")
	await end_level(restored)


func _test_resumed_boss_cancel() -> void:
	var scene := &"st22_resumed_boss"
	Story._scenes[String(scene)] = {"mode": "cinematic", "lines": [{"speaker": "rin", "text": "電影真正完成後才開始頭目戰。"}]}
	for cancel in [true, false]:
		GameState.start_new_run(GameState.difficulties[1])
		Story.auto_skip = false
		var data := (load("res://data/levels/level_01.tres") as LevelData).duplicate() as LevelData
		data.intro_scene = &""
		data.boss_scene = scene
		data.show_chapter_card = false
		var level := Level.new()
		level.configure(data)
		level.configure_resume({"arena": true, "boss_pending": true, "cinematic": String(scene), "loadout": {}, "world": {}, "position": [-1, -1]})
		runner.get_tree().root.add_child(level)
		for frame in 4:
			await runner.get_tree().process_frame
		check(Story.is_cinematic_active() and not level._boss_spawned, "actual boss_pending resume waits for its movie")
		if cancel:
			Story.reset_active_presentation(&"route")
		else:
			Story.skip_cinematic()
		for frame in 4:
			await runner.get_tree().process_frame
		check(level._boss_spawned == not cancel, "resumed boss completion gate: cancel=%s spawned=%s settled=%s" % [cancel, level._boss_spawned, level._resumed_presentation_settled])
		await end_level(level)
	Story._scenes.erase(String(scene))
	Story.auto_skip = true


func _test_framing_lifecycle() -> void:
	var reduced := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var first := Node.new()
	var second := Node.new()
	runner.add_child(first)
	runner.add_child(second)
	var first_token := Story.framing.acquire(first)
	Story.framing.acquire(second)
	check(Story.framing.scope_count() == 2 and is_equal_approx(Story.framing.amount, 1.0), "nested cinematic owners share one full framing scope")
	Story.framing.release(first_token)
	check(Story.framing.scope_count() == 1 and is_equal_approx(Story.framing.amount, 1.0), "out-of-order release keeps the remaining owner framed")
	second.queue_free()
	await frames(2)
	check(Story.framing.scope_count() == 0 and is_zero_approx(Story.framing.amount), "owner removal automatically restores framing")
	first.queue_free()
	var movie := _play(&"framing_choice", {"steps": [{"do": "choice", "text": "請選擇要走的方向。", "default": "stay", "options": [
		{"id": "stay", "text": "先留在這裡。", "set_flags": {"st22_cancel_default": true}}, {"id": "go", "text": "前往下一個房間。"}
	]}]}, 1.0)
	for i in 30:
		if movie.choice_active():
			break
		await frames(1)
	check(movie.choice_active() and Story.framing.scope_count() == 1, "real movie choice owns formal framing")
	var safe := Story.framing.safe_rect()
	check(safe.encloses(movie._choice.get_rect()), "choice buttons lie inside the actual cinematic safe rect")
	movie.cancel()
	await frames(2)
	check(not GameplayLock.is_locked() and Story.framing.scope_count() == 0, "cancelling a choice releases both input and framing")
	check(not _finished_ids.has(&"framing_choice"), "cancelled movie choice is not reported as completed")
	check(not GameState.has_flag(&"st22_cancel_default"), "cancellation does not apply a skipped choice default flag")
	var overlay := _play(&"framing_overlay", {"overlay": true, "steps": [{"do": "wait", "time": 10.0}]}, 1.0)
	await frames(2)
	check(Story.framing.scope_count() == 0 and is_zero_approx(Story.framing.amount), "ordinary overlay FX never acquires cinematic framing")
	overlay.cancel()
	await frames(2)
	Settings.set_reduce_ui_motion(reduced)


func _test_choice_panel_layout() -> void:
	var original_scale := Settings.get_ui_text_scale()
	Settings.set_ui_text_scale(1.2)
	var detail := "Keep the original receipt and return here after finding the second page."
	var option := "Compare the separately signed observation and retain the original in its envelope. "
	var options: Array[Dictionary] = []
	for index in 7:
		options.append({"id": "action_%d" % index, "text": option + str(index),
				"explanation": detail if index == 1 else "Review the previous entry."})
	var movie := _play(&"responsive_choice", {"overlay": true, "steps": [{
		"do": "choice", "text": "Which entry belongs with the original receipt?", "default": "action_0",
		"options": options,
	}]}, 1.0)
	for frame in 12:
		if movie.choice_active():
			break
		await frames(1)
	check(movie.choice_active(), "the real cutscene opens the choice at 120 percent text size")
	if movie.choice_active():
		var panel := movie._choice
		var safe := Rect2(32, 34, 460, 200)
		while Story.framing.is_processing():
			await frames(1)  # 上一段演出的遮幅還在收，會把這裡指定的範圍蓋掉
		panel.layout_safe_rect(safe)
		await frames(4)
		var first := panel.rows.get_child(0) as Button
		var second := panel.rows.get_child(1) as Button
		var last := panel.rows.get_child(6) as Button
		var height := panel.size.y
		check(safe.encloses(panel.get_rect()) and panel.size.x < safe.size.x * 0.6,
				"the whole compact plate fits an inset safe rect (%s in %s)" % [panel.get_rect(), safe])
		check((panel.get_theme_stylebox(&"panel") as StyleBoxTexture).modulate_color.a >= 0.9 and not movie._skip_hint.visible,
				"the choice sits on a nearly solid shade and contains the only skip hint")
		check(first.has_focus() and first.size.y > 22.0 and first.tooltip_text.is_empty(),
				"long options wrap while the first row remains keyboard-focused without a duplicate tooltip")
		second.mouse_entered.emit()
		check(panel._note.text == detail and second.has_focus(), "the pointer moves the one inverted row and its note together")
		first.grab_focus()
		check(panel._note.text == "Review the previous entry.", "returning to the first row restores its note")
		var key := InputEventKey.new()
		key.keycode = KEY_DOWN
		key.pressed = true
		runner.get_viewport().push_input(key)
		await frames(2)
		var key_release := key.duplicate() as InputEventKey
		key_release.pressed = false
		runner.get_viewport().push_input(key_release)
		check(second.has_focus() and panel._note.text == detail and is_equal_approx(panel.size.y, height),
				"keyboard focus updates the same note without shifting the plate")
		var dpad := InputEventJoypadButton.new()
		dpad.button_index = JOY_BUTTON_DPAD_DOWN
		for index in 5:
			dpad.pressed = true
			runner.get_viewport().push_input(dpad)
			dpad.pressed = false
			runner.get_viewport().push_input(dpad)
			await frames(1)
		check(last.has_focus() and panel._scroll.scroll_vertical > 0
				and panel._scroll.get_global_rect().encloses(last.get_global_rect()),
				"controller focus reveals the whole final row in an overflowing choice")
	movie.cancel()
	await frames(2)
	Settings.set_ui_text_scale(original_scale)


func _test_stage_lighting_is_independent() -> void:
	var old_fill := LightKit.character_fill
	var old_cap := LightKit.character_light_cap
	var old_ambient := LightKit.ambient_luma
	LightKit.character_fill = 4.0
	LightKit.character_light_cap = 0.5
	LightKit.ambient_luma = 0.05  # 環境光加補光留得出整盞燈的額度，上限才不會再被往下壓（NE-595）
	var actor := CutsceneActor.new()
	runner.add_child(actor)
	check(actor.setup(&"lighting_probe", "rin", "", 2.5, "rifle"), "stage lighting actor builds")
	actor.set_pose(&"sit")
	actor._process(1.0 / 60.0)
	check(is_equal_approx(actor.rig._fill, 1.0), "full-bright stage does not inherit dark-level fill")
	check(is_equal_approx(actor.rig._light_cap, LightKit.character_light_cap_for(1.0, 1.0)), "stage light cap uses its own canvas")
	var level_rig := CharacterRig.new()
	runner.add_child(level_rig)
	level_rig.position = Vector2(-9000.0, -9000.0)  # 離前面測試留下的燈遠一點
	check(level_rig.setup("rin"), "level lighting control builds")
	level_rig.animate(1.0 / 60.0, RigInput.new())
	check(is_equal_approx(level_rig._fill, 4.0) and is_equal_approx(level_rig._light_cap, 0.5), "level characters retain their level lighting")
	check(is_equal_approx(LightKit.character_fill, 4.0) and is_equal_approx(LightKit.character_light_cap, 0.5), "stage lighting leaves shared level state intact")
	actor.free()
	level_rig.free()
	LightKit.character_fill = old_fill
	LightKit.character_light_cap = old_cap
	LightKit.ambient_luma = old_ambient


func _test_walk_matches_stage_motion() -> void:
	for skin in ["rin", "old_k"]:
		for actor_scale in [1.0, 3.8, 4.2]:
			for direction in [1, -1]:
				var actor := CutsceneActor.new()
				runner.add_child(actor)
				actor.set_process(false)
				check(actor.setup(&"walk_test", skin, "", actor_scale, ""), "walking actor builds")
				actor.position = Vector2(575, 304)
				actor.face(direction)
				actor.set_pose(&"walk")
				actor._process(1.0 / 60.0)
				check(actor._input.velocity.is_zero_approx(), "spawning a walking actor does not create a teleport stride")
				var expected: float = 94.230769 * direction / actor_scale / actor.rig.body_scale()
				for frame in 30:
					actor.position.x += 94.230769 * direction / 60.0
					actor._process(1.0 / 60.0)
				check(absf(actor._input.velocity.x - expected) < 0.002, "stage speed and direction reach the leg solver at actor scale")
				actor._process(1.0 / 60.0)
				check(actor._input.velocity.is_zero_approx(), "a stopped move stops stepping")
				actor.set_pose(&"run")
				actor.position.x += 150.0 * direction * actor_scale * actor.rig.body_scale() / 60.0
				actor._process(1.0 / 60.0)
				check(absf(actor._input.velocity.x - 150.0 * direction) < 0.002, "run uses actual translation too")
				actor.free()


## 坐在桌上、箱子上的演員站起來時，腳要落回舞台的地面線，不能留在座位的高度浮空（NE-214）。
func _test_stand_up_returns_to_the_floor() -> void:
	var actor := CutsceneActor.new()
	runner.add_child(actor)
	check(actor.setup(&"t", "rin", "", 1.0, ""), "an actor with a skeleton is built")
	actor.ground_y = 280.0
	actor.position = Vector2(100, 232.0)  # 坐在離地 48 像素的檢查台上
	actor.set_pose(&"sit")
	await frames(3)
	check(is_equal_approx(actor.position.y, 232.0), "sitting keeps the seat height")
	actor.set_pose(&"idle")
	# 起身有預備（上身前傾、腳收回）再升起，約 0.8～1.1 秒（NE-250），落回地面跟著起身的進度
	for i in 300:
		await runner.get_tree().process_frame
		if not actor._settling:
			break
	check(is_equal_approx(actor.position.y, 280.0), "standing up puts the feet back on the floor line (%.1f)" % actor.position.y)
	var free_actor := CutsceneActor.new()
	runner.add_child(free_actor)
	free_actor.setup(&"u", "rin", "", 1.0, "")
	free_actor.position = Vector2(50, 200.0)
	free_actor.set_pose(&"sit")
	free_actor.set_pose(&"idle")
	await frames(3)
	check(is_equal_approx(free_actor.position.y, 200.0), "an actor without a registered floor stays where the scene put it")
	actor.queue_free()
	free_actor.queue_free()
	await frames(2)


func _test_lock_lifecycle() -> void:
	var tree := runner.get_tree()
	var mouse_mode := Input.mouse_mode
	tree.paused = false
	var first := Node.new()
	var second := Node.new()
	runner.add_child(first)
	runner.add_child(second)
	var token := GameplayLock.acquire(first, Input.MOUSE_MODE_HIDDEN)
	var other := GameplayLock.acquire(second, Input.MOUSE_MODE_VISIBLE)
	GameplayLock.release(token)
	GameplayLock.release(token)
	check(tree.paused and GameplayLock.is_locked() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "重複釋放不影響其他演出與游標")
	second.queue_free()
	await frames(2)
	check(not tree.paused and not GameplayLock.is_locked() and Input.mouse_mode == mouse_mode, "owner 中途刪除自動回收最後一把鎖並還原游標")
	GameplayLock.release(other)
	first.queue_free()
	# 目的畫面解除舊選單的暫停，不能同時解除正在播放的演出。
	tree.paused = true
	var owner := Node.new()
	runner.add_child(owner)
	token = GameplayLock.acquire(owner)
	GameplayLock.set_base_paused(false)
	UiKit.set_cursor_visible(false)
	check(tree.paused, "換畫面更新基礎暫停仍保留演出鎖")
	GameplayLock.release(token)
	check(not tree.paused, "最後演出結束使用目的畫面的暫停狀態")
	# headless DisplayServer 的 mouse_mode 永遠回傳 VISIBLE；仍驗證保存的目的畫面需求。
	check(GameplayLock._base_mouse_mode == Input.MOUSE_MODE_HIDDEN and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_HIDDEN), "轉場結束保留目的關卡的隱藏游標，不還原主選單游標")
	GameplayLock.set_base_mouse_mode(mouse_mode)
	owner.queue_free()
	# 真正的播放器中途刪除也能還原。
	var cinematic := _play(&"test_deleted", {"overlay": true, "steps": [{"do": "wait", "time": 30.0}]}, 1.0)
	await frames(2)
	cinematic.queue_free()
	await frames(2)
	check(not tree.paused and not GameplayLock.is_locked(), "播放器中途刪除不留下暫停或輸入鎖")
	# 阻擋式章節卡必須保留原本的手動暫停。
	tree.paused = true
	var card := ChapterCard.new()
	runner.add_child(card)
	card._done()
	card.queue_free()
	check(tree.paused and not GameplayLock.is_locked(), "章末卡結束保留原本手動暫停")
	tree.paused = false
	await frames(2)


## 用真正的玩家、音效訊號與輸入事件驗證，包含每影格輪詢及 ALWAYS 節點。
func _test_gameplay_input_lock() -> void:
	var level := await start_level(PropsSuite.level_data())
	var player := level.player
	await physics_frames(10)
	var sounds: Array[StringName] = []
	var on_sound := func(id: StringName) -> void: sounds.append(id)
	Sfx.sound_played.connect(on_sound)
	player._jump_buffer_left = 0.1
	player._dash_buffer_left = 0.1
	player._melee_buffer_left = 0.1
	var cinematic := _play(&"test_input_lock", {"overlay": true, "steps": [{"do": "wait", "time": 30.0}]}, 1.0)
	check(player._jump_buffer_left == 0.0 and player._dash_buffer_left == 0.0 and player._melee_buffer_left == 0.0, "過場開始清除玩家動作緩衝")
	var before := player.global_position
	var mag := player.loadout.mag_in(player.loadout.active_slot)
	var fire_sound := player.loadout.active_weapon().fire_sound
	var old_mode := player.process_mode
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	PadInput.press(&"move_right")
	await physics_frames(12)
	check(player.global_position == before and player.loadout.mag_in(player.loadout.active_slot) == mag, "過場中的左鍵與移動輸入不能移動或消耗彈藥")
	check(not sounds.has(fire_sound), "過場點擊不會播放玩家開槍聲")
	var reload_event := InputEventAction.new()
	reload_event.action = &"reload"
	reload_event.pressed = true
	player._unhandled_input(reload_event)
	check(not player.loadout.is_reloading(), "過場事件輸入不能換彈")
	level._pause_menu.open()
	level._inventory.open()
	DevMenu.open()
	check(not level._pause_menu._root.visible and not level._inventory.is_open() and not DevMenu.is_open, "過場阻擋暫停、背包與開發選單")
	var done := [false]
	cinematic.finished.connect(func(_id: StringName) -> void: done[0] = true)
	cinematic.skip()
	for i in 60:
		if done[0]:
			break
		await runner.get_tree().process_frame
	check(done[0] and not runner.get_tree().paused and not GameplayLock.is_locked(), "過場結束當下恢復遊戲")
	await physics_frames(3)
	check(player.loadout.mag_in(player.loadout.active_slot) == mag and not sounds.has(fire_sound), "過場最後的點擊不會在恢復後補開槍")
	player.process_mode = old_mode
	PadInput.press(&"move_right")
	await physics_frames(8)
	PadInput.release(&"move_right")
	check(player.global_position.x > before.x, "過場後不按 Esc 就能正常移動")
	PadInput.press(&"shoot")
	await physics_frames(2)
	PadInput.release(&"shoot")
	check(player.loadout.mag_in(player.loadout.active_slot) < mag and sounds.has(fire_sound), "恢復後重新按射擊仍能正常開槍")
	Sfx.sound_played.disconnect(on_sound)
	await end_level(level)


func _test_skip_covered_transition() -> void:
	var instant := Transition.instant
	Transition.instant = false
	var cinematic := _play(&"test_skip_covered", {"overlay": true, "steps": [
		{"do": "transition", "kind": "fade", "mode": "cover", "time": 0.03},
		{"do": "wait", "time": 30.0},
		{"do": "transition", "kind": "fade", "mode": "reveal", "time": 0.03},
	]}, 1.0)
	for i in 120:
		if Transition.is_active() and Transition._rect.visible:
			break
		await runner.get_tree().process_frame
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	check(await _wait_finished(&"test_skip_covered", 120), "Esc 能跳過包含轉場的演出")
	check(not Transition.is_active() and not runner.get_tree().paused and not GameplayLock.is_locked(), "跳過演出會清掉它的轉場，不留下黑畫面或暫停")
	Transition.instant = instant


func _speakers() -> Dictionary:
	return {"rin": {}, "old_k": {}}


func _test_checker() -> void:
	check(CutsceneChecker.validate("good", GOOD_SCENE, _speakers()).is_empty(), "正常的演出資料通過檢查")
	var bad := {"steps": [
		{"do": "actor", "id": "x", "kind": "rin", "pos": [0, 0]},
		{"do": "scene", "id": "no_such_stage"},
		{"do": "move", "id": "ghost", "to": [1, 1]},
		{"do": "say", "speaker": "nobody", "text": "a"},
		{"do": "say", "speaker": "rin", "text": "b", "style": "weird"},
		{"do": "say", "speaker": "rin", "text": "c"},
		{"do": "say", "speaker": "rin", "text": "d"},
		{"do": "fx", "kind": "nope"},
		{"do": "sfx", "id": "no_such_sfx"},
		{"do": "transition", "kind": "spin"},
		{"do": "dance"},
		{"do": "wait"},
	]}
	var joined := "\n".join(CutsceneChecker.validate("bad", bad, _speakers()))
	for needle in ["之前沒有指定場景", "no_such_stage", "ghost", "nobody", "weird", "連續超過", "nope", "no_such_sfx", "spin", "dance", "time"]:
		check(joined.contains(needle), "檢查工具能指出問題：%s" % needle)
	var long_text := {"steps": [{"do": "scene", "id": "test_room"}, {"do": "say", "speaker": "rin", "text": "字".repeat(60)}]}
	check(not CutsceneChecker.validate("long", long_text, _speakers()).is_empty(), "台詞太長會被指出")
	var too_many: Array = [{"do": "scene", "id": "test_room"}]
	for i in 18:
		too_many.append({"do": "say", "speaker": "rin", "text": "好"})
		too_many.append({"do": "wait", "time": 0.1})
	check("\n".join(CutsceneChecker.validate("many", {"steps": too_many}, _speakers())).contains("上限 16"), "台詞總數超過 16 句會被指出")
	check(not CutsceneChecker.validate("empty", {"steps": []}, _speakers()).is_empty(), "沒有步驟會被指出")


func _test_stages() -> void:
	var ids := StageLibrary.ids()
	check(ids.size() >= 2, "舞台庫有場景（%d）" % ids.size())
	for id in ids:
		check(StageLibrary.validate(id).is_empty(), "舞台 %s 通過檢查" % id)
	var stage := StageLibrary.build(&"test_room")
	check(stage.back.get_child_count() > 0 and stage.front.get_child_count() > 0, "舞台分成後層與前層")
	stage.free()
	var broken := StageLayers.create({"kind": "gradient"}, "test_bad_cutscene 圖層")
	check(broken == null, "缺欄位的圖層回傳 null 而不是崩潰")
	check(StageLayers.create({"kind": "nonsense"}, "test_bad_cutscene 圖層") == null, "未知圖層種類回傳 null")
	# 窗光閃爍（life）只能用在小面積的層：整張背景開了它會變成一格一格忽明忽暗的方塊。
	var scene_art := "res://art/environment/scenes/neon_market.webp"
	check(StageLibrary.life_covers_stage({"path": scene_art, "source_width": 1280, "scale": 0.5, "life": true}), "整張背景開 life 會被抓到")
	check(not StageLibrary.life_covers_stage({"path": scene_art, "source_width": 1280, "scale": 0.5}), "沒開 life 的背景沒有問題")
	check(not StageLibrary.life_covers_stage({"path": scene_art, "source_width": 1280, "scale": 0.1, "life": true}), "小面積的層可以開 life")
	for stage_id in ["ch1_pawnshop_shop", "ch1_dawn_noodle_stall", "ch1_revival_room", "rainy_harbor", "elevator_rise"]:
		check(StageLibrary.validate(StringName(stage_id)).is_empty(), "舞台 %s 通過檢查：%s" % [stage_id, StageLibrary.validate(StringName(stage_id))])
	_test_stage_lighting_rules()
	_test_stage_floor_range()
	_test_combat_pose_rule()
	_test_actor_slot_furniture()
	preload("res://tests/helpers/utf8_data_checks.gd").run(self)
	# NE-508：燈光狀態只能指到舞台有名字的圖層，倍率與不透明度有範圍。
	var states_def := {"layers": [{"kind": "glow", "id": "lamp"}], "light_states": {"off": {"ambient": "#202020", "lights": [0.0], "layers": {"lamp": 0.0}}}}
	check(StageLibrary.light_state_problems(&"ch2_medic_transport", states_def).is_empty(), "正確的燈光狀態通過")
	states_def["light_states"]["off"]["layers"] = {"nope": 1.0}
	check(not StageLibrary.light_state_problems(&"ch2_medic_transport", states_def).is_empty(), "燈光狀態指到不存在的圖層會被抓到")
	states_def["light_states"]["off"] = {"lights": [3.0]}
	check(not StageLibrary.light_state_problems(&"ch2_medic_transport", states_def).is_empty(), "燈光倍率超過範圍會被抓到")


## BG-141：影子只畫在舞台自己的地板範圍裡，範圍資料要包住地面線；寫錯退回平常的大小。
func _test_stage_floor_range() -> void:
	for id: String in StageLibrary.lighting_table():
		if not (StageLibrary.lighting_table()[id] as Dictionary).has("floor_range"):
			continue
		var stage_range := StageLibrary.floor_range(StringName(id))
		var floor_y := float(StageLibrary.definition(StringName(id)).get("floor", NAN))
		check(is_finite(stage_range.x) and stage_range.x < floor_y and floor_y < stage_range.y, "舞台 %s 的地板範圍 %s 包住地面線 %.1f" % [id, stage_range, floor_y])
	var narrow := CutsceneActor.shadow_reach(292.0, Vector2(290.0, 294.0), 2.0)
	check(narrow.x * 2.0 <= 2.01 and narrow.y * 2.0 <= 2.01, "窄地板的舞台，影子不超出地板的後緣與前緣：%s" % narrow)
	check(CutsceneActor.shadow_reach(292.0, Vector2(-INF, INF), 2.0) == CutsceneActor.STAGE_SHADOW_REACH, "沒有登記的舞台用平常的大小")
	var table := StageLibrary.lighting_table()
	var saved: Variant = table["ch1_rooftop"]
	table["ch1_rooftop"] = {"floor_range": [300, 200]}
	check(StageLibrary.floor_range(&"ch1_rooftop") == Vector2(-INF, INF), "前後緣寫反時當成沒寫")
	table["ch1_rooftop"] = saved


## NE-503：有演員的舞台要有環境光與主光，主光和畫裡登記的光源同方向、同顏色；故意改壞要抓得到。
func _test_stage_lighting_rules() -> void:
	var table := StageLibrary.lighting_table()
	check(table.size() >= 20, "舞台光照表讀得到（%d 個舞台）" % table.size())
	for id: String in table:
		check(StageLibrary.lighting_problems(StageLibrary.lighting(StringName(id))).is_empty(), "舞台 %s 的光照資料有效" % id)
		check(StageLibrary.lighting_consistency_problem(StringName(id), Vector2(320, 250)).is_empty(), "舞台 %s 的主光和畫裡的光源一致：%s" % [id, StageLibrary.lighting_consistency_problem(StringName(id), Vector2(320, 250))])
	var stage := StageLibrary.build(&"ch1_rooftop")
	check(stage._ambient != null and stage._local_lights.size() >= 1, "屋頂舞台套上光照表的環境光與主光")
	stage.free()
	# 負面：主光搬到另一側、換成別的顏色、拿掉環境光，各自要被指出。
	var entry: Dictionary = (table["ch1_pawnshop_shop"] as Dictionary).duplicate(true)
	var saved: Variant = table["ch1_pawnshop_shop"]
	var flipped := entry.duplicate(true)
	flipped["lights"][0]["pos"] = [-200, 400]
	table["ch1_pawnshop_shop"] = flipped
	check(StageLibrary.lighting_consistency_problem(&"ch1_pawnshop_shop", Vector2(320, 250)).contains("方向"), "主光放到和畫裡燈泡相反的一側會被指出")
	var recolored := entry.duplicate(true)
	recolored["lights"][0]["color"] = "#4f8dff"
	table["ch1_pawnshop_shop"] = recolored
	check(StageLibrary.lighting_consistency_problem(&"ch1_pawnshop_shop", Vector2(320, 250)).contains("顏色"), "暖色燈泡的舞台用藍色主光會被指出")
	var unlit := entry.duplicate(true)
	unlit.erase("ambient")
	table["ch1_pawnshop_shop"] = unlit
	check(StageLibrary.lighting_consistency_problem(&"ch1_pawnshop_shop", Vector2(320, 250)).contains("環境光"), "有演員的舞台沒有環境光會被指出")
	var scene := {"steps": [{"do": "scene", "id": "ch1_pawnshop_shop"}, {"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 292]}]}
	check("
".join(CutsceneChecker.validate("unlit_stage", scene, _speakers())).contains("環境光"), "過場檢查指出有演員的舞台沒有光")
	table["ch1_pawnshop_shop"] = saved
	check(StageLibrary.lighting_consistency_problem(&"ch1_pawnshop_shop", Vector2(320, 250)).is_empty(), "還原後通過")


## NE-503：夾在演員之間的家具（櫃台前緣）和演員用同一組圖層時要被指出；不同組（一前一後）通過。
func _test_actor_slot_furniture() -> void:
	var front := {"do": "scene", "id": "ch1_pawnshop_shop", "props": {}}
	var ok := {"steps": [front, {"do": "actor", "id": "k", "kind": "old_k", "pos": [175, 292], "layer": 0},
			{"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 292], "layer": 2}]}
	check(not "
".join(CutsceneChecker.validate("slot_ok", ok, _speakers())).contains("同一組圖層"), "老K在櫃台後（第 0 組）、凜在櫃台前（第 2 組）通過")
	var clash := {"steps": [front, {"do": "actor", "id": "k", "kind": "old_k", "pos": [175, 292], "layer": 0},
			{"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 292]}]}
	check("
".join(CutsceneChecker.validate("slot_clash", clash, _speakers())).contains("同一組圖層"), "沒指定 layer 的第二個演員落在櫃台那一組，會被指出")
	var hidden := {"steps": [{"do": "scene", "id": "ch1_pawnshop_shop", "props": {"shop_counter": {"visible": false}}}, {"do": "actor", "id": "k", "kind": "old_k", "pos": [175, 292]},
			{"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 292]}]}
	check(not "
".join(CutsceneChecker.validate("slot_hidden", hidden, _speakers())).contains("同一組圖層"), "櫃台前緣沒顯示的段落不受影響")
	var stage := StageLibrary.build(&"ch1_pawnshop_shop")
	var counter := stage.prop_node("shop_counter")
	check(counter != null and counter.get_parent() == stage.actors and counter.z_index == WorldLayers.stage_actor_z(1), "櫃台前緣畫在演員之間（第 1 組）")
	stage.free()


## NE-503：過場不用戰鬥姿勢（凜的 crouch 是持槍單膝跪）。
func _test_combat_pose_rule() -> void:
	for pose in ["crouch", "aim_up", "block"]:
		var scene := {"steps": [{"do": "scene", "id": "test_room"}, {"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 290], "pose": pose}]}
		check("
".join(CutsceneChecker.validate("combat_%s" % pose, scene, _speakers())).contains("戰鬥姿勢"), "過場用戰鬥姿勢 %s 會被指出" % pose)
	var moved := {"steps": [{"do": "scene", "id": "test_room"}, {"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 290]}, {"do": "move", "id": "rin", "to": [300, 290], "then": "crouch"}]}
	check("
".join(CutsceneChecker.validate("combat_then", moved, _speakers())).contains("戰鬥姿勢"), "走到定點後換成戰鬥姿勢也會被指出")
	var stoop := {"steps": [{"do": "scene", "id": "test_room"}, {"do": "actor", "id": "rin", "kind": "rin", "pos": [320, 290], "pose": "stoop"}]}
	check(not "
".join(CutsceneChecker.validate("stoop_ok", stoop, _speakers())).contains("戰鬥姿勢"), "過場的彎腰不算戰鬥姿勢")


func _play(id: StringName, scene: Dictionary, speed := 40.0) -> CutscenePlayer:
	var player := CutscenePlayer.new()
	player.speed = speed
	runner.add_child(player)
	player.finished.connect(func(done: StringName) -> void:
		_steps_done[done] = player.steps_run
		_finished_ids.append(done))
	player.play(id, scene)
	return player


func _wait_finished(id: StringName, max_frames := 900) -> bool:
	for i in max_frames:
		if _finished_ids.has(id):
			return true
		await runner.get_tree().process_frame
	return _finished_ids.has(id)


func _wait_until(done: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if done.call():
			return true
		await runner.get_tree().process_frame
	return done.call()


func _test_initial_stage_fade() -> void:
	var opening := {"do": "scene", "id": "test_room", "fade": 0.0}
	var authored_cover := {"do": "fade", "to": 0.75, "time": 0.05}
	var missing := {"do": "scene", "id": "test_bad_cutscene_zero_stage_asset", "fade": 0.0}
	var cases: Array[Dictionary] = [
		{"id": &"test_initial_zero", "steps": [opening], "alpha": 0.0},
		{"id": &"test_initial_default", "steps": [{"do": "scene", "id": "test_room"}], "alpha": 0.0},
		{"id": &"test_initial_authored_cover", "steps": [authored_cover, opening], "alpha": 0.75},
		{"id": &"test_initial_scripted_black", "steps": [
			{"do": "fade", "to": 1.0, "time": 0.05, "wait": false}, opening,
		], "alpha": 1.0},
		{"id": &"test_later_authored_cover", "steps": [opening, authored_cover, opening], "alpha": 0.75},
		{"id": &"test_overlay_initial_zero", "steps": [opening], "alpha": 0.0, "overlay": true},
		{"id": &"test_bad_cutscene_initial_zero_missing", "steps": [missing], "alpha": 1.0, "stage": &""},
		{"id": &"test_bad_cutscene_initial_zero_recovery", "steps": [missing, opening], "alpha": 0.0},
	]
	for fixture in cases:
		var id: StringName = fixture["id"]
		var steps: Array = fixture["steps"].duplicate()
		var stage_steps := steps.size()
		steps.append({"do": "wait", "time": 300.0})
		var overlay := bool(fixture.get("overlay", false))
		var player := _play(id, {"overlay": overlay, "steps": steps})
		var initial_alpha := 0.0 if overlay else 1.0
		check(player._fade.color.a == initial_alpha, "%s: retains the opening cover before the steps" % id)
		for _attempt in 120:
			if not is_instance_valid(player) or player.steps_run >= stage_steps:
				break
			await frames(1)
		var expected_stage: StringName = fixture.get("stage", &"test_room")
		var reached_stage := is_instance_valid(player) and player.steps_run >= stage_steps \
			and is_instance_valid(player._stage) and player._stage.stage_id == expected_stage
		check(reached_stage, "%s: reaches the authored stage or missing-stage fallback" % id)
		if reached_stage:
			check(is_equal_approx(player._fade.color.a, float(fixture["alpha"])),
				"%s: mounted stage has the expected fade alpha" % id)
		if is_instance_valid(player):
			player.skip()
		check(await _wait_finished(id, 60), "%s: finishes and releases the scene" % id)

	var slow_id := &"test_initial_default_tween"
	var player := _play(slow_id, {"steps": [{"do": "scene", "id": "test_room"}]}, 0.05)
	await frames(2)
	check(is_instance_valid(player) and is_instance_valid(player._stage) \
		and player.steps_run == 0 and player._fade.color.a > 0.0,
		"the default opening mounts and waits for its fade before advancing")
	if is_instance_valid(player):
		player.skip()
	check(await _wait_finished(slow_id, 60), "skipping the default opening fade releases the scene")


func _test_gallery_initial_stage_fade() -> void:
	var id := &"test_gallery_initial_zero"
	Story._scenes[String(id)] = {"mode": "animated", "steps": [
		{"do": "scene", "id": "test_room", "fade": 0},
		{"do": "wait", "time": 300.0},
	]}
	Story._completed[id] = true
	var started := Story.replay(id)
	check(started, "gallery starts a completed zero-fade scene")
	if started:
		# 播放器在 process 影格推進；frames() 等的是物理影格，負載高時一個 process 影格裡會追好幾個物理影格（NE-506）。
		# 改成等 process 影格直到條件成立（有上限），停不下來時照樣失敗。
		var player: CutscenePlayer = Story._replay
		for i in 120:
			if not is_instance_valid(player) or is_instance_valid(player._stage):
				break
			await runner.get_tree().process_frame
		check(is_instance_valid(player) and is_instance_valid(player._stage) \
			and player._stage.stage_id == &"test_room" and player._fade.color.a == 0.0,
			"gallery reveals the real opening stage with integer zero fade")
		Story.stop_replay()
		for i in 120:
			if not Story.is_replaying():
				break
			await runner.get_tree().process_frame
		check(not Story.is_replaying(), "gallery releases the zero-fade scene on stop")
	Story._completed.erase(id)
	Story._scenes.erase(String(id))


func _test_play_all_steps() -> void:
	_finished_ids.clear()
	var player := _play(&"test_all_steps", GOOD_SCENE)
	await frames(3)
	check(runner.get_tree().paused, "演出時遊戲暫停")
	check(await _wait_finished(&"test_all_steps"), "包含所有步驟的演出能播完")
	var done_count: int = _steps_done.get(&"test_all_steps", -1)
	check(done_count == GOOD_SCENE["steps"].size(), "每個步驟都執行了（%d / %d）" % [done_count, GOOD_SCENE["steps"].size()])
	await frames(2)
	check(not is_instance_valid(player), "演出結束後播放器釋放")
	check(not runner.get_tree().paused, "演出結束後還原成未暫停")


## 旁白是內文字級，放在指定的框裡，只在標點後換行；前一個章名的像素大字不會留在它身上（ST-89）。
func _test_narration_is_read_not_shouted() -> void:
	_finished_ids.clear()
	var box := [44, 214, 200]   # 比整句窄，才會換行
	var player := _play(&"test_narration", {"steps": [
		{"do": "title", "text": "章名", "sub": "", "time": 0.05},
		{"do": "narrate", "lines": ["沉港市的下層港區，雨沒有停過，水位每晚都在漲。"], "time": 30.0, "at": box},
	]}, 10.0)
	var label: Label = player._narration
	for i in 200:   # 等字打完；停留 3 秒，最多等 2 秒
		if label.visible_ratio >= 1.0 and not label.text.is_empty():
			break
		await runner.get_tree().create_timer(0.01).timeout
	check(label.get_theme_font_size(&"font_size") == UiKit.scaled_size(UiKit.FS_BODY) and label.get_theme_font(&"font") == UiStyle.strong_font(), "旁白是內文字級與內文字體")
	check(Rect2(box[0], box[1], box[2], 100).encloses(label.get_global_rect().intersection(Rect2(0, 0, 640, box[1] + 60))), "旁白在指定的框裡 %s" % label.get_global_rect())
	var starts := PackedStringArray()
	var line_y := -100.0
	for i in label.text.length():
		var at := label.get_character_bounds(i)
		if at.size.x > 0.0 and at.position.y > line_y + 2.0:
			line_y = at.position.y
			starts.append(label.text.substr(maxi(0, i - 1), 1))
	check(starts.size() == 2 and UiKit.PHRASE_ENDS.contains(starts[1]), "旁白在標點後換行，不切開詞 %s（%s，%.2f）" % [starts, label.text, label.visible_ratio])
	player.skip()
	check(await _wait_finished(&"test_narration", 120), "旁白可以跳過")
	check(not CutsceneChecker.validate("box", {"steps": [{"do": "scene", "id": "test_room"}, {"do": "narrate", "lines": ["雨。"], "at": [500, 214, 240]}]}, _speakers()).is_empty(), "超出畫面的旁白位置會被檢查擋下")


## 最重要的那一句鏡頭靠近、講完退回原位；快速按過也要回到原位；減少動態時不動（ST-93）。
func _test_camera_steps_closer_and_back() -> void:
	var cast := [{"do": "scene", "id": "test_room", "pos": [320, 190]},
		{"do": "actor", "id": "a", "kind": "rin", "speaker": "rin", "pos": [240, 250], "scale": 2.0},
		{"do": "actor", "id": "b", "kind": "old_k", "speaker": "old_k", "pos": [400, 250], "facing": -1, "scale": 2.0}]
	var scene := {"steps": cast + [{"do": "say", "speaker": "old_k", "text": "重點。", "closer": true}, {"do": "say", "speaker": "rin", "text": "下一句。"}]}
	var was_reduced := Settings.get_reduce_ui_motion()
	for case: String in ["read", "rushed", "reduced"]:
		Settings.set_reduce_ui_motion(case == "reduced")
		_finished_ids.clear()
		var player := _play(&"test_closer", scene, 1.0)
		await _wait_until(func() -> bool: return player._dialogue.visible and player._dialogue.is_complete(), 600)
		var home := Vector2(320, 190)
		if case == "read":
			await _wait_until(func() -> bool: return not player._cam_tween.is_running(), 300)
			check(is_equal_approx(player.cam_zoom, TextBoxPlacement.CLOSER_ZOOM) and player.cam_pos.x > home.x + 20.0, "講重點時鏡頭靠近說話的人 %s ×%.2f" % [player.cam_pos, player.cam_zoom])
			check(TextBoxPlacement.first_free(player._dialogue.box_candidates(), TextBoxPlacement.protected_rects(player._reading_actors(), player.cam_pos, player.cam_zoom, Vector2(640, 360)), Story.framing.safe_rect()) >= 0, "靠近後對話框不蓋住人")
		elif case == "reduced":
			await frames(30)
			check(player.cam_pos == home and player.cam_zoom == 1.0, "減少動態時鏡頭不動")
		player._advance_requested = true
		check(await _wait_until(func() -> bool: return player._dialogue.visible and player._dialogue._text.get_parsed_text().replace("\u2060", "").contains("下一句"), 300), "%s：講完接下一句" % case)
		check(await _wait_until(func() -> bool: return player.cam_pos.is_equal_approx(home) and is_equal_approx(player.cam_zoom, 1.0), 300), "%s：鏡頭回到原位 %s ×%.2f" % [case, player.cam_pos, player.cam_zoom])
		player.skip()
		await _wait_finished(&"test_closer", 120)
	Settings.set_reduce_ui_motion(was_reduced)
	check(CutsceneChecker.text_box_problems("closer", scene).is_empty(), "靠近的位置通過靜態檢查 %s" % CutsceneChecker.text_box_problems("closer", scene))
	var nobody := {"steps": cast.slice(0, 2) + [{"do": "say", "speaker": "old_k", "text": "重點。", "closer": true}]}
	check(not CutsceneChecker.text_box_problems("closer", nobody).is_empty(), "要靠近的人不在舞台上會被擋下")


func _test_skip() -> void:
	_finished_ids.clear()
	var scene := {"steps": [{"do": "scene", "id": "test_room"}, {"do": "wait", "time": 30.0}, {"do": "wait", "time": 30.0}]}
	var player := _play(&"test_skip", scene, 1.0)
	await runner.get_tree().create_timer(0.3).timeout
	check(not _finished_ids.has(&"test_skip"), "長演出還在播放")
	# 「Escape 跳過」平常不顯示；按任何鍵才淡入，停一會兒後淡出。
	check(player._skip_hint.modulate.a == 0.0, "沒有按鍵時不顯示跳過提示")
	var press := InputEventKey.new()
	press.keycode = KEY_F
	press.pressed = true
	player._input(press)
	await runner.get_tree().create_timer(0.35).timeout
	check(player._skip_hint.modulate.a > 0.95, "按了任何鍵之後跳過提示淡入（%.2f）" % player._skip_hint.modulate.a)
	player._skip_hint_left = 0.01
	await runner.get_tree().create_timer(0.35).timeout
	check(player._skip_hint.modulate.a < 0.05, "停一會兒之後跳過提示淡出")
	player.skip()
	check(await _wait_finished(&"test_skip", 60), "跳過後立刻結束")
	check(not runner.get_tree().paused, "跳過後遊戲恢復")


func _test_broken_data() -> void:
	_finished_ids.clear()
	var scene := {"steps": [
		{"do": "move", "id": "ghost", "to": [1, 1]},
		{"do": "scene", "id": "no_such_stage"},
		{"do": "scene", "id": "test_room"},
		{"do": "actor", "id": "bad", "kind": "no_such_character", "pos": [10, 10]},
		{"do": "dance"},
		"not a dictionary",
		{"do": "fx", "kind": "tint"},
		{"do": "transition", "kind": "spin"},
		{"do": "wait", "time": 0.05},
	]}
	var player := _play(&"test_bad_cutscene", scene)
	check(await _wait_finished(&"test_bad_cutscene"), "資料損毀的演出略過壞步驟後仍然結束")
	check(int(_steps_done.get(&"test_bad_cutscene", 0)) >= 2, "好的步驟照常執行")


func _test_missing_stage() -> void:
	_finished_ids.clear()
	var show_actor := {"do": "actor", "id": "rin", "kind": "rin", "pos": [280, 280]}
	var missing := {"do": "scene", "id": "test_bad_cutscene_missing_stage_asset", "fade": 0.05}
	var line := {"do": "say", "speaker": "rin", "text": "The dialogue is still available."}
	var player := _play(&"test_bad_cutscene_missing_stage", {"steps": [missing, show_actor, line]}, 20.0)
	for _attempt in 30:
		if player._dialogue.visible:
			break
		await frames(1)
	check(player._stage != null and player._stage.stage_id.is_empty() and player._actors.has(&"rin"),
			"a missing opening stage retains actors on the empty fallback")
	check(player._fade.color.a == 0.0 and player._dialogue.visible, "the missing opening stage reveals the dialogue")
	for _attempt in 120:
		if player._dialogue.is_complete():
			break
		await frames(1)
	player._advance_requested = true
	check(await _wait_finished(&"test_bad_cutscene_missing_stage"), "missing-stage completion releases the cinematic")

	var original := {"do": "scene", "id": "test_room", "fade": 0.05}
	player = _play(&"test_bad_cutscene_keep_stage", {"steps": [original, show_actor, missing, line]}, 20.0)
	for _attempt in 30:
		if player._dialogue.visible:
			break
		await frames(1)
	check(player._stage != null and player._stage.stage_id == &"test_room" and player._actors.has(&"rin"),
			"a missing later stage preserves the original stage and actors")
	player.skip()
	check(await _wait_finished(&"test_bad_cutscene_keep_stage"), "the original skip still releases the stage")
	player = _play(&"test_bad_cutscene_no_scene_step", {"overlay": true, "steps": [show_actor, line]}, 20.0)
	for _attempt in 30:
		if player._dialogue.visible:
			break
		await frames(1)
	check(player._stage == null and player._actors.is_empty() and player._dialogue.visible,
			"an actor without a scene step is skipped while the overlay dialogue remains available")
	player.skip()
	check(await _wait_finished(&"test_bad_cutscene_no_scene_step"), "a malformed actor leaves the existing completion path free")


func _test_pause_restored() -> void:
	_finished_ids.clear()
	runner.get_tree().paused = true
	var player := _play(&"test_pause_kept", {"steps": [{"do": "scene", "id": "test_room"}, {"do": "wait", "time": 0.05}]})
	check(await _wait_finished(&"test_pause_kept"), "演出播完")
	check(runner.get_tree().paused, "演出前就暫停時，演出後仍然暫停")
	runner.get_tree().paused = false
	await frames(2)


func _test_story_integration() -> void:
	var previous_auto := Story.auto_skip
	Story.auto_skip = false
	Story._scenes["test_anim_scene"] = {"mode": "animated", "steps": [{"do": "scene", "id": "test_room", "fade": 0.05}, {"do": "wait", "time": 0.05}]}
	var modes: Array[StringName] = []
	var on_started := func(id: StringName, mode: StringName) -> void:
		if id == &"test_anim_scene":
			modes.append(mode)
	Story.scene_started.connect(on_started)
	var player_done := [false]
	Story.scene_finished.connect(func(id: StringName) -> void:
		if id == &"test_anim_scene":
			player_done[0] = true, CONNECT_ONE_SHOT)
	check(Story.play(&"test_anim_scene", false), "Story 可以播放動畫場景")
	check(Story.is_cinematic_active(), "動畫場景視為過場（暫停遊戲、排隊）")
	if Story._player != null:
		Story._player.speed = 40.0
	for i in 600:
		if player_done[0]:
			break
		await runner.get_tree().process_frame
	check(player_done[0], "動畫場景播完後發出結束訊號")
	check(modes.has(Story.MODE_ANIMATED), "開始訊號標示為動畫模式")
	check(not Story.is_cinematic_active(), "播完後不再是過場狀態")

	# 設定「略過過場動畫」時直接結束。
	Settings.set_skip_cutscenes(true)
	player_done[0] = false
	Story.scene_finished.connect(func(id: StringName) -> void:
		if id == &"test_anim_scene":
			player_done[0] = true, CONNECT_ONE_SHOT)
	Story.play(&"test_anim_scene", false)
	await frames(3)
	check(player_done[0], "開啟略過設定後動畫場景立刻結束")
	# 有選擇的場景照常播出：略過設定不能替玩家選預設，否則需要決定的劇情永遠推不動。
	Story._scenes["test_choice_scene"] = {"mode": "animated", "overlay": true, "steps": [
		{"do": "say", "speaker": "rin", "text": "要現在出門嗎？"},
		{"do": "choice", "text": "要現在出門嗎？", "default": "later", "options": [
			{"id": "go", "text": "現在出門。", "explanation": "測試用的選項。"},
			{"id": "later", "text": "等一下再說。", "explanation": "測試用的選項。"}]}]}
	check(Story.offers_choice(Story._scenes["test_choice_scene"]), "a scene with a choice step is recognised as offering a choice")
	Story.play(&"test_choice_scene", false)
	await frames(3)
	check(Story.is_cinematic_active() and Story._current_cinematic == &"test_choice_scene", "開啟略過設定時，有選擇的場景照常播出讓玩家選")
	Story.skip_cinematic()
	await frames(3)
	Story._scenes.erase("test_choice_scene")
	Settings.set_skip_cutscenes(false)
	Story.scene_started.disconnect(on_started)
	Story._scenes.erase("test_anim_scene")
	Story.auto_skip = previous_auto


## 換場景淡入時，演員在畫面變亮前就在場上（不是淡入完才冒出來），後面的步驟仍等淡入完；phase 讓同時登場的人待機不同拍。
func _test_entrance_during_reveal() -> void:
	var person := {"do": "actor", "id": "a", "kind": "resident", "pos": [200, 290]}
	var other := person.merged({"id": "b", "pos": [300, 290], "phase": 3.0}, true)
	var scene := {"mode": "animated", "steps": [{"do": "scene", "id": "test_room", "fade": 1.0}, {"do": "letterbox", "on": true}, person, other, {"do": "wait", "time": 0.5}]}
	check(CutsceneChecker.validate("test_entrance", scene, _speakers()).is_empty(), "actors with an idle offset pass the checker")
	var bad := {"mode": "animated", "steps": [{"do": "scene", "id": "test_room"}, person.merged({"phase": -1}, true)]}
	check(not CutsceneChecker.validate("test_entrance", bad, _speakers()).is_empty(), "a negative idle offset is reported")
	var player := _play(&"test_entrance", scene, 1.0)
	for i in 3:
		await runner.get_tree().process_frame
	check(player._actors.size() == 2 and player._fade.color.a > 0.5 and player.steps_run == 4, "both actors stand on the stage before the picture has faded in (alpha %.2f, steps %d)" % [player._fade.color.a, player.steps_run])
	if player._actors.size() == 2:
		check(not is_equal_approx((player._actors[&"a"] as CutsceneActor)._t, (player._actors[&"b"] as CutsceneActor)._t), "the second actor's idle motion runs ahead of the first")
	player.speed = 40.0
	check(await _wait_finished(&"test_entrance"), "the scene still waits for the fade and finishes")


func _test_real_data() -> void:
	check(Story.validate().is_empty(), "所有章節劇本（含動畫場景）通過檢查")
	var walk_ins := 0
	for id: String in Story._scenes:
		var steps: Array = Story._scenes[id].get("steps", [])
		for index in steps.size():
			if steps[index]["do"] == "scene":
				walk_ins += _check_walk_ins(id, steps, index)
	check(walk_ins > 0, "找得到淡入後走動的演員（%d 個）" % walk_ins)
	check(CutscenePlayer._is_entrance({"do": "prop_move", "time": 0}) and not CutscenePlayer._is_entrance({"do": "prop_move", "time": 0.4}), "手上的東西在淡入前就放到手邊，要花時間移動的等淡入完")


## 淡入時演員已經在場上：接著要走進來的人，起點不能卡在畫面邊緣露出半個身體。回傳檢查了幾個人。
func _check_walk_ins(id: String, steps: Array, scene_index: int) -> int:
	var shot: Dictionary = steps[scene_index]
	var half_shot := 320.0 / float(shot.get("zoom", 1.0))
	var centre := float((shot.get("pos", [320.0, 0.0]) as Array)[0])
	var checked := 0
	var index := scene_index + 1
	while index < steps.size() and CutscenePlayer._is_entrance(steps[index]):
		var step: Dictionary = steps[index]
		index += 1
		if step["do"] != "actor":
			continue
		var next_own := steps.slice(index).filter(func(later: Dictionary) -> bool: return later["do"] == "scene" or (later.get("id") == step["id"] and later["do"] in ["move", "actor", "remove"]))
		if next_own.is_empty() or next_own[0]["do"] != "move":
			continue
		checked += 1
		var from_edge := absf(absf(float(step["pos"][0]) - centre) - half_shot)
		check(from_edge >= 11.0 * float(step.get("scale", 1.0)), "%s：「%s」走進來之前不能在畫面邊緣露出半個身體（離邊緣 %.0f）" % [id, step["id"], from_edge])
	return checked


## 疊加演出（直接蓋在遊戲畫面上）、數字計數器、道具貼圖的自發光層。
func _test_overlay_and_layers() -> void:
	_finished_ids.clear()
	var overlay := {"overlay": true, "steps": [{"do": "fx", "kind": "noise", "time": 0.1}, {"do": "wait", "time": 0.1}]}
	check(CutsceneChecker.validate("overlay", overlay, _speakers()).is_empty(), "疊加演出不需要舞台也能通過檢查")
	var player := _play(&"test_overlay", overlay, 1.0)
	# play() builds the overlay immediately; a short scene can finish before another frame.
	var backdrop := player._root.get_child(0) as ColorRect
	check(backdrop.color.a == 0.0 and player._fade.color.a == 0.0, "疊加演出不蓋黑底，遊戲畫面看得到")
	player.speed = 40.0
	check(await _wait_finished(&"test_overlay"), "疊加演出播完")

	var counter := StageLayers.create({"kind": "counter", "pos": [0, 0], "from": 10, "to": 20, "time": 1.0}, "test counter")
	check(counter != null and counter.call("current") == 10, "計數器從起始值開始")
	counter.call("_process", 0.5)
	check(counter.call("current") == 15, "計數器隨時間往上數")
	counter.call("_process", 5.0)
	check(counter.call("current") == 20, "計數器停在終點")
	counter.free()

	var motes := StageLayers.create({"kind": "motes", "count": 12, "area": [10, 20, 100, 50]}, "test motes")
	check(motes != null and motes.get("_points").size() == 12, "塵粒圖層建立固定數量的粒子")
	motes.call("_process", 30.0)
	var inside := true
	for point: Vector2 in motes.get("_points"):
		inside = inside and point.x >= 0.0 and point.x <= 100.0 and point.y >= 0.0 and point.y <= 50.0
	check(inside, "塵粒漂移後仍在指定範圍內（循環使用，不配置新物件）")
	motes.free()
	var pulsing := StageLayers.create({"kind": "glow", "pos": [0, 0], "radius": 20, "color": "#ff3322", "pulse": 1.0, "pulse_depth": 0.8}, "test pulse")
	var bright: float = pulsing.self_modulate.r
	pulsing.call("_process", 0.25)
	check(pulsing.self_modulate.r < bright * 0.5, "脈動的柔光在週期的一半暗下來")
	pulsing.free()

	var sprite := StageLayers.create({"kind": "sprite", "path": "res://art/environment/props/window_rain.png", "pos": [0, 0], "scale": 0.5}, "test sprite")
	check(sprite != null and sprite.get_child_count() == 1, "道具貼圖附帶自發光層")
	sprite.free()
	var plain := StageLayers.create({"kind": "sprite", "path": "res://art/environment/props/trash_can.png", "pos": [0, 0]}, "test sprite")
	check(plain != null and plain.get_child_count() == 0, "沒有自發光層的道具不加多餘節點")
	plain.free()


func _test_story_features() -> void:
	var previous_auto := Story.auto_skip
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_defaults := GameState.flag_defaults.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_seen := Story.progress_snapshot()
	var previous_sequences := Story._death_sequences.duplicate(true)
	check(Story.load_chapter("res://tests/fixtures/story_features.json"), "ST-3 fixture loads through the chapter API")
	for entry in [[false, false], [true, true], [0, false], [2, true], [0.0, false], [-0.5, true], ["", false], ["ask", true]]:
		GameState.set_flag(&"test_story_route", entry[0])
		check(GameState.has_flag(&"test_story_route") == entry[1], "native story truth handles scalar %s" % str(entry[0]))
		check(StoryRules.eligible({"requires_flag": "test_story_route"}, GameState.has_flag, StoryItems.owns) == entry[1], "branch prerequisites use the same scalar truth")
	GameState.set_flag(&"test_story_route", "")
	var scene: Dictionary = Story._scenes["test_story_choice"]
	check(CutsceneChecker.validate("test_story_choice", scene, Story._speakers).is_empty(), "choice and inline branches validate")
	Story.auto_skip = false
	var player := CutscenePlayer.new()
	runner.add_child(player)
	player.speed = 100.0
	player.play(&"test_story_choice", scene)
	for i in 90:
		if player.choice_active():
			break
		await frames(1)
	check(not Story.progress_snapshot().has(&"test_story_choice"), "unfinished scenes are excluded from serialized seen records")
	check(player.choice_active() and runner.get_tree().paused, "a choice waits for real input while gameplay is locked")
	check((player._choice.rows.get_child(0) as Button).has_focus(), "the first choice starts with keyboard/controller focus")
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	Input.parse_input_event(accept)
	Input.flush_buffered_events()
	await runner.get_tree().process_frame
	accept = InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = false
	Input.parse_input_event(accept)
	Input.flush_buffered_events()
	await runner.get_tree().process_frame
	check(GameState.has_flag(&"test_story_decision"), "native confirm input selects the focused ask option")
	check(GameState.has_flag(&"test_story_decision"), "selection records its flag")
	for i in 90:
		if not is_instance_valid(player):
			break
		await frames(1)
	check(not runner.get_tree().paused, "a chosen branch finishes and releases gameplay")
	player = CutscenePlayer.new()
	runner.add_child(player)
	player.speed = 100.0
	player.play(&"test_story_choice", scene)
	for i in 90:
		if player.choice_active():
			break
		await frames(1)
	check(player.choose(1), "the leave option can be selected")
	check(not GameState.has_flag(&"test_story_decision"), "the alternative choice writes false rather than another true flag")
	player.skip()
	for i in 90:
		if not is_instance_valid(player):
			break
		await frames(1)
	Story.auto_skip = true
	Story.apply_default_choices(scene)
	check(not GameState.has_flag(&"test_story_decision"), "skipping resolves an unanswered choice using the declared default")
	StoryItems.acquire(&"doc_crayon_drawing", false)
	check(StoryRules.eligible({"requires_item": "doc_crayon_drawing"}, GameState.has_flag, StoryItems.owns), "later story conditions inspect the existing inventory")
	check(not StoryRules.eligible({"requires_item": "missing_item"}, GameState.has_flag, StoryItems.owns), "missing story items cannot satisfy a condition")
	Story._seen[&"test_story_object"] = true
	Story._completed[&"test_story_object"] = true
	GameState.set_flag(&"test_story_visits", 2)
	GameState.set_flag(&"test_story_route", "ask")
	check(GameState.save_story_progress("user://test_story_progress.json"), "story flags, items and completed interactions save to disk")
	GameState.world_flags.clear()
	StoryItems._owned.clear()
	Story._seen.clear()
	check(GameState.load_story_progress("user://test_story_progress.json"), "saved story progress can be reopened")
	check(GameState.get_flag(&"test_story_visits") == 2 and Story.was_seen(&"test_story_object") and StoryItems.owns(&"doc_crayon_drawing"), "disk roundtrip retains numbers, seen objects and story items")
	check(GameState.get_flag(&"test_story_route") == "ask" and GameState.has_flag(&"test_story_route"), "string route survives disk restore and remains usable as a condition")
	var broken_file := FileAccess.open("user://test_story_progress.json", FileAccess.WRITE)
	broken_file.store_string("{ broken JSON")
	broken_file.close()
	check(not GameState.load_story_progress("user://test_story_progress.json"), "invalid JSON reports its file and line and restores safe defaults")
	GameState.restore_story_progress({"flags": {"test_story_visits": []}}, "test_bad_cutscene/save")
	check(GameState.get_flag(&"test_story_visits") == 0 and GameState.get_flag(&"test_story_decision") == false, "missing or corrupted flags restore declared defaults")
	check(GameState.get_flag(&"test_story_route") == "" and not GameState.has_flag(&"test_story_route"), "missing string route restores an empty, false default")
	var npc := NpcData.new()
	npc.id = &"test_object"
	npc.display_name = "測試物件"
	npc.kind = NpcData.Kind.OBJECT
	var talk := NpcTalk.new()
	talk.scene = &"test_story_object"
	talk.once = true
	talk.story_item = StoryItems.find(&"old_k_order")
	npc.talks = [talk]
	check(npc.validate().is_empty(), "an investigation can award an ordinary story item using existing NpcTalk data")
	check(npc.pick_talk(0, func(_id: StringName) -> bool: return false) == 0 and npc.pick_talk(0, func(_id: StringName) -> bool: return true) == -1, "a once-only investigation cannot be counted twice")
	talk.requires_item = &"doc_crayon_drawing"
	check(npc.pick_talk(0, func(_id: StringName) -> bool: return false, 0, GameState.has_flag, func(_id: StringName) -> bool: return false) == -1, "investigation item requirements block unavailable lines")
	check(not Story.validate_death_sequences("test", [{"steps": [{"kind": "unknown", "time": []}]}]).is_empty(), "startup validation catches malformed death sequence positions")
	var first := Story.death_sequence(&"ch1_kasa", 1)
	var second := Story.death_sequence(&"ch1_kasa", 2)
	var third := Story.death_sequence(&"ch1_kasa", 3)
	check(first.steps.size() == 4 and second.steps.size() == 2 and third.skippable, "first death is complete, second is shorter, third is skippable")
	var screen := DeathScreen.new()
	screen.sequence = first
	screen.setup({"title": "記憶卡", "text": "測試記憶。"}, true)
	runner.add_child(screen)
	check(screen.sequence_index == 0, "death sequence starts with the first line")
	for i in 240:
		if screen.sequence_complete:
			break
		await frames(1)
	check(screen.sequence_complete and screen.sequence_index == 3, "death sequence reaches the memory card in order")
	screen.queue_free()
	await frames(2)
	var table := ContinuityAudit.flag_table({"test": scene}, {}, {})
	check(table.has("test_story_route") and table.test_story_route.writes.size() == 2 and table.test_story_route.reads.size() == 1, "continuity audit reads both string-route writes and the branch condition")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_story_progress.json"))
	Story._scenes.erase("test_story_choice")
	Story._scenes.erase("test_story_object")
	Story._scene_chapter.erase("test_story_choice")
	Story._scene_chapter.erase("test_story_object")
	Story._death_sequences = previous_sequences
	GameState.flag_defaults = previous_defaults
	GameState.world_flags = previous_flags
	StoryItems.restore(previous_items)
	Story.restore_progress(previous_seen)
	Story.auto_skip = previous_auto


## ST-3：故事分得出「曾取得」與「目前持有」的原件；交付只在場景播完才生效，取消、略過預設或重播都不會交出或復生原件。
func _test_story_custody() -> void:
	const DISK := &"ch1_data_disk"
	var previous_auto := Story.auto_skip
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_defaults := GameState.flag_defaults.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_seen := Story.progress_snapshot()
	for id in ["test_story_choice", "test_story_object", "test_story_handoff", "test_story_handoff_choice"]:
		Story._scenes.erase(id)
		Story._scene_chapter.erase(id)
	check(Story.load_chapter("res://tests/fixtures/story_features.json"), "custody fixture loads through the chapter API")
	check(Story.validate().is_empty(), "custody fixture scenes pass startup validation")
	var held_only := StoryItems.snapshot()
	held_only["owned"] = [String(DISK)]
	held_only["held"] = [String(DISK)]
	held_only["transferred"] = []
	held_only["unseen"] = []
	check(StoryItems.restore(held_only) and StoryItems.holds(DISK), "custody: the run starts this check holding the original disk")
	check(StoryRules.eligible({"requires_held_item": "ch1_data_disk"}, GameState.has_flag, StoryItems.owns), "custody: a held original satisfies the held condition")
	check(not StoryRules.eligible({"requires_transferred_item": "ch1_data_disk"}, GameState.has_flag, StoryItems.owns), "custody: an undelivered original is not treated as handed over")
	check(not StoryRules.eligible({"unless_held_item": "ch1_data_disk"}, GameState.has_flag, StoryItems.owns), "custody: unless_held blocks while the original is in hand")

	# 取消：場景開始後在播完前被死亡打斷，原件仍在手上、完成旗標不寫。
	Story.auto_skip = false
	check(Story.play(&"test_story_handoff", false), "custody: the handoff scene starts while the disk is held")
	await frames(2)
	Story.reset_active_presentation(&"death")
	await frames(2)
	check(StoryItems.holds(DISK) and not StoryItems.was_transferred(DISK) and not GameState.has_flag(&"test_story_handed"), "custody: cancelling an unfinished handoff keeps the original and writes no result")

	# 選項延後交付：選了「交出」但場景被取消，仍不交出；略過時用預設「留著」，也不交出。
	check(Story.play(&"test_story_handoff_choice", false), "custody: the confirmation scene starts")
	var player: CutscenePlayer = null
	for i in 120:
		player = Story._player
		if is_instance_valid(player) and player.choice_active():
			break
		await frames(1)
	check(is_instance_valid(player) and player.choose(0), "custody: the player can explicitly choose to hand over the disk")
	check(StoryItems.holds(DISK), "custody: choosing to hand over waits for the scene to finish")
	Story.reset_active_presentation(&"leave")
	await frames(2)
	check(StoryItems.holds(DISK) and not StoryItems.was_transferred(DISK), "custody: leaving mid-confirmation cancels the pending delivery")
	Story.auto_skip = true
	check(Story.play(&"test_story_handoff_choice", false), "custody: a skipped confirmation still plays its defaults")
	await frames(3)
	check(StoryItems.holds(DISK), "custody: skipping resolves to keeping the disk, never an implied delivery")

	# 明確確認並播完：交出原件；歷史仍在。
	Story.auto_skip = false
	check(Story.play(&"test_story_handoff_choice", false), "custody: the confirmation scene starts again")
	for i in 120:
		player = Story._player
		if is_instance_valid(player) and player.choice_active():
			break
		await frames(1)
	check(is_instance_valid(player) and player.choose(0), "custody: the delivery is confirmed")
	for i in 240:
		if not Story.is_cinematic_active():
			break
		await frames(1)
	check(not StoryItems.holds(DISK) and StoryItems.was_transferred(DISK) and StoryItems.owns(DISK), "custody: a finished confirmed delivery hands over the original but keeps its history")
	check(StoryRules.eligible({"requires_transferred_item": "ch1_data_disk"}, GameState.has_flag, StoryItems.owns) and StoryRules.eligible({"requires_item": "ch1_data_disk"}, GameState.has_flag, StoryItems.owns) and StoryRules.eligible({"unless_held_item": "ch1_data_disk"}, GameState.has_flag, StoryItems.owns), "custody: story conditions now see obtained, not held, and transferred")

	# 重播與續玩：場景不能再交一次，原件不會因為取得流程或讀檔回到手上。
	Story.auto_skip = true
	check(not Story.play(&"test_story_handoff", false), "custody: a delivery scene refuses to replay once the original is gone")
	check(not StoryItems.acquire(DISK, false) and not StoryItems.holds(DISK), "custody: pickups and scene grants cannot recreate the delivered original")
	Story.reset_active_presentation(&"death")
	check(StoryItems.was_transferred(DISK) and not StoryItems.holds(DISK), "custody: a later death keeps the completed delivery")
	var wire: Variant = JSON.parse_string(JSON.stringify(StoryItems.snapshot()))
	StoryItems.restore(held_only)
	check(StoryItems.restore(wire) and StoryItems.was_transferred(DISK) and not StoryItems.holds(DISK), "custody: a saved and continued run keeps the disk delivered")

	# 場景層級交付：播完同時寫旗標與交付；交付前原件不在就整段不生效。
	StoryItems.restore(held_only)
	GameState.set_flag(&"test_story_handed", false)
	check(Story.play(&"test_story_handoff", false), "custody: a scene-level delivery starts")
	await frames(3)
	check(GameState.has_flag(&"test_story_handed") and StoryItems.was_transferred(DISK), "custody: scene completion writes its flag and delivery together")
	StoryItems.restore(held_only)
	GameState.set_flag(&"test_story_handed", false)
	StoryItems._held.erase(DISK)
	Story._scenes["test_bad_cutscene_handoff"] = Story._scenes["test_story_handoff"]
	Story._apply_scene_results(&"test_bad_cutscene_handoff")
	Story._scenes.erase("test_bad_cutscene_handoff")
	check(not GameState.has_flag(&"test_story_handed"), "custody: a delivery that lost its original writes no partial result")

	# 資料檢查與人物對話條件。
	check(not StoryRules.validate_transfers("x", {"transfer_items": ["no_such_item"]}).is_empty() and not StoryRules.validate_transfers("x", {"transfer_items": []}).is_empty(), "custody: unknown or empty transfer lists are reported with their location")
	var bad_default := {"options": [{"id": "give", "text": "交出。", "transfer_items": ["ch1_data_disk"]}, {"id": "keep", "text": "留著。"}], "default": "give"}
	check(Array(StoryRules.validate_choice("x", bad_default)).any(func(p: String) -> bool: return p.contains("default")), "custody: a default option may not hand over an original")
	var npc := NpcData.new()
	npc.id = &"test_counter"
	var before_talk := NpcTalk.new()
	before_talk.scene = &"test_story_object"
	before_talk.requires_held_item = DISK
	var after_talk := NpcTalk.new()
	after_talk.scene = &"test_story_object"
	after_talk.requires_transferred_item = DISK
	npc.talks = [before_talk, after_talk]
	var holding := func(kind: StringName, _id: StringName) -> bool: return kind == &"held"
	var delivered := func(kind: StringName, _id: StringName) -> bool: return kind == &"transferred"
	var never := func(_id: StringName) -> bool: return false
	check(npc.pick_talk(0, never, 0, GameState.has_flag, never, holding) == 0 and npc.pick_talk(0, never, 0, GameState.has_flag, never, delivered) == 1, "custody: NPC talks switch between holding and delivered lines")

	for id in ["test_story_choice", "test_story_object", "test_story_handoff", "test_story_handoff_choice"]:
		Story._scenes.erase(id)
		Story._scene_chapter.erase(id)
	GameState.flag_defaults = previous_defaults
	GameState.world_flags = previous_flags
	StoryItems.restore(previous_items)
	Story.restore_progress(previous_seen)
	Story.auto_skip = previous_auto


## ST-3：整樹格式在任何事實讀取之前拒絕，不讓 not／any／all 把壞分支放行。
func _test_story_condition_boundary() -> void:
	var calls := [0]
	var reader := func(_kind: StringName, _id: StringName) -> Variant:
		calls[0] += 1
		return true
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_progress := Progression.snapshot()
	var previous_seen := Story.progress_snapshot()
	for condition: Variant in [null, true, [], {"flag": "ready", "equals": null}, {"not": {"flag": "ready", "equals": null}}, {"unknown": true}, {"not": {"unknown": true}},
			{"any": [{}, {"unknown": true}]}, {"any": [{"flag": "ready"}, {"unknown": true}]},
			{"all": [{"flag": "ready", "equals": false}, {"unknown": true}]},
			{"not": {"any": []}}, {"all": {}}, {"not": []}, {"all": [{}], "extra": true},
			{"flag": 7}, {"flag": ""}, {"flag": "bad id"}, {"flag": "ready", "equals": []},
			{"flag": "ready", "equals": INF}, {"flag": "ready", "equals": NAN},
			{"item": {}}, {"receipt": "ch2.settled"}, {"receipt": "ch2.settled", "status": "other"},
			{"account": "chapter3", "equals": []}, {"item": "disk", "extra": false}]:
		calls[0] = 0
		check(not StoryRules.condition_error(condition).is_empty(), "condition boundary rejects malformed schema before evaluation")
		check(not StoryRules.holds(condition, reader, "test_bad_cutscene/condition") and calls[0] == 0, "malformed branches cannot read facts or acquire eligibility")
	check(StoryRules.condition_error({"any": [{}, {"not": {"unknown": true}}]}, "scene.when").begins_with("scene.when.any[1].not.unknown:"), "condition errors identify the exact nested field and source context")
	check(StoryRules.holds({}, reader) and not StoryRules.holds({"not": {}}, reader), "empty condition keeps its original identity under not")
	check(StoryRules.holds({"flag": "ready"}, reader), "omitted flag equals keeps the existing true default")
	var missing := func(_kind: StringName, _id: StringName) -> Variant: return null
	for expected: Variant in [false, "", 0, 0.0, "unset"]:
		check(StoryRules.holds({"flag": "missing", "equals": expected}, missing), "missing runtime flags keep their original null/default comparison")
	var name := func(_kind: StringName, _id: StringName) -> Variant: return &"choice"
	check(StoryRules.holds({&"flag": &"name", &"equals": "choice"}, name), "StringName names and scalar comparison remain compatible")
	check(StoryRules.holds({"flag": "number", "equals": 2.0}, func(_kind: StringName, _id: StringName) -> Variant: return 2), "runtime numeric comparison remains value-based")
	check(StoryRules.holds({"receipt": "ch2.future.settled", "status": "recorded"}, reader), "runtime receipt schema is not restricted to the first chapter's seven IDs")
	check(StoryRules.holds({"account": "chapter3", "equals": "chapter3_done"}, func(_kind: StringName, _id: StringName) -> Variant: return "chapter3_done"), "candidate account facts remain supplied by the caller")
	var leaf := {"flag": "ready"}
	calls[0] = 0
	check(StoryRules.holds({"all": [leaf, leaf]}, reader) and calls[0] == 2 and leaf == {"flag": "ready"}, "shared valid children preserve both reader calls and input bytes")
	var deep: Dictionary = {}
	for i in 15:
		deep = {"not": deep}
	check(StoryRules.condition_error(deep).is_empty() and not StoryRules.condition_error({"not": deep}).is_empty(), "runtime condition depth keeps the shared 16-node limit")
	var groups: Array = []
	for i in 32:
		var children: Array = []
		for j in (7 if i < 31 else 6):
			children.append({})
		groups.append({"all": children})
	check(StoryRules.condition_error({"all": groups}).is_empty(), "exactly 256 condition occurrences are accepted")
	groups[31]["all"].append({})
	check(not StoryRules.condition_error({"all": groups}).is_empty(), "the 257th occurrence is rejected even when every child is true")
	var width: Array = []
	for i in 32:
		width.append({})
	check(StoryRules.condition_error({"any": width}).is_empty(), "32 valid alternatives remain supported")
	width.append({})
	check(not StoryRules.condition_error({"any": width}).is_empty(), "a 33rd alternative is rejected before true short-circuit")
	var cycle: Dictionary = {}
	cycle["not"] = cycle
	check(not StoryRules.condition_error(cycle).is_empty(), "cyclic condition is bounded and safely rejected")
	cycle.clear()
	var object := RefCounted.new()
	check(not StoryRules.condition_error({object: true}).is_empty() and not StoryRules.condition_error({"flag": object}).is_empty(), "objects cannot enter condition keys or scalar names")
	var bad := {"any": [{}, {"test_bad_cutscene_unknown": true}]}
	Story._scenes["test_bad_cutscene_boundary_target"] = {"when": bad}
	check(not Story.scene_available(&"test_bad_cutscene_boundary_target"), "the actual scene-availability gate rejects a hidden malformed branch")
	Story._scenes["test_bad_cutscene_boundary_target"] = {}
	Story._scenes["test_bad_cutscene_boundary_route"] = {"mode": "dispatch", "routes": [{"target": "test_bad_cutscene_boundary_target", "when": bad}]}
	check(Story.resolve_dispatch(&"test_bad_cutscene_boundary_route") == &"", "the actual dispatcher cannot select a malformed true-any route")
	var options := StoryRules.options({"options": [{"id": "bad", "when": bad}, {"id": "good"}]}, GameState.has_flag, StoryItems.owns)
	check(options.size() == 1 and options[0]["id"] == "good" and not StoryRules.eligible({"when": bad}, GameState.has_flag, StoryItems.owns), "choice and inline-branch gates share the same fail-closed boundary")
	Story._scenes.erase("test_bad_cutscene_boundary_target")
	Story._scenes.erase("test_bad_cutscene_boundary_route")
	check(GameState.world_flags == previous_flags and StoryItems.snapshot() == previous_items and Progression.snapshot() == previous_progress and Story.progress_snapshot() == previous_seen, "condition rejection leaves actual flags, custody, wallet and story progress unchanged")


## ST-3: invalid facts cannot become eligibility through not or short-circuit.
func _test_story_fact_boundary() -> void:
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_progress := Progression.snapshot()
	var previous_seen := Story.progress_snapshot()
	var previous_scenes := Story._scenes.duplicate(true)
	var previous_sources := Story._scene_sources.duplicate()
	var previous_chapters := Story._scene_chapter.duplicate()
	var previous_runtime := Story.outcomes.runtime_facts.duplicate(true)
	var previous_producers := Story.outcomes._condition_producers.duplicate()
	var previous_reports := Story.outcomes._condition_reports.duplicate()
	var previous_ledger: StoryTransactionLedger = Progression._story_transactions
	var where := "test_bad_cutscene/facts"
	for leaf: Dictionary in [{"flag":"test_bad_cutscene_missing_fact","equals":true}, {"item":"test_bad_cutscene_missing_item"}, {"receipt":"test_bad_cutscene.missing_receipt","status":"recorded"}]:
		check(not StoryRules.holds({"not":leaf}, Callable(), where), "unknown default fact cannot be inverted into eligibility")
		check(not StoryRules.holds({"not":leaf}, Story.fact, where), "an explicit default-owner alias cannot bypass fact admission")
		check(not StoryRules.holds({"any":[{},leaf]}, Callable(), where), "a true alternative cannot hide an unknown default fact")
		check(not StoryRules.holds({"all":[{"not":{}},leaf]}, Callable(), where), "a false alternative still validates later facts")
	check(not StoryRules.holds({"any":[{}, {"flag":"test_bad_cutscene_missing_fact","equals":true}]}, Callable(Story,"fact"),where), "exact default Callable identity retains full-tree evidence checks")
	GameState.world_flags["test_bad_cutscene_missing_fact"] = true
	check(not StoryRules.holds({"flag":"test_bad_cutscene_missing_fact"}, Callable(), where), "an unregistered live value cannot declare its own condition name")
	var produced := {"for_chapter":"test_bad_cutscene", "scenes":{"test_bad_cutscene_producer":{"mode":"radio", "lines":[{"speaker":"rin","text":"測試。"}], "set_flags":["test_bad_cutscene_known_producer"]}}}
	var produced_bytes := var_to_bytes(produced)
	var chapter := JSON.new()
	chapter.parse(JSON.stringify(produced))
	chapter.take_over_path("res://test_bad_cutscene_fact_producer.json")
	check(Story.load_chapter(chapter.resource_path), "condition producers register through the actual chapter loader")
	check(StoryRules.holds({"flag":"test_bad_cutscene_known_producer","equals":false}), "a registered legacy producer's not-yet-written flag keeps its missing default")
	check(var_to_bytes(produced)==produced_bytes, "condition producer registration does not modify authored input")
	var duplicate := JSON.new()
	duplicate.parse(JSON.stringify({"for_chapter":"test_bad_cutscene", "scenes":{"test_bad_cutscene_producer":{"set_flags":["test_bad_cutscene_ignored_producer"]}}}))
	duplicate.take_over_path("res://test_bad_cutscene_ignored_producer.json")
	Story.load_chapter(duplicate.resource_path)
	check(not Story.outcomes._condition_producers.has("test_bad_cutscene_ignored_producer"), "a rejected duplicate scene cannot declare new fact names")
	var same_path := JSON.new()
	same_path.parse(JSON.stringify({"for_chapter":"test_bad_cutscene", "scenes":{"test_bad_cutscene_producer":{"set_flags":["test_bad_cutscene_same_path_ignored"]}}}))
	same_path.take_over_path("res://test_bad_cutscene_fact_producer.json")
	var same_input := var_to_bytes(same_path.data)
	Story.load_chapter(same_path.resource_path)
	check(not Story.outcomes._condition_producers.has("test_bad_cutscene_same_path_ignored") and Story.outcomes._condition_producers.has("test_bad_cutscene_known_producer"), "same-path rejected replacement cannot extend the actual producer registry")
	check(var_to_bytes(same_path.data)==same_input, "same-path rejected producer input remains untouched")
	var invalid := {"not":{"flag":"test_bad_cutscene_missing_fact","equals":true}}
	Story._scenes["test_bad_cutscene_fact_scene"] = {"when":invalid}
	check(not Story.scene_available(&"test_bad_cutscene_fact_scene"), "the actual scene gate rejects unresolved default facts")
	Story.outcomes.runtime_facts["test_bad_cutscene_provider"] = "no_such_provider"
	check(not StoryRules.holds({"not":{"flag":"test_bad_cutscene_provider"}}, Callable(), where), "a declared invalid runtime provider is not a false fact")
	Story.outcomes.runtime_facts["test_bad_cutscene_context"] = "context:test_bad_cutscene_absent"
	check(StoryRules.holds({"not":{"flag":"test_bad_cutscene_context"}}, Callable(), where), "missing legitimate context remains an ordinary false value")
	var live := {"flag":"ch1_true_death_record_known","equals":true}
	check(StoryRules.holds(live,Story.fact,where), "a valid explicit default-owner alias keeps its actual live value")
	var holder := Node.new()
	var callback := Callable(holder, "is_inside_tree").unbind(2)
	check(not StoryRules.holds(live, callback, where), "a valid candidate callback keeps overriding the live provider")
	holder.free()
	check(not callback.is_null() and not callback.is_valid() and not StoryRules.holds(live, callback, where), "a stale non-null callback is rejected without falling back to live facts")
	var calls := [0]
	var reader := func(_kind: StringName, id: StringName) -> Variant:
		calls[0] += 1
		return [] if id==&"test_bad_cutscene_bad_value" else true
	var good := {"flag":"first","equals":true}
	var bad := {"flag":"test_bad_cutscene_bad_value","equals":true}
	check(not StoryRules.holds({"any":[good,bad]},reader,where) and calls[0]==2, "true-any inspects each necessary fact once and rejects a later bad value")
	calls[0]=0
	check(not StoryRules.holds({"all":[{"not":good},bad]},reader,where) and calls[0]==2, "false-all also inspects the later fact once")
	calls[0]=0
	check(StoryRules.holds({"any":[good,good]},reader,where) and calls[0]==2, "full valid-any intentionally reads both occurrences exactly once")
	for value: Variant in [[], {}, INF, NAN]:
		var invalid_value := func(_kind: StringName,_id: StringName) -> Variant:return value
		check(not StoryRules.holds({"not":good},invalid_value,where), "nonfinite or nonscalar candidate facts cannot pass not")
	var missing := StoryTransactionLedger.new()
	Progression._story_transactions = missing
	var receipt := {"receipt":"ch1.daily_dinner","status":"recorded"}
	check(StoryRules.holds({"not":receipt},Callable(),where), "a canonical empty ledger has an ordinary missing receipt")
	check(StoryRules.holds({"account":"ch1_lounge","equals":"none"},Callable(),where), "a canonical empty ledger still projects none")
	check(not StoryRules.holds({"account":"test_bad_cutscene_account","equals":"none"},Callable(),where), "an unknown default account cannot alias the meal account")
	var later := {"receipt":"ch1.revival_meal.later_pay","status":"recorded"}
	check(StoryRules.holds({"not":later},Callable(),where), "canonical receipt resources outside chapter operation maps remain declared")
	var cache := {}
	var proof := Story.outcomes._condition_ledger(cache)
	check(proof["valid"] and is_same(proof,Story.outcomes._condition_ledger(cache)), "one root cache reuses exactly the same ledger proof")
	var locked := StoryTransactionLedger.new()
	locked.restore({"version":999,"receipts":{}},true,"test_bad_cutscene/locked")
	Progression._story_transactions = locked
	check(not StoryRules.holds({"not":receipt},Callable(),where), "untrusted receipt status remains invalid under not")
	check(not StoryRules.holds({"any":[{},receipt]},Callable(),where), "a true alternative cannot hide a locked ledger")
	check(not StoryRules.holds({"not":receipt},Story.fact,where), "an explicit default alias retains untrusted-ledger rejection")
	var resource := load("res://data/story_transactions/ch1_daily_dinner.tres") as StoryTransactionData
	var descriptor := resource.descriptor()
	var recorded := StoryTransactionLedger.new()
	recorded.restore({"version":1,"receipts":{"ch1.daily_dinner":{"definition_fingerprint":descriptor["fingerprint"],"credits_delta":descriptor["credits_delta"]}}},true)
	Progression._story_transactions = recorded
	check(StoryRules.holds(receipt,Callable(),where), "current canonical recorded receipt is admitted")
	var original_delta := resource.credits_delta
	resource.credits_delta += 1
	check(not StoryRules.holds(receipt,Callable(),where), "the next root verifies current resource descriptors instead of a stale trusted cache")
	resource.credits_delta = original_delta
	check(StoryRules.holds(receipt,Callable(),where), "restoring the actual current definition restores receipt validity")
	var local_owner := StoryOutcomes.new()
	local_owner.report_condition(where+".flag: repeated")
	local_owner.report_condition(where+".flag: repeated")
	check(local_owner._condition_reports.size()==1, "repeated condition errors are reported once per owner")
	for i in StoryConditionTree.MAX_FACTS - 1:
		local_owner._condition_reports[str(i)] = true
	var report_count := local_owner._condition_reports.size()
	local_owner.report_condition(where+".flag: bounded")
	check(report_count==StoryConditionTree.MAX_FACTS and local_owner._condition_reports.size()==report_count, "condition-report memory remains bounded")
	local_owner.clear()
	check(local_owner._condition_reports.is_empty() and not local_owner._condition_catalog_loaded, "chapter reload clears diagnostic and definition-cache lifecycle")
	Progression._story_transactions = previous_ledger
	GameState.world_flags = previous_flags
	Story._scenes = previous_scenes
	Story._scene_sources = previous_sources
	Story._scene_chapter = previous_chapters
	Story.outcomes.runtime_facts = previous_runtime
	Story.outcomes._condition_producers = previous_producers
	Story.outcomes._condition_reports = previous_reports
	check(GameState.world_flags==previous_flags and StoryItems.snapshot()==previous_items and Progression.snapshot()==previous_progress and Story.progress_snapshot()==previous_seen, "fact validation leaves actual flag/item/wallet/progress state unchanged")


func _test_story_derived_boundary() -> void:
	var original_flags := GameState.world_flags.duplicate(true)
	var original_sources := Story.outcomes.derived_flags.duplicate(true)
	var original_reports := Story.outcomes._condition_reports.duplicate()
	var original_ledger: StoryTransactionLedger = Progression._story_transactions
	var items := StoryItems.snapshot()
	var wallet := Progression.snapshot()
	var progress := Story.progress_snapshot()
	var a := "test_bad_cutscene_derived_a"
	var b := "test_bad_cutscene_derived_b"
	var where := "test_bad_cutscene/derived"
	var inverted := {"not":{"flag":a,"equals":true}}
	GameState.world_flags[a] = false
	for source: Variant in [{"flag":"test_bad_cutscene_unknown_derived_source","equals":true}, {"not":{"unknown":true}}, []]:
		Story.outcomes.derived_flags = {a:source}
		var input := var_to_bytes(source)
		check(not StoryRules.holds(inverted,Callable(),where), "invalid derived provenance cannot become eligibility through not")
		check(var_to_bytes(source)==input and GameState.world_flags[a]==false, "provenance checking preserves the source and stored scalar")
	Story.outcomes.derived_flags = {a:{"flag":b,"equals":true},b:{"flag":a,"equals":true}}
	check(not StoryRules.holds(inverted,Callable(),where), "cycles across registered derived sources are rejected within one root")
	Story.outcomes.derived_flags = {a:{"flag":a,"equals":true}}
	check(not StoryRules.holds(inverted,Callable(),where), "a self-referencing derived source cannot restart condition evaluation")
	GameState.world_flags[a] = true
	var deep: Dictionary = {}
	for i in 14:
		deep = {"not":deep}
	Story.outcomes.derived_flags = {a:deep}
	check(StoryRules.holds({"flag":a,"equals":true},Callable(),where), "expanded source depth16 remains valid while preserving stored true")
	Story.outcomes.derived_flags[a] = {"not":deep}
	check(not StoryRules.holds({"flag":a,"equals":true},Callable(),where), "expanded source depth17 cannot obtain a fresh root budget")
	var groups: Array = []
	for i in 32:
		var children: Array = []
		for j in (7 if i<31 else 5):
			children.append({})
		groups.append({"all":children})
	Story.outcomes.derived_flags = {a:{"all":groups}}
	check(StoryRules.holds({"flag":a,"equals":true},Callable(),where), "exactly256 combined root and source occurrences remain valid")
	groups[31]["all"].append({})
	check(not StoryRules.holds({"flag":a,"equals":true},Callable(),where), "the combined257th occurrence is rejected")
	Story.outcomes.derived_flags = {a:{"not":{}}}
	var changes: Array = []
	var on_change := func(id: StringName,value: Variant) -> void: changes.append([id,value])
	GameState.flag_changed.connect(on_change)
	check(StoryRules.holds({"flag":a,"equals":true},Callable(),where) and GameState.world_flags[a]==true and changes.is_empty(), "a valid false formula does not replace or publish its stored true value during reads")
	Story.outcomes.derived_flags[a] = {"flag":"test_bad_cutscene_unknown_derived_source","equals":true}
	Story.outcomes.refresh_derived()
	check(GameState.world_flags[a]==true and changes.is_empty(), "invalid refresh preserves and does not publish over the last stored scalar")
	Story.outcomes.derived_flags[a] = {"not":{}}
	Story.outcomes.refresh_derived()
	check(GameState.world_flags[a]==false and changes.size()==1 and changes[0]==[StringName(a),false], "valid explicit refresh keeps its original update and signal behavior")
	GameState.flag_changed.disconnect(on_change)
	var missing := StoryTransactionLedger.new()
	Progression._story_transactions = missing
	Story.outcomes.derived_flags = {a:{"receipt":"ch1.daily_dinner","status":"recorded"}}
	check(StoryRules.holds(inverted,Callable(),where), "a valid missing source receipt remains ordinary false, not invalid")
	var locked := StoryTransactionLedger.new()
	locked.restore({"version":999,"receipts":{}},true,"test_bad_cutscene/derived_locked")
	Progression._story_transactions = locked
	check(not StoryRules.holds(inverted,Callable(),where), "locked ledger provenance cannot be laundered through a stored derived false")
	Progression._story_transactions = original_ledger
	GameState.world_flags = original_flags
	Story.outcomes.derived_flags = original_sources
	Story.outcomes._condition_reports = original_reports
	check(StoryItems.snapshot()==items and Progression.snapshot()==wallet and Story.progress_snapshot()==progress and GameState.world_flags==original_flags, "derived proof and controlled refresh restore actual owner state")


## ST-9：正式劇本的執行期契約——分派、前置條件、段尾結果與交易、交易失敗改接、選項接續、衍生旗標、
## 情境事實、關卡機關與取得物品的旗標、人物出現條件、一般復原旗標。
func _test_story_runtime() -> void:
	const IDS := ["test_rt_gate", "test_rt_before", "test_rt_after", "test_rt_order", "test_rt_pay", "test_rt_short", "test_rt_pick", "test_rt_ctx", "test_rt_ctx_check"]
	var previous_auto := Story.auto_skip
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_defaults := GameState.flag_defaults.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_progress := Progression.snapshot()
	var previous_seen := Story.progress_snapshot()
	var previous_derived := Story.outcomes.derived_flags.duplicate(true)
	var previous_facts := Story.outcomes.runtime_facts.duplicate(true)
	Progression.reset_run()
	check(Story.load_chapter("res://tests/fixtures/story_runtime.json"), "runtime fixture loads through the chapter API")
	check(Story.validate().is_empty(), "runtime fixture passes startup validation: %s" % [Story.validate()])
	Story.auto_skip = true
	# 分派與前置條件：第一次走「之前」，結果生效後再來就走「之後」。
	check(Story.resolve_dispatch(&"test_rt_gate") == &"test_rt_before" and not Story.scene_available(&"test_rt_after"), "dispatch picks the first route whose condition holds")
	check(Story.play(&"test_rt_gate"), "a dispatch entry starts its resolved scene")
	await frames(3)
	check(GameState.get_flag(&"test_rt_a") == true and not Story.was_seen(&"test_rt_gate"), "completion results apply and the dispatcher itself is not recorded as seen")
	check(Story.play(&"test_rt_gate"), "the same entry resolves again after progress")
	await frames(3)
	check(GameState.get_flag(&"test_rt_b") == true and GameState.get_flag(&"test_rt_both") == true, "derived flags are recomputed after results apply")
	# 交易：點餐成立帳單；現金不足時改接不足額場景、整段不生效；有錢時一起扣款與寫旗標。
	check(Story.play(&"test_rt_order", false), "the order scene starts")
	await frames(3)
	check(Story.outcomes.account_state(&"ch1_lounge") == "open200", "an explicit order records the open 200 bill")
	check(Story.play(&"test_rt_pay", false), "the payment scene starts")
	await frames(6)
	check(Story.was_seen(&"test_rt_short") and not GameState.has_flag(&"test_rt_paid") and Story.outcomes.account_state(&"ch1_lounge") == "open200" and Progression.credits == 0, "insufficient credits route to the shortfall scene and apply nothing")
	Progression.add_credits(500)
	check(Story.play(&"test_rt_pay", false), "the payment scene starts again with enough credits")
	await frames(3)
	check(GameState.has_flag(&"test_rt_paid") and Story.outcomes.account_state(&"ch1_lounge") == "paid200" and Progression.credits == 300, "payment, receipt and flag apply together")
	# 選項接續：選了才接下一段；略過時用預設「留著」。
	Story.reset_progress()
	GameState.set_flag(&"test_rt_a", false)
	check(Story.play(&"test_rt_pick", false), "the choice scene starts while skipping")
	await frames(3)
	check(not Story.was_seen(&"test_rt_before") and GameState.get_flag(&"test_rt_choice") == "unset", "skipping a choice uses the safe default and does not continue")
	Story.auto_skip = false
	check(Story.play(&"test_rt_pick", false), "the choice scene starts for real input")
	var player: CutscenePlayer = null
	for i in 120:
		player = Story._player
		if is_instance_valid(player) and player.choice_active():
			break
		await frames(1)
	check(is_instance_valid(player) and player.choose(0), "the player picks the option with a continuation")
	for i in 240:
		if Story.is_cinematic_active() and not (is_instance_valid(Story._player) and Story._player.is_running()):
			Story.skip_cinematic()
		if not Story.is_cinematic_active():
			break
		await frames(1)
	check(Story.was_seen(&"test_rt_before") and GameState.get_flag(&"test_rt_choice") == "go" and GameState.get_flag(&"test_rt_a") == true, "the chosen option continues into its target scene and applies its results")
	# 情境事實：只在這一串演出裡成立。
	Story.auto_skip = true
	check(Story.play(&"test_rt_ctx", false), "the context scene starts")
	await frames(6)
	check(GameState.has_flag(&"test_rt_ctx_seen") and Story.fact(&"flag", &"test_rt_first") == false, "a context fact enables its chained follow-up and clears when the chain ends")
	check(not Story.scene_available(&"test_rt_ctx_check"), "outside the chain the context-only follow-up is unavailable")
	# 關卡機關與取得物品寫入的世界旗標。
	var level_data := LevelData.new()
	level_data.channel_done_flags = {&"test_rt_channel": &"test_rt_done"}
	level_data.channel_cleared_flags = {&"test_rt_channel": &"test_rt_cleared"}
	var level := Level.new()
	level.configure(level_data)
	level._on_channel_toggled(&"test_rt_channel", true)
	check(GameState.has_flag(&"test_rt_done") and not GameState.has_flag(&"test_rt_cleared"), "a real channel activation writes its level flag")
	level._on_channel_toggled(&"test_rt_channel", false)
	check(GameState.has_flag(&"test_rt_cleared"), "a channel release writes its cleared flag")
	level.free()
	GameState.set_flag(&"ledger_disk_obtained", false)
	var empty_items := StoryItems.snapshot()
	for key in ["owned", "held", "transferred", "unseen"]:
		empty_items[key] = []
	StoryItems.restore(empty_items)
	check(StoryItems.acquire(&"ch1_data_disk", false) and GameState.has_flag(&"ledger_disk_obtained"), "acquiring the disk writes its acquire flag")
	# 人物出現條件與一般復原旗標。
	var npc := NpcData.new()
	npc.spawn_requires_flag = &"test_rt_a"
	npc.spawn_unless_flag = &"test_rt_b"
	var reader := func(flags: Dictionary) -> Callable: return func(flag: StringName) -> bool: return flags.get(flag, false)
	check(not npc.should_spawn(reader.call({})) and npc.should_spawn(reader.call({&"test_rt_a": true})) and not npc.should_spawn(reader.call({&"test_rt_a": true, &"test_rt_b": true})), "npc presence follows its spawn flags")
	GameState.set_flag(&"ch1_booth_restoration_done", false)
	Story.note_ordinary_restoration(&"ch1_kasa")
	check(GameState.has_flag(&"ch1_booth_restoration_done"), "an ordinary booth restoration writes the chapter's restoration flag")
	for id in IDS:
		Story._scenes.erase(id)
		Story._scene_chapter.erase(id)
	Story.outcomes.derived_flags = previous_derived
	Story.outcomes.runtime_facts = previous_facts
	GameState.flag_defaults = previous_defaults
	GameState.world_flags = previous_flags
	StoryItems.restore(previous_items)
	Progression.restore(previous_progress, false)
	Story.restore_progress(previous_seen)
	Story.auto_skip = previous_auto


## NE-530：每一段過場裡的每一個坐姿，臀部要落在登記的座位座面上（半個像素內）、在座面範圍內、靠到椅背，腳踩地或是彎膝坐姿的腿；
## 把椅子或坐的人移開一格（16 像素），或座面抬高一像素，檢查都要抓得到。
func _test_seat_contacts() -> void:
	var scan := preload("res://tools/seat_contact_scan.gd")
	var results: Array[Dictionary] = await scan.scan_all(runner)
	var bad := results.filter(func(r: Dictionary) -> bool: return not str(r["problem"]).is_empty())
	check(results.size() > 30, "量到所有過場的坐姿（%d 個）" % results.size())
	check(bad.is_empty(), "所有坐姿都坐在座位上：%s" % ["；".join(PackedStringArray(bad.slice(0, 6).map(func(r: Dictionary) -> String: return "%s 第 %d 步 %s：%s" % [r["scene"], r["step"], r["actor"], r["problem"]])))])
	# 負面：鄭坐在右椅上，椅子或人移開一格、座面抬高一像素都要失敗。
	var stage := StageLibrary.definition(&"ch2_guest_book_room").duplicate(true)
	var zheng := {"id": "zheng", "kind": "guest_zheng", "pos": [421.5, 265.5], "facing": -1, "scale": 3.7, "seat_sag": 0.321}
	var good: Dictionary = await scan.measure_step(runner, "seat_fixture", 1, "ch2_guest_book_room", stage, zheng, zheng)
	check(str(good["problem"]).is_empty(), "鄭坐在右椅上通過檢查（%s）" % good["problem"])
	var moved := zheng.duplicate()
	moved["pos"] = [421.5 - 16.0, 265.5]
	check(not str((await scan.measure_step(runner, "seat_fixture", 1, "ch2_guest_book_room", stage, moved, moved))["problem"]).is_empty(), "坐的人往前移一格（坐在座位前段）被抓到")
	for item: Dictionary in stage["furniture"]:
		if item["id"] == "chair_right":
			item["rect"] = [float(item["rect"][0]) + 16.0, item["rect"][1], item["rect"][2], item["rect"][3]]
			item["back_x"] = float(item["back_x"]) + 16.0
	check(not str((await scan.measure_step(runner, "seat_fixture", 1, "ch2_guest_book_room", stage, zheng, zheng))["problem"]).is_empty(), "椅子移開一格被抓到")
	var raised := StageLibrary.definition(&"ch2_guest_book_room").duplicate(true)
	for item: Dictionary in raised["furniture"]:
		if item["id"] == "chair_right":
			item["rect"] = [item["rect"][0], float(item["rect"][1]) - 1.0, item["rect"][2], item["rect"][3]]
	check(not str((await scan.measure_step(runner, "seat_fixture", 1, "ch2_guest_book_room", raised, zheng, zheng))["problem"]).is_empty(), "座面抬高一像素（臀部陷進座位）被抓到")
	# 沒有椅背的凳子：量看得見的臀部。鷺只有透明的貼圖角落在凳子上時（2026-12-05 的樣子），要抓得到。
	var roof := StageLibrary.definition(&"ch2_rooftop_tea")
	var egret := {"id": "egret", "kind": "egret", "pos": [353, 262], "facing": -1, "scale": 2.2, "seat_sag": 0.484}
	check(not str((await scan.measure_step(runner, "seat_fixture", 1, "ch2_rooftop_tea", roof, egret, egret))["problem"]).is_empty(), "臀部懸在凳子前緣外被抓到")



## NE-503：所有過場裡被拿在手上的道具，大小要照拿的人的身高落在登記的範圍；放大、縮小、沒登記都要抓得到。
func _test_held_prop_sizes() -> void:
	var held := 0
	var bad := PackedStringArray()
	var scenes: Dictionary = Story.audit_data()["scenes"]
	for id: String in scenes:
		held += CutsceneChecker._expanded_steps(scenes[id].get("steps", [])).filter(func(step: Variant) -> bool: return step is Dictionary and step.get("do") == "prop_hold").size()
		bad.append_array(PropHandling.size_problems(id, scenes[id]))
	check(held > 40 and bad.is_empty(), "手上道具的大小都合理（%d 次拿起）：%s" % [held, "；".join(bad)])
	var height := RigLibrary.standing_height("rin") * 2.0
	var cup: Dictionary = {}
	for layer: Variant in StageLibrary.definition(&"ch2_rooftop_tea").get("layers", []):
		if layer is Dictionary and layer.get("id", "") == "rin_roof_cup":
			cup = layer
	check(PropHandling.size_problem(cup, height).is_empty(), "天台的杯子大小合理：%s" % PropHandling.size_problem(cup, height))
	for factor: float in [2.0, 0.3]:
		var resized := cup.duplicate(true)
		resized["scale"] = float(cup["scale"]) * factor
		check(PropHandling.size_problem(resized, height).contains("應該在"), "杯子變成 %.1f 倍被抓到" % factor)
	var unknown := cup.duplicate(true)
	unknown["id"] = "never_registered"
	check(PropHandling.size_problem(unknown, height).contains("沒有在"), "沒登記大小種類的手持道具被抓到")


## 走位之後忘了轉回來：天台交代差事時兩人曾經背對背說話、辦公廊的葉曾經對著空椅說話。
func _test_turned_away_lines() -> void:
	var allowed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CutsceneChecker.TURNED_AWAY_PATH))
	check(allowed is Dictionary, "故意背對的台詞清單讀得到")
	if not allowed is Dictionary:
		return
	var scenes: Dictionary = Story.audit_data()["scenes"]
	var bad := PackedStringArray()
	for id: String in scenes:
		bad.append_array(CutsceneChecker.turned_away_lines(id, scenes[id], allowed.get(id, {})))
	check(bad.is_empty(), "說話的人沒有背對在場的人：%s" % "；".join(bad))
	var stale := PackedStringArray()
	for id: String in allowed:
		if allowed[id] is Dictionary and (not scenes.has(id) or CutsceneChecker.turned_away_lines(id, scenes[id], {}).size() < allowed[id].size()):
			stale.append(id)
	check(stale.is_empty(), "清單裡的台詞現在還是背對著說（不是的話刪掉）：%s" % "、".join(stale))
	var steps := (scenes["ch2_t_s03_brief"]["steps"] as Array).filter(func(step: Dictionary) -> bool: return step.get("do") != "face")
	check("；".join(CutsceneChecker.turned_away_lines("no_face", {"steps": steps}, {})).contains("背對在場的人"), "拿掉轉身的步驟會被抓到")


## NE-531：撐開的傘不能橫躺或斜插、要握在傘桿上，被拿著時傘面在拿傘的人頭頂上方。
func _test_umbrella_handling() -> void:
	var speakers := _speakers()
	for id: String in ["ch2_t_s14_return", "ch2_t_s14_quiet"]:
		var scene: Dictionary = Story.audit_data()["scenes"][id]
		var problems := "；".join(CutsceneChecker.validate(id, scene, speakers)).split("；")
		var umbrella := Array(problems).filter(func(line: String) -> bool: return line.contains("傘"))
		check(umbrella.is_empty(), "%s 的傘角度與握點通過檢查：%s" % [id, "；".join(PackedStringArray(umbrella))])
		var heard: Array[StringName] = []
		var listen := func(sound: StringName) -> void: heard.append(sound)
		Sfx.sound_played.connect(listen)
		await _sample_umbrellas(StringName(id), scene)
		Sfx.sound_played.disconnect(listen)
		if id == "ch2_t_s14_quiet":
			# BG-133：拿起收好的傘與裝備袋，自動配布料聲。
			check(heard.has(&"brush_cloth"), "%s 拿起傘與袋子有布料聲（%s）" % [id, heard])
	# 負面：撐開的傘斜 -1.03 弧度（舊排法斜插在長椅上）、握在傘面上，都要被抓到。
	var tilted := {"steps": [{"do": "scene", "id": "ch2_medic_transport", "props": {"egret_broken_umbrella": {"angle": -1.03}}}]}
	check("
".join(CutsceneChecker.validate("tilted", tilted, speakers)).contains("斜了"), "撐開的傘斜插被抓到")
	var gripped := {"steps": [
		{"do": "scene", "id": "ch2_medic_transport"},
		{"do": "actor", "id": "rin", "kind": "rin", "pos": [300, 292]},
		{"do": "prop_hold", "id": "egret_broken_umbrella", "actor": "rin", "hand": "front", "point": [177.5, 60.0]},
	]}
	check("
".join(CutsceneChecker.validate("canopy_grip", gripped, speakers)).contains("不在傘桿"), "握在傘面上被抓到")
	# NE-531／NE-503：遠側的手握點落在自己的軀幹（含骨盆、外套）裡會被身體擋住；放到身體前緣外就看得到。
	var holder := Node2D.new()
	runner.add_child(holder)
	var egret := CutsceneActor.new()
	egret.setup(&"egret", "egret", "", 2.0, "")
	egret.position = Vector2(253, 292)
	holder.add_child(egret)
	await frames(2)
	var hidden_ok := false
	for i in 30:
		egret.rig.place_hand(&"back", holder.to_global(Vector2(259, 232)), PI / 2, 1.0)
		hidden_ok = not PropHandling.hand_hidden_problem("test_umbrella", egret, &"back", holder).is_empty()
		await frames(1)
	# 握在身體前緣外的正面情境由上面兩段電話亭的實際播放驗證（握點已移到身體外）。
	check(hidden_ok, "遠側的手握在自己腰側（被骨盆與外套擋住）會被指出")
	check(PropHandling.hand_hidden_problem("test_umbrella", egret, &"front", holder).is_empty(), "近側的手畫在身體前面，不檢查")
	holder.queue_free()


## 實際播放：每一格量所有有拿法規則的道具（被拿著時傘面對頭頂）。
func _sample_umbrellas(id: StringName, scene: Dictionary) -> void:
	# 整個引擎加速（動畫、姿勢轉換和過場的等待一起快），不是只縮短過場的等待：只縮短等待時，手會在彎腰做完前就去拿東西。
	var previous_scale := Engine.time_scale
	Engine.time_scale = 4.0
	var player := _play(id, scene, 1.0)
	var worst := ""
	var sampled := 0
	for _frame in 3000:
		await frames(1)
		if _finished_ids.has(id) or not is_instance_valid(player) or player._stage == null:
			break
		# 台詞打完字就往下（和截圖工具一樣），才播得到台詞後面的遞傘。
		if player._dialogue != null and player._dialogue.is_complete():
			player._advance_requested = true
		for layer: Variant in StageLibrary.definition(player._stage.stage_id).get("layers", []):
			if not layer is Dictionary or PropHandling.rule(layer).is_empty():
				continue
			var sprite := player._stage.prop_node(str(layer.get("id", "")))
			var actor := player._stage.prop_holder(str(layer.get("id", "")))
			if sprite == null or actor == null:
				continue
			sampled += 1
			var issue := PropHandling.held_problem(layer, sprite, actor, actor.get_parent() as Node2D)
			if issue.is_empty():
				issue = PropHandling.hand_hidden_problem(str(layer.get("id", "")), actor, player._stage.prop_holder_hand(str(layer.get("id", ""))), actor.get_parent() as Node2D)
			if worst.is_empty() and not issue.is_empty():
				worst = "第 %d 步：%s" % [player.steps_run, issue]
	Engine.time_scale = previous_scale
	check(sampled > 10 and worst.is_empty(), "%s 播放中拿著的傘角度與位置都對（%d 格）%s" % [id, sampled, worst])
	if is_instance_valid(player) and not _finished_ids.has(id):
		player.cancel()
	await frames(1)


## NE-531：穿戴配件在所有過場姿勢下都貼在身上（槍套在大腿上、圍裙在腰上）。
func _test_accessories_stay_on() -> void:
	var holder := Node2D.new()
	runner.add_child(holder)
	var found := PackedStringArray()
	var measured := 0
	for kind: String in AccessoryFit.table().get("accessories", {}):
		for pose in AccessoryFit.poses():
			var actor := CutsceneActor.new()
			if not actor.setup(StringName(kind), kind, "", 2.0, "") or actor.rig == null:
				actor.free()
				found.append("%s 沒有骨架外觀" % kind)
				break
			holder.add_child(actor)
			actor.position = Vector2(320, 292)
			actor.ground_y = 292.0
			actor.set_pose(StringName(pose))
			for i in 90:
				actor._process(1.0 / 60.0)
			await frames(1)
			measured += 1
			for issue in AccessoryFit.problems(actor, kind, holder):
				found.append("%s（%s）" % [issue, pose])
			actor.queue_free()
	holder.queue_free()
	check(measured >= 12 and found.is_empty(), "配件在所有過場姿勢下都貼在身上（量了 %d 個姿勢）：%s" % [measured, "；".join(found)])


## 選了會扣款的選項，說明下面列出身上的信用點；不扣款的不列（NE-573）。
func _test_paid_choice_lists_balance() -> void:
	var before := Progression.credits
	Progression.credits = 731
	var player := CutscenePlayer.new()
	check(player._option_note({"explanation": "E", "target": "ch5_t_pay_first_gray_wage"}).ends_with("731"), "an option that takes credits lists what Rin carries")
	check(player._option_note({"explanation": "E", "target": ""}) == "E", "an option that costs nothing keeps its own line")
	player.free()
	Progression.credits = before


## 轉床：錢不夠時聽不到「轉床辦好了」，什麼都不動；帶夠錢回來還能付（NE-573）。
func _test_bed_payment_checks_credits_first() -> void:
	const PAY := &"ch6_t_bed_pay"
	const PAID := &"ch6_t_bed_moved"
	const SHORT := &"ch6_t_bed_insufficient"
	const RECEIPT := &"ch6_bed_transfer_receipt"
	var previous_auto := Story.auto_skip
	var previous_flags := GameState.world_flags.duplicate(true)
	var previous_items := StoryItems.snapshot()
	var previous_progress := Progression.snapshot()
	var previous_seen := Story.progress_snapshot()
	Progression.reset_run()
	Story.auto_skip = true
	for flag: StringName in [&"ch6_lamp_bed_asked", &"ali_call_relayed", &"ch6_lamp_bed_found", &"ch6_lamp_bed_care_agreed"]:
		GameState.set_flag(flag, true, false)
	GameState.set_flag(&"ch6_lamp_bed_moved", false, false)
	var played: Array[StringName] = []
	var note := func(id: StringName, _mode: StringName) -> void: played.append(id)
	Story.scene_started.connect(note)
	var price := Story.price_of(PAY)
	check(price > 0 and not str(Story.scene_lines(PAY)).contains("辦好"), "the line that takes the credits does not claim the transfer is done")
	Progression.credits = price - 1
	for attempt in 2:
		played.clear()
		check(Story.play(PAY, false), "try %d: she tries to pay" % attempt)
		await frames(6)
		check(played == [PAY, SHORT], "try %d: only the shortfall is heard: %s" % [attempt, played])
		check(Progression.credits == price - 1 and not GameState.has_flag(&"ch6_lamp_bed_moved") and not StoryItems.owns(RECEIPT), "try %d: credits, bed and bag are untouched" % attempt)
	Progression.credits = price
	played.clear()
	check(Story.play(PAY, false), "with enough credits she can pay after being refused")
	await frames(6)
	check(played == [PAY, PAID] and Progression.credits == 0 and GameState.has_flag(&"ch6_lamp_bed_moved") and StoryItems.owns(RECEIPT), "the transfer is announced once it is paid: %s" % [played])
	Story.scene_started.disconnect(note)
	Story.auto_skip = previous_auto
	GameState.world_flags = previous_flags
	StoryItems.restore(previous_items)
	Progression.restore(previous_progress, false)
	Story.restore_progress(previous_seen)
