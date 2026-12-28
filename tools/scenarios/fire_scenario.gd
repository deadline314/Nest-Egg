extends "res://tools/scenarios/combat_reel_scenario.gd"
## 火（NE-601）：噴到人、噴到牆、油桶引信到爆炸後的油火，同一個地方連續拍。給人看的用引擎的 --write-movie 錄：
##   --scenario=fire [--style=puffs|tongues] [--beats=body,wall,barrel,launcher,bosses,lineup] [--view=2.4] [--low|--medium] [--reduce-flashes] [--place=關卡檔:牆的欄:列]
##   --cost：不拍，量兩把噴火槍加身上、地上的火每格花多少（處理器、顯示卡，開關輪流相減）。

## 倒下時身上會爆的頭目；棘倒下沒有爆炸，看門狗另外有飛彈。
const BOSSES: PackedStringArray = ["warden", "reclaimer", "watchdog", "janus", "yong", "atropos", "custodian"]

var _beats: PackedStringArray = ["body", "wall", "barrel"]
var _view := 2.4
var _cost := false
var _camera: Camera2D


func run() -> void:
	_place = "ch1_street:119:48"
	_read_arguments()
	if not "--low" in OS.get_cmdline_user_args():  # 上一次的畫質會留在設定檔裡
		Settings.set_light_quality(LightQuality.Tier.MEDIUM if "--medium" in OS.get_cmdline_user_args() else LightQuality.Tier.HIGH)
	for argument in OS.get_cmdline_user_args():
		match argument.get_slice("=", 0):
			"--style": FireFx.style = StringName(argument.get_slice("=", 1))
			"--beats": _beats = argument.get_slice("=", 1).split(",", false)
			"--view": _view = float(argument.get_slice("=", 1))
			"--cost": _cost = true
	seed(601)
	var wall := int(_place.get_slice(":", 1))
	_place = "%s:%d:%s" % [_place.get_slice(":", 0), wall + 4, _place.get_slice(":", 2)]  # 主角站在牆前四格
	await _open()
	for actor in get_tree().get_nodes_in_group(NpcActor.GROUP):
		actor.queue_free()
	level.child_entered_tree.connect(_hide_prompt)
	for prompt: Node in find_children("*", "WorldPrompt", true, false):
		_hide_prompt(prompt)
	player.loadout.select(player.loadout.equip(load("res://data/weapons/rifle.tres") as WeaponData))
	_protect()
	_camera = Camera2D.new()
	level.add_child(_camera)
	_camera.zoom = Vector2.ONE * (1.0 if _cost else _view)
	_camera.make_current()
	if _cost:
		await _measure()
	else:
		for beat in _beats:
			await call("_beat_" + beat)
	_release()
	await finish()


func _look(x: float) -> void:
	_camera.global_position = Vector2(x, _floor - 34.0)
	_camera.reset_smoothing()


func _flamer(gap: float) -> Flamer:
	var foe := spawn_enemy("res://data/enemies/flamer.tres", _x / TILE + gap, _floor) as Flamer
	foe.health.setup(999, 0.0)
	foe.facing = -1
	return foe


## 點火、噴到人、收火；她往後走，身上的火跟著斜。
func _beat_body() -> void:
	await clear_enemies()
	await _stand()
	var foe := _flamer(6.4)
	_look(_x + 46.0)
	var clock := 0.0
	var state := &""
	while clock < 5.0:
		await get_tree().physics_frame
		clock += get_physics_process_delta_time()
		AimInput._last_stick_dir = Vector2.RIGHT
		if foe.fsm.current != state:
			state = foe.fsm.current
			_mark("body " + state)
		_hold(&"move_left", state == &"recover" and foe.fsm.time_in_state > 0.25 and foe.fsm.time_in_state < 0.6)
		if state == &"patrol" and clock > 2.0:
			foe._cooldown = 9.0
	foe.queue_free()


## 對著牆噴：主角先移到畫面外的上方，火往上下兩側攤開再捲回來。
func _beat_wall() -> void:
	await clear_enemies()
	var foe := _flamer(0.4)
	player.teleport_to(Vector2(_x - 2.0 * TILE, _floor - 170.0))
	player.set_physics_process(false)
	_look(_x - 20.0)
	foe._cooldown = 9.0
	await wait(0.3)
	foe.data = foe.data.duplicate()
	foe.data.ability_speed = 0.0
	foe.fsm.transition(&"ignite")
	_mark("wall")
	await wait(3.1)
	player.set_physics_process(true)
	foe.queue_free()


## 油桶被打壞：引信、爆炸、地上的油火慢慢熄。
func _beat_barrel() -> void:
	await clear_enemies()
	await _stand()
	var barrel := Throwable.new()
	barrel.configure(load("res://data/throwables/fuel_barrel.tres") as ThrowableData)
	level.add_child(barrel)
	barrel.global_position = Vector2(_x + 6.0 * TILE, _floor)
	_look(_x + 58.0)
	await wait(0.4)
	barrel._fuse_left = barrel.data.fuse
	_mark("barrel")
	await wait(barrel.data.fuse + 3.0)


## 榴彈：用真的射擊鍵打一發，拍出膛、拖煙、爆炸到煙散。
func _beat_launcher() -> void:
	await clear_enemies()
	await _stand()
	player.loadout.select(player.loadout.equip(load("res://data/weapons/launcher.tres") as WeaponData))
	player.loadout.refill_all()
	var foe := spawn_enemy("res://data/enemies/collector_heavy.tres", _x / TILE + 7.0, _floor)
	foe.health.setup(999, 0.0)
	foe.facing = -1
	foe.set_physics_process(false)
	_look(_x + 58.0)
	await wait(0.6)
	_mark("launcher")
	_hold(&"shoot", true)
	await wait(0.1)
	_hold(&"shoot", false)
	await wait(3.0)


## 頭目身上的火一個一個看：站著不動直接播倒下的連環爆炸；看門狗先挨著炸三發飛彈，最後是打壞零件的小爆炸。
func _beat_bosses() -> void:
	await clear_enemies()
	player.teleport_to(Vector2(_x - 2.0 * TILE, _floor - 170.0))
	player.set_physics_process(false)
	_look(_x + 58.0)
	_camera.zoom = Vector2.ONE * 1.8
	for id in BOSSES:
		var foe := spawn_enemy("res://data/enemies/%s.tres" % id, _x / TILE + 4.0, _floor)
		foe.facing = -1
		await wait(0.3)
		foe.set_physics_process(false)
		if id == "watchdog":
			for k in 3:
				Fx.explosion(Vector2(_x + 20.0 + 36.0 * k, _floor - 4.0), 22.0, 0, Combat.Team.ENEMY, &"", PatternBoss.MISSILE_COLOR)
				await wait(0.18)
			await wait(1.0)
		_mark("boss " + id)
		foe._play_death()
		await wait(0.95 + (PatternBoss.DEATH_COLLAPSE if id == "watchdog" else 0.0))
		foe.queue_free()  # 炸完就收，不等「打贏了」把關卡結束掉
		await wait(0.9)
	_mark("boss parts")
	for k in 3:
		Fx.explosion(Vector2(_x + 20.0 + 36.0 * k, _floor - 40.0), [12.0, 14.0, 22.0][k], 0, Combat.Team.PLAYER, &"", Palette.WARNING)
		await wait(0.2)
	await wait(1.2)
	player.set_physics_process(true)


func _mark(what: String) -> void:
	print("FIRE %s frame=%d" % [what, Engine.get_process_frames()])


## 兩把一直噴到人、地上兩灘火。每 30 格開關一次，兩邊相減就是火的耗時；處理器時間是直接呼叫量的。
func _measure() -> void:
	await _stand()
	_look(_x + 30.0)
	var fires: Array[FireFx] = []
	for k in 2:
		var fire := FireFx.attach(level)
		fire.process_mode = Node.PROCESS_MODE_DISABLED
		fires.append(fire)
	var views: Array[RID] = [get_viewport().get_viewport_rid()]
	for view: SubViewport in get_tree().root.find_children("*", "SubViewport", true, false):  # 關卡畫在自己的視窗裡
		views.append(view.get_viewport_rid())
	for view in views:
		RenderingServer.viewport_set_measure_render_time(view, true)
	var spent := {true: [], false: []}
	var cpu: Array[float] = []
	for frame in 1200:
		var on := (frame / 30) % 2 == 0
		var began := Time.get_ticks_usec()
		for k in fires.size():
			if on:
				fires[k].jet(player.global_position + Vector2(78.0 - 16.0 * k, -30.0), Vector2.LEFT, 78.0, 62.0 - 16.0 * k, FireFx.Stop.BODY)
				fires[k].cling(player.hurtbox.contact_bounds(), Vector2.ZERO, 1.0, player.rig())
				fires[k].pool(Vector2(_x + 40.0 * k, _floor), 15.0, 1.0)
				fires[k]._physics_process(1.0 / 60.0)
			fires[k].visible = on
			for layer in fires[k].get_children():
				if layer is CanvasItem and (layer as CanvasItem).top_level:  # 其他的跟著火一起開關
					(layer as CanvasItem).visible = on
		var took := float(Time.get_ticks_usec() - began) / 1000.0
		await get_tree().process_frame
		if frame < 240 or frame % 30 < 10:
			continue
		spent[on].append(views.reduce(func(total: float, view: RID) -> float: return total + RenderingServer.viewport_get_measured_render_time_gpu(view), 0.0))
		if on:
			cpu.append(took)
	print("COST %s tier=%s two jets: gpu=%.4f ms cpu=%.4f ms (n=%d)" % [FireFx.current_style(), LightQuality.NAMES[LightQuality.tier()], _median(spent[true]) - _median(spent[false]), _median(cpu), cpu.size()])


func _median(values: Array) -> float:
	values.sort()
	return values[values.size() / 2] if not values.is_empty() else 0.0


## 噴火兵、電擊犬和她站在一起不動，看畫風合不合；面向左、面向右各一張。
func _beat_lineup() -> void:
	await clear_enemies()
	await _stand()
	var foes: Array[Enemy] = [_flamer(3.2), spawn_enemy("res://data/enemies/shock_hound.tres", _x / TILE + 6.4, _floor)]
	_look(_x + 54.0)
	for side: int in [-1, 1]:
		for foe in foes:
			foe.set_physics_process(false)
			foe.facing = side
			for i in 30:
				foe._drive_rig(0.05)
				foe._drive_creature(0.05)
		await wait(0.5)
		await capture("lineup_%s" % ("left" if side < 0 else "right"))
