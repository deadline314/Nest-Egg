extends "res://tools/scenarios/combat_reel_scenario.gd"
## 步槍「拆件」與軌道槍「穿牆」（NE-648），在試玩場地裡真的按鍵打。用引擎的 --write-movie 錄：
##   --scenario=gun_moves --move=rifle|rail [--view=1.7] [--shift=往右移幾像素] [--low]
## 每一段開頭印「MOVE 名稱 frame=」；每段結束印有沒有打成，沒有就算失敗。

const PLACE := "../../tools/dev_jump/gun_moves_level:%d:20"
const RIFLE_COLUMN := 12
const RAIL_COLUMN := 57
const BODY := "-"  ## 不指定部位：瞄身體

var _move := "rifle"
var _view := 1.7
var _shift := 0.0
var _camera: Camera2D


func run() -> void:
	Settings.set_light_quality(LightQuality.Tier.HIGH)
	_read_arguments()
	for argument in OS.get_cmdline_user_args():
		match argument.get_slice("=", 0):
			"--move": _move = argument.get_slice("=", 1)
			"--view": _view = float(argument.get_slice("=", 1))
			"--shift": _shift = float(argument.get_slice("=", 1))
	seed(648)
	Enemy.activation_culling_enabled = false  # 無畫面試走時敵人永遠算在畫面外
	_place = PLACE % (RIFLE_COLUMN if _move == "rifle" else RAIL_COLUMN)
	await _open()
	level.child_entered_tree.connect(_hide_prompt)
	_protect()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s.tres" % ("rifle" if _move == "rifle" else "railgun")) as WeaponData))
	_camera = Camera2D.new()
	level.add_child(_camera)
	_camera.zoom = Vector2.ONE * _view
	_camera.make_current()
	if _move == "rifle":
		await _take_apart("grunt", 10.0, "hand_front")
		await _take_apart("sniper", 12.0, "")
		await _take_apart("flamer", 9.0, "tank")
	else:
		await _through(RAIL_COLUMN, 75.0, "grunt", true)
		await _through(72, 90.0, "sniper", true)
		await _through(88, 102.0, "grunt", false)
	_release()
	Settings.set_light_quality(LightQuality.DEFAULT_TIER)
	await finish()


func _setup(column: float, foe_column: float, id: String) -> Enemy:
	await clear_enemies()
	Fx.marks().clear()
	_x = (column + 0.5) * TILE
	await _stand()
	player.loadout.refill_all()
	player.charged._ready_at.clear()
	var foe := spawn_enemy("res://data/enemies/%s.tres" % id, foe_column, _floor)
	foe.health.setup(40, 0.0)
	foe.facing = -1
	_camera.global_position = Vector2((_x + foe_column * TILE) * 0.5 + _shift, _floor - 44.0)
	_camera.reset_smoothing()
	return foe


## 點一下，馬上再按住，瞄著那個東西，放開。
func _take_apart(id: String, gap: float, bone: String) -> void:
	var foe := await _setup(RIFLE_COLUMN, RIFLE_COLUMN + gap, id)
	print("MOVE %s frame=%d" % [id, Engine.get_process_frames()])
	await _aim(foe, BODY, 0.35)
	foe.set_physics_process(false)  # 蓄力時先不還手，才看得清楚這一招
	_hold(&"shoot", true)
	await _aim(foe, BODY, 0.05)
	_hold(&"shoot", false)
	await _aim(foe, BODY, 0.08)
	_hold(&"shoot", true)
	await _aim(foe, BODY, 0.1)  # 普通子彈先打身體，那個部位留給重招
	await _aim(foe, bone, 0.75)
	var before := foe.reaction
	print("MOVE %s charge=%.2f mag=%d aim=%s" % [id, player.charged.progress(), player.loadout.mag_in(player.loadout.active_slot), player.aim_dir])
	_hold(&"shoot", false)
	await wait(0.25)  # 打中之後才讓他動
	foe.set_physics_process(true)
	await wait(1.65)
	_report(id, foe.reaction != null and before == null)


func _through(column: float, foe_column: float, id: String, opens: bool) -> void:
	var foe := await _setup(column, foe_column, id)
	await wait(0.1)  # 先擺好姿勢
	foe.set_physics_process(false)  # 站在牆後不動，等著被打
	print("MOVE wall_%d frame=%d" % [int(column), Engine.get_process_frames()])
	await wait(0.3)
	_hold(&"shoot", true)
	await wait(1.75)
	print("MOVE wall_%d charge=%.2f mag=%d heat=%.2f" % [int(column), player.charged.progress(), player.loadout.mag_in(player.loadout.active_slot), Fx.wall_bore().heat()])
	_hold(&"shoot", false)
	foe.set_physics_process(true)
	await wait(1.5)
	_report("wall_%d" % int(column), (foe.health.current < 40) == opens)


func _aim(foe: Enemy, bone: String, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
		AimInput._last_stick_dir = (_mark(foe, bone) - player.muzzle_position()).normalized()


func _mark(foe: Enemy, bone: String) -> Vector2:
	if bone == "tank" and foe is Flamer and (foe as Flamer).has_tank():
		return (foe as Flamer).tank.world_center()
	if bone == "" and foe.weapon_part_point(&"scope").is_finite():
		return foe.weapon_part_point(&"scope")
	for part in foe.hurtbox.outline._parts:
		if part.bone.begins_with(bone):
			var box := Rect2(part.world()[0][0], Vector2.ZERO)
			for point: Vector2 in part.world()[0]:
				box = box.expand(point)
			return box.get_center()
	return foe.global_position + Vector2(0.0, -30.0)


func _report(name_of: String, ok: bool) -> void:
	print("MOVE %s %s mag=%d" % [name_of, "OK" if ok else "MISSED", player.loadout.mag_in(player.loadout.active_slot)])
	if not ok:
		failures += 1
