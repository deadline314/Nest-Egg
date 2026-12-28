class_name PatternBoss
extends Enemy
## 資料驅動的頭目（NE-253）：招式、階段、攻擊習慣、鍊子（地盤）與部位開關都來自 data/bosses/<id>.json（BossPattern）。
## 這個類別只提供「招式種類」的動作（撲咬、點射、吠叫震波、標記轟炸、跳壓、蓄力重擊、扇形投擲、衝向地點）與共用流程，新頭目以資料組合，不必再寫一份狀態機。
## 共用機制（都由資料開啟）：階段增援（summon）、階段事件（event，交給子類別的 _on_phase_event）、
## 標籤（tags，部位規則 tag:<名稱> 用）、階段組（phase_sets，例如劇情頭目復原後換一套階段）。
## 流程：睡著（可選）→ 登場 → 待機（依習慣選招）→ 預兆 → 出招 → 收招／被鍊子扯回 → 待機；血量跨過門檻時換階段。
## 階段由目前血量推得，所以持久世界保留的損血（persists_damage）也會保留斷掉的零件與鍊子。
## 設計與格式見 design/15-combat-feel/BOSS_FIGHTS.md。

const INTRO_TIME := 1.0
const PHASE_SHIFT_TIME := BossPattern.DEFAULT_SHIFT_TIME
## 鍊子在轉換開始後幾秒繃斷（之前先拉直發亮，讓玩家看到牠在扯）。
const CHAIN_SNAP_AT := 0.45
## 鍊斷之後項圈上垂著的那一截（像素）。
const CHAIN_STUB := 16.0
const STAKE_HEIGHT := 24.0
const IDLE_ACCEL := 400.0
const IDLE_SPEED_SCALE := 0.45
## 被鞭子拖住時招式與走路剩幾成快（NE-653）。
const DRAGGED := 0.7
## 錨點附近多近算「回到狗屋」。
const HOME_TOLERANCE := 6.0
## 撲咬停下前的煞車距離；跳壓的上升速度與最大水平速度。
const LUNGE_BRAKE := 900.0
const POUNCE_VELOCITY := 380.0
const POUNCE_MAX_SPEED := 260.0
const POUNCE_MIN_AIR := 0.2
const MISSILE_SOURCE := &"boss_missile"
const MISSILE_COLOR := Color(1.0, 0.45, 0.2)
## 標記轟炸看得到東西掉下來：從多高落下（像素）；先落地的那種每隔多久閃一下（秒，越接近爆炸越快）。
const DROP_HEIGHT := 190.0
const DROP_BLINK := 0.3
const ProjectileArt := preload("res://game/projectiles/projectile_art.gd")
## 每個頭目共用的回饋（沒有說話者，NE-485 故事線的講法）。
const OPEN_POWER_TEXT: Dictionary[String, String] = {
	"ja": "背中の電源が見えた。",
	"en": "You can see the power unit on its back.",
}
const ARMOR_TEXT: Dictionary[String, String] = {
	"ja": "装甲に弾かれた。",
	"en": "The armor blocked it.",
}
## 蓄力重擊：出招（往前踏、判定）最長的時間。
const SLAM_MAX_TIME := 0.6
## 蓄力重擊往前踏時，離玩家多近就停（像素，從身體前緣算）。
const SLAM_STOP_GAP := 12.0
## 有倒地姿勢的頭目：倒下多久之後才開始小爆炸。
const DEATH_COLLAPSE := 0.6
## 倒下的機體留在原地多久、之後花多久淡掉（秒）。
const WRECK_REST := 3.0
const WRECK_FADE := 0.8
## 衝向地點：最長時間（撞牆或到不了就停）。
const RUSH_MAX_TIME := 1.6
## 正用著的部位被打壞：這一招停掉，硬直這麼久（秒）。
const PART_BREAK_STAGGER := 1.2

var pattern: BossPattern
var phase := 0
## 目前使用的階段組（BossPattern.phase_sets 的名稱）。
var phase_set := BossPattern.DEFAULT_SET
## 頭目腳本掛上的標籤（部位規則 tag:<名稱>、子類別判斷用）。
var tags := PackedStringArray()
var _awake := false
var _move_id: StringName = &""
var _last_move: StringName = &""
var _yanked_recently := false
var _staggered := false
var _anchor := Vector2.ZERO
var _stake: Sprite2D
var _ring_shake := 0.0
## 招式執行中的暫存：撲咬終點、是否會撞到鍊子盡頭、點射剩餘、飛彈落點、跳壓落點。
var _lunge_end_x := 0.0
var _lunge_hits_leash := false
## 撲咬出招那一刻玩家的血量：撲完沒有少就是撲空（閃開、跳過或擋下）。-1＝沒有玩家。
var _lunge_target_health := -1
var _burst_left := 0
## 點射的瞄準方向：預兆最後 lock 秒鎖定（紅線變亮不再跟著玩家），之後每發都沿這條線，玩家看到鎖定就能跳開或舉盾。
var _aim_dir := Vector2.RIGHT
var _marks: PackedVector2Array = []
var _pounce_x := 0.0
var _parts_by_id: Dictionary[StringName, Hurtbox] = {}
var _floor_ray := PhysicsRayQueryParameters2D.new()
## 一場戰鬥只提示一次的引導（裝甲擋下、背部電源露出）。
var _armor_hinted := false
var _hinted_back := false
## 部位目前是否打開，與上次套用時的階段／招式／硬直（變了才重新套用，不每影格改節點）。
var _part_open: Dictionary[StringName, bool] = {}
var _parts_key := ""
## 打斷：這次預兆中打中 break_part 幾次；被打斷的硬直改用 break_stagger 的秒數。
var _break_hits := 0
var _interrupted := false
var _retreat_left := 0.0
## 蓄力重擊：這一擊的結果（hit 打中、blocked 被擋、whiff 揮空）、判定是否已經出過。
var _slam_result: StringName = &""
var _slam_done := false
var _slam_query := RectangleShape2D.new()
var _slam_params := PhysicsShapeQueryParameters2D.new()
## 衝向地點的目標 x。
var _rush_x := 0.0
## 收招時間（進入收招時依結果與階段算好）；硬直秒數（0＝依招式資料）。
var _recover_time := 0.4
var _stagger_override := 0.0
## 增援：還活著的、已經叫出來的總數、下一次的倒數。
var _summons: Array[WeakRef] = []
var _summoned := 0
var _summon_left := 0.0
## 衝撞：這一撲的路徑盡頭是牆或落地的貨箱（撞上去會暈）。
var _lunge_crashes := false
## 下一次進入硬直時要用的秒數與姿勢鍵（重新進入硬直會先跑離開，所以先排進來再切狀態）。
var _queued_stagger := 0.0
var _queued_pose: StringName = &""
## 這次硬直的姿勢鍵（crash、environment；空白＝yanked 的姿勢）。
var _stagger_pose: StringName = &""
## 空中換階段：等落地再演出轉換（不略過、不在半空中定住）。
var _pending_shift := false
## 這次轉換要不要演出鍊子繃斷，以及斷了沒。
var _shift_snaps_chain := false
var _chain_snapped := false
## 打壞了的部位（資料 parts.<id>.health）。
var _broken: Dictionary[StringName, bool] = {}
## 換階段演完的第一招（BossBeat）：指定哪一招、預兆放慢幾倍；出手之前碰到牠不會受傷，她站的地方才安全。
var _opening: StringName = &""
var _opening_slow := 1.0
var _crash_hinted := false
var _environment_hinted := false


func _uses_activation_culling() -> bool:
	return pattern != null and pattern.wake_range > 0.0 and not _awake


func can_be_finished() -> bool:
	return false


const TRUCE := [&"dormant"]


## 不算在戰鬥中的狀態（NE-432）：還沒醒、停手或倒地的頭目不出手，背景音樂、人物對話與畫面收邊都把它當成平靜。
## 子類別有自己的停手狀態時覆寫，回傳常數陣列（每格都會查，不要每次新建）。
func truce_states() -> Array:
	return TRUCE


## 醒著的頭目在兩招之間的待機（idle）也算在戰鬥中，玩家不能趁空檔找人說話。
func is_engaged() -> bool:
	if truce_states().has(fsm.current):
		return false
	return super.is_engaged() or (_awake and health.current > 0 and not is_dying())


func _setup_states() -> void:
	pattern = BossPattern.load_for(data.id)
	_anchor = global_position
	collision_mask = Layers.WORLD  # 頭目不站單向平台，維持戰場節奏
	hurtbox.parts_take_melee = true  # 裝甲頭目：近戰碰到打開的弱點（背部電源）就打弱點
	for part in hurtbox.parts:
		_parts_by_id[part.part_id] = part
		part.hit_blocked.connect(_on_blocked)
		part.hit_received.connect(_on_part_hit)
	_give_parts_health()
	health.health_changed.connect(_on_health_changed)
	fsm.add(&"dormant", _dormant_tick)
	fsm.add(&"intro", _intro_tick)
	fsm.add(&"idle", _idle_tick)
	fsm.add(&"windup", _windup_tick, _windup_enter)
	fsm.add(&"act", _act_tick, _act_enter)
	fsm.add(&"recover", _recover_tick, _recover_enter)
	fsm.add(&"yanked", _yanked_tick, _yanked_enter, _yanked_exit)
	fsm.add(&"phase_shift", _phase_shift_tick, _phase_shift_enter)
	for kind in pattern.custom_kinds:
		if not _implements_kind(kind):
			push_error("[PatternBoss] %s 的資料宣告了招式種類「%s」，但 %s 沒有實作；用到它的招式不會被選" % [data.id, kind, get_script().resource_path])
	_apply_phase(pattern.phase_for(_health_ratio(), phase_set), false)
	if pattern.wake_range > 0.0:
		fsm.start(&"dormant")
	else:
		_wake()


func _health_ratio() -> float:
	return float(health.current) / float(maxi(1, health.max_health))


func current_phase() -> Dictionary:
	var list := pattern.phase_list(phase_set)
	return list[clampi(phase, 0, list.size() - 1)]


## 換一套階段（例如劇情頭目復原後、制伏中）；perform 時演出階段轉換。
func use_phase_set(set_name: String, perform := true) -> void:
	phase_set = set_name if pattern.phase_sets.has(set_name) else BossPattern.DEFAULT_SET
	if phase_set != set_name:
		RigLibrary.report_once("pattern_boss_set:%s:%s" % [data.id, set_name], "[PatternBoss] %s 沒有階段組「%s」，改用 default" % [data.id, set_name])
	_apply_phase(pattern.phase_for(_health_ratio(), phase_set), perform)
	if _awake:
		EventBus.boss_phase_marks_changed.emit(_boss_bar_phase_marks())


## 這一段由事件結束（資料 phases[].ends_on）：玩家做到了就換下一段。不是現在這一段等的事、或已經是最後一段，回傳 false。
func finish_phase(event: StringName, perform := true) -> bool:
	if event == &"" or StringName(current_phase()["ends_on"]) != event or phase >= pattern.phase_list(phase_set).size() - 1:
		return false
	_apply_phase(phase + 1, perform)
	if _awake:
		EventBus.boss_phase_marks_changed.emit(_boss_bar_phase_marks())
	return true


## 打得壞的部位各有自己的耐久，打它不扣身體的體力。
func _give_parts_health() -> void:
	for id in pattern.parts_break:
		if not _parts_by_id.has(id):
			push_error("[PatternBoss] data/bosses/%s.json 的 parts.%s 有 health，但 EnemyData.hurt_parts 沒有這個部位，打不壞" % [data.id, id])
			continue
		var own := HealthComponent.new()
		add_child(own)
		own.setup(int(pattern.parts_break[id]["health"]), 0.0)
		own.damaged.connect(_on_part_worn.bind(id))
		own.died.connect(func(_info: DamageInfo) -> void: break_part(id))
		_parts_by_id[id].health = own


## 部位還剩多少耐久（0～1）；沒有自己耐久的部位是 1，壞了是 0。
func part_ratio(id: StringName) -> float:
	if is_part_broken(id):
		return 0.0
	return _parts_by_id[id].health.ratio() if pattern.parts_break.has(id) and _parts_by_id.has(id) else 1.0


func is_part_broken(id: StringName) -> bool:
	return _broken.has(id)


## 不是子彈造成的耗損（被雷劈、被電燒）：照樣算進部位的耐久。
func wear_part(id: StringName, amount: int, source: StringName) -> void:
	if pattern.parts_break.has(id) and _parts_by_id.has(id) and not is_part_broken(id):
		_parts_by_id[id].health.take_damage(DamageInfo.create(amount, Combat.Team.PLAYER, source))


## 部位壞掉：打不到了、外觀的零件拿掉、招式組換過；正在用那個部位出招就被打斷。
func break_part(id: StringName) -> void:
	if is_part_broken(id) or not pattern.parts_break.has(id):
		return
	_broken[id] = true
	var swap := pattern.parts_break[id]
	if rig != null:
		for part_name: String in swap["hide"]:
			for node: Node in rig.find_children(part_name, "CanvasItem", true, false):
				(node as CanvasItem).visible = false
	elif creature != null:
		for part_name: String in swap["hide"]:
			creature.set_part_hidden(part_name, true)
	set_tag("%s_broken" % id, true)
	Feel.shake_strength(4.0, 0.2)
	if (fsm.is_in(&"windup") or fsm.is_in(&"act")) and (swap["off"] as Array).has(_move_id):
		_queue_stagger(PART_BREAK_STAGGER, &"part_broken")
	_on_part_broken(id)


## 部位被打到但還沒壞：閃一下、噴火花。
func _on_part_worn(_info: DamageInfo, id: StringName) -> void:
	_flash_left = FLASH_TIME
	if rig != null:
		rig.flash(0.5)
	Fx.sparks(_parts_by_id[id].center(), Palette.WARNING, 3, 130.0, 0.2)
	if not _awake and not _dying:
		_meet(true)


## 部位壞掉的那一刻：子類別加上自己的反應。
func _on_part_broken(_id: StringName) -> void:
	pass


## 現在用得上的招式：這一段的招式扣掉壞掉的部位帶走的，加上換上來的。
func available_moves() -> Array[StringName]:
	var listed: Array[StringName] = current_phase()["moves"]
	if _broken.is_empty():
		return listed
	var result: Array[StringName] = listed.duplicate()
	for id in _broken:
		for move: StringName in pattern.parts_break[id]["add"]:
			if not result.has(move):
				result.append(move)
	for id in _broken:
		for move: StringName in pattern.parts_break[id]["off"]:
			result.erase(move)
	return result


func has_tag(tag: String) -> bool:
	return tags.has(tag)


func set_tag(tag: String, on: bool) -> void:
	if on and not tags.has(tag):
		tags.append(tag)
	elif not on and tags.has(tag):
		tags.remove_at(tags.find(tag))
	_refresh_parts()


func current_move() -> StringName:
	return _move_id


func is_leashed() -> bool:
	return pattern.leash_length > 0.0 and bool(current_phase()["leashed"])


func anchor() -> Vector2:
	return _anchor


func is_awake() -> bool:
	return _awake


## 這一刻鏡頭至少要看得到多高（世界 y）；INF＝照平常取景。
func view_ceiling() -> float:
	return INF


# ---------------------------------------------------------------------------
# 睡著、登場、待機
# ---------------------------------------------------------------------------

func _boss_bar_phase_marks() -> PackedFloat64Array:
	return pattern.health_phase_marks(phase_set)


## 血條下面的小圖示還剩幾個；畫成什麼寫在 hooks.cells。
func _emit_cells(left: float, total: int) -> void:
	EventBus.boss_cells_changed.emit(left, total, str(pattern.hooks.get("cells", "")))


func _show_boss_bar(display_name: String) -> void:
	EventBus.boss_started.emit(display_name, health.max_health)
	EventBus.boss_phase_marks_changed.emit(_boss_bar_phase_marks())
	EventBus.boss_health_changed.emit(health.current, health.max_health)


func _dormant_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _can_see_target(pattern.wake_range, 140.0):
		_meet()


## 醒來前先登場（NE-577）；沒有登場可播就直接醒。hurried＝被玩家先打醒。
func _meet(hurried := false) -> void:
	if entrance == null:
		_wake()
	elif not entrance.playing and entrance.begin(hurried):
		if not entrance.ended.is_connected(_wake):
			entrance.ended.connect(_wake)


func _wake() -> void:
	# A completed actor may remain alive until this physics turn ends.
	if _awake or is_queued_for_deletion():
		return
	_awake = true
	_show_boss_bar(pattern.bar_name_for(Story.language, data.display_name_for(Story.language)))
	Feel.play(&"boss_intro")
	if fsm.current == &"":
		fsm.start(&"intro")
	else:
		fsm.transition(&"intro")


## 從遠處被打到也會醒（遠程武器不能白打睡著的頭目）。
func _on_hit(info: DamageInfo) -> void:
	if not _awake and not _dying:
		_meet(true)
	if info != null and info.environmental:
		_on_environment_hit(info)


## 被環境機關打中（砸下來的貨箱、通電的纜線）：倒地硬直 environment.stagger 秒，背部電源打開。
## 轉換、登場與死亡中不打斷；資料沒設秒數就只受傷。
func _on_environment_hit(info: DamageInfo) -> void:
	if pattern.environment_stagger <= 0.0 or _dying or health.current <= 0 or fsm.current in [&"phase_shift", &"intro", &"dormant"] or _pending_shift:
		return
	velocity.x = 0.0
	if not _environment_hinted:
		_environment_hinted = true
		_say(pattern.environment_scene, pattern.environment_message_for(Story.language))
	_queue_stagger(pattern.environment_stagger, _environment_pose(info))


## 被砸倒時用哪個姿勢（資料 poses 的鍵）。
func _environment_pose(_info: DamageInfo) -> StringName:
	return &"environment"


func _intro_tick(_delta: float) -> void:
	velocity.x = 0.0
	_face_target()
	if fsm.time_in_state >= INTRO_TIME:
		fsm.transition(&"idle")


## 待機：玩家在地盤外就退回錨點（狗屋），否則慢慢靠近；等冷卻結束依習慣選招。
func _idle_tick(delta: float) -> void:
	_face_target()
	var target := _target()
	if _retreat_left > 0.0:
		# 被扯回後退回狗屋喘口氣，這段時間不出招；拴著時冷卻照算，不再從頭等一次（NE-595：以前倒地之後還要空站三秒）。
		# 鍊子斷了以後牠一路貼著人撞，喘息照舊從頭算，不然這一段會太難。
		if not is_leashed():
			fsm.time_in_state = 0.0
		_retreat_left -= delta
		var back := _anchor.x - global_position.x
		var speed := data.move_speed * IDLE_SPEED_SCALE * _speed()
		velocity.x = move_toward(velocity.x, signf(back) * speed * 1.6 if absf(back) > HOME_TOLERANCE else 0.0, IDLE_ACCEL * delta)
		return
	var desired := _leash_velocity(_idle_speed(target))  # 先算完再寫 velocity.x：子類別可能在裡面起跳，寫在同一行會把 velocity.y 蓋回去
	velocity.x = move_toward(velocity.x, desired, IDLE_ACCEL * delta)
	if target == null or fsm.time_in_state < idle_cooldown():
		return
	var choice := _opening if _opening != &"" else choose_move()
	if choice != &"":
		_move_id = choice
		_start_move()


## 選好招之後進預兆。子類別可以先插一段自己的動作（NE-560：棘的第二條命先停下來聽）。
func _start_move() -> void:
	fsm.transition(&"windup")


## 待機時想用的速度（正負是方向）。子類別有自己的站位習慣與步速時覆寫。
func _idle_speed(target: Node2D) -> float:
	var speed := data.move_speed * IDLE_SPEED_SCALE * _speed()
	if target != null and is_leashed() and not _within_leash(target.global_position.x):
		var home := _anchor.x - global_position.x
		return signf(home) * speed if absf(home) > HOME_TOLERANCE else 0.0
	if is_leashed() and pattern.leash_runup > 0.0:
		var spare := _leash_room(facing) - pattern.leash_runup  # 太靠近鍊子盡頭就往回退，留著撲咬的助跑距離（NE-241）
		if spare < HOME_TOLERANCE:
			return -facing * speed if spare < -HOME_TOLERANCE else 0.0
	if target != null and absf(target.global_position.x - global_position.x) > pattern.close_range:
		return facing * speed
	return 0.0


## 兩招之間在待機等多久：冷卻 × 難度 × 階段的 cooldown_scale ÷ 階段速度。
func idle_cooldown() -> float:
	return _scaled_cooldown(data.attack_cooldown) * float(current_phase().get("cooldown_scale", 1.0)) / _speed()


## 依攻擊習慣選招：被鍊子扯過就先換招；否則看距離帶（太近、地盤內、地盤外）。不連續用同一招（招式標 repeat 的例外）。
func choose_move() -> StringName:
	var available := available_moves()
	var candidates: Array[StringName] = []
	for band in habit_bands():
		candidates = _filter_moves(pattern.habits.get(band, []), available)
		if not candidates.is_empty():
			break
	if candidates.is_empty():
		candidates = _filter_moves(available, available)
	if candidates.is_empty():
		return &""
	_yanked_recently = false
	var total := 0.0
	for id in candidates:
		total += float(pattern.moves[id]["weight"])
	var roll := randf() * total
	for id in candidates:
		roll -= float(pattern.moves[id]["weight"])
		if roll <= 0.0:
			_last_move = id
			return id
	_last_move = candidates[-1]
	return candidates[-1]


func _filter_moves(listed: Array, available: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in listed:
		if available.has(id) and (id != _last_move or bool(pattern.moves[id]["repeat"])) and _move_usable(id):
			result.append(id)
	return result


## 這一次選招依序看的習慣帶：剛被扯回 → 距離帶。
func habit_bands() -> PackedStringArray:
	var bands := PackedStringArray()
	if _yanked_recently:
		bands.append("after_yank")
	bands.append(_band())
	return bands


## 招式本身的使用條件：撲咬要玩家在同一層地面附近、牠能撲到的方向。
func _move_usable(id: StringName) -> bool:
	var target := _target()
	if target == null:
		return false
	match StringName(pattern.moves[id]["kind"]):
		&"lunge":  # 同一層地面、朝玩家的方向還有鍊子長度可以撲；一般撲咬不撲向擋在中間的牆或落地的貨箱（衝撞例外，撞上去就是牠的破綻）
			var dir := signi(int(target.global_position.x - global_position.x))
			if absf(target.global_position.y - global_position.y) >= 48.0 or _leash_room(dir) <= 24.0:
				return false
			var params: Dictionary = pattern.moves[id]["params"]
			if bool(params.get("until_wall", false)):
				return true
			var reach := minf(absf(target.global_position.x - global_position.x), float(params.get("max_distance", 176.0)))
			reach = minf(reach, _leash_room(dir))  # 鍊子拉住、到不了的牆不算擋路（玩家背後就是貨櫃時照樣撲，NE-241）
			return not is_finite(_wall_ahead(dir, reach))
	var kind := StringName(pattern.moves[id]["kind"])
	if pattern.custom_kinds.has(kind):
		return _implements_kind(kind) and _custom_move_usable(id, kind)
	return true


## 距離帶：close（太近）、far（地盤外或很遠）、mid（地盤內中距離）。
func _band() -> String:
	var target := _target()
	if target == null:
		return "mid"
	var dx := absf(target.global_position.x - global_position.x)
	if dx <= pattern.close_range:
		return "close"
	if dx > pattern.far_range or (is_leashed() and not _within_leash(target.global_position.x)):
		return "far"
	return "mid"


# ---------------------------------------------------------------------------
# 預兆、出招、收招
# ---------------------------------------------------------------------------

func _move() -> Dictionary:
	return pattern.moves.get(_move_id, {})


func _params() -> Dictionary:
	return _move().get("params", {})


func _param(key: String, fallback: float) -> float:
	return float(_params().get(key, fallback))


## 預兆時間：難度越簡單越長（冷卻倍率的一半影響），不低於 BossPattern.MIN_TELEGRAPH。
func telegraph_seconds(move_id: StringName) -> float:
	var base := float(pattern.moves.get(move_id, {}).get("telegraph", 0.7))
	var difficulty := lerpf(1.0, GameState.difficulty.enemy_cooldown_multiplier, 0.5)
	return maxf(BossPattern.MIN_TELEGRAPH, base * difficulty / _speed()) * _opening_slow


func _windup_enter() -> void:
	velocity.x = 0.0
	_break_hits = 0
	_marks.clear()
	_face_target()
	_start_telegraph(telegraph_seconds(_move_id))
	match StringName(_move()["kind"]):
		&"lunge":
			_plan_lunge()
		&"missiles":
			_plan_missiles()
		&"pounce":
			_plan_pounce()
		&"rush":
			_plan_rush()
		var kind:
			_custom_windup_enter(kind)


func _windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	var kind := StringName(_move().get("kind", &""))
	# 蓄力重擊最後 lock 秒不再轉身（看到判定區定住就能閃）；點射與扇形投擲鎖定瞄準。
	if kind == &"bark" or (kind == &"slam" and _telegraph_left > _param("lock", 0.3)) or ((kind == &"burst" or kind == &"fan") and not is_aim_locked()):
		_face_target()
		_aim_dir = _direction_to_target()
	elif pattern.custom_kinds.has(kind):
		_custom_windup_tick(kind, _delta)
		if not fsm.is_in(&"windup"):
			return  # 子類別在預兆中改了狀態（例如被打斷）
	if not is_telegraphing():
		fsm.transition(&"act")


func _act_enter() -> void:
	if is_opening():
		_opening = &""
		_opening_slow = 1.0
		if contact != null:
			contact.active = true
	match StringName(_move()["kind"]):
		&"lunge":
			velocity.x = signf(_lunge_end_x - global_position.x) * _param("speed", 320.0) * _speed()
			_lunge_target_health = _target_health()
			Fx.dust(global_position, 8, 90.0)
			Sfx.play(&"dash", -4.0)
		&"burst":
			_burst_left = int(_param("count", 3))
		&"bark":
			_bark()
		&"missiles":
			_fire_missiles()
		&"pounce":
			var air_time := 2.0 * POUNCE_VELOCITY / _gravity
			velocity = Vector2(clampf((_pounce_x - global_position.x) / air_time, -POUNCE_MAX_SPEED, POUNCE_MAX_SPEED), -POUNCE_VELOCITY)
			Fx.dust(global_position, 8, 80.0)
		&"slam":
			_slam_result = &"whiff"
			_slam_done = false
			velocity.x = facing * _param("advance_speed", 160.0) * _speed()
			Sfx.play(&"dash", -8.0)
		&"fan":
			_fire_fan()
		&"rush":
			velocity.x = signf(_rush_x - global_position.x) * _param("speed", 300.0) * _speed()
			Fx.dust(global_position, 8, 90.0)
			Sfx.play(&"dash", -4.0)
		var kind:
			_custom_act_enter(kind)


func _act_tick(delta: float) -> void:
	match StringName(_move()["kind"]):
		&"lunge":
			_lunge_tick(delta)
		&"burst":
			_burst_tick()
		&"pounce":
			if fsm.time_in_state >= POUNCE_MIN_AIR and is_on_floor():
				_pounce_land()
		&"slam":
			_slam_tick()
		&"rush":
			_rush_tick(delta)
		&"bark", &"missiles", &"fan":
			fsm.transition(&"recover")
		var kind:
			_custom_act_tick(kind, delta)


## 收招時間：招式資料的 recover × 階段的 recover_scale；蓄力重擊揮空時再乘 whiff_recover（撲空的反擊空檔），被擋下乘 blocked_recover。
func _recover_enter() -> void:
	var seconds := float(_move().get("recover", 0.4)) * float(current_phase().get("recover_scale", 1.0))
	if StringName(_move().get("kind", &"")) == &"slam":
		match _slam_result:
			&"whiff":
				seconds *= _param("whiff_recover", 2.0)
			&"blocked":
				seconds *= _param("blocked_recover", 1.5)
	_recover_time = seconds / _speed()


## 收招結束：招式資料有 next 就直接接下一招（連段），否則回到待機。
func _recover_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * delta)
	if fsm.time_in_state < _recover_time:
		return
	var next := StringName(str(_params().get("next", "")))
	if next != &"" and pattern.moves.has(next) and _target() != null and _move_usable(next):
		_move_id = next
		_last_move = next
		fsm.transition(&"windup")
		return
	fsm.transition(&"idle")


## 收招還剩幾秒（揮空的反擊空檔、測試與機器人用）。
func recover_left() -> float:
	return maxf(0.0, _recover_time - fsm.time_in_state) if fsm.is_in(&"recover") else 0.0


## 最近一次蓄力重擊的結果：hit、blocked、whiff；還沒出過是空白。
func last_slam_result() -> StringName:
	return _slam_result


## 會鎖定瞄準的招式（點射、扇形投擲）：預兆剩下 lock 秒以內就不再跟著玩家。
func is_aim_locked() -> bool:
	var kind := StringName(_move().get("kind", &""))
	return fsm.is_in(&"windup") and (kind == &"burst" or kind == &"fan") and _telegraph_left <= _param("lock", 0.25)


func _speed() -> float:
	return (float(current_phase()["speed"]) if pattern != null else 1.0) * (DRAGGED if dragged_left > 0.0 else 1.0)


# ---------------------------------------------------------------------------
# 招式種類
# ---------------------------------------------------------------------------

## 撲咬：衝到玩家位置再往前一點；拴著時最遠到鍊子盡頭，撞到盡頭就會被扯回。
func _plan_lunge() -> void:
	var target := _target()
	var dir := float(facing)
	var reach := _param("max_distance", 176.0)
	var goal := global_position.x + dir * reach
	if target != null:
		goal = target.global_position.x + dir * _param("overshoot", 20.0)
		goal = global_position.x + dir * minf(absf(goal - global_position.x), reach)
	_lunge_hits_leash = false
	_lunge_crashes = false
	if bool(_params().get("until_wall", false)):
		# 衝撞：不看玩家停在哪，一路衝到撞上牆或落地的貨箱（路徑盡頭畫黃色樁，看得出會撞在哪）。
		var wall := _wall_ahead(int(dir), reach)
		goal = global_position.x + dir * reach
		if is_finite(wall):
			goal = wall - dir * (_param("front", data.body_size.x * 0.5) + 1.0)  # front：撞上去的部位（胸口）離身體中心多遠
			_lunge_crashes = true
	if is_leashed():
		var limit := _leash_limit(int(dir))
		if (goal - limit) * dir > 0.0:
			goal = limit
			_lunge_hits_leash = true
			_lunge_crashes = false
	_lunge_end_x = goal


## 撲咬：到終點就停（鍊子盡頭是硬停，不會滑過黃黑線）；撞牆或超時也結束。
func _lunge_tick(delta: float) -> void:
	var direction := signf(_lunge_end_x - global_position.x)
	var remaining := absf(_lunge_end_x - global_position.x)
	if is_on_wall() or remaining <= 1.0 or fsm.time_in_state > 2.0:
		velocity.x = 0.0
		var crash := _param("crash_stagger", 0.0)
		if crash > 0.0 and (_lunge_crashes or is_on_wall()):
			_crash(crash)
			return
		# 撲空會失衡（whiff_stagger 秒，例如裁的突刺）：往前踉蹌，打開只在硬直時露出的弱點。撞到鍊子盡頭照舊被扯回。
		var whiff := _param("whiff_stagger", 0.0)
		if whiff > 0.0 and not _lunge_hits_leash and lunge_missed():
			_overreach(whiff)
			return
		# 撞到鍊子盡頭被扯回；或這招本身撲完會失衡（stagger_on_end，例如第三階段的連撲）。
		fsm.transition(&"yanked" if _lunge_hits_leash or bool(_params().get("stagger_on_end", false)) else &"recover")
		return
	var speed := _param("speed", 320.0) * _speed()
	velocity.x = direction * minf(speed, remaining / maxf(delta, 0.0001))


## 這一次撲咬有沒有撲空：玩家的血量沒有比出招時少（沒有玩家也算撲空）。
func lunge_missed() -> bool:
	var now := _target_health()
	return _lunge_target_health < 0 or now < 0 or now >= _lunge_target_health


func _target_health() -> int:
	var target := _target()
	var hp := target.get(&"health") as HealthComponent if target != null else null
	return hp.current if hp != null else -1


## 撲空：煞不住往前踉蹌一步，硬直 seconds 秒（姿勢鍵 whiff）。
func _overreach(seconds: float) -> void:
	velocity.x = facing * _param("whiff_slide", 60.0)
	Fx.dust(global_position + Vector2(facing * data.body_size.x * 0.4, 0.0), 6, 60.0)
	Sfx.play(&"land_concrete", -10.0)
	_queue_stagger(seconds, &"whiff")


## 衝撞撞上硬東西：震動、火花，暈 seconds 秒、背部電源打開。
func _crash(seconds: float) -> void:
	var front := global_position + Vector2(facing * data.body_size.x * 0.5, -data.body_size.y * 0.55)
	Feel.shake_strength(5.0, 0.3, Vector2(facing, 0), front)
	Fx.sparks(front, Palette.WARNING, 12, 200.0, 0.35, Vector2(-facing, -0.5), 0.9, 300.0)
	Fx.dust(global_position, 10, 100.0)
	Sfx.play(&"crate_break", -4.0)
	if not _crash_hinted:
		_crash_hinted = true
		_say(pattern.crash_scene, pattern.crash_message_for(Story.language))
	_queue_stagger(seconds, &"crash")


## 前方 reach 像素內第一個擋住身體的東西（牆、落地的貨箱）的 x；沒有就是 INF。用和身體碰撞相同的圖層。
func _wall_ahead(direction: int, reach: float) -> float:
	if direction == 0 or not is_inside_tree():
		return INF
	var from := global_position + Vector2(0.0, -data.body_size.y * 0.4)
	_floor_ray.from = from
	_floor_ray.to = from + Vector2(direction * (reach + data.body_size.x * 0.5), 0.0)
	_floor_ray.collision_mask = collision_mask
	var hit := get_world_2d().direct_space_state.intersect_ray(_floor_ray)
	return (hit["position"] as Vector2).x if not hit.is_empty() else INF


## 進入硬直並指定秒數與姿勢鍵；已經在硬直中也會重新計時。
func _queue_stagger(seconds: float, pose: StringName) -> void:
	_queued_stagger = seconds
	_queued_pose = pose
	fsm.transition(&"yanked")


## 重彈（NE-593）：預兆中的那一招取消；已經出手的照打完，只後退。
func _interrupt(seconds: float) -> void:
	if fsm.is_in(&"windup"):
		_telegraph_left = 0.0
		_queue_stagger(seconds, &"")


func _burst_tick() -> void:
	velocity.x = 0.0
	if fsm.time_in_state < _param("interval", 0.12):
		return
	var spec := _projectile(str(_params().get("projectile", "")))
	_shoot(spec, _aim_dir)
	_burst_left -= 1
	fsm.time_in_state = 0.0
	if _burst_left <= 0:
		fsm.transition(&"recover")


## 吠叫：左右各一道貼地震波（跳過）。
func _bark() -> void:
	velocity.x = 0.0
	var spec := _projectile(str(_params().get("projectile", "boss_shockwave")))
	var origin := global_position + Vector2(0, -6)
	for side: float in [-1.0, 1.0]:
		_shoot(spec, Vector2(side, 0), origin + Vector2(side * data.body_size.x * 0.5, 0))
	Feel.shake_strength(3.0, 0.2)
	Sfx.play(&"explosion_small", -6.0)
	Fx.flash_light(_head_point(), Palette.WARNING, 120.0, 1.4, 0.2)


## 標記轟炸：預兆開始時在玩家腳下與兩側畫落點，預兆結束時落下（落點不追蹤，離開就躲得掉）。
func _plan_missiles() -> void:
	_marks.clear()
	var target := _target()
	if target == null:
		return
	var count := maxi(1, int(_param("count", 3)))
	var spacing := _param("spacing", 40.0)
	for i in count:
		var x := target.global_position.x + (float(i) - float(count - 1) * 0.5) * spacing
		_marks.append(_floor_at(Vector2(x, target.global_position.y)))


func _fire_missiles() -> void:
	var radius := _param("radius", 22.0)
	var damage := int(_param("damage", 1))
	var source := StringName(str(_params().get("source", MISSILE_SOURCE)))
	for mark in _marks:
		Fx.explosion(mark + Vector2(0, -4), radius, damage, Combat.Team.ENEMY, source, MISSILE_COLOR)
	_marks.clear()


func _plan_pounce() -> void:
	var target := _target()
	_pounce_x = target.global_position.x if target != null else global_position.x
	if is_leashed():
		_pounce_x = clampf(_pounce_x, _leash_limit(-1), _leash_limit(1))


## 跳壓落地：左右震波；落地的硬直打開背部（部位規則 stagger）。
func _pounce_land() -> void:
	velocity.x = 0.0
	Feel.play(&"boss_land")
	SlamFx.land(global_position, data.body_size.x)
	Sfx.play(&"explosion", -6.0)
	var spec := _projectile(str(_params().get("projectile", "boss_shockwave")))
	for side: float in [-1.0, 1.0]:
		_shoot(spec, Vector2(side, 0), global_position + Vector2(side * data.body_size.x * 0.5, -6))
	_queue_stagger(_param("stagger", 1.6), &"landing")  # 落地吸收的姿勢（資料 poses.landing，沒寫用 yanked 的）


## 蓄力重擊的判定區（本地座標）：身體前緣往前 reach、高 height；預兆時畫在地上的就是這一塊。
func slam_rect() -> Rect2:
	var reach := _param("reach", 40.0)
	var height := _param("height", 44.0)
	var front := data.body_size.x * 0.5
	var left := front if facing > 0 else -front - reach
	return Rect2(Vector2(left, -height), Vector2(reach, height))


## 蓄力重擊：往前踏一小步，active_at 秒時判定一次；結果決定收招（打中照常、被擋稍長、揮空最長）。
func _slam_tick() -> void:
	var active_at := _param("active_at", 0.08)
	if not _slam_done and fsm.time_in_state >= active_at:
		_slam_done = true
		velocity.x = 0.0
		var rect := slam_rect()
		_slam_result = _strike_player(global_position + rect.get_center(), rect.size,
				int(_param("damage", 2)) + int(current_phase().get("damage_bonus", 0)),
				StringName(str(_params().get("source", "%s_slam" % data.id))), _param("knockback", 160.0))
		Feel.shake_strength(_param("shake", 4.0), 0.2)
		SlamFx.land(global_position + Vector2(facing * (data.body_size.x * 0.5 + _param("reach", 40.0) * 0.6), 0), _param("reach", 40.0) * 0.6)
		Sfx.play(&"explosion_small", -8.0)
	# 往前踏只到貼近玩家為止：不踩進玩家身上（身體接觸不是這一招的判定，沒有預兆的傷害不算數）。
	var target := _target()
	if target != null and signf(target.global_position.x - global_position.x) == float(facing) \
			and absf(target.global_position.x - global_position.x) <= data.body_size.x * 0.5 + SLAM_STOP_GAP:
		velocity.x = 0.0
	if fsm.time_in_state >= clampf(_param("active_time", 0.25), active_at + 0.05, SLAM_MAX_TIME):
		fsm.transition(&"recover")


## 對判定區裡的玩家受擊框造成一次傷害（unblockable＝電流這類擋不住的）；回傳 hit、blocked（被盾或完美格擋擋下）或 whiff。
func _strike_player(center: Vector2, size: Vector2, amount: int, source: StringName, knock: float, unblockable := false) -> StringName:
	_slam_query.size = size
	_slam_params.shape = _slam_query
	_slam_params.transform = Transform2D(0.0, center)
	_slam_params.collision_mask = Layers.PLAYER_HURTBOX
	_slam_params.collide_with_areas = true
	_slam_params.collide_with_bodies = false
	for hit in get_world_2d().direct_space_state.intersect_shape(_slam_params, 4):
		var box := hit.get("collider") as Hurtbox
		if box == null:
			continue
		var side := signf(box.global_position.x - global_position.x)
		var info := DamageInfo.create(maxi(1, amount), Combat.Team.ENEMY, source, Vector2((side if side != 0.0 else float(facing)) * knock, -60.0))
		info.origin = _center()
		info.attacker = weakref(self)
		info.bypass_guard = unblockable
		match box.receive(info):
			Hurtbox.Result.DAMAGED:
				return &"hit"
			Hurtbox.Result.BLOCKED, Hurtbox.Result.REFLECTED:
				return &"blocked"
	return &"whiff"


## 扇形投擲：預兆最後 lock 秒鎖定方向，出招時沿鎖定方向丟出一排慢速投射物；投射物之間有縫，可以跳過或蹲過。
func _fire_fan() -> void:
	var spec := _projectile(str(_params().get("projectile", "")))
	if spec == null:
		return
	var count := clampi(int(_param("count", 5)), 1, 9)
	var spread := clampf(_param("spread", 40.0), 0.0, 120.0)
	WeaponSystem.fire_spread(spec, _muzzle(), _aim_dir, count, spread, 0.0, Combat.Team.ENEMY, _projectile_speed_multiplier())
	if creature != null:
		creature.kick()
	_rig_input.recoil = 1.0
	Sfx.play(&"shot_spread", -8.0)


## 衝向玩家腳下。
func _plan_rush() -> void:
	var target := _target()
	_rush_x = global_position.x
	if target != null:
		_rush_x = target.global_position.x
	facing = 1 if _rush_x >= global_position.x else -1


func _rush_tick(delta: float) -> void:
	var remaining := absf(_rush_x - global_position.x)
	if remaining <= 2.0 or is_on_wall() or fsm.time_in_state > RUSH_MAX_TIME:
		velocity.x = 0.0
		fsm.transition(&"recover")
		return
	velocity.x = signf(_rush_x - global_position.x) * minf(_param("speed", 300.0) * _speed(), remaining / maxf(delta, 0.0001))


## 被鍊子扯回（或跳壓落地）的硬直：往後退一小段、背部電源打開。
func _yanked_enter() -> void:
	_staggered = true
	# 預兆中被打倒，這一輪轟炸就取消了：落點圈不留在地上。
	_marks.clear()
	# 撞暈與被環境機關打倒是另一種硬直：不是鍊子扯回（鍊子不繃緊、不再往後彈、之後不退回狗屋）。
	var queued := _queued_stagger > 0.0
	if queued:
		_stagger_override = _queued_stagger
		_stagger_pose = _queued_pose
		_queued_stagger = 0.0
		_queued_pose = &""
	_yanked_recently = not queued and not _interrupted and _lunge_hits_leash and StringName(_move().get("kind", &"")) == &"lunge"
	if _yanked_recently:
		velocity.x = -signf(_lunge_end_x - _anchor.x) * _param("yank_push", 160.0)
		Sfx.play(&"block", -2.0)
		Feel.shake_strength(4.0, 0.25)
		Fx.sparks(_chain_end(), Palette.WARNING, 10, 220.0, 0.3, Vector2(-facing, -0.4), 0.8, 300.0)
		if not _hinted_back:
			_hinted_back = true
			EventBus.toast_requested.emit(StoryLocale.optional_text(OPEN_POWER_TEXT, Story.language, "背後的電源露出來了。"))
	_refresh_parts()



func _yanked_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, LUNGE_BRAKE * 0.5 * delta)
	var seconds := _stagger_override if _stagger_override > 0.0 else (_param("break_stagger", 1.2) if _interrupted else _param("stagger", 1.6))
	if fsm.time_in_state >= seconds:
		fsm.transition(&"idle")


func _yanked_exit() -> void:
	_staggered = false
	if _yanked_recently:
		_retreat_left = pattern.leash_retreat
	_interrupted = false
	_stagger_override = 0.0
	_stagger_pose = &""
	_refresh_parts()


# ---------------------------------------------------------------------------
# 階段
# ---------------------------------------------------------------------------

func _on_health_changed(current: int, maximum: int) -> void:
	if _awake:
		EventBus.boss_health_changed.emit(current, maximum)
	if current <= 0 or _dying:
		return
	var next := pattern.phase_for(_health_ratio(), phase_set, phase)
	if next > phase:
		_apply_phase(next, _awake)


## 套用階段：換武器外觀、藏起脫落的零件、更新部位與裝甲；演出時停頓並提示（死後回來時直接套用，不演出）。
func _apply_phase(index: int, perform: bool) -> void:
	var was_leashed := pattern.leash_length > 0.0 and phase < pattern.phase_list(phase_set).size() and is_leashed()
	phase = clampi(index, 0, pattern.phase_list(phase_set).size() - 1)
	_summon_left = float((current_phase()["summon"] as Dictionary).get("every", 0.0)) * 0.5
	var config := current_phase()
	if rig != null:
		if config["weapon"] != null:
			rig.set_weapon(str(config["weapon"]))
		for part_name: String in config["hide_parts"]:
			for node: Node in rig.find_children(part_name, "CanvasItem", true, false):
				(node as CanvasItem).visible = false
	elif creature != null:
		# 零件式外觀：藏起整個零件關節（含掛在它下面的零件），例如被打壞的砲塔。
		for part_name: String in config["hide_parts"]:
			if not creature.set_part_hidden(part_name, true):
				RigLibrary.report_once("pattern_boss_hide:%s:%s" % [data.id, part_name], "[PatternBoss] %s 的階段要藏的零件「%s」不在零件式外觀裡" % [data.id, part_name])
	_refresh_parts()
	if perform:
		_phase_burst()
		_say(StringName(config.get("enter_scene", &"")), BossPattern.phase_message_for(config, Story.language))
		if not str(config["event"]).is_empty() and _on_phase_event(StringName(str(config["event"]))):
			return  # 子類別接手（例如劇情暫停），不播一般的階段轉換
		_shift_snaps_chain = was_leashed and not is_leashed()
		_chain_snapped = false
		if not is_on_floor():
			_pending_shift = true  # 空中不打斷：落地那一格再演出（_physics_process），不會被略過
			return
		fsm.transition(&"phase_shift")


## 換階段那一刻噴的火花。
func _phase_burst() -> void:
	Fx.burst(_center(), Palette.WARNING, 24, 240.0, 0.5)


## 戰鬥中的一則提示（NE-485）：有故事場景就由角色開口（說話者在地圖上用氣泡、不在用通訊框，不鎖操作；整輪遊戲只講一次），
## 沒有場景就用提示條。場景 id 寫錯時記錄錯誤並退回提示條。
func _say(scene: StringName, fallback: String) -> void:
	if scene != &"":
		if Story.has_scene(scene):
			Story.play(scene)
			return
		RigLibrary.report_once("pattern_boss_scene:%s:%s" % [data.id, scene], "[PatternBoss] %s 的提示場景「%s」不存在，改用提示條" % [data.id, scene])
	if not fallback.is_empty():
		EventBus.toast_requested.emit(fallback)


## 階段事件（資料 phases[].event）：子類別覆寫，回傳 true 代表已經接手，不播一般的階段轉換。
func _on_phase_event(_event: StringName) -> bool:
	return false


## 這次轉換停多久（階段資料的 shift_time）。
func shift_seconds() -> float:
	return float(current_phase().get("shift_time", PHASE_SHIFT_TIME))


## 是否有一次等落地才演出的階段轉換。
func has_pending_shift() -> bool:
	return _pending_shift


func _phase_shift_enter() -> void:
	velocity.x = 0.0
	_pending_shift = false
	if _shift_snaps_chain:
		_face_target()  # 扯斷鍊子：朝玩家的方向往前扯
	Feel.play(&"boss_phase_shift")
	Fx.flash_light(_center(), Palette.DANGER, 160.0, _phase_flash_energy(), 0.6)
	var blast := str(current_phase().get("shift_blast", ""))
	if not blast.is_empty():
		_shift_blast(blast)
	_perform_beat()


## 這個階段有演出就開始演。
func _perform_beat() -> bool:
	var beat := BossBeat.perform(self)
	if beat != null:
		beat.ended.connect(_on_beat_ended.bind(beat.spec), CONNECT_ONE_SHOT)
	return beat != null


func _on_beat_ended(beat: Dictionary) -> void:
	if _dying or not fsm.is_in(&"phase_shift"):
		return
	if _shift_snaps_chain and not _chain_snapped:
		_snap_chain()
	_opening = StringName(str(beat["first"]))
	_opening_slow = float(beat.get("slow", BossBeat.FIRST_SLOW))
	_retreat_left = 0.0
	fsm.transition(&"idle")
	fsm.time_in_state = idle_cooldown()  # 不再空等一次


## 演完之後的第一招還沒出手。
func is_opening() -> bool:
	return _opening_slow != 1.0 or _opening != &""


## 自己換階段的頭目（不走 finish_phase 的停頓）：這個階段有演出就開始演並回傳 true；手上的硬直取消。
func act_out_phase() -> bool:
	if not BossBeat.is_due(self):
		return false
	_queued_stagger = 0.0
	fsm.transition(&"phase_shift")
	return true


## 正在演換階段。
func beat() -> BossBeat:
	return entrance as BossBeat


## 演的時候打不壞部位（已經飛出去的子彈與爆炸）。
func shield_parts(seconds: float) -> void:
	for id in _parts_by_id:
		if _parts_by_id[id].health != null:
			_parts_by_id[id].health.grant_invulnerability(seconds)


## 換階段要說的那一場；同一段在不同情況說不同的話時由子類別換掉。
func beat_talk(scene: StringName) -> StringName:
	return scene


## 演出裡用名字指的東西在哪裡（鏡頭要看、要走過去）。子類別覆寫；沒有就回傳 Vector2.INF。
func beat_point(_name: StringName) -> Vector2:
	return Vector2.INF


## 換階段時她往後退 far 像素；頭上有東西要掉下來就回傳該站的 x，沒有回傳 INF。
func beat_step(_x: float, _far: float) -> float:
	return INF


## 演出裡場上跟著發生的事。settled＝跳過或短版：不出聲、不噴特效，直接變成最後的樣子。
func _beat_cue(_name: StringName, _settled: bool) -> void:
	pass


## 轉換時在某個零件上小爆一下（打壞的砲塔在這一刻消失）：只有特效，不造成傷害。
func _shift_blast(part_name: String) -> void:
	var joint := creature.joint_of(part_name) if creature != null else anchor_node(StringName(part_name))
	var at := joint.global_position if joint != null else _center()
	Fx.explosion(at, 14.0, 0, Combat.Team.PLAYER, &"", Palette.WARNING)
	Fx.sparks(at, Palette.WARNING, 10, 180.0, 0.4, Vector2(-facing, -1.0), 1.2, 260.0)
	Sfx.play(&"explosion_small", -4.0)


## 鍊子繃斷：項圈與狗屋兩端噴火花、金屬聲；黃黑線跟著消失。
func _snap_chain() -> void:
	_chain_snapped = true
	Fx.sparks(_chain_end(), Palette.WARNING, 7, 200.0, 0.3, Vector2(-facing, -0.6), 1.0, 300.0)
	Fx.sparks(_anchor + Vector2(0, -10), Palette.WARNING, 4, 140.0, 0.3, Vector2.UP, 1.4, 300.0)
	Feel.shake_strength(4.0, 0.25)
	Sfx.play(&"block", -2.0)
	Sfx.play(&"rattle", -4.0)


func _phase_flash_energy() -> float:
	return 2.0


## 階段轉換不是出招：不亮預兆的紅色脈動光（整隻被照成一片、又一閃一閃），只靠姿勢、特效與背部的橙色標記。
func _update_telegraph_light(delta: float) -> void:
	if fsm.is_in(&"phase_shift"):
		_telegraph_left = 0.0
	super._update_telegraph_light(delta)


func _phase_shift_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _shift_snaps_chain and not _chain_snapped and fsm.time_in_state >= CHAIN_SNAP_AT:
		_snap_chain()
	if fsm.time_in_state >= shift_seconds():
		fsm.transition(&"idle")


## 部位開關：依資料的規則（常開、某階段、某招出招中、硬直時）。關著的部位若標 armor 仍在畫面上，子彈打到會被擋下彈開；
## 標 hidden 的部位（例如藏在身體裡的背部電源、壞掉的槍臂）關著時打不到。
func _refresh_parts() -> void:
	var move := _move_id if fsm.is_in(&"windup") or fsm.is_in(&"act") else &""
	_parts_key = _parts_state_key(move)
	for id: StringName in _parts_by_id:
		var part := _parts_by_id[id]
		var open := pattern.part_open(id, phase, _staggered, move, tags) and not is_part_broken(id)
		part.enabled = open or (pattern.part_armored_when_closed(id, phase, _staggered) and not is_part_broken(id))
		part.guard = Callable() if open else _armored_part_guard
		_part_open[id] = open


func is_part_open(id: StringName) -> bool:
	return bool(_part_open.get(id, false))


func _armored_part_guard(_info: DamageInfo) -> Hurtbox.Guard:
	return Hurtbox.Guard.BLOCK


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_tick_stake(delta)
	if pattern == null or _dying:
		return
	if is_opening() and contact != null:
		contact.active = false
	var move := _move_id if fsm.is_in(&"windup") or fsm.is_in(&"act") else &""
	if _parts_key != _parts_state_key(move):
		_refresh_parts()
	# 空中換的階段：落地（跳壓落地也算）那一格演出轉換。
	if _pending_shift and is_on_floor() and not (fsm.is_in(&"act") and StringName(_move().get("kind", &"")) == &"pounce" and fsm.time_in_state < POUNCE_MIN_AIR):
		fsm.transition(&"phase_shift")
	if _awake and fsm.current not in [&"phase_shift", &"intro", &"dormant"]:
		_tick_summons(delta)


func _parts_state_key(move: StringName) -> String:
	return "%s|%d|%s|%s|%s" % [phase_set, phase, move, _staggered, ",".join(tags)]


# ---------------------------------------------------------------------------
# 增援（階段資料的 summon）
# ---------------------------------------------------------------------------

func _tick_summons(delta: float) -> void:
	var config: Dictionary = current_phase()["summon"]
	if config.is_empty() or data.summon == null or data.summon.behavior == null or _summoned >= int(config["total"]):
		return
	_summon_left -= delta
	if _summon_left > 0.0:
		return
	_summon_left = float(config["every"])
	if alive_summons() >= int(config["max_alive"]):
		return
	var tiles: PackedFloat32Array = config["spawn_tiles"]
	_spawn_summon(tiles[_summoned % tiles.size()] * 16.0)


func _spawn_summon(x: float) -> void:
	var at := _floor_at(Vector2(x, global_position.y - 8.0))
	if _make_summon(at) == null:
		return
	Fx.burst(at + Vector2(0, -16.0), data.summon.color, 10, 120.0)


## 在 at（世界座標）放一名增援，下一格加進場景；資料不對就記錯誤並回傳 null。
func _make_summon(at: Vector2) -> Enemy:
	var parent := get_parent() as Node2D
	if parent == null or data.summon == null or data.summon.behavior == null:
		return null
	var minion := data.summon.behavior.new() as Enemy
	if minion == null:
		push_error("[PatternBoss] %s 的增援 %s 的 behavior 不是 Enemy" % [data.id, data.summon.id])
		return null
	minion.configure(data.summon)
	minion.position = parent.to_local(at)
	parent.add_child.call_deferred(minion)
	_summons.append(weakref(minion))
	_summoned += 1
	return minion


## 還活著的增援數（死掉或移除的會從清單拿掉）。
func alive_summons() -> int:
	var kept: Array[WeakRef] = []
	for ref in _summons:
		var minion := ref.get_ref() as Enemy
		if minion != null and not minion.is_queued_for_deletion() and not minion.is_dying():
			kept.append(ref)
	_summons = kept
	return kept.size()


## 這場已經叫出來的增援總數（重試時不會因為重新進場而變多：增援只在頭目醒著時才出現）。
func summoned_total() -> int:
	return _summoned


## 打斷：招式資料的 break_part 在預兆中被打中 break_hits 次，就取消這招並硬直（背部電源也會露出）。
func _on_part_hit(info: DamageInfo) -> void:
	if not fsm.is_in(&"windup"):
		return
	var params := _params()
	if StringName(str(params.get("break_part", ""))) != info.part:
		return
	_break_hits += 1
	if _break_hits < int(params.get("break_hits", 3)):
		return
	_break_hits = 0
	_telegraph_left = 0.0
	_interrupted = true
	Feel.shake_strength(3.0, 0.2)
	fsm.transition(&"yanked")


## 裝甲：資料標 armored 的階段，身體（不是部位）擋下子彈與近戰；爆炸與終結技本來就無視（bypass_guard）。
func _guard(_info: DamageInfo) -> Hurtbox.Guard:
	return Hurtbox.Guard.BLOCK if bool(current_phase()["armored"]) else Hurtbox.Guard.NONE


func _on_blocked(info: DamageInfo) -> void:
	super._on_blocked(info)
	if not _armor_hinted:
		_armor_hinted = true
		EventBus.toast_requested.emit(StoryLocale.optional_text(ARMOR_TEXT, Story.language, "裝甲打不穿。"))



## 完美格擋讓攻擊者暈眩：招式資料有 parry_stagger 的（例如蓄力重擊）改成硬直並打開硬直時的部位；其他招式照舊不受影響。
func _on_stunned() -> void:
	if not (fsm.is_in(&"windup") or fsm.is_in(&"act")):
		return
	var seconds := _param("parry_stagger", 0.0)
	if seconds <= 0.0:
		return
	_stagger_override = seconds
	_slam_result = &"blocked"
	fsm.transition(&"yanked")


# ---------------------------------------------------------------------------
# 鍊子（地盤）
# ---------------------------------------------------------------------------

func _within_leash(x: float) -> bool:
	return absf(x - _anchor.x) <= pattern.leash_length + pattern.close_range


## 拴著時身體中心最遠能到的位置：最前端（資料 leash.front，例如口鼻；沒寫用身體前緣）剛好碰到地上的黃黑線（線畫在錨點 ± 鍊長）。
func _leash_limit(direction: int) -> float:
	var front := pattern.leash_front if pattern.leash_front > 0.0 else data.body_size.x * 0.5
	return _anchor.x + direction * maxf(0.0, pattern.leash_length - front)


## 往 direction 方向還能走多遠（拴著時）。
func _leash_room(direction: int) -> float:
	if not is_leashed():
		return INF
	return maxf(0.0, (_leash_limit(direction) - global_position.x) * direction) if direction != 0 else 0.0


func _leash_velocity(desired: float) -> float:
	if not is_leashed() or desired == 0.0:
		return desired
	return desired if _leash_room(signi(int(signf(desired)))) > 4.0 else 0.0


## 鍊子在身上的扣點（世界座標）：脖子骨頭（零件式外觀用頭的關節），都沒有時用頸部高度。
func _chain_end() -> Vector2:
	var anchor := anchor_node(&"neck") if rig != null else anchor_node(&"head")
	if anchor != null:
		return anchor.global_position
	return global_position + Vector2(0, -data.body_size.y * 0.8)


func _head_point() -> Vector2:
	var anchor := anchor_node(&"head")
	if anchor != null:
		return anchor.global_position
	return global_position + Vector2(0, -data.body_size.y)


# ---------------------------------------------------------------------------
# 擊敗
# ---------------------------------------------------------------------------

func _play_death() -> void:
	var tween := create_tween()
	if pattern != null and pattern.state_poses.has(&"dying"):
		tween.tween_interval(DEATH_COLLAPSE)  # 先倒下（資料 poses.dying），小爆炸炸在倒下的身體上
	for i in 5:
		tween.tween_callback(_death_blast)
		tween.tween_interval(0.2)
	tween.tween_callback(_finish_death)


func _death_blast() -> void:
	var tall := 0.45 if pattern != null and pattern.state_poses.has(&"dying") else 1.0  # 已經趴平的炸在機體上，不炸在半空
	var offset := Vector2(randf_range(-1.0, 1.0) * data.body_size.x * 0.6, -randf() * data.body_size.y * tall)
	Fx.explosion(global_position + offset, 22.0, 0, Combat.Team.PLAYER, &"", Palette.WARNING)


## Death-channel bosses publish only their real dying state.
func completed_channel() -> StringName:
	return pattern.gate_channel if pattern != null and is_dying() else &""


## 擊敗：有頻道就解開機關、收起血條（關卡繼續）；沒有頻道就是關卡頭目，通知關卡結束。
func _finish_death() -> void:
	Fx.flash_light(_center(), Palette.WHITE, 160.0, 2.0, 0.5)
	Fx.burst(_center(), Palette.CYAN, 28, 260.0, 0.6)
	Feel.play(&"boss_death")
	if pattern.gate_channel == &"":
		EventBus.boss_defeated.emit()
	else:
		EventBus.boss_bar_closed.emit()
		EventBus.mechanism_toggled.emit(pattern.gate_channel, true)
		var message := pattern.unlock_message_for(Story.language)
		if not message.is_empty():
			EventBus.toast_requested.emit(message)
	if pattern.state_poses.has(&"dying"):
		_leave_wreck()
	else:
		queue_free()


## 有倒下姿勢的頭目不會炸完就瞬間不見：機體趴在原地冒煙，過一會才淡掉（NE-595）。
func _leave_wreck() -> void:
	var tween := create_tween()
	for i in 3:
		tween.tween_callback(func() -> void: Fx.smoke(_center(), 5, data.body_size.x * 0.4))
		tween.tween_interval(WRECK_REST / 3.0)
	tween.tween_property(self, "modulate:a", 0.0, WRECK_FADE)
	tween.tween_callback(queue_free)


# ---------------------------------------------------------------------------
# 外觀：骨架姿勢與預兆
# ---------------------------------------------------------------------------

## 人在背後時看前方：頭轉不過去，照著看會整個往上仰。
func _rig_aim() -> Vector2:
	var toward := _direction_to_target() if _target() != null else Vector2.ZERO
	return toward if toward.x * facing > 0.0 else Vector2(facing, 0.1).normalized()


## 目前的姿勢名稱：招式資料的 pose_windup／pose_act，其他狀態用資料的 poses；沒有就是空字串。
## 骨架外觀當成骨架動作名，零件式外觀當成零件動畫的狀態名。
func _current_pose() -> StringName:
	var pose: StringName = &""
	if _dying:
		pose = pattern.state_poses.get(&"dying", &"")
	elif fsm.is_in(&"windup"):
		pose = _move().get("pose_windup", &"")
	elif fsm.is_in(&"act"):
		pose = _move().get("pose_act", &"")
	elif fsm.is_in(&"recover"):
		pose = _move().get("pose_recover", &"")
	elif fsm.is_in(&"phase_shift"):
		pose = current_phase().get("shift_pose", &"")
	elif fsm.is_in(&"yanked") and _stagger_pose != &"":
		pose = pattern.state_poses.get(_stagger_pose, &"")
	if pose == &"":
		pose = pattern.state_poses.get(fsm.current, &"")
	return pose


func _creature_state() -> StringName:
	if entrance != null and entrance.playing:
		return super._creature_state()
	var pose := _current_pose()
	return pose if pose != &"" else super._creature_state()


## 骨架動作由招式資料決定（pose_windup／pose_act），睡著時蹲低；登場中照登場的動作。
func _update_rig_action() -> void:
	if entrance != null and entrance.playing:
		super._update_rig_action()
		return
	var action := _current_pose()
	_rig_input.action = action
	if action == &"":
		_rig_input.action_t = 0.0
		return
	var actions: Variant = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH).get("actions", {})
	var duration := 0.5
	var loops := false
	if typeof(actions) == TYPE_DICTIONARY and (actions as Dictionary).has(String(action)):
		duration = maxf(0.05, float(((actions as Dictionary)[String(action)] as Dictionary).get("duration", 0.5)))
		loops = bool(((actions as Dictionary)[String(action)] as Dictionary).get("loop", false))
	var t := fsm.time_in_state / duration
	_rig_input.action_t = fposmod(t, 1.0) if loops else clampf(t, 0.0, 1.0)


func _draw_overlay() -> void:
	if is_leashed():
		_draw_leash()
	elif fsm.is_in(&"phase_shift") and _shift_snaps_chain and not _chain_snapped:
		_draw_leash(true)  # 繃斷前：鍊子拉直發亮
	elif pattern.leash_length > 0.0:
		_draw_chain_stub()
	_draw_drops()
	_draw_custom()


## 標記轟炸的彈體（資料 params.drop：投射物的 id、預兆進行到幾成開始落、幾成落地）：
## 先落地的躺在地上越閃越快，最後才落地的一碰地就爆。只有畫面，傷害仍在預兆結束時。
func _draw_drops() -> void:
	var drop: Variant = _params().get("drop", [])
	if _marks.is_empty() or not fsm.is_in(&"windup") or not drop is Array or (drop as Array).size() != 3:
		return
	var spec := _projectile(str(drop[0]))
	if spec == null:
		return
	var t := _windup_amount()
	for i in _marks.size():
		# 一顆接一顆，同一輪的最後一顆仍在期限內落地。
		var late := 0.25 * float(i) / float(_marks.size()) * (float(drop[2]) - float(drop[1]))
		var fall := clampf(inverse_lerp(float(drop[1]) + late, float(drop[2]) - 0.25 * (float(drop[2]) - float(drop[1])) + late, t), 0.0, 1.0)
		if fall <= 0.0:
			continue
		var at := _marks[i] + Vector2(0.0, -spec.radius - DROP_HEIGHT * (1.0 - fall * fall))
		draw_set_transform(to_local(at), PI * 0.5 if fall < 1.0 else 0.35 * (i % 3 - 1), Vector2.ONE)
		ProjectileArt.paint(self, spec, spec.color, Combat.Team.ENEMY, 24.0 if fall < 1.0 else 0.0)
		draw_set_transform(Vector2.ZERO)
		if fall >= 1.0:
			var period := DROP_BLINK * lerpf(1.0, 0.35, t)
			var lit := 0.75 if Settings.get_reduce_flashes() else 1.0 - fmod(fsm.time_in_state, period) / period
			telegraph_fx().charge(at + Vector2(0.0, -spec.radius), lit, Palette.DANGER, 7.0)


## 鍊子：從錨點（狗屋）到脖子；鬆的時候下垂、拉直時發亮。地上的黃黑警示線標出鍊子的盡頭。
func _draw_leash(straining := false) -> void:
	var start := to_local(_leash_ring())
	var end := to_local(_chain_end())
	var slack := 0.0 if straining else clampf(1.0 - start.distance_to(end) / maxf(1.0, pattern.leash_length + 40.0), 0.0, 1.0)
	var staged := entrance != null and entrance.playing
	var taut := straining or (entrance.pose() == &"yanked" if staged else fsm.is_in(&"yanked") and _yanked_recently)
	if taut and _ring_shake <= 0.0:
		_ring_shake = 1.0
	# 拉直時燒得發燙但不洗白（NE-484：太亮會在胸前畫出一條全白的線）。
	GearArt.draw_chain(self, start, end, 46.0 * slack, Color(1.5, 1.05, 0.7) if taut else Color.WHITE)
	for side: float in [-1.0, 1.0]:
		_draw_leash_mark(to_local(Vector2(_anchor.x + side * pattern.leash_length, global_position.y)), side)


## 鍊子鎖在地上那根鐵樁的環上；扯到底時整根跟著晃，鍊子的這一頭也跟著動。
func _leash_ring() -> Vector2:
	return _anchor + Vector2(0.0, -STAKE_HEIGHT).rotated(_ring_tilt())


func _ring_tilt() -> float:
	return sin(_ring_shake * 42.0) * 0.2 * _ring_shake * _ring_shake


func _tick_stake(delta: float) -> void:
	if pattern == null or pattern.leash_length <= 0.0:
		return
	if _stake == null:
		_stake = GearArt.sprite(&"stake", STAKE_HEIGHT)
		_stake.top_level = true
		_stake.show_behind_parent = true
		add_child(_stake)
		move_child(_stake, 0)
		_stake.global_position = _anchor + Vector2(0.0, 1.0)
	_ring_shake = maxf(0.0, _ring_shake - delta * 1.6)
	_stake.rotation = _ring_tilt()


## 鍊斷之後：項圈上垂著一小截斷鍊（提醒牠已經不受地盤限制）。
func _draw_chain_stub() -> void:
	var start := to_local(_chain_end())
	var below := maxf(0.0, start.y + CHAIN_STUB + 1.0)  # 趴下時垂不下去的那一段攤在地上
	GearArt.draw_chain(self, start, start + Vector2(-facing * (4.0 + below), CHAIN_STUB - below))


## 鍊子盡頭的地面標記：地上一段黃黑相間的警示帶，加一根短樁（往地盤外側延伸，玩家站在帶子外面就安全）。
func _draw_leash_mark(edge: Vector2, side: float) -> void:
	GearArt.fit(self, &"hazard_paint", Rect2(Vector2(minf(edge.x, edge.x + side * 26.0), edge.y - 2.6), Vector2(26.0, 4.2)))
	GearArt.fit(self, &"stake", Rect2(edge + Vector2(-3.2, -16.0), Vector2(4.8, 17.0)))


func _show_telegraph() -> void:
	if fsm.is_in(&"windup"):
		_show_windup(_windup_amount())
	if not _marks.is_empty():
		var radius := _param("radius", 22.0)
		for mark in _marks:
			telegraph_fx().ground(mark + Vector2(-radius, 0), mark + Vector2(radius, 0), 0.3 + 0.7 * _windup_amount(), Palette.WARNING)
	_show_open_parts()


## 預兆走到哪裡（0～1）。
func _windup_amount() -> float:
	return 1.0 - clampf(_telegraph_left / maxf(0.01, telegraph_seconds(_move_id)), 0.0, 1.0)


## 每一種招式的預警都用真的現象：會衝過、踩到、打到的地面先震起塵土，會射擊的先亮雷射。
func _show_windup(t: float) -> void:
	match StringName(_move()["kind"]):
		&"lunge":
			_show_lunge_path(t)
		&"burst":
			_aim_beam(_muzzle(), _aim_dir, lerpf(0.5, 1.0, t) if is_aim_locked() else 0.0)
		&"bark":
			telegraph_fx().charge(_head_point(), 0.7 * t, Palette.WARNING, 9.0)
			telegraph_fx().ground(global_position + Vector2(-data.body_size.x * 0.7, 0), global_position + Vector2(data.body_size.x * 0.7, 0), t)
		&"pounce":
			var half := data.body_size.x * 0.5
			var landing := Vector2(_pounce_x, global_position.y)
			telegraph_fx().ground(landing + Vector2(-half, 0), landing + Vector2(half, 0), 0.3 + 0.7 * t, Palette.WARNING)
		&"slam":
			var rect := slam_rect()
			telegraph_fx().ground(global_position + Vector2(rect.position.x, 0), global_position + Vector2(rect.end.x, 0), 0.3 + 0.7 * t, Palette.WARNING)
		&"fan":
			_show_fan(t)
		&"rush":
			telegraph_fx().ground(global_position, Vector2(_rush_x, global_position.y), 0.25 + 0.6 * t)


## 衝撞的路線：地面從腳前一路震到停下的地方；會撞牆或扯到鍊子時，盡頭震得更高。
func _show_lunge_path(t: float) -> void:
	var from := global_position
	var to := Vector2(_lunge_end_x, global_position.y)
	telegraph_fx().ground(from, from.lerp(to, minf(1.0, 0.35 + t)), 0.25 + 0.75 * t)
	if _lunge_hits_leash or _lunge_crashes:
		var front := to + Vector2(facing * _param("front", data.body_size.x * 0.5), 0) if _lunge_crashes else to
		telegraph_fx().ground(front + Vector2(-8, 0), front + Vector2(8, 0), t, Palette.WARNING)


## 徒手撒出去的扇形：靠甩手的動作看方向，手上那一疊先反光，鎖定後明顯變亮。
func _show_fan(t: float) -> void:
	telegraph_fx().glint(_muzzle(), lerpf(0.75, 1.0, t) if is_aim_locked() else 0.45 * t, Palette.WARNING, 11.0 if is_aim_locked() else 8.0)


## 打開的部位（現在打得到的弱點）裡面的線路露出來：亮橙色的光與跳動的電弧，讓「現在打這裡」一眼看得出來。
## 一直打開的部位（例如人形頭目的頭）不加任何提示：敵人身上的介面標記要克制（NE-262）。
func _show_open_parts() -> void:
	for id: StringName in _parts_by_id:
		if is_part_open(id) and str(pattern.parts_open.get(id, "always")) != "always":
			_show_open_part(global_position + _parts_by_id[id].shape_offset(), float(pattern.parts_marker.get(id, 1.0)))


## strength：資料 parts.<id>.marker，調暗時同時縮小，泛光不蓋掉部位周圍的姿勢。
func _show_open_part(at: Vector2, strength := 1.0) -> void:
	var pulse := 0.5 + 0.5 * sin(_anim_time * 18.0)
	var size := lerpf(4.0, 8.0, strength)
	telegraph_fx().charge(at, (0.3 + 0.25 * pulse) * lerpf(0.6, 1.0, strength), Palette.WARNING, size)
	telegraph_fx().arc(at + Vector2(-size, -size * 0.6), at + Vector2(size, size * 0.7), (0.3 + 0.3 * pulse) * strength, Palette.WARNING, size * 0.8)


## 骨架載入失敗時的程式繪製：一塊機甲身體與發光的眼睛。
func _draw_body(color: Color) -> void:
	var w := data.body_size.x
	var h := data.body_size.y
	draw_rect(Rect2(-w * 0.5, -h, w, h * 0.7), color)
	draw_line(Vector2(-w * 0.3, -h * 0.3), Vector2(-w * 0.35, 0), color.darkened(0.45), 5.0)
	draw_line(Vector2(w * 0.3, -h * 0.3), Vector2(w * 0.35, 0), color.darkened(0.45), 5.0)
	var eye := LightKit.glow(Palette.DANGER, 3.5 if is_telegraphing() else 1.8)
	draw_line(Vector2(facing * w * 0.05, -h * 0.85), Vector2(facing * w * 0.35, -h * 0.85), eye, 2.5)


# ---------------------------------------------------------------------------
# 子類別的自訂招式種類（資料的 custom_kinds）：只覆寫需要的掛鉤
# ---------------------------------------------------------------------------

## 這個子類別有沒有實作某個自訂招式種類；沒有實作的種類不會被選（_setup_states 會記錄錯誤）。
func _implements_kind(_kind: StringName) -> bool:
	return false


## 自訂種類的使用條件（例如要玩家在正面）；預設可用。
func _custom_move_usable(_id: StringName, _kind: StringName) -> bool:
	return true


## 自訂種類的預兆開始（預兆時間已開始計時）。
func _custom_windup_enter(_kind: StringName) -> void:
	pass


## 自訂種類的預兆每影格；可以 transition 到別的狀態（例如被打斷）。
func _custom_windup_tick(_kind: StringName, _delta: float) -> void:
	pass


## 自訂種類的出招開始。
func _custom_act_enter(_kind: StringName) -> void:
	pass


## 自訂種類的出招每影格；預設立即收招，子類別結束時自己 transition 到 recover（或別的狀態）。
func _custom_act_tick(_kind: StringName, _delta: float) -> void:
	fsm.transition(&"recover")


## 子類別的疊加圖層（預兆線、外接零件）；畫在打開部位的光圈底下。
func _draw_custom() -> void:
	pass


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------

func _projectile(id: String) -> ProjectileSpec:
	if not id.is_empty():
		var spec := data.find_projectile(StringName(id))
		if spec != null:
			return spec
	return data.projectile


## 往下找地面（世界座標）；找不到就用原本的高度。
func _floor_at(point: Vector2) -> Vector2:
	_floor_ray.from = point + Vector2(0, -24)
	_floor_ray.to = point + Vector2(0, 240)
	_floor_ray.collision_mask = Layers.SOLID
	var hit := get_world_2d().direct_space_state.intersect_ray(_floor_ray)
	return hit["position"] if not hit.is_empty() else point
