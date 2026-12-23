extends "res://tools/scenarios/combat_reel_scenario.gd"
## 斷腿的敵人（NE-604）：主角蹲下來打牠的腿，斷了之後牠爬過來抓腳踝；第一次故意不躲，之後跳開，打到牠倒下。
## 用 --write-movie 錄（聲音一起寫進去），同時印出每次換狀態的秒數與那一格：
##   godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=broken_legs [--place=關卡檔:欄:列] [--foe=reclaimer] [--weapons=rifle]

const LONGEST := 24.0
const KEEP := 118.0
## 撲過來之前多早起跳（預兆走到幾成）。
const JUMP_AT := 0.86

var _foe_id := "reclaimer"
var _camera: Camera2D
var _zoom := 0.0


func run() -> void:
	_place = "../../tools/dev_jump/heavy_shot_level:43:18"
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--foe="):
			_foe_id = argument.trim_prefix("--foe=")
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
	seed(604)
	await _open()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % _weapons[0]) as WeaponData))
	player.loadout.refill_all()
	_protect()
	await _stand()
	var foe := spawn_enemy("res://data/enemies/%s.tres" % _foe_id, _x / TILE + 9.5, _floor)
	if foe.has_method(&"set_arena"):
		foe.call(&"set_arena", Rect2(_x - 160.0, 0.0, 440.0, _floor))
	foe.facing = -1
	await _break_him(foe)
	_release()
	_hold(&"move_down", false)
	await wait(1.6)
	await finish()


func _break_him(foe: Enemy) -> void:
	var clock := 0.0
	var state := &""
	var grabbed := false
	var since := 0.0  # 被抓之後過了幾秒：先拉開讓牠追，再站著等牠撲、跳過去
	while clock < LONGEST and is_instance_valid(foe) and not foe.is_dying():
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
		if foe.fsm.current != state:
			state = foe.fsm.current
			print("LEGS t=%.2f frame=%d %s health=%d gap=%.0f" % [clock, Engine.get_process_frames(), state, foe.health.current, foe.global_position.x - player.global_position.x])
		grabbed = grabbed or player.is_pulled()
		since += get_physics_process_delta_time() if grabbed else 0.0
		if _zoom > 0.0:
			_look(foe)
		var down := String(state).begins_with("crawl") or state == &"leg_break"
		var leg := foe.rig.bone(&"leg_front_lower") if foe.rig != null else null
		_act(foe, KEEP if not down or (since > 0.0 and since < 1.3) else 56.0, false, clock, state != &"intro" and state != &"leg_break",
				grabbed and ((state == &"crawl_windup" and foe.telegraph_progress() > JUMP_AT) or state == &"crawl_grab"))
		if not down and leg != null:
			AimInput._last_stick_dir = (leg.global_position + Vector2(0.0, 5.0) - player.aim_origin()).normalized()
			for action: StringName in [&"move_left", &"move_right"]:
				_hold(action, false)
		_hold(&"move_down", not down)


func _look(foe: Enemy) -> void:
	if _camera == null:
		_camera = Camera2D.new()
		level.add_child(_camera)
		_camera.zoom = Vector2.ONE * _zoom
		_camera.make_current()
	_camera.global_position = _camera.global_position.lerp(Vector2((foe.global_position.x + player.global_position.x) * 0.5, _floor - 40.0), 0.15 if _camera.global_position != Vector2.ZERO else 1.0)
	_camera.reset_smoothing()
