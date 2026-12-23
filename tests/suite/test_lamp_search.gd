class_name LampSearchSuite
extends TestSuite
## 把燈移過去（NE-586）：光的角度決定看不看得到、掛好才算數、兩邊都找到門才開、燈留在最後掛的位置、舊存檔不必重做。

const SHOP := "res://data/levels/ch5_pawnshop.tres"
const LATER_SHOP := "res://data/levels/ch6_pawnshop.tres"
const SPEC := "res://data/lamp_search/pawnshop.json"
const WATCH := &"ch5_pawnshop_watch_read"
const RAINCOAT := &"ch5_pawnshop_raincoat_read"


func run() -> void:
	_test_angles()
	_test_text_fits()
	await _test_whole_search()
	await _test_other_order()
	await _test_old_save()


func _hook(spec: Dictionary, id: String) -> Vector2:
	return Vector2(spec["hooks"][id]["at"][0], spec["hooks"][id]["at"][1])


func _relief(spec: Dictionary, hook: String, view: String) -> float:
	var at: Array = spec["views"][view]["at"]
	return LampSearch.raking(_hook(spec, hook), Vector2(at[0], at[1]))


func _test_angles() -> void:
	var spec := LampSearch.read(SPEC)
	check(not spec.is_empty(), "the lamp room's data loads")
	check(_relief(spec, "shelf_left", "watch") >= LampSearch.CLEAR, "a low lamp beside the shelf brings up the watch tag")
	check(_relief(spec, "shelf_ladder", "raincoat") >= LampSearch.CLEAR, "the lamp on the ladder brings up the raincoat tag")
	check(_relief(spec, "shelf_top", "watch") < 0.05 and _relief(spec, "shelf_top", "raincoat") < 0.05,
		"a lamp in front of the shelf shows both tags flat")
	check(_relief(spec, "post", "heights") >= LampSearch.CLEAR, "the far pillar has something of its own to show")
	for id: String in spec["hooks"]:
		var shown: Array = (spec["views"] as Dictionary).keys().filter(func(view: String) -> bool: return _relief(spec, id, view) >= LampSearch.CLEAR)
		check(shown.size() <= 2, "hook %s never answers everything at once" % id)


## 壓痕一次比一次短，三種語言都有字，字型也都有那些字。
func _test_text_fits() -> void:
	var spec := LampSearch.read(SPEC)
	var font := Typography.font(&"body")
	var papers: Dictionary = (spec["views"] as Dictionary).merged({"page": spec["page"]})
	for id: String in papers:
		var texts: Dictionary = papers[id]["text"]
		for language in ["zh", "en", "ja"]:
			var lines: Array = texts.get(language, [])
			check(not lines.is_empty(), "%s has %s text" % [id, language])
			for index in lines.size():
				var line: String = lines[index]
				if papers[id]["kind"] == "blank" and index > 0:
					check(line.length() < str(lines[index - 1]).length(), "%s %s gets shorter each time" % [id, language])
				for i in line.length():
					check(font.has_char(line.unicode_at(i)), "%s: the font has %s" % [id, line[i]])


func _open(path: String) -> Level:
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _search(level: Level) -> LampSearch:
	return level.get_node_or_null("LampSearch") as LampSearch


func _stand(level: Level, x: float) -> void:
	level.player.global_position = Vector2(x, 320.0)


## 站著等，場景一出現就按到底。
func _wait_for(flag: StringName, seconds := 6.0) -> bool:
	for i in int(seconds * 60.0):
		if Story.is_cinematic_active():
			Story.skip_cinematic()
		if GameState.has_flag(flag):
			return true
		await frames(1)
	return false


func _spot_at(lamp: LampSearch, x: float) -> LampSearch.Spot:
	for child in lamp.get_children():
		if child is LampSearch.Spot and is_equal_approx((child as LampSearch.Spot).position.x, x):
			return child
	return null


func _begin() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.outcomes.refresh_derived()


func _test_whole_search() -> void:
	_begin()
	var level := await _open(SHOP)
	var lamp := _search(level)
	check(lamp != null and lamp.active and lamp.hook == "bench", "the shop starts dark with the lamp at the workbench")
	if lamp == null:
		await end_level(level)
		return
	_stand(level, 566.0)
	await frames(90)
	check(not GameState.has_flag(WATCH), "nothing is found before the lamp is moved")
	lamp.take()
	_stand(level, 521.0)
	await frames(100)
	check(lamp.held and not GameState.has_flag(WATCH), "a swinging lamp in the hand is not enough")
	check(level.player.is_noncombat_room(), "the gun is away while the lamp is in the hand")
	for side: float in [-1.0, 1.0]:
		_stand(level, 741.0 + side * 30.0)
		await frames(90)
		check(lamp._view_id == "guitar" and lamp._view_left == (side > 0.0), "the tag moves out of the way of whoever carries the lamp past it")
	_stand(level, 521.0)
	await frames(30)
	lamp.hang("shelf_top")
	await frames(100)
	check(not GameState.has_flag(WATCH), "light from the front finds nothing")
	lamp.take()
	lamp.hang("shelf_left")
	check(await _wait_for(WATCH), "light from the side finds the watch tag")
	check(not GameState.has_flag(LampSearch.LABELS), "one tag is not both")
	lamp.take()
	_stand(level, 628.0)
	await frames(60)
	check(lamp._view_id == "raincoat" and lamp._view.relief >= LampSearch.HELD_RELIEF * 0.95, "standing beside a pressed tag with the lamp in the hand always shows a trace of the writing")
	check(lamp._view_rect().end.y <= level.player.global_position.y - 58.0 or not lamp._view_rect().grow_side(SIDE_BOTTOM, 200.0).has_point(level.player.global_position - Vector2(0.0, 58.0)),
			"the enlarged tag never lies over her head")
	var spot := _spot_at(lamp, 628.0)
	check(spot.interaction_available(), "the ladder hook can be used")
	lamp.hang("shelf_ladder")
	await frames(3)
	check(not spot.interaction_available() and spot._prompt.text == lamp._prompt_text("hook"), "no offer to take the lamp while it is still on its way to the hook")
	check(await _wait_for(LampSearch.LABELS), "the second tag settles the pair")
	check(not GameState.has_flag(LampSearch.DONE), "the counter is still unread, so the street stays shut")
	lamp.take()
	_stand(level, 838.0)
	check(not lamp._can_push(), "both hands are needed at the counter")
	lamp.hang("counter")
	await frames(30)
	check(lamp.gleam() >= LampSearch.CLEAR and lamp.path_shown() >= LampSearch.CLEAR, "a lamp on the counter shows the worn rim and the worn floor")
	check(lamp._can_push(), "the worn stretch can be pushed")
	lamp._push()
	for i in 240:
		if lamp._view_id == LampSearch.PAGE:
			break
		await frames(1)
	check(lamp._view_id == LampSearch.PAGE and lamp._view.lines.size() == 4, "pushing it opens the ledger at Rin's page")
	check(await _wait_for(LampSearch.LEDGER), "the ledger opens")
	check(GameState.has_flag(LampSearch.DONE), "both halves open the street")
	await end_level(level)
	level = await _open(SHOP)
	lamp = _search(level)
	check(lamp != null and not lamp.active and lamp.hook == "counter", "coming back: the power is on and the lamp is where it was left")
	await end_level(level)
	level = await _open(LATER_SHOP)
	lamp = _search(level)
	check(lamp != null and not lamp.active and lamp.hook == "counter", "chapter six still has the lamp in that place")
	await end_level(level)


func _test_other_order() -> void:
	_begin()
	GameState.set_flag(&"ch1_label_watch_seen")
	var level := await _open(SHOP)
	var lamp := _search(level)
	lamp.take()
	_stand(level, 838.0)
	lamp.hang("counter")
	await frames(30)
	lamp._push()
	check(await _wait_for(LampSearch.LEDGER) and not GameState.has_flag(LampSearch.DONE), "the counter can come first")
	lamp.take()
	lamp.hang("shelf_left")
	_stand(level, 540.0)
	check(await _wait_for(WATCH), "the watch tag still answers afterwards")
	await end_level(level)


func _test_old_save() -> void:
	_begin()
	GameState.set_flag(LampSearch.LABELS)
	GameState.set_flag(LampSearch.LEDGER)
	Story.outcomes.refresh_derived()
	var level := await _open(SHOP)
	var lamp := _search(level)
	check(lamp != null and not lamp.active and lamp.hook == "bench", "a finished old save keeps the lights on")
	await end_level(level)
	_begin()
