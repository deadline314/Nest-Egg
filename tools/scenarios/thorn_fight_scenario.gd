class_name ThornFightScenario
extends ScenarioBase
## 棘的頭目戰（NE-560）：正式第六章屋頂，照「頭目戰直達」清單生成他。玩家用真的輸入（左右、跳、衝刺）走完一輪：
## 進戰區 → 跳過肩撞讓他揮空 → 連續中彈到後仰 → 引他撞上右邊屋脊、打胸口 → 吃一記肩撞 → 越過屋脊往椅子走、他跑著追來 → 退回門邊、他回到原位。
## 每個物理影格記一列（影格、狀態、位置、速度、離地、兩膝角度）到 track.csv，量走跑速度與膝蓋用。連續影片用引擎的 --write-movie 錄：
##   godot --path . --write-movie <路徑.avi> --fixed-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=thorn_fight

const PISTOL := "res://data/projectiles/pistol_shot.tres"
const TILE := 16.0

var _boss: PatternBoss
var _track: PackedStringArray = ["frame,beat,state,x,vx,floor,knee_front,knee_back,player_x,player_y,player_hp,screen_x,screen_y,cpu_ms,gpu_ms,move,boss_hp"]
var _beat := "start"
var _hop_left := 0.0


func run() -> void:
	seed(560)
	Story.auto_skip = true
	var level_of := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			level_of = clampi(int(arg.trim_prefix("--difficulty=")), 0, 2)
	GameState.start_new_run(GameState.difficulties[level_of])
	var fight: Dictionary = {}
	for entry in BossJump.load_fights():
		if entry["id"] == "thorn":
			fight = entry
	level = Level.new()
	level.configure(load(str(fight.get("level", ""))) as LevelData)
	add_child(level)
	await settle(40)
	player = level.player
	AimInput.set_virtual_gamepad(player, true)  # 用右搖桿瞄準，不動使用者的滑鼠
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is ThornBoss:
			_boss = node
	if _boss == null:
		failures += 1
		await finish()
		return
	if level.hud != null and level.hud.quest_guidance != null:
		level.hud.quest_guidance.visible = false
	await wait(TITLE_CARD_TIME)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	get_tree().physics_frame.connect(_record)

	await _play()
	get_tree().physics_frame.disconnect(_record)
	_release()
	for action: StringName in [&"aim_right", &"aim_left", &"aim_down", &"aim_up"]:
		Input.action_release(action)
	var file := FileAccess.open(out_dir.path_join("track.csv"), FileAccess.WRITE)
	file.store_string("\n".join(_track))
	file.close()
	Story.auto_skip = false
	await finish()


## 要演的一輪；另一段短片換掉這一支。
func _play() -> void:
	_beat = "enter"
	await _go(21.0)
	await _hold(1.6)
	_beat = "whiff"
	await _go(29.0)
	await _shove_and(&"jump")
	await _until(&"idle", 4.0)
	_beat = "shots"
	for i in 9:
		_shoot()
		await _hold(0.12)
	await _go(24.5)
	await _hold(0.8)
	_beat = "ridge"
	await _pass_to(47.2)
	await _until(&"idle", 4.0)
	await _shove_and(&"jump")
	await _hold(0.5)
	for i in 4:
		_shoot()
		await _hold(0.18)
	await _until(&"idle", 4.0)
	_beat = "hit"
	Input.action_press(&"move_down")  # 剛才跳上貓道，按下加跳穿下來站在地上
	await _hold(0.1)
	_set_action(&"jump", true)
	await _hold(0.1)
	_release()
	await _go(45.0)
	await _shove_and(&"")
	await _hold(1.2)
	_beat = "chair"
	await _pass_to(56.5)
	await _until(&"windup", 5.0)
	await _until(&"idle", 4.0)
	_beat = "home"
	await _pass_to(21.0)
	await _hold(6.0)


func _record() -> void:
	if not is_instance_valid(_boss):
		return
	var aim := (_aim_at() - player.muzzle_position()).normalized()
	for pair: Array in [[&"aim_right", aim.x], [&"aim_left", -aim.x], [&"aim_down", aim.y], [&"aim_up", -aim.y]]:
		if float(pair[1]) > 0.01:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])
	var screen := _boss.get_global_transform_with_canvas().origin
	_track.append("%d,%s,%s,%.2f,%.2f,%d,%.3f,%.3f,%.2f,%.1f,%d,%.0f,%.0f,%.2f,%.2f,%s,%d" % [Engine.get_process_frames(), _beat, "flinch" if float(_boss.get("_flinch_left")) > 0.0 else String(_boss.fsm.current),
			_boss.global_position.x, _boss.velocity.x, int(_boss.is_on_floor()), _knee("front"), _knee("back"), player.global_position.x, player.global_position.y, player.health.current, screen.x, screen.y,
			(Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0, RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), _boss.current_move(), _boss.health.current])


func _knee(side: String) -> float:
	return rad_to_deg(_boss.rig.bone(StringName("leg_%s_lower" % side)).rotation) if _boss.rig != null else 0.0


## 跑到某一欄；前面有東西擋著就跳。
func _go(tile: float, seconds := 8.0) -> void:
	var goal := tile * TILE
	while absf(player.global_position.x - goal) > 5.0 and seconds > 0.0:
		var side := signf(goal - player.global_position.x)
		_set_action(&"move_left", side < 0.0)
		_set_action(&"move_right", side > 0.0)
		_hop(side)
		await get_tree().physics_frame
		seconds -= get_physics_process_delta_time()
	_release()


## 他擋在路上時：靠近後衝刺穿過去，再跑到目的地。
func _pass_to(tile: float) -> void:
	var side := signf(tile * TILE - player.global_position.x)
	while (_boss.global_position.x - player.global_position.x) * side > 34.0:
		_set_action(&"move_left", side < 0.0)
		_set_action(&"move_right", side > 0.0)
		_hop(side)
		await get_tree().physics_frame
	if (_boss.global_position.x - player.global_position.x) * side > 0.0:
		_set_action(&"dash", true)
		await _hold(0.1)
	_release()
	await _go(tile)


## 等他壓低肩膀衝出來，靠近的那一刻跳過去（answer 空白＝站著挨撞）。
func _shove_and(answer: StringName) -> void:
	await _until(&"windup", 6.0)
	await _until(&"act", 2.0)
	while answer != &"" and _boss.fsm.is_in(&"act") and absf(_boss.global_position.x - player.global_position.x) > 100.0:
		await get_tree().physics_frame
	if answer != &"":
		_set_action(answer, true)
		await _hold(0.35)
		_set_action(answer, false)


## 前面擋著就跳，按住半秒跳到最高；放開一段時間後才再按。
func _hop(side: float) -> void:
	_hop_left -= get_physics_process_delta_time()
	if _hop_left < -0.05 and player.is_on_floor() and _blocked(side):
		_hop_left = 0.5
	_set_action(&"jump", _hop_left > 0.0)


func _blocked(side: float) -> bool:
	var from := player.global_position + Vector2(0, -8)
	var ray := PhysicsRayQueryParameters2D.create(from, from + Vector2(side * 16.0, 0.0), Layers.WORLD)
	return not player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


## 準星對著哪裡。
func _aim_at() -> Vector2:
	return _boss.hurtbox.center()


## 傷害 1、衝擊力 9 的一發：看反應用，不會把他打倒。
func _shoot() -> void:
	var origin := player.global_position + Vector2(0, -28)
	var shot := (load(PISTOL) as ProjectileSpec).duplicate() as ProjectileSpec
	shot.damage = 1
	shot.knockback = 800.0
	ProjectilePool.spawn(shot, origin, (_aim_at() + Vector2(0, -6) - origin).normalized(), Combat.Team.PLAYER)


func _until(state: StringName, seconds: float) -> void:
	while not _boss.fsm.is_in(state) and seconds > 0.0:
		await get_tree().physics_frame
		seconds -= get_physics_process_delta_time()


func _hold(seconds: float) -> void:
	while seconds > 0.0:
		await get_tree().physics_frame
		seconds -= get_physics_process_delta_time()


func _set_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release() -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_down", &"jump", &"dash"]:
		Input.action_release(action)
