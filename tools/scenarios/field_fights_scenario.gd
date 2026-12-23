extends "res://tools/scenarios/combat_reel_scenario.gd"
## 每章兩場一般戰鬥（NE-595）：正式關卡、關卡自己擺的敵人，主角用玩家的按鍵從頭打到尾。
## 用 --write-movie 錄下來看，同時把附近每隻敵人的狀態寫進 <資料夾>/<場次>.csv，用 tools/field_fights_report.py 找發呆與擠成一團：
##   godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=field_fights --fight=ch1_plaza
## 第五、六章沒有一般戰鬥（只有第六章的頭目）。

## 關卡、從哪一欄走到哪一欄、起點那一層的列、武器、想保持的距離（像素）。
const FIGHTS := {
	"ch1_plaza": {"level": "ch1_street", "from": 71, "to": 116, "row": 28, "weapon": "pistol", "keep": 120.0},
	"ch1_warehouse": {"level": "ch1_warehouse", "from": 27, "to": 43, "row": 45, "weapon": "melee_blade", "keep": 30.0},
	"ch2_gate": {"level": "ch2_market_gate", "from": 41, "to": 78, "row": 32, "weapon": "smg", "keep": 110.0},
	"ch2_loading": {"level": "ch2_loading", "from": 22, "to": 84, "row": 32, "weapon": "melee_maul", "keep": 34.0},
	"ch3_pump": {"level": "ch3_pump", "from": 18, "to": 70, "row": 32, "weapon": "rifle", "keep": 140.0},
	"ch3_mezzanine": {"level": "ch3_mezzanine", "from": 34, "to": 62, "row": 32, "weapon": "spread", "keep": 64.0},
	"ch4_approach": {"level": "ch4_factory_approach", "from": 16, "to": 58, "row": 16, "weapon": "rifle", "keep": 130.0},
	"ch4_relay": {"level": "ch4_factory_relay", "from": 24, "to": 88, "row": 16, "weapon": "smg", "keep": 120.0},
}
const SIGHT := 250.0
const LONGEST := 28.0
const TRACE_EVERY := 6
const TRACE_RANGE := 420.0

var _trace: PackedStringArray = ["t,id,kind,state,x,y,vx,facing,engaged,telegraph,dying,health,px,py"]

var _jump_from := -1.0


func run() -> void:
	_read_arguments()
	var id := "ch1_plaza"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fight="):
			id = argument.trim_prefix("--fight=")
	if not FIGHTS.has(id):
		push_error("[FieldFights] 沒有這一場：%s（有的：%s）" % [id, ", ".join(FIGHTS.keys())])
		return
	var fight: Dictionary = FIGHTS[id]
	seed(594)
	await _enter(fight)
	await _play(fight)
	var file := FileAccess.open(out_dir.path_join(id + ".csv"), FileAccess.WRITE)
	file.store_string("\n".join(_trace))
	file.close()
	await finish()


func _enter(fight: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		Enemy.activation_culling_enabled = false  # 沒有畫面時不會有敵人醒來
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	for scene in Story.scene_ids():
		Story._seen[StringName(scene)] = true
	var data := (load("res://data/levels/%s.tres" % fight["level"]) as LevelData).duplicate() as LevelData
	data.intro_scene = &""
	data.show_chapter_card = false
	level = Level.new()
	level.configure(data)
	add_child(level)
	await settle(30)
	player = level.player
	player.health.setup(999, player.tuning.hurt_invulnerability)
	AimInput.set_virtual_gamepad(player, true)
	Story._layer.offset = Vector2(0.0, -4000.0)
	var weapon := str(fight["weapon"])
	var folder := "melee/" if weapon.begins_with("melee_") else ""
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s%s.tres" % [folder, weapon]) as WeaponData))
	player.loadout.refill_all()
	_x = (float(fight["from"]) + 0.5) * TILE
	_floor = level._layout.floor_below(int(fight["from"]), int(fight["row"]))
	await _stand()


func _play(fight: Dictionary) -> void:
	var goal := (float(fight["to"]) + 0.5) * TILE
	var melee := str(fight["weapon"]).begins_with("melee_")
	var clock := 0.0
	var quiet := 0.0
	var frame := 0
	while clock < LONGEST and quiet < 2.0:
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		clock += delta
		if frame % TRACE_EVERY == 0:
			_note(clock)
		frame += 1
		var foe := _visible_foe()
		if foe != null:
			quiet = 0.0
			var climbing := _climbs(foe.global_position.x - player.global_position.x, clock)
			_act(foe, float(fight["keep"]), melee, clock, true, climbing)
			continue
		for action: StringName in [&"shoot", &"melee"]:
			_hold(action, false)
		var gap := goal - player.global_position.x
		if absf(gap) < 24.0:
			quiet += delta
			_release()
			continue
		_hold(&"move_right" if gap > 0.0 else &"move_left", true)
		_hold(&"move_left" if gap > 0.0 else &"move_right", false)
		_hold(&"jump", _climbs(gap, clock))
	_release()


func _visible_foe() -> Enemy:
	var near: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.global_position.distance_to(player.global_position) < SIGHT and enemy._has_line_of_sight():
			near.append(enemy)
	return _nearest(near)


## 前面被木箱或台階擋住就跳：按滿半秒才跳得高（離地後前方已經沒有牆），放開一下再跳下一階。
func _climbs(offset: float, clock: float) -> bool:
	if clock > _jump_from + 0.7 and _wall_ahead(offset):
		_jump_from = clock
	return clock < _jump_from + 0.5


func _wall_ahead(offset: float) -> bool:
	var from := player.global_position + Vector2(0.0, -8.0)
	var probe := PhysicsRayQueryParameters2D.create(from, from + Vector2(signf(offset) * 28.0, 0.0), Layers.SOLID)
	return not player.get_world_2d().direct_space_state.intersect_ray(probe).is_empty()


func _note(clock: float) -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.global_position.distance_to(player.global_position) > TRACE_RANGE:
			continue
		_trace.append("%.2f,%d,%s,%s,%.1f,%.1f,%.1f,%d,%d,%d,%d,%d,%.1f,%.1f" % [clock, enemy.get_instance_id() % 100000, enemy.data.id,
				enemy.fsm.current, enemy.global_position.x, enemy.global_position.y, enemy.velocity.x, enemy.facing, int(enemy.is_engaged()),
				int(enemy.is_telegraphing()), int(enemy.is_dying()), enemy.health.current, player.global_position.x, player.global_position.y])
