class_name ThornBeatsScenario
extends WatchdogBeatsScenario
## 棘換階段的兩小段（NE-650）：正式的第六章屋頂，桿子與變壓箱用正式的程式弄壞，之後照演。參數和看門狗那支一樣（--beat、--again、--skip、--every）。
## --forgot 他母親已經被讀過一次，認不得他。
## --x=欄 是她站的地方、--his=欄 是他站的地方，看不同距離演起來怎麼樣。--fall 只拍他倒下、椅子上熄掉一盞燈（NE-672）。
## --refuse 拍最後一次倒下：他按掉復原，動畫開始、略過、回到屋頂的那幾格（ST-99）。

const TILE := 16.0

var _her := 27.0
var _his := 32.0


func run() -> void:
	_read_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--x="):
			_her = float(arg.trim_prefix("--x="))
		elif arg.begins_with("--his="):
			_his = float(arg.trim_prefix("--his="))
	seed(650)
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false
	EnemyEntrance.enabled = false
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/ch6_broadcast_roof.tres") as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	player.health.setup(200, 0.6)
	var boss: ThornBoss
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is ThornBoss:
			boss = node
		else:
			node.queue_free()
	if boss == null:
		push_error("[ThornBeats] 屋頂上找不到棘")
		failures += 1
		await finish()
		return
	if _again:
		for phase: int in [1, 2]:
			GameState.set_flag(StringName(BossBeat.SAW % ["thorn", BossPattern.DEFAULT_SET, phase]))
	player.global_position = Vector2(_her * TILE, boss.spawn_floor())
	boss.call(&"_wake")
	await _record("idle", boss, 2.6)
	if "--fall" in OS.get_cmdline_user_args():
		_put(boss)
		await _record("tired", boss, 0.3)
		boss.hurtbox.receive(DamageInfo.create(boss.health.max_health, Combat.Team.PLAYER, &"test_shot"))
		await _record("fall", boss, 4.5)
		Story.auto_skip = false
		await finish()
		return
	if "--refuse" in OS.get_cmdline_user_args():
		_put(boss)
		Story.auto_skip = false
		boss.reads = ThornChair.LAMPS - 1
		boss.chair.lit = 1
		boss.hurtbox.receive(DamageInfo.create(boss.health.max_health, Combat.Team.PLAYER, &"test_shot"))
		await _record("press", boss, 5.0)
		Story.skip_cinematic()
		await _record("after", boss, 3.0)
		await finish()
		return
	EnemyEntrance.enabled = true
	Story.auto_skip = false  # 兩段都要講話（ST-98）
	AimInput.set_virtual_gamepad(player, true)
	Input.action_press(&"aim_right" if _his > _her else &"aim_left")
	if "--forgot" in OS.get_cmdline_user_args():
		boss.reads = 1
		boss.chair.lit = ThornChair.LAMPS - 1
		boss.chair.care.forget()
	if _only != 2:
		_put(boss)
		await _record("mast", boss, 0.3)
		boss.wear_part(&"mast", 80, &"test_bolt")
		await _record("broken", boss, 0.0)
	if _only != 1:
		if boss.phase == 0:
			EnemyEntrance.enabled = false
			boss.wear_part(&"mast", 80, &"test_bolt")
			await _record("skip", boss, 3.0)
			EnemyEntrance.enabled = true
		_put(boss)
		boss._shocks = 2
		await _record("box", boss, 0.3)
		boss.call(&"_electrocuted")
		await _record("dark", boss, 0.0)
	Input.action_release(&"aim_right")
	Input.action_release(&"aim_left")
	await finish()


func _put(boss: ThornBoss) -> void:
	boss.global_position = Vector2(_his * TILE, boss.spawn_floor())
	player.global_position = Vector2(_her * TILE, boss.spawn_floor())
	boss.fsm.transition(&"idle")
	snap_camera()
