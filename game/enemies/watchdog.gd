class_name Watchdog
extends PatternBoss
## 迷你頭目「看門狗 CERBERUS」（第一章碼頭倉庫前廳；NE-606 改成三段，設計見 design/15-combat-feel/BOSS_REDESIGN.md 3.2）。
## 第一段「繞」：牠被拴著。人在橫梁上，牠從梁上撲過去；人在另一邊的地上，牠從梁底下鑽過去。上下各走一趟，鍊子就在梁上繞一圈（WatchdogChain）。
## 繞滿三圈，牠的頭被吊在梁邊，頸圈露出來。
## 第二段「安靜」：頸圈連感測器一起扯掉，牠看不到，只衝向聽到的聲音（WatchdogEars）；讓牠撞充電座兩次（WatchdogDock）。
## 第三段「跑」：牠拖著半截底座追出來，一路追到門口；鐵捲門（WatchdogShutter）砸下來壓住牠，背上的電源露出來，打壞就結束。
## 招式、階段、習慣與部位開關都在 data/bosses/watchdog.json；部位的骨頭與大小在 EnemyData 的 hurt_parts。
## 睡著直到玩家靠近，不鎖場、可以逃回街道。擊敗後升起隔牆（頻道 watchdog_gate），不結束關卡。
## 外觀是四足機械犬（零件式生物 art/creatures/watchdog.json，NE-218）：子彈從背上的砲塔射出，砲塔跟著目標轉。
## 外觀載入失敗時退回程式繪製與身體側邊的槍口，不會崩潰。

const TILE := 16.0
const TURRET := "turret"
## 砲塔的俯仰範圍（弧度，負的往上）：轉不到的角度就停在邊界，不會穿過自己的背或頭。
const TURRET_UP := -0.9
const TURRET_DOWN := 0.35
## 頸圈在身體中心前面多遠、離地多高。
const NECK := Vector2(36.0, -48.0)
## 從梁上撲過去：腳底最高離地多少、落地離梁心多遠、起跳至少離梁心多遠。
const VAULT_HEIGHT := 104.0
const VAULT_LAND := 84.0
const VAULT_FROM := 84.0
## 前腳壞了，第一下只撲得到這麼高：撞上橫梁滑下來，第二下才過得去。
const SHORT_HEIGHT := 40.0
## 人站在梁上：腳底離梁面這麼近、離梁心不超過半根梁再多這些。
const ON_BEAM := 26.0
const BEAM_SPARE := 10.0
## 兩招之間在離梁心這麼遠的地方等。
const WAIT_AT := 92.0
## 衝過頭被鍊子扯住多久；吊在梁邊多久沒人打掉頸圈就甩開一圈。
const YANK_TIME := 0.8
const CAUGHT_TIME := 8.0
## 吊住時頸圈離橫梁的端點多遠。
const HANG_OUT := 20.0
const COLLAR := &"collar"
const COLLAR_EVENT := &"collar"
const BAR_STEPS := 300
const GUN := &"gun_arm"
const LEG := &"front_leg"
const LEG_PIECE := "front_lower"
const SHORT_REST := 0.7
const TORN := {COLLAR: ["neck", "head"], GUN: [TURRET], LEG: ["front_upper"]}
const POWER := &"back_power"
const DOCK_EVENT := &"dock"
## 三段的編號（資料 phases 的順序）。
const BLIND := 1
const LOOSE := 2
## 第二段：沒聽到東西時慢慢走、走到了停一下；衝向聲音時離底座多遠才撞得動它。
const ROAM_SPEED := 34.0
const ROAM_PAUSE := Vector2(0.8, 2.0)
const RAM_RUN := 74.0
const NOSE := 46.0
const RAM_STAGGER := 2.1
## 撞歪過一次就認得底座：聲音不是從它後面這麼遠傳來的，就在前面煞住、低頭聞一聞。
const DOCK_BEYOND := 30.0
const BRAKE_FROM := 96.0
const BRAKE_GRIP := 900.0
const SNIFF_TIME := 1.1
const SNIFF_DROP := 0.4
## 聽到之後：耳朵先轉，過這麼久頭才歪過去，再過這麼久身體才轉。
const EAR_LEAD := 0.14
const BODY_TURN := 0.42
const EAR_TURN := 0.9
const HEAD_TILT := 0.4
const STIR_LIFT := 0.35
## 第三段：起跑、跳過貨櫃、咬到人之後停多久、旁邊爆炸頓多久。
const CHASE_ACCEL := 420.0
const HOP_MARGIN := 18.0
const HOP_AHEAD := 26.0
const HOP_MAX := 92.0
## 看過門怎麼掉：跑到門前這段距離先停下來伏低，再一口氣竄過去。
const DOOR_WARY := 220.0
## 牠鬆脫以後這麼久都沒有人動那扇門，門自己晃一下、響一聲。
const DOOR_STIRS := 30.0
const DOOR_STOP := Vector2(70, 118)
const DART_PAST := 104.0
## 牠站得比門下的地面高這麼多（在貨櫃上）就壓不到牠。
const PIN_ABOVE := 40.0
const BITE_REST := 1.0
const BITE_THROW := Vector2(300, -190)
const BLAST_LOUD := 1.5
const BLAST_REACH := 80.0
const BLAST_STAGGER := 0.9
const DRAG_SLACK := 46.0
## 壓在門底下多久沒被打壞就頂開；門壓在離地多高。
const PINNED_TIME := 8.0
## 換階段時她離門緣至少這麼遠：半個身體。
const BODY_CLEAR := 9.0
const PINNED_HEIGHT := 26.0
## 這些時候碰到牠不會受傷。
const HARMLESS: Array[StringName] = [&"dormant", &"asleep", &"sit", &"yanked", &"caught", &"pinned", &"phase_shift"]
## 睡著時看到她站著多久才醒。
const NOTICE_TIME := 0.3
## 睡得很淺：她靠近時每隔一會兒豎一次耳朵（x～y 秒），先給一點時間停下來，豎著的時候再動就醒。
const STIR_REACH := 190.0
const STIR_EVERY := Vector2(1.6, 2.8)
const STIR_TIME := 1.5
const STIR_GRACE := 0.45
const STIR_MOVE := 12.0
const RESTING := [&"dormant", &"asleep"]
## 哨子：坐下等多久。
const SIT_TIME := 8.0
## 在電話亭醒來：鏡頭先看一眼牠現在的樣子，按方向鍵就回來。
const LOOK_TIME := 1.6
## 會響的東西（NE-612）：聽到就先管它，過一陣子才會再上當，不能讓牠一直原地打轉。
## 秒數只在牠站著聽的時候算；已經動手的那一招一定對著聲音做完，才回頭找凜。
const HEARS_FOR := 3.5
const HEARS_EVERY := 9.0
## 站在橫梁上連開幾槍牠就去撞橫梁；隔多久沒開槍就不算；同一陣連發最快隔多久算一槍。
const BEAM_SHOTS := 3
const BEAM_MEMORY := 2.5
const BEAM_SHOT_GAP := 0.18
const BEAM_HOP := 24.0
## 第三段：每跑多遠踩一步、多遠以內聽得到、門片跟著震。
const STRIDE := 46.0
const STEPS_REACH := 620.0
## 臉上兩盞燈在頭骨座標的位置（小的、眼睛）；嘴在下顎骨座標的位置。
const LAMPS: Array[Vector2] = [Vector2(5.9, -2.6), Vector2(9.6, -4.6)]
const MOUTH := Vector2(13.0, 1.0)
## 剛瞎的時候頭慢慢轉：幅度、來回一趟幾秒。
const BLIND_SWEEP := 0.34
const BLIND_SWEEP_TIME := 2.6

## 這裡沒有橫梁（試招用的空場地）就是 null，照原本的鍊子打。
var chain: WatchdogChain
var _vault_to := 0.0
var _fell_short := false
var _under_to := 0.0
var _caught_left := 0.0
var _shown_bar := -1
var ears: WatchdogEars
var dock: WatchdogDock
var shutter: WatchdogShutter
## 頸圈在鍊子拉緊時就被打掉：牠還看得到，跳過第二段。
var _still_sees := false
var _roam_x := 0.0
var _roam_wait := 0.0
var _seek_from := 0.0
var _heard_side := 1
var _ear_angle := 0.0
var _head_angle := 0.0
var whistle: WatchdogWhistle
var _sit_left := 0.0
var _seen_for := 0.0
## 大於 0：耳朵豎著，還剩幾秒；小於 0：再過幾秒豎起來。
var _stir := -1.0
var _spared := false
## 上次死掉時的進度（restore_state 給的），場景擺好之後才套上去。
var _saved := {}
var _look_left := 0.0
var _pinned_left := 0.0
var _sniff_left := 0.0
var _braking := false
## 看過鐵捲門怎麼掉下來。
var _wary := false
var _snoring := false
var _sound: Node2D
var _hears_left := 0.0
var _deaf_left := 0.0
var _striking_sound := false
## 聽到的時候已經在撲凜：那一招不算，做完才輪到聲音。
var _was_striking := false
var _beam_shots := 0
var _beam_heard := 0.0
var _beam_hit := false
var _stride_left := 0.0
var _eye: Sprite2D
## 演到一片黑的時候先閉著。
var _eye_shut := false
## 換階段那一小段（NE-650）：會被吹倒的空罐、臉上兩盞燈各還剩多亮、罐子響了多久。
var _cans: Array[WatchdogCan] = []
var _can: WatchdogCan
var _lamps: Array[Sprite2D] = []
var _lamps_lit := [false, false]
var _pricked := -1.0
var _door_alone := 0.0


func _setup_states() -> void:
	super._setup_states()
	_hinted_back = true  # 戰鬥中不出字：哪裡打得穿從牠身上看
	_armor_hinted = true
	fsm.add(&"caught", _caught_tick, _caught_enter, _caught_exit)
	fsm.add(&"pinned", _pinned_tick, _pinned_enter, _pinned_exit)
	fsm.add(&"sit", _sit_tick, _sit_enter)
	fsm.add(&"asleep", func(_delta: float) -> void: velocity.x = 0.0)
	ears = WatchdogEars.new()
	add_child(ears)
	ears.setup(self)
	ears.active = true  # 睡著的時候也聽得到
	EventBus.world_noise.connect(_on_noise)
	EventBus.player_shot.connect(_on_player_shot)
	if contact != null:
		contact.struck.connect(func(_hurtbox: Hurtbox) -> void: _on_bite())
	var home := Vector2((float(pattern.hooks.get("home_tile", global_position.x / TILE)) + 0.5) * TILE, global_position.y)
	chain = WatchdogChain.new()
	add_child(chain)
	if not chain.setup(self, home, pattern.hooks):
		chain.queue_free()
		chain = null
		set_tag("collar_out", true)  # 空場地沒有橫梁、底座和門：照順序打部位就好
		set_tag("pinned", true)
		return
	global_position = home
	_anchor = home
	facing = -1
	chain.tightened.connect(_on_chain_moved)
	chain.slipped.connect(_on_chain_moved)
	chain.track(home, _neck_point())
	_armor_hinted = true  # 打起來時不出字：彈開的火花自己會說
	health.floor_health = health.max_health  # 打身體不會少：三段各由自己的事結束，最後打壞電源才倒下
	add_to_group(WorldState.GROUP)  # 要現在就登記：關卡同一格就會來還原，等場景擺好才登記會錯過
	_place_scene.call_deferred()


## 底座與鐵捲門放在場景裡：牠倒下之後還留在原地。
func _place_scene() -> void:
	dock = WatchdogDock.new()
	get_parent().add_child(dock)
	if not dock.setup():
		push_error("[Watchdog] 場景裡沒有充電座 %s，第二段改成直接進第三段" % WatchdogDock.PROP)
		dock.queue_free()
		dock = null
	shutter = WatchdogShutter.new()
	shutter.position = Vector2((float(pattern.hooks.get("shutter_tile", 10)) + 0.5) * TILE, _anchor.y)
	get_parent().add_child(shutter)
	shutter.fell.connect(_on_shutter_fell)
	shutter.hook_cut.connect(_on_hook_cut)
	whistle = WatchdogWhistle.new()
	get_parent().add_child(whistle)
	if not whistle.setup(self):
		whistle.queue_free()
		whistle = null
	for tile: float in pattern.hooks.get("can_tiles", []):
		var can := WatchdogCan.new()
		can.position = Vector2(tile * TILE, _anchor.y)
		get_parent().add_child(can)
		_cans.append(can)
	_apply_saved()


func _neck_point() -> Vector2:
	var bone := creature.joint_of("neck") if creature != null else null
	return bone.global_position if bone != null else global_position + Vector2(facing * NECK.x, NECK.y)


func _physics_process(delta: float) -> void:
	_tick_lure(delta)
	super._physics_process(delta)
	_snore((entrance == null or not entrance.playing) and (fsm.is_in(&"dormant") and _stir <= 0.0 or fsm.is_in(&"asleep")) and not _dying)
	if chain == null or _dying:
		return
	if contact != null:
		# 撞橫梁的那一跳不咬人：隔著鋼梁碰不到上面的她。
		contact.active = not HARMLESS.has(fsm.current) and not is_opening() and not (_move_id == &"beam" and fsm.is_in(&"act"))
	if _look_left > 0.0:
		_look_back(delta)
	if _spared:
		return
	ears.tick(delta, _player())
	_beam_heard = maxf(0.0, _beam_heard - delta)
	if phase > 0:
		_follow_dock(delta)
		_mind_door(delta)
		return
	_hold_back()
	chain.track(global_position, _neck_point())
	if chain.is_caught() and is_on_floor() and not fsm.is_in(&"caught") and not fsm.is_in(&"phase_shift"):
		fsm.transition(&"caught")
	_show_progress()


func _snore(on: bool) -> void:
	if on == _snoring:
		return
	_snoring = on
	if on:
		Ambience.prop_loops.add(self, &"snore")
	else:
		Ambience.prop_loops.remove(self, &"snore")


## 頸圈到不了鍊子外面：到底就停住。
func _hold_back() -> void:
	var side := chain.side_of(global_position.x)
	var beyond := (global_position.x + facing * NECK.x - chain.limit_x(side)) * side
	# 進場短片（NE-638）的鍊子演得短一點：走到底再過去就碰到貨櫃了。
	chain.taut = beyond > -2.0 or entrance != null and entrance.playing and entrance.is_cameo() and entrance.pose() in [&"yanked", &"strain"]
	if beyond > 0.0 and is_on_floor():
		global_position.x -= side * minf(beyond, 3.0)
		if velocity.x * side > 0.0:
			velocity.x = 0.0


func _player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func _is_blind() -> bool:
	return phase == BLIND and not _still_sees and chain != null


## 第二段鍊子直接接在底座上；第三段拖著拔起來的那半截。
func _follow_dock(delta: float) -> void:
	if dock == null:
		return
	dock.drag(_neck_point(), DRAG_SLACK, _anchor.y, delta)
	chain.tie(dock.ring(), _neck_point(), dock.state == WatchdogDock.State.TORN)
	if phase == BLIND and is_on_floor():
		var side := 1 if global_position.x > _anchor.x else -1
		var beyond := (global_position.x + facing * NECK.x - (_anchor.x + side * pattern.leash_length)) * side
		if beyond > 0.0:
			global_position.x -= side * minf(beyond, 3.0)


func _on_chain_moved(_half_turns: int) -> void:
	_ring_shake = 1.0
	_show_progress()


# ---------------------------------------------------------------------------
# 往哪裡走
# ---------------------------------------------------------------------------

func _on_beam(target: Node2D) -> bool:
	return absf(target.global_position.x - chain.beam_x()) < chain.beam_half() + BEAM_SPARE and target.global_position.y < chain.beam_top() + ON_BEAM


func _side() -> int:
	return chain.side_of(global_position.x)


## 身體中心在 side 這一邊最遠站到哪裡（頭朝外）。
func _stand_limit(side: int, halves: int) -> float:
	return chain.beam_x() + side * (chain.reach(halves) - NECK.x)


func choose_move() -> StringName:
	if chain != null and phase == LOOSE:
		_last_move = &"chase"
		return &"chase"
	var move := _chain_move()
	if move == &"" and is_lured() and (current_phase()["moves"] as Array).has(&"lunge") and _move_usable(&"lunge"):
		move = &"lunge"
	if move == &"":
		return super.choose_move()
	_last_move = move
	return move


## 人在梁上就從上面過、在另一邊的地上而且構得到就從底下鑽；其他時候照習慣。
func _chain_move() -> StringName:
	var target := _target()
	if chain == null or target == null or phase > 0:
		return &""
	var moves := available_moves()
	if _on_beam(target):
		return &"over" if moves.has(&"over") else &""
	var side := _side()
	var past := (chain.beam_x() - target.global_position.x) * side
	var far := chain.reach(chain.halves_after(-side, false))
	if moves.has(&"under") and past > 0.0 and past < far + NECK.x and absf(target.global_position.y - global_position.y) < 48.0:
		return &"under"
	return &""


## 等的時候留在梁的一邊，隔著起跳的距離；人在同一邊就照平常逼近。
func _idle_speed(target: Node2D) -> float:
	if chain == null or target == null or not is_leashed():
		return super._idle_speed(target)
	var side := _side()
	if chain.side_of(target.global_position.x) == side and not _on_beam(target):
		return super._idle_speed(target)
	var away := minf(WAIT_AT, chain.reach() + NECK.x)
	var goal := chain.beam_x() + side * away - global_position.x
	return signf(goal) * data.move_speed * IDLE_SPEED_SCALE * _speed() if absf(goal) > HOME_TOLERANCE else 0.0


## 同一邊的撲咬不越過橫梁，往外最遠到鍊子拉直。
func _leash_limit(direction: int) -> float:
	if chain == null or phase > 0:
		return super._leash_limit(direction)
	var side := _side()
	return chain.limit_x(side) - side * NECK.x if direction == side else chain.beam_x() + side * (NECK.x + 8.0)


func _within_leash(x: float) -> bool:
	return absf(x - chain.beam_x()) <= chain.reach() + pattern.close_range if chain != null else super._within_leash(x)


func _implements_kind(kind: StringName) -> bool:
	return kind in [&"over", &"under", &"seek", &"chase", &"dart", &"beam"]


## 這兩招只由 _chain_move 選。
func _custom_move_usable(_id: StringName, _kind: StringName) -> bool:
	return false


func _custom_windup_enter(kind: StringName) -> void:
	if kind == &"seek":
		_seek_enter()
		return
	if kind == &"beam":
		_beam_shots = 0
		facing = 1 if chain.beam_x() > global_position.x else -1
		Sfx.play(&"growl", -4.0)
		return
	if kind == &"chase" or kind == &"dart":
		velocity.x = 0.0
		return
	if kind != &"over" and kind != &"under":
		return
	var side := _side()
	facing = -side
	var limit := _stand_limit(-side, chain.halves_after(-side, kind == &"over"))
	if kind == &"over":
		var land := chain.beam_x() - side * VAULT_LAND
		_vault_to = maxf(land, limit) if side > 0 else minf(land, limit)
		return
	_under_to = limit
	var target := _target()
	if target != null:
		var goal := target.global_position.x - side * _param("overshoot", 24.0)
		_under_to = maxf(goal, limit) if side > 0 else minf(goal, limit)
	# 至少整個身體過了梁，不停在梁底下。
	var least := chain.beam_x() - side * NECK.x
	_under_to = minf(_under_to, least) if side > 0 else maxf(_under_to, least)


## 離梁太近跳不過去：蓄力的時候先往後退。
func _custom_windup_tick(kind: StringName, _delta: float) -> void:
	if kind == &"seek":
		_seek_listen()
		return
	if kind == &"over" and absf(global_position.x - chain.beam_x()) < VAULT_FROM:
		velocity.x = _side() * _param("back_speed", 90.0)


func _custom_act_enter(kind: StringName) -> void:
	Fx.dust(global_position, 8, 90.0)
	Sfx.play(&"dash", -4.0)
	_seek_from = global_position.x
	_braking = false
	_beam_hit = false
	if kind == &"chase" and contact != null:
		contact.knockback_override = BITE_THROW
	if kind == &"dart":
		velocity = Vector2(facing * _param("speed", 380.0), -_param("lift", 210.0))
	if kind == &"over":
		_fell_short = is_part_broken(LEG) and not _fell_short
		if _fell_short:
			_vault_to = chain.beam_x() + _side() * (chain.beam_half() + NECK.x)
		var up := sqrt(2.0 * _gravity * (SHORT_HEIGHT if _fell_short else VAULT_HEIGHT))
		velocity = Vector2((_vault_to - global_position.x) * _gravity / (2.0 * up), -up)


func _custom_act_tick(kind: StringName, delta: float) -> void:
	if kind == &"seek":
		_seek_tick()
		return
	if kind == &"chase":
		_chase_tick(delta)
		return
	if kind == &"beam":
		_beam_tick()
		return
	if kind == &"dart":
		if fsm.time_in_state >= POUNCE_MIN_AIR and is_on_floor() and (global_position.x - shutter.global_position.x) * facing > DART_PAST or is_on_wall() or fsm.time_in_state > 1.2:
			fsm.transition(&"recover")
		return
	if kind == &"over":
		if fsm.time_in_state >= POUNCE_MIN_AIR and is_on_floor():
			velocity.x = 0.0
			SlamFx.land(global_position, data.body_size.x * 0.6)
			Sfx.play(&"land_metal", -2.0)
			if _fell_short:
				_queue_stagger(SHORT_REST, &"landing")
			else:
				fsm.transition(&"recover")
		return
	var left := _under_to - global_position.x
	if absf(left) <= 2.0 or is_on_wall() or fsm.time_in_state > 1.6 or left * facing < 0.0:
		velocity.x = 0.0
		if chain.taut and not chain.is_caught():
			_yank_back()
		else:
			fsm.transition(&"recover")
		return
	velocity.x = signf(left) * minf(_param("speed", 340.0) * _speed(), absf(left) / maxf(delta, 0.0001))


## 她站在橫梁上連開好幾槍：衝過去用頭把橫梁撞開，站在上面的人就掉下來。
func _on_player_shot(_muzzle_at: Vector2) -> void:
	var player := _player()
	if chain == null or phase == LOOSE or player == null or chain.is_swinging() or not _on_beam(player) or _beam_heard > BEAM_MEMORY - BEAM_SHOT_GAP:
		return
	_beam_shots = _beam_shots + 1 if _beam_heard > 0.0 else 1
	_beam_heard = BEAM_MEMORY


func _wants_beam() -> bool:
	var player := _player()
	return _beam_shots >= BEAM_SHOTS and _beam_heard > 0.0 and not chain.is_swinging() and player != null and _on_beam(player)


func _beam_tick() -> void:
	var left := (chain.beam_x() - global_position.x) * facing - NECK.x
	if _beam_hit:
		if is_on_floor():
			fsm.transition(&"recover")
		return
	if is_on_floor():
		if left > chain.beam_half() + BEAM_HOP and fsm.time_in_state < 1.4 and not is_on_wall():
			velocity.x = facing * _param("speed", 330.0)
			return
		velocity = Vector2(facing * _param("speed", 330.0) * 0.6 if left > 0.0 else 0.0, -sqrt(2.0 * _gravity * BEAM_HOP))
	if left <= chain.beam_half() - 4.0 or fsm.time_in_state > 1.8:
		_beam_hit = true
		velocity.x = -facing * 110.0
		chain.knock(facing)
		var player := _player()
		if player != null and _on_beam(player):
			player.velocity.y = minf(player.velocity.y, -70.0)


## 衝到鍊子盡頭：頸圈被扯住，露出來一下。
func _yank_back() -> void:
	chain.jerk(global_position)
	_ring_shake = 1.0
	Feel.shake_strength(3.0, 0.2)
	_queue_stagger(YANK_TIME, &"yanked")
	set_tag("collar_out", true)


func _yanked_exit() -> void:
	super._yanked_exit()
	set_tag("collar_out", false)


# ---------------------------------------------------------------------------
# 被吊在梁邊、頸圈扯掉
# ---------------------------------------------------------------------------

func _caught_enter() -> void:
	_caught_left = CAUGHT_TIME
	facing = _side()
	set_tag("collar_out", true)
	Feel.shake_strength(4.0, 0.3)
	Sfx.play(&"growl", -2.0)


## 頸圈被拖到橫梁邊上，前半身懸空。
func _caught_tick(delta: float) -> void:
	var hang := chain.beam_x() + facing * (chain.beam_half() + HANG_OUT - NECK.x)
	velocity.x = clampf((hang - global_position.x) * 9.0, -260.0, 260.0)
	_caught_left -= delta
	if _caught_left <= 0.0:
		chain.shake_loose()
		fsm.transition(&"idle")


func _caught_exit() -> void:
	set_tag("collar_out", false)


## 頸圈露出來的時候，從上面或旁邊打都打得到：頭與砲塔不擋在前面。
func _refresh_parts() -> void:
	super._refresh_parts()
	if chain == null or not is_part_open(COLLAR):
		return
	for id: StringName in _parts_by_id:
		if id != COLLAR:
			_parts_by_id[id].enabled = false


func _on_part_broken(id: StringName) -> void:
	super._on_part_broken(id)
	var at := _parts_by_id[id].center() if _parts_by_id.has(id) else _center()
	Fx.sparks(at, Palette.WARNING, 12, 200.0, 0.4, Vector2(-facing, -0.8), 1.0, 300.0)
	Sfx.play(&"crate_break", -4.0)
	match id:
		GUN:
			_shift_blast(TURRET)
			if creature != null:
				creature.drop_part(TURRET, -facing * 130.0)
			_show_torn(id)
		LEG:
			if creature != null:
				creature.drop_part(LEG_PIECE, facing * 110.0)
			_show_torn(id)
		COLLAR:
			_show_torn(id)
			_tear_collar()
		POWER:
			health.floor_health = 0
			health.take_damage(DamageInfo.create(health.max_health * 2, Combat.Team.PLAYER, POWER))


## 斷掉的地方換成斷口：頸圈連眼睛一起扯掉，砲塔剩底座，前腳剩半截。
func _show_torn(id: StringName) -> void:
	if creature != null:
		for part_name: String in TORN.get(id, []):
			creature.show_torn(part_name)


## 頸圈連眼睛上的感測器一起扯掉。吊滿三圈才扯得乾淨；搶先打掉的話牠還看得到，鍊子也跟著斷。
func _tear_collar() -> void:
	if chain == null:
		finish_phase(COLLAR_EVENT)
		finish_phase(DOCK_EVENT)
		return
	_still_sees = not chain.is_caught()
	chain.unwind()
	ears.active = not _still_sees
	ears.forget()
	if dock != null:
		dock.listen(not _still_sees)
	finish_phase(COLLAR_EVENT, not _still_sees)
	if _still_sees or dock == null:
		if dock != null:
			chain.cut_free()
		finish_phase(DOCK_EVENT)


# ---------------------------------------------------------------------------
# 第二段：安靜
# ---------------------------------------------------------------------------

func _face_target() -> void:
	if not _is_blind():
		super._face_target()


## 聽到聲音才動；平常在鍊子的範圍裡慢慢走，走一段停一下。
func _idle_tick(delta: float) -> void:
	if chain != null and phase != LOOSE and _wants_beam():
		_move_id = &"beam"
		_last_move = _move_id
		_start_move()
		return
	if not _is_blind():
		super._idle_tick(delta)
		return
	if ears.has_clue() and ears.fresh and _retreat_left <= 0.0:
		ears.fresh = false
		_move_id = &"seek" if is_opening() or absf(ears.at.x - _anchor.x) < pattern.leash_length + NOSE else (&"missiles" if is_part_broken(GUN) else &"burst")
		_last_move = _move_id
		_start_move()
		return
	_retreat_left = maxf(0.0, _retreat_left - delta)
	_roam_wait -= delta
	var left := _roam_x - global_position.x
	if absf(left) < 5.0:
		velocity.x = move_toward(velocity.x, 0.0, IDLE_ACCEL * delta)
		if _roam_wait <= 0.0:
			_pick_roam()
		return
	facing = 1 if left > 0.0 else -1
	velocity.x = move_toward(velocity.x, signf(left) * ROAM_SPEED * (2.6 if _retreat_left > 0.0 else 1.0), IDLE_ACCEL * delta)


func _pick_roam() -> void:
	var near := _anchor.x - 70.0
	var far := _anchor.x - pattern.leash_length + NECK.x + 12.0
	_roam_x = far if global_position.x > (near + far) * 0.5 else near
	_roam_wait = randf_range(ROAM_PAUSE.x, ROAM_PAUSE.y) + absf(_roam_x - global_position.x) / ROAM_SPEED


func _seek_enter() -> void:
	velocity.x = 0.0
	_heard_side = 1 if ears.at.x > global_position.x else -1


## 耳朵先轉、頭歪過去，身體最後才轉；這中間又有聲音就改聽新的。
func _seek_listen() -> void:
	velocity.x = 0.0
	if _wants_beam():
		_move_id = &"beam"  # 不用再聽了，就在頭上
		_start_move()
		return
	if ears.fresh:
		ears.fresh = false
		_heard_side = 1 if ears.at.x > global_position.x else -1
		_telegraph_left = maxf(_telegraph_left, BODY_TURN)
	if telegraph_seconds(_move_id) - _telegraph_left >= BODY_TURN or _telegraph_left < 0.12:
		facing = _heard_side


## 衝向聲音：路上有底座就撞上去；助跑不夠只是頂一下。
func _seek_tick() -> void:
	var speed := _param("speed", 400.0) * _speed()
	velocity.x = facing * speed
	var nose := global_position.x + facing * NOSE
	if dock != null and dock.state != WatchdogDock.State.TORN:
		var edge := dock.center().x - facing * 20.0
		if dock.state == WatchdogDock.State.LOOSE and (dock.center().x - _seek_from) * facing > 0.0 and (ears.at.x - dock.center().x) * facing < DOCK_BEYOND \
				and (edge - nose) * facing < BRAKE_FROM:
			_braking = true
		if _braking:
			_brake(edge - nose)
			return
		if (nose - edge) * facing >= 0.0 and (_seek_from - edge) * facing < 0.0:
			velocity.x = 0.0
			if absf(global_position.x - _seek_from) >= RAM_RUN:
				_ram_dock()
			else:
				fsm.transition(&"recover")
			return
	if is_on_wall():
		_crash(1.0)
		return
	var end := _anchor.x + facing * pattern.leash_length - facing * NECK.x
	if (global_position.x - end) * facing >= 0.0:
		global_position.x = end
		_yank_back()
		set_tag("collar_out", false)
		return
	if (global_position.x + facing * NOSE * 0.5 - ears.at.x) * facing >= 0.0 or fsm.time_in_state > 1.6:
		velocity.x = facing * 60.0
		fsm.transition(&"recover")


## 認得底座了：四隻腳煞住，刮出一路灰，停在它前面低頭聞。
func _brake(room: float) -> void:
	var left := maxf(0.0, room * facing - 6.0)
	velocity.x = facing * minf(_param("speed", 400.0) * _speed(), sqrt(2.0 * BRAKE_GRIP * left))
	if Engine.get_physics_frames() % 4 == 0 and absf(velocity.x) > 60.0:
		Fx.dust(global_position + Vector2(facing * 26.0, 0.0), 3, 60.0)
	if left > 2.0:
		return
	velocity.x = 0.0
	_sniff_left = SNIFF_TIME
	ears.forget()
	Sfx.play(&"growl", -8.0)
	fsm.transition(&"recover")


func _ram_dock() -> void:
	Feel.shake_strength(7.0, 0.4)
	velocity.x = -facing * 90.0
	var torn := dock.ram(facing) == WatchdogDock.State.TORN
	ears.forget()
	_retreat_left = 1.6
	_roam_x = _anchor.x - pattern.leash_length + NECK.x + 12.0
	_show_progress()
	if torn:
		ears.active = false
		finish_phase(DOCK_EVENT)
	else:
		_queue_stagger(RAM_STAGGER, &"crash")


## 看不到人：槍與飛彈都打向最後聽到的地方。
func _target_point() -> Vector2:
	return ears.at + Vector2(0.0, -12.0) if _is_blind() and ears.has_clue() else super._target_point()


func _plan_missiles() -> void:
	super._plan_missiles()
	if not _is_blind() or not ears.has_clue() or _marks.is_empty():
		return
	var middle := _marks[_marks.size() / 2]
	var shift := _floor_at(Vector2(ears.at.x, ears.at.y - 4.0)) - middle
	for i in _marks.size():
		_marks[i] = _floor_at(Vector2(_marks[i].x + shift.x, ears.at.y - 4.0))


# ---------------------------------------------------------------------------
# 會響的東西：第一段把聲音當成目標（照樣會繞過橫梁），第二段就是一聲很大的聲音，第三段只追著人跑
# ---------------------------------------------------------------------------

func lure_to(point: Vector2, seconds: float) -> bool:
	if _dying or _spared or phase == LOOSE or fsm.current in [&"dormant", &"intro", &"phase_shift", &"sit", &"caught"] or _deaf_left > 0.0 \
			or not point.is_finite() or seconds <= 0.0:
		return false
	_deaf_left = HEARS_EVERY
	if _is_blind():
		ears.hear(point, 1.0)
		return true
	if _sound == null:
		_sound = Node2D.new()
		_sound.top_level = true
		add_child(_sound)
	_sound.global_position = point
	_target_ref = weakref(_sound)
	_striking_sound = false
	_was_striking = fsm.is_in(&"windup") or fsm.is_in(&"act")
	_hears_left = minf(seconds, HEARS_FOR)
	return true


func is_lured() -> bool:
	return _hears_left > 0.0


func _tick_lure(delta: float) -> void:
	_deaf_left = maxf(0.0, _deaf_left - delta)
	if _hears_left <= 0.0:
		return
	if phase > 0 and chain != null:
		_hears_left = 0.0
	elif fsm.is_in(&"windup") or fsm.is_in(&"act"):
		_striking_sound = not _was_striking
	else:
		_was_striking = false
		if _striking_sound:
			_hears_left = 0.0
		elif fsm.is_in(&"idle"):
			_hears_left -= delta
	if _hears_left <= 0.0:
		_target_ref = null


# ---------------------------------------------------------------------------
# 第三段：跑
# ---------------------------------------------------------------------------

func _chase_tick(delta: float) -> void:
	var target := _player()
	if target == null or target.is_dead():
		velocity.x = move_toward(velocity.x, 0.0, CHASE_ACCEL * delta)
		return
	var away := target.global_position.x - global_position.x
	if absf(away) > 14.0 and is_on_floor():
		facing = 1 if away > 0.0 else -1
	var pace := _param("speed", 190.0) * (_param("limp", 0.84) if is_part_broken(LEG) else 1.0) * (_param("seeing", 1.18) if _still_sees else 1.0)
	velocity.x = move_toward(velocity.x, facing * pace, CHASE_ACCEL * delta)
	if not is_on_floor():
		return
	_stride_left -= absf(velocity.x) * delta
	if _stride_left <= 0.0:
		_stride_left = STRIDE
		_heavy_step(absf(away))
	var door := (shutter.global_position.x - global_position.x) * facing
	if _wary and shutter.is_hanging() and door > DOOR_STOP.x and door < DOOR_STOP.y and absf(away) > door:
		_move_id = &"dart"
		_start_move()
		return
	var wall := _wall_ahead(facing, HOP_AHEAD)
	var above := global_position.y - target.global_position.y
	if is_finite(wall):
		_hop(_height_of(wall + facing * 3.0) + HOP_MARGIN)
	elif above > 30.0 and absf(away) < 70.0:
		_hop(above + HOP_MARGIN)


## 還在暗處就先聽到腳步：越近越重，掛著的門片跟著抖、掉灰。
func _heavy_step(distance: float) -> void:
	var near := 1.0 - clampf(distance / STEPS_REACH, 0.0, 1.0)
	if near <= 0.0:
		return
	Sfx.play(&"step_metal", lerpf(-22.0, -3.0, near), 0.05, 0, 0.62)
	shutter.tremble(near)


## 前面那個東西的頂端離腳底多高。
func _height_of(x: float) -> float:
	_floor_ray.from = Vector2(x, global_position.y - HOP_MAX)
	_floor_ray.to = Vector2(x, global_position.y - 2.0)
	_floor_ray.collision_mask = collision_mask
	var hit := get_world_2d().direct_space_state.intersect_ray(_floor_ray)
	return global_position.y - (hit["position"] as Vector2).y if not hit.is_empty() else HOP_MAX


func _hop(height: float) -> void:
	velocity.y = -sqrt(2.0 * _gravity * clampf(height, 20.0, HOP_MAX + HOP_MARGIN))
	Fx.dust(global_position, 6, 80.0)
	Sfx.play(&"dash", -6.0)


## 旁邊爆炸：頓一下。
func _on_noise(at: Vector2, loudness: float) -> void:
	if chain != null and phase == LOOSE and loudness >= BLAST_LOUD and fsm.is_in(&"act") and at.distance_to(_center()) < BLAST_REACH \
			and at.distance_to(shutter.global_position) > 20.0:
		_queue_stagger(BLAST_STAGGER, &"environment")


## 咬到人：把她往前甩出去，牠停一下再追。
func _on_bite() -> void:
	if phase == LOOSE and chain != null and fsm.is_in(&"act"):
		_queue_stagger(BITE_REST, &"bite")


## 門在牠眼前動過：之後不再直直從底下跑過去。
func _on_hook_cut(_index: int) -> void:
	_door_alone = 0.0
	if phase == LOOSE and not _dying and not _wary and absf(global_position.x - shutter.global_position.x) < DOOR_WARY and shutter.is_hanging():
		_learn_door()


func _mind_door(delta: float) -> void:
	if phase != LOOSE or beat() != null or not shutter.is_hanging() or fsm.is_in(&"dormant") or fsm.is_in(&"asleep"):
		return
	_door_alone += delta
	if _door_alone >= DOOR_STIRS:
		_door_alone = 0.0
		shutter.stir()


func _learn_door() -> void:
	_wary = true
	Sfx.play(&"growl", -4.0)


## 砸在後半身就是後腿先軟。
func _environment_pose(info: DamageInfo) -> StringName:
	return &"environment_rear" if (info.origin.x - global_position.x) * facing < 0.0 else super(info)


func _on_shutter_fell() -> void:
	if phase == LOOSE and not _dying and not _wary:
		_learn_door()
	if phase == LOOSE and not _dying and not fsm.is_in(&"dormant") and absf(global_position.x - shutter.global_position.x) < shutter.half_width() + 16.0 \
			and shutter.global_position.y - global_position.y < PIN_ABOVE:
		fsm.transition(&"pinned")


func _pinned_enter() -> void:
	_pinned_left = PINNED_TIME
	velocity = Vector2.ZERO
	velocity.y = 200.0
	shutter.rest_on(PINNED_HEIGHT, _parts_by_id[POWER].center().x if _parts_by_id.has(POWER) else global_position.x)
	shutter.hold(true)
	set_tag("pinned", true)
	Sfx.play(&"growl", 0.0)


func _pinned_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	_pinned_left -= delta
	if _pinned_left <= 0.0:
		shutter.shove_off()
		_queue_stagger(0.5, &"environment")


func _pinned_exit() -> void:
	set_tag("pinned", false)
	shutter.hold(false)


# ---------------------------------------------------------------------------
# 睡著、哨子
# ---------------------------------------------------------------------------

func truce_states() -> Array:
	return RESTING


## 蹲著走過去不會吵醒牠；站著走進牠看得到的地方、或附近有聲音就醒。感測器已經扯掉的話只聽聲音。
func _dormant_tick(delta: float) -> void:
	velocity.x = 0.0
	if chain == null:
		super._dormant_tick(delta)
		return
	var target := _player()
	if target == null:
		return
	var seen := target.is_on_floor() and not target.is_crouching and not _is_blind() and _can_see_target(pattern.wake_range, 140.0)
	_seen_for = _seen_for + delta if seen else 0.0
	var heard := ears.has_clue() and ears.at.distance_to(global_position) < pattern.wake_range
	if heard or _seen_for > NOTICE_TIME or _stirred_by(target, delta):
		_meet()


## 耳朵豎著的時候她還在動。
func _stirred_by(target: Player, delta: float) -> bool:
	if absf(target.global_position.x - global_position.x) > STIR_REACH:
		_stir = minf(_stir, -0.6)
		return false
	if _stir > 0.0:
		_stir -= delta
		if _stir <= 0.0:
			_stir = -randf_range(STIR_EVERY.x, STIR_EVERY.y)
		return _stir > 0.0 and _stir < STIR_TIME - STIR_GRACE and absf(target.velocity.x) > STIR_MOVE
	_stir += delta
	if _stir >= 0.0:
		_stir = STIR_TIME
		Sfx.play(&"growl", -16.0)
	return false


func is_stirring() -> bool:
	return _stir > 0.0 and fsm.is_in(&"dormant")


## 倉庫裡的鍊子沒有斷：牠拖著底座走。
func _snap_chain() -> void:
	if chain == null:
		super._snap_chain()


func is_sitting() -> bool:
	return fsm.is_in(&"sit")


func is_spared() -> bool:
	return _spared


func has_dock() -> bool:
	return dock != null and dock.state != WatchdogDock.State.TORN


## 聽到哨子：不管在做什麼都坐下。
func sit() -> void:
	if _dying or _spared or fsm.is_in(&"caught") or fsm.is_in(&"pinned"):
		return
	_wake()
	fsm.transition(&"sit")


func _sit_enter() -> void:
	velocity.x = 0.0
	_sit_left = SIT_TIME
	_face_target()


func _sit_tick(delta: float) -> void:
	velocity.x = 0.0
	_sit_left -= delta
	if _sit_left <= 0.0:
		ears.forget()
		fsm.transition(&"idle")


## 電源關掉：牠趴下去睡著，隔牆打開，這一場到此為止。
func shut_down() -> void:
	if _spared or _dying:
		return
	_rest_for_good()
	EventBus.boss_bar_closed.emit()
	EventBus.mechanism_toggled.emit(pattern.gate_channel, true)
	var message := pattern.unlock_message_for(Story.language)
	if not message.is_empty():
		EventBus.toast_requested.emit(message)


func _rest_for_good() -> void:
	_spared = true
	ears.active = false
	fsm.transition(&"asleep")
	hurtbox.set_deferred(&"monitorable", false)
	for id in _parts_by_id:
		_parts_by_id[id].set_deferred(&"monitorable", false)


func completed_channel() -> StringName:
	return pattern.gate_channel if _spared and pattern != null else super.completed_channel()


# ---------------------------------------------------------------------------
# 死掉重來：打壞的部位、底座與第幾段都留著，鍊子繞的圈數歸零
# ---------------------------------------------------------------------------

func state_key() -> String:
	return RunSnapshot.BOSS_KEY + "watchdog"


func capture_state() -> Variant:
	if not _saved.is_empty():
		return _saved  # 還沒套上去就又要存：原樣留著
	var broken: Array[String] = []
	for id in _broken:
		broken.append(String(id))
	return {"phase": phase, "broken": broken, "dock": dock.state if dock != null else 0, "sees": _still_sees, "spared": _spared,
			"taken": whistle != null and whistle.taken, "blown": whistle != null and whistle.blown}


func restore_state(state: Variant) -> void:
	if not state is Dictionary:
		push_error("[Watchdog] 存下來的進度不是字典（%s），從頭開始" % type_string(typeof(state)))
		return
	_saved = state
	if shutter != null:
		_apply_saved()


func _apply_saved() -> void:
	if _saved.is_empty() or _awake:
		return
	var state := _saved
	_saved = {}
	if shutter != null:
		shutter.slip(true)  # 她來過了，門早就滑下來了
	if whistle != null:
		whistle.restore(bool(state.get("taken", false)), bool(state.get("blown", false)))
	for id: Variant in state.get("broken", []):
		_lose_part(StringName(str(id)))
	_still_sees = bool(state.get("sees", false))
	if dock != null:
		dock.restore(int(state.get("dock", 0)))
	_apply_phase(int(state.get("phase", 0)), false)
	if phase == BLIND and dock != null:
		dock.listen(true)
	if phase > 0 and not _cans.is_empty():
		_pick_can().flatten()
	if phase == LOOSE and shutter != null:
		shutter.sag(true)
	if bool(state.get("spared", false)):
		_rest_for_good()
	elif not _broken.is_empty() or phase > 0:
		_look_left = LOOK_TIME


## 之前就壞掉的部位：直接少掉，不演出。
func _lose_part(id: StringName) -> void:
	if not pattern.parts_break.has(id) or id == POWER:
		return
	_broken[id] = true
	if creature != null:
		for part_name: String in pattern.parts_break[id]["hide"]:
			creature.set_part_hidden(part_name, true)
	_show_torn(id)
	set_tag("%s_broken" % id, true)


func _look_back(delta: float) -> void:
	var camera := get_viewport().get_camera_2d() as LevelCamera
	if camera == null or GameplayLock.is_locked():
		return
	var middle := Vector2((_anchor.x + global_position.x) * 0.5, _anchor.y)
	if _look_left == LOOK_TIME and not camera.acquire_presentation_focus(self, camera.dialogue_point(middle.x, middle.y)):
		return
	_look_left -= delta
	if _look_left <= 0.0 or absf(Input.get_axis(&"move_left", &"move_right")) > 0.3:
		_look_left = 0.0
		camera.release_presentation_focus(self)


# ---------------------------------------------------------------------------
# 血條：三段各三分之一，顯示場上的進度，不是體力
# ---------------------------------------------------------------------------

func _show_boss_bar(display_name: String) -> void:
	if chain == null:
		super._show_boss_bar(display_name)
		return
	_shown_bar = -1
	EventBus.boss_started.emit(display_name, BAR_STEPS)
	EventBus.boss_phase_marks_changed.emit(_boss_bar_phase_marks())
	_show_progress()


func _show_progress() -> void:
	if not _awake or chain == null:
		return
	var done := float(phase)
	match phase:
		0:
			done += 0.75 * chain.half_turns / WatchdogChain.CAUGHT + 0.25 * (1.0 - part_ratio(COLLAR))
		BLIND:
			done += 0.5 * dock.state if dock != null else 0.0
		LOOSE:
			done += 1.0 - part_ratio(POWER)
	var left := maxi(0 if _dying else 1, roundi(BAR_STEPS * (1.0 - done / 3.0)))
	if left != _shown_bar:
		_shown_bar = left
		EventBus.boss_health_changed.emit(left, BAR_STEPS)


func _boss_bar_phase_marks() -> PackedFloat64Array:
	return PackedFloat64Array([2.0 / 3.0, 1.0 / 3.0])


func _on_health_changed(_current: int, _maximum: int) -> void:
	_show_progress()


## 看得到的部位少一塊耐久，血條跟著動。
func _on_part_worn(info: DamageInfo, id: StringName) -> void:
	super._on_part_worn(info, id)
	_show_progress()


# ---------------------------------------------------------------------------
# 外觀
# ---------------------------------------------------------------------------

func _draw_leash(straining := false) -> void:
	if chain == null:
		super._draw_leash(straining)


## 第二段：耳朵先轉向聲音，頭再歪過去（骨頭的姿勢照常，這裡疊上去）。
func _drive_creature(delta: float) -> void:
	super._drive_creature(delta)
	if creature == null:
		return
	_light_eye()
	if beat() != null and beat().playing and is_finite(beat().elapsed()):
		_act_beat(delta)
		return
	if _move_id == &"beam" and fsm.is_in(&"windup"):
		_ear_angle = lerpf(_ear_angle, EAR_TURN, minf(1.0, delta * 22.0))
		_head_angle = lerpf(_head_angle, -HEAD_TILT, minf(1.0, delta * 12.0))
		_turn_ears()
		return
	if is_stirring():
		_ear_angle = lerpf(_ear_angle, -EAR_TURN, minf(1.0, delta * 20.0))
		_head_angle = lerpf(_head_angle, -STIR_LIFT, minf(1.0, delta * 7.0))
		_turn_ears()
		return
	if _sniff_left > 0.0:
		_sniff_left -= delta
		_ear_angle = lerpf(_ear_angle, 0.3 * sin(_anim_time * 9.0), minf(1.0, delta * 12.0))
		_head_angle = lerpf(_head_angle, SNIFF_DROP + 0.08 * sin(_anim_time * 13.0), minf(1.0, delta * 10.0))
		_turn_ears()
		return
	var listening := _is_blind() and fsm.is_in(&"windup")
	var since := telegraph_seconds(_move_id) - _telegraph_left if listening else 0.0
	var behind := -1.0 if listening and _heard_side != facing else 1.0
	_ear_angle = lerpf(_ear_angle, EAR_TURN * behind if listening else 0.12 * sin(_anim_time * 1.7) if _is_blind() else 0.0, minf(1.0, delta * 22.0))
	_head_angle = lerpf(_head_angle, -HEAD_TILT * behind if listening and since > EAR_LEAD else 0.0, minf(1.0, delta * 14.0))
	_turn_ears()


## 第三段又看得到了：扯開的眼窩裡亮起一點紅光，在暗處比身體先看到。
func _light_eye() -> void:
	var filmed := entrance != null and entrance.playing and entrance.is_cameo() and entrance.pose() != &"dormant"  # 進場短片（NE-638）：最裡面先亮起來的是眼睛
	var lit := filmed or phase == LOOSE and is_part_broken(COLLAR) and not _dying and not fsm.is_in(&"dormant") and not _spared
	if _eye == null:
		if not lit:
			return
		_eye = _new_lamp()
	_eye.visible = lit and not _eye_shut
	if lit:
		_eye.global_position = creature.eye_global()


func _new_lamp() -> Sprite2D:
	var lamp := Sprite2D.new()
	lamp.top_level = true
	lamp.texture = LightKit.soft_texture()
	lamp.material = LightKit.additive_emissive_material()
	lamp.scale = Vector2.ONE * 5.0 / lamp.texture.get_width()
	lamp.modulate = LightKit.glow(Palette.DANGER, 0.9)
	lamp.z_index = WorldLayers.CHARACTERS_TOP
	add_child(lamp)
	return lamp


# ---------------------------------------------------------------------------
# 換階段的演出（資料 phases[].beat）
# ---------------------------------------------------------------------------

func beat_point(what: StringName) -> Vector2:
	match what:
		&"can":
			return _can.global_position + Vector2(0.0, -24.0) if _can != null else Vector2.INF
		&"dock":
			return (dock.dragged if dock.state == WatchdogDock.State.TORN else dock.feet()) + Vector2(0.0, -34.0) if dock != null else Vector2.INF
		&"shutter":
			return shutter.global_position + Vector2(0.0, -78.0) if shutter != null else Vector2.INF
		&"hooks":
			return (shutter.hook_point(0) + shutter.hook_point(1)) * 0.5 if shutter != null else Vector2.INF
		&"door":  # 守衛站在外面講話的那扇門
			for voice: Node2D in get_tree().get_nodes_in_group(MapBubbles.VOICES):
				if str(voice.get_meta(MapBubbles.VOICE_OF, "")) == "wh_guard":
					return voice.global_position + Vector2(-32.0, -34.0)
	return Vector2.INF


## 門要滑下來、鋼條要掉的時候她不能在底下：走到門外；已經在外面就別退進去。
func beat_step(x: float, far: float) -> float:
	if shutter == null or not shutter.is_hanging():
		return INF
	var clear := shutter.half_width() + BODY_CLEAR
	var off := x - shutter.global_position.x
	if absf(off) < clear:
		return shutter.global_position.x + (clear if off >= 0.0 else -clear)
	return x if absf(off + signf(x - global_position.x) * far) < clear else INF


## 牠衝過去的時候不會穿過她：挑離她最遠的那一個。
func _pick_can() -> WatchdogCan:
	var player := _player()
	var best := _cans[0]
	for can in _cans:
		if player != null and absf(can.global_position.x - player.global_position.x) > absf(best.global_position.x - player.global_position.x):
			best = can
	return best


func _phase_shift_enter() -> void:
	if phase == BLIND and not _cans.is_empty():
		_can = _pick_can()
	_pricked = -1.0
	super._phase_shift_enter()


func _on_beat_ended(told: Dictionary) -> void:
	super._on_beat_ended(told)
	ears.forget()  # 演的時候聽到的不算
	_roam_x = global_position.x  # 先站著聽，不馬上走開
	_roam_wait = ROAM_PAUSE.y
	_eye_shut = false
	if _eye != null:
		_eye.z_index = WorldLayers.CHARACTERS_TOP
	for lamp in _lamps:
		lamp.visible = false


func _beat_cue(cue: StringName, settled: bool) -> void:
	match cue:
		&"lamps":
			_lamps_lit = [not settled, not settled]
		&"eyes_shut":
			_eye_shut = not settled
		&"eyes_open":
			_eye_shut = false
			if not settled:
				_lamps_lit[0] = true
				if _eye != null:
					_eye.z_index = WorldLayers.IN_THE_DARK
				Sfx.play(&"switch", -6.0, 0.0, 0, 0.6)
		&"lamp_small_out", &"lamp_eye_out":
			_lamps_lit[0 if cue == &"lamp_small_out" else 1] = false
			if not settled:
				Sfx.play(&"switch", -10.0, 0.0, 0, 0.7)
		&"can_lit":
			if _can != null and not settled:
				_can.light_up()
		&"can_tips":
			if _can != null and not settled:
				_can.tip(signf(_can.global_position.x - global_position.x))
				Fx.dust(_can.global_position, 3, 40.0)
		&"can_heard":
			_pricked = -1.0 if settled or _can == null else 0.0
		&"can_bitten":
			if _can == null:
				return
			if settled:
				_can.flatten()
				return
			_can.bite(_mouth_point)
			Fx.sparks(_mouth_point(), Palette.WARNING, 5, 120.0, 0.25, Vector2(facing, -0.6), 1.2, 300.0)
		&"door_lit":
			if shutter != null:
				shutter.let_light_in(settled)
		&"door_creaks":
			_pricked = -1.0 if settled or shutter == null else 0.0
			if not settled and shutter != null:
				shutter.creak()
		&"door_quiet":
			_pricked = -1.0
		&"door_sags":
			if shutter != null:
				shutter.sag(settled)


func _mouth_point() -> Vector2:
	var jaw := creature.joint_of("jaw") if creature != null else null
	return jaw.to_global(MOUTH) if jaw != null else _center() + Vector2(facing * 40.0, 0.0)


## 瞎了：頭慢慢轉，找不到東西；罐子一響，耳朵先過去，頭再過去，身體最後（演出的 face）。
func _act_beat(delta: float) -> void:
	var ear := 0.0
	var head := 0.0
	if phase == LOOSE and _pricked >= 0.0:
		var ahead := 1.0 if (shutter.global_position.x - global_position.x) * facing >= 0.0 else -1.0
		ear = EAR_TURN * ahead
		head = HEAD_TILT * 0.5
	elif phase == BLIND:
		if _pricked < 0.0:
			head = BLIND_SWEEP * sin(beat().elapsed() * TAU / BLIND_SWEEP_TIME)
			ear = 0.12 * sin(_anim_time * 1.7)
		else:
			_pricked += delta
			var behind := -1.0 if (_can.global_position.x - global_position.x) * facing < 0.0 else 1.0
			ear = EAR_TURN * behind
			head = 0.0 if beat().pose() == &"snap" else (-HEAD_TILT * behind if _pricked > EAR_LEAD else 0.0)
	_ear_angle = lerpf(_ear_angle, ear, minf(1.0, delta * 22.0))
	_head_angle = lerpf(_head_angle, head, minf(1.0, delta * (14.0 if _pricked >= 0.0 else 4.0)))
	_turn_ears()
	_show_lamps(delta)


## 頸圈扯掉之後臉上還亮著的兩盞，一盞一盞滅掉。
func _show_lamps(delta: float) -> void:
	var head := creature.joint_of("head")
	if head == null:
		return
	for i in LAMPS.size():
		if _lamps.size() <= i:
			if not _lamps_lit[i]:
				continue
			_lamps.append(_new_lamp())
		var lamp := _lamps[i]
		lamp.visible = true
		lamp.z_index = WorldLayers.IN_THE_DARK if phase == LOOSE else WorldLayers.CHARACTERS_TOP
		lamp.global_position = head.to_global(LAMPS[i])
		# 滅之前先閃一下：亮度往下掉，中間抖。
		lamp.modulate.a = 1.0 if _lamps_lit[i] else maxf(0.0, lamp.modulate.a - delta * 3.2 * randf_range(0.0, 2.0))


func _turn_ears() -> void:
	for part_name: String in ["ear", "far_ear"]:
		var ear := creature.joint_of(part_name)
		if ear != null:
			ear.rotation += _ear_angle
	var head := creature.joint_of("head")
	if head != null:
		head.rotation += _head_angle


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
