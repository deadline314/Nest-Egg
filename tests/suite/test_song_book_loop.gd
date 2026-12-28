class_name SongBookLoopSuite
extends TestSuite
## 第六章的點歌簿（NE-614）：按住才翻、放開停在那一頁；書真的從檔案櫃搬到燈下；夾回去與帶著各自改變一件事。

const BOOTH := "res://data/levels/ch6_recording_booth.tres"
const SHOP := "res://data/levels/ch6_pawnshop.tres"
const PLAZA := "res://data/levels/ch6_harbor_plaza.tres"


func run() -> void:
	_test_data()
	_test_ledger_lines()
	await _test_flipping()
	await _test_carry()
	await _test_choices()
	await _test_shop()
	await _test_friday()
	await _test_payer()
	await _test_visitors()
	await _test_written_again()
	GameState.start_new_run(GameState.difficulties[1])


func _spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SongBookLoop.PATH))


func _open(path: String, flags := {}, holding := false) -> Level:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	if holding:
		StoryItems.acquire(SongBookLoop.ITEM, false)
	var data := (load(path) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	return await spawn_level(data)


func _loop(level: Level) -> SongBookLoop:
	return level.get_node_or_null("SongBookLoop") as SongBookLoop


func _stand(level: Level, place: String) -> void:
	var stand: Array = _spec()[place]["stand"]
	level.player.global_position.x = (float(stand[0]) + float(stand[1])) * 0.5
	await physics_frames(20)


func _texts(from: Variant, into: Array[Dictionary]) -> void:
	if from is Dictionary and (from as Dictionary).has("zh"):
		into.append(from)
	elif from is Dictionary:
		for value: Variant in (from as Dictionary).values():
			_texts(value, into)
	elif from is Array:
		for value: Variant in from:
			_texts(value, into)


func _test_data() -> void:
	var spec := _spec()
	check(SongBookLoop.check(spec) == "", "the request book's data is complete: %s" % SongBookLoop.check(spec))
	var texts: Array[Dictionary] = []
	_texts(spec, texts)
	check(texts.size() > 20 and texts.all(func(t: Dictionary) -> bool: return t.has("en") and t.has("ja")), "every request book text has three languages")
	var broken := spec.duplicate(true)
	broken["friday"].erase("letter")
	check(SongBookLoop.check(broken).begins_with("friday/letter"), "a book without the crossed-out letter is named")
	for id in SongBookLoop.scene_ids() + PackedStringArray(["ch6_t_request_remind", "ch6_b_song_friday", ThornBoss.SONG_HEARD, ThornBoss.SONG_ANSWER, ThornBoss.SONG_ANSWER_LATE]):
		check(Story.has_scene(id), "the request book scene exists: %s" % id)


## 按住一直翻、放開停住；每一格手指都捏在頁角上；翻到最後一頁才結束。
func _test_flipping() -> void:
	var screen := SongBookCounter.new()
	screen.configure(_spec(), null)
	runner.add_child(screen)
	await physics_frames(2)
	screen.set_process(false)
	screen.pressing = false
	var heard: Array[StringName] = []
	var listen := func(id: StringName) -> void: heard.append(id)
	Sfx.sound_played.connect(listen)
	for i in 60:
		_turn(screen, false)
	check(screen.pages.top == 0, "the book stays shut on its page until the player holds")
	for i in 90:
		_turn(screen, true)
	var early := screen.pages.top
	check(early >= 1, "holding turns pages (%d)" % early)
	check(heard.has(&"book_page_lift") and heard.has(&"book_page_turn") and not heard.has(&"book_page_flick"), "a slow page is picked up and carried over (%s)" % [heard])
	for i in 60:
		_turn(screen, false)
	var rest := screen.pages.top
	heard.clear()
	for i in 60:
		_turn(screen, false)
	check(screen.pages.top == rest and heard.is_empty(), "letting go stops on that page, without a sound (%s)" % [heard])
	var done: Array[bool] = [false]
	screen._at_the_end.connect(func() -> void: done[0] = true)
	var apart := 0.0
	for i in 1800:
		_turn(screen, true)
		if screen._step == SongBookCounter.Step.CARRY:
			apart = maxf(apart, screen._hand.goal.distance_to(SongBookCounter.BOOK_AT + screen.pages.grip_at(screen.pages.held)))
		if done[0]:
			break
	Sfx.sound_played.disconnect(listen)
	check(heard.has(&"book_page_flick"), "pages turned fast only flick past the thumb (%s)" % [heard])
	check(done[0] and screen.pages.top == int(_spec()["leaves"]), "it ends on the last page (%d)" % screen.pages.top)
	check(apart < 0.5, "while a page is in her hand the fingers never leave its corner (%.2f)" % apart)
	screen.queue_free()
	await physics_frames(2)


## 帳本上的字要大到讀得到：每一章的每一行、三種語言，折一次就放得進「付錢的人」左邊那一欄。
func _test_ledger_lines() -> void:
	var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
	var tight := PackedStringArray()
	for path: String in [RecorderLoop.PATH, SlipLoop.PATH, LunchboxLoop.PATH, WardListLoop.PATH, PayerLedger.PATH, SongBookLoop.PATH, LanternLoop.PATH]:
		var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for key: String in spec["ledger"]:
			if key in ["today", "payer"] or key.ends_with("_payer") or not spec["ledger"][key] is Dictionary:
				continue
			for tongue: String in ["zh", "ja", "en"]:
				var payer := font.get_string_size(str(_spec()["ledger"]["payer"][tongue]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
				var room := (LedgerBook.PAGE.y - LedgerBook.PAGE.x) * LedgerBook.WIDE / LedgerBook.ART.get_width() - payer - 12.0
				var rows := LedgerBook.fold(font, str(spec["ledger"][key][tongue]).format({"amount": 120}), 9)
				for i in rows.size():
					var row := rows[i]
					if LedgerBook.hand_width(font, row, 9) > room - LedgerBook.INDENT * i:
						tight.append("%s (%.0f/%.0f)" % [row, LedgerBook.hand_width(font, row, 9), room])
	check(tight.is_empty(), "every ledger line folds into its column at a readable size: %s" % " | ".join(tight))


func _turn(screen: SongBookCounter, down: bool) -> void:
	screen.pages.advance(1.0 / 60.0, SongBookCounter.FALL.y)
	screen.turn_on(1.0 / 60.0, down)


func _test_carry() -> void:
	var level := await _open(BOOTH)
	var loop := _loop(level)
	await _stand(level, "cabinet")
	check(loop._can_look(), "she can take the book off the cabinet")
	GameState.set_flag(SongBookLoop.ROOF_DONE, true)
	check(not loop._can_look(), "not after the roof")
	GameState.set_flag(SongBookLoop.ROOF_DONE, false)
	loop._pick_up()
	var biggest := 0.0
	var last := Vector2.INF
	var ground := INF
	var asked := 0
	for i in 700:
		await physics_frames(1)
		if not is_instance_valid(loop._hands):
			break
		if Story.framing._nearest_interaction() != null:
			asked += 1
		if loop._hands._box.visible:
			if last != Vector2.INF:
				biggest = maxf(biggest, loop._hands._box.global_position.distance_to(last))
			last = loop._hands._box.global_position
			ground = minf(ground, level.player.global_position.y - last.y)
	check(is_instance_valid(loop._screen), "the book opens under the lamp once it is down")
	check(level.player.is_noncombat_room() and asked == 0, "her gun stays away and nothing else asks for her hands (%d)" % asked)
	check(biggest < 3.0, "the book never jumps while she carries it (%.2f px in one step)" % biggest)
	check(ground > 12.0, "it never sinks to the floor (%.1f)" % ground)
	var on := Vector2(_spec()["console"]["at"][0], _spec()["console"]["at"][1])
	check(is_instance_valid(loop._on_console) and loop._on_console.global_position.distance_to(on) < 0.5 and last.distance_to(on) < 4.0, "it is put down where it stays (%s)" % last)
	await end_level(level)


func _test_choices() -> void:
	var level := await _open(BOOTH)
	var loop := _loop(level)
	loop._on_decided(&"return")
	check(GameState.has_flag(SongBookLoop.SONG) and not StoryItems.holds(SongBookLoop.ITEM) and SongBookLoop.ledger_key() == "return", "the slip goes back and the song is lined up")
	loop._on_scene_finished(SongBookLoop.FORWARD)
	check(not GameState.has_flag(SongBookLoop.SONG), "forwarding the call cuts Wake's line and the song drops out")
	await _stand(level, "cabinet")
	check(not loop._can_look(), "the book is looked through once")
	await end_level(level)
	level = await _open(BOOTH, {SongBookLoop.RELAYED: true})
	_loop(level)._on_decided(&"return")
	check(not GameState.has_flag(SongBookLoop.SONG), "with the line already cut the slip alone does not line it up")
	await end_level(level)
	level = await _open(BOOTH)
	_loop(level)._on_decided(&"keep")
	check(StoryItems.holds(SongBookLoop.ITEM) and not GameState.has_flag(SongBookLoop.SONG) and SongBookLoop.ledger_key() == "keep", "she can hold on to it")
	check(GameState.has_flag(&"ch6_song_slip_in_hand"), "and clip it on in the control room herself")
	await end_level(level)


func _test_shop() -> void:
	var from := StringName(str(_spec()["book"]["from"]))
	var level := await _open(SHOP, {SongBookLoop.TAKEN: true, SongBookLoop.CHOICE: "return"})
	await _stand(level, "book")
	check(not _loop(level)._can_read(), "the ledger waits until Old K has sat down")
	GameState.set_flag(from, true)
	check(_loop(level)._can_read(), "then she can open it with him")
	GameState.set_flag(SlipLoop.CHOICE, "keep")
	check(PayerLedger.older_lines().size() >= 1, "the earlier chapters' lines are in it too")
	await end_level(level)


func _test_friday() -> void:
	var level := await _open(PLAZA, {&"ch6_counter_care_done": true, SongBookLoop.TAKEN: true})
	check(not GameState.has_flag(&"ch6_friday_song_ready"), "no song on Friday without the slip")
	GameState.set_flag(SongBookLoop.SONG, true)
	Story.outcomes.refresh_derived()
	check(GameState.has_flag(&"ch6_friday_song_ready"), "the song plays on Friday once it is lined up")
	await end_level(level)


## 等到 done 成立，最多等遊戲裡的 seconds 秒：機器快慢不影響走了多久。
func _until(done: Callable, seconds: float) -> void:
	while seconds > 0.0 and not done.call():
		await frames(1)
		seconds -= runner.get_process_delta_time()


## 第五章：老K說完備份的事以後才能補那一行；按住才寫，放開就停；第六章翻得到，字也留著。
func _test_payer() -> void:
	var level := await _open("res://data/levels/ch5_pawnshop.tres", {SlipLoop.CHOICE: "return"})
	var ledger := level.get_node_or_null("PayerLedger") as PayerLedger
	var stand: Array = ledger._spec["book"]["stand"]
	level.player.global_position.x = (float(stand[0]) + float(stand[1])) * 0.5
	await physics_frames(20)
	check(not ledger.can_open(), "she cannot write it before she knows who paid")
	GameState.set_flag(PayerLedger.SINCE, true)
	check(ledger.can_open(), "after Old K tells her, the ledger can be opened")
	Story._seen[PayerLedger.TALK] = true
	var peek := ledger.open()
	check(peek.payers[-1] != "" and peek._book.paid == 0.0, "the last line waits with its payer empty")
	await _until(func() -> bool: return peek._legend.template != "", 40.0)
	await _until(func() -> bool: return false, 0.3)
	check(peek._book.written == 1.0 and peek._book.paid == 0.0, "her pen stops at the empty cell until she presses")
	Input.action_press(&"ui_accept")
	await _until(func() -> bool: return peek._book.paid > 0.1, 5.0)
	Input.action_release(&"ui_accept")
	await frames(1)
	var half := peek._book.paid
	await _until(func() -> bool: return false, 0.3)
	check(half > 0.0 and half < 1.0 and peek._book.paid == half, "it writes only while held (%.2f)" % half)
	Input.action_press(&"ui_accept")
	await _until(func() -> bool: return peek._book.paid >= 1.0, 20.0)
	await _until(func() -> bool: return false, 0.1)
	Input.action_release(&"ui_accept")
	await _until(func() -> bool: return peek._legend.template != "", 10.0)
	check(is_instance_valid(peek), "letting go after the last stroke does not close the book")
	Input.action_press(&"ui_accept")
	await frames(2)
	Input.action_release(&"ui_accept")
	var id := peek.get_instance_id()
	await _until(func() -> bool: return not is_instance_id_valid(id), 10.0)
	check(GameState.has_flag(PayerLedger.FILLED) and not ledger.can_open(), "it is written once and stays")
	await end_level(level)
	var later := LedgerPeek.new()
	GameState.set_flag(PayerLedger.WAGES, true)
	PayerLedger.fill_in(later, "x")
	check(later.lines.size() == 4 and later.payers[0] == "" and later.payers[1] != "" and later.payers[2] != "" and later.payers[3] == "" and later.hers == 1,
			"chapter six shows both paid lines in her hand: %s / %s" % [later.lines, later.payers])
	later.free()


## 看過帳本才有人來；只來還過東西的人，一次一位，凜走開再回來才換下一位；護理員的傘留在傘架。
func _test_visitors() -> void:
	var level := await _open(SHOP, {&"ch6_counter_care_done": true, &"ch6_unmooring_card_seen": true, SlipLoop.RETURNED: true, LunchboxLoop.RETURNED: true, WardListLoop.RETURNED: true})
	var visitors := level.get_node_or_null("LedgerVisitors") as LedgerVisitors
	level.player.global_position.x = 56.0 * 16.0
	await physics_frames(10)
	check(visitors._guest == null, "nobody comes before the ledger has been read")
	Story._seen[SongBookLoop.LEDGER] = true
	var told := Story.auto_skip
	Story.auto_skip = true
	await physics_frames(3)
	check(LedgerVisitors.talking(level) and not _loop(level)._can_read(), "the counter's prompt is put away while a visitor talks")
	check(visitors._guest._cast["banyan"].has_meta(MapBubbles.LISTENED) and level._bubble_anchor("old_k").has_meta(MapBubbles.LISTENED), "their words are as clear as words said to her")
	for who: String in ["banyan", "janus", "nurse"]:
		for i in 3600:
			await physics_frames(1)
			if visitors._guest != null and visitors._guest.done and visitors._guest.path.contains(who):
				break
		var guest := visitors._guest
		check(guest != null and guest.done and guest.path.contains(who), "%s comes in, talks and leaves" % who)
		check(guest.misses.is_empty(), "every reach lands: %s" % ", ".join(guest.misses))
		check(not guest._cast[who].visible, "%s is gone afterwards" % who)
		check(not LedgerVisitors.talking(level), "and the counter can be used again")
		await physics_frames(30)
		check(visitors._guest == guest, "the next one waits while she is still at the counter")
		if who == "nurse":
			check(guest._props["umbrella"].visible and not guest._props["list"].visible, "the umbrella stays in the stand, the list goes with her")
		level.player.global_position.x = 95.0 * 16.0
		await physics_frames(4)
		level.player.global_position.x = 56.0 * 16.0
	check(LedgerVisitors.waiting() == "", "those whose things were never given back do not come")
	Story.auto_skip = told
	await end_level(level)


## 單子已經還給蘇、線又斷了：在播放台寫一張再夾上去，手真的搆到夾子那裡，夾好以後看得到。
func _test_written_again() -> void:
	var level := await _open(BOOTH, {SongBookLoop.TAKEN: true, SongBookLoop.CHOICE: "return", SongBookLoop.RETURNED: true, SongBookLoop.RELAYED: true})
	var loop := _loop(level)
	level.player.global_position.x = 432.0
	await physics_frames(20)
	var before := level.get_child_count()
	loop._clip_after(SongBookLoop.WRITTEN)
	var writing := loop._clipping
	check(writing != null and writing.writes > 0, "she writes the slip first")
	await physics_frames(2)
	check(not is_nan(level.player.cart_drive), "nothing nearby asks for the key while she writes")
	var nearest := INF
	var hung := [false]
	for i in 600:
		await physics_frames(1)
		var hands := loop._clipping
		if is_instance_valid(hands) and hands != writing and hands.is_inside_tree():
			if not hands.put_down.is_connected(_hung.bind(hung)):
				hands.put_down.connect(_hung.bind(hung))
			nearest = minf(nearest, hands._box.global_position.distance_to(loop._at("tape")))
		elif hung[0]:
			break
	check(hung[0] and nearest < 1.5, "her hand reaches the clip on the tape machine (%.1f px, standing at %.0f)" % [nearest, level.player.global_position.x])
	check(level.get_child_count() == before + 1, "and the slip stays there")
	check((level.get_child(-1) as Node2D).z_index > WorldLayers.PROPS, "in front of the machine, where it can be seen")
	await end_level(level)


func _hung(hung: Array) -> void:
	hung[0] = true
