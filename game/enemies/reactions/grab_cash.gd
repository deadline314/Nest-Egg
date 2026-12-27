extends PartReaction
## 看到同伴的錢掉了一地：低頭看，離得最近的那個跑過去撿一堆塞進口袋，其他人看完就回神。
## 由 spill_cash 叫起來。設定：pose（動作名稱的前綴）、cash（掉在地上的那幾堆）、fetch（去不去撿）。

const GLANCE_SECONDS := 0.7
const GRAB_SECONDS := 1.15
const GRAB_AT := 0.5
const RUN := 92.0
const GIVE_UP := 2.4
## 跪下時手落在腳前方幾像素；停下來的誤差。
const HAND_AHEAD := 15.0
const STOP_SLACK := 3.0
const BACK_OFF := 45.0

var _wanted: CreditPickup
var _chasing := 0.0
var _grabbed := false


func _begin(_info: DamageInfo) -> void:
	_go(&"glance", _action("glance"), maxf(GLANCE_SECONDS, _dazed))
	_choose()
	if _wanted != null:
		enemy.facing = _way()


func _tick(delta: float) -> void:
	match _phase:
		&"glance":
			_stand(delta)
			if _time >= _pose_seconds:
				_go(&"chase")
				if not bool(rule.get("fetch", false)):
					_finish()
		&"chase":
			_chase(delta)
		&"grab":
			_stand(delta)
			if not _grabbed and pose_progress() >= GRAB_AT:
				_grabbed = true
				if _lies_there(_wanted):
					enemy.credits_moved += _wanted.value
					_wanted.queue_free()
					Sfx.play(&"foley_paper", -7.0, 0.1)
			if _time >= GRAB_SECONDS:
				enemy._face_target()
				_finish()


func _action(part: String) -> StringName:
	return StringName("%s.%s" % [rule.get("pose", ""), part])


func _lies_there(pile: Variant) -> bool:
	return is_instance_valid(pile) and pile is CreditPickup and not (pile as CreditPickup).is_queued_for_deletion() and not (pile as CreditPickup).collected


func _choose() -> void:
	_wanted = null
	var nearest := INF
	for pile: Variant in rule.get("cash", []):
		if not _lies_there(pile):
			continue
		var gap := absf((pile as CreditPickup).global_position.x - enemy.global_position.x) if (pile as CreditPickup).is_inside_tree() else 0.0
		if gap < nearest:
			nearest = gap
			_wanted = pile


func _way() -> int:
	var gap := _wanted.global_position.x - enemy.global_position.x if _wanted.is_inside_tree() else _wanted.position.x - enemy.position.x
	return enemy.facing if absf(gap) < 1.0 else int(signf(gap))


func _chase(delta: float) -> void:
	_chasing += delta
	if not _lies_there(_wanted):
		_choose()  # 被主角先撿走了，換下一堆
	if _wanted == null or _chasing > GIVE_UP:
		enemy._face_target()
		_finish()
		return
	var gap := absf(_wanted.global_position.x - enemy.global_position.x)
	var way := _way()
	if gap < HAND_AHEAD - STOP_SLACK and enemy._can_step(-way):  # 錢就在腳邊：退半步手才搆得到
		enemy.facing = way
		enemy.velocity.x = -way * BACK_OFF
	elif gap <= HAND_AHEAD + STOP_SLACK:
		enemy.facing = way
		_stand(delta)
		if absf(enemy.velocity.x) < 8.0:
			_go(&"grab", _action("grab"), GRAB_SECONDS)
	elif not _run(way, RUN):
		enemy._face_target()
		_finish()
