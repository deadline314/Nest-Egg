class_name RigInput
extends RefCounted
## 每影格餵給角色動畫器的狀態（由擁有者重複使用同一個實例，不會每影格配置記憶體）。

const DEATH_FORCE_RANGE := 6.0

var velocity := Vector2.ZERO
var on_floor := true
## 腳邊的斜坡（BG-164）：左端、右端相對身體的位置（世界像素，xa, ya, xb, yb）；兩端以外是平地。全是 0＝附近沒有斜坡。
var floor_line := Vector4.ZERO
## 那個斜坡是樓梯時一階多寬（世界像素）；0＝平滑的斜面。
var floor_tread := 0.0

## 這一關的斜坡（世界座標，左端 xy、右端 xy），關卡建立時填。
static var slopes: Array[Vector4] = []
## 踏板前後這一段（占一階的比例）高度漸變：腳剛好在兩階交界時不會一格一格跳。
const TREAD_EDGE := 0.125
## 其中的樓梯：斜坡 → 一階多寬。
static var treads: Dictionary[Vector4, float] = {}
## 離斜坡兩端這麼近（像素）就要看：身體還在平地，跨出去的腳已經在坡上。
const SLOPE_REACH := 26.0
const SLOPE_NEAR := 14.0
## 過場演員正走在舞台登記的地面線上，步態淡入淡出時仍依該地面落腳。
var stage_grounded := false
## 世界座標的瞄準方向（單位向量）。
var aim_dir := Vector2.RIGHT
var facing := 1
var run_speed := 150.0
var crouching := false
var crouch_walking := false
## 地圖上的一般蹲姿與持槍跪瞄可各自使用原姿勢。
var crouch_uses_kneel := true
## Optional shot-head clearance above the calibrated foot plane in skeleton units.
var crouched_muzzle_clearance := 0.0
var blocking := false
var dashing := false
var staggered := false
var dead := false
## 開槍瞬間設為後座的力道（1＝步槍一發，霰彈與軌道砲更大），動畫器自行衰減。
var recoil := 0.0
## 這一發槍口上揚的弧度、連射時身體被往後頂的累積（0～1）；沒有給就只有原本的後座。
var recoil_rise := 0.0
var recoil_strain := 0.0
## 是否雙手持槍（後手扶護木）；false 時後手自然擺動或持盾。
var two_handed := true
## 站著時兩腳收到肩膀底下（平常站著做事），不用動作資料裡的站距（NE-588）。
var stand_close := false
## 一直吹著的風：頭髮和衣襬往後飄多少（0 沒風、0.5 站在屋頂上的風；負的是從背後吹來）。
var breeze := 0.0
## 站著時身體前、後各還有多少像素的地可以踩（x 前、y 後）：平台邊、牆邊兩隻腳就站近一點，不會踩在半空中。
var foot_room := Vector2(INF, INF)
## 前手握著近戰武器的握把（武器由別的節點畫）：前手換成握拳的手，握點生效。
var melee_grip := false
## Carry target relative to the leading shoulder, followed by weapon angle.
var melee_ready := Vector3.INF
var melee_clip_weight := -1.0  # 負值沿用動作原本的混合速度。
## 餐具／道具等明確握持意圖，只切換已登記的握持手件，不啟動武器或攻擊。
var hand_grip_front := false
var hand_grip_back := false
var closing := Vector2.ZERO  ## 前手、後手正要去握或已經握著（過場用）：手腕先轉直，碰到了才收指
## 兩手各提著多重的東西（x 前手、y 後手；0 沒提、1 很重）：走路時步子變小、提的那側肩膀往下、另一隻手擺得開一點（NE-585）。
var carry := Vector2.ZERO
## 手掌比武器多轉多少：0＝刀尖從虎口那一邊出來，PI＝反手握，刀尖從小指那一邊出來。
var melee_hand_turn := 0.0
## 雙手的近戰武器：後手也去握桿子上的這一點（骨架座標）與桿子的角度；搆不到時後手照常垂著。
var melee_second := false
var melee_second_target := Vector2.ZERO
var melee_second_near := 0.25  ## 後手最近可以折到手臂長的幾倍，再近就放開；握點固定的雙手刀要折得更緊
var melee_second_angle := 0.0
## 近戰招式（NE-277）：武器路徑。path_w 是權重（0＝不用；進出招式時漸變），angle 是武器朝哪（朝右空間的弧度），
## reach 是握把離肩膀幾像素；前手的掌心追著這一點，手去握武器，不是武器跟著手臂。
var melee_path_w := 0.0
var melee_path_angle := 0.0
var melee_path_reach := 0.0
## 武器的方向（＝握把方向＋傾角）；手的角度跟著它。
var melee_path_weapon := 0.0
## 近戰招式的身體動作：x 骨盆往前、y 骨盆往下（像素）、z 胸口轉角（弧度）；疊加在姿勢上。
var melee_body := Vector3.ZERO
## 近戰招式的踏步（NE-488）：兩隻腳相對待機站位的前後位移與抬起高度（骨架座標：x 前腳、y 前腳抬起、z 後腳、w 後腳抬起）；
## melee_stance 為真時出招期間不播走路循環，腳由待機的固定腳加上這個位移放到地上。
var melee_feet := Vector4.ZERO
var melee_stance := false
## 連段一刀接一刀的武器正在出招（NE-597）：頭髮跟著身體甩、後腳跟踮起來。
var melee_flow := false
## 出手前骨架多快追上姿勢（每秒）；0＝照動作資料。
var melee_pull := 0.0
## 後手向前舉盾（鎮暴員）。
var shield_forward := false
## Presentation-only blend for the rear guard arm.
var forearm_brace := false
var shield_pose_weight := 1.0
## Positive after a parry, negative while recovering from a broken guard.
var shield_reaction := 0.0
## Compression of the supporting elbow immediately after an ordinary block.
var shield_absorption := 0.0
## 前手將槍口收向腰側的權重。可獨立回到瞄準以便立即開火。
var guard_firearm_weight := 0.0
## 本影格受到攻擊（觸發一次退縮動作）。
var hurt := false
## 受擊退縮的幅度倍率（輕擊小、畏縮大）。
var hurt_scale := 1.0
## 中招反應（HitReaction）：用哪一套（空的＝只有原本的胸口後仰）、打到哪裡（head／body／leg）、輕重（0 輕擊、1 頓一下、2 硬直）、硬直還剩幾秒。
var hit_profile := &""
var hit_zone := &"body"
var hit_impact := 0.0   ## 這一下的力道；重裝被一刀砍中不會頓住，但看得出挨了多重
var hit_blocked := false  ## 被裝甲擋下，沒有受傷
var hit_close := false    ## 被近身砍中：槍口往下撥開，不會穿過對方的身體
var hit_tier := 0
var stagger_left := 0.0
## 整個人被轟飛（LaunchedBody）：姿勢是專屬動作，中招反應只留下停頓中的小抖。
var thrown := false
## 腳真的碰著地面；on_floor 在中招被頂起一點點時仍當成踩著。
var grounded := true
## 停頓中過了幾秒：只有中招反應往前走，其他動作都停著；0＝沒有停頓。
var frozen := 0.0
## 放鬆（沒發現玩家）：武器自然垂下（低持槍），發現後才舉起；動畫器自己平滑過渡。
var relaxed := false
## 進戰與收戰用哪一套動作（CombatReadiness，空的＝只放低武器）、這個人的編號（決定用哪一個變化與快慢）、手是不是正被別的事佔用。
var ready_profile := &""
var ready_seed := 0
var ready_yields := false
## 瞄準到開火之間走了多少（0～1；0＝沒有在瞄）：身體跟著壓低、把臉貼上瞄具。
var ready_brace := 0.0
## 瞄準已經鎖定：槍托抵緊肩膀、臉貼上去（只沿著槍的方向動，彈道不變）。
var ready_locked := false
## 後仰停住多久才開始回正（秒）；0＝一打到就開始回正。揮砍方向見 DamageInfo.swing。
var hurt_hold := 0.0
var hurt_swing := 0.0
## 受擊方向：+1＝從正面來（身體後仰）、-1＝從背後來（身體前傾）。
var hurt_dir := 1.0
## 死亡時最後一擊的方向（-1＝從背後來，後倒的角色改成向前撲）與力道（0 輕擊～1 重擊：倒得更快、更用力）。
var death_dir := 1.0
var death_force := 0.0
## 最後一擊打在哪裡或從哪個角度來（death_sets.json 的 causes：leg、head、above、below）；空＝一般倒法。
var death_cause: StringName = &""
## 上下的力道是左右的幾倍以上才算從上面或下面打來。
const STEEP := 0.7
## 倒下的身體下方撐得住的範圍（骨架座標的左右 x）：關節超出去的頭與手腳往下垂（CorpseLedge）。
const NO_LEDGE := Vector2(-1000.0, 1000.0)
var death_ledge := NO_LEDGE
## 滑出平台時身體往外側傾的角度（弧度，骨架座標）。
var death_tip := 0.0

## NPC 動畫（NpcAnimator）：基本姿勢 stand／sit／lean／crouch、工作循環名稱與強度，以及說話、聆聽、揮手。
var npc_pose: StringName = &"stand"
var npc_loop: StringName = &""
var npc_loop_scale := 1.0
var talking := false
var listening := false
## 呼吸方式（art/rigs/body_model.json 的 breath.styles）；空＝依姿勢、表情與剛才有沒有跑自動決定。
var npc_breath: StringName = &""
var waving := false
## 沒事時做角色自己的小動作（撥頭髮、揉脖子…）。關卡裡的人物做；過場的演員預設不做（NE-501），要做才開。
var npc_fidget := true
## 手不動：不做小動作，說話時也只點頭、不比手勢（手上有事或很重的戲）。
var npc_still := false
## 說話時手臂照樣垂著，不往前抬（手上拿著紙、人又站得近）。
var npc_arms_down := false
## 面前就站著人（一臂之內）：說話不挑手會伸到對方身上的手勢。
var npc_close := false

## 彎著背、低著頭（弧度，正＝往前往下），站著與走路都加上去；走路時跟誰的步子（扶著人走，左右腳錯開）。
var npc_bow := Vector2.ZERO
var in_step_with: NpcAnimator = null
## 站著時兩隻腳各踩在哪裡（前腳、後腳，相對身體、面向前方，世界像素）：一階一階下樓時由演出指定；空的＝照姿勢資料站。
var foot_marks := PackedVector2Array()

## 後手離開槍的前握把多遠（沿著槍的方向，像素）：換上重彈時伸去槍機再回來（NE-593）。
var support_hand := Vector2.ZERO
## 兩隻手正在弄槍（換彈、檢查彈膛、換零件）：站著垂下的槍要拿回胸前，後手才搆得到。
var works_gun := false
## 旁邊有自己人（NE-687）：走路、跑步、跳起來時槍也垂在腿邊，槍口不會指到人。
var gun_down := false
## 長槍收在胸前（NE-678）：目標貼到槍口前面時不管在做什麼都收著；收在哪裡是 gun_tuck（從前肩算起的 x、y，槍口的角度）。
var gun_tucked := false
var gun_tuck := Vector3.ZERO
## 槍放低讓後手搆得到槍托幾成（0～1），放在 gun_tuck。跟著動作走，歸零那一格槍就回到瞄準的位置。
var gun_lower := 0.0
## 後手張開（換零件時正要去拿、剛放開），以及後手畫在槍的前面（握著拆下來的零件）。
var back_hand_open := false
var back_hand_over := false
## 後手離開護木幾成（0～1）：0 是托著護木，1 是手上拿著別的東西。
var back_hand_away := 0.0

## 有東西從面前衝過去：x 是迎面吹來的風（像素／秒，頭髮和衣襬往後飄），y 是縮肩、往後靠多少（0～1）。
var buffeted := Vector2.ZERO

## 一次性事件（擁有者在那一影格設定，動畫器讀完由擁有者清掉）：起跳、落地（衝擊 0~1；0＝沒有落地）、衝刺開始。
var jumped := false
var landed := 0.0
var dash_started := false

## 專屬動作（art/rigs/action_poses.json 的 actions）名稱與播放進度 0~1；空字串＝沒有。敵人資料的 rig_actions 依狀態填入。
var action: StringName = &""
var action_t := 0.0


## 衝擊力從 1（輕擊）到 7（重擊）映射為倒地動畫的 0～1。
func set_death_hit(info: DamageInfo, target_x: float, target_facing: int) -> void:
	death_dir = 1.0 if hit_from_front(info, target_x, target_facing) else -1.0
	var impact := info.get_impact() if info != null else 0.0
	death_force = clampf((impact - 1.0) / DEATH_FORCE_RANGE, 0.0, 1.0) if is_finite(impact) else 0.0
	death_cause = cause_of(info)


static func cause_of(info: DamageInfo) -> StringName:
	if info == null:
		return &""
	var push := info.knockback
	if push.is_finite() and absf(push.y) > absf(push.x) * STEEP:
		return &"below" if push.y < 0.0 else &"above"
	if info.bone.begins_with("leg_") or info.bone.begins_with("foot_"):
		return &"leg"
	return &"head" if info.bone == &"head" or info.bone == &"neck" else &""


static func hit_from_front(info: DamageInfo, target_x: float, target_facing: int) -> bool:
	if info == null:
		return true
	var push := info.knockback.x
	if not is_finite(push) or is_zero_approx(push):
		push = target_x - info.origin.x if info.origin.is_finite() and info.origin != Vector2.ZERO else 0.0
	return not is_finite(push) or is_zero_approx(push) or push * target_facing < 0.0


## 動畫器收過這一格的後座之後清掉，等下一發。
func clear_recoil() -> void:
	recoil = 0.0
	recoil_rise = 0.0
	recoil_strain = 0.0


## 身體旁邊 dx（世界像素）的地面比身體的腳底低多少；line 是 floor_line。
static func floor_drop(line: Vector4, dx: float) -> float:
	if line == Vector4.ZERO:
		return 0.0
	return lerpf(line.y, line.w, clampf((dx - line.x) / (line.z - line.x), 0.0, 1.0))


## 樓梯上，身體旁邊 dx 的那一塊踏板比身體的腳底低多少：踏板中間在斜線上（StandLook._steps 照這樣畫）。
static func tread_drop(line: Vector4, tread: float, dx: float) -> float:
	if dx <= line.x or dx >= line.z:
		return floor_drop(line, dx)
	var at := (dx - line.x) / tread
	var part := at - floorf(at)
	var edge := (clampf(part / TREAD_EDGE, 0.0, 1.0) + clampf((part - 1.0) / TREAD_EDGE + 1.0, 0.0, 1.0)) * 0.5
	return floor_drop(line, line.x + (floorf(at) + edge) * tread)


## 站在 at 的腳邊的斜坡或樓梯；離地或附近沒有就清掉。
func read_floor(at: Vector2, standing: bool) -> void:
	var slope := _slope_near(at) if standing else Vector4.ZERO
	floor_line = slope - Vector4(at.x, at.y, at.x, at.y) if slope != Vector4.ZERO else Vector4.ZERO
	floor_tread = treads.get(slope, 0.0)


static func _slope_near(at: Vector2) -> Vector4:
	for slope in slopes:
		if at.x < slope.x - SLOPE_REACH or at.x > slope.z + SLOPE_REACH:
			continue
		var y := lerpf(slope.y, slope.w, clampf((at.x - slope.x) / (slope.z - slope.x), 0.0, 1.0))
		if absf(y - at.y) < SLOPE_NEAR:
			return slope
	return Vector4.ZERO


## 會走路的物體在斜坡上：上下坡一樣快，往下走時貼著地面不會一格一格離地（BG-164）。
static func walk_slopes(body: CharacterBody2D) -> void:
	body.floor_constant_speed = true
	body.floor_snap_length = 6.0
