extends PartReaction
## 拿槍的手中彈：槍飛出去。他縮手、低頭看槍、抬頭看你，然後跑過去撿；槍被踢遠或撿不到就拔腰上的手槍。
## 設定：pose（動作名稱的前綴，例如 grunt）、sidearm（撿不到時的手槍外觀）、rests_on（槍平放時碰地的兩點，武器貼圖像素）、
##       run（跑去撿的速度）、give_up（從開始跑起幾秒內沒撿到就放棄）。

const HURT_SECONDS := 1.0
const SCOOP_SECONDS := 0.85
## 撿的動作走到幾成時手碰到槍；槍在手前後這麼遠以內才拿得到。
const GRAB_AT := 0.52
const GRAB_REACH := 9.0
const DRAW_SECONDS := 0.75
const DRAWN_AT := 0.42
## 彎腰時手落在腳前方幾像素（動作資料算好的），跑到槍離身體這麼遠就停。
const HAND_AHEAD := 12.0
const STOP_SLACK := 2.5
const BACK_OFF := 45.0
const THROW := Vector2(85.0, -165.0)

var _gun: DroppedWeapon
var _chasing := 0.0
var _grabbed := false


func _begin(info: DamageInfo) -> void:
	var way := signf(info.knockback.x) if info.knockback.x != 0.0 else -float(enemy.facing)
	_gun = DroppedWeapon.drop(enemy.rig, enemy.held_weapon, rule.get("rests_on", []), Vector2(way * THROW.x, THROW.y), enemy.get_parent())
	enemy.hold_weapon("")
	Fx.sparks(_gun.global_position, Palette.WARNING, 5, 150.0, 0.22)
	Sfx.play(&"ricochet", -8.0, 0.06)
	_go(&"hurt", _action("disarmed"), maxf(HURT_SECONDS, _dazed))


func _tick(delta: float) -> void:
	match _phase:
		&"hurt":
			_stand(delta)
			if _time >= _pose_seconds:
				_go(&"chase")
		&"chase":
			_chase(delta)
		&"scoop":
			_scoop(delta)
		&"draw":
			_stand(delta)
			if not _grabbed and pose_progress() >= DRAWN_AT:
				_grabbed = true
				enemy.hold_weapon(str(rule.get("sidearm", "pistol")))
				Sfx.play(&"ready_gun_up", -6.0)
			if _time >= DRAW_SECONDS:
				_finish()


func stop() -> void:
	if is_instance_valid(_gun):
		_gun.wanted = false


func _action(part: String) -> StringName:
	return StringName("%s.%s" % [rule.get("pose", "grunt"), part])


func _chase(delta: float) -> void:
	_chasing += delta
	if not is_instance_valid(_gun) or _chasing > float(rule.get("give_up", 2.4)) or absf(_gun.global_position.y - enemy.global_position.y) > 14.0 and _gun.is_resting():
		_draw_sidearm()
		return
	var gap := _gun.grip_point().x - enemy.global_position.x
	var way := enemy.facing if absf(gap) < 1.0 else int(signf(gap))
	# 槍就在腳邊：面向它退半步，彎腰時手才會落在握把上；後面沒路就原地撿。
	if absf(gap) < HAND_AHEAD - STOP_SLACK and enemy._can_step(-way):
		enemy.facing = way
		enemy.velocity.x = -way * BACK_OFF
		return
	if absf(gap) <= HAND_AHEAD + STOP_SLACK:
		enemy.facing = way
		_stand(delta)
		if absf(enemy.velocity.x) < 8.0 and _gun.is_resting():
			_go(&"scoop", _action("scoop"), SCOOP_SECONDS)
		return
	if not _run(way, float(rule.get("run", 92.0))):
		_draw_sidearm()


func _scoop(delta: float) -> void:
	_stand(delta)
	if not _grabbed:
		if not is_instance_valid(_gun) or not _gun.is_resting() or absf(_gun.grip_point().x - enemy.global_position.x) > HAND_AHEAD + GRAB_REACH:
			_go(&"chase")  # 手還沒碰到，槍被踢走了
			return
		if pose_progress() >= GRAB_AT:
			_grabbed = true
			enemy.hold_weapon(_gun.weapon_id)
			_gun.queue_free()
			Sfx.play(&"ready_gun_up", -4.0)
	if _time >= SCOOP_SECONDS:
		_finish()


func _draw_sidearm() -> void:
	if is_instance_valid(_gun):
		_gun.wanted = false
	_grabbed = false
	enemy._face_target()
	_go(&"draw", _action("draw"), DRAW_SECONDS)
