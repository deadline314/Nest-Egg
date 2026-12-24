class_name PuzzleRoomScenario
extends ScenarioBase
## 第一個謎題房（NE-473）：第一章倉庫深處東端的儲物間。連拍：進房（目標）→ 從地面跳不上平台 → 射斷吊鏈、貨箱落地 →
## 踩上貨箱跳上平台 → 拉下開關、閘門打開、拿到醫療針。移動、跳躍與拉開關都用真的按鍵輸入；印出每一段的量測。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=puzzle_room

const LEVEL := "res://data/levels/ch1_vault.tres"
const TILE := 16.0


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)  # 瞄準不跟著真的滑鼠游標跑（鏡頭會往瞄準方向偏）
	level._next_story_trigger = level._layout.story_triggers.size()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	var rooms := get_tree().get_nodes_in_group(PuzzleRoom.GROUP)
	var crate: SuspendedLoad
	for node in get_tree().get_nodes_in_group(SuspendedLoad.GROUP):
		if (node as SuspendedLoad).cell.x == 110:
			crate = node
	var lever: MechanismSwitch
	var gate: Gate
	for node in get_tree().get_nodes_in_group(WorldState.GROUP):
		if node is MechanismSwitch and (node as MechanismSwitch).data.channel == &"vault_cache_lever":
			lever = node
		elif node is Gate and (node as Gate).data.channel == &"vault_cache":
			gate = node
	if rooms.size() != 1 or crate == null or lever == null or gate == null:
		failures += 1
		push_error("[PuzzleRoomScenario] %s 缺少謎題房元件（房 %d、貨箱 %s、開關 %s、閘門 %s）" % [LEVEL, rooms.size(), crate, lever, gate])
		await finish()
		return
	var room := rooms[0] as PuzzleRoom
	var toasts: Array[String] = []
	EventBus.toast_requested.connect(func(text: String) -> void: toasts.append(text))
	var floor_y := 49.0 * TILE
	var ledge_y := 42.0 * TILE

	# 進房：走進範圍，跳出一句目標。
	player.global_position = Vector2(97.0 * TILE, floor_y)
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(TITLE_CARD_TIME)
	Input.action_press(&"move_right")
	await wait(0.6)
	Input.action_release(&"move_right")
	await wait(0.4)
	capture("NE-473-puzzle-0-enter")
	print("PUZZLE enter: toasts=%s" % [toasts])
	if not toasts.is_empty():
		failures += 1
		push_error("[PuzzleRoomScenario] 進房不該跳字：%s" % [toasts])

	# 卡住：先是吊箱晃一下、鏈條最弱那一環亮一下（不出字）。
	room.set(&"_stuck", room.data.hint_seconds - 0.05)
	await wait(0.5)
	capture("NE-473-puzzle-0b-cue")
	print("PUZZLE cue: cue_shown=%s hint_shown=%s toasts=%s" % [room.cue_shown(), room.hint_shown(), toasts])
	if not room.cue_shown() or room.hint_shown():
		failures += 1
		push_error("[PuzzleRoomScenario] 卡住時應該先有世界裡的提示、還沒有文字")

	# 從地面往平台跳：跳不上去（平台離地 7 格）。
	player.global_position = Vector2(111.5 * TILE, floor_y)
	player.velocity = Vector2.ZERO
	await wait(0.3)
	var ground_peak := await _jump_toward(1.0, 0.9)
	print("PUZZLE ground jump: peak=%.1f tiles above floor, ledge=%.1f, on_ledge=%s" % [(floor_y - ground_peak) / TILE, (floor_y - ledge_y) / TILE, _on_ledge(ledge_y)])
	capture("NE-473-puzzle-1-too-high")
	if _on_ledge(ledge_y):
		failures += 1
		push_error("[PuzzleRoomScenario] 不靠貨箱不應該跳得上平台")

	# 射斷吊鏈：貨箱落地。
	player.global_position = Vector2(106.0 * TILE, floor_y)
	player.velocity = Vector2.ZERO
	await wait(0.4)
	crate.hurtbox.receive(DamageInfo.create(1, Combat.Team.PLAYER, &"puzzle_room_scenario"))
	for i in 240:
		if crate.state == SuspendedLoad.State.LANDED:
			break
		await get_tree().physics_frame
	await wait(0.25)
	capture("NE-473-puzzle-2-crate-down")
	# 落地後再打它：打不壞、推不動。
	var landed_at := crate.global_position
	crate.hurtbox.receive(DamageInfo.create(5, Combat.Team.PLAYER, &"puzzle_room_scenario"))
	await wait(0.2)
	print("PUZZLE landed crate: state=%s hurtbox=%s moved=%s" % [crate.state, crate.hurtbox.enabled, crate.global_position - landed_at])
	if crate.state != SuspendedLoad.State.LANDED or crate.global_position != landed_at:
		failures += 1
		push_error("[PuzzleRoomScenario] 落地的貨箱不該被打壞或推走")

	# 踩上貨箱，再往右跳上平台。
	player.global_position = Vector2(110.0 * TILE, crate.global_position.y - crate.size_px.y - 1.0)
	player.velocity = Vector2.ZERO
	await wait(0.4)
	var on_crate := player.is_on_floor() and player.global_position.y < floor_y - TILE
	await _jump_toward(1.0, 0.75)
	Input.action_press(&"move_right")
	await wait(0.25)
	Input.action_release(&"move_right")
	await wait(0.3)
	print("PUZZLE crate jump: on_crate=%s on_ledge=%s y=%.1f" % [on_crate, _on_ledge(ledge_y), player.global_position.y])
	capture("NE-473-puzzle-3-on-ledge")
	if not _on_ledge(ledge_y):
		failures += 1
		push_error("[PuzzleRoomScenario] 踩著貨箱應該跳得上平台")

	# 走到開關前，按互動鍵拉下。
	player.global_position = Vector2(lever.global_position.x - 10.0, ledge_y)
	player.velocity = Vector2.ZERO
	await wait(0.4)
	Input.action_press(&"interact")
	await settle(2)
	Input.action_release(&"interact")
	await wait(1.0)
	capture("NE-473-puzzle-4-solved")
	print("PUZZLE lever: active=%s solved=%s gate_open=%s" % [lever.active, room.is_solved, gate.is_open])
	if not (lever.active and room.is_solved and gate.is_open):
		failures += 1
		push_error("[PuzzleRoomScenario] 拉下開關應該解開房間、打開閘門")

	# 下來走進儲物間拿醫療針。
	var cells_before := player.consumables.count(&"med_injector")
	player.global_position = Vector2(112.0 * TILE, floor_y)
	player.velocity = Vector2.ZERO
	await wait(0.3)
	capture("NE-613-hook")
	Input.action_press(&"move_right")
	await wait(1.2)
	Input.action_release(&"move_right")
	await wait(0.5)
	capture("NE-473-puzzle-5-cache")
	if not StoryItems.owns(&"ch1_dock_hook"):
		failures += 1
		push_error("[PuzzleRoomScenario] 儲物間裡應該拿得到被扣下來的手鉤")
	print("PUZZLE cache: med injectors %d -> %d" % [cells_before, player.consumables.count(&"med_injector")])
	if player.consumables.count(&"med_injector") <= cells_before:
		failures += 1
		push_error("[PuzzleRoomScenario] 儲物間裡應該拿得到醫療針")
	await finish()


## 按住方向跳一下（真的按鍵輸入），回傳這一跳的最高點 y。
func _jump_toward(direction: float, hold: float) -> float:
	var action := &"move_right" if direction > 0.0 else &"move_left"
	var peak := player.global_position.y
	Input.action_press(action)
	Input.action_press(&"jump")
	var elapsed := 0.0
	while elapsed < hold:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		peak = minf(peak, player.global_position.y)
	Input.action_release(&"jump")
	Input.action_release(action)
	await wait(0.5)
	return peak


func _on_ledge(ledge_y: float) -> bool:
	return player.is_on_floor() and absf(player.global_position.y - ledge_y) < 3.0 and player.global_position.x > 113.0 * TILE
