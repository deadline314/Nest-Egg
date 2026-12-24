extends PartReaction
## 拿短棍的手中彈（NE-649）：棍子飛掉，他改推旁邊的手推車撞人。車撞到牆前輪就掉，煞車桿被打斷車就自己滑走；
## 車沒了（或一開始就沒有），他只剩空手。
## 設定：pose（動作名稱的前綴）、run（跑去抓車的速度）、give_up（幾秒抓不到就算了）、tell（推之前蓄力幾秒）、
##       speed（推多快）、range（離目標多近才推）、rest（兩次之間歇多久）。

const HURT_SECONDS := 1.0
const ARM := 9.0  ## 站在把手後面多遠
const LOST := 16.0  ## 離把手這麼遠就是被打離車邊了
const PUSH_TIME := 1.5
const OVERRUN := 56.0  ## 推過頭多遠就煞住
const JOLT_SECONDS := 0.55

var _wait := 0.0


func _begin(info: DamageInfo) -> void:
	if rule.get("resumed", false):
		_go(&"fetch")
		return
	enemy.lose_baton(signf(info.knockback.x) if info.knockback.x != 0.0 else -float(enemy.facing))
	_go(&"hurt", &"grunt.disarmed", maxf(HURT_SECONDS, _dazed))


func _tick(delta: float) -> void:
	var cart := _cart()
	if _phase == &"jolt" or _phase == &"hurt":
		_stand(delta)
		if _time >= _pose_seconds:
			if cart == null:
				_leave()
			else:
				_go(&"fetch")
		return
	if cart == null:
		_go(&"jolt", _action("startle"), JOLT_SECONDS)
		return
	var gap := cart.handle_point().x - cart.side * ARM - enemy.global_position.x
	match _phase:
		&"fetch":
			if absf(gap) <= 3.0:
				enemy.facing = cart.side
				_wait = 0.35
				_go(&"hold", _action("cart_hold"))
			elif _time > float(rule.get("give_up", 3.0)) or not _run(int(signf(gap)), float(rule.get("run", 118.0))):
				_leave()
		&"hold":
			_follow(cart, gap)
			_wait -= delta
			if absf(gap) > LOST:
				_go(&"fetch")
			elif _wait <= 0.0:
				_aim_cart(cart)
		&"ready":
			_follow(cart, gap)
			if not enemy.is_telegraphing():
				Sfx.play(&"dash", -8.0)
				Fx.dust(enemy.global_position, 6, 70.0)
				_go(&"ram", _action("cart_push"), 0.2)
		&"ram":
			_ram(cart, gap)


## 目標在把手那一邊就把車甩過來；在前面、夠近就開始蓄力。
func _aim_cart(cart: HandCart) -> void:
	var target := enemy._target()
	if target == null:
		return
	var ahead := target.global_position.x - cart.global_position.x
	if absf(ahead) > float(rule.get("range", 190.0)) or absf(target.global_position.y - cart.global_position.y) > 60.0 or not enemy._has_line_of_sight():
		return
	if signf(ahead) != float(cart.side):
		cart.swing_round()
		_go(&"fetch")
	elif cart.clear_ahead() and enemy._token_free():
		var tell := float(rule.get("tell", 0.65))
		enemy._start_telegraph(tell)
		cart.rattle()
		_go(&"ready", _action("cart_ready"), tell)


func _ram(cart: HandCart, gap: float) -> void:
	var target := enemy._target()
	var past := target != null and (cart.global_position.x - target.global_position.x) * cart.side > OVERRUN
	if absf(gap) > LOST or past or _time > PUSH_TIME or not cart.clear_ahead():
		_wait = float(rule.get("rest", 1.3))
		_go(&"hold", _action("cart_hold"))
		return
	cart.push(float(rule.get("speed", 215.0)))
	_follow(cart, gap)


## 人跟著把手走，手不離車。
func _follow(cart: HandCart, gap: float) -> void:
	enemy.facing = cart.side
	enemy.velocity.x = cart.velocity.x + gap * 10.0


func _cart() -> HandCart:
	var cart: HandCart = enemy.cart if is_instance_valid(enemy.cart) else null
	return null if cart == null or cart.rolling or cart.broken else cart


func _action(part: String) -> StringName:
	return StringName("%s.%s" % [rule.get("pose", "ch2_escort"), part])


func _leave() -> void:
	enemy._face_target()
	_finish()
