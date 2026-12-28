@abstract
class_name Enemy
extends CharacterBody2D
## 敵人基底類別（框架）。
##
## 基底負責：元件組裝（生命／受擊框／接觸傷害）、受擊回饋、破防與終結技、
##           死亡與掉落、畫面外自動休眠、常用感知與攻擊輔助函式。
## 子類別負責：
##   _setup_states()      註冊狀態機（fsm）的各狀態並 start
##   _draw_body(color)    繪製外觀（color 已處理受擊閃白）；有骨架外觀（data.rig_skin）時改用骨架，僅在骨架載入失敗時使用
##   _rig_aim()           （可選）骨架手持武器的瞄準方向（世界座標單位向量）
##   _show_telegraph()    （可選）攻擊預警：每個物理格呼叫，用 telegraph_fx() 放出雷射、電弧、地面震起的塵土、火焰、充能
##   _draw_overlay()      （可選）繪製外觀之外的東西
##   _draw_held(on)       （可選）把手上拿的東西畫在 on 上：在身體前面、前臂與手指後面；握點用 _hand_point()
##   _guard(info) -> Hurtbox.Guard （可選）格擋判定，例如盾牌（支援型敵人給的護盾由基底處理，不需要寫在這裡）
##   _on_stunned()        （可選）被暈眩時切回安全狀態
##   _on_defeated(info)   （可選）死亡時的特殊效果，例如連鎖爆炸
##   _play_death()        （可選）自訂死亡演出
## 原點位於腳底。

## 敵人的槍口火焰比玩家的同一種槍小一些（畫面上同時有好幾個在開火），拋殼口在槍口後面幾像素。
## 頭目登場時，其他人離主角至少這麼遠（世界像素，約兩個肩寬）。
## 武器被撥開時，揮完收回來的動作演到哪裡（那一段正好是手臂落到最低、人往前栽）。
const BLOW_PRESS := 0.7  ## 每秒往下壓動作的幾成
const BLOW_THROUGH := 0.35
const GIVE_WAY_GAP := 56.0
## 離畫面邊緣這麼近的才需要在淡入前擺好姿勢（畫面寬高的比例）。
const ARRIVE_MARGIN := 0.35
const PALM := Vector2(0.7, 0.5)  ## 握點在前手圖的哪裡（手腕在左、指節在右）
## 被叫停時離平台邊緣至少這麼遠，兩隻腳都踩在上面。
const EDGE_ROOM := 15.0
const ENEMY_FLASH := 0.8
const CASING_PORT := 9.0
## 雷射瞄準最遠照到哪裡；面罩在頭骨起點的前方與上方幾像素（身高 40 像素時）。
const AIM_BEAM_REACH := 460.0
const EYE_FORWARD := 3.0
const EYE_UP := 4.5
## 眼睛亮起來那一小片的半寬（像素）：只蓋住面罩的開口，頭的輪廓要看得清楚。
const EYE_GLOW := 6.0
## 紅點落在人身上時，從碰撞框邊緣往身體中線移多少；追著瞄時紅點飄動的幅度（像素）。
const SPOT_ON_BODY := 0.7
const AIM_SWAY := 2.4
## 紅點：追著瞄時大而散，鎖定那一刻縮成一小點。
const SPOT_TRACKING := 6.5
const SPOT_LOCKED := 3.4
## 瞄著玩家的人在畫面外：他那一側的畫面邊緣透出紅光。
const EDGE_GLOW_SIZE := 26.0
const EDGE_INSET := 2.0
## 沒戴面罩的外觀共用的待戰設定名稱（見 readiness.json 的 skins）。
const BARE_FACED := &"thug"
## 被引來時眼睛反光一閃的時間。
const ALERT_FLASH_TIME := 0.4
const FLASH_TIME := 0.08
## 命中火花離碰到的地方幾像素，以及最高到身高的幾成。
const SPARK_CLEAR := 1.0
const SPARK_TOP := 0.66
## 同一隻敵人兩次受擊叫聲之間至少隔幾秒。
const HURT_VOICE_INTERVAL := 0.45
## 受擊分層：累積的衝擊力每秒回復多少；單次衝擊達韌性的 STAGGER_RATIO 倍就硬直（出招中要 BREAK_RATIO 倍）；反應完有 REACTION_GRACE 秒不會再被畏縮或硬直（避免被連續射擊鎖死）。
const POISE_RECOVER := 2.0
const STAGGER_RATIO := 1.5
const BREAK_RATIO := 2.5
const REACTION_GRACE := 0.5
## 重擊致死時往上彈起的速度。
const DEATH_HOP := 90.0
## 同時倒在場上的屍體上限，超過時最舊的快速淡出。
const MAX_CORPSES := 8
const GLINTS_OUT := 12  # 物理格
const WRECK_CARRIES := 180.0  # 打死那一刻的速度最多帶著多少繼續掉
## 機械類身體反應：各層的力道、每秒衰減量與晃動頻率；損傷狀態的冒煙間隔（越嚴重越密）與外觀變舊的程度。
const BODY_KICK_BY_TIER := [0.35, 0.8, 1.0]
const JOLT_LEAST := 0.6  # 零件式敵人的關節至少錯開這麼多，輕擊也看得到
const BODY_KICK_DECAY := 4.0
const BODY_WOBBLE_HZ := 55.0
const STALL_DROP := 70.0
## 掉落的信用點：每一堆大約多少，最多散成幾堆。
const CREDITS_PER_PILE := 30.0
const MAX_CREDIT_PILES := 3
## 值這麼多錢以上的（頭目與小頭目），主角缺東西時一定掉一份補給。
const SURE_SUPPLY_VALUE := 40
## 飛行機墜落：旋轉的弧度、往下掉的像素與時間。
const DAMAGE_SMOKE_INTERVAL := [0.0, 1.3, 0.7]
## 機械類的受擊閃白：往白色混多少、再提亮多少（外形與顏色仍然看得出來，不糊成一團白）。
const MACHINE_FLASH_WHITE := 0.65
const MACHINE_FLASH_GLOW := 1.25
const DAMAGE_WEAR := 0.22
const DAMAGE_WEAR_COLOR := Color(0.22, 0.14, 0.1)
const CORPSE_FAST_FADE := 0.2
## 後仰先停住這麼久才回正（輕擊、畏縮、硬直），看得出被打中；只改姿勢，不影響什麼時候能再動。
const HURT_HOLD: Array[float] = [0.04, 0.1, 0.12]
## 比一般人難撼動的（韌性高）動得少，最少剩這麼多。
const HURT_POISE := 4.0
const HURT_LEAST := 0.25
const LIGHT_HURT_SCALE := 0.4
const FLINCH_HURT_SCALE := 1.2
const STAGGER_HURT_SCALE := 2.2
## 受擊反應的種類。
enum HitTier { LIGHT, FLINCH, STAGGER }
const MAX_FALL_SPEED := 520.0
## 畫面外此距離內仍保持運作，避免敵人在鏡頭邊緣卡住；鏡頭拉近（視野變小）後加大，讓畫面外的敵人在進入攻擊距離前就已經啟動。
const ACTIVATION_MARGIN := 120.0
## 瞄準玩家身體中心的高度偏移。
const TARGET_HEIGHT := 24.0
## 離目標多近（像素）就改從肩膀瞄準：最長的槍伸出去約 30。
const CLOSE_AIM := 48.0
## 貼得這麼近時槍口已經頂到人，沒有子彈飛行的時間，鎖定多留這麼久（秒）。
const CLOSE_LOCK_EXTRA := 0.05
## 被電到的機器：抖多大、幾秒換一邊、冒出來的煙。
const SHOCK_SHAKE := 0.7
const SHOCK_EVERY := 0.05
const SHOCK_SMOKE := Color(0.5, 0.56, 0.6, 0.5)
const RIG_DEATH_TIME := 0.9
const CORPSE_REST := 0.3  # 躺平後再留這麼久才淡出
const CORPSE_FADE := 0.4
const CORPSE_GONE := 1.8  # 從倒下到完全消失最久這麼長：倒得慢的敵人躺著的時間短一點，但一定躺平才淡出
## 護盾最多疊幾層（每層擋掉一次攻擊；爆炸與終結技無視護盾）。
const MAX_SHIELD := 3
## 被警報引來（raise_alert）時：偵測範圍的倍率與巡邏移動的速度倍率；抵達警報地點附近就停止聚集。
const ALERT_RANGE_SCALE := 1.5
const ALERT_SPEED_SCALE := 1.5
const ALERT_ARRIVE_DISTANCE := 28.0
## 被誘餌吸引（lure_to，NE-404）時走到離聲源多近就停下來盯著看（像素）。
const LURE_ARRIVE_DISTANCE := 20.0
## 被吸引時分心：面前只看得到平常的這個比例遠，背後看不到。
const LURE_SIGHT_SCALE := 0.5
## 視線被蒸汽擋住時往玩家那一頭推進多久（秒，NE-409）；還擋著就一直延長。
const STEAM_PUSH_SECONDS := 1.5
## 交過手之後幾秒內還看得到玩家就守著她（NE-595）：面向她、離這麼遠、一步一步挪；等下一次出手時不會轉身走開。
const NOTICE_SECONDS := 4.0
const GUARD_RANGE_SCALE := 0.7
const GUARD_GAP_MELEE := 72.0
const GUARD_SLACK := 18.0
const GUARD_CLOSE_SCALE := 0.3
const GUARD_STEP_SCALE := 0.7
const GUARD_BEAT := 2.6
const GUARD_STEP_TIME := 0.8
## 守著的時候和旁邊的人至少隔這麼遠；每隔幾個物理影格看一次。
const GUARD_SPACING := 26.0
const GUARD_LOOK_FRAMES := 10
## 被打到卻還沒發現玩家：往她那邊找幾秒。
const HIT_ALERT_SECONDS := 3.0
## 子彈碰到身體之後再往前看這麼遠，有沒有穿過武器上的部位（像素，約一把長槍）。
const THROUGH_REACH := 34.0
const THROUGH_BODY := 48.0  ## 子彈打進身體之後還能穿多遠，碰到翅膀、尾巴、刀臂也算打中它

## 場上的屍體（由舊到新）。
static var _corpses: Array[Enemy] = []

## 開發檢查：畫出所有部位受擊框的形狀（黃＝弱點、青＝一般部位）。
static var debug_hurtboxes := false
const OUTLINE_ROOM := 0.35  # 身體長寬的這個比例，見 _outline_reach

## 畫面外休眠的總開關（無頭測試等沒有畫面的環境會關閉）。
static var activation_culling_enabled := true

## 人形敵人的腳步比玩家小（BG-132）。
const ENEMY_FOOTSTEP_DB := -6.0
const ALERT_VOICE_REARM := 8.0  ## 放鬆多少秒之後，再進入戰鬥才再出「發現」聲

var data: EnemyData
var health: HealthComponent
var _status: StatusEffects
## 著火停下來拍火：還剩幾秒、總共幾秒，以及那個動作。
var _pat_left := 0.0
var _pat_time := 1.0
## 還沒開始的停頓：幾秒、站穩後再等多久、是不是拍火。
var _stop_due := 0.0
var _stop_wait := 0.0
var _stop_pats := false
const STOP_DELAY := 0.25
const PAT_POSE := &"burning.pat"
var hurtbox: Hurtbox
var contact: ContactHitbox
## 判定框目前朝向（hit_offset 有前後位移時跟著面向翻）。
var _hit_facing := 1
var fsm := StateMachine.new()
## 登場演出（NE-577）：第一次遇到這種敵人時由它接手，播完是 null。
var entrance: EnemyEntrance
var facing: int = -1
## 護盾層數（支援型敵人給的）：每層擋掉一次攻擊。
var shield := 0
## 骨架外觀（人形敵人）；機械類敵人為 null，改用 _draw_body 程式繪製。
var rig: CharacterRig
## 零件式外觀（非人形敵人）；載入失敗時為 null，改用 _draw_body 的程式繪製。
var creature: PartCreature

# Cached presentation envelope; querying reading clearance never skins meshes.
var _prompt_bounds := Rect2()
var _prompt_head_gap := 0.0
var _prompt_has_head := false

var _rig_input := RigInput.new()
## 部位受擊框的資料（box、bone、offset、size、mult），給 _update_hurt_parts 與弱點標記用。
var _parts: Array[Dictionary] = []
## 專屬特效（art/vfx/enemies/<id>.json）：腳步、受擊、死亡、招式狀態切換。
var _wear: PartWear  ## 會壞的部位（data/combat/part_breaks.json）；沒寫的敵人是 null
## 打壞他身上的東西之後正在演的反應（NE-610）；平常是 null。
var reaction: PartReaction
## 手上現在拿的武器外觀（槍被打掉時是空的、拔手槍後是手槍）；一開始是 data.rig_weapon。
var held_weapon := ""
## 身上的錢比賞金多或少了多少（NE-610）：腰包破了先掉出去的、撿了同伴的；倒下時只掉剩下的，總數不變。
var credits_moved := 0
var vfx: EnemyVfx
var _broken_gear: BrokenGear  ## 腰上的電器壞掉的樣子；還沒壞是 null
var _vfx_state: StringName = &""

var _gravity: float = 900.0
var _flash_left := 0.0
var _stun_left := 0.0
## 打出去的武器被架住（NE-654）：還要停幾秒、放開時往後退多快。
var _blow_left := 0.0
var _blow_push := 0.0
## 被撥開的武器往下滑掉要幾秒；0＝停在碰到的那裡。
var _blow_slide := 0.0
var _swing_stopped := -1.0  ## 揮到架好的刀上停在動作的哪裡；負的＝沒有停
## 被叫停（hush_for）：站直等著，不是暈眩；離玩家太近的往自己那一側退開。
var _hushed := false
## 被鞭子捲住（WhipCatch）：槍口垂下來，不再指著人。
var bound := false
var _bound_w := 0.0
var _give_way := 0
## 畏縮剩餘秒數、累積的衝擊力（韌性條），以及剛反應完不再被打斷的保護時間。
var _flinch_left := 0.0
## 目標貼到槍口前面時怎麼用槍身推開（GunShove）；空的＝沒有長槍。
var _shove_rule: Dictionary = {}
var _death_tween: Tween
var _corpse_ledge := CorpseLedge.new()
## 上一次量到的站立空間（_standing_room）。
const ROOM_REFRESH := 0.3
var _room := Vector2(INF, INF)
var _room_at := Vector2.INF
var _room_facing := 0
var _room_left := 0.0
var _corpse_rest := CorpseRest.new()
## 沒有骨架的機器倒下之後（NE-659）；_wreck_change＝這次的倒法和平常哪裡不同（被打壞的是翅膀、夾子）。
var _wreck: EnemyWreck
var _wreck_change: Dictionary = {}
## 被重彈轟飛的那段時間（NE-593）；轟不飛的人隔 _shove_left 秒才會再被打斷一次。
var _flight := LaunchedBody.new(self)
var _shove_left := 0.0
## 還要被頂著往後挪幾像素（右為正，NE-677）。
var _nudge_left := 0.0
## 轟不飛的人被任何一把槍的重招打得站不穩之後，隔這麼久才會再來一次（NE-648）。
const HEAVY_INTERVAL := 6.0
const PIECES := {"speed": 210.0, "size": 3.6, "flat": 0.7}
const PIECES_COLOR := Color(0.62, 0.6, 0.56)
var _enabler: VisibleOnScreenEnabler2D
var _loot_at := Vector2.INF
## 機械類敵人（沒有骨架）的受擊身體反應：0~1 隨時間衰減，方向是被推的方向；損傷階段與冒煙計時。
var _body_kick := 0.0
var _body_kick_dir := 1.0
var _damage_stage := 0
var _damage_fx_left := 0.0
var _shock_in := 0.0
var _poise_load := 0.0
var _reaction_grace_left := 0.0
const TELEGRAPH_LIGHT_RADIUS := 90.0
var _telegraph_left := 0.0
var _aim_tracking := false
var _aim_locked := false
## 攻擊預兆的紅光（第一次預兆時才建立；不受預算管理，數量少、只在預兆期間亮）。
var _telegraph_light: PointLight2D
var _telegraph_light_scale := 1.0
## 雷射、充能、反光這些發光的預警；第一次預警時才建立。
var _telegraph_fx: TelegraphFx
var _telegraph_total := 0.0
var _aim_ray := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, Layers.WORLD | Layers.PLAYER)
var _telegraph_time := 0.0
var _anim_time := 0.0
var _is_finishable := false
var _dying := false
## 戒備：被探照無人機等警報引來，剩餘秒數與聚集的地點（世界座標）。
var _alert_left := 0.0
var _alert_flash := 0.0
var _hover_ready: CombatReadiness  # 飄著的機械的發現與張望（零件式外觀，NE-584）
var _alert_voiced := false  # 這次交戰已經出過「發現」聲（BG-130）
var _relaxed_for := 0.0
## 受擊叫聲的冷卻：連發子彈打中同一隻敵人時，叫聲不會每發都響。
var _hurt_voice_left := 0.0
var _alert_point := Vector2.ZERO
var _notice_left := 0.0
var _guarding := false
var _guard_way := 0
var _lure_left := 0.0
var _home := Vector2.ZERO
var _target_ref: WeakRef


func configure(p_data: EnemyData) -> void:
	data = p_data


func _ready() -> void:
	RigInput.walk_slopes(self)
	LightKit.mark_emissive(self)
	if data == null:
		push_error("[Enemy] %s 缺少 EnemyData，已移除。" % name)
		queue_free()
		return
	_gravity = float(ProjectSettings.get_setting("physics/2d/default_gravity", 900.0))
	_home = global_position
	add_to_group(&"enemies")
	collision_layer = Layers.ENEMY
	collision_mask = Layers.SOLID if data.uses_gravity else Layers.WORLD
	_build_components()
	_cache_prompt_bounds()
	PromptLayout.add_obstacle(self, prompt_obstacle_rect)
	if activation_culling_enabled and _uses_activation_culling():
		_enabler = VisibleOnScreenEnabler2D.new()
		var size := data.body_size
		_enabler.rect = Rect2(-size.x * 0.5 - ACTIVATION_MARGIN, -size.y - ACTIVATION_MARGIN,
				size.x + ACTIVATION_MARGIN * 2.0, size.y + ACTIVATION_MARGIN * 2.0)
		add_child(_enabler)
	_setup_states()
	vfx = EnemyVfx.load_of(data)
	# BG-135：飛行無人機的懸停聲（哪種敵人用哪一種迴圈寫在 data/audio/prop_loops.json 的 enemies）。
	Ambience.prop_loops.add(self, PropLoops.enemy_kind(data.id), Vector2(0.0, -data.body_size.y * 0.5))
	if fsm.current == &"":
		push_warning("[Enemy] %s 沒有啟動狀態機。" % data.id)


func _cache_prompt_bounds() -> void:
	_prompt_bounds = Rect2(Vector2(-data.body_size.x * 0.5, -data.body_size.y), data.body_size)
	if is_zero_approx(global_transform.determinant()):
		return
	var visible_bounds := Rect2()
	if is_instance_valid(rig):
		visible_bounds = rig.visual_bounds()
	elif is_instance_valid(creature):
		for part: Dictionary in creature._parts:
			var sprite := part["sprite"] as Sprite2D  # 四足動作層的身體網格不是 Sprite2D，略過（其他零件已經涵蓋外形）
			if sprite != null and sprite.texture != null and sprite.is_visible_in_tree():
				var rect := sprite.global_transform * sprite.get_rect()
				visible_bounds = visible_bounds.merge(rect) if visible_bounds.has_area() else rect
	if visible_bounds.has_area():
		var local := (global_transform.affine_inverse() * visible_bounds).grow(8.0)
		var half_width := maxf(absf(local.position.x), absf(local.end.x))
		_prompt_bounds = _prompt_bounds.merge(Rect2(-half_width, local.position.y, half_width * 2.0, local.size.y))
	if is_instance_valid(rig) and rig.has_bone(&"head"):
		_prompt_head_gap = _prompt_bounds.position.y - to_local(rig.bone(&"head").global_position).y
		_prompt_has_head = true


## Protect visible threats, including the head above their physical collider.
## 頭上的戰鬥記號（畫面普查用）：可終結的菱形、被引來的三角；沒有時是空字串。
func census_mark() -> String:
	if _dying:
		return ""
	if _is_finishable:
		return "finish_mark"
	return "alert_mark" if _alert_left > 0.0 else ""


func prompt_obstacle_rect() -> Rect2:
	if not is_visible_in_tree() or _dying:
		return Rect2()
	var bounds := _prompt_bounds
	if _prompt_has_head and is_instance_valid(rig) and rig.has_bone(&"head") and not is_zero_approx(global_transform.determinant()):
		var top := minf(-data.body_size.y, to_local(rig.bone(&"head").global_position).y + _prompt_head_gap)
		bounds.size.y = bounds.end.y - top
		bounds.position.y = top
	return global_transform * bounds


func _build_components() -> void:
	var size := data.body_size
	# 站在地上的敵人才有腳下的陰影；飛行、掛牆與固定在天花板的沒有。
	if data.uses_gravity:
		ContactShadow.attach(self, size.x * 0.5 + 3.0)
	var center := Vector2(0, -size.y * 0.5)
	var body := CollisionShape2D.new()
	var body_shape := RectangleShape2D.new()
	body_shape.size = size
	body.shape = body_shape
	body.position = center
	add_child(body)

	health = HealthComponent.new()
	health.setup(data.max_health, 0.0)
	add_child(health)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)

	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, hit_box_size(), hit_box_center(facing))
	hurtbox.hit_material = data.hit_material
	hurtbox.guard = _guard_with_shield
	hurtbox.hit_blocked.connect(_on_blocked)

	if not data.rig_skin.is_empty():
		_build_rig()
	if rig == null and not data.creature_skin.is_empty():
		_build_creature()
	_build_hurt_parts()
	_update_hurt_parts()  # 還沒走過第一格就先歸位，頭的受擊框不會留在腳底
	_wear = PartWear.for_enemy(data.id, data.max_health)
	_shove_rule = GunShove.rule_for(data.id)
	if not _shove_rule.is_empty():
		_rig_input.gun_tuck = Vector3(_shove_rule["tuck"][0], _shove_rule["tuck"][1], _shove_rule["tuck"][2])
	_build_outline()
	# 自帶光源的敵人（資料的 Light 群組有設定才會有）。
	EnemyGlow.attach(self)

	if data.contact_damage > 0:
		contact = ContactHitbox.new()
		add_child(contact)
		contact.setup(Combat.Team.ENEMY, data.contact_damage, data.contact_source_id, hit_box_size() * 0.8, hit_box_center(facing))
		contact.spares = _spares_hidden_player


## 受擊框與接觸傷害的大小（資料 hit_size，沒寫用 body_size）。
func hit_box_size() -> Vector2:
	return Vector2(data.hit_size.x if data.hit_size.x > 0.0 else data.body_size.x, data.hit_size.y if data.hit_size.y > 0.0 else data.body_size.y)


## 受擊框與接觸傷害的中心（本地座標）：身體中心加上資料 hit_offset，x 依面向翻。
func hit_box_center(face: int) -> Vector2:
	return Vector2(data.hit_offset.x * face, -data.body_size.y * 0.5 + data.hit_offset.y)


## 有前後位移的判定框跟著面向翻（只在面向變了的那一格改，沒有位移的敵人不做事）。
func _mirror_hit_box() -> void:
	if data.hit_offset.x == 0.0 or facing == _hit_facing:
		return
	_hit_facing = facing
	var size := hit_box_size()
	if hurtbox != null:
		hurtbox.resize(size, hit_box_center(facing))
	if contact != null:
		contact.resize(size * 0.8, hit_box_center(facing))


func _build_creature() -> void:
	creature = PartCreature.new()
	creature.name = "Creature"
	add_child(creature)
	if not creature.setup(data.creature_skin):
		push_error("[Enemy] %s 的零件式外觀載入失敗：%s，改用程式繪製。" % [data.id, data.creature_skin])
		creature.queue_free()
		creature = null
		return
	creature.show_behind_parent = true
	var profile := CombatReadiness.profile_for(data.creature_skin)
	if profile != &"":
		_hover_ready = CombatReadiness.new()
		_hover_ready.use_profile(profile, absi(int(global_position.x) / 7))


## 目前零件動畫的狀態：資料對應的名稱，沒對應就用狀態機同名的動畫。
func _creature_state() -> StringName:
	if entrance != null and entrance.pose() != &"":
		return entrance.pose()
	if reaction != null and reaction.pose != &"":
		return reaction.pose
	return StringName(str(data.creature_states.get(String(fsm.current), String(fsm.current))))


## （可選）零件動畫的瞄準角度（相對面向，弧度）。
func _creature_aim() -> float:
	return 0.0


func _drive_creature(delta: float) -> void:
	_mirror_hit_box()
	if creature == null:
		return
	creature.set_lighting(LightKit.creature_fill, LightKit.shared_light_cap(get_tree(), _center(), LightKit.creature_light_cap, LightKit.ambient_luma * maxf(1.0, LightKit.creature_fill)))
	var params := _body_kick_params()
	creature.extra_position = params[0]
	creature.extra_rotation = params[1]
	if _hover_ready != null:
		# 飄著的機械沒有手腳：發現時往上一彈再前傾，失去目標時左右張望（NE-584）。瞄準時讓出來，槍口不跟著晃。
		_hover_ready.update(delta, _alert_left <= 0.0 and data.relaxed_states.has(String(fsm.current)), 6.0, false, is_telegraphing() or _stun_left > 0.0)
		creature.extra_position += Vector2(0.0, _hover_ready.offset(&"hip_y"))
		creature.extra_rotation += _hover_ready.offset(&"chest")
	if reaction != null:
		creature.extra_rotation += reaction.lean() * facing
	creature.extra_scale = params[2]
	if creature.wreck == null:  # 倒下之後的明暗由殘骸決定
		creature.set_wear(data.color.lerp(Color.WHITE, 1.0).lerp(DAMAGE_WEAR_COLOR.lightened(0.55), DAMAGE_WEAR * _damage_stage))
	creature.animate(delta, _creature_state(), velocity, facing, _creature_aim())


## 依 hit_style 與目前受擊力道算出機械類身體反應的變換：[位移, 旋轉, 縮放]（繪製與零件式外觀共用）。
func _body_kick_params() -> Array:
	if _body_kick <= 0.0:
		return [Vector2.ZERO, 0.0, Vector2.ONE]
	var k := _body_kick
	match data.hit_style:
		"stall":
			return [Vector2(0.0, k * 2.0), _body_kick_dir * k * 0.45 * data.hit_amount, Vector2.ONE]
		"stumble":
			var squash := 1.0 + 0.16 * k
			return [Vector2(_body_kick_dir * k * data.hit_amount * 1.5, 0.0), 0.0, Vector2(squash, 2.0 - squash)]
	return [Vector2(sin(_anim_time * BODY_WOBBLE_HZ) * k * data.hit_amount * 1.5, 0.0), 0.0, Vector2.ONE]


## 依資料建立部位受擊框（頭、核心等弱點）；資料有誤時記錄位置並略過那一筆。
func _build_hurt_parts() -> void:
	for def in data.hurt_parts:
		var id := StringName(str(def.get("id", "")))
		var size := Vector2(def.get("size", Vector2(10, 10)))
		var mult := float(def.get("mult", 1.0))
		if id == &"" or size.x <= 0.0 or size.y <= 0.0 or mult <= 0.0:
			push_error("[Enemy] %s 的 hurt_parts 有無效的部位（id、size、mult）：%s" % [data.id, def])
			continue
		var bone := StringName(str(def.get("bone", "")))
		if bone != &"" and anchor_node(bone) == null:
			push_warning("[Enemy] %s 的部位 %s 找不到骨頭或零件 %s，改用固定位置。" % [data.id, id, bone])
			bone = &""
		var offset := Vector2(def.get("offset", Vector2.ZERO))
		var part := hurtbox.add_part(id, size, offset, mult)
		_parts.append({"box": part, "bone": bone, "offset": offset, "size": size, "mult": mult, "solid": bool(def.get("solid", false))})


## 受擊範圍改用看得見的身體（NE-599）；一片外形都讀不到時記錄下來，維持長方形。資料沒寫外觀的（測試的替身）本來就是長方形。
func _build_outline() -> void:
	if data.rig_skin.is_empty() and data.creature_skin.is_empty():
		return
	var outline := BodyOutline.new()
	if not _fill_outline(outline):
		RigLibrary.report_once("outline:" + data.id, "[Enemy] %s 沒有外形資料，受擊範圍維持長方形（重跑 tools/art/build_hit_shapes.tscn）" % data.id)
		return
	hurtbox.use_outline(outline, _outline_reach(outline))


## 身體由哪些圖組成；程式畫的部位（沒有掛骨頭的）用它自己的框。部位寫 solid 的，開著時它的框也算身體（弱點露在圖的外面）。
func _fill_outline(outline: BodyOutline) -> bool:
	if not outline.add_items(rig.body_items() if rig != null else (creature.body_items() if creature != null else []), data.id):
		return false
	for entry in _parts:
		if entry["bone"] == &"" or entry["solid"]:
			outline.add_box(entry["box"])
	if _wear != null and rig != null:
		for part: StringName in _wear.on_weapon():
			outline.add_strand(_weapon_line.bind(part), null, part)
	return true


## 武器上打得壞的一小塊（瞄準鏡）：part_breaks.json 的 on_weapon 是武器貼圖上的 [x0, y0, x1, y1, 半寬]。壞了就不再擋子彈。
func _weapon_line(out: PackedVector2Array, part: StringName) -> float:
	var line := _wear.weapon_line(part)
	if line.is_empty() or held_weapon != data.rig_weapon:
		return 0.0
	var grip := RigLibrary.vec2(rig.weapon_def().get("grip"))
	var xf := rig.weapon_root().get_global_transform().scaled_local(Vector2.ONE * rig.weapon_scale())
	out.append(xf * (Vector2(line[0], line[1]) - grip))
	out.append(xf * (Vector2(line[2], line[3]) - grip))
	return line[4] * xf.y.length()


## 子彈先擦到握槍的手，但彈道接下來會穿過武器上那一塊（瞄準鏡），也算打中它。
func _shot_through(part: StringName, info: DamageInfo) -> bool:
	var line := PackedVector2Array()
	var half := _weapon_line(line, part)
	if line.size() != 2 or not info.contact_point.is_finite() or info.knockback.is_zero_approx():
		return false
	var end := info.contact_point + info.knockback.normalized() * THROUGH_REACH
	var near := Geometry2D.get_closest_points_between_segments(info.contact_point, end, line[0], line[1])
	return near[0].distance_to(near[1]) <= half


## 武器上那一塊現在在哪裡（世界座標的中點）；沒有或已經壞了是 INF。
func weapon_part_point(part: StringName) -> Vector2:
	var line := PackedVector2Array()
	if _wear != null and rig != null:
		_weapon_line(line, part)
	return (line[0] + line[1]) * 0.5 if line.size() == 2 else Vector2.INF


## 子彈靠近到多近才開始細算：現在的外形，加上手腳伸直、蹲下、轉身會多出來的範圍（左右一樣寬）。
func _outline_reach(outline: BodyOutline) -> Rect2:
	var now := outline.bounds()
	now.position -= global_position
	var room := maxf(now.size.x, now.size.y) * OUTLINE_ROOM + 4.0
	var side := maxf(absf(now.position.x), absf(now.end.x)) + room
	return Rect2(-side, now.position.y - room * 0.5, side * 2.0, now.size.y + room)


## 部位判定每影格跟著骨頭（或固定位置）移動。
func _update_hurt_parts() -> void:
	for entry in _parts:
		var bone: StringName = entry["bone"]
		if bone == &"":
			continue
		var anchor := anchor_node(bone)
		if anchor == null:
			continue
		var offset: Vector2 = entry["offset"]
		var at := anchor.global_position - global_position + Vector2(offset.x * facing, offset.y)
		hurtbox.move_part(entry["box"], at)


## 部位或特效的掛點：骨架外觀找同名骨頭，零件式外觀找同名零件的關節；都沒有回傳 null。
func anchor_node(name_id: StringName) -> Node2D:
	if rig != null:
		return rig.bone(name_id) if rig.has_bone(name_id) else null
	if creature != null:
		return creature.joint_of(String(name_id))
	return null


func _build_rig() -> void:
	rig = CharacterRig.new()
	rig.name = "Rig"
	rig.use_enemy_fill = true
	rig.carried_shield = data.rig_shield
	add_child(rig)
	if not rig.setup(data.rig_skin):
		push_error("[Enemy] %s 的骨架外觀載入失敗：%s，改用程式繪製。" % [data.id, data.rig_skin])
		rig.queue_free()
		rig = null
		return
	hold_weapon(data.rig_weapon)
	rig.enable_turn()
	rig.footstep_db = ENEMY_FOOTSTEP_DB
	# 骨架畫在敵人自身的疊加圖層（預兆線、標記）之下。
	rig.show_behind_parent = true
	_pose_turns += 1
	_pose_turn = _pose_turns
	_rig_input.two_handed = data.rig_two_handed
	_rig_input.shield_forward = data.rig_shield
	_rig_input.run_speed = maxf(40.0, data.move_speed * 2.0)
	_rig_input.ready_profile = CombatReadiness.profile_for(rig.skin_id)
	_rig_input.hit_profile = HitReaction.profile_for(rig.skin_id)
	_rig_input.ready_seed = absi(int(global_position.x) / 7 + int(global_position.y) / 16)  # 同一個人每次一樣，站在旁邊的不一樣
	_build_held()


var _held_art: Node2D  ## 手上拿的東西畫在這一層；沒有要畫的敵人第一次畫完就拿掉
var _palm := Vector2.ZERO  ## 掌心離手腕多遠（手骨的本地座標）


func _build_held() -> void:
	_palm = rig.hand_grip_offset(&"hand_front")
	var hand := rig.contact_part(&"hand_front")
	if _palm == Vector2.ZERO and hand != null and hand.texture != null:
		var at := rig.hand_source_point(&"front", hand.texture.get_size() * PALM)
		_palm = at if at.is_finite() else Vector2.ZERO
	_held_art = Node2D.new()
	_held_art.name = "Held"
	_held_art.z_index = rig.z_index + rig.held_draw_z(&"front")
	_held_art.draw.connect(func() -> void: _draw_held(_held_art))
	add_child(_held_art)


## 前手的掌心（本地座標）；沒有骨架時是身體前方的預設位置。
func _hand_point() -> Vector2:
	var hand := rig.bone(&"hand_front") if rig != null else null
	return to_local(hand.to_global(_palm)) if hand != null else Vector2(facing * 6.0, -data.body_size.y * 0.55)


## 前臂朝哪裡。
func _hand_dir() -> Vector2:
	var hand := rig.bone(&"hand_front") if rig != null else null
	var forearm := rig.bone(&"arm_front_lower") if rig != null else null
	if hand != null and forearm != null and hand.global_position.distance_to(forearm.global_position) > 0.01:
		return (hand.global_position - forearm.global_position).normalized()
	return Vector2(facing, 0.3).normalized()


## 手上拿的東西。沒有覆寫的敵人不需要這一層。
func _draw_held(_on: CanvasItem) -> void:
	if _held_art != null:
		_held_art.queue_free()
		_held_art = null


## 姿勢變了：自己畫的東西與手上的東西一起重畫。
func redraw_look() -> void:
	if not _bare or debug_hurtboxes:
		queue_redraw()
	if _held_art != null:
		_held_art.queue_redraw()


## 換手上的武器外觀；空字串＝空手。
func hold_weapon(id: String) -> void:
	held_weapon = id
	if rig != null:
		rig.set_weapon(id)


var _arriving := false


## 新的區域畫面還沒淡入：先擺好站著的姿勢。還沒跑過物理，這時查不到腳下有地。
func arrive() -> void:
	if rig == null or _dying or rig.out_of_view(ARRIVE_MARGIN):
		return
	_arriving = true
	_drive_rig(get_physics_process_delta_time())
	_arriving = false
	redraw_look()


func _drive_rig(delta: float) -> void:
	if rig == null:
		return
	_rig_input.velocity = velocity
	_rig_input.grounded = is_on_floor() or not data.uses_gravity or _arriving
	# 站著挨打被頂起兩三像素，腳還算踩著；剛挨打那一格反應還沒開始，看上一格是不是站著。
	var hopping := rig.animator.reaction.hopping() or (_rig_input.hurt and _rig_input.on_floor and rig.animator.reaction.has_profile())
	_rig_input.on_floor = _rig_input.grounded or (hopping and not _flight.active)
	_rig_input.read_floor(global_position, is_on_floor())
	_rig_input.thrown = _flight.pose() != &""
	_rig_input.facing = facing
	_rig_input.foot_room = _standing_room(delta)
	_rig_input.aim_dir = _rig_aim()
	_bound_w = move_toward(_bound_w, 1.0 if bound else 0.0, delta * BOUND_SPEED)
	if _bound_w > 0.0:
		_rig_input.aim_dir = _rig_input.aim_dir.slerp(Vector2(facing * 0.6, 0.8), _bound_w)
	if reaction != null and reaction.aim().is_finite():
		_rig_input.aim_dir = reaction.aim()
	_rig_input.staggered = _stun_left > 0.0 and not _hushed
	_rig_input.gun_tucked = not _shove_rule.is_empty() and GunShove.too_close(self, _shove_rule, GunShove.LET_OFF if _rig_input.gun_tucked else 0.0)
	_rig_input.stagger_left = maxf(0.0, _stun_left) if _rig_input.staggered else 0.0
	_rig_input.relaxed = _alert_left <= 0.0 and data.relaxed_states.has(String(fsm.current))
	_rig_input.ready_yields = is_telegraphing()  # 開始瞄準就把手讓出來，預警的雷射不會跟著晃
	_rig_input.ready_brace = telegraph_progress() if is_telegraphing() else 0.0
	_rig_input.ready_locked = _aim_locked and is_telegraphing()
	_rig_input.dead = _dying
	_update_rig_action()
	_rig_state(_rig_input)
	_rig_wait += delta
	if rig.facing != facing and _posed and rig.turn != null and (_turn_waits or not rig.turn.is_active()):
		_turn_waits = _turn_waits or _turn_can_wait()
	if _turn_waits or _pose_can_wait():
		return
	rig.animate(_rig_wait, _rig_input)
	_rig_wait = 0.0
	_posed = true
	_rig_input.clear_recoil()
	_rig_input.hurt = false


## 停頓中（Fx 每個畫面影格呼叫）：剛挨打的人已經開始變姿勢、身體小抖（NE-598）；位置、判定與動作的時間都停著。
## 沒有中招反應資料的回傳假，由 Fx 抖整個人的畫面。
func present_frozen(delta: float) -> bool:
	if creature != null:
		creature.advance_jolt(delta)
	if rig == null or _rig_input.hit_profile == &"":
		return false
	var flying := _flight.pose() != &""
	if not (_rig_input.hurt or rig.animator.reaction.active() or flying):
		return true
	if rig.turn != null:
		rig.turn.restore()
	if flying:
		_flight.tick_pose(delta)
		_update_rig_action()
		_rig_input.on_floor = false
		_rig_input.thrown = true
	_rig_input.stagger_left = maxf(0.0, _stun_left) if not _hushed else 0.0
	_rig_input.staggered = _rig_input.stagger_left > 0.0
	_rig_input.frozen = delta
	rig.animate(delta if flying else 0.0, _rig_input)
	_rig_input.frozen = 0.0
	_rig_input.hurt = false
	_present_turn(0.0)
	redraw_look()
	return true


## 轉身的樣子（NE-590）最後才畫。出手的那一刻上半身立刻到位；畫面外的不演。
func _present_turn(delta: float) -> void:
	if rig == null or rig.turn == null:
		return
	_turn_delta += delta
	if _turn_waits:
		return
	if rig.turn.will_show():
		if rig.out_of_view(0.0):
			rig.turn.finish()
		elif _rig_input.action != &"" and not is_telegraphing() and not rig.animator.is_lying():  # 趴著爬不是出招，整個人用手撐著轉
			rig.turn.snap_upper()
	rig.present_turn(_turn_delta, _rig_input, &"flick" if is_telegraphing() else &"stand")
	_turn_delta = 0.0


## 同時轉身的人滿 SMOOTH_TURNS 個就輪流畫，每格最多約這麼多人，其他人停在上一格的樣子等下一輪；人少時每格都畫。
func _turn_can_wait() -> bool:
	var tick := Engine.get_physics_frames()
	if tick != _turn_tick:
		_turned_before = _turning if tick == _turn_tick + 1 else 0
		_turning = 0
		_turn_tick = tick
	_turning += 1
	if _dying or data.is_boss or is_telegraphing() or _rig_input.action != &"" or _stun_left > 0.0:
		return false
	if _turned_before < SMOOTH_TURNS:
		return _turning >= SMOOTH_TURNS
	return (tick + _pose_turn) % maxi(2, ceili(float(_turned_before) / SMOOTH_TURNS)) != 0


const SMOOTH_TURNS := 3
static var _turn_tick := -1
static var _turning := 0  ## 這一格有幾個人在轉
static var _turned_before := 0  ## 上一格有幾個人在轉
var _turn_waits := false
var _turn_delta := 0.0


static var _pose_turns := 0
var _pose_turn := 0  ## 每個敵人錯開，不會全擠在同一格算
var _rig_wait := 0.0
var _posed := false  ## 剛出現的第一格一定要算，不能露出還沒擺姿勢的樣子


## 沒在攻擊、挨打或轉身的敵人不必每格算姿勢（NE-581）：畫面外的四格一次，站著的兩格一次。
## 沒算的時間留給下一次一起算，動作快慢不變。走路的每格都算：少算一格，踩著地的腳就會來回滑。
func _pose_can_wait() -> bool:
	var turn := Engine.get_physics_frames() + _pose_turn
	if not _posed or turn % 4 == 0 or _dying or data.is_boss or rig.facing != facing or is_telegraphing():
		return false
	if rig.animator != null and rig.animator.is_gun_knocked():
		return false  # 瞄準每格都把被打偏的槍轉回去算，少畫一格槍就上下跳
	if _rig_input.action != &"" or _rig_input.hurt or _rig_input.staggered or _rig_input.recoil > 0.0 or _rig_input.landed > 0.0:
		return false
	if rig.out_of_view(0.0):
		return true
	return turn % 2 != 0 and _rig_input.on_floor and velocity.is_zero_approx()


# ---------------------------------------------------------------------------
# 可覆寫的掛鉤
# ---------------------------------------------------------------------------

@abstract func _setup_states() -> void


func _uses_activation_culling() -> bool:
	return true


func _guard(_info: DamageInfo) -> Hurtbox.Guard:
	return Hurtbox.Guard.NONE


## 專屬特效：狀態一變就播進入特效、依移動距離播腳步。
func _tick_vfx() -> void:
	if vfx == null or vfx.is_empty():
		return
	if fsm.current != _vfx_state:
		_vfx_state = fsm.current
		vfx.play_state(_vfx_state, global_position, _center(), _muzzle())
	vfx.tick_step(global_position, velocity, is_on_floor())


## 目前狀態有沒有對應的專屬動作（EnemyData.rig_actions）：有就依停留時間播放進度，沒有就清掉。
func _update_rig_action() -> void:
	var staged := entrance != null and entrance.playing
	var action := entrance.pose() if staged else StringName(str(data.rig_actions.get(String(fsm.current), "")))
	if _flight.pose() != &"":
		_rig_input.action = _flight.pose()
		_rig_input.action_t = _flight.pose_progress()
		return
	if _pat_left > 0.0 and _stun_left <= 0.0:
		_rig_input.action = PAT_POSE
		_rig_input.action_t = 1.0 - _pat_left / _pat_time
		return
	if reaction != null:
		_rig_input.action = reaction.pose
		_rig_input.action_t = reaction.pose_progress()
		return
	if _swing_stopped >= 0.0 and _blow_slide <= 0.0 and (_blow_left > 0.0 or fsm.is_in(&"windup") or (fsm.is_in(&"strike") and fsm.time_in_state < 0.03)):
		_rig_input.action = StringName(str(data.rig_actions.get("windup", "")))
		_rig_input.action_t = _swing_stopped
		_rig_input.staggered = false
		return
	_swing_stopped = -1.0
	if _blow_left > 0.0:
		var strike := str(data.rig_actions.get("strike", ""))
		_rig_input.action = StringName(str(data.rig_actions.get("recover", strike)) if _blow_slide > 0.0 else strike)
		_rig_input.action_t = (1.0 - _blow_left / _blow_slide) * BLOW_THROUGH if _blow_slide > 0.0 else 0.0
		_rig_input.staggered = false
		return
	_rig_input.action = action
	if action == &"":
		_rig_input.action_t = 0.0
		return
	var actions: Variant = RigLibrary.load_json(HumanoidAnimator.ACTIONS_PATH).get("actions", {})
	var duration := 0.5
	if typeof(actions) == TYPE_DICTIONARY and (actions as Dictionary).has(String(action)):
		duration = maxf(0.05, float(((actions as Dictionary)[String(action)] as Dictionary).get("duration", 0.5)))
	_rig_input.action_t = clampf((entrance.pose_time() if staged else fsm.time_in_state) / duration, 0.0, 1.0)


## （可選）骨架動畫輸入的補充（例如蓄力時蹲下），每影格在播放動畫前呼叫。
func _rig_state(_input: RigInput) -> void:
	pass


## 先扣護盾，再交給子類別的格擋判定。
func _guard_with_shield(info: DamageInfo) -> Hurtbox.Guard:
	if info.launch != null and LaunchedBody.can_throw(data):
		return _burst_guard(info)
	if shield > 0:
		shield -= 1
		_show_shield_hit(info)
		Sfx.play(&"enemy_shield_break" if shield == 0 else &"enemy_shield_absorb", -6.0 if shield == 0 else -4.0)
		return Hurtbox.Guard.BLOCK
	return _guard(info)


## 重彈打在盾上：盾與護盾都擋不住，連人一起飛（NE-593）。
func _burst_guard(info: DamageInfo) -> Hurtbox.Guard:
	if shield > 0 or _guard(info) != Hurtbox.Guard.NONE:
		shield = 0
		Fx.impact(_center(), Vector2(-signf(info.knockback.x), -0.3), Palette.WARNING, 8)
		Sfx.play(&"enemy_shield_break", -5.0)
	return Hurtbox.Guard.NONE


@abstract func _draw_body(color: Color) -> void


func _rig_aim() -> Vector2:
	return Vector2(facing, 0.05).normalized()


func _show_telegraph() -> void:
	pass


## 登場演到 pose 這個動作時每個物理格呼叫（t＝這個動作演了幾秒）：動作不在骨架或零件動畫裡的機器在這裡補（探頭、電弧、塵土）。
func _act_out(_pose: StringName, _t: float, _delta: float) -> void:
	pass


const BOUND_SPEED := 6.0  ## 被捲住之後槍口多快垂下來（每秒走完幾次）
const BLADE_TUCK := 1.1  ## 手臂垂下時，刀往身後斜多少（弧度，0＝垂直向下）


## 手上的長刀朝哪裡：手臂垂著時刀往身後收，不從兩腿中間伸出來；手舉起來就順著前臂 along（NE-627）。
func _blade_carry(along: Vector2) -> Vector2:
	return along.slerp(Vector2(-facing * sin(BLADE_TUCK), cos(BLADE_TUCK)), smoothstep(0.6, 0.95, along.y))


func _draw_overlay() -> void:
	_bare = rig != null and creature == null and not debug_hurtboxes  # 骨架自己會畫，這一層沒有東西


var _bare := false  ## 骨架之外沒有東西要畫：不必每格重畫一次空的（NE-581）


## （可選）零件式外觀之外補畫的發光（眼睛、導航燈）。
func _draw_creature_extras() -> void:
	pass


func _on_hit(_info: DamageInfo) -> void:
	pass


## 被暈眩時呼叫：子類別應切回安全狀態，避免暈眩結束後立刻出手。
func _on_stunned() -> void:
	pass


func _on_defeated(_info: DamageInfo) -> void:
	pass


## 部位快壞了：要讓人看得出來（data/combat/part_breaks.json）。
func _on_limb_worn(_part: StringName, _bone: StringName) -> void:
	pass


## 部位壞了：換一種打法。每個部位只會呼叫一次，最後一擊打死的不呼叫。
func _on_limb_broken(_part: StringName, _bone: StringName, _info: DamageInfo) -> void:
	pass


## 倒下多久之後開始淡出（秒）。
static func corpse_time(fall_time: float) -> float:
	return maxf(fall_time, clampf(fall_time + CORPSE_REST, RIG_DEATH_TIME, CORPSE_GONE - CORPSE_FADE))


## 被打壞的地方讓牠直接掉下來：剩下的生命一次扣完，走平常的死法，掉落與計數只算一次。
func fall_apart(change: Dictionary, info: DamageInfo) -> void:
	if _dying:
		return
	_wreck_change = change
	var last := DamageInfo.create(health.current, Combat.Team.PLAYER, &"crash_down", info.knockback)
	last.bone = info.bone
	last.bypass_guard = true
	last.ignore_invulnerability = true
	hurtbox.receive(last)


## 失去動力的機器：身體由 EnemyWreck 演，停穩之後它會叫 fade_wreck()。
func _begin_wreck(info: DamageInfo) -> void:
	var spec := creature.wreck_spec.merged(_wreck_change, true)
	var push := info.knockback if info != null else Vector2.ZERO
	var kick := signf(push.x)
	var from := velocity.limit_length(WRECK_CARRIES) + (push * data.knockback_scale * 0.25).limit_length(WRECK_CARRIES * 0.5)
	_wreck = EnemyWreck.new(self, spec, info.bone if info != null else &"", from, kick)
	velocity = Vector2.ZERO


func fade_wreck(lies: float) -> void:
	if _death_tween != null:
		return
	_death_tween = create_tween()
	_death_tween.tween_interval(lies)
	_death_tween.tween_property(self, "modulate:a", 0.0, CORPSE_FADE)
	_death_tween.tween_callback(queue_free)


## 這個敵人自己的死亡演出（爆開、閃光）；會飛的等砸到地才演。
func burst_apart() -> void:
	var center := _center()
	if vfx != null and not vfx.is_empty():
		vfx.play_death(center, global_position, self, rig)
	else:
		Fx.burst(center, data.color, 16, 170.0, 0.45)
		Fx.flash_light(center, data.color, 70.0, 1.2, 0.25)


func _play_death() -> void:
	if _wreck != null:
		_register_corpse()
		return
	_death_tween = create_tween()
	if rig != null:
		# 骨架角色：倒地動畫播完後淡出。
		_death_tween.tween_interval(corpse_time(rig.fall_time()))
		_death_tween.tween_property(self, "modulate:a", 0.0, CORPSE_FADE)
		_register_corpse()
	else:
		_death_tween.tween_property(self, "modulate:a", 0.0, CORPSE_FADE)
	_death_tween.tween_callback(queue_free)


## 登記屍體；同時倒在場上的超過上限時，最舊的快速淡出。
func _register_corpse() -> void:
	for i in range(_corpses.size() - 1, -1, -1):
		if not is_instance_valid(_corpses[i]):
			_corpses.remove_at(i)
	_corpses.append(self)
	while _corpses.size() > MAX_CORPSES:
		_corpses.pop_front()._fade_corpse_now()


func _fade_corpse_now() -> void:
	if _death_tween != null:
		_death_tween.kill()
	_death_tween = create_tween()
	_death_tween.tween_property(self, "modulate:a", 0.0, CORPSE_FAST_FADE)
	_death_tween.tween_callback(queue_free)


# ---------------------------------------------------------------------------
# 主迴圈
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if rig != null and rig.turn != null:
		_turn_waits = rig.turn.is_active() and _turn_can_wait()
		if not _turn_waits:
			rig.turn.restore()  # 判定、瞄準與出招照擺好的姿勢算，不看轉到一半的樣子
	if _dying:
		if rig != null:
			if not _flight.active:
				velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
			if data.uses_gravity and not is_on_floor():
				velocity.y = minf(velocity.y + _gravity * delta, MAX_FALL_SPEED)
			if _flight.active:
				_flight.before_move(delta)
			elif data.uses_gravity:
				_corpse_ledge.tick(delta, self, rig, _rig_input)
			move_and_slide()
			if _flight.active:
				_flight.after_move()
			if _corpse_rest.resting(self):
				rig.hold()
			else:
				_drive_rig(delta)
				_corpse_rest.watch(rig)
				redraw_look()  # 手上的刀、鉤子跟著手倒下，不留在半空
		elif _wreck != null:
			_wreck.tick(delta)
			redraw_look()
		elif creature != null and creature.motion() != null:
			_drive_creature(delta)  # 四足動作層有倒地的動作（NE-532）；其他零件式生物照舊停在原姿勢
			queue_redraw()  # 脖子上的斷鍊跟著身體倒下，不留在半空
		return
	_anim_time += delta
	_flash_left = maxf(0.0, _flash_left - delta)
	_alert_left = maxf(0.0, _alert_left - delta)
	_alert_flash = maxf(0.0, _alert_flash - delta)
	_lure_left = maxf(0.0, _lure_left - delta)
	_hurt_voice_left = maxf(0.0, _hurt_voice_left - delta)
	_body_kick = maxf(0.0, _body_kick - BODY_KICK_DECAY * delta)
	_tick_damage_fx(delta)
	_tick_shock(delta)
	_poise_load = maxf(0.0, _poise_load - POISE_RECOVER * delta)
	_reaction_grace_left = maxf(0.0, _reaction_grace_left - delta)
	_shove_left = maxf(0.0, _shove_left - delta)
	dragged_left = maxf(0.0, dragged_left - delta)
	_pat_left = maxf(0.0, _pat_left - delta)
	if _status != null:
		_status.tick(delta)
		if _dying:
			return
	if _blow_left > 0.0:
		_blow_left -= delta
		velocity.x = 0.0 if _blow_left > 0.0 else _blow_push
		if _blow_left <= 0.0:
			_blow_released()
	if _stop_due > 0.0 and _stun_left <= 0.0 and not _flight.active:
		_stop_wait -= delta
		if _stop_wait <= 0.0 and _flinch_left <= 0.0:
			_begin_stop()
	_flight.tick(delta)
	if data.uses_gravity and not is_on_floor():
		velocity.y = minf(velocity.y + _gravity * delta, MAX_FALL_SPEED)
	if _flight.active:
		_flight.before_move(delta)
	elif _stun_left > 0.0:
		_stun_left -= delta
		velocity.x = move_toward(velocity.x, _giving_way(), 600.0 * delta)
		if not data.uses_gravity:
			velocity = velocity.move_toward(Vector2(_giving_way(), 0.0), 600.0 * delta)
	elif _flinch_left > 0.0:
		# 畏縮：動作暫停（預兆與狀態計時一起停），之後從原處繼續。
		_flinch_left -= delta
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		if not data.uses_gravity:
			velocity = velocity.move_toward(Vector2.ZERO, 600.0 * delta)
	elif _blow_left <= 0.0:
		_telegraph_left = maxf(0.0, _telegraph_left - delta)
		if rig != null and rig.animator != null and rig.animator.is_gun_knocked():
			rig.refresh_weapon_aim(_rig_input)  # 槍被打開只是畫面：瞄準與開火照沒被打開的槍口算
		if entrance == null or not entrance.tick(delta):
			if reaction == null and not _shove_rule.is_empty() and _can_shove() and GunShove.too_close(self, _shove_rule):
				PartReaction.start(self, _shove_rule, null)
			if reaction != null:
				reaction.tick(delta)
			else:
				fsm.tick(delta)
			_hold_at_hazard_edge()
	_tick_alert_voice(delta)
	_tick_vfx()
	_update_telegraph_light(delta)
	move_and_slide()
	if _nudge_left != 0.0:
		var step := clampf(_nudge_left, -_nudge_speed * delta, _nudge_speed * delta)
		_nudge_left -= step
		move_and_collide(Vector2(step, 0.0))
	if _flight.active:
		_flight.after_move()
	_drive_rig(delta)
	_drive_creature(delta)
	if _telegraph_left > 0.0:
		_telegraph_glint()
	_show_telegraph()
	_show_condition()
	if not _turn_waits:
		_update_hurt_parts()
	elif rig.facing != facing:  # 畫面晚一點才開始轉，受擊框照樣馬上換邊
		var shown := rig.facing
		rig.facing = facing
		_update_hurt_parts()
		rig.facing = shown
	_present_turn(delta)
	redraw_look()


func _draw() -> void:
	if data == null:
		return
	if rig == null and creature == null:
		var color := LightKit.glow(data.color.lerp(Palette.WHITE, MACHINE_FLASH_WHITE), MACHINE_FLASH_GLOW) if _flash_left > 0.0 				else data.color.lerp(DAMAGE_WEAR_COLOR, DAMAGE_WEAR * _damage_stage)
		_apply_body_kick_transform()
		_draw_body(color)
		draw_set_transform(Vector2.ZERO)
	elif creature != null:
		_draw_creature_extras()
	_draw_overlay()
	if rig == null:
		_draw_held(self)
	var top := -data.body_size.y - 8.0
	_draw_hurtbox_debug()


## 機械類敵人的身體反應：依 hit_style 讓整個外觀震動、傾斜下沉或踉蹌壓扁（每影格只改繪製變換，不配置物件）。
func _apply_body_kick_transform() -> void:
	if _body_kick <= 0.0:
		return
	var params := _body_kick_params()
	draw_set_transform(params[0], params[1], params[2])


## 損傷階段：生命比例降到 damage_states 的第幾個門檻以下（0＝完好）；進入新階段時噴一小團火花。
func _update_damage_stage() -> void:
	if rig != null or data.damage_states.is_empty() or health.current <= 0:
		return
	var ratio := health.ratio()
	var stage := 0
	for threshold in data.damage_states:
		if ratio <= threshold + 0.0001:
			stage += 1
	if stage > _damage_stage:
		_damage_stage = stage
		_damage_fx_left = 0.0
		Fx.sparks(_center(), Palette.WARNING, 5, 130.0, 0.3)


## 受損的機械持續冒煙與漏電（越嚴重越密，克制的數量）。
## 電還在身上的機器：整台左右發抖、一小口一小口冒煙，看得出是被電到不是被打到。
func _tick_shock(delta: float) -> void:
	if _dying or rig != null or _status == null or not _status.has(HitStatusData.Kind.SHOCK) or not _status.is_machine():
		return
	_body_kick = maxf(_body_kick, SHOCK_SHAKE)
	_shock_in -= delta
	if _shock_in > 0.0:
		return
	_shock_in = SHOCK_EVERY
	_body_kick_dir = -_body_kick_dir
	if creature != null:
		creature.jolt(false, SHOCK_SHAKE)
	if randf() < 0.45:
		Fx.smoke(_center() + Vector2(randf_range(-0.35, 0.35) * data.body_size.x, -data.body_size.y * 0.4), 1, 4.0, 0.8, 9.0, SHOCK_SMOKE)


func _tick_damage_fx(delta: float) -> void:
	if _damage_stage <= 0 or _dying:
		return
	_damage_fx_left -= delta
	if _damage_fx_left > 0.0:
		return
	var interval: float = DAMAGE_SMOKE_INTERVAL[mini(_damage_stage, DAMAGE_SMOKE_INTERVAL.size() - 1)]
	if interval <= 0.0:
		return
	_damage_fx_left = interval * randf_range(0.8, 1.3)
	var at := _center() + Vector2(randf_range(-0.3, 0.3) * data.body_size.x, -data.body_size.y * 0.2)
	Fx.smoke(at, 1, 4.0, 0.9, 8.0)
	if _damage_stage >= 2:
		Fx.sparks(at, Palette.WARNING, 2, 90.0, 0.25)


## 開發檢查時（debug_hurtboxes）畫出每個部位的受擊框：弱點黃色、其他青色。平常不畫任何標記：
## 頭部是弱點不需要另外標示，特殊的弱點（外露的核心…）由它自己的外觀表示。
func _draw_hurtbox_debug() -> void:
	if _dying or not debug_hurtboxes:
		return
	for entry in _parts:
		var box: Hurtbox = entry["box"]
		if not box.enabled:
			continue  # 現在不存在的部位（例如打壞脫落的砲塔）不畫，免得看起來還打得到
		var size: Vector2 = entry["size"]
		var mult: float = entry["mult"]
		draw_rect(Rect2(box.shape_offset() - size * 0.5, size), Color(1.0, 0.9, 0.2, 0.9) if mult > 1.0 else Color(0.2, 1.0, 0.9, 0.9), false, 1.0)


## 護盾與可以終結的樣子：護盾是貼著身體、到腳邊為止的能量薄膜，層數越多越亮。
func _show_condition() -> void:
	if _dying:
		return
	if shield > 0:
		var half := data.body_size * Vector2(0.95, 0.62)
		telegraph_fx().shell(_center() - Vector2(0.0, data.body_size.y * 0.08), half, 0.65 + 0.12 * shield + 0.1 * sin(_anim_time * 6.0))
	if _is_finishable:
		# 撐不住了，可以終結：身上的線路外露放電。
		var beat := 0.7 + 0.3 * sin(_anim_time * 14.0)
		var reach := data.body_size * 0.35
		telegraph_fx().arc(_center() - reach, _center() + reach, beat, Palette.CYAN, 7.0)
		telegraph_fx().charge(_center(), 0.6 * beat, Palette.CYAN, 10.0)
	if _alert_flash > 0.0 and not is_telegraphing() and not _glint_hidden():
		# 被引來了：眼睛先亮一下，之後看姿勢就知道。
		telegraph_fx().glint(_eye_point(), sin(PI * _alert_flash / ALERT_FLASH_TIME), _eye_color(), EYE_GLOW)


# ---------------------------------------------------------------------------
# 受擊、破防、死亡
# ---------------------------------------------------------------------------

## A completed original world action may supply a channel without a death.
## Ordinary enemies have no result; legacy death-channel enemies retain theirs.
func completed_channel() -> StringName:
	if is_dying() and has_method("_gate_channel"):
		return StringName(call("_gate_channel"))
	return &""


func is_dying() -> bool:
	return _dying


## 已經損失的血量（持久世界保存用）。
func lost_health() -> int:
	return maxi(0, health.max_health - health.current) if health != null else 0


## 還原先前受的傷（持久世界）：至少留 1 點血，不會一出場就死。要在加入場景樹（_ready）之後呼叫。
func restore_lost_health(lost: int) -> void:
	if health == null or lost <= 0 or _dying:
		return
	health.current = clampi(health.max_health - lost, 1, health.max_health)
	if rig != null:
		rig.set_armor_ratio(health.ratio(), false)
	health.health_changed.emit(health.current, health.max_health)


## 身上的東西被打壞、換了打法沒有（NE-649）：0 是原樣，其他數字由各種敵人自己定。離開再回來、讀檔後用 restore_habit 接著打。
func habit() -> int:
	return 0


func restore_habit(_habit: int) -> void:
	pass


## 被警報引來：seconds 秒內偵測範圍變大、巡邏改為往 point 聚集（取較長的戒備時間）。
func raise_alert(point: Vector2, seconds: float) -> void:
	if _dying:
		return
	if _alert_left <= 0.0:
		_alert_flash = ALERT_FLASH_TIME
	_alert_left = maxf(_alert_left, seconds)
	_alert_point = point


func is_alerted() -> bool:
	return _alert_left > 0.0


## 被誘餌吸引（NE-404）：還沒進入戰鬥的敵人走到 point 盯著看 seconds 秒（取較長的）；這段時間只看得到面前，
## 背後的人看不到、面前只看得到一半遠。已經在戰鬥、被打到或看到玩家就不理會。回傳有沒有被吸引。
func lure_to(point: Vector2, seconds: float) -> bool:
	if _dying or is_engaged() or not is_finite(seconds) or seconds <= 0.0:
		return false
	_lure_left = maxf(_lure_left, seconds)
	_alert_point = point
	return true


func is_lured() -> bool:
	return _lure_left > 0.0


## 進入戰鬥（看到玩家或被警報引來）時出一聲「發現」；放鬆 ALERT_VOICE_REARM 秒後再被發現才會再響（BG-130）。
func _tick_alert_voice(delta: float) -> void:
	_notice_left = maxf(0.0, _notice_left - delta)
	if is_engaged():
		_notice_left = NOTICE_SECONDS
		_relaxed_for = 0.0
		if not _alert_voiced:
			_alert_voiced = true
			CharacterSounds.play(data.id, &"alert", -6.0)
	elif _alert_voiced:
		_relaxed_for += delta
		_alert_voiced = _relaxed_for < ALERT_VOICE_REARM


## 是否進入戰鬥：還活著，而且被警報引來、守著玩家，或不在放鬆的狀態（巡邏、待機、潛行以外）。背景音樂依此切換戰鬥曲。
func is_engaged() -> bool:
	return not _dying and health.current > 0 and (_alert_left > 0.0 or _guarding or not data.relaxed_states.has(String(fsm.current)))


## 支援型敵人替這個敵人加護盾（上限 MAX_SHIELD 層）。
func add_shield(layers: int) -> void:
	if _dying:
		return
	shield = mini(MAX_SHIELD, shield + maxi(0, layers))


func can_be_finished() -> bool:
	return _is_finishable and not _dying


func is_stunned() -> bool:
	return _stun_left > 0.0


## 還沒站穩：暈著，或剛被打得畏縮、踉蹌（到能再次被打斷之前都算）。
func is_reeling() -> bool:
	return is_stunned() or _reaction_grace_left > 0.0


## 由玩家終結技呼叫：直接擊殺並計為終結。
func execute_finisher() -> void:
	if not can_be_finished():
		return
	var info := DamageInfo.create(health.current, Combat.Team.PLAYER, &"finisher")
	info.is_finisher = true
	info.ignore_invulnerability = true
	info.bypass_guard = true
	info.origin = global_position
	health.take_damage(info)


## 停手這麼久（不管原本還要多久）：正在瞄準的那一下取消。
func hush_for(seconds: float) -> void:
	if not is_stunned():
		_drop_telegraph()
		_on_stunned()
	_stun_left = seconds
	_hushed = true


## 頭目登場時，追進來的人不能站在主角身上（NE-577）：退到隔開一個人的距離；背後是牆就換邊。
func _giving_way() -> float:
	var target := _target()
	if not _hushed or target == null:
		return 0.0
	if is_on_floor():
		for side: float in [-1.0, 1.0]:
			if not _ground_under(side * EDGE_ROOM):
				return -side * 60.0 if _ground_under(-side * (EDGE_ROOM + 6.0)) else 0.0
	var gap := global_position.x - target.global_position.x
	if absf(gap) >= GIVE_WAY_GAP:
		_give_way = 0
		return 0.0
	if _give_way == 0:
		_give_way = 1 if gap > 0.0 else -1
	elif is_on_wall() and get_wall_normal().x * _give_way < 0.0:
		_give_way = -_give_way
	facing = _give_way
	if is_on_floor() and not _ground_under(_give_way * (EDGE_ROOM + 6.0)):
		return 0.0   # 平台不夠寬：退到邊上就好
	return _give_way * maxf(60.0, data.move_speed)


## 正要打過來的武器：[手, 尖端]（世界座標）；沒有在打、或手上沒有會被架住的東西，就是空的。
func incoming_weapon() -> PackedVector2Array:
	return PackedVector2Array()


## 還沒判定，武器已經揮到架好的刀上：姿勢停在這裡，不穿過去（NE-654）。判定照原本的時間。
func stop_swing() -> void:
	if _swing_stopped < 0.0 and fsm.is_in(&"windup"):
		_swing_stopped = _rig_input.action_t


## 架住了但兩件武器還沒貼在一起：再往下壓一點，不懸在半空。
func press_swing(delta: float) -> void:
	if _swing_stopped >= 0.0:
		_swing_stopped = minf(1.0, _swing_stopped + delta * BLOW_PRESS)


## 這一擊被武器架住：停在碰到的那個姿勢，放開時用 push 的速度退開。slides＝被撥開，武器帶著人往下滑過去。
func hold_blow(seconds: float, push: float, slides := false) -> void:
	if incoming_weapon().is_empty():
		return
	_blow_left = seconds
	_blow_push = push
	_blow_slide = seconds if slides else 0.0


func is_blow_held() -> bool:
	return _blow_left > 0.0 and not _dying


## 架住的武器放開了：這一擊不再打下去。
func _blow_released() -> void:
	pass


## 讓敵人暈眩（停止 AI）。
func stun(seconds: float) -> void:
	_stun_left = maxf(_stun_left, seconds)
	_hushed = false
	_drop_telegraph()
	if reaction != null:
		reaction.stunned()
	_on_stunned()


func _on_damaged(info: DamageInfo) -> void:
	if info.over_time:
		_flash_left = FLASH_TIME * 0.5
		_update_damage_stage()
		_check_finishable()
		return
	_hide_glints(info)
	if info.status != null and health.current > 0:
		status_effects().take(info.status, info)
	_lure_left = 0.0
	EnemyEntrance.note_fight()
	if entrance != null:
		entrance.interrupt()
	if _hurt_voice_left <= 0.0:
		_hurt_voice_left = HURT_VOICE_INTERVAL
		CharacterSounds.play(data.id, &"hurt", -4.0)
	if info.weak_hit:
		_weak_point_feedback(info)
	var tier := _resolve_hit_tier(info) if health.current > 0 else HitTier.LIGHT
	if creature != null:
		creature.flash(_struck_from(info))
		# 四足動作層（NE-532）：頭與尾往受力方向晃一下（受力方向換成面向座標）。
		creature.hit_impulse(signf(info.knockback.x) * float(facing) if info.knockback.x != 0.0 else -1.0, 1.0 if tier == HitTier.LIGHT else 2.0)
		creature.jolt(HitReaction.is_living(data.creature_skin), maxf(JOLT_LEAST, BODY_KICK_BY_TIER[tier]))
	if rig == null:
		_body_kick = maxf(_body_kick, BODY_KICK_BY_TIER[tier])
		_body_kick_dir = -1.0 if info.knockback.x < 0.0 else 1.0
		if tier != HitTier.LIGHT and data.hit_style == "stall" and not data.uses_gravity:
			velocity.y += STALL_DROP * (1.0 if tier == HitTier.FLINCH else 1.6)
		queue_redraw()  # 頓幀凍結期間不會跑主迴圈，要先要求重畫，受擊的第一格才看得到反應
	_update_damage_stage()
	_flash_left = FLASH_TIME
	_show_hit(info)
	Spatter.hit(self, info, tier if health.current > 0 else 3, HitSurface.of(hurtbox, info))
	if rig != null:
		rig.flash(0.5 if tier == HitTier.LIGHT else 1.0, Color.WHITE, _struck_from(info))
		rig.set_armor_ratio(health.ratio())
		_feel_hit(info, tier, false)
		_rig_input.hurt_scale = [LIGHT_HURT_SCALE, FLINCH_HURT_SCALE, STAGGER_HURT_SCALE][tier] * clampf(HURT_POISE / maxf(0.1, data.poise), HURT_LEAST, 1.0)
		_rig_input.hurt_hold = HURT_HOLD[tier]
	if info.knockback != Vector2.ZERO and data.knockback_scale > 0.0:
		velocity += info.knockback * data.knockback_scale
	if not _check_finishable() and health.current > 0:
		_apply_hit_tier(tier, info)
	if health.current > 0 and not data.is_boss and not info.environmental and not is_engaged() and _target() != null:
		raise_alert(_target().global_position, HIT_ALERT_SECONDS)
	if info.launch != null:
		_take_launch(info)
	_on_hit(info)
	if _wear != null and health.current > 0 and _parts_can_break():
		_wear_part(info)


## 血剩得夠少就露出可以終結的樣子；回傳是不是這一下才變成這樣。
func _check_finishable() -> bool:
	if _is_finishable or data.finish_health_ratio <= 0.0 or health.current <= 0 \
			or health.current > ceili(health.max_health * data.finish_health_ratio):
		return false
	_is_finishable = true
	stun(data.stagger_duration)
	Fx.burst(_center(), Palette.CYAN, 8, 90.0)
	return true


## 沾在身上的燒和電（NE-641）；第一次用到才建。
func status_effects() -> StatusEffects:
	if _status == null:
		_status = StatusEffects.new(self, hurtbox, rig)
		_status.steady = data.is_boss
		_status.stopped.connect(_on_status_stop)
	return _status


## 停下來：中彈的反應做完、站穩了才開始（_begin_stop）。
func _on_status_stop(kind: HitStatusData.Kind, seconds: float) -> void:
	_stop_due = seconds
	_stop_wait = STOP_DELAY
	_stop_pats = kind == HitStatusData.Kind.BURN and rig != null


## 手上的動作暫停幾秒，之後從原處繼續（和畏縮同一種停）；著火的人這段時間在拍火。
func _begin_stop() -> void:
	_flinch_left = _stop_due
	if _stop_pats:
		_pat_time = _stop_due
		_pat_left = _stop_due
	_stop_due = 0.0


## 反應接手之前：手上的動作收掉、停頓歸零。回傳原本還要站不穩幾秒，由反應接著演完。
func take_over() -> float:
	return _hand_over(_on_stunned)


## 不是被打斷，是他自己收手（NE-678）：槍好好收起來，其他和 take_over 一樣。
func lower_gun() -> float:
	return _hand_over(_put_up_gun)


func _hand_over(how: Callable) -> float:
	var dazed := maxf(_stun_left, _flinch_left)
	_drop_telegraph()
	how.call()
	_stun_left = 0.0
	_flinch_left = 0.0
	return dazed


## 現在騰得出手推人嗎；騰不出手時只把槍收著。
func _can_shove() -> bool:
	return is_on_floor() and _parts_can_break()


## 自己把槍收起來：預設和被打斷時一樣停下手上的招。
func _put_up_gun() -> void:
	_on_stunned()


## 這一下是不是從背後來的（背上的氣瓶只有從背後打得到）。
func _came_from_behind(info: DamageInfo) -> bool:
	var way := info.knockback.x if info.knockback.x != 0.0 else global_position.x - info.origin.x
	return way * facing > 0.0


## 現在身上的東西打不打得壞；演不了反應的時候（還在牆外往上爬）回 false，這一下只算普通傷害。
func _parts_can_break() -> bool:
	return true


## 會壞的部位累積挨的傷害（PartWear）。子彈自己知道打中哪根骨頭；刀和爆炸看碰到的點。
func _wear_part(info: DamageInfo) -> void:
	_find_bone(info)
	# 有自己判定框的部位（雲蛇的頭）不掛在骨頭上，用部位的名稱。
	match _wear.take(info.bone if info.bone != &"" else info.part, info.amount * info.wear, info.breaks_parts or _came_from_behind(info), info.breaks_parts and not data.is_boss):
		PartWear.Change.WORN:
			_on_limb_worn(_wear.part, _wear.bone)
		PartWear.Change.BROKEN:
			if info.breaks_parts:
				_shed_pieces(info)
			if _wear.reaction.is_empty() or PartReaction.start(self, _wear.reaction, info) == null:
				_on_limb_broken(_wear.part, _wear.bone, info)


## 這根骨頭上有還沒壞的部位（鞭子捲得掉他手上的東西）。
func breaks_at(bone: StringName) -> bool:
	return _wear != null and _wear.covers(bone)


## 這一下打在哪根骨頭上，寫進 info.bone。
func _find_bone(info: DamageInfo) -> void:
	if info.bone == &"" and hurtbox.outline != null and info.contact_point.is_finite():
		info.bone = hurtbox.outline.bone_at(info.contact_point)
	elif info.is_projectile and rig != null:
		for part: StringName in _wear.on_weapon():
			if _shot_through(part, info):
				info.bone = part
	# 長彈（NE-648）穿得過身體：路上任何一個會壞的部位都算，背在後面的東西從正面也打得到；直接打中的部位優先。
	var through := _wear.through_bones(info.breaks_parts)
	if info.breaks_parts and _wear.covers(info.bone):
		through.clear()
	if info.is_projectile and not through.is_empty() and hurtbox.outline != null and info.contact_point.is_finite():
		var crossed := hurtbox.outline.crosses(through, info.contact_point, info.knockback.normalized() * THROUGH_BODY)
		if crossed != &"":
			info.bone = crossed


## 被長彈一發打壞（NE-648）：那個東西的碎片順著子彈的方向飛出去。
func _shed_pieces(info: DamageInfo) -> void:
	var at := info.contact_point if info.contact_point.is_finite() else _center()
	GunFx.chips(PIECES, 9, at, info.knockback.normalized() if info.knockback != Vector2.ZERO else Vector2(-facing, 0.0), PIECES_COLOR)
	HitFeedback.play(&"metal", at, -info.knockback.normalized(), PIECES_COLOR)


## 挨打時身上看得到的：自己漏的煙或蒸汽、機器竄一下電、腰上的電器打壞一次。
func _show_hit(info: DamageInfo) -> void:
	var at := spark_point(info.contact_point, info.knockback, info.weak_hit) if info.contact_point.is_finite() else _center()
	if vfx != null:
		vfx.play_hit(at)
	if _broken_gear == null and shield <= 0 and BrokenGear.struck(self, info):
		_break_gear(info)
		return
	match HitSurface.of(hurtbox, info):
		HitSurface.MACHINE:
			ArcCrawl.run(edges(), at, 2)
		HitFeedback.CLOTH:
			HitScar.press_cloth(self, info)
		&"armor" when _broken_gear == null or not BrokenGear.struck(self, info):
			HitScar.scrape_armor(self, info)


func _break_gear(info: DamageInfo) -> void:
	if _broken_gear == null:
		_broken_gear = BrokenGear.blow(self, -info.knockback.normalized() if info.knockback != Vector2.ZERO else Vector2(facing, -0.3))


## 護盾擋下：電從打中的地方沿著身上的邊散掉；擋完最後一下，腰上那件電器就壞了。
func _show_shield_hit(info: DamageInfo) -> void:
	var at := info.contact_point if info.contact_point.is_finite() else _center()
	ArcCrawl.run(edges(), at, 4)
	if shield == 0:
		_break_gear(info)


## 身上每一片現在的外形，電沿著它的邊走；沒有外形資料就用受擊框。
func edges() -> Array[PackedVector2Array]:
	return hurtbox.outline.shapes() if hurtbox.outline != null else [hurtbox.corners()] as Array[PackedVector2Array]


## 命中的火花放在哪裡：真正碰到身體的地方，往子彈來的那一側退一點。落在畫出來的頭上時退到頭的外緣，不蓋住臉；只有長方形可以判定時，另外不高過肩膀。
func spark_point(contact: Vector2, travel: Vector2, weak: bool) -> Vector2:
	if rig == null or creature != null:
		return contact
	var side := -signf(travel.x)
	var out := (contact.x - global_position.x) * side + SPARK_CLEAR
	if hurtbox.outline == null:
		# 只有長方形可以判定時，子彈會停在離身體還有一段的地方：火花最遠只到身體前緣，不飄在空中。
		out = minf(out, data.body_size.x * 0.5 + SPARK_CLEAR)
	else:
		var head := rig.contact_part(&"head")
		var face := head.global_transform * head.get_rect() if head != null else Rect2()
		if face.has_point(contact):
			# 從圖的邊往臉找第一個真的有畫東西的地方：圖的四周是透明的。
			var edge := Vector2(face.end.x if side > 0.0 else face.position.x, contact.y)
			var reach := hurtbox.outline.enter(edge, contact - edge)
			if reach >= 0.0:
				out = maxf(out, (lerpf(edge.x, contact.x, reach) - global_position.x) * side + SPARK_CLEAR)
	var at := Vector2(global_position.x + side * out, contact.y)
	if not weak and hurtbox.outline == null:
		at.y = maxf(at.y, global_position.y - data.body_size.y * SPARK_TOP)
	return at


## 重彈打中（NE-593）：輕的整個人飛出去，重的後退一步。
func _take_launch(info: DamageInfo) -> void:
	if not LaunchedBody.can_throw(data):
		_shove_back(info)
	elif rig != null or health.current > 0:  # 沒有骨架的機械被打爆就照原本的樣子解體
		if health.current > 0:
			stun(info.launch.down_time)
		_flight.begin(info.launch, info.knockback, info.launch_power)
		_set_flying(true)


## 被推飛，本身不受傷（大錘完美格擋的活塞）；飛不起來的人照樣後退一步。way：1 往右、-1 往左。
func thrown(launch: LaunchData, way: float) -> void:
	var info := DamageInfo.create(0, Combat.Team.PLAYER, &"thrown", Vector2(way * launch.speed, 0.0))
	info.launch = launch
	_take_launch(info)


## 被機器手臂夾著（NE-707）：每個物理格叫一次，手腳垂著、什麼都不能做；位置由夾著的那一支擺。
func hang(on: bool) -> void:
	if _flight.held != on:
		_flight.held = on
		_set_flying(on)
	if on and not _dying:
		stun(0.3)


## 轟不飛的人後退一步，正在準備的動作被打斷；間隔內再中只有傷害。
func _shove_back(info: DamageInfo) -> void:
	if _shove_left > 0.0 or _dying or health.current <= 0:
		return
	_shove_left = info.launch.shove_interval
	var way := signf(info.knockback.x)
	_interrupt(info.launch.shove_time)
	if data.uses_gravity and data.move_speed > 0.0 and _ground_under(way * (data.body_size.x * 0.5 + EDGE_ROOM * 2.0)):
		velocity.x = way * info.launch.shove_speed
		Fx.dust(global_position, 3, 40.0)


const NUDGE_SPEED := 40.0
var _nudge_speed := NUDGE_SPEED
## 被鞭子纏著拖慢還剩幾秒（只有頭目用，PatternBoss）。
var dragged_left := 0.0

## 被頂著往後挪 distance 像素（右為正），手上的動作不中斷。頭目、推不動的、背後沒有地的不挪。
func nudge(distance: float, speed := NUDGE_SPEED) -> void:
	if data.is_boss or data.knockback_scale <= 0.0 or data.move_speed <= 0.0 or not data.uses_gravity:
		return
	if _ground_under(signf(distance) * (data.body_size.x * 0.5 + EDGE_ROOM)):
		_nudge_left = distance
		_nudge_speed = speed


## 打斷正在準備的動作，停頓這麼久。頭目有自己的硬直，會覆寫它。
func _interrupt(seconds: float) -> void:
	stun(seconds)


## 飛的時候會撞上成疊的貨（平常走得過去），而且離開畫面也不暫停，不會停在半空。
func _set_flying(flying: bool) -> void:
	collision_mask |= Layers.BACKSTOP
	if not flying or test_move(global_transform, Vector2.ZERO):  # 本來就站在貨前面的不算
		collision_mask &= ~Layers.BACKSTOP
	if _enabler != null:
		_enabler.enable_node_path = ^"." if flying else ^".."


## 飛完停下來了（LaunchedBody）：還活著就站不起來一會兒。
func launch_ended(down_time: float) -> void:
	_set_flying(false)
	if not _dying:
		stun(down_time)


## 掉出地圖：算打倒，身上的東西留在起飛的地方。
func fall_out(from: Vector2) -> void:
	_loot_at = from
	var info := DamageInfo.create(maxi(1, health.current), Combat.Team.PLAYER, LaunchedBody.FALL_SOURCE)
	info.origin = global_position
	health.kill(info)
	queue_free()


## 身上的東西掉在哪裡（父節點座標）。
func _loot_point() -> Vector2:
	return position if not _loot_at.is_finite() else _loot_at - global_position + position


## 打中的地方是什麼顏色（布屑用）。
func skin_color(info: DamageInfo) -> Color:
	var skin := hurtbox.outline.skin_at(info.contact_point, info.bone) if hurtbox.outline != null and info.contact_point.is_finite() else {}
	return skin.get("color", HitFeedback.PLAIN_CLOTH)


## 打中弱點的回饋：金色火花，克制（少量粒子，不另外震動）；弱點的叮聲由命中回饋（HitFeedback 的 weak）播，這裡不重複。
func _weak_point_feedback(info: DamageInfo) -> void:
	if not HitFeedback.throws_sparks(HitSurface.of(hurtbox, info)):
		return
	var at := _center()
	for entry in _parts:
		if (entry["box"] as Hurtbox).part_id == info.part:
			at = global_position + (entry["box"] as Hurtbox).shape_offset()
	if info.contact_point.is_finite():
		at = spark_point(info.contact_point, info.knockback, true)  # 退到子彈來的那一側，不蓋住臉
	Fx.sparks(at, Palette.WARNING, 6, 150.0, 0.25, -info.knockback.normalized() if info.knockback != Vector2.ZERO else Vector2.UP, 1.6)


## 從哪一側挨打（亮那一側的邊緣）；沒有擊退的攻擊看它來自前面還是後面。
func _struck_from(info: DamageInfo) -> Vector2:
	if info.knockback != Vector2.ZERO:
		return -info.knockback
	return Vector2(facing if _hit_from_front(info) else -facing, 0.0)


## 這一擊是不是從正面來（受力方向與面向相反）；沒有方向資訊時當作正面。
func _hit_from_front(info: DamageInfo) -> bool:
	return RigInput.hit_from_front(info, global_position.x, facing)


## 出招中（資料的 armor_states）：輕擊與累積都打不斷。
func _is_armored() -> bool:
	return data.armor_states.has(String(fsm.current))


## 這一擊造成哪一層反應：單次重擊 → 硬直；累積夠了 → 畏縮；其餘只有閃白。反應後有保護時間，不會被連續射擊鎖死。
func _resolve_hit_tier(info: DamageInfo) -> HitTier:
	if (info.heavy or info.launch != null) and not LaunchedBody.can_throw(data):
		if _shove_left > 0.0:
			return HitTier.LIGHT
		if info.launch == null:
			_shove_left = HEAVY_INTERVAL
	var impact := info.get_impact()
	var poise := maxf(0.1, data.poise)
	var armored := _is_armored()
	var stagger_at := poise * (BREAK_RATIO if armored else STAGGER_RATIO)
	if impact >= stagger_at:
		return HitTier.STAGGER
	if _reaction_grace_left > 0.0:
		return HitTier.LIGHT
	_poise_load += impact
	if not armored and _poise_load >= poise:
		return HitTier.FLINCH
	return HitTier.LIGHT


## 出刀的人站得比這更近（像素）：槍口已經伸到對方身上，要被撥開。
const CLOSE_BLOW := 48.0

## 告訴骨架這一下打在哪裡、從哪邊、多重（NE-598）；只影響畫面。
func _feel_hit(info: DamageInfo, tier: HitTier, blocked: bool) -> void:
	_rig_input.hurt = true
	_rig_input.hurt_swing = info.swing
	_rig_input.hurt_dir = 1.0 if _hit_from_front(info) else -1.0
	_rig_input.hit_tier = tier
	_rig_input.hit_zone = HitReaction.zone_of(info, global_position.y, data.body_size.y)
	_rig_input.hit_impact = info.get_impact()
	_rig_input.hit_blocked = blocked
	_rig_input.hit_close = info.source_id == &"melee" and absf(info.origin.x - global_position.x) < CLOSE_BLOW


func _apply_hit_tier(tier: HitTier, info: DamageInfo) -> void:
	if tier == HitTier.LIGHT:
		return
	_poise_load = 0.0
	if tier == HitTier.FLINCH:
		_flinch_left = data.flinch_time
		_reaction_grace_left = REACTION_GRACE + data.flinch_time
		Feel.play(&"enemy_flinch", {"targets": [self, info.attacker_feedback_target()]})
		return
	stun(data.stagger_time)
	_reaction_grace_left = REACTION_GRACE + data.stagger_time
	Feel.play(&"enemy_stagger", {"targets": [self, info.attacker_feedback_target()]})


## 刀砍到的那一刻，面罩、槍口的反光先熄掉：身上只有刀碰到的地方有光。
func _hide_glints(info: DamageInfo) -> void:
	if info.source_id == &"melee" and _telegraph_fx != null:
		_telegraph_fx.hide_glints(GLINTS_OUT)


func _on_blocked(info: DamageInfo) -> void:
	_hide_glints(info)
	if info.status != null and info.status.through_guard > 0.0 and health.current > 0:
		status_effects().take(info.status, info, info.status.through_guard)
	_flash_left = FLASH_TIME * 0.5
	if rig != null and rig.animator.reaction.feels_blocked(info.get_impact()):
		_feel_hit(info, HitTier.LIGHT, true)
	if info.launch != null:
		_shove_back(info)


## 清場標點：幾秒內連殺數隻、場上沒有活著的敵人時播清場回饋（慢動作走白名單，有冷卻）。
static var _recent_kills: Array[int] = []
## 掉在地上、還沒被撿走的開放表武器。
const UNLOCK_DROP := &"unlock_drops"
const CLEAR_OUT_KILLS := 3
const CLEAR_OUT_WINDOW_MSEC := 6000


func _note_kill() -> void:
	var now := GameClock.msec()
	_recent_kills.append(now)
	while not _recent_kills.is_empty() and now - _recent_kills[0] > CLEAR_OUT_WINDOW_MSEC:
		_recent_kills.pop_front()
	if _recent_kills.size() < CLEAR_OUT_KILLS:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other != null and other != self and not other.is_dying():
			return
	_recent_kills.clear()
	Feel.play(&"clear_out")
	Sfx.play_event(&"clear_out")


func _exit_tree() -> void:
	AttackTokens.enemy_release(self)


func _on_died(info: DamageInfo) -> void:
	if _dying:
		return
	_dying = true
	if info != null and info.bone == &"" and hurtbox.outline != null and info.contact_point.is_finite():
		info.bone = hurtbox.outline.bone_at(info.contact_point)  # 刀和爆炸：看碰到的點，倒法才對得上
	if rig != null and rig.turn != null:  # 倒下的動作不演轉身：轉到一半的就當場接回來
		rig.turn.finish()
		rig.turn = null
		rig.reset_physics_interpolation()
	AttackTokens.enemy_release(self)
	_drop_telegraph()
	if reaction != null:
		reaction.stop()
		reaction = null
	set_deferred(&"collision_layer", 0)
	hurtbox.enabled = false
	if contact != null:
		contact.active = false
	_rig_input.set_death_hit(info, global_position.x, facing)
	var force := _rig_input.death_force
	# 倒下時順著最後一擊的方向被推走，越重推得越遠（頭目不被推）。
	if _flight.active:
		pass  # 被轟飛的照原來的方向繼續飛
	elif rig == null and creature != null and not creature.wreck_spec.is_empty():
		_begin_wreck(info)
	elif rig == null or info == null or data.knockback_scale <= 0.0:
		velocity = Vector2.ZERO
	else:
		# 向上的擊退（爆炸把人炸飛）也算進去；終結技沒有擊退，原地倒下。
		velocity = Vector2(info.knockback.x * data.knockback_scale * lerpf(0.6, 1.4, force),
				-DEATH_HOP * force + minf(0.0, info.knockback.y) * data.knockback_scale)
	var by_player := info != null and info.team == Combat.Team.PLAYER
	var by_finisher := info != null and info.is_finisher
	var center := _center()
	if _wreck == null or not _wreck.bursts_on_landing():
		burst_apart()
	if by_finisher:
		Fx.burst(center, Palette.CYAN, 24, 240.0, 0.5)
	Feel.play(&"enemy_kill", {"targets": [self, info.attacker_feedback_target() if info != null else null]})
	CharacterSounds.play(data.id, &"death", 0.0, {"place": HitSpace.at(center, false, false)})
	Ambience.prop_loops.remove(self, PropLoops.enemy_kind(data.id))
	if by_player:
		_note_kill()
		EventBus.enemy_killed.emit(data.id, by_finisher)
		_try_drop(by_finisher)
	_drop_unlock()
	if info != null and info.environmental:
		EventBus.enemy_killed_by_environment.emit(data.id, info.source_id)
	_on_defeated(info)
	_play_death()


func _try_drop(by_finisher: bool) -> void:
	_drop_credits()
	_drop_supply(by_finisher)


## 主角還沒有的武器就從他手上掉下來（功能開放表）；怎麼打倒的都掉，地上已經有一把就不再掉。
func _drop_unlock() -> void:
	var unlock := Unlocks.drop_of(data.id)
	var weapon := Unlocks.weapon_of(unlock)
	if weapon == null or get_parent() == null or get_tree().get_first_node_in_group(UNLOCK_DROP) != null:
		return
	var pickup := WeaponPickup.new()
	pickup.configure(weapon)
	pickup.add_to_group(UNLOCK_DROP)
	Pickup.toss(get_parent(), pickup, _loot_point() + Vector2(0, -data.body_size.y * 0.5), 14.0 * -facing)
	var lines := Story.resolved_lines(Unlocks.row_of(unlock)["drop_line"])
	if lines.is_empty():
		return
	# 倒下的這個人自己說，氣泡跟著他。
	set_meta(MapBubbles.VOICE_OF, str(lines[0].get("speaker", "")))
	add_to_group(MapBubbles.VOICES)
	Story.play(Unlocks.row_of(unlock)["drop_line"])


func _drop_supply(by_finisher: bool) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or get_parent() == null:
		return
	var on_ground := get_tree().get_nodes_in_group(SupplyDrops.GROUP).map(func(node: Node) -> StringName: return node.get_meta(SupplyDrops.GROUP))
	var kind := SupplyDrops.choose(SupplyDrops.needs(player), data.health_drop_chance, by_finisher,
			GameState.difficulty.id if GameState.difficulty != null else &"", on_ground, 0.0 if data.is_boss or data.story_credits != &"" or data.credit_value >= SURE_SUPPLY_VALUE else randf())
	var pickup := SupplyDrops.make(kind) if kind != &"" else null
	if pickup == null:
		return
	pickup.set_meta(SupplyDrops.GROUP, kind)
	pickup.add_to_group(SupplyDrops.GROUP)
	Pickup.toss(get_parent(), pickup, _loot_point() + Vector2(0, -data.body_size.y * 0.5), 10.0 * -facing)


func _drop_credits() -> void:
	_scatter_credits(data.credit_value + credits_moved)


## 劇情會付錢的頭目：把那筆錢散在地上，等結算；已經付過就不再出現。
func _drop_story_reward() -> void:
	var path := "res://data/story_transactions/%s.tres" % data.story_credits
	var payment := load(path) as StoryTransactionData if ResourceLoader.exists(path) else null
	if payment == null:
		push_error("[Enemy] %s 的 story_credits 找不到 %s，地上不會出現錢，劇情照常付款。" % [data.id, path])
	elif Progression.story_receipt_status(payment.id)["status"] == "missing":
		_scatter_credits(payment.credits_delta, payment.id)
	_drop_supply(false)


func _scatter_credits(total: int, paid_by := &"") -> void:
	if total <= 0 or get_parent() == null:
		return
	# 愈值錢的敵人散出愈多堆，加起來就是 total。
	var piles := clampi(roundi(total / CREDITS_PER_PILE), 1, MAX_CREDIT_PILES)
	for i in piles:
		var credits := CreditPickup.new()
		credits.value = total * (i + 1) / piles - total * i / piles
		credits.paid_by = paid_by
		var aside := randf_range(-6.0, 6.0) if piles == 1 else lerpf(-7.0 * piles, 7.0 * piles, float(i) / (piles - 1)) + randf_range(-6.0, 6.0)
		Pickup.toss(get_parent(), credits, _loot_point() + Vector2(0, -data.body_size.y * 0.5), aside)


# ---------------------------------------------------------------------------
# 感知與攻擊輔助
# ---------------------------------------------------------------------------

func _target() -> Node2D:
	var target: Node2D = null
	if _target_ref != null:
		target = _target_ref.get_ref() as Node2D
	if target == null:
		target = get_tree().get_first_node_in_group(&"player") as Node2D
		_target_ref = weakref(target) if target != null else null
	if target is Player and not (target as Player).is_targetable():
		return null
	return target


## 要瞄準的點；目標暫時不能鎖定（倒下、過場）時看著正前方，不會把槍指向自己的腳。
func _target_point() -> Vector2:
	var target := _target()
	return (target.global_position if target != null else global_position + Vector2(facing * 80.0, 0.0)) + Vector2(0, -TARGET_HEIGHT)


func _center() -> Vector2:
	return global_position + Vector2(0, -data.body_size.y * 0.5)


## 核心（弱點光環）的本地座標：骨架外觀優先取專屬骨頭 core_port（有宣告的角色，位置由規格決定），其次胸骨，
## 都沒有（程式繪製的敵人）就用碰撞框高度的比例。
func _core_point() -> Vector2:
	if rig != null:
		for bone_name: StringName in [&"core_port", &"chest"]:
			if rig.has_bone(bone_name):
				return to_local(rig.bone(bone_name).global_position)
	return Vector2(0, -data.body_size.y * 0.62)


func _muzzle() -> Vector2:
	if rig != null and not held_weapon.is_empty():
		return rig.muzzle_global()
	return _center() + Vector2(facing * data.body_size.x * 0.5, 0)


func _distance_to_target() -> float:
	var target := _target()
	return global_position.distance_to(target.global_position) if target != null else INF


func _face_target() -> void:
	var target := _target()
	if target != null and absf(target.global_position.x - global_position.x) > 2.0:
		facing = 1 if target.global_position.x > global_position.x else -1


## 瞄準的方向。貼得很近時槍口已經頂到目標：從槍口算，槍一轉槍口就換位置，方向每格亂跳、最後對著地面開槍，
## 所以改從肩膀算；子彈還是從槍口出去。
func _direction_to_target() -> Vector2:
	var target := _target_point()
	var from := _muzzle()
	if rig != null and not held_weapon.is_empty() and _is_target_close():
		from = global_position - Vector2(0.0, rig.anchor_height())
	return (target - from).normalized()


## 與目標之間是否沒有牆壁阻擋。
func _has_line_of_sight() -> bool:
	if _target() == null:
		return false
	var query := PhysicsRayQueryParameters2D.create(_center(), _target_point(), Layers.WORLD)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 說好讓她過去（NE-614）：先動手打他們就不算數。
var waves_through := false


## 看過單子就讓她過去；已經被打過的人不算。
func let_pass() -> void:
	if _dying or health.current < health.max_health:
		return
	waves_through = true
	_alert_left = 0.0
	if not data.relaxed_states.has(String(fsm.current)) and not data.relaxed_states.is_empty():
		fsm.transition(StringName(data.relaxed_states[0]))


## 目標在偵測範圍內、高度差可接受、且視線未被阻擋。
func _can_see_target(max_range: float, max_height_diff := 120.0) -> bool:
	var target := _target()
	if target == null:
		return false
	if not is_engaged() and (waves_through or HidingSpot.conceals(target)):
		return false  # 蹲在門簾後面（NE-426）：還沒進入戰鬥的敵人看不到，走過面前也一樣
	if _alert_left > 0.0:
		max_range *= ALERT_RANGE_SCALE
		max_height_diff *= ALERT_RANGE_SCALE
	elif _lure_left > 0.0:
		# 盯著誘餌看（NE-404）：背後的人看不到，面前也只看得到一半遠。
		if (target.global_position.x - global_position.x) * facing < 0.0:
			return false
		max_range *= LURE_SIGHT_SCALE
	elif data.back_sight_scale < 1.0 and (target.global_position.x - global_position.x) * facing < 0.0 and not is_engaged():
		# 巡邏的看守背後只看得到近處（EnemyData.back_sight_scale，NE-426）：躲過之後可以跟在後面走。
		max_range *= data.back_sight_scale
	elif Lamp.in_shot_out_dark(target.global_position):
		# 還沒察覺的敵人看不清玩家射暗的燈下（NE-399）；一旦被打或被警報引來就照常。
		max_range *= Lamp.DARK_SIGHT_SCALE
	var offset := target.global_position - global_position
	var seen := offset.length() <= max_range and absf(offset.y) <= max_height_diff and _has_line_of_sight()
	if seen and _steam_between(target):
		# 蒸汽擋住視線（NE-409）：看不到人、不開槍，但知道人在那一頭，往那裡推進（蒸汽擋子彈不擋人）。
		raise_alert(target.global_position, STEAM_PUSH_SECONDS)
		return false
	if seen:
		_lure_left = 0.0
	return seen


## 還沒進入戰鬥時，從蹲在門簾後的玩家身上走過去不會撞傷他（NE-426）。
func _spares_hidden_player(other: Hurtbox) -> bool:
	if hurtbox.outline != null and not hurtbox.outline.contact(other.corners()).is_finite():
		return true  # 框碰到了，身體還沒碰到
	return other.team == Combat.Team.PLAYER and not is_engaged() and (waves_through or HidingSpot.conceals(_target()))


## 自己和目標之間有沒有蒸汽牆（NE-409）。只在地形不擋、距離也夠的時候才多打這一條射線。
func _steam_between(target: Node2D) -> bool:
	var query := PhysicsRayQueryParameters2D.create(_center(), _target_point(), Layers.SCREEN)
	return target != null and not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 前方一步是不是登記過的危險範圍（例如通電的積水，NE-408）；已經站在裡面就不算（不會在水裡原地打轉）。
func _is_hazard_ahead(direction := 0) -> bool:
	var step := direction if direction != 0 else facing
	var ahead := global_position + Vector2(step * (data.body_size.x * 0.5 + 4.0), -1.0)
	return HazardZones.blocks(ahead) and not HazardZones.blocks(global_position + Vector2(0.0, -1.0))


## 行為自己決定的水平移動（巡邏、追擊、後退、衝撞）走到危險範圍邊緣就停下；被打飛、硬直不受影響，
## 所以還是可以把敵人打進水裡。沒有任何危險範圍時不多花成本。
func _hold_at_hazard_edge() -> void:
	if HazardZones.is_empty() or absf(velocity.x) < 1.0 or not is_on_floor():
		return
	if _is_hazard_ahead(1 if velocity.x > 0.0 else -1):
		velocity.x = 0.0


## 前方腳下是否為懸崖（巡邏時避免掉落）。
func _is_ledge_ahead() -> bool:
	return not _ground_under(facing * (data.body_size.x * 0.5 + 2.0))


func _ground_under(dx: float) -> bool:
	var from := global_position + Vector2(dx, -2.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 18), Layers.SOLID)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 站著時前、後各還有多少地可以踩（世界像素，x 前、y 後；夠站就是 INF）。位置沒變時隔一陣子才再看一次。
func _standing_room(delta: float) -> Vector2:
	if absf(velocity.x) > 1.0 or not is_on_floor():
		_room_left = 0.0
		return Vector2(INF, INF)
	_room_left -= delta
	if _room_left > 0.0 and facing == _room_facing and _room_at.distance_squared_to(global_position) < 0.25:
		return _room
	_room_left = ROOM_REFRESH
	_room_at = global_position
	_room_facing = facing
	var need := rig.animator.stance_reach()
	_room = Vector2(_room_toward(facing, need.x), _room_toward(-facing, need.y))
	return _room


func _room_toward(direction: int, need: float) -> float:
	if need <= 0.0:
		return INF
	var from := global_position + Vector2(0.0, -3.0)
	var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + Vector2(direction * need, 0.0), Layers.WORLD))
	var free := need if hit.is_empty() else absf((hit["position"] as Vector2).x - from.x)
	if _ground_under(direction * free):
		return INF if hit.is_empty() else free
	var on := 0.0
	for i in 5:  # 對分找出平台邊在哪裡，誤差不到一像素
		var middle := (on + free) * 0.5
		if _ground_under(direction * middle):
			on = middle
		else:
			free = middle
	return on


## 攻擊令牌有空位（同時攻擊的敵人數上限，見 AttackTokens）：行為決定「要不要開始攻擊」時，
## 在自己的冷卻判斷後面加上這一項（`_cooldown <= 0.0 and _token_free() and ...`）。頭目不受限。
func _token_free() -> bool:
	return data.is_boss or AttackTokens.enemy_allows(self, data.attack_category)


func _start_telegraph(seconds: float) -> void:
	if not data.is_boss:
		AttackTokens.enemy_claim(self, data.attack_category, seconds)
	_aim_locked = false
	_telegraph_left = seconds
	_telegraph_total = maxf(0.01, seconds)
	_ensure_telegraph_light()
	CharacterSounds.play(data.id, &"telegraph", 0.0, {"attack_category": data.attack_category})


## 這一招不出了（被打斷、收槍、槍被打掉、死亡）：預警的光立刻熄。
func _drop_telegraph() -> void:
	_telegraph_left = 0.0
	if _telegraph_light != null:
		_telegraph_light.enabled = false
	if _telegraph_fx != null:
		_telegraph_fx.put_out()


func _ensure_telegraph_light() -> void:
	if _telegraph_light != null:
		return
	_telegraph_light = LightKit.create_point_light(Palette.DANGER, TELEGRAPH_LIGHT_RADIUS, 0.0, false, false)
	_telegraph_light.position = Vector2(0, -data.body_size.y * 0.5)
	_telegraph_light.enabled = false
	_telegraph_light_scale = creature.effect_light_scale if creature != null else 1.0
	add_child(_telegraph_light)


## 預兆期間的紅光脈動，讓暗處也看得到「要出招了」。
func _update_telegraph_light(delta: float) -> void:
	if _telegraph_light == null:
		return
	if _telegraph_left > 0.0:
		_telegraph_time += delta
		_telegraph_light.enabled = true
		_telegraph_light.energy = (1.1 + 0.5 * sin(_telegraph_time * 22.0)) * _telegraph_light_scale
	elif _telegraph_light.enabled:
		_telegraph_light.enabled = false


## 這個敵人的發光預警（TelegraphFx）；沒有就建立一個。
func telegraph_fx() -> TelegraphFx:
	if _telegraph_fx == null:
		_telegraph_fx = TelegraphFx.new()
		add_child(_telegraph_fx)
	return _telegraph_fx


## 預警走到哪裡：0＝剛開始、1＝下一刻就出手。
func telegraph_progress() -> float:
	return 1.0 - _telegraph_left / _telegraph_total if _telegraph_left > 0.0 else 1.0


## 瞄準走到哪裡就鎖定：照 ratio，但鎖定到開火至少留 EnemyData.MIN_LOCK_TIME（貼身再多一點），不夠的從追瞄那段扣，全長不變。
func _lock_ratio(ratio: float) -> float:
	var keep := EnemyData.MIN_LOCK_TIME + (CLOSE_LOCK_EXTRA if _is_target_close() else 0.0)
	return minf(ratio, 1.0 - keep / maxf(keep, _telegraph_total))


## 鎖定以後就不再放開：玩家衝遠了也不會重新追著瞄。
func _aim_has_locked(ratio: float) -> bool:
	return _aim_locked or telegraph_progress() >= _lock_ratio(ratio)


func _is_target_close() -> bool:
	return absf(_target_point().x - global_position.x) < CLOSE_AIM


## 雷射的鎖定程度：鎖定之前是 0（追著瞄），之後一鎖定就明顯變亮，到出手前全亮。
func _lock_from(ratio: float) -> float:
	if not _aim_has_locked(ratio):
		return 0.0
	ratio = _lock_ratio(ratio)
	return lerpf(0.5, 1.0, clampf((telegraph_progress() - ratio) / maxf(0.01, 1.0 - ratio), 0.0, 1.0))


## 雷射瞄準：從 origin 沿 direction 打到第一個牆或玩家為止。lock 0＝追著瞄、大於 0＝鎖定（越接近 1 越快開火）。
func _aim_beam(origin: Vector2, direction: Vector2, lock := 0.0, color := Palette.DANGER, reach := AIM_BEAM_REACH) -> void:
	_note_aim(lock > 0.0)
	_edge_glow(origin, lock, color)
	_aim_ray.from = origin
	_aim_ray.to = origin + direction * reach
	var hit := get_world_2d().direct_space_state.intersect_ray(_aim_ray)
	if hit.is_empty():
		telegraph_fx().beam(origin, _aim_ray.to, lock, color)
		return
	var end: Vector2 = hit["position"]
	var normal: Vector2 = hit["normal"]
	var body := hit["collider"] as Node2D
	if body == _target():
		# 碰撞框比身體寬：紅點往身體裡移，才會落在衣服上，不是浮在前面。
		var inset := absf(body.global_position.x - end.x) * SPOT_ON_BODY
		end += direction * minf(inset / maxf(0.35, absf(direction.x)), 8.0)
		normal = Vector2.ZERO
	telegraph_fx().beam(origin, end, lock, color)
	if lock <= 0.0:
		# 還在追著瞄：手會晃，紅點跟著飄；鎖定以後就釘住不動。
		var sway := Vector2(sin(_anim_time * 5.3) + 0.6 * sin(_anim_time * 8.9), 0.7 * cos(_anim_time * 6.7))
		end += sway * AIM_SWAY if normal == Vector2.ZERO else normal.orthogonal() * sway.x * AIM_SWAY
	telegraph_fx().spot(end, normal, lock, color, SPOT_TRACKING if lock <= 0.0 else SPOT_LOCKED)


## 從追著瞄變成鎖定的那一刻：槍托抵緊、紅點停住縮小，短短響一聲。一開始就鎖定的招式（俯衝）沒有這一刻。
func _note_aim(locked: bool) -> void:
	if locked and _aim_tracking:
		_aim_locked = true
		Sfx.play(&"beep", -9.0, 0.02, 0, 1.5)
	elif not locked:
		_aim_locked = false
	_aim_tracking = not locked


## 在畫面外瞄著玩家：畫面邊緣、他所在的方向透出紅光，鎖定時變亮。
func _edge_glow(from: Vector2, lock: float, color: Color) -> void:
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	if view.has_point(from):
		return
	view = view.grow(-EDGE_INSET)
	var at := from.clamp(view.position, view.end)
	var inward := Vector2.RIGHT * signf(at.x - from.x) if absf(at.x - from.x) > absf(at.y - from.y) else Vector2.DOWN * signf(at.y - from.y)
	telegraph_fx().spot(at, inward, maxf(0.35, lock), color, EDGE_GLOW_SIZE)


## 要出手前面罩亮起來：開頭一閃提醒注意，出手前再亮起來；中間壓低，讀的是動作。
func _telegraph_glint() -> void:
	var t := telegraph_progress()
	var amount := maxf(1.0 - smoothstep(0.0, 0.3, t), smoothstep(0.72, 1.0, t) * 0.9)
	if amount > 0.02 and not _glint_hidden():
		telegraph_fx().glint(_eye_point(), amount, _eye_color(), EYE_GLOW)


## 沒戴面罩的人是槍在反光：槍收在胸前時不亮，不然像胸口著火。
func _glint_hidden() -> bool:
	return _rig_input.gun_tucked and _bare_faced()


## 臉露在外面：要出手的光不能亮在眼睛上。
func _bare_faced() -> bool:
	return _rig_input.ready_profile == BARE_FACED


## 會反光的地方：面罩或鏡頭；沒戴面罩的人是手上的東西（臉不會反光）。零件式的外觀在資料裡寫 eye，都沒有時在身體上緣。
func _eye_point() -> Vector2:
	if rig != null and _bare_faced() and rig.has_bone(&"hand_front"):
		var hand := rig.bone(&"hand_front").global_position
		return hand.lerp(rig.muzzle_global(), 0.6) if not rig.weapon_def().is_empty() else hand + Vector2(facing * 4.0, 2.0)
	if rig != null and rig.has_bone(&"head"):
		var head := rig.bone(&"head")
		# 用骨頭自己的變換：骨架朝左是鏡像，拿 global_rotation 來轉會多轉半圈。
		var eye := Vector2(EYE_FORWARD, -EYE_UP)
		return head.global_position + head.global_transform.basis_xform(eye).normalized() * eye.length() * data.body_size.y / 40.0
	if creature != null and creature.eye_global().is_finite():
		return creature.eye_global()
	return global_position + Vector2(facing * data.body_size.x * 0.25, -data.body_size.y * 0.8)


## 機械用自己的紅色鏡頭亮起來，人是面罩透出來的暖光。
func _eye_color() -> Color:
	return Palette.WARNING if rig != null else Palette.DANGER


## 有自己出現的方式（坐著吃麵的守衛）的不演這種敵人的登場，留給下一個。
func takes_entrance() -> bool:
	return true


func is_telegraphing() -> bool:
	return _telegraph_left > 0.0


func _scaled_cooldown(base: float) -> float:
	return base * GameState.difficulty.enemy_cooldown_multiplier


func _projectile_speed_multiplier() -> float:
	return GameState.difficulty.enemy_projectile_speed_multiplier


func _kick_back(look: Dictionary) -> void:
	_rig_input.recoil = maxf(1.0, float(look.get("kick", 1.0)))
	_rig_input.recoil_rise = float(look.get("rise", 0.0))
	_rig_input.recoil_strain = float(look.get("strain", 0.0))


## flash：槍口閃光的強度；連射很快的敵人（重裝機槍手）用小一點，閃光才不會疊成一團白（NE-470）。
func _shoot(spec: ProjectileSpec, direction: Vector2, origin := Vector2.INF, flash := 1.0) -> void:
	if spec == null:
		return
	var from := _muzzle() if origin == Vector2.INF else origin
	var look := GunFx.look_for(spec)
	_kick_back.call_deferred(look)  # 下一格槍才往後頂：子彈和火先從瞄準時的槍口出去，不會看起來從槍下面冒出來
	if creature != null:
		creature.kick()
	if ProjectilePool.spawn(spec, from, direction, Combat.Team.ENEMY, _projectile_speed_multiplier()) != null:
		Fx.flash_light(from, GunFx.light_color(look, spec.color), 40.0 * sqrt(flash), 0.9 * flash * Settings.flash_scale(), GunFx.light_time(look))
		GunFx.fire(look, from, direction, spec.color, ENEMY_FLASH * sqrt(flash), -1.0, -1, _muzzle)
		if rig != null and LightQuality.tier() != LightQuality.Tier.LOW:
			GunFx.eject(look, from - direction * CASING_PORT, facing, global_position.y if is_on_floor() else INF)
		CharacterSounds.play(data.id, &"attack", -10.0)


## 巡邏移動：碰牆或遇到懸崖就回頭。戒備中改為往警報地點聚集（遇到懸崖或牆就停下）。
func _patrol(speed: float) -> void:
	_guarding = _notice_left > 0.0 and _can_see_target(data.detect_range)
	if _guarding:
		_stand_guard(speed)
		return
	if _lure_left > 0.0 and _alert_left <= 0.0:
		var to_lure := _alert_point.x - global_position.x
		facing = 1 if to_lure > 0.0 else -1
		var stuck := is_on_floor() and (is_on_wall() or _is_ledge_ahead() or _is_hazard_ahead())
		velocity.x = 0.0 if stuck or absf(to_lure) <= LURE_ARRIVE_DISTANCE else facing * speed
		return
	if _alert_left > 0.0 and absf(_alert_point.x - global_position.x) > ALERT_ARRIVE_DISTANCE:
		facing = 1 if _alert_point.x > global_position.x else -1
		var blocked := is_on_floor() and (is_on_wall() or _is_ledge_ahead() or _is_hazard_ahead())
		velocity.x = 0.0 if blocked else facing * speed * ALERT_SPEED_SCALE
		return
	if is_on_floor() and (is_on_wall() or _is_ledge_ahead() or _is_hazard_ahead()):
		facing = -facing
	velocity.x = facing * speed


## 守著玩家等下一次出手：太遠就靠近、太近就退開，距離剛好時每隔一會兒挪一步，旁邊有人就讓開。
func _stand_guard(speed: float) -> void:
	_face_target()
	var gap := absf(_target().global_position.x - global_position.x)
	var hold := data.attack_range * GUARD_RANGE_SCALE if data.attack_category in [&"ranged", &"beam"] else GUARD_GAP_MELEE
	var beat := _anim_time / GUARD_BEAT + float(get_instance_id() % 7) / 7.0
	if (Engine.get_physics_frames() + get_instance_id()) % GUARD_LOOK_FRAMES == 0:
		_guard_way = _way_off_neighbours()
	var way := _guard_way
	if way == 0:
		if gap > hold + GUARD_SLACK:
			way = facing
		elif gap < hold * GUARD_CLOSE_SCALE:
			way = -facing
		elif fposmod(beat, 1.0) < GUARD_STEP_TIME / GUARD_BEAT:
			way = facing if int(beat) % 2 == 0 else -facing
	velocity.x = way * speed * GUARD_STEP_SCALE if way != 0 and _can_step(way) else 0.0


## 同一層有人站得太近時該往哪邊讓；站在同一點就用編號分兩邊。
func _way_off_neighbours() -> int:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == self or other._dying or not other.data.uses_gravity:
			continue
		var offset := global_position - other.global_position
		if absf(offset.x) < GUARD_SPACING and absf(offset.y) < 24.0:
			return (1 if offset.x > 0.0 else -1) if absf(offset.x) > 0.5 else (1 if get_instance_id() > other.get_instance_id() else -1)
	return 0


func _can_step(way: int) -> bool:
	if not is_on_floor():
		return true
	var against_wall := is_on_wall() and get_wall_normal().x * way < 0.0
	return not against_wall and _ground_under(way * (data.body_size.x * 0.5 + 2.0)) and not _is_hazard_ahead(way)
