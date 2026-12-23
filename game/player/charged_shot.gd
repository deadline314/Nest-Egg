class_name ChargedShot
extends RefCounted
## 按住再放開的重彈（NE-593）：學會之後，按下去那一發照舊立刻打出，繼續按住改成換上重彈，蓄好再放開就打出去。
## 太早放開什麼都不發生。衝刺、受傷、舉盾、近戰、換槍、換彈或被打斷都會取消，子彈在真的打出去時才扣。
## 沒有這一招的槍（或還沒買）維持按住連發。資料在 WeaponData.charged。

const RACK_AT := 0.12  # 蓄到這個比例時退殼、裝彈的聲音
const READY_BUZZ := Vector3(0.35, 0.0, 0.06)  # 手把震動：弱、強、秒
const SHOT_BUZZ := Vector3(0.6, 0.75, 0.18)
const SHOT_BOOM := &"shot_cannon"  # 疊在槍聲底下的低頻

var _player: Player
var _weapon: WeaponData
var _held := 0.0
var _racked := false
var _owed := false  ## 按下去的那一發還沒打出去（冷卻或換彈中）
var _short := false  ## 這次按住已經提醒過子彈不夠
var _last_tick := -1


func _init(player: Player) -> void:
	_player = player


## 手上這把槍現在能用的招；沒有就是 null。
func move() -> ChargedShotData:
	var weapon := _player.loadout.active_weapon()
	if weapon == null or weapon.charged == null or not Progression.has_upgrade(weapon, weapon.charged.upgrade):
		return null
	return weapon.charged


## 蓄到哪裡（0～1）；沒在蓄是 0。
func progress() -> float:
	var charge := move() if _held > 0.0 else null
	return clampf(_held / charge.hold_time, 0.0, 1.0) if charge != null else 0.0


func is_ready() -> bool:
	return progress() >= 1.0


func move_scale() -> float:
	return move().move_scale if is_ready() else 1.0


func cancel() -> void:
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
	var charge := move()
	if charge == null:
		cancel()
		if held:
			_player._try_fire()
		return
	if Input.is_action_just_pressed(&"shoot"):
		_owed = true
	if not held:
		_owed = false
		_short = false
		if is_ready() and _can_hold(charge):
			_release(charge)
		cancel()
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
	_held += delta * _player.cyber.fire_rate_scale()
	if not _racked and _held >= charge.hold_time * RACK_AT:
		_racked = true
		WeaponSounds.play(weapon, &"reload_mid", -5.0)
		var port := _player.muzzle_position() - _player.aim_dir * Player.CASING_PORT
		GunFx.eject(GunFx.look_for(weapon.projectile), port, _player.facing, Fx.floor_y_below(port, 120.0))
	if not was_ready and is_ready():
		WeaponSounds.play(weapon, &"reload_done", -1.0)
		InputBindings.vibrate(READY_BUZZ.x, READY_BUZZ.y, READY_BUZZ.z)


func _release(charge: ChargedShotData) -> void:
	if _player._try_fire(charge.shot):
		Sfx.play(SHOT_BOOM, -10.0)
		InputBindings.vibrate(SHOT_BUZZ.x, SHOT_BUZZ.y, SHOT_BUZZ.z)


func _can_hold(charge: ChargedShotData) -> bool:
	return _player.state == Player.State.NORMAL and not _player.loadout.is_reloading() \
			and _player.loadout.mag_in(_player.loadout.active_slot) >= charge.shot.ammo_per_shot
