class_name JanusBoss
extends PatternBoss
## 第三章頭目「守門人 JANUS」（M5c 門禁大廳，NE-271）：約六十歲的用盡者被外接的門禁工作架困住，工作架一直把拒絕通行當命令。
## 玩家只打得動工作架的外部部件（盾架、掃描臂鎖、背上的通訊器）；人物本身是保護區，子彈與近戰打到他都會被擋下、沒有傷害。
## 血條是「門禁裝置穩定度」，歸零後工作架停住，要到他背後拔維修插銷才算停機（啟動機關頻道，門禁大廳寫入停機旗標）。
##
## 核心機制「遺忘迴圈」：有效部件受擊時，守門人有時忘了流程，下一招重複上一招（頭上出現問號、機臺顯示程式重播）；
## 重播一樣有完整預兆，連續重播不超過 replay_max 次。
## 招式（資料 data/bosses/janus.json 的 custom_kinds，這個類別實作）：
##   shield_bash  抬盾 1.0 秒、地上畫出前方扇區，往前推撞；撲空（閃開或格擋）時盾鎖露出，有效盾擊撲空 crack_misses 次後盾架裂開
##   scan_sweep   掃描臂 0.8 秒畫出一條水平線（低線跳過、高線蹲過）再往外掃；蓄力時近戰打橙色臂鎖會中斷，繞到背後也能用子彈打斷
##   scan_rewind  第二階段才有的「倒帶」：程式往回跑，低線往外掃完，停一拍換成高線，從最遠端往回掃到臂前；
##                預兆兩聲嗶（第二聲較低），先亮低線、再亮帶回頭箭頭的高線。跳過低線再蹲、打斷臂鎖、繞背、
##                或貼近他（回程最晚到）都躲得掉；站在最遠端最危險
##   call_backup  背上的通訊器閃 0.8 秒後叫來一台巡檢器（最多 max_backup 台、含頭目同屏最多 max_alive 個）；打壞通訊器就不再增援
## 工作架很重，轉身要 turn_delay 秒：撲空或被打斷後繞到背後，就是打通訊器與臂鎖的空檔。
## 盾裂、通訊器壞、剩餘穩定度存在故事旗標（重試、死亡與續玩都保留，不重抽已破的部件）；持久世界的損血不另外套用。
## 守門人的人物骨架與外接工作架各自繪製。工作架貼圖由頭目資料指定。

const CONFIG_KEY := JanusConfig.CONFIG_KEY
const SHIELD := &"shield"
const SHIELD_LOCK := &"shield_lock"
const ARM_LOCK := &"arm_lock"
const COMM := &"comm"
## 掃描光束的亮度（兩個階段同一個強度）：本體看得清楚、泛光只在線的兩三倍寬內，不過曝。
const SCAN_GLOW := 1.4
## 背上螢幕的字離頭上「！」至少這麼遠。
const MARK_CLEARANCE := 5.0
## 工作架停住後，玩家要站在插銷多近才拔得到。
const PIN_REACH := Vector2(30.0, 40.0)
const FADE_TIME := 1.2
const QUESTION_TIME := 1.6
const FRAME_ATLAS_SIZE := Vector2(256, 272)
const FRAME_SUPPORT := Rect2(4, 4, 100, 260)
const FRAME_SHIELD := Rect2(112, 4, 32, 136)
const FRAME_SHIELD_CRACKED := Rect2(152, 4, 32, 136)
const FRAME_COMM := Rect2(192, 4, 40, 96)
const FRAME_COMM_BROKEN := Rect2(192, 108, 40, 96)
const FRAME_SCANNER := Rect2(112, 150, 112, 32)
const FRAME_PIN := Rect2(112, 194, 16, 24)

## 純資料類別保留相同 defaults；不讓 Enemy 衍生腳本持有 static 快取。
const DEFAULTS := JanusConfig.DEFAULTS

## 弱點鎖扣（NE-564）的鋼色：和閘門門框同一套。
const CLASP_STEEL := Color("3a414b")
const CLASP_EDGE := Color("66707c")
const CLASP_DARK := Color("1c2026")

var config: Dictionary = {}
var shield_misses := 0
var shield_cracked := false
var comm_broken := false
var halted := false
var pin_pulled := false
var _frame_texture: Texture2D

var _rng := RandomNumberGenerator.new()
var _replay_pending := false
var _replay_chain := 0
var _replaying := false
var _rolled_this_move := false
var _question_left := 0.0
var _turn_wait := 0.0
var _comm_hits := 0
var _whiff := false
var _bash_effective := false
var _bash_from := 0.0
## 這次盾擊碰到玩家了（打中或被格擋）：停下，不推進玩家身體裡。
var _bash_contact := false
var _scan_extent := 0.0
var _scan_height := 0.0
## 倒帶掃描到了回程（高線從最遠端往回）；預兆的第二聲嗶響過了。
var _scan_back := false
var _rewind_beeped := false
var _backups: Array[WeakRef] = []
var _strike: BossStrikeArea
var _pin_prompt: WorldPrompt
var _hinted_block := false
var _restoring := true
var _comm_exposed := false
var _last_stability := -1


## Completion belongs to the original stopped frame and its pulled pin.
func completed_channel() -> StringName:
	return pattern.gate_channel if pattern != null and halted and pin_pulled else &""


func _setup_states() -> void:
	config = _load_config(data.id)
	_rng.seed = int(config["seed"])
	super._setup_states()
	var artwork: Variant = pattern.hooks.get("work_frame_art", "")
	if artwork is String and artwork.begins_with("res://"):
		_frame_texture = RigLibrary.optional_texture(artwork)
		if _frame_texture != null and _frame_texture.get_size() != FRAME_ATLAS_SIZE:
			_frame_texture = null
	if _frame_texture == null and (not artwork is String or not artwork.is_empty()):
		push_warning("[JanusBoss] data/bosses/janus.json hooks.work_frame_art 貼圖遺失或尺寸錯誤 %s，使用線稿備援。" % str(artwork))
	fsm.add(&"halted", _halted_tick)
	_strike = BossStrikeArea.new()
	_strike.name = "Strike"
	add_child(_strike)
	_strike.setup(Combat.Team.ENEMY, &"janus_shield_bash")
	_strike.struck.connect(func(_result: Hurtbox.Result) -> void: _bash_contact = true)
	for id: StringName in _parts_by_id:
		_parts_by_id[id].hit_received.connect(_on_janus_part_hit.bind(id))
	EventBus.player_died.connect(_on_player_died)
	health.health_changed.connect(_on_stability_changed)
	_restore_from_flags()
	_restoring = false


static func _load_config(id: StringName) -> Dictionary:
	return JanusConfig.load_for(id)

## 讀回故事旗標：已停機就不再出現；盾裂、通訊器壞、剩餘穩定度照舊；穩定度 0 但還沒拔插銷就直接停住等拔。
func _restore_from_flags() -> void:
	if GameState.has_flag(_flag("disabled_flag")):
		queue_free()
		return
	shield_misses = clampi(int(GameState.get_flag(_flag("misses_flag"), 0)), 0, int(config["crack_misses"]))
	shield_cracked = shield_misses >= int(config["crack_misses"])
	comm_broken = GameState.has_flag(_flag("comm_flag"))
	var stability: Variant = GameState.get_flag(_flag("stability_flag"), null)
	if stability != null:
		var percent := clampi(int(stability), 0, 100)
		health.current = ceili(health.max_health * percent / 100.0)
		if percent == 0:
			health.is_dead = true
			_halt.call_deferred(false)
		else:
			_apply_phase(pattern.phase_for(_health_ratio()), false)
	_refresh_parts()


## 剩餘穩定度（百分比）寫進故事旗標；每跨過一成才要求存檔，不每發子彈都存。
func _on_stability_changed(current: int, maximum: int) -> void:
	if _restoring:
		return
	var percent := ceili(100.0 * current / float(maxi(1, maximum)))
	GameState.set_flag(_flag("stability_flag"), percent, _last_stability < 0 or percent / 10 != _last_stability / 10)
	_last_stability = percent


func _flag(key: String) -> StringName:
	return StringName(str(config[key]))


## 持久世界的損血不用：剩餘穩定度只存在故事旗標，免得重複扣。
func restore_lost_health(_lost: int) -> void:
	pass


func _implements_kind(kind: StringName) -> bool:
	return kind in [&"shield_bash", &"scan_sweep", &"scan_rewind", &"call_backup"]


# ---------------------------------------------------------------------------
# 醒來、轉身、遺忘迴圈
# ---------------------------------------------------------------------------

## 登場劇情（C10）看過、玩家走進大廳才醒；第一次輸給他之後，再見到時播一次敗北提示。
func _dormant_tick(delta: float) -> void:
	if halted:
		return
	if GameState.has_flag(_flag("wake_flag")):
		super._dormant_tick(delta)


func _wake() -> void:
	if _awake or halted or is_queued_for_deletion():
		return
	super._wake()
	if GameState.has_flag(_flag("lost_flag")):
		Story.play(_flag("defeat_hint"))


func _on_player_died(_cause: StringName) -> void:
	if _awake and not halted and is_inside_tree():
		GameState.set_flag(_flag("lost_flag"), true)


## 工作架很重：玩家跑到背後要 turn_delay 秒才轉過來；預兆與出招中不轉（招式方向在預兆開始就決定）。
func _face_target() -> void:
	var target := _target()
	if target == null or halted:
		return
	var side := 1 if target.global_position.x >= global_position.x else -1
	if side == facing:
		_turn_wait = 0.0
		return
	if fsm.is_in(&"windup") or fsm.is_in(&"act") or fsm.is_in(&"yanked"):
		return
	_turn_wait += get_physics_process_delta_time()
	if _turn_wait >= float(config["turn_delay"]) or fsm.is_in(&"intro"):
		facing = side
		_turn_wait = 0.0


func is_target_in_front() -> bool:
	var target := _target()
	return target != null and signf(target.global_position.x - global_position.x) == float(facing)


## 遺忘迴圈：有重播等著就重複上一招（同樣完整預兆），連續不超過 replay_max 次；否則照攻擊習慣選。
func choose_move() -> StringName:
	_rolled_this_move = false
	if _replay_pending and _last_move != &"" and _replay_chain < int(config["replay_max"]) \
			and (current_phase()["moves"] as Array).has(_last_move) and _move_usable(_last_move):
		_replay_pending = false
		_replay_chain += 1
		_replaying = true
		_question_left = QUESTION_TIME
		if not Story.was_seen(_flag("bark_repeat")):
			Story.play(_flag("bark_repeat"))
		return _last_move
	_replay_pending = false
	_replay_chain = 0
	_replaying = false
	return super.choose_move()


func is_replaying() -> bool:
	return _replaying


func replay_pending() -> bool:
	return _replay_pending


## 有效部件受擊：每一招最多擲一次（約三成）決定下一招要不要重播；通訊器另外累計耐久。
func _on_janus_part_hit(_info: DamageInfo, id: StringName) -> void:
	if halted:
		return
	if not _rolled_this_move and not _replay_pending and _last_move != &"":
		_rolled_this_move = true
		_replay_pending = _rng.randf() < float(config["replay_chance"])
	if id == COMM and not comm_broken:
		_comm_hits += 1
		if _comm_hits >= int(config["comm_hits"]):
			_break_comm()


# ---------------------------------------------------------------------------
# 部件：盾架、盾鎖、掃描臂鎖、通訊器
# ---------------------------------------------------------------------------

## 框架依資料決定的開關之外，守門人自己的規則：盾架裂開前擋子彈、裂開後打得動；盾鎖只在盾擊撲空的硬直露出；
## 通訊器只有玩家在他背後時打得到（正面的子彈會先碰到人物，被擋下），壞了就不在了。
## 格擋回呼只用在「整個擋下」的部位：近戰只會挑沒有格擋回呼的部位（裂開的盾、露出的盾鎖、蓄力中的臂鎖、背後的通訊器）。
func _refresh_parts() -> void:
	super._refresh_parts()
	if _parts_by_id.is_empty():
		return
	_comm_exposed = _player_behind()
	_set_part(SHIELD, shield_cracked, true, Callable() if shield_cracked else _armored_part_guard)
	_set_part(SHIELD_LOCK, _staggered and _whiff, _staggered and _whiff, Callable())
	_set_part(COMM, not comm_broken and _comm_exposed, not comm_broken, Callable() if _comm_exposed else _armored_part_guard)


func _set_part(id: StringName, open: bool, enabled: bool, guard: Callable) -> void:
	var part: Hurtbox = _parts_by_id.get(id)
	if part == null:
		return
	part.enabled = enabled and not halted
	part.guard = guard
	_part_open[id] = open and not halted


## 玩家在工作架背後（面向的反方向）。
func _player_behind() -> bool:
	var target := _target()
	return target != null and signf(target.global_position.x - global_position.x) == -float(facing)


## 臂鎖的打斷：正面射來的子彈有傷害但打不斷（臂鎖正面有護罩），近戰或從背後打才算；其餘照框架的打斷規則。
func _on_part_hit(info: DamageInfo) -> void:
	if info.part == ARM_LOCK and info.is_projectile and _hit_from_front(info):
		return
	super._on_part_hit(info)


## 部位判定沒有骨頭時，位置依面向左右翻（資料的 offset 以面向右為準）。
func _update_hurt_parts() -> void:
	super._update_hurt_parts()
	for entry in _parts:
		if entry["bone"] == &"":
			var offset: Vector2 = entry["offset"]
			hurtbox.move_part(entry["box"], Vector2(offset.x * facing, offset.y))


func _crack_shield() -> void:
	shield_cracked = true
	Fx.sparks(_part_point(SHIELD), Palette.WARNING, 14, 200.0, 0.4, Vector2(facing, -0.5), 1.4)
	Sfx.play(&"block", 0.0, 0.0, 0, 0.7)
	Feel.shake_strength(4.0, 0.25)
	EventBus.toast_requested.emit(JanusConfig.hint_for(config, "shield_cracked", Story.language))
	_refresh_parts()


func _break_comm() -> void:
	comm_broken = true
	GameState.set_flag(_flag("comm_flag"), true)
	Fx.sparks(_part_point(COMM), Palette.CYAN, 16, 220.0, 0.45, Vector2(-facing, -0.6), 1.6)
	Fx.flash_light(_part_point(COMM), Palette.CYAN, 90.0, 1.5, 0.25)
	Sfx.play(&"explosion_small", -4.0)
	EventBus.toast_requested.emit(JanusConfig.hint_for(config, "comms_broken", Story.language))
	if fsm.is_in(&"windup") and StringName(_move().get("kind", &"")) == &"call_backup":
		fsm.transition(&"recover")
	_refresh_parts()


func _part_point(id: StringName) -> Vector2:
	var part: Hurtbox = _parts_by_id.get(id)
	return part.center() if part != null else _center()


## 人物是保護區：子彈與近戰打到他只會被擋下（灰色火花），第一次附一句提示。
func _on_blocked(info: DamageInfo) -> void:
	_armor_hinted = true  # 框架的「裝甲擋下」提示換成守門人自己的
	super._on_blocked(info)
	var at := info.contact_point if info.contact_point.is_finite() else _center()
	Fx.sparks(at, Color(0.7, 0.72, 0.76), 3, 90.0, 0.15, Vector2(-facing, -0.3))
	if not _hinted_block:
		_hinted_block = true
		EventBus.toast_requested.emit(JanusConfig.hint_for(config, "protected", Story.language))


# ---------------------------------------------------------------------------
# 招式
# ---------------------------------------------------------------------------

func _custom_move_usable(id: StringName, kind: StringName) -> bool:
	var target := _target()
	if target == null:
		return false
	var params: Dictionary = pattern.moves[id].get("params", {})
	var dx := absf(target.global_position.x - global_position.x)
	var dy := absf(target.global_position.y - global_position.y)
	match kind:
		&"shield_bash":
			return is_target_in_front() and dy < 48.0 and dx <= float(params.get("front_range", 140.0))
		&"scan_sweep", &"scan_rewind":
			return is_target_in_front() and dy < 72.0 and dx <= float(params.get("reach", 170.0)) * 1.15
		&"call_backup":
			return not comm_broken and _living_backups() < int(params.get("max_backup", 2)) \
					and _living_backups() + 1 < int(params.get("max_alive", 3))
	return false


func _custom_windup_enter(kind: StringName) -> void:
	match kind:
		&"shield_bash":
			_bash_effective = is_target_in_front()
			Sfx.play(&"block", -6.0, 0.0, 0, 0.8)
		&"scan_sweep", &"scan_rewind":
			_scan_height = _param("height", 8.0)
			_scan_extent = 0.0
			_scan_back = false
			_rewind_beeped = false
			Sfx.play(&"beep", -8.0)
		&"call_backup":
			Sfx.play(&"beep", -6.0, 0.0, 0, 1.3)


## 倒帶掃描的第二聲嗶：預兆過半時響，比第一聲低，對應回程的高線。
func _custom_windup_tick(kind: StringName, _delta: float) -> void:
	if kind == &"scan_rewind" and not _rewind_beeped and _telegraph_left <= telegraph_seconds(_move_id) * 0.5:
		_rewind_beeped = true
		Sfx.play(&"beep", -8.0, 0.0, 0, 0.75)


func _custom_act_enter(kind: StringName) -> void:
	match kind:
		&"shield_bash":
			_bash_from = global_position.x
			_bash_contact = false
			_strike.source_id = &"janus_shield_bash"
			_strike.arm(int(_param("damage", 2)), Vector2(14, 40), Vector2(facing * (data.body_size.x * 0.5 + 6.0), -22))
			velocity.x = facing * _param("speed", 320.0) * _speed()
			Fx.dust(global_position, 8, 90.0)
			Sfx.play(&"dash", -4.0)
		&"scan_sweep", &"scan_rewind":
			_scan_extent = 0.0
			_strike.source_id = &"janus_scan"
			_strike.arm(int(_param("damage", 1)), Vector2(1, 6), _scan_center(0.0))
			Sfx.play(&"zap", -6.0)
		&"call_backup":
			_call_backup()


func _custom_act_tick(kind: StringName, delta: float) -> void:
	match kind:
		&"shield_bash":
			_bash_tick(delta)
		&"scan_sweep":
			_scan_tick()
		&"scan_rewind":
			_rewind_tick()
		_:
			fsm.transition(&"recover")


## 盾擊：往前推 distance 像素（撞牆或逾時就停）。沒打中玩家（閃開或格擋）就是撲空：盾鎖露出硬直，
## 有效盾擊（預兆開始時玩家在正面）的撲空次數存進旗標，滿 crack_misses 次盾架裂開。
func _bash_tick(delta: float) -> void:
	var travelled := absf(global_position.x - _bash_from)
	var distance := _param("distance", 80.0)
	_strike.reshape(Vector2(14, 40), Vector2(facing * (data.body_size.x * 0.5 + 6.0), -22))
	if travelled < distance and not _bash_contact and not is_on_wall() and fsm.time_in_state < 1.0:
		velocity.x = facing * minf(_param("speed", 320.0) * _speed(), (distance - travelled) / maxf(delta, 0.0001))
		return
	velocity.x = 0.0
	var landed := _strike.landed()
	_strike.disarm()
	if landed:
		fsm.transition(&"recover")
		return
	if _bash_effective and not shield_cracked:
		shield_misses = mini(shield_misses + 1, int(config["crack_misses"]))
		GameState.set_flag(_flag("misses_flag"), shield_misses)
		if shield_misses >= int(config["crack_misses"]):
			_crack_shield()
	_whiff = true
	Fx.sparks(_part_point(SHIELD_LOCK), Palette.WARNING, 6, 120.0, 0.25, Vector2(0, -1))
	fsm.transition(&"yanked")


## 掃描：一條固定高度的線從臂端往外延伸到 reach（sweep_time 秒），碰到牆就停。
func _scan_tick() -> void:
	var sweep := maxf(0.05, _param("sweep_time", 0.35) / _speed())
	var t := clampf(fsm.time_in_state / sweep, 0.0, 1.0)
	_scan_extent = _param("reach", 170.0) * t
	_strike.reshape(Vector2(maxf(1.0, _scan_extent), 6.0), _scan_center(_scan_extent))
	if fsm.time_in_state >= sweep + 0.08:
		_strike.disarm()
		fsm.transition(&"recover")


## 倒帶掃描：低線 sweep_time 秒掃到 reach，停 gap 秒換到 return_height，再用 return_time 秒從最遠端往回掃到臂前。
## 回程是另一個傷害來源（敗北卡不同）；兩段各自只打一次。
func _rewind_tick() -> void:
	var reach := _param("reach", 250.0)
	var out_time := maxf(0.05, _param("sweep_time", 0.45) / _speed())
	var gap := _param("gap", 0.35) / _speed()
	var back_time := maxf(0.05, _param("return_time", 0.5) / _speed())
	var t := fsm.time_in_state
	if t < out_time:
		_scan_extent = reach * t / out_time
		_strike.reshape(Vector2(maxf(1.0, _scan_extent), 6.0), _scan_center(_scan_extent))
		return
	if not _scan_back:
		_scan_back = true
		_strike.disarm()
		_scan_height = _param("return_height", 37.0)
		_scan_extent = 0.0
		Sfx.play(&"zap", -8.0, 0.0, 0, 0.8)
	if t < out_time + gap:
		return
	if t >= out_time + gap + back_time + 0.08:
		_strike.disarm()
		fsm.transition(&"recover")
		return
	_scan_extent = reach * clampf((t - out_time - gap) / back_time, 0.0, 1.0)
	if not _strike.is_armed():
		_strike.source_id = &"janus_scan_rewind"
		_strike.arm(int(_param("damage", 1)), Vector2(1, 6), _rewind_center(reach, 0.0))
	_strike.reshape(Vector2(maxf(1.0, _scan_extent), 6.0), _rewind_center(reach, _scan_extent))


## 回程線段的判定中心：從最遠端 reach 往回 extent。
func _rewind_center(reach: float, extent: float) -> Vector2:
	return Vector2(facing * (data.body_size.x * 0.5 + reach - extent * 0.5), -_scan_height)


## 掃描線的判定中心（本地座標）：從身體前緣往外 extent，高度是離地 _scan_height。
func _scan_center(extent: float) -> Vector2:
	return Vector2(facing * (data.body_size.x * 0.5 + extent * 0.5), -_scan_height)


func _call_backup() -> void:
	var params := _params()
	var path := str(params.get("enemy", ""))
	var enemy_data := load(path) as EnemyData if ResourceLoader.exists(path) else null
	if enemy_data == null or enemy_data.behavior == null:
		push_error("[JanusBoss] %s 的增援資料讀不到：%s" % [data.id, path])
		return
	var offsets: Array = params.get("spawn_offsets", [-280.0, 280.0])
	var target := _target()
	# 從離玩家遠的那一側進場，不在玩家身上生成。
	var best := 0.0
	for offset: Variant in offsets:
		var x := _anchor.x + float(offset)
		if target == null or absf(x - target.global_position.x) > absf(_anchor.x + best - target.global_position.x) or best == 0.0:
			best = float(offset)
	var enemy := enemy_data.behavior.new() as Enemy
	if enemy == null:
		push_error("[JanusBoss] %s 的增援 behavior 不是 Enemy：%s" % [data.id, path])
		return
	enemy.configure(enemy_data)
	enemy.position = _floor_at(Vector2(_anchor.x + best, global_position.y - 8.0))
	get_parent().add_child(enemy)
	_backups.append(weakref(enemy))
	Fx.flash_light(enemy.global_position + Vector2(0, -16), Palette.WARNING, 110.0, 1.4, 0.35)
	Fx.flash_light(_part_point(COMM), Palette.WARNING, 70.0, 1.6, 0.2)


func _living_backups() -> int:
	var count := 0
	for ref in _backups:
		var enemy := ref.get_ref() as Enemy
		if enemy != null and enemy.is_inside_tree() and not enemy.is_dying():
			count += 1
	return count


## 打斷（臂鎖）與撲空的硬直：第一次被打斷時他會道歉一次。
func _yanked_enter() -> void:
	if _interrupted and not Story.was_seen(_flag("bark_sorry")):
		Story.play(_flag("bark_sorry"))
	_strike.disarm()
	super._yanked_enter()


func _yanked_exit() -> void:
	_whiff = false
	super._yanked_exit()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _dying or pattern == null:
		return
	_question_left = maxf(0.0, _question_left - delta)
	if _comm_exposed != _player_behind():
		_refresh_parts()
	if _strike != null and _strike.is_armed() and not fsm.is_in(&"act"):
		_strike.disarm()


# ---------------------------------------------------------------------------
# 停機：穩定度歸零 → 工作架停住 → 拔維修插銷
# ---------------------------------------------------------------------------

## 穩定度歸零不是死亡：人物活著，工作架停住等玩家拔插銷；不掉錢（停機報酬一百由劇情的停機回執結算）。
func _on_died(_info: DamageInfo) -> void:
	_halt(true)


func _halt(perform: bool) -> void:
	if halted or not is_inside_tree():
		return
	halted = true
	velocity = Vector2.ZERO
	AttackTokens.enemy_release(self)
	if _strike != null:
		_strike.disarm()
	if contact != null:
		contact.active = false
	_telegraph_left = 0.0
	GameState.set_flag(_flag("stability_flag"), 0)
	if fsm.current == &"":
		fsm.start(&"halted")
	else:
		fsm.transition(&"halted")
	_refresh_parts()
	_pin_prompt = WorldPrompt.new()
	_pin_prompt.text = JanusConfig.hint_for(config, "pull_pin", Story.language)
	_pin_prompt.radius = PIN_REACH.x + 8.0
	_pin_prompt.interaction_owner = self
	# 提示放在他頭頂上方：插銷就在背後，放在插銷旁會和站在那裡的主角重疊、被擠到旁邊。
	_pin_prompt.offset = Vector2(0, -data.body_size.y - 22.0)
	_pin_prompt.reach_check = pin_reachable
	add_child(_pin_prompt)
	Story.framing.register_target(self, true)
	if perform:
		EventBus.boss_health_changed.emit(0, health.max_health)
		Fx.sparks(_center(), Palette.CYAN, 12, 160.0, 0.4, Vector2(0, -1))
		Sfx.play(&"gate", -4.0)
		EventBus.toast_requested.emit(JanusConfig.hint_for(config, "halted", Story.language))


func _halted_tick(_delta: float) -> void:
	velocity.x = 0.0
	if pin_pulled or get_tree().paused or GameplayLock.is_locked():
		return
	if Input.is_action_just_pressed(&"interact") and Story.framing.is_interaction_target(self):
		pull_pin()


func interaction_available() -> bool:
	return pin_reachable()


const HALT_TRUCE := [&"dormant", &"halted"]


## 停住等玩家拔插銷時不出手，旁邊的掃描閘門照常可以調查（NE-432）。
func truce_states() -> Array:
	return HALT_TRUCE


## 玩家在插銷旁邊（工作架背後）而且活著。
func pin_reachable() -> bool:
	if not halted or pin_pulled:
		return false
	var player := _target() as Player
	if player == null or player.is_dead():
		return false
	var offset := player.global_position - (global_position + _pin_local())
	return absf(offset.x) <= PIN_REACH.x and absf(offset.y) <= PIN_REACH.y


func _pin_local() -> Vector2:
	var at: Array = config["pin_offset"]
	return Vector2(float(at[0]) * facing, float(at[1]))


## 拔插銷：工作架斷電、閘門退開（機關頻道），守門人慢慢淡出、由櫃檯旁坐著的他接手（劇情 C12）。
func pull_pin() -> void:
	if pin_pulled or not halted:
		return
	pin_pulled = true
	if _pin_prompt != null:
		_pin_prompt.queue_free()
	Fx.sparks(global_position + _pin_local(), Palette.CYAN, 10, 140.0, 0.3, Vector2(-facing, -0.4))
	Sfx.play(&"gate", -2.0)
	Feel.play(&"boss_death")
	EventBus.boss_bar_closed.emit()
	EventBus.mechanism_toggled.emit(pattern.gate_channel, true)
	var message := pattern.unlock_message_for(Story.language)
	if not message.is_empty():
		EventBus.toast_requested.emit(message)
	var tween := create_tween()
	tween.tween_interval(0.4)
	tween.tween_property(self, ^"modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(queue_free)


# ---------------------------------------------------------------------------
# 畫面：外接工作架與預兆
# ---------------------------------------------------------------------------

func _draw_custom() -> void:
	var f := float(facing)
	var steel := Color(0.36, 0.39, 0.45)
	var dark := Color(0.13, 0.14, 0.17)
	var power := 0.0 if halted else 1.0
	# 支撐架：背後一根立柱與兩道箍帶（人物在裡面）。
	if _frame_texture != null:
		_draw_frame_piece(FRAME_SUPPORT, Vector2.ZERO, Vector2(-16.0, -64.0))
	else:
		draw_line(Vector2(-f * 13.0, 0), Vector2(-f * 13.0, -62), dark, 3.0)
		draw_line(Vector2(-f * 13.0, -62), Vector2(f * 4.0, -62), dark, 2.0)
		for y: float in [-44.0, -24.0]:
			draw_line(Vector2(-f * 13.0, y), Vector2(f * 8.0, y), Color(steel, 0.85), 1.5)
	# 通訊器（背後）：箱子、天線與狀態燈；呼叫預兆時閃橙色，壞了就黑掉冒火花。
	var comm := _part_offset(COMM)
	if _frame_texture != null:
		_draw_frame_piece(FRAME_COMM_BROKEN if comm_broken else FRAME_COMM, comm, Vector2(-5.0, -17.0))
	elif comm_broken:
		draw_rect(Rect2(comm + Vector2(-5, -7), Vector2(10, 14)), dark)
		draw_line(comm + Vector2(0, -7), comm + Vector2(-f * 5.0, -13), dark, 1.0)
	else:
		draw_rect(Rect2(comm + Vector2(-5, -7), Vector2(10, 14)), steel.darkened(0.2))
		draw_line(comm + Vector2(0, -7), comm + Vector2(0, -16), steel, 1.0)
	if not comm_broken:
		var calling := fsm.is_in(&"windup") and StringName(_move().get("kind", &"")) == &"call_backup"
		var blink := calling and int(_anim_time * 10.0) % 2 == 0
		var lamp := LightKit.glow(Palette.WARNING, 1.8) if blink else LightKit.glow(Palette.CYAN, 1.2 * power)
		draw_circle(comm + Vector2(0, -16), 1.6, lamp)
	# 維修插銷：停住後亮起提示色。
	var pin := _pin_local()
	if halted and not pin_pulled:
		draw_rect(Rect2(pin + Vector2(-2, -3), Vector2(4, 6)), LightKit.glow(Palette.CYAN, 2.0))
	elif _frame_texture != null:
		_draw_frame_piece(FRAME_PIN, pin, Vector2(-2.0, -3.0))
	else:
		draw_rect(Rect2(pin + Vector2(-2, -3), Vector2(4, 6)), steel)
	# 掃描臂：肩上往前伸的臂與發射頭；臂鎖在肩上。
	var arm := _part_offset(ARM_LOCK)
	if _frame_texture != null:
		_draw_frame_piece(FRAME_SCANNER, arm, Vector2(-2.0, -5.0))
	else:
		var tip := arm + Vector2(f * 22.0, -2.0)
		draw_line(arm, tip, steel, 3.0)
		draw_rect(Rect2(tip + Vector2(-3, -3), Vector2(6, 6)), steel.lightened(0.15))
	_draw_clasp(ARM_LOCK, arm, Vector2(8, 6))
	# 盾架（前方）：完整時是鋼板加警示邊，裂開後有裂痕、顏色變暗。
	var shield := _part_offset(SHIELD)
	if _frame_texture != null:
		_draw_frame_piece(FRAME_SHIELD_CRACKED if shield_cracked else FRAME_SHIELD, shield, Vector2(-4.0, -17.0))
	else:
		var plate := Rect2(shield + Vector2(-4, -17), Vector2(8, 34))
		draw_rect(plate, steel.darkened(0.35) if shield_cracked else steel)
		draw_rect(plate, Color(0.9, 0.7, 0.2, 0.9), false, 1.0)
		if shield_cracked:
			draw_polyline(PackedVector2Array([shield + Vector2(-3, -14), shield + Vector2(1, -6), shield + Vector2(-2, 2), shield + Vector2(3, 12)]), dark, 1.0)
	_draw_clasp(SHIELD_LOCK, _part_offset(SHIELD_LOCK), Vector2(6, 6))
	_draw_telegraphs()
	if _question_left > 0.0 or (_replaying and (fsm.is_in(&"windup") or fsm.is_in(&"act"))):
		_draw_replay_mark()
	elif StringName(_move().get("kind", &"")) == &"scan_rewind" and (fsm.is_in(&"windup") or fsm.is_in(&"act")):
		_draw_screen_text("程式倒帶")


func _draw_frame_piece(region: Rect2, anchor: Vector2, offset: Vector2) -> void:
	draw_set_transform(anchor, 0.0, Vector2(float(facing), 1.0))
	draw_texture_rect_region(_frame_texture, Rect2(offset, region.size * 0.25), region)
	draw_set_transform(Vector2.ZERO)


## 打得到的部件：外面一圈淡淡的亮環跟著鎖扣的反光一起亮暗（和第一章吊箱「最弱的一環」同一套提示），
## 不畫發光圓點或方框（肩上的臂鎖就在臉旁邊，泛光下圓點會把臉蓋白）。
func _draw_open_parts() -> void:
	var glow := SuspendedLoad.GLINT_ALPHA * _clasp_glint()
	for entry in _parts:
		var box := entry["box"] as Hurtbox
		if not is_part_open(box.part_id) or box.part_id in [ARM_LOCK, SHIELD_LOCK]:
			continue   # 鎖扣自己畫貼身的亮環（_draw_clasp）
		var size: Vector2 = entry["size"]
		draw_arc(box.shape_offset(), maxf(size.x, size.y) * 0.5 + 1.5, 0.0, TAU, 20, Color(1.0, 0.86, 0.6, glow * 0.45), 1.0, true)


## 弱點的鎖扣（NE-564）：倒角的鋼片、上面一個鎖環、中間一個鎖孔，和框架同一套鋼色，不是平塗的方塊。
## 打不到時就是框架的一部分；打得到時鎖環亮起警示色，並和吊箱最弱的一環同一個節奏反光（減少閃爍時只亮不閃）。
func _draw_clasp(id: StringName, center: Vector2, size: Vector2) -> void:
	var open := is_part_open(id) and not halted
	var steel := CLASP_STEEL.darkened(0.45) if halted else CLASP_STEEL
	var edge := CLASP_EDGE.darkened(0.45) if halted else CLASP_EDGE
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var c := minf(hw, hh) * 0.45
	var plate := PackedVector2Array([
		center + Vector2(-hw + c, -hh), center + Vector2(hw - c, -hh), center + Vector2(hw, -hh + c), center + Vector2(hw, hh - c),
		center + Vector2(hw - c, hh), center + Vector2(-hw + c, hh), center + Vector2(-hw, hh - c), center + Vector2(-hw, -hh + c)])
	draw_colored_polygon(plate, steel)
	plate.append(plate[0])
	draw_polyline(plate, edge, 0.6, true)
	var shackle := center + Vector2(0.0, -hh)
	var ring := hw * 0.55
	var ring_color := LightKit.glow(Palette.WARNING, 1.15) if open else edge
	draw_arc(shackle, ring, PI, TAU, 10, ring_color, 1.2, true)
	draw_circle(center + Vector2(0.0, -0.6), 0.9, CLASP_DARK)
	draw_line(center + Vector2(0.0, -0.2), center + Vector2(0.0, hh * 0.55), CLASP_DARK, 0.7)
	if open:
		var glow := SuspendedLoad.GLINT_ALPHA * _clasp_glint()
		draw_line(center + Vector2(hw * 0.45, -hh + 0.8), center + Vector2(hw * 0.45, hh - 0.8), Color(1.0, 0.9, 0.68, glow), 1.0)
		draw_arc(center + Vector2(0.0, -hh * 0.3), hw + 1.2, 0.0, TAU, 16, Color(1.0, 0.86, 0.6, glow * 0.45), 1.0, true)


## 鎖扣反光的亮度（0～1）：和吊箱最弱一環同一條曲線與週期；減少閃爍時固定在中間亮度。
func _clasp_glint() -> float:
	if Settings.get_reduce_flashes():
		return 0.6
	var wave := 0.5 + 0.5 * sin(_anim_time * TAU / SuspendedLoad.GLINT_PERIOD)
	return wave * wave


func _part_offset(id: StringName) -> Vector2:
	for entry in _parts:
		if (entry["box"] as Hurtbox).part_id == id:
			var offset: Vector2 = entry["offset"]
			return Vector2(offset.x * facing, offset.y)
	return Vector2.ZERO


## 預兆：盾擊在地上畫前方扇區、掃描在要掃的高度畫一條水平線（紅＝會打到你）。
func _draw_telegraphs() -> void:
	if not (fsm.is_in(&"windup") or fsm.is_in(&"act")):
		return
	var kind := StringName(_move().get("kind", &""))
	var t := 1.0 - clampf(_telegraph_left / maxf(0.01, telegraph_seconds(_move_id)), 0.0, 1.0) if fsm.is_in(&"windup") else 1.0
	var f := float(facing)
	match kind:
		&"shield_bash":
			if fsm.is_in(&"windup"):
				var reach := _param("distance", 80.0) + data.body_size.x * 0.5 + 14.0
				var fill := Color(LightKit.glow(Palette.DANGER, 0.9 + 1.2 * t), 0.18 + 0.32 * t)
				draw_colored_polygon(_flat_fan(f, reach), fill)
				draw_line(Vector2(f * 6.0, -1.0), Vector2(f * (6.0 + reach * t), -1.0), Color(LightKit.glow(Palette.DANGER, 2.0), 0.6 + 0.3 * t), 1.5)
		&"scan_sweep":
			var y := -_scan_height
			var start := f * (data.body_size.x * 0.5)
			var reach := _param("reach", 170.0)
			if fsm.is_in(&"windup"):
				_draw_dashed_scan(start, f, reach, y, Color(LightKit.glow(Palette.DANGER, 0.9 + 1.4 * t), 0.3 + 0.5 * t))
			else:
				draw_line(Vector2(start, y), Vector2(start + f * _scan_extent, y), LightKit.glow(Palette.DANGER, SCAN_GLOW), 2.0)
		&"scan_rewind":
			_draw_rewind_telegraph(t, f)


## 一條虛線掃描預兆，末端一道短直線標出掃到哪裡。
func _draw_dashed_scan(start: float, f: float, reach: float, y: float, color: Color) -> void:
	var x := 0.0
	while x < reach:
		draw_line(Vector2(start + f * x, y), Vector2(start + f * minf(reach, x + 6.0), y), color, 1.0)
		x += 10.0
	draw_line(Vector2(start + f * reach, y - 4.0), Vector2(start + f * reach, y + 4.0), color, 1.0)


## 倒帶掃描：預兆前半亮低線，後半亮高線並在線上畫往回指的小箭頭；出招時低線往外長、高線從最遠端往回長。
func _draw_rewind_telegraph(t: float, f: float) -> void:
	var start := f * (data.body_size.x * 0.5)
	var reach := _param("reach", 250.0)
	var low := -_param("height", 8.0)
	var high := -_param("return_height", 37.0)
	if fsm.is_in(&"windup"):
		var first := clampf(t * 2.0, 0.0, 1.0)
		var second := clampf(t * 2.0 - 1.0, 0.0, 1.0)
		_draw_dashed_scan(start, f, reach, low, Color(LightKit.glow(Palette.DANGER, 0.9 + 1.4 * first), 0.3 + 0.5 * first))
		if second > 0.0:
			var back := Color(LightKit.glow(Palette.DANGER, 0.9 + 1.4 * second), 0.25 + 0.55 * second)
			_draw_dashed_scan(start, f, reach, high, back)
			var x := reach - 20.0
			while x > 10.0:
				var tip := Vector2(start + f * x, high)
				draw_line(tip, tip + Vector2(f * 4.0, -3.0), back, 1.0)
				draw_line(tip, tip + Vector2(f * 4.0, 3.0), back, 1.0)
				x -= 40.0
		return
	var hot := LightKit.glow(Palette.DANGER, SCAN_GLOW)
	if not _scan_back:
		draw_line(Vector2(start, low), Vector2(start + f * _scan_extent, low), hot, 2.0)
	elif _scan_extent <= 0.0:
		# 換高度的那一拍：最遠端的短直線閃一下，回程從那裡開始。
		var blink := Color(hot, 0.4 + 0.6 * float(int(_anim_time * 16.0) % 2))
		draw_line(Vector2(start + f * reach, high - 5.0), Vector2(start + f * reach, high + 5.0), blink, 2.0)
	else:
		draw_line(Vector2(start + f * reach, high), Vector2(start + f * (reach - _scan_extent), high), hot, 2.0)


## 地上的扇區（壓扁的半扇形）：從腳前往外 reach，前緣比根部寬，看得出是一整片會被推到的範圍。
func _flat_fan(f: float, reach: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(f * 4.0, -1.0)])
	for i in 11:
		var a := lerpf(-PI * 0.5, PI * 0.5, i / 10.0)
		points.append(Vector2(f * (4.0 + reach * cos(a)), sin(a) * 5.0 - 1.0))
	return points


## 遺忘迴圈的提示：頭上一個問號，工作架的小螢幕顯示「程式重播」。
func _draw_replay_mark() -> void:
	var head := to_local(_head_point()) + Vector2(0, -14)
	var font := ThemeDB.fallback_font
	var color := LightKit.glow(Palette.WARNING, 1.5)
	draw_string(font, head + Vector2(-4, 0), "?", HORIZONTAL_ALIGNMENT_CENTER, 8.0, 14, color)
	_draw_screen_text("程式重播")


## 工作架背上的小螢幕：遺忘迴圈的狀態（重播、倒帶）。
## 字避開頭上預兆的「！」（畫在 x＝0），他站在畫面邊時往畫面內夾，不被切掉（玩家靠這行字讀招）。
func _draw_screen_text(text: String) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7).x
	var screen := _part_offset(COMM) + Vector2(-float(facing) * 2.0 - 14.0, -24.0)
	screen.x = maxf(screen.x, MARK_CLEARANCE) if facing < 0 else minf(screen.x, -MARK_CLEARANCE - width)
	var view := get_canvas_transform().affine_inverse() * get_viewport_rect()
	var left := to_local(view.position).x + 2.0
	var right := to_local(view.end).x - 2.0 - width
	if left <= right:
		screen.x = clampf(screen.x, left, right)
	draw_string(font, screen, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color(LightKit.glow(Palette.WARNING, 1.5), 0.9))
