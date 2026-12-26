extends "res://tools/scenarios/combat_reel_scenario.gd"
## 打中不同敵人噴出什麼（NE-691）：人、護甲、機器、動物各先開三槍、再砍一輪，最後關掉設定裡的血再打一次人。敵人站著不出招，主角只用玩家的按鍵。
##   godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=spatter [--only=human,armor,machine,animal,limb,crowd,off] [--zoom=3]

const TARGETS := {
	"human": {"foes": {"collector_caller": 5.0}},
	"armor": {"foes": {"grunt": 5.0}, "life": 10},
	"machine": {"foes": {"shock_hound": 5.0}},
	"animal": {"foes": {"wall_gecko": 5.0}},
	"limb": {"foes": {"slasher": 5.0}},
	"crowd": {"foes": {"collector_caller": 4.0, "grunt": 4.6, "ch2_bill_thrower": 5.2, "sweeper": 5.8, "shock_hound": 6.6}, "weapon": "spread"},
	"off": {"foes": {"collector_caller": 5.0}, "blood": false},
}
const SHOTS := 1.1
const SLASHES := 1.9

var _wanted: PackedStringArray = ["human", "armor", "machine", "animal", "off"]
var _zoom := 3.0
var _camera: Camera2D


func run() -> void:
	_place = "../../tools/dev_jump/heavy_shot_level:43:18"
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			_wanted = argument.trim_prefix("--only=").split(",", false)
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
	seed(691)
	await _open()
	_camera = Camera2D.new()
	level.add_child(_camera)
	for id in _wanted:
		await _show(id, TARGETS[id])
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", true)
	_release()
	await wait(0.4)
	await finish()


func _show(id: String, target: Dictionary) -> void:
	await clear_enemies()
	Settings.set_value(Settings.DISPLAY_SECTION, "blood", target.get("blood", true))
	_protect()
	await _stand()
	var foes: Array[Enemy] = []
	for enemy_id: String in target["foes"]:
		var foe := spawn_enemy("res://data/enemies/%s.tres" % enemy_id, _x / TILE + float(target["foes"][enemy_id]), _floor)
		foe.facing = -1
		foe.health.setup(int(target.get("life", 60)), 0.0)
		foes.append(foe)
	print("SPATTER %s frame=%d" % [id, Engine.get_process_frames()])
	for weapon: String in [target.get("weapon", "pistol"), "melee/melee_blade"]:
		player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % weapon) as WeaponData))
		player.loadout.refill_all()
		var melee := weapon.begins_with("melee")
		var clock := 0.0
		while clock < (SLASHES if melee else SHOTS):
			await get_tree().physics_frame
			clock += get_physics_process_delta_time()
			var foe := _nearest(foes)
			if foe == null:
				_release()
				continue
			for each in foes:
				if is_instance_valid(each) and not each.is_dying():
					each.hush_for(0.5)
			_camera.make_current()
			_camera.zoom = Vector2.ONE * _zoom
			_camera.global_position = Vector2(player.global_position.x + 44.0, _floor - 34.0)
			_camera.reset_smoothing()
			_act(foe, 34.0 if melee else 70.0, melee, clock, clock > 0.25)
	_release()
