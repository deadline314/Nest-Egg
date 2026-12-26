extends "res://tools/scenarios/street_walk_scenario.gd"
## 交盤一次做完，無線電邊走邊聽，一路走進復原館、走到阿梨面前（NE-686）。用真正的 Main 換區；存檔寫在輸出資料夾。
##   --scenario=handoff_walk [--stop=cabinet]（只錄到收好回執）

const HANDOFF := "res://data/levels/ch1_handoff.tres"
const LOUNGE := "res://data/levels/ch1_lounge.tres"

## 走到交盤之前應該做完的事：任務欄才會是對的那一件。
const BEFORE: Array[StringName] = [&"ch1_prologue_bench_done", &"ch1_prologue_jump_done", &"ch1_prologue_shot_done", &"ch1_prologue_melee_done",
	&"ch1_prologue_guard_done", &"ch1_prologue_dash_done", &"ch1_prologue_service_heard", &"ch1_prologue_exit", &"ch1_dinner_done", &"ch1_heard_brief",
	&"watchdog_defeated", &"ch1_flood_gate_open", &"ledger_disk_obtained", &"ability_dash", &"weapon_blade_taken", &"ability_block"]

var _main: Node


func run() -> void:
	await open(HANDOFF, BEFORE, &"ch1_data_disk")
	await wait(1.0)
	await _go(16.5 * 16.0)
	await wait(0.6)
	print("PRESS %.1f" % (Engine.get_process_frames() / 60.0))
	await press(&"interact")
	await _read_through()
	print("DONE handoff=%s %.1f" % [GameState.has_flag(&"ch1_handoff_done"), Engine.get_process_frames() / 60.0])
	await wait(0.5)
	if "--stop=cabinet" not in OS.get_cmdline_user_args():
		await _go(44.0 * 16.0)
		await press(&"interact")
		await _room(LOUNGE)
		print("LOUNGE radio=%s %.1f" % [Story._layer._radio_active, Engine.get_process_frames() / 60.0])
		_aim_ahead()
		await wait(0.8)
		await _go(28.0 * 16.0)
		await wait(1.5)
		await press(&"interact")
		await wait(1.5)
		print("TALK radio=%s %.1f" % [Story._layer._radio_active, Engine.get_process_frames() / 60.0])
	await finish()


## 開真正的 Main、設好旗標與身上的東西，換到要拍的區域。
func open(path: String, flags: Array[StringName], item: StringName = &"") -> void:
	Story.auto_skip = false
	Transition.instant = false
	_main = (load("res://game/main.gd") as GDScript).new()
	_main.set("_run_store", RunSaveStore.new(_out().path_join("slot.json")))
	add_child(_main)
	await wait(0.2)
	while _main.call("_route_pending"):
		await get_tree().process_frame
	_main.call("_on_start_requested", GameState.difficulties[1])
	await _room("")
	Story.reset_active_presentation(&"probe_setup")
	for flag in flags:
		GameState.set_flag(flag)
	if item != &"":
		StoryItems.acquire(item, false)
	_main.call("_on_area_requested", path)
	await _room(path)
	Story.scene_started.connect(func(id: StringName, _mode: StringName) -> void: print("SCENE %s %.1f" % [id, Engine.get_process_frames() / 60.0]))
	_aim_ahead()


func _out() -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			return argument.trim_prefix("--out=")
	return OS.get_cache_dir()


func press(action: StringName) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await wait(0.1)


## 像真人一樣讀完再按：一句出完停一下才往下。
func _read_through() -> void:
	var held := 0.0
	for i in 2400:
		await get_tree().process_frame
		if not Story.is_cinematic_active():
			if i > 30:
				return
			continue
		var scene: CutscenePlayer = Story._player
		if is_instance_valid(scene) and scene._dialogue.visible and scene._dialogue.is_complete():
			held += 1.0 / 60.0
			if held > 1.1:
				held = 0.0
				scene._advance_requested = true


## 換區的黑幕完全打開前按的鍵會被清掉，等開鎖才走。
func _go(x: float, _leap := false) -> void:
	await _unlocked()
	await super._go(x)


func _unlocked() -> void:
	for i in 600:
		if not GameplayLock.is_locked():
			return
		await get_tree().process_frame


func _room(path: String) -> void:
	for i in 3600:
		var current := _main.get("_screen") as Level
		if current != null and current.is_initialized() and (path.is_empty() or current.data.resource_path == path) and not _main.call("_route_pending"):
			level = current
			player = current.player
			return
		await get_tree().process_frame
	push_error("[handoff_walk] %s 沒有載入" % path)


## 準心放在人的前面一點：錄影時視窗看不見，滑鼠停在別處的話鏡頭會偏到一邊。
func _aim_ahead() -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(get_window().size) * Vector2(0.6, 0.55)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	Input.warp_mouse(motion.position)  # 準心讀的是真正的滑鼠位置
