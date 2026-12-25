extends RefCounted

static func run(suite: TestSuite) -> void:
	_test_resume_choices(suite)
	_test_haul(suite)
	for pair: Array in [["handoff_insert", "ch1_t_handoff_accept"], ["handoff_take_paper", "ch1_t_handoff_accept"], ["handoff_take_paper", "ch1_t_handoff_receipt"]]:
		suite.check(WorldPropAction.problem(pair[0], pair[1], true).is_empty(), "authored world action accepts JSON numeric facing: " + pair[0])
		suite.check(not WorldPropAction.problem(pair[0], "another_scene", true).is_empty(), "a world action cannot be borrowed by another scene")
		suite.check(not WorldPropAction.problem(pair[0], pair[1], false).is_empty(), "a world action requires the actual map overlay")
	var spec := WorldPropAction.definition("handoff_insert")
	var original := spec.duplicate(true)
	for bad: Variant in [true, "1", 0, 0.5, INF, NAN]:
		spec["facing"] = bad
		suite.check(not WorldPropAction.problem("handoff_insert", "ch1_t_handoff_accept", true).is_empty(), "bad world action facing is rejected: " + str(bad))
	spec.assign(original)
	for bad: Variant in [null, [true, 2], [1, "2"], [INF, 0], [0, NAN], [0, 257]]:
		spec["station"] = bad
		suite.check(not WorldPropAction.problem("handoff_insert", "ch1_t_handoff_accept", true).is_empty(), "bad world action station is rejected: " + str(bad))
	spec.assign(original)
	for bad: Variant in [true, "5", -1, 0, 9, INF, NAN]:
		spec["width"] = bad
		suite.check(not WorldPropAction.problem("handoff_insert", "ch1_t_handoff_accept", true).is_empty(), "bad held item width is rejected: " + str(bad))
	spec.assign(original)
	suite.check(WorldPropAction.problem("handoff_insert", "ch1_t_handoff_accept", true).is_empty(), "invalid controls restore the original world action")
	for id: Variant in [null, true, 1, "../handoff_insert", "missing_world_action"]:
		suite.check(not WorldPropAction.problem(id, "ch1_t_handoff_accept", true).is_empty(), "world action names never resolve arbitrary paths")
	var camera := LevelCamera.new()
	var first := RefCounted.new()
	var second := RefCounted.new()
	var prior := camera.process_mode
	var zoom := camera.zoom
	suite.check(not camera.acquire_presentation_focus(first, Vector2.INF), "invalid camera focus does not acquire ownership")
	suite.check(camera.acquire_presentation_focus(first, Vector2(300, 290)) and camera.process_mode == Node.PROCESS_MODE_ALWAYS,
			"one presentation may frame the paused world")
	suite.check(not camera.acquire_presentation_focus(second, Vector2.ZERO), "a second presentation cannot steal camera focus")
	camera.release_presentation_focus(second)
	suite.check(camera._presentation_owner != null and camera._presentation_owner.get_ref() == first, "non-owner camera cleanup is harmless")
	camera.release_presentation_focus(first)
	suite.check(camera._presentation_owner == null and camera.process_mode == prior and camera.zoom == zoom,
			"own camera cleanup restores processing and preserves zoom")
	camera.free()


static func _test_resume_choices(suite: TestSuite) -> void:
	var scenes := {
		"test_world_resume_root": {"mode": "animated", "steps": [{"do": "branch", "steps": [{"do": "choice", "options": [{"target": "test_world_resume_choice"}]}]}]},
		"test_world_resume_choice": {"mode": "animated", "then": "test_world_resume_tail"},
		"test_world_resume_tail": {"mode": "animated", "then": "test_world_resume_root"},
		"test_world_resume_foreign": {"mode": "animated"},
	}
	for id: String in scenes:
		suite.check(not Story._scenes.has(id), "resume fixture never replaces authored scene: " + id)
		Story._scenes[id] = scenes[id]
	suite.check(Story.is_chained_scene(&"test_world_resume_root", &"test_world_resume_choice"), "cold NPC resume follows an authored choice inside a branch")
	suite.check(Story.is_chained_scene(&"test_world_resume_root", &"test_world_resume_tail"), "cold NPC resume follows choice then continuation")
	suite.check(not Story.is_chained_scene(&"test_world_resume_root", &"test_world_resume_foreign"), "cyclic authored chain cannot authorize an unrelated completion")
	suite.check(not Story.is_chained_scene(&"test_world_resume_root", &"missing_world_resume"), "cyclic authored chain terminates for a missing segment")
	Story._scenes["test_world_resume_root"]["steps"] = [{"do": "choice", "options": null}]
	suite.check(not Story.is_chained_scene(&"test_world_resume_root", &"test_world_resume_choice"), "malformed choice cannot authorize a resumed result")
	for id: String in scenes:
		Story._scenes.erase(id)
	for i in 70:
		Story._scenes["test_world_resume_bound_" + str(i)] = {"mode": "animated", "then": "test_world_resume_bound_" + str(i + 1)}
	suite.check(Story.is_chained_scene(&"test_world_resume_bound_0", &"test_world_resume_bound_2"), "bounded resume traversal keeps ordinary continuations")
	suite.check(not Story.is_chained_scene(&"test_world_resume_bound_0", &"test_world_resume_bound_69"), "oversized resume chain stops at the declared safety limit")
	for i in 70:
		Story._scenes.erase("test_world_resume_bound_" + str(i))


## 搬東西（NE-570）：資料檢查、擺設沿路跟著走而中途放棄會回到原位，以及走的每一格手都搆得到握點。
static func _test_haul(suite: TestSuite) -> void:
	for pair: Array in [["bath_stool_haul", "ch6_t_bath_stool"], ["bath_rack_haul", "ch6_t_bath_rack"]]:
		var id: String = pair[0]
		var spec := WorldPropAction.definition(id)
		suite.check(WorldPropAction.problem(id, pair[1], true).is_empty(), "%s is valid data: %s" % [id, WorldPropAction.problem(id, pair[1], true)])
		var original := spec.duplicate(true)
		for bad: Array in [["facing", -1], ["lean", 1.5], ["lean", "1"], ["reaction", "clinic_cabinet_unknown"], ["grip", null]]:
			spec[bad[0]] = bad[1]
			suite.check(not WorldPropAction.problem(id, pair[1], true).is_empty(), "bad haul %s is rejected: %s" % bad)
			spec.assign(original)
		var data := PropLibrary.find_in(StringName(spec["prop"]), PackedStringArray(["res://data/environment/scene_props/pawnshop_bathroom"]))
		var prop := PropNode.new()
		prop.setup(data, Vector2(100, 200))
		suite.runner.add_child(prop)
		var reaction := PropReaction.attach(prop, spec["reaction"], data.size)
		var home := prop.position
		reaction.carry_to(0.5)
		var half := prop.position - home
		reaction.carry_to(-1.0)
		suite.check(half.is_equal_approx(reaction.carry_offset() * 0.5) and half.x > 0.0 and prop.position == home,
				"%s follows the hand and goes back when it is given up" % id)
		var rig := CharacterRig.new()
		suite.runner.add_child(rig)
		rig.setup("rin")
		rig.global_position = prop.to_global(Vector2(spec["station"][0], spec["station"][1]))
		var action := WorldPropAction.new()
		action._spec = spec
		action._prop = weakref(prop)
		var input := RigInput.new()
		input.on_floor = true
		input.hand_grip_front = true
		input.crouch_uses_kneel = false
		input.crouching = spec.get("crouch", false)
		var worst := 0.0
		for frame in 300:
			input.velocity.x = WorldPropAction.HAUL_SPEED * 1.5 * maxf(0.0, sin(PI * (frame - 60) / 240.0))
			input.crouch_walking = input.crouching and frame > 60
			rig.animate(1.0 / 60.0, input)
			if frame > 30:
				rig.place_hand(&"front", action._prop_point("grip"), action.hand_angle(), 1.0, null, float(spec.get("lean", 0.0)))
				worst = maxf(worst, rig.hand_contact_global(&"front").distance_to(action._prop_point("grip")))
		suite.check(worst <= WorldPropAction.CONTACT_TOLERANCE, "%s: the hand stays on the grip while walking (worst %.2f)" % [id, worst])
		rig.queue_free()
		prop.queue_free()
