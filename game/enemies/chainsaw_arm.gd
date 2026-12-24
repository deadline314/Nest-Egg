extends StrikeEnemy
## 電鋸臂（貼身連割）
## 行為：發現玩家後衝上來，舉起電鋸臂空轉加速（鋸條越轉越亮、地上顯示整個身高的判定範圍），接著邊往前推進邊連割兩次。
## 應對：預兆時往後拉開或在割下前用衝刺（無敵）穿過去；盾牌擋得住但每次都耗損護盾；完美格擋會讓牠暈眩；
##       收招有一段空檔，是輸出的機會。數值：ability_time＝收招秒數，ability_damage＝每次傷害（見 EnemyData.strike）。

const SPARK_INTERVAL := 0.05

var _spark_left := 0.0


func _strike_tick(delta: float) -> void:
	super._strike_tick(delta)
	_spark_left -= delta
	if _spark_left <= 0.0:
		_spark_left = SPARK_INTERVAL
		var tip := global_position + _hand_point() + _blade_carry(_hand_dir()) * GearArt.length(&"chainsaw")
		Fx.sparks(tip, Palette.WARNING, 3, 260.0, 0.14, Vector2(facing, -0.4), 0.8, 300.0)


func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	input.crouching = fsm.is_in(&"windup")


## 鋸條：沿前臂方向的一根長條，鋸齒隨時間滑動；預兆越久越亮，出招最亮。
func _draw_held(on: CanvasItem) -> void:
	var rev := 0.35
	if fsm.is_in(&"windup"):
		rev = 0.5 + 0.5 * clampf(fsm.time_in_state / maxf(0.01, data.telegraph_time), 0.0, 1.0)
	elif fsm.is_in(&"strike"):
		rev = 1.0
	elif fsm.is_in(&"recover"):
		rev = 0.2  # 收招時鋸條減速，是靠近輸出的訊號
	# 轉得越快鋸身抖得越兇。
	var dir := _blade_carry(_hand_dir())
	var shake := dir.orthogonal() * sin(_anim_time * 90.0) * 0.6 * rev
	GearArt.draw(on, &"chainsaw", _hand_point() + shake, dir.angle(), facing < 0)


func _weapon_tip() -> Vector2:
	return _hand_point() + _blade_carry(_hand_dir()) * GearArt.length(&"chainsaw")
