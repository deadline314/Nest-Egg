extends "res://tools/scenarios/part_reactions_scenario.gd"
## 貼身：每種人形敵人挨三刀（NE-676），或她貼到長槍前面（NE-678）。主角只用玩家的按鍵。每件事發生在哪一格會印出來（UPCLOSE）。
## 用 --write-movie 錄（聲音一起寫進去）：
##   godot --path . --fixed-fps 30 --write-movie <檔案>.avi res://tools/screenshot.tscn -- --out=<資料夾> --scenario=up_close --enemies=grunt,sniper [--plan=cut|stand|guard] [--weapon=melee_dagger] [--no-sparks] [--zoom=3]
## cut：站在他面前砍三刀；stand：貼著站著不動；guard：貼著，槍身推過來的時候格擋。--no-sparks：火花、碎片不畫。

const NEAR := {"cut": 24.0, "stand": 26.0, "guard": 26.0}
const SETTLE := {"cut": 1.0, "stand": 1.6, "guard": 1.6}   ## 先看他照常開槍幾秒（站遠一點），再走過去
const CUTS := 3
const CUT_EVERY := 0.62
const STAND := 5.5

var _plan := "cut"
var _weapon := "melee_dagger"
var _foes: PackedStringArray = ["grunt"]


func run() -> void:
	_place = "../../tools/dev_jump/heavy_shot_level:43:18"
	_read_arguments()
	_zoom = 3.0
	var sparks := true
	for argument in OS.get_cmdline_user_args():
		var value := argument.get_slice("=", 1)
		match argument.get_slice("=", 0):
			"--enemies": _foes = value.split(",", false)
			"--plan": _plan = value
			"--weapon": _weapon = value
			"--zoom": _zoom = float(value)
			"--no-sparks": sparks = false
	seed(676)
	await _open()
	if Fx._container != null:
		Fx._container.visible = sparks
	for id in _foes:
		await _face(id)
	await wait(0.3)
	await finish()


func _face(id: String) -> void:
	await clear_enemies()
	Fx.marks().clear()
	var melee := _weapon.begins_with("melee_")
	player.loadout.select(player.loadout.equip(load("res://data/weapons/%s%s.tres" % ["melee/" if melee else "", _weapon]) as WeaponData))
	player.loadout.refill_all()
	_protect()
	await _stand()
	var foe := spawn_enemy("res://data/enemies/%s.tres" % id, _x / TILE + 5.0, _floor)
	foe.facing = -1
	foe.health.setup(500, 0.0)
	foe.health.damaged.connect(func(info: DamageInfo) -> void: print("UPCLOSE %s hit frame=%d impact=%.1f" % [id, Engine.get_process_frames(), info.get_impact()]))
	foe.hurtbox.hit_blocked.connect(func(_info: DamageInfo) -> void: print("UPCLOSE %s blocked frame=%d" % [id, Engine.get_process_frames()]))
	print("UPCLOSE %s start frame=%d" % [id, Engine.get_process_frames()])
	var phase := &""
	var clock := 0.0
	var close := -1.0
	var length: float = STAND if _plan != "cut" else CUTS * CUT_EVERY + 1.1
	while close < length:
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
		_look(foe)
		get_tree().call_group(SupplyDrops.GROUP, &"queue_free")
		var now: StringName = foe.reaction._phase if foe.reaction != null else foe.fsm.current
		if now != phase:
			phase = now
			print("UPCLOSE %s t=%.2f frame=%d %s gap=%.0f stun=%.2f" % [id, clock, Engine.get_process_frames(), now, absf(foe.global_position.x - player.global_position.x), foe._stun_left])
		var to := foe.global_position.x - player.global_position.x
		AimInput._last_stick_dir = Vector2(signf(to), 0.0)
		var walk := clock > float(SETTLE[_plan]) and absf(to) > float(NEAR[_plan]) and (close < 0.0 or _plan == "cut")
		_hold(&"move_right" if to > 0.0 else &"move_left", walk)
		_hold(&"move_left" if to > 0.0 else &"move_right", false)
		if close < 0.0:
			if clock > float(SETTLE[_plan]) and not walk:
				close = 0.0
			elif clock > 8.0:
				print("UPCLOSE %s never got close" % id)
				break
			continue
		close += get_physics_process_delta_time()
		_hold(&"melee", _plan == "cut" and close < CUTS * CUT_EVERY and fmod(close, CUT_EVERY) < 0.08)
		_hold(&"block", _plan == "guard" and now == &"push" or _plan == "guard" and Input.is_action_pressed(&"block") and foe._stun_left > 1.0)
	_release()
	_hold(&"block", false)
