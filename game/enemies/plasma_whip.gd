extends StrikeEnemy
## 電漿鞭（長距離橫掃）
## 行為：保持中距離，抖開電漿鞭蓄力；預兆會在地上畫出這一擊的位置——頭高的一條要蹲下，腳邊的一條要跳起來。
## 應對：看預兆的高度：高的蹲下（或舉盾），低的跳過；衝刺穿過去也行；鞭子很長，但貼身就沒有威脅，欺近牠輸出。
## 每次出招從 strike.bands 清單抽一條（HIGH＝頭高、LOW＝腳邊）；資料決定高度與長度。

const HIGH := 0
const LOW := 1

## 測試與預覽用：>= 0 時固定使用這一條，不抽籤。
var forced_variant := -1
var _variant := HIGH


func _windup_enter() -> void:
	_variant = forced_variant if forced_variant >= 0 else randi() % maxi(1, (spec["bands"] as Array).size())
	super._windup_enter()


func _band() -> Vector2:
	return StrikeSpec.band_of(spec, _variant)


func _strike_enter() -> void:
	super._strike_enter()
	var tip := global_position + Vector2(facing * float(spec["reach"]), -(_band().x + _band().y) * 0.5)
	Fx.flash_light(tip, Palette.CYAN, 70.0, 1.6, 0.15)


## 鞭子：預兆時盤在手邊微微抖動；出招時沿高度帶快速甩出去，尖端最亮，之後很快收回。
func _show_telegraph() -> void:
	super._show_telegraph()
	# 鞭身是一條拉長的電漿：平時只有一小段垂在手上，出招時整條甩到最遠，收招時縮回來。
	var from := _hand_point()
	var band := _band()
	var extend := 0.12
	var strength := 0.45
	if fsm.is_in(&"windup"):
		extend = 0.16 + 0.1 * sin(_anim_time * 30.0)
		strength = 0.8
	elif fsm.is_in(&"strike"):
		extend = clampf(fsm.time_in_state / maxf(0.01, float(spec["active"])) * 2.0, 0.0, 1.0)
		strength = 0.99
	elif fsm.is_in(&"recover"):
		extend = maxf(0.12, 1.0 - fsm.time_in_state / 0.25)
		strength = 0.6
	var end := Vector2(facing * (float(spec["reach_from"]) + float(spec["reach"]) * extend), -(band.x + band.y) * 0.5)
	telegraph_fx().arc(to_global(from), to_global(end), strength, Palette.CYAN, 7.0)
	telegraph_fx().charge(to_global(from), strength, Palette.CYAN, 6.0)
