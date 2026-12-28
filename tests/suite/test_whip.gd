class_name WhipSuite
extends EnemySuiteBase
## 鞭身（NE-653）：拿在手上時長度固定、沒有尖角、接在手上、鞭梢真的到得了招式的距離；捲住人時不鬆脫。
## 設了環境變數 NEST_EGG_WHIP_DUMP=<路徑> 會把每一格的節點寫成 JSON，畫成圖逐格看。

const LENGTH_ERROR := 0.01
const RING := 5.4  # 從握把到鞭梢一路轉同一邊超過這麼多，看起來就是在半空打一個圈
const SHARPEST := 2.0
const LET_GO_STEP := 40.0  # 停手後鞭梢一格最多走幾像素
const FLICKER := 14.0  # 一格走這麼多、下一格又走回頭這麼多，就是在閃

var _player: Player
var _frames: Array[Dictionary] = []


func run() -> void:
	for face: int in [1, -1]:
		await _test_combo(face)
		for step in [2, 3]:
			await _test_let_go(face, step)
		await _test_moving(face)
		await _test_guard(face)
		await _test_catch(face)
	AimInput.using_gamepad = false
	var dump := OS.get_environment("NEST_EGG_WHIP_DUMP")
	if dump != "":
		FileAccess.open(dump, FileAccess.WRITE).store_string(JSON.stringify(_frames))


func _arm(face: int) -> void:
	await open_level(10.0)
	_player = level.player
	_player.loadout.equip(_weapon("melee_whip"))
	_aim(_player, Vector2(face, 0.0))
	_player._melee_cooldown_left = 0.0
	await physics_frames(45)


## 看著鞭子過 count 格；每一格都要一樣長、沒有尖角、接在手上。
func _watch(label: String, count: int, until := Callable()) -> void:
	var held := _player._visual.melee_held()
	var full := _player.loadout.active_weapon().melee_length * MeleeHeld.WHIP_LENGTH
	var worst_length := 0.0
	var sharpest := 0.0
	var sharp_at := ""
	var root_gap := 0.0
	var sunk := 0.0
	var cusp := 0.0
	var ring := 0.0
	var ring_at := ""
	for tick in count:
		await physics_frames(1)
		var whip := held.whip()
		var total := 0.0
		var points: Array = []
		for i in SoftWhip.NODES:
			points.append([snappedf(whip.node(i).x - _player.global_position.x, 0.01), snappedf(whip.node(i).y - _player.global_position.y, 0.01)])
			if i > 0:
				total += whip.node(i).distance_to(whip.node(i - 1))
		var turned := Vector3.ZERO  # 從握把走到鞭梢：現在轉到哪、最低、最高
		for i in range(2, SoftWhip.NODES):
			var turn := (whip.node(i - 1) - whip.node(i - 2)).angle_to(whip.node(i) - whip.node(i - 1))
			turned.x += turn if whip.node(i - 1).y < whip.floor_y - 3.0 else 0.0  # 躺在地上往回疊不算
			turned = Vector3(turned.x, minf(turned.y, turned.x), maxf(turned.z, turned.x))
		if turned.z - turned.y > ring:
			ring = turned.z - turned.y
			ring_at = "%s %.2f" % [_player.melee_pose(), _player.melee_pose_progress()]
		worst_length = maxf(worst_length, absf(total / full - 1.0))
		if whip.sharpest() > sharpest:
			sharpest = whip.sharpest()
			sharp_at = "%s %.2f" % [_player.melee_pose(), _player.melee_pose_progress()]
		var shown := whip.between(0.5)  # 螢幕上看到的是兩格之間補出來的那一條
		for i in range(1, SoftWhip.NODES):
			sunk = maxf(sunk, shown[i].y - whip.floor_y)
			if i > 1 and shown[i].y < whip.floor_y - 3.0 - absf(shown[0].y - whip.node(0).y):  # 落地那一格整條跟著手差半格，貼地對折的地方不算半空中
				cusp = maxf(cusp, absf((shown[i - 1] - shown[i - 2]).angle_to(shown[i] - shown[i - 1])))
		root_gap = maxf(root_gap, whip.node(0).distance_to(held._origin + held._direction * held._tip))
		_frames.append({"label": label, "pose": _player.melee_pose(), "at": _player.melee_pose_progress(), "nodes": points, "x": _player.global_position.x, "held": whip.held_point().distance_to(_player.whip_catch.snag_point()) if _player.whip_catch.is_wrapped() else -1.0, "far": whip.node(0).distance_to(_player.whip_catch.snag_point()) if _player.whip_catch.is_wrapped() else -1.0, "sharp": whip.sharpest()})
		if until.is_valid() and until.call():
			break
	check(worst_length <= LENGTH_ERROR, "鞭子%s 每一格一樣長（最多差 %.4f）" % [label, worst_length])
	check(sharpest <= SHARPEST, "鞭子%s 沒有尖角（最急 %.2f 倍，%s）" % [label, sharpest, sharp_at])
	check(sunk <= 0.5, "鞭子%s 沒有穿到地面下（%.1f）" % [label, sunk])
	check(cusp <= 0.9, "鞭子%s 半空中沒有折角（最急 %.2f 弧度）" % [label, cusp])
	if label.begins_with("連"):
		check(ring <= RING, "鞭子%s 沒有繞成一個圈（轉了 %.2f 弧度，%s）" % [label, ring, ring_at])
	check(root_gap <= 0.01, "鞭子%s 一直接在握把上（%.3f）" % [label, root_gap])


func _test_combo(face: int) -> void:
	await _arm(face)
	var side := " %d" % face
	await _watch("垂著" + side, 30)
	for step in 4:
		_player._try_melee()
		var attack: Dictionary = _player._melee_attack
		var reach := {"gap": INF}
		await _watch("連招%d%s" % [step + 1, side], 90, func() -> bool:
			if _player._melee_phase == Player.MeleePhase.ACTIVE:
				var chest := _player.global_position + Vector2(0.0, -Player.BODY_SIZE.y * 0.55)
				reach.gap = minf(reach.gap, float(attack["range"]) - (_player._visual.melee_held().whip().tip() - chest).x * face)
			return _player._melee_phase == Player.MeleePhase.NONE)
		check(reach.gap <= float(attack["range"]) * 0.15, "鞭子連招%d%s 鞭梢到得了招式的距離（差 %.1f）" % [step + 1, side, reach.gap])
	await _watch("收招" + side, 90)
	_player.loadout.refill_all()
	_player._try_melee()
	await _watch("連著按" + side, 200, func() -> bool:  # 不等收完就接下一下，和玩的時候一樣
		_player.melee.commands.queue_command()
		return false)
	await _watch("收招" + side, 140)
	var rested := _player._visual.melee_held().whip().tip()
	await physics_frames(20)
	check(_player._visual.melee_held().whip().tip().distance_to(rested) < 1.5, "鞭子收招後靜得下來%s（20 格走了 %.2f）" % [side, _player._visual.melee_held().whip().tip().distance_to(rested)])
	await end_level(level)


## 連到第 step 下就停手：鞭子落地之後不能在地上左右跳。
func _test_let_go(face: int, step: int) -> void:
	await _arm(face)
	for swing in step:
		_player._try_melee()
		await _watch("停手前 %d %d" % [step, face], 90, func() -> bool: return _player._melee_phase == Player.MeleePhase.NONE)
	var last := {"tip": _player._visual.melee_held().whip().tip(), "step": 0.0, "way": Vector2.ZERO, "flicker": 0}
	await _watch("停在第 %d 下 %d" % [step, face], 60, func() -> bool:
		var tip := _player._visual.melee_held().whip().tip()
		var way: Vector2 = tip - last.tip
		last.step = maxf(last.step, way.length())
		if minf(way.length(), last.way.length()) > FLICKER and way.dot(last.way) < 0.0:
			last.flicker += 1
		last.way = way
		last.tip = tip
		return false)
	check(last.step <= LET_GO_STEP and last.flicker == 0, "鞭子停在第 %d 下 %d 落地不會跳來跳去（一格最多 %.1f，來回 %d 次）" % [step, face, last.step, last.flicker])
	await end_level(level)


func _test_moving(face: int) -> void:
	await _arm(face)
	Input.action_press(&"move_right" if face > 0 else &"move_left")
	await _watch("拖著走 %d" % face, 50)
	Input.action_release(&"move_right" if face > 0 else &"move_left")
	_aim(_player, Vector2(-face, 0.0))
	await _watch("轉身 %d" % face, 40)
	Input.action_press(&"jump")
	var air := {"high": 0.0, "low": -INF}
	await _watch("跳 %d" % face, 60, func() -> bool:
		if not _player.is_on_floor():
			air.high = maxf(air.high, -_player.velocity.y)
			air.low = maxf(air.low, _player._visual.melee_held().whip().tip().y - _player.global_position.y)
		return false)
	check(air.high > 0.0 and air.low > 10.0, "鞭子跳起來 %d 會垂到腳底下，不會平躺在半空中（低 %.1f）" % [face, air.low])
	Input.action_release(&"jump")
	await end_level(level)


func _test_guard(face: int) -> void:
	await _arm(face)
	PadInput.press(&"block")
	await _watch("格擋 %d" % face, 60)
	PadInput.release(&"block")
	await end_level(level)


func _test_catch(face: int) -> void:
	await _arm(face)
	var foe := _dummy(70.0 * face)
	await physics_frames(3)
	PadInput.press(&"melee")
	await _watch("捲過去 %d" % face, 300, func() -> bool:
		foe.position.x = _player.position.x + 70.0 * face  # 第一下會把他打退；電腦忙的時候停頓拉長、退得更遠，這裡只量捲不捲得住
		return _player.whip_catch.is_wrapped())
	check(_player.whip_catch.is_wrapped(), "鞭子長按捲得住人 %d" % face)
	var loose := {"gap": 0.0, "ticks": 0}
	var follow := func() -> bool:
		if _player.whip_catch.is_wrapped():
			loose.ticks += 1
			if loose.ticks > 1 and _player._visual.melee_held()._coil.is_finite():
				var gap: float = _player._visual.melee_held().whip().held_point().distance_to(_player._visual.melee_held()._coil)
				loose.gap = maxf(loose.gap, _player._visual.melee_held().whip().held_point().distance_to(_player._visual.melee_held()._coil))
		return false
	await _watch("捲住 %d" % face, 40, follow)
	PadInput.release(&"melee")
	await _watch("拉人 %d" % face, 60, follow)
	check(loose.gap <= 1.5, "鞭子捲住的那一點一直貼著他 %d（最多離 %.1f）" % [face, loose.gap])
	check(is_instance_valid(foe), "被拉的人還在 %d" % face)
	await end_level(level)


func _weapon(id: String) -> WeaponData:
	var weapon := load("res://data/weapons/melee/%s.tres" % id.get_slice(":", 0)) as WeaponData
	if id.contains(":"):
		weapon = weapon.duplicate() as WeaponData
		weapon.melee_profile = id.get_slice(":", 1)
	return weapon


func _aim(player: Player, dir: Vector2) -> void:
	AimInput.using_gamepad = true
	AimInput._last_stick_dir = dir.normalized()
	player.aim_dir = dir.normalized()
	player.facing = 1 if dir.x >= 0.0 else -1


func _dummy(offset_px: float) -> Enemy:
	var enemy := spawn(GRUNT_PATH, 10.0)
	enemy.position = Vector2(level.player.global_position.x + offset_px, FLOOR_Y)
	enemy.data = enemy.data.duplicate()
	enemy.data.detect_range = 0.0
	enemy.data.attack_range = 0.0
	enemy.data.move_speed = 0.0
	enemy.health.setup(999, 0.0)
	return enemy
