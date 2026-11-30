class_name WeaponGrantScenario
extends ScenarioBase
## 章節武器取得（NE-433）：架上的槍 → 按互動鍵拿起（凜看一眼並上膛、HUD 那一格亮起、旁邊換槍提示）→ 拿新槍對靶連射。
## 預設是第一章倉庫深處的步槍；weapon_grant_ch2／_ch3／_ch4 拍第二章的霰彈槍、第三章的雷射、第四章的磁軌槍。拿不到、沒切換或打不出去就記錯誤。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=weapon_grant[_ch2|_ch3|_ch4]

const CASES := {
	"ch1": {"level": "res://data/levels/ch1_vault.tres", "flag": &"watchdog_defeated", "weapon": &"rifle", "name": "NE-433-rifle"},
	"ch2": {"level": "res://data/levels/ch2_loading.tres", "flag": &"", "weapon": &"spread", "name": "NE-433-shotgun"},
	"ch3": {"level": "res://data/levels/ch3_pump.tres", "flag": &"", "weapon": &"laser", "name": "NE-433-laser"},
	"ch4": {"level": "res://data/levels/ch4_factory_approach.tres", "flag": &"", "weapon": &"railgun", "name": "NE-433-railgun"},
}

var variant := "ch1"


func run() -> void:
	var setup: Dictionary = CASES.get(variant, CASES["ch1"])
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	if setup["flag"] != &"":
		GameState.set_flag(setup["flag"])
	level = Level.new()
	level.configure(load(setup["level"]) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level._next_story_trigger = level._layout.story_triggers.size()
	var station: WeaponGrantStation
	for node in level._entities.get_children():
		if node is WeaponGrantStation:
			station = node
	if station == null:
		failures += 1
		push_error("[WeaponGrantScenario] %s 裡沒有章節武器取得" % setup["level"])
		await finish()
		return
	# 只拍取得與開火：先清掉區域裡的敵人，之後再放一個靶。
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	var floor_y := station.global_position.y
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var framed := camera != null and camera.acquire_presentation_focus(self, Vector2(station.global_position.x, floor_y - 40.0))
	await wait(TITLE_CARD_TIME + 0.3)
	player.global_position = Vector2(station.global_position.x - 40.0, floor_y)
	player.velocity = Vector2.ZERO
	await wait(1.2)
	var name: String = setup["name"]
	capture(name + "-0-rack")
	player.global_position = Vector2(station.global_position.x - 14.0, floor_y)
	await wait(0.4)
	Input.action_press(&"interact")
	await settle(2)
	Input.action_release(&"interact")
	await wait(0.2)
	var weapon_id: StringName = setup["weapon"]
	var slot := player.loadout.find_slot(weapon_id)
	var taken := slot > 0 and player.loadout.active_slot == slot and station.taken
	capture(name + "-1-taken")
	if framed:
		camera.release_presentation_focus(self)
	var target := level._create_enemy(load("res://data/enemies/collector_brute.tres") as EnemyData)
	target.position = player.position + Vector2(110.0, -4.0)
	level._entities.add_child(target)
	# 用手把右搖桿往右瞄（和槍械實測同一個做法），不受真實滑鼠位置影響。
	Input.action_press(&"aim_right", 1.0)
	await wait(0.5)
	var mag_before := player.loadout.mag_in(maxi(slot, 0))
	Input.action_press(&"shoot")
	await wait(0.3)
	capture(name + "-2-firing")
	await wait(0.3)
	Input.action_release(&"shoot")
	Input.action_release(&"aim_right")
	var fired := slot > 0 and player.loadout.mag_in(slot) < mag_before
	print("WEAPON_GRANT %s taken=%s fired=%s" % [variant, taken, fired])
	if not taken or not fired:
		failures += 1
		push_error("[WeaponGrantScenario] %s 應該在架上按互動鍵拿到、切換過去並且打得出去" % weapon_id)
	await finish()
