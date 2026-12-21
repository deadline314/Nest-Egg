class_name ThornBoss
extends PatternBoss
## 廣播站屋頂的守衛長棘（NE-560，設計見 design/15-combat-feel/BOSS_THORN.md）。招式、時間與數值在 data/bosses/thorn.json；
## 這裡只有他自己的習慣：站在出場的位置守著身後的椅子，只用走與跑兩段速度，跨得上兩格以內的東西，肩撞把人往門的方向推。

const TILE := 16.0
## 起跳多留的高度，與離東西多遠就起跳（跑步時跳到兩格高要 0.17 秒，太晚跳會先貼到牆上）。
const HOP_CLEARANCE := 8.0
const HOP_LOOK := 18.0
const HOP_MAX := 40.0
## 走到離目的地多近算到了；跑步在這個距離內改成停下來。
const ARRIVE := 6.0
## 鑰匙聲：走路每步一點，被打中一聲。
const KEYS_STEP_DB := -24.0
const KEYS_HIT_DB := -13.0
const KEYS_HIT_REST := 0.22

## 守的範圍與最遠會走到的範圍（世界座標的左右界）。
var _ground := Vector2.ZERO
var _limit := Vector2.ZERO
var _walk := 46.0
var _run := 92.0
var _run_from := 144.0
## 逼近到離玩家多近就停下來準備出手。
var _reach := 110.0
var _running := false
var _air_speed := 0.0
var _shove: StringName = &""
var _keys_rest := 0.0
var _step_left := 0.0
var _fall_speed := 0.0
## 胸口打得到時的橙光。他身體寬，畫在骨架後面會整個被蓋住，所以另外畫在身體前面。
var _weak_mark: Node2D
var _step_ray := PhysicsRayQueryParameters2D.new()


func _setup_states() -> void:
	super._setup_states()
	_ground = _hook_span("ground_tiles", 10.0)
	_limit = _hook_span("limit_tiles", 20.0)
	_walk = _hook_number("walk", _walk)
	_run = _hook_number("run", _run)
	_run_from = _hook_number("run_from", _run_from)
	_reach = _hook_number("reach", _reach)
	_weak_mark = Node2D.new()
	_weak_mark.z_index = 20
	_weak_mark.material = LightKit.emissive_material()
	_weak_mark.visible = false
	_weak_mark.draw.connect(_draw_weak_mark)
	add_child(_weak_mark)


## 資料 hooks 的兩個欄號換成世界座標；缺漏或反了就記錯誤，改用出場點左右 half 欄，這一場照樣打得下去。
func _hook_span(key: String, half: float) -> Vector2:
	var value: Variant = pattern.hooks.get(key)
	if value is Array and (value as Array).size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int) and float(value[0]) < float(value[1]):
		return Vector2(float(value[0]) + 0.5, float(value[1]) + 0.5) * TILE
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是由小到大的兩個欄號（目前 %s），改用出場點左右 %d 欄" % [data.id, key, value, int(half)])
	return Vector2(_anchor.x - half * TILE, _anchor.x + half * TILE)


func _hook_number(key: String, fallback: float) -> float:
	var value: Variant = pattern.hooks.get(key)
	if (value is float or value is int) and is_finite(float(value)) and float(value) > 0.0:
		return float(value)
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是大於 0 的數（目前 %s），改用 %.0f" % [data.id, key, value, fallback])
	return fallback


# ---------------------------------------------------------------------------
# 站位與兩段速度
# ---------------------------------------------------------------------------

## 他想站的位置：玩家在守的範圍裡就逼近到出手距離；玩家越過範圍往椅子去，他跟過去；其餘時間回到出場的位置。
func _goal_x(target: Node2D) -> float:
	if target == null:
		return _anchor.x
	var x := target.global_position.x
	if x < _ground.x or x > _limit.y:
		return _anchor.x
	var side := signf(global_position.x - x)
	var stand := x + (side if side != 0.0 else 1.0) * _reach
	if absf(global_position.x - x) <= _reach:
		stand = global_position.x if _path_clear(x) else x  # 中間隔著一階就先跨上去
	return clampf(stand, _ground.x, _limit.y if x > _ground.y else _ground.y)


## 走或跑，中間的速度不停留（每秒 55～75 像素時膝蓋一直彎著，看起來像蹲著走）；階段與難度的倍率都不乘進來。
func _idle_speed(target: Node2D) -> float:
	if not is_on_floor():
		return _air_speed  # 跳起來就跳過去，不在半空中改主意
	_air_speed = 0.0
	var gap := _goal_x(target) - global_position.x
	if absf(gap) <= ARRIVE:
		_running = false
		return 0.0
	var chasing := target != null and target.global_position.x > _ground.y and target.global_position.x <= _limit.y
	if not _running:
		_running = chasing or absf(gap) > _run_from
	if _running:
		facing = int(signf(gap))
	var speed := signf(gap) * (_run if _running else _walk)
	_hop_over(signf(gap))
	return speed


## 他和 x 之間的地面有沒有擋腳的東西（天線座、屋脊；乾踏板可以穿過去）。
func _path_clear(x: float) -> bool:
	_step_ray.from = global_position + Vector2(0.0, -8.0)
	_step_ray.to = Vector2(x, _step_ray.from.y)
	_step_ray.collision_mask = Layers.WORLD
	return get_world_2d().direct_space_state.intersect_ray(_step_ray).is_empty()


## 前面有兩格以內的東西（天線座、屋脊）就跳上去；再高就當成牆。
func _hop_over(direction: float) -> void:
	if not is_on_floor():
		return
	var ahead := global_position.x + direction * (data.body_size.x * 0.5 + HOP_LOOK)
	_step_ray.from = Vector2(ahead, global_position.y - HOP_MAX - 4.0)
	_step_ray.to = Vector2(ahead, global_position.y - 2.0)
	_step_ray.collision_mask = Layers.WORLD
	var hit := get_world_2d().direct_space_state.intersect_ray(_step_ray)
	if hit.is_empty():
		return
	var height := global_position.y - (hit["position"] as Vector2).y
	if height <= HOP_MAX:
		velocity.y = -sqrt(2.0 * _gravity * (height + HOP_CLEARANCE))
		_air_speed = direction * (_run if _running else _walk)


func _idle_tick(delta: float) -> void:
	super._idle_tick(delta)
	_step_left -= absf(velocity.x) * delta
	if _step_left <= 0.0 and is_on_floor() and absf(velocity.x) > 8.0:
		_step_left = data.body_size.x * (1.6 if _running else 1.1)
		Sfx.play(&"rattle", KEYS_STEP_DB, 0.12)


# ---------------------------------------------------------------------------
# 肩撞
# ---------------------------------------------------------------------------

func _is_shove() -> bool:
	return StringName(_move().get("kind", &"")) == &"lunge"


## 玩家要在他管得到的範圍、撞得到的距離裡，中間沒有東西擋腳（撞上屋脊要玩家引他衝過頭）。
func _move_usable(id: StringName) -> bool:
	var target := _target()
	if target == null or not super._move_usable(id):
		return false
	if StringName(pattern.moves[id]["kind"]) != &"lunge":
		return true
	var dx := target.global_position.x - global_position.x
	if not is_on_floor() or absf(dx) > _reach + 10.0 or target.global_position.x < _ground.x - TILE or target.global_position.x > _limit.y:
		return false
	return _path_clear(target.global_position.x)


## 撞到底也不越過護欄。
func _plan_lunge() -> void:
	super._plan_lunge()
	if _lunge_end_x > _limit.y:
		_lunge_end_x = maxf(global_position.x, _limit.y)
		_lunge_crashes = false


func _act_enter() -> void:
	super._act_enter()
	_shove = &"whiff"


## 只有衝出去的這段時間碰到人才算數；平常身體碰到他不受傷。不管從哪一側撞，都把人往門的方向（左邊）推。
func _act_tick(delta: float) -> void:
	if _is_shove() and _shove == &"whiff":
		var size := Vector2(data.body_size.x + 6.0, data.body_size.y * 0.8)
		_shove = _strike_player(_center() + Vector2(facing * 4.0, 0.0), size, int(_param("damage", 1)) + int(current_phase().get("damage_bonus", 0)),
				StringName(str(_params().get("source", "%s_shove" % data.id))), _param("knockback", 220.0))
		if not fsm.is_in(&"act"):
			return  # 完美格擋：已經進入硬直
		if _shove == &"blocked":
			Feel.shake_strength(3.0, 0.15)
			fsm.transition(&"recover")
			return
		if _shove == &"hit":
			Feel.shake_strength(4.0, 0.2)
			_push_to_door()
			_lunge_crashes = false
			var ahead := signf(_lunge_end_x - global_position.x) * minf(absf(_lunge_end_x - global_position.x), _param("follow", 24.0))
			_lunge_end_x = global_position.x + ahead
	super._act_tick(delta)


## 受傷的後退是玩家自己固定的一小段；這一下另外把她往門那邊推（關卡的左邊），她可以用衝刺掙脫。
func _push_to_door() -> void:
	var player := _target() as Player
	var door := get_parent() as Node2D  # 放物件的節點在關卡原點，也就是最左邊
	if player != null and door != null:
		player.begin_pull(door, _param("knockback", 220.0), _param("push_time", 0.25))


## 撞上屋脊：跪下來，桿子歪一邊，胸口的弱點打得到，站起來才收起。
func _yanked_enter() -> void:
	super._yanked_enter()
	if _stagger_pose == &"crash":
		_jingle(KEYS_HIT_DB + 5.0)
		set_tag("kneeling", true)


func _yanked_exit() -> void:
	super._yanked_exit()
	set_tag("kneeling", false)


# ---------------------------------------------------------------------------
# 受擊與外觀
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_keys_rest = maxf(0.0, _keys_rest - delta)
	_fall_speed = velocity.y if not is_on_floor() else 0.0
	super._physics_process(delta)


func _on_damaged(info: DamageInfo) -> void:
	super._on_damaged(info)
	_jingle(KEYS_HIT_DB)


func _jingle(volume_db: float) -> void:
	if _keys_rest > 0.0:
		return
	_keys_rest = KEYS_HIT_REST
	Sfx.play(&"rattle", volume_db, 0.1)


## 破防的後仰有自己的姿勢，進度跟著剩下的停頓時間走。
func _update_rig_action() -> void:
	super._update_rig_action()
	if _flinch_left > 0.0 and pattern.state_poses.has(&"flinch"):
		_rig_input.action = pattern.state_poses[&"flinch"]
		_rig_input.action_t = clampf(1.0 - _flinch_left / maxf(0.01, data.flinch_time), 0.0, 1.0)


func _draw_open_parts() -> void:
	_weak_mark.visible = is_part_open(&"chest")
	if _weak_mark.visible:
		_weak_mark.queue_redraw()


func _draw_weak_mark() -> void:
	var box: Hurtbox = _parts_by_id.get(&"chest")
	if box == null:
		return
	var pulse := 0.5 + 0.5 * sin(_anim_time * 12.0)
	var strength := float(pattern.parts_marker.get(&"chest", 1.0))
	_weak_mark.draw_arc(box.shape_offset(), 6.0 + pulse * 1.5, 0.0, TAU, 24, Color(LightKit.glow(Palette.WARNING, maxf(1.0, 3.0 * strength)), 0.55 + 0.35 * pulse), 1.0)


## 落地時膝蓋吸收多少看掉下來多快。
func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	input.landed = clampf(_fall_speed / 320.0, 0.0, 1.0) if _fall_speed > 60.0 and is_on_floor() else 0.0


## 第一次倒下之後會再站起來（第 6 步）；在那之前倒下就是這一場結束，人留在原地，沒有爆炸。
func _play_death() -> void:
	_weak_mark.visible = false
	EventBus.boss_bar_closed.emit()
