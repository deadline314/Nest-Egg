class_name EnemyEntranceSuite
extends EnemySuiteBase
## 登場演出（NE-577）：第一次遇到才播、玩家先開槍就立刻開打、同時來的一種接一種、頭目可以跳過、演完站在開打的位置。

const SWEEPER := "res://data/enemies/sweeper.tres"
const DRONE := "res://data/enemies/drone.tres"
const ESCORT := "res://data/enemies/ch2_escort.tres"
const WATCHDOG := "res://data/enemies/watchdog.tres"


func run() -> void:
	EnemyEntrance.enabled = true
	_test_data()
	await _test_foe()
	await _test_interrupted()
	await _test_joins_a_fight()
	await _test_one_after_another()
	await _test_staged()
	await _test_staged_cut_short()
	await _test_staged_without_room()
	await _test_boss()
	await _test_boss_poses()
	await _test_shake_setting()
	await _test_from_behind()
	await _test_gives_way()
	await _test_minions_step_aside()
	await _test_not_on_the_edge()
	await _test_reload_goes_on()
	await BossBeatChecks.run(self)
	EnemyEntrance.enabled = false


func _test_data() -> void:
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio/sound_bank.json"))["sounds"]
	for file in DirAccess.get_files_at("res://data/entrances"):
		var id := file.get_basename()
		var spec := EnemyEntrance.read("res://data/entrances/" + file)
		check(not spec.is_empty(), "%s entrance loads" % id)
		check(GameState.flag_defaults.get(EnemyEntrance.SEEN % id) is bool, "%s: having met it is a declared flag, or story results refuse to save" % id)
		check(ResourceLoader.exists("res://data/enemies/%s.tres" % id), "%s is a real enemy" % id)
		for row: Array in spec.get("sounds", []):
			check(bank.has(row[1]), "%s uses a sound that exists: %s" % [id, row[1]])
	check(EnemyEntrance.problem_in([]) != "", "a list is not an entrance")
	check(EnemyEntrance.problem_in({"kind": "foe", "length": 9.0}) != "", "an ordinary enemy cannot hold the stage for nine seconds")
	check(EnemyEntrance.problem_in({"kind": "foe", "length": 2.0, "path": [[0.0, 5.0, 0.0]]}).contains("path"), "a path has to end where the fight starts")
	check(EnemyEntrance.problem_in({"kind": "foe", "length": 2.0, "sounds": [[0.5, "beep", 0.0], [0.2, "beep", 0.0]]}).contains("sounds"), "a wrong row is named")
	check(EnemyEntrance.problem_in({"kind": "foe", "length": 8.0, "short": 6.0, "stage": {"people": [{"rig": "nobody"}]}}).contains("rig"), "someone who does not exist cannot walk on")
	check(EnemyEntrance.problem_in({"kind": "foe", "length": 8.0, "stage": {}}).contains("short"), "a staged entrance needs a short version for places without room")
	for file in DirAccess.get_files_at("res://data/entrances"):
		for row: Array in (EnemyEntrance.read("res://data/entrances/" + file).get("stage", {}) as Dictionary).get("lines", []):
			check(Story.has_scene(StringName(str(row[1]))), "%s says a line that exists: %s" % [file, row[1]])
	check(EnemyEntrance.offset_at([[0.0, 10.0, -4.0], [1.0, 0.0, 0.0]], 0.0) == Vector2(10, -4) and EnemyEntrance.offset_at([[0.0, 10.0, -4.0], [1.0, 0.0, 0.0]], 2.0) == Vector2.ZERO, "a path starts at its first row and rests on its last")


func _meet(path: String, tile: float) -> Enemy:
	EnemyEntrance._fight_until = 0  # 上一段測試打過的那一下不算
	EnemyEntrance._quiet_until = 0  # 上一段測試留下的間隔也不算：它照真實時間到期，兩隻可能剛好顛倒登場
	var enemy := spawn(path, tile)
	EnemyEntrance.attach(enemy)
	return enemy


func _wait_playing(enemy: Enemy, on: bool, frames: int) -> bool:
	for i in frames:
		if (enemy.entrance != null and enemy.entrance.playing) == on:
			return true
		await physics_frames(1)
	return false


func _test_foe() -> void:
	await open_level(10.0)
	level.camera.snap_to_target()
	var foe := _meet(SWEEPER, 14.5)
	foe.entrance.arriving = true
	check(not await _wait_playing(foe, true, 30), "an enemy still walking out of a door waits with it")
	foe.position.x += 24.0
	foe.entrance.arriving = false
	var post := foe.global_position.x
	check(await _wait_playing(foe, true, 60), "a sweeper seen for the first time makes an entrance")
	PadInput.press(&"move_left")
	var start := level.player.global_position.x
	await physics_frames(20)
	PadInput.release(&"move_left")
	check(level.player.global_position.x < start - 10.0, "the player keeps moving meanwhile")
	check(await _wait_playing(foe, false, 180), "it ends by itself")
	check(absf(foe.global_position.x - post) < 1.0, "it ends where the fight starts")
	check(not foe.fsm.is_in(&"shoot"), "it does not shoot at once")
	check(EnemyEntrance.seen(&"sweeper"), "the save remembers it")
	check(level.player.health.current == 999, "nobody is hurt")
	await physics_frames(40)
	check(foe.entrance == null, "then it fights on its own")
	check(EnemyEntrance.attach(spawn(SWEEPER, 20.0)) == null, "the next sweeper just fights")
	await end_level(level)


func _test_interrupted() -> void:
	await open_level(10.0)
	level.camera.snap_to_target()
	var foe := _meet(SWEEPER, 16.0)
	await _wait_playing(foe, true, 60)
	var before := foe.health.current
	foe.hurtbox.receive(hit(1, true, level.player.global_position))
	check(foe.health.current < before, "the first shot counts")
	check(foe.entrance == null and EnemyEntrance.seen(&"sweeper"), "and the fight starts at once")
	await end_level(level)


## 同伴正在挨打時不站在旁邊等登場（NE-595）；登場沒演過，下次遇見還會演。
func _test_joins_a_fight() -> void:
	await open_level(10.0)
	level.camera.snap_to_target()
	var first := _meet(SWEEPER, 15.0)
	var second := _meet(DRONE, 16.5)
	await _wait_playing(first, true, 60)
	check(second.entrance != null and not second.entrance.playing, "the second new enemy waits for its turn")
	first.hurtbox.receive(hit(1, true, level.player.global_position))
	await physics_frames(3)
	check(second.entrance == null, "it joins as soon as the first one is hit")
	check(not EnemyEntrance.seen(&"drone"), "its entrance is kept for the next meeting")
	await end_level(level)


func _test_one_after_another() -> void:
	await open_level(10.0)
	level.camera.snap_to_target()
	var first := _meet(SWEEPER, 15.0)
	var second := _meet(DRONE, 16.5)
	var overlap := false
	var turns := {}
	for i in 420:
		var a := first.entrance != null and first.entrance.playing
		var b := second.entrance != null and second.entrance.playing
		overlap = overlap or (a and b)
		if a: turns[&"sweeper"] = true
		if b: turns[&"drone"] = true
		if not (a or b) and turns.size() == 2:
			break
		await physics_frames(1)
	check(turns.size() == 2, "both kinds get their turn")
	check(not overlap, "never at the same time")
	await end_level(level)


## 押運手（NE-660）：旁人推車進來、手上的箱子被打碎、他回到開打的位置；她全程能動，那輛車之後就是他的。
func _test_staged() -> void:
	await open_level(3.0)
	level.camera.snap_to_target()
	var foe := _meet(ESCORT, 9.0)
	EnemyEntrance.note_fight()
	await physics_frames(40)
	check(foe.entrance != null and not foe.entrance.playing, "he waits while she is still fighting someone else")
	check(await _wait_playing(foe, true, 90), "the escort makes an entrance")
	var post := foe.global_position.x
	await physics_frames(2)
	var porter := _porter()
	var cart: HandCart = foe.get(&"cart")
	check(porter != null and cart != null, "someone pushes a cart in")
	if porter == null or cart == null:
		await end_level(level)
		return
	check(foe.facing == 1, "he has his back to her")
	var grip := 0.0
	while foe.entrance != null and foe.entrance.playing and foe.entrance.time < 1.7:
		await physics_frames(1)
		if foe.entrance.time > 0.4:
			grip = maxf(grip, porter.hand_contact_global(&"front").distance_to(cart.handle_point()))
	check(grip < 4.0, "his hand stays on the handle (%.1f px off)" % grip)
	check(cart.global_position.x - post < 60.0, "the cart is stopped next to the escort (%.0f)" % (cart.global_position.x - post))
	var start := level.player.global_position.x
	PadInput.press(&"move_left")
	await physics_frames(10)
	PadInput.release(&"move_left")
	check(level.player.global_position.x < start - 4.0, "she can move meanwhile")
	while foe.entrance != null and foe.entrance.playing and foe.entrance.time < 3.6:
		await physics_frames(1)
	var boxes := level.find_children("*", "Throwable", true, false)
	var box: Throwable = boxes[0] if boxes.size() == 1 else null
	check(box != null and box.world_center().distance_to(porter.hand_contact_global(&"front")) < 20.0, "he holds on to one box")  # 機器忙的時候箱子會慢手幾格
	check(await _wait_playing(foe, false, 600), "it ends by itself")
	check(level.find_children("*", "Throwable", true, false).is_empty(), "his swing breaks the box in the man's hands")
	check(absf(foe.global_position.x - post) < 3.0 and foe.facing == -1, "he is back where the fight starts, facing her")
	check(foe.get(&"cart") == cart and not cart.rolling, "the cart stays with him")
	check(EnemyEntrance.seen(&"ch2_escort") and level.player.health.current == 999, "it is remembered and nobody was hurt")
	var waited := 0
	while waited < 240 and foe.fsm.is_in(&"patrol"):
		await physics_frames(1)
		waited += 1
	check(waited < 120, "then he comes for her, he does not walk off on his round (%d frames)" % waited)
	await physics_frames(240 - waited)
	check(_porter() == null, "the man is gone")
	await end_level(level)


func _test_staged_cut_short() -> void:
	await open_level(3.0)
	level.camera.snap_to_target()
	var other := spawn("res://data/enemies/collector_gunner.tres", 26.0)
	var foe := _meet(ESCORT, 9.0)
	await _wait_playing(foe, true, 90)
	await physics_frames(2)
	check(other._hushed, "the others hold still while he shows what he does")
	await physics_frames(130)
	var before := foe.health.current
	foe.hurtbox.receive(hit(1, true, level.player.global_position))
	check(foe.health.current < before and foe.entrance == null, "the first shot counts and starts the fight")
	var cart: HandCart = foe.get(&"cart")
	check(cart != null and not cart.rolling, "the cart stays where it was")
	var porter := _porter()
	var from := porter.global_position.x if porter != null else 0.0
	await physics_frames(50)
	porter = _porter()
	check(porter == null or porter.global_position.x > from + 20.0, "the man runs away from the fight")
	await physics_frames(240)
	check(_porter() == null and level.find_children("*", "EntranceStage", true, false).is_empty(), "and is gone")
	var dropped := level.find_children("*", "Throwable", true, false)
	check(dropped.size() == 1 and (dropped[0] as Throwable).can_pick_up(), "the box stays on the floor for her to use")
	await end_level(level)


## 後面是牆：不演推車那段，只播最後一小段，車照平常停在旁邊。
func _test_staged_without_room() -> void:
	await open_level(10.0)
	# 她朝哪邊由這裡決定，不看前面的套件留下的是滑鼠還是手把：鏡頭看她的前方，朝右時站在左邊的他在畫面外。
	var last_direction := AimInput._last_stick_dir
	AimInput.set_virtual_gamepad(level.player, true)
	AimInput.restore_direction(Vector2.RIGHT)
	await physics_frames(2)
	level.camera.snap_to_target()
	var foe := _meet(ESCORT, 5.0)
	foe.entrance.spec["stage"]["sees"] = 0.0
	check(not await _wait_playing(foe, true, 40) and foe.entrance != null, "he waits while he is out of the picture behind her")
	AimInput.restore_direction(Vector2.LEFT)
	check(await _wait_playing(foe, true, 90), "she turns round and he still makes an entrance in front of a wall (%s)" % ("gone" if foe.entrance == null else "in view %s, free %s, at %s, she %s facing %d" % [foe.entrance._in_view(), foe.entrance._stage_free(), foe.global_position, level.player.global_position, level.player.facing]))
	AimInput.restore_direction(last_direction)
	check(foe.entrance.time > 6.0 and _porter() == null, "only the end of it")
	await physics_frames(5)
	check(foe.get(&"cart") != null, "and his own cart stands next to him")
	await end_level(level)


func _porter() -> CutsceneActor:
	for node in level.find_children("*", "CutsceneActor", true, false):
		if String((node as CutsceneActor).get_meta(MapBubbles.VOICE_OF, "")) == "ch2_porter" and not node.is_queued_for_deletion():
			return node
	return null


func _test_boss() -> void:
	for again in [false, true]:
		await open_level(10.0)
		level.camera.snap_to_target()
		if again:
			GameState.set_flag(&"met_enemy_watchdog")
		var boss := _meet(WATCHDOG, 20.0) as PatternBoss
		var post := boss.global_position.x
		level.player.global_position.y -= 40.0  # 還在半空中時觸發
		check(await _wait_playing(boss, true, 90), "the watchdog makes an entrance")
		check(level.camera._presentation_owner != null, "the camera goes to it")
		check(not level.hud.boss_bar.is_open(), "no health bar yet")
		level.hud._hint_expired = false
		level.hud._controls_card.modulate.a = 1.0
		await physics_frames(40)
		check(not level.hud._controls_card.visible and not level.hud.crosshair.visible, "the skip key means one thing: no controls card and no crosshair while she watches")
		check(level.player.is_on_floor(), "the player lands instead of hanging in the air")
		if not again:
			var stood := level.player.global_position.x
			PadInput.press(&"move_right")
			await physics_frames(12)
			PadInput.release(&"move_right")
			check(absf(level.player.global_position.x - stood) < 1.0, "the player stands and watches (%.1f, state %d, watching %s, playing %s)" % [level.player.global_position.x - stood, level.player.state, level.player._watching, boss.entrance != null and boss.entrance.playing])
			check(level.player.aim_dir.dot(level.player.aim_origin().direction_to(boss.global_position)) > 0.8, "she looks at who is coming in, wherever the mouse is (%s)" % level.player.aim_dir)
			var skip := InputEventAction.new()
			skip.action = &"ui_cancel"
			skip.pressed = true
			boss.entrance._input(skip)
		check(await _wait_playing(boss, false, 60), "%s" % ("later it takes less than a second" if again else "it can be skipped"))
		check(absf(boss.global_position.x - post) < 3.0, "it stands at its post")
		check(level.camera._presentation_owner == null, "the camera comes back")
		await physics_frames(60)
		check(boss.is_awake() and level.hud.boss_bar.is_open(), "then the fight starts with its bar")
		check(level.player.health.current == 999, "nobody is hurt during it")
		await end_level(level)


## 頭目自己決定姿勢，登場時要讓給登場的動作，不能只是站著（NE-577）。
func _test_boss_poses() -> void:
	for id: String in ["yong", "janus", "atropos"]:
		await open_level(10.0)
		level.camera.snap_to_target()
		var boss := _meet("res://data/enemies/%s.tres" % id, 20.0)
		(boss as PatternBoss)._meet()  # 有的要劇情旗標才醒，這裡只看動作
		check(await _wait_playing(boss, true, 90), "%s makes an entrance" % id)
		await physics_frames(12)
		check(boss.entrance != null and boss._rig_input.action == boss.entrance.pose() and boss.entrance.pose() != &"", "%s acts out its entrance (%s)" % [id, boss._rig_input.action])
		await end_level(level)


## 「畫面震動」關掉以後，登場的重擊也不晃。
func _test_shake_setting() -> void:
	var felt := [0.0]
	var watch := func(px: float, _time: float, _direction: Vector2, _origin: Vector2) -> void: felt[0] = maxf(felt[0], px)
	EventBus.screen_shake.connect(watch)
	for scale: float in [1.0, 0.0]:
		Settings.set_feel_scale("shake", scale)
		await open_level(10.0)
		level.camera.snap_to_target()
		GameState.set_flag(&"met_enemy_yong")
		var boss := _meet("res://data/enemies/yong.tres", 20.0) as PatternBoss
		felt[0] = 0.0
		boss.entrance.begin()
		boss.entrance._done["shakes"] = 0  # 短版不補播前面的，這裡要看到那一下
		await _wait_playing(boss, false, 120)
		check((felt[0] > 0.0) == (scale > 0.0), "an entrance shakes the screen only as much as the setting allows (%.1f at %.0f)" % [felt[0], scale])
		await end_level(level)
	Settings.set_feel_scale("shake", 1.0)
	EventBus.screen_shake.disconnect(watch)


## 從背後繞進來也一樣：轉過來對著她演完，站在開打的位置，她能動。
func _test_from_behind() -> void:
	for id: String in ["watchdog", "yong", "janus", "atropos", "thorn"]:
		await open_level(26.5)
		level.camera.snap_to_target()
		var boss := _meet("res://data/enemies/%s.tres" % id, 20.0) as PatternBoss
		await physics_frames(2)
		boss._meet()
		check(await _wait_playing(boss, true, 90), "%s: coming from behind starts the entrance" % id)
		var leap := 0.0
		var last := boss.global_position.x
		var nearest := INF
		for i in 480:
			await physics_frames(1)
			leap = maxf(leap, absf(boss.global_position.x - last))
			last = boss.global_position.x
			nearest = minf(nearest, level.player.global_position.x - last)
			if boss.entrance == null or not boss.entrance.playing:
				break
		check(boss.entrance != null and not boss.entrance.playing, "%s: it plays to its end" % id)
		check(nearest > boss.data.body_size.x * 0.5 + 30.0, "%s: he stops in front of her, not through her (%.0f)" % [id, nearest])
		check(leap < 12.0, "%s: he never jumps from one spot to another (%.1f)" % [id, leap])
		check(boss.facing == 1 and boss.global_position.x < level.player.global_position.x - 40.0, "%s: he ends up facing her, not on top of her (%d, %.0f)" % [id, boss.facing, level.player.global_position.x - boss.global_position.x])
		check(not level.player.is_watching() and level.camera._presentation_owner == null, "%s: she can move again" % id)
		await physics_frames(60)
		check(boss.is_awake(), "%s: the fight starts" % id)
		await end_level(level)


## 劇情插進來、或頭目演到一半被移走：玩家都要能動，鏡頭要回來。
func _test_gives_way() -> void:
	for by_story in [true, false]:
		await open_level(10.0)
		level.camera.snap_to_target()
		var boss := _meet(WATCHDOG, 20.0)
		check(await _wait_playing(boss, true, 90) and level.player.is_watching(), "the watchdog holds the stage")
		await physics_frames(20)
		check(level.player.health.is_invulnerable() and not level.player.health.shows_invulnerability(), "she is kept safe without flickering")
		if by_story:
			EventBus.cinematic_started.emit()
		else:
			boss.queue_free()
			await physics_frames(2)
		check(not level.player.is_watching(), "the player can move again (%s)" % ("a scene starts" if by_story else "the boss is gone"))
		check(level.camera._presentation_owner == null or level.camera._presentation_owner.get_ref() == null, "the camera is free for the scene")
		await end_level(level)


## 追進來的小兵不能站在主角身上看頭目登場（使用者看到紅外套槍手和凜疊在一起）。
func _test_minions_step_aside() -> void:
	await open_level(10.0)
	level.camera.snap_to_target()
	var chasers: Array[Enemy] = [spawn("res://data/enemies/collector_gunner.tres", 10.2), spawn(SWEEPER, 9.6)]
	var boss := _meet(WATCHDOG, 20.0) as PatternBoss
	check(await _wait_playing(boss, true, 90), "the watchdog makes an entrance with others around")
	await physics_frames(95)  # 她被打離地時會照拋物線多飄一點，讓他們有時間走完
	for other in chasers:
		var gap := absf(other.global_position.x - level.player.global_position.x)
		check(gap >= Enemy.GIVE_WAY_GAP - 4.0 and gap < 120.0, "%s stands aside (%.0f px away)" % [other.data.id, gap])
		check(not other.is_telegraphing(), "%s holds its fire" % other.data.id)
	check(boss._stake.global_position.distance_to(boss._leash_ring()) < PatternBoss.STAKE_HEIGHT + 4.0 and boss._stake.global_position.x == boss._anchor.x, "the chain is locked to the stake in the floor")
	await end_level(level)


## 讓位的人不能退到只剩半隻腳在平台上（看門狗的貨櫃頂）。
func _test_not_on_the_edge() -> void:
	await open_level(10.0)
	var box := StaticBody2D.new()
	box.collision_layer = Layers.SOLID
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(64, 48)
	box.add_child(shape)
	level._entities.add_child(box)
	box.global_position = Vector2(224.0, FLOOR_Y - 24.0)   # 頂面 x=192～256
	place_player(12.5, FLOOR_Y - 48.0)
	var gunner := spawn("res://data/enemies/collector_gunner.tres", 15.8, FLOOR_Y - 48.0)
	await physics_frames(6)
	for start: float in [252.0, 214.0]:
		gunner.global_position.x = start
		for i in 90:
			gunner.hush_for(1.0)
			await physics_frames(1)
		var at := gunner.global_position.x
		check(at <= 256.0 - Enemy.EDGE_ROOM + 1.0 and at >= 192.0 + Enemy.EDGE_ROOM - 1.0 and gunner.is_on_floor(), "both feet stay on the container (from %.0f to %.1f)" % [start, at])
		check(absf(gunner.velocity.x) < 1.0, "and he stands still there")
	await end_level(level)


## 換彈換到一半遇到登場：換彈照常完成，跳過與看完都一樣，之後開得了槍。
func _test_reload_goes_on() -> void:
	for skipped in [false, true]:
		await open_level(10.0)
		level.camera.snap_to_target()
		var loadout := level.player.loadout
		loadout.set_ammo(loadout.active_slot, 1, 60)
		var boss := _meet(WATCHDOG, 20.0)
		check(loadout.start_reload(), "she starts to reload")
		check(await _wait_playing(boss, true, 90) and loadout.is_reloading(), "the watchdog comes in halfway through")
		if skipped:
			await physics_frames(3)
			boss.entrance._finish()
			check(not level.player.is_watching() and loadout.is_reloading(), "skipping it does not drop the magazine")
		await physics_frames(ceili(loadout.active_weapon().reload_time * 60.0) + 10)
		check(not loadout.is_reloading() and loadout.mag_in(loadout.active_slot) == loadout.active_weapon().magazine_size, "the magazine is full (%d)" % loadout.mag_in(loadout.active_slot))
		check(not level.player.reload_track.is_active(), "the reload sounds end with it")
		if not skipped:
			boss.entrance._finish()
		await physics_frames(5)
		level.player._try_fire()
		check(loadout.mag_in(loadout.active_slot) == loadout.active_weapon().magazine_size - 1, "and she can shoot")
		await end_level(level)
