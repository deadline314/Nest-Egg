class_name PlazaQueueScenario
extends ScenarioBase
## 港區廣場的復原隊伍（NE-568）：從喇叭開始 CH6-1，拍過場的隊伍、選項那一格、回到關卡的第一格，再拍走近的反應與聽到槍聲的反應。
## 人換了、位置跳了、手上的東西不見就記錯誤。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=plaza_queue

const LEVEL := "res://data/levels/ch6_harbor_plaza.tres"
const SPEAKER := &"ch6_plaza_intercom"
const QUEUE_PREFIX := "ch6_queue_"
## 過場裡凜站在喇叭桿左邊這麼遠（關卡像素）。
const RIN_FROM_POLE := 25.0
const STEP := 0.25
const MAX_STEPS := 240

var _people: Array[NpcActor] = []


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = false
	GameState.set_flag(&"ch5_ledger_broadcast_requested", true, false)
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	AimInput.set_virtual_gamepad(player, true)  # 沒有推瞄準桿：鏡頭不被滑鼠位置帶走
	var speaker: NpcActor
	for npc in level.npc_sources:
		if npc.data.id == SPEAKER:
			speaker = npc
		elif String(npc.data.id).begins_with(QUEUE_PREFIX):
			_people.append(npc)
	_people.sort_custom(func(a: NpcActor, b: NpcActor) -> bool: return a.global_position.x < b.global_position.x)
	_expect(_people.size() == 5 and speaker != null, "廣場上要有五個人和喇叭，現在有 %d 人" % _people.size())
	await wait(TITLE_CARD_TIME)
	player.global_position.x = speaker.global_position.x - RIN_FROM_POLE
	snap_camera()
	await wait(1.0)
	capture("queue-0-before")
	var stood := _positions()
	_press(&"interact")
	await wait(2.6)
	capture("queue-1-cutscene-wide")
	var steps := 0
	while _choice() == null and steps < MAX_STEPS:
		_press(&"ui_accept")
		await wait(STEP)
		steps += 1
	await wait(0.6)
	capture("queue-2-cutscene-last")
	_press(&"ui_down")
	await wait(0.2)
	_press(&"ui_accept")
	steps = 0
	while Story.is_cinematic_active() and steps < MAX_STEPS:
		await wait(0.02)
		steps += 1
	_expect(not Story.is_cinematic_active(), "選了留在廣場，過場沒有結束")
	await settle(1)
	capture("queue-3-level-first")
	_expect(_positions() == stood, "過場前後隊伍的位置不同：%s → %s" % [stood, _positions()])
	await wait(1.5)
	capture("queue-4-level-settled")
	Input.action_press(&"aim_left")
	await wait(1.2)
	capture("queue-5-turned-around")
	player.global_position.x = speaker.global_position.x + 200.0
	await wait(NpcAwareness.REACTION_COOLDOWN + 0.5)
	player.global_position.x = _people[-2].global_position.x  # 站在隊伍後段，排在最前面的人也看得到她
	snap_camera()
	await wait(0.4)
	capture("queue-6-notice")
	for npc in _people:
		_expect(npc.awareness.reactions_done > 0, "%s 沒有注意到走近的人" % npc.data.id)
		_expect(not npc._prompt.is_showing(), "%s 不該有對話提示" % npc.data.id)
	await wait(2.0)
	for shot in 4:
		EventBus.world_noise.emit(player.global_position, 1.0)
		await wait(0.4)
	capture("queue-7-noise")
	await wait(5.0)
	capture("queue-8-calm-again")
	_expect(_positions() == stood, "聽到槍聲之後有人離開位置")
	Input.action_release(&"aim_left")
	AimInput.set_virtual_gamepad(player, false)
	print("PLAZA_QUEUE failures=%d" % failures)
	await finish()


func _positions() -> PackedVector2Array:
	var result := PackedVector2Array()
	for npc in _people:
		result.append(npc.global_position)
	return result


func _choice() -> CutsceneChoicePanel:
	for node in get_tree().root.find_children("*", "CutsceneChoicePanel", true, false):
		if (node as CanvasItem).is_visible_in_tree():
			return node as CutsceneChoicePanel
	return null


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		if pressed:
			await settle(2)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("[PlazaQueueScenario] %s" % message)
