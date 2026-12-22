class_name HomePapersScenario
extends RefCounted
## 截圖情境（--scenario=home_papers）：老K的筆記本（ST-78）、查驗通知與封條（ST-79）、第三章餐桌上的紙牌。
## 走近時的樣子各拍一張，特寫每種語言各拍一張；screenshot.gd 只負責派發。

const PLACES := [
	["notebook", "res://data/levels/ch6_pawnshop.tres", 50, []],
	["seal", "res://data/levels/ch6_pawnshop.tres", 40, [], &"ch6_t_basement_seal"],
	["seal_early", "res://data/levels/ch6_pawnshop.tres", 40, ["ch5_inspection_notice_read"], &"ch6_t_basement_seal_early"],
	["notice_before", "res://data/levels/ch5_pawnshop.tres", 73, []],
	["notice", "res://data/levels/ch5_pawnshop.tres", 73, ["ch5_ye_offer_declined"]],
	["lunch", "res://data/levels/ch3_pawnshop.tres", 89, [], &"ch3_t_lunch_plate"],
]
const PAPERS: Array[StringName] = [&"ch6_t_old_k_notebook_0", &"ch6_t_old_k_notebook_1", &"ch6_t_old_k_notebook_2", &"ch6_t_old_k_notebook_3", &"ch5_t_inspection_notice"]


static func run(host: Node) -> void:
	Story.auto_skip = false
	for place: Array in PLACES:
		_fresh(place[3])
		var level := Level.new()
		level.configure(load(place[1]))
		host.add_child(level)
		await host._settle(20)
		level.player.global_position = Vector2((float(place[2]) + 0.5) * level._layout.tile_size, level.player.global_position.y)
		await host._wait(1.6)
		host._capture("home_" + str(place[0]))
		if place.size() > 4:
			Story.play(place[4], false)
			for line in 2:
				await host._wait(1.6)
				host._capture("home_%s_line_%d" % [place[0], line])
				for pressed: bool in [true, false]:
					var event := InputEventAction.new()
					event.action = &"ui_accept"
					event.pressed = pressed
					Input.parse_input_event(event)
					await host._settle(2)
			Story.skip_cinematic()
		level.queue_free()
		await host._settle(4)
	for code: String in StoryLocale.LANGUAGES:
		Story.set_language(code)
		for index in PAPERS.size():
			var id := PAPERS[index]
			_fresh(["ch5_ye_offer_declined"])
			GameState.set_flag(&"ch6_restorations", index)
			Story.outcomes.refresh_derived()
			var level := Level.new()
			level.configure(load("res://data/levels/ch6_pawnshop.tres"))
			host.add_child(level)
			await host._settle(10)
			Story.play(id, false)
			await host._wait(2.4)
			host._capture("%s_%s" % [id, code])
			if id != PAPERS[-1]:
				await host._wait(3.4)
				host._capture("%s_%s_near" % [id, code])
			Story.skip_cinematic()
			await host._settle(6)
			level.queue_free()
			await host._settle(6)
	Story.set_language(StoryLocale.SOURCE_LANGUAGE)


static func _fresh(flags: Array) -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	for flag: String in flags:
		GameState.set_flag(StringName(flag))
