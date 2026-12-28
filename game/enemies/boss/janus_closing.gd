class_name JanusClosing
extends Node2D
## 守門人第三段「下班」（NE-608）：門架照程式關門，兩邊的夾臂往中間收，他還綁在裡面。
## 兩邊輪流夾：站到正在夾的那一邊，兩手把夾臂往外頂，他才騰得出手解安全帶。每一條解到一半，機器換另一邊夾，人也要換邊。
## 頂著的時候掃描臂還會掃：低的要放手跳開，高的要放手蹲下。夾臂的油管打破，那一邊會鬆四秒，一邊一次。
## 收到底的話機器自己彈開，他嚇到、重新解這一條，不會死。

signal strap_opened

const PROMPT := {"zh": "{interact} 把夾臂頂住", "ja": "{interact} アームを押さえる", "en": "{interact} Hold the arm back"}
const STRAP_TIME := 4.5
const CLOSE_TIME := 7.0
const OPEN_SPEED := 0.6
## 換階段的演出：兩隻夾臂降到椅子的高度（多低），從前後夾住椅子（各收了多少）；收得比平常快。
const GRIP_DROP := 17.0
const GRIP_BACK := 1.0
const GRIP_FRONT := 1.48
const GRIP_SPEED := 1.6
const DROP_SPEED := 40.0
## 演出最後兩隻一起合上、彈開有多快（每秒收多少）。
const SHUT_SPEED := 8.0
## 合上之前先往外張開這麼多，看得出來它在使勁。
const SHUT_WINDUP := -0.55
const SPRING_SPEED := 4.0
const SPRING_TIME := 0.4
const PROP_REACH := 20.0
const SIDE_AT := 50.0
const CLAMP_Y := -54.0
## 機器轉向時夾臂留在原地，前後對調：夾到底的位置在這段時間裡換過去。
const TURN_TIME := 0.3
const HOSE_BOX := Vector2(16.0, 14.0)
const SLACK_TIME := 4.0
## 樑往兩側伸出來、夾臂放下來要多久。
const RAIL_TIME := 0.6
const SCAN_EVERY := 3.6
const SCAN_WARN := 1.0
const SCAN_SWEEP := 0.4
const SCAN_REACH := 150.0
const LOW_SCAN := 8.0

var active := false
## 夾臂已經伸出來了（換階段的演出先伸，之後門架再開到關門的位置）。
var unfolded := false
## 演出時夾住他的椅子了；放開以後兩邊退回去，之後才換她來頂。
var gripping := false:
	set(value):
		_let_go = gripping and not value
		gripping = value
## 演出最後兩隻夾臂在他前後合起來，地上亮出接下來會被打到的範圍（0～1）。
var shutting := false
var warning := 0.0
## 左、右夾臂各收了多少：0＝全開，1＝收到底。
var closed: Array[float] = [0.0, 0.0]
## 現在夾的是哪一邊（0 左、1 右）。
var pushing := 0
var strap := 0.0
var straps := 3

var _boss: JanusBoss
var _gantry: JanusGantry
## 左、右哪一隻現在在他前面（0～1，轉向時慢慢換）。
var _near: Array[float] = [0.0, 1.0]
var _slack: Array[float] = [0.0, 0.0]
var _swapped := false
var _time := 0.0
var _hoses: Array[Hurtbox] = []
var _hose_cut := [false, false]
var _prompt: WorldPrompt
var _strike: BossStrikeArea
var _scan_time := 0.0
var _scan_count := 0
var _scan_head_start := 0.0
var _rebound := 0.0
var _creak := 0.0
var _drop := 0.0
var _let_go := false
## 他出來以後夾臂往兩邊收回頂梁裡。
var _folding := false


func setup(boss: JanusBoss) -> void:
	_boss = boss
	_gantry = boss.gantry
	name = "Closing"
	for i in 2:
		var health := HealthComponent.new()
		add_child(health)
		health.setup(4, 0.0)
		var hose := Hurtbox.new()
		add_child(hose)
		hose.setup(Combat.Team.ENEMY, health, HOSE_BOX)
		hose.hit_material = &"metal"
		hose.monitorable = false
		health.died.connect(func(_info: DamageInfo) -> void: _cut_hose(i))
		_hoses.append(hose)
	_strike = BossStrikeArea.new()
	add_child(_strike)
	_strike.setup(Combat.Team.ENEMY, &"janus_scan")
	_prompt = WorldPrompt.new()
	_prompt.text = str(PROMPT.get(Story.language, PROMPT["zh"]))
	_prompt.voice = TextTraffic.Voice.KEY_MOVE
	_prompt.radius = 90.0
	_prompt.reach_check = func() -> bool: return _propped_arm() == pushing
	_prompt.offset = Vector2(0.0, -JanusGantry.TOP - 6.0)
	_prompt.enabled = false
	add_child(_prompt)


## 樑往兩邊伸、夾臂從上面放下來。已經伸著就不再來一次；收到一半就從那裡再伸出去。
func unfold() -> void:
	if unfolded and not _folding:
		return
	unfolded = true
	_folding = false


func _physics_process(delta: float) -> void:
	if active or not unfolded:
		return
	if _folding:
		_time -= delta
		for i in 2:
			closed[i] = move_toward(closed[i], 0.0, delta * SPRING_SPEED)
		unfolded = _time > 0.0
		_pose_arms(delta)
		_gantry.refresh()
		return
	_time += delta
	var held := gripping and _time > RAIL_TIME
	_drop = move_toward(_drop, GRIP_DROP if held else 0.0, delta * DROP_SPEED)
	warning = move_toward(warning, 1.0 if shutting else 0.0, delta * 5.0)
	for i in 2:
		if shutting:
			closed[i] = move_toward(closed[i], 1.0, delta * SHUT_SPEED)
			continue
		var grip := GRIP_FRONT if (i == 1) == (_boss.facing > 0) else GRIP_BACK
		closed[i] = move_toward(closed[i], grip if held and _drop >= GRIP_DROP else 0.0 if held or not _let_go else SHUT_WINDUP, delta * GRIP_SPEED * (1.6 if _let_go else 1.0))
	_pose_arms(delta)


## 地上亮起接下來會被打到的範圍：掃描臂掃得到的那一段；掃描臂壞了就是兩隻夾臂中間。
func danger_span() -> Vector2:
	if _boss.gantry.scanner_gone:
		return Vector2(-SIDE_AT, SIDE_AT)
	var lens := _boss.to_local(_boss.gantry.scan_point()).x
	return Vector2(lens, lens + _boss.facing * SCAN_REACH)


func start(p_straps: int) -> void:
	active = true
	gripping = false
	_drop = 0.0
	if not unfolded:
		unfold()
	straps = p_straps
	strap = 0.0
	_swapped = false
	var target := _boss._target()
	pushing = 1 if target != null and target.global_position.x > _boss.global_position.x else 0
	_scan_time = 0.0
	_scan_head_start = SCAN_EVERY - SCAN_WARN - SCAN_SWEEP if shutting else 0.0  # 剛剛才亮過範圍：直接從預兆接下去
	_rebound = SPRING_TIME if shutting else 0.0
	shutting = false
	warning = 0.0
	_prompt.enabled = true
	for i in 2:
		_hoses[i].set_deferred(&"monitorable", not _hose_cut[i])


func stop() -> void:
	active = false
	_folding = unfolded
	_time = minf(_time, RAIL_TIME)
	gripping = false
	shutting = false
	_prompt.enabled = false
	_strike.disarm()
	for hose in _hoses:
		hose.set_deferred(&"monitorable", false)


## 她站在哪一邊的夾臂底下：-1 左、1 右、0 都不是。
func propped_side() -> int:
	var player := _boss._target() as Player
	if player == null or player.state != Player.State.NORMAL or player.is_crouching or not player.is_on_floor():
		return 0
	var dx := player.global_position.x - _boss.global_position.x
	return int(signf(dx)) if absf(absf(dx) - SIDE_AT) <= PROP_REACH and absf(player.global_position.y - _boss.global_position.y) < 10.0 else 0


func _propped_arm() -> int:
	return [0, -1, 1][propped_side() + 1]


func is_propping() -> bool:
	return active and _propped_arm() == pushing and Input.is_action_pressed(&"interact") and not GameplayLock.is_locked()


func tick(delta: float) -> void:
	_time += delta
	_rebound = maxf(0.0, _rebound - delta)
	for i in 2:
		_slack[i] = maxf(0.0, _slack[i] - delta)
	var held := is_propping()
	if held:
		(_boss._target() as Player).carry.brace(propped_side())
	if held or _slack[pushing] > 0.0:
		closed[pushing] = maxf(0.0, closed[pushing] - delta * (0.2 if held else 0.35))
		strap += delta
		_creak -= delta
		if held and _creak <= 0.0:
			_creak = 0.8
			Sfx.play(&"gate_clamp_hold")
	elif _rebound <= 0.0:
		closed[pushing] += delta / CLOSE_TIME
	else:
		closed[pushing] = maxf(0.0, closed[pushing] - delta * SPRING_SPEED)
	closed[1 - pushing] = maxf(0.0, closed[1 - pushing] - delta * OPEN_SPEED)
	if strap >= STRAP_TIME * 0.5 and not _swapped:
		_swap_arm()
	if strap >= STRAP_TIME:
		strap = 0.0
		_swapped = false
		straps -= 1
		strap_opened.emit()
		if not active:
			return
	if closed[pushing] >= 1.0 and _rebound <= 0.0:
		strap = 0.0
		_swapped = false
		_rebound = 1.2
		_boss.gantry.shake = 2.0
		Sfx.play(&"gate_clamp_shut")
		Feel.shake_strength(4.0, 0.25)
	_scan(delta)
	_pose_arms(delta)


## 機器換另一邊夾：換邊的那一下，新的那隻先頓一下、噴氣，人才知道要往哪裡跑。
func _swap_arm() -> void:
	_swapped = true
	pushing = 1 - pushing
	_boss.gantry.shake = 1.0
	Fx.dust(to_global(_clamp_at(pushing)), 5, 60.0)
	Sfx.play(&"steam_burst", -8.0)


## 滑座的中心（本地座標）：她頂的就是這裡。
func _clamp_at(index: int) -> Vector2:
	var arm := _gantry.arms.side(_side_of(index))
	return Vector2(_gantry.facing * _side_of(index) * arm.x, arm.y)


## 左（0）、右（1）那一隻在機器上是後面（-1）還是前面（1）。
func _side_of(index: int) -> int:
	return (1 if index == 1 else -1) * _gantry.facing


## 把兩邊收了多少換成夾臂的姿勢；油管跟著走。
func _pose_arms(delta: float) -> void:
	var out := smoothstep(0.0, 1.0, _time / RAIL_TIME) if unfolded else 0.0
	for i in 2:
		var side := _side_of(i)
		_near[i] = move_toward(_near[i], 1.0 if side > 0 else 0.0, delta / TURN_TIME)
		var strain := sin(_time * 47.0) * 0.025 if active and i == pushing and _rebound <= 0.0 else 0.0
		_gantry.arms.pose(side, out, CLAMP_Y + _drop, closed[i] + strain, _near[i])
		_gantry.arms.side(side).cut = _hose_cut[i]
		_hoses[i].position = _clamp_at(i) + Vector2(-side * _gantry.facing, 1.0) * _gantry.arms.hose_point(side)


func _cut_hose(index: int) -> void:
	_hose_cut[index] = true
	_slack[index] = SLACK_TIME
	_hoses[index].set_deferred(&"monitorable", false)
	Fx.sparks(_hoses[index].center(), Palette.WARNING, 12, 180.0, 0.4, Vector2.UP, 1.4, 260.0)
	Sfx.play(&"steam_burst", -4.0)


## 掃描頭壞了就沒有光；沒壞的話朝她那一邊掃，一低一高。
func _scan(delta: float) -> void:
	var gantry := _boss.gantry
	if gantry.scanner_gone:
		return
	var before := _scan_time
	_scan_time += delta + _scan_head_start
	_scan_head_start = 0.0
	if before == 0.0 or _scan_time >= SCAN_EVERY:
		_scan_time = fmod(_scan_time, SCAN_EVERY)
		_scan_count += 1
		_strike.disarm()
		var target := _boss._target()
		if target != null:
			_boss.facing = 1 if target.global_position.x >= _boss.global_position.x else -1
		gantry.scan_height = LOW_SCAN if _scan_count % 2 == 1 else 37.0
	var t := _scan_time - (SCAN_EVERY - SCAN_WARN - SCAN_SWEEP)
	if t < 0.0:
		return
	if t < SCAN_WARN:
		_boss.show_beam(SCAN_REACH, t / SCAN_WARN, true)
		return
	var extent := SCAN_REACH * (t - SCAN_WARN) / SCAN_SWEEP
	var box := _boss.scan_box(extent)
	if _strike.is_armed():
		_strike.reshape(box.size, box.get_center())
	else:
		_strike.arm(1, box.size, box.get_center())
		Sfx.play(&"gate_scan")
	_boss.show_beam(extent, 1.0, false)
