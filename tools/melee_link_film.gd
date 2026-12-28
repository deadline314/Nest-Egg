extends ScenarioBase
## 近戰連段的連續畫面（NE-237），要 Forward+ 原生視窗：
##   godot --path . res://tools/melee_link_film.tscn --fixed-fps 60 -- --out=<絕對資料夾> --weapon=blade [--profile=thermal_blade_10] [--combo]（只拍一套連段就結束；--times=3 打幾套、--away=9 對手站幾格外、--zoom=2.4 拉近）
##   --catch：只拍鞭子按住捲住、放開拉（NE-653）：瞄頭、手、腳各一次，再對太重的人與地上的鐵管各一次。
##   --drag：只拍拿著武器走路、回頭、跳（鞭子拖在地上）。
##   --guard：只拍格擋（NE-654）：架著挨押運手高、中、低三棍 → 放開 → 下一棍完美格擋、接反擊。他自己走近、自己揮，工具只按格擋。
## 一段實際操作（真的按鍵事件，不直接改招式）：連段打完 → 閃避 → 閃避接攻擊再接連段 → 起跳空中招 → 命中後換槍開火。
## 每個物理步存一張 <武器>/f0000.jpg；每一格在做什麼（招式、階段、人在不在地上）寫進 <武器>/steps.json。

const DISTANCES := {"dagger": 2.3, "blade": 2.4, "maul": 2.2, "glaive": 3.4, "whip": 5.5}
## 落到離地幾像素時按空中招：輕招落地前正好砍到；往下砸的招早一點按，看得到舉起來。
const AIR_PRESS := 34.0
const PLUNGE_PRESS := 60.0
## 1920×1080 畫面裡裁的範圍：鏡頭會往準星那邊多看，朝右時人在畫面左半。
const CROP := Rect2i(20, 150, 960, 720)
## 人身後墊一塊素色底：場地背景很暗，深色衣服會看不出身體怎麼動。
const BACKDROP := Color(0.62, 0.68, 0.74)
const START_TILE := 26.0
const GUARD_BLOWS: Array[float] = [-0.3, 0.0, 0.45]
const COUNTER_AFTER := 46

var _weapon_id := "blade"
var _profile := ""  # 重鑄後的樣子（例如 thermal_blade_10）；空的＝原本的
var _combo_only := false
var _times := 1
var _away := 0.0
var _zoom := COMBO_ZOOM
var _wide := false  # 存整個畫面，人放中間：刀舉過頭、對手被砍退都還看得到
var _guard_only := false
var _catch_only := false
var _drag_only := false
var _follow := false  # 鏡頭跟著人左右走，跳起來時跟一半高
var _ground := 0.0
var _folder := ""
## 只拍一套連段時鏡頭拉近幾倍、對準她前方哪裡。
const COMBO_ZOOM := 1.5
const COMBO_VIEW := Vector2(46.0, -66.0)
const WIDE_VIEW := Vector2(34.0, -38.0)
## 押運手一開始站多遠、走到多近才出手（棍子搆得到，兩個人的身體不疊在一起）；離他揮下來剩多久時按格擋（完美格擋）。
const FOE_STAND := 64.0
const FOE_REACH := 38.0
const PARRY_LEAD := 0.06
## 只能按一下的格擋（鞭子）：槍手站多遠、子彈飛到多近才按。
const SHOOTER_STAND := 104.0
const SHOT_NEAR := 64.0

var _frame := 0
var _steps: Array[Dictionary] = []


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out_dir = argument.trim_prefix("--out=").replace("\\", "/")
		elif argument.begins_with("--weapon="):
			_weapon_id = argument.trim_prefix("--weapon=")
		elif argument.begins_with("--profile="):
			_profile = argument.trim_prefix("--profile=")
		elif argument.begins_with("--times="):
			_times = int(argument.trim_prefix("--times="))
		elif argument.begins_with("--away="):
			_away = float(argument.trim_prefix("--away="))
		elif argument.begins_with("--zoom="):
			_zoom = float(argument.trim_prefix("--zoom="))
		elif argument == "--combo":
			_combo_only = true
		elif argument == "--wide":
			_wide = true
		elif argument == "--guard":
			_guard_only = true
		elif argument == "--catch":
			_catch_only = true
		elif argument == "--drag":
			_drag_only = true
	if not out_dir.is_absolute_path() or not DISTANCES.has(_weapon_id):
		push_error("[MeleeLinkFilm] 需要 --out=<絕對資料夾> 與 --weapon=%s" % "|".join(DISTANCES.keys()))
		get_tree().quit(2)
		return
	_folder = out_dir.path_join(_weapon_id)
	DirAccess.make_dir_recursive_absolute(_folder)
	_run.call_deferred()


## 素色底的空場地，手把瞄準固定朝右。
func _open_stage() -> void:
	Story.auto_skip = true
	await open_arena("res://data/lighting/neutral.tres", START_TILE)
	level.hud.visible = false
	Engine.max_physics_steps_per_frame = 1
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = Vector2.RIGHT
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.position = Vector2(0.0, FLOOR_Y - 400.0)
	backdrop.size = Vector2(1600.0, 400.0)
	level._entities.add_child(backdrop)
	level._entities.move_child(backdrop, 0)
	player.facing = 1
	player.aim_dir = Vector2.RIGHT
	# 存圖時一格比真實時間慢很多，按鍵緩衝改用遊戲時間，才和玩的時候一樣。
	player.melee.commands.set_script(preload("res://tests/helpers/melee_physics_clock.gd"))
	player.melee.commands.player = player


func _run() -> void:
	await _open_stage()
	var weapon := load("res://data/weapons/melee/melee_%s.tres" % _weapon_id) as WeaponData
	if not _profile.is_empty():
		weapon = weapon.duplicate() as WeaponData
		weapon.melee_profile = _profile
	player.loadout.equip(weapon)
	if _guard_only:
		await _run_guard()
		return
	if _catch_only:
		await _run_catches()
		return
	if _drag_only:
		await _run_drag()
		return
	var enemy := spawn_enemy("res://data/enemies/grunt.tres", START_TILE + (_away if _away > 0.0 else float(DISTANCES[_weapon_id])))
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.001  # 0 的敵人頂不開、也拉不動
	enemy.health.setup(999, 0.0)
	await settle(60)
	if _combo_only:
		_hold_camera(30.0 if _weapon_id == "whip" else 0.0)
	await _film(20)
	for again in _times:
		var combo := MeleeData.set_of(weapon)
		for id: String in combo.combo():
			if combo.attack(id).get("auto", false):
				continue  # 上一下打到人就自己接，不用按
			_tap(&"melee")
			await _film_until_open()
		if again < _times - 1:
			await _film_until(func() -> bool: return not player.melee.is_active(), 90)
			await _film(24)
	if _combo_only:
		await _film_until(func() -> bool: return not player.melee.is_active(), 90)
		await _film(40)
		_save_steps()
		await finish()
		get_tree().quit(0)
		return
	# 先退開，再閃避回來接攻擊。
	var set := MeleeData.set_of(weapon)
	# 閃避剩下的時間不超過前搖時出手，所以前搖越短衝得越遠。
	var dash_seconds := player.tuning.dash_time - float(set.attack(set.link("dash"))["windup"])
	await _film_walk_to(enemy, player.tuning.dash_speed * maxf(0.05, dash_seconds) + _strike_gap(set, "dash"))
	await _film(8)
	Input.action_press(&"move_right")
	_tap(&"dash")
	await _film(3)
	Input.action_release(&"move_right")
	_tap(&"melee")
	await _film_until_open()
	_tap(&"melee")
	await _film_until_open()
	await _film_walk_to(enemy, _strike_gap(set, "air"))
	player.loadout.refill_all()  # 電補滿：重的武器打三下就要充電
	_hold_jump(true)
	await _film(10)
	_hold_jump(false)
	var floor_y := enemy.global_position.y
	var press_at := PLUNGE_PRESS if set.attack(set.link("air")).has("plunge") else AIR_PRESS
	await _film_until(func() -> bool: return player.velocity.y > 0.0 and floor_y - player.global_position.y < press_at, 60)
	_tap(&"melee")
	await _film_until(func() -> bool: return player.is_on_floor() and not player.melee.is_active(), 90)
	await _film(10)
	_tap(&"melee")
	await _film_until(func() -> bool: return player.melee.phase == MeleeModule.Phase.RECOVERY and player.melee.can_evade(), 60)
	player.loadout.select(0)
	Input.action_press(&"shoot")
	await _film(24)
	Input.action_release(&"shoot")
	await _film(20)
	_save_steps()
	await finish()
	get_tree().quit(0)


## 鏡頭不動、靠近一點，才看得出腳有沒有滑。
func _hold_camera(ahead := 0.0) -> void:
	var camera := level.camera
	camera.set_physics_process(false)
	camera.zoom *= _zoom
	camera.offset = Vector2.ZERO
	camera.global_position = player.global_position + (WIDE_VIEW if _wide else COMBO_VIEW * (COMBO_ZOOM / _zoom)) + Vector2(ahead, 0.0)
	camera.reset_smoothing()


## 每一種結果各拍一套：[敵人（空的＝地上的鐵管）, 瞄準往下幾弧度]。
const CATCHES := [["grunt", -0.2], ["grunt", 0.0], ["grunt", 0.55], ["ch2_escort", 0.15], ["collector_heavy", 0.15], ["", 0.0]]
const CATCH_STAND := 72.0
const CATCH_HOLD := 24  # 捲住後拉緊幾格才放開


func _run_catches() -> void:
	var home := player.global_position
	_hold_camera(18.0)
	for case: Array in CATCHES:
		player.global_position = home
		player.velocity = Vector2.ZERO
		AimInput._last_stick_dir = Vector2.from_angle(case[1])
		player.loadout.refill_all()
		var foe: Node2D
		if case[0] == "":
			foe = Throwable.new()
			(foe as Throwable).configure(load("res://data/throwables/pipe.tres") as ThrowableData)
			foe.position = home + Vector2(CATCH_STAND, -2.0)
			level._entities.add_child(foe)
		else:
			var enemy := spawn_enemy("res://data/enemies/%s.tres" % case[0], START_TILE + CATCH_STAND / 16.0)
			enemy.data = enemy.data.duplicate()
			enemy.data.detect_range = 0.0
			enemy.data.attack_range = 0.0
			enemy.data.move_speed = 0.001
			enemy.health.setup(999, 0.0)
			foe = enemy
		await settle(30)
		await _film(6)
		Input.action_press(&"melee")
		await _film_until(func() -> bool: return player.whip_catch.is_wrapped(), 90)
		await _film(CATCH_HOLD)
		Input.action_release(&"melee")
		await _film(70)
		foe.queue_free()
		for node in level._entities.get_children():
			if node is DroppedWeapon:
				node.queue_free()
		player.carry.drop()
		await settle(20)
	_save_steps()
	await finish()
	get_tree().quit(0)


func _run_drag() -> void:
	await settle(60)
	_hold_camera()
	_follow = true
	_ground = player.global_position.y
	await _film(20)
	for step: Array in [[&"move_right", 70], [&"", 30], [&"move_left", 90], [&"", 30], [&"jump", 60]]:
		if step[0] != &"":
			Input.action_press(step[0])
		if step[0] in [&"move_left", &"move_right"]:
			AimInput._last_stick_dir = Vector2.LEFT if step[0] == &"move_left" else Vector2.RIGHT
		await _film(step[1])
		if step[0] != &"":
			Input.action_release(step[0])
	_save_steps()
	await finish()
	get_tree().quit(0)


func _run_guard() -> void:
	var actions: Dictionary = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH)["actions"]
	var swing: Array = actions["ch2_escort.windup"]["keys"].slice(-2) + actions["ch2_escort.strike"]["keys"]
	var tap := player.melee.guard_move().has("tap")
	if tap:
		await _film_catch()
	var foe := spawn_enemy("res://data/enemies/ch2_escort.tres", START_TILE + (SHOOTER_STAND if tap else FOE_STAND) / 16.0)
	foe.data = foe.data.duplicate()
	foe.data.behavior_params = foe.data.behavior_params.duplicate()
	foe.data.behavior_params.erase("cart")
	foe.data.attack_cooldown = 0.05
	if foe._enabler != null and DisplayServer.get_name() == "headless":  # 沒有畫面時永遠算「不在畫面上」，他不會動
		foe._enabler.queue_free()
		foe.process_mode = Node.PROCESS_MODE_INHERIT
	foe.health.setup(999, 0.0)
	(foe as StrikeEnemy).spec.merge({"start_range": FOE_REACH, "advance": 0.0}, true)
	if not tap:
		await settle(4)
		_hold_camera()
		await _film(12)
		Input.action_press(&"block")
		for blow: float in GUARD_BLOWS:
			_lean(foe, swing, blow)
			await _film_until(func() -> bool: return player.melee.guard.part == MeleeGuard.Part.STRUCK, 200)
			await _film(32)
			_lean(foe, swing, -blow)
		Input.action_release(&"block")
	await _film_until(func() -> bool: return foe.fsm.is_in(&"windup") and foe._telegraph_left < PARRY_LEAD, 300)
	Input.action_press(&"block")
	await _film(COUNTER_AFTER)
	Input.action_release(&"block")
	for i in 2:
		Input.action_press(&"melee")
		await _film(4)
		Input.action_release(&"melee")
		await _film(14)
	await _film(50)
	_save_steps()
	await finish()
	get_tree().quit(0)


## 押運手這一棍打得多高：正的打低、負的打高。
func _lean(foe: Enemy, swing: Array, by: float) -> void:
	foe.rig.animator._action_tracks.clear()
	for key: Dictionary in swing:
		key["bones"]["arm_front_upper"] = float(key["bones"]["arm_front_upper"]) + by


## 鞭子：先甩空一次，再捲住槍手真的打過來的一發丟回去。
func _film_catch() -> void:
	var shooter := spawn_enemy("res://data/enemies/grunt.tres", START_TILE + SHOOTER_STAND / 16.0)
	shooter.data = shooter.data.duplicate()
	shooter.data.move_speed = 0.0
	shooter.health.setup(3, 0.0)
	await settle(4)
	_hold_camera(14.0)
	await settle(20)  # 鏡頭拉近後要幾格才定下來
	await _film(10)
	for miss: bool in [true, false]:
		if not miss:
			await _film_until(func() -> bool: return ProjectilePool.container().get_children().any(func(node: Node) -> bool:
				return node is Projectile and node.active and absf(node.global_position.x - player.global_position.x) < SHOT_NEAR), 300)
		Input.action_press(&"block")
		await _film(6)
		Input.action_release(&"block")
		await _film(34 if miss else 80)


func _save_steps() -> void:
	var file := FileAccess.open(_folder.path_join("steps.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_steps))
	file.close()
	print("MELEE_LINK_FILM %s %d frames" % [_folder.get_file(), _frame])


func _tap(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		if action == &"dash" and pressed:
			player._try_dash(Input.get_axis(&"move_left", &"move_right"))
	Input.flush_buffered_events()


func _hold_jump(pressed: bool) -> void:
	if pressed:
		Input.action_press(&"jump")
	else:
		Input.action_release(&"jump")


## 走到離敵人 gap 像素（手把瞄準固定朝右，退後時照樣面向敵人）。
func _film_walk_to(enemy: Node2D, gap: float) -> void:
	var away := enemy.global_position.x - player.global_position.x
	var action: StringName = &"move_left" if away < gap else &"move_right"
	var side := signf(away - gap)
	Input.action_press(action)
	await _film_until(func() -> bool: return signf(enemy.global_position.x - player.global_position.x - gap) != side, 90)
	Input.action_release(action)


## 這一招打得到、又不會貼進敵人身體的距離。
func _strike_gap(set: MeleeSet, kind: String) -> float:
	return maxf(20.0, float(set.attack(set.link(kind))["range"]) * 0.75)


## 拍到這一招可以接下一下為止（收招末端留一點輸入緩衝的時間）。
func _film_until_open() -> void:
	await _film_until(func() -> bool: return player.melee.phase == MeleeModule.Phase.WINDUP, 40)
	await _film_until(func() -> bool:
		return not player.melee.is_active() or (player.melee.phase == MeleeModule.Phase.RECOVERY
				and player.melee.time >= float(player.melee.attack["cancel_after" if player.melee.landed else "recovery"]) - (0.1 if _combo_only else 0.05)), 120)


func _film_until(done: Callable, limit: int) -> void:
	while not done.call() and limit > 0:
		await _film(1)
		limit -= 1


func _film(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		if _follow:
			level.camera.global_position = Vector2(player.global_position.x, lerpf(_ground, player.global_position.y, 0.5)) + WIDE_VIEW
			level.camera.reset_smoothing()
		if DisplayServer.get_name() == "headless":  # 無頭不會畫，只要 steps.json 的數字
			await get_tree().process_frame
			OS.delay_msec(16)  # 頓幀照真的時間算
		else:
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			(image if _wide else image.get_region(CROP)).save_jpg(_folder.path_join("f%04d.jpg" % _frame), 0.92)
		_steps.append(_note())
		_frame += 1


## 後手：[有沒有握著, 掌心離刀柄上該握的點幾像素, 後肩到那一點是手臂長的幾倍]。
func _rear_hand() -> Array:
	var rig := player._visual.rig
	var held := player._visual.melee_held()
	if not held.has_second_grip():
		return []
	var hand := rig.bone(&"hand_back")
	var grip := held.second_grip()
	var arm := rig.rest(&"arm_back_lower").length() + rig.rest(&"hand_back").length()
	return [rig.second_hand_on_weapon, snappedf(grip.distance_to(hand.global_transform * rig.shaft_grip_offset(&"hand_back")), 0.1),
			snappedf(rig.to_local(grip).distance_to(rig.to_local(rig.bone(&"arm_back_upper").global_position)) / arm, 0.01)]


## 打過來的武器離她的頭與刀身多近（像素）；沒有就是空的。
func _blow_near() -> Array:
	var line := player._visual._blow_coming()
	if line.is_empty():
		return []
	var head := player._visual.rig.bone(&"head").global_position + Vector2(0.0, -5.0)
	var held := player._visual.melee_held()
	var pairs := Geometry2D.get_closest_points_between_segments(line[0], line[1], held.guard_from(), held.guard_to())
	return [snappedf(Geometry2D.get_closest_point_to_segment(head, line[0], line[1]).distance_to(head), 0.1), snappedf(pairs[0].distance_to(pairs[1]), 0.1), snappedf((line[1].x - player.global_position.x) * player.facing, 0.1)]


## 這一格在做什麼，和畫面一起存。
func _note() -> Dictionary:
	return {"f": _frame, "pose": player.melee_pose(), "phase": player.melee.phase, "p": snappedf(player.melee_pose_progress(), 0.01), "guard": player.melee.guard.part,
			"floor": player.is_on_floor(), "state": player.state, "landed": player.melee.landed,
			"rear": _rear_hand(), "blow": _blow_near(),
			"x": snappedf(player.global_position.x, 0.1), "feet": [snappedf(player._visual._input.melee_feet.x, 0.1), snappedf(player._visual._input.melee_feet.z, 0.1)]}
