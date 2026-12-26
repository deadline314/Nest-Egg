extends RinGaitsScenario
## 凜拿著每一種槍走路的近拍（NE-656）：慢走 → 小跑 → 跑 → 停，鏡頭跟著她。用引擎的 --write-movie 錄，再放慢看：
##   godot --path . --fixed-fps 60 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=rin_walk [--weapons=pistol,rifle] [--view=3.6] [--bare] [--jump]
## --bare 脫掉外套；--jump 停下之後站著跳一次、跑著跳一次。
## 每一段開頭印「WALK 槍 段落 frame=」。

const WALK_PACE := 56.0
const JOG_PACE := 100.0
const WEAPON_FOLDER := "res://data/weapons/%s.tres"

var _weapons: PackedStringArray = ["pistol", "rifle", "spread", "smg", "launcher"]
var _view := 3.6
var _bare := false
var _jump := false
var _camera: Camera2D


func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--weapons="):
			_weapons = argument.trim_prefix("--weapons=").split(",", false)
		elif argument.begins_with("--view="):
			_view = float(argument.trim_prefix("--view="))
		elif argument == "--bare":
			_bare = true
		elif argument == "--jump":
			_jump = true
	GameState.start_new_run(GameState.difficulties[1])
	Story.auto_skip = true
	level = Level.new()
	level.configure(load(LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, 0.0)
	level.hud.visible = false
	level._next_story_trigger = level._layout.story_triggers.size()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		(node as Node).process_mode = Node.PROCESS_MODE_DISABLED
		(node as CanvasItem).visible = false
	await wait(TITLE_CARD_TIME + 0.3)
	for prompt in level.find_children("*", "WorldPrompt", true, false):
		prompt.set(&"enabled", false)
	AimInput.set_virtual_gamepad(player, true)
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE * _view
	_camera.position = Vector2(6.0, -18.0)
	player.add_child(_camera)
	_camera.make_current()
	var floor_y := _floor_y_at(START_TILE * 16.0)
	for id in _weapons:
		var weapon := load(WEAPON_FOLDER % id) as WeaponData
		if weapon == null:
			_fail("沒有這把槍：%s" % WEAPON_FOLDER % id)
			continue
		await _show(id, weapon, floor_y)
	AimInput.set_virtual_gamepad(player, false)
	await finish()


func _show(id: String, weapon: WeaponData, floor_y: float) -> void:
	player.loadout.select(player.loadout.equip(weapon))
	player.global_position = Vector2(START_TILE * 16.0, floor_y)
	player.velocity = Vector2.ZERO
	AimInput.restore_direction(Vector2.RIGHT)
	if _bare:
		(player._visual as PlayerVisual).wear_jacket(false)
	await wait(1.6)  # 等槍放低
	Input.action_press(&"move_right")
	for part: Array in [["walk", WALK_PACE, 2.4], ["jog", JOG_PACE, 1.0], ["run", INF, 0.8]]:
		print("WALK %s %s frame=%d" % [id, part[0], Engine.get_frames_drawn()])
		var left := float(part[2])
		while left > 0.0:
			player.pace_limit = float(part[1])
			await get_tree().physics_frame
			left -= get_physics_process_delta_time()
	player.pace_limit = INF
	Input.action_release(&"move_right")
	print("WALK %s stop frame=%d" % [id, Engine.get_frames_drawn()])
	await wait(1.0)
	if _jump:
		for running: bool in [false, true]:
			print("WALK %s %s frame=%d" % [id, "run_jump" if running else "jump", Engine.get_frames_drawn()])
			if running:
				Input.action_press(&"move_right")
				await wait(0.5)
			Input.action_press(&"jump")
			await wait(0.3)
			Input.action_release(&"jump")
			await wait(0.6)
			Input.action_release(&"move_right")
			await wait(0.4)
