extends "res://tools/scenarios/combat_reel_scenario.gd"
## 打中敵人身上特定的東西（NE-610）：守衛的槍被打掉、狙擊手的瞄準鏡碎了、噴火兵的管線破了，各一小段。主角只用玩家的按鍵開槍。
## 用 --write-movie 錄（聲音一起寫進去），同時印出每件事發生在哪一格：
##   godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=part_reactions [--parts=grunt,sniper,flamer] [--zoom=3]

## 站幾格外、面向（1＝背對主角）、打哪裡、同伴站幾格外、反應開始後再錄幾秒、幾秒後開槍、等牠做什麼才開槍。
const SCENES := {
	"grunt": {"at": 9.0, "facing": -1, "hit": &"hand_front", "after": 4.3},
	"sniper": {"at": 13.0, "facing": -1, "hit": &"scope", "after": 4.6, "wait_for": &"sweep"},
	"flamer": {"at": 7.0, "facing": 1, "hit": &"tank", "friends": [10.5], "after": 3.7, "ready": 0.05},
}
const LONGEST := 8.0

var _wanted: PackedStringArray = ["grunt", "sniper", "flamer"]
var _zoom := 0.0
var _camera: Camera2D


func run() -> void:
	_place = "../../tools/dev_jump/heavy_shot_level:43:18"
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--parts="):
			_wanted = argument.trim_prefix("--parts=").split(",", false)
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
	seed(610)
	await _open()
	for id in _wanted:
		await _show_part(id, SCENES[id])
	await wait(0.3)
	await finish()


func _show_part(id: String, scene: Dictionary) -> void:
	await clear_enemies()
	Fx.marks().clear()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/pistol.tres") as WeaponData))
	player.loadout.refill_all()
	_protect()
	await _stand()
	var foe := spawn_enemy("res://data/enemies/%s.tres" % id, _x / TILE + float(scene["at"]), _floor)
	foe.facing = int(scene["facing"])
	if foe.facing > 0:  # 他正盯著前面的聲音，主角在他背後
		foe.lure_to(foe.global_position + Vector2(90.0, 0.0), 1.5)
	for at: float in scene.get("friends", []):
		spawn_enemy("res://data/enemies/grunt.tres", _x / TILE + at, _floor).facing = -1
	foe.health.damaged.connect(func(info: DamageInfo) -> void: print("PART %s hit bone=%s amount=%d left=%d" % [id, info.bone, info.amount, foe.health.current]))
	print("PART %s start frame=%d" % [id, Engine.get_process_frames()])
	var clock := 0.0
	var left := float(scene["after"])
	var phase := &""
	var broken := false
	while clock < LONGEST and left > 0.0 and is_instance_valid(foe) and not foe.is_dying():
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
		get_tree().call_group(SupplyDrops.GROUP, &"queue_free")
		if _zoom > 0.0:
			_look(foe)
		var now: StringName = foe.reaction._phase if foe.reaction != null else foe.fsm.current
		if now != phase:
			phase = now
			print("PART %s t=%.2f frame=%d %s weapon=%s x=%.0f" % [id, clock, Engine.get_process_frames(), now, foe.held_weapon, foe.global_position.x])
		broken = broken or foe.reaction != null
		if broken:
			left -= get_physics_process_delta_time()
			_hold(&"shoot", false)
			continue
		var target := _aim_point(foe, scene["hit"])
		var to := target - player.aim_origin()
		AimInput._last_stick_dir = to.normalized()
		var ready := clock > float(scene.get("ready", 0.55)) and (not scene.has("wait_for") or foe.fsm.is_in(scene["wait_for"]) and foe.fsm.time_in_state > 0.7)
		_hold(&"shoot", ready and fmod(clock, 0.3) < 0.1)
	_release()


func _aim_point(foe: Enemy, part: StringName) -> Vector2:
	if part == &"scope":
		return foe.weapon_part_point(part) if foe.weapon_part_point(part).is_finite() else foe._center()
	if part == &"tank":
		return (foe as Flamer).tank.world_center()
	return foe.rig.bone(part).global_position


func _look(foe: Enemy) -> void:
	if _camera == null:
		_camera = Camera2D.new()
		level.add_child(_camera)
		_camera.make_current()
	_camera.zoom = Vector2.ONE * _zoom
	_camera.global_position = Vector2(foe.global_position.x, _floor - 40.0)
	_camera.reset_smoothing()
