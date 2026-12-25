extends ScenarioBase
## 一般敵人的登場（NE-660）：正式關卡裡，玩家用真的走路靠近第一次遇到的敵人，讓他自己演完、開打。
##   --level=ch2_market_gate --foe=ch2_escort　第幾個同種的用 --nth=0　--from=14 從幾格外走過去（負的從另一邊）
##   --clear 走過去的路上把擋在中間的敵人打倒
##   --alone 只留這一個敵人（看演出用；不加就是玩家真的會遇到的樣子）　--shoot=秒 演到這一秒開槍
##   --every=0.25 演的時候每隔幾秒存一張圖（0＝不存）　--after=2.5 演完再錄幾秒　--still 不走路，站著拍一張就結束
## 每 0.1 秒印一行 FOE_TRACE（秒、動作、敵人離開打位置多遠、玩家離他多遠）；最後 FOE_RESULT 說演了幾秒、有沒有受傷、站回哪裡。
## 用法：godot res://tools/screenshot.tscn -- --out=<資料夾> --scenario=foe_entrance --level=ch2_market_gate --foe=ch2_escort

const TILE := 16.0
const WALK_LIMIT := 14.0
const CLEAR_REACH := 150.0

var _foe: Enemy


func run() -> void:
	var id := _option("--foe=", "ch2_escort")
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load("res://data/levels/%s.tres" % _option("--level=", "ch2_market_gate")) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	var same: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and String((node as Enemy).data.id) == id:
			same.append(node)
	same.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.global_position.x < b.global_position.x)
	var nth := int(_option("--nth=", "0"))
	if nth >= same.size():
		_fail("這一張沒有第 %d 個 %s" % [nth, id])
		await finish()
		return
	_foe = same[nth]
	if OS.get_cmdline_user_args().has("--alone"):
		for node in get_tree().get_nodes_in_group(&"enemies"):
			if node != _foe:
				node.queue_free()
	var from := float(_option("--from=", "14"))
	await wait(TITLE_CARD_TIME)  # 在入口等標題收掉；先站過去的話，他在開始記錄之前就演完了
	player.teleport_to(_foe.global_position - Vector2(from * TILE, 0.0))
	snap_camera()
	await settle(6)  # 畫面外的人是睡著的，等鏡頭照到、醒來
	Story.auto_skip = false  # 進場的劇情略過，他登場時說的話要看得到
	if OS.get_cmdline_user_args().has("--still"):
		await RenderingServer.frame_post_draw
		capture("%s_still" % id)
		await finish()
		return
	await _watch(id, signf(from))
	await finish()


func _watch(id: String, way: float) -> void:
	var walk := &"move_right" if way > 0.0 else &"move_left"
	var post := _foe.global_position.x
	var clock := 0.0
	Input.action_press(walk)
	var clears := OS.get_cmdline_user_args().has("--clear")
	while clock < WALK_LIMIT and not _playing():
		if clears:
			_clear_the_way(way)
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
	Input.action_release(walk)
	if not _playing():
		_fail("%s 沒有登場" % id)
		return
	print("FOE_START %s frame=%d gap=%.0f" % [id, Engine.get_process_frames(), absf(player.global_position.x - post)])
	var every := float(_option("--every=", "0"))
	var shoot := float(_option("--shoot=", "-1"))
	var next_shot := 0.0
	var next_line := 0.0
	var played := 0.0
	while _playing():
		played = _foe.entrance.time
		if played >= next_line:
			next_line += 0.1
			print("FOE_TRACE %.2f %s %.1f %.1f" % [played, _foe.entrance.pose(), _foe.global_position.x - post, player.global_position.x - post])
		if every > 0.0 and played >= next_shot:
			next_shot += every
			await RenderingServer.frame_post_draw
			capture("%s_%05.2f" % [id, played])
		if shoot >= 0.0 and played >= shoot:
			var info := DamageInfo.create(1, Combat.Team.PLAYER, &"test")
			info.origin = player.global_position
			_foe.hurtbox.receive(info)
			break
		await get_tree().physics_frame
	print("FOE_RESULT %s seconds=%.2f ended_at=%.1f seen=%s hurt=%d frame=%d" % [id, played, _foe.global_position.x - post,
			EnemyEntrance.seen(StringName(id)), 999 - player.health.current, Engine.get_process_frames()])
	await wait(float(_option("--after=", "2.5")))


## 路上（她和他之間）走到 CLEAR_REACH 以內的敵人一槍打倒，和玩家一路打過來一樣。
func _clear_the_way(way: float) -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _foe or other.is_dying():
			continue
		var ahead := (other.global_position.x - player.global_position.x) * way
		if ahead > 0.0 and ahead < CLEAR_REACH and (_foe.global_position.x - other.global_position.x) * way > 0.0:
			var info := DamageInfo.create(99, Combat.Team.PLAYER, &"test")
			info.origin = player.global_position
			other.hurtbox.receive(info)


func _playing() -> bool:
	return is_instance_valid(_foe) and _foe.entrance != null and _foe.entrance.playing


func _option(flag: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(flag):
			return argument.trim_prefix(flag)
	return fallback


func _fail(text: String) -> void:
	failures += 1
	push_error("[FoeEntrance] " + text)
