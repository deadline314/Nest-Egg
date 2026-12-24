extends "res://tools/scenarios/part_reactions_scenario.gd"
## 同一個敵人打不同的地方（NE-658）：腰上的電器打兩下，再打肩甲、手、腿各一下，鏡頭對準打的地方，看噴出來的東西一不一樣。
##   … --scenario=hit_spots [--foes=warden,ch2_escort,drone] [--gun=rifle] [--zoom=4] [--calm] [--low]
## 敵人站著不動、打不死；每一下開頭印「SPOT 敵人 部位 frame=」，打中時再印打到哪根骨頭、那裡是什麼。

const SPOTS: Array[StringName] = [&"gear", &"gear", &"arm_front_upper", &"hand_front", &"leg_front_lower"]
const PERSON_SPOTS: Array[StringName] = [&"arm_front_lower", &"chest", &"head", &"leg_front_upper"]
const ROBOT_SPOTS: Array[StringName] = [&"body", &"body", &"body"]
## 子彈從部位前面多遠飛過來：肩膀要從背後斜上方，不然會先打到前面的手、槍和頭。
const NEAR := Vector2(-46.0, 0.0)
const FROM := {&"arm_front_upper": Vector2(19.0, -16.0), &"hand_front": Vector2(-30.0, 14.0)}

var _foes: PackedStringArray = ["warden"]
var _gun := "rifle"


func run() -> void:
	_place = "../../tools/dev_jump/heavy_shot_level:43:18"
	_read_arguments()
	_zoom = 4.0
	var calm := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--foes="):
			_foes = argument.trim_prefix("--foes=").split(",", false)
		elif argument.begins_with("--gun="):
			_gun = argument.trim_prefix("--gun=")
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
		calm = calm or argument == "--calm"
	Settings.set_reduce_flashes(calm)
	seed(658)
	await _open()
	for id in _foes:
		await _show_spots(id)
	Settings.set_reduce_flashes(false)
	await finish()


func _show_spots(id: String) -> void:
	await clear_enemies()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % _gun) as WeaponData))
	player.loadout.refill_all()
	_protect()
	await _stand()
	var foe := spawn_enemy("res://data/enemies/%s.tres" % id, _x / TILE + 9.0, _floor - (40.0 if load("res://data/enemies/%s.tres" % id).uses_gravity == false else 0.0))
	foe.health.setup(9999, 0.0)
	foe.facing = -1
	foe.health.damaged.connect(func(info: DamageInfo) -> void: print("SPOT %s hit bone=%s surface=%s frame=%d" % [id, info.bone, HitSurface.of(foe.hurtbox, info), Engine.get_process_frames()]))
	await get_tree().create_timer(0.1).timeout  # 先站好再定住，不然是攤開的零件
	foe.set_physics_process(false)
	_look(foe)
	var spots := ROBOT_SPOTS if foe.rig == null else (SPOTS if not HitSurface.gear(foe.data.rig_skin).is_empty() else PERSON_SPOTS)
	for spot in spots:
		_camera.global_position = _spot(foe, spot) + Vector2(-6.0, 0.0)
		await wait(0.6)
		print("SPOT %s %s frame=%d" % [id, spot, Engine.get_process_frames()])
		var from: Vector2 = FROM.get(spot, NEAR)
		WeaponSystem.fire(player.loadout.active_weapon(), _spot(foe, spot) + from, -from.normalized(), Combat.Team.PLAYER)
		await wait(2.6 if spot == &"gear" else 1.0)


func _spot(foe: Enemy, spot: StringName) -> Vector2:
	if spot != &"gear":
		return _aim_point(foe, spot)
	var item := HitSurface.gear(foe.data.rig_skin)
	var host := foe.rig.contact_surface(StringName(str(item.get("part", "pelvis"))))
	if item.is_empty() or host == null:
		return _aim_point(foe, &"hip")
	return BrokenGear.spot(host, item)
