class_name PlayerVisual
extends Node2D
## 玩家外觀：骨架角色「凜」＋ 疊加特效（護盾、近戰揮砍、終結技光環、槍口閃光、衝刺殘影）。
## 全年齡化設計：受傷時裝甲零件逐片脫落噴飛，看外觀就知道剩多少生命。
## 本節點不翻轉（骨架自己處理面向），疊加特效以世界方向繪製。

## 進戰與收戰（NE-584）：看到多遠的敵人就待戰（像素）、交手中的敵人放寬到多遠、高低差多少以內算、沒事之後再維持幾秒、多久找一次。
const HANG_SECONDS := 0.9  ## 被吊著時踢一輪腳幾秒（NE-707）
const THREAT_RANGE := 230.0
const ENGAGED_RANGE := 340.0
const THREAT_HEIGHT := 72.0
## 往反方向還有這麼快（跑速的比例）才算急轉。
const TURN_BRAKE_SPEED := 0.35
const COMBAT_HOLD := 3.0
const THREAT_INTERVAL := 0.15
## 旁邊有自己人時，出手後多久把槍放回去（秒）。
const COMPANY_HOLD := 0.8
## 舉起、放低武器的聲音：和自己的腳步差不多大。
const READY_VOLUME := -18.0
const SKIN_ID := "rin"
## 擠壓伸展回彈速度（越大回彈越快）。
const SQUASH_RECOVERY := 14.0
## 整個節點的擠壓伸展只留下原本幅度的這個比例：起跳的伸展、落地的緩衝改由骨架動作（蹬地、膝蓋與骨盆吸收）負責，貼圖不再明顯變形。
const SQUASH_SCALE := 0.3
const PARRY_FLASH_TIME := 0.25
const BLOCK_FLASH_TIME := 0.1
const GUARD_ABSORPTION_TIME := 0.16
const GUARD_BREAK_POSE_TIME := 0.29
const GHOST_LIFETIME := DashSilhouettePool.LIFETIME
const MAX_GHOSTS := DashSilhouettePool.CAPACITY
## 受傷無敵的提亮：一秒三下；減少閃光時用較低的固定亮度。
const SAFE_PULSE := 1.0 / 3.0
## 不能再高：深色的絲襪與夾克會被洗成粉紅與灰白，站在火裡或燈下特別明顯（NE-601）。
const SAFE_LIFT := 2.5
const SAFE_LIFT_STEADY := 1.2
## 重生淡入秒數。
const MATERIALIZE_TIME := 0.7
## 槍口在換彈前段放低，最後一段抬回瞄準線。
const RELOAD_LOWER_END := 0.22
const RELOAD_RAISE_START := 0.72
## 一發一發裝的槍：早點放低，裝完、拉完護木才抬。
const SHELL_LOWER_END := 0.1
const SHELL_RAISE_START := 0.9
## 推一發的時候槍口被頂起多少（弧度）。
const SHELL_NUDGE := 0.13
## 拿到新武器時的檢查動作（NE-433）：槍往身前放低、槍機拉一次再舉起，和換彈同一套曲線但短很多。
## 不鎖操作：開槍或開始換彈就中止。
const CHECK_TIME := 0.45
## 換上重彈時槍口下壓的角度（弧度）；裝好的那一刻一口氣抬回來。
const CHARGE_DIP := 0.5
const LASH_SEGMENTS := 10
## 軌跡一開始就已經掃過的比例（0~1，掃出弧度的段落在前 40%）。
const TRAIL_HEAD_START := 0.3
## 拿著近戰武器時的拖尾（NE-488）：沿著真的刃（招式資料 contact_span 那一段）每個物理影格記一筆，
## 只在出招到跟隨段記、刃動得夠快才畫，每筆活 trail.life 秒；不再在身前畫一個固定方向的圓弧。
const EDGE_SAMPLES := 8
const EDGE_MIN_STEP := 1.5
const EDGE_RECORD_TO := 0.8
const EDGE_MIN_AREA := 1.0
## 拖尾是刃尖拉出的一道殘影，不是一片扇形：貼著刃的地方最寬最亮，往後收成尖、往刃根淡到看不見（NE-236）。
## 從刃的哪裡開始（接觸段的比例）、最亮時的不透明度與亮度倍率（克制：不蓋過刀本身）、越往後收窄與變淡的快慢。
const EDGE_BAND := 0.45
const EDGE_ALPHA := 0.34
const EDGE_GLOW := 0.5
const EDGE_SUBSTEPS := 4
const EDGE_NARROW := 0.8
const EDGE_FADE := 1.6
## 招式資料寫了 trail.edge_width（像素）就改成貼著刃尖的細刀光：只留最近幾筆（弧短、很快消失），比殘影清楚一點（NE-237）。
const EDGE_THIN_SAMPLES := 3
const EDGE_THIN_ALPHA := 0.85
const EDGE_THIN_GLOW := 0.75
const EDGE_THIN_WHITE := 0.35  # 往白色混多少：刀光是反光，不是一條色帶
const EDGE_THIN_SUBSTEPS := 10  # 刀快時兩筆之間轉 70 度，切細一點弧線才沒有折角
## 電話亭撥號：專屬動作名稱、話筒的手持外觀，以及動作進度中「拿起話筒」與「掛上話筒」的時間點（話筒只在這段期間在手上）。
const PHONE_ACTION := &"rin.phone_call"
const HANDSET_VISUAL := "handset"
const HANDSET_IN := 0.26
const HANDSET_OUT := 0.9
## 沿電話線走出來時先跑幾格，讓身體在畫面揭開以前就擺好拿話筒的姿勢 (NE-646)。
const PHONE_SETTLE_TICKS := 20
const MELEE_ACTION_PREFIX := "rin.melee_"
## 招式結束後武器路徑的權重每秒減少多少（約 0.05 秒放回平常的姿勢）。
const MELEE_PATH_BLEND := 20.0
## 招式路徑與姿勢片段淡入、淡出的動作進度（NE-488）。
const MELEE_PATH_IN := 0.12
## 招式被打斷時路徑與姿勢片段一起淡出的速度（每秒）。
const MELEE_RELEASE_BLEND := 8.0
const MELEE_PATH_OUT := 0.9
## 連段接不成時（按了但過期），招式姿勢每秒最多放掉幾成。
const MELEE_FLOW_RELEASE := 12.0
## 雙手握的武器一個物理影格轉超過這麼多（弧度）就不在兩格之間補間：手臂各關節各自補間，補到一半時後手會離開桿子。
const SECOND_BLEND_TURN := 0.5
## 近戰踏步（NE-488）：招式被打斷時兩隻腳回到待機站位的速度（骨架單位／秒），以及腳離待機站位最多多遠。
const MELEE_FEET_RETURN := 60.0
const MELEE_FEET_LIMIT := 20.0
## 用武器擋的時候（NE-654）：呼吸每秒幾次、多快慢慢吸起來、擋下一擊後抖幾次、多快穩住；踩開兩腳每秒幾像素、抬多高；
## 活塞在反擊動作的哪裡打到底、哪裡開始收。
const GUARD_BREATH_RATE := 0.45
const GUARD_BREATH_IN := 4.0
const GUARD_SHAKE_RATE := 9.0
const GUARD_EFFORT_FADE := 1.4
const GUARD_STEP_SPEED := 150.0
const GUARD_STEP_LIFT := 2.0
const DIG_UNTIL := 0.7  ## 被打或反擊時多踩出去的腳，這一段演到這裡才收回來
const GUARD_RAM_OUT := 0.12
const GUARD_RAM_BACK := 0.4
const GUARD_STEAM := 4
## 用刀身接對方的武器：肩膀前面幾像素處相碰、碰在對方武器的哪一段、
## 多近開始去接（骨架像素）、跟上的速度、手伸得到的範圍、完美格擋時跟到動作的哪裡為止。
const MEET_AHEAD := 14.0
const MEET_SPAN := Vector2(0.45, 0.85)
const MEET_NEAR := Vector2(26.0, 64.0)
const MEET_RANGE := 70.0
const MEET_FOLLOW := 75.0
const MEET_IN := 20.0
const MEET_REACH := Vector2(5.0, 13.4)
const MEET_UNTIL := 0.42
const SLIDE_SHARE := 0.5  ## 反擊的前搖有幾成是在撥開他的武器
const MEET_BLADE := 15.0  ## 刀比這個短（像素）時，短多少手就能多舉高多少，才碰得到打高的那一下
const MEET_RISE := Vector2(12.0, 3.0)  ## 手比原本的架勢最多高多少、低多少；刀身會跟著轉的再多低一點
const MEET_LOWER := 8.0
const MEET_STAND := 6.0  ## 打得太高、手舉到底還碰不到時，身體最多站高多少；放低的速度（每秒）
const MEET_STAND_FADE := 30.0
const MEET_FLIP := 0.5  ## 刀尖朝下接要近這麼多才翻過去，翻回來也是
const MEET_SETTLED := 0.2  ## 架好這麼久才翻，剛按下去時人還沒蹲低，看起來每一下都偏低
const MEET_UPRIGHT := -1.05  ## 平常刀立著接，往前斜一點
const GUARD_SLACK := 1.0
const REAR_HAND_FOLD := 0.12  ## 揮得快時肩膀往前轉，柄尾還是可能貼到後肩一兩格：手肘折緊也不放開
const REAR_HAND_ROOM := 0.32  ## 雙手刀：柄尾離後肩至少是手臂長的幾倍
const MEET_CLEAR := 10.0  ## 架著的時候，對方武器的尖端停在肩膀前面這麼遠
## 另一隻手扣住握刀的手腕：從手腕往手肘幾成的地方。
const BRACE_AT := 0.12
## 連段打完收腳：前腳先收、後腳再跟上，各走幾秒、後腳晚幾秒、抬多高（骨架像素）。
const FEET_HOME := Vector2(0.13, 0.1)
const FEET_HOME_LIFT := 2.6
## 雙手招式時後手握在離後肩「手臂全長的這個比例」的桿上（手肘自然彎著）。
const SECOND_HAND_BEND := 0.72
## 用武器擋時，沿子彈來的方向往回找多長的彈道。
const GUARD_PATH := 48.0
## 後手的握點離後肩至少「手臂全長的這個比例」：再近手肘就折到底，關節的網格會變得太窄。
const SECOND_HAND_NEAREST := 0.5
## 拿東西時收起了武器外觀，放下後要放回。
const FirearmMechanism := preload("res://game/rig/firearm_mechanism.gd")

var _combat_hold := 0.0
var _arriving := false
var _ready_weapon := "-"
var _threat_check := 0.0
var _threatened := false
var _weapon_visual_id := ""
var _weapon_swapped := false
var _check_left := 0.0
var _weapon_visual_mods := 0
var _weapon_worn: Array[StringName] = []
## 槍上的燈有子彈才亮（weapons.json 的 glow_when_loaded）。
var _lamp_shows_ammo := false
var _weapon_mechanism: FirearmMechanism

var _carry_hid_weapon := false
const SHOULDER_STEP := 1.1   ## 扛她的人走兩步的時間
var _shoulder_sway := 0.0
var _on_shoulder := false
var _lifted := false   ## 這一格剛被扛上肩
## 近戰武器平時的發光亮度、出招瞬間的亮度（有上限，HDR 泛光下不過曝）。
const MELEE_GLOW := 1.3
const MELEE_GLOW_SWING := 2.0

var player: Player
var rig: CharacterRig

var _input := RigInput.new()
var _time := 0.0
var _drew_effects := false
## 進行中的揮砍軌跡：{age, trail（資料）, facing}；最多同時兩條，亮度有上限，不走粒子預算。
var _trails: Array[Dictionary] = []
var _thrust_trail_points := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _edge_inner := PackedVector2Array()
var _edge_grip := PackedVector2Array()
var _edge_outer := PackedVector2Array()
var _edge_age := PackedFloat32Array()
var _edge_head := 0
var _edge_count := 0
## 最新一筆是哪個物理影格記的：就是這一格時，前緣只畫到畫面上刀刃所在的地方。
var _edge_tick := -1
var _edge_trail: Dictionary = {}
## 熱刃留在空氣裡的熱（NE-597）：兩道輪流用，下一刀不會把上一道切掉。
var _wakes: Array[HeatWake] = []
var _wake := 0
var _wake_open := false
## 出手前一格刀在哪：握把與刃的方向。
var _wake_from := Transform2D.IDENTITY
var _edge_quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _edge_colors := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
## 手上的近戰武器（握在拳頭裡、有自己的重量）。
var _melee_held: MeleeHeld
## 近戰武器的刃光（真的光源）。
var _blade_light: BladeLight
## 近戰武器拿在手上的待機聲。
var _melee_hum: MeleeHum
## 槍管的熱度：停火後槍口飄煙。
var _heat := MuzzleHeat.new()
var _fx: TelegraphFx
var _parry_flash := 0.0
var _guard_break_pose_left := 0.0
var _guard_break_pose_weight := 0.0
var _parry_pose_left := 0.0
var _absorption_pose_left := 0.0
var _block_flash := 0.0
var _squash := Vector2.ONE
var _ghost_timer := 0.0
var _ghost_pool: DashSilhouettePool
## 重生淡入剩餘秒數（0＝沒有在重生）。
var _materialize_left := 0.0
const SECOND_ARM: Array[StringName] = [&"arm_back_upper", &"arm_back_lower", &"hand_back"]
## 後手放開桿子時過渡到垂手的速度（每秒）。
const SECOND_RELEASE_SPEED := 10.0
var _second_pose := PackedFloat32Array([0.0, 0.0, 0.0])
var _second_hold := 0.0
## 頭的零件與平常的圖層：手舉過頭時手臂要在頭後面，不擋臉（NE-653）。
var _head: Node2D
var _head_layer := 0
## 上一格還架著武器；_guard_link 是從架勢直接出的那一招，一律從現在的位置接過去，不先回持武姿勢。
var _guarded := false
var _guard_clock := 0.0
var _guard_breath := 0.0
var _guard_effort := 0.0
## 刀身去接對方武器的程度（0～1），以及握把（相對肩膀，骨架座標）與刀身要在的地方。
var _met := 0.0
var _turned_back := false
var _met_rise := 0.0
var _met_grip := Vector2.ZERO
var _met_blade := 0.0
var _skid_x := NAN
var _ram_vented := false
var _guard_link: Dictionary = {}
var _second_held_now := false
var _feet_lift := Vector2.ZERO
var _feet_attack: Dictionary = {}
var _feet_facing := 1
var _feet_start_x := 0.0
var _feet_home := -1.0  # 收腳走了幾秒；負的＝沒有在收
var _feet_home_from := Vector2.ZERO
var _flow := MeleeFlow.new()
var _feet_carry := Vector2.ZERO
var _feet_now := Vector2.ZERO
var _phone_t := -1.0  # 撥號動作已經過的秒數；負值＝不在撥號
var _phone_weapon := ""
var _interacting := false
## Only cinematic presentation boundaries retire secondary motion; passive bubbles/radio do not.
var _secondary_scene: StringName = &""
var _interaction_input := RigInput.new()
var _prior_process_mode: ProcessMode
var interaction_action: WorldPropAction
## 格擋動畫的混合獨立於防禦判定。
const GUARD_RAISE_TIME := 0.10
const GUARD_RETURN_TIME := 0.14
var _guard_arm_weight := 0.0
var _shield: GuardPresenter = preload("res://game/fx/forearm_guard.gd").new()


func _enter_tree() -> void:
	Story.scene_started.connect(_secondary_started)
	Story.scene_finished.connect(_secondary_finished)
	Story.presentation_cancelled.connect(_secondary_cancelled)
	Story.presentation_reset.connect(_secondary_presentation_reset)
	Story.replay_finished.connect(_secondary_replay_finished)


func _reset_secondary_motion() -> void:
	if rig != null and rig.animator is HumanoidAnimator:
		(rig.animator as HumanoidAnimator).reset_springs()


func _secondary_started(id: StringName, mode: StringName) -> void:
	if mode in [Story.MODE_CINEMATIC, Story.MODE_ANIMATED]:
		_secondary_scene = id
		_reset_secondary_motion()


func _secondary_finished(id: StringName) -> void:
	if not _secondary_scene.is_empty() and id == _secondary_scene:
		_secondary_scene = &""
		_reset_secondary_motion()


func _secondary_cancelled(id: StringName, _context: Dictionary, _reason: StringName, _request: int) -> void:
	_secondary_finished(id)


func _secondary_presentation_reset(_reason: StringName) -> void:
	_secondary_finished(_secondary_scene)


## 刀上的光與她投在牆上的影子還剩幾成（Player.set_light_share）。
func set_light_share(share: float) -> void:
	_blade_light.share = share
	if share > 0.0:
		visibility_layer |= WallShadows.CASTER_LAYER
	else:
		visibility_layer &= ~WallShadows.CASTER_LAYER


func _secondary_replay_finished(_id: StringName) -> void:
	_reset_secondary_motion()


func _ready() -> void:
	LightKit.mark_emissive(self)
	rig = CharacterRig.new()
	rig.name = "Rig"
	add_child(rig)
	if not rig.setup(SKIN_ID):
		push_error("[PlayerVisual] 主角骨架載入失敗，請確認 art/characters/%s。" % SKIN_ID)
	rig.animator.readiness.cue.connect(func(sound: StringName) -> void: Sfx.play(sound, READY_VOLUME))
	rig.enable_turn()
	if rig.weapon_root() != null:
		_weapon_mechanism = FirearmMechanism.new()
		_weapon_mechanism.setup(rig.weapon_root(), rig._weapon_sprite.material)
	# 骨架畫在本節點的疊加特效之下。
	rig.show_behind_parent = true
	# 近戰武器排在骨架裡：比前手早畫、和前手同一層，所以在手臂前面、握拳的手指後面。
	_melee_held = MeleeHeld.new()
	_melee_held.name = "MeleeHeld"
	_melee_held.setup(self)
	var front_hand := rig.find_children("hand_front", "Sprite2D", true, false)
	_melee_held.layer = (front_hand[0] as CanvasItem).z_index if not front_hand.is_empty() else 10
	var head := rig.find_children("head", "Sprite2D", true, false)
	_head = head[0] if not head.is_empty() else null
	_head_layer = _head.z_index if _head != null else 0
	rig.add_child(_melee_held)
	rig.move_child(_melee_held, 0)
	for i in 2:
		_wakes.append(HeatWake.new())
		add_child(_wakes[i])
	_blade_light = BladeLight.new()
	_blade_light.name = "BladeLight"
	add_child(_blade_light)
	_melee_hum = MeleeHum.new()
	_melee_hum.name = "MeleeHum"
	add_child(_melee_hum)
	# Attach a world-space sibling after the parent finishes spawning children.
	_attach_ghost_pool.call_deferred()


func _attach_ghost_pool() -> void:
	if is_instance_valid(_ghost_pool) or not is_inside_tree() or not is_instance_valid(player) or not is_instance_valid(player.get_parent()):
		return
	_ghost_pool = DashSilhouettePool.new()
	_ghost_pool.name = "DashSilhouettes"
	player.get_parent().add_child(_ghost_pool)


func _exit_tree() -> void:
	clear_interaction_action()
	Story.scene_started.disconnect(_secondary_started)
	Story.scene_finished.disconnect(_secondary_finished)
	Story.presentation_cancelled.disconnect(_secondary_cancelled)
	Story.presentation_reset.disconnect(_secondary_presentation_reset)
	Story.replay_finished.disconnect(_secondary_replay_finished)
	_secondary_scene = &""
	if is_instance_valid(_ghost_pool):
		_ghost_pool.clear()
		_ghost_pool.queue_free()
	_ghost_pool = null


## 身體中心離腳底的高度（近戰揮砍弧與終結技光環繞著它畫）：肩膀高度的約六成（原本 35 → 22）。
func body_center_height() -> float:
	return shoulder_height(false, 35.0) * 0.62


## 持槍基準點（肩膀）離腳底的高度：直接由骨架量出，蹲下時扣掉骨盆下沉量。骨架載入失敗時回傳 fallback。
func shoulder_height(crouching: bool, fallback: float) -> float:
	if rig == null or not rig.is_valid():
		return fallback
	var height := rig.anchor_height()
	if crouching:
		height -= (rig.animator.current_hip_drop() if rig.animator != null and bool(rig.animator._motion.get("grounding", false)) else HumanoidAnimator.CROUCH_DROP) * rig.body_scale()
	return height


func set_weapon_visual(visual_id: String) -> void:
	if rig == null:
		return
	var display_id := "" if _interacting else visual_id
	var mods := WeaponTuning.visual_parts(player.loadout.active_weapon()) if player != null else 0
	var worn := GunArt.worn(player.loadout.active_weapon()) if player != null else [] as Array[StringName]
	if display_id == _weapon_visual_id and mods == _weapon_visual_mods and worn == _weapon_worn:
		return
	var refit := display_id == _weapon_visual_id and mods == _weapon_visual_mods and not display_id.is_empty()
	var before := _weapon_worn
	_weapon_visual_id = display_id
	_weapon_visual_mods = mods
	_weapon_worn = worn
	if not refit:
		_weapon_swapped = true
		if _weapon_mechanism != null:
			_weapon_mechanism.finish_refit()
	rig.set_weapon(display_id)
	var gun := GunArt.dressed(display_id, worn) if _weapon_mechanism != null and not display_id.is_empty() else {}
	_lamp_shows_ammo = bool(gun.get("glow_when_loaded", false))
	if not gun.is_empty():
		rig._weapon_def = gun
		rig._weapon_sprite.texture = gun["body"]
		if refit:
			_weapon_mechanism.refit(gun, before, worn, rig._weapon_sprite)
		else:
			_weapon_mechanism.present_pump(gun, rig._weapon_sprite)
	elif _weapon_mechanism != null:
		var grip := RigLibrary.vec2(rig.weapon_def().get("grip"))
		var mechanism := _weapon_mechanism.present(display_id, grip, rig.weapon_scale(), mods, RigLibrary.vec2(rig.weapon_def().get("foregrip")))
		if not mechanism.is_empty():
			rig._weapon_sprite.texture = mechanism["body"]
			rig._weapon_glow.texture = mechanism["glow"]
			rig._weapon_glow.visible = rig._weapon_glow.texture != null


## 拿到新武器時的短檢查動作（NE-433）。
func play_weapon_check() -> void:
	_check_left = CHECK_TIME


func is_checking_weapon() -> bool:
	return _check_left > 0.0


## 世界暫停後只推進空手呈現，讓跑步／蹲姿平順回到既有站姿；不推進玩家狀態機。
func set_interacting(value: bool) -> void:
	if _interacting == value:
		return
	_interacting = value
	_reset_secondary_motion()
	if value:
		_prior_process_mode = process_mode
		process_mode = Node.PROCESS_MODE_ALWAYS
		_interaction_input = RigInput.new()
		_interaction_input.facing = player.facing
		_interaction_input.aim_dir = Vector2(player.facing, 0)
		_interaction_input.on_floor = player.is_on_floor()
		# 手上若是搬運物件，保留當下雙手支撐；不能收槍時把箱子懸在空中。
		if player.carry != null and player.carry.is_holding():
			_interaction_input.action = player.carry.pose()
			_interaction_input.action_t = player.carry.pose_progress()
			# 抱著東西讀：身體沿用原本的持武器姿勢，不然胸口當格歸位，手會離開箱子。
			_interaction_input.ready_profile = _input.ready_profile
			_interaction_input.ready_seed = _input.ready_seed
			_interaction_input.relaxed = _input.relaxed
			_interaction_input.ready_yields = _input.ready_yields
		set_weapon_visual("")
		# 第一格就收起握持物與武器光，不能等暫停中的一般處理。
		_melee_held.update(0.0, PackedFloat32Array())
		_blade_light.hide()
		clear_dash_silhouettes()
		rig.animate(0.0, _interaction_input)
	else:
		clear_interaction_action()
		process_mode = _prior_process_mode
		_blade_light.show()
		set_weapon_visual("" if player.is_dead() or _carry_hid_weapon else player.visual_id_of_active_weapon())
		if not player.is_dead():
			_physics_process(0.0)
	queue_redraw()


func clear_interaction_action() -> void:
	if interaction_action != null:
		interaction_action.close()
		interaction_action = null


## 槍口世界座標（骨架無效時退回角色前方）。
func muzzle_global() -> Vector2:
	if rig != null and rig.is_valid():
		return rig.muzzle_global()
	return player.aim_origin() + player.aim_dir * 12.0


## Sample the barrel after the current aim, before the shot applies recoil.
## 手上這把是一發一發裝的（能換零件的泵動槍）。
func loads_shells() -> bool:
	return _weapon_mechanism != null and _weapon_mechanism.loads_shells()


## 換彈時槍放低了多少（0～1）。
func reload_dip() -> float:
	var progress := player.loadout.reload_progress()
	var shells := loads_shells()
	return smoothstep(0.0, SHELL_LOWER_END if shells else RELOAD_LOWER_END, progress) * (1.0 - smoothstep(SHELL_RAISE_START if shells else RELOAD_RAISE_START, 1.0, progress))


func firing_muzzle() -> Vector2:
	if rig != null and rig.is_valid() and not rig.weapon_def().is_empty() and player.aim_dir.is_finite() and not player.is_reloading():
		var stowed := rig.animator.readiness.calm > 0.0 or _input.gun_lower > 0.0
		_sync_aim_pose(player.aim_dir)
		# Publish the aimed muzzle before the first shot after releasing guard.
		_input.gun_lower = 0.0
		_input.guard_firearm_weight = 0.0
		_combat_hold = COMBAT_HOLD
		rig.animator.readiness.snap_ready()
		if not player.melee.is_active():
			# 近戰接開槍（NE-237）：招式姿勢還在淡出時手臂不歸瞄準管，第一發會打在沒舉起來的槍上。
			rig.animator.drop_action()
		rig.refresh_weapon_aim(_input)
		if stowed:  # 槍這一格才舉起來：不從收著的位置內插過來，不然第一格只看得到火和煙、看不到槍（NE-699）
			rig.reset_physics_interpolation()
			player.gun_raised()
	return muzzle_global()


## 外套穿著還是掛起來了（LevelData.jacket_off_flag）。
func wear_jacket(worn: bool) -> void:
	if rig != null:
		rig.wear_outer_layer(worn)


## 還沒換電池、不能滑步的時候，鞋底不亮（NE-637）。
func light_soles(lit: bool) -> void:
	if rig != null:
		rig.set_soles_lit(lit)


func on_health_changed(ratio: float, decreased: bool) -> void:
	if rig != null:
		rig.wear_by_health(ratio, decreased)


## 揮砍軌跡開始。direction 是揮擊朝向（跟著準星的近戰武器會偏離水平）；零向量＝朝面向水平。
func notify_melee_swing(trail: Dictionary, swing_facing: int, direction := Vector2.ZERO) -> void:
	if trail.is_empty():
		return
	# 鞭類武器的鞭身自己會甩（NE-276），不再疊一條畫出來的波浪軌跡。
	if str(trail.get("style", "arc")) == "lash" and _melee_held != null and _melee_held.whip() != null and _melee_held.whip().is_laid():
		return
	if shows_melee_weapon():
		# 拿著近戰武器：拖尾跟著真的刃走（_record_edge），這裡只記下這一揮的外觀。
		_edge_trail = trail
		return
	if _trails.size() >= MeleeData.MAX_TRAILS:
		_trails.remove_at(0)
	var base := direction.angle() if direction != Vector2.ZERO else (0.0 if swing_facing > 0 else PI)
	# 起始就畫出一小段：命中頓幀會凍住玩家，凍結的那一刻軌跡要已經看得到，不能等解凍才開始揮。
	_trails.append({"age": float(trail.get("life", 0.1)) * TRAIL_HEAD_START, "trail": trail, "facing": swing_facing, "base": base})
	queue_redraw()  # 命中頓幀會馬上凍住這個節點的處理，所以這一影格就要重畫
	if str(trail.get("style", "arc")) == "arc":
		_show_slash(_trails.back())
		_combat_fx().show_now()


## 正在揮的那把武器現在在哪：[看得到的刃尖, 柄尾]（世界座標）；沒在揮就是空的。電往刀上跳用。
func swinging_blade() -> PackedVector2Array:
	if _melee_held == null or not player.melee.is_swinging():
		return PackedVector2Array()
	return PackedVector2Array([_melee_held.drawn_tip(), _melee_held.guard_from()])


## 刀打到東西（NE-597）：grip 是命中材質的 melee 設定。硬的把刀彈回來，軟的咬住刀、拖一下才劃過去。
func notify_melee_struck(grip: Dictionary) -> void:
	if _input.melee_flow:
		_flow.strike(float(grip.get("kick", 0.0)), float(grip.get("drag", 0.05)))


## 腳步聲是否跟著骨架的落腳事件走（兩腳正在跑步落腳）；false 時（蹲著、骨架無效…）由玩家腳本依距離計步。
func is_stepping() -> bool:
	return rig != null and rig.is_valid() and rig.animator != null and rig.animator.is_stepping()


## 領走自上次呼叫以來的落腳次數（每隻腳著地一次）；骨架無效時回傳 0。
func consume_footfalls() -> int:
	return rig.animator.consume_footfalls() if rig != null and rig.is_valid() and rig.animator != null else 0


## 開了一槍：身體吃後座、槍口上揚、槍管變熱。look 是開槍的樣子（GunFx.look_for）。
func notify_fired(look: Dictionary) -> void:
	_input.recoil = float(look.get("kick", 1.0))
	_input.recoil_rise = float(look.get("rise", 0.0))
	_input.recoil_strain = float(look.get("strain", 0.0))
	_heat.add(float(look.get("heat", 0.0)))
	if _weapon_mechanism != null:
		_weapon_mechanism.fired()


func notify_jump() -> void:
	_squash = _soft_squash(Vector2(0.82, 1.18))
	_input.jumped = true


func notify_land(impact: float) -> void:
	var amount := lerpf(0.08, 0.22, impact)
	_squash = _soft_squash(Vector2(1.0 + amount, 1.0 - amount))
	_input.landed = maxf(impact, 0.01)


## 把擠壓縮放縮小到 SQUASH_SCALE（1,1 是不變形）。
func _soft_squash(full: Vector2) -> Vector2:
	return Vector2.ONE + (full - Vector2.ONE) * SQUASH_SCALE


func notify_parry(at := Vector2.INF, incoming := Vector2.ZERO) -> void:
	_parry_flash = PARRY_FLASH_TIME
	player.melee.guard.counter(player.melee.guard_move().get("snag", {}) if is_instance_valid(player.whip_catch.snagged) else player.melee.guard_move().get("slip", {}) if player.slip.is_active() else {})
	_parry_pose_left = PARRY_FLASH_TIME
	_absorption_pose_left = 0.0
	if not player.slip.is_active():  # 光掛在她身上，人滑走了會跟著飄
		_notify_guard_impact(at, incoming)


func notify_guard_break() -> void:
	_guard_break_pose_left = GUARD_BREAK_POSE_TIME
	_guard_break_pose_weight = 0.0 if guards_with_weapon() else maxf(_guard_arm_weight, 0.30)
	_parry_flash = 0.0
	_parry_pose_left = 0.0
	_absorption_pose_left = 0.0


func notify_block(at := Vector2.INF, incoming := Vector2.ZERO) -> void:
	_block_flash = BLOCK_FLASH_TIME
	player.melee.guard.struck()
	_guard_effort = 1.0
	# Successive hits blend back from the current compression instead of resetting it.
	_absorption_pose_left = GUARD_ABSORPTION_TIME * (1.0 - 0.18 * _input.shield_absorption)
	_notify_guard_impact(at, incoming)


func _notify_guard_impact(at: Vector2, incoming: Vector2) -> void:
	if at.is_finite() and incoming.is_finite() and incoming.length_squared() > 0.0001:
		_shield.notify_impact(incoming, to_local(at))
	else:
		# Tools that stage a flash can still use the default directional cue.
		var approach := at - (player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5)) if at.is_finite() and player != null else _shield.direction
		_shield.notify_impact(approach)


func notify_dash() -> void:
	_squash = _soft_squash(Vector2(1.2, 0.86))
	_input.dash_started = true


## Death is synchronous; hitstop/modal pause may prevent the next process tick.
## Retire all world-space samples before death FX or outward callbacks run.
func clear_dash_silhouettes() -> void:
	_ghost_timer = 0.0
	if is_instance_valid(_ghost_pool):
		_ghost_pool.clear()


## 重生：身體從光裡淡入（配合 PlayerFx.respawn 的光環與餘燼）。
func begin_materialize() -> void:
	_reset_secondary_motion()
	_guard_break_pose_left = 0.0
	_parry_flash = 0.0
	_parry_pose_left = 0.0
	_absorption_pose_left = 0.0
	_materialize_left = MATERIALIZE_TIME


## 開始撥號：先收起手上的武器（空手），動作進行到拿起話筒時換成話筒。progress 不是 0 時從動作中途開始 (沿電話線走出來，NE-646)。
func begin_phone(progress := 0.0) -> void:
	_phone_t = progress * Player.PHONE_DURATION
	_phone_weapon = ""
	set_weapon_visual("")


## 一出現就已經拿著話筒：揭開畫面時遊戲還停著，不先擺好會看到她空手站著一瞬間才舉起手。
func settle_phone() -> void:
	var from := _phone_t
	var step := 1.0 / float(Engine.physics_ticks_per_second)
	for i in PHONE_SETTLE_TICKS:
		_phone_t = from - step
		_physics_process(step)


## 撥號結束：放回原本的武器。
func end_phone(weapon_visual_id: String) -> void:
	_phone_t = -1.0
	_input.action = &""
	_input.action_t = 0.0
	set_weapon_visual(weapon_visual_id)


## 撥號動作的進度 0~1（不在撥號時回傳 -1）。
func phone_progress() -> float:
	return clampf(_phone_t / Player.PHONE_DURATION, 0.0, 1.0) if _phone_t >= 0.0 else -1.0


func _update_phone(delta: float) -> void:
	if _phone_t < 0.0:
		return
	_phone_t += delta
	var progress := clampf(_phone_t / Player.PHONE_DURATION, 0.0, 1.0)
	_input.action = PHONE_ACTION
	_input.action_t = progress
	var want := HANDSET_VISUAL if progress >= HANDSET_IN and progress < HANDSET_OUT else ""
	if want != _phone_weapon:
		_phone_weapon = want
		set_weapon_visual(want)


## 近戰武器揮擊時播放對應的揮砍動作（資料的 pose → art/rigs/action_poses.json 的 rin.melee_<pose>）；撥號中不覆蓋。
func _update_melee_pose(delta: float) -> void:
	_lifted = false
	if _phone_t >= 0.0:
		return
	_lifted = player.shouldered != 0 and not _on_shoulder
	_on_shoulder = player.shouldered != 0
	if _on_shoulder:
		var hangs := player.shoulder_draw <= 0.0
		if _lifted and hangs and rig.animator is HumanoidAnimator:   # 一上肩就已經垂好，不是平的再慢慢掉下來
			(rig.animator as HumanoidAnimator).snap_to_action()
		if hangs != _carry_hid_weapon:
			_carry_hid_weapon = hangs
			set_weapon_visual("" if hangs else player.visual_id_of_active_weapon())
		if hangs:   # 手和頭髮跟著他的步子晃
			_shoulder_sway = fposmod(_shoulder_sway + delta / SHOULDER_STEP, 1.0)
			_input.action = &"rin.shouldered_hang"
			_input.action_t = _shoulder_sway
		else:
			_input.action = &"rin.shouldered_up" if player.facing == player.shouldered else &"rin.shouldered_back"
			_input.action_t = 1.0
		return
	if player.being_lowered:   # 手扶著他，腿垂著，腳尖先碰地
		_input.action = &"rin.set_down"
		_input.action_t = 1.0
		return
	if player.hanging:
		_input.action = &"rin.arm_hang"
		_input.action_t = fposmod(Engine.get_physics_frames() / 60.0 / HANG_SECONDS, 1.0)
		return
	if _update_carry_pose():
		return
	player.melee.guard.tick(delta, player.is_blocking and shows_melee_weapon(), player.melee.is_active() or _input.staggered or _input.dead, player.melee.guard_move())
	_turn_to_his_back()
	if player.melee.guard.is_shown():
		_flow.pick_guard(player.melee.guard, _input.melee_path_w)
		_guard_link = {}
		_guarded = true
		_input.melee_flow = true
		_input.action = StringName(MELEE_ACTION_PREFIX + str(_flow.move["pose"]))
		_input.action_t = _flow.progress
		_input.melee_pull = _flow.pull
		return
	var pose := player.melee_pose() if player.holds_melee_weapon() else ""
	if _guarded:
		_guard_link = player.melee.attack if player.melee.is_active() else {}
		_guarded = false
	if pose.is_empty():
		_input.action = &""
		_input.melee_flow = false
		_input.melee_pull = 0.0
		_flow.pick(player.melee, 0.0)
		return
	_input.melee_flow = player.melee.set_in_use.flows() or (not _guard_link.is_empty() and is_same(_guard_link, player.melee.attack))
	if _input.melee_flow:
		_flow.pick(player.melee, _input.melee_path_w)
		_input.action = StringName(MELEE_ACTION_PREFIX + str(_flow.move["pose"]))
		_input.action_t = _flow.progress
		_input.melee_pull = _flow.pull
		return
	_input.action = StringName(MELEE_ACTION_PREFIX + pose)
	_input.action_t = player.melee_pose_progress()


## 雙手招式時後手要握的桿上那一點（世界座標）；搆得到的範圍和骨架的判斷一致（HumanoidAnimator.place_second_hand）。
func second_grip(shoulder: Vector2) -> Vector2:
	var reach := second_hand_reach()
	# A move may author which side of the front hand the rear hand occupies.
	# The two shaft intervals are disconnected; nearest-distance selection cannot slide between them.
	var shaft_side := MeleeMove.shaft_side(player.melee.attack, player.melee_pose_progress()) if player.melee.is_active() else MeleeMove.shaft_side(player.melee.guard.move)
	var apart := MeleeMove.apart(player.melee.guard.move) if player.melee.guard.is_shown() else 0.0
	if apart != 0.0:
		var spread := _melee_held.second_grip_at(apart)
		if shoulder.distance_to(spread) <= reach * HumanoidAnimator.SECOND_HAND_REACH and shoulder.distance_to(spread) >= reach * HumanoidAnimator.SECOND_HAND_MIN:
			return spread
	# 上一格握著的那一點只要手還搆得到就不換（NE-489）：搆不到才沿桿滑，手不會無故在桿上跳。
	var kept := _melee_held.remembered_second_grip(shaft_side)
	if kept.is_finite():
		var kept_distance := shoulder.distance_to(kept)
		if kept_distance >= reach * HumanoidAnimator.SECOND_HAND_MIN and kept_distance <= reach * HumanoidAnimator.SECOND_HAND_REACH:
			return kept
	var grip := _melee_held.second_grip_near(shoulder, reach * SECOND_HAND_BEND, reach * SECOND_HAND_NEAREST, reach * 0.9, shaft_side)
	var distance := shoulder.distance_to(grip)
	if distance < reach * HumanoidAnimator.SECOND_HAND_MIN or distance > reach * HumanoidAnimator.SECOND_HAND_REACH:
		# 舒服的範圍裡沒有點（桿子正好穿過肩膀附近）：退一步，在手臂真的搆得到的範圍裡挑，手肘彎多一點也不要放開。
		grip = _melee_held.second_grip_near(shoulder, reach * SECOND_HAND_BEND, reach * (HumanoidAnimator.SECOND_HAND_MIN + 0.02), reach * (HumanoidAnimator.SECOND_HAND_REACH - 0.02), shaft_side)
	return grip


## 後手（遠側手臂）從肩膀到掌心的全長（世界像素）。
func second_hand_reach() -> float:
	if rig == null or not rig.has_bone(&"arm_back_lower") or not rig.has_bone(&"hand_back"):
		return 0.0
	return (rig.rest(&"arm_back_lower").length() + rig.rest(&"hand_back").length()) * absf(rig.global_transform.get_scale().x)


## 近戰招式的武器路徑與身體動作（NE-277）：路徑的權重在進出招式時漸變（約 0.05 秒），收招後放回原本的拿法。
func _update_melee_path(delta: float) -> PackedFloat32Array:
	var path := PackedFloat32Array()
	if player.holds_melee_weapon() and _phone_t < 0.0 and _input.action != &"":
		if _input.melee_flow:
			path = _flow.path(player.melee, delta)
		else:
			path = player.melee.path_now()
			_flow.watch(path, delta)
		if player.melee.guard.is_shown():
			path[0] += _guard_pitch() * float(player.melee.guard.move.get("aim", 0.0))
			_meet_blow(path, delta, player.melee.guard.move.get("meet", []))
		else:
			_meet_blow(path, delta, _slide_along())
	_input.melee_clip_weight = -1.0
	if path.is_empty():
		if _input.melee_ready.is_finite() and _input.melee_path_w > 0.0:
			# 招式被打斷（受傷、跳、換武器）：招式路徑與姿勢片段用同一個權重一起淡出（約 0.12 秒），
			# 不然兩層各自淡出，前臂會先被拉到片段的待機角度再跳回手臂 IK（NE-488）。
			_input.melee_path_w = move_toward(_input.melee_path_w, 0.0, delta * MELEE_RELEASE_BLEND)
			_input.melee_clip_weight = _input.melee_path_w
		else:
			_input.melee_path_w = move_toward(_input.melee_path_w, 0.0, delta * MELEE_PATH_BLEND)
	else:
		var held := _input.melee_path_w
		_input.melee_path_w = 1.0
		if _input.melee_ready.is_finite():
			var progress := _input.action_t if _input.melee_flow else player.melee_pose_progress()
			# 招式路徑的起點與終點就是持武姿勢（NE-488），只在最前與最後一小段淡入淡出：前搖的預備要看得到，不能被淡入吃掉。
			var opened := 1.0 if _input.melee_flow and _flow.is_linked() else smoothstep(0.0, MELEE_PATH_IN, progress)
			_input.melee_path_w = opened * (1.0 - smoothstep(MELEE_PATH_OUT, 1.0, progress))
			if _input.melee_flow:
				_input.melee_path_w = maxf(_input.melee_path_w, held - delta * MELEE_FLOW_RELEASE)
			_input.melee_clip_weight = _input.melee_path_w
	if path.is_empty() or not _input.melee_flow:  # 招式沒了（或被打斷）：刀轉回正握
		_flow.hand_turn = move_toward(_flow.hand_turn, 0.0, delta * PI * MELEE_RELEASE_BLEND)
	_input.melee_hand_turn = _flow.hand_turn
	if not path.is_empty():
		_keep_rear_hand(path)
		_input.melee_path_angle = path[0]
		_input.melee_path_reach = path[1]
		_melee_held.turn = _flow.weapon_turn if _input.melee_flow else 0.0
		# 手握著的角度照畫面上看到的：武器比胸口多轉了半圈，拳頭也要翻過去。
		var flat := path[0] + path[2]
		_input.melee_path_weapon = flat if _melee_held.turn == 0.0 else Vector2(cos(flat) * cos(_melee_held.turn), sin(flat)).angle()
	_input.melee_body = player.melee.body_now() if player.holds_melee_weapon() and _input.action != &"" else Vector3.ZERO
	if player.melee.guard.is_shown():
		_input.melee_body = _guard_strain(delta)
	return path


## 雙手刀的柄尾經過後肩旁邊時，後手肘折不進去會放開：整把往前讓一點，左手一路扶著上去。握點會滑的長柄自己會讓，不用這個。
func _keep_rear_hand(path: PackedFloat32Array) -> void:
	var along := _melee_held.fixed_second() / absf(rig.global_transform.get_scale().x)
	if along == 0.0 or _second_hand_hold() < 1.0 or not rig.has_bone(&"arm_back_upper"):
		return
	var hand := Vector2.from_angle(path[0]) * path[1]
	var from := rig.animator.bone_pos(&"arm_back_upper") - rig.animator.bone_pos(&"arm_front_upper")
	var rear := hand + Vector2.from_angle(path[0] + path[2]) * along - from
	var room := (rig.rest(&"arm_back_lower").length() + rig.rest(&"hand_back").length()) * REAR_HAND_ROOM
	if rear.length() >= room:
		return
	var blade := path[0] + path[2]
	hand.x += sqrt(room * room - rear.y * rear.y) - rear.x
	path[0] = hand.angle()
	path[1] = hand.length()
	path[2] = wrapf(blade - path[0], -PI, PI)


## 用刀身去接打過來的武器（NE-654）：刀橫在它來的方向上，碰在刀身中段，高低跟著變；手搆不到的部分就照原本的架勢。
func _meet_blow(path: PackedFloat32Array, delta: float, meet: Array) -> void:
	if meet.is_empty():
		_met = 0.0
		return
	var guard := player.melee.guard
	var line := PackedVector2Array()
	if guard.part != MeleeGuard.Part.LOWER and not (guard.part == MeleeGuard.Part.COUNTER and guard.progress > MEET_UNTIL):
		line = _blow_coming()
	var near := 0.0
	if not line.is_empty():
		var shoulder := rig.animator.bone_pos(&"arm_front_upper")
		var hand := rig.to_local(line[0]) - shoulder
		var tip := rig.to_local(line[1]) - shoulder
		var along := clampf(inverse_lerp(hand.x, tip.x, MEET_AHEAD), MEET_SPAN.x, MEET_SPAN.y) if absf(tip.x - hand.x) > 0.5 else MEET_SPAN.y
		var at := hand.lerp(tip, along)
		near = 1.0 - smoothstep(MEET_NEAR.x, MEET_NEAR.y, at.length())
		var across := (tip - hand).angle() + PI * 0.5
		if cos(across - MEET_UPRIGHT) < 0.0:
			across += PI
		across = lerp_angle(path[0] + path[2], across, float(meet[1]))
		var length := _melee_held.reach_of_blade() * float(meet[0]) / absf(rig.global_transform.get_scale().x)
		var stance := Vector2.from_angle(path[0]) * path[1]
		if float(meet[1]) >= 1.0 and guard.part != MeleeGuard.Part.COUNTER and player._block_time > MEET_SETTLED:  # 打得低時手不用追下去，刀尖翻朝下接；翻過去要近得夠多才翻，不會來回跳
			var over := at + Vector2.from_angle(across) * length
			var margin := -MEET_FLIP if _met > 0.0 and cos(_met_blade - across) < 0.0 else MEET_FLIP
			var flip := over.distance_to(stance) + margin < (at - Vector2.from_angle(across) * length).distance_to(stance)
			if _met > 0.0 and is_instance_valid(player._held_blow) and player._held_blow.is_blow_held():  # 架住以後就維持那一面，不在他的棍子底下翻刀
				flip = margin < 0.0
			if flip:
				across += PI
		var grip := at - Vector2.from_angle(across) * length
		var follow := 1.0 - exp(-delta * MEET_FOLLOW)
		_met_grip = grip if _met <= 0.0 else _met_grip.lerp(grip, follow)
		_met_blade = across if _met <= 0.0 else lerp_angle(_met_blade, across, follow)
	_met = move_toward(_met, near, delta * MEET_IN)
	if _met <= 0.0:
		return
	var w := smoothstep(0.0, 1.0, _met)
	var usual := Vector2.from_angle(path[0]) * path[1]
	var blade := lerp_angle(path[0] + path[2], _met_blade, w)
	var short := maxf(0.0, MEET_BLADE - _melee_held.reach_of_blade()) / absf(rig.global_transform.get_scale().x)
	var goal := usual.lerp(Vector2(_met_grip.x, clampf(_met_grip.y, usual.y - MEET_RISE.x - short, usual.y + MEET_RISE.y + MEET_LOWER * float(meet[1]))), w)
	var beyond := (goal - goal.limit_length(MEET_REACH.y)).y  # 手舉到底還差多少：膝蓋打直一點，整個人站高去接
	_met_rise = clampf(_met_rise - beyond, 0.0, MEET_STAND) if short > 0.0 else 0.0
	path[0] = goal.angle()
	path[1] = clampf(goal.length(), MEET_REACH.x, MEET_REACH.y)
	path[2] = wrapf(blade - path[0], -PI, PI)


## 反擊撥開他的武器：刀身貼著它，碰到的地方從 meet 的第一個數滑到第二個；沒有在撥就是空的。角度照招式的路徑。
func _slide_along() -> Array:
	var span: Array = player.melee.attack.get("meet", []) if player.melee.is_active() else []
	if span.is_empty() or _input.action_t > MeleeModule.POSE_ACTIVE_FROM:
		return []
	return [lerpf(span[0], span[1], clampf(_input.action_t / MeleeModule.POSE_ACTIVE_FROM / SLIDE_SHARE, 0.0, 1.0)), 0.0]


## 完美格擋滑到他背後（NE-654）：人已經轉了半圈，這一格起真的面向他；腳留在原地，前腳變後腳。
func _turn_to_his_back() -> void:
	var guard := player.melee.guard
	if guard.part != MeleeGuard.Part.COUNTER or not guard.move.has("turn"):
		_turned_back = false
	elif not _turned_back and guard.progress >= float(guard.move["turn"]):
		_turned_back = true
		player.rest_aim(Vector2(-player.facing, 0.0))
		_input.facing = player.facing
		_input.aim_dir = player.aim_dir
		rig.animator.snap_to_action()  # 重心也跟著鏡射過去，慢慢追的話身體會歪一下
		var offset := rig.animator.feet_offset()
		_feet_now = Vector2(-_feet_now.y - offset, -_feet_now.x - offset)


## 正在用刀身接武器的程度：0～1。
func meeting() -> float:
	return _met


## 他的武器離剛好碰到的位置差幾像素：正的是伸得太深、會穿過身體，負的是還搆不到。
func blow_gap(enemy: Enemy, past_face := false) -> float:
	var line := enemy.incoming_weapon()
	if line.is_empty():
		return 0.0
	var front := rig.animator.bone_pos(&"arm_front_upper").x
	if past_face:  # 還在揮的時候會經過臉前面：從比較前面的那個算
		front = maxf(front, rig.animator.bone_pos(&"head").x)
	var deep := MEET_CLEAR - (rig.to_local(line[1]).x - front)
	return deep * absf(rig.global_transform.get_scale().x)


## 他的武器離手上的武器幾像素。
func blow_apart(enemy: Enemy) -> float:
	var line := enemy.incoming_weapon()
	if line.is_empty():
		return 0.0
	var near := Geometry2D.get_closest_points_between_segments(_melee_held.hold().origin, _melee_held.drawn_tip(), line[0], line[1])
	return near[0].distance_to(near[1])


## 面前最近、正要打過來的那一件武器：[手, 尖端]。
func _blow_coming() -> PackedVector2Array:
	var foe := foe_swinging()
	return foe.incoming_weapon() if foe != null else PackedVector2Array()


## 面前最近、正拿武器打過來的人。
func foe_swinging() -> Enemy:
	var best := MEET_RANGE
	var foe: Enemy = null
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying():
			continue
		var gap := (enemy.global_position.x - player.global_position.x) * player.facing
		if gap > 0.0 and gap < best and absf(enemy.global_position.y - player.global_position.y) < MEET_RANGE * 0.5:
			if not enemy.incoming_weapon().is_empty():
				best = gap
				foe = enemy
	return foe


## 架著的時候不是定住的（NE-654）：慢慢呼吸，剛擋下一擊時全身用力在抖，幾下之後穩住。(骨盆前後, 骨盆上下, 胸口轉角)
func _guard_strain(delta: float) -> Vector3:
	var guard := player.melee.guard
	_guard_effort = move_toward(_guard_effort, 0.0, delta * GUARD_EFFORT_FADE)
	_guard_breath = move_toward(_guard_breath, 1.0 if guard.part == MeleeGuard.Part.HOLD else 0.0, delta * GUARD_BREATH_IN)
	_guard_clock += delta
	var breath := sin(_guard_clock * TAU * GUARD_BREATH_RATE) * _guard_breath
	var shake := sin(_guard_clock * TAU * GUARD_SHAKE_RATE) * _guard_effort * _guard_breath
	_met_rise = move_toward(_met_rise, 0.0, delta * MEET_STAND_FADE)
	return Vector3(shake * 0.6, breath * 0.6 - _met_rise, breath * 0.02 + shake * 0.012)


## 後手這一格握在哪裡：握在桿上原本那一點，或扣住握刀的手腕。
func _second_grip_now(usual: Vector2) -> Vector2:
	if player.melee.guard.move.get("brace", false):
		return rig.bone(&"hand_front").global_position.lerp(rig.bone(&"arm_front_lower").global_position, BRACE_AT)
	return usual


## 後手的拳頭朝哪裡（骨架座標）：握著桿子就照桿子，扣著手腕就照前臂。
func _second_angle() -> float:
	if player.melee.guard.move.get("brace", false):
		return rig.to_local(rig.bone(&"arm_front_lower").global_position).angle_to_point(rig.to_local(rig.bone(&"hand_front").global_position))
	return _melee_held.angle()


## 完美格擋時錘頭被活塞推出去幾像素：兩格打到底，停一下，慢慢收回來；開始收的那一刻排氣。
func _guard_ram() -> float:
	var guard := player.melee.guard
	if guard.part != MeleeGuard.Part.COUNTER or not guard.move.has("ram"):
		_ram_vented = false
		return 0.0
	var u := inverse_lerp(MeleeGuard.STRUCK, MeleeGuard.COUNTER, guard.progress)
	if u >= GUARD_RAM_BACK and not _ram_vented:
		_ram_vented = true
		for i in GUARD_STEAM:
			Fx.steam_jet(_melee_held.drawn_tip() + Vector2(player.facing * randf_range(-2.0, 6.0), randf_range(-5.0, 3.0)))
		Sfx.play(&"steam_burst", -12.0, 0.05)
	return float(guard.move["ram"]) * smoothstep(0.0, GUARD_RAM_OUT, u) * (1.0 - smoothstep(GUARD_RAM_BACK, 0.95, u))


## 站定擋著：兩隻腳往前後踩開，被震退時踩死不走路，在地上拖出鞋印；要走動就收回站位照常走。
func _update_guard_feet(delta: float) -> void:
	var guard := player.melee.guard
	var pushed := guard.part == MeleeGuard.Part.STRUCK or guard.part == MeleeGuard.Part.COUNTER
	var walking := not pushed and absf(Input.get_axis(&"move_left", &"move_right")) > 0.1
	_input.melee_stance = not walking
	_feet_attack = {}
	_feet_home = -1.0
	var stance: Array = guard.move["stance"]
	var target := Vector2(stance[0], stance[1]) if not walking and guard.part != MeleeGuard.Part.LOWER else Vector2.ZERO
	if pushed and not _turned_back and guard.move.has("dig"):
		var dig: Array = guard.move["dig"].get("struck" if guard.part == MeleeGuard.Part.STRUCK else "counter", [0, 0])
		var through := inverse_lerp(MeleeGuard.RAISED, MeleeGuard.STRUCK, guard.progress) if guard.part == MeleeGuard.Part.STRUCK else inverse_lerp(MeleeGuard.STRUCK, MeleeGuard.COUNTER, guard.progress)
		if through < DIG_UNTIL:
			target += Vector2(dig[0], dig[1])
	var left := (target - _feet_now).abs()
	_feet_now = _feet_now.move_toward(target, delta * GUARD_STEP_SPEED)
	_feet_lift = Vector2(minf(left.x * 0.5, GUARD_STEP_LIFT), minf(left.y * 0.5, GUARD_STEP_LIFT))
	_input.melee_feet = Vector4(_feet_now.x, _feet_lift.x, _feet_now.y, _feet_lift.y)
	if not pushed:
		_skid_x = NAN
	elif not is_finite(_skid_x):
		_skid_x = player.global_position.x
	elif absf(player.global_position.x - _skid_x) >= PlayerFx.SKID_STEP:
		for foot: StringName in [&"foot_front", &"foot_back"]:
			PlayerFx.skid(Vector2(rig.bone(foot).global_position.x, player.global_position.y), player.global_position.x - _skid_x)
		_skid_x = player.global_position.x


## 近戰踏步（NE-488）：踩地的腳鎖在地面上（身體被前衝帶走時，腳相對身體往後退），招式指定的那隻腳踏出去，
## 收招時兩隻腳一步收回待機站位。連段換下一招時從目前的腳位接著算，被打斷時腳以固定速度回到站位，不跳格。
func _update_melee_feet(delta: float) -> void:
	if player.melee.guard.is_shown() and player.melee.guard.move.has("stance") and player.is_on_floor():
		_update_guard_feet(delta)
		return
	var active := player.holds_melee_weapon() and player.melee.is_active() and _phone_t < 0.0 and player.is_on_floor() and _input.action != &""
	_input.melee_stance = active
	# 接下一招時上一招的腳可能還在走回站位：走到下一招要踏步為止，兩腳的間距才不會越接越怪。
	var walking := active and _feet_home > 0.0 and player.melee_pose_progress() < MeleeMove.first_step(player.melee.attack)
	if _input.melee_flow and active and not walking and MeleeMove.feet_settle(player.melee.attack, player.melee_pose_progress()) <= 0.0:
		_feet_home = 0.0
	elif _feet_home >= 0.0 and player.is_on_floor():
		_walk_feet_home(delta)
		return
	if not active:
		# 被打斷（受傷、跳、換武器）：腳的位移與抬起都慢慢回到站位，不讓抬著的腳一格砸回地面。
		_feet_attack = {}
		_feet_now = _feet_now.move_toward(Vector2.ZERO, delta * MELEE_FEET_RETURN)
		_feet_lift = _feet_lift.move_toward(Vector2.ZERO, delta * MELEE_FEET_RETURN * 0.5)
		_input.melee_feet = Vector4(_feet_now.x, _feet_lift.x, _feet_now.y, _feet_lift.y)
		return
	var attack: Dictionary = player.melee.attack
	if not is_same(attack, _feet_attack):
		_feet_attack = attack
		_feet_start_x = player.global_position.x
		_feet_carry = _feet_now
	if attack.has("slip") and player.facing != _feet_facing:
		# 滑到背後轉過身：腳還踩在原地，前腳變後腳；轉身前踏出去的那一段已經算在裡面。
		var stepped := MeleeMove.feet_at(attack, MeleeModule.POSE_ACTIVE_FROM - 0.001)
		_feet_carry = -Vector2(_feet_now.y, _feet_now.x) - Vector2(stepped.x, stepped.z)
		_feet_start_x = player.global_position.x
	_feet_facing = player.facing
	if player.slip.is_active():
		_feet_start_x = player.global_position.x  # 滑過去的時候兩隻腳貼著地跟著人走
	var progress := player.melee_pose_progress()
	var plan := MeleeMove.feet_at(attack, progress)
	var settle := MeleeMove.feet_settle(attack, progress)
	var to_local := rig.global_transform.affine_inverse()
	var scale_y := maxf(0.001, absf(rig.global_transform.get_scale().y))
	var facing := 1.0 if player.facing >= 0 else -1.0
	var root := to_local.basis_xform(Vector2(player.global_position.x - _feet_start_x, 0.0)).x
	var front := _feet_carry.x + to_local.basis_xform(Vector2(plan.x * facing, 0.0)).x - root
	var back := _feet_carry.y + to_local.basis_xform(Vector2(plan.z * facing, 0.0)).x - root
	# 收回站姿那一步：離站位半個像素以上就抬腳（2～3 像素）。
	var arc := MeleeMove.step_arc(settle)
	var lift_front := plan.y / scale_y + (clampf(absf(front) * 0.5, 2.0, 3.0) if absf(front) > 0.5 else 0.0) * arc
	var lift_back := plan.w / scale_y + (clampf(absf(back) * 0.5, 2.0, 3.0) if absf(back) > 0.5 else 0.0) * arc
	_feet_now = Vector2(clampf(front * (1.0 - settle), -MELEE_FEET_LIMIT, MELEE_FEET_LIMIT), clampf(back * (1.0 - settle), -MELEE_FEET_LIMIT, MELEE_FEET_LIMIT))
	if _input.melee_flow:  # 上一招的腳還沒走回站位就接招：抬著的腳放下來，不一格砸回地面
		lift_front = maxf(lift_front, _feet_lift.x - delta * MELEE_FEET_RETURN)
		lift_back = maxf(lift_back, _feet_lift.y - delta * MELEE_FEET_RETURN)
	_feet_lift = Vector2(lift_front, lift_back)
	_input.melee_feet = Vector4(_feet_now.x, lift_front, _feet_now.y, lift_back)


## 一隻腳踩著、另一隻腳走回站位，不是兩腳一起離地；身體往前滑的時候踩著的腳照樣留在原地。
func _walk_feet_home(delta: float) -> void:
	_feet_attack = {}
	if _feet_home == 0.0:
		_feet_home_from = _feet_now
	_feet_home += delta
	var front := clampf(_feet_home / FEET_HOME.x, 0.0, 1.0)
	var back := clampf((_feet_home - FEET_HOME.y) / FEET_HOME.x, 0.0, 1.0)
	_feet_now = Vector2(lerpf(_feet_home_from.x, 0.0, smoothstep(0.0, 1.0, front)), lerpf(_feet_home_from.y, 0.0, smoothstep(0.0, 1.0, back)))
	_feet_lift = Vector2(MeleeMove.step_arc(front) * minf(1.0, absf(_feet_home_from.x) * 0.25), MeleeMove.step_arc(back) * minf(1.0, absf(_feet_home_from.y) * 0.25)) * FEET_HOME_LIFT
	_input.melee_feet = Vector4(_feet_now.x, _feet_lift.x, _feet_now.y, _feet_lift.y)
	if back >= 1.0:
		_feet_home = -1.0


## 後手握在桿上的姿勢（三根骨頭的角度）；後手放開桿子時（被打斷、搆不到）從這個姿勢過渡到骨架原本的垂手，不單格跳（NE-489）。
func _hold_second_pose() -> void:
	for i in SECOND_ARM.size():
		_second_pose[i] = rig.bone(SECOND_ARM[i]).rotation
	_second_hold = 1.0
	_second_held_now = true


func _release_second_hand(delta: float) -> void:
	if _second_held_now:
		_second_held_now = false
		return
	if _second_hold <= 0.0 or not rig.has_bone(&"hand_back"):
		return
	_second_hold = move_toward(_second_hold, 0.0, delta * SECOND_RELEASE_SPEED)
	var w := smoothstep(0.0, 1.0, _second_hold)
	for i in SECOND_ARM.size():
		var bone := rig.bone(SECOND_ARM[i])
		bone.rotation = lerp_angle(bone.rotation, _second_pose[i], w)


## 撿起、舉著、丟出（NE-254）：雙手空出來（收起武器外觀），播放 rin.carry_* 動作；結束後放回武器。回傳是否正在拿東西。
func _update_carry_pose() -> bool:
	var pose := player.carry.pose() if player.carry != null else &""
	if pose == &"":
		if _carry_hid_weapon:
			_carry_hid_weapon = false
			set_weapon_visual(player.visual_id_of_active_weapon())
		return false
	if not _carry_hid_weapon:
		_carry_hid_weapon = true
		set_weapon_visual("")
	_input.action = pose
	_input.action_t = player.carry.pose_progress()
	return true


func notify_hurt(info: DamageInfo) -> void:
	_input.hurt = true
	_input.hurt_dir = 1.0 if RigInput.hit_from_front(info, player.global_position.x, player.facing) else -1.0
	if rig != null:
		rig.flash(1.0, Color.WHITE, -info.knockback if info.knockback != Vector2.ZERO else Vector2(_input.hurt_dir * player.facing, 0.0))


func notify_death(info: DamageInfo) -> void:
	clear_dash_silhouettes()
	_input.set_death_hit(info, player.global_position.x, player.facing)


func corpse_support_x() -> float:
	if not is_instance_valid(rig):
		return INF
	var hips := rig.bone(&"hip")
	var chest := rig.bone(&"chest")
	return (hips.global_position.x + chest.global_position.x) * 0.5 if hips != null and chest != null else INF


## 進到新的區域：畫面淡入時遊戲還沒開始動，先把姿勢擺好（不然手垂著、槍躺在腳邊）；旁邊有自己人時槍是垂著的。
func arrive() -> void:
	if player == null or rig == null or not rig.is_valid() or player.is_dead():
		return
	var tick := get_physics_process_delta_time()
	_arriving = player.velocity.y == 0.0  # 還沒跑過物理，站在地上也查不到
	_physics_process(tick)
	rig.animator.readiness.reset(_input.relaxed, _input.gun_down)
	_physics_process(tick)
	_arriving = false
	reset_physics_interpolation()


func _sync_aim_pose(aim: Vector2) -> void:
	var on_floor := (player.is_on_floor() or _arriving) and player.shouldered == 0 and not player.being_lowered
	_input.on_floor = on_floor
	_input.read_floor(player.global_position, on_floor)
	_input.aim_dir = aim
	_input.facing = player.facing
	_input.crouching = player.is_crouching
	_input.crouch_walking = _input.crouching and player.state == Player.State.NORMAL and not player.is_sliding and absf(player.velocity.x) >= 4.0
	_input.blocking = player.is_blocking and not guards_with_weapon()
	_input.crouch_uses_kneel = not rig.weapon_def().is_empty()
	_input.crouched_muzzle_clearance = 0.0
	if _input.crouching and _input.crouch_uses_kneel and aim.y > 0.0:
		var weapon := player.loadout.active_weapon()
		if weapon != null and weapon.projectile != null and is_finite(weapon.projectile.radius):
			# The painted sole can reach slightly below the collision surface.
			_input.crouched_muzzle_clearance = (maxf(1.0, weapon.projectile.radius) + 0.75) / maxf(rig.body_scale(), 0.001)


func _physics_process(delta: float) -> void:
	if player == null or rig == null:
		return
	if _interacting:
		if rig.turn != null:
			rig.turn.finish()  # 手要碰到東西的動作不演轉身
		if interaction_action != null:
			interaction_action.before_frame(_interaction_input, delta)
		rig.animate(delta, _interaction_input)
		if interaction_action != null:
			interaction_action.after_frame(rig)
		return
	_show_effects()
	# 骨架自己的像素：凜的身體放大過，不換算的話踩著的腳每一步都往後滑（NE-704）
	_input.velocity = Vector2(player.velocity.x / rig.body_scale(), player.velocity.y)
	_input.buffeted = Vector2(-player.buffeted.x * player.facing, player.buffeted.y)
	var aim := player.aim_dir
	var progress := player.loadout.reload_progress()
	var charging := 0.0
	var locked_back := 0.0
	if player.is_reloading() or Input.is_action_pressed(&"shoot"):
		_check_left = 0.0
	var shell_hand := Vector2.ZERO
	var away := 0.0
	var raising := player.gun_raise()
	if _weapon_mechanism != null and _weapon_mechanism.is_refitting():
		if player.is_reloading() or player.charged.progress() > 0.0:
			_weapon_mechanism.finish_refit()
		match _weapon_mechanism.tick_refit(delta):
			PartSwap.Beat.OFF: WeaponSounds.play(player.loadout.active_weapon(), &"reload_start", -8.0)
			PartSwap.Beat.SEATED: WeaponSounds.play(player.loadout.active_weapon(), &"reload_done", -6.0)
		shell_hand = _weapon_mechanism.refit_hand()
		_input.gun_lower = _weapon_mechanism.refit_low()
		_input.gun_tuck = _weapon_mechanism.refit_gun()
	else:
		_input.gun_lower = 0.0
	_input.back_hand_open = _weapon_mechanism != null and _weapon_mechanism.refit_hand_open()
	_input.back_hand_over = _weapon_mechanism != null and _weapon_mechanism.refit_hand_over()
	if player.is_reloading():
		aim = aim.slerp(Vector2(player.facing * 0.6, 0.8), reload_dip())
		if loads_shells():
			aim = aim.rotated(-player.facing * SHELL_NUDGE * _weapon_mechanism.push_shell(player.loadout.shells_pushed(), player.loadout.shell_time(), progress))
			shell_hand = _weapon_mechanism.shell_hand()
			away = _weapon_mechanism.shell_away()
	elif raising > 0.0:
		aim = aim.slerp(Vector2(player.facing * 0.6, 0.8), raising * raising)
		if loads_shells():
			shell_hand = _weapon_mechanism.shell_hand() * raising
			away = _weapon_mechanism.shell_away() * raising
	elif _check_left > 0.0:
		_check_left = maxf(0.0, _check_left - delta)
		progress = 1.0 - _check_left / CHECK_TIME
		var lower := smoothstep(0.0, RELOAD_LOWER_END, progress) * (1.0 - smoothstep(RELOAD_RAISE_START, 1.0, progress))
		aim = aim.slerp(Vector2(player.facing * 0.6, 0.8), lower)
	else:
		# 換上重彈：槍機動一輪，槍口壓低再抬回來，瞄準照舊。
		progress = player.charged.progress()
		charging = progress
		var round_in := player.charged.loads_round()
		if not round_in:
			locked_back = progress
			progress = 0.0
			charging = 0.0
		aim = aim.rotated(player.facing * CHARGE_DIP * smoothstep(0.02, 0.2, progress) * (1.0 - smoothstep(0.82, 0.99, progress)))
	_input.support_hand = _weapon_mechanism.support_hand(charging, progress, FirearmMechanism.SHELL_RACK if player.is_reloading() else FirearmMechanism.CHECK_RACK) + shell_hand if _weapon_mechanism != null else Vector2.ZERO
	_input.back_hand_away = maxf(away, _weapon_mechanism.hand_away()) if _weapon_mechanism != null else 0.0
	if _lamp_shows_ammo:
		rig._weapon_glow.visible = player.loadout.mag_in(player.loadout.active_slot) > 0
	_sync_aim_pose(aim)
	_input.run_speed = player.tuning.run_speed / rig.body_scale()
	_update_guard_pose(delta)
	_input.dashing = player.state == Player.State.DASH
	_input.staggered = player.state == Player.State.STAGGERED
	_input.dead = player.state == Player.State.DEAD
	_update_phone(delta)
	_update_melee_pose(delta)
	_input.melee_grip = shows_melee_weapon()
	_update_readiness(delta)
	_input.melee_ready = rig.animator.readiness.melee_ready(MeleeData.set_of(player.loadout.active_weapon()).ready_pose()) if _input.melee_grip else Vector3.INF
	var melee_path := _update_melee_path(delta)
	_update_melee_feet(delta)
	_melee_held.slide = MeleeMove.slide_at(_flow.move, _flow.progress) if _input.melee_flow else 0.0
	_melee_held.behind = MeleeMove.is_behind(_flow.move, _flow.progress) if _input.melee_flow else false
	_melee_held.ram = _guard_ram()
	# 雙手武器：另一隻手握的點用上一格武器的位置（武器要等骨架動完才知道在哪）。
	var second_hold := _second_hand_hold()
	_input.melee_second = _input.melee_grip and second_hold >= 1.0 and _melee_held.has_second_grip()
	if _input.melee_second:
		_input.melee_second_target = rig.to_local(_second_grip_now(_melee_held.second_grip()))
		_input.melee_second_angle = _second_angle()
		_input.melee_second_near = REAR_HAND_FOLD if _melee_held.fixed_second() < 0.0 else HumanoidAnimator.SECOND_HAND_MIN
		if player.melee.two_handed_now():
			rig.second_hand_on_weapon = true  # 雙手招式的第一格就握拳，不先閃一格張開的手；真的搆不搆得到，姿勢算完會重寫。
	rig.animate(delta, _input)
	if _weapon_swapped:
		# 剛換上的武器與兩隻手直接在新位置出現；不然會從上次收起時的舊角度補間過來，武器浮在空中一格。
		_weapon_swapped = false
		for part: Node2D in [rig.weapon_root(), rig.bone(&"arm_front_upper"), rig.bone(&"arm_back_upper")]:
			if part != null:
				part.reset_physics_interpolation()
	if _weapon_mechanism != null:
		_weapon_mechanism.place_refit(rig.bone(&"hand_back"), rig.hand_grip_offset(&"hand_back"))
		_weapon_mechanism.update_reload(0.0 if _input.dead else progress)
		_weapon_mechanism.hold(locked_back)
		_weapon_mechanism.show_round(0.0 if _input.dead else charging, player.charged.round_tint())
		_weapon_mechanism.show_shell(player.is_reloading() and loads_shells() and not _input.dead)
	_melee_held.update(delta, melee_path, _input.melee_path_w, _input.melee_ready.z)
	var guard := player.melee.guard
	player.whip_catch.tick(inverse_lerp(MeleeGuard.STRUCK, MeleeGuard.COUNTER, guard.progress) if guard.part == MeleeGuard.Part.COUNTER else -1.0, _melee_held.tip_point())
	if _input.melee_second and not _input.shield_forward and (player.melee.two_handed_now() or not player.melee.is_active()):
		# 雙手招式：武器這一格的位置定了，後手才去握桿（每一格兩隻手都在武器上，不晚一格）。
		# 長柄武器的後手可以沿著桿子滑：握在桿上離後肩最近、搆得到的那一點（手臂短，伸直刺擊時固定的握點會搆不到）。
		var shoulder := rig.bone(&"arm_back_upper").global_position if rig.has_bone(&"arm_back_upper") else _melee_held.second_grip()
		var grip := _second_grip_now(second_grip(shoulder) if player.melee.two_handed_now() else _melee_held.second_grip())
		if rig.place_second_hand(grip, _second_angle(), _input.melee_second_near):
			_melee_held.remember_second_grip(grip)
			_hold_second_pose()
	elif second_hold < 1.0 and _input.melee_grip and not _input.shield_forward:
		_reach_for_shaft(second_hold)
	_release_second_hand(delta)
	_keep_face_clear()
	_present_turn(delta)
	_record_edge()
	_record_heat()
	_input.clear_recoil()
	_input.hurt = false
	_input.jumped = false
	_input.landed = 0.0
	_input.dash_started = false
	# Real collision and synchronous hitstop must observe this published weapon pose.
	player.melee.after_visible_pose()
	_melee_held.settle(delta, _input.melee_flow and player.melee.is_active() and str(_flow.move.get("impact_fx", MeleeBite.STYLE)) != MeleeBite.STYLE)


## 這一格後手握著桿子幾成（招式的 grip.free）。
func _second_hand_hold() -> float:
	if not player.melee.is_active():
		return 1.0
	return MeleeMove.second_hold(_flow.move, _flow.progress) if _input.melee_flow else MeleeMove.second_hold(player.melee.attack, player.melee_pose_progress())


## 後手正在放開或抓回桿子：從骨架自己的手臂往桿上的握點靠過去。
func _reach_for_shaft(hold: float) -> void:
	_second_hold = 0.0
	if hold <= 0.0 or not rig.has_bone(&"hand_back"):
		return
	var free: Array[float] = []
	for name in SECOND_ARM:
		free.append(rig.bone(name).rotation)
	var grip := second_grip(rig.bone(&"arm_back_upper").global_position)
	if not rig.place_second_hand(grip, _melee_held.angle()):
		return
	_melee_held.remember_second_grip(grip)
	for i in SECOND_ARM.size():
		var bone := rig.bone(SECOND_ARM[i])
		bone.rotation = lerp_angle(free[i], bone.rotation, hold)
	rig.refresh_limbs()


## 出招時手舉到脖子以上：頭畫在手臂與武器前面。
func _keep_face_clear() -> void:
	if _head == null:
		return
	var raised := _input.melee_grip and player.melee.is_active() and _flow.spin == Vector3.ZERO \
			and rig.bone(&"hand_front").global_position.y < rig.bone(&"head").global_position.y
	_head.z_index = _melee_held.layer + 1 if raised else _head_layer


## 轉身的樣子（NE-590）最後才畫：判定、瞄準與武器都已經在新的方向。
func _present_turn(delta: float) -> void:
	if rig.turn == null:
		_melee_held.follow_turn(delta)
		return
	if _input.melee_flow and _flow.spin != Vector3.ZERO:
		rig.present_spin(_input, _flow.spin)
	else:
		if player.melee.is_active():
			rig.turn.snap_upper()  # 出招立刻接上，刀不會從轉到一半的手裡揮出去
		if _on_shoulder:
			rig.turn.finish()  # 被扛著換向不是自己轉身
		rig.present_turn(delta, _input, _turn_kind(), drawn_offset().x)
	if _lifted:
		rig.reset_physics_interpolation()
	_melee_held.follow_turn(delta)
	if rig.turn.is_spinning() and _input.melee_second:
		var grip := _melee_held.remembered_second_grip()
		if grip.is_finite():
			rig.turn.hold_far_hand(grip)
			rig.refresh_limbs(true)
	if rig.turn.unblended:
		_melee_held.reset_physics_interpolation()
	elif _second_hold >= 1.0 and _melee_held.turned > SECOND_BLEND_TURN:
		rig.reset_physics_interpolation()
		_melee_held.reset_physics_interpolation()


## run＝跑步中往反方向折返、flick＝舉著槍把準星甩到背後、stand＝其他。
func _turn_kind() -> StringName:
	var wanted := Input.get_axis(&"move_left", &"move_right")
	if _input.on_floor and wanted * player.facing > 0.1 and player.velocity.x * player.facing < -player.tuning.run_speed * TURN_BRAKE_SPEED:
		return &"run"
	return &"flick" if not rig.weapon_def().is_empty() and rig.animator.readiness.lowered() < 0.5 else &"stand"


## 進戰與收戰（NE-584）：附近看得到敵人、正在交手或剛出手就待戰，其他時候武器放低。只影響姿勢；開火與出招當格就接管。
func _update_readiness(delta: float) -> void:
	var held := String(player.loadout.active_weapon().id) if player.holds_melee_weapon() else player.visual_id_of_active_weapon()
	if held != _ready_weapon:
		_ready_weapon = held
		_input.ready_profile = StringName("rin." + held) if not held.is_empty() else &""
	var busy := player.melee.is_active() or player.is_blocking or Input.is_action_pressed(&"shoot") or _input.hurt \
			or player.state != Player.State.NORMAL and not (_input.gun_down and player.state == Player.State.DASH)
	_threat_check -= delta
	if _threat_check <= 0.0 or _input.gun_down or player.gun_lowered:  # 槍垂著時每一格都看，敵人一出現就舉起來
		_threat_check = THREAT_INTERVAL
		_threatened = not player.gun_lowered and _sees_threat()
		_input.gun_down = not _threatened and (player.gun_lowered or _beside_company())
	if busy or _threatened:
		_combat_hold = COMPANY_HOLD if _input.gun_down else COMBAT_HOLD
	if player.melee.is_active():
		rig.animator.readiness.snap_ready()
	_combat_hold = maxf(0.0, _combat_hold - delta)
	_input.relaxed = _combat_hold <= 0.0 and (_input.gun_down or not player.is_crouching)
	_input.ready_yields = busy or player.is_reloading()
	_input.works_gun = player.is_reloading() or _check_left > 0.0 or (_weapon_mechanism != null and _weapon_mechanism.is_refitting())


## 潛行中的敵人不算：主角先舉起武器會洩漏對方的位置。
func _sees_threat() -> bool:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying() or not enemy.is_visible_in_tree():
			continue
		var away := enemy.global_position - player.global_position
		if enemy.is_engaged() and absf(away.x) < ENGAGED_RANGE and absf(away.y) < THREAT_HEIGHT * 2.0:
			return true
		if absf(away.x) < THREAT_RANGE and absf(away.y) < THREAT_HEIGHT and not (enemy is Stalker):
			return true
	return false


## 看得到的自己人就在附近（走出門、正在淡掉的也算）：槍一直朝下，準星移到哪裡都不會指著人（NE-687）。
func _beside_company() -> bool:
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc == null or npc.data == null or npc.data.kind != NpcData.Kind.PERSON or not npc.is_visible_in_tree():
			continue
		var away := npc.global_position - player.global_position
		if absf(away.x) < THREAT_RANGE and absf(away.y) < THREAT_HEIGHT:
			return true
	return false


func _update_guard_pose(delta: float) -> void:
	# All pose envelopes advance on the rig clock, independently of contact flashes.
	var break_progress := 1.0 - _guard_break_pose_left / GUARD_BREAK_POSE_TIME
	var retreat := 1.0 - smoothstep(0.28, 0.88, break_progress)
	var guard_target := 1.0 if _input.blocking else retreat * _guard_break_pose_weight
	_guard_break_pose_left = maxf(0.0, _guard_break_pose_left - delta)
	var parry_progress := 1.0 - _parry_pose_left / PARRY_FLASH_TIME
	_parry_pose_left = maxf(0.0, _parry_pose_left - delta)
	var parry_motion := smoothstep(0.0, 0.18, parry_progress) * (1.0 - smoothstep(0.23, 0.98, parry_progress))
	_input.shield_reaction = parry_motion if player.is_blocking else -smoothstep(0.0, 0.18, break_progress) * retreat
	var absorption := 1.0 - _absorption_pose_left / GUARD_ABSORPTION_TIME
	_absorption_pose_left = maxf(0.0, _absorption_pose_left - delta)
	_input.shield_absorption = smoothstep(0.0, 0.18, absorption) * (1.0 - smoothstep(0.25, 1.0, absorption))
	var guard_step := delta / (GUARD_RAISE_TIME if player.is_blocking else GUARD_RETURN_TIME)
	_guard_arm_weight = move_toward(_guard_arm_weight, guard_target, guard_step)
	_input.guard_firearm_weight = move_toward(_input.guard_firearm_weight, guard_target, guard_step)
	if player.melee.is_active():
		var handoff := 1.0 - smoothstep(0.0, 0.39, player.melee_pose_progress())
		_guard_arm_weight = minf(_guard_arm_weight, handoff)
		_input.guard_firearm_weight = 0.0
		_input.shield_reaction = 0.0
		_input.shield_absorption = 0.0
	_input.shield_forward = _guard_arm_weight > 0.0
	_input.shield_pose_weight = _guard_arm_weight
	_input.forearm_brace = true
	_input.hand_grip_back = _input.shield_forward


func _process(delta: float) -> void:
	if player == null:
		return
	if _interacting:
		_melee_hum.follow(self, delta)
		return
	_time += delta
	_blade_light.follow(self, delta)
	_melee_hum.follow(self, delta)
	if _heat.tick(delta):
		GunFx.wisp(muzzle_global(), _heat.level)
	if _weapon_mechanism != null:
		_weapon_mechanism.warm(_heat.level, delta)
	_age_edge(delta)
	for i in range(_trails.size() - 1, -1, -1):
		_trails[i]["age"] = float(_trails[i]["age"]) + delta
		if float(_trails[i]["age"]) >= float((_trails[i]["trail"] as Dictionary).get("life", 0.1)):
			_trails.remove_at(i)
	_parry_flash = maxf(0.0, _parry_flash - delta)
	_block_flash = maxf(0.0, _block_flash - delta)
	_shield.parts = player.guard_stats.parts
	_shield.update(delta, player.is_blocking and not guards_with_weapon(), player.is_guard_broken(), player.aim_dir, player.guard_stats.block_arc_degrees())
	_squash = _squash.lerp(Vector2.ONE, minf(1.0, SQUASH_RECOVERY * delta))
	scale = _squash
	modulate.a = 1.0
	if rig != null:
		rig.set_safe_lift(_safe_lift())
	if _materialize_left > 0.0:
		_materialize_left = maxf(0.0, _materialize_left - delta)
		modulate.a = minf(modulate.a, 1.0 - _materialize_left / MATERIALIZE_TIME)
	visible = player.state != Player.State.MOUNTED
	# Sample after the current frame visibility/materialize alpha is applied.
	_update_ghosts(delta)
	# Redraw once after the last effect expires to clear cached drawing commands.
	if _drew_effects or _has_effects():
		queue_redraw()


## 受傷後的無敵用提亮表示，人從頭到尾不透明（NE-596）：短短亮一下再暗回來，最後一下暗完剛好就是保護結束。
## 減少閃光時不跳動，整段穩定亮著，最後才暗回來。衝刺與終結技的無敵不表示。
func _safe_lift() -> float:
	if player.health == null or player.state != Player.State.NORMAL:
		return 0.0
	var left := player.health.shown_invulnerability_left()
	if Settings.get_reduce_flashes():
		return SAFE_LIFT_STEADY * minf(1.0, left / SAFE_PULSE)
	var beat := fposmod(left, SAFE_PULSE) / SAFE_PULSE
	return SAFE_LIFT * beat * beat


func _update_ghosts(delta: float) -> void:
	if not is_instance_valid(_ghost_pool):
		return
	_ghost_pool.tick(delta)
	if (player.state == Player.State.DEAD or player.state == Player.State.MOUNTED) or not is_visible_in_tree():
		clear_dash_silhouettes()
		return
	if player.state != Player.State.DASH:
		_ghost_timer = 0.0
		return
	_ghost_timer -= delta
	if _ghost_timer <= 0.0:
		_ghost_timer = DashSilhouettePool.sample_interval()
		_ghost_pool.capture(self)


## 揮砍軌跡：依樣式畫——arc 刀光先快速掃出一個弧再整條淡出（_show_slash）、thrust 沿揮擊方向戳出一道漸細的亮線、
## lash 甩出一條彎曲的鞭痕。顏色與樣式在招式資料的 trail（每把武器自己的色）；亮度限制在 TRAIL_BRIGHTNESS_MAX 以內。
## 出招到跟隨段，每個物理影格記下刃的那一段（世界座標）。
func _record_edge() -> void:
	if _edge_inner.is_empty():
		_edge_inner.resize(EDGE_SAMPLES)
		_edge_outer.resize(EDGE_SAMPLES)
		_edge_grip.resize(EDGE_SAMPLES)
		_edge_age.resize(EDGE_SAMPLES)
	var progress := player.melee_pose_progress()
	if _edge_trail.is_empty() or _edge_trail.has("heat") or not shows_melee_weapon() or progress < MeleeModule.POSE_ACTIVE_FROM or progress > EDGE_RECORD_TO 			or (_melee_held.whip() != null and _melee_held.whip().is_laid()):
		return
	var span := player.melee.set_in_use.contact_span()
	var hold := _melee_held.hold()
	var along := hold.x.normalized()
	var tip := _melee_held.striking_end(player.melee.attack).distance_to(hold.origin)
	if player.melee.attack.get("butt", false):
		along = -along
		span = Vector2(0.0, tip)
	var outer := hold.origin + along * clampf(span.y, 0.0, tip)
	# 只畫刃的外側一段（最快的那一截），不是整把刀掃過的面。
	var thin := float(_edge_trail.get("edge_width", 0.0))
	var inner := hold.origin + along * clampf(span.y - thin if thin > 0.0 else lerpf(span.x, span.y, EDGE_BAND), 0.0, tip)
	var last := (_edge_head - 1 + EDGE_SAMPLES) % EDGE_SAMPLES
	if _edge_count > 0 and _edge_outer[last].distance_to(outer) < EDGE_MIN_STEP:
		return
	_edge_inner[_edge_head] = inner
	_edge_outer[_edge_head] = outer
	_edge_grip[_edge_head] = hold.origin
	_edge_age[_edge_head] = 0.0
	_edge_head = (_edge_head + 1) % EDGE_SAMPLES
	_edge_count = mini(_edge_count + 1, EDGE_THIN_SAMPLES if thin > 0.0 else EDGE_SAMPLES)
	_edge_tick = Engine.get_physics_frames()
	queue_redraw()


## 熱刃的刀光：從出手前停著的那一格就開始記。最快的一下只有一格，緊接著就是命中的定格，從出手後才記就什麼都看不到。
func _record_heat() -> void:
	var guard := player.melee.guard
	var answering := guard.part == MeleeGuard.Part.COUNTER
	if not shows_melee_weapon() or not (answering or player.melee.is_active()):
		_wake_open = false
		return
	var hold := _melee_held.hold()
	var progress := guard.progress if answering else player.melee.pose_progress()
	var cut := MeleeGuard.CUT if answering else Vector2(MeleeModule.POSE_ACTIVE_FROM, EDGE_RECORD_TO)
	if progress < cut.x:
		_wake_from = hold
		_wake_open = false
		return
	var trail: Dictionary = guard.move if answering else player.melee.attack["trail"]
	var seconds := float(trail.get("heat", 0.0))
	if seconds <= 0.0 or progress > cut.y:
		return
	var length := minf(player.melee.set_in_use.contact_span().y, _melee_held.tip_point().distance_to(hold.origin))
	if not _wake_open:
		_wake_open = true
		_wake = (_wake + 1) % _wakes.size()
		var spun: bool = _flow.spin != Vector3.ZERO and not trail.get("upright", false)  # upright：轉身之後往上劈的刀，刀光不是平的一圈
		_wakes[_wake].begin(seconds, _front_layer() if spun else z_index, spun)
		_wakes[_wake].add(_wake_from.origin, _wake_from.x, length)
	_wakes[_wake].add(hold.origin, hold.x, length)
	_wakes[_wake].advance(0.0, 1.0)  # 這一格打中就定住了，熱要跟刀一起出現


## 剛好蓋住她整個人的那一層（絕對值；零件是 1～10）。
func _front_layer() -> int:
	return player.z_index + z_index + MeleeHeld.WAKE_IN_FRONT


func _age_edge(delta: float) -> void:
	for wake in _wakes:
		if wake.is_alive() or wake.visible:
			wake.advance(delta, drawn_fraction())
	if _edge_count == 0:
		return
	var life := float(_edge_trail.get("life", 0.1))
	for i in _edge_count:
		var k := (_edge_head - 1 - i + EDGE_SAMPLES * 2) % EDGE_SAMPLES
		_edge_age[k] += delta
		if _edge_age[k] >= life:
			_edge_count = i  # 更舊的也都過期了
			break
	queue_redraw()


## 從最舊到最新一段一段畫；每個頂點自己的濃淡，所以沒有看得出來的邊。亮度有上限。
func _draw_edge() -> void:
	if _edge_count < 2 or _edge_trail.is_empty():
		return
	var life := maxf(0.01, float(_edge_trail.get("life", 0.1)))
	var glow := minf(float(_edge_trail.get("brightness", 1.7)), MeleeData.TRAIL_BRIGHTNESS_MAX)
	var thin := _edge_trail.has("edge_width")
	var color := Color.from_string(str(_edge_trail.get("color", "")), Palette.CYAN)
	var tint := LightKit.glow(color.lerp(Color.WHITE, EDGE_THIN_WHITE) if thin else color, glow * (EDGE_THIN_GLOW if thin else EDGE_GLOW))
	var alpha := EDGE_THIN_ALPHA if thin else EDGE_ALPHA
	var substeps := EDGE_THIN_SUBSTEPS if thin else EDGE_SUBSTEPS
	var offset := drawn_offset()
	var head := 1.0 - (drawn_fraction() if _edge_tick == Engine.get_physics_frames() else 1.0)
	var length := maxf(0.01, float(_edge_count - 1) - head)
	for i in range(_edge_count - 1, 0, -1):
		var older := (_edge_head - 1 - i + EDGE_SAMPLES * 2) % EDGE_SAMPLES
		var newer := (older + 1) % EDGE_SAMPLES
		var end := 1.0 - head if i == 1 else 1.0
		# 兩格之間刃是繞著握把轉過去的：照角度與長度內插切成幾小段，拖尾才是弧線而不是折線。
		for j in substeps:
			for side in 2:
				var weight := end * float(j + side) / substeps
				var back := clampf((float(i) - weight - head) / length, 0.0, 1.0)
				var fade := pow(1.0 - back, EDGE_FADE) * clampf(1.0 - lerpf(_edge_age[older], _edge_age[newer], weight) / life, 0.0, 1.0)
				var outer := _edge_point(_edge_outer, older, newer, weight)
				var inner := outer.lerp(_edge_point(_edge_inner, older, newer, weight), pow(1.0 - back, EDGE_NARROW))
				_edge_quad[side] = to_local(outer + offset)
				_edge_quad[3 - side] = to_local(inner + offset)
				_edge_colors[side] = Color(tint, alpha * fade * Settings.flash_scale())
				_edge_colors[3 - side] = Color(tint, 0.0)
			# 刃翻轉時四邊形會交叉、刺擊時會塌成一條線：直接畫成兩個三角形（不經三角化），太小就不畫。
			if absf((_edge_quad[1] - _edge_quad[3]).cross(_edge_quad[2] - _edge_quad[0])) < EDGE_MIN_AREA / substeps:
				continue
			draw_primitive(_edge_quad, _edge_colors, PackedVector2Array())


## 引擎把節點畫在上一格與這一格之間（物理插補），_draw 裡直接畫的東西不會。要貼著骨架與武器的畫法用這兩個值：
## 這個畫面走到兩格之間的哪裡，以及世界座標要補多少才會落在畫面上的對應位置。
## 命中頓幀時角色不再更新、也不會重畫，節點則會停在這一格的終點，所以直接畫在終點。
func drawn_fraction() -> float:
	if rig.turn != null and rig.turn.unblended:
		return 1.0  # 轉身途中骨架直接畫在終點
	return Engine.get_physics_interpolation_fraction() if can_process() and is_physics_interpolated_and_enabled() else 1.0


func drawn_offset() -> Vector2:
	return player.global_position - player.presentation_position() if can_process() else Vector2.ZERO


## 兩筆紀錄之間的點：繞著兩格握把位置的內插點，角度與距離分開內插。
func _edge_point(points: PackedVector2Array, older: int, newer: int, weight: float) -> Vector2:
	var grip := _edge_grip[older].lerp(_edge_grip[newer], weight)
	var from := points[older] - _edge_grip[older]
	var to := points[newer] - _edge_grip[newer]
	return grip + Vector2.from_angle(lerp_angle(from.angle(), to.angle(), weight)) * lerpf(from.length(), to.length(), weight)


func _draw_trail(entry: Dictionary) -> void:
	var trail: Dictionary = entry["trail"]
	var f := float(entry["facing"])
	var life := float(trail.get("life", 0.1))
	var progress := clampf(float(entry["age"]) / life, 0.0, 1.0)
	var sweep := minf(1.0, progress / 0.4)
	var fade := 1.0 - maxf(0.0, (progress - 0.4) / 0.6)
	var radius := float(trail.get("radius", 20.0))
	var center := Vector2(f * 8.0, -body_center_height())
	var base := float(entry.get("base", 0.0 if f > 0.0 else PI))
	var glow := minf(float(trail.get("brightness", 1.7)), MeleeData.TRAIL_BRIGHTNESS_MAX)
	var tint := Color.from_string(str(trail.get("color", "")), Palette.CYAN)
	var width := float(trail.get("width", 3.0))
	match str(trail.get("style", "arc")):
		"thrust":
			var dir := Vector2.RIGHT.rotated(base)
			var tip := center + dir * radius * sweep
			var tail := center + dir * radius * maxf(0.0, sweep - 0.55)
			var widest := tail.lerp(tip, 0.65)
			var side := dir.orthogonal() * (width * 0.5)
			_thrust_trail_points[0] = tail
			_thrust_trail_points[1] = widest + side
			_thrust_trail_points[2] = tip
			_thrust_trail_points[3] = widest - side
			draw_colored_polygon(_thrust_trail_points, Color(LightKit.glow(tint, glow), fade * Settings.flash_scale()))
		"lash":
			var dir := Vector2.RIGHT.rotated(base)
			var side := Vector2(-dir.y, dir.x)
			var previous := center
			for i in range(1, LASH_SEGMENTS + 1):
				var t := float(i) / LASH_SEGMENTS
				var wave := sin(t * TAU * 1.2 - progress * 9.0) * 6.0 * t * (1.0 - progress * 0.6)
				var point := center + dir * radius * sweep * t + side * wave
				draw_line(previous, point, Color(LightKit.glow(tint, glow), fade * (0.35 + 0.65 * t)), lerpf(width, width * 0.4, t))
				previous = point


## 揮砍的弧、終結技的震波、重生時身上的放電：每個物理格交給發光特效畫。
func _show_effects() -> void:
	for entry in _trails:
		if str((entry["trail"] as Dictionary).get("style", "arc")) == "arc":
			_show_slash(entry)
	var center := to_global(Vector2(0, -body_center_height()))
	var struck := maxf(_block_flash / BLOCK_FLASH_TIME, _parry_flash / PARRY_FLASH_TIME)
	if struck > 0.0 and _shield.impact_position.is_finite():
		# 擋下來的那一點反光；完美格擋更大、偏青。
		var perfect := _parry_flash > 0.0
		_combat_fx().glint(to_global(_shield.impact_position), struck * Settings.flash_scale(), Palette.CYAN if perfect else Palette.WHITE, 24.0 if perfect else 15.0)
	if _materialize_left > 0.0:
		_show_materialize(_materialize_left / MATERIALIZE_TIME)


func _show_slash(entry: Dictionary) -> void:
	var trail: Dictionary = entry["trail"]
	var f := float(entry["facing"])
	var progress := clampf(float(entry["age"]) / float(trail.get("life", 0.1)), 0.0, 1.0)
	var sweep := minf(1.0, progress / 0.4)
	var arc := deg_to_rad(float(trail.get("arc", 130.0)))
	var edge := float(entry.get("base", 0.0 if f > 0.0 else PI)) + arc * (sweep - 0.5) * f
	_combat_fx().slash(to_global(Vector2(f * 8.0, -body_center_height())), edge, maxf(0.2, arc * sweep) * f, float(trail.get("radius", 20.0)) * 1.12,
			1.0 - maxf(0.0, (progress - 0.4) / 0.6), Color.from_string(str(trail.get("color", "")), Palette.CYAN))


## 重生：電弧從腳往上爬滿全身再散掉，腳邊的灰塵被推開。
func _show_materialize(t: float) -> void:
	var top := -body_center_height() * 2.0
	var fx := _combat_fx()
	for side: float in [-1.0, 1.0]:
		fx.arc(to_global(Vector2(side * 8.0, 0.0)), to_global(Vector2(side * -5.0, top * (1.2 - t))), t, Palette.CYAN, 8.0)
	fx.ground(to_global(Vector2(-14.0, 0.0)), to_global(Vector2(14.0, 0.0)), t, Palette.CYAN)


func _combat_fx() -> TelegraphFx:
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	return _fx


func _has_effects() -> bool:
	return not _trails.is_empty() or _edge_count > 1 or _shield.has_visible_effects(_parry_flash)


func _draw() -> void:
	_drew_effects = player != null and not _interacting and _has_effects()
	if not _drew_effects:
		return
	for entry in _trails:
		_draw_trail(entry)
	_draw_edge()
	_draw_shield()


## 防護脈衝從支撐臂靠近手腕的外側發出（本地座標）。
func shield_wrist_local() -> Vector2:
	if rig != null and rig.is_valid():
		var hand := rig.bone(&"hand_back")
		var elbow := rig.bone(&"arm_back_lower")
		if hand != null and elbow != null:
			return to_local(hand.global_position.lerp(elbow.global_position, 0.22))
	return to_local(player.global_position + Vector2(player.facing * 6.0, -Player.BODY_SIZE.y * 0.6))


func _guard_forearm(wrist: Vector2) -> Vector2:
	if rig != null and rig.is_valid():
		var elbow := rig.bone(&"arm_back_lower")
		if elbow != null:
			return to_local(elbow.global_position).direction_to(wrist)
	return player.aim_dir


## Capture the forearm contact before the recoil pose moves it.
## shot 是子彈打到的點、incoming 是它來的方向：用武器擋時取刀身上離彈道最近的地方。
func guard_impact_world(at: Vector2, shot := Vector2.INF, incoming := Vector2.ZERO) -> Vector2:
	if guards_with_weapon():
		var butt := _melee_held.guard_from()
		var blow := _blow_coming() if _met > 0.0 and not shot.is_finite() else PackedVector2Array()
		if not blow.is_empty():  # 火花在兩件武器碰到的地方
			return Geometry2D.get_closest_points_between_segments(_melee_held.hold().origin, _melee_held.drawn_tip(), blow[0], blow[1])[0]
		if shot.is_finite():
			return Geometry2D.get_closest_points_between_segments(butt, _melee_held.guard_to(), shot, shot + incoming.normalized() * GUARD_PATH)[0]
		return Geometry2D.get_closest_point_to_segment(at, butt, _melee_held.guard_to())
	var wrist := shield_wrist_local()
	var contact := _shield.position_on_surface(to_local(at), wrist, _guard_forearm(wrist), player.facing,
			Settings.get_feel_scale("shake"))
	return to_global(contact)


## 從 from 飛到 to 會在哪裡碰到架著的武器；碰不到是 INF。
func guard_weapon_crossing(from: Vector2, to: Vector2) -> Vector2:
	if not player.melee.guard.is_shown():
		return Vector2.INF
	var top := _melee_held.guard_from()
	var low := _melee_held.guard_to()
	if player.melee.guard_move().has("tap"):  # 甩出去的那幾格線一路往前跑，會越過子彈：已經在線的裡面也算捲到
		var back := (top + low) * 0.5 - from
		if back.dot(player.aim_dir) >= 0.0 and absf(back.cross(player.aim_dir)) <= top.distance_to(low) * 0.5:
			return from
	var slack := (to - from).normalized() * GUARD_SLACK  # 架著會呼吸：武器往前晃的那一格可能剛好越過子彈
	var at: Variant = Geometry2D.segment_intersects_segment(from - slack, to, top, low)
	return at if at is Vector2 else Vector2.INF


func _draw_shield() -> void:
	var center := to_local(player.global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5))
	var ratio := clampf(player.guard / maxf(player.guard_max(), 0.001), 0.0, 1.0)
	var left := clampf(1.0 - player._block_time / maxf(player.parry_window_length(), 0.001), 0.0, 1.0)
	var wrist := shield_wrist_local()
	var motion_scale := Settings.get_feel_scale("shake")
	_shield.paint_emitter(self, wrist, center, ratio, _guard_forearm(wrist), player.facing, motion_scale)
	_shield.paint(self, center, ratio, player.is_parry_window(), left, _block_flash, _parry_flash,
		Settings.flash_scale(), motion_scale)


## 現在擋的話是不是用手上的武器擋。
func guards_with_weapon() -> bool:
	return shows_melee_weapon() and not player.melee.guard_move().is_empty()


## 準星往上或往下抬多少（朝右空間的弧度），武器跟著斜過去。
func _guard_pitch() -> float:
	return clampf(atan2(player.aim_dir.y, absf(player.aim_dir.x)), -1.0, 1.0)


## 手上現在有沒有畫出近戰武器。撥號和搬運姿勢會占用手部。
func shows_melee_weapon() -> bool:
	return not _interacting and not _carry_hid_weapon and player != null and not player.is_noncombat_room() and player.holds_melee_weapon() and rig != null and rig.is_valid() and _phone_t < 0.0 \
			and rig.bone(&"hand_front") != null and rig.bone(&"arm_front_lower") != null


## 近戰武器握在哪裡、朝哪裡（世界座標）：origin 是掌心的握點，x 軸指向刃尖（由 MeleeHeld 算，含拿法與揮動時的拖曳）。
## 先用 shows_melee_weapon() 確認有在畫。
func melee_hold() -> Transform2D:
	return _melee_held.hold()


## 手上的近戰武器節點（量測與測試用）。
func melee_held() -> MeleeHeld:
	return _melee_held


