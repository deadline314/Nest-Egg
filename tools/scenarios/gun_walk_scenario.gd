extends "res://tools/scenarios/combat_reel_scenario.gd"
## 每把槍走一輪：點一發打人、連射打裝甲、往地面打，同一個地方連續拍，看槍口、命中、彈殼、後座。用引擎的 --write-movie 錄：
##   godot --path . --fixed-fps 60 --resolution 1920x1080 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=gun_walk [--weapons=pistol,smg] [--view=1.6] [--low] [--place=關卡檔:欄:列]
## --weapons 也可以寫 spread:開槍的樣子（例 spread:shotgun_fire），同一把槍換一個槍口。
## 每一段開頭印「GUN 槍 段落 frame=」，mech_cannon 會坐進載具打。

const BULWARK := preload("res://data/vehicles/bulwark.tres")

var _view := 1.6
var _camera: Camera2D


func run() -> void:
	_weapons = ["pistol", "smg", "rifle", "spread", "launcher", "laser", "railgun", "mech_cannon"]
	_place = "ch1_street:123:48"
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--view="):
			_view = float(argument.trim_prefix("--view="))
	seed(579)
	await _open()
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		actor.queue_free()
	level.child_entered_tree.connect(_hide_prompt)
	for prompt: Node in find_children("*", "WorldPrompt", true, false):
		_hide_prompt(prompt)
	_protect()
	_camera = Camera2D.new()
	level.add_child(_camera)
	_camera.zoom = Vector2.ONE * _view
	_camera.make_current()
	for id in _weapons:
		await _walk(id)
	_release()
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await finish()


func _walk(id: String) -> void:
	await clear_enemies()
	Fx.marks().clear()
	await _stand()
	var ride: Vehicle
	if id == "mech_cannon":
		ride = await _ride()
	else:
		player.loadout.select(player.loadout.equip(_weapon(id)))
		player.loadout.refill_all()
	_camera.global_position = Vector2(_x + 72.0, _floor - 40.0)
	_camera.reset_smoothing()
	await _burst(id, "flesh", "grunt", Vector2.RIGHT, 0.06, 1.3)
	await _burst(id, "armor", "collector_heavy", Vector2.RIGHT, 0.8, 1.2)
	await _burst(id, "ground", "", Vector2(1.0, 0.42).normalized(), 0.3, 0.9)
	if ride != null:
		AimInput.set_virtual_gamepad(ride, false)
		player.dismount_vehicle(false)
		ride.queue_free()


## 換槍口：數值只是拍片用的，正式的由零件資料決定。
func _weapon(id: String) -> WeaponData:
	var parts := id.split(":")
	var weapon := load("res://data/weapons/%s.tres" % parts[0]) as WeaponData
	if parts.size() < 2:
		return weapon
	weapon = weapon.duplicate(true) as WeaponData
	weapon.projectile = weapon.projectile.duplicate() as ProjectileSpec
	weapon.projectile.gunfire = StringName(parts[1])
	weapon.id = StringName(parts[1])  # 同一個名字的槍已經在身上就不會換
	weapon.charged = null
	weapon.muzzle_flare_size = float(GunFx.look_for(weapon.projectile)["length"])
	weapon.muzzle_spark_count = int(GunFx.look_for(weapon.projectile)["sparks"])
	if parts[1] == "shotgun_choke":
		weapon.spread_degrees = 7.0
		weapon.random_spread_degrees = 1.5
		weapon.projectile.lifetime = 0.5
	return weapon


func _burst(id: String, what: String, target: String, aim: Vector2, held: float, after: float) -> void:
	var foe: Enemy
	if target != "":
		foe = spawn_enemy("res://data/enemies/%s.tres" % target, _x / TILE + (5.0 if id.begins_with("spread") else 9.0), _floor)
		foe.health.setup(9999, 0.0)
		foe.facing = -1
		await get_tree().create_timer(0.1).timeout  # 先站好再定住，不然是攤開的零件
		foe.set_physics_process(false)
	AimInput._last_stick_dir = aim
	await wait(0.7)
	print("GUN %s %s frame=%d" % [id, what, Engine.get_process_frames()])
	_hold(&"shoot", true)
	await wait(held)
	_hold(&"shoot", false)
	await wait(after)
	if is_instance_valid(foe):
		foe.queue_free()


func _ride() -> Vehicle:
	var vehicle := Vehicle.new()
	vehicle.configure(BULWARK)
	vehicle.position = level._entities.to_local(player.global_position)
	level._entities.add_child(vehicle)
	await settle(4)
	Input.action_press(&"interact")
	await settle(4)
	Input.action_release(&"interact")
	if player.mounted_vehicle != vehicle:
		failures += 1
		push_error("[GunWalk] 沒有坐上載具")
	AimInput.set_virtual_gamepad(vehicle, true)
	return vehicle
