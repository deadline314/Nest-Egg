class_name MezzStoreroomScenario
extends ScenarioBase
## 第三章夾層的斷電停梯謎題房（NE-563）。連拍：進房 → 在地面射電箱（升降梯停在地面、門開了也上不去）→
## 搭升降梯、經過門口時射電箱（梯子停在門口）→ 走進備品室拉開櫃門 → 離開再回來，天花板上的備品室亮著。
## 移動與拉櫃門用真的按鍵輸入；射電箱直接打它的受擊框（和玩家子彈走同一條路）。印出每一段的量測。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=mezz_storeroom

const LEVEL := "res://data/levels/ch3_mezzanine.tres"
const TILE := 16.0
const STOREROOM_FLOOR_Y := 36.0 * TILE
const DOOR_Y := 22.0 * TILE
## 升降梯台面停在底端時和地板齊平，頂端和備品室地面齊平。
const LIFT_BOTTOM_Y := 36.0 * TILE


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	var level_data := load(LEVEL) as LevelData
	await _spawn(level_data)
	var parts := _parts()
	if parts.is_empty():
		await finish()
		return
	var room := parts["room"] as PuzzleRoom
	var lift := parts["lift"] as Lift
	var breaker := parts["breaker"] as MechanismSwitch
	var door := parts["door"] as Gate
	var toasts: Array[String] = []
	EventBus.toast_requested.connect(func(text: String) -> void: toasts.append(text))

	# 進房：從電話亭往東走進來，不跳字。
	player.global_position = Vector2(20.0 * TILE, STOREROOM_FLOOR_Y)
	player.velocity = Vector2.ZERO
	snap_camera()
	await wait(0.3)
	Input.action_press(&"move_right")
	await wait(0.5)
	Input.action_release(&"move_right")
	await _wait_lift_at(LIFT_BOTTOM_Y)
	await wait(0.3)
	capture("NE-563-0-enter")
	print("STOREROOM enter: toasts=%s door_open=%s lift_y=%.1f" % [toasts, door.is_open, lift.global_position.y / TILE])
	_expect(toasts.is_empty(), "進房不該跳字：%s" % [toasts])
	var floor_view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	print("STOREROOM floor view rows=%.1f..%.1f breaker_on_screen=%s" % [floor_view.position.y / TILE, floor_view.end.y / TILE, floor_view.has_point(breaker.global_position + Vector2(0, -14))])
	_expect(floor_view.has_point(breaker.global_position + Vector2(0, -14)), "站在夾層地面要看得到電箱")
	_expect(not door.is_open, "有電時備品室的門應該鎖著")

	# 卡住：電箱的燈先亮一下，不出字。
	room.set(&"_stuck", room.data.hint_seconds - 0.05)
	await wait(0.4)
	print("STOREROOM cue: cue=%s hint=%s" % [room.cue_shown(), room.hint_shown()])
	_expect(room.cue_shown() and not room.hint_shown(), "卡住時應該先有世界裡的提示、還沒有文字")
	room.set(&"_stuck", 0.0)

	# 有電時用第一次斷電的同一個框拍一張（並排比較）：暗的門板加門楣紅燈。
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var reveal := Rect2(Vector2(breaker.data.reveal_rect.position) * TILE, Vector2(breaker.data.reveal_rect.size) * TILE)
	var reveal_view := get_viewport().get_visible_rect().size / camera.tuning.zoom
	camera.acquire_presentation_focus(self, reveal.get_center(), minf(1.0, minf(reveal_view.x / reveal.size.x, reveal_view.y / reveal.size.y)))
	await wait(1.6)
	capture("NE-563-1a-powered-reveal")
	camera.release_presentation_focus(self)
	# 停錯高度：升降梯在地面時射電箱，梯子停在地面，門開了也上不去。
	await _wait_lift_at(LIFT_BOTTOM_Y)
	_shoot(breaker)
	await wait(1.6)
	var stopped_y := lift.global_position.y
	capture("NE-563-1-wrong-height")
	print("STOREROOM wrong height: power_cut=%s door_open=%s lift_y=%.1f->%.1f toasts=%s" % [breaker.active, door.is_open, stopped_y / TILE, lift.global_position.y / TILE, toasts])
	_expect(breaker.active and door.is_open and is_equal_approx(lift.global_position.y, LIFT_BOTTOM_Y), "在地面斷電：門開、升降梯停在地面")
	_expect(toasts.is_empty(), "射電箱不出字：%s" % [toasts])
	# 再射一次：電回來、門鎖上、升降梯照常跑。
	await wait(1.0)
	_shoot(breaker)
	await wait(0.6)
	_expect(not breaker.active and not door.is_open, "再射一次電箱：電回來、門重新鎖上")

	# 搭升降梯，經過門口時射電箱。
	await _wait_lift_at(LIFT_BOTTOM_Y)
	player.global_position = Vector2(lift.global_position.x, LIFT_BOTTOM_Y - 1.0)
	player.velocity = Vector2.ZERO
	for i in 900:
		await get_tree().physics_frame
		if lift.global_position.y <= DOOR_Y + 0.5:
			break
	# 停在門口往下瞄電箱：看得到、子彈打得到（槍口到箱子中間沒有牆）。
	var aim := (breaker.global_position + Vector2(0, -14) - player.muzzle_position()).normalized()
	AimInput.restore_direction(aim)
	await wait(0.6)
	var ray := PhysicsRayQueryParameters2D.create(player.muzzle_position(), breaker.global_position + Vector2(0, -14), Layers.WORLD)
	var blocked := get_viewport().world_2d.direct_space_state.intersect_ray(ray)
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	print("STOREROOM aim from door: muzzle=%s target=%s hit=%s on_screen=%s view_rows=%.1f..%.1f" % [player.muzzle_position() / TILE, (breaker.global_position + Vector2(0, -14)) / TILE, (blocked.get("position", Vector2.ZERO) as Vector2) / TILE, view.has_point(breaker.global_position + Vector2(0, -14)), view.position.y / TILE, view.end.y / TILE])
	_expect(blocked.is_empty() and view.has_point(breaker.global_position + Vector2(0, -14)), "停在門口往下瞄，電箱要在畫面裡、中間沒有牆")
	capture("NE-563-2a-aim-from-door")
	_shoot(breaker)
	await wait(0.8)
	AimInput.restore_direction(Vector2.RIGHT)
	var held_y := lift.global_position.y
	await wait(1.0)
	capture("NE-563-2-stopped-at-door")
	print("STOREROOM at door: lift_y=%.2f held=%s door_open=%s player_y=%.1f" % [lift.global_position.y / TILE, is_equal_approx(held_y, lift.global_position.y), door.is_open, player.global_position.y / TILE])
	_expect(door.is_open and absf(lift.global_position.y - DOOR_Y) < 2.0 and is_equal_approx(held_y, lift.global_position.y),
			"經過門口時斷電：梯子停在門口、門開了")

	# 走進備品室，拉開櫃門，拿醫療針。
	var cabinet := parts["cabinet"] as MechanismSwitch
	Input.action_press(&"move_right")
	for i in 120:
		await get_tree().physics_frame
		if player.global_position.x >= cabinet.global_position.x - 8.0:
			break
	Input.action_release(&"move_right")
	await wait(0.3)
	Input.action_press(&"interact")
	await settle(2)
	Input.action_release(&"interact")
	await wait(0.8)
	var injectors := player.consumables.count(&"med_injector")
	Input.action_press(&"move_right")
	await wait(0.7)
	Input.action_release(&"move_right")
	await wait(0.6)
	capture("NE-563-3-storeroom")
	print("STOREROOM solved=%s flag=%s injectors %d->%d player=(%.1f,%.1f)" % [room.is_solved, GameState.get_flag(&"ch3_mezz_storeroom_open"), injectors, player.consumables.count(&"med_injector"), player.global_position.x / TILE, player.global_position.y / TILE])
	_expect(room.is_solved and GameState.get_flag(&"ch3_mezz_storeroom_open") == true, "拉開櫃門才算解開，亮燈旗標成立")
	_expect(player.consumables.count(&"med_injector") > injectors, "櫃裡拿得到醫療針")

	# 回訪：恢復電力、離開再回來，從夾層地面看得到天花板上亮著的備品室。
	_shoot(breaker)
	await wait(0.4)
	level.call(&"_save_area_state", 0.0)
	level.queue_free()
	await settle(3)
	await _spawn(level_data)
	parts = _parts()
	if parts.is_empty():
		await finish()
		return
	room = parts["room"] as PuzzleRoom
	lift = parts["lift"] as Lift
	# 鏡頭只看得到頭上 8 格：從地面看不到天花板裡的備品室，回訪時搭升降梯上去，經過梯井口就看得到它亮著。
	await _wait_lift_at(LIFT_BOTTOM_Y)
	player.global_position = Vector2(lift.global_position.x, LIFT_BOTTOM_Y - 1.0)
	player.velocity = Vector2.ZERO
	snap_camera()
	for i in 900:
		await get_tree().physics_frame
		if lift.global_position.y <= DOOR_Y + 0.5:
			break
	await wait(0.4)
	capture("NE-563-4-revisit")
	print("STOREROOM revisit: solved=%s door_open=%s lamp_flag=%s lift_y=%.1f" % [room.is_solved, (parts["door"] as Gate).is_open, GameState.get_flag(&"ch3_mezz_storeroom_open"), lift.global_position.y / TILE])
	_expect(room.is_solved, "回訪時房間保持解開")
	await finish()


func _spawn(level_data: LevelData) -> void:
	level = Level.new()
	level.configure(level_data)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	AimInput.set_virtual_gamepad(player, true)
	level._next_story_trigger = level._layout.story_triggers.size()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	# 新開的一輪還在第一章的任務，HUD 的路線箭頭指向當鋪，和這個房間無關。
	if level.hud != null and level.hud.get(&"quest_guidance") != null:
		(level.hud.get(&"quest_guidance") as CanvasItem).hide()


func _parts() -> Dictionary:
	var parts := {}
	for node in get_tree().get_nodes_in_group(PuzzleRoom.GROUP):
		if (node as PuzzleRoom).data.id == &"ch3_mezz_storeroom":
			parts["room"] = node
	for node in get_tree().get_nodes_in_group(WorldState.GROUP) + get_tree().get_nodes_in_group(MechanismSwitch.GROUP):
		if node is Lift and (node as Lift).data.id == &"mezz_storeroom_lift":
			parts["lift"] = node
		elif node is MechanismSwitch and (node as MechanismSwitch).data.id == &"mezz_storeroom_breaker":
			parts["breaker"] = node
		elif node is MechanismSwitch and (node as MechanismSwitch).data.id == &"mezz_storeroom_cabinet":
			parts["cabinet"] = node
	for node in level.find_children("*", "Gate", true, false):
		if (node as Gate).data != null and (node as Gate).data.id == &"mezz_storeroom_door":
			parts["door"] = node
	if parts.size() != 5:
		failures += 1
		push_error("[MezzStoreroomScenario] %s 缺少謎題房元件：只找到 %s" % [LEVEL, parts.keys()])
		return {}
	return parts


func _shoot(target: MechanismSwitch) -> void:
	for child in target.get_children():
		if child is Hurtbox:
			(child as Hurtbox).receive(DamageInfo.create(1, Combat.Team.PLAYER, &"mezz_storeroom_scenario"))
			return
	failures += 1
	push_error("[MezzStoreroomScenario] 電箱沒有受擊框，射不到")


func _wait_lift_at(y: float) -> void:
	var lift := _parts().get("lift") as Lift
	for i in 900:
		if lift == null or absf(lift.global_position.y - y) < 0.5:
			return
		await get_tree().physics_frame


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("[MezzStoreroomScenario] " + message)
