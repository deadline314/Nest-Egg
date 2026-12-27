class_name Chapter3StorySuite
extends TestSuite
## 第三章「晴岸」（ST-21）：共同的地圖與劇本規則（出入口、人物入口、任務標記、正式過場），加上本章的劇情規則：
## 診所要索引才開始、閱覽桌缺什麼說什麼、守門人停機由機關頻道寫入、傍晚老K換到廚房、章末旗標結束本章。
## 整章依序推進用 tools/ch3_flow_probe.tscn（完整路線與只走主線兩種）驗；這裡只放快速、穩定的資料與規則檢查。

const AREAS: PackedStringArray = ["pawnshop", "plaza", "pump", "mezzanine", "clinic", "gate_hall", "glass_edge", "showroom", "office_hall"]
const Checks := preload("res://tests/helpers/chapter_story_checks.gd")

var _datas: Dictionary = {}


func run() -> void:
	_datas = Checks.load_areas(self, "ch3", &"ch3_clearwater", AREAS)
	Checks.check_portals(self, "chapter 3", _datas)
	Checks.check_entries(self, "chapter 3", _datas, 24)
	Checks.check_quest_markers(self, "chapter 3", "ch3", "res://data/story/ch3_clearwater.json", _datas, 20)
	_test_story_gates()
	_test_meal_table()
	_test_clinic_review_handoff()
	_test_showroom_receipt_stamp()
	_test_morning_window_measurement()
	_test_late_window_chair()
	_test_office_continuation_sources()
	_test_office_movement()
	_test_level_hooks()
	Checks.check_staging(self, "chapter 3", "ch3", 9)
	_test_pump_sump()
	await _test_pump_drain_lighting()
	await _test_chapter_end()


## 泵室的集水槽（NE-459）。STORY_CONSTRAINTS.md 第 46 行：觸發格不移、上層路線一定要留、值班櫃在第 72 欄；
## 第 91 行：排水後回港不恢復積水（劇本第三章第 63 行）——地圖上沒有任何東西會在水退之後又變回漲水的樣子。
func _test_pump_sump() -> void:
	var data: LevelData = _datas["pump"]
	var layout := LevelBuilder.parse(data)
	var tile := float(layout.tile_size)
	var trigger := data.story_triggers.find("ch3_b_c02_upper_route")
	check(trigger >= 0 and trigger < layout.story_triggers.size() and is_equal_approx(float(layout.story_triggers[trigger]["x"]), 7.0 * tile),
			"the upper-route line still fires at column 7")
	var rows: Array = []
	var segments: Array = data.load_layout_value("segments")
	for y in (segments[0] as Array).size():
		var row := ""
		for segment: Array in segments:
			row += str(segment[y])
		rows.append(row)
	var bridge := true
	for x in range(11, 78):
		bridge = bridge and str(rows[29])[x] == "="
	check(bridge, "the dry upper bridge still spans the whole pump room on row 29")
	var sump := true
	for x in range(46, 56):   # 兩邊各六格是走得上來的斜坡（NE-706）
		for y in range(36, 39):
			sump = sump and str(rows[y])[x] != "#"
		sump = sump and str(rows[39])[x] == "#"
	check(sump and str(rows[36])[39] == "#" and str(rows[36])[62] == "#", "the sump is a three-row pit between dry floors, with a slope on each side (columns 40-61)")
	var locker_x := -1
	var badge_x := -1
	var spares: Array[Vector2i] = []
	for spawn: Dictionary in layout.spawns:
		var resource: Resource = spawn.get("resource")
		var cell: Vector2i = spawn["cell"]
		if resource is NpcData and (resource as NpcData).id == &"ch3_pump_locker":
			locker_x = cell.x
		elif resource is NpcData and (resource as NpcData).id == &"ch3_lost_badge":
			badge_x = cell.x
		elif resource is CreditPileData and (resource as CreditPileData).requires_flag == &"ch3_pump_low":
			spares.append(cell)
		if resource is NpcData:
			check((resource as NpcData).spawn_unless_flag != &"ch3_pump_low", "%s does not come back once the sump is drained" % (resource as NpcData).id)
	check(locker_x == 72 and badge_x == 50, "the duty locker (x72) and the dropped badge (x50) keep their places (%d, %d)" % [locker_x, badge_x])
	check(spares.size() == 1 and spares[0] == Vector2i(74, 35),
			"the maintenance spares stay behind the dry back floor and appear only at low water (%s)" % [spares])


func _test_pump_drain_lighting() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var data: LevelData = _datas["pump"]
	var event: LightingEvent
	for candidate in data.lighting_events:
		if candidate.id == &"pump_drained":
			event = candidate
			break
	check(event != null and event.requires_flag == &"ch3_pump_low", "the pump light waits for the authored drain result")
	if event == null:
		return
	var level := Level.new()
	level.configure(data)
	runner.get_tree().root.add_child(level)
	await frames(4)
	var player := level.player
	player.global_position.x = (event.start_tile + 1) * data.tile_size
	level._update_lighting_events(0.0)
	level._lighting.snap()
	check(not level._lighting.has_override(event.id), "position alone never changes the high-water look")
	GameState.set_flag(&"ch3_pump_low")
	level._update_lighting_events(0.0)
	level._lighting.snap()
	check(level._lighting.has_override(event.id) and is_equal_approx(level._lighting.current.fog_density, event.profile.fog_density),
			"the low-water result switches to the clearer ambient look")
	player.global_position.x = (event.start_tile - 1) * data.tile_size
	level._update_lighting_events(0.0)
	level._lighting.snap()
	check(not level._active_lighting_events.has(event.id) and is_equal_approx(level._lighting.current.fog_density, data.lighting_zones[0].profile.fog_density),
			"the original entrance remains outside the drained light")
	level.queue_free()
	await frames(4)
	GameState.start_new_run(GameState.difficulties[1])


## 餐桌整場都在、畫在兩個人前面，不跟著人坐下起身切換；凜離開時不從老K身上穿過去（NE-585，舞台改用關卡的廚房 NE-575）。
func _test_meal_table() -> void:
	for id: StringName in [&"ch3_t_c00_breakfast", &"ch3_t_c00_choice", &"ch3_t_c00_ask", &"ch3_t_c00_go", &"ch3_t_c22_door", &"ch3_t_c22_second", &"ch3_t_c22_note"]:
		var steps: Array = Story._scenes[id]["steps"]
		var opening: Dictionary = steps.filter(func(step: Dictionary) -> bool: return step["do"] == "scene")[0]
		var tables: Array = StageLibrary.definition(StringName(opening["id"]))["layers"].filter(func(layer: Dictionary) -> bool: return layer.get("id") == "dining_table")
		check(tables.size() == 1 and tables[0].get("visible", true), "%s starts with the table in place" % id)
		check(not steps.any(func(step: Dictionary) -> bool: return step["do"] == "prop_visible" and step.get("id") == "dining_table"), "%s never takes the table away" % id)
		check(steps.all(func(step: Dictionary) -> bool: return step["do"] != "actor" or int(step["layer"]) < int(tables[0]["actor_slot"])), "%s keeps both people behind the table edge" % id)
	var at := {}
	for step: Dictionary in Story._scenes[&"ch3_t_c00_go"]["steps"]:
		if step["do"] == "actor":
			at[step["id"]] = float(step["pos"][0])
		elif step["do"] == "move" and step["id"] == "rin":
			check(signf(float(step["to"][0]) - float(at["k"])) == signf(float(at["rin"]) - float(at["k"])), "Rin leaves on her own side of the table, not through Old K")


## 劇情依進度挑段落。
func _test_story_gates() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	check(str(GameState.get_flag(&"room_choice")) == "unset", "a new run has no room proposal")
	check(Story.resolve_dispatch(&"ch3_dispatch_old_k") == &"ch3_t_c00_breakfast", "the chapter opens with breakfast at the counter")
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c04_no_index", "without the clinic index Sister Zhi says where to get it")
	StoryItems.acquire(&"ch2_clinic_index")
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c04_counter", "with the index the public check starts")
	check(Story.resolve_dispatch(&"ch3_dispatch_report") == &"ch3_t_c05_locked", "the public report needs the review number first")
	GameState.set_flag(&"ch3_clinic_access")
	GameState.set_flag(MealRound.STARTED)
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c05_lunch_wait", "while the lunches are out she only says who is waiting")
	GameState.set_flag(MealRound.SERVED)
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c08_result", "the report can stay unread: the finished round is enough")
	GameState.set_flag(MealRound.DONE)
	check(Story.resolve_dispatch(&"ch3_dispatch_zhi") == &"ch3_t_c08_eleven", "afterwards the kitchen hears about eleven portions")
	GameState.set_flag(&"ch3_janus_aftercare_done")
	check(Story.resolve_dispatch(&"ch3_dispatch_gatekeeper") == &"ch3_t_c12_revisit", "without the bowl the gatekeeper has nothing new")
	StoryItems.acquire(&"ch3_jia_bowl")
	check(Story.resolve_dispatch(&"ch3_dispatch_gatekeeper") == &"ch3_t_c12_meal", "with the covered bowl Rin can hand him his lunch")
	check(Story.resolve_dispatch(&"ch3_dispatch_control_box") == &"ch3_t_c01_box", "the lift box first explains the interlock")
	GameState.set_flag(&"ch3_interlock_seen")
	check(Story.resolve_dispatch(&"ch3_dispatch_control_box") == &"ch3_t_c02_call_early", "calling before draining only explains what is missing")
	for done in [&"ch3_pump_low", &"ch3_wet_branch_isolated", &"ch3_lift_powered"]:
		GameState.set_flag(done)
	check(Story.resolve_dispatch(&"ch3_dispatch_control_box") == &"ch3_t_c02_call", "all three water and power steps let the lift come down")
	check(Story.resolve_dispatch(&"ch3_dispatch_call") == &"ch3_t_c23_quiet_day", "Egret does not call before supper")
	check(Story.validate().is_empty(), "the merged story passes validation")
	GameState.start_new_run(GameState.difficulties[1])


func _test_clinic_review_handoff() -> void:
	var scene: Dictionary = Story._scenes["ch3_t_c04_counter"]
	var holders: Array[String] = []
	for step: Dictionary in scene["steps"]:
		if step.get("do") == "prop_hold" and step.get("id") == "clinic_review_slip":
			holders.append(step["actor"])
	check(holders == ["zhi", "rin"], "Zhi puts the review slip in Rin's hand at the public counter")
	check(scene["results"].count({"kind": "item_acquire", "id": "ch3_review_slip"}) == 1,
			"the original clinic result awards one review slip")


func _test_showroom_receipt_stamp() -> void:
	var scene: Dictionary = Story._scenes["ch3_t_c15_posted"]
	var held_stamp := false
	var showed_ink := false
	for step: Dictionary in scene["steps"]:
		if step.get("do") == "prop_hold" and step.get("id") == "showroom_receipt_stamp":
			held_stamp = step.get("actor") == "lin"
		elif step.get("do") == "prop_visible" and step.get("id") == "showroom_receipt_mark":
			showed_ink = held_stamp and step.get("visible", false)
	check(showed_ink, "Lin holds the reception stamp before marking the posted receipt")
	check(scene["results"].count({"kind": "item_acquire", "id": "ch3_tour_card"}) == 1,
			"the original posting result issues one tour card")


func _test_morning_window_measurement() -> void:
	var scene: Dictionary = Story._scenes["ch3_t_c16_morning"]
	var stage := StageLibrary.definition(&"ch3_morning_window")
	var ruler: Rect2
	for layer: Dictionary in stage.get("layers", []):
		if layer.get("id") == "morning_paper_ruler":
			var bounds: Array = layer["rect"]
			ruler = Rect2(bounds[0], bounds[1], bounds[2], bounds[3])
	var contacts: Array[Vector2] = []
	var invitation_seat := false
	for step: Dictionary in scene["steps"]:
		if step.get("do") == "reach" and step.get("prop") == "morning_paper_ruler":
			var point := StageLayers.vec2_of(step["to"])
			check(ruler.has_point(point) and step.get("space") == "prop" and step.get("id") == "rin",
					"Rin's hand follows the visible ruler on the sill")
			contacts.append(point)
		elif step.get("do") == "move" and step.get("pose_support") == "window_chair":
			invitation_seat = contacts.size() == 2
	check(contacts.size() == 2 and contacts[0].x < contacts[1].x,
			"Rin measures along the morning ruler before the chair trial")
	check(invitation_seat, "the morning ruler keeps the invitation chair trial")


func _test_late_window_chair() -> void:
	var scene: Dictionary = Story._scenes["ch3_t_c16_late"]
	var stage := StageLibrary.definition(&"ch3_late_window")
	var touch := false
	var move := false
	var released := false
	for step: Dictionary in scene["steps"]:
		if step.get("do") == "reach" and step.get("id") == "rin":
			if step.get("prop") == "late_window_chair":
				touch = not move and step.get("space") == "prop"
			elif step.get("release", false):
				released = move
		elif step.get("do") == "prop_move" and step.get("id") == "late_window_chair":
			for layer: Dictionary in stage.get("layers", []):
				if layer.get("id") == "late_window_chair":
					var start := StageLayers.vec2_of(layer["pos"])
					var finish := StageLayers.vec2_of(step["to"])
					move = touch and finish.x > start.x and is_equal_approx(finish.y, start.y)
	check(released, "Rin grips the late window chair, moves it along the floor, and releases it")
	var replay: Dictionary = Story._scenes["ch3_t_c16_late_revisit"]
	check(not replay["steps"].any(func(step: Dictionary) -> bool: return step.get("do") == "prop_move"),
			"the late window revisit only recalls the room notes")


func _test_office_continuation_sources() -> void:
	var original := Story.progress_snapshot()
	var box := load("res://data/npcs/ch3_petition_box.tres") as NpcData
	var bench := load("res://data/npcs/ch3_waiting_bench.tres") as NpcData
	Story.restore_progress([])
	GameState.set_flag(&"ch3_petition_receipt_taken", true, false)
	check(not Story.is_npc_presentation(box, 0, &"ch3_t_c19_watch"), "a receipt flag without the completed take segment cannot claim the office follow-up")
	Story.restore_progress([&"ch3_t_c18_box"])
	check(Story.is_npc_presentation(box, 0, &"ch3_t_c19_watch"), "the original take segment admits its unread follow-up after the receipt changes the dispatcher")
	check(not Story.is_npc_presentation(box, 0, &"ch3_t_c16_proposed"), "the petition box cannot claim an unrelated room proposal")
	GameState.set_flag(&"ch3_trade_overheard", true, false)
	check(not Story.is_npc_presentation(bench, 0, &"ch3_t_c21_route"), "the waiting bench needs the completed record segment before it can continue")
	Story.restore_progress([&"ch3_t_c18_box", &"ch3_t_c20_recorded"])
	check(Story.is_npc_presentation(bench, 0, &"ch3_t_c21_route"), "the original bench admits the unread walking directions after the record changes the dispatcher")
	Story.restore_progress([&"ch3_t_c18_box", &"ch3_t_c20_recorded", &"ch3_t_c21_route"])
	check(not Story.is_npc_presentation(bench, 0, &"ch3_t_c21_route"), "a completed continuation cannot settle its original bench a second time")
	Story.restore_progress(original)
	GameState.start_new_run(GameState.difficulties[1])


func _test_office_movement() -> void:
	var old_k_walks := 0
	for scene_id in ["ch3_t_c18_box", "ch3_t_c20_rest"]:
		var steps: Array = Story._scenes[scene_id]["steps"]
		for step: Dictionary in steps:
			match String(step.get("do", "")):
				"actor":
					var floor_y := 300.0 if step["id"] == "rin" else 285.0
					check(step["pos"][1] == floor_y and step.get("ground") == floor_y,
							"%s starts %s on the correct standing surface" % [scene_id, step["id"]])
				"move":
					if step["id"] == "old_k":
						old_k_walks += 1
						check(step["to"][1] == 285 and step.get("wait", true) == false,
								"%s lets the indoor walk overlap the next action" % scene_id)
	check(old_k_walks == 3, "the office keeps Old K's entrance and both return walks")


## 關卡接點：守門人停機的頻道、要扶他坐好才開的電梯、傍晚換到廚房的老K、診所門要核對完成。
func _test_level_hooks() -> void:
	var gate: LevelData = _datas.get("gate_hall")
	check(gate != null and gate.channel_done_flags.get(&"ch3_janus_down", &"") == &"ch3_janus_disabled", "the gatekeeper fight writes the disabled flag through a level channel")
	var lift := Checks.portal_by_id(gate, &"gate_lift") if gate != null else null
	check(lift != null and lift.requires_flag == &"ch3_janus_aftercare_done", "the edge lift opens only after the gatekeeper is helped back to his chair")
	var clinic: LevelData = _datas.get("clinic")
	var door := Checks.portal_by_id(clinic, &"clinic_gate") if clinic != null else null
	check(door != null and door.requires_flag == &"ch3_report_reconciled", "the gate hall needs the reconciled report")
	var shop: LevelData = _datas.get("pawnshop")
	var counter: NpcData = null
	var kitchen: NpcData = null
	var legend: Dictionary = shop.legend if shop != null else {}
	for key: String in legend:
		var npc := legend[key] as NpcData
		if npc != null and npc.id == &"ch3_old_k":
			counter = npc
		elif npc != null and npc.id == &"ch3_old_k_kitchen":
			kitchen = npc
	check(counter != null and kitchen != null and counter.spawn_unless_flag == &"ch3_trade_overheard" and kitchen.spawn_requires_flag == &"ch3_trade_overheard",
			"Old K moves from the counter to the kitchen once Rin has heard the trade")


## 當舖的章末：接受下一個週日的邀約寫下旗標就結束本章（開發版可接到下一章）。
func _test_chapter_end() -> void:
	var shop: LevelData = _datas.get("pawnshop")
	check(shop != null and shop.complete_on_flag == &"ch3_shore_closed" and shop.next_level == "res://data/levels/ch4_pawnshop.tres", "the pawnshop ends chapter 3 on its flag at the next Sunday handoff")
	if shop == null:
		return
	GameState.start_new_run(GameState.difficulties[1])
	var level := await start_level(shop)
	var done := [false]
	level.completed.connect(func() -> void: done[0] = true)
	GameState.set_flag(&"ch3_shore_closed")
	for i in 600:
		if done[0]:
			break
		await frames(2)
	check(done[0], "setting the chapter flag plays the end card and completes the chapter")
	await end_level(level)
	GameState.start_new_run(GameState.difficulties[1])
