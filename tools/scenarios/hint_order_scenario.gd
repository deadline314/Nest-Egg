class_name HintOrderScenario
extends ScenarioBase
## 提示的先後（NE-591）：市場口有人講電話、頭目登場、阿勇的利息標記、第一章街道的公告、開完閘門走到抽水機、背包滿了踩到補給品。每一段拍下字最多的那幾格。
## 只拍其中一段：環境變數 HINT_ORDER_PART=office、market、street、pump、full_bag、loading（卸貨區兩句提示）、porch（亮窗前的提示）、stair（灰衣人）或 relay（限時挑戰）。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=hint_order --lang=zh


func run() -> void:
	# 操作說明卡只在新玩家身上出現；不動玩家的設定檔，只在這裡當作沒教過。
	HudRules.override({"densities": {"minimal": {"board_repeat": true}}, "_origin": "hint_order_scenario"})
	Story.auto_skip = false
	var parts: Dictionary[String, Callable] = {"office": _office, "market": _market, "street": _street, "pump": _pump, "full_bag": _full_bag,
		"loading": _loading, "porch": _porch, "stair": _stair, "relay": _relay}
	var only := OS.get_environment("HINT_ORDER_PART")
	for part in parts:
		if only.is_empty() or only == part:
			await parts[part].call()
	HudRules.override({})
	await finish()


func _open(id: String) -> void:
	if level != null:
		level.queue_free()
		await settle(3)
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % id) as LevelData)
	add_child(level)
	await settle(20)
	player = level.player
	level._next_story_trigger = level._layout.story_triggers.size()


func _enemies() -> Array[Node]:
	return get_tree().get_nodes_in_group(&"enemies")


## 用虛擬手把固定瞄準方向：背景桌面的游標位置每次不同，鏡頭會跟著偏。
func _aim_right() -> void:
	AimInput.set_virtual_gamepad(player, true)
	Input.action_press(&"aim_right", 1.0)
	await settle(6)
	snap_camera()


## 每 0.6 秒拍一格，並印出這一格畫面上要讀的字。
func _strip(name: String, count: int) -> void:
	for i in count:
		var texts := ScreenCensus.take(level).filter(func(entry: Dictionary) -> bool: return entry["kind"] == "text")
		print("HINT_ORDER %s_%02d %s radio=%s crosshair=%s" % [name, i, texts.map(func(entry: Dictionary) -> String: return "%s:%s" % [entry["id"], entry["label"]]), DialogueLayer.radio_visible(), level.hud.crosshair.visible])
		capture("%s_%02d" % [name, i])
		await wait(0.6)


func _market() -> void:
	await _open("ch2_market_gate")
	var callers := _enemies().filter(func(enemy: Node) -> bool: return enemy.has_signal(&"calling"))
	callers.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.global_position.x < b.global_position.x)
	var caller: Enemy = callers[0]
	for enemy: Node in _enemies():
		enemy.set_physics_process(false)
	player.teleport_to(caller.global_position + Vector2(-56.0, 0.0))
	await _aim_right()
	await wait(3.0)
	caller.emit_signal(&"calling")
	await wait(0.5)
	await _strip("market", 12)


func _office() -> void:
	await _open("ch2_ledger_office")
	var yong: PatternBoss
	for enemy: Node in _enemies():
		if enemy is PatternBoss:
			yong = enemy
		else:
			enemy.queue_free()
	yong.global_position.x = maxf(yong.global_position.x, 0.0)
	player.teleport_to(yong.global_position + Vector2(-150.0, 0.0))
	snap_camera()
	await wait(1.0)
	yong._meet()
	await wait(1.0)
	await _strip("entrance", 3)
	while yong.entrance != null and yong.entrance.playing:
		await settle(1)
	await wait(0.8)
	yong.set_physics_process(false)
	player.teleport_to(yong.global_position + Vector2(-70.0, 0.0))
	await _aim_right()
	player.hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, &"hint_order_scenario"))
	player.velocity.y = -330.0
	await wait(0.25)
	await _strip("yong", 5)


func _street() -> void:
	await _open("ch1_street")
	var zone: EncounterZone
	for node in level.find_children("*", "EncounterZone", true, false):
		if (node as EncounterZone).data.id == &"ch1_enc_street_blockade":
			zone = node
	if zone == null:
		failures += 1
		push_error("[HintOrderScenario] ch1_street 沒有 ch1_enc_street_blockade")
		return
	var area := zone._zone_world_rect()
	var column := int((area.position.x + 24.0) / level._layout.tile_size)
	player.teleport_to(Vector2(area.position.x + 24.0, level._layout.floor_below(column, 0) - 2.0))
	snap_camera()
	await _aim_right()
	# 擺位：把檢查員停在公告正下方的半空，頭剛好碰到公告平常的高度。
	for enemy: Enemy in _enemies():
		if enemy.data.id == &"ch1_inspector" and area.has_point(enemy.global_position - Vector2(0.0, 8.0)):
			enemy.set_physics_process(false)
			enemy.global_position = Vector2((get_viewport().get_canvas_transform().affine_inverse() * Vector2(320.0, 0.0)).x, enemy.global_position.y - 22.0)
	await wait(0.4)
	await _strip("street", 4)


## 開關回報狀態的公告還亮著時，旁邊抽水機的按鍵提示要看得到，兩則不重疊。
func _pump() -> void:
	await _open("ch1_warehouse")
	for enemy: Node in _enemies():
		enemy.queue_free()
	GameState.set_flag(&"watchdog_defeated")
	var gate_switch: ChannelSwitch
	var pump: NpcActor
	for node in level._entities.get_children():
		if node is ChannelSwitch and node.data.id == &"ch1_switch_a":
			gate_switch = node
		elif node is NpcActor and node.data.id == &"ch1_pump_service":
			pump = node
	if gate_switch == null or pump == null:
		failures += 1
		push_error("[HintOrderScenario] ch1_warehouse 沒有 ch1_switch_a 或 ch1_pump_service")
		return
	player.teleport_to(gate_switch.global_position + Vector2(1.0, 0.0))
	await _aim_right()
	await wait(1.0)
	# 地上的文件會先接走第一下，按到開關動了為止。
	for attempt in 5:
		if gate_switch.active:
			break
		Input.action_press(&"interact")
		await settle(3)
		Input.action_release(&"interact")
		await settle(6)
	player.teleport_to(pump.global_position)
	await _aim_right()
	# 閘門在畫面內時開關不報狀態；這裡要看的是兩則字的位置，直接報同一句。
	EventBus.toast_requested.emit("%s：啟動" % gate_switch.data.display_name_for(Story.language))
	if not gate_switch.active:
		failures += 1
		push_error("[HintOrderScenario] ch1_switch_a 沒有打開")
	await _strip("pump", 5)


## 背包滿了踩到補給品：原因寫在東西旁邊，畫面上方沒有另一句。
func _full_bag() -> void:
	await _open("ch1_warehouse")
	for enemy: Node in _enemies():
		enemy.queue_free()
	var item := ConsumableBag.find(&"med_injector")
	while player.consumables.add(item):
		pass
	await _aim_right()
	var supply := ConsumablePickup.new()
	supply.configure(item)
	supply.position = level._entities.to_local(player.global_position)
	level._entities.add_child(supply)
	await wait(0.5)
	await _strip("full_bag", 5)


## 卸貨區開頭：燈與門簾各有一句，只能輪流出現，而且不能跑到地面下。
func _loading() -> void:
	await _open("ch2_loading")
	for i in 12:
		await settle(2)
		_check_hints("loading")
	for column in [20, 23, 26]:
		_stand(column, 36)
		for i in 40:
			await settle(1)
			_check_hints("loading_%d" % column)
		capture("loading_%d" % column)


## 阿離家門口：提示後面是亮著的窗戶。
func _porch() -> void:
	await _open("ch6_ali_homefront")
	_stand(17, 20)
	await wait(1.0)
	capture("porch")


## 樓梯間的灰衣人：體力條與說明；抓住時的按鍵。
func _stair() -> void:
	await _open("ch5_basement_stair")
	var ambush := level.get_node("AvoidanceEncounter")
	_stand(18, 20)
	ambush.exerted = 1
	ambush.begin_tell()
	await wait(0.6)
	capture("stair_tell")
	ambush.begin_hold()
	await wait(0.5)
	capture("stair_held")


## 工廠中繼：限時挑戰的倒數。
func _relay() -> void:
	await _open("ch4_factory_relay")
	for column in [20, 54]:
		_stand(column, 20)
		await wait(5.0 if column == 20 else 1.0)
		capture("relay_%d" % column)


func _stand(column: int, row: int) -> void:
	player.health.setup(999, 0.0)
	for enemy: Node in _enemies():
		enemy.queue_free()
	player.global_position = Vector2(column * 16.0 + 8.0, row * 16.0 - 2.0)
	player.velocity = Vector2.ZERO
	snap_camera()


func _check_hints(where: String) -> void:
	var shown := PromptLayout.prompts().filter(func(prompt: WorldPrompt) -> bool: return prompt.display_alpha() > 0.0)
	if shown.size() > 1:
		failures += 1
		push_error("[HintOrderScenario] %s 同時有 %d 句：%s" % [where, shown.size(), shown.map(func(prompt: WorldPrompt) -> String: return prompt.shown_text())])
