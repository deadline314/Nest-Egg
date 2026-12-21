extends RefCounted
## 廣場的復原隊伍（NE-568）：關卡裡的五個人和 CH6-1 過場是同一批、同樣的順序、間距、朝向、姿勢與手；
## 沒有話的路人不邀請對話、不轉身，走近有反應，手上有東西的人聽到槍聲不會蹲下。

const LEVEL := "res://data/levels/ch6_harbor_plaza.tres"
const SCENE := "ch6_t_offer_approach"
const POLE := "harbor_plaza__loudspeaker_pole"
const SCENE_POLE_X := 400.0
const PREFIX := "ch6_"
const QUEUE := "queue_"
const NEAR := 0.1


static func run(s: TestSuite) -> void:
	_check_data(s)
	var previous_auto := Story.auto_skip
	Story.auto_skip = true
	var level: Level = await s.start_level(load(LEVEL))
	var people: Array[NpcActor] = []
	var pole_x := NAN
	for node: Node in level._entities.get_children():
		if node is NpcActor and String((node as NpcActor).data.id).begins_with(PREFIX + QUEUE):
			people.append(node)
		elif node is NpcActor and (node as NpcActor).data.id == &"ch6_plaza_intercom":
			pole_x = (node as NpcActor).global_position.x
	people.sort_custom(func(a: NpcActor, b: NpcActor) -> bool: return a.global_position.x < b.global_position.x)
	_check_same_as_scene(s, people, pole_x)
	_check_props(s, level, pole_x)
	await _check_behaviour(s, level, people)
	await s.end_level(level)
	Story.auto_skip = previous_auto


static func _check_data(s: TestSuite) -> void:
	var npc := NpcData.new()
	npc.id = &"test_bystander"
	s.check(not npc.validate().is_empty(), "a person who can be talked to still needs something to say")
	npc.bystander = true
	s.check(npc.validate().is_empty(), "a bystander may have nothing to say: %s" % npc.validate())
	var rest := NpcHandRest.new()
	npc.hand_rests = [rest, rest]
	s.check(npc.validate().size() == 1, "the same hand registered twice is reported")
	npc.hand_rests = [rest]
	npc.bystander = false
	s.check(npc.validate().size() == 2, "fixed hands on someone who turns to the player are reported")
	npc.bystander = true
	npc.offset_x = NpcData.MAX_OFFSET + 1.0
	npc.start_phase = -1.0
	rest.hand = &"left"
	s.check(npc.validate().size() == 3, "bad offset, phase and hand name are all reported: %s" % npc.validate())


static func _check_same_as_scene(s: TestSuite, people: Array[NpcActor], pole_x: float) -> void:
	var actors: Array[Dictionary] = []
	var hands := {}
	for step: Dictionary in Story._scenes[SCENE]["steps"]:
		var who := str(step.get("id", ""))
		if step["do"] == "wait":
			break  # 第一個鏡頭（全景）擺完人就好，後面的鏡頭只有看得到的人
		if step["do"] == "actor" and who.begins_with(QUEUE):
			actors.append(step)
		elif step["do"] == "reach" and step.get("space") == "actor":
			hands[who + "/" + str(step["hand"])] = Vector2(step["to"][0], step["to"][1])
	s.check(actors.size() == 5 and people.size() == actors.size(), "five people wait in the plaza as in the scene (%d, %d)" % [people.size(), actors.size()])
	if people.size() != actors.size():
		return
	var wrong := PackedStringArray()
	var held := 0
	for index in actors.size():
		var step := actors[index]
		var npc := people[index]
		var scale := float(step["scale"])
		if String(npc.data.id) != PREFIX + str(step["id"]) or npc.data.rig_id != step["kind"]:
			wrong.append("%s is %s" % [step["id"], npc.data.id])
		if npc.data.facing != int(step["facing"]) or String(npc.data.pose) != str(step.get("pose", "idle")) or String(npc.data.loop) != str(step.get("loop", "")):
			wrong.append("%s stands differently" % step["id"])
		if absf(npc.global_position.x - pole_x - (float(step["pos"][0]) - SCENE_POLE_X) / scale) > NEAR:
			wrong.append("%s is %.1f from the pole" % [step["id"], npc.global_position.x - pole_x])
		for rest in npc.data.hand_rests:
			var key := "%s/%s" % [step["id"], rest.hand]
			if not hands.has(key) or rest.at.distance_to(hands[key] / scale) > NEAR:
				wrong.append("%s hand is at %s" % [key, rest.at])
			hands.erase(key)
			held += 1 if rest.texture != null else 0
	s.check(wrong.is_empty() and hands.is_empty() and held == 2, "same people, order, spacing, pose, hands and props as the scene: %s %s" % [wrong, hands.keys()])


static func _check_props(s: TestSuite, level: Level, pole_x: float) -> void:
	var map: Dictionary = RigLibrary.load_json(level.data.layout_path)
	var sides := {}
	for entry: Dictionary in map["props"]:
		sides[str(entry["id"]).trim_prefix("harbor_plaza__")] = float(entry["x"]) * 16.0 + float(entry.get("dx", 0.0))
	s.check(sides.get("queue_barriers", INF) < sides.get("apply_kiosk", -INF) and sides["apply_kiosk"] < pole_x,
			"the barriers and the application booth are left of the speaker pole: %s" % sides)
	# 過場的舞台就是這個廣場：背景是照這一區拍的、之後沒改過；照片範圍裡的每件擺設離喇叭桿一樣遠。
	var plate: Dictionary = StagePlates.entries().get("ch6_harbor_plaza", {})
	s.check(plate.get("source", "") == StagePlates.fingerprint(level.data),
			"the cutscene plate was shot from the plaza as it is now, run the stage_plate scenario again: %s" % StagePlates.fingerprint(level.data))
	var staged := {}
	for layer: Dictionary in StageLibrary.definition(&"ch6_plaza_speaker")["layers"]:
		staged[str(layer.get("path", "")).get_file().get_basename()] = float((layer.get("pos", [0, 0]) as Array)[0])
	s.check(staged.has(str(plate["path"]).get_file().get_basename()), "the opening is staged in front of the plate of the plaza")
	var moved := PackedStringArray()
	var span := Vector2(plate["rect"][0], float(plate["rect"][0]) + float(plate["rect"][2]))
	var seen := 0
	for prop in level.get_tree().get_nodes_in_group(PropNode.GROUP):
		var left: float = (prop as PropNode).global_position.x
		if not level.is_ancestor_of(prop) or left + (prop as PropNode).data.size.x <= span.x or left >= span.y:
			continue
		seen += 1
		var id := String((prop as PropNode).data.id)
		if absf(float(staged.get(id, INF)) - SCENE_POLE_X - (left - pole_x) * 2.0) > 0.2:
			moved.append("%s %s" % [id, staged.get(id)])
	s.check(seen >= 5 and moved.is_empty(), "booth, lamp, barriers and kiosk stand where they stand in the plaza (%d seen): %s" % [seen, moved])


static func _check_behaviour(s: TestSuite, level: Level, people: Array[NpcActor]) -> void:
	await s.frames(3)
	var loose := PackedStringArray()
	for npc in people:
		for rest in npc.data.hand_rests:
			var palm := npc.to_local(npc._actor.hand_contact_global(rest.hand))
			if palm.distance_to(rest.at) > 0.5:
				loose.append("%s %s hand %s, wanted %s" % [npc.data.id, rest.hand, palm, rest.at])
	s.check(loose.is_empty(), "every resting or holding hand is where its data puts it: %s" % loose)
	var poses := {}
	for npc in people:
		poses[snappedf(npc._actor.rig.bone(&"head").global_position.y - npc.global_position.y, 0.001)] = true
	s.check(poses.size() >= people.size() - 1, "they do not breathe on the same beat (%d of %d differ)" % [poses.size(), people.size()])
	var middle := people[2]
	level.player.global_position.x = middle.global_position.x - 8.0
	level.player.velocity = Vector2.ZERO
	await s.frames(12)
	var bad := PackedStringArray()
	for npc in people:
		if npc.interaction_available() or npc._prompt.is_showing() or npc.census_mark() != "" or npc.preview_available():
			bad.append("%s invites a talk" % npc.data.id)
		if npc._actor.facing != npc.data.facing:
			bad.append("%s turned around" % npc.data.id)
		if npc.awareness.reactions_done != 1:
			bad.append("%s reacted %d times" % [npc.data.id, npc.awareness.reactions_done])
	s.check(bad.is_empty(), "walking past gets one small reaction each, no prompt and nobody turns: %s" % bad)
	for shot in NpcAwareness.COWER_COUNT + 1:
		EventBus.world_noise.emit(middle.global_position, 1.0)
	for npc in people:
		if npc.awareness.is_cowering() != npc.data.hand_rests.is_empty() or npc._actor.facing != npc.data.facing:
			bad.append("%s cowering=%s" % [npc.data.id, npc.awareness.is_cowering()])
	s.check(bad.is_empty(), "gunfire makes the free-handed duck; the others keep hold of what they carry: %s" % bad)
	# 公告播完（6.07）以後，只有排隊的女人可以搭話，其他人照舊安靜。
	var had: bool = GameState.has_flag(&"ch6_broadcast_settled")
	GameState.set_flag(&"ch6_broadcast_settled", true, false)
	var talkers := people.filter(func(npc: NpcActor) -> bool: return not npc.is_silent())
	s.check(talkers == [middle] and middle.data.id == &"ch6_queue_nurse", "after the announcement only the woman in line answers: %d" % talkers.size())
	GameState.set_flag(&"ch6_broadcast_settled", had, false)
