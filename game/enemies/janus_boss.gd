class_name JanusBoss
extends PatternBoss
## 第三章頭目「守門人 JANUS」（門禁大廳；NE-608 改成三段，設計見 design/15-combat-feel/BOSS_REDESIGN.md）。
## 他只是照規矩做事的老人，被卡在一台還在上班的門架裡（JanusGantry）。打的是機器，子彈與近戰打到他本人都會被擋下。
## 第一段「請先等候」：叫號 → 掃描 → 放行。叫號時人在等待線後面，橫桿才會抬起來、背後的螺栓才露得出來；兩根都掉就換段。
## 第二段「忘了」：在同一步打斷他兩次，他就卡在那一步一直重複，趁這時候爬上門架扯掉通訊器。
## 第三段「下班」：夾臂往中間收，頂住讓他自己解開安全帶（JanusClosing）。
## 流程的每一步都是 data/bosses/janus.json 的一招（custom_kinds），順序由 choose_move 決定。
## 螺栓、通訊器、剩幾條安全帶存在故事旗標；掃描頭、橫桿存在世界狀態。

const CONFIG_KEY := JanusConfig.CONFIG_KEY
const DEFAULTS := JanusConfig.DEFAULTS
const BOLTS: Array[StringName] = [&"bolt_low", &"bolt_high"]
const SCANNER := &"scanner"
const BAR := &"bar"
const COMM := &"comm"
## 前後兩根柱子：從外面打進來的子彈先打到柱子，打不到坐在裡面的他。
const POSTS: Array[StringName] = [&"post_front", &"post_back"]
const BOLTS_EVENT := &"bolts"
const COMM_EVENT := &"comm"
## 三段的編號（資料 phases 的順序）。
const QUEUE := 0
const FORGET := 1
const CLOSING := 2
const CLOSE_BACK := 48.0
const WAY_OUT_TIME := 2.4
const CLOSE_SPEED := 90.0
## 換階段時離關門的地方不到這麼遠，機器就改往她那邊衝這麼遠。
const BOLT_FROM := 30.0
const BOLT_AHEAD := 60.0
const STRAPS := 3
const BAR_STEPS := 300
## 血條與旗標的進度：第一段到第三段各三分之一。
const CLICK := 0.12
const REST_HEIGHT := 26.0
const SCAN_HINT := 0.58
## 掃出去的光是一小片：前緣往後亮這麼長，傷人的也只有這一片。
const SCAN_TRAIL := 48.0
const FADE_TIME := 0.5
## 爬下來、走回凳子旁（離他原位多遠）。
const CLIMB_SPEED := 26.0
## 解開以後先站穩，再分兩步踩下來（秒）。
const STAND_UP_TIME := 0.5
const STEP_DOWN_TIME := 0.4
const STEP_REST := 0.15
const WALK_SPEED := 62.0
const STOOL_AT := -66.0
## 扯掉通訊器時被甩下來：往上彈多快、落在他面前多遠的地方（橫桿旁邊，不擋住他）。
const SHAKE_LIFT := 150.0
const SHAKE_OFF_AT := 96.0
## 柱子一直被打，他害怕，機器自己趕。
const HURRY := 1.35
## 第一輪放慢，讓人看完整套；被打斷過一次的那一步，下一次走到時手停在半空這麼久。
const FIRST_ROUND := 0.62
const HESITATE := 1.0
const GLIDE_SPEED := 70.0
const BLINK := 0.36
const POST_HITS := 6
## 午休：走到櫃檯旁停下，螺栓與通訊器都搆得到。
const LUNCH_AT := -44.0
const LUNCH_TIME := 10.0
## 桌上有自己的便當盒（NE-614）就坐久一點。
const LUNCH_WITH_BOX := 16.0
## 手掌離手腕多遠（手骨自己的座標）：握拉桿看這一點。
const LEVER_PALM := Vector2(0.0, 3.0)
const LUNCH_FLAG := &"ch3_janus_lunch_break"
const LUNCH_SCENE := &"ch3_608_noon"
const BACK_SCENE := &"ch3_608_back"

var config: Dictionary = {}
var gantry: JanusGantry
var works: JanusWorks
var closing: JanusClosing
var hall: JanusHall
## 吃過飯了：整場只有一次。
var lunched := false
## 凜把便當盒放回他桌上了。
var has_lunchbox := false
var _asked_time := false
var bolts_left := 2
## 這一趟已經打掉一根了：橫桿放下來以前，下一根不會露出來。
var _bolt_taken := false
var straps_left := STRAPS
var halted := false
var pin_pulled := false
## 他卡在哪一步（招式種類）；沒有卡住是空白。
var stuck_on: StringName = &""

var _strike: BossStrikeArea
var _polite := false
var _restart := false
var _open_left := 0.0
var _hurry_left := 0.0
var _post_hits := 0
var _scan_extent := 0.0
var _scan_back := false
var _shove_from := 0.0
var _shove_hit := false
var _broken_step: StringName = &""
var _broken_count := 0
var _steps: JanusFootholds
var _backups: Array[WeakRef] = []
var _restoring := true
var _shown_bar := -1
var _hungry := false
var _resting := 0.0
var _first_round := true
var _hesitate := 0.0
var _sorry_count := 0


## 他自由了才算完成；中途離開不算。
func completed_channel() -> StringName:
	return pattern.gate_channel if pattern != null and halted and pin_pulled else &""


func _setup_states() -> void:
	config = JanusConfig.load_for(data.id)
	super._setup_states()
	for box: Hurtbox in hurtbox.parts:
		if POSTS.has(box.part_id):
			box.hit_blocked.connect(_on_post_hit)
	_armor_hinted = true  # 戰鬥中不出字：打不穿的地方彈開的火花自己會說
	_hinted_back = true
	health.floor_health = health.max_health  # 打身體不會少，三段各由自己的事結束
	fsm.add(&"stuck", _stuck_tick, _stuck_enter, _stuck_exit)
	fsm.add(&"closing", _closing_tick, _closing_enter)
	fsm.add(&"lunch", _lunch_tick, _lunch_enter, _lunch_exit)
	fsm.add(&"halted", _halted_tick)
	gantry = JanusGantry.new()
	gantry.name = "Gantry"
	add_child(gantry)
	_seat_him()
	var voice := Node2D.new()  # 機器自己報下班時字從這裡出來
	voice.position = JanusGantry.CABIN_AT
	voice.set_meta(MapBubbles.VOICE_OF, "gantry")
	voice.set_meta(MapBubbles.VOICE_NAMED, true)
	voice.add_to_group(MapBubbles.VOICES)
	add_child(voice)
	works = JanusWorks.new()
	add_child(works)
	works.setup(self)
	_steps = JanusFootholds.new()
	add_child(_steps)
	_steps.setup(self)
	_steps.torn.connect(_tear_comm)
	closing = JanusClosing.new()
	add_child(closing)
	closing.setup(self)
	closing.strap_opened.connect(_on_strap_opened)
	hall = JanusHall.new()
	add_child(hall)
	hall.setup(self)
	hall.noon.connect(func() -> void: _hungry = true)
	_strike = BossStrikeArea.new()
	_strike.name = "Strike"
	add_child(_strike)
	_strike.setup(Combat.Team.ENEMY, &"janus_shield_bash")
	_strike.struck.connect(func(_result: Hurtbox.Result) -> void: _shove_hit = true)
	EventBus.player_died.connect(_on_player_died)
	add_to_group(WorldState.GROUP)
	_restore_from_flags()
	_restoring = false


static func _load_config(id: StringName) -> Dictionary:
	return JanusConfig.load_for(id)


func _flag(key: String) -> StringName:
	return StringName(str(config[key]))


# ---------------------------------------------------------------------------
# 進度：旗標不加不減，舊存檔照樣讀得懂
# ---------------------------------------------------------------------------

## 停機過就不再出現。撞空次數（舊制三次盾裂）換成掉了幾根螺栓：三＝兩根都掉、二＝一根；通訊器沒了就從第三段開始。
func _restore_from_flags() -> void:
	if GameState.has_flag(_flag("disabled_flag")):
		hall.stay_behind()
		_lose_all_parts()
		gantry.stay_behind.call_deferred()
		queue_free.call_deferred()
		return
	bolts_left = clampi(3 - int(GameState.get_flag(_flag("misses_flag"), 0)), 0, 2)
	var stability := clampi(int(GameState.get_flag(_flag("stability_flag"), 100)), 0, 100)
	for i in range(bolts_left, 2):
		_lose_part(BOLTS[1 - i])
	gantry.bolts = bolts_left
	gantry.shield_down = bolts_left == 0
	gantry.hatch_gone = bolts_left == 0
	if GameState.has_flag(_flag("comm_flag")) or stability == 0:
		_lose_part(COMM)
		gantry.comm_gone = true
		straps_left = clampi(ceili(stability / 11.0), 1, STRAPS) if stability in range(1, 34) else STRAPS
		_apply_phase(CLOSING, false)
	elif bolts_left == 0:
		_apply_phase(FORGET, false)
	_refresh_parts()


## 停機以後讀檔：盾倒了、螺栓沒了、通訊器扯掉了。
func _lose_all_parts() -> void:
	gantry.bolts = 0
	gantry.shield_down = true
	gantry.hatch_gone = true
	gantry.comm_gone = true


## 直接擺成已經壞掉的樣子，不演出、不通知。
func _lose_part(id: StringName) -> void:
	if not is_part_broken(id):
		_broken[id] = true
		set_tag("%s_broken" % id, true)


func _progress() -> float:
	match phase:
		QUEUE:
			return (2 - bolts_left) / 2.0 / 3.0
		FORGET:
			return (1.0 + (0.5 if stuck_on != &"" else 0.0)) / 3.0
	return (2.0 + float(STRAPS - straps_left) / STRAPS) / 3.0


func _save_progress(flag: String, value: Variant) -> void:
	GameState.set_flag(_flag(flag), value, true)
	var percent := clampi(ceili(100.0 * (1.0 - _progress())), 1, 100)
	GameState.set_flag(_flag("stability_flag"), percent, true)
	_show_progress()


func state_key() -> String:
	return RunSnapshot.BOSS_KEY + "janus"


func capture_state() -> Variant:
	return {"scanner": gantry.scanner_gone, "bar": gantry.bar_gone, "lunched": lunched}


func restore_state(state: Variant) -> void:
	if not state is Dictionary:
		push_error("[JanusBoss] 存下來的部位不是字典（%s），當作都還在" % type_string(typeof(state)))
		return
	if bool(state.get("lunched", false)):
		lunched = true
		hall.finish_clock()
	if bool(state.get("scanner", false)):
		_lose_part(SCANNER)
		gantry.scanner_gone = true
	if bool(state.get("bar", false)):
		_lose_part(BAR)
		gantry.bar_gone = true
		gantry.settle_weight()


## 身體的體力不用：進度都在旗標裡。
func restore_lost_health(_lost: int) -> void:
	pass


func _show_boss_bar(display_name: String) -> void:
	_shown_bar = -1
	EventBus.boss_started.emit(display_name, BAR_STEPS)
	EventBus.boss_phase_marks_changed.emit(_boss_bar_phase_marks())
	_show_progress()


func _boss_bar_phase_marks() -> PackedFloat64Array:
	return PackedFloat64Array([2.0 / 3.0, 1.0 / 3.0])


func _on_health_changed(_current: int, _maximum: int) -> void:
	pass


func _show_progress() -> void:
	var left := 0 if pin_pulled else maxi(1, roundi(BAR_STEPS * (1.0 - _progress())))
	if _awake and left != _shown_bar:
		_shown_bar = left
		EventBus.boss_health_changed.emit(left, BAR_STEPS)


# ---------------------------------------------------------------------------
# 醒來與流程
# ---------------------------------------------------------------------------

## 登場劇情（C10）看過、玩家走進大廳才醒。
func _dormant_tick(delta: float) -> void:
	if not halted and GameState.has_flag(_flag("wake_flag")):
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


func _implements_kind(kind: StringName) -> bool:
	return kind in [&"call", &"scan", &"pass", &"shove"]


func _custom_move_usable(_id: StringName, _kind: StringName) -> bool:
	return true


func _kind_of(id: StringName) -> StringName:
	return StringName((pattern.moves[id] as Dictionary)["kind"]) if pattern.moves.has(id) else &""


## 流程的下一步：這一段資料裡同種類的那一招。
func choose_move() -> StringName:
	var next := _next_step()
	for id in available_moves():
		if _kind_of(id) == next:
			_last_move = id
			return id
	return super.choose_move()


func _next_step() -> StringName:
	var last := _kind_of(_last_move)
	if last == &"pass" or phase != QUEUE:
		_first_round = false
	if _restart or last == &"" or last == &"pass" or last == &"shove":
		_restart = false
		return &"call"
	if last == &"call" and phase == QUEUE and not _polite:
		return &"call" if gantry.bar_gone else &"shove"
	if last == &"call" and not gantry.scanner_gone:
		return &"scan"
	return &"pass"


func idle_cooldown() -> float:
	return CLICK


## 第一段停在原位；第二段在軌道上跟著她走，出了軌道就停。
func _idle_speed(target: Node2D) -> float:
	if phase != FORGET or target == null:
		return 0.0
	return _rail_speed(target, data.move_speed)


func _rail_speed(target: Node2D, speed: float) -> float:
	var dx := target.global_position.x - global_position.x
	var side := signf(dx)
	var rail: Array = config["rail"]
	var at := global_position.x - _anchor.x
	if absf(dx) < 60.0 or (side < 0.0 and at <= float(rail[0])) or (side > 0.0 and at >= float(rail[1])):
		return 0.0
	return side * speed


func _speed() -> float:
	return super._speed() * (HURRY if _hurry_left > 0.0 else FIRST_ROUND if _first_round else 1.0)


## 只在叫號時轉身：流程走到一半，人跑到背後他也不管。
func _face_target() -> void:
	var target := _target()
	if target != null and not halted and (fsm.is_in(&"intro") or fsm.is_in(&"idle")) and gantry != null and gantry.lift < 0.1:
		facing = 1 if target.global_position.x >= global_position.x else -1


## 人在等待線後面，而且在他面前那一邊。
func is_behind_line(point: Vector2) -> bool:
	return (point.x - global_position.x) * facing >= float(config["line"])


func line_x(side: int) -> float:
	return _anchor.x + side * float(config["line"])


# ---------------------------------------------------------------------------
# 四個步驟
# ---------------------------------------------------------------------------

func _custom_windup_enter(kind: StringName) -> void:
	_hesitate = 0.0
	if phase == FORGET and _broken_count > 0 and kind == _broken_step:
		_hesitate = HESITATE
		_start_telegraph(telegraph_seconds(_move_id) + HESITATE)
		_play_if_written(StringName("ch3_608_stutter_%s" % kind))
	match kind:
		&"call":
			Sfx.play(&"gate_call")
		&"scan":
			gantry.scan_height = _param("height", 8.0)
			_scan_back = false
			Sfx.play(&"gate_scan_aim")
		&"pass":
			Sfx.play(&"switch", -2.0)
		&"shove":
			_say_sorry()
			Sfx.play(&"block", -6.0, 0.0, 0, 0.8)


## 他每次都先道歉；第二次凜受不了了。
func _say_sorry() -> void:
	_sorry_count += 1
	Story.play(_flag("bark_repeat" if _sorry_count == 2 else "bark_sorry"))


func _custom_windup_tick(kind: StringName, delta: float) -> void:
	_hesitate = maxf(0.0, _hesitate - delta)
	if _hesitate > 0.0:
		return
	if kind == &"call" and phase == FORGET and _target() != null:
		velocity.x = _rail_speed(_target(), data.move_speed)


func _custom_act_enter(kind: StringName) -> void:
	match kind:
		&"call":
			_polite = _target() != null and is_behind_line(_target().global_position)
			if gantry.scanner_gone or stuck_on == &"call":
				_call_backup()
		&"scan":
			_arm_scan(&"janus_scan")
		&"pass":
			_open_left = _param("open", 2.2) / _speed()
			Sfx.play(&"gate_bar_up")
		&"shove":
			_shove_from = global_position.x
			_shove_hit = false
			_strike.source_id = &"janus_shield_bash"
			_strike.knockback_force = _param("knock", 320.0)
			_strike.arm(int(_param("damage", 1)), Vector2(14, 48), Vector2(facing * 46.0, -26.0))
			Fx.dust(global_position, 8, 90.0)
			Sfx.play(&"dash", -4.0)


func _custom_act_tick(kind: StringName, delta: float) -> void:
	match kind:
		&"scan":
			_scan_tick()
		&"pass":
			_pass_tick(delta)
		&"shove":
			_shove_tick(delta)
		_:
			fsm.transition(&"recover")


func _arm_scan(source: StringName) -> void:
	_scan_extent = 0.0
	_strike.source_id = source
	_strike.knockback_force = 180.0
	var box := scan_box(0.0)
	_strike.arm(int(_param("damage", 1)), box.size, box.get_center())
	Sfx.play(&"gate_scan")


## 掃描光從掃描頭往外掃；第一段照規矩站好的人，光掃到線為止。第二段低的掃完再補一道高的。
func _scan_tick() -> void:
	var sweep := maxf(0.05, _param("sweep_time", 0.4) / _speed())
	var reach := _param("reach", 200.0)
	if phase == QUEUE and _polite:
		reach = float(config["line"]) - 6.0
	var since := fsm.time_in_state - (sweep + _param("gap", 0.4) if _scan_back else 0.0)
	_scan_extent = maxf(0.0, reach - absf(gantry.scan_point().x - global_position.x)) * clampf(since / sweep, 0.0, 1.0)
	var box := scan_box(_scan_extent)
	_strike.reshape(box.size, box.get_center())
	if since < sweep:
		return
	if phase == FORGET and not _scan_back:
		_strike.disarm()
		gantry.scan_height = _param("return_height", 37.0)
		if since >= sweep + _param("gap", 0.4) - 0.02:
			_scan_back = true
			_arm_scan(&"janus_scan_rewind")
		return
	if since >= sweep + 0.08:
		_strike.disarm()
		fsm.transition(&"recover")


## 光掃到離鏡頭 extent 遠的時候，會傷人的那一片（自己的座標）。
func scan_box(extent: float) -> Rect2:
	var lens := to_local(gantry.scan_point()).x
	var from := lens + facing * maxf(0.0, extent - SCAN_TRAIL)
	var to := lens + facing * maxf(1.0, extent)
	return Rect2(minf(from, to), -gantry.scan_height - 3.0, absf(to - from), 6.0)


## 橫桿抬著的時候底下過得去、背後的螺栓露出來；時間到就放下來。
func _pass_tick(delta: float) -> void:
	_open_left -= delta
	if _open_left <= 0.0 and gantry.lift < 0.08:
		fsm.transition(&"recover")


func _shove_tick(_delta: float) -> void:
	var distance := _param("distance", 104.0)
	var gone := absf(global_position.x - _shove_from)
	_strike.reshape(Vector2(14, 48), Vector2(facing * 46.0, -26.0))
	if gone < distance and not is_on_wall() and fsm.time_in_state < 1.4:
		velocity.x = facing * _param("speed", 260.0)
		return
	_strike.disarm()
	velocity.x = 0.0
	fsm.transition(&"recover")


## 橫桿現在該抬多高。
func _lift_goal() -> float:
	if gantry.bar_gone and phase != QUEUE:
		return 0.0
	if stuck_on == &"pass":
		return _steps.lift_goal()
	if works.holds_bar_up():
		return 1.0
	return 1.0 if fsm.is_in(&"act") and _kind_of(_move_id) == &"pass" and _open_left > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _dying or halted or pattern == null or gantry == null:
		return
	_hurry_left = maxf(0.0, _hurry_left - delta)
	gantry.facing = facing
	works.tick(delta)
	_seat_him()
	var goal := _lift_goal()
	var was := gantry.lift
	gantry.lift = move_toward(gantry.lift, goal, delta * (2.4 if goal > gantry.lift else 4.2))
	if was < 1.0 and gantry.lift >= 1.0:
		Sfx.play(&"gate_counterweight")
	elif was > 0.0 and gantry.lift <= 0.0:
		Sfx.play(&"gate_bar_down")
	if not (fsm.is_in(&"windup") or fsm.is_in(&"act") or fsm.is_in(&"stuck") or fsm.is_in(&"lunch")) and not closing.active:
		gantry.scan_height = JanusClosing.LOW_SCAN if closing.shutting else REST_HEIGHT
	gantry.hatch = move_toward(gantry.hatch, 1.0 if is_resting() else gantry.lift if _awake else 0.0, delta * 4.2)
	gantry.lunchbox = is_resting() and has_lunchbox
	gantry.tick(delta)
	gantry.block(gantry.lift < 0.5 and not is_resting() and not gantry.bar_gone and phase != CLOSING and not halted, _target() as Player)
	_roll_home(delta)
	_open_bolts()
	if _strike.is_armed() and not fsm.is_in(&"act") and stuck_on == &"" and not closing.active:
		_strike.disarm()
	_show_progress()


## 他綁在椅子上：車身前後晃，人跟著晃。
func _seat_him() -> void:
	if rig == null:
		return
	var seat := gantry.seat_transform()
	rig.position = seat.origin
	rig.rotation = seat.get_rotation()
	var wrist := rig.bone(&"hand_front")
	gantry.hand = gantry.to_local(wrist.to_global(LEVER_PALM)) if wrist != null else Vector2.INF


## 第一段推完人就沿著軌道退回原位。
func _roll_home(delta: float) -> void:
	if phase == QUEUE and _awake and not fsm.is_in(&"act") and not fsm.is_in(&"lunch") and absf(global_position.x - _anchor.x) > 0.5:
		global_position.x = move_toward(global_position.x, _anchor.x, 150.0 * delta)


## 蓋板掀開了才打得到，一次只露一根。
func _open_bolts() -> void:
	var resting := is_resting()
	_bolt_taken = _bolt_taken and gantry.lift > 0.1
	var open := _awake and phase == QUEUE and (gantry.lift > 0.6 or resting) and bolts_left > 0 and not _bolt_taken
	for i in 2:
		var tag := "%s_out" % BOLTS[i]
		var on := open and bolts_left == 2 - i
		if has_tag(tag) != on:
			set_tag(tag, on)
	var up := _awake and gantry.lift > 0.6 and not gantry.bar_gone
	if has_tag("bar_up") != up:
		set_tag("bar_up", up)


# ---------------------------------------------------------------------------
# 部位
# ---------------------------------------------------------------------------

## 部位沒有掛骨頭，位置照面向左右翻；橫桿和掃描臂整支都打得到，跟著一起轉。
func _update_hurt_parts() -> void:
	super._update_hurt_parts()
	for entry in _parts:
		if entry["bone"] != &"":
			continue
		var box := entry["box"] as Hurtbox
		var offset: Vector2 = entry["offset"]
		var turn := 0.0
		if gantry != null and box.part_id == BAR:
			turn = gantry.bar_angle()
			offset = JanusGantry.BAR_PIVOT + Vector2.from_angle(gantry.bar_angle()) * JanusGantry.BAR_LENGTH * 0.45
		elif gantry != null and box.part_id == SCANNER:
			turn = gantry.arm
			offset = gantry.arm_point(0.43)
		hurtbox.move_part(box, Vector2(offset.x * facing, offset.y), turn * facing)


## 打柱子沒有好處：打多了他害怕，機器趕起來。
func _on_post_hit(_info: DamageInfo) -> void:
	_post_hits += 1
	if _post_hits % POST_HITS == 0:
		_hurry_left = 8.0
		gantry.shake = maxf(gantry.shake, 1.2)


func _on_part_broken(id: StringName) -> void:
	gantry.shake = 2.0
	if BOLTS.has(id):
		_lose_bolt()
	elif id == SCANNER:
		gantry.scanner_gone = true
		_burst_at(gantry.scan_point())
	elif id == BAR:
		gantry.shed("bar", JanusGantry.BAR_PIVOT, Vector2(0.051, 0.5), Vector2(70.0, -130.0), gantry.bar_angle(), JanusGantry.BAR_STUMP)
		gantry.bar_gone = true
		_open_left = 0.0
		_burst_at(gantry.global_position + gantry.mirror(JanusGantry.BAR_PIVOT))


func _burst_at(at: Vector2) -> void:
	Fx.explosion(at, 12.0, 0, Combat.Team.PLAYER, &"", Palette.WARNING)
	Fx.sparks(at, Palette.WARNING, 10, 180.0, 0.4, Vector2(facing, -1.0), 1.2, 260.0)
	Sfx.play(&"explosion_small", -4.0)


func _lose_bolt() -> void:
	bolts_left -= 1
	_bolt_taken = true
	gantry.shed("bolt", JanusGantry.bolt_at(1 - bolts_left), Vector2(0.5, 0.5), Vector2(-120.0, -150.0))
	gantry.bolts = bolts_left
	_open_left = 0.0
	Sfx.play(&"gate_bolt_out")
	works.spurt(1 - bolts_left)
	Fx.sparks(gantry.global_position + gantry.mirror(JanusGantry.bolt_at(1 - bolts_left)), Palette.WARNING, 12, 200.0, 0.4, Vector2(-facing, -0.4), 1.2, 300.0)
	_save_progress("misses_flag", 3 - bolts_left)
	if bolts_left == 0:
		gantry.shield_down = true
		_steps.drop_shield()
		finish_phase(BOLTS_EVENT)


# ---------------------------------------------------------------------------
# 第二段：同一步被打斷兩次就卡住
# ---------------------------------------------------------------------------

func _drop_hatch() -> void:
	if gantry.hatch_gone:
		return
	gantry.shed("hatch", JanusGantry.HATCH_AT, Vector2(0.5, 0.0), Vector2(-40.0, -30.0), gantry.hatch * 2.3)
	gantry.hatch_gone = true
	Sfx.play(&"door_steel_close", -6.0, 0.0, 0, 1.3)


func _yanked_enter() -> void:
	_strike.disarm()
	_restart = true
	if _interrupted:
		if phase == FORGET:
			var step := _kind_of(_move_id)
			_broken_count = _broken_count + 1 if step == _broken_step else 1
			_broken_step = step
		elif not _asked_time:
			_say_sorry()
	_asked_time = false
	super._yanked_enter()


func _yanked_tick(delta: float) -> void:
	if phase == FORGET and _interrupted and _broken_count >= 2:
		fsm.transition(&"stuck")
		return
	super._yanked_tick(delta)


func _stuck_enter() -> void:
	stuck_on = _broken_step
	_broken_count = 0
	_broken_step = &""
	velocity.x = 0.0
	_play_if_written(StringName("ch3_608_stuck_%s" % stuck_on))
	_steps.start(stuck_on)


func _stuck_tick(delta: float) -> void:
	velocity.x = 0.0
	if stuck_on == &"call":  # 叫號要在櫃檯那一頭叫：滑回軌道右端，旁邊的高台跳得到門架頂
		var gap := _anchor.x + float((config["rail"] as Array)[1]) - global_position.x
		velocity.x = signf(gap) * minf(GLIDE_SPEED, absf(gap) / delta)
	_steps.tick(delta)
	if fsm.time_in_state >= float(config["stuck_time"]) and not _steps.is_occupied():
		fsm.transition(&"idle")


func _stuck_exit() -> void:
	stuck_on = &""
	_restart = true
	_strike.disarm()
	_steps.stop()


func _tear_comm() -> void:
	if gantry.comm_gone:
		return
	gantry.shed("comm", JanusGantry.COMM_AT, Vector2(0.5, 1.0), Vector2(60.0, -120.0))
	gantry.comm_gone = true
	_lose_part(COMM)
	_burst_at(gantry.comm_point())
	Feel.shake_strength(4.0, 0.25)
	stuck_on = &""
	var player := _target() as Player
	if player != null and (_steps.is_occupied() or not player.is_on_floor() and absf(player.global_position.x - global_position.x) < SHAKE_OFF_AT):
		_shake_off(player)
	Story.cut_radio()
	_steps.stop()
	finish_phase(COMM_EVENT)
	_save_progress("comm_flag", true)


## 扯掉的那一下門架猛地一抽，把站在頂上、掛在旁邊的人甩到他面前的地上：接下來要看他被夾住，不能擋在中間。
func _shake_off(player: Player) -> void:
	var pull := player.tuning.gravity
	var falls := (SHAKE_LIFT + sqrt(SHAKE_LIFT * SHAKE_LIFT + 2.0 * pull * maxf(0.0, global_position.y - player.global_position.y))) / pull
	var way := global_position.x + facing * SHAKE_OFF_AT - player.global_position.x
	player.velocity = Vector2(way / falls + signf(way) * player.tuning.air_deceleration * falls * 0.5, -SHAKE_LIFT)
	gantry.shake = 1.4


func _call_backup() -> void:
	var enemy_data := load(str(config["backup"])) as EnemyData if ResourceLoader.exists(str(config["backup"])) else null
	if enemy_data == null or enemy_data.behavior == null:
		push_error("[JanusBoss] %s 的增援資料讀不到：%s" % [data.id, config["backup"]])
		return
	if _living_backups() >= int(config["max_backup"]) or _backups.size() >= int(config["backup_total"]):
		return
	var target := _target()
	var side := 1.0 if target == null or target.global_position.x < _anchor.x else -1.0
	var enemy := enemy_data.behavior.new() as Enemy
	enemy.configure(enemy_data)
	enemy.position = _floor_at(Vector2(_anchor.x + side * 210.0, global_position.y - 8.0))
	get_parent().add_child(enemy)
	_backups.append(weakref(enemy))
	Fx.flash_light(gantry.comm_point(), Palette.WARNING, 70.0, 1.6, 0.2)


func _living_backups() -> int:
	return _backups.filter(func(ref: WeakRef) -> bool:
		var enemy := ref.get_ref() as Enemy
		return enemy != null and enemy.is_inside_tree() and not enemy.is_dying()).size()


# ---------------------------------------------------------------------------
# 第三段：頂住夾臂，讓他自己出來
# ---------------------------------------------------------------------------

## 換階段的演出（資料 phases[].beat）。沒有演就直接擺成演完的樣子。
func _phase_shift_enter() -> void:
	super._phase_shift_enter()
	if beat() == null:
		for row: Array in (current_phase().get("beat", {}) as Dictionary).get("cues", []):
			_beat_cue(StringName(str(row[1])), true)


func _on_beat_ended(told: Dictionary) -> void:
	super._on_beat_ended(told)
	if phase == CLOSING:  # 接下來是關門，不出招
		_opening = &""
		_opening_slow = 1.0


func beat_point(what: StringName) -> Vector2:
	match what:
		&"hatch":
			return gantry.global_position + gantry.mirror(JanusGantry.HATCH_AT + Vector2(0.0, 14.0))
		&"seat":
			return gantry.global_position + gantry.mirror(JanusGantry.CABIN_AT + Vector2(0.0, -4.0))  # 頭頂留出說話的位置
		&"comm":
			return gantry.comm_point() + Vector2(0.0, 14.0)
		&"gate":  # 機器自己要開過去關門的地方；已經在那裡就先往她那邊衝一段
			var spot := _anchor.x - CLOSE_BACK
			return Vector2(spot if absf(spot - global_position.x) > BOLT_FROM else global_position.x + facing * BOLT_AHEAD, global_position.y)
	return Vector2.INF


func _beat_cue(cue: StringName, settled: bool) -> void:
	match cue:
		&"hatch":
			if settled:
				gantry.hatch_gone = true
			else:
				_drop_hatch()
		&"stall", &"restart":
			gantry.powered = cue == &"restart"
			if not settled:
				gantry.shake = 1.4
		&"sheet", &"sheet_down":
			gantry.sheet = cue == &"sheet"
		&"signs", &"forgets":
			gantry.sheet_signed = cue == &"signs"
		&"arms_out":
			closing.unfold(settled)
		&"grip", &"let_go":
			closing.gripping = cue == &"grip" and not settled
		&"bitten", &"pulls", &"lurches":
			if not settled:
				gantry.shake = 0.6 if cue == &"pulls" else 1.4
		&"jams", &"unjams":
			gantry.lever_jammed = cue == &"jams" and not settled
		&"shuts":
			closing.shutting = true
			if not settled:
				gantry.shake = 2.0


func _phase_shift_tick(delta: float) -> void:
	super._phase_shift_tick(delta)
	if phase == CLOSING and fsm.is_in(&"idle"):
		fsm.transition(&"closing")


func _idle_tick(delta: float) -> void:
	if phase == CLOSING:
		fsm.transition(&"closing")
		return
	if _hungry and not lunched:
		fsm.transition(&"lunch")
		return
	super._idle_tick(delta)


## 十二點了：走回櫃檯旁、熄燈、打開便當。吃完當作什麼事都沒有。
func _lunch_enter() -> void:
	lunched = true
	_resting = 0.0
	_strike.disarm()
	_play_if_written(LUNCH_SCENE)


func _lunch_tick(delta: float) -> void:
	var gap := _anchor.x + LUNCH_AT - global_position.x
	if _resting == 0.0 and absf(gap) > 3.0:
		facing = int(signf(gap))
		velocity.x = signf(gap) * data.move_speed * 1.6
		return
	velocity.x = 0.0
	if _resting == 0.0:
		gantry.powered = false
		gantry.scan_height = JanusGantry.ARM_HOME
		Sfx.play(&"gate_power_down")
		GameState.set_flag(LUNCH_FLAG, true)
		if phase == FORGET:
			_steps.start(&"lunch")
	_resting += delta
	if _resting >= (LUNCH_WITH_BOX if has_lunchbox else LUNCH_TIME) and not _steps.is_occupied():
		_restart = true
		_play_if_written(BACK_SCENE)
		fsm.transition(&"idle")


func _lunch_exit() -> void:
	gantry.powered = true
	_resting = 0.0
	_steps.stop()


func is_resting() -> bool:
	return fsm.is_in(&"lunch") and _resting > 0.0


## 還在走回櫃檯的路上，手先不動。
func _current_pose() -> StringName:
	if fsm.is_in(&"windup") and _hesitate > 0.0:
		return &"janus.stutter"
	return &"janus.seated" if fsm.is_in(&"lunch") and _resting == 0.0 else super._current_pose()


## 有人敲他的便當盒（NE-614）：停下手邊這一步，抬頭問現在幾點。沒在做事的時候敲就沒事。
func hear_lunchbox() -> bool:
	if _dying or halted or phase == CLOSING or not (fsm.is_in(&"windup") or fsm.is_in(&"act")):
		return false
	_asked_time = true
	_interrupted = true
	_telegraph_left = 0.0
	fsm.transition(&"yanked")
	return true


## 故事線的句子還沒寫就安靜。
func _play_if_written(id: StringName) -> void:
	if Story.has_scene(id):
		Story.play(id)


## 等待燈條：叫號時亮著，人退到線後就暗下來；要推人的時候閃。
func lamp_color(side: int) -> Color:
	if not _awake or halted or not gantry.powered or phase != QUEUE or side != facing or not fsm.is_in(&"windup") and not fsm.is_in(&"act"):
		return JanusHall.OFF
	if _kind_of(_move_id) == &"shove":
		return Palette.DANGER if Settings.get_reduce_flashes() or fmod(fsm.time_in_state, BLINK) < BLINK * 0.55 else JanusHall.OFF
	var target := _target()
	if target != null and is_behind_line(target.global_position) or _kind_of(_move_id) != &"call":
		return Palette.WARNING.darkened(0.62)
	return Palette.WARNING


func _closing_enter() -> void:
	velocity.x = 0.0
	_play_if_written(&"ch3_608_closing")


## 門架先退回櫃檯那一側的關門位置：兩邊夾臂底下都是平地，高台不會擋住人。
func _closing_tick(delta: float) -> void:
	velocity.x = 0.0
	if closing.active:
		closing.tick(delta)
		return
	var gap := _anchor.x - CLOSE_BACK - global_position.x
	global_position.x += clampf(gap, -CLOSE_SPEED * delta, CLOSE_SPEED * delta)
	if absf(gap) < 0.5:
		closing.start(straps_left)


func _on_strap_opened() -> void:
	straps_left -= 1
	Sfx.play(&"gate_strap_open")
	_play_if_written(StringName("ch3_608_strap_%d" % (STRAPS - straps_left)))
	if straps_left > 0:
		_save_progress("comm_flag", true)
		return
	_set_free()


## 他解開最後一條：機器停住、留在原地，他自己爬下來走回櫃檯。
func _set_free() -> void:
	if halted:
		return
	halted = true
	HudRules.boss_fight = false  # 停住就打完了：旁邊的東西可以用
	closing.stop()
	_show_way_out(true)
	hall.stay_behind()
	gantry.stay_behind(_anchor.x)
	closing.reparent(gantry.get_parent())  # 夾臂是機器的，不跟著他走
	if rig != null:
		rig.rotation = 0.0
	_strike.disarm()
	velocity = Vector2.ZERO
	AttackTokens.enemy_release(self)
	if contact != null:
		contact.active = false
	fsm.transition(&"halted")
	_refresh_parts()
	GameState.set_flag(_flag("stability_flag"), 0)
	Sfx.play(&"gate_power_down")
	Feel.play(&"boss_death")
	EventBus.boss_bar_closed.emit()


## 他爬下來的時候鏡頭往他那邊帶；她照樣能動。
func _show_way_out(on: bool) -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	var target := _target()
	if camera == null or on and target == null:
		return
	if on:
		camera.acquire_presentation_focus(self, camera.dialogue_point((global_position.x + target.global_position.x) * 0.5, global_position.y))
	else:
		camera.release_presentation_focus(self)


## 走到凳子旁邊，櫃檯的他接手（劇情 C12），閘門退開。
func _halted_tick(delta: float) -> void:
	if rig != null and not rig.position.is_zero_approx():
		_step_down()
		return
	if fsm.time_in_state > WAY_OUT_TIME:
		_show_way_out(false)
	var gap := _anchor.x + STOOL_AT - global_position.x
	if absf(gap) > 3.0 and fsm.time_in_state < 6.0:
		facing = int(signf(gap))
		velocity.x = facing * WALK_SPEED
		return
	velocity.x = 0.0
	if pin_pulled:
		return
	pin_pulled = true
	EventBus.mechanism_toggled.emit(pattern.gate_channel, true)
	var message := pattern.unlock_message_for(Story.language)
	if not message.is_empty():
		EventBus.toast_requested.emit(message)
	_drop_story_reward()
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	fade.tween_callback(queue_free)


## 分兩步從踏板踩到地上：每一步先跨出去再把重心放下，中間停一下。
func _step_down() -> void:
	var seat := gantry.mirror(JanusGantry.SEAT)
	var t := fsm.time_in_state - STAND_UP_TIME
	velocity.x = 0.0
	if t < 0.0:
		return
	facing = int(signf(_anchor.x + STOOL_AT - global_position.x))
	var step := STEP_DOWN_TIME + STEP_REST
	var done := 0.0
	for i in 2:
		done += 0.5 * smoothstep(0.0, 1.0, (t - step * i) / STEP_DOWN_TIME)
	if fmod(t, step) < STEP_DOWN_TIME:
		velocity.x = facing * CLIMB_SPEED
	rig.position = seat * (1.0 - done) if t < step * 2.0 else Vector2.ZERO


const HALT_TRUCE := [&"dormant", &"halted"]


func truce_states() -> Array:
	return HALT_TRUCE


# ---------------------------------------------------------------------------
# 畫面
# ---------------------------------------------------------------------------

func _show_telegraph() -> void:
	super._show_telegraph()
	if closing != null and closing.warning > 0.0:
		var span := closing.danger_span()
		if not gantry.scanner_gone:
			show_beam(JanusClosing.SCAN_REACH, closing.warning, true)
		telegraph_fx().ground(global_position + Vector2(span.x, 0.0), global_position + Vector2(span.y, 0.0), closing.warning, Palette.DANGER)
	if gantry == null or not (fsm.is_in(&"windup") or fsm.is_in(&"act")):
		return
	var windup := fsm.is_in(&"windup")
	match _kind_of(_move_id):
		&"scan":
			var amount := _windup_amount() if windup else 1.0
			if not windup and not _strike.is_armed():  # 兩道之間：第二道的高度先亮
				amount = clampf(fsm.time_in_state * _speed() / maxf(0.05, _param("sweep_time", 0.4) + _param("gap", 0.4)), 0.0, 1.0)
				windup = true
			show_beam(maxf(0.0, _param("reach", 200.0) - 60.0) if windup else _scan_extent, amount, windup)
		&"shove":
			if windup:
				telegraph_fx().ground(global_position + Vector2(facing * 44.0, 0), global_position + Vector2(facing * (50.0 + _param("distance", 104.0)), 0), 0.3 + 0.7 * _windup_amount(), Palette.WARNING)


## 掃描光：預兆時只有那個高度的灰被點亮，掃出去的是一小片往前推的光。
func show_beam(reach: float, amount: float, hint: bool) -> void:
	var lens := Vector2(gantry.scan_point().x, global_position.y - gantry.scan_height)
	if hint:
		telegraph_fx().hot_beam(lens, lens + Vector2(facing * reach, 0.0), SCAN_HINT * amount, Palette.DANGER, false)
		telegraph_fx().charge(lens, amount, Palette.DANGER, 6.0 + 6.0 * amount)
		return
	telegraph_fx().charge(lens, 0.6, Palette.DANGER, 8.0)
	var y := minf(lens.y, global_position.y - TelegraphFx.SWEEP_HALF)  # 低的那一道貼著地面，不切進地板
	telegraph_fx().sweep(Vector2(lens.x + facing * maxf(0.0, reach - SCAN_TRAIL), y), Vector2(lens.x + facing * reach, y), 0.99)


## 要動手的是機器：亮的是掃描的鏡頭，壞了就是前面那盞燈，不是他的臉。
func _eye_point() -> Vector2:
	if gantry == null:
		return super._eye_point()
	return gantry.global_position + gantry.mirror(JanusGantry.LAMPS[0]) if gantry.scanner_gone else gantry.scan_point()
