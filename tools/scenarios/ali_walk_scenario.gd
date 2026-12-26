extends "res://tools/scenarios/handoff_walk_scenario.gd"
## 跟阿梨一起從復原館走到麵攤（NE-687）：一起走、停下、走回頭、衝出去再等她，進門後一起走到攤子前。
##   --scenario=ali_walk [--log]（每 0.1 秒印一次兩個人的位置）
##   --bar：從坐下認識開始，一次聊完，邊走邊講到攤子前，停在要不要留（--sit 不點餐；--quick 對話快轉，看前後銜接）
##   --stall=stay|leave：從走進麵攤開始，留下來吃完或不留，再走去出口（--sit 不點餐）

const STALL := "res://data/levels/ch1_stall.tres"
const HANDED_IN: Array[StringName] = [&"ch1_handoff_done", &"ch1_disk_delivered"]
## 真的玩到「聊完、走出復原館」那一刻的存檔（測試用的同兩份）：點過餐的帳要記在存檔裡，光設旗標不夠。
const EVENING := "res://tests/fixtures/supper_evening_%s.json"


func run() -> void:
	if "--bar" in OS.get_cmdline_user_args():
		await _from_the_bar()
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--stall="):
			await _at_the_stall(argument.trim_prefix("--stall="))
			return
	await open(LOUNGE, BEFORE + ([&"ch1_handoff_done", &"ch1_met_ali", &"ch1_ali_reception_selected", &"ch1_ali_evening_talk_done"] as Array[StringName]))
	if "--log" in OS.get_cmdline_user_args():
		_log()
	player.global_position.x = 32.0 * 16.0
	player.arrive()
	snap_camera()
	await wait(1.0)
	GameState.set_flag(&"ch1_lounge_evening_done")
	await wait(0.8)
	await _go(41.0 * 16.0)
	await wait(1.6)
	await _go(36.0 * 16.0)
	await wait(1.6)
	_point(0.92)
	await _go(52.0 * 16.0)
	await _room(STALL)
	_aim_ahead()
	await wait(1.8)
	await _go(11.0 * 16.0)
	Input.action_press(&"move_right")
	await press(&"dash")
	Input.action_release(&"move_right")
	await _go(19.0 * 16.0)
	await wait(4.0)
	await finish()


func _from_the_bar() -> void:
	await open(LOUNGE, BEFORE + HANDED_IN)
	player.global_position.x = 28.5 * 16.0
	player.arrive()
	snap_camera()
	_aim_ahead()
	await _quiet()
	await press(&"interact")
	await _talk_through(["sit" if _sits() else "order", "evening"])
	print("OUT %.1f" % (Engine.get_process_frames() / 60.0))
	_point(0.97)  # 走到門口鏡頭就不動了，準心要一直在她前面
	await _go(52.0 * 16.0)
	await _room(STALL)
	_aim_ahead()
	await wait(0.6)
	await _go(19.0 * 16.0)
	await _quiet()
	await press(&"interact")
	await _talk_through([])
	await finish()


func _at_the_stall(wanted: String) -> void:
	await open(LOUNGE, BEFORE)
	FileAccess.open(_out().path_join("slot.json"), FileAccess.WRITE).store_buffer(FileAccess.get_file_as_bytes(EVENING % ("none" if _sits() else "ordered")))
	_main.call("_on_continue_requested")
	await wait(0.5)
	await _room("")
	await _unlocked()
	GameState.set_flag(&"ch1_ali_walked_out")
	_main.call("_on_area_requested", STALL)
	await _room(STALL)
	_aim_ahead()
	await wait(0.6)
	await _go(19.0 * 16.0)
	await _quiet()
	await press(&"interact")
	await _talk_through(["stay", "accept"] if wanted == "stay" else ["leave", "pay"])
	await _go(44.0 * 16.0)
	await wait(3.0)
	await finish()


func _sits() -> bool:
	return "--sit" in OS.get_cmdline_user_args()


## 等進門和路上的話講完：話還在講的時候按互動不會開始對話。
func _quiet() -> void:
	await wait(1.0)
	for i in 900:
		if not Story.bubbles_showing():
			break
		await get_tree().process_frame
	await wait(0.8)


## 一句一句看完；遇到選項照順序選，選完清單就停在選項上兩秒。
func _talk_through(picks: Array) -> void:
	var quick := "--quick" in OS.get_cmdline_user_args()
	var held := 0.0
	var idle := 0
	for i in 6000:
		await get_tree().process_frame
		idle = 0 if Story.is_cinematic_active() else idle + 1
		if idle > 40:
			return
		var scene: CutscenePlayer = Story._player if is_instance_valid(Story._player) else null
		if scene == null:
			continue
		if scene.choice_active():
			await wait(1.0 if not picks.is_empty() else 2.0)
			if picks.is_empty():
				return
			var pick: String = picks.pop_front()
			scene.choose(scene._choice_options.find_custom(func(option: Dictionary) -> bool: return option.get("id") == pick))
		elif scene._dialogue.visible and (quick or scene._dialogue.is_complete()):
			held += 1.0 / 60.0
			if held > (0.1 if quick else 0.45):
				scene._dialogue.complete()
				held = 0.0
				scene._advance_requested = true


func _point(across: float) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(get_window().size) * Vector2(across, 0.55)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	Input.warp_mouse(motion.position)  # 準心讀的是真正的滑鼠位置


func _log() -> void:
	while is_inside_tree():
		await wait(0.1)
		if is_instance_valid(level) and is_instance_valid(player):
			var companion := level.get_node_or_null(^"WalkCompanion") as WalkCompanion
			if companion != null:
				print("WALK %s max=%.0f t=%.1f rin=%.0f ali=%.0f walk=%s face=%d shown=%s" % [level.data.id, companion.npc.walk_speed(), Engine.get_process_frames() / 60.0, player.global_position.x,
						companion.npc.global_position.x, companion.npc.is_strolling(), companion.npc.looks(), companion.npc.is_present()])
