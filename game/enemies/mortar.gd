extends Enemy
## 迫擊兵（拋射範圍）
## 行為：從遠處拋射砲彈，砲彈飛行期間地面會顯示「落點警示圈」；玩家太近時會後退拉開距離。
## 應對：看到警示圈就離開；最有效的打法是貼近壓制（近距離牠無法開砲，只能後退）。
## 察覺（NE-470）：要先看到玩家才會開砲（蒸汽、射暗的燈、誘餌收音機、牆都算數）；看到之後的幾秒內，
##       玩家躲到掩體後面牠還是會越過掩體拋過去，逼玩家換位置。沒看過玩家就不開砲，也不會後退。

const LOWERING := 0.3
const RETREAT_TIME := 0.7
## 看到玩家之後記得多久（秒）：這段時間內玩家躲到掩體後也照樣拋射。
const AWARE_TIME := 4.0
## 察覺玩家時可以接受的高度差（拋射可以打上下層）。
const SIGHT_HEIGHT := 200.0

var _landing := Vector2.ZERO
## 落點正下方的地面：玩家在空中時預警也要畫在地上。
var _landing_floor := Vector2.ZERO
var _raised_left := 0.0  ## 開完砲發射器還要舉多久（秒），最後 LOWERING 秒慢慢放下
var _marker_left := 0.0
var _cooldown := 0.8
var _aware_left := 0.0


func _setup_states() -> void:
	fsm.add(&"idle", _idle_tick)
	fsm.add(&"aim", _aim_tick, _aim_enter)
	fsm.add(&"retreat", _retreat_tick)
	fsm.start(&"idle")


func _on_stunned() -> void:
	fsm.transition(&"idle")


## 被打就知道玩家在哪。
func _on_hit(info: DamageInfo) -> void:
	super._on_hit(info)
	_aware_left = AWARE_TIME


func _physics_process(delta: float) -> void:
	_marker_left = maxf(0.0, _marker_left - delta)
	_raised_left = maxf(0.0, _raised_left - delta)
	super._physics_process(delta)


## 開砲前把發射器往上舉成拋射角度；開完砲還舉著一下再放下來，火和榴彈才是從槍口出去的。
func _rig_aim() -> Vector2:
	var raised := Vector2(facing * 0.6, -0.8).normalized()
	if fsm.is_in(&"aim"):
		return raised
	return Vector2(facing, 0.15).normalized().slerp(raised, smoothstep(0.0, LOWERING, _raised_left))


func _min_range() -> float:
	return data.ability_radius


## 目前知道玩家在哪（最近看過玩家）。
func is_aware() -> bool:
	return _aware_left > 0.0


func is_engaged() -> bool:
	return super.is_engaged() or is_aware()


func _idle_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	if _can_see_target(data.attack_range, SIGHT_HEIGHT):
		_aware_left = AWARE_TIME
	else:
		_aware_left = maxf(0.0, _aware_left - delta)
	if not is_aware() or _target() == null:
		return
	var distance := _distance_to_target()
	if distance < _min_range():
		fsm.transition(&"retreat")
	elif _cooldown <= 0.0 and _token_free() and distance <= data.attack_range:
		fsm.transition(&"aim")


func _aim_enter() -> void:
	_face_target()
	var target := _target()
	_landing = target.global_position if target != null else global_position
	var floor_y := Fx.floor_y_below(_landing, data.attack_range)
	_landing_floor = Vector2(_landing.x, floor_y if is_finite(floor_y) else _landing.y)
	_marker_left = data.telegraph_time + data.ability_time
	_start_telegraph(data.telegraph_time)


func _aim_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _distance_to_target() < _min_range():
		_marker_left = 0.0
		fsm.transition(&"retreat")
		return
	if not is_telegraphing():
		_fire_lob()
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"idle")


## 依固定飛行時間計算拋物線初速，讓砲彈準確落在警示圈中心。
func _fire_lob() -> void:
	var spec := data.projectile
	if spec == null or spec.gravity <= 0.0:
		push_warning("[Mortar] 拋射彈需要 gravity > 0")
		return
	# 骨架外觀：砲彈從發射器砲口出去；沒有骨架外觀時沿用原本身體前上方的位置。
	var origin := _muzzle() if rig != null and not data.rig_weapon.is_empty() else _center() + Vector2(facing * 4.0, -8.0)
	var flight := maxf(0.3, data.ability_time)
	var offset := _landing + Vector2(0, -4) - origin
	var launch := Vector2(offset.x / flight, (offset.y - 0.5 * spec.gravity * flight * flight) / flight)
	ProjectilePool.spawn(spec, origin, launch, Combat.Team.ENEMY, launch.length() / maxf(1.0, spec.speed))
	_rig_input.recoil = 1.0
	_raised_left = LOWERING + 0.2
	Fx.flash_light(origin, Palette.WARNING, 50.0, 1.2, 0.1)
	var barrel := rig.weapon_root().global_transform.x if rig != null and rig.weapon_root() != null else launch  # 火順著槍管噴，榴彈才是往上拋
	GunFx.fire(GunFx.look_for(spec), origin, barrel.normalized(), spec.color, ENEMY_FLASH, -1.0, -1, _muzzle)
	Fx.dust(global_position, 3, 30.0)
	Sfx.play(&"shot_cannon", -12.0)


func _retreat_tick(_delta: float) -> void:
	var target := _target()
	if target != null:
		facing = -1 if target.global_position.x > global_position.x else 1
	velocity.x = 0.0 if _is_ledge_ahead() or is_on_wall() else facing * data.move_speed
	if fsm.time_in_state >= RETREAT_TIME:
		_face_target()
		fsm.transition(&"idle")


func _show_telegraph() -> void:
	if _marker_left <= 0.0:
		return
	# 落點的地面先震起來，寬度就是爆炸的範圍；砲彈越近震得越兇。
	var radius := maxf(8.0, data.projectile.explosion_radius)
	var amount := clampf(1.0 - _marker_left / maxf(0.01, data.telegraph_time + data.ability_time), 0.0, 1.0)
	telegraph_fx().ground(_landing_floor + Vector2(-radius, 0), _landing_floor + Vector2(radius, 0), 0.3 + 0.7 * amount, Palette.WARNING)


func _draw_body(color: Color) -> void:
	var f := float(facing)
	var w := data.body_size.x
	var h := data.body_size.y
	draw_rect(Rect2(-w * 0.5, -h * 0.75, w, h * 0.75), color)
	draw_rect(Rect2(-w * 0.5, -h * 0.75, w, 2), color.lightened(0.25))
	var barrel_base := Vector2(f * 2.0, -h * 0.75)
	draw_line(barrel_base, barrel_base + Vector2(f * 6.0, -9.0), Palette.TERRAIN_TOP, 4.0)
	var eye := LightKit.glow(Palette.WARNING, 3.0 if is_telegraphing() else 1.4)
	draw_circle(Vector2(f * w * 0.25, -h * 0.55), 1.5, eye)
