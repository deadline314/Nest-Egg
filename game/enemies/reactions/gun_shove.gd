class_name GunShove
extends PartReaction
## 目標貼到槍口前面（NE-678）：停止開槍，把長槍收到胸前，往後蓄力，再用槍身把人推開。
## 還貼著就繼續收著槍往後退，過一會兒再推一次；離開槍口前面才恢復射擊。這一推可以格擋，完美格擋會讓他站不穩。
## 哪個敵人會、用哪個動作寫在 data/combat/gun_shove.json：
##   pose 動作、tuck 槍收在胸前的哪裡 [從前肩算起的 x、y，槍口角度]、near 目標在幾像素以內算貼到槍口前、windup／push／recover 三段各幾秒、wait 推完還貼著時隔幾秒再推、
##   damage、knock 把人推多快、back 收著槍往後退多快。
## 動作的時間軸固定：0～COCKED 收槍蓄力，到 PUSHED 推出去，到 1 收回胸前。

const PATH := "res://data/combat/gun_shove.json"
const COCKED := 0.5
const PUSHED := 0.65
const PUSH_LIFT := 100.0    ## 被推開時離地的速度：腳離地幾個像素
const REACHED := 0.7         ## 推出去到幾成，手伸直了才碰得到人
const LET_OFF := 14.0       ## 離開 near 再多這麼遠才放下，不會在邊緣反覆
const TOUCH := 21.0         ## 槍身推到底時碰得到人的距離（身體中心之間）
const STEP_MOST := 24.0     ## 推的時候最多往前跨幾像素
const BOX := Vector2(22.0, 26.0)
const NUMBERS: Array[String] = ["near", "windup", "push", "recover", "wait", "damage", "knock", "back"]

var _hit: ContactHitbox
var _step := 0.0
var _landed := false
var _health_before := 0


## 這個敵人的設定；沒有登記或寫錯（記錄一次）是空的，敵人照原本的樣子打。
static func rule_for(id: StringName) -> Dictionary:
	var rule: Variant = (RigLibrary.load_json(PATH).get("enemies", {}) as Dictionary).get(String(id), {})
	if not rule is Dictionary or (rule as Dictionary).is_empty():
		return {}
	for key in NUMBERS:
		if not (rule as Dictionary).get(key) is float:
			RigLibrary.report_once("gun_shove:%s" % id, "[GunShove] %s 的 enemies.%s.%s 要是數字，他貼身時照樣開槍" % [PATH, id, key])
			return {}
	var tuck: Variant = rule.get("tuck")
	if not tuck is Array or (tuck as Array).size() != 3 or not (tuck as Array).all(func(value: Variant) -> bool: return value is float):
		RigLibrary.report_once("gun_shove:%s" % id, "[GunShove] %s 的 enemies.%s.tuck 要是三個數字，他貼身時照樣開槍" % [PATH, id])
		return {}
	var full: Dictionary = (rule as Dictionary).duplicate()
	full.merge({"kind": "gun_shove", "calm": true})
	return full


## 目標現在是不是在槍口搆得到的地方、他也知道目標在那裡。
static func too_close(on: Enemy, rule: Dictionary, slack := 0.0) -> bool:
	var target := on._target()
	if target == null or on.data.attack_range <= 0.0 or on.held_weapon != on.data.rig_weapon or on.get(&"hold_fire") == true:
		return false
	var gap := target.global_position - on.global_position
	if absf(gap.x) > float(rule["near"]) + slack or absf(gap.y) > on.data.body_size.y * 0.8:
		return false
	return on.is_engaged() or on._can_see_target(float(rule["near"]) * 2.0)


func _begin(_info: DamageInfo) -> void:
	_hit = ContactHitbox.new()
	enemy.add_child(_hit)
	_hit.setup(Combat.Team.ENEMY, int(rule["damage"]), enemy.data.contact_source_id, BOX)
	_hit.active = false
	_hit.spares = func(_other: Hurtbox) -> bool: return enemy._flinch_left > 0.0 or enemy._stun_left > 0.0 or enemy._flight.active  # 推到一半挨打，停著的槍不傷人
	_hit.struck.connect(_on_struck)
	Sfx.play(&"equip_heavy", -9.0, 0.06)
	_wind_up()


func pose_progress() -> float:
	var done := super.pose_progress()
	match _phase:
		&"windup": return done * COCKED
		&"push": return lerpf(COCKED, PUSHED, done)
		&"recover": return lerpf(PUSHED, 1.0, done)
	return 1.0


## 收槍蓄力；同時出招的人已經夠多時先收著槍等。
func _wind_up() -> void:
	if not enemy._token_free():
		_go(&"hold", _action())
		return
	enemy._face_target()
	enemy._start_telegraph(float(rule["windup"]))
	_go(&"windup", _action(), float(rule["windup"]))


func _action() -> StringName:
	return StringName(str(rule.get("pose", "")))


func _tick(delta: float) -> void:
	match _phase:
		&"windup":
			_stand(delta)
			enemy.telegraph_fx().glint(enemy.rig.weapon_root().to_global(Vector2(9.0, -1.0)), pose_progress() / COCKED)
			if _time >= _pose_seconds:
				_push()
		&"push":
			enemy.velocity.x = enemy.facing * _step / _pose_seconds if enemy._can_step(enemy.facing) else 0.0
			_hit.active = not _landed and _time >= _pose_seconds * REACHED
			if _time >= _pose_seconds:
				_go(&"recover", _action(), float(rule["recover"]))
		&"recover":
			_stand(delta)
			_hit.active = not _landed and _time < 0.05
			if _time >= _pose_seconds:
				_go(&"hold", _action())
		&"hold":
			if not too_close(enemy, rule, LET_OFF):
				_finish()
				return
			enemy._face_target()
			enemy.velocity.x = -enemy.facing * float(rule["back"]) if enemy._can_step(-enemy.facing) else 0.0
			if _time < float(rule["wait"]):
				return
			if too_close(enemy, rule):
				_wind_up()
			else:
				_finish()


## 跨多遠看目標在哪裡：槍身碰到人就停，不會穿過去。
func _push() -> void:
	_landed = false
	var target := enemy._target()
	_health_before = (target as Player).health.current if target is Player else 0
	var gap := absf(target.global_position.x - enemy.global_position.x) if target != null else TOUCH
	_step = clampf(gap - TOUCH, 0.0, STEP_MOST)
	_hit.resize(BOX, Vector2(enemy.facing * (TOUCH - BOX.x * 0.5 + 2.0), -enemy.data.body_size.y * 0.62))
	Sfx.play(&"melee_swing", -8.0, 0.08)
	_go(&"push", _action(), float(rule["push"]))


func _on_struck(_other: Hurtbox) -> void:
	_landed = true  # 一推只碰一次
	_step = 0.0
	var pushed := enemy._target() as Player
	if pushed != null and pushed.health.current < _health_before:
		# 主角受傷一律會彈起來；被槍身推開是腳幾乎貼著地往後退，擋下來的照格擋自己的規則。
		pushed.velocity = Vector2(enemy.facing * float(rule["knock"]), -PUSH_LIFT)
	Sfx.play(&"mat_metal", -8.0, 0.08)


## 被完美格擋、被打到站不穩：這一推取消。
func stunned() -> void:
	_finish()


func stop() -> void:
	if is_instance_valid(_hit):
		_hit.active = false
		_hit.queue_free()
