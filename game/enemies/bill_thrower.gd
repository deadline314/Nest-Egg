extends Enemy
## 票據投手（第二章市集，NE-266）：收帳人的開單員，站定後把一疊收帳單扇形甩出去。
## 行為：巡邏 → 看到玩家就停下保持距離（太近會往後退一步）→ 預兆（舉起一疊單子、扇形兩條邊線，最後一段鎖定方向）→
##       丟出一排慢速紙頁（張與張之間有縫）→ 收招（輸出空檔）。
## 應對：紙頁很慢，從縫裡跳過或蹲過，趁他收招靠近；他不擅長近身，貼上去他只會後退。
## 參數在 EnemyData：projectile（紙頁）、telegraph_time、ability_time（收招）、attack_cooldown、attack_range（開始丟的距離）、
## behavior_params 的 count（一次幾張）、spread（扇形角度）、lock（最後幾秒鎖定）、keep_away（太近時往後退的距離）。
## 紙疊貼圖由 behavior_params.paper_art 指定，缺失時仍用紙形備援。

const DEFAULTS := {"count": 5, "spread": 46.0, "lock": 0.25, "keep_away": 56.0}
const BACKSTEP_SPEED := 70.0
const PAPER_RECT := Rect2(-0.5, -2.8, 7.0, 5.8)  ## 從掌心順著手指伸出去
const RESTOCK_TIME := 0.3
## 看得到多高的玩家：上層的繞道（高五格）在視線外，照劇本可以繞過。
const SIGHT_HEIGHT := 60.0

var _cooldown := 0.6
var _aim := Vector2.RIGHT
var _target_at_lock := Vector2.ZERO
var _paper_texture: Texture2D


func _setup_states() -> void:
	var paper_art: Variant = data.behavior_params.get("paper_art", "")
	if paper_art is String and paper_art.begins_with("res://"):
		_paper_texture = RigLibrary.optional_texture(paper_art)
	if _paper_texture == null and (not paper_art is String or not paper_art.is_empty()):
		RigLibrary.report_once("bill-thrower-paper:%s" % data.id,
				"[BillThrower] %s behavior_params.paper_art 讀不到貼圖 %s，使用紙形備援。" % [data.resource_path, str(paper_art)])
	fsm.add(&"patrol", _patrol_tick)
	fsm.add(&"aim", _aim_tick)
	fsm.add(&"windup", _windup_tick, _windup_enter)
	fsm.add(&"recover", _recover_tick)
	fsm.start(&"patrol")


func _param(key: String) -> float:
	return float(data.behavior_params.get(key, DEFAULTS[key]))


## 手上那一疊被打散（NE-610）：紙飛得到處都是，他得蹲下去撿。
func take_over() -> float:
	Fx.shards(_muzzle(), Color(0.93, 0.9, 0.8), 12, 120.0, 1.1, 5.0)
	Sfx.play(&"foley_paper", -3.0, 0.1)
	_cooldown = _scaled_cooldown(data.attack_cooldown)
	return super()


func _on_stunned() -> void:
	if fsm.is_in(&"windup"):
		_aim = _muzzle().direction_to(_target_at_lock)
		fsm.transition(&"recover")


func _patrol_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_patrol(data.move_speed)
	if _can_see_target(data.detect_range, SIGHT_HEIGHT):
		fsm.transition(&"aim")


## 站定瞄準：太近就往後退一步；冷卻好了、而且有攻擊權杖就開始預兆。
func _aim_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_face_target()
	var gap := _distance_to_target()
	if gap > data.detect_range * 1.4 or not _has_line_of_sight():
		fsm.transition(&"patrol")
		return
	var too_close := gap < _param("keep_away")
	var blocked := is_on_floor() and (is_on_wall() or _is_ledge_behind())
	if too_close:
		velocity.x = 0.0 if blocked else -facing * BACKSTEP_SPEED
	else:
		_stand_guard(data.move_speed)
	if _cooldown <= 0.0 and gap <= data.attack_range and _token_free():
		fsm.transition(&"windup")


func _is_ledge_behind() -> bool:
	facing = -facing
	var ledge := _is_ledge_ahead()
	facing = -facing
	return ledge


func _windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_target_at_lock = _target_point()
	_start_telegraph(data.telegraph_time)


func _windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _telegraph_left > _param("lock"):
		_face_target()
		_target_at_lock = _target_point()
	if not is_telegraphing():
		var origin := _muzzle()
		_aim = origin.direction_to(_target_at_lock)
		WeaponSystem.fire_spread(data.projectile, origin, _aim, clampi(int(_param("count")), 1, 9), clampf(_param("spread"), 0.0, 120.0),
				0.0, Combat.Team.ENEMY, _projectile_speed_multiplier())
		_rig_input.recoil = 1.0
		Sfx.play(&"shot_spread", -10.0)
		fsm.transition(&"recover")


func _recover_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state >= data.ability_time:
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		fsm.transition(&"aim")


func _rig_aim() -> Vector2:
	if fsm.is_in(&"windup"):
		return Vector2(facing * 0.3, -0.9).normalized()
	return _aim if fsm.is_in(&"recover") else Vector2(facing, 0.3).normalized()


func _muzzle() -> Vector2:
	return to_global(_hand_point() + _hand_dir() * PAPER_RECT.get_center().x)


## 預兆：舉起的紙疊與扇形兩條邊線（鎖定後變亮）。
func _draw_held(on: CanvasItem) -> void:
	if _dying or reaction != null:
		return
	if not fsm.is_in(&"recover") or fsm.time_in_state >= RESTOCK_TIME:
		on.draw_set_transform(_hand_point(), _hand_dir().angle())
		if _paper_texture != null:
			on.draw_texture_rect(_paper_texture, PAPER_RECT, false)
		else:
			on.draw_rect(PAPER_RECT, Color(0.93, 0.9, 0.8))
			on.draw_rect(PAPER_RECT, Color(0.3, 0.28, 0.25), false, 1.0)
		on.draw_set_transform(Vector2.ZERO)


## 徒手撒出去的扇形：靠甩手的動作看方向，手上那一疊先反光，鎖定後明顯變亮。
func _show_telegraph() -> void:
	if not fsm.is_in(&"windup") or _dying:
		return
	var t := clampf(fsm.time_in_state / maxf(0.01, data.telegraph_time), 0.0, 1.0)
	var locked := _telegraph_left <= _param("lock")
	telegraph_fx().glint(_muzzle(), lerpf(0.75, 1.0, t) if locked else 0.45 * t, Palette.WARNING, 11.0 if locked else 8.0)


## 骨架載入失敗時的程式繪製：瘦長的人形、手上一疊單子。
func _draw_body(color: Color) -> void:
	var f := float(facing)
	draw_line(Vector2(-3, -10), Vector2(-3, 0), color.darkened(0.4), 3.0)
	draw_line(Vector2(3, -10), Vector2(3, 0), color.darkened(0.4), 3.0)
	draw_rect(Rect2(-6, -26, 12, 16), color)
	draw_circle(Vector2(0, -30), 4.0, color.darkened(0.3))
	var eye := LightKit.glow(Palette.DANGER, 3.0 if is_telegraphing() else 1.6)
	draw_line(Vector2(f * 0.5, -30.5), Vector2(f * 4.0, -30.5), eye, 1.5)
