class_name WatchdogMotionScenario
extends ScenarioBase
## 看門狗每個動作的連續影格（NE-532）：測試場地（有掩體牆）套倉庫室內光，真正的看門狗依序做每個動作，
## 每個動作取 8 格（遊戲時間等距），並印出每格的狀態、姿勢、看門狗在畫面上的範圍與每個零件關節的角度與位置，
## 用來量「哪些零件在動」。修前修後同一份情境重拍對照。
## 用法：godot --path . res://tools/screenshot.tscn -- --out=/絕對路徑 --scenario=watchdog_motion [--size=1920x1080] [--only=動作,動作]

const LIGHTING := "res://data/lighting/warehouse_interior.tres"
const WATCHDOG := "res://data/enemies/watchdog.tres"
const CRATE := "res://data/props/suspended_crate.tres"
const FRAMES := 8
const SLOW := 0.25
## 狗站的欄（掩體牆在第 30～31 欄，衝撞撞牆用）。
const DOG_TILE := 44.0

var _dog: PatternBoss
var _only := PackedStringArray()


func run() -> void:
	seed(532)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",", false)
	Enemy.activation_culling_enabled = false
	await open_arena(LIGHTING, DOG_TILE - 12.0, EnemySuiteBase.map_data())
	level.hud.visible = false
	player.health.setup(99999, 0.0)
	Engine.time_scale = SLOW
	var actions: Array = [
		["sleep_wake", _sleep_wake], ["idle", _idle], ["walk", _walk], ["trot_home", _trot_home], ["turn", _turn],
		["lunge", _lunge], ["bark", _bark], ["missiles", _missiles], ["hit", _hit], ["crate_down_getup", _crate],
		["chain_snap", _chain_snap], ["pounce", _pounce], ["rampage_crash", _rampage], ["death", _death],
	]
	for entry: Array in actions:
		if not _only.is_empty() and not _only.has(entry[0]):
			continue
		await _fresh_dog()
		await (entry[1] as Callable).call(String(entry[0]))
	Engine.time_scale = 1.0
	await finish()


# ---------------------------------------------------------------------------
# 動作
# ---------------------------------------------------------------------------

func _sleep_wake(name: String) -> void:
	_dog.queue_free()
	await settle(2)
	_dog = spawn_enemy(WATCHDOG, DOG_TILE) as PatternBoss
	_calm(_dog)
	place_player(DOG_TILE - 30.0)
	await _game(0.6)
	await _shot(name, 0)
	place_player(DOG_TILE - 10.0)  # 走進喚醒距離
	await _strip(name, 0.12, 1)


func _idle(name: String) -> void:
	place_player(DOG_TILE - 4.0)  # 吠叫範圍內但不出招（冷卻拉長）：站著
	await _game(0.8)
	await _strip(name, 0.35)


func _walk(name: String) -> void:
	place_player(DOG_TILE - 12.0)
	await _game(0.3)
	await _strip(name, 0.12)


func _trot_home(name: String) -> void:
	_dog.global_position.x -= 60.0
	_dog.set("_retreat_left", 3.0)
	await _game(0.1)
	await _strip(name, 0.1)


func _turn(name: String) -> void:
	place_player(DOG_TILE - 4.0)
	await _game(0.6)
	await _shot(name, 0)
	place_player(DOG_TILE + 4.0)
	await _strip(name, 0.05, 1)


func _lunge(name: String) -> void:
	var limit := _dog.anchor().x - _dog.pattern.leash_length
	player.global_position.x = limit - 10.0
	await _force(&"lunge")
	await _strip(name, 0.18)


func _bark(name: String) -> void:
	place_player(DOG_TILE - 3.5)
	await _force(&"bark")
	await _strip(name, 0.16)


func _missiles(name: String) -> void:
	place_player(DOG_TILE - 14.0)
	await _force(&"missiles")
	await _strip(name, 0.2)


func _hit(name: String) -> void:
	place_player(DOG_TILE - 4.0)
	await _game(0.6)
	await _shot(name, 0)
	var info := DamageInfo.create(3, Combat.Team.PLAYER, &"scenario")
	info.bypass_guard = true
	info.knockback = Vector2(160, -40)
	_dog.hurtbox.receive(info)
	await _strip(name, 0.06, 1)


func _crate(name: String) -> void:
	place_player(DOG_TILE - 6.0)
	await _game(0.6)
	var crate := SuspendedLoad.new()
	crate.configure(load(CRATE) as SuspendedLoadData, Vector2i(int(DOG_TILE), 19), 16, 160.0)
	crate.position = Vector2(DOG_TILE * 16.0, FLOOR_Y)
	level._entities.add_child(crate)
	await settle(2)
	crate.release()
	await _strip(name, 0.4)


func _chain_snap(name: String) -> void:
	place_player(DOG_TILE - 6.0)
	await _game(0.6)
	_dog.call(&"_apply_phase", 1, false)
	_dog.health.current = int(_dog.health.max_health * 0.32)
	var info := DamageInfo.create(4, Combat.Team.PLAYER, &"scenario")
	info.bypass_guard = true
	_dog.hurtbox.receive(info)
	await _strip(name, 0.24)


func _pounce(name: String) -> void:
	_unchain()
	place_player(DOG_TILE - 7.0)
	await _force(&"pounce")
	await _strip(name, 0.16)


func _rampage(name: String) -> void:
	_unchain()
	# 玩家站在掩體牆頂（第 30～31 欄、7 格高）：看門狗朝她衝、撞上牆，不會撞到她。
	player.global_position = Vector2(30.5 * 16.0, FLOOR_Y - 112.0)
	player.velocity = Vector2.ZERO
	await _force(&"rampage")
	await _strip(name, 0.22)


func _death(name: String) -> void:
	place_player(DOG_TILE - 6.0)
	await _game(0.6)
	await _shot(name, 0)
	var info := DamageInfo.create(999, Combat.Team.PLAYER, &"scenario")
	info.bypass_guard = true
	info.ignore_invulnerability = true
	_dog.call(&"_apply_phase", 2, false)
	_dog.health.floor_health = 0
	_dog.hurtbox.receive(info)
	await _strip(name, 0.75, 1)  # 倒下、連爆、趴在原地冒煙、淡掉


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------

## 每個動作一隻新的看門狗：醒著、不自己出招（冷卻拉長），血量全滿。
func _fresh_dog() -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		node.queue_free()
	await settle(3)
	_dog = spawn_enemy(WATCHDOG, DOG_TILE) as PatternBoss
	_calm(_dog)
	place_player(DOG_TILE - 12.0)
	await settle(2)
	_dog.call(&"_wake")
	await _until(&"idle", 3.0)


func _calm(dog: PatternBoss) -> void:
	dog.data = dog.data.duplicate()
	dog.data.attack_cooldown = 999.0


func _unchain() -> void:
	_dog.health.current = int(_dog.health.max_health * 0.25)
	_dog.call(&"_apply_phase", 2, false)


func _force(move: StringName) -> void:
	await _game(0.3)
	_dog.set("_move_id", move)
	_dog.fsm.transition(&"windup")


## 從現在起每 dt 遊戲秒拍一格，共 FRAMES 格（first 起算編號）。
func _strip(name: String, dt: float, first := 0) -> void:
	for i in range(first, FRAMES):
		await _shot(name, i)
		await _game(dt)


func _shot(name: String, index: int) -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera != null and is_instance_valid(_dog):
		var point := _dog.global_position + Vector2(0, -40)
		camera.release_presentation_focus(self)
		camera.acquire_presentation_focus(self, point)
		camera.global_position = point
		camera.reset_smoothing()
	await RenderingServer.frame_post_draw
	var file := "NE-532-%s-%d" % [name, index]
	capture(file)
	if not is_instance_valid(_dog):
		print("META %s" % JSON.stringify({"shot": file, "action": name, "state": "gone"}))
		return
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var rect := to_screen * _dog.prompt_obstacle_rect()
	var parts := {}
	if _dog.creature != null:
		for part: Dictionary in _dog.creature._parts:
			var joint: Node2D = part["joint"]
			parts[part["name"]] = [snappedf(joint.rotation, 0.001), snappedf(joint.position.x, 0.01), snappedf(joint.position.y, 0.01)]
	print("META %s" % JSON.stringify({"shot": file, "action": name, "state": String(_dog.fsm.current), "pose": String(_dog.call(&"_current_pose")),
			"x": snappedf(_dog.global_position.x, 0.1), "vx": snappedf(_dog.velocity.x, 0.1), "facing": _dog.facing,
			"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y], "parts": parts}))


func _game(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()


func _until(state: StringName, seconds: float) -> void:
	var left := seconds
	while is_instance_valid(_dog) and not _dog.fsm.is_in(state) and left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
