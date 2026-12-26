class_name YongBeatsScenario
extends WatchdogBeatsScenario
## 阿勇換階段的兩小段（NE-650）：正式的帳房，帳本與家具用正式的程式弄壞，之後照演。參數和看門狗那支一樣（--beat、--again、--skip、--every）。
## --x=欄 是她站的地方、--his=欄 是他站的地方，看不同距離演起來怎麼樣。--throw 第一段演完繼續錄到他把家具丟出來。
## --cut 直接從選了斷開以後開始：她拔掉線、他去擦螢幕、她拔掉電池（NE-651）。

const TILE := 16.0

var _her := 20.0
var _his := 26.0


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
	var cut := "--cut" in OS.get_cmdline_user_args()
	if cut:
		GameState.set_flag(&"yong_link_choice", YongBoss.CUT)
	level = Level.new()
	level.configure(load("res://data/levels/ch2_ledger_office.tres") as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	player.health.setup(200, 0.6)
	var yong: YongBoss
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is YongBoss:
			yong = node
		else:
			node.queue_free()
	if yong == null:
		push_error("[YongBeats] 帳房裡找不到阿勇")
		failures += 1
		await finish()
		return
	if _again:
		for phase: int in [1, 2]:
			GameState.set_flag(StringName(BossBeat.SAW % ["yong", BossPattern.DEFAULT_SET, phase]))
	_put(yong)
	yong.call(&"_wake")
	if cut:
		Story.auto_skip = false
		EnemyEntrance.enabled = true
		player.facing = 1
		await _record("before", yong, 0.4)
		yong.isolation_box().completed.emit()
		await _record("unplugged", yong, 0.0)
		await _record("after", yong, 0.6)
		yong.power_cell().completed.emit()
		await _record("stops", yong, 3.4)
		await finish()
		return
	await _record("idle", yong, 2.6)
	EnemyEntrance.enabled = true
	if _only != 2:
		_put(yong)
		yong.plates.stop()
		yong.facing = 1  # 帳本是從背後打爛的
		yong.break_part(&"ledger")
		Story.auto_skip = false  # 換階段要說話（ST-98）
		await _record("smash", yong, 1.0)
		await _record("page", yong, 0.0)
		if "--throw" in OS.get_cmdline_user_args():
			await _record("throw", yong, 7.0)
	if _only != 1:
		Story.auto_skip = true
		if yong.phase == 0:
			EnemyEntrance.enabled = false
			yong.break_part(&"ledger")
			await _record("skip", yong, 3.0)
			EnemyEntrance.enabled = true
		yong.fsm.transition(&"idle")
		yong._lose_baton()
		_put(yong)
		var last := yong.furniture[0]
		last.drop(yong.global_position.x)
		yong.furniture[1].wreck(yong.furniture[1].foot.x)
		yong._opening = &""
		yong._move_id = &"heave"
		yong.fsm.transition(&"windup")
		await _record("lift", yong, 1.2)
		Story.auto_skip = false
		yong.fsm.transition(&"pinned")
		await _record("pinned", yong, float(yong._hook("pinned_time")) - 0.05)
		await _record("terminal", yong, 0.0)
	Story.auto_skip = false
	await finish()


func _put(yong: YongBoss) -> void:
	yong.global_position.x = _his * TILE
	yong.velocity = Vector2.ZERO
	player.global_position = Vector2(_her * TILE, yong.global_position.y)
	yong.fsm.transition(&"idle")
	snap_camera()
