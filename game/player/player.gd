class_name Player
extends CharacterBody2D
## 玩家「七號」：移動、跳躍、衝刺、8 方向射擊、近戰／終結技、騎乘載具。
## 所有手感參數集中在 PlayerTuning 資源；原點位於腳底。

enum State { NORMAL, DASH, FINISHER, MOUNTED, STAGGERED, DEAD, PHONE }
## 在電話亭撥號備份的整段動作時間（秒），與專屬動作 rin.phone_call 的長度一致。
## 拋殼口在槍口後面幾像素。
const CASING_PORT := 15.0
const PHONE_DURATION := 1.1
const DASH_STRIKE_CARRY := 0.15  # 閃避到敵人面前就出手時留下的速度：停在他面前，不會衝過去（NE-237）
## 角色聲音設定（data/audio/character_sounds.json）裡玩家的 id。
const PLAYER_SOUND_ID := &"player"
## 一次掉這麼多格血以上就是重傷：受傷聲換成較重的一組（BG-109）。一般敵人一下扣一格，重擊、爆炸、頭目扣兩格以上。
const HEAVY_HURT_POINTS := 2
const TAP_GUARD_TEXT: Dictionary[String, String] = {
	"en": "Tap {block} just before a hit lands. This weapon can't hold a guard.",
	"ja": "攻撃が当たる直前に {block} を押す。この武器は構え続けられない。",
}
## 對方的武器被架住時停幾秒（NE-654）：擋住、完美格擋。
const BLOCK_HELD := 0.22
const PARRY_HELD := 0.15
const BLOCK_SHOVE := 110.0
const ANSWER_HELD := 0.2  ## 撥開他的武器，順著刀身滑掉要幾秒
const PARRY_ROOM := 11.0  ## 完美格擋時她整個人往前頂，多留幾像素
const BLOW_LEAD := 1.5  ## 揮到架好的刀上：提早幾格停，停下來姿勢還會往前順一點
const BLOW_FOLLOW := 3.0  ## 架著的時候他一格最多跟幾像素
## 完美格擋之後滑到對方背後花幾秒。
const GUARD_SLIP := 0.24
const GUARD_TIMING_TEXT: Dictionary[String, String] = {
	"ja": "当たる直前に {block}。",
	"en": "Press {block} right before it hits.",
}
const GUARD_BROKEN_TEXT: Dictionary[String, String] = {
	"ja": "ガードが崩れた。",
	"en": "Your guard broke.",
}
## 腳步：每走多少像素一步、低於多慢不算走路、音量範圍（dB）與蹲著再減多少。
const STEP_DISTANCE := 24.0
const STEP_MIN_SPEED := 30.0
const STEP_QUIET_DB := -24.0
const STEP_LOUD_DB := -14.0
const STEP_CROUCH_DB := -8.0

const BODY_SIZE := Vector2(12, 44)
const CORPSE_SUPPORT_WINDOW := 0.75
const CORPSE_SUPPORT_BAND := 8.0
const CORPSE_EDGE_SPEED := 124.0
const CORPSE_EDGE_TIME := 0.22

## Breathing, stance interpolation and weapon-hand motion need a small UI gutter.
## This is a reading-space proxy, not a continuous combat collision envelope.
const PROMPT_ANIMATION_MARGIN := 6.0
## 蹲下時腿往後收、槍往前伸，左右各比站姿寬這麼多（實測 6.8，取整）。
const PROMPT_CROUCH_SPREAD := 8.0
const CROUCH_HEIGHT := 30.0
## 瞄準基準點（肩膀）的高度：站姿／蹲姿。
## 外觀載入失敗時才用的後備值；平常肩膀高度由骨架量出（PlayerVisual.shoulder_height）。
const SHOULDER_HEIGHT := 35.0
const CROUCH_SHOULDER_HEIGHT := 27.0
const SAFE_GROUND_DELAY := 0.25
const DROP_THROUGH_TIME := 0.25
const MELEE_VISUAL_TIME := 0.12
## 近戰的衝擊力（重擊，打得普通敵人硬直）與命中時玩家自己的頓幀。
const MELEE_IMPACT := 6.0
## 下車後短暫禁止再次上車（避免同一次按鍵下車又立刻上車）。
const REMOUNT_COOLDOWN := 0.3
## 準星擴散每秒回復量與最大額外散佈角度。
const AIM_BLOOM_RECOVERY := 2.5
const AIM_BLOOM_MAX_DEGREES := 4.0
## 同一接觸攻擊重複格擋時的最短計費間隔。
const CONTACT_BLOCK_INTERVAL := 0.35
## 近戰武器跟著準星揮擊時，離水平方向最多偏幾度（弧度）。
const MELEE_AIM_LIMIT := MeleeModule.AIM_LIMIT

## 彈匣低於這個比例時開火音高降低；空槍連按的最短間隔。
const LOW_AMMO_RATIO := 0.25
const LOW_AMMO_PITCH := 0.88
const DRY_FIRE_INTERVAL := 0.3
## 裝到一半開槍：先把槍抬平要幾秒；槍已經抬了一部分就等比例縮短。
const GUN_RAISE := 0.08
## 這次換彈的聲音時間軸（資料見 ReloadCues）；實驗室讀它來標示游標經過的聲音。
var reload_track := ReloadCueTrack.new()
var _dry_fire_left := 0.0
var tuning: PlayerTuning
## 格擋的有效數值（基礎 tuning＋已裝的臂盾零件，NE-269）；格擋判定只讀這裡。
var guard_stats: GuardStats
var health: HealthComponent
var hurtbox: Hurtbox
var loadout := Loadout.new()
## 義體能力（電量、冷卻、效果）。
var cyber: CyberSystem
## 撿起、舉著、丟出場景物件（NE-254）。
var carry: PlayerCarry
var consumables := ConsumableBag.new()
var state: State = State.NORMAL
var facing := 1
var aim_dir := Vector2.RIGHT
## 準星所在的世界座標（HUD 準星與動畫用）。
var aim_point := Vector2.ZERO
## 連射造成的準星擴散（0~1），隨時間回復。
var aim_bloom := 0.0
var is_crouching := false
## 蹲著時身體的碰撞也變矮，鑽得過兩格高的洞；頭上沒有空間時站不起來（NE-559）。
var _body: CollisionShape2D
var _body_low := false
var _headroom := PhysicsShapeQueryParameters2D.new()
var is_blocking := false
var _blow_gap := INF  ## 上一格他的武器離刀身多深，看揮得多快用
var _held_blow: Enemy = null  ## 正被架住的那一個人
var _cover_early := 0.0  ## 子彈碰到武器時，離飛到身上還差幾秒
var _noncombat_room := false
## 手上推著重物時走路與起步都變慢（NE-588 的推車）；1 是平常。
var load_scale := 1.0
## 兩手推著推車（NE-588）：旁邊的人和櫃子不跳互動提示。
var pushing_cart := false
## 推著車挨近窗口時往哪邊走、走多快（-1～1）；NAN 是照玩家的操作。
var cart_drive := NAN
var _avoidance_held := false
## 被人扛在肩上（NE-559）：扛的人朝哪一邊（0 是沒有）。位置由扛的人決定，她只剩手能動，可以瞄準開槍。
var shouldered := 0
## 正背對鏡頭（爬梯子）：鏡頭對著她，不往面向的那一邊多看。
var turned_away := false
## 正被人從肩上放下來：兩腳還沒碰到地。
var being_lowered := false
## 被扛著時她垂在他背後，按下射擊才撐起上身、把槍拿出來；放開這麼久之後又垂回去。
const SHOULDER_DRAW := 1.0
var shoulder_draw := 0.0
## 看頭目登場（NE-577）：不收輸入，但照常落地、站好，不會停在半空。
var _watching := false
## 看著對方時槍口與燈對著他身上多高的地方（她自己身高的倍數）；0.5 是胸口。
var watch_height := 0.5
## 看著的事讓她把槍放低（頭目換階段的演出，ST-98）。
var gun_lowered := false
## 有東西從面前衝過去（NE-638）：x 是風往哪邊吹（像素／秒，正＝往右），y 是身體縮起來多少（0～1）。
var buffeted := Vector2.ZERO
## 這一區現在不拿槍（關卡決定）；道具借走她的手再還回來時不會蓋掉。
var unarmed_here := false
var _watched: Node2D
## 護盾能量（格擋消耗、放開後回復）。
var guard := 100.0
var mounted_vehicle: Vehicle
## 低於此高度視為掉入深淵（由關卡設定）。
var fall_limit_y := INF
## 掉下去就沒命的地方（玻璃邊緣，NE-708）；平常只扣血、回到剛才站的地方。
var deadly_fall := false
## 風把人往哪邊推（像素／秒，NE-708）；站著蹲低就吹不動。
var wind := 0.0

var _visual: PlayerVisual
## 自己那盞光調整到目標能量的速度（每秒）。
const LIGHT_EASE := 1.5
## 主角身邊的微光半徑：拿著有槍燈的武器時只留一小圈；沒有槍燈（近戰、空手）時大一點，暗處才看得到腳邊。
const SELF_GLOW_RADIUS := 84.0
const SELF_GLOW_RADIUS_UNARMED := 150.0
const SELF_GLOW_RESIZE := 240.0
## 槍燈的起點在肩膀到槍口之間的哪裡（1＝槍口）：往回收一點，槍口貼著牆時光才不會整個被牆擋掉。
const WEAPON_LIGHT_ORIGIN := 0.7
var _light: PointLight2D
## 蹲在門簾後藏住時（NE-426／430）身上的霓虹與自己的光壓暗：看得出藏住了，暗處也不會發亮。
const CONCEALED_TINT := Color(0.5, 0.54, 0.62)
const CONCEALED_LIGHT := 0.3
var _concealed := false
var _weapon_light: WeaponLight
## 槍燈目前照的是哪一把武器（換槍時重新設定）。
var _lit_weapon: WeaponData
var _contact_shadow: ContactShadow
var _corpse_support_left := -1.0
var _corpse_edge_left := 0.0
var _corpse_edge_direction := 0.0
var _corpse_support_ray: PhysicsRayQueryParameters2D
var _was_on_floor := true
var _fall_speed_before_move := 0.0
var _max_health := 6
var _loadout_snapshot: Dictionary = {}
var _coyote_left := 0.0
var _jump_buffer_left := 0.0
var _dash_buffer_left := 0.0
var _dash_buffer_x := 0.0
const LATENCY_ACTIONS: Array[StringName] = [&"shoot", &"melee", &"jump", &"dash"]
var _dash_left := 0.0
var _dash_cooldown_left := 0.0
var _air_dash_used := false
## 這次離地之後已經用槍把自己推開幾次（零件的 air_kicks）。
var _air_kicks := 0
## 每把槍自己的下一發什麼時候好（武器 id → 物理格）；換到能快拔的槍時用。
var _shot_due: Dictionary[StringName, int] = {}
var _air_jump_used := false
var _fire_cooldown_left := 0.0
var _raise_left := -1.0
var _shells_heard := 0
## 槍托零件往下開槍最多把人抬多快：和原本的重彈一樣，不讓零件跳過關卡用高度擋住的地方。
const SPRING_LIFT := 230.0
const BLAST_REACH := 46.0
const BLAST_IMPACT := 3.0
enum MeleePhase { NONE, WINDUP, ACTIVE, RECOVERY }
## 近戰模組（NE-277）。下面的 _melee_* 是舊名稱的轉接（測試與工具沿用），資料都在模組裡。
var melee := MeleeModule.new(self)
## 按住再放開的重彈（NE-593）。
var charged := ChargedShot.new(self)
var _melee_cooldown_left: float:
	get: return melee.cooldown_left
	set(value): melee.cooldown_left = value
var _melee_phase: MeleePhase:
	get: return melee.phase as MeleePhase
	set(value): melee.phase = value as MeleeModule.Phase
var _melee_time: float:
	get: return melee.time
	set(value): melee.time = value
var _melee_attack: Dictionary:
	get: return melee.attack
	set(value): melee.attack = value
var _melee_chain: Array:
	get: return melee.chain
	set(value): melee.chain = value
var _melee_paid_tail: String:
	get: return melee.paid_tail
	set(value): melee.paid_tail = value
var _melee_set: MeleeSet:
	get: return melee.set_in_use
	set(value): melee.set_in_use = value
var _melee_feedback_done: bool:
	get: return melee.feedback_done
	set(value): melee.feedback_done = value
var _melee_weapon_id: StringName:
	get: return melee.weapon_id
	set(value): melee.weapon_id = value
var _melee_facing: int:
	get: return melee.swing_facing
	set(value): melee.swing_facing = value
var _melee_swing_direction: Vector2:
	get: return melee.swing_direction
	set(value): melee.swing_direction = value
var _melee_index: int:
	get: return melee.index
	set(value): melee.index = value
var _melee_landed: bool:
	get: return melee.landed
	set(value): melee.landed = value
var _melee_hit_ids: Dictionary:
	get: return melee.hit_ids
	set(value): melee.hit_ids = value
var _melee_buffer_left: float:
	get: return melee.buffer_left
	set(value): melee.buffer_left = value
var _melee_combo_left: float:
	get: return melee.combo_left
	set(value): melee.combo_left = value
var _melee_visual_left: float:
	get: return melee.visual_left
	set(value): melee.visual_left = value
var _melee_commands: MeleeCommandInput:
	get: return melee.commands
## 被鎖鏈拉扯：拉向哪個節點（弱參照）、速度、剩餘秒數；衝刺、受擊硬直、撞牆或對方消失都會解除。
var _pull_source: WeakRef
var _pull_speed := 0.0
var _pull_left := 0.0
var _step_travel := 0.0
var _terrain: Terrain
var _finisher_left := 0.0
var _drop_through_left := 0.0
var _safe_ground_time := 0.0
var _remount_cooldown_left := 0.0
var _dash_dir := 1
var _block_time := 0.0
var _since_block_release := 10.0
var _window_scale := 1.0
static var _block_hint_shown := false
static var _tap_hint_shown := false
## 只能按一下的格擋（招式組 guard 的 tap，鞭子）：這一下抓到東西沒有、甩空之後還要多久才能再按。
var whip_catch: WhipCatch
var slip: SlipPast
var _tap_caught := false
var _tap_rest_left := 0.0
const PARRY_WINDOW_MIN := 0.14
const PARRY_WINDOW_MAX := 0.22
var _render_previous_position := Vector2.ZERO
var _render_previous_muzzle := Vector2.ZERO
var _render_sample_tick := -1
var _guard_regen_delay_left := 0.0
var _guard_lockout_left := 0.0
var _phone_left := 0.0
var interaction: PlayerInteraction
var _stagger_left := 0.0
var _contact_block_left := 0.0
var _last_health := 0
var _last_safe_position := Vector2.ZERO
var _query_shape := RectangleShape2D.new()
var _query_circle := CircleShape2D.new()
## Measured only on setup/equip; following the head is O(1), not a mesh scan.
var _prompt_half_width := BODY_SIZE.x * 0.5
var _prompt_top := -BODY_SIZE.y
var _prompt_bottom := 0.0
var _prompt_head_gap := 0.0
var _prompt_has_head := false
var _prompt_bounds_ready := false
var _prompt_weapon_visual := ""


## 加入場景樹前呼叫。
func configure(p_tuning: PlayerTuning, max_health: int, loadout_snapshot: Dictionary) -> void:
	tuning = p_tuning
	_max_health = max_health
	_loadout_snapshot = loadout_snapshot


func _ready() -> void:
	RigInput.walk_slopes(self)
	if tuning == null:
		push_warning("[Player] 未指定 PlayerTuning，使用預設值。")
		tuning = PlayerTuning.new()
	add_child(melee)
	carry = PlayerCarry.new()
	carry.player = self
	add_child(carry)
	add_to_group(&"player")
	GameplayLock.started.connect(_clear_input_buffers)
	collision_layer = Layers.PLAYER
	collision_mask = Layers.SOLID

	_body = CollisionShape2D.new()
	_body.shape = RectangleShape2D.new()
	_set_body_height(BODY_SIZE.y)
	add_child(_body)
	var standing := RectangleShape2D.new()
	standing.size = Vector2(BODY_SIZE.x - 1.0, BODY_SIZE.y - CROUCH_HEIGHT)
	_headroom.shape = standing
	_headroom.collision_mask = Layers.WORLD
	_headroom.exclude = [get_rid()]
	# 腳下的接觸陰影：比碰撞箱略寬，接近雙腳站開的寬度。
	_contact_shadow = ContactShadow.attach(self, BODY_SIZE.x * 0.5 + 5.0)

	health = HealthComponent.new()
	health.setup(_max_health, tuning.hurt_invulnerability)
	add_child(health)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed)

	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.PLAYER, health, Vector2.ZERO)
	hurtbox.hit_material = &"player"  # 材質層不發聲：玩家被打的聲音由下面的受傷聲負責，一聽就知道是自己
	hurtbox.guard = _guard
	whip_catch = WhipCatch.new(self)
	slip = SlipPast.new(self)
	hurtbox.catcher = whip_catch.take
	hurtbox.cover = _cover
	hurtbox.presents_own_guard_feedback = true  # 盾的普通格擋、反彈、破防由玩家自己播回饋
	_update_hurtbox_shape()
	guard_stats = GuardStats.build(tuning, Progression.owned_arm_shield_parts())
	guard = guard_stats.guard_max()

	_visual = PlayerVisual.new()
	_visual.player = self
	add_child(_visual)
	_last_health = health.current

	# 角色自帶柔光（含陰影），在暗處維持可讀性。
	_light = LightKit.create_point_light(Palette.CYAN, SELF_GLOW_RADIUS_UNARMED, 0.75, false, false)
	_light.position = Vector2(0, -30)
	add_child(_light)
	# 槍燈：從槍口朝瞄準方向照的光錐（每把槍不同，見 WeaponData 的 Light 群組）。
	_weapon_light = WeaponLight.new()
	_weapon_light.top_level = true
	add_child(_weapon_light)

	loadout.changed.connect(_on_loadout_changed)
	loadout.reload_started.connect(func() -> void:
		var weapon := loadout.active_weapon()
		reload_track.begin(weapon.id if weapon != null else &""))
	loadout.reload_cancelled.connect(reload_track.cancel)
	loadout.weapon_switched.connect(_quick_draw)
	loadout.weapon_switched.connect(func() -> void: WeaponSounds.play(loadout.active_weapon(), &"equip", -6.0))
	loadout.reload_finished.connect(_on_reload_finished)
	loadout.restore(_loadout_snapshot, tuning.default_weapon)
	cyber = CyberSystem.new()
	cyber.player = self
	add_child(cyber)
	# 武器改裝後重新計算實際數值；離開場景時解除（武器欄是 RefCounted，不解除會一直被單例持有）。
	Progression.upgrades_changed.connect(loadout.retune)
	Progression.upgrades_changed.connect(_refresh_guard_stats)
	tree_exiting.connect(func() -> void:
		if Progression.upgrades_changed.is_connected(loadout.retune):
			Progression.upgrades_changed.disconnect(loadout.retune)
		if Progression.upgrades_changed.is_connected(_refresh_guard_stats):
			Progression.upgrades_changed.disconnect(_refresh_guard_stats))
	consumables.changed.connect(func() -> void: EventBus.player_consumables_changed.emit(consumables))
	consumables.restore(_loadout_snapshot.get("consumables", {}))
	_last_safe_position = global_position
	_refresh_prompt_obstacle_bounds()
	PromptLayout.add_obstacle(self, prompt_obstacle_rect)
	interaction = PlayerInteraction.new()
	interaction.player = self
	add_child(interaction)
	var vehicle_commands := preload("res://game/player/vehicle_command_input.gd").new()
	vehicle_commands.player = self
	add_child(vehicle_commands)
	EventBus.player_spawned.emit(self)
	_on_health_changed(health.current, health.max_health)
	_emit_guard()
	GameState.flag_changed.connect(_on_flag_changed)
	_visual.light_soles(Unlocks.has(&"dash"))


func has_air_jump() -> bool:
	return Unlocks.has(&"air_jump")


## 剛拿到一樣新的動作：提示一次怎麼用（文字在功能開放表）。
func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag == Unlocks.flag_of(&"dash"):
		_visual.light_soles(Unlocks.has(&"dash"))
	var hint := Unlocks.hint_for_flag(flag, Story.language)
	if hint.is_empty():
		return
	var ancestor := get_parent()
	while ancestor != null and not ancestor is Level:
		ancestor = ancestor.get_parent()
	if ancestor is Level and is_instance_valid(ancestor.hud):
		ancestor.hud.show_context_hint(self, hint, 12.0)


## Actual standing presentation bounds, mirrored for both facings. The head
## position follows actual crouch/stand animation without per-frame font/mesh work.
func _refresh_prompt_obstacle_bounds() -> void:
	var visual_id := _visual_id_of(loadout.active_weapon())
	if _prompt_bounds_ready and visual_id == _prompt_weapon_visual:
		return
	_prompt_bounds_ready = true
	_prompt_weapon_visual = visual_id
	_prompt_half_width = BODY_SIZE.x * 0.5
	_prompt_top = -BODY_SIZE.y
	_prompt_bottom = 0.0
	_prompt_has_head = false
	if not is_instance_valid(_visual) or not is_instance_valid(_visual.rig) or not _visual.rig.is_valid():
		return
	if not is_finite(global_transform.determinant()) or is_zero_approx(global_transform.determinant()):
		return
	var rig: CharacterRig = _visual.rig
	var bounds := rig.visual_bounds()
	var weapon: Sprite2D = rig._weapon_sprite
	if is_instance_valid(weapon) and weapon.is_visible_in_tree() and weapon.texture != null:
		var weapon_bounds: Rect2 = weapon.get_global_transform() * weapon.get_rect()
		bounds = bounds.merge(weapon_bounds) if bounds.has_area() else weapon_bounds
	if bounds.has_area() and bounds.position.is_finite() and bounds.size.is_finite():
		var local: Rect2 = (global_transform.affine_inverse() * bounds).grow(PROMPT_ANIMATION_MARGIN)
		_prompt_half_width = maxf(_prompt_half_width, maxf(absf(local.position.x), absf(local.end.x)))
		_prompt_top = minf(_prompt_top, local.position.y)
		_prompt_bottom = maxf(_prompt_bottom, local.end.y)
	if rig.has_bone(&"head"):
		_prompt_head_gap = _prompt_top - to_local(rig.bone(&"head").global_position).y
		_prompt_has_head = true


func prompt_obstacle_rect() -> Rect2:
	var height := CROUCH_HEIGHT if is_crouching else BODY_SIZE.y
	var top := _prompt_top
	if _prompt_has_head and is_instance_valid(_visual) and is_instance_valid(_visual.rig) and _visual.rig.has_bone(&"head") \
			and is_finite(global_transform.determinant()) and not is_zero_approx(global_transform.determinant()):
		top = to_local(_visual.rig.bone(&"head").global_position).y + _prompt_head_gap
	# Physical torso remains protected even while pose transitions or art is absent.
	top = minf(top, -height)
	var half_width := _prompt_half_width + (PROMPT_CROUCH_SPREAD if is_crouching else 0.0)
	return global_transform * Rect2(-half_width, top, half_width * 2.0, _prompt_bottom - top)


func is_targetable() -> bool:
	return state != State.DEAD


## 最後一次站穩的位置（掉落物找不到落點時落在這裡）。
func last_safe_position() -> Vector2:
	return _last_safe_position


func is_dead() -> bool:
	return state == State.DEAD


## 身上的骨架（火沿著手腳燒時用）；外觀還沒好是 null。
func rig() -> CharacterRig:
	return _visual.rig if is_instance_valid(_visual) else null


## 瞄準的基準點（肩膀高度）。
func aim_origin() -> Vector2:
	var fallback := CROUCH_SHOULDER_HEIGHT if is_crouching else SHOULDER_HEIGHT
	var height := _visual.shoulder_height(is_crouching, fallback) if _visual != null else fallback
	return global_position + Vector2(0, -height)


## 子彈從手上武器的槍口射出（與畫面上的槍管一致）。
func muzzle_position() -> Vector2:
	return _visual.muzzle_global() if _visual != null else aim_origin() + aim_dir * 12.0


# ---------------------------------------------------------------------------
# 主迴圈
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if GameplayLock.is_locked() or get_tree().paused:
		return
	AimInput.observe(event)
	# 輸入延遲量測：記下按下的時間，效果發生時再結算。
	for action: StringName in LATENCY_ACTIONS:
		if event.is_action_pressed(action):
			InputFeel.mark(action)


## 換武器用事件處理：滾輪的按下與放開發生在同一影格，用輪詢會漏掉。
func _unhandled_input(event: InputEvent) -> void:
	if _noncombat_room or _watching:
		return
	if GameplayLock.is_locked() or get_tree().paused or state == State.DEAD or state == State.MOUNTED:
		return
	if event.is_action_pressed(&"weapon_next"):
		loadout.cycle(1)
	elif event.is_action_pressed(&"weapon_prev"):
		loadout.cycle(-1)
	elif event.is_action_pressed(&"reload"):
		loadout.start_reload()
	elif event.is_action_pressed(&"ability"):
		if not cyber.try_activate():
			EventBus.toast_requested.emit(cyber.block_reason())
	elif event.is_action_pressed(&"use_item"):
		var quick := consumables.quick_use_item()
		if quick != null:
			use_consumable(quick.id, _report_quick_item_result)
	else:
		for slot in Loadout.slot_limit():
			if event.is_action_pressed(StringName("weapon_slot_%d" % (slot + 1))):
				loadout.select(slot)
				break


func _physics_process(delta: float) -> void:
	if GameplayLock.is_locked() or get_tree().paused or _avoidance_held:
		return
	_render_previous_position = global_position
	_render_previous_muzzle = muzzle_position()
	_render_sample_tick = Engine.get_physics_frames()
	# 自己的光依場景亮度自動調暗，白色頭髮不被泛光吃掉（LightKit.player_light_for，NE-213）。
	_set_concealed(HidingSpot.conceals(self))
	_light.energy = move_toward(_light.energy, LightKit.player_light_energy * (CONCEALED_LIGHT if _concealed else 1.0), LIGHT_EASE * delta)
	_tick_timers(delta)
	_update_aim(delta)
	_update_weapon_light(delta)
	if shouldered == 0:
		shoulder_draw = 0.0
	else:
		shoulder_draw = SHOULDER_DRAW if Input.is_action_pressed(&"shoot") else maxf(0.0, shoulder_draw - delta)
		if shoulder_draw <= 0.0:
			facing = -shouldered
		state = State.NORMAL
		velocity = Vector2.ZERO
		is_crouching = false
		is_blocking = false
		_dash_buffer_left = 0.0
		_jump_buffer_left = 0.0
		if not holds_melee_weapon():
			charged.tick(delta, Input.is_action_pressed(&"shoot"))
		return
	if _watching and state in [State.NORMAL, State.DASH]:
		state = State.NORMAL
		velocity.x = move_toward(velocity.x, 0.0, (tuning.ground_deceleration if is_on_floor() else tuning.air_deceleration) * delta)  # 人還在空中就照拋物線落下，不會懸空煞車
		_apply_gravity(delta)
		move_and_slide()
		return
	match state:
		State.MOUNTED:
			_process_mounted()
			return
		State.FINISHER:
			_process_finisher(delta)
			return
		State.PHONE:
			_process_phone(delta)
			return
		State.STAGGERED:
			_stagger_left -= delta
			velocity.x = move_toward(velocity.x, 0.0, tuning.ground_deceleration * delta)
			_apply_gravity(delta)
			move_and_slide()
			if _stagger_left <= 0.0:
				state = State.NORMAL
			return
		State.DEAD:
			_move_corpse(delta)
			return
		State.DASH:
			_process_dash(delta)
		State.NORMAL:
			_process_normal(delta)
	_fall_speed_before_move = velocity.y
	if process_mode == Node.PROCESS_MODE_DISABLED:
		return  # 這一步中途被頓幀停用（受擊回饋凍結攻擊方）：這影格不再移動
	_apply_corner_correction(delta)
	move_and_slide()
	_after_move(delta)


func is_concealed() -> bool:
	return _concealed


func _set_concealed(value: bool) -> void:
	if value == _concealed:
		return
	_concealed = value
	if _visual != null:
		var alpha := _visual.modulate.a  # 透明度由出現演出管，這裡只改顏色
		_visual.modulate = Color(CONCEALED_TINT, alpha) if value else Color(1.0, 1.0, 1.0, alpha)


func _move_corpse(delta: float) -> void:
	if is_on_floor() and velocity.y >= 0.0 and _corpse_support_left != 0.0:
		_check_corpse_support(delta)
	if _corpse_edge_left > 0.0:
		velocity.x = _corpse_edge_direction * maxf(_corpse_edge_direction * velocity.x, CORPSE_EDGE_SPEED)
		_corpse_edge_left = maxf(0.0, _corpse_edge_left - delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, tuning.ground_deceleration * delta)
	_apply_gravity(delta)
	move_and_slide()
	if is_on_wall():
		_corpse_edge_left = 0.0


## A standing capsule can still touch the edge after the chest and hips have moved past it.
func _check_corpse_support(delta: float) -> void:
	if _corpse_support_left < 0.0:
		_corpse_support_left = CORPSE_SUPPORT_WINDOW
	_corpse_support_left = maxf(0.0, _corpse_support_left - delta)
	if not is_instance_valid(_visual):
		return
	var x := _visual.corpse_support_x()
	var distance := x - global_position.x
	if not is_finite(distance) or absf(distance) < BODY_SIZE.x * 0.5:
		return
	var normal := get_floor_normal()
	if normal.y >= -0.1:
		return
	var floor_y := global_position.y - normal.x * distance / normal.y
	if _corpse_support_ray == null:
		_corpse_support_ray = PhysicsRayQueryParameters2D.new()
	_corpse_support_ray.collision_mask = collision_mask & Layers.SOLID
	_corpse_support_ray.from = Vector2(x, floor_y - CORPSE_SUPPORT_BAND)
	_corpse_support_ray.to = Vector2(x, floor_y + CORPSE_SUPPORT_BAND)
	if not get_world_2d().direct_space_state.intersect_ray(_corpse_support_ray).is_empty():
		return
	_corpse_support_left = 0.0
	_corpse_edge_left = CORPSE_EDGE_TIME
	_corpse_edge_direction = signf(distance)


func _clear_input_buffers() -> void:
	_jump_buffer_left = 0.0
	_dash_buffer_left = 0.0
	_rest_mouse = Vector2.INF   # 過場中動過滑鼠不算
	_interrupt_melee(true)


func _tick_timers(delta: float) -> void:
	_coyote_left = maxf(0.0, _coyote_left - delta)
	_dash_buffer_left = maxf(0.0, _dash_buffer_left - delta)
	if _dash_buffer_left > 0.0 and _dash_cooldown_left <= 0.0 and melee.can_evade() and (is_on_floor() or not _air_dash_used):
		_dash_buffer_left = 0.0
		_try_dash(_dash_buffer_x)
	_jump_buffer_left = maxf(0.0, _jump_buffer_left - delta)
	_dash_cooldown_left = maxf(0.0, _dash_cooldown_left - delta)
	_fire_cooldown_left = maxf(0.0, _fire_cooldown_left - delta)
	_raise_left = maxf(-1.0, _raise_left - delta)
	_tick_melee(delta)
	_tick_pull(delta)
	_remount_cooldown_left = maxf(0.0, _remount_cooldown_left - delta)
	aim_bloom = move_toward(aim_bloom, 0.0, AIM_BLOOM_RECOVERY * delta)
	_dry_fire_left = maxf(0.0, _dry_fire_left - delta)
	if not _noncombat_room and state != State.DEAD and state != State.MOUNTED:
		loadout.tick(delta * cyber.reload_speed_scale())
		if loadout.is_reloading():
			reload_track.advance(loadout.reload_progress())
			_hear_shells()
		elif reload_track.is_active():
			reload_track.cancel()
	_tick_guard(delta)
	if _drop_through_left > 0.0:
		_drop_through_left -= delta
		if _drop_through_left <= 0.0 and state != State.MOUNTED and state != State.DEAD:
			collision_mask |= Layers.PLATFORM


## 跟著人走時的速度上限（像素／秒），帶路的場景每格重設；鍵盤只有跑和停，不這樣就只能一直點按。
var pace_limit := INF
## 腳下是濕的斜坡：帶著她往下滑的速度，正的往右；每一格由那個地方重新給，沒給就不滑（待看 103）。
var slide_speed := 0.0
var is_sliding := false
const SLIDE_STEER := 45.0


func _process_normal(delta: float) -> void:
	var input_x := Input.get_axis(&"move_left", &"move_right") if is_nan(cart_drive) else cart_drive
	var down := Input.is_action_pressed(&"move_down")
	var on_floor := is_on_floor()

	_update_blocking()
	var was_crouching := is_crouching
	var cramped := _is_cramped()
	is_sliding = slide_speed != 0.0 and on_floor
	is_crouching = on_floor and (down or cramped or is_sliding) and not is_blocking
	_fit_body(is_crouching or cramped)
	if was_crouching != is_crouching:
		_update_hurtbox_shape()

	var target_speed := input_x * tuning.run_speed * cyber.move_speed_scale() * melee_move_scale() * carry.speed_scale() * load_scale * charged.move_scale()
	if on_floor and absf(target_speed) > pace_limit:
		target_speed = signf(target_speed) * pace_limit
	pace_limit = INF
	# 背對準星移動（倒退）時稍慢，維持射擊時的控制感。
	if signf(input_x) != 0.0 and signf(input_x) != float(facing):
		target_speed *= tuning.backpedal_multiplier
	if is_crouching:
		target_speed *= tuning.crouch_speed_multiplier
	elif is_blocking:
		target_speed *= guard_stats.block_speed_multiplier() * float(melee.guard_move().get("move", 1.0))
	if not (is_crouching and on_floor):
		target_speed += wind
	if is_sliding:
		target_speed = slide_speed + input_x * SLIDE_STEER
	slide_speed = 0.0
	var accel: float
	if absf(target_speed) > 1.0:
		accel = tuning.ground_acceleration if on_floor else tuning.air_acceleration
	else:
		accel = tuning.ground_deceleration if on_floor else tuning.air_deceleration
	velocity.x = move_toward(velocity.x, target_speed, accel * load_scale * load_scale * delta)
	var pulled_x := _pull_velocity_x()
	if not is_nan(pulled_x):
		velocity.x = pulled_x
	var slid_x := slip.velocity_x(delta)
	if not is_nan(slid_x):
		velocity.x = slid_x

	if on_floor:
		_coyote_left = InputFeel.window("coyote", tuning.coyote_time)
		_air_dash_used = false
		_air_kicks = 0
		_air_jump_used = false
	if Input.is_action_just_pressed(&"jump"):
		_jump_buffer_left = InputFeel.window("jump_buffer", tuning.jump_buffer)
	if _jump_buffer_left > 0.0 and not cramped:
		if on_floor and down and _is_standing_on_platform():
			_start_drop_through()
			_jump_buffer_left = 0.0
		elif _coyote_left > 0.0 or (not on_floor and not _air_jump_used and has_air_jump()):
			if _coyote_left <= 0.0:
				_air_jump_used = true
			melee.release_for_jump()
			velocity.y = -tuning.jump_velocity
			_coyote_left = 0.0
			_jump_buffer_left = 0.0
			_visual.notify_jump()
			Fx.dust(global_position, 4, 40.0)
			Sfx.play(&"jump", -8.0)
			InputFeel.resolve(&"jump")
	if Input.is_action_just_released(&"jump") and velocity.y < 0.0:
		velocity.y *= tuning.jump_cut
	_apply_gravity(delta)

	if _noncombat_room:
		if absf(input_x) > 0.05 and not pushing_cart:  # 拉車往回走是倒退，手不離開車子
			facing = 1 if input_x > 0.0 else -1
		if Input.is_action_just_pressed(&"dash"):
			_try_dash(input_x)
		return
	if Input.is_action_just_pressed(&"interact") and _try_mount():
		return
	if carry.handle_input():
		return
	if melee.poll_input():
		return
	if Input.is_action_just_pressed(&"dash"):
		_try_dash(input_x)
	# 丟東西的那一下射擊鍵要先放開，才會再算開槍或近戰（NE-254）。
	var shoot_held := Input.is_action_pressed(&"shoot") and not carry.holds_back_shoot()
	if holds_melee_weapon() and not is_blocking:
		melee.handle_held()
	elif not is_blocking and not is_melee_locked():
		charged.tick(delta, shoot_held)


func _after_move(delta: float) -> void:
	if global_position.y > fall_limit_y:
		_handle_pit()
		return
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and _fall_speed_before_move > 140.0:
		var impact := clampf(_fall_speed_before_move / tuning.max_fall_speed, 0.0, 1.0)
		_visual.notify_land(impact)
		Fx.dust(global_position, 3 + int(impact * 5.0), 60.0)
		Footsteps.play(_ground_surface(), &"land", lerpf(-16.0, -6.0, impact))
	_was_on_floor = on_floor
	_tick_footsteps(delta)
	if state == State.NORMAL and is_on_floor() and not health.is_invulnerable():
		_safe_ground_time += delta
		if _safe_ground_time >= SAFE_GROUND_DELAY:
			_last_safe_position = global_position
	else:
		_safe_ground_time = 0.0


## 腳步聲：站在地上走動時，骨架兩腳在跑步落腳時，每次腳掌著地播一聲（聲音對齊看到的落腳）；
## 骨架沒有在落腳（蹲著走、骨架載入失敗）時退回每走 STEP_DISTANCE 像素一步。音量隨速度、蹲著更輕；停下、在空中、騎載具或被打斷時重新計步。
func _tick_footsteps(delta: float) -> void:
	var speed := absf(velocity.x)
	var footfalls := _visual.consume_footfalls() if _visual != null else 0  # 不管有沒有播，都要領走，免得累積
	if state != State.NORMAL or not is_on_floor() or speed < STEP_MIN_SPEED:
		_step_travel = 0.0
		return
	var steps := 0
	if _visual != null and _visual.is_stepping():
		_step_travel = 0.0
		steps = footfalls
	else:
		_step_travel += speed * delta
		if _step_travel >= STEP_DISTANCE:
			_step_travel -= STEP_DISTANCE
			steps = 1
	if steps <= 0:
		return
	var loudness := clampf(speed / maxf(1.0, tuning.run_speed), 0.0, 1.0)
	var volume := lerpf(STEP_QUIET_DB, STEP_LOUD_DB, loudness) + (STEP_CROUCH_DB if is_crouching else 0.0)
	Footsteps.play(_ground_surface(), &"step", volume)
	EventBus.footfall.emit(global_position, loudness)


## 腳下的地面種類（金屬、混凝土、潮濕…）；找不到地形時用預設。
## 實驗室與測試用：指定腳下的地面種類（空字串 = 照真實地形）。
var surface_override: StringName = &""


func _ground_surface() -> StringName:
	if surface_override != &"":
		return surface_override
	if _terrain == null or not is_instance_valid(_terrain):
		_terrain = get_tree().get_first_node_in_group(&"terrain") as Terrain
	var material: StringName = _terrain.material_id_at(global_position + Vector2(0.0, 4.0)) if _terrain != null else &""
	return Footsteps.surface_for_material(material)


func _apply_gravity(delta: float) -> void:
	if is_on_floor() and velocity.y >= 0.0:
		return
	var multiplier := tuning.fall_gravity_multiplier if velocity.y > 0.0 else 1.0
	if absf(velocity.y) < tuning.apex_speed_threshold and Input.is_action_pressed(&"jump") and state == State.NORMAL:
		multiplier = tuning.apex_gravity_multiplier
	velocity.y = minf(velocity.y + tuning.gravity * multiplier * delta, tuning.max_fall_speed)


## 上升時若只差幾像素撞到天花板邊角，自動側移讓玩家順利通過。
func _apply_corner_correction(delta: float) -> void:
	if velocity.y >= 0.0 or tuning.corner_correction <= 0:
		return
	var motion := Vector2(0.0, velocity.y * delta)
	if not test_move(global_transform, motion):
		return
	for offset in range(1, tuning.corner_correction + 1):
		for side: int in [1, -1]:
			var shifted := global_transform.translated(Vector2(offset * side, 0.0))
			if not test_move(global_transform, Vector2(offset * side, 0.0)) and not test_move(shifted, motion):
				global_position.x += offset * side
				return


## 滑鼠／右搖桿 360° 瞄準；角色永遠面向準星。
## 槍燈跟著瞄準方向走；武器收起時熄掉。身邊的微光在有槍燈時縮小。
func _update_weapon_light(delta: float) -> void:
	var weapon := loadout.active_weapon()
	if weapon != _lit_weapon:
		_lit_weapon = weapon
		_weapon_light.configure(weapon)
	_weapon_light.set_active(state != State.DEAD and state != State.MOUNTED and state != State.PHONE
			and not _noncombat_room and carry.pose() == &"" and not interaction.active)
	var interval := weapon.fire_interval / cyber.fire_rate_scale() if weapon != null else 1.0
	_weapon_light.aim(aim_origin().lerp(muzzle_position(), WEAPON_LIGHT_ORIGIN), aim_dir, 1.0 - _fire_cooldown_left / maxf(0.01, interval), delta)
	var radius := SELF_GLOW_RADIUS if _weapon_light.is_lit() else SELF_GLOW_RADIUS_UNARMED
	var current := _light.texture_scale * LightKit.TEXTURE_SIZE * 0.5
	if not is_equal_approx(current, radius):
		_light.texture_scale = move_toward(current, radius, SELF_GLOW_RESIZE * delta) * 2.0 / LightKit.TEXTURE_SIZE


## 看著登場時轉向對象的速度（弧度／秒）。
const WATCH_TURN := 9.0


var _aim_resting := false
var _rest_mouse := Vector2.INF


## 剛出現時先面向 direction，滑鼠停在哪裡都不管；等玩家動了滑鼠或右搖桿才開始瞄準。
func rest_aim(direction: Vector2) -> void:
	aim_dir = direction
	if absf(direction.x) > 0.05:
		facing = 1 if direction.x > 0.0 else -1
	AimInput.restore_direction(direction)
	_rest_mouse = Vector2.INF
	_aim_resting = true


## 還沒瞄準之前，走哪邊就面向哪邊（滑鼠還停在選單按鈕上，不能讓她倒著走）。手把沒有這個問題：不推搖桿方向就不變。
func _keep_aim_resting() -> bool:
	if AimInput.uses_gamepad(self) or AimInput.right_stick() != Vector2.ZERO:
		_aim_resting = false
		return false
	if AimInput.can_read_mouse(self):
		var mouse := get_viewport().get_mouse_position()
		if _rest_mouse == Vector2.INF or Transition.is_active():
			_rest_mouse = mouse
		if mouse.distance_to(_rest_mouse) >= InputBindings.MOUSE_SWITCH_DISTANCE:
			_aim_resting = false
			return false
	var walk := Input.get_axis(&"move_left", &"move_right")
	if absf(walk) > 0.05:
		aim_dir = Vector2(signf(walk), 0.0)
	return true


func _update_aim(delta: float) -> void:
	if state == State.DEAD or _noncombat_room:
		return
	var origin := aim_origin()
	if _watching and is_instance_valid(_watched):
		aim_point = Vector2(_watched.global_position.x, _watched.global_position.y - BODY_SIZE.y * watch_height)
		var turn := aim_dir.angle_to(origin.direction_to(aim_point))
		aim_dir = aim_dir.rotated(clampf(turn, -WATCH_TURN * delta, WATCH_TURN * delta))
	elif _aim_resting and _keep_aim_resting():
		aim_point = origin + aim_dir * AimInput.CROSSHAIR_DISTANCE
	else:
		aim_dir = AimInput.direction_from(self, origin, aim_dir)
		aim_point = AimInput.target_point(self, origin, aim_dir)
	if melee.is_active():
		facing = melee.swing_facing
	elif carry.is_bracing():
		facing = carry.brace_facing
	elif absf(aim_dir.x) > 0.05 and state != State.DASH and state != State.MOUNTED and state != State.PHONE:
		facing = 1 if aim_dir.x > 0.0 else -1


func _is_cramped() -> bool:
	if not _body_low:
		return false
	_headroom.transform = Transform2D(0.0, global_position - Vector2(0, (BODY_SIZE.y + CROUCH_HEIGHT) * 0.5))
	return not get_world_2d().direct_space_state.intersect_shape(_headroom, 1).is_empty()


func _fit_body(low: bool) -> void:
	if low != _body_low:
		_body_low = low
		_set_body_height(CROUCH_HEIGHT if low else BODY_SIZE.y)


func _set_body_height(height: float) -> void:
	(_body.shape as RectangleShape2D).size = Vector2(BODY_SIZE.x, height)
	_body.position = Vector2(0, -height * 0.5)


func _update_hurtbox_shape() -> void:
	var height := CROUCH_HEIGHT if is_crouching else BODY_SIZE.y
	hurtbox.resize(Vector2(BODY_SIZE.x * 0.8, height * 0.9), Vector2(0, -height * 0.5))


# ---------------------------------------------------------------------------
# 動作
# ---------------------------------------------------------------------------

## 空槍：喀一聲、準星抖一下，連按有節流。
func _dry_fire() -> void:
	if _dry_fire_left > 0.0:
		return
	_dry_fire_left = DRY_FIRE_INTERVAL
	WeaponSounds.play(loadout.active_weapon(), &"empty", -4.0)
	aim_bloom = minf(1.0, aim_bloom + 0.2)
	EventBus.dry_fired.emit()


## 按了還沒拿到的動作（功能開放表）：身體動一小下、一聲沒電的空響，不跳字；連按有節流。
func _missing_move(on_feet: bool) -> void:
	if _dry_fire_left > 0.0:
		return
	_dry_fire_left = DRY_FIRE_INTERVAL
	Sfx.play(&"empty_energy", -10.0)
	if on_feet and is_on_floor():
		_visual.notify_land(0.25)
	else:
		_visual.play_weapon_check()


## 一發一發裝的槍：每推進去一發響一聲。
func _hear_shells() -> void:
	var pushed := floori(loadout.shells_pushed())
	if pushed > _shells_heard and _visual != null and _visual.loads_shells():
		WeaponSounds.play(loadout.active_weapon(), &"reload_mid", -8.0)
	_shells_heard = pushed


## 停下裝彈、正在把槍抬平（0～1，1 是剛開始抬）。
func gun_raise() -> float:
	return clampf(_raise_left / GUN_RAISE, 0.0, 1.0)


## 按下去的那一槍還在等槍抬平；放開按鍵也照樣打出去。
func is_raising_gun() -> bool:
	return _raise_left > -0.05


## 換彈完成：槍口一個小閃光與準星提示（取消換彈時不會走到這裡）。
func _on_reload_finished() -> void:
	var weapon := loadout.active_weapon()
	reload_track.finish()
	if weapon != null:
		Fx.flare(muzzle_position(), weapon.color, 18.0, 0.08)
	EventBus.reload_completed.emit()


## 彈匣剩不到四分之一（還沒空）：開火聲音音高降低，提醒快沒子彈。
func _is_low_ammo(weapon: WeaponData) -> bool:
	if not weapon.has_magazine():
		return false
	var mag := loadout.mag_in(loadout.active_slot)
	return mag > 0 and float(mag) / float(weapon.magazine_size) <= LOW_AMMO_RATIO


## shot 是蓄力那一發（ChargedShotData.shot）；沒給就是手上武器的一般射擊。回傳有沒有真的打出去。
func _try_fire(shot: WeaponData = null) -> bool:
	if state not in [State.NORMAL, State.DASH] or is_blocking or is_melee_locked() or GameplayLock.is_locked() or get_tree().paused:
		return false
	if _fire_cooldown_left > 0.0 or melee.cooldown_left > 0.0:
		return false
	var held := loadout.active_weapon()
	if held == null or held.is_melee():
		return false
	var weapon := shot if shot != null else held
	var rate := cyber.fire_rate_scale()
	if not is_finite(aim_bloom) or aim_bloom < 0.0 or aim_bloom > 1.0:
		push_error("[WeaponSystem] %s/Player/aim_bloom outside finite 0–1; refusing before shot costs/feedback" % weapon.id)
		return false
	if loadout.can_break_reload(shot.ammo_per_shot if shot != null else 0):
		_raise_left = GUN_RAISE * (_visual.reload_dip() if _visual != null else 0.0)
		loadout.cancel_reload()
	if _raise_left > 0.0:
		return false
	var direction := aim_dir
	var muzzle := _visual.firing_muzzle() if _visual != null else muzzle_position()
	if not WeaponSystem.can_fire(weapon, muzzle, direction, Combat.Team.PLAYER, 1.0, aim_bloom * AIM_BLOOM_MAX_DEGREES, rate):
		return false
	var dry := loadout.is_dry() and loadout.reserve_in(loadout.active_slot) == 0
	if not loadout.consume_ammo(shot.ammo_per_shot if shot != null else 0):
		if dry:
			_dry_fire()
		return false
	if melee.is_active():
		melee.end(false)
	_raise_left = -1.0
	_fire_cooldown_left = weapon.fire_interval / rate
	_shot_due[held.id] = Engine.get_physics_frames() + ceili(_fire_cooldown_left * Engine.physics_ticks_per_second)
	InputFeel.resolve(&"shoot")
	WeaponSystem.fire(weapon, muzzle, direction, Combat.Team.PLAYER, 1.0, aim_bloom * AIM_BLOOM_MAX_DEGREES)
	aim_bloom = minf(1.0, aim_bloom + weapon.bloom_per_shot)
	# 射擊手感：槍口閃光 + 光源 + 鏡頭反向後座 + 彈殼 + 音效。
	var look := GunFx.look_for(weapon.projectile)
	WeaponSystem.muzzle_feedback(weapon, muzzle, direction, drawn_muzzle)
	_weapon_light.fired()
	if weapon.ejects_casing:
		Fx.casing(muzzle - direction * CASING_PORT, facing, look)
	# 射速加快（超頻等）時射擊音效跟著加快、音高不變（NE-182）；射速升級只要改 fire_rate_scale，不必另外處理音效。
	Sfx.play(GunFx.fire_sound(look, weapon), -6.0, 0.06, 0, LOW_AMMO_PITCH if _is_low_ammo(held) else 1.0, rate)
	HitSpace.shot_fired()
	EventBus.player_shot.emit(muzzle)
	_kick_back(weapon, held, direction)
	_visual.notify_fired(look)
	InputBindings.vibrate(0.18, 0.08, 0.05)
	return true


## 開槍把人往後推：空中全額、站著三成。槍托零件在空中能把人整個推開（落地前有次數，只有第一槍能往上抬），站著也會退半步。
func _kick_back(weapon: WeaponData, held: WeaponData, direction: Vector2) -> void:
	var push := weapon.recoil * (0.3 if is_on_floor() else 1.0)
	var kicks := int(WeaponTuning.trait_of(held, &"air_kicks"))
	var highest := -INF
	if is_on_floor():
		push = maxf(push, WeaponTuning.trait_of(held, &"ground_push"))
		if charged.is_dumping():
			push = maxf(push, WeaponTuning.trait_of(held, &"dump_push"))
	elif kicks > 0:
		highest = minf(velocity.y, -SPRING_LIFT if _air_kicks == 0 else 0.0)
		if _air_kicks < kicks:
			push = maxf(push, WeaponTuning.trait_of(held, &"air_push"))
			if WeaponTuning.trait_of(held, &"air_brake") > 0.0 and direction.y > 0.0:
				velocity.y = minf(velocity.y, 0.0)
		_air_kicks += 1
	velocity -= direction * push
	velocity.y = maxf(velocity.y, highest)
	if WeaponTuning.trait_of(held, &"back_blast") > 0.0:
		_blast_behind(direction, WeaponTuning.trait_of(held, &"back_blast"))


## 槍托噴的氣：把緊貼在背後的人推開，讓他站不穩。
func _blast_behind(direction: Vector2, push: float) -> void:
	var back := global_position + Vector2(0.0, -SHOULDER_HEIGHT * 0.7) - direction * 14.0
	Fx.dust(back, 5, 60.0)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying():
			continue
		var away := enemy._center() - back
		if away.length() > BLAST_REACH or away.dot(direction) > 0.0:
			continue
		var info := DamageInfo.create(1, Combat.Team.PLAYER, &"player_spread", -direction * push)
		info.origin = back
		info.impact = BLAST_IMPACT
		enemy.hurtbox.receive(info)


## 換到能快拔的槍：不用等上一把的間隔，但自己上一發的間隔照算。
func _quick_draw() -> void:
	var weapon := loadout.active_weapon()
	if WeaponTuning.trait_of(weapon, &"quick_draw") > 0.0:
		var due: int = _shot_due.get(weapon.id, 0) - Engine.get_physics_frames()
		_fire_cooldown_left = minf(_fire_cooldown_left, maxf(0.0, float(due) / Engine.physics_ticks_per_second))


func _try_dash(input_x: float) -> void:
	if not Unlocks.has(&"dash"):
		_missing_move(true)
		return
	if _dash_cooldown_left > 0.0 or (not is_on_floor() and _air_dash_used) or not melee.can_evade():
		# 提前按：冷卻或收招結束的瞬間自動衝刺。
		# 出招中提早按的閃避和近戰鍵記一樣久，重招收到一半按也接得到。
		_dash_buffer_left = maxf(InputFeel.window("dash_buffer", 0.12), MeleeData.buffer_time() if melee.is_active() else 0.0)
		_dash_buffer_x = input_x
		return
	InputFeel.resolve(&"dash")
	end_pull()  # 衝刺能掙脫鎖鏈
	slip.stop()
	if melee.is_active():
		melee.end(false)
	if WeaponTuning.trait_of(loadout.active_weapon(), &"dash_reload") <= 0.0:
		loadout.cancel_reload()
	# 衝刺方向以移動輸入為準（可往後閃），沒有輸入時朝面向。
	_dash_dir = (1 if input_x > 0.0 else -1) if absf(input_x) > 0.2 else facing
	if not is_on_floor():
		_air_dash_used = true
	state = State.DASH
	_dash_left = tuning.dash_time
	velocity = Vector2(_dash_dir * tuning.dash_speed, 0.0)
	health.grant_invulnerability(tuning.dash_time + 0.05)
	_visual.notify_dash()
	PlayerFx.dash(global_position, Vector2(_dash_dir, 0.0))
	Fx.dust(global_position, 4, 30.0)
	Sfx.play(&"dash", -8.0)
	if is_crouching:
		is_crouching = false
		_update_hurtbox_shape()


func _process_dash(delta: float) -> void:
	_dash_left -= delta
	velocity.y = 0.0
	charged.tick(delta, Input.is_action_pressed(&"shoot"))
	var linked := melee.wants_dash_link(_dash_left)
	if linked or _dash_left <= 0.0 or is_on_wall():
		state = State.NORMAL
		melee.dash_link_left = MeleeModule.DASH_LINK_WINDOW
		_dash_cooldown_left = tuning.dash_cooldown
		velocity.x *= DASH_STRIKE_CARRY if linked and _dash_left > MeleeModule.DASH_LINK_LEAD else 0.5


## 開始被拉向 source（鎖鏈鐵鉤）：每影格往它的方向以 speed 移動，最多 seconds 秒；碰到牆就停，不會被拖進牆裡。
func begin_pull(source: Node2D, speed: float, seconds: float) -> void:
	_pull_source = weakref(source)
	_pull_speed = speed
	_pull_left = seconds


func end_pull() -> void:
	_pull_left = 0.0
	_pull_source = null


func is_pulled() -> bool:
	return _pull_left > 0.0


## 拉扯中的水平速度；沒有被拉時回傳 NAN。
func _pull_velocity_x() -> float:
	if _pull_left <= 0.0 or _pull_source == null:
		return NAN
	var source := _pull_source.get_ref() as Node2D
	if source == null:
		return NAN
	return signf(source.global_position.x - global_position.x) * _pull_speed


func _tick_pull(delta: float) -> void:
	if _pull_left <= 0.0:
		return
	var source := _pull_source.get_ref() as Node2D if _pull_source != null else null
	if source == null or state != State.NORMAL or is_on_wall():
		end_pull()
		return
	_pull_left -= delta
	if _pull_left <= 0.0:
		end_pull()


## 重生時呼叫：光環、餘燼與身體淡入。
func play_respawn_fx() -> void:
	PlayerFx.respawn(global_position)
	if _visual != null:
		_visual.begin_materialize()


## 手上武器在骨架上的貼圖 id：近戰武器是程式繪製的（PlayerVisual），骨架手上不放貼圖。
func _visual_id_of(weapon: WeaponData) -> String:
	if _noncombat_room:
		return ""
	return "" if weapon == null or weapon.is_melee() else weapon.visual_id


## 目前武器的手持外觀 id（放下撿起的東西後放回武器用）。
func visual_id_of_active_weapon() -> String:
	return _visual_id_of(loadout.active_weapon())


## 停頓中（Fx 每個畫面影格呼叫）：只有捲著人的鞭子跟著動，自己照樣由 Fx 微抖。
func present_frozen(delta: float) -> bool:
	if _visual != null and _visual.melee_held() != null:
		_visual.melee_held().present_frozen(delta, whip_catch)
	return false


## 手上是不是近戰武器（近戰武器用射擊鍵與近戰鍵揮擊，不發射子彈）。
func holds_melee_weapon() -> bool:
	var weapon := loadout.active_weapon()
	return weapon != null and weapon.is_melee()


## 能不能出近戰：手上拿著，或已經拿到第一把刀（之後拿著槍也能順手揮一刀）。
func can_melee() -> bool:
	return holds_melee_weapon() or Unlocks.has(&"melee")


## 近戰攻擊的播放、判定與回饋都在近戰模組（MeleeModule，NE-277）；下面是主角這一側的入口與相容的轉接。
func _try_melee(continue_combo := true) -> bool:
	return melee.try_attack(continue_combo)


func _start_melee_attack(continue_combo: bool) -> bool:
	return melee.start_attack(continue_combo)


func _tick_melee(delta: float) -> void:
	melee.tick(delta)


func is_melee_cancellable() -> bool:
	return melee.is_cancellable()


func is_melee_locked() -> bool:
	return melee.is_locked()


func melee_move_scale() -> float:
	return melee.move_scale()


func _end_melee(keep_combo := true) -> void:
	melee.end(keep_combo)


func _interrupt_melee(preserve_risk := false) -> void:
	melee.interrupt(preserve_risk)


func _melee_direction(attack: Dictionary) -> Vector2:
	return melee.direction(attack)


func _melee_hit_pass() -> void:
	melee.hit_pass()


func _melee_targets(attack: Dictionary) -> Array[Hurtbox]:
	return melee.targets(attack)


func _melee_sounds(attack: Dictionary) -> Dictionary:
	return MeleeModule.sounds_of(attack)


func melee_pose_progress() -> float:
	return melee.pose_progress()


func melee_pose() -> String:
	return melee.pose()



func _find_finisher_target() -> Enemy:
	var best: Enemy = null
	var best_distance := tuning.finisher_range
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.can_be_finished():
			continue
		var distance := enemy.global_position.distance_to(global_position)
		if distance <= best_distance:
			best = enemy
			best_distance = distance
	return best


func _start_finisher(target: Enemy) -> void:
	state = State.FINISHER
	_finisher_left = tuning.finisher_duration
	_melee_cooldown_left = tuning.melee_cooldown
	health.grant_invulnerability(tuning.finisher_duration + 0.3)
	velocity = Vector2.ZERO
	facing = 1 if target.global_position.x >= global_position.x else -1
	# 瞬移到目標身旁；被牆擋住就留在原地。
	var destination := target.global_position + Vector2(-facing * 14.0, 0.0)
	if not test_move(global_transform, destination - global_position):
		teleport_to(destination)
	target.execute_finisher()
	Feel.play(&"player_finisher", {"targets": [self, target], "freeze": tuning.finisher_hitstop})
	Fx.flash_light(target.global_position + Vector2(0, -10), Palette.CYAN, 120.0, 2.5, 0.3)
	MeleeFx.finisher(target.global_position + Vector2(0, -20), Palette.CYAN)
	Sfx.play(&"finisher")
	loadout.refill_ratio(tuning.finisher_ammo_refund)


## 開始在電話亭撥號：站定、面向亭子、收起武器拿話筒；期間不會被打斷（短暫無敵）。不能開始時回傳 false。
func begin_phone_call(face: int) -> bool:
	if state != State.NORMAL or is_dead() or not is_on_floor():
		return false
	_interrupt_melee(true)
	carry.drop()
	_hold_phone(face, 0.0)
	return true


## 從電話線的這一頭走出來 (NE-646)：已經拿著話筒，只剩掛上。剛放到地上還沒跑過物理，先往下貼一次才知道踩在地上。
func end_phone_call_from(face: int, progress: float) -> void:
	_hold_phone(face, progress)
	velocity = Vector2(0.0, tuning.gravity * 0.1)
	move_and_slide()
	velocity = Vector2.ZERO
	teleport_to(global_position)
	_visual.settle_phone()


## 撥號動作跳到後面的進度 (不打了，直接掛上)；只能往後。
func skip_phone_call(progress: float) -> void:
	if state == State.PHONE and progress > phone_progress():
		_phone_left = PHONE_DURATION * (1.0 - progress)
		_visual.begin_phone(progress)


func _hold_phone(face: int, progress: float) -> void:
	state = State.PHONE
	_phone_left = PHONE_DURATION * (1.0 - progress)
	velocity = Vector2.ZERO
	facing = face
	is_crouching = false
	is_blocking = false
	health.grant_invulnerability(_phone_left + 0.15)
	_visual.begin_phone(progress)


func is_on_phone() -> bool:
	return state == State.PHONE


## 手上話筒的位置（世界座標），電話亭的線連到這裡。
func handset_point() -> Vector2:
	return _visual.rig.muzzle_global() if _visual.rig != null else global_position


## 撥號動作的進度 0~1（不在撥號時回傳 1）。電話亭的聲音與備份都跟著這條進度走，幀率再低也不會錯開。
func phone_progress() -> float:
	return clampf(1.0 - _phone_left / PHONE_DURATION, 0.0, 1.0) if state == State.PHONE else 1.0


func _process_phone(delta: float) -> void:
	_phone_left -= delta
	velocity.x = 0.0
	_apply_gravity(delta)
	move_and_slide()
	if _phone_left <= 0.0:
		state = State.NORMAL
		var weapon := loadout.active_weapon()
		_visual.end_phone(_visual_id_of(weapon))


func _process_finisher(delta: float) -> void:
	_finisher_left -= delta
	velocity = Vector2.ZERO
	if _finisher_left <= 0.0:
		state = State.NORMAL


## 範圍內的敵方受擊框（整體，不分部位）：radius > 0 用圓形，否則用 size 的矩形（可旋轉）。
func _query_hurtboxes(center: Vector2, size: Vector2, rotation := 0.0, radius := 0.0) -> Array[Hurtbox]:
	var result: Array[Hurtbox] = []
	var params := PhysicsShapeQueryParameters2D.new()
	if radius > 0.0:
		_query_circle.radius = radius
		params.shape = _query_circle
	else:
		_query_shape.size = size
		params.shape = _query_shape
	params.transform = Transform2D(rotation, center)
	params.collision_mask = Layers.ENEMY_HURTBOX | Layers.ENEMY_BULLET_TARGET  # 手腳會伸到身體的長方形外面；有沒有真的碰到由 MeleeModule 檢查
	params.collide_with_areas = true
	params.collide_with_bodies = false
	var by_root: Dictionary[Hurtbox, Hurtbox] = {}
	for hit in get_world_2d().direct_space_state.intersect_shape(params, 32):
		var found := hit.get("collider") as Hurtbox
		if found == null:
			continue
		var owner_box := found.root()
		# 近戰打整體，不分部位；只有標了 parts_take_melee 的目標（裝甲頭目）碰到打開的部位時打部位，取 parts 排序在前的。
		var chosen: Hurtbox = by_root.get(owner_box, owner_box)
		if owner_box.parts_take_melee and owner_box.parts.has(found) and found.enabled and not found.guard.is_valid() \
				and (chosen == owner_box or owner_box.parts.find(found) < owner_box.parts.find(chosen)):
			chosen = found
		by_root[owner_box] = chosen
	for owner_box in by_root:
		result.append(by_root[owner_box])
	return result


func _is_standing_on_platform() -> bool:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var collider := collision.get_collider() as CollisionObject2D
		if collider != null and collision.get_normal().y < -0.5 and (collider.collision_layer & Layers.PLATFORM) != 0:
			return true
	# 貼著地面走的那幾格沒有碰撞紀錄（只有吸附）：直接往下探
	var below := move_and_collide(Vector2(0.0, 2.0), true) if get_slide_collision_count() == 0 else null
	var under := below.get_collider() as CollisionObject2D if below != null else null
	return under != null and (under.collision_layer & Layers.PLATFORM) != 0


func _start_drop_through() -> void:
	collision_mask &= ~Layers.PLATFORM
	_drop_through_left = DROP_THROUGH_TIME
	position.y += 2.0


## 只把看得到的樣子往下移（進場短片搭電梯上來用）、往旁邊讓 aside；身體還站在原地。0＝回到平常。
func show_lower(by: float, aside := 0.0) -> void:
	_visual.position = Vector2(aside, by)
	_contact_shadow.modulate.a = 1.0 - smoothstep(2.0, 18.0, absf(by))   # 腳離開地面，地上的影子就淡掉


## 她身上的光（槍燈、微光、刀光）和她的影子透出幾成：在關著的電梯門後面是 0，門開多少就漏多少，平常是 1。
func set_light_share(share: float) -> void:
	_light.color = Color(Palette.CYAN * share, 1.0)
	_weapon_light.share = share
	_visual.set_light_share(share)
	_contact_shadow.self_modulate.a = share


## Screen-space followers need the same physics samples as the rendered player.
## Godot exposes the interpolated transform getter only for 3D.
func presentation_position() -> Vector2:
	var current := global_position
	if _render_sample_tick != Engine.get_physics_frames() or not is_physics_interpolated_and_enabled():
		return current
	return _render_previous_position.lerp(current, Engine.get_physics_interpolation_fraction())


## 畫面上的槍口：槍身畫在兩個物理格之間，直接用 muzzle_position() 會比畫出來的槍早一格（後座大的槍火焰會離開槍口）。
func drawn_muzzle() -> Vector2:
	var current := muzzle_position()
	if _render_sample_tick != Engine.get_physics_frames() or not is_physics_interpolated_and_enabled():
		return current
	return _render_previous_muzzle.lerp(current, Engine.get_physics_interpolation_fraction())


## 槍一格之內舉到定位：畫面上的槍口也從新的位置開始。
func gun_raised() -> void:
	_render_previous_muzzle = muzzle_position()


## Skip the presentation trail when gameplay relocates the player instantly.
func teleport_to(destination: Vector2) -> void:
	global_position = destination
	_render_previous_position = destination
	_render_sample_tick = -1
	reset_physics_interpolation()


func _handle_pit() -> void:
	var info := DamageInfo.create(tuning.pit_damage, Combat.Team.ENEMY, &"pit")
	info.ignore_invulnerability = true
	info.origin = global_position
	if deadly_fall:
		health.kill(info)
		return
	health.take_damage(info)
	if state != State.DEAD:
		teleport_to(_last_safe_position)
		velocity = Vector2.ZERO
		health.grant_invulnerability(tuning.hurt_invulnerability)


# ---------------------------------------------------------------------------
# 載具
# ---------------------------------------------------------------------------

func can_mount_vehicle(vehicle: Vehicle) -> bool:
	return state == State.NORMAL and _remount_cooldown_left <= 0.0 and is_instance_valid(vehicle) \
			and vehicle.can_mount() and vehicle.global_position.distance_to(global_position) <= tuning.mount_range


func _try_mount() -> bool:
	if _remount_cooldown_left > 0.0:
		return false
	for node in get_tree().get_nodes_in_group(&"vehicles"):
		var vehicle := node as Vehicle
		if can_mount_vehicle(vehicle) and Story.framing.is_interaction_target(vehicle):
			mount_vehicle(vehicle)
			return true
	return false


func mount_vehicle(vehicle: Vehicle) -> void:
	if vehicle == null or state == State.DEAD:
		return
	_interrupt_melee(true)
	carry.drop()
	state = State.MOUNTED
	mounted_vehicle = vehicle
	velocity = Vector2.ZERO
	is_crouching = false
	collision_layer = 0
	collision_mask = 0
	hurtbox.enabled = false
	_visual.visible = false
	vehicle.mount(self)


## 離開載具。ejected = true 代表載具被擊毀而彈出，會給予無敵時間。
func dismount_vehicle(ejected: bool) -> void:
	if state != State.MOUNTED:
		return
	var vehicle := mounted_vehicle
	mounted_vehicle = null
	if is_instance_valid(vehicle):
		vehicle.release_driver()
		teleport_to(vehicle.global_position)
	state = State.NORMAL
	_remount_cooldown_left = REMOUNT_COOLDOWN
	collision_layer = Layers.PLAYER
	collision_mask = Layers.SOLID
	hurtbox.enabled = true
	_visual.visible = true
	velocity = Vector2(-facing * 60.0, -tuning.jump_velocity * 0.8)
	_update_hurtbox_shape()
	if ejected:
		health.grant_invulnerability(tuning.eject_invulnerability)


func _process_mounted() -> void:
	if not is_instance_valid(mounted_vehicle):
		dismount_vehicle(true)
		return
	global_position = mounted_vehicle.seat_position()
	facing = mounted_vehicle.facing
	if mounted_vehicle.is_on_floor():
		_last_safe_position = mounted_vehicle.global_position


# ---------------------------------------------------------------------------
# 受傷與死亡
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# 格擋與完美反彈
# ---------------------------------------------------------------------------

func _update_blocking() -> void:
	if _noncombat_room:
		return
	var pressed := Input.is_action_pressed(&"block") and _guard_lockout_left <= 0.0
	var tap: Variant = melee.guard_move().get("tap")
	if tap != null:  # 按住沒有用、早點放開也一樣：一鞭就擋完美格擋的那一段時間
		_show_tap_hint()
		pressed = _guard_lockout_left <= 0.0 and (_block_time <= parry_window_length() if is_blocking else Input.is_action_just_pressed(&"block") and _tap_rest_left <= 0.0)
	if pressed and not Unlocks.has(&"block"):
		pressed = false
		if Input.is_action_just_pressed(&"block"):
			_missing_move(false)
	# 舉盾需要最低能量；已經舉著的盾可以一直撐到能量耗盡。
	var wants := pressed and melee.can_guard(Input.is_action_just_pressed(&"block")) and (guard >= tuning.guard_min_to_raise if not is_blocking else guard > 0.0)
	if wants and not is_blocking:
		# 舉盾也結束已收完、仍在接續窗口內的舊連段。
		_end_melee(not melee.guard_move().is_empty())
		_block_time = 0.0
		# 放開後很快又舉盾：完美格擋窗口縮短，不能狂按亂彈。
		_tap_caught = false
		_window_scale = tuning.parry_window_repeat_scale if tap == null and _since_block_release < tuning.parry_repeat_time else 1.0
	if is_blocking and not wants:
		_since_block_release = 0.0
		if tap != null and not _tap_caught:
			_tap_rest_left = float(tap)
	is_blocking = wants
	hurtbox.reflect_direction = aim_dir


## 架住他打過來的武器：當格退到剛好碰到的距離，之後架著的時候一直頂在那裡。
func _catch_blow(enemy: Enemy, seconds: float, room: float, push: float, slides := false) -> void:
	enemy.hold_blow(seconds, push, slides)
	if enemy.is_blow_held():
		_held_blow = enemy
		enemy.move_and_collide(Vector2(maxf(0.0, _visual.blow_gap(enemy) + room) * facing, 0.0))


func _tick_guard(delta: float) -> void:
	if is_instance_valid(_held_blow) and _held_blow.is_blow_held() and not slip.is_active() and not melee.is_active():
		_held_blow.move_and_collide(Vector2(clampf(_visual.blow_gap(_held_blow), -BLOW_FOLLOW, BLOW_FOLLOW) * facing, 0.0))
		if _visual.blow_apart(_held_blow) > 1.5:
			_held_blow.press_swing(delta)
	elif melee.guard_move().has("meet") and _visual.melee_held().fixed_second() < 0.0:  # 還沒判定，棍子已經揮到雙手刀：停在刀身上，不穿過去（匕首貼身擋，不用提早停）
		var foe := _visual.foe_swinging()
		if foe == null:
			_blow_gap = INF
		else:
			var gap := _visual.blow_gap(foe, true)
			if is_blocking and melee.guard.is_shown() and gap + (maxf(0.0, gap - _blow_gap) * BLOW_LEAD if is_finite(_blow_gap) else 0.0) > 0.0:  # 照這一格揮多快先停
				foe.stop_swing()
			_blow_gap = gap
	_guard_lockout_left = maxf(0.0, _guard_lockout_left - delta)
	_since_block_release += delta
	_tap_rest_left = maxf(0.0, _tap_rest_left - delta)
	_contact_block_left = maxf(0.0, _contact_block_left - delta)
	if is_blocking:
		_block_time += delta
	if state != State.NORMAL:
		is_blocking = false
	if _guard_regen_delay_left > 0.0:
		_guard_regen_delay_left -= delta
	elif not is_blocking and guard < guard_stats.guard_max():
		guard = minf(guard_stats.guard_max(), guard + guard_stats.guard_regen_per_second() * delta)
		_emit_guard()


func _show_tap_hint() -> void:
	if _tap_hint_shown:
		return
	_tap_hint_shown = true
	EventBus.toast_requested.emit(StoryLocale.optional_text(TAP_GUARD_TEXT, Story.language, "快被打中時按一下 {block}。這把武器不能按住格擋。"))


func is_parry_window() -> bool:
	return is_blocking and _block_time <= parry_window_length()


## 目前有效的完美格擋窗口秒數（基礎值夾在 0.14～0.22，反應晶片再加長；連按時縮短）。
func parry_window_length() -> float:
	return guard_stats.parry_window() * _window_scale


## 格擋量的上限（含臂盾零件）。
func guard_max() -> float:
	return guard_stats.guard_max() if guard_stats != null else (tuning.guard_max if tuning != null else 100.0)


## 臂盾零件改變時重算有效數值；上限變小時把目前的格擋量夾回去，變大時不憑空補滿（照常回復）。
func _refresh_guard_stats() -> void:
	guard_stats = GuardStats.build(tuning, Progression.owned_arm_shield_parts())
	guard = minf(guard, guard_stats.guard_max())
	_emit_guard()


## 受擊框的格擋判定：只擋準星方向扇形內的攻擊；剛舉盾的瞬間為完美格擋。
func _guard(info: DamageInfo) -> Hurtbox.Guard:
	if not is_blocking or state != State.NORMAL:
		return Hurtbox.Guard.NONE
	# 來襲方向：子彈用飛行方向（反向），接觸攻擊用相對身體中心的位置。
	var center := global_position + Vector2(0, -BODY_SIZE.y * 0.5)
	var incoming := info.origin - center
	if info.is_projectile and info.knockback.length_squared() > 0.0001:
		incoming = -info.knockback
	if not _guard_faces(incoming):
		return Hurtbox.Guard.NONE
	var early := _cover_early
	_cover_early = 0.0
	# 接觸攻擊每影格都會判定：短時間內重複的接觸只算一次，不會瞬間耗光能量。
	if not info.is_projectile and _contact_block_left > 0.0:
		return Hurtbox.Guard.BLOCK
	if not info.is_projectile:
		_contact_block_left = CONTACT_BLOCK_INTERVAL
	var directional_point := ShieldSurface.contact(center, incoming, aim_dir)
	var impact := _visual.guard_impact_world(directional_point, info.contact_point if info.is_projectile else Vector2.INF, incoming)
	var approach := directional_point - center
	hurtbox.reflect_from = _clear_point(center, impact) if _visual.guards_with_weapon() else Vector2.INF
	var tapped := melee.guard_move().has("tap")
	if tapped and _block_time > parry_window_length():
		return Hurtbox.Guard.NONE
	if tapped and _tap_caught:  # 同一鞭捲到的第二樣東西：一起捲走，不再演一次、不再加倍
		return Hurtbox.Guard.REFLECT if info.is_projectile else Hurtbox.Guard.BLOCK
	if tapped or _block_time + early <= parry_window_length():
		_tap_caught = true
		_on_parry(info, impact, approach)
		return Hurtbox.Guard.REFLECT if info.is_projectile else Hurtbox.Guard.BLOCK
	_on_block(info, impact, approach)
	# 偏折塗層：一般格擋擋下的子彈也彈回去（這一下把盾打破時不彈）。
	if info.is_projectile and guard_stats.deflect_on_block and is_blocking:
		return Hurtbox.Guard.REFLECT
	return Hurtbox.Guard.BLOCK


## 格擋聲跟著手上的東西走：近戰武器用自己的（音量已調在音效庫），其他用臂盾的聲音與音量。
func _play_guard_sound(kind: String, shield: StringName, shield_db: float, jitter: float) -> void:
	var sound := MeleeData.set_of(loadout.active_weapon()).guard_sound(kind, shield) if holds_melee_weapon() else shield
	Sfx.play(sound, shield_db if sound == shield else 0.0, jitter)


func _guard_faces(incoming: Vector2) -> bool:
	return incoming.length_squared() <= 1.0 or rad_to_deg(absf(incoming.angle_to(aim_dir))) <= guard_stats.block_arc_degrees() * 0.5


## 子彈這一格會不會碰到架著的武器。碰到武器比碰到身體早，完美格擋仍照「飛到身上的那一刻」算，時機和臂盾一樣。
func _cover(from: Vector2, motion: Vector2) -> Vector2:
	if not is_blocking or state != State.NORMAL or not _visual.guards_with_weapon() or not _guard_faces(-motion):
		return Vector2.INF
	var at := _visual.guard_weapon_crossing(from, from + motion)
	if at.is_finite():
		var way := motion.normalized()
		var gap := (global_position + Vector2(0, -BODY_SIZE.y * 0.5) - at).dot(way) - absf(way.x) * BODY_SIZE.x * 0.5 - absf(way.y) * BODY_SIZE.y * 0.5
		_cover_early = maxf(0.0, gap) * get_physics_process_delta_time() / maxf(motion.length(), 0.001)
	return at


## 武器伸進牆裡時，彈回去的子彈從牆外出去。
func _clear_point(from: Vector2, to: Vector2) -> Vector2:
	var struck := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, Layers.WORLD))
	return to if struck.is_empty() else from.lerp(struck["position"] as Vector2, 0.8)


func _on_parry(info: DamageInfo, at: Vector2, approach := Vector2.ZERO) -> void:
	# 接觸攻擊無法反彈，改為讓攻擊者暈眩（例如盾衛犬的衝撞）。
	if not info.is_projectile:
		var enemy := info.get_attacker() as Enemy
		if enemy != null:
			var met := melee.guard_move().has("meet") and _visual.guards_with_weapon() and not enemy.incoming_weapon().is_empty()
			enemy.stun(tuning.parry_stun)
			enemy.velocity.x = signf(enemy.global_position.x - global_position.x) * 160.0
			var pull := float(melee.guard_move().get("pull", 0.0))
			if pull > 0.0:
				enemy.velocity.x = 0.0
				whip_catch.snag(enemy, pull)
			if melee.guard_move().has("slip") and _visual.guards_with_weapon() and slip.can_pass(enemy):
				enemy.velocity.x = 0.0
				slip.start(enemy, GUARD_SLIP)
			var thrust := float(melee.guard_move().get("launch", 0.0)) if _visual.guards_with_weapon() else 0.0
			if met and melee.answer():
				_catch_blow(enemy, ANSWER_HELD, 0.0, 0.0, true)
			elif met:  # 先架住，再放開；推得出去的一放開就往後退
				_catch_blow(enemy, PARRY_HELD, PARRY_ROOM, 0.0 if slip.is_active() else facing * maxf(160.0, thrust))
			elif thrust > 0.0:
				var launch := LaunchData.new()
				launch.speed = thrust
				launch.lift = thrust * 0.3
				enemy.thrown(launch, signf(enemy.global_position.x - global_position.x))
	Feel.play(&"player_parry")
	Fx.impact(at, aim_dir, Palette.CYAN, 14)
	PlayerFx.parry(at, aim_dir)
	Fx.flash_light(at, Palette.CYAN, 110.0, 2.6, 0.25)
	_play_guard_sound("parry", &"parry", -2.0, 0.03)
	_visual.notify_parry(at, approach)
	InputBindings.vibrate(0.5, 0.35, 0.12)
	EventBus.player_parried.emit(at)


## 一般格擋：扣盾量、往後推一點，接觸點冒白色火花與格擋聲。這一下把盾打破時只播破防的回饋（不疊兩套聲音與火花）。
func _on_block(info: DamageInfo, at: Vector2, approach := Vector2.ZERO) -> void:
	if not _block_hint_shown:
		_block_hint_shown = true
		EventBus.toast_requested.emit(StoryLocale.optional_text(GUARD_TIMING_TEXT, Story.language, "快被打中時按 {block}。"))
	guard -= maxf(1.0, float(info.amount)) * tuning.guard_cost_per_damage
	_guard_regen_delay_left = guard_stats.guard_regen_delay()
	velocity.x -= aim_dir.x * 90.0 * float(melee.guard_move().get("push", 1.0))
	if guard <= 0.0:
		_guard_break(at)
		_emit_guard()
		return
	var enemy := info.get_attacker() as Enemy if not info.is_projectile else null
	if enemy != null and melee.guard_move().has("meet") and _visual.guards_with_weapon():
		_catch_blow(enemy, BLOCK_HELD, 0.0, facing * BLOCK_SHOVE)
	Feel.play(&"player_block", {"dir": Vector2(-aim_dir.x, 0.0), "origin": at})
	Fx.impact(at, aim_dir, Palette.WHITE, 6)
	PlayerFx.block(at, -approach if approach.length_squared() > 0.0001 else info.origin - at)
	_play_guard_sound("block", &"player_block", -4.0, 0.06)
	_visual.notify_block(at, approach)
	InputBindings.vibrate(0.15, 0.3, 0.09)
	_emit_guard()


## 破防：短暫硬直且一段時間無法格擋；碎片從盾被打破的那一點散開。
func _guard_break(at := Vector2.INF) -> void:
	_interrupt_melee(true)
	guard = 0.0
	is_blocking = false
	_guard_lockout_left = tuning.guard_break_lockout
	_guard_regen_delay_left = tuning.guard_break_lockout
	state = State.STAGGERED
	_stagger_left = guard_stats.guard_break_stun()
	_visual.notify_guard_break()
	Feel.play(&"player_guard_break")
	Fx.burst(at if at.is_finite() else aim_origin(), Palette.CYAN, 18, 160.0, 0.4)
	Sfx.play(&"guard_break", -3.0, 0.03)
	InputBindings.vibrate(0.6, 0.5, 0.2)
	EventBus.toast_requested.emit(StoryLocale.optional_text(GUARD_BROKEN_TEXT, Story.language, "破防！"))


## 被吊在半空：一手抓著上面、槍垂著、腳亂踢（NE-707）。
var hanging := false


## 有東西抓住她（NE-707 的機器手臂）：手上的動作停掉，這幾秒什麼都不能做；0＝馬上放開。
func stagger(seconds: float) -> void:
	if state not in [State.NORMAL, State.DASH, State.STAGGERED]:
		return
	if state != State.STAGGERED and seconds > 0.0:
		_interrupt_melee()
		charged.cancel()
		carry.drop()
		is_blocking = false
	state = State.STAGGERED if seconds > 0.0 else State.NORMAL
	_stagger_left = seconds


func _emit_guard() -> void:
	EventBus.player_guard_changed.emit(guard, guard_max(), _guard_lockout_left > 0.0)


func _on_damaged(info: DamageInfo) -> void:
	_interrupt_melee()
	charged.cancel()
	carry.drop()
	if state == State.DASH:
		state = State.NORMAL
	var side := signf(global_position.x - info.origin.x)
	if side == 0.0:
		side = -facing
	velocity = Vector2(side * tuning.hurt_knockback.x, -tuning.hurt_knockback.y)
	Feel.play(&"player_hurt", {"dir": Vector2(side, 0.0), "origin": info.origin if info.origin != Vector2.ZERO else Vector2.INF})
	Fx.flash_light(global_position + Vector2(0, -24), Palette.DANGER, 70.0, 1.5, 0.2)
	_play_hurt_sound()
	_visual.notify_hurt(info)
	InputBindings.vibrate(0.15, 0.65, 0.15)


## 受傷聲分輕重；血量第一次掉進危險區（和血條心跳閃爍同一個門檻）時再響一次心跳。致命的一擊交給死亡聲。
## 在 health_changed 之前呼叫：_last_health 還是受傷前的血量。
func _play_hurt_sound() -> void:
	if health.current <= 0:
		return
	var heavy := _last_health - health.current >= HEAVY_HURT_POINTS
	var kind := &"hurt_heavy" if heavy and CharacterSounds.name_for(PLAYER_SOUND_ID, &"hurt_heavy") != &"" else &"hurt"
	CharacterSounds.play(PLAYER_SOUND_ID, kind, -2.0)
	if HealthComponent.is_low(health.current, health.max_health) and not HealthComponent.is_low(_last_health, health.max_health):
		CharacterSounds.play(PLAYER_SOUND_ID, &"low_health")


func _on_died(info: DamageInfo) -> void:
	_interrupt_melee()
	carry.drop()
	state = State.DEAD
	_corpse_support_left = -1.0
	_corpse_edge_left = 0.0
	# 倒地後身體橫躺：陰影放寬成身長的一半。
	_contact_shadow.half_width = BODY_SIZE.y * 0.5
	if is_instance_valid(_visual):
		_visual.notify_death(info)
	hurtbox.enabled = false
	is_crouching = false
	Fx.burst(global_position + Vector2(0, -24), Palette.CYAN, 24, 200.0, 0.6)
	Fx.burst(global_position + Vector2(0, -24), Palette.ARMOR, 12, 160.0, 0.5)
	Feel.play(&"player_death")
	Fx.flash_light(global_position + Vector2(0, -24), Palette.CYAN, 160.0, 3.0, 0.6)
	CharacterSounds.play(PLAYER_SOUND_ID, &"death", -4.0)
	_light.enabled = false
	_weapon_light.extinguish()
	var cause: StringName = info.source_id if info != null and info.source_id != &"" else &"unknown"
	EventBus.player_died.emit(cause)


## 新的區域建好了、畫面還沒淡入：先把姿勢擺好。
func arrive() -> void:
	_visual.arrive()


## 外套穿著還是掛起來了（LevelData.jacket_off_flag）；只換外觀，不影響生命或防護。
func wear_jacket(worn: bool) -> void:
	_visual.wear_jacket(worn)


func _on_health_changed(current: int, maximum: int) -> void:
	_visual.on_health_changed(float(current) / float(maxi(1, maximum)), current < _last_health)
	_last_health = current
	EventBus.player_health_changed.emit(current, maximum)


func _on_loadout_changed() -> void:
	var weapon := loadout.active_weapon()
	var weapon_id := weapon.id if weapon != null else &""
	if weapon_id != _melee_weapon_id:
		_interrupt_melee(true)
		_melee_weapon_id = weapon_id
	if not is_on_phone() and carry.pose() == &"":
		_visual.set_weapon_visual(_visual_id_of(weapon))
	var owned: Array = []
	for slot in loadout.slot_count():
		owned.append(loadout.weapon_in(slot))
	WeaponLight.warm(owned)
	_refresh_prompt_obstacle_bounds()
	EventBus.player_loadout_changed.emit(loadout)


## 檢查點存檔：武器欄＋消耗品。
func checkpoint_snapshot() -> Dictionary:
	var snapshot := loadout.snapshot()
	snapshot["consumables"] = consumables.snapshot()
	return snapshot


func _report_quick_item_result(text: String, is_warning: bool) -> void:
	if is_warning:
		EventBus.toast_requested.emit(text)


## 使用一個消耗品。可選的回呼收到當前語言的結果與警告狀態。
func use_consumable(id: StringName, report: Callable = Callable()) -> bool:
	var item := ConsumableBag.find(id)
	if item == null or state == State.DEAD:
		return false
	var has_stock := consumables.count(id) > 0
	var can_heal := item.heal_amount > 0 and health.current < health.max_health
	var can_restore_guard := item.restores_guard and (guard < guard_max() or is_guard_broken())
	if not has_stock or not (can_heal or can_restore_guard):
		if report.is_valid():
			report.call(item.unavailable_text(Story.language, has_stock), true)
		return false
	consumables.take(id)
	var healed := health.heal(item.heal_amount) if item.heal_amount > 0 else 0
	if item.restores_guard:
		guard = guard_max()
		_guard_lockout_left = 0.0
		_guard_regen_delay_left = 0.0
		_emit_guard()
	Fx.burst(global_position + Vector2(0, -24), item.color, 14, 90.0, 0.45)
	Fx.flash_light(global_position + Vector2(0, -24), item.color, 70.0, 1.4, 0.25)
	Sfx.play(&"pickup", -4.0)
	if report.is_valid():
		report.call(item.used_text(Story.language, healed, can_restore_guard), false)
	return true


## Room-local controls never alter the equipped slot or reload inventory.
func set_noncombat_room(enabled: bool) -> void:
	enabled = enabled or unarmed_here   # 放下手上的東西時，不在收著槍的地方閃出一把槍
	_noncombat_room = enabled
	if enabled:
		is_blocking = false
		_clear_input_buffers()
	_visual.set_weapon_visual(visual_id_of_active_weapon())


func is_noncombat_room() -> bool:
	return _noncombat_room


func is_watching() -> bool:
	return _watching


## at：正在看的對象；槍口與臉跟著它，不跟著滑鼠（鏡頭移開時滑鼠會指到背後去）。
func set_watching(on: bool, at: Node2D = null) -> void:
	_watching = on
	_watched = at
	watch_height = 0.5
	is_blocking = false
	_clear_input_buffers()


func set_avoidance_held(held: bool) -> void:
	_avoidance_held = held
	if held and _noncombat_room:
		_weapon_light.extinguish()   # 定住以後不再更新，槍收著光卻停在原地亮著
	velocity = Vector2.ZERO
	state = State.NORMAL
	_clear_input_buffers()


func is_reloading() -> bool:
	return loadout.is_reloading()


## 護盾是否處於破防鎖定（暫時不能格擋）。
func is_guard_broken() -> bool:
	return _guard_lockout_left > 0.0


## 給視覺元件讀取（避免公開內部計時器）。
func is_melee_swinging() -> bool:
	return melee.is_swinging()
