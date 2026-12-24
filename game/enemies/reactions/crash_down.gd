extends PartReaction
## 一邊的旋翼壞了：升力只剩一側，打著轉往壞掉的那邊掉，砸到下面的人；落地就摔爛。吊在軌道上的砲也用這個：夾子斷了直直掉下來。
## 設定：drift（往旁邊飄多快）、turns（每秒轉幾圈）、lift（一開始往上彈多快）、damage（砸到同伴的傷害）。

const FALL := 620.0
const SPARK_EVERY := 0.09
const LONGEST := 3.0
## 剛開始掉的時候還貼著天花板或同伴，不算落地。
const CLEAR_TIME := 0.12

var _hit: ContactHitbox
var _side := 1
var _spark_left := 0.0


func _begin(info: DamageInfo) -> void:
	_side = 1 if info.knockback.x >= 0.0 else -1
	enemy.velocity = Vector2(_side * float(rule.get("drift", 60.0)), -float(rule.get("lift", 70.0)))
	_hit = ContactHitbox.new()
	enemy.add_child(_hit)
	_hit.setup(Combat.Team.PLAYER, int(rule.get("damage", 2)), &"crash_down", enemy.data.body_size)
	_hit.spares = func(other: Hurtbox) -> bool: return enemy.is_ancestor_of(other)
	_hit.repeat_every = INF  # 砸到同一個人只算一次
	_hit.active = true
	Sfx.play(&"power_down", -6.0)
	_go(&"fall")


func _tick(delta: float) -> void:
	enemy.velocity.y += FALL * delta
	if enemy.creature != null:
		enemy.creature.rotation += _side * TAU * float(rule.get("turns", 1.6)) * delta
		# 外觀的原點在腳下；繞著機身中心轉，翻過來時才不會畫進地板裡。
		var middle := Vector2(0.0, -enemy.data.body_size.y * 0.5)
		enemy.creature.position = middle - middle.rotated(enemy.creature.rotation)
	_spark_left -= delta
	if _spark_left <= 0.0:
		_spark_left = SPARK_EVERY
		Fx.sparks(enemy.global_position + Vector2(-_side * 8.0, 0.0), Palette.WARNING, 2, 60.0, 0.3, Vector2(-_side, -0.5), 1.0)
	if _time > CLEAR_TIME and (enemy.is_on_floor() or enemy.is_on_wall() or enemy.get_slide_collision_count() > 0) or _time > LONGEST:
		_finish()
		# 摔爛＝剩下的生命一次扣完，走平常的死法：掉落與計數只算一次。
		var wreck := DamageInfo.create(enemy.health.current, Combat.Team.PLAYER, &"crash_down")
		wreck.bypass_guard = true
		wreck.ignore_invulnerability = true
		enemy.hurtbox.receive(wreck)


func stop() -> void:
	if is_instance_valid(_hit):
		_hit.active = false
		_hit.queue_free()
