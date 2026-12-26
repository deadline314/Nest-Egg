class_name WatchdogBeatsScenario
extends ScenarioBase
## 看門狗換階段的兩小段（NE-650）：正式的倉庫，頸圈與底座用正式的程式扯掉，之後照演。給 --write-movie 錄短片，也可以加 --every=0.2 每隔幾秒存一張。
## --beat=1／2 只拍一段；--again 看第二次（短版）；--skip=秒數 演到一半按跳過。

const LEVEL := "res://data/levels/ch1_warehouse.tres"
const TAIL := 1.6

var _every := 0.0
var _only := 0
var _again := false
var _skip := 0.0


func _read_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--every="):
			_every = float(arg.trim_prefix("--every="))
		elif arg.begins_with("--beat="):
			_only = int(arg.trim_prefix("--beat="))
		elif arg == "--again":
			_again = true
		elif arg.begins_with("--skip="):
			_skip = float(arg.trim_prefix("--skip="))


func run() -> void:
	_read_args()
	seed(650)
	Enemy.activation_culling_enabled = false
	EnemyEntrance.enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(200, 0.6)
	level._next_story_trigger = level._layout.story_triggers.size()  # 進門的無線電不插進來
	var dog: Watchdog
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Watchdog:
			dog = node
		else:
			node.queue_free()
	if dog == null or dog.chain == null:
		push_error("[WatchdogBeats] 倉庫裡找不到看門狗，或牠旁邊沒有橫梁")
		failures += 1
		await finish()
		return
	EnemyEntrance.enabled = true
	AimInput.set_virtual_gamepad(player, true)
	Input.action_press(&"aim_right")
	if _again:
		for phase: int in [1, 2]:
			GameState.set_flag(StringName(BossBeat.SAW % ["watchdog", BossPattern.DEFAULT_SET, phase]))
	dog.call(&"_wake")
	if _only != 2:
		player.global_position = Vector2(dog.chain.beam_x() - 150.0, dog.anchor().y)
		snap_camera()
		dog.global_position.x = dog.chain.beam_x() - 60.0
		dog.chain.half_turns = WatchdogChain.CAUGHT
		dog.chain._turned = PI * WatchdogChain.CAUGHT
		dog.fsm.transition(&"caught")
		await _record("caught", dog, 0.6)
		Story.auto_skip = false  # 門外的人要講話（ST-98）
		dog.break_part(&"collar")
		await _record("blind", dog, 0.0)
	if _only != 1:
		if dog.phase == 0:
			dog.restore_state({})
			dog._still_sees = false
			dog._apply_phase(1, false)
		dog.dock.restore(1)
		dog.global_position.x = dog.dock.center().x - 70.0
		dog.facing = 1
		player.global_position = Vector2(dog.chain.beam_x() - 150.0, dog.anchor().y)
		snap_camera()
		dog.fsm.transition(&"idle")
		await _record("ram", dog, 0.5)
		Story.auto_skip = false
		dog.call(&"_ram_dock")
		await _record("loose", dog, 0.0)
	Input.action_release(&"aim_right")
	await finish()


## seconds 0＝錄到演完再多幾秒。
func _record(title: String, dog: PatternBoss, seconds: float) -> void:
	var time := 0.0
	var next := 0.0
	var after := 0.0
	while time < seconds if seconds > 0.0 else after < TAIL:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		time += delta
		if seconds <= 0.0 and dog.beat() == null:
			after += delta
			# 她開一槍：瞎了的牠聽得到。
			if title == "blind" and after > 0.4:
				Input.action_press(&"shoot")
				if after > 0.5:
					Input.action_release(&"shoot")
		if _skip > 0.0 and time >= _skip and dog.beat() != null:
			dog.beat()._finish()
		if _every > 0.0 and time >= next:
			next += _every
			await RenderingServer.frame_post_draw
			capture("%s-%04d" % [title, roundi(time * 100.0)])
	print("[beats] %s %.2fs phase=%d state=%s move=%s hurt=%d" % [title, time, dog.phase, dog.fsm.current, dog._move_id, 200 - player.health.current])
