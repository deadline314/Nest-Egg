extends PartReaction
## 腰包被打破：裡面的錢掉出來，他按住腰包低頭看。旁邊同一夥的人會忍不住看過去，最近的那個跑去撿。
## 掉出來的是他本來就會掉的賞金的一部分（Enemy.credits_moved），總數不變；被同伴撿走的，打倒那個同伴拿得回來。
## 設定：pose（按住腰包的動作）、seconds（多久）、share（掉出賞金的幾成）、piles（分成幾堆）、
##       tempts（哪些敵人會看過來）、reach（多遠以內的同伴看得到）。

const PAPER := Color(0.68, 0.74, 0.58)
const SAME_FLOOR := 20.0


func _begin(info: DamageInfo) -> void:
	var at := enemy.rig.bone(&"hip").global_position
	Fx.shards(at, PAPER, 16, 130.0, 1.2, 5.0)
	Sfx.play(&"foley_paper", -2.0, 0.1)
	_go(&"clutch", StringName(str(rule.get("pose", ""))), maxf(float(rule.get("seconds", 1.2)), _dazed))
	var cash := _spill(at, signf(info.knockback.x) if info.knockback.x != 0.0 else -float(enemy.facing))
	enemy.set(&"spilled", cash.duplicate())  # 換打法的人（Slasher）演完會自己去撿
	_tempt(cash, info)


func _tick(delta: float) -> void:
	_stand(delta)
	if _time >= _pose_seconds:
		_finish()


func _spill(at: Vector2, way: float) -> Array[CreditPickup]:
	# 上次掉過錢、離開再回來的人身上只剩一部分，最多掉到沒有。
	var total := mini(roundi(enemy.data.credit_value * clampf(float(rule.get("share", 0.5)), 0.0, 1.0)), enemy.data.credit_value + enemy.credits_moved)
	var piles := mini(total, int(rule.get("piles", 3)))
	enemy.credits_moved -= total if piles > 0 else 0
	var cash: Array[CreditPickup] = []
	for i in piles:
		var credits := CreditPickup.new()
		credits.value = total * (i + 1) / piles - total * i / piles
		Pickup.toss(enemy.get_parent(), credits, at, way * (14.0 + 13.0 * i))
		cash.append(credits)
	return cash


func _tempt(cash: Array[CreditPickup], info: DamageInfo) -> void:
	var gang: Array[Enemy] = []
	for node in enemy.get_tree().get_nodes_in_group(&"enemies"):
		var mate := node as Enemy
		if mate == null or mate == enemy or mate.is_dying() or mate.reaction != null or mate.rig == null or not mate.is_on_floor() \
				or not String(mate.data.id) in (rule.get("tempts", []) as Array):
			continue
		var gap := mate.global_position - enemy.global_position
		if absf(gap.x) <= float(rule.get("reach", 150.0)) and absf(gap.y) <= SAME_FLOOR:
			gang.append(mate)
	gang.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return absf(a.global_position.x - enemy.global_position.x) < absf(b.global_position.x - enemy.global_position.x))
	for i in gang.size():
		PartReaction.start(gang[i], {"kind": "grab_cash", "pose": String(gang[i].data.id), "cash": cash, "fetch": i == 0}, info)
