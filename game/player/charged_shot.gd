class_name ChargedShot
extends RefCounted
## 每把槍「按住再放開」的那一招（NE-593 霰彈槍重彈、NE-648 其他槍）：按下去那一發照舊立刻打出，繼續按住是蓄力，蓄好再放開就打出去。
## 太早放開什麼都不發生。衝刺、受傷、舉盾、近戰、換槍、換彈或被打斷都會取消，子彈在真的打出去時才扣。
## 沒有這一招的槍（或還沒買）維持按住連發；按住本來就是連發的槍要先點一下、馬上再按住才算蓄力（after_tap）。資料在 WeaponData.charged。

const RACK_AT := 0.12  # 蓄到這個比例時退殼、裝彈的聲音
const READY_BUZZ := Vector3(0.35, 0.0, 0.06)  # 手把震動：弱、強、秒
const SHOT_BUZZ := Vector3(0.6, 0.75, 0.18)
const SHOT_BOOM := &"shot_cannon"  # 疊在槍聲底下的低頻
const FASTEST := 1.2  # 超頻最多讓蓄力快兩成（零件設計的射速上限）
const TAP := 0.16  # 按多短算點一下、點完多久內再按住才算蓄力（秒）
const TAP_GAP := 0.24
const WHINE_EVERY := 0.13
const WHINE_PITCH := Vector2(0.55, 1.9)
const BARREL := 26.0  # 電容充電時小電弧沿著槍管多長（像素）
const WALL_REACH := 640.0  # 瞄準的牆多遠以內會先燒紅
const BEHIND_REACH := 260.0  # 牆後多遠以內有人算看得到
const DUMP_CLIMB := 0.045  # 連放時槍口一發比一發高多少（弧度）
const SLIDE_RECOIL := 600.0  # 後座超過這個數字，腳會在地上拖出塵土

var _player: Player
var _weapon: WeaponData
var _held := 0.0
var _racked := false
var _owed := false  ## 按下去的那一發還沒打出去（冷卻或換彈中）
var _short := false  ## 這次按住已經提醒過子彈不夠
var _last_tick := -1
var _pressed_for := 0.0
var _since_tap := INF
var _after_tap := false  ## 這次按住接在點一下後面
var _whine_left := 0.0
var _ready_at: Dictionary[StringName, int] = {}  ## 打完要重新充電的槍：什麼時候好（毫秒）
var _dump: WeaponData  ## 正在連放的那一發（自己的一份，散開會越來越大）；沒有在連放是 null
var _dump_step := 0.0  ## 每發多散開幾度
var _dumped := 0


func _init(player: Player) -> void:
	_player = player


## 手上這把槍現在能用的招；沒有就是 null。
func move() -> ChargedShotData:
	var weapon := _player.loadout.active_weapon()
	if weapon == null or weapon.charged == null:
		return null
	var upgrade := weapon.charged.upgrade
	return weapon.charged if upgrade == &"" or Progression.has_upgrade(weapon, upgrade) else null


## 蓄到哪裡（0～1）；沒在蓄是 0。
func progress() -> float:
	var charge := move() if _held > 0.0 else null
	return clampf(_held / charge.hold_time, 0.0, 1.0) if charge != null else 0.0


func is_ready() -> bool:
	return progress() >= 1.0


func move_scale() -> float:
	var charge := move() if _held > 0.0 else null
	if charge == null:
		return 1.0
	if charge.braced:
		return lerpf(1.0, charge.move_scale, smoothstep(0.0, 0.15, progress()))
	return charge.move_scale if is_ready() else 1.0


## 蓄力時手上換上一顆彈（拉槍機、推彈的動作）；電容類的槍沒有。
func loads_round() -> bool:
	var charge := move()
	return charge == null or charge.loads_round


func round_tint() -> Color:
	var charge := move()
	return charge.round_tint if charge != null else Color.WHITE


## 這把槍的招還在重新充電。
func is_recharging(weapon: WeaponData) -> bool:
	return weapon != null and _ready_at.has(weapon.id)


## 正在把彈匣一口氣打完。
func is_dumping() -> bool:
	return _dump != null


func cancel() -> void:
	_dump = null
	_held = 0.0
	_racked = false


## 每個可以開槍的物理格呼叫一次。中間斷掉（硬直、過場、舉盾、近戰…）就當作取消。
func tick(delta: float, held: bool) -> void:
	var weapon := _player.loadout.active_weapon()
	var now := Engine.get_physics_frames()
	if now - _last_tick > 1:
		cancel()
		_owed = false
	_last_tick = now
	if weapon != _weapon:
		_weapon = weapon
		cancel()
		_owed = held
	if _dump != null:
		_tick_dump()
		return
	if is_recharging(weapon) and GameClock.msec() >= _ready_at[weapon.id]:
		_ready_at.erase(weapon.id)
		WeaponSounds.play(weapon, &"equip", -10.0)
	_read_tap(delta, held)
	var charge := move()
	if charge != null and charge.after_tap and not _after_tap:
		cancel()
		_owed = false
		if held:
			_player._try_fire()
		return
	if charge == null:
		cancel()
		if held:
			_player._try_fire()
		return
	if Input.is_action_just_pressed(&"shoot"):
		_owed = true
	if not held and not (_owed and _player.is_raising_gun()):
		_owed = false
		_short = false
		var ready := is_ready() and _can_hold(charge)
		cancel()
		if ready:
			_release(charge)
		return
	if _owed:
		_owed = not _player._try_fire()
		return
	if not _can_hold(charge):
		if not _short and _player.state == Player.State.NORMAL and not _player.loadout.is_reloading():
			_short = true  # 彈匣裡剩一發，蓄不了：響一聲空槍，不讓人以為按鍵沒反應
			WeaponSounds.play(weapon, &"empty", -8.0)
		cancel()
		return
	_short = false
	var was_ready := is_ready()
	_held += delta * minf(_player.cyber.fire_rate_scale(), FASTEST)
	_build_up(charge, delta)
	if charge.shot.projectile.pierces_wall:
		_warm_wall()
	if charge.loads_round and not _racked and _held >= charge.hold_time * RACK_AT:
		_racked = true
		WeaponSounds.play(weapon, &"reload_mid", -5.0)
		var port := _player.muzzle_position() - _player.aim_dir * Player.CASING_PORT
		GunFx.eject(GunFx.look_for(weapon.projectile), port, _player.facing, Fx.floor_y_below(port, 120.0))
	if not was_ready and is_ready():
		WeaponSounds.play(weapon, &"reload_done", -1.0)
		InputBindings.vibrate(READY_BUZZ.x, READY_BUZZ.y, READY_BUZZ.z)


## 分辨「單純按住」和「點一下、馬上再按住」。
func _read_tap(delta: float, held: bool) -> void:
	if held:
		if _pressed_for <= 0.0:
			_after_tap = _since_tap <= TAP_GAP
		_pressed_for += delta
		_since_tap = INF
	elif _pressed_for > 0.0:
		_since_tap = 0.0 if _pressed_for <= TAP and not _after_tap else INF
		_pressed_for = 0.0
	else:
		_since_tap += delta


## 電容越充越高的聲音與槍管上的小電弧；蓄好就停，只剩安靜。
func _build_up(charge: ChargedShotData, delta: float) -> void:
	if charge.whine == &"" or is_ready():
		return
	_whine_left -= delta
	if _whine_left > 0.0:
		return
	_whine_left = WHINE_EVERY
	var level := progress()
	Sfx.play_named(charge.whine, lerpf(-22.0, -12.0, level), lerpf(WHINE_PITCH.x, WHINE_PITCH.y, level))
	var muzzle := _player.muzzle_position()
	var along := _player.aim_dir * BARREL
	Fx.arc(muzzle - along * randf_range(0.6, 1.0), muzzle - along * randf_range(0.0, 0.3), _weapon.color, 0.07, lerpf(0.6, 1.2, level), 0.2, 0)


## 打得穿的牆先從裡面燒紅，看得出會從哪裡穿出去；打不穿的牆沒有反應。
func _warm_wall() -> void:
	var marks := Fx.wall_bore()
	if marks == null:
		return
	var from := _player.muzzle_position()
	var along := _player.aim_dir
	var space := _player.get_world_2d().direct_space_state
	var ray := PhysicsRayQueryParameters2D.create(from, from + along * WALL_REACH, Layers.WORLD)
	var hit := space.intersect_ray(ray)
	var terrain := (hit["collider"] as Node).get_parent() as Terrain if not hit.is_empty() else null
	var out := terrain.bore(hit["position"], along) if terrain != null else Vector2.INF
	if not out.is_finite():
		return
	ray.from = out + along * 2.0
	ray.to = out + along * BEHIND_REACH
	ray.collide_with_areas = true
	ray.collision_mask = Layers.WORLD | Combat.bullet_mask_against(Combat.Team.PLAYER)
	var beyond := space.intersect_ray(ray)
	marks.warm(hit["position"], out, progress(), not beyond.is_empty() and beyond["collider"] is Hurtbox)


func _release(charge: ChargedShotData) -> void:
	if charge.dump:
		_dump = charge.shot.duplicate() as WeaponData
		_dump.fire_interval = charge.dump_interval
		_dump_step = charge.dump_spread
		_dumped = 0
		_tick_dump()
		return
	if _player._try_fire(charge.shot):
		if charge.recharge > 0.0:
			_ready_at[_weapon.id] = GameClock.msec() + roundi(charge.recharge * 1000.0)
		if charge.shot.recoil >= SLIDE_RECOIL and _player.is_on_floor():
			Fx.dust(_player.global_position, 7, 80.0)
		Sfx.play(SHOT_BOOM, -10.0)
		InputBindings.vibrate(SHOT_BUZZ.x, SHOT_BUZZ.y, SHOT_BUZZ.z)


## 連放：隔夠久就打下一發，槍口越跳越高、越打越散。開始就停不下來，只有受傷、衝刺、倒下（或沒子彈）會中斷，沒打出去的留在彈匣。
func _tick_dump() -> void:
	if _player.state != Player.State.NORMAL or _player.loadout.is_reloading() or _player.loadout.mag_in(_player.loadout.active_slot) < _dump.ammo_per_shot:
		_dump = null
		return
	var aim := _player.aim_dir
	_player.aim_dir = aim.rotated(-_player.facing * DUMP_CLIMB * _dumped)
	var fired := _player._try_fire(_dump)
	_player.aim_dir = aim
	if not fired:
		return
	_dumped += 1
	_dump.spread_degrees += _dump_step
	InputBindings.vibrate(SHOT_BUZZ.x, SHOT_BUZZ.y * 0.7, SHOT_BUZZ.z * 0.6)
	if _dump.recoil >= SLIDE_RECOIL and _player.is_on_floor():
		Fx.dust(_player.global_position, 4, 60.0)


func _can_hold(charge: ChargedShotData) -> bool:
	return not is_recharging(_weapon) and (not charge.braced or _player.is_on_floor()) and _player.state == Player.State.NORMAL and not _player.loadout.is_reloading() \
			and _player.loadout.mag_in(_player.loadout.active_slot) >= charge.shot.ammo_per_shot * (2 if charge.dump else 1)
