class_name StreetActSuite
extends TestSuite
## 路上的小戲（ST-90）：每一齣的資料讀得到、台詞存在；主角走進來就演、演完寫旗標、走掉收回原樣、讀檔後停在最後的樣子。

const DIR := "res://data/street_acts/"
const MAPS: Array[String] = ["ch1_street", "ch2_harbor_street", "ch2_market", "ch2_ledger_front", "ch4_revival_lounge", "ch4_factory_safety", "ch4_nursing_ward", "ch6_broadcast_overpass", "ch6_broadcast_outside"]


func run() -> void:
	_test_data()
	for map in MAPS:
		await _test_play("res://data/levels/%s.tres" % map)
	GameState.start_new_run(GameState.difficulties[1])


func _test_data() -> void:
	for file in DirAccess.get_files_at(DIR):
		var spec: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
		check(StreetAct.problem_in(spec).is_empty(), "%s: %s" % [file, StreetAct.problem_in(spec)])
		for id in StreetAct.scene_ids(DIR + file):
			check(Story._scenes.has(StringName(id)) or Story._scenes.has(id), "%s: the scene %s exists" % [file, id])
	var broken := {"flag": "x", "zone": [0, 1], "row": 1, "cast": {}, "steps": [{"do": "walk", "who": "nobody", "col": 1}]}
	check(StreetAct.problem_in(broken).contains("第 0 步"), "a step for someone who is not there is named")


func _open(path: String) -> Level:
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _test_play(path: String) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	var listed := StreetAct.listed(load(path) as LevelData)
	check(not listed.is_empty(), "%s lists its acts" % path.get_file())
	var later := PackedStringArray()
	for entry in listed:
		if StreetAct.read(entry).has("since"):
			later.append(entry)
	var first := PackedStringArray(Array(listed).filter(func(entry: String) -> bool: return not later.has(entry)))
	if not first.is_empty():
		await _test_acts(path, first)
	if later.is_empty():
		return
	for entry in later:
		var since := StringName(str(StreetAct.read(entry)["since"]))
		var early := await _open(path)
		var waiting := early.get_node(entry.get_file().get_basename()) as StreetAct
		await _stand(early, waiting._at((float(waiting._spec["zone"][0]) + float(waiting._spec["zone"][1])) * 0.5))
		check(not waiting.playing and waiting._props.values().all(func(prop: Sprite2D) -> bool: return not prop.visible), "%s is not there yet" % waiting.name)
		await end_level(early)
		GameState.set_flag(since, true)
	var after := await _open(path)
	for entry in first:
		var until := StringName(str(StreetAct.read(entry).get("until", "")))
		if until != &"" and GameState.has_flag(until):
			check(not after.has_node(entry.get_file().get_basename()), "%s is gone after %s" % [entry.get_file(), until])
	await end_level(after)
	await _test_acts(path, later)


## 這幾齣從頭演到尾。
func _test_acts(path: String, listed: PackedStringArray) -> void:
	var level := await _open(path)
	for entry in listed:
		var act := level.get_node_or_null(entry.get_file().get_basename()) as StreetAct
		check(act != null, "%s is on the street" % entry)
		if act == null:
			continue
		if (act._spec["steps"] as Array).is_empty():   # 只是停在那裡的東西
			await _stand(level, act._at(float(act._spec["zone"][0])))
			check(act._props.values().all(func(prop: Sprite2D) -> bool: return prop.visible), "%s is there" % act.name)
			if act._spec.has("hum"):
				check(act.find_children("*", "AudioStreamPlayer2D", false, false).any(func(hum: AudioStreamPlayer2D) -> bool: return hum.playing), "%s can be heard" % act.name)
			continue
		var zone: Array = act._spec["zone"]
		var middle := act._at((float(zone[0]) + float(zone[1])) * 0.5)
		await _stand(level, middle)
		check(act.playing, "%s starts when she walks in" % act.name)
		# 剛好離開演出的範圍，人還沒收起來（StreetAct.DRAW_REACH）；瞬移得更遠再回來，人物會來不及站好
		var last := act._at(float(zone[1])).x   # 從最右邊的人算起，不然剛好站在界線上
		for npc: NpcActor in act._cast.values():
			last = maxf(last, npc.global_position.x)
		await _stand(level, Vector2(last + (float(act._spec.get("leave", StreetAct.LEAVE)) + 3.0) * 16.0, middle.y))
		check(not act.playing and not act.done, "%s waits for her when she walks off" % act.name)
		await _stand(level, middle)
		for i in 3600:
			if act.done:
				break
			level.player.global_position = middle
			await physics_frames(1)
		check(act.done and GameState.has_flag(StringName(StreetAct.flag(entry))), "%s plays to the end" % act.name)
		check(act.misses.is_empty(), "%s: every hand gets where it reaches (%s)" % [act.name, ", ".join(act.misses)])
	await end_level(level)
	await _test_leaving(path, listed)
	level = await _open(path)
	for entry in listed:
		var act := level.get_node(entry.get_file().get_basename()) as StreetAct
		check(act.done and not act.playing, "%s stays finished after a load" % act.name)
	await end_level(level)


## 演到一半就離開這張地圖：還在等的步驟要跟著消失（醒來找不到人會印錯誤，測試就不通過）。
func _test_leaving(path: String, listed: PackedStringArray) -> void:
	for entry in listed:
		GameState.set_flag(StringName(StreetAct.flag(entry)), false)
	for frames in [2, 40, 200]:
		var level := await _open(path)
		var act := level.get_node(listed[0].get_file().get_basename()) as StreetAct
		var there := act._at(float(act._spec["zone"][0]) + 6.0)
		await _stand(level, there)
		await physics_frames(frames)
		check(act.playing or (act.done and frames == 200), "%s is still going when she leaves the map" % act.name)
		await end_level(level)
		await physics_frames(4)
	for entry in listed:
		GameState.set_flag(StringName(StreetAct.flag(entry)), true)


func _stand(level: Level, where: Vector2) -> void:
	for i in 4:
		level.player.global_position = where
		level.player.velocity = Vector2.ZERO
		await physics_frames(1)
