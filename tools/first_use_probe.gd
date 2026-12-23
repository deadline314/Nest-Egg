extends Node
## 第一次用到的停頓（NE-581）：進關卡之後，第一次開槍、打中、爆炸、斬擊、每一種敵人出現時，最久的那一格要多久；再做第二次比較。
## 第一次明顯比第二次久，就是有東西沒有先準備好（著色器、貼圖、骨架）。
## 用法（原生 Forward+，用 tools/comfyui/gpu_lock.py 包住；換一個空的 APPDATA 才會是「第一次啟動」的狀態）：
##   godot --path . --resolution 1920x1080 res://tools/first_use_probe.tscn -- [--level=ch4_factory_relay --column=72] [--quality=low]

const WATCH := 30
const TIERS := {"low": LightQuality.Tier.LOW, "medium": LightQuality.Tier.MEDIUM, "high": LightQuality.Tier.HIGH}

var _level_id := "ch4_factory_relay"
var _column := 72
var _level: Level


func _ready() -> void:
	# 自己的設定檔：--quality 不會寫進玩家真正的設定。
	Settings.use_storage("user://render-probe-settings.cfg")
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--level": _level_id = value
			"--column": _column = int(value)
			"--quality": Settings.set_light_quality(TIERS.get(value, LightQuality.Tier.HIGH))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	add_child(LightKit.create_environment())
	_run.call_deferred()


func _run() -> void:
	Story.auto_skip = true
	seed(581)
	GameState.start_new_run(GameState.difficulties[1])
	for id: String in Story.scene_ids():
		Story._seen[StringName(id)] = true
	var entered := Time.get_ticks_usec()
	_level = Level.new()
	_level.configure(load("res://data/levels/%s.tres" % _level_id) as LevelData)
	add_child(_level)
	while _level.is_building_entry():
		await get_tree().process_frame
	await EntryWarmup.run(_level)
	print("FIRST_USE enter %.0f ms" % ((Time.get_ticks_usec() - entered) / 1000.0))
	_level.player.health.grant_invulnerability(100000.0)
	_level._next_story_trigger = _level._layout.story_triggers.size()
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	_level.player.global_position = Vector2(_column * _level._layout.tile_size + 8.0, _level._layout.floor_below(_column, 5) - 2.0)
	_level.camera.snap_to_target()
	print("FIRST_USE %-22s %.1f ms" % ["first frames", await _worst()])
	await get_tree().create_timer(1.0).timeout
	print("FIRST_USE %-22s %.1f ms" % ["idle", await _worst()])
	var at := func(x: float, y: float) -> Vector2: return _level.player.global_position + Vector2(x, y)
	var actions: Array[Array] = [
		["dummy enemy", func() -> void: _spawn("grunt", 90.0)],
		["rifle shot and hit", func() -> void: _fire("rifle")],
		["spread shot", func() -> void: _fire("spread")],
		["explosion", func() -> void: Fx.explosion(at.call(130.0, -10.0), 48.0, 0, Combat.Team.PLAYER, &"first_use_probe")],
		["pushed air", func() -> void: Fx.shock(at.call(60.0, -30.0))],
		["lightning", func() -> void: Fx.lightning(at.call(60.0, -30.0))],
		["smoke and fire", func() -> void:
			Fx.smoke(at.call(60.0, -20.0))
			Fx.fire(at.call(60.0, -10.0), 20.0, Palette.WARNING)],
		["melee", func() -> void: Input.action_press(&"melee") if InputMap.has_action(&"melee") else null],
		["kill", func() -> void:
			for enemy in get_tree().get_nodes_in_group(&"enemies"):
				(enemy as Enemy).health.kill(DamageInfo.create(100000, Combat.Team.PLAYER, &"first_use_probe"))],
	]
	for file in DirAccess.get_files_at("res://data/enemies"):
		var id := file.trim_suffix(".remap").trim_suffix(".tres")
		if id != "grunt" and file.trim_suffix(".remap").ends_with(".tres"):
			actions.append(["enemy " + id, func() -> void: _spawn(id, 110.0)])
	for action in actions:
		var worst: Array[float] = []
		for round_index in 2:
			(action[1] as Callable).call()
			worst.append(await _worst())
			Input.action_release(&"melee") if InputMap.has_action(&"melee") else null
			await get_tree().create_timer(0.15).timeout
		if String(action[0]).begins_with("enemy "):
			for enemy in get_tree().get_nodes_in_group(&"enemies"):
				enemy.queue_free()
			await get_tree().process_frame
		print("FIRST_USE %-22s %.1f ms, again %.1f ms" % [action[0], worst[0], worst[1]])
	get_tree().quit()


func _fire(weapon: String) -> void:
	WeaponSystem.fire(load("res://data/weapons/%s.tres" % weapon) as WeaponData, _level.player.global_position + Vector2(12.0, -34.0), Vector2.RIGHT, Combat.Team.PLAYER)


func _spawn(id: String, offset: float) -> void:
	var data := load("res://data/enemies/%s.tres" % id) as EnemyData
	if data == null:
		return
	var enemy := _level._create_enemy(data)
	if enemy == null:
		return
	enemy.position = _level.player.global_position + Vector2(offset, -2.0)
	_level._entities.add_child(enemy)


## 接下來 WATCH 格裡最久的一格（毫秒）。
func _worst() -> float:
	var last := Time.get_ticks_usec()
	var worst := 0.0
	for i in WATCH:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	return worst
