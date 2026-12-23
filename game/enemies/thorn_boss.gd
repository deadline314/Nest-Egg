class_name ThornBoss
extends PatternBoss
## 廣播站屋頂的守衛長棘（NE-560，設計見 design/15-combat-feel/BOSS_THORN.md）。招式、時間與數值在 data/bosses/thorn.json；
## 這裡只有他自己的習慣：站在出場的位置守著身後的椅子，只用走與跑兩段速度，跨得上兩格以內的東西，肩撞把人往門的方向推，
## 每隔一段時間離開中段去線圈塔召雷（場上的圈與燈在 ThornStorm，積水在 ThornWater）；離得遠就甩纜（ThornWhip），貼著他太久就放電（ThornDischarge）；
## 體力剩一半多一點時叫兩名保全從樓梯上來（ThornGuards），只叫一次；
## 玩家過了護欄或退回門外他就停手，斷線箱被打開（ThornDisconnect）這一場就結束。
## 他有兩條命：第一次倒下時椅子讀了母親一次（ThornChair），他自己爬起來；第二條命每次出手前先停下來聽她說話，這時一打就斷；
## 第二次倒下他自己按掉復原，走到椅座邊坐下。

const TILE := 16.0
## 起跳多留的高度，與離東西多遠就起跳（跑步時跳到兩格高要 0.17 秒，太晚跳會先貼到牆上）。
const HOP_CLEARANCE := 5.0
const HOP_LOOK := 24.0
const HOP_MAX := 40.0
## 他重：起跳前沉一下，落地後停一拍才邁步。
const HOP_PREP := 0.16
const LAND_REST := 0.2
## 走到離目的地多近算到了；跑步在這個距離內改成停下來。
const ARRIVE := 6.0
const STORM_ARRIVE := 2.0
## 鑰匙聲：走路每步一點，被打中一聲。
const KEYS_STEP_DB := -24.0
const KEYS_HIT_DB := -13.0
const KEYS_HIT_REST := 0.22
## 沒有招可用、又不能連用同一招時，多等這麼久就放寬。
const REPEAT_AFTER := 1.2
## 護欄外：剛停手的這段時間還在飛的子彈不算她動手；推人回去的速度，與推得到的距離。
const TRUCE_GRACE := 0.6
const PUSH_SPEED := 92.0
const PUSH_NEAR := 34.0
const PUSH_LOSE := 58.0
const STOOD_DOWN := [&"dormant", &"truce", &"released"]
## 倒下、按掉復原的這兩段：打不到他，保全也停手。
const FALLEN := [&"down", &"refuse"]
## 打的時候開著：樓梯間的門與檢修梯都鎖上（PortalData.shut_channel）。
const FIGHT_CHANNEL := &"ch6_roof_fight"
## 怎麼結束寫在這個旗標（空字串＝還沒打完）；存成一筆結果的是檢修梯那一場（tools/story/ch6_roof_story.py，NE-567）。
const END_FLAG := &"ch6_roof_end"
const OUTCOMES := [&"cut_before", &"cut_after", &"refused"]
## 開打前他背對著她說的三句，與按掉復原時那一句。看過就不再說；說話時她走到這麼近，他就直接轉身。
const OPENING := &"ch6_t_roof_open"
const REFUSING := &"ch6_t_roof_refuse"
## 椅子讀了她、他爬起來的時候，凜說的那一句（看過就不再說）；第二條命他停下來等的時候，她的三句回話，一句比一句不認得他。
const RISING := &"ch6_t_roof_rise"
const ANSWERS := ["ch6_t_roof_mother_1", "ch6_t_roof_mother_2", "ch6_t_roof_mother_3"]
## 斷線箱打開、他停手之後，她說的那一句。
const CUT_ANSWER := &"ch6_t_roof_mother_cut"
const OPENING_NEAR := 112.0
const OPENING_MAX := 16.0
const CELLS_TEXT := "母親的記憶"
const CELLS_TRANSLATIONS: Dictionary[String, String] = {"en": "Mother's memory", "ja": "母の記憶"}

## 這一場怎麼結束（cut_before 沒倒下過就斷線、cut_after 倒下過一次才斷線、refused 他自己按掉復原），與母親被讀了幾次。存檔由關卡處理。
signal resolved(outcome: StringName, reads: int)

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
var _hop_prep := 0.0
var _hop_height := 0.0
var _hop_side := 1.0
var _land_rest := 0.0
var _shove: StringName = &""
var _keys_rest := 0.0
var _step_left := 0.0
var _fall_speed := 0.0
## 胸口打得到時的橙光。他身體寬，畫在骨架後面會整個被蓋住，所以另外畫在身體前面。
var _step_ray := PhysicsRayQueryParameters2D.new()
var storm: ThornStorm
var cable: ThornCable
var water: ThornWater
var whip: ThornWhip
var discharge: ThornDischarge
var guards: ThornGuards
var cut_box: ThornDisconnect
var reads := 0
var chair: ThornChair
var _outcome: StringName = &""
## 開打前的話還要說多久（說完、走近或挨打就轉身）。
var _opening_left := 0.0
var _bar_open := false
## 倒下後第幾秒椅子讀母親、第幾秒開始爬起來、站好後看椅子多久；看過一次之後用比較短的第二個數字。
var _read_at := Vector2(2.2, 1.4)
var _rise_at := Vector2(3.4, 1.8)
var _rise_look := Vector2(1.2, 0.4)
var _rise_time := 2.2
var _second_share := 0.6
var _second_walk := 40.0
var _listen := 0.8
## 她開口的那幾次他聽得比較久；兩句回話至少隔這麼久，其餘的等待只有動作。
var _listen_answered := 1.4
var _answer_gap := 6.0
var _answer_rest := 0.0
var _answered := 0
var _listen_for := 0.8
var _listen_poise := 2.0
var _refuse_press := 3.7
var _refuse_time := 5.4
var _seat := 0.0
## 斷線之後站的地方：離檢修梯的門閂兩格多，凜開門時兩個人不會疊在一起。
var _aside := 0.0
var _rising := false
## 倒著的時候斷線箱被打開：等他站起來再結束。
var _cut_late := false
static var _seen_fall := false
## 護欄的位置（0＝沒有護欄，他不會停手）；她在外面動手時，他走過去推她回來。
var _rail := 0.0
## 這個 x 以左是門外的避雨棚，不是戰區。
var _porch := 0.0
var _escorting := false
var _pushing := false
## 該叫人了（換到後段時設定，叫過就清掉）；找不到樓梯或路線時一直是 false。
var _call_due := false
var _guards_ready := false
## 玩家貼著他站了多久。
var _hug := 0.0
## 剛觸電完站起來：先甩纜把距離拉開。
var _after_stagger := false
var _whip_time := 0.0
var _whip_hit := false
## 場地的東西找得到才召雷。
var _storm_ready := false
var _radio_in := 0.0
var _storm_wait := 10.0
var _storm_every := 14.0
var _storm_side := 1
var _storms := 0
var _storm_late := 0.0
var _storm_tiles := Vector2.ZERO
## 召雷時站在線圈塔左邊與右邊各離塔心多遠：左邊不踩上天線座，右邊桿頂不伸到側道底下。
var _stand_off := Vector2(26.0, 22.0)


func _setup_states() -> void:
	super._setup_states()
	Story.scene_finished.connect(_on_story_finished)
	facing = 1  # 開打前背對樓梯間，看著椅子；醒了才轉身
	_ground = _hook_span("ground_tiles", 10.0)
	_limit = _hook_span("limit_tiles", 20.0)
	_walk = _hook_number("walk", _walk)
	_run = _hook_number("run", _run)
	_run_from = _hook_number("run_from", _run_from)
	_reach = _hook_number("reach", _reach)
	_rail = _hook_number("rail", 0.0) * TILE
	_porch = _hook_number("porch", 0.0) * TILE
	fsm.add(&"truce", _truce_tick, _truce_enter, _truce_exit)
	fsm.add(&"released", _released_tick, _released_enter)
	_read_at = _hook_pair("read_at", _read_at)
	_rise_at = _hook_pair("rise_at", _rise_at)
	_rise_look = _hook_pair("rise_look", _rise_look)
	_rise_time = _hook_number("rise_time", _rise_time)
	_second_share = _hook_number("second_share", _second_share)
	_second_walk = _hook_number("second_walk", _second_walk)
	_listen = _hook_number("listen", _listen)
	_listen_poise = _hook_number("listen_poise", _listen_poise)
	_listen_answered = _hook_number("listen_answered", _listen_answered)
	_answer_gap = _hook_number("answer_gap", _answer_gap)
	_refuse_press = _hook_number("refuse_press", _refuse_press)
	_refuse_time = _hook_number("refuse_time", _refuse_time)
	_seat = _hook_number("seat", 0.0) * TILE
	_aside = _hook_number("aside", 0.0) * TILE
	health.floor_health = 1  # 兩條命都是倒下，不是死
	fsm.add(&"down", _down_tick, _down_enter, _fallen_exit)
	fsm.add(&"listen", _listen_tick, _listen_enter)
	fsm.add(&"refuse", _refuse_tick, _refuse_enter, _fallen_exit)
	if _knows_storm():
		_storm_tiles = _hook_span("storm_tiles", 10.0)
		_storm_wait = _hook_number("storm_first", _storm_wait)
		_storm_every = _hook_number("storm_every", _storm_every)
		_stand_off = Vector2(_hook_number("storm_stand_left", _stand_off.x), _hook_number("storm_stand_right", _stand_off.y))


## 資料 hooks 的兩個欄號換成世界座標；缺漏或反了就記錯誤，改用出場點左右 half 欄，這一場照樣打得下去。
func _hook_span(key: String, half: float) -> Vector2:
	var value: Variant = pattern.hooks.get(key)
	if value is Array and (value as Array).size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int) and float(value[0]) < float(value[1]):
		return Vector2(float(value[0]) + 0.5, float(value[1]) + 0.5) * TILE
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是由小到大的兩個欄號（目前 %s），改用出場點左右 %d 欄" % [data.id, key, value, int(half)])
	return Vector2(_anchor.x - half * TILE, _anchor.x + half * TILE)


## 第一次與看過之後的兩個秒數。
func _hook_pair(key: String, fallback: Vector2) -> Vector2:
	var value: Variant = pattern.hooks.get(key)
	if value is Array and (value as Array).size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int) and float(value[0]) > 0.0 and float(value[1]) > 0.0:
		return Vector2(float(value[0]), float(value[1]))
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是兩個大於 0 的數（目前 %s），改用 %s" % [data.id, key, value, fallback])
	return fallback


func _hook_number(key: String, fallback: float) -> float:
	var value: Variant = pattern.hooks.get(key)
	if (value is float or value is int) and is_finite(float(value)) and float(value) > 0.0:
		return float(value)
	push_error("[ThornBoss] data/bosses/%s.json 的 hooks.%s 要是大於 0 的數（目前 %s），改用 %s" % [data.id, key, value, fallback])
	return fallback


# ---------------------------------------------------------------------------
# 站位與兩段速度
# ---------------------------------------------------------------------------

## 他想站的位置：玩家在守的範圍裡就逼近到出手距離；玩家越過範圍往椅子去，他跟過去；其餘時間回到出場的位置。
func _goal_x(target: Node2D) -> float:
	if _outcome == &"refused" and _seat > 0.0:
		return _seat
	if _standing_by():
		if _escorting and target != null:
			return target.global_position.x + PUSH_NEAR * 0.65
		if _on_porch():
			return _anchor.x
		return _aside if fsm.is_in(&"released") and _aside > 0.0 else _limit.y
	if target == null:
		return _anchor.x
	if storm_due():
		return _storm_stand(target)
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
	if _hop_prep > 0.0 or _land_rest > 0.0:
		return 0.0
	var gap := _goal_x(target) - global_position.x
	if absf(gap) <= (STORM_ARRIVE if storm_due() or _outcome == &"refused" else ARRIVE):
		_running = false
		return 0.0
	var chasing := not _standing_by() and target != null and target.global_position.x > _ground.y and target.global_position.x <= _limit.y
	if not _running:
		_running = chasing or (absf(gap) > _run_from and _outcome != &"refused")
	if _running:
		facing = int(signf(gap))
	if _hop_over(signf(gap)):
		return 0.0
	return signf(gap) * (_run if _running else _walk)


## 他和 x 之間的地面有沒有擋腳的東西（天線座、屋脊；乾踏板可以穿過去）。
func _path_clear(x: float) -> bool:
	_step_ray.from = global_position + Vector2(0.0, -8.0)
	_step_ray.to = Vector2(x, _step_ray.from.y)
	_step_ray.collision_mask = Layers.WORLD
	return get_world_2d().direct_space_state.intersect_ray(_step_ray).is_empty()


## 前面有兩格以內的東西（天線座、屋脊）就沉一下準備跳；再高就當成牆。跳的高度只夠翻過去。
func _hop_over(direction: float) -> bool:
	var ahead := global_position.x + direction * (data.body_size.x * 0.5 + HOP_LOOK)
	_step_ray.from = Vector2(ahead, global_position.y - HOP_MAX - 4.0)
	_step_ray.to = Vector2(ahead, global_position.y - 2.0)
	_step_ray.collision_mask = Layers.WORLD
	var hit := get_world_2d().direct_space_state.intersect_ray(_step_ray)
	if hit.is_empty():
		return false
	var height := global_position.y - (hit["position"] as Vector2).y
	if height > HOP_MAX:
		return false
	_hop_height = height
	_hop_prep = HOP_PREP
	_hop_side = direction
	return true


func _tick_hop(delta: float) -> void:
	_land_rest = maxf(0.0, _land_rest - delta)
	if _hop_prep <= 0.0:
		return
	_hop_prep -= delta
	if _hop_prep <= 0.0 and is_on_floor():
		velocity.y = -sqrt(2.0 * _gravity * (_hop_height + HOP_CLEARANCE))
		_air_speed = _hop_side * (_run if _running else _walk)
		velocity.x = _air_speed
		_jingle(KEYS_HIT_DB - 4.0)


func _idle_tick(delta: float) -> void:
	super._idle_tick(delta)
	if not fsm.is_in(&"idle"):
		return
	_tick_hop(delta)
	_tick_storm_late(delta)
	_tick_steps(delta)


func _tick_steps(delta: float) -> void:
	_step_left -= absf(velocity.x) * delta
	if _step_left <= 0.0 and is_on_floor() and absf(velocity.x) > 8.0:
		_step_left = data.body_size.x * (1.6 if _running else 1.1)
		if _has_keys():
			Sfx.play(&"rattle", KEYS_STEP_DB, 0.12)


# ---------------------------------------------------------------------------
# 肩撞
# ---------------------------------------------------------------------------

func _is_shove() -> bool:
	return StringName(_move().get("kind", &"")) == &"lunge"


## 玩家要在他管得到的範圍、撞得到的距離裡，中間沒有東西擋腳（撞上屋脊要玩家引他衝過頭）。
func _move_usable(id: StringName) -> bool:
	var target := _target()
	if target == null or _hop_prep > 0.0 or _land_rest > 0.0 or not super._move_usable(id):
		return false
	if StringName(pattern.moves[id]["kind"]) != &"lunge":
		return true
	if storm_due():
		return false  # 決定要召雷就先走到線圈塔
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


## 撞上屋脊或被自己召的雷電到：跪下來，桿子歪一邊，胸口的弱點打得到，站起來才收起。
func _yanked_enter() -> void:
	super._yanked_enter()
	if _stagger_pose == &"crash" or _stagger_pose == &"shock":
		_jingle(KEYS_HIT_DB + 5.0)
		set_tag("kneeling", true)


func _yanked_exit() -> void:
	super._yanked_exit()
	set_tag("kneeling", false)


# ---------------------------------------------------------------------------
# 召雷
# ---------------------------------------------------------------------------

func _implements_kind(kind: StringName) -> bool:
	return kind in [&"storm", &"whip", &"discharge", &"guards"]


## 開打前先背對著她把話說完；打完才讀檔回來的，直接是戰後的樣子。
func _dormant_tick(delta: float) -> void:
	if cable == null:
		_set_the_roof()
		_stay_after_fight()
		if _outcome != &"":
			return
	velocity.x = 0.0
	if _opening_left > 0.0:
		_opening_left -= delta
		if _opening_left <= 0.0 or absf(_target().global_position.x - global_position.x) < OPENING_NEAR:
			_opening_left = 0.0
			_meet()
		return
	if not _can_see_target(pattern.wake_range, 140.0):
		return
	if Story.play(OPENING):
		_opening_left = OPENING_MAX
		EventBus.mechanism_toggled.emit(FIGHT_CHANNEL, true)
	else:
		_meet()


func _on_story_finished(scene_id: StringName) -> void:
	if scene_id == OPENING and _opening_left > 0.0:
		_opening_left = 0.001


func _stay_after_fight() -> void:
	var end := StringName(str(GameState.get_flag(END_FLAG, "")))
	if end == &"":
		return
	if end not in OUTCOMES:
		push_warning("[ThornBoss] 旗標 %s 的「%s」不是他結束的方式，這一場重新打" % [END_FLAG, end])
		return
	_outcome = end
	reads = 0 if end == &"cut_before" else 1
	chair.lit = ThornChair.LAMPS - reads
	chair.queue_redraw()
	cut_box.close()
	fsm.transition(&"released")
	global_position.x = _goal_x(null)


func _wake() -> void:
	if not _awake and cable == null:
		_set_the_roof()
	if not _awake:
		EventBus.mechanism_toggled.emit(FIGHT_CHANNEL, true)
	super._wake()


## 存檔接回來的這一場從頭打：第幾條命、燈與鑰匙都沒有存，只接回體力會對不上；上一場叫來的保全也不留。
func restore_lost_health(_lost: int) -> void:
	_send_old_guards_home.call_deferred()  # 存檔裡的保全排在他後面才放回場上


func _send_old_guards_home() -> void:
	for node in get_parent().get_children():
		if node is Enemy and data.summon != null and node.data == data.summon:
			node.queue_free()


## 他用得到的東西一次放好，之後戰鬥中不再建立節點。
func _set_the_roof() -> void:
	cable = ThornCable.new()
	add_child(cable)
	cable.setup(self, pattern.hooks)
	discharge = ThornDischarge.new()
	add_child(discharge)
	discharge.setup(self)
	whip = ThornWhip.new()
	add_child(whip)
	whip.setup(self, cable)
	if _move_of(&"guards") != &"":
		guards = ThornGuards.new()
		add_child(guards)
		_guards_ready = guards.setup(self, pattern.hooks, _anchor.y)
	chair = ThornChair.new()
	add_child(chair)
	chair.setup(data.id, pattern.hooks)
	cut_box = ThornDisconnect.new()
	add_child(cut_box)
	cut_box.setup(self, pattern.hooks)
	cut_box.opened.connect(_on_cut)
	if not _knows_storm():
		return
	storm = ThornStorm.new()
	add_child(storm)
	_storm_ready = storm.setup(self, cable, pattern.hooks)
	storm.struck.connect(_on_bolt)
	storm.main_struck.connect(_on_main_bolt)
	water = ThornWater.new()
	add_child(water)
	if _storm_ready:
		water.setup(self, pattern.hooks, _anchor.y)


func _knows_storm() -> bool:
	return _move_of(&"storm") != &""


## 這一種招式的 id；資料裡沒有就是空的。
func _move_of(kind: StringName) -> StringName:
	for id: StringName in pattern.moves:
		if StringName(pattern.moves[id]["kind"]) == kind:
			return id
	return &""


func _in_storm() -> bool:
	return StringName(_move().get("kind", &"")) == &"storm" and (fsm.is_in(&"windup") or fsm.is_in(&"act"))


## 該召雷了：間隔到了，而且玩家在離椅子夠遠的這一側（過了 storm_tiles 的右界他不離開椅子）。
func storm_due() -> bool:
	if not _storm_ready or _storm_wait > 0.0:
		return false
	var target := _target()
	return target != null and target.global_position.x >= _storm_tiles.x and target.global_position.x <= _storm_tiles.y


## 站在線圈塔的哪一邊：平常站在塔和玩家之間，夾子拋到另一側，玩家得越過他；第一次反過來，夾子夾在玩家那一側，讓玩家先看懂。
## 玩家在塔附近來回時不跟著換邊。
func _storm_stand(target: Node2D) -> float:
	var offset := target.global_position.x - storm.coil_x()
	if absf(offset) > 24.0 and _storm_late < 2.5:
		_storm_side = int(signf(offset)) * (-1 if _storms == 0 else 1)
	return storm.coil_x() + (_stand_off.y if _storm_side > 0 else -_stand_off.x)


## 該召雷卻一直走不到線圈塔：這次不召，不讓他卡在路上。
func _tick_storm_late(delta: float) -> void:
	_storm_late = _storm_late + delta if storm_due() else 0.0
	if _storm_late > 8.0:
		push_warning("[ThornBoss] 8 秒走不到線圈塔（人在 %s），這次不召雷" % global_position)
		_storm_late = 0.0
		_storm_wait = 6.0


func _custom_move_usable(id: StringName, kind: StringName) -> bool:
	var target := _target()
	match kind:
		&"guards":
			return _call_due and is_on_floor()
		&"whip":
			return target != null and not storm_due() and _whip_reaches(target, pattern.moves[id]["params"])
		&"discharge":
			# 該召雷了就先召雷，貼著他的人在召雷途中照樣會被電開；不然玩家一直貼著，雷就永遠召不出來。
			return is_on_floor() and not storm_due() and _hug >= float((pattern.moves[id]["params"] as Dictionary).get("hold", 1.2))
	return target != null and storm_due() and is_on_floor() and absf(_storm_stand(target) - global_position.x) <= STORM_ARRIVE + 1.0


func _custom_windup_enter(kind: StringName) -> void:
	_running = false
	if kind == &"whip":
		whip.begin(_param("radius", 18.0), _param("reach", 230.0))
		return
	if kind == &"discharge":
		discharge.begin(telegraph_seconds(_move_id), _param("radius", 52.0))
		return
	if kind == &"guards":
		facing = 1 if guards.global_position.x >= global_position.x else -1  # 轉頭看樓梯口，背對玩家
		guards.light_up()
		_radio_in = 0.4
		return
	_storm_late = 0.0
	facing = -_storm_side
	storm.begin(-_storm_side)


func _custom_windup_tick(kind: StringName, delta: float) -> void:
	if kind == &"whip":
		whip.spin(_windup_progress(), _target())
		if not whip.locked:
			facing = 1 if whip.mark.x >= global_position.x else -1
		return
	if kind == &"discharge":
		if discharge.advance(delta):
			_discharge_strike()
			fsm.transition(&"act")
		return
	if kind == &"guards":
		if _radio_in > 0.0 and _windup_progress() >= _radio_in:
			_radio_in = 0.0
			Sfx.play(&"ch2_radio_static", -3.0, 0.0, 1, 1.15)
		return
	facing = -_storm_side
	storm.throw_progress(_windup_progress())


func _windup_progress() -> float:
	return clampf(1.0 - _telegraph_left / maxf(0.01, telegraph_seconds(_move_id)), 0.0, 1.0)


## 圈的間隔與引信跟著同一個難度倍率。
func _custom_act_enter(kind: StringName) -> void:
	if kind == &"whip":
		_whip_time = 0.0
		_whip_hit = false
		whip.release()
		return
	if kind == &"discharge":
		if discharge.is_warning():  # 預兆的計時先到：在這一格放掉
			discharge.advance(10.0)
			_discharge_strike()
		return
	if kind == &"guards":
		_call_due = false
		guards.send(_param("gap", 1.4))
		return
	storm.throw_progress(1.0)
	var ease_factor := telegraph_seconds(_move_id) / maxf(0.01, float(_move()["telegraph"]))
	var target := _target()
	storm.call_down(target.global_position if target != null else global_position, int(_param("rings_late", 5) if phase > 0 or reads > 0 else _param("rings", 3)), _param("spacing", 40.0),
			_param("radius", 20.0), _param("ring_gap", 0.4) * ease_factor, _param("fuse", 1.2) * ease_factor)


func _custom_act_tick(kind: StringName, delta: float) -> void:
	velocity.x = 0.0
	match kind:
		&"whip":
			_whip_tick(delta)
		&"discharge", &"guards":
			if fsm.time_in_state >= 0.12:
				fsm.transition(&"recover")
		_:
			_shock_the_hugger(delta)
			storm.advance(delta)


# ---------------------------------------------------------------------------
# 甩纜
# ---------------------------------------------------------------------------

## 中遠距離才甩；護欄外的人不管，側道上的人打得到。
func _whip_reaches(target: Node2D, params: Dictionary) -> bool:
	var dx := absf(target.global_position.x - global_position.x)
	return is_on_floor() and dx >= float(params.get("near", 56.0)) and dx <= float(params.get("reach", 230.0)) \
			and target.global_position.x <= _limit.y and absf(target.global_position.y - global_position.y) <= 100.0


## 甩纜與肩撞都不越過護欄。
func far_limit() -> float:
	return _limit.y


## 飛過去、落地打一下，躺在地上的線帶電一小段時間（跳過去就沒事），再拖回來。
func _whip_tick(delta: float) -> void:
	_whip_time += delta
	if cable.state == ThornCable.State.FLYING:
		cable.fly(_whip_time / ThornWhip.FLIGHT)
		if _whip_time < ThornWhip.FLIGHT:
			return
		whip.land()
		_whip_strike(Rect2(whip.mark - Vector2(_param("radius", 18.0), 26.0), Vector2(_param("radius", 18.0) * 2.0, 28.0)), 120.0)
		return
	if _whip_time >= ThornWhip.FLIGHT + _param("live", 0.5):
		whip.finish()
		fsm.transition(&"recover")
		return
	_whip_strike(cable.ground_run(), 60.0)


func _whip_strike(area: Rect2, knock: float) -> void:
	if _whip_hit:
		return  # 一次甩纜最多打中一下
	_whip_hit = _strike_player(area.get_center(), area.size, int(_param("damage", 1)), StringName(str(_params().get("source", "thorn_whip"))), knock, true) == &"hit"


# ---------------------------------------------------------------------------
# 放電
# ---------------------------------------------------------------------------

func _tick_hug(delta: float) -> void:
	var target := _target()
	var id := _move_of(&"discharge")
	if target == null or id == &"" or not _awake or fsm.is_in(&"yanked") or fsm.is_in(&"intro") or discharge.is_warning():
		_hug = 0.0
		return
	var near := float((pattern.moves[id]["params"] as Dictionary).get("near", 44.0))
	var away := target.global_position - global_position
	_hug = _hug + delta if absf(away.x) <= near and absf(away.y) <= 56.0 else 0.0


## 召雷時他舉著手不能換招，但貼著他太久照樣放電。
func _shock_the_hugger(delta: float) -> void:
	if discharge.is_warning():
		if discharge.advance(delta):
			_discharge_strike()
		return
	var id := _move_of(&"discharge")
	if id == &"":
		return
	var seconds := telegraph_seconds(id)
	if _hug >= float((pattern.moves[id]["params"] as Dictionary).get("hold", 1.2)) and storm.main_in() > seconds + 0.15:
		discharge.begin(seconds, float((pattern.moves[id]["params"] as Dictionary).get("radius", 52.0)))


func _discharge_strike() -> void:
	_hug = 0.0
	var params: Dictionary = pattern.moves[_move_of(&"discharge")]["params"]
	var radius := float(params.get("radius", 52.0))
	_strike_player(global_position + Vector2(0.0, -radius * 0.6), Vector2(radius * 2.0 - 8.0, radius * 1.2), int(params.get("damage", 1)),
			StringName(str(params.get("source", "thorn_discharge"))), float(params.get("knockback", 240.0)), true)


func body_center() -> Vector2:
	return _center()


# ---------------------------------------------------------------------------
# 叫人上樓
# ---------------------------------------------------------------------------

## 換到後段：下一招就是叫人。不停下來演換階段，他一直在打。
func _on_phase_event(event: StringName) -> bool:
	if event != &"call_guards":
		return false
	_call_due = _guards_ready
	return true


func _phase_burst() -> void:
	pass  # 他沒有零件爆開；換段看得出來的是叫人


## 樓梯上來一名保全（ThornGuards 排時間）。
func add_guard(route: Array[Dictionary]) -> void:
	if _dying:
		return
	var guard := _make_summon(route[0]["to"])
	if guard != null and guard.has_method(&"enter_by"):
		guard.call(&"enter_by", route)


## 到場的保全知道玩家在哪：走到離她 stand_off 的地方開槍，不會自己走開。
func point_guards(stand_off: float, seconds: float) -> void:
	var target := _target()
	if _summons.is_empty() or target == null or _dying:
		return
	var calm := _standing_by() or fsm.current in FALLEN
	for ref in _summons:
		var guard := ref.get_ref() as Enemy
		if guard == null or not guard.is_inside_tree() or guard.call(&"is_entering"):
			continue
		guard.call(&"stand_down", calm)
		if calm:
			if _outcome != &"" and not _on_screen(guard.global_position):
				guard.queue_free()  # 事情結束了，他們自己下樓
			continue
		var side := signf(guard.global_position.x - target.global_position.x)
		guard.raise_alert(target.global_position + Vector2(side * stand_off, 0.0), seconds)


# ---------------------------------------------------------------------------
# 護欄外停手、斷線
# ---------------------------------------------------------------------------

func truce_states() -> Array:
	return STOOD_DOWN


func is_fighting() -> bool:
	return _awake and not _dying and _outcome == &"" and not fsm.is_in(&"refuse")


func _standing_by() -> bool:
	return fsm.is_in(&"truce") or fsm.is_in(&"released")


func _past_rail() -> bool:
	var target := _target()
	return _rail > 0.0 and target != null and target.global_position.x > _rail


func _on_porch() -> bool:
	var target := _target()
	return target != null and target.global_position.x < _porch


## 血條只在真的打起來時亮著：她還在門廊、或退回門廊，就不顯示。
func _show_boss_bar(_display_name: String) -> void:
	_keep_bar()


func _keep_bar() -> void:
	var due := _awake and not _dying and _outcome == &"" and not (_on_porch() and (fsm.is_in(&"truce") or fsm.is_in(&"intro") or not _bar_open))
	if due == _bar_open:
		return
	_bar_open = due
	if not due:
		EventBus.boss_bar_closed.emit()
		return
	super._show_boss_bar(pattern.bar_name_for(Story.language, data.display_name_for(Story.language)))
	if reads > 0:
		_show_cells(reads)


## 手上的招做完才停手；往椅子那邊去時召雷不做完，圈直接收掉。退回門外也停手，兩邊都打不到對方。
func _check_rail() -> void:
	if not _awake or _dying:
		return
	var between := fsm.is_in(&"idle") or fsm.is_in(&"listen")
	if (_past_rail() and (between or _in_storm())) or (_on_porch() and between):
		fsm.transition(&"truce")


func _truce_enter() -> void:
	_running = false
	_escorting = false
	_pushing = false
	health.floor_health = health.current  # 爆炸擋不住，但也傷不了他
	hurtbox.presents_own_guard_feedback = true
	point_guards(0.0, 0.0)


func _truce_exit() -> void:
	health.floor_health = 1
	hurtbox.presents_own_guard_feedback = false
	_escorting = false
	_pushing = false


## 站在護欄邊看著椅子。她在外面動手，他就走到她另一側，把人推回護欄裡面再繼續打。
func _truce_tick(delta: float) -> void:
	var target := _target() as Player
	if target == null or (target.global_position.x < _rail - TILE and target.global_position.x > _porch + TILE):
		fsm.transition(&"idle")
		return
	var ahead := global_position.x - target.global_position.x
	_pushing = _escorting and is_on_floor() and ahead > 2.0 and ahead < (PUSH_LOSE if _pushing else PUSH_NEAR) and absf(target.global_position.y - global_position.y) < 40.0
	if not _pushing:
		_stand_by(delta)
		return
	facing = -1
	velocity.x = move_toward(velocity.x, -PUSH_SPEED - (ahead - 19.0) * 4.0, IDLE_ACCEL * delta)  # 手搆得到她的肩
	_tick_steps(delta)
	target.begin_pull(get_parent() as Node2D, PUSH_SPEED, 0.1)
	if target.is_on_wall() and target.is_on_floor():
		target.velocity.y = -sqrt(2.0 * _gravity * (TILE + HOP_CLEARANCE))  # 椅子的底座高一階，扶她跨過去


func _stand_by(delta: float) -> void:
	var speed := _idle_speed(_target())
	velocity.x = move_toward(velocity.x, speed, IDLE_ACCEL * delta)
	_tick_hop(delta)  # 起跳要排在站位後面，不然這一格的速度會被蓋掉
	_tick_steps(delta)
	facing = 1 if absf(speed) < 1.0 else int(signf(speed))


func _guard(info: DamageInfo) -> Hurtbox.Guard:
	if not fsm.is_in(&"truce"):
		return super._guard(info)
	_escorting = not _on_porch() and (_escorting or fsm.time_in_state > TRUCE_GRACE)
	return Hurtbox.Guard.BLOCK


func _on_blocked(info: DamageInfo) -> void:
	if not fsm.is_in(&"truce"):
		super._on_blocked(info)


## 斷線箱開了：他的復原連線斷了，這一場到此為止。
func _on_cut() -> void:
	if fsm.is_in(&"down"):
		_cut_late = true
	elif is_fighting():
		_end_fight(&"cut_after" if reads > 0 else &"cut_before")


func _end_fight(outcome: StringName) -> void:
	_outcome = outcome
	fsm.transition(&"released")
	_report()
	Story.drop_bubbles(ANSWERS)
	chair.say(CUT_ANSWER)


func _report() -> void:
	GameState.set_flag(END_FLAG, String(_outcome))
	resolved.emit(_outcome, reads)


func _released_enter() -> void:
	_put_away()
	hurtbox.enabled = false
	_refresh_parts()
	AttackTokens.enemy_release(self)
	point_guards(0.0, 0.0)
	_keep_bar()
	EventBus.mechanism_toggled.emit(FIGHT_CHANNEL, false)


func _released_tick(delta: float) -> void:
	_stand_by(delta)
	if _is_seated():
		facing = -1  # 背對椅子坐下，面向屋頂


func _is_seated() -> bool:
	return _outcome == &"refused" and _seat > 0.0 and is_on_floor() and absf(global_position.x - _seat) <= STORM_ARRIVE


# ---------------------------------------------------------------------------
# 兩條命
# ---------------------------------------------------------------------------

func _on_health_changed(current: int, maximum: int) -> void:
	super._on_health_changed(current, maximum)
	if is_fighting() and current <= 1 and not _standing_by() and not fsm.is_in(&"down"):
		fsm.transition(&"refuse" if reads > 0 else &"down")


## 手上的事全部停掉：打不到他，雷、線、電都收掉（_physics_process 看到不在出招就收），保全停手。
func _fall() -> void:
	velocity.x = 0.0
	_running = false
	_call_due = false
	_queued_stagger = 0.0
	_stun_left = 0.0
	_flinch_left = 0.0
	hurtbox.enabled = false
	_refresh_parts()
	AttackTokens.enemy_release(self)
	point_guards(0.0, 0.0)
	EventBus.boss_health_changed.emit(0, health.max_health)
	Feel.play(&"boss_phase_shift")


func _fallen_exit() -> void:
	hurtbox.enabled = true
	_parts_key = ""  # 下一格重新決定哪些部位打得到


func _refresh_parts() -> void:
	super._refresh_parts()
	if fsm.current in FALLEN or fsm.is_in(&"released"):
		for part in hurtbox.parts:
			part.enabled = false


func _down_enter() -> void:
	_rising = false
	_cut_late = false
	_fall()
	CharacterSounds.play(data.id, &"death")
	_drop_keys()


## 往前趴下；椅子讀了母親一次；他撐著地爬起來，轉頭看椅子，再繼續打。
func _down_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	var t := fsm.time_in_state
	if reads == 0 and t >= _first_or_again(_read_at):
		_read_mother()
	if not _rising:
		if t >= _first_or_again(_rise_at):
			_rising = true
			_walk = _second_walk
			use_phase_set("second", false)
			health.current = clampi(roundi(health.max_health * _second_share), 2, health.max_health)
			EventBus.boss_health_changed.emit(health.current, health.max_health)
		return
	if _rise_left() > 0.0:
		return
	facing = 1
	if _rise_left() > -_first_or_again(_rise_look):
		return
	_seen_fall = true
	if _cut_late:
		_end_fight(&"cut_after")
	else:
		fsm.transition(&"idle")


func _first_or_again(seconds: Vector2) -> float:
	return seconds.y if _seen_fall else seconds.x


func _rise_left() -> float:
	return _first_or_again(_rise_at) + _rise_time - fsm.time_in_state


func _show_cells(read: int) -> void:
	EventBus.boss_cells_changed.emit(ThornChair.LAMPS - read, ThornChair.LAMPS, StoryLocale.optional_text(CELLS_TRANSLATIONS, Story.language, CELLS_TEXT))


func _read_mother() -> void:
	_show_cells(0)
	reads = 1
	chair.read_once()
	_show_cells(reads)
	Story.play(RISING)
	var level := _level()
	if level != null and level.strike_lightning():
		Sfx.play(&"thunder_near", -5.0, 0.04, 2)


## 第二條命每次出手前：手停在半空，轉向椅子，等母親說話。
func _start_move() -> void:
	if reads > 0:
		fsm.transition(&"listen")
	else:
		super._start_move()


func _listen_enter() -> void:
	_running = false
	_poise_load = 0.0
	_storm_late = 0.0
	facing = 1
	_listen_for = _listen
	if _answered < ANSWERS.size() and _answer_rest <= 0.0 and chair.say(StringName(str(ANSWERS[_answered]))):
		_answered += 1
		_answer_rest = _answer_gap
		_listen_for = _listen_answered


func _listen_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	if fsm.time_in_state < _listen_for:
		return
	# 聽的時候玩家可能走開了：原本那一招用不上就換一招
	if not _move_usable(_move_id):
		_move_id = choose_move()
	fsm.transition(&"windup" if _move_id != &"" else &"idle")


## 聽的時候沒有防備：一兩下就打斷，這次不出手。
func _resolve_hit_tier(info: DamageInfo) -> HitTier:
	if not fsm.is_in(&"listen"):
		return super._resolve_hit_tier(info)
	_poise_load += info.get_impact()
	return HitTier.FLINCH if _poise_load >= _listen_poise else HitTier.LIGHT


func _refuse_enter() -> void:
	_fall()
	Sfx.play(&"land_wet", -6.0, 0.05, 0, 0.85)
	cut_box.close()
	Story.drop_bubbles(ANSWERS)
	Story.play(REFUSING)


## 單膝跪著看椅子，自己按掉復原，站起來。
func _refuse_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	facing = 1
	if _outcome == &"" and fsm.time_in_state >= _refuse_press:
		_outcome = &"refused"
		Sfx.play(&"switch", -2.0, 0.0, 1, 0.85)
		_keep_bar()
		_report()
	if fsm.time_in_state >= _refuse_time:
		fsm.transition(&"released")


func _on_screen(point: Vector2) -> bool:
	return get_viewport().get_visible_rect().grow(40.0).has_point(get_viewport().get_canvas_transform() * point)


func dropped_keys() -> Vector2:
	return storm.keys_on_ground() if storm != null else Vector2.INF


func take_keys() -> void:
	storm.keys_taken = true
	storm.queue_redraw()


func spawn_floor() -> float:
	return _anchor.y


## 落雷打在圈裡，從圈的地面一直到天上都算；格擋擋不住。站在圈裡的保全一樣被打到。
func _on_bolt(point: Vector2) -> void:
	var height := ThornStorm.SKY
	var size := Vector2(_param("radius", 20.0) * 2.0 - 6.0, height)
	var source := StringName(str(_params().get("source", "thorn_bolt")))
	_strike_player(point + Vector2(0.0, -height * 0.5), size, int(_param("damage", 2)), source, 90.0, true)
	var column := Rect2(point - Vector2(size.x * 0.5, height), size)
	for ref in _summons:
		var guard := ref.get_ref() as Enemy
		if guard != null and not guard.is_dying() and guard.hurtbox.enabled and column.intersects(Rect2(guard.global_position - Vector2(guard.data.body_size.x * 0.5, guard.data.body_size.y), guard.data.body_size)):
			var info := DamageInfo.create(int(_param("guard_damage", 4)), Combat.Team.PLAYER, source)
			info.bypass_guard = true
			info.origin = point + Vector2(0.0, -height)
			guard.hurtbox.receive(info)


## 主雷：夾子還在，電從銅纜進了屋頂，他收纜；夾子掉了，電出不去，留在他身上。
func _on_main_bolt(grounded: bool) -> void:
	_storms += 1
	_storm_wait = _storm_every
	if grounded:
		Sfx.play(&"thunder_near", -7.0, 0.04, 2)
		water.ground(cable.at, 0.2)  # 電沿著銅纜跑 0.2 秒，從夾子進屋頂
		storm.finish(0.35)
		fsm.transition(&"recover")
		return
	# 整個屋頂亮一下只留給第一次觸電
	var level := _level()
	if storm.keys_at != Vector2.INF or level == null or not level.strike_lightning():
		Sfx.play(&"thunder_near", -4.0, 0.04, 2)
	_shocked()


func _shocked() -> void:
	storm.finish()
	_after_stagger = true
	Fx.arc(mast_tip(), global_position + Vector2(facing * 3.0, -2.0), ThornStorm.BOLT_COLOR, 0.3, 1.8, 0.12, 0)
	Fx.smoke(hand_point(), 3, 4.0, 0.8, 8.0)
	_drop_keys()
	var info := DamageInfo.create(maxi(1, roundi(health.max_health * _param("shock_share", 0.1))), Combat.Team.PLAYER, &"thorn_own_bolt")
	info.bypass_guard = true
	info.origin = mast_tip()
	hurtbox.receive(info)
	if not _dying and not fsm.current in FALLEN:
		_queue_stagger(_param("shock_stagger", 2.2), &"shock")


## 第一次觸電時腰上的鑰匙掉到地上，之後走路就沒有鑰匙聲。
func _drop_keys() -> void:
	if storm == null or storm.keys_at != Vector2.INF:
		return
	var waist := anchor_node(&"keys")
	storm.drop_keys(waist.global_position if waist != null else _center())
	var part := rig.contact_part(&"keys") if rig != null else null
	if part != null:
		part.visible = false


func _has_keys() -> bool:
	return storm == null or storm.keys_at == Vector2.INF


func _level() -> Level:
	var node := get_parent()
	while node != null and not node is Level:
		node = node.get_parent()
	return node as Level


## 桿頂、手與桿尾的位置；外觀讀不到時用身體上的大概位置。
func mast_tip() -> Vector2:
	var bone := anchor_node(&"mast_top")
	return bone.to_global(Vector2(0.0, -1.0)) if bone != null else global_position + Vector2(-facing * 10.0, -data.body_size.y - 10.0)


func hand_point() -> Vector2:
	var bone := anchor_node(&"hand_front")
	return bone.to_global(Vector2(0.0, 3.0)) if bone != null else _center()


func cable_root() -> Vector2:
	var bone := anchor_node(&"cable")
	return bone.to_global(Vector2(0.0, 8.0)) if bone != null else _center()


## 預兆照進度走；舉起手之後在最後兩個關鍵姿勢之間來回，看得出一直在用力撐。
func _storm_pose_t() -> float:
	if fsm.is_in(&"windup"):
		return _windup_progress()
	var t := fsm.time_in_state / 0.6
	return t if t < 0.6 else 0.8 - 0.2 * cos((t - 0.6) * 0.6 * TAU * 2.2)


# ---------------------------------------------------------------------------
# 受擊與外觀
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_keys_rest = maxf(0.0, _keys_rest - delta)
	_answer_rest = maxf(0.0, _answer_rest - delta)
	_fall_speed = velocity.y if not is_on_floor() else 0.0
	super._physics_process(delta)
	_check_rail()
	_keep_bar()
	if _fall_speed > 60.0 and is_on_floor():
		_landed()
	if not fsm.is_in(&"idle") and not _standing_by():
		_hop_prep = 0.0
	if storm != null and storm.is_calling() and not _in_storm():
		storm.finish()  # 倒下、被打斷：燈亮回來，圈與夾子收掉
	if cable != null:
		_clear_loose_ends(delta)
	if _awake and not _in_storm():
		_storm_wait = maxf(0.0, _storm_wait - delta)


## 招式中途離開（倒下、被打斷）時，甩到一半的線與放到一半的電都收掉。
func _clear_loose_ends(delta: float) -> void:
	var kind := StringName(_move().get("kind", &"")) if fsm.is_in(&"windup") or fsm.is_in(&"act") else &""
	if kind != &"whip" and (whip.is_showing() or cable.state == ThornCable.State.SPINNING or cable.state == ThornCable.State.LYING):
		whip.finish()
	if kind != &"discharge" and kind != &"storm":
		discharge.cancel()
	_tick_hug(delta)


## 貼著他太久先放電；剛觸電完先甩纜。
func habit_bands() -> PackedStringArray:
	var bands := super.habit_bands()
	if _after_stagger:
		bands.insert(0, "after_stagger")
	bands.insert(0, "hugged")
	return bands


func choose_move() -> StringName:
	var call_id := _move_of(&"guards")
	if _call_due and call_id != &"" and _move_usable(call_id):
		return call_id  # 叫人排在所有招式前面，包括輪到的召雷
	var choice := super.choose_move()
	if choice != &"":
		_after_stagger = false
	elif fsm.time_in_state > idle_cooldown() + REPEAT_AFTER:
		_last_move = &""  # 剛用過的那一招是唯一用得上的：等一拍還是用
	return choice


func _on_damaged(info: DamageInfo) -> void:
	super._on_damaged(info)
	_escorting = _escorting or fsm.is_in(&"truce")
	if fsm.is_in(&"listen") and _flinch_left > 0.0:
		fsm.transition(&"idle")
	_jingle(KEYS_HIT_DB)


## 落地：鑰匙一聲、腳邊幾滴水、停一拍才邁步。
func _landed() -> void:
	_land_rest = LAND_REST
	_jingle(KEYS_HIT_DB + 1.0)
	Sfx.play(&"land_wet", -3.0, 0.05, 0, 0.8)
	for side: float in [-1.0, 1.0]:
		Fx.splash(global_position + Vector2(side * 7.0, -1.0))
	Feel.shake_strength(1.0, 0.08, Vector2.DOWN)


func _jingle(volume_db: float) -> void:
	if _keys_rest > 0.0 or not _has_keys():
		return
	_keys_rest = KEYS_HIT_REST
	Sfx.play(&"rattle", volume_db, 0.1)


## 破防的後仰有自己的姿勢，進度跟著剩下的停頓時間走。
func _update_rig_action() -> void:
	super._update_rig_action()
	if entrance != null and entrance.playing and entrance.pose() != &"":
		return
	if _flinch_left > 0.0 and pattern.state_poses.has(&"flinch"):
		_rig_input.action = pattern.state_poses[&"flinch"]
		_rig_input.action_t = clampf(1.0 - _flinch_left / maxf(0.01, data.flinch_time), 0.0, 1.0)
	elif _hop_prep > 0.0 and pattern.state_poses.has(&"hop_ready"):
		_rig_input.action = pattern.state_poses[&"hop_ready"]
		_rig_input.action_t = 1.0 - _hop_prep / HOP_PREP
	elif _pushing and pattern.state_poses.has(&"push"):
		_rig_input.action = pattern.state_poses[&"push"]
		_rig_input.action_t = 0.5 + 0.5 * sin(_anim_time * 3.0)
	elif fsm.is_in(&"down"):
		_rig_input.action = &"" if not _rising else pattern.state_poses.get(&"rise" if _rise_left() > 0.0 else &"listen", &"")
		_rig_input.action_t = clampf(1.0 - _rise_left() / _rise_time, 0.0, 1.0) if _rise_left() > 0.0 else 0.5
	elif fsm.is_in(&"refuse"):
		_rig_input.action_t = clampf(fsm.time_in_state / _refuse_time, 0.0, 1.0)
	elif _is_seated() and pattern.state_poses.has(&"sit"):
		_rig_input.action = pattern.state_poses[&"sit"]
		_rig_input.action_t = 0.5 - 0.5 * cos(_anim_time * 1.6)
	elif _in_storm():
		_rig_input.action_t = _storm_pose_t()
	elif fsm.is_in(&"windup") and StringName(_move().get("kind", &"")) == &"whip":
		_rig_input.action_t = _windup_progress()  # 手跟著纜頭轉


## 落地時膝蓋吸收多少看掉下來多快；他重，跳得低也至少吸收六成。
func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	if fsm.is_in(&"down") and not _rising:
		input.dead = true
		input.death_dir = -1.0  # 往前趴
		input.death_force = 0.0
	input.landed = clampf(_fall_speed / 260.0, 0.6, 1.0) if _fall_speed > 60.0 and is_on_floor() else 0.0


## 平常倒下都走 down 與 refuse；開發工具直接擊殺時人留在原地，沒有爆炸。
func _play_death() -> void:
	_put_away()
	EventBus.boss_bar_closed.emit()


## 這一場用到的東西全部收掉。
func _put_away() -> void:
	if cable != null:
		whip.finish()
		discharge.cancel()
	if water != null:
		water.stop()
	if guards != null:
		guards.stop()
	if cut_box != null:
		cut_box.close()
