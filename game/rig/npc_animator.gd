class_name NpcAnimator
extends HumanoidAnimator
## NPC 動畫器：不戰鬥的人物。待機時雙手自然下垂（不舉槍）、呼吸；可以坐、靠牆、蹲；說話時點頭與手勢，聆聽時微微偏頭，揮手；
## 每個角色可以有專屬的工作循環（攪鍋、敲打、打字…）。全部由資料驅動（art/rigs/npc_animations.json），沒有動畫程式要改。
##
## 沿用 HumanoidAnimator 的骨架計算、彈簧骨（頭髮、衣襬）與套用流程，只換掉「目標角度怎麼算」：
## 角色在走、跑、跳、蹲、格擋、倒下、持武器或瞄準時，仍交給人形動畫器處理（過場裡的演員常常這樣用）。

## 遠側手臂的姿勢角度在這個範圍內算「垂著」（弧度）。
const FAR_ARM_HANGING := 0.4
const FAR_ARM_RAISED := 0.8  ## 到這裡就完全照姿勢資料
## Wrist offsets from the head joint in forearm lengths, near side first.
const COVER_OFFSETS := [Vector2(0.53, -0.27), Vector2(0.17, -0.47)]
const COVER_PALM_ANGLES := [-1.28, -1.72]
const COVER_MAX_FLEX := 2.35
const COVER_WRIST_FLEX := 0.55
const DATA_PATH := "res://art/rigs/npc_animations.json"
const FADE_SPEED := 5.0
const GATE_EDGE := 0.25
## 工作循環開始、停止的淡入淡出秒數。
const LOOP_FADE := 0.45
## 姿勢切換沒有寫在 transitions 時的預設秒數。
const DEFAULT_TRANSITION := 0.45
## 姿勢下沉與搆腳下沉交叉時的圓滑寬度（腿長的比例）。
const SAG_BLEND := 0.012
## 骨盆下沉接近上限時的圓滑寬度（像素）。
const SHIFT_CAP_BLEND := 3.0
## 起身時腳收回到身體下方所用的進度（前 55%，比骨盆升起早）。
const FEET_TUCK := 0.55
## 站→坐開頭把腳的 IK 淡入、坐→站做完之後把腳的 IK 淡掉的秒數（快的角色也不少於這個時間，否則換腳的那幾格會跳）。
const HANDOFF_TIME := 0.3
## 沒有資料時的站姿交接（腳在骨盆下、膝微彎）。
## reach 不能接近 1：腿接近打直時兩骨 IK 的膝角對高度是平方根關係，骨盆緩停時膝蓋仍等速伸直再突然停住（跳格）；
## 交接時膝蓋保留一點彎曲，最後的伸直交給 IK→站姿的緩入緩出。
const DEFAULT_HANDOFF := {"x": [0.1, -0.15], "sag": 0.0, "reach": 0.99}

## 舞台座面可按演員腿長校準坐姿下沉；-1 沿用原資料。只覆寫此動畫器，仍由既有雙骨 IK 固定腳底與骨長。
var seated_sag := -1.0:
	set(value):
		if value != -1.0 and (not is_finite(value) or value < 0.0 or value > 0.9):
			push_warning("[NpcAnimator] seated_sag must be -1 or a finite fraction in 0..0.9")
			return
		seated_sag = value
		_seated_feet_cache.clear()
var _seated_feet_cache: Dictionary = {}


## 資料裡所有工作循環的名稱（驗證 NPC 資料用）。
static func loop_names() -> PackedStringArray:
	var names := PackedStringArray()
	var loops: Variant = RigLibrary.load_json(DATA_PATH).get("loops", {})
	if typeof(loops) == TYPE_DICTIONARY:
		for key: Variant in (loops as Dictionary).keys():
			names.append(str(key))
	return names


static var _reported: Dictionary[String, bool] = {}

var _use_npc := false
## 姿勢資料的 feet（腳踩實地）：目前姿勢的、最後一個有效的（淡出時還要用）、與淡入淡出的權重。
var _feet_last: Dictionary = {}
var _feet_w := 0.0
var _w_talk := 0.0
var _w_listen := 0.0
var _w_wave := 0.0
var _head_cover := 0.0
## 生命感層（NE-206）：飄動、呼吸變化、重心轉移、轉頭、說話的手勢與彈簧餘勢。第一次用到才建立。
var _life: NpcLife
var _breath_phase := 0.0
## 姿勢切換（NE-250）：目前的姿勢、切換的進度與資料、切換起點（上一格混合後的基本姿勢）與目前混合的結果。
var _pose_now := &""
var _pose_before := &""  # 過渡的前半段還顯示這個姿勢的零件
var _parts_pose := &""  # 目前顯示的是哪個姿勢的專屬零件
var _trans_t := -1.0
var _trans_def: Dictionary = {}
var _target_base: Dictionary = {}
var _across_first := 0  ## 換姿勢時先踏哪隻腳
var _across_from := 0.0  ## 過渡到幾成才開始踏（途中轉身會從那一刻重踏）
var _trans_raw := 0.0
var _turn_rise_only := false  ## 前後的位置交給換姿勢的踏步，這裡只把抬著的腳放下
var _turn_first := -1  ## 踏步時先動哪隻腳；-1＝還沒決定
var _from_base: Dictionary = {}
var _base_now: Dictionary = {}
var _feet_from: Dictionary = {}
var _feet_to: Dictionary = {}
var _feet_weight := 0.0
## 坐↔站切換中，站姿交接位置的「搆腳下沉」佔多少（0＝純姿勢、1＝完全是交接位置）：讓骨盆高度平順地收斂到交接位置。
var _feet_floor := 0.0
var _posture_u := 1.0
var _feet_floor_def: Dictionary = {}
## 臥姿（poses 的 lie：躺定時最低的骨頭離腳底地面多高）：權重 0＝站在腳上，1＝身體貼地；過渡中依進度內插（NE-507）。
var _lie_w := 0.0
var _lie_h := 0.0
var _lie_w_from := 0.0
var _lie_h_from := 0.0
## 工作循環：目前播放的循環、淡入淡出權重、累計圈數（小數＝圈內進度）與這一圈的長度、幅度倍率（每圈略有不同）。
var _loop_name := &""
var _w_loop := 0.0
var _loop_u := 0.0
var _loop_cycle := -1
var _cycle_period := 1.0
var _cycle_amp := 1.0


## Optional flat bone-angle additions for existing non-standing NPC postures.
## Validate once per animator; npc.stand keeps its established reader unchanged.
var _posture_adjustments: Dictionary = {}

## 連續身體的動態（NE-585）；外觀不是人形骨架時是 null，照舊的做法動。
var _body: BodyMotion
var _walk: WalkCycle
var _walking := false
var _walk_stride := 1.0
var _step_open := 1.0  ## 起步的第一步是小步，這是步幅張開了多少
var _load := Vector2.ZERO  ## 兩手提著多重（RigInput.carry）
var ride := Vector2.ZERO  ## 走路時上身隨步伐離開平均位置多少（骨架座標），端在身前的手跟著動
var _ride_mean := Vector2.INF
var _turn_t := 1.0
var _arms_npc := true
var _bow := Vector2.ZERO  ## 彎背低頭現在做到多少（RigInput.npc_bow）
var _arms_mix := 0.0
var _arms_from: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _arms_shown: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  ## 上一格畫面上的手臂角度
var _turn_from: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  ## 踏步前兩腳的位置（x 含骨盆的偏移，y＝離地）
var _turn_angles: Array[float] = [0.0, 0.0]
var _turn_carry := 0.0  ## 踏步開始那格，骨盆比新站姿低多少，踏完歸零
var _turn_from_walk := false
var _walk_shift := 0.0
var _gait_offsets: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _gait_angles: Array[float] = [0.0, 0.0]
var _delta := 0.0
var _speed := 0.0
## 腳在原地時的位置（相對各自髖關節）與骨盆下沉；起步、停下時從這裡接到步伐。
var _rest_offsets: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _rest_sag := 0.0
## 每隻腳離步態算出的位置多遠（x 前後、y 高度、z 腳掌角度）：踩著時跟著地面走，抬起來以後在前擺途中收掉。
var _step_keep: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_from: Array[float] = [0.0, 0.0]  ## 這次前擺從哪裡（0～1）開始收
var _planted: Array[float] = [NAN, NAN]  ## 上一格踩著的腳在髖關節前方多遠；沒踩著是 NAN
var _leaves: Array[float] = [0.0, 0.0]  ## 照上一格的步幅，腳會在髖關節前後哪裡離地
var _stance_keep: Array[float] = [0.0, 0.0]  ## 停下後腳和站姿差多遠
var _first_step := false
var _was_walking := false
var _gait_change := 1.0
var _gait_moved: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## 每隻腳上一格動了多少（x、離地、腳掌角度）
var _gait_rate: Dictionary[StringName, float] = {}  ## 每根骨頭上一格轉了多少
var _slow_sag := 0.0  ## 從小跑慢下來那一格，骨盆比走路低多少
var _gait_last: Dictionary[StringName, float] = {}  ## 上一格手腳每根骨頭的角度與骨盆位置
var _gait_last_hip := Vector2.ZERO
var _gait_diff: Dictionary[StringName, float] = {}  ## 換步態那一格，舊姿勢和新姿勢差多少
var _gait_diff_hip := Vector2.ZERO
var _balance: Dictionary = {}
var _balance_poses: Array = []
var _base_def := {}  ## 上一次讀的姿勢資料與結果：同一個姿勢每格都一樣，不重讀
var _base_mine := {}
var _base_cache := {}
var _skip_apply := false
var _skip_chain := false
var _balance_want := 0.0
var _balance_wait := 0
var _leg_lock := 1.0  ## 站定的程度：1 腿站直
var _balance_speed := 5.0
var _balance_limit := 0.0
var _balance_gain := 0.85
var _leg_turn := 0.0  ## 現在兩腿根部前後錯開多少
var _balance_x := 0.0
var _weight := Vector3.ZERO  ## 起步停下的重心：速度快慢兩種追法（走路速度的倍數），z 是頭跟上的那一份
var _hands: Dictionary = {}
var _own_feet: Dictionary = {}  ## 這個人坐著時兩隻腳習慣放哪裡（npc.body.feet，格式同姿勢資料的 feet.x）
var _wrist_limit := PI  ## 手腕最多彎多少（弧度）
var _fist_limit := PI  ## 握著東西時手腕最多彎多少：握拳時手腕是直的
var _fist := [0.0, 0.0]  ## 兩隻手握起來了多少（0～1）
var _elbow_limit := 0.0  ## 上臂和前臂最小的夾角（弧度）
var _rest_arm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## 手放在腿上時，三段手臂比姿勢資料多轉了多少
var _arm_busy := PackedFloat32Array([0.0, 0.0])
const ELBOW_REST := 0.06  ## 手往後擺到底時手肘還彎多少（弧度）
const SWING_BACK := 0.09  ## 前擺時手肘會彎、看起來偏前，整個擺動往後挪一點，前後才一樣遠
const HAND_DROOP := 1.4  ## 手掌順著前臂時手腕的角度（弧度）
const HOLD_TWIST := 1.4  ## 走路時手上拿著東西，肩膀最多轉多少（同 walk 的 twist）：再多肩頭和袖窿會露出來
const BARE_SLIDE := 0.0  ## 沒有外套擋著時遠側肩膀往前多少：往前一點肩頭就從胸前露出來
var _holding := 0.0  ## 手正放在指定的地方有幾成（上一格）：手有事做時肩膀跟著穩住
var _held := 0.0  ## _holding 慢慢跟上的值
var _far_slide := 0.0  ## 姿勢資料的手臂這一格讓遠側肩膀往前多少（骨架像素）
var _slide_from := 0.0  ## 起步、停步那一刻的 _far_slide，和手臂的角度一起接過去
var _slide_shown := 0.0
var _leg_feet: Dictionary = {}  ## 沒寫 feet 的姿勢，由腿的角度換算出來的落腳點
var _knee_radius := KNEE_RADIUS
var _toe_lift := 0.0  # 單膝跪時後腳用腳尖撐地，腳踝要多抬高多少（大腿長）；腳越長越高
var _seen_glances := 0
## 手要放的地方離肩膀太近時不放（手肘會折到背後）：從手臂全長的這兩個比例之間淡入。
const REST_HAND_NEAR := 0.42
const REST_HAND_FAR := 0.6
const STAND_SAG_BLEND := 0.045
const STEP_SAG_BLEND := 0.09  ## 換姿勢的途中腳踏遠時，骨盆提早一點、圓滑地下降，膝蓋不會打直後猛然彎下
const REST_HAND_SPEED := 5.5
const LEAN_AWAY := 0.2  ## 最多讓這麼多，再多就成了挺胸
const PALM_CLOSE := 0.004
const PALM_STEPS := 16  ## 手掌轉了手腕就跟著移，來回算幾次才對得起來
const SHOULDER_BACK := 1.0  ## 上臂往後伸的極限（弧度，約 57°）；手要放的地方會讓它超過時，上身往後讓到剛好不超過
const SHOULDER_OVER := 2.3  ## 從這個角度起算手臂是舉過頭繞下來，不是往後折
const KNEE_RADIUS := 0.13  ## 膝蓋中心離地多高（大腿長的比例）；褲子厚、膝蓋細的角色在 npc.body.kneel.knee_radius 蓋過
## 遠側的手在身前時，手肘至少在原本肩膀前面多少（腰到頸根的比例）；再大，瘦的人遠側肩膀會從胸口前面突出來（NE-695）
const FAR_ELBOW_AHEAD := 0.12
const FAR_SHOULDER_LEAST := 0.16  ## 肩膀至少往前這麼多：近側手擺到前面時，遠側的肩頭才不會從背後露出來
const FAR_SHOULDER_MOST := 0.5
const HAND_IN_FRONT := 0.25   ## 手腕超過肩膀這麼多就完全照規則，之前漸漸加上去
const ARM_OUT := Vector2(0.97, 1.0)  ## 伸手拿東西伸到全長的幾成開始不送、完全不送：搆不搆得到照原本的肩膀算
const PALM_NEAR := 3.8  ## 拿著的點離手腕超過這麼遠（托碗），肩膀就要留在手腕後面；送到手腕正上方時手掌的角度有兩個答案，手會跳
const PALM_ROOM := 2.5  ## 每多遠一點，肩膀多留幾倍
const SHOULDER_FOLD := 0.75   ## 肩膀往前送時，手肘最多折到這個角度（弧度，PI＝打直）
const STAND_REACH := 0.997
const SETTLED_SAG_BLEND := 0.008
const BALANCE_EVERY := 3  ## 全身重心幾格算一次；骨盆本來就慢慢移過去，不必每格算
const LEG_LOCK_TIME := 0.7
const STEP_OPEN_TIME := 0.45  ## 起步後多久步幅張到平常大小
const RIDE_SETTLE := 2.5
const START_CYCLE := 0.17  ## 起步時步態從哪裡開始：前腳踩著、後腳剛要離地
const STEP_KEEP := 0.4  ## 踩著的腳最多離步態算出的位置多遠（腿長比例），再遠就讓它跟著步態走
const STANCE_KEEP := 0.1  ## 停下時踩在前面的腳，離站姿不到這麼遠就留在原地（腿長比例）
## 剛從走換成小跑時的步子（腿長的倍數）與踩地比例；逐格量過，這組換過去最不跳。
const JOG_STRIDE := 1.75
const JOG_DUTY := 0.54
const GAIT_CHANGE_TIME := 0.22  ## 走和小跑互換時，前一種姿勢多久淡掉（秒）
const ARM_EASE_TIME := 0.3
const NPC_KNEEL_SPEED := 2.0
const TURN_TIME := 0.4  ## 原地轉身：身體先轉，兩腳一前一後踏過去
const TURN_DIP := 0.02  ## 踏步時膝蓋鬆多少（腿長比例）
const TURN_BEND := 0.1  ## 身體轉到側面時膝蓋鬆多少：每窄掉一成，骨盆低腿長的 1%
const TURN_LEAN := 0.09  ## 剛轉過去時上身還留在後面一點
const TURN_LIFT := 0.07
const LEG_UNLOCK_TIME := 0.18
const STAND_MIDDLE := -0.03  ## 站著時兩腳中點在骨盆前後的位置（大腿長的比例）
## 換姿勢時腳要挪超過這個距離（大腿長的比例）就抬起來踏過去，不在地上滑。
const STEP_FROM := 0.12
const STEP_LIFT := 0.12
## 彎背低頭每秒追上多少；彎的那一份有多少在背的上半段。
const BOW_SPEED := 3.0
const BOW_HIGH := 0.65
## 起步與停下的重心：身體先往要去的方向傾、停下時多往後坐一點，頭晚一點才跟上（NE-530）。
const WEIGHT_FAST := 13.0  ## 每秒追上多少：身體感覺到速度變了
const WEIGHT_SLOW := 4.5  ## 重心跟上來
const WEIGHT_HEAD := 7.0  ## 頭跟上身體
const WEIGHT_LEAN := 0.2  ## 從站著變成一般走路速度時，上身最多傾多少（弧度的倍率）
const FIST_TIME := 0.12  ## 握起來時手腕轉直要多久


func _init(rig: CharacterRig) -> void:
	super(rig)
	_posed_once = false
	var arms := SoftBody.tuning("arms", rig.skin_id)
	_wrist_limit = deg_to_rad(clampf(SoftBody.number(arms, "wrist", 50.0, "arms", rig.skin_id), 0.0, 180.0))
	_fist_limit = minf(_wrist_limit, deg_to_rad(clampf(SoftBody.number(arms, "fist", 50.0, "arms", rig.skin_id), 0.0, 180.0)))
	_elbow_limit = deg_to_rad(clampf(SoftBody.number(arms, "elbow", 40.0, "arms", rig.skin_id), 0.0, 90.0))
	if rig.has_soft_body():
		_body = BodyMotion.new()
		_body.setup(rig)
		_walk = WalkCycle.new()
		_walk.setup(rig.skin_id)
		_balance = SoftBody.tuning("balance", rig.skin_id)
		var balanced: Variant = _balance.get("poses", [])
		_balance_poses = balanced if balanced is Array else []
		_hands = SoftBody.tuning("hands", rig.skin_id)
		_own_feet = SoftBody.tuning("feet", rig.skin_id)
		_knee_radius = SoftBody.number(SoftBody.tuning("kneel", rig.skin_id), "knee_radius", KNEE_RADIUS, "kneel", rig.skin_id)
		_toe_lift = SoftBody.number(SoftBody.tuning("kneel", rig.skin_id), "toe_lift", 0.0, "kneel", rig.skin_id)
		_balance_speed = SoftBody.number(_balance, "speed", 5.0, "balance", rig.skin_id)
		_balance_limit = SoftBody.number(_balance, "limit", 0.55, "balance", rig.skin_id) * rig.rest(&"leg_front_lower").length()
		_balance_gain = SoftBody.number(_balance, "gain", 0.85, "balance", rig.skin_id)
		_cache_chain(true)
	var mine: Variant = RigLibrary.load_json(MOTION_PATH % rig.skin_id).get("npc", {})
	if typeof(mine) != TYPE_DICTIONARY:
		return
	var known: Variant = RigLibrary.load_json(DATA_PATH).get("poses", {})
	for posture: String in (known as Dictionary).keys() if typeof(known) == TYPE_DICTIONARY else []:
		if posture == "stand" or not mine.has(posture):
			continue
		var values: Variant = mine[posture]
		var accepted: Dictionary = {}
		if typeof(values) != TYPE_DICTIONARY:
			RigLibrary.report_once("npc.posture:%s:%s" % [rig.skin_id, posture], "[NpcAnimator] art/motion/%s.json: npc.%s requires a flat bone-angle dictionary; using default." % [rig.skin_id, posture])
			continue
		for key: Variant in values:
			var value: Variant = values[key]
			# hip_x／hip_y：這個角色在這個姿勢的骨盆位移（骨架像素，加在姿勢資料上；腿長、靴底不同的角色跪下時膝蓋才貼得到地，NE-551）
			if str(key) in ["hip_x", "hip_y"] and typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and absf(float(value)) <= 12.0:
				accepted[StringName("_" + str(key))] = float(value)
				continue
			if rig.bone(StringName(str(key))) == null or typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > PI:
				RigLibrary.report_once("npc.posture:%s:%s:%s" % [rig.skin_id, posture, key], "[NpcAnimator] art/motion/%s.json: npc.%s.%s requires an existing bone and finite angle within +/-PI; using default." % [rig.skin_id, posture, key])
				continue
			accepted[StringName(str(key))] = float(value)
		_posture_adjustments[StringName(posture)] = accepted


func _body_pose(delta: float, input: RigInput, v: Vector2, aim_angle: float) -> Dictionary:
	_head_cover = 0.0
	_delta = delta
	for side in 2:
		var gripping := input.hand_grip_front if side == 0 else input.hand_grip_back
		# 開場就拿著東西（伸手時間 0）：直接握好，不在鏡頭裡轉過去。
		_fist[side] = 1.0 if gripping and _fist[side] == 0.0 else move_toward(_fist[side], input.closing[side], delta / FIST_TIME)
	_speed = v.x
	_use_npc = _is_npc_state(input)
	_spring_push = {}
	if _body != null:
		_load = input.carry
		_body.set_load(_load)
		_body.step_shoulders(delta, _walking)
	_bow = _bow.lerp(input.npc_bow, 1.0 - exp(-BOW_SPEED * delta))
	if not _use_npc:
		_show_pose_parts(&"")
		if _body == null:
			return super._body_pose(delta, input, v, aim_angle)
		var moving := _moving_pose(delta, input, v, aim_angle)
		_shift_weight(moving, delta, v.x, input)
		return moving
	_walking = false
	var pose := _posture_pose(delta, input)
	if _body != null:
		_shift_weight(pose, delta, v.x, input)
		pose[&"_hip_x"] = float(pose.get(&"_hip_x", 0.0)) + _balance_x
		_body.split_spine(pose, _pose_before, _pose_now, posture_progress())
		if _lie_w <= 0.0:
			_body.share_bow(pose)
		_bow_down(pose)
		_body.limit_spine(pose, _lie_w > 0.0)
		# 腳用 IK 踩滿的時候，落腳那一步會照新的骨盆高度整副重套，這之前沒有人讀位置：先不套
		_skip_apply = _lie_w <= 0.0 and _feet_weight >= 1.0 and not _feet_to.is_empty()
		_skip_chain = _skip_apply
	return pose


## 提著重物的人身體被重量穩住，幾乎不晃；不然停下後手已經去放東西，肩膀還在回正，手會碰不準。
func _shift_weight(pose: Dictionary, delta: float, speed: float, input: RigInput) -> void:
	var pace := clampf(speed / (float(_walk.tune["speed_at"]) * _leg_length), -1.5, 1.5) if _lie_w <= 0.0 else 0.0
	_weight.x = lerpf(_weight.x, pace, 1.0 - exp(-WEIGHT_FAST * delta))
	_weight.y = lerpf(_weight.y, pace, 1.0 - exp(-WEIGHT_SLOW * delta))
	var lean := (_weight.x - _weight.y) * WEIGHT_LEAN * (1.0 - clampf(maxf(input.carry.x, input.carry.y), 0.0, 1.0))
	_weight.z = lerpf(_weight.z, lean, 1.0 - exp(-WEIGHT_HEAD * delta))
	if absf(lean) + absf(_weight.z) < 0.0005:
		return
	pose[&"chest"] = float(pose.get(&"chest", 0.0)) + lean
	pose[&"head"] = float(pose.get(&"head", 0.0)) - _weight.z


## 彎的是背的上半段，脖子與頭再往前低：下半身照樣站著、走著。
func _bow_down(pose: Dictionary) -> void:
	if _bow.is_zero_approx():
		return
	pose[&"chest"] = float(pose.get(&"chest", 0.0)) + _bow.x * (1.0 - BOW_HIGH)
	pose[SoftBody.UPPER_CHEST] = float(pose.get(SoftBody.UPPER_CHEST, 0.0)) + _bow.x * BOW_HIGH
	for bone_name: StringName in [&"neck", &"head"]:
		pose[bone_name] = float(pose.get(bone_name, 0.0)) + _bow.y * 0.5


## 走、跑、持武器等由人形動畫器處理的狀態：步伐換成人走路的樣子，並接上同一套呼吸與脊椎。
func _moving_pose(delta: float, input: RigInput, v: Vector2, aim_angle: float) -> Dictionary:
	_turn_t = 1.0
	if _gait_w <= 0.0:
		_step_open = 0.0
		_first_step = true
		_was_walking = _walk.is_walk(v.x, _leg_length)
		_gait_change = 1.0
		_slow_sag = 0.0
		_gait_last.clear()
		var back_first := _rest_offsets[1].x + _rig.rest(LEG_CHAINS[1][0]).x > _rest_offsets[0].x + _rig.rest(LEG_CHAINS[0][0]).x
		var start := START_CYCLE if v.x >= 0.0 else _walk.duty - START_CYCLE + 0.5  # 倒退時反過來：後面的腳踩著，前面的腳往後跨
		_phase = (start + (0.5 if back_first else 0.0)) * TAU  # 起步：前腳正踩在身體下面、後腳正要跨出去，和站著的樣子最接近，腳不用貼地滑過去
	var phase := _phase
	var pose := super._body_pose(delta, input, v, aim_angle)
	_balance_x = lerpf(_balance_x, 0.0, 1.0 - exp(-6.0 * delta))
	_walking = _gait_on and not input.crouching and _walk.is_walk(v.x, _leg_length)
	if _walking:
		_step_open = move_toward(_step_open, 1.0, delta / STEP_OPEN_TIME)
		# 提著重物步子會變小，但換腳不快過上限，不然看起來是碎步（起步那一步照樣從小步張開）
		_walk.set_pace(v.x, _leg_length)
		var back := 1.0 if v.x < 0.0 else 0.0
		_walk.back = back if _gait_w <= 0.0 else move_toward(_walk.back, back, SLOW_BLEND_SPEED * delta)
		var least := 2.0 * absf(v.x) / MAX_WALK_STEPS * lerpf(float(_walk.tune["open"]), 1.0, _step_open)
		_walk_stride = maxf(_walk.stride(v.x, _leg_length, maxf(_load.x, _load.y), _step_open), least)
		_phase = phase + v.x * TAU / _walk_stride * delta
		if input.in_step_with != null and input.in_step_with._walking:
			_walk_stride = input.in_step_with._walk_stride
			_phase = input.in_step_with._phase + PI
		var swing := cos(_phase)
		pose[&"chest"] = float(pose[&"chest"]) + float(_walk.tune["lean"])
		# 腳一著地上身往前點一下、經過支撐腳上方時挺回來；頭補回大半，眼睛才穩。步子小就點得少
		var nod := float(_walk.tune["nod"]) * _walk.roll(_walk_stride, _leg_length) * cos(_phase * 2.0 - 0.5)
		pose[&"chest"] = float(pose[&"chest"]) + nod * 0.5
		pose[SoftBody.UPPER_CHEST] = float(_walk.tune["shoulder"]) * 0.5 * cos(_phase * 2.0) + nod * 0.5
		# 頭晚一點點才補回來，點頭會從背傳到頭上，不是整塊一起動
		var late := float(_walk.tune["nod"]) * _walk.roll(_walk_stride, _leg_length) * cos(_phase * 2.0 - 0.5 - float(_walk.tune["head_late"]))
		pose[&"head"] = float(pose.get(&"head", 0.0)) - late * float(_walk.tune["head_keep"])
		pose[&"hip"] = float(pose.get(&"hip", 0.0)) + float(_walk.tune["pelvis"]) * swing
		var counter := _chest_counter()
		pose[&"chest"] = float(pose[&"chest"]) - float(_walk.tune["pelvis"]) * swing - counter
		pose[&"head"] = float(pose[&"head"]) + counter * float(_walk.tune["head_keep"])
	if input.crouching and pose.has(&"_hip_y"):
		# 骨盆與膝蓋一起彎下去，不先掉一截
		var down := _smoother(maxf(_kneel_w, _squat_support))
		pose[&"_hip_y"] = float(pose[&"_hip_y"]) * down
		for chain: Array in LEG_CHAINS:
			for bone_name: StringName in chain:
				pose[bone_name] = float(pose.get(bone_name, 0.0)) * down
	if input.dead:
		return pose
	_body.breathe(delta, _body.style_for(input.npc_breath, &"", _rig.expression()), 1.0, 0.0, 0.0, v.x)
	_body.split_spine(pose, &"walk", &"walk", 1.0)
	_bow_down(pose)
	return pose


func _posture_pose(delta: float, input: RigInput) -> Dictionary:
	var data := RigLibrary.load_json(DATA_PATH)
	var pose: Dictionary = {}
	for bone_name in _chain_names if _body != null else _rig.bone_order():
		pose[bone_name] = 0.0
	# 手的貼圖朝 +X 畫：先轉到順著前臂，姿勢與循環的手部角度再疊上去。
	for hand_bone: StringName in [&"hand_front", &"hand_back"]:
		if pose.has(hand_bone):
			pose[hand_bone] = HAND_FOLLOWS_FOREARM
	var mine: Dictionary = _motion["npc"]  # 這個角色自己的站姿微調與說話的速度、幅度
	if _life == null:
		_life = NpcLife.new()
		var life_defaults: Variant = data.get("life", {})
		var gestures: Variant = data.get("gestures", {})
		_life.setup(_rig.skin_id, life_defaults if typeof(life_defaults) == TYPE_DICTIONARY else {}, mine.get("life", {}),
				gestures if typeof(gestures) == TYPE_DICTIONARY else {})
	# 基本姿勢：切換時有預備動作（例如起身前上身先前傾）與緩入緩出，不是瞬間換或等速滑過去。
	_step_posture(data, mine, input.npc_pose, delta)
	_show_pose_parts(_pose_now if posture_progress() >= _pose_parts_switch_point() else _pose_before)
	for key: StringName in _base_now:
		pose[key] = float(pose.get(key, 0.0)) + float(_base_now[key])
	# 這個姿勢的遠側手臂只是垂著（上臂、前臂都接近垂直）：改用這副骨架量出來的藏手角度，手才不會從髖前緣探出來（NE-222）。
	var still := input.npc_pose == &"rest" or bool(_entry(data, "poses", str(input.npc_pose), "stand").get("still", false))
	# 換姿勢時手臂會經過這個範圍：越接近垂著就藏得越多，不能一過線就整隻換角度。
	if _far_arm_tuck.is_finite():
		var raised := maxf(absf(float(pose.get(&"arm_back_upper", 1.0))), absf(float(pose.get(&"arm_back_lower", 1.0))))
		var tuck := 1.0 - smoothstep(FAR_ARM_HANGING, FAR_ARM_RAISED, raised)
		if tuck > 0.0:
			pose[&"arm_back_upper"] = lerpf(float(pose.get(&"arm_back_upper", 0.0)), _far_arm_tuck.x, tuck)
			pose[&"arm_back_lower"] = lerpf(float(pose.get(&"arm_back_lower", 0.0)), _far_arm_tuck.y, tuck)
	var resting := still
	var breath_rate := 1.0
	var extra_breath := 0.0
	var inhale := 0.0
	# 生命感：緩慢飄動、重心轉移、轉頭看一下、呼吸速率變化與嘆氣、說話前吸氣與重音手勢、聆聽點頭、小動作。
	if not resting:
		var busy := input.waving or input.npc_still or _loop_name != &"" or input.npc_loop != &""
		var life := _life.step(delta, {"posture": input.npc_pose, "talking": input.talking, "listening": input.listening, "close": input.npc_close, "busy": busy, "fidget": input.npc_fidget,
				"steady": _loop_name != &"" and bool(((data.get("loops", {}) as Dictionary).get(String(_loop_name), {}) as Dictionary).get("steady", false)),
				"thigh": _rig.rest(&"leg_front_lower").length()})
		_raise_arms_from_standing(pose, data, life["gesture"])
		_spring_push = life["gesture"]
		_add_bones(pose, life["bones"], 1.0)
		_head_cover = life["head_cover"]
		pose[&"_hip_x"] = float(pose[&"_hip_x"]) + float(life["hip_x"])
		if _body == null:
			pose[&"_hip_y"] = float(pose[&"_hip_y"]) + float(life["hip_y"])
		else:
			inhale = clampf(-float(life["hip_y"]) / 0.3, 0.0, 1.0)  # 開口前吸的那一口氣：胸口鼓起，不是整個人升高
			_note_busy_arms(life["gesture"])
			if _life.glances != _seen_glances:
				_seen_glances = _life.glances
				_rig.blink()
		breath_rate = float(life["breath_rate"])
		extra_breath = float(life["breath_extra"])
	# 呼吸：吸氣短、呼氣長（約 4：6），胸口與骨盆微微起伏（速率會緩慢變化，偶爾較深）。
	var idle: Dictionary = _motion["idle"]
	if _body != null:
		var own_rate := clampf(float(idle["breath_speed"]) / 2.2, 0.8, 1.25)
		_body.breathe(delta, _body.style_for(input.npc_breath, input.npc_pose, _rig.expression()), breath_rate * own_rate, extra_breath, inhale, 0.0)
		if resting:
			return pose
	else:
		_breathe_rigid(pose, idle, delta, breath_rate, extra_breath, resting)
		if resting:
			return pose
	_step_loop_and_overlays(data, mine, input, pose, delta)
	return pose


## 剛體軀幹（不是人形骨架的外觀）的呼吸：胸口與骨盆微微起伏。
func _breathe_rigid(pose: Dictionary, idle: Dictionary, delta: float, breath_rate: float, extra_breath: float, resting: bool) -> void:
	_breath_phase += delta * float(idle["breath_speed"]) * breath_rate
	var breath := breath_curve(fmod(_breath_phase / TAU, 1.0))
	pose[&"chest"] = float(pose.get(&"chest", 0.0)) + breath * (1.0 + extra_breath) * float(idle["breath_amp"])
	if not resting:
		pose[&"_hip_y"] = float(pose[&"_hip_y"]) + breath * float(idle["hip_bob"])


func _step_loop_and_overlays(data: Dictionary, mine: Dictionary, input: RigInput, pose: Dictionary, delta: float) -> void:
	# 專屬工作循環：開始與停止淡入淡出；換循環時先淡出舊的再淡入新的。
	_step_loop(data, input, pose, delta)
	# 說話、聆聽、揮手：緩入緩出地疊上去。
	var step := FADE_SPEED * delta
	_w_talk = move_toward(_w_talk, 1.0 if input.talking else 0.0, step)
	_w_listen = move_toward(_w_listen, 1.0 if input.listening and not input.talking else 0.0, step)
	_w_wave = move_toward(_w_wave, 1.0 if input.waving else 0.0, step * 0.7)
	for entry: Array in [["talk", _w_talk], ["listen", _w_listen], ["wave", _w_wave]] if _w_talk + _w_listen + _w_wave > 0.0 else []:
		var weight: float = NpcGesture._smooth(entry[1])
		if weight <= 0.0:
			continue
		var overlay := _entry(data, "overlays", entry[0], "")
		var talking: bool = entry[0] == "talk"
		var bones: Dictionary = overlay.get("bones", {})
		if talking and input.npc_arms_down:
			bones = bones.duplicate()
			for bone: String in bones.keys():
				if bone.begins_with("arm_"):
					bones.erase(bone)
		_add_bones(pose, bones, weight)
		_add_tracks(pose, overlay.get("tracks", []), weight * (float(mine["talk_amp"]) if talking else 1.0), 1.0, float(mine["talk_speed"]) if talking else 1.0)
	# 餘勢與過衝：頭、軀幹、前臂追目標角度時帶一點彈性。
	_life.follow_pose(pose, delta)


## 提早結束指定的手勢（例如蹲下抱頭之後站起來）：從目前位置平順收回。
func release_gesture() -> void:
	if _life != null:
		_life.release_cue()


## 手上的動作立刻放下（選單裡玩家一操作就呼叫）；小動作也算。
func drop_gesture(within := 0.18) -> void:
	if _life != null:
		_life.drop(within)


## 用走的最快多快（骨架自己的像素／秒）；再快就要用跑的。
func walk_speed() -> float:
	return float(_walk.tune["fastest"]) * _leg_length


## 步伐走到哪裡（弧度，一圈是左右各一步）；手上的東西跟著晃用。
func step_phase() -> float:
	return _phase


## 姿勢切換的進度（0~1，主要動作的緩動後進度；沒有在切換時是 1）。過場演員從座位起身時，用它讓身體落回地面與起身同步。
func posture_progress() -> float:
	return _posture_u if _trans_t >= 0.0 else 1.0


## Whether the last animation update actually used the NPC posture path.
func posture_active() -> bool:
	return _use_npc


## Consumed posture, including the completed foot-IK handoff; never advances it.
func posture_ready(target: StringName) -> bool:
	return _use_npc and _pose_now == target and _trans_t < 0.0


## 正在做的手勢或小動作；沒有就是空的。
func current_gesture() -> StringName:
	return _life.current_gesture() if _life != null else &""


## 讓這個 NPC 做一個指定的手勢或小動作（art/rigs/npc_animations.json 的 gestures）；還沒開始動畫、手勢不存在或姿勢不允許時回傳 false。
func play_gesture(gesture_name: StringName, hold_until_release := false) -> bool:
	if _life == null:
		return false
	return _life.play_gesture(gesture_name, _pose_now if _pose_now != &"" else &"stand", hold_until_release)


## 腳踩實地：姿勢資料有 feet 時，兩隻腳用 IK 平放在地面上（腳掌放平），骨盆下沉讓腿彎起來（不靠手調骨盆高度），
## 坐、蹲才不會懸空或陷進地面。所有數字都是比例，不同身高、腿長的骨架共用同一份資料：
## feet：{"x": [前腳, 後腳]（相對骨盆的前後位置，單位＝大腿長）, "sag": 骨盆下沉（單位＝髖到踝的腿長）, "reach": 腿伸展上限比例（預設 0.98）,
## "ankle": 腳掌跟著小腿的角度（跪著時腳背或腳尖著地）, "hip_height"、"ankle_height": 骨盆與腳踝離地多高（大腿長）。
## 跪坐用這兩個代替 sag：臀部要落到腳跟、腳背貼地，不受其他姿勢共用的下沉上限限制（_feet_from_height）}。
## 姿勢切換時用權重淡入淡出。
func _post_pose(delta: float, input: RigInput) -> void:
	if _body != null and not _use_npc and _walking:
		_feet_w = 0.0  # 起步：落腳交給步伐，它自己從原地的位置接過去
		return
	if _use_npc and _lie_w > 0.0:
		_feet_w = 0.0
		_ground_lying()
		return
	# NPC 姿勢中直接用切換算好的權重（已是平順曲線）；離開 NPC 狀態（開始走、拿武器）時才用固定速度淡出。
	_feet_w = _feet_weight if _use_npc else move_toward(_feet_w, 0.0, FADE_SPEED * delta)
	if _use_npc and not _feet_to.is_empty():
		_feet_last = _feet_to
	if _feet_w <= 0.001 or _feet_last.is_empty():
		return
	_feet_placed = true
	var thigh := _rig.rest(&"leg_front_lower").length()
	var xs: Variant = _feet_last.get("x", [0.0, 0.0])
	var lifts: Variant = _feet_last.get("lift", null)
	# 骨盆晃動、配平重心時腳留在原地：骨盆比姿勢資料的位置多移了多少，腳就往回補多少
	var drift := _hip_offset.x - float(_base_now.get(&"_hip_x", 0.0)) if _body != null and _use_npc else 0.0
	var ankle_up := _num(_feet_last, "ankle_up", 0.0) * thigh
	var toe_up := _num(_feet_last, "toe_up", 0.0) * thigh
	var offsets: Array[Vector2] = []
	var angles: Array[float] = []
	for i in LEG_CHAINS.size():
		var ratio := float((xs as Array)[i]) if typeof(xs) == TYPE_ARRAY and (xs as Array).size() > i else 0.0
		offsets.append(Vector2(ratio * thigh - drift, (float((lifts as Array)[i]) * thigh if lifts is Array else 0.0) + ankle_up + (toe_up if i == 1 else 0.0)))
		angles.append(0.0)
	var reach_ratio := float(_feet_last.get("reach", 0.98))
	var sag := float(_feet_last.get("sag", 0.0)) * _leg_length
	if _body != null and _use_npc:
		if _gait_w > 0.0:
			_stop_walking()
			if _trans_t >= 0.0 and _pose_now != &"stand" and not _feet_from.is_empty():
				# 一停下就彎腰、坐下：不先踏回站姿，直接從這一步的腳踏到新姿勢；抬著的那隻先落
				_leave_from(_gait_offsets[0].x + drift, _gait_offsets[1].x + drift, false)
				_across_first = 1 if _gait_offsets[1].y > _gait_offsets[0].y else 0
				_turn_rise_only = true
				for i in 2:
					offsets[i].x = _gait_offsets[i].x
			else:
				_choose_stance(offsets)
		_keep_stance(offsets)
		sag += _step_turn(offsets, angles, delta)
		if input.foot_marks.size() == offsets.size():
			for i in offsets.size():
				var mark := input.foot_marks[i] / _rig.body_scale()
				offsets[i] = Vector2(mark.x - (_global_pos[LEG_CHAINS[i][0]] as Vector2).x, -mark.y)
	# _place_feet 取「姿勢下沉」與「腳搆得到目標所需的下沉」較大的一個；起身時兩者交叉會讓骨盆突然停住（折角）。
	# 這裡先用平滑的最大值，交叉處圓滑過渡（_place_feet 是主角也用的共用流程，不改它）。
	var reach := _leg_length * reach_ratio
	# 坐↔站：骨盆高度往交接位置自己的「搆腳下沉」收斂（兩條曲線在速度為零處相會，不會在交會點急停）
	if _feet_floor > 0.0:
		var floor_reach := _leg_length * _num(_feet_floor_def, "reach", 0.99)
		var floor_x: Variant = _feet_floor_def.get("x", [0.0, 0.0])
		var floor_need := 0.0
		for i in 2:
			var ratio := float((floor_x as Array)[i]) if typeof(floor_x) == TYPE_ARRAY and (floor_x as Array).size() > i else 0.0
			floor_need = maxf(floor_need, _leg_length - sqrt(maxf(0.0, floor_reach * floor_reach - pow(ratio * thigh, 2.0))))
		sag += floor_need * _feet_floor
	var soften := _num(_trans_def, "soften", 1.0) if _trans_t >= 0.0 else 1.0
	var moving := 4.0 * posture_progress() * (1.0 - posture_progress()) * soften if _body != null else 0.0
	var sag_blend := SAG_BLEND
	if _body != null:
		# 站著時留一點圓滑，起身的最後膝蓋才不會猛然打直；坐、蹲的骨盆高度由姿勢資料決定，不加
		var standing := posture_progress() if _pose_now == &"stand" else (1.0 - posture_progress() if _pose_before == &"stand" else 0.0)
		# 站定以後慢慢把腿站直，要動之前先鬆開膝蓋
		var settled := _pose_now == &"stand" and posture_progress() >= 1.0 and not _gait_on and _turn_t >= 1.0
		_leg_lock = move_toward(_leg_lock, 1.0 if settled else 0.0, delta / (LEG_LOCK_TIME if settled else LEG_UNLOCK_TIME))
		sag_blend = lerpf(lerpf(SAG_BLEND, STAND_SAG_BLEND, standing * soften), STEP_SAG_BLEND, moving)
		sag_blend = lerpf(sag_blend, SETTLED_SAG_BLEND, _smoother(_leg_lock))
		# 轉身前先鬆開膝蓋：翻面那一格兩腳換了前後，腿伸直的話骨盆會突然掉一截
		sag = maxf(sag, (1.0 - _rig.turn_width) * TURN_BEND * _leg_length)
	for offset in offsets:
		var need := _leg_length - offset.y - sqrt(maxf(0.0, reach * reach - offset.x * offset.x))
		sag = _smooth_max(sag, need, sag_blend * _leg_length)
	if _turn_t < 1.0:
		if is_nan(_turn_carry):
			_turn_carry = _walk_shift - sag if _turn_from_walk else clampf(_rest_sag - sag, -TURN_DIP * _leg_length, TURN_DIP * _leg_length)
		sag += _turn_carry * (1.0 - _smoother(_turn_t))
	# 深蹲會碰到共用的下沉上限 GROUND_MAX_SHIFT：硬夾的話起身時骨盆要等下沉低於上限才突然開始動，這裡先平滑地靠近上限
	_sag_limit = _deepest(_feet_last)
	sag = _soft_cap(sag, _sag_limit - 0.25, SHIFT_CAP_BLEND)
	if _feet_w >= 1.0 or not _use_npc:
		_place_feet(offsets, angles, _feet_w, sag, reach_ratio, true)
		if _body != null and _use_npc:
			_lift_knees(offsets, angles, reach_ratio)
		_bend_ankles()
		if _body != null and _use_npc:
			for i in 2:
				_rest_offsets[i] = offsets[i]
			_rest_sag = _ground_shift
			_step_balance(delta)
		return
	# IK 只佔一部分（坐、蹲的開頭淡入，或起身最後交還給站姿）：骨盆高度在「站姿自己貼地的高度」與「IK 的下沉」之間按權重內插，
	# 而不是把下沉乘上權重——那會讓骨盆升高、IK 腿被拉直到奇異點而跳格。站姿貼地高度在 IK 之前用原本的腿算（不會互相影響）。
	var planted := clampf(_ground_y - _lowest_foot_y(), -GROUND_MAX_SHIFT, GROUND_MAX_SHIFT)
	_place_feet(offsets, angles, _feet_w, sag, reach_ratio, false)
	var shift := lerpf(planted, _ground_shift, _feet_w)
	var hip := _rig.bone(&"hip")
	if hip != null:
		hip.position.y += shift - _ground_shift  # 只移骨盆（_apply_body 會把 IK 解好的腿蓋回原本角度）
	_ground_shift = shift
	_forward_kinematics()
	_bend_ankles()


## 跪著時膝蓋貼地、不沉進地裡：腿長不同的人用同一份姿勢資料，骨盆高度在這裡依膝蓋校正。
func _lift_knees(offsets: Array[Vector2], angles: Array[float], reach_ratio: float) -> void:
	var radius := _rig.rest(&"leg_front_lower").length() * _knee_radius
	for pass_index in 2:
		var low := maxf((_global_pos[LEG_CHAINS[0][1]] as Vector2).y, (_global_pos[LEG_CHAINS[1][1]] as Vector2).y) + radius
		if low <= 0.05:
			return
		_place_feet(offsets, angles, 1.0, _ground_shift - low, reach_ratio)


## 重心配平：站、蹲、彎腰時讓全身重心落在兩腳之間偏前的地方（腳掌中段），彎腰時骨盆就會自然往後讓、蹲下時上身往前壓。
## 有東西托著身體的姿勢（坐、靠、跪、躺）不配平，慢慢回到姿勢資料寫的位置。
func _step_balance(delta: float) -> void:
	_balance_wait -= 1
	if _balance_wait > 0:
		_balance_x = lerpf(_balance_x, _balance_want, 1.0 - exp(-_balance_speed * delta))
		return
	_balance_wait = BALANCE_EVERY
	var want := 0.0
	if _balance_poses.has(String(_pose_now)):
		var middle := ((_global_pos[&"foot_front"] as Vector2).x + (_global_pos[&"foot_back"] as Vector2).x) * 0.5 + _rig.rest(&"foot_front").length() * 0.18
		var off := middle - BodyMass.center(_global_pos).x + (_life._shift_x if _life != null else 0.0)
		want = clampf(_balance_x + off * _balance_gain, -_balance_limit, _balance_limit)
	_balance_want = want
	_balance_x = lerpf(_balance_x, want, 1.0 - exp(-_balance_speed * delta))


func _forward_kinematics() -> void:
	if _skip_chain:
		_skip_chain = false
		return
	super._forward_kinematics()


## 骨頭角度套上去之後，再把呼吸、肩胛與骨盆左右擺寫到骨頭的位置上（同一格會重套好幾次，都從靜止值算起）。
func _apply_body() -> void:
	if _skip_apply:
		_skip_apply = false
		return
	super._apply_body()
	if _body == null:
		return
	_body.apply(float(_angles.get(SoftBody.UPPER_CHEST, 0.0)) + float(_overlay.get(SoftBody.UPPER_CHEST, 0.0)))
	var turn := cos(_phase) * _gait_w * 0.028 * _leg_length if _walking or _gait_w > 0.0 else 0.0
	if turn == _leg_turn:
		return
	_leg_turn = turn
	for i in 2:
		var root: StringName = LEG_CHAINS[i][0]
		_rig.bone(root).position = _rig.rest(root) + Vector2(turn if i == 0 else -turn, 0.0)


## 走路的落腳：腳掌滾動、骨盆隨支撐腿起落（WalkCycle）；起步與停下在「原地的腳」和步伐之間接，停下時空中的腳踏完才放下。
func _step_legs(stage_grounded: bool) -> void:
	if _body == null or not (_walking or (_use_npc and _gait_w > 0.0)):
		super._step_legs(stage_grounded)
		if _body != null:
			_note_step()
		return
	_cycle = fposmod(_phase / TAU, 1.0)
	var w := smoothstep(0.0, 1.0, _gait_w)
	var duty := _walk.duty
	var reach := _leg_length * float(_walk.tune["reach"])
	var offsets: Array[Vector2] = []
	var angles: Array[float] = []
	var sag := 0.0
	for i in LEG_CHAINS.size():
		var p := fposmod(_cycle + (0.0 if i == 0 else 0.5), 1.0)
		var stance := _on_ground(i, p)
		if _gait_on and _stance_known and stance and not _was_stance[i]:
			_footfalls = mini(_footfalls + 1, MAX_PENDING_FOOTFALLS)
		_was_stance[i] = stance
		var step := _keep_step(i, p, _walk.foot(p, _walk_stride, _leg_length, -_ground_y))
		var at := Vector2(step.x, step.y)
		offsets.append(at)
		angles.append(step.z)
		sag = maxf(sag, _leg_length - at.y - sqrt(maxf(0.0, reach * reach - at.x * at.x)))
	# 身體照步伐平順地起伏；只有起步、變速時腳搆不到地才多降一點（NE-704）
	sag = _smooth_max(sag, _walk.sag(_cycle, _walk_stride, _leg_length, -_ground_y), 0.01 * _leg_length)
	if _walking and not _was_walking:
		_slow_sag = _walk_shift - sag
	sag += _slow_sag * (1.0 - _smoother(_gait_change if _was_walking else 0.0))
	_stance_known = _gait_on
	_first_step = false
	_place_feet(offsets, angles, 1.0, lerpf(_rest_sag, sag, w), lerpf(STAND_REACH, float(_walk.tune["reach"]), w), false, _land_sag())
	_note_step()
	_held = move_toward(_held, _holding, SLOW_BLEND_SPEED * _delta)
	_holding = 0.0
	_body.set_twist(cos(_phase) * w * lerpf(float(_walk.tune["twist"]), minf(float(_walk.tune["twist"]), HOLD_TWIST), _held) * (1.0 - 0.5 * maxf(_load.x, _load.y)))


## 這隻腳現在踩著嗎。慢下來時踩地的比例會變長，已經抬起來的腳不能又算回踩著，不然會往回跳一下、多響一聲腳步。
func _on_ground(i: int, p: float) -> bool:
	var lifted := _speed >= 0.0 and _was_walking and not _first_step and is_nan(_planted[i])
	return p < _walk.duty and not (lifted and p > 0.5 * _walk.duty)


## 踩著的腳釘在地上：步幅隨速度變大變小時，步態算出的落腳點會跟著動，差多少就補多少；抬起來以後在這次前擺裡收掉。
## 起步的第一步從站著的位置開始，兩隻腳都不會貼地滑過去。
func _keep_step(i: int, p: float, step: Vector3) -> Vector3:
	var duty := _walk.duty
	var t := clampf((p - duty) / (1.0 - duty), 0.0, 1.0)
	if _first_step:
		_step_keep[i] = Vector3(_rest_offsets[i].x, _rest_offsets[i].y, 0.0) - step
		_step_from[i] = t
		_planted[i] = NAN
	elif _walking and not _was_walking:
		# 從小跑慢下來：從小跑最後踩的地方接著走，踩著的腳不會被拉到走路的位置
		# 照上一格的動法再走一格（_gait_moved），前擺中的腳才不會頓一下
		_step_keep[i] = Vector3(_gait_offsets[i].x - (_leg_turn if i == 0 else -_leg_turn), _gait_offsets[i].y, _gait_angles[i]) + _gait_moved[i] - step
		_step_from[i] = t
		_planted[i] = NAN
	if _on_ground(i, p):
		var flat := _walk.planted(p, _walk_stride) + (_global_pos[LEG_CHAINS[i][0]] as Vector2).x  # 髖關節自己也會前後擺
		if is_finite(_planted[i]):
			var limit := STEP_KEEP * _leg_length
			_step_keep[i].x = clampf(_step_keep[i].x - (flat - _planted[i] + _speed * _delta), -limit, limit)
		elif not _first_step and _was_walking:
			_step_keep[i] = Vector3.ZERO  # 剛著地：前擺時已經收完
		_planted[i] = flat
		_leaves[i] = _walk.planted(duty if _speed >= 0.0 else 0.0, _walk_stride)
		_step_from[i] = 0.0 if _speed >= 0.0 else 1.0
		# 高度與角度只有起步那一格有差，踩著時很快收掉
		_step_keep[i].y = move_toward(_step_keep[i].y, 0.0, 0.3 * _leg_length * _delta)
		_step_keep[i].z = move_toward(_step_keep[i].z, 0.0, 2.0 * _delta)
		return step + _step_keep[i]
	_planted[i] = NAN
	# 步幅忽然變小（快停下來）時離地點也跟著往前縮：從腳真的離地的地方起步，不會先往回跳
	var leaves := _walk.planted(duty if _speed >= 0.0 else 0.0, _walk_stride)
	if not _first_step and _was_walking:
		_step_keep[i].x -= leaves - _leaves[i]
	_leaves[i] = leaves
	# 前擺走了多少；倒退時步伐倒著播，從著地的那一頭往離地的那一頭走
	var swung := clampf((t - _step_from[i]) / maxf(0.05, 1.0 - _step_from[i]) if _speed >= 0.0 else (_step_from[i] - t) / maxf(0.05, _step_from[i]), 0.0, 1.0)
	var left := 1.0 - _smoother(swung)
	var low := 1.0 - _smoother(minf(1.0, swung * 3.0))  # 先抬腳，再往前送
	return step + _step_keep[i] * Vector3(left, low, low)


## 走和小跑是兩種算法，速度跨過界線那一格姿勢會跳：記住換之前的樣子，差多少在幾格裡淡掉。
func _ease_gait_change() -> void:
	var hip := _rig.bone(&"hip")
	if hip == null or _gait_w <= 0.0:
		return
	if _walking != _was_walking:
		_was_walking = _walking
		if not _gait_last.is_empty():
			_gait_change = 0.0
			_gait_diff.clear()
			# 慢下來時腳與骨盆由步伐自己接（_keep_step），這裡只管手臂
			for chain: Array in (ARM_CHAINS if _walking else LEG_CHAINS + ARM_CHAINS):
				for bone_name: StringName in chain:
					_gait_diff[bone_name] = angle_difference(_rig.bone(bone_name).rotation, _gait_last[bone_name] + float(_gait_rate.get(bone_name, 0.0)))
			_gait_diff_hip = Vector2.ZERO if _walking else _gait_last_hip - hip.position
	if _gait_change < 1.0:
		var left := 1.0 - _smoother(_gait_change)
		for bone_name: StringName in _gait_diff:
			_rig.bone(bone_name).rotation += _gait_diff[bone_name] * left
		hip.position += _gait_diff_hip * left
		_gait_change = minf(1.0, _gait_change + _delta / GAIT_CHANGE_TIME)
		_forward_kinematics()
		var under := _lowest_foot_y() - _ground_y
		if under > 0.0:
			hip.position.y -= under
			_forward_kinematics()
	for chain: Array in LEG_CHAINS + ARM_CHAINS:
		for bone_name: StringName in chain:
			var angle := _rig.bone(bone_name).rotation
			_gait_rate[bone_name] = angle_difference(float(_gait_last.get(bone_name, angle)), angle)
			_gait_last[bone_name] = angle
	_gait_last_hip = hip.position


## 記下這一格兩腳實際踩在哪、骨盆多低；停下來時從這裡接著踏。
func _note_step() -> void:
	_walk_shift = _ground_shift
	for i in 2:
		var foot: Vector2 = _global_pos[LEG_CHAINS[i][2]]
		# 停下時腿根不再前後擺：換算成腿根在正中間時的位置，腳才留在原地
		var at := Vector2(foot.x - (_global_pos[LEG_CHAINS[i][0]] as Vector2).x + (_leg_turn if i == 0 else -_leg_turn), _ground_y - foot.y)
		var angle := float(_global_angle[LEG_CHAINS[i][2]])
		_gait_moved[i] = Vector3(at.x - _gait_offsets[i].x, at.y - _gait_offsets[i].y, angle - _gait_angles[i])
		_gait_offsets[i] = at
		_gait_angles[i] = angle


func _drape_hems() -> void:
	super._drape_hems()
	if _body != null:
		_body.step_skirts(_delta, _global_angle, _speed, -(_global_pos[&"hip"] as Vector2).y)


## feet.ankle：[前腳, 後腳] 腳掌相對小腿的角度（弧度，0＝和站立時一樣垂直於小腿）。
## 沒寫的姿勢腳掌保持水平踩地；雙膝跪時小腿平躺，腳掌跟著小腿轉，靴筒順著小腿、腳尖點地、鞋底朝後。
func _bend_ankles() -> void:
	var follow := _ankle_weight(_feet_last) * _feet_w
	var ankle: Variant = _feet_last.get("ankle", [])
	if follow <= 0.001 or typeof(ankle) != TYPE_ARRAY or (ankle as Array).size() < LEG_CHAINS.size():
		return
	for i in LEG_CHAINS.size():
		var foot := _rig.bone(LEG_CHAINS[i][2])
		if i == 0 and is_zero_approx(float((ankle as Array)[0])):
			continue  # 單膝跪的前腳一直平踩著：跪下、起身時小腿往前倒，跟著轉的話鞋尖會插進地裡（NE-661）
		if foot != null:
			foot.rotation = lerp_angle(foot.rotation, float((ankle as Array)[i]), follow)
	_forward_kinematics()


## 臥姿貼地（NE-507）：每根骨頭（不算頭髮、衣襬的彈簧骨）各有自己能貼到的高度——腳踝在站立時的腳踝高度（鞋底著地），
## 其他骨頭在臥姿的 rest 高度（身體厚度的一半）；整個身體往上推到沒有任何一根低於自己的高度、且至少一根剛好貼著。
## 所以倒下途中腳還撐著時是腳著地，臀、背落地後換成身體著地，不會有一段被拉離地面或陷進地裡。臥姿沒有腳的 IK。
func _ground_lying() -> void:
	_feet_placed = true
	var shift := INF
	for bone_name in _rig.bone_order():
		if _spring_angle.has(bone_name) or not _global_pos.has(bone_name):
			continue
		var rest := _ground_y if bone_name == &"foot_front" or bone_name == &"foot_back" else -_lie_h
		shift = minf(shift, rest - _global_pos[bone_name].y)
	if shift == INF:
		return
	_ground_shift = shift
	_apply_body()
	_forward_kinematics()


static func _smoother(u: float) -> float:
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


## 軟上限：低於 cap − width 時原樣不變，之上以指數平順地靠近 cap（一階連續，永遠不超過 cap）。
static func _soft_cap(x: float, cap: float, width: float) -> float:
	var knee := cap - width
	return x if x <= knee else cap - width * exp(-(x - knee) / width)


## 平滑的最大值：a、b 差距遠大於 width 時就是 max，接近時圓滑過渡。
static func _smooth_max(a: float, b: float, width: float) -> float:
	return (a + b + sqrt((a - b) * (a - b) + width * width)) * 0.5


## 推進姿勢切換一格，結果放在 _base_now（骨頭角度與 _hip_x／_hip_y）、_feet_to／_feet_weight（腳踩實地的參數與權重）。
## 切換資料（npc_animations.json 的 transitions，鍵是「舊>新」，找不到用 default）：time 秒數、delay 主要動作延後開始的比例
## （先做預備再動）、peak 預備動作最大的時間點（0~1）、lead 預備動作的骨頭增量（例如起身前上身前傾）。
## soften：途中骨盆多降一點讓膝蓋圓滑（預設 1）；腳幾乎不移動的姿勢（彎腰）調小，不然像先半蹲一下。
## 角色自己的 npc.life.posture：speed（>1 換得快）、lead（預備動作的幅度倍率）。中途再換姿勢時從目前混合的樣子接著換，不跳格。
## 有專屬零件的姿勢（坐下時的臀與大腿是另外畫的一塊）預設在過渡過半時換上；這個外觀沒有那一組就用平常的零件。
## 換的時間點由那一組的 switch 決定（_pose_parts_switch_point）。
func _show_pose_parts(posture: StringName) -> void:
	if posture == _parts_pose:
		return
	_parts_pose = posture
	_rig.set_pose_parts(posture if _rig.has_pose_parts(posture) else &"")


## 換零件的過渡比例：進入有專屬零件的姿勢用那一組的 switch，離開回平常零件用 1 − switch；兩邊都有或都沒有時過半。
func _pose_parts_switch_point() -> float:
	var into := _rig.has_pose_parts(_pose_now)
	var out_of := _rig.has_pose_parts(_pose_before)
	if into and not out_of:
		return _rig.pose_parts_switch(_pose_now)
	if out_of and not into:
		return 1.0 - _rig.pose_parts_switch(_pose_before)
	return 0.5


func _step_posture(data: Dictionary, mine: Dictionary, posture: StringName, delta: float) -> void:
	var target_def := _entry(data, "poses", str(posture), "stand")
	var target := _base_of(target_def, mine, posture)
	var target_feet := _feet_of(target_def)
	if not target_feet.is_empty() and _own_feet.has(String(posture)):
		target_feet = _with_own_feet(posture, target_feet)
	if posture == &"sit" and seated_sag >= 0.0:
		if _seated_feet_cache.is_empty():
			_seated_feet_cache = target_feet.duplicate(true)
			_seated_feet_cache["sag"] = seated_sag
		target_feet = _seated_feet_cache

	if _body != null and target_feet.is_empty() and not target_def.has("lie"):
		target_feet = _feet_from_legs(posture, target)

	if target_feet.has("hip_height"):
		target_feet = _feet_from_height(posture, target_feet)

	var lie_to := 1.0 if target_def.has("lie") else 0.0
	var lie_h := _num(target_def, "lie", _lie_h)
	if _pose_now == &"":
		_pose_now = posture
		_base_now = target
		_feet_to = target_feet
		_feet_weight = 0.0 if target_feet.is_empty() else 1.0
		_lie_w = lie_to
		_lie_h = lie_h
		return
	if posture != _pose_now:
		_trans_def = _transition_of(data, _pose_now, posture)
		_from_base = _base_now.duplicate()
		_feet_from = _feet_to if _feet_weight > 0.0 else {}
		if lie_to > _lie_w and _feet_w >= 1.0:
			_start_from_planted_legs()
		_across_first = 0
		_across_from = 0.0
		if _stance_keep[0] != 0.0 or _stance_keep[1] != 0.0:  # 腳停在離站姿一點點的地方：從那裡踏過去，不邊彎腰邊滑回來
			_leave_from(_stance_keep[0], _stance_keep[1], true)
		_pose_before = _pose_now
		_pose_now = posture
		_trans_t = 0.0
		_lie_w_from = _lie_w
		_lie_h_from = _lie_h
	if _trans_t < 0.0:
		_feet_floor = 0.0
		_base_now = target
		_feet_to = target_feet
		_feet_weight = 0.0 if target_feet.is_empty() else 1.0
		_lie_w = lie_to
		_lie_h = lie_h
		return
	var tune := _life.section("posture")
	var speed := clampf(_num(tune, "speed", 1.0), 0.3, 3.0)
	var duration := maxf(0.1, _num(_trans_def, "time", DEFAULT_TRANSITION)) / speed
	_trans_t += delta
	var raw := clampf(_trans_t / duration, 0.0, 1.0)
	_trans_raw = raw
	var delay := clampf(_num(_trans_def, "delay", 0.0), 0.0, 0.8)
	# smootherstep：起止的加速度也是 0（C2），收尾更柔和；骨盆接近站直時 IK 膝角對高度很敏感，需要這種收尾
	var u := _smoother(clampf((raw - delay) / (1.0 - delay), 0.0, 1.0))
	_posture_u = u
	var peak := clampf(_num(_trans_def, "peak", 0.4), 0.05, 0.95)
	var lead_w := NpcGesture._smooth(raw / peak) if raw < peak else 1.0 - NpcGesture._smooth((raw - peak) / (1.0 - peak))
	lead_w *= clampf(_num(tune, "lead", 1.0), 0.0, 2.0)
	var blended: Dictionary = {}
	for key: Variant in _from_base.keys():
		blended[key] = float(_from_base[key]) * (1.0 - u)
	for key: Variant in target.keys():
		blended[key] = float(blended.get(key, 0.0)) + float(target[key]) * u
	_target_base = target
	var lead: Variant = _trans_def.get("lead", {})
	if typeof(lead) == TYPE_DICTIONARY:
		for key: Variant in (lead as Dictionary).keys():
			var bone_name := StringName(str(key))
			if (blended.has(bone_name) or _rig.bone(bone_name) != null) and typeof(lead[key]) in [TYPE_INT, TYPE_FLOAT]:
				blended[bone_name] = float(blended.get(bone_name, 0.0)) + float(lead[key]) * lead_w
	_lie_w = lerpf(_lie_w_from, lie_to, u)
	_lie_h = lerpf(_lie_h_from, lie_h, u)
	var keys: Variant = _trans_def.get("keys")
	if typeof(keys) == TYPE_ARRAY and not (keys as Array).is_empty():
		var start := _from_base.duplicate()
		start[&"_lie"] = _lie_w_from
		var finish := target.duplicate()
		finish[&"_lie"] = lie_to
		var keyed := _keyed_path(keys, start, finish, clampf((raw - delay) / (1.0 - delay), 0.0, 1.0))
		_lie_w = clampf(float(keyed.get(&"_lie", _lie_w)), 0.0, 1.0)
		keyed.erase(&"_lie")
		blended = keyed  # 關鍵格本身就是預備與跟隨動作，不再疊 lead
	_base_now = blended
	# 腳踩實地：兩個姿勢都有就內插參數。只有一邊有時（坐↔站）不能只淡化 IK 權重——骨盆升高時腳搆不到目標，
	# 膝蓋會沿著 acos 的奇異點突然打直（跳格）。改成把腳的目標平順地移到「站姿交接」位置（腳在骨盆下、膝微彎，與站姿一致），
	# 兩邊一致之後才用 HANDOFF_TIME 秒把 IK 關掉。
	var handoff := _feet_handoff(data)
	_feet_floor = 0.0
	_feet_floor_def = handoff
	if not _feet_from.is_empty() and not target_feet.is_empty():
		_feet_to = _lerp_feet(_feet_from, target_feet, u)
		if _body != null:
			_step_across(_feet_to, _feet_from, target_feet, raw)
		_feet_weight = 1.0
	elif not target_feet.is_empty():
		_feet_to = _lerp_feet(handoff, target_feet, u)
		_feet_weight = NpcGesture._smooth(clampf(_trans_t / minf(HANDOFF_TIME, duration * 0.5), 0.0, 1.0))
		_feet_floor = 1.0 - u
	elif not _feet_from.is_empty():
		# 起身：主要動作做完（腿已是站姿）之後，再用 HANDOFF_TIME 秒把 IK 淡掉，此時 IK 與站姿幾乎一樣，不會跳
		# 先把腳收回到身體下方（前半段），骨盆再升起：腳的目標才不會超出腿長
		_feet_to = _lerp_feet(_feet_from, handoff, u, NpcGesture._smooth(clampf(raw / FEET_TUCK, 0.0, 1.0)))
		_feet_weight = 1.0 - NpcGesture._smooth(clampf((_trans_t - duration) / HANDOFF_TIME, 0.0, 1.0))
		_feet_floor = u
	else:
		_feet_to = {}
		_feet_weight = 0.0
	if raw >= 1.0 and (_feet_from.is_empty() or not target_feet.is_empty() or _trans_t >= duration + HANDOFF_TIME):
		_trans_t = -1.0


## 從踩著地的姿勢往下坐到地上、躺下：臥姿沒有腳的 IK，腿要從現在真正彎的角度開始轉，不然第一格會跳回姿勢資料的角度。
func _start_from_planted_legs() -> void:
	for chain: Array in LEG_CHAINS:
		for bone_name: StringName in chain:
			var pose := float(_from_base.get(bone_name, 0.0))
			_from_base[bone_name] = pose + angle_difference(pose, _rig.bone(bone_name).rotation)
			_angles[bone_name] = _from_base[bone_name]


## 沒寫 feet 的姿勢（站、靠）：用腿的角度算出兩腳本來站在哪裡，之後也用 IK 踩住，重心移動時膝蓋自然彎、腳不滑。
func _feet_from_legs(posture: StringName, target: Dictionary) -> Dictionary:
	if not _leg_feet.has(posture):
		var xs: Array = []
		for chain: Array in LEG_CHAINS:
			var thigh := _rig.rest(chain[1]).length()
			var upper := float(target.get(chain[0], 0.0))
			xs.append(-(sin(upper) * thigh + sin(upper + float(target.get(chain[1], 0.0))) * _rig.rest(chain[2]).length()) / thigh)
		if posture == &"stand":
			# 站著時兩腳平均落在骨盆下面：資料的兩條腿都偏後，用 IK 踩住就會變成屈膝往前頂
			var middle := (float(xs[0]) + float(xs[1])) * 0.5 - STAND_MIDDLE
			xs = [float(xs[0]) - middle, float(xs[1]) - middle]
		_leg_feet[posture] = {"x": xs, "sag": 0.0, "reach": STAND_REACH}
	return _leg_feet[posture]


## 跪坐這類姿勢寫的是離地高度（大腿長的比例）：hip_height 骨盆、ankle_height 腳踝。換成這副骨架自己的下沉量與抬高量，腿長、鞋底厚度不同也一樣坐得到腳跟。
func _feet_from_height(posture: StringName, feet: Dictionary) -> Dictionary:
	if not _leg_feet.has(posture):
		var thigh := _rig.rest(&"leg_front_lower").length()
		var hip := -(_rig.rest(&"hip").y + _rig.rest(&"leg_front_upper").y)
		var own: Dictionary = feet.duplicate(true)
		var hip_height := _num(feet, "hip_height", 1.0) + _knee_radius - KNEE_RADIUS
		own["sag"] = (hip - hip_height * thigh) / _leg_length
		own["deep"] = float(own["sag"]) + 0.03
		if feet.has("ankle_height"):
			# 坐在腳跟上：膝蓋貼地、腳背貼地時，腳踝在骨盆前後的位置由大腿與小腿的長度決定；資料的 x 是在這個位置上再挪一點
			var shin := _rig.rest(&"foot_front").length() / thigh
			var ankle := _num(feet, "ankle_height", 0.0)
			var heel := sqrt(maxf(0.0, 1.0 - pow(hip_height - _knee_radius, 2.0))) - sqrt(maxf(0.0, shin * shin - pow(ankle - _knee_radius, 2.0)))
			var xs: Array = own.get("x", [0.0, 0.0])
			own["x"] = [heel + float(xs[0]), heel + float(xs[1])]
			own["ankle_up"] = ankle + _ground_y / thigh
		else:
			own["toe_up"] = _toe_lift
		_leg_feet[posture] = own
	return _leg_feet[posture]


## 換姿勢時腳要到別的地方：先一腳、再另一腳，抬起來踏過去，同一時間至少一隻腳踩著；挪一點點的不抬。
## 腳的位置照踩在地上的點算（骨盆在兩個姿勢的前後位置加上資料的 x）：骨盆往後讓的時候腳不跟著滑。
func _step_across(feet: Dictionary, from: Dictionary, to: Dictionary, raw: float) -> void:
	var a: Variant = from.get("x")
	var b: Variant = to.get("x")
	if not a is Array or not b is Array or (a as Array).size() < 2 or (b as Array).size() < 2:
		return
	var thigh := _rig.rest(&"leg_front_lower").length()
	var start := float(_from_base.get(&"_hip_x", 0.0)) / thigh
	var finish := float(_target_base.get(&"_hip_x", 0.0)) / thigh
	var now := float(_base_now.get(&"_hip_x", 0.0)) / thigh
	var lifts := [0.0, 0.0]
	var time := maxf(0.05, 1.0 - _across_from)
	for i in 2:
		var gap := absf(float(b[i]) + finish - float(a[i]) - start)
		# 每一步佔七成時間：四次方的抬腳在頭尾幾乎貼地，看起來就是一隻落地另一隻才起；再短的話膝蓋會抖一下
		var p := clampf(((raw - _across_from) / time - (0.0 if i == _across_first else 0.3)) / 0.7, 0.0, 1.0)
		(feet["x"] as Array)[i] = lerpf(float(a[i]) + start, float(b[i]) + finish, _smoother(p)) - now
		if gap >= STEP_FROM:
			# 四次方：腿快打直時抬一點點膝蓋就彎很多，一開始要慢慢抬
			lifts[i] = pow(sin(PI * p), 4.0) * STEP_LIFT * minf(0.9, gap / 0.35)
	feet["lift"] = lifts


## 姿勢資料的骨頭角度加上 _hip_x／_hip_y；站姿再加上這個角色自己的站姿微調。
func _base_of(def: Dictionary, mine: Dictionary, posture: StringName) -> Dictionary:
	if not is_same(_base_def, def) or not is_same(_base_mine, mine):
		_base_def = def
		_base_mine = mine
		_base_cache = _read_base(def, mine, posture)
	return _base_cache


func _read_base(def: Dictionary, mine: Dictionary, posture: StringName) -> Dictionary:
	var base: Dictionary = {&"_hip_x": _num(def, "hip_x", 0.0), &"_hip_y": _num(def, "hip_y", 0.0)}
	for source: Variant in [def.get("bones", {}), mine.get("stand", {}) if posture == &"stand" else _posture_adjustments.get(posture, {})]:
		if typeof(source) != TYPE_DICTIONARY:
			continue
		for key: Variant in (source as Dictionary).keys():
			var bone_name := StringName(str(key))
			if bone_name == &"_hip_x" or bone_name == &"_hip_y":
				base[bone_name] = float(base[bone_name]) + _num(source, key, 0.0)
				continue
			if _rig.bone(bone_name) == null:
				if not _warned("bone:" + str(key)):
					push_error("[NpcAnimator] %s：動畫資料裡的骨頭不存在：%s" % [DATA_PATH, key])
				continue
			base[bone_name] = float(base.get(bone_name, 0.0)) + _num(source, key, 0.0)
	return base


## 站姿交接的腳參數：poses.stand.feet_handoff（與 feet 同格式），沒有或格式錯誤時用 DEFAULT_HANDOFF。
func _feet_handoff(data: Dictionary) -> Dictionary:
	var stand: Variant = (data.get("poses", {}) as Dictionary).get("stand", {}) if typeof(data.get("poses", {})) == TYPE_DICTIONARY else {}
	var handoff: Variant = (stand as Dictionary).get("feet_handoff", {}) if typeof(stand) == TYPE_DICTIONARY else {}
	return handoff if typeof(handoff) == TYPE_DICTIONARY and not (handoff as Dictionary).is_empty() else DEFAULT_HANDOFF


func _feet_of(def: Dictionary) -> Dictionary:
	var feet: Variant = def.get("feet", {})
	return feet if typeof(feet) == TYPE_DICTIONARY else {}


## 坐姿的高度照共用資料，兩腳前後的位置照這個人自己的習慣。
## 這個姿勢另外畫的鞋比站著時厚的話，寫 <姿勢>_sole（大腿長的倍數）：腳踝和骨盆一起抬高這麼多，鞋底才剛好踩地。
func _with_own_feet(posture: StringName, shared: Dictionary) -> Dictionary:
	if not _leg_feet.has(posture):
		var own := shared.duplicate(true)
		own["x"] = SoftBody.numbers(_own_feet, String(posture), shared.get("x", [0.0, 0.0]), "feet", _rig.skin_id)
		var sole := _num(_own_feet, String(posture) + "_sole", 0.0)
		own["ankle_up"] = _num(own, "ankle_up", 0.0) + sole
		own["sag"] = _num(own, "sag", 0.0) - sole * _rig.rest(&"leg_front_lower").length() / _leg_length
		_leg_feet[posture] = own
	return _leg_feet[posture]


## 兩組腳參數內插；u_x ≥ 0 時腳的前後位置用自己的進度（起身時腳先收回）。
func _lerp_feet(a: Dictionary, b: Dictionary, u: float, u_x := -1.0) -> Dictionary:
	var ux := u if u_x < 0.0 else u_x
	var xa: Variant = a.get("x", [0.0, 0.0])
	var xb: Variant = b.get("x", [0.0, 0.0])
	var xs: Array = []
	for i in 2:
		var va := float((xa as Array)[i]) if typeof(xa) == TYPE_ARRAY and (xa as Array).size() > i else 0.0
		var vb := float((xb as Array)[i]) if typeof(xb) == TYPE_ARRAY and (xb as Array).size() > i else 0.0
		xs.append(lerpf(va, vb, ux))
	var out := {"x": xs, "sag": lerpf(_num(a, "sag", 0.0), _num(b, "sag", 0.0), u), "reach": lerpf(_num(a, "reach", 0.98), _num(b, "reach", 0.98), u)}
	if a.has("deep") or b.has("deep"):
		out["deep"] = lerpf(_deepest(a), _deepest(b), u) / _leg_length
	for key: String in ["ankle_up", "toe_up"]:
		if a.has(key) or b.has(key):
			out[key] = lerpf(_num(a, key, 0.0), _num(b, key, 0.0), u)
	# 腳掌跟小腿走的程度跟著進度淡入淡出；角度取有寫的那一邊（兩邊都寫就內插）
	var wa := _ankle_weight(a)
	var wb := _ankle_weight(b)
	if wa > 0.0 or wb > 0.0:
		var aa: Array = a.get("ankle", b.get("ankle", [0.0, 0.0]))
		var ab: Array = b.get("ankle", aa)
		out["ankle"] = [lerp_angle(float(aa[0]), float(ab[0]), u), lerp_angle(float(aa[1]), float(ab[1]), u)]
		out["ankle_w"] = lerpf(wa, wb, u)
	return out


## 這個姿勢骨盆最多下沉多少：feet.deep（腿長比例）比共用上限深時用它。
func _deepest(feet: Dictionary) -> float:
	return maxf(GROUND_MAX_SHIFT, _num(feet, "deep", 0.0) * _leg_length)


func _ankle_weight(feet: Dictionary) -> float:
	var ankle: Variant = feet.get("ankle", null)
	if typeof(ankle) != TYPE_ARRAY or (ankle as Array).size() < 2:
		return 0.0
	return _num(feet, "ankle_w", 1.0)


func _transition_of(data: Dictionary, from: StringName, to: StringName) -> Dictionary:
	var group: Variant = data.get("transitions", {})
	if typeof(group) != TYPE_DICTIONARY:
		return {}
	for key: String in ["%s>%s" % [from, to], "default"]:
		if (group as Dictionary).has(key) and typeof((group as Dictionary)[key]) == TYPE_DICTIONARY:
			return (group as Dictionary)[key]
	return {}


## 多關鍵格的過渡（transitions 的 keys：[{"t": 0~1, "hip_x", "hip_y", "lie": 0~1, "bones": {骨頭: 角度}}…]，NE-507）：
## 從舊姿勢依序經過每一格到新姿勢（被打退一步、膝軟、坐倒、仰躺這種一連串的動作）；格與格之間等速，
## 經過關鍵格時不停頓（停頓會像機器人），轉折由骨架追目標角度的平滑收掉；快慢靠各格的 t 安排。
## 某一格沒寫的骨頭取前後姿勢在那個時間點的直線內插；lie 是身體貼地的權重（沒寫同樣內插）。p 是去掉 delay 的線性進度。
static func _keyed_path(keys: Array, start: Dictionary, finish: Dictionary, p: float) -> Dictionary:
	var frames: Array[Dictionary] = [start]
	var times: Array[float] = [0.0]
	for key: Variant in keys:
		if typeof(key) != TYPE_DICTIONARY:
			continue
		var t := clampf(_num(key, "t", 0.5), times[-1], 1.0)
		var frame: Dictionary = {}
		for name: Variant in start.keys():
			frame[name] = lerpf(float(start[name]), float(finish.get(name, start[name])), t)
		for name: Variant in finish.keys():
			if not frame.has(name):
				frame[name] = float(finish[name]) * t
		for pair: Array in [["hip_x", &"_hip_x"], ["hip_y", &"_hip_y"], ["lie", &"_lie"]]:
			if (key as Dictionary).has(pair[0]):
				frame[pair[1]] = _num(key, pair[0], 0.0)
		var bones: Variant = (key as Dictionary).get("bones", {})
		if typeof(bones) == TYPE_DICTIONARY:
			for name: Variant in (bones as Dictionary).keys():
				frame[StringName(str(name))] = _num(bones, name, 0.0)
		frames.append(frame)
		times.append(t)
	frames.append(finish)
	times.append(1.0)
	var i := 1
	while i < frames.size() - 1 and times[i] < p:
		i += 1
	var span := maxf(0.0001, times[i] - times[i - 1])
	var w := clampf((p - times[i - 1]) / span, 0.0, 1.0)
	var result: Dictionary = {}
	for name: Variant in frames[i].keys():
		var a := float(frames[i - 1].get(name, frames[i][name]))
		result[name] = lerpf(a, float(frames[i][name]), w)
	for name: Variant in frames[i - 1].keys():
		if not result.has(name):
			result[name] = float(frames[i - 1][name]) * (1.0 - w)
	return result


## 工作循環：開始、停止各用 LOOP_FADE 秒緩入緩出；換成另一個循環時先把舊的淡出。
## 循環資料可以有 period（一圈秒數）與 vary（每圈長度與幅度的隨機變化比例，例如 0.12＝±12%），給 keys 軌道用：
## 同一個動作每一圈都略有不同，不像機器重複。
func _step_loop(data: Dictionary, input: RigInput, pose: Dictionary, delta: float) -> void:
	if input.npc_loop != _loop_name and _w_loop <= 0.0:
		_loop_name = input.npc_loop
		_loop_u = 0.0
		_loop_cycle = -1
	# 指定的手勢（招呼、縮一下）做的時候工作先停一下，做完再接回去
	var want := 1.0 if input.npc_loop == _loop_name and _loop_name != &"" and not (_life != null and _life.cue_active()) else 0.0
	_w_loop = move_toward(_w_loop, want, delta / LOOP_FADE)
	if _loop_name == &"":
		return
	var loop := _entry(data, "loops", str(_loop_name), "")
	if loop.is_empty():
		return
	var period := maxf(0.1, _num(loop, "period", 1.0))
	var vary := clampf(_num(loop, "vary", 0.0), 0.0, 0.4)
	if _loop_cycle < 0 or int(_loop_u) != _loop_cycle:
		_loop_cycle = int(_loop_u)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:%s:%d" % [_rig.skin_id, _loop_name, _loop_cycle])
		_cycle_period = 1.0 + rng.randf_range(-vary, vary)
		_cycle_amp = 1.0 + rng.randf_range(-vary, vary)
	_loop_u += delta / (period * _cycle_period)
	var weight := NpcGesture._smooth(_w_loop)
	if weight <= 0.0:
		if want <= 0.0:
			_loop_name = &"" if input.npc_loop == &"" else _loop_name
		return
	_add_bones(pose, loop.get("bones", {}), weight)
	_add_tracks(pose, loop.get("tracks", []), input.npc_loop_scale * _cycle_amp, _gate(loop.get("gate", {})), 1.0, weight, fmod(_loop_u, 1.0))


## 呼吸曲線（-1~1）：前 40% 吸氣、後 60% 呼氣，各自緩入緩出；phase 是 0~1 的週期進度。
static func breath_curve(phase: float) -> float:
	var p := fposmod(phase, 1.0)
	if p < 0.4:
		return -cos(PI * p / 0.4)
	return cos(PI * (p - 0.4) / 0.6)


## 手臂由姿勢直接決定（NPC 不握武器），只有人形動畫器處理的狀態才用 IK。
func _solve_arms(input: RigInput, aim_angle: float) -> void:
	_place_far_shoulder(0.0)
	_pose_arms(input, aim_angle)
	if _body != null:
		_tuck_far_arm()
		_ease_arms(input)
		if not _use_npc:
			_ease_gait_change()
		_step_ride()


func place_hand(which: StringName, target: Vector2, hand_angle: float, weight := 1.0, contact_offset: Variant = null, lean_limit := 0.0, over_face := false) -> bool:
	_holding = maxf(_holding, weight)
	return super.place_hand(which, target, hand_angle, weight, contact_offset, lean_limit, over_face)


## 遠側的手照姿勢資料放在身前時（端著東西、翻資料），手不動，肩膀往前送、手肘跟著收到身體後面（NE-695）。
func _tuck_far_arm() -> void:
	_far_slide = 0.0
	var chain: Array = ARM_CHAINS[1]
	if limb_of(chain[0]) == null:
		return
	if not _use_npc:
		_far_slide = _walk_shoulder()
		if _far_slide > 0.0:
			_place_far_shoulder(_far_slide)
		return
	var wrist: Vector2 = _global_pos[chain[2]]
	var hand: float = _global_angle[chain[2]]
	_far_slide = _far_shoulder_slide(wrist)
	if _far_slide > 0.0:
		_place_far_shoulder(_far_slide)
		_reach_arm(chain[0], wrist, hand)
		for bone_name: StringName in chain:
			_rig.bone(bone_name).rotation = wrapf(_rig.bone(bone_name).rotation, -PI, PI)
		_forward_chain(chain)


## 走路時遠側的手往前擺，肩膀跟著送出去；不送的話前臂整段在身體後面，只有手掌露出來（NE-530）。
func _walk_shoulder() -> float:
	if not _walking or not _rig.weapon_def().is_empty() or not _global_pos.has(&"neck"):
		return 0.0
	var length := (_global_pos[&"neck"] as Vector2).distance_to(_global_pos[&"chest"])
	return lerpf(float(_walk.tune["far_back"][0]), float(_walk.tune["far_front"][0]), _far_forward()) * smoothstep(0.0, 1.0, _gait_w) * length


## 遠側的手往前擺了多少：0 最後面，1 最前面。經過身體邊緣那一下比較快，手才不會半露在那裡。
func _far_forward() -> float:
	return smoothstep(0.0, 1.0, 0.5 + 0.5 * cos(_phase))


func _slide_far_shoulder(target: Vector2, offset: Vector2, asked: float, weight: float) -> void:
	_place_far_shoulder(0.0)  # 手腕要從肩膀原本的位置算；用送過的肩膀算，下一次的答案又不一樣，手會來回跳
	var wrist := target - offset.rotated(_palm_angle(ARM_CHAINS[1], target, offset, asked))
	_place_far_shoulder(lerpf(_far_slide, _far_shoulder_slide(wrist, (offset.length() - PALM_NEAR) * PALM_ROOM) * _arm_bent(wrist), smoothstep(0.0, 1.0, weight)))


## 手腕要在 wrist 時，遠側的肩膀往前多少，手肘才不會從背後露出來。
func _far_shoulder_slide(wrist: Vector2, room := -INF) -> float:
	var chain: Array = ARM_CHAINS[1]
	var shoulder: Vector2 = _global_pos[chain[0]]
	var trunk: Vector2 = (_global_pos[&"neck"] as Vector2) - (_global_pos[&"chest"] as Vector2)
	var ahead := trunk.normalized().rotated(PI * 0.5)
	var length := maxf(1.0, trunk.length())
	var weight := smoothstep(0.0, HAND_IN_FRONT, (wrist - shoulder).dot(ahead) / length)
	weight *= smoothstep(0.2, 0.5, (shoulder - wrist).dot(trunk) / (length * length))  # 手舉到肩膀高（托碗、摸臉）手肘本來就在前面
	var upper := _rig.rest(chain[1]).length()
	var lower := _rig.rest(chain[2]).length()
	if weight <= 0.0 or not _hangs_from(chain[0], &"chest"):
		return 0.0
	var near := FAR_SHOULDER_LEAST * length
	var far := FAR_SHOULDER_MOST * length
	for i in 6:
		var slide := (near + far) * 0.5
		if ArmLimits.elbow_ahead(shoulder, ahead, slide, wrist, upper, lower) < FAR_ELBOW_AHEAD * length:
			near = slide
		else:
			far = slide
	var most := minf(ArmLimits.slide_room(shoulder, ahead, wrist, upper, lower, SHOULDER_FOLD), maxf(0.0, (wrist - shoulder).dot(ahead) - room))
	return minf(far, most) * weight


## 遠側的手在 wrist 時手臂還彎著多少：快伸到底（ARM_OUT）時從 1 降到 0。
func _arm_bent(wrist: Vector2) -> float:
	var chain: Array = ARM_CHAINS[1]
	var shoulder: Vector2 = _global_pos[chain[0]]
	return 1.0 - smoothstep(ARM_OUT.x, ARM_OUT.y, shoulder.distance_to(wrist) / (_rig.rest(chain[1]).length() + _rig.rest(chain[2]).length()))


func _place_far_shoulder(slide: float) -> void:
	if _rig.is_shoulder_bare():
		slide = minf(slide, BARE_SLIDE)
	var chain: Array = ARM_CHAINS[1]
	var bone := _rig.bone(chain[0])
	if _body == null or bone == null or not _global_pos.has(&"neck"):
		return
	var trunk: Vector2 = (_global_pos[&"neck"] as Vector2) - (_global_pos[&"chest"] as Vector2)
	var parent_angle: float = _global_angle.get(_rig.parent_of(chain[0]), 0.0)
	bone.position = _rig.rest(chain[0]) + trunk.normalized().rotated(PI * 0.5 - parent_angle) * slide
	_forward_chain(chain)


## 上身隨步伐起伏的量：現在的位置減掉慢慢跟上的平均位置。
func _step_ride() -> void:
	var chest: Vector2 = _global_pos[&"neck"]
	if not _ride_mean.is_finite() or _gait_w <= 0.0:
		_ride_mean = chest
	_ride_mean = _ride_mean.lerp(chest, 1.0 - exp(-RIDE_SETTLE * _delta))
	ride = (chest - _ride_mean) * smoothstep(0.0, 1.0, _gait_w)


## before_slide：遠側的肩膀還沒往前送的位置；手臂伸到底時肩膀不送，最遠伸到哪裡要從這裡量。
func shoulder_of(which: StringName, before_slide := false) -> Vector2:
	var bone_name: StringName = ARM_CHAINS[0 if which == &"front" else 1][0]
	var parent := _rig.parent_of(bone_name)
	if before_slide and _global_pos.has(parent):
		return (_global_pos[parent] as Vector2) + _rig.rest(bone_name).rotated(float(_global_angle.get(parent, 0.0)))
	return _global_pos.get(bone_name, Vector2.INF)


## 手垂在身側提東西：手肘微彎、手在大腿旁略前面，走路時只擺一點點。grip 是接觸點在手骨上的位置，手掌朝下。
func hanging_hand(which: StringName, grip: Vector2) -> Vector2:
	var i := 0 if which == &"front" else 1
	var chain: Array = ARM_CHAINS[i]
	if _walk == null or not _global_pos.has(chain[0]):
		return Vector2.INF
	var upper := _rig.rest(chain[1]).length()
	var lower := _rig.rest(chain[2]).length()
	var length := sqrt(upper * upper + lower * lower + 2.0 * upper * lower * cos(float(_walk.tune["carry_elbow"])))
	var swing := cos(_phase) * (1.0 if i == 0 else -1.0) * smoothstep(0.0, 1.0, _gait_w) * float(_walk.tune["carry_swing"])
	return (_global_pos[chain[0]] as Vector2) + Vector2(0.0, length).rotated(swing - float(_walk.tune["carry_forward"])) + grip.rotated(PI * 0.5)


## 站著與走路的手臂各有算法，換過去那一格手會跳；從換之前的角度接過來。
func _ease_arms(input: RigInput) -> void:
	if _use_npc != _arms_npc:
		_arms_npc = _use_npc
		_arms_mix = 1.0
		_slide_from = _slide_shown
		for i in 6:
			_arms_from[i] = _arms_shown[i]  # 只走一兩步就停時上一次還沒接完，也從畫面上的角度接
	_arms_mix = 0.0 if not _rig.weapon_def().is_empty() or input.melee_grip or input.dead else move_toward(_arms_mix, 0.0, _delta / ARM_EASE_TIME)
	var w := _smoother(_arms_mix)
	for i in 6:
		var bone := _rig.bone(ARM_CHAINS[i / 3][i % 3])
		if w > 0.0:
			bone.rotation = lerp_angle(bone.rotation, _arms_from[i], w)
		_arms_shown[i] = bone.rotation
	if w > 0.0:
		_far_slide = lerpf(_far_slide, _slide_from, w)
		_place_far_shoulder(_far_slide)
		_forward_chain(ARM_CHAINS[0])
	_slide_shown = _far_slide


func _pose_arms(input: RigInput, aim_angle: float) -> void:
	if _use_npc:
		_rig.weapon_root().visible = false
		if _head_cover > 0.001 and _global_pos.has(&"head"):
			_place_cover_hands()
		elif _body != null:
			_rest_hands()
		_skip_chain = _body != null  # 手臂動完已經各自更新過位置，最後不必整副再算一次
		return
	super._solve_arms(input, aim_angle)
	if _body != null and _gait_w > 0.0 and _walking and _rig.weapon_def().is_empty() and not input.melee_grip:
		_swing_arms(input)


## 肩膀往骨盆的反方向轉多少，比骨盆晚一點。
func _chest_counter() -> float:
	return float(_walk.tune["counter"]) * _walk.roll(_walk_stride, _leg_length) * cos(_phase - CHEST_LAG)


## 走路擺手：和同側的腳反方向，步子越大擺越開；往前擺時手肘多彎一點，前臂比上臂晚一點到。
## tune 的 even＝1：兩手都從肩膀擺，前後一樣遠（arm 弧度），從垂直線量起，不管原本的手怎麼垂、胸口怎麼轉。
func _swing_arms(input: RigInput) -> void:
	var w := smoothstep(0.0, 1.0, _gait_w)
	var size := clampf(_walk_stride / (float(_walk.tune["stride"]) * _leg_length), 0.6, 1.3) * w
	var load := maxf(_load.x, _load.y)
	var even := float(_walk.tune["even"]) * w
	var chest := _chest_counter() * w  # 肩膀反向轉時手臂還是垂著擺，不跟著胸一起歪
	for i in 2:
		var way := 1.0 if i == 0 else -1.0
		var swing := cos(_phase) * way
		var chain: Array = ARM_CHAINS[i]
		# 往前擺得比往後多。一手提重物時，空著的那隻手擺得開一些來平衡
		var reach := size * (1.0 + 0.35 * load)
		var bend := (0.5 - 0.5 * cos(_phase - 0.55) * way) * reach * float(_walk.tune["elbow"])
		var upper := _rig.bone(chain[0])
		var lower := _rig.bone(chain[1])
		upper.rotation += (swing * 0.8 - 0.2) * reach * float(_walk.tune["arm"]) - sin(_phase) * way * _arm_swing(input) + chest
		lower.rotation -= bend
		if i == 1:
			upper.rotation -= lerpf(float(_walk.tune["far_back"][1]), float(_walk.tune["far_front"][1]), _far_forward()) * size
		if even > 0.0:
			var hang := PI * 0.5 - _rig.rest(chain[1]).angle() - float(_global_angle.get(upper.get_parent().name, 0.0))
			upper.rotation = lerp_angle(upper.rotation, hang + SWING_BACK + swing * minf(reach, 1.1) * float(_walk.tune["arm"]), even)
			lower.rotation = lerp_angle(lower.rotation, _rig.rest(chain[1]).angle() - _rig.rest(chain[2]).angle() - ELBOW_REST - bend, even)
			var hand := _rig.bone(chain[2])  # 手腕放鬆，手掌順著前臂垂下去，不往上翹
			hand.rotation = lerp_angle(hand.rotation, HAND_DROOP, even)
		_forward_chain(chain)


## 手掌順著前臂的方向，指定的角度只是偏好：手腕最多彎 body_model.json 的 arms.wrist 度，接觸點不動。
## 偏好和前臂差得越遠越不採用，差到反方向時手腕就打直，兩邊接得起來，前臂轉動時手不會忽然翻過去。
func _palm_angle(chain: Array, target: Vector2, offset: Vector2, hand_angle: float) -> float:
	if _wrist_limit >= PI:
		return hand_angle
	var held := _rig.grip_bend(chain[2])
	var limit := lerpf(_wrist_limit, _fist_limit if held < 0.0 else held, _fist[ARM_CHAINS.find(chain)])
	var shoulder: Vector2 = _global_pos[chain[0]]
	var upper := _rig.rest(chain[1]).length()
	var lower := _rig.rest(chain[2]).length()
	var palm := (target - shoulder).angle()
	for i in PALM_STEPS:
		var span := target - offset.rotated(palm) - shoulder
		var distance := clampf(span.length(), absf(upper - lower) + 0.01, upper + lower - 0.01)
		var elbow := Vector2.from_angle(span.angle() + acos(clampf((upper * upper + distance * distance - lower * lower) / (2.0 * upper * distance), -1.0, 1.0))) * upper
		var forearm := (span.normalized() * distance - elbow).angle()
		var wanted := forearm + _wrist_bend(wrapf(hand_angle - forearm, -PI, PI), limit)
		if absf(angle_difference(palm, wanted)) < PALM_CLOSE:
			break
		palm = lerp_angle(palm, wanted, 0.5)
	return palm


func _wrist_bend(asked: float, limit: float) -> float:
	return asked if absf(asked) <= limit else signf(asked) * limit * (PI - absf(asked)) / (PI - limit)


## 手要放的地方讓上臂往後伸過頭時，上身往後讓到剛好不超過；手肘能從上方繞過去的（摸後頸、披毛巾）不讓。
func _lean_for_elbow(shoulder_bone: StringName, wrist: Vector2, limit: float) -> float:
	if _body == null or not _hangs_from(shoulder_bone, &"chest"):
		return 0.0
	var pivot: Vector2 = _global_pos[&"chest"]
	# 肩膀往前送的那一段不算：上身讓多少照原本的肩膀，才不會把另一隻手帶離它拿著的東西
	var slide := (_rig.bone(shoulder_bone).position - _rig.rest(shoulder_bone)).rotated(float(_global_angle.get(_rig.parent_of(shoulder_bone), 0.0)))
	var to_shoulder := (_global_pos[shoulder_bone] as Vector2) - slide - pivot
	var away := _lean_for_shoulder(shoulder_bone, to_shoulder, wrist - pivot, minf(limit, LEAN_AWAY))
	return away if away != 0.0 else _lean_for_room(shoulder_bone, to_shoulder, wrist - pivot, minf(limit, LEAN_AWAY))


## 東西離肩膀太近、手肘會折到比 arms.elbow 還小時，上身讓開多少才剛好夠；讓到底還不夠就讓到底。
func _lean_for_room(shoulder_bone: StringName, to_shoulder: Vector2, to_wrist: Vector2, limit: float) -> float:
	var chain: Array = ARM_CHAINS[0] if shoulder_bone == ARM_CHAINS[0][0] else ARM_CHAINS[1]
	var upper := _rig.rest(chain[1]).length()
	var lower := _rig.rest(chain[2]).length()
	var room := sqrt(upper * upper + lower * lower - 2.0 * upper * lower * cos(_elbow_limit))
	if to_shoulder.distance_to(to_wrist) >= room:
		return 0.0
	var enough := limit if to_shoulder.rotated(limit).distance_to(to_wrist) > to_shoulder.rotated(-limit).distance_to(to_wrist) else -limit
	var short := 0.0
	for i in 6:
		var lean := (enough + short) * 0.5
		if to_shoulder.rotated(lean).distance_to(to_wrist) >= room:
			enough = lean
		else:
			short = lean
	return enough


## 上身傾多少，上臂後伸才不超過 SHOULDER_BACK；傾到底還不夠就傾到底。
func _lean_for_shoulder(shoulder_bone: StringName, to_shoulder: Vector2, to_wrist: Vector2, limit: float) -> float:
	var chain: Array = ARM_CHAINS[0] if shoulder_bone == ARM_CHAINS[0][0] else ARM_CHAINS[1]
	var upper := _rig.rest(chain[1]).length()
	var lower := _rig.rest(chain[2]).length()
	var hung: float = _global_angle.get(_rig.parent_of(shoulder_bone), 0.0)
	var now := _shoulder_back(to_shoulder, to_wrist, upper, lower, hung)
	if now <= SHOULDER_BACK:
		return 0.0
	# 手在身前要往後讓，手在身後要往前傾：兩邊都試，取後伸較少的那邊；都沒有比較好就不動。
	var enough := -limit
	if _shoulder_back(to_shoulder.rotated(limit), to_wrist, upper, lower, hung + limit) < _shoulder_back(to_shoulder.rotated(-limit), to_wrist, upper, lower, hung - limit):
		enough = limit
	if _shoulder_back(to_shoulder.rotated(enough), to_wrist, upper, lower, hung + enough) >= now:
		return 0.0
	var short := 0.0
	for i in 6:
		var lean := (enough + short) * 0.5
		if _shoulder_back(to_shoulder.rotated(lean), to_wrist, upper, lower, hung + lean) <= SHOULDER_BACK:
			enough = lean
		else:
			short = lean
	return enough


## 手腕放在那裡時，上臂相對於垂下來往後伸多少（和 _reach_arm 同一個解）。
static func _shoulder_back(to_shoulder: Vector2, to_wrist: Vector2, upper: float, lower: float, hung: float) -> float:
	var span := to_wrist - to_shoulder
	var distance := clampf(span.length(), absf(upper - lower) + 0.01, upper + lower - 0.01)
	var bend := acos(clampf((upper * upper + distance * distance - lower * lower) / (2.0 * upper * distance), -1.0, 1.0))
	return wrapf(span.angle() + bend - PI * 0.5 - hung, SHOULDER_OVER - TAU, SHOULDER_OVER)


## 手勢正在用哪隻手、用了多少：那隻手就不放在腿上。
func _note_busy_arms(gesture: Dictionary) -> void:
	for i in 2:
		var chain: Array = ARM_CHAINS[i]
		_arm_busy[i] = clampf(maxf(absf(float(gesture.get(chain[0], 0.0))), absf(float(gesture.get(chain[1], 0.0)))) * 1.5, 0.0, 1.0)


## 坐著、蹲著、跪著時手真的放在大腿或膝蓋上，有些人站著時手也有自己的放法（body_model.json 的 hands，角色在 npc.body.hands 蓋過）；做手勢、工作、揮手時那隻手離開，做完放回來。
func _rest_hands() -> void:
	var into := posture_progress()
	var now: Variant = _hands.get(String(_pose_now), {})
	var old: Variant = _hands.get(String(_pose_before), {}) if _trans_t >= 0.0 else {}
	var free := (1.0 - NpcGesture._smooth(_w_loop)) * (1.0 - NpcGesture._smooth(_w_wave))
	for i in 2:
		var side := "front" if i == 0 else "back"
		var spot: Variant = (now as Dictionary).get(side) if now is Dictionary else null
		var left: Variant = (old as Dictionary).get(side) if old is Dictionary else null
		var weight := into
		if not spot is Dictionary:
			spot = left
			weight = 1.0 - into
		elif left is Dictionary:
			weight = 1.0
		weight *= free * (1.0 - _arm_busy[i])
		var chain: Array = ARM_CHAINS[i]
		if not spot is Dictionary or weight <= 0.001:
			_ease_hand(i, Vector2.ZERO, 0.0, 0.0)
			continue
		var place := _hand_place(spot, i)
		if left is Dictionary and into < 1.0:
			# 兩個姿勢都有放手的地方：跟著換姿勢的進度移過去，不在第一格就跳到新的位置
			var from := _hand_place(left, i)
			place = Vector3(lerpf(from.x, place.x, into), lerpf(from.y, place.y, into), lerp_angle(from.z, place.z, into))
		var at := Vector2(place.x, place.y)
		var span := (_global_pos[chain[0]] as Vector2).distance_to(at) / (_rig.rest(chain[1]).length() + _rig.rest(chain[2]).length())
		weight *= smoothstep(REST_HAND_NEAR, REST_HAND_FAR, span)
		_ease_hand(i, at, place.z, smoothstep(0.0, 1.0, weight))


## 手放的地方（x、y）與手掌的角度（z）。站著時放在自己身上：height 從骨盆往脖子量、out 往前量（負的是背後），單位是上身的長度；
## 其他姿勢放在大腿上：at 從髖往膝量、up 是離大腿中線多高，單位是大腿的長度。寫 leg: "front" 的手放在前面那條腿上（單膝跪時後面的大腿是直立的，沒有地方放）。
func _hand_place(spot: Dictionary, side: int) -> Vector3:
	var along: Vector2
	var at: Vector2
	if spot.has("height"):
		var hip: Vector2 = _global_pos[&"hip"]
		var trunk: Vector2 = _global_pos[&"neck"] - hip
		along = trunk.rotated(PI * 0.5).normalized()
		at = hip + trunk * _num(spot, "height", 0.0) + along * _num(spot, "out", 0.0) * trunk.length()
	else:
		var leg: Array = LEG_CHAINS[0 if spot.get("leg") == "front" else side]
		var hip: Vector2 = _global_pos[leg[0]]
		var knee: Vector2 = _global_pos[leg[1]]
		along = (knee - hip).normalized()
		at = hip.lerp(knee, _num(spot, "at", 0.7)) + along.rotated(-PI * 0.5) * _num(spot, "up", 0.28) * hip.distance_to(knee)
	return Vector3(at.x, at.y, along.angle() + _num(spot, "tilt", 0.2))


## 手腕依權重移到 at；搆不到就伸到最接近的地方。和原本手臂角度的差距慢慢趨近，目標忽然變遠變近時手肘不會跳。
func _ease_hand(side: int, at: Vector2, angle: float, weight: float) -> void:
	var chain: Array = ARM_CHAINS[side]
	var blend := 1.0 - exp(-REST_HAND_SPEED * _delta)
	var before := Vector3(_rig.bone(chain[0]).rotation, _rig.bone(chain[1]).rotation, _rig.bone(chain[2]).rotation)
	var want := Vector3.ZERO
	if weight > 0.001:
		_reach_arm(chain[0], at, _palm_angle(chain, at, Vector2.ZERO, angle))
		for i in 3:
			want[i] = wrapf(_rig.bone(chain[i]).rotation - before[i], -PI, PI) * weight
	elif _rest_arm[side].length_squared() < 0.000001:
		return
	_rest_arm[side] = _rest_arm[side].lerp(want, blend)
	for i in 3:
		_rig.bone(chain[i]).rotation = wrapf(before[i] + _rest_arm[side][i], -PI, PI)
	_forward_chain(chain)


func _place_cover_hands() -> void:
	var head: Vector2 = _global_pos[&"head"]
	for side in ARM_CHAINS.size():
		var chain: Array = ARM_CHAINS[side]
		if not (_global_pos.has(chain[0]) and _rig.has_bone(chain[1]) and _rig.has_bone(chain[2])):
			continue
		var shoulder: Vector2 = _global_pos[chain[0]]
		var upper := _rig.rest(chain[1]).length()
		var lower := _rig.rest(chain[2]).length()
		if minf(upper, lower) <= 0.01:
			continue
		var offset: Vector2 = COVER_OFFSETS[side]
		var wrist := head + offset * lower
		var direction := wrist - shoulder
		# Leave space for the glove and obey the elbow's closing limit on short-necked rigs.
		var min_reach := sqrt(upper * upper + lower * lower + 2.0 * upper * lower * cos(COVER_MAX_FLEX))
		var distance := clampf(direction.length(), min_reach, (upper + lower) * 0.96)
		if direction.is_zero_approx():
			direction = Vector2(1.0, -1.0)
		wrist = shoulder + direction.normalized() * distance
		if place_hand(&"front" if side == 0 else &"back", wrist, COVER_PALM_ANGLES[side], _head_cover, Vector2.ZERO, 0.0, true):
			var hand := _rig.bone(chain[2])
			var flex := angle_difference(HAND_FOLLOWS_FOREARM, hand.rotation)
			hand.rotation = HAND_FOLLOWS_FOREARM + clampf(flex, -COVER_WRIST_FLEX, COVER_WRIST_FLEX)


## 過場的跪下、站起約半秒；戰鬥的瞬間壓低用在演戲上太急。
func _kneel_speed() -> float:
	return super._kneel_speed() if _body == null else NPC_KNEEL_SPEED


## 過場的人走得再慢也要踏步：戰鬥資料的門檻會讓慢走的人用站姿平移過去。
func _walk_threshold(from_data: float) -> float:
	return from_data if _body == null else 0.0


## 剛從走路變成小跑時步子小一點，再快才放大；兩種步子差太多，換的那一格腳會跳開。
func _fit_stride(stride: float, speed_x: float) -> float:
	return stride if _body == null else lerpf(JOG_STRIDE * _leg_length, stride, _run_share(speed_x))


func _fit_duty(duty: float, speed_x: float) -> float:
	return duty if _body == null else lerpf(JOG_DUTY, duty, _run_share(speed_x))


func _run_share(speed_x: float) -> float:
	return smoothstep(1.0, 1.6, absf(speed_x) / (float(_walk.tune["max_speed"]) * _leg_length))


func _has_own_walk() -> bool:
	return true


## 有連續身體的人一律用踩地的步伐，不看戰鬥動作資料有沒有開 grounding（多數 NPC 沒寫，走路會滑步）。
func _has_grounded_gait() -> bool:
	return _body != null or super._has_grounded_gait()


## 轉身只能整副翻面，翻面後腳先留在原本踩的地方，再一腳一腳踏到新的站位；骨盆與重心也從原地接過去。
func _on_turned() -> void:
	if _body == null:
		return
	_hip_offset.x = -_hip_offset.x
	for i in 2:
		_rest_offsets[i].x = -_rest_offsets[i].x - 2.0 * _rig.rest(LEG_CHAINS[i][0]).x
		_turn_from[i] = _rest_offsets[i] + Vector2(_hip_offset.x, 0.0)
		_turn_angles[i] = 0.0
	_balance_x = -_balance_x
	_stance_keep.fill(0.0)
	_turn_t = 0.0 if _pose_now == &"stand" or posture_progress() < 1.0 else 1.0  # 坐定、跪定的人轉身不動腳
	_turn_first = -1
	_turn_rise_only = _trans_t >= 0.0 and _pose_now != &"stand" and not _feet_from.is_empty() and not _feet_to.is_empty()
	if _turn_rise_only:
		# 坐下、彎腰的途中轉身：從翻面後踩著的地方直接踏到新姿勢，不先縮回站姿的位置
		var hip := _hip_offset.x - float(_from_base.get(&"_hip_x", 0.0))
		_leave_from(_rest_offsets[0].x + hip, _rest_offsets[1].x + hip, false)
		_across_first = 1 if _rest_offsets[1].y > _rest_offsets[0].y else 0
		_across_from = _trans_raw
	_turn_from_walk = false
	_turn_carry = NAN
	_angles[&"chest"] = float(_angles.get(&"chest", 0.0)) - TURN_LEAN
	if _walking:
		_mirror_step()


## 走到一半轉身：原本踩在前面的腳翻面後在後面，步伐也換到對應的那一刻，兩隻腳才留在原地；不換的話腳會被拉到搆不到的地方，整個人往下沉一格。
func _mirror_step() -> void:
	_phase = TAU * fposmod(_walk.duty - _phase / TAU, 1.0)
	for i in 2:
		_planted[i] = -_planted[i]
		_step_keep[i].x = -_step_keep[i].x
		_leaves[i] = -_leaves[i]
		_step_from[i] = 1.0 - _step_from[i]


## 走到停下：從這一步的腳開始，一腳一腳踏回站姿，不是兩腳同時貼地收回來。
func _stop_walking() -> void:
	for i in 2:
		_turn_from[i] = _gait_offsets[i] + Vector2(_hip_offset.x, 0.0)
		_turn_angles[i] = _gait_angles[i]
	_turn_t = 0.0
	_turn_first = -1
	_turn_rise_only = false
	_turn_from_walk = true
	_turn_carry = NAN
	_gait_w = 0.0
	_stance_known = false


## 換姿勢時兩腳從哪裡踏出去（相對髖關節，像素）；shift 是在原本的位置上再挪。
func _leave_from(front: float, back: float, shift: bool) -> void:
	_stance_keep.fill(0.0)
	var old: Variant = _feet_from.get("x")
	if not old is Array or (old as Array).size() < 2:
		return
	var thigh := _rig.rest(&"leg_front_lower").length()
	_feet_from = _feet_from.duplicate()
	_feet_from["x"] = [front / thigh + (float(old[0]) if shift else 0.0), back / thigh + (float(old[1]) if shift else 0.0)]


## 停下時哪隻腳在前面就讓它留在前面：硬換回站姿的左右，腳會往後退、兩條腿疊成一條。
func _choose_stance(offsets: Array[Vector2]) -> void:
	var roots: Array[float] = [_rig.rest(LEG_CHAINS[0][0]).x, _rig.rest(LEG_CHAINS[1][0]).x]
	var other: Array[float] = [offsets[1].x + roots[1] - roots[0], offsets[0].x + roots[0] - roots[1]]
	var same := absf(_gait_offsets[0].x - offsets[0].x) + absf(_gait_offsets[1].x - offsets[1].x)
	var swapped := absf(_gait_offsets[0].x - other[0]) + absf(_gait_offsets[1].x - other[1])
	var places: Array[float] = [offsets[0].x, offsets[1].x]
	if swapped < same:
		places = other
	var lead := 0 if places[0] + roots[0] > places[1] + roots[1] else 1
	for i in 2:
		# 前面的腳可以多留在前面一點；後面的腳不能跟著往前，兩腳才不會併成一條
		var ahead := (1.0 if i == lead else 0.4) * STANCE_KEEP * _leg_length
		_stance_keep[i] = places[i] + clampf(_gait_offsets[i].x - places[i], -0.4 * STANCE_KEEP * _leg_length, ahead) - offsets[i].x


## 走到定位後腳就踩在那裡，不為了對準站姿再縮回來；換成別的姿勢時跟著收掉。
func _keep_stance(offsets: Array[Vector2]) -> void:
	var standing := posture_progress() if _pose_now == &"stand" else (1.0 - posture_progress() if _pose_before == &"stand" else 0.0)
	for i in 2:
		if standing <= 0.0:
			_stance_keep[i] = 0.0
		offsets[i].x += _stance_keep[i] * standing


## 踏步：在空中或比較遠的那隻腳先動，另一隻在它快落地時跟上。兩腳的目標中途換了（剛停下就坐、彎腰）也照樣一腳一腳踏過去。
func _step_turn(offsets: Array[Vector2], angles: Array[float], delta: float) -> float:
	if _turn_t >= 1.0:
		return 0.0
	_turn_t = minf(1.0, _turn_t + delta / TURN_TIME)
	var from := [_turn_from[0] - Vector2(_hip_offset.x, 0.0), _turn_from[1] - Vector2(_hip_offset.x, 0.0)]
	if _turn_rise_only:
		for i in 2:
			from[i].x = offsets[i].x
	var reach := [absf(offsets[0].x - from[0].x) + from[0].y * 4.0, absf(offsets[1].x - from[1].x) + from[1].y * 4.0]
	if _turn_first < 0:  # 開始踏時就決定；中途換姿勢兩腳的目標會變，重算會換腳、兩隻一起跳
		_turn_first = 0 if reach[0] > reach[1] else 1
	var first := _turn_first
	for i in 2:
		var u := clampf(_turn_t / 0.6 if i == first else (_turn_t - 0.4) / 0.6, 0.0, 1.0)
		var far := minf(1.0, absf(offsets[i].x - from[i].x) / (0.2 * _leg_length))
		var lift := pow(sin(PI * u), 2.0) * TURN_LIFT * _leg_length * far
		offsets[i] = from[i].lerp(offsets[i], _smoother(u)) + Vector2(0.0, lift)
		angles[i] = lerpf(_turn_angles[i], angles[i], _smoother(u))
	return pow(sin(PI * _turn_t), 2.0) * TURN_DIP * _leg_length


## 是否由 NPC 動畫處理：沒在走動、沒蹲下（人形的蹲）、沒格擋、沒倒下、沒受傷、沒握武器、沒往上下瞄準。
func _is_npc_state(input: RigInput) -> bool:
	return input.velocity.length() < 1.0 and input.on_floor and not input.crouching and not input.blocking and not input.dead \
			and not input.staggered and not input.two_handed and absf(input.aim_dir.y) < 0.05


## 把骨頭角度乘上權重後加到姿勢上；資料裡有不存在的骨頭時記錄一次錯誤。
## 手勢的角度是照站著、手臂垂著寫的。坐、靠、蹲的手臂本來就彎著，直接疊上去會彎兩次，手掌蓋到自己臉上：
## 手勢做到哪，那隻手臂就從目前的姿勢退回站姿的起點到哪；手放下時還是原本的坐姿。
func _raise_arms_from_standing(pose: Dictionary, data: Dictionary, gesture: Dictionary) -> void:
	var standing: Variant = _entry(data, "poses", "stand", "").get("bones", {})
	if typeof(standing) != TYPE_DICTIONARY:
		return
	for chain: Array in ARM_CHAINS:
		var raised := clampf(maxf(absf(float(gesture.get(chain[0], 0.0))), absf(float(gesture.get(chain[1], 0.0)))), 0.0, 1.0)
		if raised <= 0.0:
			continue
		for i in 2:
			var bone_name: StringName = chain[i]
			if pose.has(bone_name):
				pose[bone_name] = lerpf(float(pose[bone_name]), float((standing as Dictionary).get(String(bone_name), 0.0)), raised)


func _add_bones(pose: Dictionary, bones: Variant, weight: float) -> void:
	if typeof(bones) != TYPE_DICTIONARY:
		return
	for key: Variant in bones:
		var bone_name: StringName = key if key is StringName else StringName(str(key))
		if pose.has(bone_name):
			pose[bone_name] = float(pose[bone_name]) + float(bones[key]) * weight
		elif not _warned("bone:" + str(key)):
			push_error("[NpcAnimator] %s：動畫資料裡的骨頭不存在：%s" % [DATA_PATH, key])


## 疊上一組軌道：一般軌道是一條正弦（mean 平均、amp 幅度、period 週期、phase 相位）；有 keys 的軌道是關鍵影格
## [[進度 0~1, 角度, 緩動]…]（緩動：io 緩入緩出（預設）、in 慢起快停（揮下）、out 快起慢停（彈開）、lin 等速），
## 可以做出「慢慢舉起、快速敲下、停一下」這種不對稱的節奏。keys 軌道在工作循環裡跟著整圈的進度 cycle_u，否則用自己的 period；
## offset 把這條軌道的進度往後挪（前臂、手比上臂晚一點＝重疊動作）。正弦軌道可加 env（整圈進度的關鍵影格包絡）。
## scale 只放大縮小擺動（不含 mean），weight 是整體權重（淡入淡出）。
func _add_tracks(pose: Dictionary, tracks: Variant, scale: float, gate: float, speed := 1.0, weight := 1.0, cycle_u := -1.0) -> void:
	if typeof(tracks) != TYPE_ARRAY:
		return
	for track: Variant in tracks:
		if typeof(track) != TYPE_DICTIONARY:
			continue
		var t := track as Dictionary
		var factor := weight
		if bool(t.get("gated", false)):
			factor *= gate
		if bool(t.get("inv", false)):
			factor *= 1.0 - gate
		var period := maxf(0.01, _num(t, "period", 1.0))
		var swing := 0.0
		if typeof(t.get("keys")) == TYPE_ARRAY:
			var u: float = cycle_u if cycle_u >= 0.0 and not t.has("period") else fposmod(_time * speed / period + _num(t, "phase", 0.0) / TAU, 1.0)
			swing = keyed(t["keys"], fposmod(u + _num(t, "offset", 0.0), 1.0))
		else:
			swing = _num(t, "amp", 0.0) * sin(TAU * _time * speed / period + _num(t, "phase", 0.0))
			# env：用整圈進度的關鍵影格當包絡，只在這一圈的某段時間搓動（例如擦手的那幾秒）
			if typeof(t.get("env")) == TYPE_ARRAY:
				swing *= keyed(t["env"], cycle_u if cycle_u >= 0.0 else 0.0)
		var value := _num(t, "mean", 0.0) * factor + swing * scale * factor
		var bone_name := StringName(str(t.get("bone", "")))
		if pose.has(bone_name):
			pose[bone_name] = float(pose[bone_name]) + value
		elif not _warned("track:" + str(bone_name)):
			push_error("[NpcAnimator] %s：動畫資料裡的骨頭不存在：%s" % [DATA_PATH, bone_name])


## 關鍵影格在進度 u（0~1）的值。keys 依進度排序；u 在第一個之前或最後一個之後時，從最後一個繞回第一個（循環接得上）。
## 格式錯誤的關鍵影格略過；沒有任何有效關鍵影格時回傳 0。
static func keyed(keys: Array, u: float) -> float:
	var points: Array[Vector3] = []  # x 進度、y 值、z 緩動代碼
	for key: Variant in keys:
		if typeof(key) != TYPE_ARRAY or (key as Array).size() < 2 or typeof(key[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(key[1]) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var ease_code := 0.0
		if (key as Array).size() > 2:
			ease_code = {"in": 1.0, "out": 2.0, "lin": 3.0}.get(str(key[2]), 0.0)
		points.append(Vector3(clampf(float(key[0]), 0.0, 1.0), float(key[1]), ease_code))
	if points.is_empty():
		return 0.0
	points.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.x < q.x)
	var first := points[0]
	var last := points[points.size() - 1]
	var a := last
	var b := first
	var local := u - last.x if u >= last.x else u + 1.0 - last.x
	var span := first.x + 1.0 - last.x
	if u >= first.x and u < last.x:
		for i in points.size() - 1:
			if u < points[i + 1].x:
				a = points[i]
				b = points[i + 1]
				local = u - a.x
				span = b.x - a.x
				break
	var k := clampf(local / span, 0.0, 1.0) if span > 0.0 else 1.0
	match int(b.z):
		1:
			k = k * k
		2:
			k = 1.0 - (1.0 - k) * (1.0 - k)
		3:
			pass
		_:
			k = NpcGesture._smooth(k)
	return lerpf(a.y, b.y, k)


static func _num(source: Variant, key: Variant, fallback: float) -> float:
	return NpcGesture._num(source, key, fallback)


## 循環的「發生」時段（例如每 8 秒咳 1.6 秒）：0~1，邊緣有淡入淡出。沒有設定 gate 時恆為 1。
func _gate(config: Variant) -> float:
	if typeof(config) != TYPE_DICTIONARY or (config as Dictionary).is_empty():
		return 1.0
	var period := maxf(0.1, float((config as Dictionary).get("period", 8.0)))
	var on := float((config as Dictionary).get("on", 1.0))
	var phase := fmod(_time, period)
	if phase >= on:
		return 0.0
	return clampf(minf(phase / GATE_EDGE, (on - phase) / GATE_EDGE), 0.0, 1.0)


## 取資料裡的一項；找不到時記錄一次錯誤並退回 fallback（空字串＝沒有）。
func _entry(data: Dictionary, section: String, key: String, fallback: String) -> Dictionary:
	var group: Variant = data.get(section, {})
	var items: Dictionary = group if typeof(group) == TYPE_DICTIONARY else {}
	if items.has(key) and typeof(items[key]) == TYPE_DICTIONARY:
		return items[key]
	if key != "" and not _warned("%s:%s" % [section, key]):
		push_error("[NpcAnimator] %s 沒有 %s「%s」，改用%s。" % [DATA_PATH, section, key, ("「" + fallback + "」") if fallback != "" else "無"])
	if fallback != "" and items.has(fallback) and typeof(items[fallback]) == TYPE_DICTIONARY:
		return items[fallback]
	return {}


static func _warned(key: String) -> bool:
	if _reported.has(key):
		return true
	_reported[key] = true
	return false
