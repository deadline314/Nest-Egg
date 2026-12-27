extends "res://tools/scenarios/combat_reel_scenario.gd"
## 打中敵人身上特定的東西（NE-610）：守衛的槍被打掉、狙擊手的瞄準鏡碎了、噴火兵的管線破了，各一小段。主角只用玩家的按鍵開槍。
## 用 --write-movie 錄（聲音一起寫進去），同時印出每件事發生在哪一格：
##   godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=part_reactions [--parts=grunt,sniper,flamer] [--zoom=3]

## 站幾格外、面向（1＝背對主角）、打哪裡、同伴站幾格外、反應開始後再錄幾秒、幾秒後開槍、等牠做什麼才開槍、要不要關燈（亮的地方看不出隱形）。
const SCENES := {
	"grunt": {"at": 9.0, "facing": -1, "hit": &"hand_front", "after": 4.3},
	"sniper": {"at": 13.0, "facing": -1, "hit": &"scope", "after": 4.6, "wait_for": &"sweep"},
	"flamer": {"at": 7.0, "facing": 1, "hit": &"tank", "friends": [10.5], "after": 3.7, "ready": 0.05},
	"elite_grunt": {"at": 10.0, "facing": -1, "hit": &"head", "after": 3.4},
	"shield_rusher": {"at": 9.0, "facing": -1, "hit": &"foot_front", "after": 2.4},
	"collector_shield": {"at": 9.0, "facing": -1, "hit": &"foot_front", "after": 2.4},
	"mortar": {"at": 11.0, "facing": -1, "hit": &"hip", "friends": [5.5], "after": 3.2},
	"heavy_gunner": {"at": 10.0, "facing": -1, "hit": &"hip", "after": 3.8},
	"collector_heavy": {"at": 10.0, "facing": -1, "hit": &"hip", "after": 3.8},
	"slasher": {"at": 11.0, "facing": -1, "hit": &"arm_front_lower", "after": 2.6},
	"sweeper": {"at": 6.0, "facing": 1, "hit": &"neck", "friends": [11.0], "after": 3.0, "ready": 0.05},
	"stalker": {"at": 9.0, "facing": -1, "hit": &"hip", "after": 5.0, "dark": true},
	"collector_caller": {"at": 10.0, "facing": -1, "hit": &"phone", "after": 3.0, "wait_for": &"call"},
	"drone": {"at": 9.0, "facing": -1, "hit": &"wing_near", "friends": [10.0], "after": 6.0, "up": 42.0},
	"reclaimer": {"at": 11.0, "facing": -1, "hit": &"head", "after": 4.4},
	"shaft_bat": {"at": 9.0, "facing": -1, "hit": &"wing_near", "after": 2.4, "up": 48.0},
	"searchlight_drone": {"at": 9.0, "facing": -1, "hit": &"thruster_near", "friends": [10.0], "after": 2.6, "up": 95.0},
	"rail_cannon": {"at": 9.0, "facing": -1, "hit": &"slider", "friends": [9.0], "after": 2.2, "up": 100.0},
	"turret": {"at": 8.0, "facing": -1, "hit": &"barrel", "friends": [12.0], "after": 3.4},
	"shock_hound": {"at": 5.0, "facing": 1, "hit": &"tail", "friends": [9.0], "after": 2.6, "ready": 0.05},
	"repair_drone": {"at": 9.0, "facing": -1, "hit": &"arm_near", "after": 2.6, "up": 60.0},
	"insulation_inspector": {"at": 9.0, "facing": -1, "hit": &"probe", "after": 2.8, "up": 70.0},
	"pump_inspector": {"at": 6.0, "facing": 1, "hit": &"body", "friends": [11.0], "after": 3.0, "ready": 0.05},
	"bomber": {"at": 9.0, "facing": -1, "hit": &"body", "after": 2.6},
	"swarm_bee": {"at": 8.0, "facing": -1, "hit": &"body", "after": 2.4, "up": 46.0},
	"mimic": {"at": 2.5, "facing": -1, "hit": &"open", "after": 3.0, "wait_for": &"exposed", "wait": 0.1},
	"wall_gecko": {"at": 8.0, "facing": -1, "hit": &"body", "after": 3.4, "up": 5.0, "life": 50},
	"wall_gecko_roof": {"at": 7.0, "facing": -1, "hit": &"body", "after": 4.0, "up": 78.0, "beam": 84.0, "ready": 0.9, "life": 50},
	"wall_gecko_dies": {"at": 7.0, "facing": -1, "hit": &"body", "after": 3.0, "up": 78.0, "beam": 84.0, "ready": 0.9, "life": 1},
	"buoy_worm": {"at": 8.0, "facing": -1, "hit": &"body", "friends": [9.0], "after": 2.6, "wait_for": &"swell", "wait": 0.0},
	"cloud_serpent": {"at": 6.0, "facing": -1, "hit": &"head", "after": 3.6, "wait_for": &"erupt", "wait": 0.1},
	"collector_brute": {"at": 9.0, "facing": -1, "hit": &"cash_pouch", "gang": {"collector_gunner": 11.5, "collector_brute": 13.5}, "after": 4.4, "ready": 0.05},
	"collector_gunner": {"at": 9.0, "facing": -1, "hit": &"neck_chain", "after": 2.6},
	"ch2_escort": {"at": 4.0, "facing": 1, "hit": &"brake", "friends": [9.5], "after": 4.2, "ready": 0.35},
	"escort_ram": {"id": "ch2_escort", "at": 11.0, "facing": -1, "hit": &"hand_front", "after": 9.0, "life": 50},
	"shield_throw": {"id": "shield_rusher", "at": 11.0, "facing": -1, "hit": &"chest", "after": 7.0, "life": 50, "worn": 3, "until": &"_shield_lost"},
	"collector_throw": {"id": "collector_shield", "at": 11.0, "facing": -1, "hit": &"chest", "after": 7.0, "life": 50, "worn": 3, "until": &"_shield_lost"},
	"pump_spray": {"id": "pump_inspector", "at": 9.0, "facing": -1, "hit": &"body", "friends": [2.6], "after": 9.0, "life": 50, "worn": 1, "until": &"_dry"},
	"probe_drag": {"id": "insulation_inspector", "at": 5.0, "facing": -1, "hit": &"probe", "after": 7.0, "up": 70.0, "life": 50, "pools": [3.5, 7.0], "friends": [7.4]},
	"pouch_leak": {"id": "collector_brute", "at": 9.0, "facing": -1, "hit": &"cash_pouch", "after": 9.0, "ready": 0.05, "life": 50},
	"ch2_bill_thrower": {"at": 9.0, "facing": -1, "hit": &"hand_front", "after": 3.4},
	"collector_kneel": {"id": "collector_brute", "at": 9.0, "facing": -1, "hit": &"cash_pouch", "after": 4.6, "ready": 0.05, "life": 50},
	"hound_hunt": {"id": "shock_hound", "at": 17.0, "facing": -1, "after": 1.0, "watch": 6.0, "life": 50, "retreat": true},
	"hound_dark": {"id": "shock_hound", "at": 17.0, "facing": -1, "after": 1.0, "watch": 3.6, "life": 50, "retreat": true, "dark": true},
	"escort_swing": {"id": "ch2_escort", "at": 4.5, "facing": -1, "after": 1.0, "watch": 3.2, "life": 50},
	"flamer_front": {"id": "flamer", "at": 7.0, "facing": -1, "hit": &"tank", "after": 1.0, "ready": 0.05, "life": 200, "stop": 2.4},
}
## watch：主角不開槍，看牠自己動幾秒；stop：開槍打幾秒就換下一段；retreat：牠蓄力時主角往後退，看得到牠落地。
## 沒有反應元件、用自己的狀態演的。
const OWN_STATES: Array[StringName] = [&"fall", &"flipped", &"beached"]
const LONGEST := 16.0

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
		if id.ends_with("_turns"):
			await _show_turning(id.trim_suffix("_turns"))
			continue
		await _show_part(id, SCENES[id] if SCENES.has(id) else _killed(id.trim_suffix("_dies")))
	await wait(0.3)
	await finish()


## <敵人>_turns：主角看不見地換到牠的另一邊，看牠怎麼轉過去（NE-659）。
func _show_turning(id: String) -> void:
	await clear_enemies()
	var scene: Dictionary = SCENES[id]
	var at := _x + float(scene["at"]) * TILE
	var foe := spawn_enemy("res://data/enemies/%s.tres" % id, at / TILE, _floor - float(scene.get("up", 0.0)))
	foe.health.setup(999, 0.0)
	print("PART %s_turns start frame=%d" % [id, Engine.get_process_frames()])
	player.visible = false
	for side: float in [-1.0, 1.0, -1.0, 1.0]:
		foe.global_position.x = at
		foe.lure_to(foe.global_position + Vector2(90.0 * side, 0.0), 0.6)
		player.global_position = Vector2(at + 90.0 * side, _floor)
		for i in 48:
			await get_tree().physics_frame
			foe.facing = int(side) if not foe.is_dying() else foe.facing
			if _zoom > 0.0:
				_look(foe)
	player.visible = true


## <敵人>_dies：一發打死，看牠怎麼倒（NE-659）。
func _killed(id: String) -> Dictionary:
	return (SCENES[id] as Dictionary).merged({"id": id, "life": 1, "after": 2.8, "friends": []}, true)


func _show_part(id: String, scene: Dictionary) -> void:
	await clear_enemies()
	Fx.marks().clear()
	for left_over in level.find_children("*", "HandCart", true, false):  # 上一段留下的推車會撞進下一段
		left_over.queue_free()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/pistol.tres") as WeaponData))
	player.loadout.refill_all()
	_protect()
	await _stand()
	if scene.has("beam"):
		_beam(_x + float(scene["at"]) * TILE, _floor - float(scene["beam"]))
	var foe := spawn_enemy("res://data/enemies/%s.tres" % str(scene.get("id", id)).trim_suffix("_roof").trim_suffix("_dies"), _x / TILE + float(scene["at"]), _floor - float(scene.get("up", 0.0)))
	foe.facing = int(scene["facing"])
	if scene.has("life"):
		foe.health.setup(int(scene["life"]), 0.0)
	if scene.has("worn"):  # 盾已經挨過幾下，不用從頭打
		foe.restore_habit(int(scene["worn"]))
	if foe.facing > 0:  # 他正盯著前面的聲音，主角在他背後
		foe.lure_to(foe.global_position + Vector2(90.0, 0.0), 1.5)
	for at: float in scene.get("friends", []):
		spawn_enemy("res://data/enemies/grunt.tres", _x / TILE + at, _floor).facing = -1
	var gang: Dictionary = scene.get("gang", {})
	for id_near: String in gang:
		spawn_enemy("res://data/enemies/%s.tres" % id_near, _x / TILE + float(gang[id_near]), _floor).facing = -1
	for at: float in scene.get("pools", []):
		SpilledWater.spill(level, Vector2(_x + at * TILE, _floor), 38.0, 60.0, 1, 3)
	foe.health.damaged.connect(func(info: DamageInfo) -> void: print("PART %s hit bone=%s amount=%d left=%d" % [id, info.bone, info.amount, foe.health.current]))
	print("PART %s start frame=%d" % [id, Engine.get_process_frames()])
	if scene.has("dark"):
		_lights_out()
	var clock := 0.0
	var left := float(scene["after"])
	var phase := &""
	var broken := false
	while clock < LONGEST and left > 0.0 and is_instance_valid(foe):
		await get_tree().physics_frame
		if not is_instance_valid(foe):
			break
		clock += get_physics_process_delta_time()
		get_tree().call_group(SupplyDrops.GROUP, &"queue_free")
		if _zoom > 0.0:
			_look(foe)
		var now: StringName = foe.reaction._phase if foe.reaction != null else foe.fsm.current
		if now != phase:
			phase = now
			print("PART %s t=%.2f frame=%d %s weapon=%s x=%.0f" % [id, clock, Engine.get_process_frames(), now, foe.held_weapon, foe.global_position.x])
		if scene.has("until"):
			broken = broken or foe.get(scene["until"]) == true
		else:
			broken = broken or foe.is_dying() or foe.reaction != null or now in OWN_STATES or foe.get(&"sac_burst") == true or foe.get(&"cloak_torn") == true
		if scene.has("retreat"):
			_hold(&"move_left", foe.fsm.is_in(&"growl") or foe.fsm.is_in(&"pounce"))
		if clock > float(scene.get("watch", scene.get("stop", INF))):
			break
		if broken or scene.has("watch"):
			left -= get_physics_process_delta_time() if broken else 0.0
			_hold(&"shoot", false)
			continue
		var target := _aim_point(foe, scene["hit"])
		var to := target - player.aim_origin()
		AimInput._last_stick_dir = to.normalized()
		var ready := clock > float(scene.get("ready", 0.55)) and (not scene.has("wait_for") or foe.fsm.is_in(scene["wait_for"]) and foe.fsm.time_in_state > float(scene.get("wait", 0.7)))
		_hold(&"shoot", ready and fmod(clock, 0.3) < 0.1)
	_release()


## 給會倒掛的敵人抓的一根鋼樑（底邊在 y）。
func _beam(x: float, y: float) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Layers.SOLID
	body.position = Vector2(x, y - 8.0)
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(150.0, 16.0)
	shape.shape = box
	body.add_child(shape)
	for row: Array in [[-8.0, 3.0, "39424a"], [-5.0, 9.0, "20262c"], [4.0, 4.0, "465059"]]:
		var plate := Polygon2D.new()
		plate.polygon = PackedVector2Array([Vector2(-75, row[0]), Vector2(75, row[0]), Vector2(75, row[0] + row[1]), Vector2(-75, row[0] + row[1])])
		plate.color = Color(row[2])
		body.add_child(plate)
	level.add_child(body)


func _aim_point(foe: Enemy, part: StringName) -> Vector2:
	if part in [&"scope", &"phone"]:
		return foe.weapon_part_point(part) if foe.weapon_part_point(part).is_finite() else foe._center()
	if part == &"tank":
		return (foe as Flamer).tank.world_center()
	if part == &"brake":
		var cart: HandCart = foe.get(&"cart")
		return cart.brake_point() if cart != null and not cart.rolling else foe._center()
	if foe.rig != null and foe.rig.contact_part(part) != null:
		var worn := foe.rig.contact_part(part)
		return worn.to_global(worn.get_rect().get_center())
	var joint := foe.anchor_node(part)
	if joint == null:
		return foe._center()
	for art in joint.get_children():  # 瞄那張圖的中間，不是它轉動的關節
		if art is Sprite2D and art.visible:
			return art.to_global(art.get_rect().get_center())
	return joint.global_position


func _look(foe: Enemy) -> void:
	if _camera == null:
		_camera = Camera2D.new()
		level.add_child(_camera)
		_camera.make_current()
	_camera.zoom = Vector2.ONE * _zoom
	_camera.global_position = Vector2(foe.global_position.x, minf(_floor - 40.0, foe.global_position.y + 10.0))
	_camera.reset_smoothing()


## 把燈全關掉、留一點環境光：看得見牆，但沒有燈照得到牠。燈先退出群組，不然光源預算會再打開。只給排在最後面的敵人用，不開回來。
func _lights_out() -> void:
	for group: StringName in [LightKit.SCENE_LIGHTS, LightKit.AIMED_LIGHTS]:
		for light: PointLight2D in get_tree().get_nodes_in_group(group):
			light.remove_from_group(group)
			light.hide()
	for controller: LightingController in get_tree().root.find_children("*", "LightingController", true, false):
		controller.process_mode = Node.PROCESS_MODE_DISABLED
	for ambient: CanvasModulate in get_tree().root.find_children("*", "CanvasModulate", true, false):
		ambient.color = Color(0.2, 0.22, 0.26)
