extends "res://tools/scenarios/gun_walk_scenario.gd"
## 刀傷（NE-679）：主角砍一刀就往後退，敵人追上來，鏡頭跟著敵人，看裂開、滲、流、暈開、滴。用引擎的 --write-movie 錄：
##   godot --path . --fixed-fps 60 --resolution 1280x720 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=wound [--weapons=melee_blade:sweeper,melee_dagger:slasher] [--cuts=3] [--no-blood] [--view=4] [--still]
## --still：敵人站著不動，直接在胸口留一道，只看傷口本身；第三個是剩多少血（0～1）：--weapons=cut:sweeper:0.8,dots:slasher:0.3
## --weapons 寫「武器:敵人」，後面加「:dry」那一段就關掉血；--cuts 砍幾刀。砍中的那一格印「WOUND 武器:敵人 frame=」。

var _cuts := 1
var _still := false


func _read_arguments() -> void:
	_view = 4.0
	_weapons = ["melee_blade:sweeper"]
	super._read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--cuts="):
			_cuts = int(argument.trim_prefix("--cuts="))
	_still = "--still" in OS.get_cmdline_user_args()
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", not "--no-blood" in OS.get_cmdline_user_args())


func _walk(id: String) -> void:
	var parts := id.split(":")
	await clear_enemies()
	Fx.marks().clear()
	await _stand()
	if _still:
		await _pose(parts)
		return
	var dry := parts.size() > 2 and parts[2] == "dry"
	if dry:
		Settings.set_value(Settings.DISPLAY_SECTION, "blood", false)
	player.loadout.select(player.loadout.equip(load("res://data/weapons/melee/%s.tres" % parts[0]) as WeaponData))
	var foe := spawn_enemy("res://data/enemies/%s.tres" % parts[1], _x / TILE + 1.9, _floor)
	foe.health.setup(200, 0.0)
	foe.facing = -1
	_follow(foe)
	await wait(0.4)
	AimInput._last_stick_dir = Vector2.RIGHT
	for i in _cuts:
		var before := foe.health.current
		_hold(&"melee", true)
		var waited := 0
		while foe.health.current == before and waited < 60:
			await get_tree().physics_frame
			waited += 1
		_hold(&"melee", false)
		print("WOUND %s frame=%d hit=%s marks=%d" % [id, Engine.get_process_frames(), foe.health.current < before, foe.find_children("*", "MeleeMark", true, false).size()])
		foe.health.current = 200 - 50 * (i + 1)
		await wait(0.35)
	_hold(&"move_left", true)
	await wait(2.6 if dry else 4.2)
	_hold(&"move_left", false)


func _pose(parts: PackedStringArray) -> void:
	var foe := spawn_enemy("res://data/enemies/%s.tres" % parts[1], _x / TILE + 6.0, _floor)
	foe.health.setup(100, 0.0)
	foe.health.current = int(100.0 * float(parts[2]))
	foe.facing = -1
	await wait(0.1)
	foe.set_physics_process(false)
	var chest := foe.rig.bone(&"chest").global_position if foe.rig != null and foe.rig.has_bone(&"chest") else foe._center()
	var at := foe.hurtbox.closest_point(chest + Vector2(-24.0, -2.0))
	_camera.global_position = at + Vector2(4.0, 6.0)
	var surface := HitSurface.on_bone(foe, foe.hurtbox.outline.bone_at(at))
	await wait(0.2)
	print("WOUND %s frame=%d surface=%s" % [":".join(parts), Engine.get_process_frames(), surface])
	MeleeMark.leave(parts[0], foe, at, Vector2(0.8, 0.55) if parts[0] != "dots" else Vector2.RIGHT, Vector2.RIGHT, surface, Color.ORANGE, Color.GRAY, parts[0] == "cut")
	for mark in foe.find_children("*", "MeleeMark", true, false):
		print("WOUND on %s layer %d" % [mark.get_parent().name, (mark as Node2D).z_index])
	await wait(3.0)


func _follow(foe: Enemy) -> void:
	while is_instance_valid(foe) and not foe.is_queued_for_deletion():
		_camera.global_position = foe.global_position + Vector2(-6.0, -30.0)
		await get_tree().physics_frame
