class_name SongBookScenario
extends ScenarioBase
## 第六章的點歌簿（NE-614）：從檔案櫃抱到燈下、翻到最後一頁、夾回去或帶著；當舖的帳本；禮拜五的廣場。
## 還過東西的人來找老K；第五章補上付錢的人。
## --only=booth,written,book,friday,visit,payer 只跑這幾段；--guest=flyer|banyan|janus|nurse；--choice=return|keep；--cut 蘇的線已經斷了；--pad 用真的手把 A 鈕按住。

var _want := "return"
var _pad := "--pad" in OS.get_cmdline_user_args()
var _screen: SongBookCounter


func run() -> void:
	Story.auto_skip = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--choice="):
			_want = argument.get_slice("=", 1)
	if await _at("booth", "ch6_recording_booth", 11.4, {SongBookLoop.RELAYED: "--cut" in OS.get_cmdline_user_args()}):
		await _walk_to(14.0)
		await capture("prompt")
		await _tap(&"interact")
		await _carry()
		await _flip()
	if await _at("written", "ch6_recording_booth", 27.0, {SongBookLoop.TAKEN: true, SongBookLoop.CHOICE: "return", SongBookLoop.RETURNED: true, SongBookLoop.RELAYED: true}):
		await _tap(&"interact")
		for i in 12:
			await wait(0.6)
			await capture("written_%02d" % i)
			if i == 2:
				await _tap(&"ui_accept")
				await _tap(&"ui_accept")
	if await _at("book", "ch6_pawnshop", 56.2, {&"ch6_bath_stool_set": true, &"ch6_bath_clothes_set": true, &"ch6_bath_care_done": true, &"ch6_counter_care_done": true, &"ch6_unmooring_card_seen": true, SongBookLoop.TAKEN: true, SongBookLoop.CHOICE: _want, SlipLoop.CHOICE: "return",
			RecorderLoop.RETURNED: true, PayerLedger.FILLED: true, PayerLedger.WAGES: true, LunchboxLoop.CHOICE: "return", WardListLoop.CHOICE: "return", WardListLoop.RETURNED: true}):
		await _tap(&"interact")
		await wait(1.8)
		await capture("ledger")
		await _talk_through("ledger")
		await wait(1.4)
	if await _at("payer", "ch5_pawnshop", 55.6, {PayerLedger.SINCE: true, &"ch5_shop_searched": true, &"ch5_fee_ledger_compared": true, RecorderLoop.RETURNED: true, SlipLoop.CHOICE: "return",
			LunchboxLoop.CHOICE: "return", LunchboxLoop.RETURNED: true, WardListLoop.CHOICE: "return", WardListLoop.RETURNED: true}):
		await _fill_payer()
	if await _at("visit", "ch6_pawnshop", 56.6, {&"ch6_bath_stool_set": true, &"ch6_bath_clothes_set": true, &"ch6_bath_care_done": true, &"ch6_counter_care_done": true, &"ch6_unmooring_card_seen": true}):
		await _visit()
	if await _at("friday", "ch6_harbor_plaza", 22.0, {&"ch6_counter_care_done": true, &"ch6_approach_ready": true, SongBookLoop.TAKEN: true, SongBookLoop.SONG: true}):
		for i in 14:
			await capture("friday_%02d" % i)
			await wait(1.1)
	await finish()


func _fill_payer() -> void:
	await _tap(&"interact")
	await wait(1.4)
	await _talk_through("payer_talk")
	var peek := (level.get_node("PayerLedger") as PayerLedger)._screen
	for i in 60:
		if peek._book.written >= 1.0 and peek._legend.template != "":
			break
		if i % 4 == 0:
			await capture("payer_line_%02d" % (i / 4))
		await wait(0.25)
	await wait(0.8)
	await capture("payer_wait")
	_press(true)
	for i in 5:
		await wait(0.25)
		await capture("payer_name_%d" % i)
	_press(false)
	await wait(1.6)
	await capture("payer_done")


func _visit() -> void:
	var who := "flyer"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--guest="):
			who = argument.get_slice("=", 1)
	for returned: StringName in LedgerVisitors.ACTS:
		GameState.set_flag(returned, who in LedgerVisitors.ACTS[returned])
	Story._seen[SongBookLoop.LEDGER] = true
	for i in 38:
		await wait(0.9)
		if "--write-movie" not in " ".join(OS.get_cmdline_args()):
			await capture("%s_%02d" % [who, i])


func _at(name_of: String, id: String, tile: float, flags: Dictionary) -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only=") and not name_of in argument.get_slice("=", 1).split(","):
			return false
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in flags:
		GameState.set_flag(flag, flags[flag])
	Story.outcomes.refresh_derived()
	var data := (load("res://data/levels/%s.tres" % id) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	if is_instance_valid(level):
		level.queue_free()
		await settle(4)
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	player.global_position.x = tile * 16.0
	player.facing = 1
	snap_camera()
	await wait(TITLE_CARD_TIME)
	await capture(name_of)
	return true


func _walk_to(tile: float) -> void:
	Input.action_press(&"move_right", 0.6)
	while player.global_position.x < tile * 16.0:
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	await wait(0.5)


func _carry() -> void:
	var loop := level.get_node("SongBookLoop") as SongBookLoop
	for i in 60:
		if not is_instance_valid(loop._hands):
			break
		await capture("carry_%02d" % i)
		await wait(0.16)
	_screen = loop._screen as SongBookCounter


## 先慢慢翻兩張、停下來看，再按著不放翻到底。
func _flip() -> void:
	if _screen == null:
		print("[song_book] the book did not open")
		return
	while not _screen.pressing:
		await get_tree().process_frame
	await capture("flip_00_open")
	_press(true)
	for i in 8:
		await wait(0.13)
		await capture("flip_slow_%02d" % i)
	_press(false)
	await wait(1.0)
	await capture("flip_rest")
	await wait(0.6)
	_press(true)
	var shot := 0
	while is_instance_valid(_screen) and _screen.pressing:
		await wait(0.3)
		await capture("flip_fast_%02d" % shot)
		shot += 1
	_press(false)
	for i in 6:
		await wait(0.3)
		await capture("slip_%02d" % i)
	await _talk_through("talk")
	while is_instance_valid(_screen):
		await get_tree().process_frame
	await wait(0.8)
	await capture("back")


func _press(down: bool) -> void:
	if not _pad:
		if down:
			Input.action_press(&"ui_accept")
		else:
			Input.action_release(&"ui_accept")
		return
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = down
	button.pressure = float(down)
	Input.parse_input_event(button)


func _talk_through(name_of: String) -> void:
	for i in 24:
		await wait(1.6)
		if not Story.is_cinematic_active():
			if i > 0:
				return
			continue
		var buttons := get_tree().root.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).is_visible_in_tree() and (b as Button).text != "")
		await capture("%s_%02d" % [name_of, i])
		if buttons.size() >= 2 and _want == "keep":
			await _tap(&"ui_down")
			await wait(0.2)
		await _tap(&"ui_accept")


func _tap(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
