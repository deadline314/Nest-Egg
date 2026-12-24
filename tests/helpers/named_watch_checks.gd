extends RefCounted
## NE-583：聯絡員講完電話記一筆，帳房門口照筆數多人；沒被記名就沒有人；叫來的增援不讓場上超過三名；資料寫錯會指出位置。

const FLAGS: Array[StringName] = [&"ch2_named_1", &"ch2_named_2"]
const UNSEEN := &"ch2_loading_unseen"


static func run(s: TestSuite) -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NamedWatch.PATH))
	s.check(NamedWatch.check(spec) == "", "the shipped data is complete (%s)" % NamedWatch.check(spec))
	var broken := spec.duplicate(true)
	broken["door"]["at"] = [[1, 2]]
	s.check(NamedWatch.check(broken).begins_with("door/at") and NamedWatch.check([]) != "", "wrong data names its place")
	for id: String in spec["report"]["calls"] + spec["report"]["scenes"] + [spec["report"]["cut"]]:
		s.check(Story.has_scene(StringName(id)), "%s has something to say" % id)
	for flag: String in spec["flags"]:
		s.check(GameState.flag_defaults.has(StringName(flag)) or GameState.flag_defaults.has(flag), "%s is declared, so a save can hold it" % flag)
	var kept := {}
	for flag: StringName in [FLAGS[0], FLAGS[1], UNSEEN, &"ch2_yong_intro_seen"]:
		kept[flag] = GameState.get_flag(flag)
		GameState.set_flag(flag, false, false)
	s.check(await _at_door(s) == 0, "nobody extra waits when she was never reported")
	var gate := await _open(s, "ch2_market_gate")
	var callers := gate.get_tree().get_nodes_in_group(&"enemies").filter(func(enemy: Enemy) -> bool: return enemy.has_signal(&"reported"))
	callers.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.position.x < b.position.x)
	s.check(callers.size() == 2, "two men with a handset stand at the market entrance (%d)" % callers.size())
	s.check(callers.has(gate._bubble_anchor("collector_caller")), "what is said on the phone hangs over a man with a handset")
	for i in callers.size():
		var caller := callers[i] as Enemy
		gate.player.teleport_to(caller.global_position + Vector2(-60.0, 0.0))
		var skipping := Story.auto_skip
		Story.auto_skip = false
		caller.emit_signal(&"calling")
		await s.frames(20)
		s.check(gate.bubbles().shown_lines().size() == 1 and gate.bubbles()._current_voice() == TextTraffic.Voice.ADDRESSED, "what he says on the phone is up at once, also in a fight (%s)" % [gate.bubbles().shown_lines()])
		caller.emit_signal(&"cut_off")
		await s.frames(20)
		s.check(gate.bubbles().shown_lines().size() == 1, "once it is cut he does not go on with the old sentence (%s)" % [gate.bubbles().shown_lines()])
		Story.auto_skip = skipping
		caller._complete_call()
		await s.physics_frames(3)
		s.check(GameState.has_flag(FLAGS[i]), "finished call %d is written down" % (i + 1))
		var near := gate.get_tree().get_nodes_in_group(&"enemies").filter(func(enemy: Enemy) -> bool: return not enemy.is_dying() and enemy.global_position.distance_to(caller.global_position) < 340.0)
		s.check(near.size() <= 3, "no more than three enemies share the screen (%d)" % near.size())
	await _close(s, gate)
	s.check(await _at_door(s) == 2, "two calls put two men at the door of the ledger office")
	_leave_and_come_back()
	s.check(await _at_door(s) == 2, "the same two are there after leaving and loading the save")
	for seen: bool in [true, false]:
		await _walk_the_lane(s, seen)
		s.check(GameState.has_flag(UNSEEN) != seen, "walking the freight lane %s" % ["with somebody after her changes nothing" if seen else "unseen is remembered"])
		s.check(await _at_door(s) == (2 if seen else 1), "%d men wait at the door after that" % [2 if seen else 1])
	var old := RunSnapshot._world({"challenge@ch2_loading_unseen": {"progress": 1, "done": true, "failed": false}})
	s.check(old["challenge@ch2_loading_unseen"]["done"], "a save from before still loads with its finished challenge")
	GameState.set_flag(UNSEEN, false, false)
	GameState.set_flag(FLAGS[1], false, false)
	_leave_and_come_back()
	s.check(await _at_door(s) == 1, "one call puts one man there, also after loading the save")
	gate = await _open(s, "ch2_market_gate")
	var able: Array = gate.get_tree().get_nodes_in_group(&"enemies").filter(func(enemy: Enemy) -> bool: return enemy.has_signal(&"reported") and int(enemy.get(&"calls_made")) == 0)
	s.check(able.size() == 1 and able[0].position.x > gate.player.position.x, "the man who already phoned does not phone again after loading; the other one still can")
	able[0].call(&"_complete_call")
	await s.physics_frames(3)
	s.check(GameState.has_flag(FLAGS[0]) and GameState.has_flag(FLAGS[1]), "and his call is the second one")
	await _close(s, gate)
	GameState.set_flag(FLAGS[1], false, false)
	GameState.set_flag(&"ch2_yong_intro_seen", true, false)
	s.check(await _at_door(s) == 0, "nobody waits once Yong has been met")
	for flag: StringName in kept:
		GameState.set_flag(flag, kept[flag], false)


## 存檔、離開、再讀回來：進度走真正的存檔文字，讀之前先清掉。
static func _leave_and_come_back() -> void:
	var saved: Variant = JSON.parse_string(JSON.stringify(GameState.story_progress_snapshot()))
	GameState.restore_story_progress({}, "test/named_watch")
	GameState.restore_story_progress(saved, "test/named_watch")


static func _open(s: TestSuite, id: String) -> Level:
	var level := Level.new()
	level.configure(load("res://data/levels/%s.tres" % id))
	s.runner.add_child(level)
	await s.physics_frames(4)
	return level


static func _close(s: TestSuite, level: Level) -> void:
	level.queue_free()
	await s.frames(3)


## 從貨道入口走到吊著的貨箱：人都在，seen 時有一個人發現了她。
static func _walk_the_lane(s: TestSuite, seen: bool) -> void:
	var level := await _open(s, "ch2_loading")
	level.player.health.setup(999, 0.0)
	var watch := level.get_node("NamedWatch") as NamedWatch
	watch.set_physics_process(false)
	for enemy: Enemy in level.get_tree().get_nodes_in_group(&"enemies"):
		enemy.set_physics_process(false)
	watch._watch_the_lane()
	for column: int in [20, 60, 74]:
		level.player.global_position.x = column * 16.0
		if seen and column == 60:
			var near := level.get_tree().get_nodes_in_group(&"enemies").reduce(func(a: Enemy, b: Enemy) -> Enemy: return a if a.global_position.x < b.global_position.x else b) as Enemy
			near._alert_left = 5.0
			s.check(near.is_engaged(), "somebody on the lane has seen her")
		watch._watch_the_lane()
	await _close(s, level)


static func _at_door(s: TestSuite) -> int:
	var level := await _open(s, "ch2_ledger_front")
	var count := level.get_tree().get_nodes_in_group(&"enemies").size()
	await _close(s, level)
	return count
