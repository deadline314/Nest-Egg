class_name Sniper
extends Enemy
## 狙擊手（遠程狙擊）
## 行為：看見玩家後舉槍，一條很長的紅色雷射以有限的轉速慢慢掃向玩家（掃描）；
##       掃描結束雷射停住，閃三下，然後沿著停住的那條線開火（高速、高傷害）。
## 應對：雷射停住之前離開那條線——橫移、衝刺（無敵）、跳起來，或躲到牆後（雷射被牆截斷就打不到）；
##       開槍後有一段收槍的空檔，是輸出的機會；殘血時近身終結。
## 數值：attack_range = 開始掃描的最遠距離，ability_speed = 雷射轉速（弧度／秒），ability_time = 掃描最長秒數，
##       telegraph_time = 雷射停住後到開火的時間（三次閃爍均分，任何難度不變），attack_cooldown = 兩次射擊的間隔。

const FLASHES := 3
## 閃爍週期中雷射點亮的比例。
const FLASH_ON_RATIO := 0.6
const RECOVER_TIME := 0.7
const SWEEP_THIN_ALPHA := 0.6
const LASER_EXTRA := 80.0
const LOSE_SIGHT_COOLDOWN := 0.8
## 瞄準鏡碎了以後（NE-610）：雷射一直晃（弧度），開火前這幾秒才停住，停在主角頭上這麼高的地方。
const SHAKE := 0.11
const SETTLED_SECONDS := 0.4
const MISS_ABOVE := 40.0

var _aim := Vector2.LEFT
var _cooldown := 0.6
var _flash_index := -1
var scope_broken := false
var _true_aim := Vector2.LEFT  ## 沒有晃的那條線（鏡子碎了才和 _aim 不同）


func _setup_states() -> void:
	fsm.add(&"idle", _idle_tick)
	fsm.add(&"sweep", _sweep_tick, _sweep_enter)
	fsm.add(&"lock", _lock_tick, _lock_enter)
	fsm.add(&"recover", _recover_tick)
	fsm.start(&"idle")


func _on_stunned() -> void:
	_cooldown = 1.0
	fsm.transition(&"idle")


## 目前雷射的方向（世界座標單位向量）。
func aim_direction() -> Vector2:
	return _aim


## 雷射有沒有鎖定（停住並進入閃爍倒數）。
func is_locked() -> bool:
	return fsm.is_in(&"lock")


func _laser_length() -> float:
	return data.attack_range + LASER_EXTRA


func _idle_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_patrol(data.move_speed)
	if _cooldown <= 0.0 and _token_free() and _can_see_target(data.attack_range, 260.0):
		fsm.transition(&"sweep")


func _sweep_enter() -> void:
	velocity.x = 0.0
	_face_target()
	# 雷射先從槍口前方水平出發，再慢慢轉向玩家。
	_true_aim = Vector2(facing, 0.15).normalized()
	_aim = _true_aim


func _sweep_tick(delta: float) -> void:
	velocity.x = 0.0
	if not _has_line_of_sight():
		_cooldown = LOSE_SIGHT_COOLDOWN
		fsm.transition(&"idle")
		return
	_face_target()
	var desired := (_target_point() - Vector2(0.0, MISS_ABOVE if scope_broken else 0.0) - _muzzle()).angle()
	var current := _true_aim.angle()
	var diff := wrapf(desired - current, -PI, PI)
	var step := clampf(diff, -data.ability_speed * delta, data.ability_speed * delta)
	_true_aim = Vector2.RIGHT.rotated(current + step)
	_aim = _shaken(1.0)
	if fsm.time_in_state >= data.ability_time:
		fsm.transition(&"lock")


func _lock_enter() -> void:
	velocity.x = 0.0
	_flash_index = -1
	_start_telegraph(data.telegraph_time)


func _lock_tick(_delta: float) -> void:
	velocity.x = 0.0
	if scope_broken:
		# 停住之後的那條線才是子彈要走的路，看得到再躲。
		_aim = _shaken(clampf((data.telegraph_time - fsm.time_in_state - SETTLED_SECONDS) * 5.0, 0.0, 1.0))
	# 雷射停住：閃爍三次，每次點亮時嗶一聲。
	var period := data.telegraph_time / float(FLASHES)
	var index := mini(FLASHES - 1, int(fsm.time_in_state / period))
	if index != _flash_index:
		_flash_index = index
		Sfx.play(&"laser_flash", -6.0, 0.02)
	if fsm.time_in_state >= data.telegraph_time:
		_shoot(data.projectile, _aim)
		Fx.kick(-_aim, 3.0)
		fsm.transition(&"recover")


## 沒有鏡子扶著，手一直在找目標：amount 是晃多大（0＝停住）。
func _shaken(amount: float) -> Vector2:
	if not scope_broken:
		return _true_aim
	return _true_aim.rotated(SHAKE * amount * (0.65 * sin(_anim_time * 7.3) + 0.35 * sin(_anim_time * 12.1)))


func _recover_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state >= RECOVER_TIME:
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"idle")


func _rig_aim() -> Vector2:
	if fsm.is_in(&"sweep") or fsm.is_in(&"lock") or fsm.is_in(&"recover"):
		return _aim
	return Vector2(facing, 0.05).normalized()


## 這一刻雷射是不是亮著：掃描時一直微亮，鎖定後依閃爍週期明滅。
func laser_phase() -> float:
	if fsm.is_in(&"sweep"):
		return SWEEP_THIN_ALPHA
	if fsm.is_in(&"lock"):
		var period := data.telegraph_time / float(FLASHES)
		var within := fmod(fsm.time_in_state, period) / period
		return 1.0 if within < FLASH_ON_RATIO else 0.12
	return 0.0


func _show_telegraph() -> void:
	var phase := laser_phase()
	if phase <= 0.0:
		return
	if fsm.is_in(&"sweep") and not scope_broken:
		telegraph_fx().glint(_eye_point(), 0.55, _eye_color(), EYE_GLOW)
	var lock := lerpf(0.35, 1.0, telegraph_progress()) if fsm.is_in(&"lock") else 0.0
	# 鎖定後一亮一暗倒數；暗的那一拍光點還在，看得到瞄著哪裡。
	_aim_beam(_muzzle(), _aim, lock * phase, Palette.DANGER, _laser_length())


## 會反光的是瞄準鏡，鏡子碎了就換回面罩。
func _eye_point() -> Vector2:
	var scope := weapon_part_point(&"scope")
	return scope if scope.is_finite() else super._eye_point()


func _draw_body(color: Color) -> void:
	# 骨架載入失敗時的備用外觀：披斗篷的細長身形與紅色鏡片。
	var f := float(facing)
	var h := data.body_size.y
	draw_line(Vector2(-3, -h * 0.4), Vector2(-3, 0), color.darkened(0.45), 3.0)
	draw_line(Vector2(3, -h * 0.4), Vector2(3, 0), color.darkened(0.45), 3.0)
	draw_rect(Rect2(-6, -h * 0.82, 12, h * 0.45), color.darkened(0.2))
	draw_circle(Vector2(0, -h * 0.9), 4.5, color.darkened(0.35))
	draw_circle(Vector2(f * 2.5, -h * 0.9), 1.8, LightKit.glow(Palette.DANGER, 2.5))
	var shoulder := Vector2(f * 2.0, -h * 0.7)
	draw_line(shoulder, shoulder + _aim * 14.0, Palette.TERRAIN_TOP, 2.5)
