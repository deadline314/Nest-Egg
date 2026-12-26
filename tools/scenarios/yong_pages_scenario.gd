class_name YongPagesScenario
extends ScenarioBase
## 阿勇還帳的紙（NE-651）：正式帳房裡讓他闔上帳本還十張；凜開槍打掉一張飄著的、用刀劃開一張飛來的，再跳起來讓其他的打到牆和地上。
##   --scale=鏡頭拉近幾倍（預設 1.4）
##   --hud   留著介面（看血條下面的帳單跟著飛走，NE-672）
##   --dodge 疊著受傷範圍（紅圈是紙、青框是她），她看到紙排好才躲：蹲、跳、衝過去；最後站著挨一次（NE-693）
##   --cost  不演，只量低階畫質下十張紙飄著時多花多少時間（同一個畫面交替顯示與隱藏，印出中位數）
##   godot --path . --fixed-fps 60 --write-movie <檔>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=yong_pages

const LEVEL := "res://data/levels/ch2_ledger_office.tres"
## 房間右邊有燈的那面牆前面：她背對牆，紙會撞在牆上。
const HER_X := 1050.0
const HIS_X := HER_X - 118.0
const LOOK_X := 1048.0
const WALL_X := 1136.0

var _yong: YongBoss


func run() -> void:
	seed(651)
	Lamp.flicker_hold = 1.0  # 只看紙：燈不閃
	Enemy.activation_culling_enabled = false
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is YongBoss:
			_yong = node
	AimInput.set_virtual_gamepad(player, true)
	player.health.setup(999, 0.0)
	await wait(TITLE_CARD_TIME)
	_yong._wake()
	while not _yong.fsm.is_in(&"idle"):
		await get_tree().physics_frame
	_yong.plates.stop()
	level.hud.visible = "--hud" in OS.get_cmdline_user_args()
	player.teleport_to(Vector2(HER_X, _yong.global_position.y))
	_yong.global_position.x = HIS_X
	_yong.reset_physics_interpolation()
	var zoomed := 1.4
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scale="):
			zoomed = float(arg.get_slice("=", 1))
	level.camera.acquire_presentation_focus(self, Vector2.ZERO)
	level.camera.drive_presentation(self, Vector2(LOOK_X, _yong.global_position.y - 58.0), zoomed)
	_yong.facing = 1
	if "--dodge" in OS.get_cmdline_user_args():
		await _dodge()
		AimInput.set_virtual_gamepad(player, false)
		await finish()
		return
	player.health.grant_invulnerability(20.0, false)  # 只看紙：拍的時候她不會受傷
	player.health.damaged.connect(func(info: DamageInfo) -> void: print("PAGES_HURT %s %d" % [info.source_id, Engine.get_frames_drawn()]))
	_yong.ledger._set_entries(10)
	if "--cost" in OS.get_cmdline_user_args():
		await _cost()
		await finish()
		return
	var lamp := LightKit.create_point_light(Color(1.0, 0.86, 0.68), 110.0, 1.1, false)  # 拍攝用：關卡裡這面牆前面沒有燈
	lamp.position = Vector2(WALL_X - 34.0, _yong.global_position.y - 78.0)
	level.add_child(lamp)
	print("PAGES_FROM %d" % Engine.get_frames_drawn())
	_yong.set("_move_id", &"close_book")
	_yong.fsm.transition(&"windup")
	await _play()
	print("PAGES_TO %d" % Engine.get_frames_drawn())
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _play() -> void:
	var sheets := PaperSheets.here()
	var flown := -1.0
	var shot := false
	var cut := false
	var time := 0.0
	var stuck := 0
	while time < 7.0:
		await get_tree().physics_frame
		var now := sheets.count(PaperSheets.State.STUCK)
		if now > stuck:
			print("PAGES_WALL %d" % Engine.get_frames_drawn())
		stuck = now
		var delta := get_physics_process_delta_time()
		time += delta
		var risen: Array = sheets._sheets.filter(func(sheet: PaperSheets.Sheet) -> bool: return sheet.state == PaperSheets.State.HOVER)
		var flying: Array = sheets._sheets.filter(func(sheet: PaperSheets.Sheet) -> bool: return sheet.state == PaperSheets.State.FLY)
		if flown < 0.0 and not flying.is_empty():
			flown = time
		var broken: int = sheets._sheets.filter(func(sheet: PaperSheets.Sheet) -> bool: return sheet.tear == 3).size()
		if time > 0.8 and not risen.is_empty() and broken == 0:
			var at: Vector2 = (risen[risen.size() / 2] as PaperSheets.Sheet).at
			_aim((at - player.muzzle_position()).normalized())
			_press(&"shoot", Engine.get_physics_frames() % 14 < 5)
			shot = true
		elif shot:
			_press(&"shoot", false)
		for sheet: PaperSheets.Sheet in flying:
			if not cut and sheet.at.distance_to(player.global_position + Vector2(-10.0, -26.0)) < 34.0:
				cut = true
				_aim(Vector2.LEFT)
				_press(&"melee", true)
				_press_later(&"melee", 0.1, false)
				_press_later(&"jump", 0.24, true)
				_press_later(&"jump", 0.36, false)
	for state: PaperSheets.State in [PaperSheets.State.STUCK, PaperSheets.State.FALL, PaperSheets.State.REST]:
		print("PAGES_LEFT %s %d" % [PaperSheets.State.find_key(state), sheets.count(state)])
	for action: StringName in [&"shoot", &"melee", &"jump", &"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		Input.action_release(action)


## 三輪：蹲與跳、衝過去、站著。
func _dodge() -> void:
	var boxes := Node2D.new()
	boxes.z_index = WorldLayers.WORLD_PROMPTS
	boxes.top_level = true
	boxes.draw.connect(_draw_boxes.bind(boxes))
	level.add_child(boxes)
	get_tree().physics_frame.connect(boxes.queue_redraw)
	level.camera.drive_presentation(self, Vector2(LOOK_X - 60.0, _yong.global_position.y - 58.0), 1.4)  # 他兩邊都看得到
	player.health.setup(999, player.tuning.hurt_invulnerability)
	print("PAGES_FROM %d" % Engine.get_frames_drawn())
	for way: String in ["duck", "dash", "stand"]:
		player.teleport_to(Vector2(HER_X, _yong.global_position.y))
		_yong.global_position.x = HIS_X
		_yong.contact.active = false
		_yong.set("_book_rest", 999.0)
		_yong.ledger._set_entries(9 if way != "stand" else 3)
		_yong.set("_move_id", &"close_book")
		_yong.fsm.transition(&"windup")
		print("PAGES_WAY %s %d" % [way, Engine.get_frames_drawn()])
		var seen := 0
		for i in 900:
			await get_tree().physics_frame
			var next := _next_page()
			var ahead: float = next[0]
			seen = seen + 1 if _yong.ledger.is_lined_up() or ahead < INF else 0
			if seen == 0 and not _yong.is_kind_active(&"close_book"):
				break
			var low: bool = next[1]
			var ready := seen > 24
			_press(&"move_down", way == "duck" and ready and not (low and ahead < 60.0))
			_press(&"jump", way == "duck" and ready and low and ahead < 24.0)
			# 紙還沒到就先走開，到面前才衝過去（和 yong_page_checks.gd 一樣）
			var aside := player.global_position.x - _yong.global_position.x
			var go := -signf(float(next[2])) if ahead < 30.0 else signf(aside) if absf(aside) < 100.0 else 0.0
			_press(&"move_left", way == "dash" and go < 0.0)
			_press(&"move_right", way == "dash" and go > 0.0)
			_press(&"dash", way == "dash" and ready and ahead > 0.0 and ahead < 24.0 and i % 4 < 2)
		for action: StringName in [&"move_down", &"jump", &"move_left", &"move_right", &"dash"]:
			_press(action, false)
		await wait(0.5)
	print("PAGES_TO %d" % Engine.get_frames_drawn())


## 最近一張還沒飛過去的紙：[離她多遠, 是不是貼著地, 往哪邊飛]。
func _next_page() -> Array:
	var next: Array = [INF, false, 0.0]
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot == null or not shot.active:
			continue
		var gap := (player.global_position.x - shot.global_position.x) * signf(shot.velocity.x)
		if gap > -12.0 and gap < float(next[0]):
			next = [gap, shot.global_position.y > _yong.global_position.y - 20.0, shot.velocity.x]
	return next


func _draw_boxes(boxes: Node2D) -> void:
	var body := (player.hurtbox._shape_node.shape as RectangleShape2D).size
	boxes.draw_rect(Rect2(player.hurtbox.center() - body * 0.5, body), Color(0.3, 0.95, 1.0), false, 0.8)
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot != null and shot.active:
			boxes.draw_arc(shot.global_position, shot._shape.radius, 0.0, TAU, 20, Color(1.0, 0.25, 0.3), 0.8)


func _cost() -> void:
	Settings.set_light_quality(LightQuality.Tier.LOW)
	_yong.set_physics_process(false)
	_yong.ledger.risen = 10
	await wait(1.5)
	var sheets := PaperSheets.here()
	var views: Array[RID] = [get_viewport().get_viewport_rid()]  # 遊戲畫面畫在子視窗裡，全部加起來才是一格
	for node in get_tree().root.find_children("*", "SubViewport", true, false):
		views.append((node as SubViewport).get_viewport_rid())
	for view in views:
		RenderingServer.viewport_set_measure_render_time(view, true)
	var gpu: Array = [[], []]
	for pair in 12:
		for on in 2:
			sheets.visible = on == 1
			for frame in 12:
				await RenderingServer.frame_post_draw
				if frame >= 5:
					var total := 0.0
					for view in views:
						total += RenderingServer.viewport_get_measured_render_time_gpu(view)
					(gpu[on] as Array).append(total)
	(gpu[0] as Array).sort()
	(gpu[1] as Array).sort()
	var before := Time.get_ticks_usec()
	for i in 500:
		sheets._physics_process(0.0)
	var cpu := (Time.get_ticks_usec() - before) / 500.0
	print("PAGES_COST sheets=%d gpu_without=%.3fms gpu_with=%.3fms cpu=%.0fus" % [sheets.count(PaperSheets.State.HOVER), gpu[0][gpu[0].size() / 2], gpu[1][gpu[1].size() / 2], cpu])


func _press_later(action: StringName, after: float, on: bool) -> void:
	get_tree().create_timer(after).timeout.connect(_press.bind(action, on))


func _press(action: StringName, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _aim(direction: Vector2) -> void:
	for pair: Array in [[&"aim_right", direction.x], [&"aim_left", -direction.x], [&"aim_down", direction.y], [&"aim_up", -direction.y]]:
		if float(pair[1]) > 0.01:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])
