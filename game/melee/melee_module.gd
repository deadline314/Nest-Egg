class_name MeleeModule
extends Node
## 近戰攻擊模組（NE-277）：自己管招式的播放（前搖、出招、收招、可取消點）、連段、判定與命中回饋。
## 招式全部是資料（MeleeSet：預設那組 data/feel/melee.json，近戰武器各一份 data/melee/<id>.json）；
## 新增一把近戰武器只加資料，不改這裡。
##
## 和主角的約定（host）：模組只讀寫主角的位置、面向、準星、速度、架式值與裝備，判定透過主角的受擊框查詢；
## 主角的槍械、瞄準與手臂程式不知道招式的細節，只問「現在能不能動、能不能取消、該播哪個姿勢」。
## 終結技（打破防的敵人）是主角自己的動作：沒拿近戰武器時按近戰鍵，模組先問主角有沒有可以終結的目標。

enum Phase { NONE, WINDUP, ACTIVE, RECOVERY }

## 近戰的兩個按鍵：近戰鍵一律是近戰；射擊鍵只有拿著近戰武器時是近戰。
const LUNGE_COAST := 0.06  # 踏步的速度乘上這麼多秒，差不多是滑出去的距離
const LUNGE_GAP := 2.0
const ACTIONS: Array[StringName] = [&"melee", &"shoot"]
## 揮擊跟著準星時，離水平方向最多偏幾度（弧度）。
const AIM_LIMIT := 1.2
## 近戰命中時，材質聲墊在招式自己的命中聲底下的量（分貝）。
const MATERIAL_UNDER_MELEE_DB := -6.0
## 擊退吃不到這麼多的敵人（很重），一走路就把擊退蓋掉；刺中時另外頂退這一小步（像素）。
const STAB_LIGHT := 0.15
const STAB_STEP := 3.0
## 打中時兩個人的身體至少離這麼遠（主角中心到對方身體邊緣，像素），太近的人用這個速度頂開。
const BODY_GAP := 29.0
const BODY_GAP_SPEED := 240.0
## 打到的點離主角中心不到這麼遠（像素）：刀從身後掃出來就先碰到伸過來的手腳，火花改放在離刀尖最近的地方。
const TOO_NEAR := 14.0
## 牆面朝外的方向多水平才算砍到牆。
const WALL_NORMAL := 0.7
## 動作進度上三段的分界（角色姿勢依它播放）：前搖 0～0.4、出招 0.4～0.7、收招 0.7～1。
const POSE_ACTIVE_FROM := 0.4
const POSE_RECOVERY_FROM := 0.7
## 閃避剩這麼多秒時，先按好的近戰就出手。
const DASH_LINK_LEAD := 0.08
## 閃避結束後這段時間內按近戰仍算「閃避接攻擊」（秒）。
const DASH_LINK_WINDOW := 0.12
## 下墜招式（plunge）最多舉著武器落多久；掉進深處時到了就直接出手。
const PLUNGE_MAX_SECONDS := 1.2
## 多近的人可以滑到他背後，也是滑過去之後算不算還在他旁邊（像素）。
const SLIP_REACH := 44.0
## 錘頭離地多近算砸到地面（像素），以及裂開的範圍（半寬）。
const GROUND_CONTACT := 7.0
const GROUND_RADIUS := 26.0

var host: Player
var commands: MeleeCommandInput
var cooldown_left := 0.0
var phase := Phase.NONE
var time := 0.0
var attack: Dictionary = {}
var chain: Array = []
var paid_tail := "" # 付費尾招的身分在連段開始時決定，不因即時修改而重算。
## 這一段連段用的招式組：沒拿近戰武器是預設近戰，拿著近戰武器是那把武器的組；中途換武器就從第一招重新開始。
var set_in_use: MeleeSet = MeleeData.default_set()
## 這一揮的命中回饋（頓幀、命中聲）是否已經播過；持續判定的招式只在第一個命中時播一次。
var feedback_done := false
var weapon_id: StringName = &""
var swing_facing := 1
var swing_direction := Vector2.RIGHT
var index := -1
var landed := false
var hit_ids: Dictionary = {}
var buffer_left := 0.0
var combo_left := 0.0
var visual_left := 0.0
## 多段判定（MeleeMove.hits）：目前開到第幾段（-1＝還沒開始）、這一段是否已經播過命中聲。
var hit_window := -1
## 等級加成還沒湊滿一點的零頭（_damage_now）。
var _damage_left := 0.0
var _window_sound_done := false
var _swing_sound_pending := false
## Reused until the first damaging contact is dispatched. LIGHT reactions also share that first pause.
var _first_contact_targets: Array[Node] = []
## 按住招式（MeleeSet.hold）：這一招是不是按住招式、模式（charge 蓄力／sustain 持續／repeat 重複／grab 捲住）、
## 蓄滿了沒有、持續模式下一次判定的時間。
var hold_mode := ""
var charged := false
## 這次按住已經捲過一次（grab）：放開再按才會再捲。
var _hold_spent := false
var _sustain_tick := 0.0
var dash_link_left := 0.0
## 這次離地已經托過一次（lift）；落地才恢復，不能靠連揮停在空中。
var _air_lift_used := false
## Armed contacts resolve only after this physics frame's rig and held weapon have been published.
var _contact_pending := false
var _contact_previous := 0.0
var _contact_current := 0.0
var _sustain_contact_pending := false
var _manual_contact_pending := false
var _ground_struck := false
var _wall_struck := false
var _in_contact_window := false
var _recovery_pending := false
var _recovery_pose_from := POSE_RECOVERY_FROM
var contact_from := 1.0
var contact_to := 1.0
var last_contact := Vector2.INF
## 用手上的武器格擋時的動作。
var guard := MeleeGuard.new()



func _init(p_host: Player = null) -> void:
	name = "Melee"
	host = p_host
	commands = MeleeCommandInput.new()
	commands.player = p_host
	add_child(commands)


# ---------------------------------------------------------------------------
# 狀態查詢（主角、外觀、HUD 用）
# ---------------------------------------------------------------------------

func is_active() -> bool:
	return phase != Phase.NONE


## 命中後收招只要等 cancel_after 秒就能取消（接下一招、衝刺、射擊）；揮空要吃滿收招。
func is_cancellable() -> bool:
	if phase == Phase.NONE:
		return true
	return phase == Phase.RECOVERY and landed and time >= float(attack["cancel_after"])


func is_locked() -> bool:
	return not is_cancellable()


## 能不能閃避離開這一招：命中後的取消點，或這一招自己寫的 evade_after（揮空也算）／evade_windup。
func can_evade() -> bool:
	if is_cancellable():
		return true
	if phase == Phase.WINDUP:
		return bool(attack.get("evade_windup", false))
	return phase == Phase.RECOVERY and attack.has("evade_after") and time >= float(attack["evade_after"])


## 起跳時收招已經可以離開就直接結束，空中馬上能接空中招；沒有空中招的武器照舊邊跳邊收招。
func release_for_jump() -> void:
	if phase == Phase.RECOVERY and can_evade() and not set_in_use.link("air").is_empty():
		end(false)


## 手上這把武器的格擋動作；空的＝沒拿近戰武器，或這把還是用臂盾擋。
func guard_move() -> Dictionary:
	return MeleeData.set_of(host.loadout.active_weapon()).guard() if host.holds_melee_weapon() else {}


## 收招中能不能直接架起武器：和閃避同一個時間點，前搖與出招照樣要付完。排了下一刀就先出刀；這一格才按下格擋就先擋。
func can_guard(just_pressed: bool) -> bool:
	return not is_locked() or (phase == Phase.RECOVERY and can_evade() and (just_pressed or buffer_left <= 0.0) and not guard_move().is_empty())


## 近戰期間的移動倍率（前搖與收招比較慢，出招時往前衝）。
func move_scale() -> float:
	return 1.0 if phase == Phase.NONE else float(attack["move_scale"])


func is_swinging() -> bool:
	return visual_left > 0.0


## 目前這一招的動作進度 0~1（前搖 0~0.4、出招 0.4~0.7、收招 0.7~1），不在近戰中回傳 -1；角色揮砍動作依它播放。
func pose_progress() -> float:
	match phase:
		Phase.WINDUP:
			# 前搖的最後一格還差一個物理影格才進出招（出招段的時間從 0 開始），分母多算一格，
			# 動作進度才不會在前搖最後一格就到 0.4、出招第一格又停在 0.4（揮得最快的那一格卡住，NE-488）。只影響畫面。
			return clampf(time / (maxf(0.001, float(attack["windup"])) + 1.0 / Engine.physics_ticks_per_second), 0.0, 1.0) * POSE_ACTIVE_FROM
		Phase.ACTIVE:
			var active := maxf(0.001, float(attack["active"]))
			if hold_mode == "sustain" and time > active:
				# 持續中：停在出招段的 hold_at（戰戟把戟頭頂在前面）。
				return clampf(float(set_in_use.hold().get("hold_at", POSE_RECOVERY_FROM)), POSE_ACTIVE_FROM, POSE_RECOVERY_FROM)
			return POSE_ACTIVE_FROM + clampf(time / active, 0.0, 1.0) * (POSE_RECOVERY_FROM - POSE_ACTIVE_FROM)
		Phase.RECOVERY:
			return lerpf(_recovery_pose_from, 1.0, clampf(time / maxf(0.001, float(attack["recovery"])), 0.0, 1.0))
	return -1.0


## 目前這一招的動作名稱（資料的 pose：slash 斜斬、overhead 劈砍、thrust 刺擊、sweep 橫掃）。
func pose() -> String:
	return str(attack.get("pose", "slash")) if phase != Phase.NONE else ""


## 這一招現在的身體動作（骨盆前後、上下、胸口轉角）；不在近戰中是零。
func body_now() -> Vector3:
	return MeleeMove.body_at(attack, pose_progress()) if phase != Phase.NONE else Vector3.ZERO


## 這一招現在的武器路徑 (握把方向, 握把離肩膀的距離, 武器傾角)；沒有路徑或不在近戰中回傳空陣列。方向是朝右空間，已經加上這一揮的瞄準偏轉。
func path_now() -> PackedFloat32Array:
	return path_of(attack, pose_progress()) if phase != Phase.NONE else PackedFloat32Array()


func path_of(def: Dictionary, progress: float) -> PackedFloat32Array:
	var sample := MeleeMove.path_at(def, progress)
	if not sample.is_empty() and bool(def["aim_follow"]):
		sample[0] += Vector2(swing_direction.x * swing_facing, swing_direction.y).angle()
	return sample


## 已經按了下一下、收完就會接的那一招（跟隨段走完才算）；還沒按、連段到底或在空中是空的。只給畫面用。
func coming_attack() -> Dictionary:
	# 按得太早、等不到可以接的那一刻就過期的不算，不然會先演下一刀的預備再退回來。
	var wait := maxf(0.0, float(attack["cancel_after" if landed else "recovery"]) - time) if phase == Phase.RECOVERY else INF
	if (commands.remaining() <= wait and not _next_follows()) or index >= chain.size() - 1 or time < MeleeMove.follow(attack) or _is_airborne():
		return {}
	return set_in_use.live_attack(_step(set_in_use, str(chain[0 if _next_is_off() else index + 1])))


## 離 def 出手還有幾秒；waiting＝這一招的收招還沒走完，def 是下一招。只給畫面用。
func until_strike(def: Dictionary, waiting: bool) -> float:
	if waiting:
		return maxf(0.0, float(attack["recovery"]) - time) + float(def["windup"])
	return maxf(0.0, float(def["windup"]) - time)


## 這一招要不要雙手握。
func two_handed_now() -> bool:
	if guard.is_shown():
		return MeleeMove.hands(guard.move) == 2
	return phase != Phase.NONE and MeleeMove.hands(attack) == 2


## 揮擊的方向：預設朝面向水平揮；aim_follow 的招式（長柄的刺擊、鞭）跟著準星，但限制在水平上下約 70 度內。
func direction(def: Dictionary) -> Vector2:
	if phase != Phase.NONE:
		return swing_direction
	return aim_direction(def)


func aim_direction(def: Dictionary) -> Vector2:
	if not bool(def["aim_follow"]):
		return Vector2(host.facing, 0.0)
	var angle := clampf(Vector2(host.aim_dir.x * host.facing, host.aim_dir.y).angle(), -AIM_LIMIT, AIM_LIMIT)
	return Vector2(cos(angle) * host.facing, sin(angle))


## 刀身現在的方向；鞭子是軟的、還沒有畫面時用揮過去的方向。
func held_direction(def: Dictionary) -> Vector2:
	return direction(def) if set_in_use.mark() == "welt" or host._visual == null else host._visual.melee_held().blade_direction()


## 這一招的特效顏色（軌跡的 color，沒寫用青色）。
static func color_of(def: Dictionary) -> Color:
	var trail: Variant = def.get("trail")
	return Color.from_string(str((trail as Dictionary).get("color", "")), Palette.CYAN) if typeof(trail) == TYPE_DICTIONARY else Palette.CYAN


## 這一招的出手聲與命中聲（資料缺漏時用內建預設）。
static func sounds_of(def: Dictionary) -> Dictionary:
	var sounds: Variant = def.get("sounds")
	var result := {"swing": "melee_swing", "hit": "melee_hit"}
	if typeof(sounds) == TYPE_DICTIONARY:
		result.merge(sounds as Dictionary, true)
	return result


# ---------------------------------------------------------------------------
# 輸入與出招
# ---------------------------------------------------------------------------

## 每個物理影格的近戰按鍵：按下（含提早按的緩衝）出招或排進下一段；回傳是否吃掉這一格（從沒出招變成出招）。
## 鍵鼠與手把走同一條路（兩個近戰按鍵的規則相同）。
func poll_input() -> bool:
	for action in ACTIONS:
		if action == &"shoot" and not host.holds_melee_weapon():
			continue
		commands.poll(action)
	if commands.remaining() > 0.0:
		if phase == Phase.NONE:
			host.is_blocking = false  # 架著武器直接出刀；還按著格擋就在收招時架回來
			try_attack()
			return true
		buffer_left = commands.remaining()
	return false


## 閃避中的近戰鍵：先記著，閃避走到最後 DASH_LINK_LEAD 秒（前搖更短就用前搖）才出手，前搖長的招式也不會把閃避吃掉；
## 前面的敵人已經進到打得到的距離也出手，不會穿過他才揮。回傳要不要提早結束閃避。
func wants_dash_link(dash_left: float) -> bool:
	if not host.holds_melee_weapon():
		return false
	for action in ACTIONS:
		commands.poll(action)
	var next_set := MeleeData.set_of(host.loadout.active_weapon())
	if commands.remaining() <= 0.0 or not host.is_on_floor() or next_set.link("dash").is_empty():
		return false
	var next := next_set.live_attack(next_set.link("dash"))
	return dash_left <= minf(DASH_LINK_LEAD, float(next.get("windup", 0.0))) or foe_ahead(float(next.get("range", 0.0)))


## 面前這個距離內、差不多同一個高度有沒有敵人。
func foe_ahead(distance: float) -> bool:
	for node in host.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying():
			continue
		var offset := enemy.global_position - host.global_position
		if offset.x * host.facing > 0.0 and absf(offset.x) <= distance and absf(offset.y) < Player.BODY_SIZE.y:
			return true
	return false


## 往前踏還剩多少地方才會碰到面前那個人的身體（碰到會受傷、被彈開）；面前沒有人是 INF。
func _room_ahead() -> float:
	var room := INF
	for node in host.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying():
			continue
		var offset := enemy.global_position - host.global_position
		var ahead := offset.x * swing_facing
		if ahead > 0.0 and absf(offset.y) < Player.BODY_SIZE.y:
			room = minf(room, maxf(0.0, ahead - (enemy.hit_box_size().x + Player.BODY_SIZE.x) * 0.5 - LUNGE_GAP))
	return room


## 這一下該從哪一招開始：空中招、閃避接攻擊，或空字串（照連段）。
func _entry_move() -> String:
	if not host.holds_melee_weapon():
		return ""
	var next_set := MeleeData.set_of(host.loadout.active_weapon())
	if _is_airborne():
		return next_set.link("air")
	return next_set.link("dash") if dash_link_left > 0.0 else ""


## 剛走出平台邊緣還能起跳的那一小段不算離地。
func _is_airborne() -> bool:
	return not host.is_on_floor() and host._coyote_left <= 0.0


## 拿著近戰武器按住：第一招打完還按著，就接這把武器的按住招式（蓄力、持續或重複）；
## 沒有按住招式的組照舊重複第一招。按住招式自己一條連段，不會跳到第二段以後。
func handle_held() -> void:
	if phase != Phase.NONE or _hold_spent or not is_held():
		return
	if _is_airborne() and not _entry_move().is_empty():
		return  # 空中招要自己按，按著不放不會在空中蓄力或連揮
	if not start_hold():
		try_attack(false)


## 兩個近戰按鍵有沒有按著（射擊鍵只在拿著近戰武器時算；丟東西用掉的那一下射擊鍵要先放開才算，NE-254）。
func is_held() -> bool:
	return Input.is_action_pressed(&"melee") or (host.holds_melee_weapon() and Input.is_action_pressed(&"shoot") and not (host.carry != null and host.carry.holds_back_shoot()))


## 出這把武器的按住招式；沒有按住招式、狀態不允許或電量不足回傳 false。
func start_hold() -> bool:
	if host.state != Player.State.NORMAL or host.is_blocking or GameplayLock.is_locked() or host.get_tree().paused or cooldown_left > 0.0:
		return false
	var weapon := host.loadout.active_weapon()
	var next_set := MeleeData.set_of(weapon)
	var spec := next_set.hold()
	if spec.is_empty():
		return false
	var id := str(spec["attack"])
	chain = [id, str(spec["release"])] if spec.has("release") else [id]
	index = -1
	paid_tail = ""
	set_in_use = next_set
	if not start_attack(true):
		return false
	hold_mode = str(spec["mode"])
	_hold_spent = hold_mode == "grab"
	return true

## 近戰鍵：附近有破防敵人時發動終結技，否則進入連段斬擊（前搖、出招、收招；預設連段輕、輕、重，近戰武器用自己的連段）。
## 出招中再按會緩衝，收招可取消的時間點到了就接下一段。回傳是否吃掉這次按鍵。
func try_attack(continue_combo := true) -> bool:
	if host.state != Player.State.NORMAL or host.is_blocking or GameplayLock.is_locked() or host.get_tree().paused:
		return false
	if phase != Phase.NONE:
		commands.queue_command()
		buffer_left = commands.remaining()
		return true
	if cooldown_left > 0.0:
		return false
	var armed := host.holds_melee_weapon()
	if not armed:
		host.loadout.cancel_reload()  # 近戰武器的「換彈」是充電，揮擊不取消它
	var target := host._find_finisher_target() if not armed else null
	if target != null:
		commands.consume()
		host._start_finisher(target)
		return true
	return start_attack(continue_combo and combo_left > 0.0, _entry_move())


## 開始一段揮擊；近戰武器每揮消耗電量，電量不足（充電中）揮不出去並回傳 false。
## entry 是從閃避或空中接進來的招式（見 MeleeSet.LINKS）：取代連段第一下；空中招自己一條，不接地面連段。
func start_attack(continue_combo: bool, entry := "") -> bool:
	var weapon := host.loadout.active_weapon()
	var next_set := MeleeData.set_of(weapon)
	if next_set != set_in_use or not entry.is_empty() or _next_is_off():
		continue_combo = false
	var combo := chain if continue_combo and not chain.is_empty() else next_set.combo(weapon != null and Progression.has_upgrade(weapon, next_set.extension_upgrade()))
	if not entry.is_empty():
		combo = [entry] if entry == next_set.link("air") else [entry] + combo.slice(1)
	# 尾招不能環回首招；整條招式於首招選定。
	if continue_combo and index >= combo.size() - 1:
		return false
	var next_index := index + 1 if continue_combo and index >= 0 else 0
	var tail_id := paid_tail if continue_combo else next_set.extension_attack()
	var def := next_set.attack(_step(next_set, str(combo[next_index])), not tail_id.is_empty() and str(combo[next_index]) == tail_id)
	if def.is_empty():
		end(false)
		return false
	var cost := float(def["guard_cost"])
	if not is_finite(cost) or cost < 0.0 or cost > host.guard or (cost > 0.0 and host._guard_lockout_left > 0.0):
		end(false)
		return false
	if weapon != null and weapon.is_melee() and not def.get("yank", false) and not def.get("answer", false) and not _spend_charge(weapon):  # 拉的電在捲住時付過了
		end(false)
		return false
	if host.loadout.active_weapon() != weapon:
		end(false)
		return false
	if cost > 0.0:
		host.guard -= cost
		host._guard_regen_delay_left = float(def["windup"]) + float(def["active"]) + float(def["recovery"]) + host.guard_stats.guard_regen_delay()
		host._emit_guard()
	InputFeel.resolve(&"melee")
	set_in_use = next_set
	chain = combo
	paid_tail = tail_id if combo.has(tail_id) else ""
	index = next_index
	attack = def
	commands.consume()
	weapon_id = weapon.id if weapon != null else &""
	var behind := host.slip.side(SLIP_REACH)  # 剛滑到他背後、準星還指著原本那邊：接著打的還是他
	if behind != 0 and behind != host.facing and not foe_ahead(SLIP_REACH):
		host.rest_aim(Vector2(behind, 0.0))
	swing_facing = host.facing
	swing_direction = aim_direction(attack)
	phase = Phase.WINDUP
	time = 0.0
	landed = false
	feedback_done = false
	hit_ids.clear()
	_first_contact_targets.clear()
	hit_window = -1
	_window_sound_done = false
	_swing_sound_pending = false
	hold_mode = ""
	charged = false
	_sustain_tick = 0.0
	_clear_pending_contacts()
	_recovery_pose_from = POSE_RECOVERY_FROM
	buffer_left = 0.0
	combo_left = 0.0
	dash_link_left = 0.0
	visual_left = float(attack["windup"]) + float(attack["active"]) + 0.04
	var windup_sound := StringName(str(sounds_of(attack).get("windup", "")))
	if def.has("hop") and host.is_on_floor():
		host.velocity.y = -float(def["hop"])
	if def.has("slip"):
		host.slip.start(host.slip.find(SLIP_REACH), float(def["windup"]), float(def.get("clear", SlipPast.CLEAR)))
	if not windup_sound.is_empty():   # 拖著、舉起來也有聲音；揮空與命中另外各有自己的
		Sfx.play_named(windup_sound, -6.0)
	return true


## 完美格擋之後的反擊：這把武器寫了 answer 就出那一招，打出去之前不會受傷。
func answer() -> bool:
	var id := str(guard_move().get("answer", ""))
	if id.is_empty() or not start_attack(false, id):
		return false
	host.health.grant_invulnerability(float(attack["windup"]) + float(attack["active"]), false)
	return true


## 連段這一步真的要出的招：要滑到人背後的那一招，面前沒有滑得過去的人就換成它寫的另一招。
func _step(from: MeleeSet, id: String) -> String:
	var plain := str(from.live_attack(id).get("slip", ""))
	return id if plain.is_empty() or host.slip.find(SLIP_REACH) != null else plain


## 接下來那一下出不來，連段從第一下重來：要拉但鞭子沒捲住東西（甩空、對方倒了）、要接收尾但這一下沒打到人。
func _next_is_off() -> bool:
	var next := _next_in_chain()
	return bool(next.get("yank", false)) and not host.whip_catch.is_wrapped() or bool(next.get("auto", false)) and not _next_follows()


## 打到人了，下一下自己接上去，不用再按。
func _next_follows() -> bool:
	return landed and bool(_next_in_chain().get("auto", false)) and foe_ahead(SLIP_REACH)


func _next_in_chain() -> Dictionary:
	return set_in_use.live_attack(str(chain[index + 1])) if index >= 0 and index < chain.size() - 1 else {}


## 近戰武器的電量（沿用彈匣）：沒有電量限制的武器直接通過；電量不足時喀一聲、不揮擊。
func _spend_charge(weapon: WeaponData) -> bool:
	if not weapon.has_magazine() or host.loadout.consume_ammo():
		return true
	host._dry_fire()
	return false


## 每個物理影格推進近戰三段與模組自己的計時器（主角的計時器階段呼叫）。
func tick(delta: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - delta)
	dash_link_left = maxf(0.0, dash_link_left - delta)
	if _hold_spent and not is_held():
		_hold_spent = false
	if host.is_on_floor():
		_air_lift_used = false
	_tick_phase(delta)
	visual_left = maxf(0.0, visual_left - delta)


func _tick_phase(delta: float) -> void:
	buffer_left = commands.remaining()
	if phase == Phase.NONE:
		if not host.is_blocking:
			combo_left = maxf(0.0, combo_left - delta)  # 用武器擋著的時候連段等著，擋完接得回去
		if combo_left <= 0.0:
			index = -1
		return
	if host.state in [Player.State.DEAD, Player.State.FINISHER, Player.State.STAGGERED, Player.State.MOUNTED, Player.State.PHONE]:
		end(false)
		return
	time += delta
	match phase:
		Phase.WINDUP:
			if time >= float(attack["windup"]) and not _keep_charging() and not _keep_plunging():
				phase = Phase.ACTIVE
				time = 0.0
				_strike()
		Phase.ACTIVE:
			_advance_hit_windows(time - delta)
			if phase != Phase.ACTIVE:
				return  # 打中後開始對話或被中斷，這一招已經清掉
			if _keep_sustaining(delta) or _keep_gripping():
				return
			if time >= float(attack["active"]):
				if _uses_visible_contact():
					_recovery_pending = true
				else:
					_enter_recovery()
		Phase.RECOVERY:
			if (buffer_left > 0.0 or _next_follows()) and is_cancellable() and index < chain.size() - 1 and (landed or not _next_is_off()):
				if not start_attack(true, _entry_move() if _is_airborne() else ""):
					end()
			elif time >= float(attack["recovery"]):
				end()


func end(keep_combo := true) -> void:
	var was_active := phase != Phase.NONE
	_finish_swing_sound()
	_clear_pending_contacts()
	_first_contact_targets.clear()
	phase = Phase.NONE
	visual_left = 0.0
	if was_active:
		combo_left = set_in_use.combo_window() if landed or buffer_left > 0.0 else set_in_use.combo_window() * 0.5
		cooldown_left = 0.0
	host.slip.stop()
	hold_mode = ""
	charged = false
	if not keep_combo or index >= chain.size() - 1:
		index = -1
		chain.clear()
		paid_tail = ""
		if commands != null:
			commands.clear()
		combo_left = 0.0
		buffer_left = 0.0
		hit_ids.clear()
		attack = {}
		time = 0.0
		landed = false
		feedback_done = false


## 中斷不保留連段；換武器亦不能免費消除尚未承擔的動作時間。
func interrupt(preserve_risk := false) -> void:
	var remaining := 0.0
	# 打中之後到了可以離開的時間點，換武器就不再多等（命中後接開槍）；揮空照樣付完。
	if preserve_risk and phase != Phase.NONE and not (landed and phase == Phase.RECOVERY and can_evade()):
		remaining = float(attack["recovery"])
		if phase == Phase.WINDUP:
			remaining += maxf(0.0, float(attack["windup"]) - time) + float(attack["active"])
		elif phase == Phase.ACTIVE:
			remaining += maxf(0.0, float(attack["active"]) - time)
		else:
			remaining = maxf(0.0, remaining - time)
	var cooldown := cooldown_left
	end(false)
	cooldown_left = maxf(cooldown, remaining)


# ---------------------------------------------------------------------------
# 判定與命中回饋
# ---------------------------------------------------------------------------

## 出招的瞬間：往前衝、排入當格可見姿勢後的判定；同一揮對同一目標只命中一次。有 sweep 的招式在出招區間內每個影格再判定。
func _strike() -> void:
	var def := attack
	if def.has("slip") and host.slip.side(SLIP_REACH) == -swing_facing:  # 已經在他背後，轉過身來了
		swing_facing = -swing_facing
		host.rest_aim(Vector2(swing_facing, 0.0))
		swing_direction = aim_direction(def)
	host.velocity.x += float(swing_facing) * minf(float(def["advance"]), _room_ahead() / LUNGE_COAST)
	if def.has("lift") and not host.is_on_floor() and not _air_lift_used:
		_air_lift_used = true
		host.velocity.y = minf(host.velocity.y, -float(def["lift"]))
	if host._visual != null:
		host._visual.notify_melee_swing(def.get("trail", {}), host.facing, direction(def))
	_ground_struck = false
	_wall_struck = false
	if def.get("yank", false) and host.whip_catch.take_thing():
		landed = true
		return
	if def.get("coil", false) and not foe_ahead(float(def["range"])):
		landed = host.whip_catch.wrap_thing(_chest(), direction(def), float(def["range"]))
	_show_swing(def)
	_advance_hit_windows(-1.0)
	_swing_sound_pending = true
	if not _uses_visible_contact():
		_finish_swing_sound()


func _show_swing(def: Dictionary) -> void:
	if def.get("coil", false) or def.get("yank", false):
		return  # 捲住和拉不是抽，鞭梢不爆響
	if not _is_lash(def) or not foe_ahead(float(def["range"])):  # 前面有人就在他身上炸（命中的特效），不在他背後的空中
		MeleeFx.swing(_chest(), direction(def), float(def["range"]), color_of(def), _is_lash(def))


static func _is_lash(def: Dictionary) -> bool:
	return str((def["trail"] as Dictionary).get("style", "arc")) == "lash"


## Visible contact can arrive later in the original active window. Choose the
## miss sound only after that window has been observed, or an active interruption.
func _finish_swing_sound() -> void:
	if not _swing_sound_pending:
		return
	_swing_sound_pending = false
	if not landed and not attack.is_empty():
		var heavy := int(attack["stagger"]) >= 3
		Sfx.play_named(StringName(str(sounds_of(attack)["swing"])), -10.0 if not heavy else -6.0)


## 蓄力：按住招式的前搖到了還按著就停在舉起的姿勢繼續蓄，放開或蓄滿（hold.max 秒）才出手；蓄滿的那一下用 hold.full_damage。
func _keep_charging() -> bool:
	if hold_mode != "charge":
		return false
	var spec := set_in_use.hold()
	var extra := time - float(attack["windup"])
	if extra >= float(spec.get("max", 0.0)):
		if not charged:
			charged = true
			InputBindings.vibrate(0.15, 0.35, 0.08)
		return false
	return is_held()


## 下墜：有 plunge 的招式前搖到了人還在空中，就舉著武器往下落，碰到地面才出手。
func _keep_plunging() -> bool:
	if not attack.has("plunge") or host.is_on_floor() or time >= float(attack["windup"]) + PLUNGE_MAX_SECONDS:
		return false
	host.velocity.y = maxf(host.velocity.y, float(attack["plunge"]))
	visual_left = maxf(visual_left, float(attack["active"]) + 0.04)
	return true


## 持續：按住招式的出招到了還按著就一直維持（最多 hold.max 秒），每 hold.interval 秒判定一次（同一個目標每次都能再被打到）；
## 跟著準星的招式（鞭）方向跟著準星轉。回傳 true＝這一格還在持續。
func _keep_sustaining(delta: float) -> bool:
	if hold_mode != "sustain" or time < float(attack["active"]):
		return false
	var spec := set_in_use.hold()
	if not is_held() or time >= float(attack["active"]) + float(spec.get("max", 0.0)):
		return false
	if bool(attack["aim_follow"]):
		swing_direction = aim_direction(attack)
	_sustain_tick -= delta
	if _sustain_tick <= 0.0:
		_sustain_tick = float(spec.get("interval", 0.25))
		if _uses_visible_contact():
			_sustain_contact_pending = true
		else:
			_sustain_contact()
	visual_left = maxf(visual_left, 0.05)
	return true


## 捲著不放（grab）：捲到東西而且還按著，就一直拉緊；放開、按滿 hold.max 秒或離得太遠就接著拉。沒捲到就照常收回來。
func _keep_gripping() -> bool:
	if hold_mode != "grab" or time < float(attack["active"]) or not host.whip_catch.is_wrapped():
		return false
	if is_held() and time < float(attack["active"]) + float(set_in_use.hold()["max"]) and host.whip_catch.stays_tight(float(attack["range"])):
		visual_left = maxf(visual_left, 0.05)
		return true
	start_attack(true)
	return true


## 多段判定：時間到了就開下一段（同一個目標在新的一段可以再被打一次）；有 sweep 的招式在每一段開著的期間每影格判定。
## previous_time 是這一格開始時的出招時間（出招的第一格傳 -1）；一段在這一格開始時還開著，這一格就判定。
## 只有一段、從 0 開始、持續整個出招的招式，結果和搬到新格式之前完全一樣。
func _advance_hit_windows(previous_time: float) -> void:
	if _uses_visible_contact():
		_contact_pending = true
		_contact_previous = previous_time
		_contact_current = minf(time, float(attack["active"]))
		return
	_resolve_hit_windows(previous_time, time)


func _uses_visible_contact() -> bool:
	return host != null and host.holds_melee_weapon() and host._visual != null and host._visual.shows_melee_weapon()


func _clear_pending_contacts() -> void:
	_contact_pending = false
	_sustain_contact_pending = false
	_manual_contact_pending = false
	_in_contact_window = false
	_recovery_pending = false
	contact_from = 1.0
	contact_to = 1.0
	last_contact = Vector2.INF


## PlayerVisual calls once, after rig, weapon, rope and rear-hand updates for this physics tick.
func after_visible_pose() -> void:
	if _contact_pending:
		_contact_pending = false
		_resolve_hit_windows(_contact_previous, _contact_current)
	if _sustain_contact_pending:
		_sustain_contact_pending = false
		_sustain_contact()
	if _manual_contact_pending:
		_manual_contact_pending = false
		contact_from = 1.0
		contact_to = 1.0
		hit_pass()
	if phase == Phase.ACTIVE and time >= float(attack["active"]):
		_finish_swing_sound()
	if phase == Phase.ACTIVE and not _ground_struck and str(attack["impact_fx"]) == "crush" and _uses_visible_contact():
		_strike_ground()
	if phase == Phase.ACTIVE and not _wall_struck and not landed and set_in_use.flows() and _uses_visible_contact():
		_strike_wall()

	if _recovery_pending and phase == Phase.ACTIVE:
		_recovery_pending = false
		_enter_recovery()


## 重武器的頭真的碰到地面的那一格，地面才裂開；掄過半空的招式不會。一招一次。
func _strike_ground() -> void:
	var head := host._visual.melee_held().tip_point()
	if host.is_on_floor() and head.y >= host.global_position.y - GROUND_CONTACT:
		_ground_struck = true
		SlamFx.land(Vector2(head.x, host.global_position.y), GROUND_RADIUS, signf(head.x - host.global_position.x))


## 刀砍進牆裡：在牆面劃出火花與刮痕，刀被彈回來。一招一次；地板不算，低位的收刀本來就會擦過地面。
func _strike_wall() -> void:
	var held := host._visual.melee_held()
	var hold := held.hold().origin
	# 從身體的位置量起：貼著牆揮，手會先伸進牆裡，從手量就碰不到牆面。
	var query := PhysicsRayQueryParameters2D.create(Vector2(host.global_position.x, hold.y), held.tip_point(), Layers.WORLD)
	var struck := host.get_world_2d().direct_space_state.intersect_ray(query)
	if struck.is_empty() or absf((struck["normal"] as Vector2).x) < WALL_NORMAL:
		return
	_wall_struck = true
	var at: Vector2 = struck["position"]
	var normal: Vector2 = struck["normal"]
	var surface := HitFeedback.surface_at(host.get_tree(), at - normal * 2.0)
	host._visual.notify_melee_struck(HitFeedback.melee_grip(surface))
	MeleeFx.hit(at, normal, color_of(attack), StringName(str(attack["impact_fx"])), false)
	HitFeedback.play(surface, at, normal, Palette.CYAN, {"marks": true})
	InputBindings.vibrate(0.2, 0.25, 0.07)


## A sustained move can be released at any point in its stroke. Continue from
## the pose just published, while keeping the original recovery duration.
func _enter_recovery() -> void:
	_recovery_pose_from = pose_progress()
	phase = Phase.RECOVERY
	time = 0.0


func _sustain_contact() -> void:
	hit_ids.clear()
	_window_sound_done = false
	contact_from = 0.0
	contact_to = 1.0
	_in_contact_window = true
	hit_pass()
	_in_contact_window = false


func _window_contact(window: Dictionary, previous_time: float, current_time: float) -> void:
	contact_from = 1.0
	contact_to = 1.0
	if current_time > previous_time and previous_time >= 0.0:
		var start := maxf(previous_time, float(window["at"]))
		var stop := minf(current_time, float(window["at"]) + float(window["length"]))
		if stop < start:
			return
		contact_from = clampf((start - previous_time) / (current_time - previous_time), 0.0, 1.0)
		contact_to = clampf((stop - previous_time) / (current_time - previous_time), 0.0, 1.0)
	_in_contact_window = true
	hit_pass()
	_in_contact_window = false


func _resolve_hit_windows(previous_time: float, current_time: float) -> void:
	var windows := MeleeMove.hits(attack)
	var opened := false
	while hit_window + 1 < windows.size() and current_time >= float((windows[hit_window + 1] as Dictionary)["at"]) - MeleeMove.EPSILON:
		hit_window += 1
		opened = true
		if hit_window > 0:
			hit_ids.clear()
			if _is_lash(attack):  # 又抽一下：鞭梢再爆一次
				_show_swing(attack)
				_finish_swing_sound()
				_swing_sound_pending = true
		_window_sound_done = false
		if hit_window == 0:
			_sweep_scenery()  # 要在命中之前：打中可能開始對話、把這一招清掉
		_window_contact(windows[hit_window], previous_time, current_time)
	if opened or hit_window < 0 or not bool(attack["sweep"]):
		return
	var window: Dictionary = windows[hit_window]
	if previous_time < float(window["at"]) + float(window["length"]):
		_window_contact(window, previous_time, current_time)


## 揮過的擺設也會有反應（BG-146），一招一次。
func _sweep_scenery() -> void:
	var reach := float(attack["range"])
	var toward := direction(attack)
	PropImpact.swept(host.get_world_2d().direct_space_state, _chest() + toward * reach * 0.5, Vector2(maxf(absf(toward.x) * reach, 24.0), maxf(absf(toward.y) * reach, 30.0)), toward)


## 這一瞬間判定範圍內、還沒被這一段打過的目標；命中時給傷害、衝擊與回饋。
func hit_pass() -> void:
	if attack.is_empty() or phase == Phase.NONE:
		return
	if not _in_contact_window:
		var windows := MeleeMove.hits(attack)
		if phase != Phase.ACTIVE or hit_window < 0 or hit_window >= windows.size():
			return
		var window: Dictionary = windows[hit_window]
		if time < float(window["at"]) or time >= float(window["at"]) + float(window["length"]):
			return
		contact_from = 1.0
		contact_to = 1.0
	var visible_contact := _uses_visible_contact()
	if visible_contact and int(host._visual.melee_held().contact_sweep().get("tick")) != Engine.get_physics_frames():
		_manual_contact_pending = true
		return
	var def := attack
	var knock: Array = def["knockback"]
	var heavy := int(def["stagger"]) >= 3
	var stabs := str(def["impact_fx"]) == MeleeBite.STYLE
	var landed_now := false
	var first_grip := {}  # 這一刀先砍進什麼材質
	# 武器打到的點：揮擊方向上、攻擊距離約四分之三處；每個目標的回饋放在自己受擊範圍內最靠近這一點的位置（NE-268）。
	var strike := _chest() + direction(def) * float(def["range"]) * 0.75
	var yanks := bool(def.get("yank", false))  # 拉的那一下只算捲住的那個人
	for candidate in (host.whip_catch.wrapped_box() if yanks else targets(def)):
		var target_hurtbox: Hurtbox = candidate if yanks else _visible_contact_box(candidate, def) if visible_contact else (candidate if _contact_in_bounds(candidate, def) else null)
		if target_hurtbox == null:
			continue
		var id := target_hurtbox.health.get_instance_id() if target_hurtbox.health != null else target_hurtbox.get_instance_id()
		if hit_ids.has(id):
			continue
		var contact := host.whip_catch.snag_point() if yanks else last_contact if visible_contact else target_hurtbox.closest_point(strike)
		if visible_contact and not yanks and (contact.x - host.global_position.x) * swing_facing < TOO_NEAR:
			contact = target_hurtbox.closest_point(host._visual.melee_held().striking_end(def))
		last_contact = contact
		var info := DamageInfo.create(_damage_now(def), Combat.Team.PLAYER, &"melee", Vector2(swing_facing * float(knock[0]), float(knock[1])))
		info.stagger = int(def["stagger"])
		info.impact = float(def["impact"])
		info.swing = MeleeMove.swing(def)
		info.attacker = weakref(host)
		info.freeze_attacker = not feedback_done and hit_ids.is_empty()
		info.origin = host.global_position
		info.contact_point = contact
		if yanks:
			host.whip_catch.mark(info)
		var result := target_hurtbox.receive(info)
		if result != Hurtbox.Result.IGNORED:
			hit_ids[id] = true
		if result == Hurtbox.Result.BLOCKED:
			# 砍在裝甲上：不算命中，但刀要彈回來、有火花和金屬聲，才知道是被擋下、不是沒砍到（NE-676）。
			var met := host._visual.melee_held().stop_in(target_hurtbox.root(), true) if visible_contact and stabs else Vector2.INF
			HitFeedback.play(target_hurtbox.material_id(), met if met.is_finite() else contact, Vector2(-host.facing, -0.2), color_of(def), {"ricochet": true, "quiet_db": MATERIAL_UNDER_MELEE_DB})
			if host._visual != null and not landed_now:
				host._visual.notify_melee_struck(HitFeedback.melee_grip(&"metal"))
		if result == Hurtbox.Result.DAMAGED:
			landed = true
			landed_now = true
			if not feedback_done and target_hurtbox.health != null:
				var victim := target_hurtbox.health.get_parent()
				if victim != null and victim != host and not _first_contact_targets.has(victim):
					_first_contact_targets.append(victim)
			EventBus.hit_confirmed.emit(contact, target_hurtbox.health.is_dead)
			EventBus.hit_marker.emit(&"kill" if target_hurtbox.health.is_dead else (&"weak" if info.weak_hit else &"hit"))
			if info.weak_hit or int(def["stagger"]) >= 3:
				EventBus.damage_number.emit(contact, info.amount, &"weak" if info.weak_hit else &"crit", target_hurtbox.health.get_instance_id())
			var grip := HitFeedback.melee_grip(target_hurtbox.material_id()) if set_in_use.flows() else {}
			if not landed_now or first_grip.is_empty():
				first_grip = grip
			var struck := target_hurtbox.root().get_parent() as Enemy
			if struck != null and def.get("coil", false):
				host.whip_catch.wrap(struck, direction(def))
			elif yanks:
				host.whip_catch.pull_in()
			if struck != null and not yanks and not def.get("coil", false):
				_keep_apart(struck, float(def.get("clear", BODY_GAP)))
			var entered := contact
			var shown := struck.spark_point(contact, Vector2(host.facing, 0.0), info.weak_hit) if struck != null else contact
			if visible_contact and stabs:
				var surface_at := host._visual.melee_held().stop_in(target_hurtbox.root())
				if struck != null and surface_at.is_finite() and not info.weak_hit:
					entered = surface_at
					shown = surface_at  # 刺進去的地方，不是刀尖原本會到的身體裡面
				if struck != null and struck.data.knockback_scale < STAB_LIGHT:
					struck.nudge(swing_facing * STAB_STEP)
			var marks := struck != null and set_in_use.mark() != ""
			var surface := HitSurface.of(target_hurtbox, info)
			# 肉和布不噴火花，只有血或布屑
			# 刺擊停在身上，火花從傷口往回噴，不會像尖端又從背後穿出來
			var share := float(grip.get("sparks", 1.0)) if struck == null or HitFeedback.throws_sparks(surface) else 0.0
			MeleeFx.hit(shown, direction(def) * (1.0 if entered == contact else -1.0), color_of(def), StringName(str(def["impact_fx"])), heavy, share, marks)
			if heavy and _is_lash(def):
				MeleeFx.crack(shown, direction(def), color_of(def))
			var cloth := struck.skin_color(info) if struck != null and surface == HitFeedback.CLOTH else HitFeedback.PLAIN_CLOTH
			if marks:
				# 傷口照刀揮過去的方向；直直刺進去的沒有揮，用刀身的方向
				var swept := held_direction(def) if info.swing == 0.0 else Vector2(signf(direction(def).x) * 0.8, info.swing * 0.6)
				MeleeMark.leave(set_in_use.mark(), struck, entered, swept, direction(def), surface, color_of(def), cloth, set_in_use.mark_hot())
			HitFeedback.play(surface, shown, Vector2(-host.facing, -0.2), Palette.CYAN, {"weak": info.weak_hit, "quiet_db": MATERIAL_UNDER_MELEE_DB, "cloth": cloth, "inside": Spatter.color_in(struck, info.bone), "opened": Spatter.opened(struck, info.bone, surface), "own_sparks": marks})
	if landed_now and not feedback_done:
		feedback_done = true
		if host._visual != null:
			host._visual.notify_melee_struck({} if stabs else first_grip)  # 刺進去就卡著，不彈開
		InputBindings.vibrate(0.25, 0.45 if heavy else 0.2, 0.1)
		# 延後到物理步驟之後：第一個接觸同步暫停雙方，不提升敵人的受傷等級。
		# 後續目標仍依自身受傷反應停頓，不再凍住攻擊者。
		# 頓幀一招只有一次（多段、多目標都不疊加）。
		var nodes: Array = [host]
		nodes.append_array(_first_contact_targets)
		_first_contact_targets.clear()
		var ctx := {"targets": nodes, "dir": host.aim_dir, "origin": host.global_position}
		if float(def["hitstop"]) > 0.0:
			ctx["freeze"] = float(def["hitstop"]) * float(first_grip.get("freeze", 1.0))
		Feel.play.call_deferred(StringName(str(def["event"])), ctx)
	if landed_now and not _window_sound_done:
		# 命中聲分層（MeleeFx 的回饋層之一）：低頻的悶擊在下、高頻的切割或撞擊在上；多段攻擊每一段各響一次。
		_window_sound_done = true
		# 輕重依招式的 feedback.reaction（data/audio/melee_hits.json，BG-112）：重招壓低音高、疊一層重量。
		MeleeHitSounds.play(def, MeleeMove.hit_layers(def), last_contact)


## 貼得太近的人往外頂開，兩個人的身體不疊在一起。
func _keep_apart(foe: Enemy, gap: float) -> void:
	if foe.data.knockback_scale < STAB_LIGHT:
		return  # 很重的人頂不開，只有刺中時那一小步
	var offset := foe.global_position.x - host.global_position.x
	var short := gap + foe.data.body_size.x * 0.5 - absf(offset)
	if short > 0.0:
		foe.nudge(short * (float(swing_facing) if offset == 0.0 else signf(offset)), BODY_GAP_SPEED)


## Broadphase may nominate an open weak point that the actual blade never reaches.
## Guarded parts that are really touched intercept before any exposed part/body behind them.
func _visible_contact_box(candidate: Hurtbox, def: Dictionary) -> Hurtbox:
	var owner_box := candidate.root()
	if owner_box.parts_take_melee:
		for pass_index in 2:
			for part in owner_box.parts:
				if not part.enabled or part.guard.is_valid() != (pass_index == 0) or not _contact_in_bounds(part, def):
					continue
				var point := host._visual.melee_held().contact_point(part, contact_from, contact_to)
				if point.is_finite():
					last_contact = point
					return part
	if _contact_in_bounds(owner_box, def):
		var point := host._visual.melee_held().contact_point(owner_box, contact_from, contact_to)
		if point.is_finite():
			last_contact = point
			return owner_box
	return null


## The same original broadphase footprint and center-based dead-zone/arc rules, applied
## to a newly selected part rather than granting an out-of-range part a weak hit.
func _contact_in_bounds(box: Hurtbox, def: Dictionary) -> bool:
	if not box.enabled or not PhysicsServer2D.area_get_space(box.get_rid()).is_valid():
		return false
	var origin := _chest()
	var dir := direction(def)
	var offset := box.center() - origin
	var reach := float(def["range"])
	if offset.length() < float(def["min_range"]):
		return false
	if str(def["shape"]) == "arc":
		return absf(dir.angle_to(offset)) <= deg_to_rad(float(def["arc_degrees"])) * 0.5 and box.closest_point(origin).distance_squared_to(origin) <= reach * reach
	var height := float(def["height"]) if float(def["height"]) > 0.0 else Player.BODY_SIZE.y
	var xf := Transform2D(dir.angle() if bool(def["aim_follow"]) else 0.0, origin + dir * reach * 0.5)
	var half := Vector2(reach, height) * 0.5
	var a := xf * -half
	var b := xf * Vector2(half.x, -half.y)
	var c := xf * half
	var d := xf * Vector2(-half.x, half.y)
	return box.triangle_contact(a, b, c).is_finite() or box.triangle_contact(a, c, d).is_finite()


## 這一下的傷害：多段攻擊看是第幾段；蓄滿的按住招式用 hold.full_damage。
## 等級的加成常常不到一點：零頭留到下一下，打久了平均剛好。
func _damage_now(def: Dictionary) -> int:
	var plain := int(set_in_use.hold().get("full_damage", def["damage"])) if charged and hold_mode == "charge" else MeleeMove.hit_damage(def, maxi(0, hit_window))
	var exact := plain * WeaponTuning.melee_damage(host.loadout.active_weapon()) + _damage_left
	_damage_left = exact - floorf(exact + 0.0001)
	return floori(exact + 0.0001)


## 這一招判定範圍裡的受擊框：box 是面前的矩形（可朝準星旋轉），arc 是以身體為圓心的扇形；min_range 內是死角打不到。
func targets(def: Dictionary) -> Array[Hurtbox]:
	var reach := float(def["range"])
	var dir := direction(def)
	var origin := _chest()
	var candidates: Array[Hurtbox]
	var half := PI
	if str(def["shape"]) == "arc":
		candidates = host._query_hurtboxes(origin, Vector2.ZERO, 0.0, reach)
		half = deg_to_rad(float(def["arc_degrees"])) * 0.5
	else:
		var height := float(def["height"]) if float(def["height"]) > 0.0 else Player.BODY_SIZE.y
		candidates = host._query_hurtboxes(origin + dir * reach * 0.5, Vector2(reach, height), dir.angle() if bool(def["aim_follow"]) else 0.0)
	var min_range := float(def["min_range"])
	if min_range <= 0.0 and half >= PI - 0.01:
		return candidates
	var result: Array[Hurtbox] = []
	for target in candidates:
		for box: Hurtbox in [target, target.root()]:
			var offset := box.center() - origin
			if offset.length() >= min_range and absf(dir.angle_to(offset)) <= half:
				result.append(box)  # 部位不在揮擊角度內時退回整體，不會因為選了部位而整個揮空
				break
	return result


## 揮擊的起點：胸口（身高的 55%）。
func _chest() -> Vector2:
	return host.global_position + Vector2(0.0, -Player.BODY_SIZE.y * 0.55)
