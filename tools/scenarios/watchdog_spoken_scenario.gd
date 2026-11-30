class_name WatchdogSpokenScenario
extends ScenarioBase
## 頭目提示由角色開口（NE-485）：正式第一章倉庫，鍊斷的提示指向一段燈在耳機裡說話的場景（燈不在地圖上，走通訊框），
## 撞暈的提示指向凜自己說的氣泡。場景是這個情境臨時放進去的示範（正式的句子與場景由故事線寫），播的路徑是正式的。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=/絕對路徑 --scenario=watchdog_spoken

const LEVEL := "res://data/levels/ch1_warehouse.tres"
const LAMP_SCENE := "ne485_demo_lamp_chain"
const RIN_SCENE := "ne485_demo_rin_crash"

var _dog: PatternBoss


func run() -> void:
	seed(485)
	Enemy.activation_culling_enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(9999, 0.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is PatternBoss:
			_dog = node
		else:
			node.queue_free()
	if _dog == null:
		failures += 1
		await finish()
		return
	var auto_skip := Story.auto_skip
	Story._scenes[LAMP_SCENE] = {"mode": "bubbles", "bark": true, "lines": [{"speaker": "lamp", "text": "鍊子斷了，牠要衝過來了！"}]}
	Story._scenes[RIN_SCENE] = {"mode": "bubbles", "bark": true, "lines": [{"speaker": "rin", "text": "撞到了，就是現在。"}]}
	_dog.pattern.phases[2]["enter_scene"] = StringName(LAMP_SCENE)
	var crash_scene := _dog.pattern.crash_scene
	_dog.pattern.crash_scene = StringName(RIN_SCENE)
	player.global_position.x = _dog.anchor().x - 160.0
	snap_camera()
	await wait(TITLE_CARD_TIME)
	_dog.call(&"_wake")
	await wait(1.5)
	_dog.call(&"_apply_phase", 1, false)
	_dog.health.current = int(_dog.health.max_health * 0.35)
	var info := DamageInfo.create(4, Combat.Team.PLAYER, &"scenario")
	info.bypass_guard = true
	Story.auto_skip = false  # 截圖工具預設略過劇情（關卡進場的通訊已經略過）；從這裡起要看到氣泡與通訊框真的出現
	_dog.hurtbox.receive(info)
	await wait(0.8)
	capture("NE-485-lamp-radio")
	await wait(2.5)
	# 衝撞撞牆：凜自己開口的氣泡。
	player.global_position.x = _dog.global_position.x - 120.0
	_dog.set("_move_id", &"rampage")
	_dog.fsm.transition(&"windup")
	for i in 240:
		await get_tree().physics_frame
		if _dog.fsm.is_in(&"yanked"):
			break
	await wait(0.5)
	capture("NE-485-rin-bubble")
	_dog.pattern.phases[2]["enter_scene"] = &""
	_dog.pattern.crash_scene = crash_scene
	Story._scenes.erase(LAMP_SCENE)
	Story._scenes.erase(RIN_SCENE)
	Story.auto_skip = auto_skip
	await finish()
