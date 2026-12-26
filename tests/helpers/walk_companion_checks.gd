extends RefCounted
## 跟阿梨一起走去麵攤（NE-687）：從畫面外走進來、主角停她也停、走回頭她站著等、離終點近了自己走完，走完能搭話。

const STALL := "res://data/levels/ch1_stall.tres"


static func run(s: TestSuite) -> void:
	var skipped := Story.auto_skip
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	GameState.set_flag(&"ch1_lounge_evening_done")
	var level := await s.spawn_level(load(STALL))
	var companion := level.get_node_or_null(^"WalkCompanion") as WalkCompanion
	s.check(companion != null, "the walk to the noodle stall is set up from the level data")
	if companion != null:
		await _walk(s, level, companion)
	for path: String in [STALL, "res://data/levels/ch1_lounge.tres"]:
		var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string((load(path) as LevelData).layout_path))
		s.check(layout["walk_along"]["say"].all(func(id: String) -> bool: return Story.has_scene(StringName(id))), "%s: every line for the walk exists" % path.get_file())
		for key: String in ["out", "through"]:
			var flag := StringName(str(layout["walk_along"].get(key, "")))
			s.check(flag == &"" or GameState.flag_defaults.has(flag), "%s: the flag written on the walk is declared, or the next choice cannot be saved: %s" % [path.get_file(), flag])
	var player := level.player
	var sunk := player.global_position + Vector2(0.0, 0.27)
	s.check(WorldPropAction.route_clear(player, sunk + Vector2(24.0, 0.0), sunk), "standing a hair into the floor does not count as a wall for the next hand action")
	await s.end_level(level)
	GameState.set_flag(&"ch1_ali_walked_out")
	WalkCompanion._led = true
	level = await s.spawn_level(load(STALL))
	var rig := level.player._visual.rig
	s.check(is_equal_approx(rig.animator.readiness.stand, 1.0), "arriving with her, the gun already hangs by the leg while the picture fades in")
	s.check(rig.weapon_root().global_position.distance_to(rig.bone(&"hand_front").global_position) < 12.0, "and it is in her hand, not on the ground")
	await s.end_level(level)
	Story.auto_skip = skipped


static func _walk(s: TestSuite, level: Level, companion: WalkCompanion) -> void:
	var npc := companion.npc
	var player := level.player
	s.check(not npc.is_present() and npc.global_position.x < 0.0, "she is not waiting at the stall before they walk there")
	await _until(s, func() -> bool: return companion.walking and npc.global_position.x > 0.0, 500)
	s.check(player.global_position.x - npc.global_position.x > WalkCompanion.TOGETHER or not companion._said, "she says nothing before they are side by side")
	await _until(s, func() -> bool: return not npc.is_strolling(), 300)
	var lead := npc.global_position.x - player.global_position.x
	s.check(lead > -WalkCompanion.BESIDE - 4.0 and lead < 0.0, "she walks in and stops beside her (%.0f)" % lead)
	s.check(GameState.has_flag(&"ch1_ali_walked_out") and npc.occupied, "she has left the lounge and is busy walking")
	Input.action_press(&"move_right")
	await s.physics_frames(200)
	s.check(companion._said and Story.was_seen(&"ch1_b_walk_answer_none"), "beside her, she says the line that fits what was ordered")
	lead = npc.global_position.x - player.global_position.x
	s.check(npc.is_strolling() and lead > 0.0 and lead < WalkCompanion.LEAD + WalkCompanion.SLACK, "she takes the lead by half a step while they walk (%.0f)" % lead)
	var ready := player._visual.rig.animator.readiness
	s.check(is_equal_approx(ready.stand, 1.0), "walking beside her, the gun hangs by the leg (%.2f)" % ready.stand)
	var threat := level._create_enemy(load("res://data/enemies/grunt.tres") as EnemyData)
	threat.position = player.global_position + Vector2(150.0, 0.0)
	level._entities.add_child(threat)
	await s.physics_frames(10)
	s.check(ready.lowered() < 0.01 and is_zero_approx(ready.stand), "an enemy shows up: the gun is up within 0.15 s")
	threat.queue_free()
	Input.action_release(&"move_right")
	await s.physics_frames(50)
	var from := npc.global_position.x
	await s.physics_frames(10)
	s.check(not npc.is_strolling() and is_equal_approx(npc.global_position.x, from) and npc.looks() == -1, "she stops and looks back when she stops")
	player.global_position.x -= 60.0
	await s.physics_frames(40)
	s.check(not npc.is_strolling() and is_equal_approx(npc.global_position.x, from), "going back makes her wait where she is")
	player.global_position.x = companion._to - 90.0
	npc.global_position.x = player.global_position.x - WalkCompanion.CALL - 10.0
	await s.physics_frames(20)
	s.check(companion.calls == 1 and npc.is_strolling() and npc.global_position.x < player.global_position.x - 100.0, "running off makes her call once and hurry, not jump")
	player.global_position.x = companion._to - 40.0
	await _until(s, func() -> bool: return not npc.occupied, 600)
	s.check(not npc.occupied and not npc.is_strolling() and absf(npc.global_position.x - companion._to) < 4.0, "close to the stall she finishes the walk by herself and can be talked to")
	player.global_position.x = companion._to - 14.0
	await s.physics_frames(90)
	lead = npc.global_position.x - player.global_position.x
	s.check(not npc.is_strolling() and not npc.occupied and lead > WalkCompanion.CLOSE and lead < WalkCompanion.ROOM + 4.0 and npc.looks() == -1, "walking right up to her, she steps back one step and faces her (%.0f)" % lead)
	from = npc.global_position.x
	player.global_position.x = from + 12.0
	await s.physics_frames(30)
	s.check(is_equal_approx(npc.global_position.x, from), "walking past her does not push her along")


static func _until(s: TestSuite, done: Callable, limit: int) -> void:
	for i in limit:
		if done.call():
			return
		await s.physics_frames(1)
