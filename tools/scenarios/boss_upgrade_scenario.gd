class_name BossUpgradeScenario
extends ScenarioBase
## 升級前後的打法比較（NE-241）：同一個機器人用同一把武器，各打一次基礎與升級，除了時間也記「怎麼打」：
## 站多遠、換彈幾次、傷害有多少打在破綻裡、多少從背後打、多少在空中打。
## 機器人的規則：站在散佈剛好打滿身體的距離；預兆時退開、撲來時衝刺穿過去或跳過；破綻時衝到背後，跳起來打頭；換彈時拉開距離。
## 對手：reclaimer（空場地）、yong（二樓帳房，打到剩四分之一、劇情選擇之前）、collector_brute（空場地，一次兩個，共六個）。
## 照真實速度跑（不能加 --fixed-fps：命中停頓照真實時鐘算，快轉會把停頓放大成好幾秒，連帶多挨打）。
## 這不是實體手把或真人驗收；用法：
##   godot --headless --max-fps 60 res://tools/screenshot.tscn -- --out=<資料夾> --scenario=boss_upgrade --boss=yong --weapon=rifle [--upgraded] [--seed=2] [--capture=2]

const YONG_LEVEL := "res://data/levels/ch2_ledger_office.tres"
const TIME_LIMIT := 180.0
const ARENA_TILE := 40.0
const BRUTES := 6
const BRUTES_AT_ONCE := 2
const OPEN_STATES: Array[StringName] = [&"recover", &"dash_recover", &"staggered", &"stagger", &"stunned"]
## 身體寬度的一半：散佈在這個距離剛好打滿。
const BODY_HALF := 13.0
const GUN_NEAR := 50.0
const GUN_FAR := 140.0
const BLADE_REACH := 24.0
const RELOAD_BACK_OFF := 60.0
const DANGER := 90.0

var _boss_id := "reclaimer"
var _weapon_id := "rifle"
var _upgraded := false
var _seed := 1
var _capture_every := 0.0
var _next_capture := 0.0
var _enemy: Enemy
var _met := 0
var _elapsed := 0.0
var _dash_cooldown := 0.0
var _tap := 0.0
var _bounds := Vector2(24.0, 1120.0)
var _hits_taken := {}
var _damage_taken := 0
var _damage := {"all": 0, "open": 0, "back": 0, "air": 0, "head": 0}
var _reach_sum := 0.0
var _strikes := 0
var _reloads := 0
var _blocked := 0
var _open_time := 0.0
var _reload_time := 0.0
## 升級才有的那一招用了幾次。
var _techniques := 0
var _in_technique := false


func run() -> void:
	_read_args()
	seed(_seed)
	Enemy.activation_culling_enabled = false
	if _boss_id == "yong":
		await _open_yong()
	else:
		await open_arena("", ARENA_TILE)
		await clear_enemies()
		_bounds = Vector2((ARENA_TILE - 17.0) * 16.0, (ARENA_TILE + 17.0) * 16.0)
	player.health.setup(9999, 0.0)
	player.health.damaged.connect(_on_player_damaged)
	if not _arm():
		await finish()
		return
	player.loadout.reload_started.connect(func() -> void: _reloads += 1)
	AimInput.set_virtual_gamepad(player, true)
	while _elapsed < TIME_LIMIT and _find_enemy():
		await get_tree().physics_frame
		if GameplayLock.is_locked():
			continue
		var delta := get_physics_process_delta_time()
		_elapsed += delta
		_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
		if is_instance_valid(_enemy) and not _enemy.is_dying():
			_open_time += delta if _is_open(_enemy) else 0.0
			_drive(delta)
		_reload_time += delta if player.loadout.is_reloading() else 0.0
		_count_technique()
		if not player.loadout.active_weapon().is_melee():
			player.loadout.refill_slot(player.loadout.active_slot, 1.0)
		if _capture_every > 0.0 and _elapsed >= _next_capture and DisplayServer.get_name() != "headless":
			_next_capture += _capture_every
			capture("NE-241-%s-%s%s-t%03d" % [_boss_id, _weapon_id, "+" if _upgraded else "", int(_elapsed)])
	_release_all()
	AimInput.set_virtual_gamepad(player, false)
	var total := maxi(1, int(_damage["all"]))
	print("BOSS_UPGRADE " + JSON.stringify({"boss": _boss_id, "weapon": _weapon_id, "upgraded": _upgraded, "seed": _seed,
			"result": "win" if _elapsed < TIME_LIMIT else "timeout", "time": snappedf(_elapsed, 0.1), "damage": _damage["all"],
			"distance": snappedf(_reach_sum / maxi(1, _strikes), 1.0), "reloads": _reloads, "strikes": _strikes, "blocked": _blocked,
			"open_pct": roundi(100.0 * _damage["open"] / total), "back_pct": roundi(100.0 * _damage["back"] / total),
			"air_pct": roundi(100.0 * _damage["air"] / total), "head_pct": roundi(100.0 * _damage["head"] / total),
			"open_time": snappedf(_open_time, 0.1), "reload_time": snappedf(_reload_time, 0.1), "techniques": _techniques, "hits_taken": _hits_taken, "damage_taken": _damage_taken}))
	Story.auto_skip = false
	await finish()


func _read_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--boss="):
			_boss_id = arg.trim_prefix("--boss=")
		elif arg.begins_with("--weapon="):
			_weapon_id = arg.trim_prefix("--weapon=")
		elif arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--capture="):
			_capture_every = maxf(0.0, float(arg.trim_prefix("--capture=")))
		elif arg == "--upgraded":
			_upgraded = true


func _open_yong() -> void:
	Story.auto_skip = true
	GameState.start_new_run(GameState.difficulties[1])
	level = Level.new()
	level.configure(load(YONG_LEVEL) as LevelData)
	add_child(level)
	await settle(30)
	player = level.player


func _arm() -> bool:
	var path := "res://data/weapons/%s%s.tres" % ["melee/" if _weapon_id.begins_with("melee_") else "", _weapon_id]
	var weapon := load(path) as WeaponData if ResourceLoader.exists(path) else null
	if weapon == null:
		push_error("[BossUpgrade] 沒有這把武器：%s" % path)
		return false
	if _upgraded:
		Progression.credits = 1000000
		for upgrade in Progression.upgrades_for(weapon):
			Progression.buy_upgrade(weapon, upgrade)
	player.loadout.select(player.loadout.equip(weapon))
	player.loadout.refill_all()
	return true


## 目前要打的對手；打完了回傳 false。
func _find_enemy() -> bool:
	var alive: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and not (node as Enemy).is_dying():
			alive.append(node as Enemy)
	if _boss_id == "yong":
		for enemy in alive:
			if enemy.data.id != &"yong":
				enemy.queue_free()  # 只量阿勇，叫來的押運手不算
			elif _enemy == null:
				_enemy = enemy
				_listen(enemy)
		if _enemy == null:
			push_error("[BossUpgrade] 帳房裡找不到阿勇")
			return false
		return is_instance_valid(_enemy) and str(_enemy.get("stage")) == "fight" and _enemy.health.current > _enemy.health.max_health * 0.25
	var alone := _boss_id == "reclaimer"
	while _met < (1 if alone else BRUTES) and alive.size() < (1 if alone else BRUTES_AT_ONCE):
		var side := 1.0 if _met % 2 == 0 else -1.0
		var tile := clampf(player.global_position.x / 16.0 + side * 9.0, _bounds.x / 16.0 + 1.0, _bounds.y / 16.0 - 1.0)
		var enemy := spawn_enemy("res://data/enemies/%s.tres" % _boss_id, tile)
		_met += 1
		if enemy.has_method(&"set_arena"):
			enemy.call(&"set_arena", Rect2(_bounds.x - 24.0, 0.0, _bounds.y - _bounds.x + 48.0, 320.0))
		_listen(enemy)
		alive.append(enemy)
	if alive.is_empty():
		return false
	_enemy = alive[0]
	for enemy in alive:
		if absf(enemy.global_position.x - player.global_position.x) < absf(_enemy.global_position.x - player.global_position.x):
			_enemy = enemy
	return true


func _listen(enemy: Enemy) -> void:
	enemy.health.damaged.connect(_on_enemy_damaged.bind(enemy))
	enemy.hurtbox.hit_blocked.connect(func(_info: DamageInfo) -> void: _blocked += 1)


# ---------------------------------------------------------------------------
# 機器人
# ---------------------------------------------------------------------------

## 對手露出破綻：出完招站不穩的那一段。
static func _is_open(enemy: Enemy) -> bool:
	return enemy.fsm.current in OPEN_STATES


func _is_warning() -> bool:
	return _enemy.fsm.current in [&"windup", &"dash_windup", &"blink_aim"]


func _is_striking() -> bool:
	return _enemy.fsm.current in [&"act", &"dash", &"leap"]


func _drive(delta: float) -> void:
	var px := player.global_position.x
	var ex := _enemy.global_position.x
	var gap := absf(px - ex)
	var side := -1.0 if px <= ex else 1.0
	var melee := player.loadout.active_weapon().is_melee()
	var reach := BLADE_REACH if melee else _gun_distance()
	var goal := ex + side * reach
	var jump := false
	var dash := false
	if _is_open(_enemy):
		# 破綻：繞到背後，跳起來從上面打。
		goal = ex - _enemy.facing * minf(reach, GUN_NEAR)
		var behind := signf(px - ex) == -float(_enemy.facing)
		dash = not behind and gap < 60.0
		jump = behind and gap < 70.0 and player.is_on_floor() and not melee and not player.loadout.is_reloading()
	elif _is_warning() and gap < DANGER + reach * 0.5:
		goal = ex + side * (DANGER + 40.0)
	elif player.loadout.is_reloading():
		goal = ex + side * (reach + RELOAD_BACK_OFF)
	if melee and not _is_warning() and not _is_striking() and gap > 45.0 and gap < 200.0:
		dash = true  # 拿刀要自己追上去
	if _is_striking() and gap < DANGER:
		dash = gap < 60.0  # 穿過去，落到牠背後
		jump = not dash and _boss_id == "reclaimer"
	if _shot_close():
		jump = true
	if goal < _bounds.x or goal > _bounds.y:
		goal = ex - side * reach  # 退到牆邊了，換到另一側
		dash = dash or gap < 50.0
	goal = clampf(goal, _bounds.x, _bounds.y)
	if _rail_at(px):  # 腳下的電軌要通電了：往最近的安全處走，來不及就跳
		goal = _off_the_rails(px)
		jump = absf(goal - px) < 40.0
	elif _rail_at(px + signf(goal - px) * 20.0):  # 前面那段正在通電：停在邊上等
		goal = px
		dash = false
	dash = dash and _dash_cooldown <= 0.0
	if dash:
		_dash_cooldown = 0.8
	_press_move(goal - px, dash, ex)
	_set_action(&"jump", jump or _blocked_ahead(goal - px))
	_aim_and_attack(delta, melee, gap)


## 散佈剛好打滿對手身體的距離；散佈小的槍站得遠。
func _gun_distance() -> float:
	var weapon := player.loadout.active_weapon()
	var half := deg_to_rad(weapon.spread_degrees * 0.5 + weapon.random_spread_degrees)
	return clampf(BODY_HALF / tan(half), GUN_NEAR, GUN_FAR) if half > 0.0 else GUN_FAR


func _shot_close() -> bool:
	for child: Node in ProjectilePool.container().get_children():
		var shot := child as Projectile
		if shot == null or not shot.active or shot.team != Combat.Team.ENEMY:
			continue
		var gap := shot.global_position.x - player.global_position.x
		if absf(gap) < 40.0 and signf(-gap) == signf(shot.velocity.x) and absf(shot.global_position.y - (player.global_position.y - 20.0)) < 26.0:
			return true
	return false


## 這個位置的電軌正在預警或通電。
func _rail_at(x: float) -> bool:
	for node in level._entities.get_children():
		var rail := node as ElectricRail
		if rail != null and rail.state != ElectricRail.State.IDLE and x > rail.rect.position.x - 8.0 and x < rail.rect.end.x + 8.0:
			return true
	return false


func _off_the_rails(x: float) -> float:
	for step in range(1, 24):
		for way: float in [-1.0, 1.0]:
			var spot := x + way * step * 12.0
			if spot > _bounds.x and spot < _bounds.y and not _rail_at(spot):
				return spot
	return x


func _blocked_ahead(offset: float) -> bool:
	if absf(offset) < 8.0:
		return false
	var probe := PhysicsRayQueryParameters2D.create(player.global_position + Vector2(0, -8), player.global_position + Vector2(signf(offset) * 14.0, -8), Layers.WORLD)
	return not player.get_world_2d().direct_space_state.intersect_ray(probe).is_empty()


func _press_move(offset: float, dash: bool, enemy_x: float) -> void:
	var dir := 0.0 if absf(offset) < 4.0 else signf(offset)
	if dash:
		dir = -1.0 if enemy_x < player.global_position.x else 1.0
	_set_action(&"move_left", dir < 0.0)
	_set_action(&"move_right", dir > 0.0)
	_set_action(&"dash", dash)


## 槍瞄頭；刀對著身體，一下一下點。
func _aim_and_attack(delta: float, melee: bool, gap: float) -> void:
	var target := _enemy.hurtbox.center()
	if not melee:
		for part in _enemy.hurtbox.parts:
			if part.part_id == &"head" and part.enabled:
				target = part.center()
	var direction := (target - player.muzzle_position()).normalized()
	for pair: Array in [[&"aim_right", maxf(0.0, direction.x)], [&"aim_left", maxf(0.0, -direction.x)], [&"aim_down", maxf(0.0, direction.y)], [&"aim_up", maxf(0.0, -direction.y)]]:
		if float(pair[1]) > 0.01:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])
	if melee:
		_tap = fmod(_tap + delta, 0.12)
		_set_action(&"shoot", gap < BLADE_REACH + 22.0 and _tap < 0.05 and not _is_warning())
	else:
		_set_action(&"shoot", gap < 320.0)


func _set_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release_all() -> void:
	for action: StringName in [&"move_left", &"move_right", &"jump", &"dash", &"shoot", &"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		Input.action_release(action)


# ---------------------------------------------------------------------------
# 紀錄
# ---------------------------------------------------------------------------

func _count_technique() -> void:
	var melee := player.melee
	var now := not melee.paid_tail.is_empty() and melee.index >= 0 and melee.index < melee.chain.size() and str(melee.chain[melee.index]) == melee.paid_tail
	if now and not _in_technique:
		_techniques += 1
	_in_technique = now


func _on_player_damaged(info: DamageInfo) -> void:
	_hits_taken[info.source_id] = int(_hits_taken.get(info.source_id, 0)) + 1
	_damage_taken += info.amount


func _on_enemy_damaged(info: DamageInfo, enemy: Enemy) -> void:
	var offset := player.global_position.x - enemy.global_position.x
	_strikes += 1
	_reach_sum += absf(offset)
	_damage["all"] += info.amount
	_damage["open"] += info.amount if _is_open(enemy) else 0
	_damage["back"] += info.amount if signf(offset) == -float(enemy.facing) else 0
	_damage["air"] += info.amount if not player.is_on_floor() else 0
	_damage["head"] += info.amount if info.part == &"head" else 0
