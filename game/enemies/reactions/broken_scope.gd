extends PartReaction
## 瞄準鏡被打碎：碎玻璃濺到臉上，他仰頭摀眼、槍垂下去，雷射亂晃；看得見之後往別的地方跑。
## 之後那支槍就一直瞄不準（Sniper.scope_broken）。
## 設定：pose（摀眼的動作）、run（換位置的速度）、away（跑多遠）。

const BLIND_SECONDS := 1.35
const RUN_LONGEST := 2.2
const GLASS := Color(0.75, 0.93, 1.0)

var _from_x := 0.0
var _way := 0


func _begin(info: DamageInfo) -> void:
	var sniper := enemy as Sniper
	if sniper != null:
		sniper.scope_broken = true
		enemy.hold_weapon(str(rule.get("broken_weapon", enemy.held_weapon)))
	var at := info.contact_point if info.contact_point.is_finite() else enemy.rig.weapon_root().global_position.lerp(enemy.rig.muzzle_global(), 0.25)
	Fx.sparks(at, GLASS, 9, 130.0, 0.4, Vector2(-enemy.facing, -0.5), 1.5)
	Sfx.play(&"glass_break", -3.0, 0.05)
	_go(&"blind", StringName(str(rule.get("pose", "sniper.blinded"))), maxf(BLIND_SECONDS, _dazed))


func _tick(delta: float) -> void:
	if _phase == &"blind":
		_stand(delta)
		var root := enemy.rig.weapon_root()
		enemy._aim_beam(enemy.rig.muzzle_global(), root.global_transform.x.normalized(), 0.0)
		if _time >= _pose_seconds:
			_from_x = enemy.global_position.x
			_way = _choose_way()
			_go(&"move")
		return
	if _way == 0 or _time > RUN_LONGEST or absf(enemy.global_position.x - _from_x) >= float(rule.get("away", 110.0)) \
			or not _run(_way, float(rule.get("run", 84.0))):
		enemy._face_target()
		_finish()


## 先往遠離主角的那一邊；那邊沒路就換邊，兩邊都沒路就留在原地。
func _choose_way() -> int:
	var target := enemy._target()
	var away := -enemy.facing if target == null else (1 if enemy.global_position.x >= target.global_position.x else -1)
	for way: int in [away, -away]:
		if enemy._can_step(way) and enemy._ground_under(way * 40.0):
			return way
	return 0
