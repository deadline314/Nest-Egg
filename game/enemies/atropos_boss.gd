class_name AtroposBoss
extends PatternBoss
## 清理隊長裁（NE-609，設計見 design/15-combat-feel/BOSS_REDESIGN.md）。數值在 data/bosses/atropos.json，這裡是她自己的規矩：
## 她只看得到前面；做到一半的東西她放不下；線裡面的一律擦掉，包括她自己。
## 第一段：釘子拉線框住凜，時間到就擦。釘子打得動，她也推得動：讓她自己待在線裡夠多次（hooks.catches），她才停手。
## 中段的停手與鷺的那一場照舊（MIDPOINT、DEPARTED、RETREAT 只由登記過的演出推進）。
## 第二段：燈滅、貨清光，她沿著線衝過來，三次交手；躲過之後打中她的背才算數。
## 打身體不扣什麼：體力打一下就回來，畫面上也沒有血條。

const MIDPOINT := &"ch4_atropos_midpoint_ready"
const DEPARTED := &"ch4_egret_departed"
const RETREAT := &"ch4_atropos_retreat_ready"
const OFFICE := &"ch4_office_access"
const RAIL_HOST := &"ch4_egret_at_rail"
const HOLD_TRUCE := [&"dormant", &"work_hold"]
const RETREAT_SPEED_SCALE := 1.9
const SHUTTER_DEPTH := 16.0
const CAUGHT_EVENT := &"caught"
const RULER := &"ruler"
const RULER_GRIP := Vector2(-36.0, 0.0)
const RULER_TILT := -0.4  # 握在哪裡，離圖中心多遠（圖的像素）；靠近刻度那端，黑握把才不會露一截在黑手套前面
const VISOR := &"visor"
const DARK := &"atropos_duel"
const DARK_PROFILE := preload("res://data/lighting/atropos_dark.tres")
const ART := "res://art/bosses/atropos/%s.png"
const WIRE_SOURCE := &"atropos_wire"
const DUEL_SOURCE := &"atropos_duel"
## 她離多近就不閃，改用尺撥開。
const SWAY_NEAR := 58.0
const SWAY_LOOK := 74.0
const SWAY_TIME := 0.32
## 被推了一下之後多久才會再被推動。
const STUMBLE_REST := 1.4
## 停手前，最後一次被夾住的樣子要看得到這麼久。
const HAND_OVER_AFTER := 1.2
## 面罩壞了以後，正面連中幾發會打斷她。
const FLINCH_HITS := 3
const FLINCH_TIME := 0.55
## 決鬥時離她多近她會先退開。
const DUEL_NEAR := 150.0
const DUEL_FAR := 260.0
## 工作廊兩端外面多遠的燈也算。
const LAMP_MARGIN := 60.0
## 她和凜中間往兩邊多遠以內的燈在畫面裡。
const LAMP_REACH := 300.0
## 切斷之後手上那一截線幾秒淡掉。
const LAMP_WIRE_FADE := 0.25

var frame: AtroposFrame
var line: AtroposLine
var goods: Array[AtroposGoods] = []

var _retreat_exit_x := 0.0
var _retreat_limit := 0.0
var _low := 0.0
var _high := 0.0
var _floor := 0.0
var _caught := 0
var _need := 3
## 做到一半、她惦記著的那一疊。
var _unfinished: AtroposGoods
var _nagged := false
var _behind_for := 0.0
var _sway_left := 0.0
var _stumble_rest := 0.0
var _front_hits := 0
## 決鬥：贏了幾次、輸了幾次、這一衝有沒有過了她、過了之後背對著她。
var _won := 0
var _lost := 0
var _passed := false
var _struck := false
var _open := false
var _duel_need := 3
var _dir := 1.0
var _dark := false
## 停手結束、還沒演的那一段：等劇情把控制權還回來才開始。
var _cut_due := false
## 演出裡一盞一盞切掉的燈；打完亮回來。
var _cut_lamps: Array[Lamp] = []
## 她手上的線現在繃到哪一盞燈，切掉之後剩幾成還沒淡掉。
var _wired_lamp: Lamp
var _wire_left := 0.0
var _bullets_pass := false
var _ruler: Sprite2D
var _visor: Sprite2D
var _hand_points := PackedVector2Array()
var _hand_ghost := PackedVector2Array()
var _hand_shine := PackedColorArray()
var _hand_dim := PackedColorArray()


func _setup_states() -> void:
	super._setup_states()
	_armor_hinted = true  # 怎麼打由她的動作說，不出字
	_hinted_back = true
	fsm.add(&"work_hold", _hold_tick, _hold_enter)
	fsm.add(&"work_retreat", _retreat_tick, _retreat_enter)
	_floor = global_position.y
	_read_hooks()
	frame = AtroposFrame.new()
	add_child(frame)
	frame.setup(pattern.hooks, _low, _high)
	frame.slammed.connect(_on_slam)
	line = AtroposLine.new()
	add_child(line)
	line.setup(_low, _high)
	_hand_points.resize(9)
	_hand_ghost.resize(9)
	_hand_shine.resize(9)
	_hand_dim.resize(9)
	_dress()
	GameState.flag_changed.connect(_on_arena_flag)
	EventBus.player_died.connect(_on_player_died)
	health.floor_health = 1
	if GameState.has_flag(RETREAT) or GameState.has_flag(OFFICE):
		_hold_enter()
		queue_free()
	elif GameState.has_flag(DEPARTED):
		_apply_phase(1, false)
	else:
		_stock_goods()
		if GameState.has_flag(MIDPOINT):
			fsm.transition(&"work_hold")


func _read_hooks() -> void:
	var arena: Variant = pattern.hooks.get("arena")
	if arena is Array and (arena as Array).size() == 2 and float(arena[0]) < float(arena[1]):
		_low = float(arena[0])
		_high = float(arena[1])
	else:
		push_error("[Atropos] data/bosses/atropos.json 的 hooks.arena 要是左右兩個 x（目前 %s），改用她身邊 320 像素" % [arena])
		_low = global_position.x - 320.0
		_high = global_position.x + 320.0
	_need = maxi(1, int(pattern.hooks.get("catches", _need)))
	_duel_need = clampi(int(pattern.hooks.get("exchanges", _duel_need)), 1, 9)


func _stock_goods() -> void:
	var listed: Variant = pattern.hooks.get("goods", [])
	if not listed is Array:
		push_error("[Atropos] data/bosses/atropos.json 的 hooks.goods 不是陣列，場上沒有貨")
		return
	for i in (listed as Array).size():
		var stack := AtroposGoods.new()
		stack.name = "Goods%d" % i
		add_child(stack)
		if listed[i] is Dictionary and stack.setup(listed[i], _floor, "data/bosses/atropos.json 的 hooks.goods[%d]" % i):
			goods.append(stack)
			add_collision_exception_with(stack.body())  # 她走慣了，貨不擋她
		else:
			stack.queue_free()


## 左手的尺與臉上的面罩：掛在骨頭上，壞了換成斷的那一張。
func _dress() -> void:
	_ruler = _wear_piece(&"hand_back", &"ruler", _back_palm(), RULER_TILT, RULER_GRIP, -7)
	_visor = _wear_piece(&"head", &"visor", Vector2(2.9, -5.2), 0.0)


## 後手的掌心（手骨的本地座標）；讀不到手的圖就用手腕前面一點。
func _back_palm() -> Vector2:
	var hand := rig.contact_part(&"hand_back") if rig != null else null
	var at := rig.hand_source_point(&"back", hand.texture.get_size() * PALM) if hand != null and hand.texture != null else Vector2.INF
	return at if at.is_finite() else Vector2(2.5, 0.0)


func _wear_piece(bone_name: StringName, art: StringName, at: Vector2, angle: float, grip := Vector2.ZERO, depth := 6) -> Sprite2D:
	var bone := anchor_node(bone_name)
	var texture := _piece_art(art)
	if bone == null or texture == null:
		return null
	var piece := Sprite2D.new()
	piece.name = String(art).capitalize()
	piece.texture = texture
	piece.scale = Vector2.ONE * 0.1
	piece.position = at
	piece.offset = -grip
	piece.rotation = angle
	piece.z_index = depth
	bone.add_child(piece)
	return piece


func _piece_art(art: StringName) -> Texture2D:
	var path := ART % art
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	push_error("[Atropos] 找不到 %s，她身上少一件東西" % path)
	return null


# ---------------------------------------------------------------------------
# 停手、交接與撤離
# ---------------------------------------------------------------------------

## 停手交接時受擊、接觸與招式都停了，場地裡的劇情人物要能照常交談（NE-432）。
func truce_states() -> Array:
	return HOLD_TRUCE


## 只看距離：凜站在貨後面，她也知道有人進來了。
func _dormant_tick(_delta: float) -> void:
	velocity.x = 0.0
	var target := _target()
	if target != null and absf(target.global_position.x - global_position.x) < pattern.wake_range and absf(target.global_position.y - global_position.y) < 140.0:
		_meet()


func _wake() -> void:
	if _awake or fsm.is_in(&"work_hold") or is_queued_for_deletion():
		return
	super._wake()
	if phase == 1:
		_lights_out()


## 沒有血條，只有名字；下面幾格是還要幾次。
func _show_boss_bar(display_name: String) -> void:
	EventBus.boss_started.emit(display_name, 0)
	EventBus.boss_phase_marks_changed.emit(PackedFloat64Array())
	_show_cells()


func _show_cells() -> void:
	var total := _need if phase == 0 else _duel_need
	_emit_cells(float(total - (_caught if phase == 0 else _won)), total)


## 打身體不推進什麼。
func _on_health_changed(current: int, maximum: int) -> void:
	if current < maximum:
		health.current = maximum


func _has_living_player() -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	return is_instance_valid(player) and not player.is_dead()


func _on_arena_flag(id: StringName, value: Variant) -> void:
	if id == DEPARTED and value == true and fsm.is_in(&"work_hold") and _has_living_player():
		if not finish_phase(CAUGHT_EVENT, false):
			_apply_phase(1, false)
		hurtbox.enabled = true
		if _awake:
			HudRules.boss_fight = true
			_show_cells()
			fsm.transition(&"intro")
			_cut_due = BossBeat.is_due(self)
			if not _cut_due:
				_lights_out()
		else:
			fsm.transition(&"dormant")


func _intro_tick(delta: float) -> void:
	if not _cut_due:
		super._intro_tick(delta)
		return
	velocity.x = 0.0
	_face_target()
	if Story.is_cinematic_active() or GameplayLock.is_locked():
		return
	_cut_due = false
	if not act_out_phase():
		_lights_out()


# ---------------------------------------------------------------------------
# 換階段的演出（資料 phases[].beat，NE-650）
# ---------------------------------------------------------------------------

func beat_point(point_name: StringName) -> Vector2:
	if point_name != &"line":
		return Vector2.INF
	return Vector2((global_position.x + _line_end()) * 0.5, _floor - 40.0)


func _beat_cue(cue: StringName, settled: bool) -> void:
	match cue:
		&"lamp_wire":
			if not settled:
				_wire_lamp()
		&"lamp_out":
			if not settled:
				_cut_wired_lamp()
		&"all_dark":
			_lights_out()
		&"line_high":
			if settled:
				return
			line.cast(AtroposLine.Shape.HIGH, hand_point(&"hand_front"), Vector2(_line_end(), _floor))
			_hold_line()
			line.show_sweep()
			Sfx.play(&"atropos_line_dark", 0.0, 0.0, 1)
		&"line_low":
			if settled or not line.active:
				return
			line.shape = AtroposLine.Shape.BOTH
			line.show_sweep()
			Sfx.play(&"atropos_line_release", -6.0, 0.04, 1, 0.8)


func _hold_line() -> void:
	line.hold(hand_point(&"hand_front"), hand_point(&"foot_front"))


## 拉到凜的另一邊，和決鬥時一樣。
func _line_end() -> float:
	var target := _target()
	return clampf((target.global_position.x if target != null else global_position.x + facing * 160.0) + facing * 70.0, _low, _high)


## 畫面裡還亮著、離凜最遠的那一盞：她手上的線先繃到那裡，看得出是她要切的（ST-98）。
func _wire_lamp() -> void:
	var target := _target()
	var rin_x := target.global_position.x if target != null else global_position.x
	var middle := (rin_x + global_position.x) * 0.5
	_wired_lamp = Lamp.farthest_lit(rin_x, maxf(_low - LAMP_MARGIN, middle - LAMP_REACH), minf(_high + LAMP_MARGIN, middle + LAMP_REACH))
	_wire_left = 1.0


func _cut_wired_lamp() -> void:
	if not is_instance_valid(_wired_lamp):
		return
	_wired_lamp.cut = true
	_cut_lamps.append(_wired_lamp)
	Sfx.play(&"atropos_lamp_cut", 0.0, 0.05, 1)


func _on_beat_ended(told: Dictionary) -> void:
	line.stow()
	_wired_lamp = null
	super._on_beat_ended(told)


## 剩下的貨一次清光，工作廊的燈全滅，只剩線上的反光。
func _lights_out() -> void:
	if _dark:
		return
	_dark = true
	for stack in goods:
		stack.erase(-INF, INF)
		stack.queue_free()
	goods.clear()
	_unfinished = null
	EventBus.lighting_override_requested.emit(DARK, DARK_PROFILE, 0.35)
	Sfx.play(&"atropos_corridor_dark", 0.0, 0.0, 2)
	Feel.play(&"boss_phase_shift")


func _lights_back() -> void:
	if _dark:
		_dark = false
		EventBus.lighting_override_cleared.emit(DARK, 1.6)
	for lamp in _cut_lamps:
		if is_instance_valid(lamp):
			lamp.cut = false
	_cut_lamps.clear()


func _exit_tree() -> void:
	_lights_back()
	super._exit_tree()


func _on_player_died(_cause: StringName) -> void:
	if not is_queued_for_deletion():
		fsm.transition(&"work_hold")
		if _awake:
			EventBus.boss_bar_closed.emit()


func _hold_enter() -> void:
	velocity = Vector2.ZERO
	_telegraph_left = 0.0
	_marks.clear()
	_open = false
	_staggered = false
	frame.stow()
	line.stow()
	queue_redraw()
	hurtbox.enabled = false
	if contact != null:
		contact.active = false
	ProjectilePool.clear_in_radius(global_position, pattern.wake_range * 2.0, Combat.Team.ENEMY)


func _hold_tick(_delta: float) -> void:
	velocity.x = 0.0


func _present_handoff() -> void:
	if not is_inside_tree() or not _has_living_player() or not fsm.is_in(&"work_hold"):
		return
	HudRules.boss_fight = false  # 她停手了：取消對話以後還要能再找鷺說話，格子留著
	GameState.set_flag(MIDPOINT, true)
	var at := get_parent()
	while at != null and not at is Level:
		at = at.get_parent()
	if at is Level:
		for actor: NpcActor in (at as Level).npc_sources:
			if actor.data.id == RAIL_HOST and actor.is_present():
				# Its normal interaction remains available after cancellation.
				await actor._talk()
				return
	push_error("[Atropos] Missing the active arena host: %s" % RAIL_HOST)


func _retreat_enter() -> void:
	if _awake:
		EventBus.boss_bar_closed.emit()
		_try_drop(false)
	_hold_enter()
	_lights_back()
	facing = 1
	_retreat_exit_x = float(pattern.hooks.get("retreat_x", _anchor.x + 100.0))
	_retreat_limit = maxf(1.0, (_retreat_exit_x - global_position.x) / maxf(1.0, data.move_speed * RETREAT_SPEED_SCALE) + 0.8)


func _retreat_tick(_delta: float) -> void:
	var remaining := _retreat_exit_x - global_position.x
	if remaining <= 0.0 or fsm.time_in_state >= _retreat_limit:
		if _has_living_player():
			GameState.set_flag(RETREAT, true)
			queue_free()
		return
	modulate.a = clampf(remaining / SHUTTER_DEPTH, 0.0, 1.0)
	velocity.x = data.move_speed * RETREAT_SPEED_SCALE


# ---------------------------------------------------------------------------
# 她看得到什麼
# ---------------------------------------------------------------------------

func _kind() -> StringName:
	return StringName(_move().get("kind", &"")) if fsm.is_in(&"windup") or fsm.is_in(&"act") or fsm.is_in(&"recover") else &""


## 擦完低頭看成果。
func is_looking_down() -> bool:
	return fsm.is_in(&"recover") and _kind() == &"frame"


## 她有沒有在看前面。
func is_watching() -> bool:
	return _awake and not _staggered and not is_part_broken(VISOR) and not is_looking_down() and _kind() != &"finish" and not _is_going_back() and not fsm.is_in(&"work_retreat")


func _in_front(x: float) -> bool:
	return (x - global_position.x) * facing > 0.0


## 從背後繞過去，她要過一下才轉身；拉線的時候更慢，回頭做完那一疊的時候完全不管。
func _face_target() -> void:
	if _awake and phase == 0 and _behind_for < _turn_delay():
		return
	super._face_target()


func _turn_delay() -> float:
	if _kind() == &"finish":
		return INF
	return float(pattern.hooks.get("turn_wire" if frame.is_busy() else "turn", 0.5))


func _guard(info: DamageInfo) -> Hurtbox.Guard:
	return Hurtbox.Guard.BLOCK if is_watching() and _hit_from_front(info) else Hurtbox.Guard.NONE


func _on_blocked(info: DamageInfo) -> void:
	super._on_blocked(info)
	Fx.sparks(hand_point(&"hand_back"), Palette.WARNING, 3, 120.0, 0.18, Vector2(facing, -0.6), 0.8)


## 正面遠遠射來的子彈：她側身讓過去，不會打在身上。
func _tick_sway(delta: float) -> void:
	_sway_left = maxf(0.0, _sway_left - delta)
	var target := _target()
	var free := fsm.is_in(&"idle") or fsm.is_in(&"recover") or _kind() == &"frame"
	var by := free and is_watching() and target != null and _in_front(target.global_position.x) and absf(target.global_position.x - global_position.x) > SWAY_NEAR
	if by != _bullets_pass:
		_bullets_pass = by
		_let_bullets_by(by)
	if not by or _sway_left > 0.0 or ProjectilePool.active_count() == 0:
		return
	for node in ProjectilePool.container().get_children():
		var shot := node as Projectile
		if shot == null or not shot.active or shot.team != Combat.Team.PLAYER or shot.velocity.x * facing >= 0.0:
			continue
		var ahead := (shot.global_position.x - global_position.x) * facing
		if ahead > 0.0 and ahead < SWAY_LOOK and absf(shot.global_position.y - _center().y) < data.body_size.y * 0.7:
			_sway_left = SWAY_TIME
			Fx.dust(global_position, 2, 24.0)
			return


## 子彈只碰外圍那一圈（Hurtbox.use_outline）；近戰與爆炸照舊碰得到她。
func _let_bullets_by(on: bool) -> void:
	for box: Hurtbox in hurtbox.find_children("BulletReach", "Hurtbox", false, false) if hurtbox.outline != null else [hurtbox]:
		if on:
			box.collision_layer &= ~Layers.ENEMY_BULLET_TARGET
		else:
			box.collision_layer |= Layers.ENEMY_BULLET_TARGET


func _physics_process(delta: float) -> void:
	var target := _target()
	var behind := target != null and absf(target.global_position.x - global_position.x) > 2.0 and not _in_front(target.global_position.x)
	_behind_for = _behind_for + delta if behind else 0.0
	_stumble_rest = maxf(0.0, _stumble_rest - delta)
	super._physics_process(delta)
	if _dying or pattern == null:
		return
	_tick_sway(delta)
	var exposed := _awake and (not is_watching() or behind)
	if exposed != has_tag("exposed"):
		set_tag("exposed", exposed)
	if contact != null and _awake and not fsm.current in HOLD_TRUCE:
		var hands_busy := fsm.is_in(&"act") and _kind() in [&"frame", &"finish"]  # 兩手都在線上，從她身邊跑過去不會被打
		contact.active = phase == 0 and not _staggered and not hands_busy and not fsm.is_in(&"work_retreat")
	var snagged := frame.is_busy() and (_staggered or frame.is_committed()) and frame.contains_x(global_position.x, 8.0)
	if snagged != frame.snagged:
		frame.snagged = snagged


# ---------------------------------------------------------------------------
# 待機與選招
# ---------------------------------------------------------------------------

func _is_going_back() -> bool:
	return phase == 0 and fsm.is_in(&"idle") and _unfinished != null


func _idle_tick(delta: float) -> void:
	if frame.is_busy():  # 被打斷之後線還繃著：她回去守著它
		fsm.transition(&"act")
		return
	if phase == 0 and _unfinished != null:
		if _unfinished.is_half_done():
			_go_back(delta)
			return
		_unfinished = null
	super._idle_tick(delta)


## 走回那一疊旁邊，背對著凜，把剩下的那一截重新量一次。
func _go_back(delta: float) -> void:
	if not _nagged:
		_nagged = true
		_say(StringName(str(pattern.hooks.get("unfinished_scene", ""))), "")
	var bounds := _unfinished.bounds()
	var middle := (bounds.x + bounds.y) * 0.5
	var target := _target()
	var side := signf((target.global_position.x if target != null else global_position.x) - middle)
	side = side if side != 0.0 else 1.0
	var reach := (bounds.y - bounds.x) * 0.5 + _finish_margin() + _gap()
	var spot := clampf(middle + side * reach, _low, _high)
	var left := spot - global_position.x
	if absf(left) > 5.0:
		facing = 1 if left > 0.0 else -1
		velocity.x = move_toward(velocity.x, signf(left) * float(pattern.hooks.get("go_back_speed", 92.0)), IDLE_ACCEL * delta)
		fsm.time_in_state = 0.0
		return
	velocity.x = move_toward(velocity.x, 0.0, IDLE_ACCEL * delta)
	facing = 1 if middle > global_position.x else -1
	if fsm.time_in_state >= 0.25:
		_move_id = _move_named(&"finish")
		_start_move()


func _move_named(kind: StringName) -> StringName:
	for id: StringName in pattern.moves:
		if pattern.moves[id]["kind"] == kind:
			return id
	return &""


func _idle_speed(target: Node2D) -> float:
	if phase == 0 or target == null:
		return super._idle_speed(target) if _inside(global_position.x + facing * 12.0) else 0.0
	var gap := absf(target.global_position.x - global_position.x)
	var way := -float(facing) if gap < DUEL_NEAR else (float(facing) if gap > DUEL_FAR else 0.0)
	return way * data.move_speed * 1.5 if _inside(global_position.x + way * 14.0) else 0.0


func _inside(x: float) -> bool:
	return x > _low and x < _high


func _implements_kind(kind: StringName) -> bool:
	return kind in [&"frame", &"finish", &"duel"]


func _custom_move_usable(_id: StringName, kind: StringName) -> bool:
	var target := _target()
	if target == null or kind == &"finish":
		return false
	var level_with := absf(target.global_position.y - _floor) < 60.0
	match kind:
		&"frame":
			return not frame.is_busy() and level_with and _inside(target.global_position.x)
		&"duel":
			var gap := absf(target.global_position.x - global_position.x)
			return level_with and _inside(target.global_position.x) and (gap >= DUEL_NEAR - 30.0 or not _inside(global_position.x - facing * 16.0))
	return false


# ---------------------------------------------------------------------------
# 第一段：量、拉、擦
# ---------------------------------------------------------------------------

func _gap() -> float:
	return float(pattern.hooks.get("gap_broken" if is_part_broken(RULER) else "gap", 26.0))


func _finish_margin() -> float:
	return 9.0


func _custom_windup_enter(kind: StringName) -> void:
	if kind != &"duel":
		return
	_dir = float(facing)
	_passed = false
	_struck = false
	var target := _target()
	var reach := _param("beyond", 110.0)
	var to := clampf((target.global_position.x if target != null else global_position.x + _dir * 160.0) + _dir * reach, _low, _high)
	line.cast([AtroposLine.Shape.HIGH, AtroposLine.Shape.LOW, AtroposLine.Shape.BOTH][_won % 3], hand_point(&"hand_front"), Vector2(to, _floor))
	Sfx.play(&"atropos_line_dark", 0.0, 0.0, 1)  # 1.1 秒到頂，就是她衝出來的時候


func _custom_windup_tick(kind: StringName, _delta: float) -> void:
	if kind == &"frame":
		_face_target()
	elif kind == &"duel":
		line.follow(global_position, _windup_amount())


func _custom_act_enter(kind: StringName) -> void:
	match kind:
		&"frame":
			_cast_frame()
		&"finish":
			if _unfinished == null or frame.is_busy():
				return
			var bounds := _unfinished.bounds()
			frame.cast(hand_point(&"hand_front"), bounds.x - _finish_margin(), bounds.y + _finish_margin(), _floor, _param("time", 2.6), _param("commit", 0.9))
		&"duel":
			velocity.x = _dir * _param("speed", 620.0)
			Fx.dust(global_position, 8, 90.0)
			Sfx.play(&"dash", -2.0, 0.04, 2, 1.1)
			CharacterSounds.play(data.id, &"attack", -3.0)


func _cast_frame() -> void:
	if frame.is_busy():
		return  # 被打斷過，線還在走
	var target := _target()
	var middle := target.global_position.x if target != null else global_position.x + facing * 110.0
	var half := _param("half", 72.0) * (_param("broken_half", 1.35) if is_part_broken(RULER) else 1.0)
	middle = clampf(middle, _low + half, _high - half)
	var hurried := is_part_broken(VISOR)
	frame.cast(hand_point(&"hand_front"), middle - half, middle + half, _floor, _param("time_blind" if hurried else "time", 3.0), _param("commit", 0.9))


func _custom_act_tick(kind: StringName, delta: float) -> void:
	match kind:
		&"frame", &"finish":
			if not frame.is_busy():
				fsm.transition(&"recover")
				return
			if kind == &"frame":
				_face_target()
			velocity.x = move_toward(velocity.x, _wire_walk(kind), 700.0 * delta)
		&"duel":
			_duel_tick()


## 她守在靠近自己的那根釘子外面；看到線蓋過來就退出去。最後那一下兩手都在線上，走不開。
func _wire_walk(kind: StringName) -> float:
	if kind == &"finish" or frame.is_committed() or not frame.is_taut():
		return 0.0
	var rect := frame.area()
	var left := rect.position.x - _gap()
	var right := rect.end.x + _gap()
	var go_left := global_position.x < rect.get_center().x
	if go_left and left < _low or not go_left and right > _high:
		go_left = not go_left
	var away := (left if go_left else right) - global_position.x
	return clampf(away * 8.0, -1.0, 1.0) * _param("walk", 95.0) if absf(away) > 2.0 else 0.0


func _on_slam() -> void:
	var rect := frame.area()
	var finishing := _kind() == &"finish" or _unfinished != null
	var hers := frame.contains_x(global_position.x, 3.0) and not fsm.is_in(&"work_hold")
	for stack in goods:
		stack.erase(rect.position.x, rect.end.x)
	_strike_player(rect.get_center(), rect.size - Vector2(8.0, 6.0), int(_params().get("damage", 2)), WIRE_SOURCE, 120.0, true)
	if finishing and _unfinished != null:
		_unfinished.revisited = true
	_unfinished = null
	for i in range(goods.size() - 1, -1, -1):
		if goods[i].is_gone():
			goods[i].queue_free()
			goods.remove_at(i)
		elif _unfinished == null and goods[i].is_half_done():
			_unfinished = goods[i]
			_nagged = false
	if hers:
		_catch(int(pattern.hooks.get("finish_worth", 3)) if finishing else 1)


## 她自己待在線裡。
func _catch(count: int) -> void:
	_caught = mini(_need, _caught + count)
	velocity.x = 0.0
	Fx.sparks(_center(), Palette.WARNING, 12, 200.0, 0.35, Vector2.UP, 2.4)
	Fx.shards(_center(), Color(0.25, 0.3, 0.4), 4, 120.0, 0.7, 3.5)
	Feel.shake_strength(6.0, 0.3)
	Feel.play(&"enemy_stagger", {"targets": [self]})
	CharacterSounds.play(data.id, &"hurt", 1.0)
	if rig != null:
		rig.flash(1.0)
	_show_cells()
	_queue_stagger(float(pattern.hooks.get("caught_stagger", 2.1)), &"caught")


func _yanked_tick(delta: float) -> void:
	super._yanked_tick(delta)
	if phase == 0 and _caught >= _need and _stagger_pose == &"caught" and fsm.time_in_state >= HAND_OVER_AFTER:
		fsm.transition(&"work_hold")
		_present_handoff.call_deferred()


func _yanked_exit() -> void:
	super._yanked_exit()
	_open = false


# ---------------------------------------------------------------------------
# 被打中
# ---------------------------------------------------------------------------

func _on_hit(info: DamageInfo) -> void:
	super._on_hit(info)
	_shoved(info)


func _on_part_worn(info: DamageInfo, id: StringName) -> void:
	super._on_part_worn(info, id)
	_shoved(info)


func _shoved(info: DamageInfo) -> void:
	if not _awake or _dying or fsm.current in HOLD_TRUCE or fsm.is_in(&"work_retreat"):
		return
	if _open:
		_win_exchange()
		return
	if phase != 0 or _staggered or _stumble_rest > 0.0:
		return
	var way := signf(info.knockback.x)
	if _hit_from_front(info) and is_part_broken(VISOR):
		_front_hits += 1
		if _front_hits < FLINCH_HITS or _kind() == &"frame":
			return
		_front_hits = 0
		_stumble_rest = STUMBLE_REST
		_queue_stagger(FLINCH_TIME, &"")
		velocity.x = -facing * 90.0
		return
	_stumble_rest = STUMBLE_REST
	_telegraph_left = 0.0
	_queue_stagger(float(pattern.hooks.get("stumble_time", 0.8)), &"stumble")
	# 子彈只讓她晃一小步，近身推的才推得遠。
	var shove := float(pattern.hooks.get("stumble_speed_bullet", 130.0) if info.is_projectile else pattern.hooks.get("stumble_speed", 215.0))
	velocity.x = (way if way != 0.0 else float(facing)) * shove
	Fx.dust(global_position, 5, 60.0)


func _on_part_broken(id: StringName) -> void:
	var piece := _ruler if id == RULER else _visor
	var broken := _piece_art(StringName("%s_broken" % id))
	if piece != null and broken != null:
		piece.texture = broken
	var at := _parts_by_id[id].center()
	Fx.shards(at, Color(0.7, 0.74, 0.8) if id == RULER else Color(0.9, 0.65, 0.2), 5, 170.0, 0.8, 3.0)
	Fx.sparks(at, Palette.WARNING, 8, 190.0, 0.3)
	Sfx.play(&"glass_break" if id == VISOR else &"atropos_ruler_break", -2.0 if id == VISOR else 0.0, 0.04, 2)


# ---------------------------------------------------------------------------
# 第二段：沿著線的三次交手
# ---------------------------------------------------------------------------

func _duel_tick() -> void:
	var speed := _param("speed", 620.0)
	velocity.x = _dir * speed
	line.follow(global_position, 1.0)
	if line.shape == AtroposLine.Shape.HIGH:
		velocity.y = clampf((_floor - 34.0 - global_position.y) * 22.0, -420.0, 420.0)  # 踩在線上滑過去
	var target := _target()
	if target != null and not _passed and (global_position.x + _dir * speed * get_physics_process_delta_time() - target.global_position.x) * _dir >= 0.0:
		_passed = true
		_cross(target)
	if (line.nail.global_position.x - global_position.x) * _dir <= 14.0 or is_on_wall() or fsm.time_in_state > 1.2:
		line.stow()
		if _passed and not _struck:
			_open = true
			var seconds := _param("open", 1.15)
			_queue_stagger(seconds, &"whiff")
			_open = true  # _yanked_exit 會先跑一次
			velocity.x = _dir * 120.0
		else:
			velocity.x = _dir * 60.0
			fsm.transition(&"recover")


## 她從凜身上經過的那一刻：線的高度裡有人就中。第一次再重也留一口氣。
func _cross(target: Node2D) -> void:
	var rect := line.strike_rect(target.global_position.x, _floor)
	var player := target as Player
	var kept := player.health.floor_health if player != null else 0
	if player != null and _lost == 0:
		player.health.floor_health = maxi(1, kept)
	_struck = _strike_player(rect.get_center(), rect.size, int(_param("damage", 3)), DUEL_SOURCE, 200.0, true) == &"hit"
	if player != null:
		player.health.floor_health = kept
	Sfx.play(&"atropos_line_release", 0.0, 0.04, 2)
	if _struck:
		_lost += 1
		Feel.shake_strength(7.0, 0.3)


func _win_exchange() -> void:
	_open = false
	_won += 1
	Fx.sparks(_center(), Palette.WARNING, 12, 220.0, 0.35, Vector2(-facing, -0.4), 1.0)
	Feel.shake_strength(5.0, 0.25)
	Feel.play(&"enemy_stagger", {"targets": [self]})
	CharacterSounds.play(data.id, &"hurt", 1.0)
	_show_cells()
	if _won >= _duel_need:
		fsm.transition(&"work_retreat")
	else:
		_queue_stagger(1.1, &"caught")


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func hand_point(bone_name: StringName) -> Vector2:
	var bone := anchor_node(bone_name)
	return bone.global_position if bone != null else _center()


func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	input.dashing = fsm.is_in(&"act") and _move_id == &"lane_lunge"


func _muzzle() -> Vector2:
	if _move_id == &"signal_burst":
		var wrist := anchor_node(&"hand_front")
		if wrist != null:
			return wrist.global_position + Vector2(facing * 2.0, 0.0)
	return super._muzzle()


func _current_pose() -> StringName:
	if _sway_left > 0.0:
		return &"atropos.sway"
	if fsm.is_in(&"act") and _kind() in [&"frame", &"finish"] and frame.is_committed():
		return &"atropos.pull"
	return super._current_pose()


func _update_rig_action() -> void:
	super._update_rig_action()
	if entrance != null and entrance.playing:
		if line.active:
			_hold_line()
		return
	if _sway_left > 0.0:
		_rig_input.action_t = 1.0 - _sway_left / SWAY_TIME
	elif _rig_input.action == &"atropos.pull":
		_rig_input.action_t = clampf(1.0 - frame.time_left() / maxf(0.1, frame.commit), 0.0, 1.0)


func _show_telegraph() -> void:
	super._show_telegraph()
	if frame != null:
		frame.show_dust(telegraph_fx())


func _show_windup(t: float) -> void:
	super._show_windup(t)
	match _kind():
		&"frame", &"finish":
			telegraph_fx().glint(hand_point(&"hand_front"), 0.35 + 0.5 * t, Palette.WARNING, 8.0)
		&"duel":
			telegraph_fx().glint(hand_point(&"hand_front"), 0.4 + 0.6 * t, Palette.WARNING, 9.0)


## 尺與面罩不加任何標記：看得到她低頭、看得到她的背，就是時機。
func _show_open_parts() -> void:
	pass


## 她手上拉著的那一段線。
func _draw_custom() -> void:
	if is_instance_valid(_wired_lamp):
		if _wired_lamp.cut:
			_wire_left = move_toward(_wire_left, 0.0, get_process_delta_time() / LAMP_WIRE_FADE)
		if _wire_left > 0.0:
			AtroposFrame.paint_wire(self, to_local(hand_point(&"hand_front")), to_local(_wired_lamp.global_position), 0.3, 1.0 if _wired_lamp.cut else 0.3, 0.8, _wire_left,
					_anim_time, _hand_points, _hand_ghost, _hand_shine, _hand_dim)
	if frame == null or not frame.is_taut() or fsm.is_in(&"work_hold"):
		return
	var near := frame.nails[0] if absf(frame.nails[0].global_position.x - global_position.x) < absf(frame.nails[1].global_position.x - global_position.x) else frame.nails[1]
	AtroposFrame.paint_wire(self, to_local(hand_point(&"hand_front")), to_local(near.top()), 3.0 if not frame.is_committed() else 0.3, 0.1, 0.0, 0.9, _anim_time,
			_hand_points, _hand_ghost, _hand_shine, _hand_dim)


func _bare_faced() -> bool:
	return is_part_broken(VISOR)
