class_name AtroposBeatsScenario
extends WatchdogBeatsScenario
## 裁停電的那一段（NE-650）：正式的廠房，停手與鷺離開直接用旗標，之後照演。參數和看門狗那支一樣（--again、--skip、--every）。


func run() -> void:
	_read_args()
	seed(650)
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false
	EnemyEntrance.enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/ch4_factory_cleaning.tres") as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	player.health.setup(200, 0.6)
	var boss: AtroposBoss
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is AtroposBoss:
			boss = node
		else:
			node.queue_free()
	if boss == null:
		push_error("[AtroposBeats] 廠房裡找不到裁")
		failures += 1
		await finish()
		return
	if _again:
		GameState.set_flag(StringName(BossBeat.SAW % ["atropos", BossPattern.DEFAULT_SET, 1]))
	boss.global_position.x = 1130.0
	player.teleport_to(Vector2(960.0, 320.0))
	AimInput.set_virtual_gamepad(player, true)
	Input.action_press(&"aim_right")   # 她面對頭目，不然會照著滑鼠停的地方背對過去
	boss.call(&"_wake")
	await _record("idle", boss, 2.4)
	EnemyEntrance.enabled = true
	boss.fsm.transition(&"work_hold")
	await _record("hold", boss, 0.5)
	GameState.set_flag(AtroposBoss.MIDPOINT, true)
	GameState.set_flag(AtroposBoss.DEPARTED, true)
	Story.auto_skip = false  # 停電前後要說話（ST-98）
	await _record("dark", boss, 0.0)
	Input.action_release(&"aim_right")
	Story.auto_skip = false
	await finish()
