extends PatternBoss
## 迷你頭目「看門狗 CERBERUS」（第一章碼頭倉庫前廳）：鍊子的長度就是牠的地盤，撲咬撲到鍊子盡頭會被扯回、背部電源露出。
## 招式、階段、習慣與部位開關都在 data/bosses/watchdog.json；部位的骨頭與大小在 EnemyData 的 hurt_parts。
## 睡著直到玩家靠近，不鎖場、可以逃回街道。擊敗後升起隔牆（頻道 watchdog_gate），不結束關卡。
## 受過的傷會保留（EnemyData.persists_damage），階段由血量推得，所以斷掉的砲塔與鍊子也保留。
## 外觀是四足機械犬（零件式生物 art/creatures/watchdog.json，NE-218）：子彈從背上的砲塔射出，砲塔跟著目標轉。
## 外觀載入失敗時退回程式繪製與身體側邊的槍口，不會崩潰。

const TURRET := "turret"
## 砲塔的俯仰範圍（弧度，負的往上）：轉不到的角度就停在邊界，不會穿過自己的背或頭。
const TURRET_UP := -0.9
const TURRET_DOWN := 0.35
## 聽到聲音先去咬會響的東西（NE-612）：咬到鍊子盡頭就把背露出來。隔一陣子才會再上當，不能讓牠一直原地打轉。
## 秒數只在牠站著聽的時候算；已經動手的那一招一定對著聲音做完，才回頭找凜。
const HEARS_FOR := 3.5
const HEARS_EVERY := 9.0

var _sound: Node2D
var _hears_left := 0.0
var _deaf_left := 0.0
var _striking_sound := false
## 聽到的時候已經在撲凜：那一招不算，做完才輪到聲音。
var _was_striking := false


func _muzzle() -> Vector2:
	if creature != null:
		return creature.muzzle_global(TURRET)
	return super._muzzle()


## 砲塔跟著目標轉（零件隨面向左右翻，所以水平取絕對值）。
func _creature_aim() -> float:
	var turret := creature.joint_of(TURRET) if creature != null else null
	if turret == null or _target() == null:
		return 0.0
	var to_target := _target_point() - turret.global_position
	return clampf(atan2(to_target.y, absf(to_target.x)), TURRET_UP, TURRET_DOWN)


func _phase_flash_energy() -> float:
	return 0.18 * Settings.flash_scale()


## 醒著的時候才聽得到；聽到的幾秒內把聲音當成目標，之後回頭找凜。
func lure_to(point: Vector2, seconds: float) -> bool:
	if _dying or fsm.current in [&"dormant", &"intro", &"phase_shift"] or _deaf_left > 0.0 or not point.is_finite() or seconds <= 0.0:
		return false
	if _sound == null:
		_sound = Node2D.new()
		_sound.top_level = true
		add_child(_sound)
	_sound.global_position = point
	_target_ref = weakref(_sound)
	_striking_sound = false
	_was_striking = fsm.current == &"windup" or fsm.current == &"act"
	_hears_left = minf(seconds, HEARS_FOR)
	_deaf_left = HEARS_EVERY
	return true


func is_lured() -> bool:
	return _hears_left > 0.0


func _physics_process(delta: float) -> void:
	_deaf_left = maxf(0.0, _deaf_left - delta)
	if _hears_left > 0.0:
		if fsm.current == &"windup" or fsm.current == &"act":
			_striking_sound = not _was_striking
		else:
			_was_striking = false
			if _striking_sound:
				_hears_left = 0.0
			elif fsm.current == &"idle":
				_hears_left -= delta
		if _hears_left <= 0.0:
			_target_ref = null
	super._physics_process(delta)


## 聲音在搆得到的地方就一定撲過去：被鍊子扯住，背上的電源才會露給凜。
func choose_move() -> StringName:
	if is_lured() and (current_phase()["moves"] as Array).has(&"lunge") and _move_usable(&"lunge"):
		_last_move = &"lunge"
		return &"lunge"
	return super.choose_move()
