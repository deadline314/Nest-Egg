extends Enemy
## 天穹鎮暴員（盾牌衝鋒）
## 正面的盾會擋開子彈與近戰（外觀有手持盾就用手持盾，否則用前臂伸縮板）。發現玩家後原地蓄力，接著高速衝撞。
##       撞到牆會暈眩並「盾牌失效」；衝過頭則煞車轉身。
## 應對：跳過或用衝刺（無敵）穿越 → 從背後攻擊，或誘導牠撞牆再輸出；爆炸與終結技無視盾牌。
## 盾會被打爛（NE-649，資料的 behavior_params.shield）：燈先閃、再熄，最後他把破盾丟過來，之後空手一次兩拳，每一拳都可以格擋。

const SKID_TIME := 0.55
const DAZE_TIME := 1.8
const REST_TIME := 0.6

var _cooldown := 0.0
var _plate := ShieldSurface.new()
const SHIELD_DROP_FRONT := 45.0
const SHIELD_DROP_BEHIND := 130.0
const SHIELD_BLOWN := 200.0
## 盾剩幾成時燈開始閃、幾成時熄掉並換成裂開的樣子。
const SHIELD_FLICKER := 0.65
const SHIELD_DARK := 0.35
const PUNCH_FROM := 27.0  ## 離目標多近開始出拳
const PUNCH_RUN := 88.0
const PUNCH_WINDUP := 0.45
const PUNCH_SECONDS := 0.72
const PUNCH_STEP := 62.0
const PUNCH_REST := 1.35
const PUNCH_SIZE := Vector2(18.0, 16.0)
const PUNCH_AT := Vector2(17.0, -33.0)
## 兩拳各在出拳時間的哪一段打得到人。
const PUNCHES := [Vector2(0.16, 0.28), Vector2(0.52, 0.66)]
## 外觀自帶的手持盾（例如鎮暴員的 riot_shield 零件）：有的話就顯示它，不畫前臂偏折板的伸縮滑軌
## （滑軌在遊戲倍率下讀起來像舉著一根長棍，NE-474）。沒有手持盾的外觀才退回偏折板。
var _carried: Node2D
var _draws_plate := true  ## 外觀本來就有手持盾的，盾丟了、掉了以後也不畫伸縮板
## 盾被重彈轟掉了（NE-593）：撿不回來，正面從此擋不住。
var _shield_lost := false:
	set(value):
		_shield_lost = value
		if value and contact != null:
			contact.active = false  # 沒有盾可以撞人，擦身而過不會受傷
var _shield_full := 0.0  ## 盾挨多少才爛；0＝打不爛
var _shield_left := 0.0
var _fist: ContactHitbox
var _punched := 0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var active := _guard_active()
	# 絆倒時盾擋不住，但手還舉著它：演完直接接回防守，不會先垂下去再舉起來。
	_plate.update(delta, active or reaction != null, not active, Vector2(float(facing), 0.0), 180.0)
	if _carried != null:
		_show_carried(active)
	if is_dying():
		queue_redraw()


## 手持盾：防守時盾面的燈亮著；暈眩或倒下時燈熄掉、手臂放下（姿勢由 shield_pose_weight 帶動）。
func _show_carried(active: bool) -> void:
	for child in _carried.get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = active and _lamps_on()


## 盾快爛的時候燈會閃，再打就熄。
func _lamps_on() -> bool:
	var left := 1.0 if _shield_full <= 0.0 else _shield_left / _shield_full
	return left > SHIELD_FLICKER or left > SHIELD_DARK and sin(_anim_time * 31.0) * sin(_anim_time * 11.7) > -0.15


## 有沒有在用外觀自帶的手持盾（測試用）。
func uses_carried_shield() -> bool:
	return _carried != null


## 被打倒時盾牌脫手，落在身體旁邊躺平；往前撲的時候丟遠一點，不壓在身體下面。
func _on_defeated(info: DamageInfo) -> void:
	super(info)
	if _carried != null and rig.drop_part(&"riot_shield", facing * (SHIELD_DROP_BEHIND if _rig_input.death_dir < 0.0 else SHIELD_DROP_FRONT)):
		_carried = null


## 重彈把盾從手上轟掉，盾往身後飛，人也跟著飛出去。
func _take_launch(info: DamageInfo) -> void:
	super(info)
	_shield_lost = true
	drop_gun()
	if _carried != null and rig.drop_part(&"riot_shield", signf(info.knockback.x) * SHIELD_BLOWN):
		_carried = null


## 盾沒了的那一下，另一隻手的槍也震掉；他不回頭撿。
func drop_gun() -> void:
	if held_weapon == "" or rig == null:
		return
	var gun := DroppedWeapon.drop(rig, held_weapon, [], Vector2(-facing * 60.0, -120.0), get_parent())
	gun.wanted = false
	hold_weapon("")


## 把盾丟向目標；手上從此沒有盾。
func throw_shield(speed: float) -> void:
	_shield_lost = true
	if _carried == null:
		return
	var aim := _target_point() - _carried.global_position
	var push := Vector2(facing * speed, clampf(aim.y / maxf(0.15, absf(aim.x) / speed) - ThrownShield.FALL * 0.5 * absf(aim.x) / speed, -90.0, 90.0))
	if ThrownShield.from_rig(rig, hurtbox, push, get_parent()) != null:
		Sfx.play(&"melee_swing", -3.0, 0.08)
	_carried = null


## 盾挨了多少；挨滿就是盾已經沒了。
func habit() -> int:
	return ceili(_shield_full if _shield_lost else _shield_full - _shield_left)


func restore_habit(habit: int) -> void:
	if _carried == null or _shield_full <= 0.0:
		return
	_shield_left = maxf(0.0, _shield_full - habit)
	if _shield_left <= 0.0:
		_shield_lost = true
		_carried.set(&"visible", false)
		_carried = null
		hold_weapon("")
	elif _shield_left <= _shield_full * SHIELD_DARK:
		_show_broken()


func _rig_state(input: RigInput) -> void:
	input.shield_pose_weight = _plate.extension
	input.hand_grip_back = _plate.extension > 0.0


func _guard_active() -> bool:
	return not _shield_lost and not is_dying() and not is_stunned() and not fsm.is_in(&"dazed") and reaction == null


func _setup_states() -> void:
	if rig != null:
		_carried = rig.contact_surface(&"riot_shield")
		_draws_plate = _carried == null
	_plate.parts = [ShieldSurface.PART_EXTENSION, ShieldSurface.PART_DEFLECT]
	fsm.add(&"patrol", _patrol_tick)
	fsm.add(&"windup", _windup_tick, _windup_enter)
	fsm.add(&"charge", _charge_tick, _charge_enter, _charge_exit)
	fsm.add(&"skid", _skid_tick)
	fsm.add(&"dazed", _dazed_tick, _dazed_enter)
	fsm.add(&"close_in", _close_in_tick)
	fsm.add(&"fists", _fists_tick, _fists_enter)
	fsm.add(&"punch", _punch_tick, _punch_enter, _punch_exit)
	fsm.add(&"breathe", _breathe_tick)
	fsm.start(&"patrol")
	if _carried != null:
		_shield_full = float((data.behavior_params.get("shield", {}) as Dictionary).get("life", 0.0))
		_shield_left = _shield_full


func _on_stunned() -> void:
	if fsm.is_in(&"charge") or fsm.is_in(&"windup"):
		fsm.transition(&"skid")
	elif fsm.is_in(&"fists") or fsm.is_in(&"punch"):
		fsm.transition(&"breathe")


## 正面（面向方向）來的攻擊會被格擋；暈眩時盾牌失效。
func _guard(info: DamageInfo) -> Hurtbox.Guard:
	if not _guard_active():
		return Hurtbox.Guard.NONE
	# 盾只遮到膝蓋：真的打在小腿和腳上的子彈擋不住（NE-610）。
	if info.is_projectile and (info.bone.begins_with("foot_") or info.bone.begins_with("leg_") and info.bone.ends_with("_lower")):
		return Hurtbox.Guard.NONE
	var from_side := signf(info.origin.x - global_position.x)
	return Hurtbox.Guard.BLOCK if from_side == float(facing) else Hurtbox.Guard.NONE


func _on_blocked(info: DamageInfo) -> void:
	super._on_blocked(info)
	if _carried != null:
		Fx.impact(_carried.global_position, Vector2(facing, -0.3), Palette.WARNING, 5)
		_wear_shield(info)
		return
	var origin := to_local(_center() + Vector2(facing * data.body_size.x * 0.6, 0))
	var elbow := anchor_node(&"arm_back_lower")
	var hand := anchor_node(&"hand_back")
	var wrist := _plate_wrist(hand, elbow)
	var axis := (wrist - to_local(elbow.global_position)) if elbow != null else Vector2(float(facing), 0.0)
	var mark := _plate.position_on_surface(origin, wrist, axis, facing, Settings.get_feel_scale("shake"))
	_plate.notify_impact(Vector2(float(facing), 0.0), mark)
	Fx.impact(to_global(mark), Vector2(facing, -0.3), Palette.WARNING, 5)


func _wear_shield(info: DamageInfo) -> void:
	if _shield_full <= 0.0 or _shield_left <= 0.0:
		return
	var before := _shield_left
	_shield_left = maxf(0.0, _shield_left - info.amount)
	if before > _shield_full * SHIELD_DARK and _shield_left <= _shield_full * SHIELD_DARK:
		Sfx.play(&"enemy_shield_absorb", -2.0)
		Fx.sparks(_carried.global_position, Palette.WARNING, 9, 150.0, 0.35)
		_show_broken()
	if _shield_left <= 0.0:
		PartReaction.start(self, data.behavior_params["shield"], info)


## 換成裂開的盾：和原圖同框，圖沒有就照舊。
func _show_broken() -> void:
	var path := str((data.behavior_params["shield"] as Dictionary).get("broken_art", ""))
	if path != "" and ResourceLoader.exists(path):
		_carried.set(&"texture", LitTextures.load_texture(path))


func _patrol_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_patrol(data.move_speed)
	if _cooldown <= 0.0 and _token_free() and _can_see_target(data.detect_range, 40.0):
		fsm.transition(&"close_in" if _shield_lost else &"windup")


func _windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_start_telegraph(data.telegraph_time)


func _windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if not is_telegraphing():
		fsm.transition(&"charge")


func _charge_enter() -> void:
	if contact != null:
		contact.damage = maxi(data.contact_damage, data.ability_damage)
		contact.source_id = &"rusher_charge"
	Fx.dust(global_position, 6, 60.0)


func _charge_exit() -> void:
	if contact != null:
		contact.damage = data.contact_damage
		contact.source_id = data.contact_source_id


func _charge_tick(_delta: float) -> void:
	velocity.x = facing * data.ability_speed
	if int(fsm.time_in_state * 30.0) % 3 == 0:
		Fx.dust(global_position, 1, 20.0)
	if is_on_wall():
		fsm.transition(&"dazed")
	elif fsm.time_in_state >= data.ability_time or (is_on_floor() and _is_ledge_ahead()):
		fsm.transition(&"skid")


func _skid_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, data.ability_speed * 2.0 * delta)
	if fsm.time_in_state >= SKID_TIME:
		_face_target()
		_cooldown = _scaled_cooldown(REST_TIME)
		fsm.transition(&"patrol")


func _dazed_enter() -> void:
	velocity.x = -facing * 80.0
	velocity.y = -120.0
	Feel.play(&"shield_dazed")
	Fx.impact(_center() + Vector2(facing * 10.0, 0), Vector2(-facing, -0.5), Palette.WARNING, 10)
	Sfx.play(&"block", -2.0, 0.2)


func _dazed_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 300.0 * delta)
	if fsm.time_in_state >= DAZE_TIME:
		_face_target()
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"patrol")


# ---------------------------------------------------------------------------
# 盾沒了：跑到面前，一次兩拳（NE-649）
# ---------------------------------------------------------------------------

func _close_in_tick(_delta: float) -> void:
	_face_target()
	if not _has_line_of_sight() or _distance_to_target() > data.detect_range * 1.3:
		fsm.transition(&"patrol")
	elif absf(_target().global_position.x - global_position.x) <= PUNCH_FROM:
		fsm.transition(&"fists")
	else:
		velocity.x = facing * PUNCH_RUN if _can_step(facing) else 0.0


func _fists_enter() -> void:
	velocity.x = 0.0
	_start_telegraph(PUNCH_WINDUP)


func _fists_tick(_delta: float) -> void:
	velocity.x = 0.0
	if not is_telegraphing():
		fsm.transition(&"punch")


func _punch_enter() -> void:
	_punched = 0
	if _fist == null:
		_fist = ContactHitbox.new()
		add_child(_fist)
		_fist.setup(Combat.Team.ENEMY, 1, &"rusher_punch", PUNCH_SIZE)
		_fist.knockback_force = 90.0
		_fist.repeat_every = PUNCH_SECONDS * 0.25
	_fist.resize(PUNCH_SIZE, Vector2(facing * PUNCH_AT.x, PUNCH_AT.y))
	_fist.active = false


func _punch_tick(_delta: float) -> void:
	var t := fsm.time_in_state / PUNCH_SECONDS
	var out := false
	for i in PUNCHES.size():
		var span: Vector2 = PUNCHES[i]
		if t >= span.x and t <= span.y:
			out = true
			if _punched == i:
				_punched += 1
				Sfx.play(&"melee_swing", -7.0, 0.1)
	_fist.active = out
	velocity.x = facing * PUNCH_STEP if out and _can_step(facing) else 0.0
	if t >= 1.0:
		fsm.transition(&"breathe")


func _punch_exit() -> void:
	_fist.active = false


func _breathe_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	if fsm.time_in_state >= PUNCH_REST:
		_face_target()
		_cooldown = _scaled_cooldown(0.5)
		fsm.transition(&"patrol")


func _draw_body(color: Color) -> void:
	var f := float(facing)
	var w := data.body_size.x
	var h := data.body_size.y
	var gait := sin(_anim_time * (22.0 if fsm.is_in(&"charge") else 9.0)) * 2.0
	for x: float in [-w * 0.35, w * 0.3]:
		draw_line(Vector2(x, -4), Vector2(x + gait, 0), color.darkened(0.45), 3.0)
	draw_rect(Rect2(-w * 0.5, -h, w, h - 4), color)
	draw_rect(Rect2(-w * 0.5, -h, w, 3), color.lightened(0.25))
	var eye := LightKit.glow(Palette.DANGER, 3.0 if is_telegraphing() else 1.5)
	draw_circle(Vector2(f * (w * 0.3), -h + 5), 1.6, eye)


func _plate_wrist(hand: Node2D, elbow: Node2D) -> Vector2:
	if hand != null and elbow != null:
		return to_local(hand.global_position.lerp(elbow.global_position, 0.22))
	return Vector2(facing * data.body_size.x * 0.55, -data.body_size.y * 0.65)


func _draw_overlay() -> void:
	if not _draws_plate or _plate.extension <= 0.0:
		return
	var hand := anchor_node(&"hand_back")
	var elbow := anchor_node(&"arm_back_lower")
	var wrist := _plate_wrist(hand, elbow)
	var axis := (wrist - to_local(elbow.global_position)) if elbow != null else Vector2(float(facing), 0.0)
	_plate.paint_emitter(self, wrist, to_local(_center()), 1.0, axis, facing, Settings.get_feel_scale("shake"))
