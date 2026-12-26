extends "res://tools/melee_motion_trace.gd"
## 近戰連段的逐格圖（NE-653），不用顯示卡：在真的遊戲裡按一整套連段，每個物理影格把零件位置寫成 json，
## 再用 python tools/melee_key_poses.py 畫成彩色與剪影兩張。
##   <godot> --headless --path . res://tools/melee_combo_frames.tscn -- --weapon=maul --out=<零件 json> [--every=2] [--cols=12] [--foe=<離幾像素>] [--watch=<秒>]
##   --profile=<招式組>：同一把武器換一組招式（重鑄後的樣子，NE-655）
##   --guard：改拍格擋（NE-654）：按住 → 挨一下 → 放開 → 完美格擋 → 放開，按鍵是真的，打過來的那一下由工具送出
##   --watch：招式或姿勢資料一改就重做一次，閒置這麼多秒才結束
## 每次重做時也把連段的每一招單獨量一遍（MeleeMotionChecks，和測試同一套），印 MELEE_TRACE 與不合格的項目。
## 另外印出每一格：招式、進度、腳有沒有踩著滑、錘頭離地多高（COMBO …）。

const POSES := "res://art/rigs/action_poses.json"
const PRESS_EARLY := 0.12
## 格擋的劇本：[第幾格, 做什麼]。hit 是面前的敵人打過來的一下。
const GUARD_STEPS := [[4, &"down"], [44, &"hit"], [84, &"up"], [120, &"down"], [125, &"hit"], [175, &"up"]]
## 只能按一下的格擋（鞭子）：甩空 → 捲住子彈 → 捲住打過來的人。
const SHOT := "res://data/projectiles/grunt_shot.tres"
const TAP_STEPS := [[4, &"down"], [30, &"up"], [58, &"shot"], [72, &"down"], [90, &"up"], [140, &"down"], [145, &"hit"], [170, &"up"]]
const GUARD_TICKS := 200

var _keys := preload("res://tools/melee_key_poses.gd").new()


func _ready() -> void:
	var args := {"--weapon": "maul", "--every": "2", "--cols": "12", "--watch": "0"}
	for argument in OS.get_cmdline_user_args():
		args[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
	_watch.call_deferred(args)


func _watch(args: Dictionary) -> void:
	Story.auto_skip = true
	Enemy.activation_culling_enabled = false  # 沒有畫面時敵人會休眠，休眠就打不到
	Engine.max_physics_steps_per_frame = 1
	var weapon := load("res://data/weapons/melee/melee_%s.tres" % args["--weapon"]) as WeaponData
	if args.has("--profile"):
		weapon = weapon.duplicate() as WeaponData
		weapon.melee_profile = str(args["--profile"])
	var set_path := "res://data/melee/%s.json" % weapon.melee_profile
	var idle := 0.0
	var seen := -1
	while true:
		var stamp := FileAccess.get_modified_time(set_path) + FileAccess.get_modified_time(POSES)
		if stamp != seen:
			seen = stamp
			idle = 0.0
			for path in [set_path, POSES]:
				ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
			RigLibrary.clear_cache()
			MeleeData.reload()
			await _record(weapon, args)
			for enemy in get_tree().get_nodes_in_group(&"enemies"):
				enemy.queue_free()
			if args.has("--guard"):
				print("measured")
				continue
			var set := MeleeData.set_of(weapon)
			var dump := {}
			for id: Variant in set.combo():
				var row := await _trace(weapon, set, str(id))
				dump[id] = row["frames"]
				print("MELEE_TRACE ", JSON.stringify(row["summary"]))
			var file := FileAccess.open(str(args["--out"]).get_basename() + "-trace.json", FileAccess.WRITE)
			file.store_string(JSON.stringify(dump))
			file.close()
			print("measured")
		await get_tree().create_timer(0.3).timeout
		idle += 0.3
		if idle >= float(args["--watch"]):
			break
	_keys.free()
	await finish()
	await AudioRelease.settle(get_tree())
	get_tree().quit()


func _record(weapon: WeaponData, args: Dictionary) -> void:
	await open_arena("", 12.0, NewEnemiesSuite.arena_data())
	player.loadout.reset(weapon)
	player.facing = 1
	player.aim_dir = Vector2.RIGHT
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	player.melee.commands.set_script(preload("res://tests/helpers/melee_physics_clock.gd"))
	player.melee.commands.player = player
	var foe: Enemy
	if args.has("--foe"):
		var enemy := spawn_enemy("res://data/enemies/grunt.tres", 12.0 + float(args["--foe"]) / 16.0)
		enemy.data = enemy.data.duplicate()
		enemy.data.detect_range = 0.0
		enemy.data.move_speed = 0.001 if args.has("--guard") else 0.0  # 不會走路的東西頂不飛
		enemy.health.setup(999, 0.0)
		foe = enemy
		if args.has("--guard"):
			foe.stun(99.0)  # 站著不動，打過來的那幾下由劇本決定
	await settle(60)
	var origin := player.global_position
	var frames: Array = []
	var presses := 0
	var last_feet := [Vector2.INF, Vector2.INF]
	for tick in 400:
		var melee := player.melee
		var steps := melee.set_in_use.combo().size()
		# 可以接的前一刻就按下一下，和玩的時候一樣靠緩衝接上
		if args.has("--guard"):
			_guard_step(tick, foe)
		elif presses < steps and (presses == 0 or (melee.phase == MeleeModule.Phase.RECOVERY and melee.index == presses - 1 and melee.time >= float(melee.attack["cancel_after" if melee.landed else "recovery"]) - PRESS_EARLY)):
			presses += 1
			_press()
		await get_tree().physics_frame
		await get_tree().process_frame
		var flow: MeleeFlow = player._visual._flow
		var rig := player._visual.rig
		var name := "%s %.2f" % [str(flow.move.get("pose", "")).get_slice("_", 2), flow.progress]
		var feet: Array = []
		for i in 2:
			var foot := StanceAudit.sole_points(rig, [&"foot_front", &"foot_back"][i])
			var low := -INF
			for point in foot:
				low = maxf(low, (rig.global_transform * point).y)
			feet.append(Vector2(rig.bone([&"foot_front", &"foot_back"][i]).global_position.x, origin.y - low))
		var tip := player._visual.melee_held().drawn_tip()
		print("COMBO %d %s phase=%d x=%.1f feet=%s tip=%s spin=%.2f%s" % [tick, name, melee.phase, player.global_position.x - origin.x,
				feet.map(func(v: Vector2) -> String: return "%.1f/%.1f" % [v.x - origin.x, v.y]), (tip - origin).snappedf(0.1), flow.spin.y, (" HIT" if melee.landed else "") + (" foe=%s hp=%d" % [foe.global_position - origin, foe.health.current] if is_instance_valid(foe) else "")])
		if tick % int(args["--every"]) == 0:
			frames.append({"name": "%d %s" % [tick, name], "x": -origin.x, "y": -origin.y, "parts": _keys._parts(rig), "whip": _whip_points(), "dots": _shots()})
		if tick >= GUARD_TICKS and args.has("--guard") or presses >= steps and not melee.is_active() and tick > 30:
			break
	var rows: Array = []
	var cols := int(args["--cols"])
	for i in range(0, frames.size(), cols):
		rows.append(frames.slice(i, i + cols))
	var file := FileAccess.open(str(args["--out"]) + ".tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(rows))
	file.close()
	DirAccess.rename_absolute(str(args["--out"]) + ".tmp", str(args["--out"]))
	print("saved ", args["--out"])


func _guard_step(tick: int, foe: Enemy) -> void:
	for step: Array in TAP_STEPS if player.melee.guard_move().has("tap") else GUARD_STEPS:
		if step[0] != tick:
			continue
		if step[1] == &"shot":
			var spec := load(SHOT) as ProjectileSpec
			ProjectilePool.spawn(spec, player.global_position + Vector2(110.0, -30.0), Vector2.LEFT, Combat.Team.ENEMY)
		elif step[1] == &"hit":
			var info := DamageInfo.create(1, Combat.Team.ENEMY, &"guard_film", Vector2(-120.0, 0.0))
			info.attacker = weakref(foe)
			info.origin = foe.global_position + Vector2(0.0, -24.0)
			player.hurtbox.receive(info)
		else:
			_send(&"block", step[1] == &"down")


func _whip_points() -> Array:
	var whip := player._visual.melee_held().whip()
	if whip == null or not whip.is_laid():
		return []
	return range(SoftWhip.NODES).map(func(i: int) -> Array: return [whip.node(i).x, whip.node(i).y])


func _shots() -> Array:
	return ProjectilePool.container().get_children().filter(func(node: Node) -> bool: return node is Projectile and node.active).map(
			func(node: Node2D) -> Array: return [node.global_position.x, node.global_position.y])


func _press() -> void:
	for pressed: bool in [true, false]:
		_send(&"melee", pressed)


func _send(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
