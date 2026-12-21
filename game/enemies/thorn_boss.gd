class_name ThornBoss
extends PatternBoss
## 廣播站屋頂的守衛長棘（NE-560，設計見 design/15-combat-feel/BOSS_THORN.md）。招式、時間與數值在 data/bosses/thorn.json；
## 這裡只有他自己的習慣：站在出場的位置守著身後的椅子，只用走與跑兩段速度，跨得上兩格以內的東西，肩撞把人往門的方向推，
## 每隔一段時間離開中段去線圈塔召雷（場上的圈、夾子與燈在 ThornStorm）。

const TILE := 16.0
## 起跳多留的高度，與離東西多遠就起跳（跑步時跳到兩格高要 0.17 秒，太晚跳會先貼到牆上）。
const HOP_CLEARANCE := 5.0
const HOP_LOOK := 24.0
const HOP_MAX := 40.0
## 他重：起跳前沉一下，落地後停一拍才邁步。
const HOP_PREP := 0.16
const LAND_REST := 0.2
## 走到離目的地多近算到了；跑步在這個距離內改成停下來。
const ARRIVE := 6.0
const STORM_ARRIVE := 2.0
## 鑰匙聲：走路每步一點，被打中一聲。
const KEYS_STEP_DB := -24.0
const KEYS_HIT_DB := -13.0
const KEYS_HIT_REST := 0.22

## 守的範圍與最遠會走到的範圍（世界座標的左右界）。
var _ground := Vector2.ZERO
var _limit := Vector2.ZERO
var _walk := 46.0
var _run := 92.0
var _run_from := 144.0
## 逼近到離玩家多近就停下來準備出手。
var _reach := 110.0
var _running := false
var _air_speed := 0.0
var _hop_prep := 0.0
var _hop_height := 0.0
var _hop_side := 1.0
var _land_rest := 0.0
var _shove: StringName = &""
var _keys_rest := 0.0
var _step_left := 0.0
var _fall_speed := 0.0
## 胸口打得到時的橙光。他身體寬，畫在骨架後面會整個被蓋住，所以另外畫在身體前面。
var _weak_mark: Node2D
var _step_ray := PhysicsRayQueryParameters2D.new()
var storm: ThornStorm
## 場地的東西找得到才召雷。
var _storm_ready := false
var _storm_wait := 10.0
var _storm_every := 14.0
var _storm_side := 1
var _storms := 0
var _storm_late := 0.0
var _storm_tiles := Vector2.ZERO
## 召雷時站在線圈塔左邊與右邊各離塔心多遠：左邊不踩上天線座，右邊桿頂不伸到側道底下。
var _stand_off := Vector2(26.0, 22.0)


func _setup_states() -> void:
	super._setup_states()
	_ground = _hook_span("ground_tiles", 10.0)
	_limit = _hook_span("limit_tiles", 20.0)
	_walk = _hook_number("walk", _walk)
	_run = _hook_number("run", _run)
	_run_from = _hook_number("run_from", _run_from)
	_reach = _hook_number("reach", _reach)
	if _knows_storm():
		_storm_tiles = _hook_span("storm_tiles", 10.0)
		_storm_wait = _hook_number("storm_first", _storm_wait)
		_storm_every = _hook_number("storm_every", _storm_every)
		_stand_off = Vector2(_hook_number("storm_stand_left", _stand_off.x), _hook_number("storm_stand_right", _stand_off.y))
	_weak_mark = Node2D.new()
	_weak_mark.z_index = 20
	_weak_mark.material = LightKit.emissive_material()
	_weak_mark.visible = false
	_weak_mark.draw.connect(_draw_weak_mark)
	add_child(_weak_mark)


## 資料 hooks 的兩個欄號換成世界座標；缺漏或反了就記錯誤，改用出場點左右 half 欄，這一場照樣打得下去。
func _hook_span(key: String, half: float) -> Vector2:
	var value: Variant = pattern.hooks.get(key)
	if value is Array and (value as Array).size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int) and float(value[0]) < float(value[1]):
		return Vector2(float(value[0]) + 0.5, float(value[1]) + 0.5) * TILE
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是由小到大的兩個欄號（目前 %s），改用出場點左右 %d 欄" % [data.id, key, value, int(half)])
	return Vector2(_anchor.x - half * TILE, _anchor.x + half * TILE)


func _hook_number(key: String, fallback: float) -> float:
	var value: Variant = pattern.hooks.get(key)
	if (value is float or value is int) and is_finite(float(value)) and float(value) > 0.0:
		return float(value)
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是大於 0 的數（目前 %s），改用 %.0f" % [data.id, key, value, fallback])
	return fallback


# ---------------------------------------------------------------------------
# 站位與兩段速度
# ---------------------------------------------------------------------------

## 他想站的位置：玩家在守的範圍裡就逼近到出手距離；玩家越過範圍往椅子去，他跟過去；其餘時間回到出場的位置。
func _goal_x(target: Node2D) -> float:
	if target == null:
		return _anchor.x
	if storm_due():
		return _storm_stand(target)
	var x := target.global_position.x
	if x < _ground.x or x > _limit.y:
		return _anchor.x
	var side := signf(global_position.x - x)
	var stand := x + (side if side != 0.0 else 1.0) * _reach
	if absf(global_position.x - x) <= _reach:
		stand = global_position.x if _path_clear(x) else x  # 中間隔著一階就先跨上去
	return clampf(stand, _ground.x, _limit.y if x > _ground.y else _ground.y)


## 走或跑，中間的速度不停留（每秒 55～75 像素時膝蓋一直彎著，看起來像蹲著走）；階段與難度的倍率都不乘進來。
func _idle_speed(target: Node2D) -> float:
	if not is_on_floor():
		return _air_speed  # 跳起來就跳過去，不在半空中改主意
	_air_speed = 0.0
	if _hop_prep > 0.0 or _land_rest > 0.0:
		return 0.0
	var gap := _goal_x(target) - global_position.x
	if absf(gap) <= (STORM_ARRIVE if storm_due() else ARRIVE):
		_running = false
		return 0.0
	var chasing := target != null and target.global_position.x > _ground.y and target.global_position.x <= _limit.y
	if not _running:
		_running = chasing or absf(gap) > _run_from
	if _running:
		facing = int(signf(gap))
	if _hop_over(signf(gap)):
		return 0.0
	return signf(gap) * (_run if _running else _walk)


## 他和 x 之間的地面有沒有擋腳的東西（天線座、屋脊；乾踏板可以穿過去）。
func _path_clear(x: float) -> bool:
	_step_ray.from = global_position + Vector2(0.0, -8.0)
	_step_ray.to = Vector2(x, _step_ray.from.y)
	_step_ray.collision_mask = Layers.WORLD
	return get_world_2d().direct_space_state.intersect_ray(_step_ray).is_empty()


## 前面有兩格以內的東西（天線座、屋脊）就沉一下準備跳；再高就當成牆。跳的高度只夠翻過去。
func _hop_over(direction: float) -> bool:
	var ahead := global_position.x + direction * (data.body_size.x * 0.5 + HOP_LOOK)
	_step_ray.from = Vector2(ahead, global_position.y - HOP_MAX - 4.0)
	_step_ray.to = Vector2(ahead, global_position.y - 2.0)
	_step_ray.collision_mask = Layers.WORLD
	var hit := get_world_2d().direct_space_state.intersect_ray(_step_ray)
	if hit.is_empty():
		return false
	var height := global_position.y - (hit["position"] as Vector2).y
	if height > HOP_MAX:
		return false
	_hop_height = height
	_hop_prep = HOP_PREP
	_hop_side = direction
	return true


func _tick_hop(delta: float) -> void:
	_land_rest = maxf(0.0, _land_rest - delta)
	if _hop_prep <= 0.0:
		return
	_hop_prep -= delta
	if _hop_prep <= 0.0 and is_on_floor():
		velocity.y = -sqrt(2.0 * _gravity * (_hop_height + HOP_CLEARANCE))
		_air_speed = _hop_side * (_run if _running else _walk)
		velocity.x = _air_speed
		_jingle(KEYS_HIT_DB - 4.0)


func _idle_tick(delta: float) -> void:
	super._idle_tick(delta)
	if not fsm.is_in(&"idle"):
		return
	_tick_hop(delta)
	_tick_storm_late(delta)
	_step_left -= absf(velocity.x) * delta
	if _step_left <= 0.0 and is_on_floor() and absf(velocity.x) > 8.0:
		_step_left = data.body_size.x * (1.6 if _running else 1.1)
		if _has_keys():
			Sfx.play(&"rattle", KEYS_STEP_DB, 0.12)


# ---------------------------------------------------------------------------
# 肩撞
# ---------------------------------------------------------------------------

func _is_shove() -> bool:
	return StringName(_move().get("kind", &"")) == &"lunge"


## 玩家要在他管得到的範圍、撞得到的距離裡，中間沒有東西擋腳（撞上屋脊要玩家引他衝過頭）。
func _move_usable(id: StringName) -> bool:
	var target := _target()
	if target == null or _hop_prep > 0.0 or _land_rest > 0.0 or not super._move_usable(id):
		return false
	if StringName(pattern.moves[id]["kind"]) != &"lunge":
		return true
	if storm_due():
		return false  # 決定要召雷就先走到線圈塔
	var dx := target.global_position.x - global_position.x
	if not is_on_floor() or absf(dx) > _reach + 10.0 or target.global_position.x < _ground.x - TILE or target.global_position.x > _limit.y:
		return false
	return _path_clear(target.global_position.x)


## 撞到底也不越過護欄。
func _plan_lunge() -> void:
	super._plan_lunge()
	if _lunge_end_x > _limit.y:
		_lunge_end_x = maxf(global_position.x, _limit.y)
		_lunge_crashes = false


func _act_enter() -> void:
	super._act_enter()
	_shove = &"whiff"


## 只有衝出去的這段時間碰到人才算數；平常身體碰到他不受傷。不管從哪一側撞，都把人往門的方向（左邊）推。
func _act_tick(delta: float) -> void:
	if _is_shove() and _shove == &"whiff":
		var size := Vector2(data.body_size.x + 6.0, data.body_size.y * 0.8)
		_shove = _strike_player(_center() + Vector2(facing * 4.0, 0.0), size, int(_param("damage", 1)) + int(current_phase().get("damage_bonus", 0)),
				StringName(str(_params().get("source", "%s_shove" % data.id))), _param("knockback", 220.0))
		if not fsm.is_in(&"act"):
			return  # 完美格擋：已經進入硬直
		if _shove == &"blocked":
			Feel.shake_strength(3.0, 0.15)
			fsm.transition(&"recover")
			return
		if _shove == &"hit":
			Feel.shake_strength(4.0, 0.2)
			_push_to_door()
			_lunge_crashes = false
			var ahead := signf(_lunge_end_x - global_position.x) * minf(absf(_lunge_end_x - global_position.x), _param("follow", 24.0))
			_lunge_end_x = global_position.x + ahead
	super._act_tick(delta)


## 受傷的後退是玩家自己固定的一小段；這一下另外把她往門那邊推（關卡的左邊），她可以用衝刺掙脫。
func _push_to_door() -> void:
	var player := _target() as Player
	var door := get_parent() as Node2D  # 放物件的節點在關卡原點，也就是最左邊
	if player != null and door != null:
		player.begin_pull(door, _param("knockback", 220.0), _param("push_time", 0.25))


## 撞上屋脊或被自己召的雷電到：跪下來，桿子歪一邊，胸口的弱點打得到，站起來才收起。
func _yanked_enter() -> void:
	super._yanked_enter()
	if _stagger_pose == &"crash" or _stagger_pose == &"shock":
		_jingle(KEYS_HIT_DB + 5.0)
		set_tag("kneeling", true)


func _yanked_exit() -> void:
	super._yanked_exit()
	set_tag("kneeling", false)


# ---------------------------------------------------------------------------
# 召雷
# ---------------------------------------------------------------------------

func _implements_kind(kind: StringName) -> bool:
	return kind == &"storm"


func _wake() -> void:
	if not _awake and storm == null and _knows_storm():
		storm = ThornStorm.new()
		add_child(storm)
		_storm_ready = storm.setup(self, pattern.hooks)
		storm.struck.connect(_on_bolt)
		storm.main_struck.connect(_on_main_bolt)
	super._wake()


func _knows_storm() -> bool:
	for id: StringName in pattern.moves:
		if StringName(pattern.moves[id]["kind"]) == &"storm":
			return true
	return false


func _in_storm() -> bool:
	return StringName(_move().get("kind", &"")) == &"storm" and (fsm.is_in(&"windup") or fsm.is_in(&"act"))


## 該召雷了：間隔到了，而且玩家在離椅子夠遠的這一側（過了 storm_tiles 的右界他不離開椅子）。
func storm_due() -> bool:
	if not _storm_ready or _storm_wait > 0.0:
		return false
	var target := _target()
	return target != null and target.global_position.x >= _storm_tiles.x and target.global_position.x <= _storm_tiles.y


## 站在線圈塔的哪一邊：平常站在塔和玩家之間，夾子拋到另一側，玩家得越過他；第一次反過來，夾子夾在玩家那一側，讓玩家先看懂。
## 玩家在塔附近來回時不跟著換邊。
func _storm_stand(target: Node2D) -> float:
	var offset := target.global_position.x - storm.coil_x()
	if absf(offset) > 24.0 and _storm_late < 2.5:
		_storm_side = int(signf(offset)) * (-1 if _storms == 0 else 1)
	return storm.coil_x() + (_stand_off.y if _storm_side > 0 else -_stand_off.x)


## 該召雷卻一直走不到線圈塔：這次不召，不讓他卡在路上。
func _tick_storm_late(delta: float) -> void:
	_storm_late = _storm_late + delta if storm_due() else 0.0
	if _storm_late > 8.0:
		push_warning("[ThornBoss] 8 秒走不到線圈塔（人在 %s），這次不召雷" % global_position)
		_storm_late = 0.0
		_storm_wait = 6.0


func _custom_move_usable(_id: StringName, _kind: StringName) -> bool:
	var target := _target()
	return target != null and storm_due() and is_on_floor() and absf(_storm_stand(target) - global_position.x) <= STORM_ARRIVE + 1.0


func _custom_windup_enter(_kind: StringName) -> void:
	_running = false
	_storm_late = 0.0
	facing = -_storm_side
	storm.begin(-_storm_side)


func _custom_windup_tick(_kind: StringName, _delta: float) -> void:
	facing = -_storm_side
	storm.throw_progress(_windup_progress())


func _windup_progress() -> float:
	return clampf(1.0 - _telegraph_left / maxf(0.01, telegraph_seconds(_move_id)), 0.0, 1.0)


## 圈的間隔與引信跟著同一個難度倍率。
func _custom_act_enter(_kind: StringName) -> void:
	storm.throw_progress(1.0)
	var ease_factor := telegraph_seconds(_move_id) / maxf(0.01, float(_move()["telegraph"]))
	var target := _target()
	storm.call_down(target.global_position if target != null else global_position, int(_param("rings", 3)), _param("spacing", 40.0),
			_param("radius", 20.0), _param("ring_gap", 0.4) * ease_factor, _param("fuse", 1.2) * ease_factor)


func _custom_act_tick(_kind: StringName, delta: float) -> void:
	velocity.x = 0.0
	storm.advance(delta)


## 落雷打在圈裡，從圈的地面一直到天上都算；格擋擋不住。
func _on_bolt(point: Vector2) -> void:
	var height := ThornStorm.SKY
	_strike_player(point + Vector2(0.0, -height * 0.5), Vector2(_param("radius", 20.0) * 2.0 - 6.0, height), int(_param("damage", 2)),
			StringName(str(_params().get("source", "thorn_bolt"))), 90.0, true)


## 主雷：夾子還在，電從銅纜進了屋頂，他收纜；夾子掉了，電出不去，留在他身上。
func _on_main_bolt(grounded: bool) -> void:
	_storms += 1
	_storm_wait = _storm_every
	if grounded:
		Sfx.play(&"thunder_near", -7.0, 0.04, 2)
		storm.finish()
		fsm.transition(&"recover")
		return
	# 整個屋頂亮一下只留給第一次觸電
	var level := _level()
	if storm.keys_at != Vector2.INF or level == null or not level.strike_lightning():
		Sfx.play(&"thunder_near", -4.0, 0.04, 2)
	_shocked()


func _shocked() -> void:
	storm.finish()
	Fx.arc(mast_tip(), global_position + Vector2(facing * 3.0, -2.0), ThornStorm.BOLT_COLOR, 0.3, 1.8, 0.12, 0)
	Fx.smoke(hand_point(), 3, 4.0, 0.8, 8.0)
	_drop_keys()
	var info := DamageInfo.create(maxi(1, roundi(health.max_health * _param("shock_share", 0.1))), Combat.Team.PLAYER, &"thorn_own_bolt")
	info.bypass_guard = true
	info.origin = mast_tip()
	hurtbox.receive(info)
	if not _dying and health.current > 0:
		_queue_stagger(_param("shock_stagger", 2.2), &"shock")


## 第一次觸電時腰上的鑰匙掉到地上，之後走路就沒有鑰匙聲。
func _drop_keys() -> void:
	if storm.keys_at != Vector2.INF:
		return
	var waist := anchor_node(&"keys")
	storm.drop_keys(waist.global_position if waist != null else _center())
	var part := rig.contact_part(&"keys") if rig != null else null
	if part != null:
		part.visible = false


func _has_keys() -> bool:
	return storm == null or storm.keys_at == Vector2.INF


func _level() -> Level:
	var node := get_parent()
	while node != null and not node is Level:
		node = node.get_parent()
	return node as Level


## 桿頂、手與桿尾的位置；外觀讀不到時用身體上的大概位置。
func mast_tip() -> Vector2:
	var bone := anchor_node(&"mast_top")
	return bone.to_global(Vector2(0.0, -1.0)) if bone != null else global_position + Vector2(-facing * 10.0, -data.body_size.y - 10.0)


func hand_point() -> Vector2:
	var bone := anchor_node(&"hand_front")
	return bone.to_global(Vector2(0.0, 3.0)) if bone != null else _center()


func cable_root() -> Vector2:
	var bone := anchor_node(&"cable")
	return bone.to_global(Vector2(0.0, 8.0)) if bone != null else _center()


## 預兆照進度走；舉起手之後在最後兩個關鍵姿勢之間來回，看得出一直在用力撐。
func _storm_pose_t() -> float:
	if fsm.is_in(&"windup"):
		return _windup_progress()
	var t := fsm.time_in_state / 0.6
	return t if t < 0.6 else 0.8 - 0.2 * cos((t - 0.6) * 0.6 * TAU * 2.2)


# ---------------------------------------------------------------------------
# 受擊與外觀
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_keys_rest = maxf(0.0, _keys_rest - delta)
	_fall_speed = velocity.y if not is_on_floor() else 0.0
	super._physics_process(delta)
	if _fall_speed > 60.0 and is_on_floor():
		_landed()
	if not fsm.is_in(&"idle"):
		_hop_prep = 0.0
	if storm != null and storm.is_calling() and not _in_storm():
		storm.finish()  # 倒下、被打斷：燈亮回來，圈與夾子收掉
	if _awake and not _in_storm():
		_storm_wait = maxf(0.0, _storm_wait - delta)


func _on_damaged(info: DamageInfo) -> void:
	super._on_damaged(info)
	_jingle(KEYS_HIT_DB)


## 落地：鑰匙一聲、腳邊幾滴水、停一拍才邁步。
func _landed() -> void:
	_land_rest = LAND_REST
	_jingle(KEYS_HIT_DB + 1.0)
	Sfx.play(&"land_wet", -3.0, 0.05, 0, 0.8)
	for side: float in [-1.0, 1.0]:
		Fx.splash(global_position + Vector2(side * 7.0, -1.0))
	Feel.shake_strength(1.0, 0.08, Vector2.DOWN)


func _jingle(volume_db: float) -> void:
	if _keys_rest > 0.0 or not _has_keys():
		return
	_keys_rest = KEYS_HIT_REST
	Sfx.play(&"rattle", volume_db, 0.1)


## 破防的後仰有自己的姿勢，進度跟著剩下的停頓時間走。
func _update_rig_action() -> void:
	super._update_rig_action()
	if _flinch_left > 0.0 and pattern.state_poses.has(&"flinch"):
		_rig_input.action = pattern.state_poses[&"flinch"]
		_rig_input.action_t = clampf(1.0 - _flinch_left / maxf(0.01, data.flinch_time), 0.0, 1.0)
	elif _hop_prep > 0.0 and pattern.state_poses.has(&"hop_ready"):
		_rig_input.action = pattern.state_poses[&"hop_ready"]
		_rig_input.action_t = 1.0 - _hop_prep / HOP_PREP
	elif _in_storm():
		_rig_input.action_t = _storm_pose_t()


func _draw_open_parts() -> void:
	_weak_mark.visible = is_part_open(&"chest")
	if _weak_mark.visible:
		_weak_mark.queue_redraw()


func _draw_weak_mark() -> void:
	var box: Hurtbox = _parts_by_id.get(&"chest")
	if box == null:
		return
	var pulse := 0.5 + 0.5 * sin(_anim_time * 12.0)
	var strength := float(pattern.parts_marker.get(&"chest", 1.0))
	_weak_mark.draw_arc(box.shape_offset(), 6.0 + pulse * 1.5, 0.0, TAU, 24, Color(LightKit.glow(Palette.WARNING, maxf(1.0, 3.0 * strength)), 0.55 + 0.35 * pulse), 1.0)


## 落地時膝蓋吸收多少看掉下來多快；他重，跳得低也至少吸收六成。
func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	input.landed = clampf(_fall_speed / 260.0, 0.6, 1.0) if _fall_speed > 60.0 and is_on_floor() else 0.0


## 第一次倒下之後會再站起來（第 6 步）；在那之前倒下就是這一場結束，人留在原地，沒有爆炸。
func _play_death() -> void:
	_weak_mark.visible = false
	EventBus.boss_bar_closed.emit()
