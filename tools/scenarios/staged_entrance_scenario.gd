extends ScenarioBase
## 劇情旗標成立後才登場的敵人（NE-457）：第四章裝卸帶，清掃示範完成後主角走近上層貨門，擲彈兵從門裡走出來。
## 連拍：門打開、從門口走出來、門關上（BG-84 的門），之後站上砲位開砲。
## 用法（原生 Forward+）：godot --path . res://tools/screenshot.tscn -- --out=<絕對資料夾> --scenario=staged_entrance

const LOADING := "res://data/levels/ch4_factory_loading.tres"
const FLAG := &"ch4_demo_cover_cleared"


func run() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LOADING) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	player.health.grant_invulnerability(100000.0)
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	var tile := float(level._layout.tile_size)
	# 主角先站在試車台那一側，旗標成立；再走到左邊掩護箱旁（門的射程與視線內）。
	player.teleport_to(Vector2(71.5 * tile, player.global_position.y))
	await wait(TITLE_CARD_TIME)
	GameState.set_flag(FLAG, true)
	await settle(4)
	player.teleport_to(Vector2(33.5 * tile, player.global_position.y))
	var camera := level.camera
	camera.set_physics_process(false)
	camera.position_smoothing_enabled = false
	camera.offset = Vector2.ZERO
	camera.global_position = Vector2(41.0 * tile, 14.0 * tile)
	camera.reset_smoothing()
	for i in 14:   # 門打開、走出來、門關上（約兩秒）
		await wait(0.15)
		capture("staged_entrance_%02d" % i)
	for i in 6:
		await wait(0.5)
		capture("staged_entrance_post_%02d" % i)
	var grenadiers := 0
	var settled := false
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and (node as Enemy).data.id == &"mortar":
			grenadiers += 1
			settled = is_equal_approx((node as Node2D).modulate.a, 1.0)
			print("STAGED_ENTRANCE grenadier at %s alpha %.2f" % [(node as Enemy).position, (node as Node2D).modulate.a])
	var waiting := level.find_children("*", "StagedEntrance", true, false).size()
	if grenadiers != 1 or waiting != 0 or not settled:
		failures += 1
		push_error("[StagedEntranceScenario] 擲彈兵沒有從門口登場（擲彈兵 %d、還在等的登場 %d、主角 %s、旗標 %s）" % [grenadiers, waiting, player.global_position, GameState.has_flag(FLAG)])
	print("STAGED_ENTRANCE failures=%d" % failures)
	await finish()
