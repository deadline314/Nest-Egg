extends "res://tools/scenarios/loadout_scenario.gd"
## 熱刃重鑄（NE-655）的連續畫面：店裡從 8 級升到 10 級（最後一下是重鑄），再出去用原本的和重鑄後的各打兩套連段。用 --write-movie 錄：
##   godot --path . --audio-driver Dummy --fixed-fps 60 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=blade_reforge [--part=shop|fight] [--view=3.0]
## 每一段開頭印「REFORGE 段落 frame=」。

const BLADE := &"melee_blade"
const PRESS_EARLY := 0.12

var _camera: Camera2D


func run() -> void:
	var part := ""
	var view := 3.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = argument.trim_prefix("--part=")
		elif argument.begins_with("--view="):
			view = float(argument.trim_prefix("--view="))
	await open_arena("", 12.0)
	level.hud.visible = false
	player.loadout.select(player.loadout.equip(load("res://data/weapons/melee/%s.tres" % BLADE) as WeaponData))
	_set_level(8)
	if part != "fight":
		await _shop()
	if part != "shop":
		_camera = Camera2D.new()
		_camera.zoom = Vector2.ONE * view
		_camera.position = Vector2(14.0, -30.0)
		player.add_child(_camera)
		_camera.make_current()
		for at: int in ([8, 10] if part == "fight" else [10]):
			_set_level(at)
			await _fight(at)
	await finish()


func _set_level(to: int) -> void:
	var forge := MeleeForge.id_of(BLADE)
	while Progression.parts.level(forge) < to:
		Progression.parts.add_level(forge, Vector3i.ZERO)
	Progression.upgrades_changed.emit()


func _mark(title: String) -> void:
	print("REFORGE %s frame=%d" % [title, Engine.get_frames_drawn()])


func _shop() -> void:
	Progression.credits = 420
	Progression.parts.scrap = 24
	bag = level._inventory
	bag.open()
	bag.select_tab(bag.page_index(LoadoutPage))
	page = bag._pages[bag.page_index(LoadoutPage)] as LoadoutPage
	page.at_shop = true
	_mark("open")
	await wait(0.8)
	press(&"ui_accept")
	await wait(0.9)
	capture("apart")
	press(&"ui_accept")
	await wait(1.0)
	capture("close")
	press(&"interact")
	await wait(0.9)
	_mark("reforge")
	press(&"interact")
	for shot in 10:
		await wait(0.44)
		capture("forge_%d" % shot)
	await wait(0.9)
	capture("done")
	bag.close()
	page.at_shop = false
	await wait(0.4)


func _fight(at: int) -> void:
	place_player(12.0)
	player.facing = 1
	player.aim_dir = Vector2.RIGHT
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	var enemy := spawn_enemy("res://data/enemies/grunt.tres", 14.0)
	enemy.health.setup(999, 0.0)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	await wait(0.8)
	for round_at in 2:
		_mark("level %d combo %d" % [at, round_at])
		var steps := MeleeData.set_of(player.loadout.active_weapon()).combo().size()
		for step in steps:
			var melee := player.melee
			while step > 0 and not (melee.phase == MeleeModule.Phase.RECOVERY and melee.index == step - 1
					and melee.time >= float(melee.attack["cancel_after" if melee.landed else "recovery"]) - PRESS_EARLY):
				if not melee.is_active():
					break
				await get_tree().physics_frame
			press(&"melee")
			await wait(0.03)
		await wait(1.7)
	enemy.queue_free()
	await wait(0.2)
