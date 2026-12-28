class_name ThornBoss
extends PatternBoss
## 廣播站屋頂的守衛長棘（NE-560；NE-605 改成三段，設計見 design/15-combat-feel/BOSS_REDESIGN.md 3.1 與 BOSS_THORN.md）。
## 招式、部位、時間與數值在 data/bosses/thorn.json，這裡是他自己的習慣：
## 第一段搶高低：他跳上側道，讓自己的桿子當屋頂最高的東西，把雷借進來；旁邊有天線彈起來，雷就打天線、再跳到他身上。桿子斷了換下一段。
## 第二段漏電：屋頂中段淹水，他把銅纜接到變壓箱，穿著橡膠靴走在通電的水裡。讓他自己觸電三次，箱子就燒掉。
## 第三段停電：他看不到，靠聲音找她；母親說話時他會停下來聽。拿到他腰上的鑰匙、走到斷線箱，這一場就結束（ThornDisconnect）。
## 只打身體的話，他每倒下一次，椅子就讀他母親一次（ThornChair），他自己爬起來，這一段照舊；第三次倒下他自己按掉復原，走到椅座邊坐下。
## 名字下面的紅線是場上的進度（桿子、觸電、鑰匙與開關各佔一段），再下面三格是椅子的三盞燈，打身體會慢慢耗掉它們。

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
const KEYS_DARK_DB := -9.0
const KEYS_HIT_DB := -13.0
const KEYS_HIT_REST := 0.22
## 沒有招可用、又不能連用同一招時，多等這麼久就放寬。
const REPEAT_AFTER := 1.2
## 護欄外：剛停手的這段時間還在飛的子彈不算她動手；推人回去的速度，與推得到的距離。
const TRUCE_GRACE := 0.6
const PUSH_SPEED := 92.0
const PUSH_NEAR := 34.0
const PUSH_LOSE := 58.0
## 他跳上側道用的高度：腳底高過這麼多就算站在側道上。
const DECK_HEIGHT := 60.0
const DECK_CLIMB := 82.0
## 召雷時身邊的天線多近算「就在他旁邊」；彈起來多久之後他才來得及踢倒它、離落雷剩這麼久就來不及。
const BESIDE := 60.0
const KICK_AFTER := 1.0
const KICK_LATEST := 0.45
const KICK_TIME := 0.4
## 站在地上踢天線、接變壓箱時離它多遠。
const KICK_REACH := 17.0
const PLUG_REACH := 10.0
## 自己打中變壓箱，箱子把電全放進水裡；多久才能再一次。
const DUMP_REST := 5.0
## 停電後他聽母親說話多久；那時候走到他身後這麼近就拿得到鑰匙。
const HARK := 2.6
const KEYS_NEAR := 26.0
## 跪著的時候被打中背後的電源：縮一下，多久才能再縮。
const WINCE := 0.24
const WINCE_REST := 0.36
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
## 召雷時，最高的天線上方還要看得到這麼多天空（世界像素）。
const SKY_VIEW := 34.0
## 她說的話，一句比一句不認得他：第幾句看椅子讀過她幾次。
const ANSWERS := ["ch6_t_roof_mother_1", "ch6_t_roof_mother_2", "ch6_t_roof_mother_3"]
## 三盞燈都亮著、她還認得他的時候說的話；第一句接停電，其餘順序隨便，同一場不重複。
const KNOWS := ["ch6_b_mother_knows_4", "ch6_b_mother_knows_1", "ch6_b_mother_knows_2", "ch6_b_mother_knows_3", "ch6_b_mother_knows_5", "ch6_t_roof_mother_1"]
const BAR_STEPS := 300
## 換階段的演出：夾子飛到變壓箱要多久、空罐在他前面多遠多高、讓多遠的水通電、黑裡換到離她多遠的地方、斷桿在手上的角度。
const CLAMP_FLIGHT := 0.4
const CAN_ART := "res://art/props/watchdog/can_standing.png"
const CAN_HEIGHT := 12.0
const CAN_AHEAD := 30.0
const SHOW_REACH := 60.0
const CROSS_GAP := 120.0
const STUB_ANGLE := 1.9
## 斷線箱打開、他停手之後，她說的那一句。
const CUT_ANSWER := &"ch6_t_roof_mother_cut"
const OPENING_NEAR := 112.0
const OPENING_MAX := 16.0
## 控制室排了那首歌：停電之後站裡的喇叭會放。
const SONG_FLAG := &"ch6_roof_song"
## 停電以後喇叭放起那首歌：他停下來說的第一句，隔幾秒她接的那一句；椅子讀過她以後，她把他當成別人（NE-614）。
const SONG_HEARD := &"ch6_b_song_thorn"
const SONG_ANSWER := "ch6_b_song_mother"
const SONG_ANSWER_LATE := "ch6_b_song_mother_late"
const SONG_ANSWER_AFTER := 3.4
## 上面那盞燈最多先暗到這裡；真的熄掉要等椅子上那一盞。
const LAST_GLOW := 0.9

## 這一場怎麼結束（cut_before 沒倒下過就斷線、cut_after 倒下過才斷線、refused 他自己按掉復原），與母親被讀了幾次。存檔由關卡處理。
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
var _step_ray := PhysicsRayQueryParameters2D.new()
var storm: ThornStorm
var cable: ThornCable
var water: ThornWater
var whip: ThornWhip
var discharge: ThornDischarge
var antennas: ThornAntennas
var dark: ThornDark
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
var _refuse_press := 1.8
var _refuse_time := 3.6
var _seat := 0.0
## 斷線之後站的地方：離檢修梯的門閂兩格多，凜開門時兩個人不會疊在一起。
var _aside := 0.0
var _rising := false
var _read_this_time := false
var _heard_her := false
var _said: Dictionary[String, bool] = {}
## 他聽到那首歌說了話，她還沒接。
var _song_unanswered := false
var _shown_left := -1
var _shown_cells := -1.0
var _wince_left := 0.0
var _wince_rest := 0.0
## 倒著的時候斷線箱被打開：等他站起來再結束。
var _cut_late := false
static var _seen_fall := false
## 換階段的演出：手上那截斷桿、水面上的空罐。
var _stub: Node2D
var _can: Sprite2D
## 護欄的位置（0＝沒有護欄，他不會停手）；她在外面動手時，他走過去推她回來。
var _rail := 0.0
## 這個 x 以左是門外的避雨棚，不是戰區。
var _porch := 0.0
var _escorting := false
var _pushing := false
## 要跳上哪一支天線旁邊召雷（第幾支）；人在側道上、或正在跳上去。
var _perch := -1
var _last_perch := -1
var _climbing := false
var _kicks := 0
var _kick_left := 0.0
var _raised_for := 0.0
## 淹水之後：多久接一次變壓箱、變壓箱在哪裡、他觸電幾次了。
var _box_at := Vector2.INF
var _surge_wait := 2.5
var _surge_every := 8.0
var _wild_wait := 5.0
var _wild_every := 9.0
var _shocks := 0
var _dump_rest := 0.0
var _dump_box: Hurtbox
var _power: PropNode
## 停電後他追得到多遠（過了護欄，到斷線箱前面）。
var _dark_limit := 0.0
## 屋脊前面乾的那一段。
var _dry_x := 0.0
## 停電後沒聽到聲音時走去哪裡。
var _patrol_to := 0.0
var _dark_walk := Vector2.ZERO
var _burnout_shocks := 3
## 玩家貼著他站了多久。
var _hug := 0.0
## 剛觸電完站起來：先甩纜把距離拉開。
var _after_stagger := false
var _whip_time := 0.0
var _whip_hit := false
## 場地的東西找得到才召雷。
var _storm_ready := false
var _storm_wait := 10.0
var _storm_every := 14.0
var _storm_late := 0.0


func _setup_states() -> void:
	super._setup_states()
	Story.scene_finished.connect(_on_story_finished)
	facing = 1  # 開打前背對樓梯間，看著椅子；醒了才轉身
	_ground = _hook_span("ground_tiles", 10.0)
	_dry_x = _ground.y + 6.0
	_limit = _hook_span("limit_tiles", 20.0)
	_walk = _hook_number("walk", _walk)
	_run = _hook_number("run", _run)
	_run_from = _hook_number("run_from", _run_from)
	_reach = _hook_number("reach", _reach)
	_rail = _hook_number("rail", 0.0) * TILE
	_dark_walk = _hook_span("dark_patrol", 10.0)
	_burnout_shocks = int(_hook_number("burnout_shocks", _burnout_shocks))
	_dark_limit = _hook_number("dark_limit", 80.0) * TILE
	_porch = _hook_number("porch", 0.0) * TILE
	fsm.add(&"truce", _truce_tick, _truce_enter, _truce_exit)
	fsm.add(&"released", _released_tick, _released_enter)
	_read_at = _hook_pair("read_at", _read_at)
	_rise_at = _hook_pair("rise_at", _rise_at)
	_rise_look = _hook_pair("rise_look", _rise_look)
	_rise_time = _hook_number("rise_time", _rise_time)
	_refuse_press = _hook_number("refuse_press", _refuse_press)
	_refuse_time = _hook_number("refuse_time", _refuse_time)
	_seat = _hook_number("seat", 0.0) * TILE
	_aside = _hook_number("aside", 0.0) * TILE
	health.floor_health = 1  # 每一次都是倒下，不是死
	_hinted_back = true  # 哪裡打得穿從他身上看，不跳提示字
	_armor_hinted = true
	fsm.add(&"down", _down_tick, _down_enter, _fallen_exit)
	fsm.add(&"listen", _listen_tick, _listen_enter)
	fsm.add(&"refuse", _refuse_tick, _refuse_enter, _fallen_exit)
	if _knows_storm():
		_storm_wait = _hook_number("storm_first", _storm_wait)
		_storm_every = _hook_number("storm_every", _storm_every)
		_surge_every = _hook_number("surge_every", _surge_every)
		_wild_every = _hook_number("wild_every", _wild_every)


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
	if dark.active:
		return _dark_goal()
	if _climbing:
		return global_position.x
	var standing := _standing_goal()
	if standing != INF:
		return standing
	var x := target.global_position.x
	if x < _ground.x or x > _limit.y:
		return _anchor.x
	var side := signf(global_position.x - x)
	var stand := x + (side if side != 0.0 else 1.0) * _reach
	if absf(global_position.x - x) <= _reach:
		stand = global_position.x if _path_clear(x) else x  # 中間隔著一階就先跨上去
	stand = clampf(stand, _ground.x, _limit.y if x > _ground.y else _ground.y)
	# 靴子破了：他不敢站在水裡，守在屋脊前面乾的那一段，她靠得夠近才會下來。
	return _dry_x if phase == 1 and is_part_broken(&"boots") else stand


## 這一段他有事要做的地方：去踢倒立起來的天線、去側道底下準備召雷、去變壓箱旁邊。沒有就是 INF。
func _standing_goal() -> float:
	if phase == 0 and _storm_ready:
		var up := antennas.any_raised()
		if up >= 0 and _kicks < 2:
			return antennas.foot(up).x + KICK_REACH * (1.0 if global_position.x > antennas.foot(up).x else -1.0)
		if storm_due():
			return _perch_x()
	elif phase == 1 and _surge_due():
		return _box_at.x + PLUG_REACH * (1.0 if global_position.x > _box_at.x else -1.0)
	return INF


## 停電之後：聽到什麼就往那裡去，沒聽到就在屋脊與斷線箱之間來回走，擋在她要去的路上。
func _dark_goal() -> float:
	if dark.heard_x != INF:
		if absf(dark.heard_x - global_position.x) < 14.0 and _on_floor_for_good():
			dark.forget()
		else:
			return clampf(dark.heard_x, _ground.x, far_limit())
	if absf(_patrol_to - global_position.x) < 10.0 or _patrol_to == 0.0:
		_patrol_to = _dark_walk.y if global_position.x < (_dark_walk.x + _dark_walk.y) * 0.5 else _dark_walk.x
	return _patrol_to


func _on_floor_for_good() -> bool:
	return is_on_floor() and _hop_prep <= 0.0


## 走或跑，中間的速度不停留（每秒 55～75 像素時膝蓋一直彎著，看起來像蹲著走）；階段與難度的倍率都不乘進來。
func _idle_speed(target: Node2D) -> float:
	if not is_on_floor():
		return _air_speed  # 跳起來就跳過去，不在半空中改主意
	_air_speed = 0.0
	if _hop_prep > 0.0 or _land_rest > 0.0:
		return 0.0
	var gap := _goal_x(target) - global_position.x
	if absf(gap) <= (STORM_ARRIVE if _outcome == &"refused" or _standing_goal() != INF else ARRIVE):
		_running = false
		return 0.0
	var chasing := not _standing_by() and target != null and target.global_position.x > _ground.y and target.global_position.x <= _limit.y
	if dark.active and dark.heard_x != INF:
		_running = dark.hurry
	elif not _running:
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


## 沉一下，跳上頭頂的側道：上升時穿得過踏板，落下來才踩住。
func _climb() -> void:
	_climbing = true
	_hop_height = DECK_CLIMB
	_hop_prep = HOP_PREP * 2.0
	_hop_side = 0.0
	collision_mask |= Layers.PLATFORM


## 從側道下來：踏板不再接住他。
func _drop_down() -> void:
	_climbing = false
	collision_mask &= ~Layers.PLATFORM


func on_deck() -> bool:
	return is_on_floor() and _anchor.y - global_position.y > DECK_HEIGHT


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
	if phase == 0 and storm_due() and not _climbing and _hop_prep <= 0.0 and _on_floor_for_good() and (antennas.any_raised() < 0 or _kicks >= 2) and absf(_perch_x() - global_position.x) <= STORM_ARRIVE + 1.0:
		_climb()
	_tick_hop(delta)
	_tick_storm_late(delta)
	_tick_steps(delta)
	if dark.active and dark.voice_due():
		fsm.transition(&"listen")


func _tick_steps(delta: float) -> void:
	_step_left -= absf(velocity.x) * delta
	if _step_left <= 0.0 and is_on_floor() and absf(velocity.x) > 8.0:
		_step_left = data.body_size.x * (1.6 if _running else 1.1)
		if dark.active:
			dark.step_sound()
			Fx.splash(global_position + Vector2(facing * 7.0, -1.0))
		if _has_keys():
			Sfx.play(&"rattle", KEYS_DARK_DB if dark.active else KEYS_STEP_DB, 0.12)
			if dark.active:
				_glint_keys()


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
	if dark.active and (dark.heard_x == INF or absf(dark.heard_x - target.global_position.x) > 56.0):
		return false  # 看不到，只撲向聽到聲音的地方
	if not dark.active and _standing_goal() != INF:
		return false  # 決定要做的事先做完
	var dx := target.global_position.x - global_position.x
	if not is_on_floor() or absf(dx) > _reach + 10.0 or target.global_position.x < _ground.x - TILE or target.global_position.x > far_limit():
		return false
	return _path_clear(target.global_position.x)


## 撞到底也不越過護欄。
func _plan_lunge() -> void:
	super._plan_lunge()
	if _lunge_end_x > far_limit():
		_lunge_end_x = maxf(global_position.x, far_limit())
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
	return kind in [&"storm", &"kick", &"surge", &"whip", &"discharge"]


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
	reads = 0 if end == &"cut_before" else ThornChair.LAMPS if end == &"refused" else 1  # 斷線前滅了幾盞沒有存，算一盞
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


## 存檔接回來的這一場從頭打：打到第幾段、燈與鑰匙都沒有存，只接回體力會對不上。
func restore_lost_health(_lost: int) -> void:
	pass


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
	dark = ThornDark.new()
	add_child(dark)
	dark.setup(self, pattern.hooks)
	chair = ThornChair.new()
	add_child(chair)
	chair.setup(data.id, pattern.hooks)
	if pattern.hooks.has("care"):
		chair.seat_her(get_parent(), pattern.hooks, StringName(str(GameState.get_flag(END_FLAG, ""))))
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
	antennas = ThornAntennas.new()
	add_child(antennas)
	antennas.setup(self, pattern.hooks, _anchor.y)
	antennas.changed.connect(func(_index: int, raised: bool) -> void: _raised_for = 0.0 if raised else _raised_for)
	storm.antennas = antennas
	water = ThornWater.new()
	add_child(water)
	if _storm_ready:
		water.setup(self, pattern.hooks, _anchor.y)
	cable.came_back.connect(_on_cable_back)
	_find_the_box()


## 變壓箱：他把銅纜接在這裡；她打得到它，一打它就把電全放進水裡。
func _find_the_box() -> void:
	var prop_id := StringName(str(pattern.hooks.get("power_prop", "")))
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop.data != null and prop.data.id == prop_id:
			_power = prop
	if _power == null:
		push_warning("[ThornBoss] 這裡沒有 data/bosses/%s.json 的 hooks.power_prop「%s」，第二段沒有變壓箱" % [data.id, prop_id])
		return
	_box_at = _power.to_global(_power.data.size * Vector2(0.5, 0.35))
	var own := HealthComponent.new()
	add_child(own)
	own.setup(1000, 0.0)
	own.floor_health = 1
	own.damaged.connect(func(_info: DamageInfo) -> void:
		own.heal(own.max_health)
		_dump_power())
	_dump_box = Hurtbox.new()
	_dump_box.top_level = true
	add_child(_dump_box)
	_dump_box.setup(Combat.Team.ENEMY, own, _power.data.size * 0.72)
	_dump_box.hit_material = &"metal"
	_dump_box.global_position = _power.to_global(_power.data.size * 0.5)
	_dump_box.enabled = false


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


## 該召雷了：第一段、間隔到了、桿子還在。
func storm_due() -> bool:
	return _storm_ready and phase == 0 and _storm_wait <= 0.0 and not is_part_broken(&"mast") and antennas.count() > 0


func _surge_due() -> bool:
	return phase == 1 and _box_at != Vector2.INF and _surge_wait <= 0.0 and available_moves().has(_move_of(&"surge"))


## 雷就快要挑目標了，最高的東西要看得出來。
func view_ceiling() -> float:
	return antennas.highest_reach() - SKY_VIEW if antennas != null and _outcome == &"" and (_climbing or _in_storm()) else INF


func shows_the_highest() -> bool:
	return _awake and _outcome == &"" and (phase == 0 or storm.wild)


## 跳上側道的位置：離她最近的那支天線旁邊，不連續兩次同一支。
func _perch_x() -> float:
	if _perch < 0:
		var target := _target()
		var x := target.global_position.x if target != null else global_position.x
		var best := INF
		for i in antennas.count():
			var gap := absf(antennas.foot(i).x - x)
			if i != _last_perch and gap < best:
				best = gap
				_perch = i
	return antennas.foot(_perch).x - KICK_REACH


## 該召雷卻一直走不到：這次不召，不讓他卡在路上。
func _tick_storm_late(delta: float) -> void:
	_storm_late = _storm_late + delta if storm_due() and not _climbing and antennas.any_raised() < 0 else 0.0
	if _storm_late > 10.0:
		push_warning("[ThornBoss] 10 秒走不到側道底下（人在 %s），這次不召雷" % global_position)
		_storm_late = 0.0
		_storm_wait = 6.0


func _custom_move_usable(id: StringName, kind: StringName) -> bool:
	var target := _target()
	match kind:
		&"kick":
			var up := antennas.any_raised() if antennas != null else -1
			return phase == 0 and up >= 0 and _kicks < 2 and _on_floor_for_good() and not on_deck() and absf(absf(antennas.foot(up).x - global_position.x) - KICK_REACH) <= STORM_ARRIVE + 2.0
		&"surge":
			return _surge_due() and _on_floor_for_good() and absf(absf(_box_at.x - global_position.x) - PLUG_REACH) <= STORM_ARRIVE + 1.0
		&"whip":
			if dark.active:
				return is_on_floor() and target != null and dark.lash_due(target)
			return target != null and _standing_goal() == INF and not _climbing and _whip_reaches(target, pattern.moves[id]["params"])
		&"discharge":
			# 該召雷了就先召雷，貼著他的人在召雷途中照樣會被電開；不然玩家一直貼著，雷就永遠召不出來。
			return is_on_floor() and not dark.active and _standing_goal() == INF and not _climbing and _hug >= float((pattern.moves[id]["params"] as Dictionary).get("hold", 1.2))
	return target != null and storm_due() and on_deck()


func _custom_windup_enter(kind: StringName) -> void:
	_running = false
	if kind == &"whip":
		whip.begin(_param("radius", 18.0), _param("reach", 230.0))
		dark.lashed()
		return
	if kind == &"discharge":
		discharge.begin(telegraph_seconds(_move_id), _param("radius", 52.0))
		return
	if kind == &"kick":
		facing = 1 if antennas.foot(maxi(0, antennas.any_raised())).x >= global_position.x else -1
		return
	if kind == &"surge":
		facing = 1 if _box_at.x >= global_position.x else -1
		cable.side = facing
		cable.take()
		return
	_storm_late = 0.0
	facing = -1 if storm.coil_x() < global_position.x else 1
	storm.begin(1)  # 他在線圈塔右邊的側道上，夾靠他這一側的端子


func _custom_windup_tick(kind: StringName, delta: float) -> void:
	if kind == &"whip":
		whip.spin(_windup_progress(), dark.guess() if dark.active else _target().global_position)
		if not whip.locked:
			facing = 1 if whip.mark.x >= global_position.x else -1
		return
	if kind == &"discharge":
		if discharge.advance(delta):
			_discharge_strike()
			fsm.transition(&"act")
		return
	if kind == &"kick":
		return
	if kind == &"surge":
		cable.at = hand_point().lerp(_box_at, smoothstep(0.35, 0.9, _windup_progress()))
		if _windup_progress() >= 0.35 and cable.state == ThornCable.State.HAND:
			cable.throw(_box_at, 10.0)
		cable.fly(smoothstep(0.35, 0.9, _windup_progress()))
		return
	storm.throw_progress(_windup_progress())


func _windup_progress() -> float:
	return clampf(1.0 - _telegraph_left / maxf(0.01, telegraph_seconds(_move_id)), 0.0, 1.0)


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
	if kind == &"kick":
		_kick_down(antennas.any_raised())
		_kicks += 1
		return
	if kind == &"surge":
		_plug_in()
		return
	storm.throw_progress(1.0)
	_raised_for = 0.0
	_last_perch = _perch
	storm.call_down(_param("call", 3.4) * telegraph_seconds(_move_id) / maxf(0.01, float(_move()["telegraph"])))


func _custom_act_tick(kind: StringName, delta: float) -> void:
	velocity.x = 0.0
	match kind:
		&"whip":
			_whip_tick(delta)
		&"kick":
			if fsm.time_in_state >= KICK_TIME:
				fsm.transition(&"recover")
		&"surge":
			if fsm.time_in_state >= _param("hold", 1.3):
				cable.reel()
				fsm.transition(&"recover")
		&"discharge":
			if fsm.time_in_state >= 0.12:
				fsm.transition(&"recover")
		_:
			_mind_the_antenna(delta)
			storm.advance(delta)


## 召雷時身邊的天線彈起來，他愣一下就去踢倒它；雷快下來了才彈起來的，他來不及。
func _mind_the_antenna(delta: float) -> void:
	_kick_left = maxf(0.0, _kick_left - delta)
	var up := _beside()
	if up < 0:
		_raised_for = 0.0
		return
	_raised_for += delta
	if _raised_for >= KICK_AFTER and storm.strike_in() > KICK_LATEST:
		_raised_for = 0.0
		_kick_left = KICK_TIME
		facing = 1 if antennas.foot(up).x >= global_position.x else -1
		_kick_down(up)


## 就在他旁邊、立著的那支天線；沒有是 -1。
func _beside() -> int:
	for i in antennas.count():
		if antennas.is_raised(i) and absf(antennas.foot(i).x - global_position.x) <= BESIDE:
			return i
	return -1


func _kick_down(index: int) -> void:
	if index < 0:
		return
	Fx.impact(antennas.latch_point(index), Vector2(-facing, 0.0), Palette.WARNING, 4)
	Feel.shake_strength(2.0, 0.12)
	antennas.set_raised(index, false)


# ---------------------------------------------------------------------------
# 積水通電
# ---------------------------------------------------------------------------

## 夾子接上變壓箱：電從他腳下一格一格往外跑。手套破了，他自己也被電到。
func _plug_in() -> void:
	_surge_wait = _surge_every
	_light_the_box()
	water.surge(_box_at.x)
	if is_part_broken(&"gloves"):
		_electrocuted()


func _light_the_box() -> void:
	cable.at = _box_at
	cable.live = true
	cable.run_pulse()
	_power.supply = 1.8
	Fx.sparks(_box_at, ThornCable.LIVE_COLOR, 8, 170.0, 0.35)
	Sfx.play(&"arc_discharge", 0.0, 0.03, 2)


## 她打中變壓箱：箱子把電全放進水裡，誰站在水裡誰倒楣。
func _dump_power() -> void:
	if phase != 1 or beat() != null or _dump_rest > 0.0 or water.is_surging():
		return
	_dump_rest = DUMP_REST
	Fx.sparks(_box_at, Palette.WARNING, 10, 200.0, 0.4)
	Sfx.play(&"power_down", -4.0, 0.0, 1, 1.3)
	water.surge(_box_at.x)


## 桿子斷了，雷沒有人管：隔一陣子就打屋頂上最高的東西。站在側道上的人比探照燈還高。
func _tick_wild_bolts(delta: float) -> void:
	if not _storm_ready:
		return
	if storm.wild:
		storm.advance(delta)
		return
	_wild_wait -= delta
	if _wild_wait <= 0.0:
		_wild_wait = _wild_every
		storm.fall_by_itself(1.3)


## 站在通電的水裡，靴子又破了。
func _tick_wet_feet() -> void:
	if phase == 1 and is_part_broken(&"boots") and is_on_floor() and not fsm.is_in(&"yanked") and not fsm.current in FALLEN and water.is_live_at(global_position.x):
		_electrocuted()


## 甩出去卡住的纜頭被打回他腳邊：靴子或手套破了就觸電，不然他一腳踩住。
func _on_cable_back() -> void:
	if phase == 1 and (is_part_broken(&"boots") or is_part_broken(&"gloves")):
		_electrocuted()
	elif phase == 1:
		Sfx.play(&"land_metal", -2.0, 0.05, 1, 0.8)
		_queue_stagger(0.6, &"whiff")


## 他被自己的電電到，變壓箱跟著冒煙；次數夠了，箱子撐不住。
func _electrocuted() -> void:
	if fsm.is_in(&"yanked") or phase != 1:
		return
	_shocks += 1
	water.stop()
	_shocked()
	Fx.smoke(_box_at, 2 + _shocks * 2, 12.0, 1.2, 10.0 + 3.0 * _shocks)
	Fx.sparks(_box_at, Palette.WARNING, 6, 180.0, 0.4)
	if _shocks >= _burnout_shocks:
		_burn_out()


## 變壓箱燒掉，整個屋頂停電。
func _burn_out() -> void:
	if not finish_phase(&"burnout", false):
		return
	Fx.fire(_box_at, 14.0, Color(1.0, 0.55, 0.2), 8, 0.7)
	Fx.smoke(_box_at, 8, 16.0, 1.8, 20.0)
	Fx.flash_light(_box_at, Color(1.0, 0.6, 0.3), 150.0, 0.5 if Settings.get_reduce_flashes() else 1.1, 0.5)
	Feel.shake_strength(6.0, 0.4)
	Sfx.play(&"power_down", 2.0, 0.0, 2, 0.7)
	_power.supply = 0.0
	_dump_box.enabled = false
	water.drain()
	cut_box.set_dead(true)
	if not act_out_phase():
		_roof_goes_dark()


func _roof_goes_dark() -> void:
	if dark.active:
		return
	storm.blackout = true
	antennas.live = false
	dark.begin()
	chair.set_mains(false)


# ---------------------------------------------------------------------------
# 換階段的演出（資料 phases[].beat，NE-650）
# ---------------------------------------------------------------------------

## 被讀過以後，她當他是別人。
func beat_talk(scene: StringName) -> StringName:
	return StringName(scene + "_forgot") if scene == &"ch6_b_thorn_keys" and reads > 0 else scene


func beat_point(point_name: StringName) -> Vector2:
	match point_name:
		&"chair":
			return chair.seat_point()
		&"box":
			return _box_at
		&"boots":
			return global_position + Vector2(facing * 16.0, -12.0)
	return Vector2.INF


func _beat_cue(cue: StringName, settled: bool) -> void:
	match cue:
		&"stub_taken":
			if not settled:
				_take_stub()
		&"stub_tossed":
			_toss_stub(settled)
		&"clamp_thrown":
			if settled or _box_at == Vector2.INF:
				return
			cable.side = 1 if _box_at.x >= global_position.x else -1
			cable.take()
			cable.throw(_box_at, 26.0)
			create_tween().tween_method(cable.fly, 0.0, 1.0, CLAMP_FLIGHT)
			Sfx.play(&"cable_cut", -8.0, 0.05, 1, 0.8)
		&"plugged":
			if settled or _box_at == Vector2.INF:
				return
			_light_the_box()
		&"can_floats":
			if not settled:
				_float_can()
		&"water_live":
			if not settled:
				water.spark_near(global_position.x + facing * CAN_AHEAD * 0.5, SHOW_REACH)
				_jump_can()
		&"lamp_out":
			var at := storm.cut_farthest_lamp(_player_x())
			if not settled and at != Vector2.INF:
				Sfx.play(&"roof_lamp_out", 0.0, 0.05, 1)
				Fx.sparks(at, Palette.WARNING, 6, 120.0, 0.3)
		&"roof_dark":
			_roof_goes_dark()
			if not settled:
				Sfx.play(&"roof_blackout", 0.0, 0.0, 2)
		&"steps":
			if not settled:
				_stand_clear()
				dark.step_sound()
				Sfx.play(&"rattle", KEYS_DARK_DB + 4.0, 0.12)
		&"glass_glows":
			if not settled:
				chair.murmur()
		&"light_face":
			var her := _target() as Player
			if not settled and her != null:
				her.watch_height = 1.1  # 他開口了，她把燈抬到他臉上
		&"pats_keys":
			if not settled:
				Sfx.play(&"rattle", KEYS_DARK_DB + 4.0, 0.12)
		&"cross":
			if not settled:
				beat().move_to(_other_side())
		&"lightning":
			var here := level()
			if not settled and here != null and here.strike_lightning():
				Sfx.play(&"thunder_near", -3.0, 0.04, 2)


## 她背後有東西擋著退不開：趁全黑，他自己走開到 beat 的 room 那麼遠，槍管才不會插在他身上。
func _stand_clear() -> void:
	var gap := global_position.x - _player_x()
	var room := float(beat().spec.get("room", 0.0))
	if absf(gap) < room:
		var there := _floor_under(clampf(_player_x() + (1.0 if gap >= 0.0 else -1.0) * room, _ground.x, far_limit()))
		if there != Vector2.INF:
			beat().move_to(there)


func _player_x() -> float:
	var target := _target()
	return target.global_position.x if target != null else global_position.x


## 斷下來的那一截（尖端與礙子）拿在前手上。
func _take_stub() -> void:
	var hand := anchor_node(&"hand_front")
	if hand == null:
		return
	_stub = Node2D.new()
	_stub.position = Vector2(0.0, 3.0)
	_stub.rotation = STUB_ANGLE
	_stub.z_index = 9
	var base := Vector2.INF
	for part_name: String in ["mast_insulators", "mast_tip"]:
		for part: Sprite2D in rig.find_children(part_name, "Sprite2D", true, false):
			var copy := part.duplicate() as Sprite2D
			copy.visible = true
			if base == Vector2.INF:
				base = part.transform * (part.get_rect().position + part.get_rect().size * Vector2(0.5, 0.75))
			copy.position -= base
			_stub.add_child(copy)
	hand.add_child(_stub)
	Sfx.play(&"thorn_stub_pick", 0.0)


## 甩到身後，掉在水裡。
func _toss_stub(settled: bool) -> void:
	if _stub == null:
		return
	if not settled:
		for part: Sprite2D in _stub.get_children():
			var piece := RigDebris.spawn(part.texture, part.global_transform, part.offset, Vector2(-facing * 120.0, -90.0))
			if piece != null:
				get_parent().add_child(piece)
		Sfx.play(&"land_metal", -6.0, 0.05, 0, 1.3)
	_stub.queue_free()
	_stub = null


func _float_can() -> void:
	if water.cells.is_empty():
		return
	_can = Sprite2D.new()
	_can.texture = LitTextures.load_texture(CAN_ART)
	_can.top_level = true
	_can.scale = Vector2.ONE * CAN_HEIGHT / _can.texture.get_height()
	_can.z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	_can.rotation = 1.3
	_can.global_position = Vector2(global_position.x + facing * CAN_AHEAD, spawn_floor() - 2.5)
	add_child(_can)


## 水通電：罐子被打得跳起來。
func _jump_can() -> void:
	if _can == null:
		return
	Fx.sparks(_can.global_position, LiveWater.LIVE_COLOR, 9, 190.0, 0.4, Vector2.UP, 1.1)
	Fx.splash(_can.global_position)
	var piece := RigDebris.spawn(_can.texture, _can.global_transform, -_can.texture.get_size() * 0.5, Vector2(facing * 26.0, -230.0))
	if piece != null:
		get_parent().add_child(piece)
	Sfx.play(&"can_tip", -4.0, 0.05, 0, 1.2)
	_can.queue_free()
	_can = null


## 那個 x 站得住的地面；沒有就是 Vector2.INF。
func _floor_under(x: float) -> Vector2:
	_step_ray.from = Vector2(x, spawn_floor() - 50.0)
	_step_ray.to = Vector2(x, spawn_floor() + 20.0)
	_step_ray.collision_mask = Layers.WORLD
	var hit := get_world_2d().direct_space_state.intersect_ray(_step_ray)
	return hit["position"] if not hit.is_empty() else Vector2.INF


## 她的另一邊、站得住的地方；那一邊太擠就留在原來這一邊的遠處。
func _other_side() -> Vector2:
	var x := _player_x()
	var side := -1.0 if global_position.x > x else 1.0
	for way: float in [side, -side]:
		var there := clampf(x + way * CROSS_GAP, _ground.x, far_limit())
		if absf(there - x) < CROSS_GAP * 0.6:
			continue
		var spot := _floor_under(there)
		if spot != Vector2.INF:
			return spot
	return global_position


## 演完：手上的東西收掉，下一招從新的開始。
func _on_beat_ended(told: Dictionary) -> void:
	_toss_stub(true)
	if _can != null:
		_can.queue_free()
		_can = null
	cable.reel()
	water.stop()
	dark.hush()
	_wild_wait = maxf(_wild_wait, _wild_every * 0.5)
	_surge_wait = 0.0
	super._on_beat_ended(told)


## 部位壞掉那一刻：桿子斷了換第二段；靴子手套破了，皮跟著掉下來；鑰匙被打掉。
func _on_part_broken(id: StringName) -> void:
	match id:
		&"mast":
			Fx.shards(mast_tip(), Color(0.55, 0.36, 0.24), 6, 180.0, 1.1, 6.0)
			Sfx.play(&"walkway_fall", 0.0, 0.0, 2)
			_climbing = false
			if finish_phase(&"mast_broken", false):
				water.flood()
				if _dump_box != null:
					_dump_box.enabled = true
				_drop_down()
				if not act_out_phase():
					_queue_stagger(PART_BREAK_STAGGER, &"part_broken")
		&"boots", &"gloves":
			var point := _parts_by_id[id].center()
			Fx.shards(point, Color(0.09, 0.09, 0.1), 5, 130.0, 0.9, 5.0)
			Sfx.play(&"land_wet", 0.0, 0.05, 1, 1.4)
			_darken(["foot_front", "foot_back"] if id == &"boots" else ["hand_front", "hand_back"])
		&"keys":
			_drop_keys()


## 破掉的靴子與手套：等新圖之前先壓暗，看得出和剛才不一樣。
func _darken(part_names: Array) -> void:
	for part_name: String in part_names:
		var part := rig.contact_part(StringName(part_name)) if rig != null else null
		if part != null:
			part.self_modulate = Color(0.5, 0.42, 0.4)


# ---------------------------------------------------------------------------
# 甩纜
# ---------------------------------------------------------------------------

## 中遠距離才甩；護欄外的人不管，側道上的人打得到。
func _whip_reaches(target: Node2D, params: Dictionary) -> bool:
	var dx := absf(target.global_position.x - global_position.x)
	var above := global_position.y - target.global_position.y > 24.0  # 站在踏板或側道上的人，再近也甩得到
	return is_on_floor() and (above or dx >= float(params.get("near", 56.0))) and dx <= float(params.get("reach", 230.0)) \
			and target.global_position.x <= _limit.y and absf(target.global_position.y - global_position.y) <= 100.0


## 甩纜與肩撞都不越過護欄。
func far_limit() -> float:
	return _dark_limit if dark != null and dark.active else _limit.y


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
	if phase == 1 and cable.state == ThornCable.State.LYING and _whip_time >= ThornWhip.FLIGHT + 0.25:
		cable.stick()
	if cable.state in [ThornCable.State.FLUNG, ThornCable.State.LOOSE]:
		return
	if _whip_time >= ThornWhip.FLIGHT + (_param("stuck", 2.0) if phase == 1 else _param("live", 0.5)):
		whip.finish()
		fsm.transition(&"recover")
		return
	if not dark.active:  # 停電之後線上沒有電，只有砸下來那一下會痛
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


func _discharge_strike() -> void:
	_hug = 0.0
	var params: Dictionary = pattern.moves[_move_of(&"discharge")]["params"]
	var radius := float(params.get("radius", 52.0))
	_strike_player(global_position + Vector2(0.0, -radius * 0.6), Vector2(radius * 2.0 - 8.0, radius * 1.2), int(params.get("damage", 1)),
			StringName(str(params.get("source", "thorn_discharge"))), float(params.get("knockback", 240.0)), true)


func body_center() -> Vector2:
	return _center()


func _phase_burst() -> void:
	pass  # 他沒有零件爆開；換段看得出來的是桿子斷掉、屋頂淹水、停電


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
	return _rail > 0.0 and target != null and not dark.active and target.global_position.x > _rail


func _on_porch() -> bool:
	var target := _target()
	return target != null and target.global_position.x < _porch


## 血條只在真的打起來時亮著：她還在門廊、或退回門廊，就不顯示。
func _show_boss_bar(_display_name: String) -> void:
	_keep_bar()


func _keep_bar() -> void:
	var due := _awake and not _dying and _outcome == &"" and not (_on_porch() and (fsm.is_in(&"truce") or fsm.is_in(&"intro") or not _bar_open))
	if due == _bar_open:
		if due:
			_show_progress()
		return
	_bar_open = due
	if not due:
		EventBus.boss_bar_closed.emit()
		return
	_shown_left = -1
	_shown_cells = -1.0
	EventBus.boss_started.emit(pattern.bar_name_for(Story.language, data.display_name_for(Story.language)), BAR_STEPS)
	EventBus.boss_phase_marks_changed.emit(PackedFloat64Array([2.0 / 3.0, 1.0 / 3.0]))
	_show_progress()


## 有變才送：紅線是這一場還剩多少，格子是三盞燈還剩多少（倒下之前的那一點傷也算進去）。
func _show_progress() -> void:
	var left := roundi(fight_left() * BAR_STEPS)
	if left != _shown_left:
		_shown_left = left
		EventBus.boss_health_changed.emit(left, BAR_STEPS)
	var worn := 0.0 if fsm.current in FALLEN and _read_this_time else minf(1.0 - health.ratio(), LAST_GLOW)
	var cells := maxf(0.0, snappedf(ThornChair.LAMPS - reads - worn, 0.02))
	if cells != _shown_cells:
		_shown_cells = cells
		_emit_cells(cells, ThornChair.LAMPS)


## 照場地的打法還剩多少（0～1）：三段各佔三分之一，每做對一次就少一截。
func fight_left() -> float:
	var done := 0.0
	match phase:
		0:
			done = 1.0 - part_ratio(&"mast")
		1:
			done = (1.0 - part_ratio(&"boots") + _shocks) / (1.0 + _burnout_shocks)
		_:
			done = (float(not _has_keys()) + cut_box.pulled) / (1.0 + cut_box.levers)
	return clampf(1.0 - (minf(phase, 2.0) + clampf(done, 0.0, 1.0)) / 3.0, 0.0, 1.0)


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
	_light_the_roof()


## 這一場結束，屋頂的燈慢慢亮回來。
func _light_the_roof() -> void:
	dark.finish()
	chair.set_mains(true)
	if storm != null:
		storm.blackout = false
		antennas.live = true


func _report() -> void:
	if chair.care != null:
		chair.care.ended(_outcome)
	GameState.set_flag(END_FLAG, String(_outcome))
	resolved.emit(_outcome, reads)


func _released_enter() -> void:
	_put_away()
	hurtbox.enabled = false
	_refresh_parts()
	AttackTokens.enemy_release(self)
	_keep_bar()
	EventBus.mechanism_toggled.emit(FIGHT_CHANNEL, false)


func _released_tick(delta: float) -> void:
	_stand_by(delta)
	if _is_seated():
		facing = -1  # 背對椅子坐下，面向屋頂


func _is_seated() -> bool:
	return _outcome == &"refused" and _seat > 0.0 and is_on_floor() and absf(global_position.x - _seat) <= STORM_ARRIVE


# ---------------------------------------------------------------------------
# 倒下與爬起來
# ---------------------------------------------------------------------------

## 血條不是他的體力（_show_progress），所以不走共用的那一段。
func _on_health_changed(current: int, _maximum: int) -> void:
	if is_fighting() and current <= 1 and not _standing_by() and not fsm.is_in(&"down"):
		fsm.transition(&"refuse" if reads >= ThornChair.LAMPS - 1 else &"down")


## 手上的事全部停掉：打不到他，雷、線、電都收掉（_physics_process 看到不在出招就收）。
func _fall() -> void:
	velocity.x = 0.0
	_running = false
	_drop_down()
	_queued_stagger = 0.0
	_stun_left = 0.0
	_flinch_left = 0.0
	hurtbox.enabled = false
	_refresh_parts()
	AttackTokens.enemy_release(self)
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
	_read_this_time = false
	_heard_her = false
	CharacterSounds.play(data.id, &"death")


## 往前趴下；椅子讀了母親一次；他撐著地爬起來，轉頭看椅子，再繼續打。
func _down_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	var t := fsm.time_in_state
	if not _read_this_time and t >= _first_or_again(_read_at):
		_read_mother()
	if not _rising:
		if t >= _first_or_again(_rise_at):
			_rising = true
			health.current = health.max_health
		return
	if _rise_left() > 0.0:
		return
	facing = 1
	if _read_this_time and not _heard_her:
		_heard_her = true
		chair.say(_next_words())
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


## 她這次要說的話；這一場說過的不再說，沒有新的話就是空的。
func _next_words() -> StringName:
	if _song_unanswered:   # 他被聲音引走了，下次她開口先說這一句
		_song_unanswered = false
		return StringName(SONG_ANSWER if reads == 0 else SONG_ANSWER_LATE)
	for line: String in KNOWS if reads == 0 else [ANSWERS[mini(reads, ANSWERS.size() - 1)]]:
		if not _said.has(line):
			_said[line] = true
			return StringName(line)
	return &""


func _read_mother() -> void:
	_read_this_time = true
	reads += 1
	chair.read_once()
	var here := level()
	if here != null and here.strike_lightning():
		Sfx.play(&"thunder_near", -5.0, 0.04, 2)


## 停電之後她開口，他停下來轉向椅子聽。排了那首歌的話，他會一直聽，直到有東西發出聲音。
func _listen_enter() -> void:
	_running = false
	_storm_late = 0.0
	facing = 1
	dark.forget()
	if GameState.has_flag(SONG_FLAG) and not _said.has(SONG_HEARD):
		_said[SONG_HEARD] = true
		_song_unanswered = true
		Story.play(SONG_HEARD, false)
	else:
		dark.speak(_next_words())


func _listen_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	if _song_unanswered and fsm.time_in_state >= SONG_ANSWER_AFTER:
		dark.speak(_next_words())
	var target := _target()
	if _has_keys() and target != null and absf(target.global_position.x - global_position.x) <= KEYS_NEAR and absf(target.global_position.y - global_position.y) < 30.0:
		break_part(&"keys")
		dark.hear_loud(target.global_position.x)
	if dark.heard_x != INF and dark.loud or fsm.time_in_state >= HARK and not GameState.has_flag(SONG_FLAG):
		fsm.transition(&"idle")


func _refuse_enter() -> void:
	_fall()
	Sfx.play(&"land_wet", -6.0, 0.05, 0, 0.85)
	cut_box.close()
	Story.drop_bubbles(ANSWERS)


## 單膝跪著看椅子，接著是動畫：他自己按掉復原，坐到她背後（ST-99，data/films/thorn.json）。
## 結局在動畫開始前就記好，中途離開遊戲也不會重打；動畫播著的時候遊戲停住，播完他已經坐在椅子旁邊。
## 沒有動畫可看（設定裡略過過場動畫）就照舊自己走過去坐下。
func _refuse_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	facing = 1
	if _outcome == &"" and fsm.time_in_state >= _refuse_press:
		_read_mother()
		_light_the_roof()
		_outcome = &"refused"
		Sfx.play(&"switch", -2.0, 0.0, 1, 0.85)
		_keep_bar()
		_report()
		Story.play(REFUSING)
		if GameplayLock.is_locked():   # 動畫開始播了
			global_position = Vector2(_goal_x(null), _anchor.y)
			fsm.transition(&"released")
			return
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


## 雷打下來了，打在那時候最高的東西上。
func _on_bolt(target: StringName, index: int, point: Vector2) -> void:
	if storm.wild:
		_on_wild_bolt(target, index, point)
		return
	_storm_wait = _storm_every
	_perch = -1
	_kicks = 0
	Sfx.play(&"thunder_near", -5.0, 0.04, 2)
	_strike_player(Vector2(point.x, point.y - 30.0), Vector2(26.0, 90.0), int(_param("damage", 2)), _bolt_source(), 90.0, true)
	if target == &"mast" and storm.holds():
		water.ground(cable.at, 0.2)  # 電沿著銅纜跑 0.2 秒，從夾子進屋頂
		storm.finish(0.35)
		if on_deck():
			_strike_deck()
	elif target == &"mast":  # 夾子掉了，電出不去，留在他身上
		wear_part(&"mast", int(_param("wear_loose", 25)), &"thorn_own_bolt")
		if beat() == null:
			_shocked()
		return
	elif target == &"antenna":
		antennas.set_raised(index, false)
		if absf(antennas.foot(index).x - global_position.x) <= BESIDE:
			Fx.arc(point, mast_tip(), ThornStorm.BOLT_COLOR, 0.35, 2.6, 0.16, 2)
			wear_part(&"mast", int(_param("wear_antenna", 40)), &"thorn_own_bolt")
			if beat() == null:
				_shocked()
			return
		_strike_player(antennas.foot(index) - Vector2(0.0, 20.0), Vector2(44.0, 40.0), 1, _bolt_source(), 120.0, true)
		Fx.lightning(antennas.foot(index) - Vector2(0.0, 6.0), ThornStorm.BOLT_COLOR, 4, 30.0, 0.25)
		storm.finish()
	else:
		storm.finish()
	fsm.transition(&"recover")


func _on_wild_bolt(target: StringName, index: int, point: Vector2) -> void:
	Sfx.play(&"thunder_near", -7.0, 0.05, 1)
	if target == &"antenna" and index >= 0:
		antennas.set_raised(index, false)
	elif target == &"player":
		_strike_player(Vector2(point.x, point.y + 10.0), Vector2(26.0, 60.0), 2, _bolt_source(), 90.0, true)


func _bolt_source() -> StringName:
	return StringName(str((pattern.moves[_move_of(&"storm")]["params"] as Dictionary).get("source", "thorn_bolt")))


## 他站在側道上接雷：整條鋼側道帶電。
func _strike_deck() -> void:
	var player := _target() as Player
	if player != null and player.is_on_floor() and absf(player.global_position.y - global_position.y) <= 8.0:
		_shock_player_feet()


## 站在帶電的鋼側道上（跳起來就沒事）。
func shock_on_deck(deck: Rect2) -> void:
	var player := _target() as Player
	if player != null and player.is_on_floor() and deck.has_point(player.global_position + Vector2(0.0, -2.0)):
		_shock_player_feet()


func _shock_player_feet() -> void:
	var player := _target() as Player
	if _strike_player(player.global_position - Vector2(0.0, 20.0), Vector2(24.0, 40.0), 1, ThornWater.SOURCE, 140.0, true) == &"hit":
		Fx.lightning(player.global_position - Vector2(0.0, 4.0), ThornStorm.BOLT_COLOR, 4, 26.0, 0.25)


## 電留在他身上：線收掉、冒煙、跪下來。這不扣體力，椅子也不會因此讀她。
func _shocked() -> void:
	if storm != null:
		storm.finish()
	whip.finish()
	_after_stagger = true
	Fx.arc(mast_tip(), global_position + Vector2(facing * 3.0, -2.0), ThornStorm.BOLT_COLOR, 0.3, 1.8, 0.12, 0)
	Fx.lightning(_center(), ThornStorm.BOLT_COLOR, 5, 34.0, 0.3)
	Fx.smoke(hand_point(), 3, 4.0, 0.8, 8.0)
	Feel.shake_strength(4.0, 0.25)
	CharacterSounds.play(data.id, &"hurt", -1.0)
	if rig != null:
		rig.flash(1.0)
	_drop_down()
	if not _dying and not fsm.current in FALLEN:
		_queue_stagger(float((pattern.moves[_move_of(&"storm")]["params"] as Dictionary).get("shock_stagger", 2.2)), &"shock")


## 腰上的鑰匙掉到地上，之後走路就沒有鑰匙聲。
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


func level() -> Level:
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


## 停電之後鑰匙晃一下、反一點光。
func _glint_keys() -> void:
	var waist := anchor_node(&"keys")
	if waist != null:
		Fx.flash_light(waist.global_position, Color(1.0, 0.9, 0.7), 26.0, 0.35, 0.25)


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
	_wince_left = maxf(0.0, _wince_left - delta)
	_wince_rest = maxf(0.0, _wince_rest - delta)
	_dump_rest = maxf(0.0, _dump_rest - delta)
	_fall_speed = velocity.y if not is_on_floor() else 0.0
	super._physics_process(delta)
	_check_rail()
	_keep_bar()
	if _fall_speed > 60.0 and is_on_floor():
		_landed()
	if not fsm.is_in(&"idle") and not _standing_by():
		_hop_prep = 0.0
	if storm != null and storm.is_calling() and not _in_storm() and not storm.wild:
		storm.finish()  # 倒下、被打斷：燈亮回來，圈與夾子收掉
	if cable != null:
		_clear_loose_ends(delta)
	if _climbing and not _in_storm() and not fsm.is_in(&"idle"):
		_drop_down()
	if _awake and phase == 1 and _outcome == &"" and not _standing_by():
		_tick_wet_feet()
		_tick_wild_bolts(delta)
	elif storm != null and storm.wild:
		storm.finish()
	if _awake and not _in_storm() and not _standing_by():
		_storm_wait = maxf(0.0, _storm_wait - delta)
		_surge_wait = maxf(0.0, _surge_wait - delta) if phase == 1 else _surge_wait


## 招式中途離開（倒下、被打斷）時，甩到一半的線與放到一半的電都收掉。
func _clear_loose_ends(delta: float) -> void:
	var kind := StringName(_move().get("kind", &"")) if fsm.is_in(&"windup") or fsm.is_in(&"act") else &""
	if kind != &"whip" and (whip.is_showing() or cable.state in [ThornCable.State.SPINNING, ThornCable.State.LYING, ThornCable.State.STUCK, ThornCable.State.LOOSE] and kind != &"storm"):
		whip.finish()
	if kind != &"discharge":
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
	for kind: StringName in [&"kick", &"surge", &"storm"]:  # 走到定位要做的事排在前面
		var id := _move_of(kind)
		if id != &"" and available_moves().has(id) and _move_usable(id):
			return id
	if _climbing or dark.active and fsm.time_in_state < 0.4:
		return &""
	var choice := super.choose_move()
	if choice != &"":
		_after_stagger = false
	elif fsm.time_in_state > idle_cooldown() + REPEAT_AFTER:
		_last_move = &""  # 剛用過的那一招是唯一用得上的：等一拍還是用
	return choice


func _on_damaged(info: DamageInfo) -> void:
	super._on_damaged(info)
	_escorting = _escorting or fsm.is_in(&"truce")
	_jingle(KEYS_HIT_DB)
	if fsm.is_in(&"yanked"):
		_wince(info)


## 跪著的時候中槍：整個人縮一下。打中背後的電源再噴火花、冒一點煙。
func _wince(info: DamageInfo) -> void:
	if _wince_rest > 0.0:
		return
	_wince_left = WINCE
	_wince_rest = WINCE_REST
	Feel.shake_strength(1.6, 0.1, info.knockback.normalized())
	if info.part != &"chest":
		return
	var at := _parts_by_id[&"chest"].center() + Vector2(-facing * 7.0, -1.0)
	Fx.sparks(at, ThornStorm.BOLT_COLOR, 7, 190.0, 0.32, Vector2(-facing, -0.5).normalized(), 1.0)
	Fx.smoke(at, 1, 4.0, 0.7, 12.0)
	Fx.flash_light(at, ThornStorm.BOLT_COLOR, 60.0, 0.5, 0.16)
	Sfx.play(&"short_circuit", -12.0, 0.12)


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
	if _wince_left > 0.0 and fsm.is_in(&"yanked") and pattern.state_poses.has(&"wince"):
		_rig_input.action = pattern.state_poses[&"wince"]
		_rig_input.action_t = 1.0 - _wince_left / WINCE
	elif _flinch_left > 0.0 and pattern.state_poses.has(&"flinch"):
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
	elif _in_storm() and _kick_left > 0.0:
		_rig_input.action = &"thorn.shove"
		_rig_input.action_t = 1.0 - _kick_left / KICK_TIME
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
	if dark != null:
		_light_the_roof()
	if cut_box != null:
		cut_box.close()


func _bare_faced() -> bool:
	return true
