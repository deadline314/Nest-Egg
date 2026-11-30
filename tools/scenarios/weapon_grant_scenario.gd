class_name WeaponGrantScenario
extends ScenarioBase
## 章節武器取得（NE-433）：第一章倉庫深處的入口，看門狗倒下之後。連拍：入口的步槍 → 撿起後的武器格與引導 →
## 拿步槍對清掃兵連射。步槍沒撿到、沒切換或打不出去就記錯誤。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=weapon_grant

const LEVEL := "res://data/levels/ch1_vault.tres"


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	GameState.set_flag(&"watchdog_defeated")
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var pickup: WeaponPickup
	for node in level._entities.get_children():
		if node is WeaponPickup and (node as WeaponPickup).grant != null:
			pickup = node
	if pickup == null:
		failures += 1
		push_error("[WeaponGrantScenario] %s 裡沒有章節武器取得" % LEVEL)
		await finish()
		return
	# 只拍取得與開火，先清掉區域裡的敵人，再放一個靶。
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	var floor_y := pickup.global_position.y
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var framed := camera != null and camera.acquire_presentation_focus(self, Vector2(pickup.global_position.x, floor_y - 50.0))
	await wait(TITLE_CARD_TIME + 0.3)
	player.global_position = Vector2(pickup.global_position.x - 70.0, floor_y)
	player.velocity = Vector2.ZERO
	await wait(1.2)
	capture("NE-433-rifle-0-entrance")
	Input.action_press(&"move_right")
	await wait(0.5)
	Input.action_release(&"move_right")
	await wait(0.5)
	var picked := player.loadout.find_slot(&"rifle") == 1 and player.loadout.active_slot == 1
	capture("NE-433-rifle-1-picked")
	if framed:
		camera.release_presentation_focus(self)
	var target := level._create_enemy(load("res://data/enemies/collector_brute.tres") as EnemyData)
	target.position = player.position + Vector2(150.0, -4.0)
	level._entities.add_child(target)
	# 用手把右搖桿往右瞄（和槍械實測同一個做法），不受真實滑鼠位置影響。
	Input.action_press(&"aim_right", 1.0)
	await wait(0.4)
	var mag_before := player.loadout.mag_in(1)
	Input.action_press(&"shoot")
	await wait(0.35)
	capture("NE-433-rifle-2-firing")
	await wait(0.4)
	Input.action_release(&"shoot")
	Input.action_release(&"aim_right")
	var fired := player.loadout.mag_in(1) < mag_before
	print("WEAPON_GRANT picked=%s fired=%s" % [picked, fired])
	if not picked or not fired:
		failures += 1
		push_error("[WeaponGrantScenario] 步槍應該被撿起、切換過去並且打得出去")
	await finish()
