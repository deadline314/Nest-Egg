extends ScenarioBase
## 遊戲中的手把按鍵提示（NE-229）：商店、和人說話、頭目戰裡「按住互動」的點。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=pad_prompts --gamepad


func run() -> void:
	await _open("res://data/levels/ch1_pawnshop.tres", [&"ch1_prologue_exit"])
	await _beside("ShopStation", "pad_shop")
	await _beside("NpcActor", "pad_talk")
	await _open("res://data/levels/ch1_warehouse.tres", [&"ch1_heard_brief"])
	await clear_enemies_but_boss()
	await _beside("BossHoldPoint", "pad_hold", func(point: Node) -> bool: return (point as BossHoldPoint).enabled)
	await finish()


func clear_enemies_but_boss() -> void:
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		if enemy is PatternBoss:
			enemy.process_mode = Node.PROCESS_MODE_DISABLED  # 讓牠睡著，不然一走近就開場
		else:
			enemy.queue_free()
	await settle(4)


func _open(path: String, flags: Array[StringName]) -> void:
	if level != null:
		level.queue_free()
		await settle(4)
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	for flag in flags:
		GameState.set_flag(flag, true, false)
	level = Level.new()
	level.configure(load(path) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	await wait(TITLE_CARD_TIME)


## 站到那一類東西旁邊拍一張；wanted 可以再挑。
func _beside(kind: String, title: String, wanted := Callable()) -> void:
	for node in level.find_children("*", kind, true, false):
		if wanted.is_valid() and not wanted.call(node):
			continue
		player.teleport_to((node as Node2D).global_position - Vector2(14.0, 0.0))
		player.velocity = Vector2.ZERO
		await wait(0.3)
		snap_camera()
		await wait(1.2)
		capture(title)
		return
	failures += 1
	push_error("[PadPrompts] %s 找不到 %s" % [level.data.id, kind])
