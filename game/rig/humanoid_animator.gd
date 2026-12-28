class_name HumanoidAnimator
extends RefCounted
## 人形程式動畫：所有人形角色共用，不需要逐格動畫。
##
## 每影格流程：
##   1. 依狀態（待機／跑／跳／落下／蹲／衝刺／格擋／硬直／死亡）算出身體與腿的目標角度，平滑過渡
##   2. 正向運動學（FK）求出肩膀位置
##   3. 雙臂反向動力學（2-bone IK）：前手握槍把、後手扶護木，槍枝跟隨準星
##   4. 頭髮與衣襬以阻尼彈簧做次級動態
## 所有角度在「骨架空間」（面向右、未翻轉）計算；骨頭靜止時沿 +Y 延伸。

const POSE_SHARPNESS := 18.0
## Follow the original pose blend through its first four time constants after the dash.
const FOOT_CONTACT_RECOVERY := 4.0 / POSE_SHARPNESS
const MAX_AIM_ANGLE := deg_to_rad(105.0)
const SPRING_STIFFNESS := 140.0
const SPRING_DAMPING := 11.0
## 次級動態（衣襬、頭髮）的預設設定；骨架定義（rig json）有 "springs" 時以它為準。
## bone：彈簧骨；rest：靜止時的角度；gain：跟隨「移動造成的目標角度」的倍率；
## wind_rate／wind_phase：這條彈簧自己的微風節奏倍率與相位（預設 1、0＝和其他彈簧同一個節奏）；髮根與髮梢、不同髮束錯開才不會整束同步擺。
## wind_gust：再疊一個較慢、節奏不成整數比的起伏（0＝沒有），風才不是固定週期。
## trail／lift／wind：往前跑向後飄、上升下落、微風各自的倍率（預設 1）；stiffness／damping：彈簧硬度與阻尼；min／max：角度上下限。
## events（選填）：只對列出的一次性事件反應，值是該事件注入的角速度（取代 impulse × gain）；例如胸口只在起跳、落地、急停跟一下，走路與站著不動（NE-257）。
##   事件：jump 起跳、land 落地、dash 衝刺、hurt 受擊、stop 跑動中急停。
## droop（選填）：低頭或彎腰時往下垂的比例（NE-570）。頭往前傾超過 DROOP_FROM 的部分乘上這個比例，頭髮往回轉，才不會跟著頭橫在空中。
##   只在人物姿勢（過場與 NPC）與寫了 "droop": {骨頭: 比例} 的動作作用，其他戰鬥動作不變；一束頭髮各節的 droop 加起來約等於 1。
const DROOP_FROM := 0.35
## 微風：共用的節奏（弧度／秒）與幅度；陣風的節奏是它的幾倍（不成整數比，疊起來才不會固定週期重複）。
const WIND_RATE := 3.1
const WIND_AMOUNT := 0.05
const WIND_GUST_RATIO := 0.37
## 胸跟著骨盆起伏前後點頭的上限（弧度，NE-535）。
const FOLLOW_MAX := 0.12
const FOLLOW_STEP := 1.0 / 50.0  # 胸口彈簧一步最長幾秒
## 擺動腳跟踢到最高時腳尖朝下的角度（弧度，NE-535）：小腿接近水平時腳掌跟小腿約成一直線。
const SWING_TOE_DOWN := 1.25
const DEFAULT_SPRINGS: Array[Dictionary] = [
	{"bone": "coat_1", "rest": 0.15, "gain": 0.7},
	{"bone": "coat_2", "rest": 0.0, "gain": 0.5},
	{"bone": "hair_1", "rest": 0.25, "gain": 0.5},
	{"bone": "hair_2", "rest": 0.0, "gain": 0.4},
]
## 動作資料（art/motion/<角色>.json）缺的欄位用這份預設補（等於凜原本的手感）；每個角色都要有自己的檔案，測試會檢查不重複。
## 注意：合併時只收這份預設裡有的欄位（打錯字的欄位會被忽略），所以新增欄位一定要先在這裡給「不啟用」的預設值。
## 跑步（grounding＝true）的進階欄位，預設值都是不啟用，只有寫了數值的角色會改變：
##   move.duty／lift／reach：踩地比例（低於 0.5＝有騰空）、抬腳高度、伸展腿的長度比例（小於 1＝著地時膝蓋微彎）；
##   move.stride_exp／stride_floor：步長隨速度縮放（真人速度越慢步長越短，約 v^0.4～0.8）：步長＝stride × 速度比例^stride_exp，不低於 stride × stride_floor（stride_exp 為 0＝不縮放，步長固定）；
##   move.bounce／rise：踩地中段身體下沉、騰空時身體上升的像素（兩者都 0＝舊的固定下限）；
##   move.level／bob_slow：等高跑法（level＞0 啟用）：身體高度固定在「腿剛好夠得到最大步幅」的高度（膝蓋彎曲吸收，不靠身體上下），
##     bounce／rise 變成相對於這個高度的額外起伏（峰谷 = bounce + rise，建議 ≤ 0.09 L）；bob_slow 是慢速時起伏的比例（0~1，速度越快越接近 1）；
##   foot：腳掌滾動（heel 著地腳尖翹、toe_off 蹬地腳尖壓、droop 抬腳時下垂）；
##   torso：骨盆擺動 hip_swing、胸反向 chest_counter、胸的起伏 chest_wobble（wobble_phase 相位）、頭保持穩定 head_hold；
##   inertia：慣性前傾（見 InertiaLean）；
##   move.walk_feet（NE-656，走路時的腳掌，空＝共用的）：heel 腳跟著地時腳尖翹多少、toe_off 蹬地時腳尖壓多少、
##     toe_long 步子最大時壓多少、toe_until 前擺到幾成腳尖收平、front 腳踩在身體前面的比例。鞋底厚的人要壓得少，不然像踮著腳尖走
##   move.swing_keys（NE-535，跑步的擺動腳路徑；空＝舊的低弧線；速度比例 0.7 以上才混入，慢跑照舊）：{"t": [前擺段時間 0~1], "x": [前後位置，單位＝步幅的一半，-1＝蹬地點、1＝著地點], "lift": [離地高度，單位＝腿長]}，三組等長、t 由 0 到 1 遞增，用三次曲線內插；骨盆高度仍用原本的弧線算；
##   move.hip_tilt：跑步時骨盆前傾（弧度，乘速度比例）；
##   torso.follow_hz／follow_damp／follow_gain／head_follow（NE-535，follow_hz 為 0＝不啟用）：胸的位置用彈簧跟著骨盆的上下起伏
##     （晚一點到、稍微過頭），差值（像素）乘 follow_gain（弧度／像素）變成胸以腰為軸的前後點頭（上限 0.12 弧度）；頭反向轉回，只留 head_follow 比例（0＝頭不跟著點）。槍與手臂掛在胸上一起起伏，槍口方向仍由瞄準決定；
## 空中與落地（NE-192，同樣預設不啟用）：
##   air.apex_speed／apex／takeoff：垂直速度的絕對值低於 apex_speed 時在「上升／下落」與「頂點」姿勢之間連續混合（0＝舊的二選一）、起跳後 takeoff.time 秒的蹬地伸展；
##   land：落地吸收——gain＝衝擊 1 時彈簧的初速、stiffness／damping、drop＝身體下沉像素、chest＝前傾、legs＝膝蓋彎曲的腿姿（用彈簧所以回彈有過衝）；
##   dash.hip_drop：衝刺時身體壓低；impulse：起跳／落地／衝刺／受擊時對衣襬與頭髮彈簧注入的角速度（乘上各彈簧自己的 gain）；idle.pin_feet／pin_reach／feet_x／counter：待機時腳固定在地上、feet_x＝兩腳（前腳、後腳）離骨盆的前後距離像素（空陣列＝用 legs 的站姿腿角算出來的位置）、骨盆左右微移讓膝蓋彎曲（重心轉移）、pin_reach 是站姿腿長比例、counter 是胸的反向補償，
##   turn_out＝後腳朝外站時側面看到的鞋長（1＝朝前）；foot.raise：鞋底畫得比腳踝的接點低多少像素（正＝把腳踝抬高，鞋底才剛好貼地）。
const MOTION_PATH := "res://art/motion/%s.json"
const DEATH_SETTLE_FROM := 0.6  # 倒下進行到這個比例才開始把懸著的身體往地面收
const DEATH_SETS := "res://art/rigs/death_sets.json"
# 共用倒法（death.keys.set）躺到地面之後小小彈一次就停：秒數，以及輕擊與重擊彈多高（像素）。
const DEATH_BOUNCE_TIME := 0.14
const DEATH_BOUNCE := Vector2(1.6, 3.5)
# 同一種倒法、不同的人：倒下時間與手腳角度各差一點，不會整排動作一模一樣。
const DEATH_VARY_TIME := 0.07
const DEATH_VARY_LIMBS := {&"arm_front_upper": 0.22, &"arm_back_upper": 0.22, &"arm_front_lower": 0.16, &"arm_back_lower": 0.16, &"leg_front_lower": 0.14, &"leg_back_lower": 0.14}
const DEATH_HEAVY_FORCE := 0.5  # 力道到這裡就算重擊，改用 death.keys.heavy 寫的那一套
const DEFAULT_MOTION := {
	"grounding": false,
	"idle": {"breath_speed": 2.4, "breath_amp": 0.02, "hip_bob": 0.3, "chest": 0.0, "legs": [-0.12, 0.12, 0.2, 0.08], "sway": 0.0, "sway_speed": 1.3, "step_in": false, "pin_feet": false, "pin_reach": 0.95, "counter": 0.0, "feet_x": [], "turn_out": 1.0},
	"move": {"grounding": false, "stride": 50.0, "swing": 0.8, "knee_bend": 1.2, "knee_base": 0.15, "hip_bounce": 1.4, "chest_lean": 0.12, "threshold": 0.08,
			"duty": 0.55, "lift": 5.0, "reach": 0.985, "bounce": 0.0, "rise": 0.0, "stride_exp": 0.0, "stride_floor": 0.45, "level": 0.0, "bob_slow": 0.5, "level_from": 0.0, "land_reach": 0.0, "flight_from": 0.7, "flight_full": 1.0,
			"swing_keys": {}, "hip_tilt": 0.0, "walk_blend": [], "walk_feet": {}},
	"foot": {"droop": 0.25, "heel": 0.0, "toe_off": 0.0, "raise": 0.0},
	"torso": {"hip_swing": 0.0, "chest_counter": 0.0, "chest_wobble": 0.0, "wobble_phase": 0.0, "head_hold": 0.0,
			"follow_hz": 0.0, "follow_damp": 0.0, "follow_gain": 0.0, "head_follow": 0.0},
	"inertia": {"gain": 0.0, "ref_accel": 1600.0, "stiffness": 90.0, "damping": 11.0, "max": 0.3},
	## squat：沒有單膝跪時（空手、近戰）的雙腳蹲姿另外指定的值，沒寫的沿用 crouch 自己的：
	##   {"hip": 骨盆前傾, "chest": 上身前傾, "hip_drop": 骨盆下降, "legs": [四個角度], "arms": [前上臂, 前前臂, 後上臂, 後前臂, 前手, 後手]（空手時前臂靠在膝上的角度；後兩個是手從前臂末端往下垂多少，可以不寫）}。
	"crouch": {"hip_drop": 8.0, "hip": 0.0, "chest": 0.18, "legs": [-1.25, 2.05, -0.55, 1.85], "feet": [], "kneel": {}, "squat": {}, "walk": {}},
	# 空手時手臂怎麼垂、怎麼擺：hang＝[前上臂, 前前臂, 後上臂, 後前臂]（弧度；負的往前）。前手垂在身側、後手略往前，
	# 兩隻手臂的角度不能一樣，否則站著時會並排在同一側，看起來像一邊長了兩隻手。swing＝滿速時上臂前後擺的幅度，停下來就不擺。
	# run_bend：跑起來時手肘再多彎多少（弧度），走路不彎；0＝跑步也垂著手（原本的樣子）。
	# free：單手拿槍（或空手）時另一隻手臂跑起來、在空中怎麼擺（空的＝一直垂著）：
	#   {"run": [上臂, 前臂, 擺幅], "air": [上臂, 前臂, 往下掉時抬高多少]}。垂直的手臂在大腿往前抬的時候會露出一截手掌（NE-704）。
	"arms": {"hang": [0.02, -0.18, -0.2, -0.28], "swing": 0.38, "run_bend": 0.0, "free": {}, "far_wrist": 0.0},
	"air": {"rise": {"chest": 0.05, "legs": [-0.95, 1.4, 0.35, 0.7]}, "fall": {"chest": -0.05, "legs": [-0.35, 0.45, 0.45, 0.25]},
			"apex": {"chest": 0.0, "legs": [-0.6, 0.9, 0.4, 0.5]}, "apex_speed": 0.0, "takeoff": {"time": 0.0, "chest": 0.0, "legs": [0.0, 0.0, 0.0, 0.0]}},
	"dash": {"forward": {"chest": 0.38, "legs": [-1.0, 0.6, 0.85, 1.0]}, "back": {"chest": -0.22, "legs": [0.5, 0.9, -0.7, 0.4]}, "hip_drop": 0.0},
	"land": {"gain": 0.0, "stiffness": 220.0, "damping": 16.0, "drop": 0.0, "chest": 0.0, "legs": [-0.8, 1.3, 0.1, 0.9]},
	"impulse": {"jump": 0.0, "land": 0.0, "dash": 0.0, "hurt": 0.0, "stop": 0.0},
	## brace：前臂格擋的架勢（沒寫的沿用下面的預設＝原本寫死的數值）：
	##   wrist [x, y]＝支撐手手腕相對肩膀的位置、aim [x, y]＝瞄準方向再推多少、angle／angle_aim＝前臂的角度與跟著瞄準轉多少、
	##   hip_drop＝舉盾時骨盆下降（腳踩在原地，膝蓋跟著彎）、head＝低頭收下巴的角度。
	"block": {"chest": 0.1, "legs": [-0.4, 0.5, 0.5, 0.2], "plant_feet": false, "firearm_stow": {}, "reactions": {},
			"brace": {"wrist": [7.8, 1.7], "aim": [1.6, 3.4], "angle": -0.45, "angle_aim": 0.34, "hip_drop": 0.0, "head": 0.0}},
	"hurt": {"stagger_chest": -0.35, "kick": 0.3},
	"look": {"chest": 0.12, "neck": 0.12, "head": 0.3, "head_min": -0.35, "head_max": 0.3},
	"npc": {"stand": {}, "talk_speed": 1.0, "talk_amp": 1.0, "life": {}},
	"relax": {"aim": 0.75, "reach": 0.8, "chest": -0.04, "speed": 6.0},
	"recoil": {"chest": 0.06, "reach": 2.5, "hip": 0.0, "decay": 9.0,
			# 連射累積（strain）：上身後仰、骨盆後移、槍口再抬多少；每秒消掉多少。
			"strain_chest": 0.05, "strain_hip": 1.4, "strain_rise": 0.05, "strain_decay": 1.5},
	"death": {"duration": 0.45, "rotation": -1.56, "drop": 21.0, "hip_x": -6.0, "chest": 0.15, "head": 0.35, "fold": 0.0, "fold_keep": 0.4, "ease": "out_cubic",
			"legs": [0.3, 0.1, 0.45, 0.05], "fold_legs": [-1.4, 2.0, -1.2, 1.9], "keys": {}, "rest_height": -1.0},
}
## 空著的手：手的貼圖是五指朝 +X 畫的（握槍時沿瞄準方向），手臂自然垂著時必須轉 90 度才會順著前臂；
## 不轉的話手腕會折成直角（看起來像手腕錯位）。稍微小於 90 度，手腕保持一點自然的彎。
const HAND_FOLLOWS_FOREARM := 1.4
## 蹲、跪的專屬零件是照這四根骨頭的角度畫的；差超過這麼多弧度，膝蓋的接縫就看得出來。
const LEG_BONES: Array[StringName] = [&"leg_front_upper", &"leg_front_lower", &"leg_back_upper", &"leg_back_lower"]
const DRAWN_LEG_SLACK := 0.15
## 後手握近戰武器的桿子時，最遠伸到手臂長度的幾成（再遠就不握，免得手肘打直或搆不到）。
const SECOND_HAND_REACH := 0.96
## 槍口上揚回到準星的快慢（每秒的衰減率；約 0.1 秒回來一大半）。
const RECOIL_RISE_SETTLE := 14.0
## 後手握點離肩膀至少是手臂全長的這個比例（再近手臂就縮在肩膀上）。
const SECOND_HAND_MIN := 0.25
const ARM_CHAINS: Array = [[&"arm_front_upper", &"arm_front_lower", &"hand_front"], [&"arm_back_upper", &"arm_back_lower", &"hand_back"]]
const ACTIONS_PATH := "res://art/rigs/action_poses.json"
const SPRING_MIN := -0.8
const SPRING_MAX := 1.6
const HURT_TIME := 0.22
## 被劈中往下沉幾像素；槍口被帶開的角度（乘上受擊幅度）與上限。
const HURT_SINK := 2.4
const HURT_GUN := 0.42
const HURT_GUN_MAX := 0.75
## 腳踩實地補償的上限（像素）。
const GROUND_MAX_SHIFT := 16.0
var _sag_limit := GROUND_MAX_SHIFT  ## 骨盆最多下沉多少；跪坐這種臀部落到腳跟的姿勢由 NpcAnimator 依姿勢資料放寬
## 躺平時骨頭中心離地的距離（肢體的厚度的一半）。
const CORPSE_THICKNESS := 3.0
## 跑步落腳：身體至少下沉多少（膝蓋微彎）、IK 與關節動畫的切換速度（每秒）。
const GAIT_MIN_SAG := 1.0
## move.level_from 之後多少速度比例內把等高跑法完全淡入。
const LEVEL_BLEND := 0.25
const GAIT_BLEND_SPEED := 8.0
## 停步收腳時最多抬多高（像素）。
const STEP_IN_LIFT := 2.6
const STEP_IN_SPEED := 5.5
## 站著時膝蓋至少留的彎度：骨盆傾斜會把其中一條腿往上帶，伸到這個比例就讓身體低一點，不鎖死。
const SOFT_KNEE := 0.9965
## 受擊時頭與骨盆跟著身體的幅度（頭是胸的比例，骨盆往後頂的像素 / 弧度）。
const HURT_HEAD_RATIO := 0.6
## 有東西從面前衝過去時縮一下（RigInput.buffeted）：往後靠、膝蓋彎一點、收下巴。
const FLINCH := {&"chest": -0.15, &"neck": 0.12, &"head": 0.14, &"_hip_x": -2.0, &"_hip_y": 3.0}
const HURT_HIP_PUSH := 8.0
## 重擊致死時倒下的時間縮短到幾倍、倒下角度加大幾倍。
const DEATH_FORCE_TIME := 0.6
const DEATH_FORCE_ROTATION := 1.12
## 倒下的身體最多轉多少（超過 100° 腳會翹到空中）。
const DEATH_MAX_ROTATION := 1.75
const CROUCH_DROP := 8.0
## 單膝跪姿淡入淡出的速度（每秒）：約 0.15 秒跪到位，起身一樣快，不拖住操作。
const KNEEL_BLEND_SPEED := 7.0

const LEGS: Array[StringName] = [&"leg_front_upper", &"leg_front_lower", &"leg_back_upper", &"leg_back_lower"]
## 兩條腿的骨頭鏈（大腿、小腿、腳掌），順序＝前腳、後腳。
const LEG_CHAINS: Array = [[&"leg_front_upper", &"leg_front_lower", &"foot_front"], [&"leg_back_upper", &"leg_back_lower", &"foot_back"]]
## 跑步疊加層（骨盆、胸、頭的週期擺動）淡入淡出的速度（每秒）。
const RUN_OVERLAY_BLEND := 8.0
## 騰空只在接近全速時出現：速度比例低於 FLIGHT_FROM 是走路的落腳（總有一腳踩地、身體不上升），到 FLIGHT_FULL 才是資料寫的踩地比例與上升量。
const FLIGHT_FROM := 0.7
const FLIGHT_FULL := 1.0
const WALK_DUTY := 0.55
## 遊戲裡走得快、步子大：腳跟著地的角度大一點、後腳早一點踮起來，腳踝墊高了骨盆就不用沉下去，支撐腿接近打直（NE-615）。角色可以用 move.walk_feet 改自己的（NE-656）。
const SLOW_TUNE := {"duty": 0.56, "front": 0.457, "heel": -0.45, "toe_off": 0.8, "reach": 0.996, "bob": 0.75, "crest": 0.2}
const SLOW_FEET: Array[String] = ["front", "heel", "toe_off", "toe_long", "toe_until"]
const SLOW_STRIDE := 1.0  # 遊戲裡走路的步子是過場的幾倍；再大就像在跨步（NE-704）
const SLOW_BLEND_SPEED := 8.0  # 走路與小跑每秒換過幾成
## 每秒最多換幾步（NE-615）：走路、全速跑。資料的步子太小時把步子放大，不讓腳碎踏。
const MAX_WALK_STEPS := 2.35
const MAX_RUN_STEPS := 3.4
const MAX_BACK_STEPS := 4.8  # 倒退是小碎步，換腳比往前跑密
const BACK_TRAVEL := 0.9  # 倒退時一隻腳踩著最多往前滑過腿長的幾倍；再大就像往後跨弓箭步
## 一隻腳踩在地上時最多從身下滑過多長（腿長的倍數）：慢慢走、跑、腳掌會滾動的走路。步子再大就靠騰空，腳不拖地、骨盆不用壓低。
const STANCE_TRAVEL := Vector3(1.16, 0.92, 1.42)
## 揮刀時骨盆與肩膀的轉動（動作資料的 yaw_hip、yaw_chest，弧度，正＝近的一側往前）：側面看就是兩邊的髖與肩前後錯開這麼多（像素）。
const YAW_DEPTH := Vector2(2.2, 4.1)
const YAW_JOINTS: Array[Array] = [[&"leg_front_upper", &"leg_back_upper"], [&"arm_front_upper", &"arm_back_upper"]]
## 動作資料裡不是骨頭角度的欄位，與它們在姿勢裡的名字。
const TUCK_SPEED := 9.0  # 長槍收到胸前、放下來，每秒幾成
const BODY_FIELDS: Array[String] = ["hip_x", "hip_y", "yaw_hip", "yaw_chest", "weapon_angle", "gun_x", "gun_y", "gun_angle"]
const BODY_KEYS: Array[StringName] = [&"_hip_x", &"_hip_y", &"_yaw_hip", &"_yaw_chest", &"_weapon_angle", &"_gun_x", &"_gun_y", &"_gun_angle"]
## 揮刀時頭往前衝多快，頭髮與衣襬就往後甩多少；後腳離髖多遠（腿長比例）腳跟開始踮、踮滿，與踮多高（弧度）。
const WHIP_HAIR := 0.55
const HEEL_FROM := 0.35
const HEEL_FULL := 0.85
const HEEL_UP := 0.6
## 走路時垂著的槍隨步伐晃：角度（弧度）、前後與上下的距離（像素）
const CARRY_SWAY := Vector3(0.08, 1.5, 0.8)
## 肩膀比骨盆晚多少、槍又比肩膀晚多少（步伐相位，弧度）。
const CHEST_LAG := 0.35
const CARRY_LAG := 0.8
## 單手垂著槍時，槍口離地至少多少。
const STAND_CLEARANCE := 3.0
## 垂著槍走路：拿著重物的手擺得比空手小；跑起來手肘彎一點、擺得更小（握把往前、往上多少，角度差多少）。
const LOADED_SWING := 0.4
const RUN_SWING := 0.15
const RUN_CARRY := Vector3(1.0, -2.5, 0.0)
## 拿槍的手肘最多往背後頂多少（上臂長度的比例）；槍口往下時手肘不從背後冒出來。
const ELBOW_BEHIND := 0.2

var _rig: CharacterRig
var _angles: Dictionary[StringName, float] = {}
var _hip_offset := Vector2.ZERO
var _guard_firearm_stow: Dictionary = {}
var _parry_reaction := Vector3.ZERO
var _break_reaction := Vector3.ZERO
var _absorb_reaction := Vector3.ZERO
var _phase := 0.0
var _time := 0.0
var _recoil := 0.0
## 槍口上揚的弧度（這一發）與連射的累積（0～1）；只影響看起來的姿勢，子彈照準星飛。
var _recoil_rise := 0.0
var _recoil_strain := 0.0
var _recoil_level := false
var _hurt_left := 0.0
var _hurt_scale := 1.0
var _hurt_holds := false
var _gun_knocked := false
var _hurt_swing := 0.0
var _hurt_dir := 1.0
var _death_dir := 1.0
var _death_force := 0.0
var _death_cause: StringName = &""
const DEATH_HANG_TIME := 0.28  # 懸空的頭與手腳多久垂到底
const HALF_HEAD := 3.5  ## 頸到頭中央（骨架像素）
var _ledge_hang := 0.0
var _drape: CorpseDrape
var _death_seed := 0.0  # 每具身體自己的一個數，倒法的個體差異由它算出
var _death_time := 0.0
var _death_air_limit := INF
var _death_touched_ground := false
## 腳踩實地（資料 grounding＝true 的角色）：腳底離地時整個身體上下補償；站在地上時最低的腳底高度（骨架空間）、目前的補償量。
var _ground_y := 0.0
var _leg_length := 25.0
## 跑步的落腳（腳踩實地的角色）：這一格有沒有在跑、步伐幅度（腳在髖前後各移多遠）、踩地比例、抬腳高度、IK 權重與目前幅度。
var _gait_on := false
var _gait_amp := 0.0
var _gait_amp_now := 0.0
var _gait_duty := 0.55
var _gait_lift := 5.0
var _gait_w := 0.0
var _ground_shift := 0.0
## 跑步進階（見 DEFAULT_MOTION 的說明）：步伐週期 0~1、速度比例、疊加層的權重，以及不經過平滑、直接加在骨頭角度上的疊加角度。
var _cycle := 0.0
var _gait_speed_ratio := 0.0
var _gait_reach := 0.985
var _gait_floor := NAN
## 等高跑法（move.level）：這一格有沒有啟用、相對於固定高度的額外起伏（像素）。
var _gait_level := false
## 等高跑法的權重 0~1（資料 move.level_from > 0 時隨速度淡入：走路是自然的步態，跑起來才等高，NE-480）。
var _gait_level_w := 1.0
var _gait_bob := 0.0
var _run_w := 0.0
var _overlay: Dictionary[StringName, float] = {}
var _slow: WalkCycle  ## 慢速用的走路步態（move.walk_blend 有寫才有）；快起來連續混回小跑
var _slow_w := 0.0  ## 走路步態占多少（0＝跑）
var _slow_stride := 1.0
var _back_w := 0.0  ## 倒退的比例：不管多快都用走路的腳法，上身直著
var _carry_sway := Vector2.ZERO
var _yaw := Vector2.ZERO
var _head_x := NAN
var _heel_up := false
## 慣性前傾與面向（翻轉時重置加速度）。
var _inertia := InertiaLean.new()
var _lean := 0.0
var _swing_t := PackedFloat64Array()  # move.swing_keys 載入後的曲線（空＝不啟用）
var _swing_x := PackedFloat64Array()
var _swing_lift := PackedFloat64Array()
var _swing_stops := PackedByteArray()
var _follow_y := NAN  # 胸跟著骨盆起伏的彈簧（torso.follow_*）
var _follow_v := 0.0
var _chest_follow := 0.0
var _head_follow := 0.0
var _last_facing := 0
## 落腳事件：某隻腳從前擺進入著地的那一格記一次（腳步聲對齊腳掌著地），擁有者用 consume_footfalls() 領走；上限避免沒人領時累積。
const MAX_PENDING_FOOTFALLS := 4
var _footfalls := 0
var _was_stance: Array[bool] = [false, false]
var _stance_known := false
## 起跳後蹬地伸展的剩餘秒數、落地吸收彈簧（位置 0＝站直、1＝吸收到最深；速度）。
var _takeoff_left := 0.0
var _land_x := 0.0
var _land_v := 0.0
## 待機：腳固定在地上（重心轉移）時兩腳的固定位置（骨架空間 x，前腳與後腳）、這一格是不是待機、固定的權重。
var _idle_on := false
var _action_plants := false  ## 這段動作寫了 plant：站定時兩腳踩在原地，身體壓低就是屈膝（蹲著出招也一樣）
var _back_foot_width := 1.0  ## 後腳的鞋現在畫多長（1＝原樣）
var _idle_pin_w := 0.0
var _steps_in := false  ## 動作資料 idle.step_in：停步時兩腳輪流踏到站姿（NE-627）
var _kneel_w := 0.0
var _low_parts: StringName = &""  # 跪（kneel）或空手蹲（crouch）的專屬零件現在換上哪一組
var _squat_support := 0.0
## 空手雙腳蹲時手臂放在膝上的角度（crouch.squat.arms，四個數字；空＝不改）與混合後的結果（重複使用，不每格配置）。
var _squat_arms: Array = []
var _hang_blend: Array = [0.0, 0.0, 0.0, 0.0]
## 前臂格擋的架勢（block.brace）。
var _brace_wrist := Vector2(7.8, 1.7)
var _brace_aim := Vector2(1.6, 3.4)
var _brace_angle := -0.45
var _brace_angle_aim := 0.34
var _brace_hip_drop := 0.0
var _brace_head := 0.0
var _idle_foot_x: Array[float] = [0.0, 0.0]
# 站距收窄（NE-588）：兩腳收到肩膀底下的位置（骨架座標，前腳、後腳）；0→1 時前腳先收、後腳跟上，各抬一下腳。
const CLOSE_FEET: Array[float] = [3.0, -2.2]
const CLOSE_TIME := 0.3
const CLOSE_LIFT := 1.4
var _close_t := 0.0
## 鞋尖、鞋跟離腳踝多遠（腿長的倍數）：站在平台邊時整隻鞋都要在地上。
const TOE := 0.24
const HEEL := 0.1
## 為了留在地上而挪腳的速度（像素／秒）與抬多高。
const ROOM_SPEED := 40.0
const ROOM_LIFT := 1.5
var _foot_room := Vector2(INF, INF)
var _room_shift: Array[float] = [0.0, 0.0]
## Reused leg IK blend base; do not allocate a temporary pose for each chain each frame.
var _feet_base: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## 放鬆程度 0（舉槍）～1（槍垂下）。
## 進戰、待戰、收戰的動作（NE-584）與武器放低的程度。
var readiness := CombatReadiness.new()
var reaction := HitReaction.new()
var _ankles: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
const WALK_AWAY := 0.12  # 跑速的幾成以上算是自己走起來了
## 專屬動作：目前（或剛結束、正在淡出）的動作、各骨頭的目標角度與權重。
var _action_pose: Dictionary = {}
var _action_w := 0.0
var _action_sharpness := POSE_SHARPNESS
var _input_melee_feet := Vector4.ZERO
var _action_skip_ik := false
var _action_droop := {}  ## 這個動作整個人倒掛或趴著：哪幾節頭髮往下垂多少（取代 springs 的 droop）
var _snap_action := false  ## 下一格直接擺成專屬動作，不從原本的姿勢轉過去
var _action_air_legs := false
var _action_land_kick := 0.0
var _air_legs_w := 0.0
var _tuck_w := 0.0  # 長槍收到胸前幾成
var _action_weapon_angle := NAN  # 動作指定的武器角度（NAN＝跟著手轉）
var _springs: Array[Dictionary] = []
## 手把頭髮托起來多少（彈簧骨 -> 弧度，手勢資料寫的）；手放開就自己盪回去。
var _spring_push: Dictionary = {}
var _spring_tunes: Array[SpringTune] = []
## 角色 → [讀進來的原始資料, 補好預設的動作資料]。同一個角色的每副骨架共用一份，只讀不寫。
static var _motions: Dictionary[String, Array] = {}
## 這個角色自己的動作資料（預設值被 art/motion/<角色>.json 蓋過後的結果）。
var _motion: Dictionary = {}
var _dash_sole := PackedVector2Array()
var _dash_floor := 0.0
var _foot_contact_left := 0.0
## Optional local foot angles, validated once when this animator loads its motion.
var _crouch_feet: Array = []
var _spring_angle: Dictionary[StringName, float] = {}
var _spring_velocity: Dictionary[StringName, float] = {}
# FK 快取（骨架空間）
var _global_angle: Dictionary[StringName, float] = {}
var _global_pos: Dictionary[StringName, Vector2] = {}
## 正向運動學的快取：照父在前的順序排好的骨頭、父骨頭的序號、名稱。一格要重算好幾次，不要每次都查字典。
var _chain_bones: Array[Bone2D] = []
var _chain_names: Array[StringName] = []
var _chain_parents := PackedInt32Array()
var _chain_angles := PackedFloat32Array()
var _chain_points := PackedVector2Array()
var _all_links := PackedInt32Array()
## 手腳的角度常常馬上整個換成 IK 的結果，先寫一般姿勢再算一遍位置是白做的。_later 記哪些還沒輪到（LEGS_LATER、ARMS_LATER 相加），
## 各種組合要寫的骨頭、要先知道位置的骨頭（多了肩與髖）先排好（NE-598）。
const LEGS_LATER := 1
const ARMS_LATER := 2
var _later := 0
var _links_to_pose: Array[PackedInt32Array] = []
var _links_to_place: Array[PackedInt32Array] = []
var _leg_links := PackedInt32Array()  ## 腿和掛在腿上的骨頭
var _lower_links := PackedInt32Array()  ## 骨盆與兩條腿
var _chain_index: Dictionary[StringName, int] = {}
var _turns := PackedFloat32Array()  ## 每根骨頭這一格的角度
var _late_links := PackedInt32Array()  ## 手臂與垂下的下襬
var _posed_once := true  ## 身體在手臂之前就定下來；場景人物的手會再牽動上身，要整副重算
var _legs_only := false


## 兩段式的手或腿：每格都要用的骨頭與長度，骨架建好之後不會變，先查好（NE-598）。
class Limb extends RefCounted:
	var upper: Bone2D
	var lower: Bone2D
	var tip: Bone2D  ## 手掌或腳掌
	var parent: StringName
	var length_upper := 0.0
	var length_lower := 0.0


var _limbs: Dictionary[StringName, Limb] = {}  # 上段骨頭 → 肢體；少了任何一根骨頭就沒有


func _init(rig: CharacterRig) -> void:
	_rig = rig
	_death_seed = float(rig.get_instance_id() % 6283) * 0.001
	_motion = _shared_motion(rig.skin_id)
	_steps_in = bool((_motion["idle"] as Dictionary)["step_in"])
	_load_swing_keys(rig.skin_id)
	if ((_motion["move"] as Dictionary)["walk_blend"] as Array).size() == 2 and not _has_own_walk():
		_slow = WalkCycle.new()
		_slow.setup(rig.skin_id)
		_slow.tune.merge(SLOW_TUNE, true)
		var feet: Dictionary = (_motion["move"] as Dictionary)["walk_feet"]
		for key: String in feet:
			if SLOW_FEET.has(key):
				_slow.tune[key] = SoftBody.number(feet, key, float(_slow.tune[key]), "move.walk_feet", rig.skin_id)
			else:
				RigLibrary.report_once("motion.walk_feet:%s:%s" % [rig.skin_id, key], "[HumanoidAnimator] art/motion/%s.json: move.walk_feet 沒有「%s」這一項，只能寫 %s。" % [rig.skin_id, key, SLOW_FEET])
	_crouch_feet = ((_motion["crouch"] as Dictionary)["feet"] as Array).duplicate()
	for bone_name in rig.bone_order():
		_angles[bone_name] = HAND_FOLLOWS_FOREARM if bone_name in [&"hand_front", &"hand_back"] else 0.0
	_cache_chain()
	_cache_limbs()
	_forward_kinematics()
	_ground_y = _lowest_foot_y() - float((_motion["foot"] as Dictionary)["raise"])
	_guard_firearm_stow = _motion["block"]["firearm_stow"]
	_read_brace(_motion["block"].get("brace"), rig.skin_id)
	_squat_arms = _read_squat_arms((_motion["crouch"] as Dictionary).get("squat"), rig.skin_id)
	var guard_reactions: Dictionary = _motion["block"]["reactions"]
	_parry_reaction = _read_guard_reaction(guard_reactions.get("parry"), "parry", rig.skin_id)
	_break_reaction = _read_guard_reaction(guard_reactions.get("break"), "break", rig.skin_id)
	_absorb_reaction = _read_guard_reaction(guard_reactions.get("absorb"), "absorb", rig.skin_id)
	_dash_sole = _motion["dash"].get("sole", PackedVector2Array())
	var sole_bottom := -INF
	for point in _dash_sole:
		sole_bottom = maxf(sole_bottom, point.y)
	if not _dash_sole.is_empty():
		_dash_floor = _ground_y + sole_bottom
	if _global_pos.has(&"leg_front_upper"):
		_leg_length = maxf(8.0, _ground_y - _global_pos[&"leg_front_upper"].y)
	for entry in (rig.springs() if not rig.springs().is_empty() else DEFAULT_SPRINGS):
		var bone_name := _spring_key(entry)
		if not entry.has("warp") and not rig.has_bone(bone_name):
			continue  # 這個骨架沒有這根骨頭（例如舊骨架的衣襬）：略過
		var problem := spring_problem(entry)
		if not problem.is_empty():
			RigLibrary.report_once("spring:%s:%s" % [rig.skin_id, bone_name], "[HumanoidAnimator] %s 的擺動 %s 設定不合理（%s），這一項不擺動。" % [rig.skin_id, bone_name, problem])
			continue
		_springs.append(entry)
		_spring_tunes.append(SpringTune.new(bone_name, entry))
		_spring_angle[bone_name] = 0.0
		_spring_velocity[bone_name] = 0.0
	_cache_late_links()
	_far_arm_tuck = _measure_far_arm_tuck()
	_read_free_arm()
	_record_idle_feet()


## 原始資料換過（重新載入、測試換資料）就重做，其餘共用同一份。
static func _shared_motion(skin_id: String) -> Dictionary:
	var path := MOTION_PATH % skin_id
	var source: Dictionary = RigLibrary.load_json(path) if ResourceLoader.exists(path) else {}
	var cached: Array = _motions.get(skin_id, [])
	if cached.is_empty() or source.is_empty() or not is_same(cached[0], source):
		cached = [source, _load_motion(skin_id)]
		_motions[skin_id] = cached
	return cached[1]


## 讀這個角色的動作資料並補上預設；檔案缺失或格式錯誤時記錄具體位置並整份用預設。
static func _load_motion(skin_id: String) -> Dictionary:
	var merged: Dictionary = DEFAULT_MOTION.duplicate(true)
	var path := MOTION_PATH % skin_id
	if not ResourceLoader.exists(path):
		RigLibrary.report_once("motion:" + skin_id, "[HumanoidAnimator] %s 沒有動作資料，使用預設動作。" % path)
		return merged
	var data := RigLibrary.load_json(path)
	_merge_into(merged, data)
	var crouch: Variant = data.get("crouch")
	if typeof(crouch) == TYPE_DICTIONARY and (crouch as Dictionary).has("feet"):
		var problem := crouch_feet_problem(crouch["feet"])
		if not problem.is_empty():
			RigLibrary.report_once("motion.crouch.feet:" + skin_id, "[HumanoidAnimator] %s: crouch.feet %s; using the legacy foot pose." % [path, problem])
			merged["crouch"]["feet"] = []
	if typeof(crouch) == TYPE_DICTIONARY and (crouch as Dictionary).has("hip"):
		var problem := crouch_hip_problem(crouch["hip"])
		if problem.is_empty():
			merged["crouch"]["hip"] = float(crouch["hip"])
		else:
			RigLibrary.report_once("motion.crouch.hip:" + skin_id, "[HumanoidAnimator] %s: crouch.hip %s；使用原本的零旋轉。" % [path, problem])
			merged["crouch"]["hip"] = 0.0
	var block: Variant = data.get("block")
	if block is Dictionary and block.has("firearm_stow"):
		var stow: Variant = block["firearm_stow"]
		if _valid_firearm_stow(stow):
			merged["block"]["firearm_stow"] = stow
		else:
			RigLibrary.report_once("motion.block.firearm_stow:" + skin_id, "[HumanoidAnimator] %s: block.firearm_stow requires finite grip [x, y], angle and brace_height." % path)
			merged["block"]["firearm_stow"] = {}
	var dash: Variant = data.get("dash")
	if dash is Dictionary and dash.has("sole"):
		var sole := _dash_sole_points(dash["sole"])
		if sole.is_empty():
			RigLibrary.report_once("motion.dash.sole:" + skin_id, "[HumanoidAnimator] %s: dash.sole requires 3–24 finite [x, y] points within ±64." % path)
		else:
			merged["dash"]["sole"] = sole
	return merged


## 空字典保留原姿勢。握點和支撐高度以骨盆為參考，槍口角度用弧度。
static func _read_guard_reaction(value: Variant, field: String, skin_id: String) -> Vector3:
	if value == null:
		return Vector3.ZERO
	if value is Array and value.size() == 3:
		for i in 3:
			var v: Variant = value[i]
			if (not v is float and not v is int) or not is_finite(float(v)) or absf(float(v)) > (PI * 0.5 if i == 2 else 12.0):
				break
			if i == 2:
				return Vector3(float(value[0]), float(value[1]), float(v))
	RigLibrary.report_once("motion.block.reactions.%s:%s" % [field, skin_id],
			"[HumanoidAnimator] %s: block.reactions.%s requires finite [x, y, angle], using neutral guard." % [MOTION_PATH % skin_id, field])
	return Vector3.ZERO


static func _valid_firearm_stow(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	var grip: Variant = value.get("grip")
	if not grip is Array or grip.size() != 2:
		return false
	var numbers: Array = [grip[0], grip[1], value.get("angle"), value.get("brace_height")]
	for number: Variant in numbers:
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(number)):
			return false
	return absf(grip[0]) <= 20.0 and absf(grip[1]) <= 20.0 and float(numbers[2]) >= 0.0 \
			and float(numbers[2]) <= PI * 0.5 and float(numbers[3]) > 0.0 and float(numbers[3]) <= 35.0


## 鞋輪廓取腳骨的區域座標，供地面衝刺以原站姿鞋底高度為界。
static func _dash_sole_points(value: Variant) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not value is Array or value.size() < 3 or value.size() > 24:
		return points
	for raw: Variant in value:
		if not raw is Array or raw.size() != 2 or typeof(raw[0]) not in [TYPE_INT, TYPE_FLOAT] \
				or typeof(raw[1]) not in [TYPE_INT, TYPE_FLOAT]:
			return PackedVector2Array()
		var point := RigLibrary.vec2(raw)
		if not point.is_finite() or maxf(absf(point.x), absf(point.y)) > 64.0:
			return PackedVector2Array()
		points.append(point)
	return points


## 可選的蹲姿髖旋轉；省略時完全沿用原本的零旋轉，不改骨長或落腳 IK。
static func crouch_hip_problem(value: Variant) -> String:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or absf(float(value)) > PI * 0.5:
		return "必須是有限弧度，範圍 [-PI/2, PI/2]"
	return ""


## Empty preserves the original pose; configured front/back angles are local radians.
static func crouch_feet_problem(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY:
		return "expected [] or [front, back]"
	var values := value as Array
	if values.is_empty():
		return ""
	if values.size() != 2:
		return "expected exactly two angles"
	for i in 2:
		if typeof(values[i]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(values[i])) or absf(float(values[i])) > PI:
			return "angle %d must be finite and within [-PI, PI]" % i
	return ""


static func _merge_into(base: Dictionary, over: Dictionary) -> void:
	for key: Variant in over.keys():
		if typeof(over[key]) == TYPE_DICTIONARY and base.has(key) and typeof(base[key]) == TYPE_DICTIONARY:
			# 預設是空字典＝自由格式的欄位（例如 npc.stand、npc.life 的項目由資料決定），整份採用，不是逐鍵蓋過。
			if (base[key] as Dictionary).is_empty():
				base[key] = (over[key] as Dictionary).duplicate(true)
			else:
				_merge_into(base[key], over[key])
		elif base.has(key) and typeof(base[key]) == typeof(over[key]):
			base[key] = over[key]


func update(delta: float, input: RigInput) -> void:
	_time += delta
	_free_air_w = move_toward(_free_air_w, 0.0 if input.on_floor or input.dead else 1.0, FREE_AIR_RATE * delta)
	if input.recoil > 0.0:
		_gun_knocked = false  # 開火就是已經把槍拉回來了
	if input.recoil > _recoil:
		_recoil = input.recoil
	var recoil: Dictionary = _motion["recoil"]
	_recoil_rise = maxf(_recoil_rise, input.recoil_rise)
	_recoil_strain = minf(1.0, _recoil_strain + input.recoil_strain)
	_recoil = move_toward(_recoil, 0.0, float(recoil["decay"]) * delta)
	_recoil_rise *= exp(-RECOIL_RISE_SETTLE * delta)
	_recoil_strain = move_toward(_recoil_strain, 0.0, float(recoil["strain_decay"]) * delta)
	if input.hurt:
		_hurt_left = HURT_TIME + input.hurt_hold
		_hurt_holds = input.hurt_hold > 0.0
		_gun_knocked = _hurt_holds
		_hurt_swing = input.hurt_swing
		_hurt_scale = input.hurt_scale
		_hurt_dir = input.hurt_dir
		_kick_springs("hurt", input.hurt_dir)
	_react(delta, input)
	_take_events(delta, input)
	_hurt_left = maxf(0.0, _hurt_left - delta)
	_advance_death(delta, input)

	var local_velocity := Vector2(input.velocity.x * input.facing, input.velocity.y)
	# 翻面、瞬移（重生、過場換位）時，頭髮與衣襬不能被當成「瞬間移動了很遠」而甩一大下：彈簧直接放回靜止位置。
	var here := _rig.global_position
	var jumped := _last_position.is_finite() and here.distance_to(_last_position) > TELEPORT_DISTANCE
	_last_position = here
	if input.facing != _last_facing:
		_inertia.reset(local_velocity.x)  # 翻轉面向時速度的正負號會變，不能當成加速度
		if _last_facing != 0:
			reset_springs()
			if _rig.hair != null:
				_rig.hair.turn()
			_kick_springs("turn", 1.0)  # 只有在 events 寫了 turn 的擺動（掛在身上的纜線、鑰匙）會甩，其他照舊從靜止開始
			_on_turned()
		_last_facing = input.facing
	elif jumped:
		reset_springs()
		_snap_action = _snap_action or not _action_droop.is_empty()  # 倒掛著被換位置：頭髮留在垂好的樣子
	_detect_stop(input, local_velocity)
	if delta > 0.0:
		_lean = _inertia.update(delta, local_velocity.x, _motion["inertia"]) if not input.dead else 0.0
	var aim_angle := _local_aim_angle(input)
	var relax: Dictionary = _motion["relax"]
	readiness.use_profile(input.ready_profile, input.ready_seed)
	var knocked := input.staggered or input.hurt or input.dead
	var rushed := knocked or input.dashing or not input.on_floor
	readiness.update(delta, input.relaxed and not input.dead, float(relax["speed"]),
			input.ready_yields or input.blocking or input.shield_forward or input.recoil > 0.0 or input.action != &"",
			rushed, input.melee_stance,
			(not knocked if input.gun_down else not rushed and absf(local_velocity.x) < 4.0)
			and not input.crouching and not input.works_gun and input.support_hand == Vector2.ZERO)
	readiness.brace(delta, input.ready_brace, input.ready_locked)
	var lowered := readiness.lowered()
	var look_angle := aim_angle * (1.0 - lowered)  # 頭與上身看前方，不跟著垂下的槍口低頭
	aim_angle = lerpf(aim_angle, readiness.calm_value("aim", float(relax["aim"])), lowered) + readiness.offset(&"aim")
	# 只有垂著槍才晃，瞄準時槍口不動；槍比肩膀晚一點到，著地後才往下沉
	_carry_sway = Vector2(cos(_phase - CARRY_LAG), cos(_phase * 2.0 - 2.0 * CARRY_LAG)) * _slow_w * _gait_w * lowered
	aim_angle += _carry_sway.x * CARRY_SWAY.x

	_input_melee_feet = input.melee_feet if not input.dead else Vector4.ZERO
	_close_t = move_toward(_close_t, 1.0 if input.stand_close else 0.0, delta / CLOSE_TIME)
	_foot_room = input.foot_room
	for i in LEG_CHAINS.size():
		_room_shift[i] = move_toward(_room_shift[i], _room_needed(i), ROOM_SPEED * delta)
	_heel_up = input.melee_flow and not input.dead
	if not input.dead:
		_input_melee_feet += reaction.feet()
		if not reaction.planted():
			_input_melee_feet += readiness.feet()
	_gait_on = false
	_gait_floor = NAN
	_gait_level = false
	_idle_on = false
	var target := _body_pose(delta, input, local_velocity, look_angle)
	if input.crouching or not _gait_on and _gait_w <= 0.0:  # 停步時腳還在收，步態不能先換掉，不然鞋底會陷進地面
		_slow_w = move_toward(_slow_w, 0.0, SLOW_BLEND_SPEED * delta)
	if not _gait_on:
		_stance_known = false  # 重新起跑時第一次著地不算「剛著地」，避免用舊狀態誤判
	_run_w = lerpf(_run_w, 1.0 if _gait_on and not input.crouching else 0.0, 1.0 - exp(-RUN_OVERLAY_BLEND * delta))
	_update_run_overlay()
	if _slow_w > 0.0:
		target[&"_yaw_chest"] = float(target.get(&"_yaw_chest", 0.0)) - float(_slow.tune["yaw"]) * cos(_phase - CHEST_LAG) * _slow_w * _run_w
	target[&"_hip_x"] = float(target.get(&"_hip_x", 0.0)) - _recoil * float(recoil["hip"]) - _recoil_strain * float(recoil["strain_hip"])  # 開火的後座把身體往後頂
	_apply_action(delta, input, target)
	_apply_melee_body(input, target)
	# 專屬動作可以要求更快追上關鍵姿勢（sharpness，NE-488：3 格的出招段才到得了出手姿勢）；依動作權重淡入淡出。
	var blend := 1.0 if _snap_action else 1.0 - exp(-lerpf(POSE_SHARPNESS, _action_sharpness, _action_w) * delta)
	for bone_name: StringName in target:
		if BODY_KEYS.has(bone_name):
			continue
		_angles[bone_name] = lerp_angle(_angles.get(bone_name, 0.0), target[bone_name], blend)
	_hip_offset = _hip_offset.lerp(Vector2(target.get(&"_hip_x", 0.0), target.get(&"_hip_y", 0.0)), blend)
	_turn_body(Vector2(target.get(&"_yaw_hip", 0.0), target.get(&"_yaw_chest", 0.0)), blend)

	_update_springs(delta, local_velocity + Vector2(_head_rush(delta, input) + input.buffeted.x, 0.0), input)
	_snap_action = false
	_update_torso_follow(delta)
	var floor_pose := input.on_floor and not input.dead and not input.dashing and not is_lying()
	var ground_idle := bool(_motion["grounding"]) or bool((_motion["idle"] as Dictionary)["pin_feet"]) or _action_plants  # 平常不固定腳的外觀，跪下時也要踩在地上
	# A braced guard uses the same planted targets when still and the normal stance/swing cycle when moving.
	var can_pin := floor_pose and ground_idle and (not input.crouching or _action_plants) and (_idle_on or _action_plants and not _gait_on) and (not input.staggered or reaction.planted()) \
			and (not input.blocking or bool(_motion["block"]["plant_feet"]))
	var gait_goal := 1.0 if _gait_on and floor_pose else 0.0
	# 動作自己寫了腿（倒地、爬起、跪下）：腳交給動作，動作接手多少，固定腳就放開多少
	var acts_legs := _steps_in and _action_w > 0.0 and not _action_plants and _action_pose.has(&"leg_front_upper")
	var pin_goal := 1.0 if can_pin and not acts_legs else 0.0
	var step := (STEP_IN_SPEED if _steps_in and not _gait_on and _stop_from > 0.0 else GAIT_BLEND_SPEED) * delta
	var next_pin := move_toward(_idle_pin_w, pin_goal, step)
	if acts_legs:
		next_pin = minf(next_pin, 1.0 - _action_w)
	_ground_shift = 0.0
	var takes_arms := _posed_once and not input.dead and not (_action_skip_ik and _action_w > 0.001) \
			and limb_of(ARM_CHAINS[0][0]) != null and limb_of(ARM_CHAINS[1][0]) != null
	_later = ARMS_LATER if takes_arms else 0
	# 等一下一定會用新的身體高度整副重擺（_place_feet）：先只算腿在哪裡，不寫骨頭（NE-581）
	_legs_only = _posed_once and floor_pose \
			and (move_toward(_gait_w, gait_goal, step) > 0.01 or ground_idle and next_pin > 0.01)
	if not _legs_only:
		_apply_body()
	_forward_kinematics()
	_feet_placed = false
	_post_pose(delta, input)
	_gait_w = move_toward(_gait_w, gait_goal, step)
	_idle_pin_w = next_pin
	_gait_amp_now = lerpf(_gait_amp_now, _gait_amp if _gait_on else 0.0, 1.0 - exp(-10.0 * delta))
	if floor_pose:
		if _gait_w > 0.01:
			_step_legs(input.stage_grounded or input.staggered or _hurt_left > 0.0)  # 被打退時步態正在淡入，身體壓低也不能把腳踩進地面
		elif ground_idle and not _feet_placed:  # 姿勢已經把腳放在地上（NPC 坐、蹲）時，不再用補償推翻它
			_plant_feet()
	_turn_out_back_foot()
	# 跪姿在步態與固定腳之後套用（NE-534）：從這一格腳的實際位置與身體高度依權重內插到跪姿，
	# 蹲著起步、停下時不會一格跳回步態算出的身體高度。
	_kneel(delta, input)
	if input.dead:
		_rest_corpse()
		_hang_over_ledge(delta, input)
	if not _dash_sole.is_empty():
		_support_floor_contact(delta, input)
	_stand_on_slope(delta, input)
	_show_low_parts()
	_later = 0
	_drape_hems()
	if not input.dead:
		_tuck_w = move_toward(_tuck_w, 1.0 if input.gun_tucked else 0.0, TUCK_SPEED * delta)
		_solve_arms(input, aim_angle)
		reaction.write_arms(self)
		_solve_melee_path(input)
		# 手臂 IK 與下襬之後重算一次，位置快取才是最終的姿勢
		if _posed_once:
			_chain_kinematics(_late_links)
		else:
			_forward_kinematics()
	else:
		_rig.weapon_root().visible = false


## 中招反應（NE-598）：身體、槍與腳步的內容都在 HitReaction，這裡只告訴它人在哪裡、讓它接手腳。
func _react(delta: float, input: RigInput) -> void:
	reaction.use_profile(input.hit_profile)
	if not reaction.has_profile():
		return
	if input.recoil > 0.0:
		reaction.free_hands()
	var here := _rig.global_position
	var travel := (here.x - _last_position.x) * input.facing / _rig.body_scale() if _last_position.is_finite() else 0.0
	if input.dead or absf(travel) > TELEPORT_DISTANCE:
		reaction.clear()
		return
	if _last_facing != 0 and input.facing != _last_facing:
		reaction.turn_around()
	if input.hurt:
		var was := reaction.planted()
		for i in LEG_CHAINS.size():
			var ankle: Vector2 = _global_pos.get(LEG_CHAINS[i][2], Vector2.ZERO)
			_ankles[i] = Vector2(ankle.x - _idle_foot_x[i], _ground_y - ankle.y)
		reaction.begin(input, _ankles, _ground_shift)
		if reaction.planted() and not was:  # 從現在的腳位接手，不經過步態的淡出
			_idle_pin_w = 1.0
			_gait_w = 0.0
	reaction.advance(delta + input.frozen, input, travel, input.frozen > 0.0)
	reaction.shake_plates(_rig, delta + input.frozen)
	if not input.staggered and absf(input.velocity.x) > input.run_speed * WALK_AWAY:
		reaction.walk_away(input)


## 站在斜坡上（BG-164）：身體照樣直立，兩隻腳各自踩到自己底下的地面（坡面，或坡兩端的平地）、腳掌貼著它，膝蓋跟著彎；
## 整個人放低一點，下坡那隻腳才踩得到。滑步和倒下整個人貼著斜面。離地與落地在幾格內漸變，不會一頓。
const SLOPE_FOLLOW := 16.0
const SLOPE_SAG := 7.0     ## 坡每斜 1（45 度）再放低幾個像素
const SOLE_HALF := 5.0     ## 腳掌半長：貼著前後兩點的連線
const SOLE_AHEAD := 2.5    ## 鞋底中間在腳踝前面多少像素：樓梯上看它落在哪一階
const TREAD_LIFT := 3.0    ## 樓梯上腳抬到這麼高（像素）就不管踏板，照斜線走；越接近踩下去越落在那一階上
var _slope_line := Vector4.ZERO
var _slope_tread := 0.0    ## 樓梯一階多寬；0＝平滑的斜面
var _slope_on := 0.0
var _slope_flat := 0.0     ## 0＝直立、1＝整個人貼著斜面
var _slope_drop := 0.0
var _slope_turn := 0.0

func _stand_on_slope(delta: float, input: RigInput) -> void:
	var here := input.on_floor and input.floor_line != Vector4.ZERO
	if here:
		_slope_line = input.floor_line
		_slope_tread = input.floor_tread
	_slope_on = lerpf(_slope_on, 1.0 if here else 0.0, 1.0 - exp(-SLOPE_FOLLOW * delta))
	if _slope_on < 0.01 and not here:
		_slope_on = 0.0
		_slope_flat = 0.0
		if _slope_drop == 0.0 and _slope_turn == 0.0:
			return
	_slope_flat = move_toward(_slope_flat, 1.0 if input.dead or input.dashing else 0.0, 8.0 * delta)
	var tilt := (RigInput.floor_drop(_slope_line, SOLE_HALF) - RigInput.floor_drop(_slope_line, -SOLE_HALF)) / (SOLE_HALF * 2.0) * _slope_on
	var middle := RigInput.floor_drop(_slope_line, 0.0) * _slope_on
	var sag := absf(tilt) * (SLOPE_SAG + (_slope_tread * 0.5 + SOLE_AHEAD if _slope_tread > 0.0 else 0.0)) * (1.0 - _slope_flat)   # 樓梯：踏板最多比斜線低半階
	var turn := atan(tilt) * _slope_flat
	_rig.position.y += middle + sag - _slope_drop
	_rig.rotation += turn - _slope_turn
	_slope_drop = middle + sag
	_slope_turn = turn
	var weight := _slope_on * (1.0 - _slope_flat)
	if weight < 0.01:
		return
	var size := _rig.body_scale()
	for chain: Array in LEG_CHAINS:
		var foot: StringName = chain[2]
		if not (_global_pos.has(chain[0]) and _rig.has_bone(chain[1]) and _global_pos.has(foot)):
			continue
		var ankle: Vector2 = _global_pos[foot]
		var at := ankle.x * size * input.facing
		var toe := (RigInput.floor_drop(_slope_line, at + SOLE_HALF) - RigInput.floor_drop(_slope_line, at - SOLE_HALF)) / (SOLE_HALF * 2.0)
		var drop := RigInput.floor_drop(_slope_line, at)
		if _slope_tread > 0.0:   # 樓梯：著地的腳平踩在那一階踏板上
			drop = lerpf(RigInput.tread_drop(_slope_line, _slope_tread, at + SOLE_AHEAD * input.facing), drop, clampf((_ground_y - ankle.y) * size / TREAD_LIFT, 0.0, 1.0))
			toe = 0.0
		reach_leg(chain[0], ankle + Vector2(0.0, (drop * weight - middle * (1.0 - _slope_flat) - sag) / size),
				float(_global_angle[foot]) + atan(toe) * input.facing * weight)
	_forward_kinematics()


## 這一格姿勢有沒有已經把腳放到地上（子類別的 _post_pose 設定）；為真時跳過「腳踩實地」的補償。
var _feet_placed := false


func _support_floor_contact(delta: float, input: RigInput) -> void:
	if not input.on_floor or input.dead:
		_foot_contact_left = 0.0
		_squat_support = 0.0
		return
	if input.crouching:
		_foot_contact_left = 0.0
	else:
		_foot_contact_left = FOOT_CONTACT_RECOVERY if input.dashing or input.landed > 0.0 else maxf(0.0, _foot_contact_left - delta)
	# During the kneel blend the ankles can stay above ground while the painted heels cross it.
	var blending_kneel := _kneel_w > 0.001 and _kneel_w < 1.0
	var grounded_gait := _gait_on and not input.stage_grounded
	var squat_target := 1.0 if input.crouching and not input.crouch_uses_kneel and not _gait_on else 0.0
	_squat_support = 0.0 if input.dashing else move_toward(_squat_support, squat_target, _kneel_speed() * delta)
	# A squat supports both soles; a kneel still needs its raised rear heel.
	var support := minf(_squat_support, 1.0 - _kneel_w)
	if _foot_contact_left == 0.0 and not blending_kneel and not grounded_gait and support == 0.0:
		return
	var corrected := false
	for chain: Array in LEG_CHAINS:
		var foot: StringName = chain[2]
		if not (_global_pos.has(chain[0]) and _rig.has_bone(chain[1]) and _global_pos.has(foot)):
			continue
		var original_angle: float = _global_angle[foot]
		var angle := lerp_angle(original_angle, 0.0, support) if support > 0.0 else original_angle
		var ankle: Vector2 = _global_pos[foot]
		var excess := ankle.y + _painted_sole_offset(angle) - _dash_floor
		if excess < 0.0:
			excess *= support
		if absf(excess) > 0.001 or angle != original_angle:
			# Keep the hip and muzzle on their authored path.
			ankle.y -= excess
			reach_leg(chain[0], ankle, angle)
			corrected = true
	if corrected:
		_forward_kinematics()


func _painted_sole_offset(angle: float) -> float:
	var down := Vector2(sin(angle), cos(angle))
	var bottom := -INF
	for point in _dash_sole:
		bottom = maxf(bottom, point.dot(down))
	return bottom


## Signed depth of the lowest painted sole. Rigs without a sole outline use their ankle reference.
func foot_floor_depth() -> float:
	return maxf(foot_contact_depth(&"foot_front"), foot_contact_depth(&"foot_back"))


## Signed depth for one foot so a lifted heel cannot pass on the opposite sole's contact.
func foot_contact_depth(foot: StringName) -> float:
	if not _global_pos.has(foot):
		return -INF
	if _dash_sole.is_empty():
		# 走路時腳跟會抬起來、腳尖還踩著：量鞋底最低的地方，不是腳踝
		return _global_pos[foot].y - _ground_y + _sole_drop(_global_angle[foot])
	return _global_pos[foot].y + _painted_sole_offset(_global_angle[foot]) - _dash_floor


## 姿勢算完後的貼地修正；NPC 子類別以自己的坐、蹲與站姿放腳。
func _post_pose(_delta: float, input: RigInput) -> void:
	if _crouch_feet.is_empty() or not bool(_motion["grounding"]) or not input.on_floor or input.crouching or input.dead or input.dashing:
		return
	# The base and gait must share a foot plane, including the first landing frame.
	var changed := false
	for chain in LEG_CHAINS:
		if _action_w > 0.0 and _action_pose.has(chain[2]):
			continue
		var bone := _rig.bone(chain[2])
		var angle := float(_global_angle.get(chain[2], 0.0))
		if bone != null and not is_zero_approx(angle):
			_angles[chain[2]] = float(_angles.get(chain[2], 0.0)) - angle
			bone.rotation -= angle
			changed = true
	if changed:
		_forward_kinematics()


# ---------------------------------------------------------------------------
# 1. 身體姿勢
# ---------------------------------------------------------------------------

func _body_pose(delta: float, input: RigInput, v: Vector2, aim_angle: float) -> Dictionary:
	var pose: Dictionary = {}
	var m := _motion
	var speed_ratio := clampf(absf(v.x) / maxf(1.0, input.run_speed), 0.0, 1.3)
	var idle: Dictionary = m["idle"]
	var move: Dictionary = m["move"]

	# Configured feet return through the same pose blend on every exit, including
	# death with stale crouch/action input. Authored action/death keys can still override.
	if not _crouch_feet.is_empty():
		pose[&"foot_front"] = float(_crouch_feet[0]) if input.crouching and not input.dead else 0.0
		pose[&"foot_back"] = float(_crouch_feet[1]) if input.crouching and not input.dead else 0.0

	if input.dead:
		_death_pose(pose, m["death"])
		return pose

	pose[&"hip"] = 0.0
	pose[&"_hip_y"] = 0.0
	if input.crouching:
		var crouch: Dictionary = m["crouch"]
		pose[&"hip"] = float(crouch["hip"])
		pose[&"_hip_y"] = float(crouch["hip_drop"])
		pose[&"chest"] = float(crouch["chest"])
		_set_legs_from(pose, crouch["legs"])
		var squat: Dictionary = crouch["squat"]
		if not input.crouch_uses_kneel and not squat.is_empty():
			# 雙腳蹲（空手、近戰）：上身往前壓在腳掌上方，骨盆再低一點，不是直挺挺地半蹲。
			pose[&"chest"] = _finite_or(squat.get("chest"), pose[&"chest"])
			pose[&"hip"] = _finite_or(squat.get("hip"), pose[&"hip"])
			pose[&"_hip_y"] = _finite_or(squat.get("hip_drop"), pose[&"_hip_y"])
			var squat_legs: Variant = squat.get("legs")
			if squat_legs is Array and (squat_legs as Array).size() >= 4:
				_set_legs_from(pose, squat_legs)
		var crouch_walk: Dictionary = crouch.get("walk", {})
		if input.crouch_walking and _has_grounded_gait() and not crouch_walk.is_empty():
			_crouch_walk(delta, pose, crouch_walk, v, speed_ratio)
		elif not crouch_walk.is_empty() and _gait_w > 0.0:
			# 蹲著停下：步態淡出的這幾格仍用等高參考（步幅跟著縮），身體高度不跳回由腳反推的高度。
			_gait_level = true
			_gait_level_w = 1.0
			_gait_bob = 0.0
		elif input.crouch_walking and _has_grounded_gait():
			# A short planted stride stays below the standing pose and avoids sliding the locked kneel.
			pose[&"_hip_y"] += 3.0
			var stride := maxf(8.0, float(move["stride"]) * 0.5)
			_phase += v.x * TAU / stride * delta
			_gait_on = true
			_gait_duty = 0.7
			_gait_amp = minf(stride * _gait_duty * 0.5, _leg_length * 0.75)
			_gait_lift = float(move["lift"]) * 0.5
			_gait_reach = clampf(float(move["reach"]), 0.7, 1.0)
			_gait_speed_ratio = speed_ratio
	elif input.dashing:
		var dash: Dictionary = m["dash"]["forward" if signf(v.x) >= 0.0 else "back"]
		pose[&"chest"] = float(dash["chest"])
		pose[&"_hip_y"] = float((m["dash"] as Dictionary)["hip_drop"])
		_set_legs_from(pose, dash["legs"])
	elif not input.on_floor:
		_air_pose(pose, m["air"], v.y)
	elif speed_ratio > _walk_threshold(float(move["threshold"])) and not input.melee_stance and not reaction.planted():  # 出招時被前衝帶著走不算走路（NE-488：腳由踏步決定）
		var swing := float(move["swing"]) * minf(speed_ratio, 1.0)
		var grounded := _has_grounded_gait()
		var stride := maxf(8.0, float(move["stride"]))
		var stride_exp := float(move["stride_exp"])
		if stride_exp > 0.0:
			stride *= clampf(pow(minf(speed_ratio, 1.0), stride_exp), float(move["stride_floor"]), 1.0)
		if _slow != null:
			var span: Array = move["walk_blend"]
			var too_fast := smoothstep(1.0, 1.25, absf(v.x) / (float(_slow.tune["max_speed"]) * _leg_length))  # 腿走不了這麼快就一定是跑
			_back_w = move_toward(_back_w, 1.0 if v.x < 0.0 else 0.0, SLOW_BLEND_SPEED * delta)
			_slow.back = _back_w
			_slow_w = move_toward(_slow_w, 1.0 if v.x < 0.0 else 1.0 - maxf(too_fast, smoothstep(float(span[0]), float(span[1]), speed_ratio)), SLOW_BLEND_SPEED * delta)
			stride = lerpf(stride, _slow.stride(v.x, _leg_length) * SLOW_STRIDE, _slow_w)
		var most_steps := MAX_BACK_STEPS if v.x < 0.0 and _slow != null else lerpf(MAX_WALK_STEPS, MAX_RUN_STEPS, smoothstep(0.55, 0.95, speed_ratio))
		stride = _fit_stride(maxf(stride, 2.0 * absf(v.x) / most_steps), v.x)
		_slow_stride = stride
		_phase += v.x * TAU / stride * delta
		if grounded:
			# 落腳：腳踩在地上時隨身體往後移（不滑），再抬起前擺；步伐幅度由資料的 stride 與踩地比例算出。
			_gait_on = true
			# 資料 move.flight_from／flight_full 可以讓騰空提早開始與提早到位（NE-481：凜的小跑段不再用走路的踩地比例把骨盆壓低）；預設等於 FLIGHT_FROM／FLIGHT_FULL。
			var flight_full := clampf(float(move["flight_full"]), 0.1, FLIGHT_FULL)
			var flight := smoothstep(minf(float(move["flight_from"]), flight_full - 0.05), flight_full, speed_ratio)
			_gait_duty = clampf(lerpf(maxf(WALK_DUTY, float(move["duty"])), float(move["duty"]), flight), 0.25, 0.8)
			_gait_duty = lerpf(_gait_duty, float(SLOW_TUNE["duty"]), _slow_w)
			var travel := lerpf(lerpf(STANCE_TRAVEL.x, STANCE_TRAVEL.y, smoothstep(0.4, 0.6, speed_ratio)), STANCE_TRAVEL.z, _slow_w)
			travel = lerpf(travel, BACK_TRAVEL, _back_w)
			_gait_duty = _fit_duty(maxf(0.25, minf(_gait_duty, travel * _leg_length / stride)), v.x)
			if _slow_w > 0.0:
				_slow.duty = _gait_duty
				_slow.tune["duty"] = _gait_duty  # 兩種步態同一格著地、同一格離地，混在一起腳才不滑
			_gait_amp = minf(stride * _gait_duty * 0.5, _leg_length * 0.75)
			_gait_lift = float(move["lift"]) * (0.5 + 0.5 * minf(speed_ratio, 1.0)) * clampf(stride / float(move["stride"]), 1.0, 1.5)  # 步子被放大時腳也抬高一點，才不會貼地掃過去
			_gait_reach = clampf(float(move["reach"]), 0.7, 1.0)
			_gait_speed_ratio = speed_ratio
			_cycle = fposmod(_phase / TAU, 1.0)
			_gait_floor = GaitShape.body_sag(_cycle, _gait_duty, float(move["bounce"]), float(move["rise"]) * flight)
			_gait_level = float(move["level"]) > 0.0
			var level_from := float(move["level_from"])
			_gait_level_w = smoothstep(level_from, level_from + LEVEL_BLEND, speed_ratio) if level_from > 0.0 else 1.0
			if _gait_level:
				var slow := lerpf(float(move["bob_slow"]), 1.0, minf(speed_ratio, 1.0))
				var bob := GaitShape.body_sag(_cycle, _gait_duty, float(move["bounce"]) * slow, float(move["rise"]) * flight * slow)
				_gait_bob = 0.0 if is_nan(bob) else bob
			var forward := maxf(0.0, signf(v.x))  # 倒退時上身直著，不往後仰
			pose[&"chest"] = float(move["chest_lean"]) * speed_ratio * forward
			pose[&"hip"] = float(move["hip_tilt"]) * minf(speed_ratio, 1.0) * forward
			pose[&"_hip_y"] = 0.0
		else:
			var front := sin(_phase)
			var back := sin(_phase + PI)
			var base := float(move["knee_base"])
			var bend := float(move["knee_bend"])
			pose[&"leg_front_upper"] = -front * swing
			pose[&"leg_front_lower"] = base + maxf(0.0, cos(_phase)) * bend * swing
			pose[&"leg_back_upper"] = -back * swing
			pose[&"leg_back_lower"] = base + maxf(0.0, cos(_phase + PI)) * bend * swing
			pose[&"_hip_y"] = -absf(sin(_phase)) * float(move["hip_bounce"]) * swing
			pose[&"chest"] = float(move["chest_lean"]) * speed_ratio * signf(v.x)
	else:
		# 待機：微微呼吸、重心落在後腳（呼吸的快慢與幅度、站姿都是這個角色自己的）。
		var breath := sin(_time * float(idle["breath_speed"]))
		pose[&"chest"] = float(idle["chest"]) + breath * float(idle["breath_amp"])
		pose[&"_hip_y"] = breath * float(idle["hip_bob"])
		pose[&"_hip_x"] = sin(_time * float(idle["sway_speed"])) * float(idle["sway"])  # 重心左右微移
		pose[&"chest"] = float(pose[&"chest"]) + sin(_time * float(idle["sway_speed"]) + 0.6) * float(idle["counter"])  # 重心移動時胸反向補償
		_set_legs_from(pose, idle["legs"])
		_blend_land_legs(pose)
		_idle_on = bool(idle["pin_feet"]) or reaction.planted()

	pose[&"chest"] = float(pose.get(&"chest", 0.0)) + _lean  # 慣性：加速前傾、煞車後仰
	if input.on_floor:
		pose[&"chest"] = float(pose[&"chest"]) + _land_x * float((m["land"] as Dictionary)["chest"])  # 落地吸收：身體前傾
	var block: Dictionary = m["block"]
	var hurt: Dictionary = m["hurt"]
	if input.forearm_brace and input.shield_forward:
		var weight := smoothstep(0.0, 1.0, input.shield_pose_weight)
		pose[&"chest"] += (float(block["chest"]) + _absorb_reaction.z * input.shield_absorption) * weight
		if input.on_floor:
			pose[&"_hip_y"] += maxf(0.0, _absorb_reaction.y) * input.shield_absorption * weight * 0.5
			if not input.crouching:
				# 舉盾時壓低重心：腳踩在原地，骨盆下降讓膝蓋跟著彎（走動時步態自己處理腿，所以只在站定時加）。
				pose[&"_hip_y"] += _brace_hip_drop * weight * (1.0 - _run_w)
	if input.blocking:
		if not input.forearm_brace:
			pose[&"chest"] += float(block["chest"])
		if input.on_floor and not input.crouching and not bool(block["plant_feet"]):
			_set_legs_from(pose, block["legs"])
	if reaction.has_profile():
		pass  # 疊在骨頭上（_apply_body），不經過姿勢的平滑
	elif input.staggered:
		# 由上往下劈中的人往前折下去，其他的往後仰。
		pose[&"chest"] = float(hurt["stagger_chest"]) * (1.0 - 2.0 * maxf(0.0, _hurt_swing))
	if _hurt_left > 0.0 and not reaction.has_profile():
		var amount := _hurt_amount()
		var kick := float(hurt["kick"]) * _hurt_scale * _hurt_dir * amount
		var down := maxf(0.0, _hurt_swing)
		var bend := lerpf(-kick, absf(kick), down) * (1.0 + 0.35 * maxf(0.0, -_hurt_swing))
		pose[&"chest"] = float(pose.get(&"chest", 0.0)) + bend
		pose[&"head"] = float(pose.get(&"head", 0.0)) + bend * HURT_HEAD_RATIO
		pose[&"_hip_x"] = float(pose.get(&"_hip_x", 0.0)) - kick * HURT_HIP_PUSH
		pose[&"_hip_y"] = float(pose.get(&"_hip_y", 0.0)) + HURT_SINK * _hurt_scale * down * amount
	# 上半身跟著準星微轉，頭看向準星。
	var look: Dictionary = m["look"]
	pose[&"chest"] = float(pose.get(&"chest", 0.0)) + aim_angle * float(look["chest"]) - _recoil * float((_motion["recoil"] as Dictionary)["chest"]) \
			- _recoil_strain * float((_motion["recoil"] as Dictionary)["strain_chest"])
	pose[&"neck"] = aim_angle * float(look["neck"])
	pose[&"head"] = clampf(aim_angle * float(look["head"]), float(look["head_min"]), float(look["head_max"]))
	if input.forearm_brace and input.shield_forward and _brace_head != 0.0:
		# 舉盾時收下巴，視線從前臂上緣看出去。
		pose[&"head"] = float(pose[&"head"]) + _brace_head * smoothstep(0.0, 1.0, input.shield_pose_weight)
	if readiness.has_profile() and input.on_floor and not input.dashing and not input.staggered:
		pose[&"chest"] = float(pose[&"chest"]) + readiness.chest()
		pose[&"head"] = float(pose[&"head"]) + readiness.head()
		if not input.crouching:
			pose[&"_hip_y"] += readiness.hip_drop() * (1.0 - _run_w)  # 走動時步態自己決定身體高度
	if input.buffeted.y > 0.0:
		for key: StringName in FLINCH:
			pose[key] = float(pose.get(key, 0.0)) + float(FLINCH[key]) * input.buffeted.y
	return pose


## 低姿前進（NE-534，動作資料 crouch.walk）：膝蓋彎著、重心壓低但不坐到腳跟、上身略前傾、小步、腳掌貼地。
## 身體高度＝等高參考（腿剛好搆得到步幅的高度）＋由步態相位算出的小起伏（每步一次，最高在支撐腳經過身體下方），
## 不由腳的 IK 反推（反推會讓骨盆每步一頓一頓）。欄位：hip_drop 骨盆比站姿低幾像素、chest 上身前傾、stride 步長、
## duty 踩地比例、lift 抬腳高度、bob 起伏（像素）、reach 腿最長伸到腿長的幾成（沒寫就用 move.reach）。沒寫 walk 的角色照舊。
func _crouch_walk(delta: float, pose: Dictionary, walk: Dictionary, v: Vector2, speed_ratio: float) -> void:
	pose[&"_hip_y"] = _finite_or(walk.get("hip_drop"), pose[&"_hip_y"])
	pose[&"chest"] = _finite_or(walk.get("chest"), pose[&"chest"])
	var authored := maxf(8.0, _finite_or(walk.get("stride"), 40.0))
	var stride := maxf(authored, 2.0 * absf(v.x) / MAX_WALK_STEPS)
	_phase += v.x * TAU / stride * delta
	_gait_on = true
	_gait_duty = clampf(_finite_or(walk.get("duty"), 0.6), 0.3, 0.8)
	_gait_duty = maxf(minf(0.45, _gait_duty), _gait_duty * authored / stride)  # 步子加大時踩地短一點，兩腳不會拉太開把骨盆拖低，停下時才不會往上彈
	_gait_amp = minf(stride * _gait_duty * 0.5, _leg_length * 0.75)
	_gait_lift = maxf(0.0, _finite_or(walk.get("lift"), 2.0)) * minf(1.5, stride / authored)
	_gait_reach = clampf(_finite_or(walk.get("reach"), float((_motion["move"] as Dictionary)["reach"])), 0.7, 1.0)
	_gait_speed_ratio = speed_ratio
	_cycle = fposmod(_phase / TAU, 1.0)
	_gait_level = true
	_gait_level_w = 1.0
	# 每步一個起伏（兩步一個週期）：支撐腳經過身體下方時最高，雙腳著地時最低。
	_gait_bob = maxf(0.0, _finite_or(walk.get("bob"), 0.0)) * 0.5 * (1.0 - cos(TAU * 2.0 * (_cycle - _gait_duty * 0.5)))


## 死亡姿勢（每個角色自己的死法）：fold＝先把腿折起來的程度（0＝直接倒，1＝先跪下／癱坐），rotation＝身體倒下的角度（負＝向後、正＝向前），
## ease＝倒下的節奏（out_cubic 先快後慢、linear、in_cubic 先慢後快）。
func _death_pose(pose: Dictionary, d: Dictionary) -> void:
	var keyed := _death_keys()
	if not keyed.is_empty():
		_death_keyed_pose(pose, keyed)
		return
	var rotation := float(d["rotation"])
	# 從背後中彈：向後倒的角色改成向前撲（腿不先折起來），其他倒法不變。
	var flipped := _death_dir < 0.0 and rotation < 0.0
	var side := -1.0 if flipped else 1.0
	var duration := float(d["duration"]) * lerpf(1.0, DEATH_FORCE_TIME, _death_force)
	rotation = clampf(rotation * lerpf(1.0, DEATH_FORCE_ROTATION, _death_force), -DEATH_MAX_ROTATION, DEATH_MAX_ROTATION)
	var t := clampf(_death_time / maxf(0.05, duration), 0.0, 1.0)
	var fold := 0.0 if flipped else float(d["fold"])
	var fold_t := 1.0 if fold <= 0.0 else clampf(t / 0.45, 0.0, 1.0)
	var fall_t := t if fold <= 0.0 else clampf((t - 0.3) / 0.7, 0.0, 1.0)
	var eased := _ease(fall_t, str(d["ease"]))
	var legs: Array = d["legs"]
	var folded: Array = d["fold_legs"]
	pose[&"hip"] = rotation * side
	pose[&"_hip_y"] = float(d["drop"]) * (eased if fold <= 0.0 else lerpf(fold_t * 0.45, 1.0, eased))
	pose[&"_hip_x"] = float(d["hip_x"]) * eased * side
	pose[&"chest"] = float(d["chest"]) * eased * side
	pose[&"neck"] = 0.1
	pose[&"head"] = float(d["head"]) * eased * side
	# 手臂無力地順著身體放下（躺平時貼著身體、癱坐時垂在身前），前手比後手多彎一點；不撐著地面。
	# 癱坐（腿一直折著）時手臂垂向地面，躺下時貼著身體。
	var droop := 0.0
	if fold > 0.9 and float(d["fold_keep"]) > 0.9:
		droop = clampf(-(float(pose[&"hip"]) + float(pose[&"chest"])) * 0.8, -2.2, 2.2)
	pose[&"arm_front_upper"] = droop + 0.18
	pose[&"arm_front_lower"] = -0.3
	pose[&"arm_back_upper"] = droop + 0.05
	pose[&"arm_back_lower"] = -0.15
	pose[&"hand_front"] = HAND_FOLLOWS_FOREARM
	pose[&"hand_back"] = HAND_FOLLOWS_FOREARM
	for i in 4:
		var bone: StringName = [&"leg_front_upper", &"leg_front_lower", &"leg_back_upper", &"leg_back_lower"][i]
		pose[bone] = lerpf(float(legs[i]), float(folded[i]), fold * fold_t * (1.0 - eased * (1.0 - float(d["fold_keep"]))))


## air_limit 是首次碰地前可播放的進度上限，其後接原倒地關鍵格。
func _advance_death(delta: float, input: RigInput) -> void:
	if not input.dead:
		_death_time = 0.0
		_drape = null
		return
	if _death_time == 0.0:
		_death_dir = input.death_dir
		_death_force = input.death_force
		_death_cause = input.death_cause
		_death_air_limit = INF
		_death_touched_ground = false
		var keys := _death_keys()
		if keys.has("air_limit"):
			var cap: Variant = keys["air_limit"]
			if (cap is float or cap is int) and float(cap) > 0.0 and float(cap) < 1.0:
				_death_air_limit = _death_duration() * float(cap)
			else:
				RigLibrary.report_once("motion.death.air_limit:" + _rig.skin_id,
					"[HumanoidAnimator] %s: death.keys air_limit must be between 0 and 1; using the original fall timing." % (MOTION_PATH % _rig.skin_id))
	# The landing keys continue once the body has touched actual support.
	_death_touched_ground = _death_touched_ground or input.on_floor
	if _death_touched_ground:
		_death_time += delta
	else:
		_death_time = minf(_death_time + delta, _death_air_limit)


## 分段倒地（動作資料 death.keys 有內容時使用）：正面中彈用 supine（向後仰躺、臉朝上），背後中彈用 prone（向前俯臥、臉朝下）。
## 每一種是一串關鍵姿勢：{"duration": 秒, "frames": [{"t": 0~1, "hip_y": 骨盆下沉, "hip_x": 骨盆前後移, "bones": {骨頭: 角度}}, ...]}，
## 依序是失衡、重心下降、軀幹落地、四肢跟隨、停止；相鄰兩格之間平滑內插，某一格沒寫的骨頭沿用它上一次出現的角度。
## 力道大的一擊倒得比較快（和舊的倒法同一個倍率）。沒有這份資料的角色維持原本的倒法。
## 寫成 {"set": 名稱} 就用 DEATH_SETS 裡共用的那一套，秒數沒寫時用角色自己的 death.duration；再寫 "heavy": 名稱，被重擊打倒時就換成那一套。
## 用共用倒法的人打腿、打頭、從上面、從下面打倒時改用 DEATH_SETS 的 causes（NE-610）；被重擊打飛時不看打中哪裡，只看角度。
func _death_keys() -> Dictionary:
	var keys: Variant = (_motion["death"] as Dictionary).get("keys", {})
	if typeof(keys) != TYPE_DICTIONARY:
		return {}
	if (keys as Dictionary).has("set"):
		var id := str((keys as Dictionary)["set"])
		if _death_force >= DEATH_HEAVY_FORCE:
			id = str((keys as Dictionary).get("heavy", id))
		var shared: Variant = (RigLibrary.load_json(DEATH_SETS).get("sets", {}) as Dictionary).get(id)
		if not shared is Dictionary:
			RigLibrary.report_once("death_set:" + id, "[HumanoidAnimator] %s: death.keys.set「%s」不在 %s，改用原本的倒法。" % [MOTION_PATH % _rig.skin_id, id, DEATH_SETS])
			return {}
		keys = shared
		var heavy := _death_force >= DEATH_HEAVY_FORCE and _death_cause in [&"leg", &"head"]
		var special: Variant = (RigLibrary.load_json(DEATH_SETS).get("causes", {}) as Dictionary).get(String(_death_cause))
		if special is Dictionary and not heavy:
			keys = special
	var chosen: Variant = (keys as Dictionary).get("prone" if _death_dir < 0.0 else "supine", {})
	if typeof(chosen) != TYPE_DICTIONARY or typeof((chosen as Dictionary).get("frames")) != TYPE_ARRAY or ((chosen as Dictionary)["frames"] as Array).size() < 2:
		return {}
	return chosen


## 倒地從開始到躺定（含落地那一下小彈）要多久（秒）；屍體溶解與淡出等這段時間過了才開始（EnemyVfx、Enemy）。
func fall_time() -> float:
	return _death_duration() + (DEATH_BOUNCE_TIME if _death_is_shared() else 0.0)


## 這次倒地從開始到躺定要多久（秒）。
func _death_duration() -> float:
	var keyed := _death_keys()
	var base := float(keyed.get("duration", _motion["death"]["duration"]))
	if _death_is_shared():
		base *= 1.0 + DEATH_VARY_TIME * sin(_death_seed)
	return base * lerpf(1.0, DEATH_FORCE_TIME, _death_force)


## 用的是共用倒法（不是角色自己寫的關鍵格）。
func _death_is_shared() -> bool:
	var keys: Variant = (_motion["death"] as Dictionary).get("keys", {})
	return keys is Dictionary and (keys as Dictionary).has("set")


func _death_keyed_pose(pose: Dictionary, keyed: Dictionary) -> void:
	var frames: Array = keyed["frames"]
	var t := clampf(_death_time / maxf(0.05, _death_duration()), 0.0, 1.0)
	var next := 1
	while next < frames.size() - 1 and float((frames[next] as Dictionary).get("t", 1.0)) < t:
		next += 1
	var from: Dictionary = frames[next - 1]
	var to: Dictionary = frames[next]
	var t0 := float(from.get("t", 0.0))
	var span := maxf(0.0001, float(to.get("t", 1.0)) - t0)
	var w := smoothstep(0.0, 1.0, clampf((t - t0) / span, 0.0, 1.0))
	pose[&"_hip_y"] = lerpf(float(from.get("hip_y", 0.0)), float(to.get("hip_y", 0.0)), w)
	pose[&"_hip_x"] = lerpf(float(from.get("hip_x", 0.0)), float(to.get("hip_x", 0.0)), w)
	for bone_name in _rig.bone_order():
		var key := String(bone_name)
		var a := _death_key_angle(frames, next - 1, key)
		var b := _death_key_angle(frames, next, key)
		if is_nan(a) and is_nan(b):
			continue
		var rest := HAND_FOLLOWS_FOREARM if bone_name in [&"hand_front", &"hand_back"] else 0.0
		pose[bone_name] = lerp_angle(rest if is_nan(a) else a, rest if is_nan(b) else b, w)
	if _death_is_shared():
		var salt := 1.0
		for bone_name: StringName in DEATH_VARY_LIMBS:
			salt += 1.7
			if pose.has(bone_name):
				pose[bone_name] = float(pose[bone_name]) + float(DEATH_VARY_LIMBS[bone_name]) * sin(_death_seed * 3.0 + salt) * smoothstep(0.0, 0.5, t)


## 某根骨頭在第 index 格（或更早的格）最後一次寫下的角度；從來沒寫過就回傳 NAN。
func _death_key_angle(frames: Array, index: int, key: String) -> float:
	for i in range(index, -1, -1):
		var bones: Variant = (frames[i] as Dictionary).get("bones", {})
		if typeof(bones) == TYPE_DICTIONARY and (bones as Dictionary).has(key):
			return float((bones as Dictionary)[key])
	return NAN


static func _ease(t: float, kind: String) -> float:
	match kind:
		"linear":
			return t
		"in_cubic":
			return t * t * t
	return 1.0 - pow(1.0 - t, 3.0)


func _set_legs_from(pose: Dictionary, legs: Variant) -> void:
	var values: Array = legs
	_set_legs(pose, float(values[0]), float(values[1]), float(values[2]), float(values[3]))


func _set_legs(pose: Dictionary, front_upper: float, front_lower: float, back_upper: float, back_lower: float) -> void:
	pose[&"leg_front_upper"] = front_upper
	pose[&"leg_front_lower"] = front_lower
	pose[&"leg_back_upper"] = back_upper
	pose[&"leg_back_lower"] = back_lower


# ---------------------------------------------------------------------------
# 2. 套用與正向運動學
# ---------------------------------------------------------------------------

## 跑步的落腳：兩隻腳各有一個踩地／前擺的循環，踩地時腳底貼地並隨身體往後移動，前擺時抬起畫弧；
## 身體高度由腿能不能夠到地面決定（腿張最開時最低），兩段骨頭用 IK 夠到腳的位置，膝蓋朝前彎。
## 動作資料有 bounce／rise 時，身體高度另外依步伐起伏（踩地中段壓低、騰空時升高），腳掌依相位滾動（GaitShape）。
func _step_legs(stage_grounded: bool) -> void:
	var offsets: Array[Vector2] = []
	var angles: Array[float] = []
	# 身體高度用原本的低弧線算（NE-535 的擺動腳路徑只改腳畫在哪，不改骨盆高度，跑步的起伏與懸空不變）
	var low: Array[Vector2] = [Vector2.INF, Vector2.INF]
	var foot: Dictionary = _motion["foot"]
	var move_data: Dictionary = _motion["move"]
	# 慢步減少鞋底滾動，避免過場放大後看見靴尖插進地面。
	var stage_roll := lerpf(0.25, 1.0, smoothstep(0.25, 0.55, _gait_speed_ratio)) if stage_grounded else 1.0
	var reach_on := float(move_data["land_reach"]) * _run_w  # 往前跨的腳一路伸到著地，不在空中停著（NE-704）；蹲著走不用
	_cycle = fposmod(_phase / TAU, 1.0)
	for i in LEG_CHAINS.size():
		var p := fposmod(_cycle + (0.0 if i == 0 else 0.5), 1.0)
		var stance := p < _gait_duty
		if _gait_on and _stance_known and stance and not _was_stance[i]:
			_footfalls = mini(_footfalls + 1, MAX_PENDING_FOOTFALLS)
		_was_stance[i] = stance
		var x := 0.0
		var lift := 0.0
		if p < _gait_duty:
			x = _gait_amp_now * (1.0 - 2.0 * p / _gait_duty)
		else:
			var t := (p - _gait_duty) / (1.0 - _gait_duty)
			x = _gait_amp_now * (-1.0 + 2.0 * (smoothstep(0.0, 1.0, t) - reach_on * t * t * (1.0 - t)))
			lift = _gait_lift * sin(PI * t)
			# 跑步的擺動腳（NE-535，move.swing_keys）隨速度從原本的低弧線連續混過去（沒有門檻跳變）。
			low[i] = Vector2(x, lift)
			var keyed_w := smoothstep(0.7, 0.95, _gait_speed_ratio) * smoothstep(0.0, 1.0, _gait_w) * float(not _swing_t.is_empty())
			if keyed_w > 0.0:
				x = lerpf(x, _gait_amp_now * KeyCurve.sample(_swing_t, _swing_x, _swing_stops, t), keyed_w)
				lift = lerpf(lift, maxf(lift, _leg_length * KeyCurve.sample(_swing_t, _swing_lift, _swing_stops, t)), keyed_w)
		offsets.append(Vector2(x, lift))
		var foot_abs := GaitShape.foot_angle(p, _gait_duty, minf(1.0, lift / maxf(0.1, _gait_lift)), foot) * stage_roll
		if p >= _gait_duty and not _swing_t.is_empty():
			# 腳跟往後踢起時腳掌跟著小腿往後下方指（腳尖朝下），不是小腿平放、靴子還站著（NE-535）。
			var kick_toe := SWING_TOE_DOWN * clampf(lift / maxf(0.1, _leg_length * 0.45), 0.0, 1.0) * smoothstep(0.7, 0.95, _gait_speed_ratio) * smoothstep(0.0, 1.0, _gait_w)
			foot_abs = maxf(foot_abs, kick_toe)
		angles.append(foot_abs)
		if _slow_w > 0.0:
			var step := _slow.foot(p, _slow_stride, _leg_length, -_ground_y)
			low[i] = (low[i] if low[i].is_finite() else offsets[i]).lerp(Vector2(step.x, step.y), _slow_w)
			offsets[i] = offsets[i].lerp(Vector2(step.x, step.y), _slow_w)
			angles[i] = lerpf(foot_abs, step.z, _slow_w)
	_stance_known = _gait_on
	var floor_sag := GAIT_MIN_SAG if is_nan(_gait_floor) else _gait_floor
	if _gait_level:
		# 等高：固定在腿剛好夠得到最大步幅的高度（膝蓋彎曲吸收），再加上資料指定的小幅起伏。
		var reach := _leg_length * _gait_reach
		var level_sag := maxf(GAIT_MIN_SAG, _leg_length - sqrt(maxf(0.0, reach * reach - _gait_amp_now * _gait_amp_now))) + _gait_bob
		floor_sag = lerpf(floor_sag, level_sag, _gait_level_w)
	if _slow_w > 0.0:
		floor_sag = lerpf(floor_sag, _slow.sag(_cycle, _slow_stride, _leg_length, -_ground_y), _slow_w)
	# Idle pinning and gait are two grounded targets, not a fade through unplanted rest legs.
	# Blend their foot positions before solving IK, so the floor stays the same throughout.
	# Without idle pinning (air/blocked/authored poses), preserve the original gait fade.
	var planted := minf(1.0, _gait_w + _idle_pin_w)
	var gait := smoothstep(0.0, 1.0, _gait_w / maxf(0.001, _gait_w + _idle_pin_w))
	var reach := lerpf(_gait_reach, float(_slow.tune["reach"]), _slow_w) if _slow_w > 0.0 else _gait_reach
	var stepping := false
	if _idle_pin_w > 0.0:
		stepping = not _gait_on and _stop_from > 0.0
		if stepping:
			_step_to_stance(offsets, angles, _gait_w / (_gait_w + _idle_pin_w))
		else:
			for i in LEG_CHAINS.size():
				var idle := _idle_foot(i)
				offsets[i] = Vector2(lerpf(idle.x + reaction.foot_x(i), offsets[i].x, gait), lerpf(idle.y, offsets[i].y, gait))
				angles[i] *= gait
		reach = lerpf(float((_motion["idle"] as Dictionary)["pin_reach"]), reach, gait)
		floor_sag *= gait
	if _steps_in:
		_remember_stop(offsets, angles, stepping)
	if not _gait_on:
		floor_sag += _land_airborne_feet(offsets, angles) * planted * planted * planted  # 腿漸漸交還給站姿，落下的量要收得更快，鞋底才不會陷進地面
	# 只在移動時落腳的角色，起停時骨盆也要一起淡入淡出，鞋底才不會短暫陷入地面。
	var blend_shift := not bool(_motion["grounding"])
	var drop_offsets: Array[Vector2] = []
	for i in offsets.size():
		drop_offsets.append(low[i] if low[i].is_finite() else offsets[i])
	if _idle_pin_w > 0.0:
		drop_offsets = offsets
	if stepping:  # 抬腳的那一下不算進身體高度，腳放下時骨盆才不會一格掉下去
		drop_offsets = _step_ground
	_place_feet(offsets, angles, planted, floor_sag, reach, blend_shift, _land_sag(), drop_offsets)
	if _gait_on:
		_stop_shift = _ground_shift
	if stage_grounded or not _crouch_feet.is_empty():
		# Both ends of this blend use the same ground: the base pose is planted,
		# while the gait keeps its authored airborne clearance. Angle blending
		# can move the final ankles away from either endpoint; correct only the
		# visual hip translation, preserving the solved leg angles and actor position.
		_settle(_ground_y - minf(offsets[0].y, offsets[1].y) * planted)


## 停步時腳從哪裡開始收（NE-627）：兩腳的位置、腳掌角度，以及那一刻步態的比重（0＝沒有在記）。
var _stop_feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _stop_angles := PackedFloat32Array([0.0, 0.0])
var _stop_from := 0.0
var _stop_shift := 0.0  ## 走路最後一格的身體高度
var _step_lead := 0.0  ## 先踏的那隻腳走了幾成
var _step_goal: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  ## 兩腳最後要踩的位置
var _step_ground: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  ## 收腳途中不含抬腳的腳位
var _stop_first := 0
var _was_stopping := false
## 收腳收到一半又起步：畫面上的腳與步態差多少，隨步態淡入還掉，腳才不會一格跳過去。
var _stop_debt: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _stop_debt_from := 1.0


## 停下來時一隻腳先踏到站姿、另一隻再踏，踩著的那隻不動；兩隻一起內插會貼著地面滑過去。left＝步態還剩幾成。
func _step_to_stance(offsets: Array[Vector2], angles: Array[float], left: float) -> void:
	var done := clampf(1.0 - left / _stop_from, 0.0, 1.0)
	_step_lead = smoothstep(0.0, 1.0, minf(1.0, done * 2.0))
	for i in LEG_CHAINS.size():
		var idle := _idle_foot(i)
		var to := Vector2(idle.x + reaction.foot_x(i), idle.y)
		var t := clampf(done * 2.0 - (0.0 if i == _stop_first else 1.0), 0.0, 1.0)
		var w := smoothstep(0.0, 1.0, t)
		offsets[i] = _stop_feet[i].lerp(to, w)
		_step_ground[i] = offsets[i]
		_step_goal[i] = to
		offsets[i].y += sin(t * PI) * minf(STEP_IN_LIFT, absf(to.x - _stop_feet[i].x) * 0.25)
		angles[i] = _stop_angles[i] * (1.0 - w)


func _remember_stop(offsets: Array[Vector2], angles: Array[float], stepping: bool) -> void:
	if not _gait_on:
		_was_stopping = stepping
		if stepping:
			_stop_debt = offsets.duplicate()  # 這一格畫在哪裡，下一格又起步時要用
		return
	if _was_stopping:
		for i in offsets.size():
			_stop_debt[i] -= offsets[i]
		_stop_debt_from = maxf(0.01, 1.0 - _gait_w)
		_was_stopping = false
	elif _stop_from <= 0.0:
		_stop_debt.fill(Vector2.ZERO)
	var owed := clampf((1.0 - _gait_w) / _stop_debt_from, 0.0, 1.0)
	for i in offsets.size():
		offsets[i] += _stop_debt[i] * owed
		_stop_feet[i] = offsets[i]
		_stop_angles[i] = angles[i]
	if owed == 0.0:
		_stop_debt.fill(Vector2.ZERO)
	_stop_from = maxf(0.01, _gait_w / maxf(0.001, _gait_w + _idle_pin_w))
	_stop_first = 0 if offsets[0].y > offsets[1].y else 1  # 正抬著的那隻先落


## 腿的角度混合之後，把整個人上下平移到最低的腳剛好在 reference 的高度。
func _settle(reference: float) -> void:
	var shift := clampf(_ground_shift + reference - _lowest_foot_y(), -GROUND_MAX_SHIFT, GROUND_MAX_SHIFT)
	var change := shift - _ground_shift
	if is_zero_approx(change):
		return
	_ground_shift = shift
	_rig.bone(&"hip").position.y += change
	_forward_kinematics()


## 騰空那一刻停下：比較低的那隻鞋底馬上踩到地，不會懸著慢慢落下。
## 回傳要落下多少；骨盆跟著降一樣多，整個人一起落地，膝蓋才不會一格內伸直。
func _land_airborne_feet(offsets: Array[Vector2], angles: Array[float]) -> float:
	var gap := INF
	for i in offsets.size():
		gap = minf(gap, offsets[i].y - _sole_drop(angles[i]))
	gap = maxf(0.0, gap)
	for i in offsets.size():
		offsets[i].y -= gap
	return gap


## 腳掌轉了 angle 時鞋底最低處比放平時低多少；沒有走路步態的時候當成平的。
func _sole_drop(angle: float) -> float:
	return _slow.sole_drop(angle, _leg_length, -_ground_y) if _slow != null and _slow_w > 0.0 else 0.0


## 待機時第 i 隻腳相對髖關節的目標（x 前後、y 抬高）；收窄站距時一隻腳先踏、另一隻再踏。
func _idle_foot(i: int) -> Vector2:
	var x := _idle_foot_x[i]
	var lift := 0.0
	if _close_t > 0.0:
		var t := clampf(_close_t * 2.0 - float(i), 0.0, 1.0)
		x = lerpf(x, _rig.rest(&"hip").x + CLOSE_FEET[i], smoothstep(0.0, 1.0, t))
		lift = sin(t * PI) * CLOSE_LIFT
	if _room_shift[i] != 0.0 or _foot_room != Vector2(INF, INF):
		x += _room_shift[i]
		lift = maxf(lift, minf(absf(_room_needed(i) - _room_shift[i]), ROOM_LIFT))
	return Vector2(x - _global_pos[LEG_CHAINS[i][0]].x, lift)


## 第 i 隻腳要往身體收多少，整隻鞋才踩得到地。
func _room_needed(i: int) -> float:
	var hip := _rig.rest(&"hip").x
	if i == 0:
		return minf(0.0, _foot_room.x / _rig.body_scale() - (_idle_foot_x[0] - hip + TOE * _leg_length))
	return maxf(0.0, (hip - _idle_foot_x[1] + HEEL * _leg_length) - _foot_room.y / _rig.body_scale())


## 站姿需要身體前、後各多少像素的地；不把腳釘在地上的角色回傳零。
func stance_reach() -> Vector2:
	if not bool((_motion["idle"] as Dictionary)["pin_feet"]):
		return Vector2.ZERO
	var hip := _rig.rest(&"hip").x
	return Vector2(_idle_foot_x[0] - hip + TOE * _leg_length, hip - _idle_foot_x[1] + HEEL * _leg_length) * _rig.body_scale()


## 待機時兩腳固定在地上：骨盆左右微移、身體隨之起伏，膝蓋自然彎曲（重心轉移），腳不滑。
func _pin_feet() -> void:
	var offsets: Array[Vector2] = []
	var angles: Array[float] = []
	for i in LEG_CHAINS.size():
		offsets.append(_idle_foot(i))
		angles.append(0.0)
	if _input_melee_feet != Vector4.ZERO:
		# 近戰踏步（NE-488）：前腳／後腳相對待機站位的位移與抬起高度。
		offsets[0] += Vector2(_input_melee_feet.x, _input_melee_feet.y)
		offsets[1] += Vector2(_input_melee_feet.z, _input_melee_feet.w)
	if _heel_up and _slow != null:
		for i in offsets.size():
			var behind := smoothstep(HEEL_FROM, HEEL_FULL, -offsets[i].x / _leg_length)
			if behind > 0.0:
				var toe := _slow.on_toe(offsets[i].x, HEEL_UP * behind, _leg_length, -_ground_y)
				offsets[i] = Vector2(toe.x, offsets[i].y + toe.y)
				angles[i] = toe.z
	_place_feet(offsets, angles, _idle_pin_w, reaction.sag() if reaction.planted() else 0.0, float((_motion["idle"] as Dictionary)["pin_reach"]), true, _land_sag())
	if _steps_in and _idle_pin_w < 1.0 and _input_melee_feet == Vector4.ZERO:
		_settle(_ground_y)


## 兩隻腳用 IK 放到指定位置：offsets 是相對各自髖關節的目標（x＝前後，y＝抬離地面的高度），angles 是腳掌的絕對角度；
## 身體下沉量＝兩隻腳都夠得到的最小值，但不低於 floor_sag（可以是負的＝身體上升）；weight 是 IK 結果與原本關節動畫的混合（0~1），
## extra_sag 是額外再壓低的像素（落地吸收：腿比夠得到的距離更彎）；blend_shift 為真時身體高度也跟著 weight 從目前的高度混過去（淡入中的待機固定腳用，不然身體先到位、腿還沒到位會陷進地面）。
func _place_feet(offsets: Array[Vector2], angles: Array[float], weight: float, floor_sag: float, reach_ratio: float, blend_shift := false, extra_sag := 0.0, drop_offsets: Array[Vector2] = []) -> void:
	var reach := _leg_length * reach_ratio
	var drop := floor_sag
	for offset in (drop_offsets if drop_offsets.size() == offsets.size() else offsets):
		drop = maxf(drop, _leg_length - offset.y - sqrt(maxf(0.0, reach * reach - offset.x * offset.x)))
	if _steps_in and _idle_pin_w > 0.0:
		if not _gait_on and _stop_from > 0.0 and _gait_w > 0.0:
			# 停步：身體跟著先踏的那隻腳一起慢慢降到站姿的高度，不等腿不夠長了才一格掉下去。
			var stand := maxf(_soft_sag(_step_goal), _leg_length - sqrt(maxf(0.0, pow(_leg_length * float((_motion["idle"] as Dictionary)["pin_reach"]), 2.0) - pow(maxf(absf(_step_goal[0].x), absf(_step_goal[1].x)), 2.0))))
			drop = maxf(drop, lerpf(_stop_shift, stand, _step_lead))
		else:
			drop = lerpf(drop, maxf(drop, _soft_sag(offsets)), _idle_pin_w)
	drop = minf(drop + extra_sag, _sag_limit)
	_ground_shift = lerpf(_ground_shift, drop, weight) if blend_shift else drop
	_legs_only = false
	var replaced := weight >= 1.0 and _posed_once and limb_of(LEG_CHAINS[0][0]) != null and limb_of(LEG_CHAINS[1][0]) != null
	if replaced:
		_later |= LEGS_LATER
	_apply_body()
	_forward_kinematics()
	_later &= ~LEGS_LATER
	if not replaced:
		_remember_feet_base()
	for i in LEG_CHAINS.size():
		var upper: StringName = LEG_CHAINS[i][0]
		var leg := limb_of(upper)
		if leg == null:
			continue
		var hip: Vector2 = _global_pos[upper]
		reach_leg(upper, Vector2(hip.x + offsets[i].x, _ground_y - offsets[i].y), angles[i])
		if weight >= 1.0:
			continue
		leg.upper.rotation = lerp_angle(_feet_base[i * 3], leg.upper.rotation, weight)
		leg.lower.rotation = lerp_angle(_feet_base[i * 3 + 1], leg.lower.rotation, weight)
		leg.tip.rotation = lerp_angle(_feet_base[i * 3 + 2], leg.tip.rotation, weight)
	_leg_kinematics()


## 兩腳踩在 offsets 時，身體至少要降多少膝蓋才不會鎖死。骨盆的傾斜與起伏都算進去；呼叫時還沒加上 _ground_shift。
func _soft_sag(offsets: Array[Vector2]) -> float:
	var soft := _leg_length * SOFT_KNEE
	var sag := -INF
	for i in offsets.size():
		var hip: Vector2 = _global_pos[LEG_CHAINS[i][0]]
		sag = maxf(sag, _ground_y - hip.y - offsets[i].y - sqrt(maxf(0.0, soft * soft - offsets[i].x * offsets[i].x)))
	return sag


## 只有腿轉過之後重算位置。
func _leg_kinematics() -> void:
	_chain_kinematics(_leg_links)


func _remember_feet_base() -> void:
	for i in LEG_CHAINS.size():
		var leg := limb_of(LEG_CHAINS[i][0])
		if leg == null:
			continue
		_feet_base[i * 3] = leg.upper.rotation
		_feet_base[i * 3 + 1] = leg.lower.rotation
		_feet_base[i * 3 + 2] = leg.tip.rotation


## 有跪、蹲專屬零件的外觀，快到底才換上、剛要起身就換回（時間點是那一組的 switch）；只收回自己換上的那一組，不動別人選的（過場的坐姿）。
## 那一組的膝蓋是照固定的彎法畫的：出招、踏步讓腿彎得不一樣時換回平常會彎的腿，才不會在膝蓋裂開。
func _show_low_parts() -> void:
	var wanted: StringName = &""
	if _kneel_w > 0.0 and _wears_low(&"kneel", _kneel_w):
		wanted = &"kneel"
	elif _squat_support > 0.0 and _wears_low(&"crouch", _squat_support):
		wanted = &"crouch"
	if wanted == _low_parts:
		return
	if wanted != &"" or _rig.active_pose_parts() == _low_parts:
		_rig.set_pose_parts(wanted)
	_low_parts = wanted


func _wears_low(posture: StringName, weight: float) -> bool:
	if not _rig.has_pose_parts(posture) or weight < _rig.pose_parts_switch(posture):
		return false
	var drawn := _rig.pose_parts_legs(posture)
	for i in drawn.size():
		if absf(angle_difference(_rig.bone(LEG_BONES[i]).rotation, drawn[i])) > DRAWN_LEG_SLACK:
			return false
	return true


## 單膝跪（動作資料 crouch.kneel 有內容時，蹲下就用它）：後膝著地、後腳腳尖點地，前腳掌用 IK 平放在地上。
## 骨盆高度由後大腿的角度與膝蓋半徑算出來，不是手調的 hip_drop，所以腿長不同的骨架用同一份資料也不會懸空或陷進地面。
## kneel：{"back_thigh": 後大腿相對直立的角度, "back_shin": 後小腿相對大腿, "back_foot": 後腳相對小腿（都是弧度，正的往後折）,
##         "knee_radius": 膝蓋中心離地（世界像素）, "front_foot_x": 前腳踝在骨盆前方多遠（大腿長的倍數）}。
## 骨架原點在腳底，所以地面是 y = 0；_ground_y 是站立時腳踝的高度，前腳踝就放在那裡。
func _kneel(delta: float, input: RigInput) -> void:
	var kneel: Dictionary = (_motion["crouch"] as Dictionary).get("kneel", {})
	var want := 1.0 if input.crouching and input.crouch_uses_kneel and not _gait_on and input.on_floor and not input.dead and not kneel.is_empty() else 0.0
	_kneel_w = move_toward(_kneel_w, want, _kneel_speed() * delta)
	if _kneel_w <= 0.001 or kneel.is_empty():
		return
	var bones: Array[StringName] = [&"leg_back_upper", &"leg_back_lower", &"foot_back", &"leg_front_upper", &"leg_front_lower", &"foot_front"]
	for bone_name in bones:
		if not _rig.has_bone(bone_name):
			return
	_feet_placed = true
	var thigh := _rig.rest(&"leg_back_lower").length()
	var back_thigh := float(kneel.get("back_thigh", 0.0))
	var hip_y := -float(kneel.get("knee_radius", 0.0)) - thigh * cos(back_thigh)
	# 只平移骨盆（保留這一格步態或固定腳算好的腿），身體高度依權重內插到跪姿的高度（權重緩入緩出，起步與停下不一格衝出去）。
	var w := smoothstep(0.0, 1.0, _kneel_w)
	var shift := lerpf(_ground_shift, hip_y - _rig.rest(&"leg_back_upper").y - _rig.rest(&"hip").y - _hip_offset.y, w)
	_rig.bone(&"hip").position.y += shift - _ground_shift
	_ground_shift = shift
	_forward_kinematics()
	var before: Array[float] = []
	for bone_name in bones:
		before.append(_rig.bone(bone_name).rotation)
	_rig.bone(&"leg_back_upper").rotation = back_thigh - float(_global_angle.get(&"hip", 0.0))
	_rig.bone(&"leg_back_lower").rotation = float(kneel.get("back_shin", 0.0))
	_rig.bone(&"foot_back").rotation = float(kneel.get("back_foot", 0.0))
	var hip: Vector2 = _global_pos[&"leg_front_upper"]
	reach_leg(&"leg_front_upper", Vector2(hip.x + float(kneel.get("front_foot_x", 1.0)) * thigh, _ground_y), 0.0)
	for i in bones.size():
		_rig.bone(bones[i]).rotation = lerp_angle(before[i], _rig.bone(bones[i]).rotation, w)
	_forward_kinematics()
	# 跪下與起身的途中兩個姿勢各佔一部分，腳可能陷進地面或懸空：把最低的那隻腳放回地面（跪到位時前腳本來就在地上，這裡是 0）。
	# 只移骨盆：_apply_body 會把腿的角度換回姿勢資料的值。
	# 補償量也乘上權重：剛開始跪下（或剛起步）時腳還在步態裡滾動，一次貼回地面會讓骨盆一格彈起來（NE-534）。
	var lift := (_ground_y - _lowest_foot_y()) * w
	_ground_shift += lift
	_rig.bone(&"hip").position.y += lift
	_forward_kinematics()


## 空中姿勢：垂直速度的絕對值低於 apex_speed 時，在「頂點」與「上升／下落」姿勢之間連續混合（沒有頂點瞬間切換）；apex_speed 為 0 時是舊的二選一。
## 起跳後 takeoff.time 秒內再混入蹬地伸展（腿打直、胸挺起），隨後收腿。
func _air_pose(pose: Dictionary, air: Dictionary, vy: float) -> void:
	var apex_speed := float(air["apex_speed"])
	var chest := 0.0
	var legs: Array = []
	if apex_speed <= 0.0:
		var side: Dictionary = air["rise" if vy < 0.0 else "fall"]
		chest = float(side["chest"])
		legs = side["legs"]
	else:
		var w := clampf(vy / apex_speed, -1.0, 1.0)
		var apex: Dictionary = air["apex"]
		var far: Dictionary = air["rise" if w < 0.0 else "fall"]
		var k := absf(w)
		chest = lerpf(float(apex["chest"]), float(far["chest"]), k)
		for i in 4:
			legs.append(lerpf(float((apex["legs"] as Array)[i]), float((far["legs"] as Array)[i]), k))
	var takeoff: Dictionary = air["takeoff"]
	var takeoff_time := float(takeoff["time"])
	if takeoff_time > 0.0 and _takeoff_left > 0.0:
		var t := smoothstep(0.0, 1.0, _takeoff_left / takeoff_time)
		chest = lerpf(chest, float(takeoff["chest"]), t)
		for i in 4:
			legs[i] = lerpf(float(legs[i]), float((takeoff["legs"] as Array)[i]), t)
	pose[&"chest"] = chest
	_set_legs_from(pose, legs)


## 一次性事件（起跳、落地、衝刺）：起跳啟動蹬地伸展、落地給吸收彈簧一個初速，並對衣襬與頭髮注入衝量。吸收彈簧每格推進。
func _take_events(delta: float, input: RigInput) -> void:
	var motion_air: Dictionary = _motion["air"]
	if input.jumped:
		_takeoff_left = float((motion_air["takeoff"] as Dictionary)["time"])
		_kick_springs("jump", 1.0)
	if input.landed > 0.0:
		_land_v += input.landed * float((_motion["land"] as Dictionary)["gain"])
		_kick_springs("land", input.landed)
	if input.dash_started:
		_kick_springs("dash", 1.0)
	_takeoff_left = maxf(0.0, _takeoff_left - delta)
	var land: Dictionary = _motion["land"]
	if float(land["gain"]) <= 0.0:
		_land_x = 0.0
		_land_v = 0.0
		return
	var steps := maxi(1, ceili(delta / (1.0 / 120.0)))
	var dt := delta / steps
	for i in steps:
		_land_v += (-_land_x * float(land["stiffness"]) - _land_v * float(land["damping"])) * dt
		_land_x = clampf(_land_x + _land_v * dt, -0.3, 1.2)


## 落地吸收的身體下沉像素（彈簧位置 × 資料的 drop；回彈過衝時不往上抬，免得腳離地）。
func _land_sag() -> float:
	return maxf(0.0, _land_x) * float((_motion["land"] as Dictionary)["drop"])


## 落地吸收時把腿從原本的姿勢混向「膝蓋彎曲」的腿姿（沒有用 IK 固定腳的角色用；用 IK 的由 _land_sag 壓低身體）。
func _blend_land_legs(pose: Dictionary) -> void:
	if _land_x <= 0.001:
		return
	var folded: Array = (_motion["land"] as Dictionary)["legs"]
	var k := clampf(_land_x, 0.0, 1.0)
	for i in 4:
		pose[LEGS[i]] = lerpf(float(pose[LEGS[i]]), float(folded[i]), k)


## 垂在腿前的下襬（圍裙、長衣襬）在坐下、蹲下時搭在大腿上：彈簧資料寫 "drape": 大腿骨頭名（可加 "drape_tip": 第二節骨頭）。大腿抬起超過 DRAPE_FROM 弧度後，
## 下襬逐漸跟著大腿轉；走路的擺腿幅度在這之下，下襬不跟（跟了就會像裂成兩片）。腿的 IK 都做完之後才呼叫。
const DRAPE_FROM := 0.55
const DRAPE_FULL := 1.1
func _drape_hems() -> void:
	for spring in _springs:
		if not spring.has("drape"):
			continue
		var hem := _rig.bone(_spring_key(spring))
		var thigh := _rig.bone(StringName(str(spring["drape"])))
		if hem == null or thigh == null or hem.get_parent() != thigh.get_parent():
			continue
		var follow := thigh.rotation * smoothstep(DRAPE_FROM, DRAPE_FULL, absf(thigh.rotation)) * float(spring.get("drape_gain", 1.0))
		hem.rotation += follow
		# 比大腿長的下襬（長圍裙）：過了膝蓋的那一段垂下來，不是一塊板子伸出去。"drape_tip": 下襬第二節的骨頭名。
		var tip := _rig.bone(StringName(str(spring.get("drape_tip", ""))))
		if tip != null:
			tip.rotation -= follow * float(spring.get("drape_tip_gain", 0.9))


## 一格內移動超過這個距離（世界像素）就當成瞬移，不是跑過去的（衝刺每格約 6）。
const TELEPORT_DISTANCE := 48.0
var _last_position := Vector2.INF


## 所有次級擺動現在的角度（弧度）。
func spring_angles() -> Array[float]:
	return _spring_angle.values()


## 所有次級擺動（頭髮、衣襬、區域擺動）回到靜止位置、速度歸零。重生、進出過場、換場景後呼叫；翻面與瞬移時動畫器自己會呼叫。
func reset_springs() -> void:
	_stop_peak = 0.0
	if _rig.hair != null:
		_rig.hair.settle()
	for spring in _springs:
		var key := _spring_key(spring)
		_spring_angle[key] = clampf(float(spring.get("rest", 0.0)), float(spring.get("min", SPRING_MIN)), float(spring.get("max", SPRING_MAX)))
		_spring_velocity[key] = 0.0
		if spring.has("warp"):
			_rig.set_sway(key, 0.0)


## 彈簧的名字：有骨頭的用骨頭名，區域擺動（warp）用自己的 id。
func _spring_key(spring: Dictionary) -> StringName:
	return StringName(str(spring.get("id", ""))) if spring.has("warp") else StringName(str(spring.get("bone", "")))


## 對所有次級動態彈簧（衣襬、頭髮）注入角速度：資料的 impulse 乘上事件強度與各彈簧自己的 gain，沒設定就不動。
## 有 events 的彈簧只對列出的事件反應，用自己的數值。
func _kick_springs(event: String, strength: float) -> void:
	var shared := float((_motion["impulse"] as Dictionary).get(event, 0.0)) * strength
	for spring in _springs:
		var amount := shared * float(spring.get("gain", 0.5))
		var events: Variant = spring.get("events")
		if typeof(events) == TYPE_DICTIONARY:
			amount = float((events as Dictionary).get(event, 0.0)) * strength
		if is_zero_approx(amount):
			continue
		var bone_name := _spring_key(spring)
		_spring_velocity[bone_name] = float(_spring_velocity[bone_name]) + amount


## 這一格是不是人物姿勢（NpcAnimator 覆寫）；主角在玩的時候一律不是。
func posture_active() -> bool:
	return false


## 檢查一項擺動設定的數值是否合理；合理回傳空字串，否則回傳原因（指出欄位）。
static func spring_problem(entry: Dictionary) -> String:
	for key: String in ["rest", "gain", "stiffness", "damping", "min", "max", "trail", "lift", "wind", "wind_rate", "wind_phase", "wind_gust", "droop"]:
		if entry.has(key) and not (typeof(entry[key]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(entry[key]))):
			return "%s 不是數字" % key
	if float(entry.get("stiffness", SPRING_STIFFNESS)) <= 0.0:
		return "stiffness 必須大於 0"
	if float(entry.get("damping", SPRING_DAMPING)) < 0.0:
		return "damping 不能是負的"
	if float(entry.get("min", SPRING_MIN)) > float(entry.get("max", SPRING_MAX)):
		return "min 大於 max"
	if entry.has("events"):
		var events: Variant = entry["events"]
		if typeof(events) != TYPE_DICTIONARY:
			return "events 要是「事件：數值」"
		for key: Variant in (events as Dictionary).keys():
			if not str(key) in SPRING_EVENTS:
				return "events 的 %s 不是已知事件（%s）" % [key, ", ".join(SPRING_EVENTS)]
			if not (typeof(events[key]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(events[key]))):
				return "events.%s 不是數字" % key
	return ""


## 會注入擺動的一次性事件。
const SPRING_EVENTS: PackedStringArray = ["jump", "land", "dash", "hurt", "stop", "turn"]
## 急停：在地上跑到滿速的這個比例以上，速度又降到這個比例以下，算一次急停（強度＝原本的速度比例）。
const STOP_ARM_RATIO := 0.6
const STOP_DONE_RATIO := 0.12
var _stop_peak := 0.0


## 跑動中急停時對擺動注入一次衝量；只在地上、沒死的時候算，同一次減速只算一次。
func _detect_stop(input: RigInput, local_velocity: Vector2) -> void:
	if not input.on_floor or input.dead:
		_stop_peak = 0.0
		return
	var ratio := absf(local_velocity.x) / maxf(1.0, input.run_speed)
	if ratio >= STOP_ARM_RATIO:
		_stop_peak = maxf(_stop_peak, ratio)
	elif ratio <= STOP_DONE_RATIO and _stop_peak > 0.0:
		_kick_springs("stop", clampf(_stop_peak, 0.0, 1.0))
		_stop_peak = 0.0


## 跑步時骨盆、胸、頭的週期擺動：骨盆隨步伐前後擺，胸反向補償並有自己的起伏，頭抵消這些擺動而保持穩定。
## 直接加在骨頭角度上（不經過姿勢平滑），不然平滑的延遲會讓擺動和腳步對不上。
func _update_run_overlay() -> void:
	_overlay.clear()
	if _run_w < 0.001:
		return
	var torso: Dictionary = _motion["torso"]
	var k := _run_w * clampf(_gait_speed_ratio, 0.0, 1.0)
	var hip_swing := float(torso["hip_swing"]) * sin(TAU * _cycle) * k
	var chest := -hip_swing * float(torso["chest_counter"]) + float(torso["chest_wobble"]) * sin(TAU * 2.0 * _cycle + float(torso["wobble_phase"])) * k
	if _slow_w > 0.0:
		# 走路：骨盆跟著前腳轉、肩膀往反方向帶，腳一著地上身往前點一下；頭補回來，眼睛才穩
		var swing := cos(_phase)
		var pelvis := float(_slow.tune["pelvis"]) * swing
		var nod := float(_slow.tune["nod"]) * cos(_phase * 2.0 - 0.5)
		hip_swing = lerpf(hip_swing, pelvis * _run_w, _slow_w)
		chest = lerpf(chest, (-pelvis - float(_slow.tune["shoulder"]) * swing + nod) * _run_w, _slow_w)
	_overlay[&"hip"] = hip_swing
	_overlay[&"chest"] = chest
	_overlay[&"head"] = -(hip_swing + chest) * float(torso["head_hold"])


## move.swing_keys → 三條曲線；格式不對就報錯並維持舊的低弧線（不讓跑步壞掉）。
func _load_swing_keys(skin_id: String) -> void:
	var keys: Variant = (_motion["move"] as Dictionary).get("swing_keys", {})
	if typeof(keys) != TYPE_DICTIONARY or (keys as Dictionary).is_empty():
		return
	var t: Variant = keys.get("t")
	var x: Variant = keys.get("x")
	var lift: Variant = keys.get("lift")
	var valid := t is Array and x is Array and lift is Array and (t as Array).size() >= 2 			and (x as Array).size() == (t as Array).size() and (lift as Array).size() == (t as Array).size() 			and is_zero_approx(float(t[0])) and is_equal_approx(float(t[-1]), 1.0)
	for i in range(1, (t as Array).size() if valid else 0):
		valid = valid and float(t[i]) > float(t[i - 1])
	if not valid:
		push_error("[HumanoidAnimator] %s 的 move.swing_keys 需要等長的 t／x／lift，t 由 0 遞增到 1；改用原本的擺動弧線" % skin_id)
		return
	_swing_t = PackedFloat64Array(t)
	_swing_x = PackedFloat64Array(x)
	_swing_lift = PackedFloat64Array(lift)
	_swing_stops.resize(_swing_t.size())


## 胸跟著骨盆的上下起伏點頭（NE-535，torso.follow_*）：目標是這一格步伐的起伏量，彈簧跟過去，晚一點到、稍微過頭，差值換成胸的轉角；
## 只在跑步時有（乘 _run_w），停下來就回到 0。頭只留 head_follow 比例的位移（0＝頭不跟，比胸穩）。
func _update_torso_follow(delta: float) -> void:
	var torso: Dictionary = _motion["torso"]
	var hz := float(torso["follow_hz"])
	if hz <= 0.0 or delta <= 0.0:
		return
	# 只跟著步伐的起伏（_gait_bob），不跟整體高度的變化（起步、停下、蹲下時骨盆一次降很多，胸不能被甩開）。
	var target := _gait_bob * _run_w
	if is_nan(_follow_y):
		_follow_y = target
		_follow_v = 0.0
	var w := TAU * hz
	var zeta := float(torso["follow_damp"]) if float(torso["follow_damp"]) > 0.0 else 0.5
	# 一格太長時拆成小步：低於每秒約 16 張時一步算完會越彈越大，變成無效數字後上半身就不見了。每秒 60 張仍是一步。
	var steps := maxi(1, ceili(delta / FOLLOW_STEP))
	var dt := delta / steps
	for i in steps:
		_follow_v += dt * (w * w * (target - _follow_y) - 2.0 * zeta * w * _follow_v)
		_follow_y += dt * _follow_v
	_chest_follow = clampf((_follow_y - target) * float(torso["follow_gain"]) * _run_w, -FOLLOW_MAX, FOLLOW_MAX)
	# 頭把胸的點頭轉回來，只留 head_follow 的比例：跑步時頭比胸穩（槍與肩跟著胸起伏）。
	_head_follow = -_chest_follow * (1.0 - float(torso["head_follow"]))


## 記下待機站姿（站姿腿角）時兩腳的位置，「腳固定在地上」的待機就釘在這兩點。
func _record_idle_feet() -> void:
	var legs: Array = (_motion["idle"] as Dictionary)["legs"]
	for i in LEGS.size():
		_angles[LEGS[i]] = float(legs[i])
	_apply_body()
	_forward_kinematics()
	for i in LEG_CHAINS.size():
		var foot: StringName = LEG_CHAINS[i][2]
		_idle_foot_x[i] = _global_pos[foot].x if _global_pos.has(foot) else 0.0
	var feet_x: Array = (_motion["idle"] as Dictionary)["feet_x"]
	if feet_x.size() >= 2:
		for i in 2:
			_idle_foot_x[i] = _rig.rest(&"hip").x + float(feet_x[i])
	for bone_name: StringName in _angles.keys():
		_angles[bone_name] = HAND_FOLLOWS_FOREARM if bone_name in [&"hand_front", &"hand_back"] else 0.0
	_apply_body()
	_forward_kinematics()


## 腿的兩段 IK（和手臂相同，只是膝蓋朝前彎）；foot_angle 是腳掌的絕對角度（0＝放平）。
func reach_leg(upper: StringName, target: Vector2, foot_angle: float) -> void:
	var limb := limb_of(upper)
	if limb == null:
		return
	var hip: Vector2 = _global_pos[upper]
	var length_upper := limb.length_upper
	var length_lower := limb.length_lower
	var to_target := target - hip
	var distance := clampf(to_target.length(), 0.01, length_upper + length_lower - 0.01)
	var base := to_target.angle()
	var cos_alpha := clampf((length_upper * length_upper + distance * distance - length_lower * length_lower) / (2.0 * length_upper * distance), -1.0, 1.0)
	var upper_dir := base - acos(cos_alpha)
	var knee := hip + Vector2.RIGHT.rotated(upper_dir) * length_upper
	var lower_dir := (target - knee).angle()
	var upper_global := upper_dir - PI * 0.5
	var lower_global := lower_dir - PI * 0.5
	limb.upper.rotation = angle_difference(limb_angle(limb), upper_global)
	limb.lower.rotation = angle_difference(upper_global, lower_global)
	limb.tip.rotation = angle_difference(lower_global, foot_angle)


## 倒下的身體不陷進地裡：陷進去的部分隨時往上推；還懸著的部分在倒下後段逐漸降到地面，倒完時整個貼地躺平。
## 共用倒法的角色有身體輪廓（CorpseDrape）：頭、胸、腿、腳也各自放到剛好碰地；其他角色只看最低的那根骨頭。
func _rest_corpse() -> void:
	var progress := _death_time / maxf(0.05, _death_duration())
	var landing := smoothstep(DEATH_SETTLE_FROM, 1.0, progress)
	if _death_is_shared() and CorpseDrape.covers(_rig.skin_id):
		if _drape == null:
			_drape = CorpseDrape.new(_rig)
		if landing > 0.0:
			if _drape.turns.is_empty():
				_solve_lying()
			_drape.apply(landing)
			_forward_kinematics()
		_lower_corpse(CorpseDrape.SETTLE_DEPTH - _drape.lowest(_global_pos, _global_angle), landing)
		_rig.bone(&"hip").position.y += _ground_shift
		for i in _chain_points.size():  # 只是整個往下移，角度沒變，不必重算
			_chain_points[i].y += _ground_shift
			_global_pos[_chain_names[i]] = _chain_points[i]
		return
	var low := -INF
	for bone_name in _rig.bone_order():
		if _spring_angle.has(bone_name) or not _global_pos.has(bone_name):
			continue  # 頭髮與衣襬的彈簧骨垂在身體下面時，不能把整個身體墊高
		low = maxf(low, _global_pos[bone_name].y)
	# rest_height（動作資料）：躺定時最低的骨頭離腳底地面多高，也就是身體厚度的一半；負值＝沒設定，用舊的固定值（相對腳踝高度）。
	var rest_height := _death_rest_height()
	var target := -rest_height if rest_height >= 0.0 else _ground_y - CORPSE_THICKNESS
	_lower_corpse(target - low, landing)
	_apply_body()
	_forward_kinematics()


## 先把骨架擺成倒完的姿勢，讓 CorpseDrape 算出各部位貼地要多轉多少，再擺回這一格。
func _solve_lying() -> void:
	var lying := {}
	var now := _death_time
	_death_time = _death_duration()
	_death_keyed_pose(lying, _death_keys())
	_death_time = now
	var before := {}
	for bone_name in _rig.bone_order():
		if lying.has(bone_name):
			before[bone_name] = _rig.bone(bone_name).rotation
			_rig.bone(bone_name).rotation = lying[bone_name]
	_forward_kinematics()
	_drape.solve(_global_pos, _global_angle, _forward_kinematics)
	for bone_name: StringName in before:
		_rig.bone(bone_name).rotation = before[bone_name]


## 整個身體離貼地還差 shift（正＝懸著）。懸著的距離在倒下後段逐漸補上：腿長的角色骨盆降得不夠，等躺定才補會一格掉下一大截。
func _lower_corpse(shift: float, landing: float) -> void:
	_ground_shift = shift if shift < 0.0 else shift * landing
	if _death_is_shared():
		var landed := clampf((_death_time - _death_duration()) / DEATH_BOUNCE_TIME, 0.0, 1.0)
		_ground_shift -= lerpf(DEATH_BOUNCE.x, DEATH_BOUNCE.y, _death_force) * sin(PI * landed)


## 倒在平台邊緣（CorpseLedge）：關節超出邊緣的頭、手臂、腿往下垂；整個人滑出去時身體以骨盆為軸往外側傾。
func _hang_over_ledge(delta: float, input: RigInput) -> void:
	if input.death_tip != 0.0:
		_rig.bone(&"hip").rotation += input.death_tip
		_forward_kinematics()
	var hanging := input.death_ledge != RigInput.NO_LEDGE
	_ledge_hang = move_toward(_ledge_hang, 1.0 if hanging else 0.0, delta / DEATH_HANG_TIME)
	var ledge: Variant = RigLibrary.load_json(DEATH_SETS).get("ledge") if hanging else null
	var joints: Variant = (ledge as Dictionary).get("joints") if ledge is Dictionary else null
	if not joints is Dictionary:
		return
	for bone_name: StringName in _rig.bone_order():
		var limits: Variant = (joints as Dictionary).get(String(bone_name))
		if not limits is Array or (limits as Array).size() != 2:
			continue
		# 四肢的骨頭沿 +Y 延伸，頭頸往上長；頭頸沒有下一節，看中段有沒有超出邊緣。
		var upward: bool = bone_name in [&"neck", &"head"]
		var along: float = _global_angle[bone_name] + (-PI * 0.5 if upward else PI * 0.5)
		var x: float = _global_pos[bone_name].x + (cos(along) * HALF_HEAD if upward else 0.0)
		var over := maxf(input.death_ledge.x - x, x - input.death_ledge.y)
		if over <= 0.0:
			continue
		var turn := clampf(angle_difference(along, PI * 0.5), float(limits[0]), float(limits[1]))
		_rig.bone(bone_name).rotation += turn * smoothstep(0.0, 1.0, _ledge_hang) * clampf(over / 4.0, 0.0, 1.0)
		_forward_kinematics()


## 躺定時最低的骨頭離腳底地面多高（動作資料 death.rest_height，仰躺與俯臥可以在 keys 裡各寫各的）；負值＝沒設定。
func _death_rest_height() -> float:
	return float(_death_keys().get("rest_height", (_motion["death"] as Dictionary).get("rest_height", -1.0)))


## 倒地的身體貼著哪個高度（骨架空間）：有設定 rest_height 的角色躺在腳底的地面上（骨架原點），其他角色沿用舊規則（站立時腳踝的高度）。稽核用。
func corpse_floor() -> float:
	return 0.0 if _drape != null or _death_rest_height() >= 0.0 else _ground_y


## 目前身體整個往下沉了多少（骨架空間，往下為正）：蹲下時槍口與準星的高度由它算出。
func current_hip_drop() -> float:
	return _hip_offset.y + _ground_shift


## 兩腳正在用落腳 IK 跑步（腳步聲可以跟著落腳事件走）；停下、蹲著、空中、衝刺時是 false。
func is_stepping() -> bool:
	return _gait_on and _gait_w > 0.5


## 目前步伐相對跑步速度的比例（0＝站著、1＝全速跑），腳步聲的大小用。
func gait_speed_ratio() -> float:
	return _gait_speed_ratio


## 領走自上次呼叫以來的落腳次數（每隻腳著地一次）。
func consume_footfalls() -> int:
	var count := _footfalls
	_footfalls = 0
	return count


## 這個角色全速奔跑時有沒有騰空（踩地比例低於走路的落腳）。
func has_flight() -> bool:
	return _has_grounded_gait() and float((_motion["move"] as Dictionary)["duty"]) < WALK_DUTY


## 剛翻面的那一格；人形不另外處理（NPC 會把腳踏過去）。
## 站著的兩隻腳中點比骨盆偏前多少的兩倍：轉半圈、前後腳互換時用來對準腳原本踩的地方。
func feet_offset() -> float:
	return _idle_foot_x[0] + _idle_foot_x[1] - 2.0 * _rig.rest(&"hip").x


func _on_turned() -> void:
	pass


## 蹲下、跪下每秒走完幾成。
func _kneel_speed() -> float:
	return KNEEL_BLEND_SPEED


## 移動多快才算走路（最高速度的比例）。
func _walk_threshold(from_data: float) -> float:
	return from_data


## 跑步的步子要不要再調整（過場的人要跟自己的走路接得上）。
func _fit_stride(stride: float, _speed_x: float) -> float:
	return stride


func _fit_duty(duty: float, _speed_x: float) -> float:
	return duty


## 跑步騰空：兩隻腳都在往前擺，本來就沒有腳踩地。只有還在跑的時候算，停步那幾格腳要落地。
func in_flight() -> bool:
	return _gait_on and _has_grounded_gait() and not _was_stance[0] and not _was_stance[1]


## 子類別自己有走路步態（過場的人）就不用這裡的。
func _has_own_walk() -> bool:
	return false


## 手臂擺動的相位：走路時和同側的腳正好反方向，跑步照舊晚一點。
func _arm_phase() -> float:
	return _phase + PI * 0.42 * _slow_w


## 移動可單獨啟用落腳 IK，讓待機保有原來的站姿。
func _has_grounded_gait() -> bool:
	return bool(_motion["grounding"]) or bool((_motion["move"] as Dictionary)["grounding"])


## 稽核用：骨頭目前的位置（骨架空間）與站立時的地面高度。
func bone_pos(bone_name: StringName) -> Vector2:
	return _global_pos.get(bone_name, Vector2.ZERO)


func ground_level() -> float:
	return _ground_y


## 骨頭目前的絕對角度（骨架空間，弧度）；稽核與測試用。
func foot_angle(bone_name: StringName) -> float:
	return _global_angle.get(bone_name, 0.0)


## 最低的腳底（骨架空間，往下為正）。
func _lowest_foot_y() -> float:
	var low := -INF
	for foot: StringName in [&"foot_front", &"foot_back"]:
		if _global_pos.has(foot):
			low = maxf(low, _global_pos[foot].y)
	return low if low > -INF else 0.0


## 腳踩實地：量出最低的腳底離站立時的地面差多少，把整個身體上下補償回去，腳就不會懸空或陷進地裡；
## 跑步時身體高度因此自然隨腿張開而起伏（腿張最開最低、腿併攏最高）。
func _plant_feet() -> void:
	var needed := clampf(_ground_y - _lowest_foot_y(), -GROUND_MAX_SHIFT, GROUND_MAX_SHIFT)
	_ground_shift = needed if bool(_motion["grounding"]) else needed * _idle_pin_w  # 只在站著時釘腳的人，走起來身體高度要慢慢還回去
	_stop_from = 0.0
	_was_stopping = false
	if _idle_pin_w > 0.01:
		_pin_feet()  # 它會用新的身體高度重擺一次，這裡不必先擺
		return
	_legs_only = false
	_apply_body()
	_forward_kinematics()


## 站著時後腳朝外開：側面看到的鞋子變短。走起來就轉回來朝前。
## 只把圖畫短，骨頭只轉動與移動：骨頭一縮放，掛在上面的東西、接點與檢查全部跟著變形。
func _turn_out_back_foot() -> void:
	var foot := _rig.bone(&"foot_back")
	var width := lerpf(1.0, float((_motion["idle"] as Dictionary)["turn_out"]), _idle_pin_w * (1.0 - _gait_w))
	if foot == null or is_equal_approx(_back_foot_width, width):
		return
	_back_foot_width = width
	for part in foot.get_children():
		if part is Sprite2D:
			(part as Sprite2D).set_instance_shader_parameter(&"turned_width", width)


## 姿勢角度、疊上去的動作與擺動先加好，每根骨頭只寫一次：寫一次就要通知底下所有的骨頭與零件（NE-581）。
func _apply_body() -> void:
	for i in _chain_names.size():
		_turns[i] = _angles[_chain_names[i]]
	for bone_name: StringName in _overlay:
		_turn_more(bone_name, _overlay[bone_name])
	if _chest_follow != 0.0:
		# 胸以腰為軸前後點一下（不是整塊平移：平移會把腰與頸的接縫拉開）；頭反向轉回來保持穩定。
		_turn_more(&"chest", _chest_follow)
		_turn_more(&"neck", _head_follow)
	for bone_name: StringName in _spring_angle:
		_turn_more(bone_name, _spring_angle[bone_name])
	reaction.write_body(self)
	for i in _links_to_pose[_later]:
		_chain_bones[i].rotation = _turns[i]
	var hip := _rig.bone(&"hip")
	if hip != null:
		hip.position = _rig.rest(&"hip") + _hip_offset + Vector2(0.0, _ground_shift) + reaction.hip_shift()


func _turn_more(bone_name: StringName, by: float) -> void:
	var at: int = _chain_index.get(bone_name, -1)
	if at >= 0:
		_turns[at] += by
	elif _rig.has_bone(bone_name):  # 只推動網格的骨頭（下襬）沒有姿勢角度，直接加在骨頭上
		_rig.bone(bone_name).rotation += by


## 骨架建好之後不會再增減骨頭，所以只整理一次。without_surfaces：只推動網格的骨頭（腹、胸廓、下襬）沒有姿勢角度，不必寫也不算位置；
## 初始化時算過的舊值也拿掉，躺下找最低點才不會讀到它。
func _cache_chain(without_surfaces := false) -> void:
	_chain_bones.clear()
	_chain_names.clear()
	_chain_parents.clear()
	_all_links.clear()
	_leg_links.clear()
	_lower_links.clear()
	_chain_index.clear()
	for bone_name in _rig.bone_order():
		if without_surfaces and SoftBody.is_surface(bone_name):
			_global_pos.erase(bone_name)
			_global_angle.erase(bone_name)
			continue
		var at := _chain_bones.size()
		var parent: int = _chain_index.get(_rig.parent_of(bone_name), -1)
		_chain_index[bone_name] = at
		_all_links.append(at)
		if bone_name in LEG_CHAINS[0] or bone_name in LEG_CHAINS[1] or parent in _leg_links:
			_leg_links.append(at)
		if bone_name == &"hip" or bone_name in LEG_CHAINS[0] or bone_name in LEG_CHAINS[1]:
			_lower_links.append(at)
		_chain_bones.append(_rig.bone(bone_name))
		_chain_names.append(bone_name)
		_chain_parents.append(parent)
	_chain_angles.resize(_chain_bones.size())
	_chain_points.resize(_chain_bones.size())
	_turns.resize(_chain_bones.size())
	_sort_links()


func _sort_links() -> void:
	_links_to_pose.clear()
	_links_to_place.clear()
	for later in LEGS_LATER + ARMS_LATER + 1:
		var skipped: Array[StringName] = []
		var roots: Array[StringName] = []
		for chain: Array in (LEG_CHAINS if later & LEGS_LATER else []) + (ARM_CHAINS if later & ARMS_LATER else []):
			skipped.append_array(chain)
			roots.append(chain[0])
		var pose := PackedInt32Array()
		var place := PackedInt32Array()
		var waits := PackedInt32Array()  # 手腳與掛在上面的骨頭，IK 之後才算
		for i in _all_links:
			if not _chain_names[i] in skipped:
				pose.append(i)
			if _chain_names[i] in roots:
				place.append(i)
				waits.append(i)
			elif _chain_parents[i] in waits:
				waits.append(i)
			else:
				place.append(i)
		_links_to_pose.append(pose)
		_links_to_place.append(place)


func _forward_kinematics() -> void:
	if _legs_only:
		_preview_legs()
	else:
		_chain_kinematics(_links_to_place[_later])


## 照姿勢角度算出骨盆與腿的位置，不寫到骨頭上（算式和 _apply_body 之後再算一次相同）。
func _preview_legs() -> void:
	for i in _lower_links:
		var bone_name := _chain_names[i]
		var parent := _chain_parents[i]
		var angle: float = _angles[bone_name] + _overlay.get(bone_name, 0.0) + reaction.turn(bone_name)
		var point := _chain_bones[i].position
		if parent >= 0:
			var above := _chain_angles[parent]
			angle += above
			point = _chain_points[parent] + point.rotated(above)
		else:
			point = _rig.rest(bone_name) + _hip_offset + Vector2(0.0, _ground_shift) + reaction.hip_shift()
		_chain_angles[i] = angle
		_chain_points[i] = point
		_global_angle[bone_name] = angle
		_global_pos[bone_name] = point


## 手臂和垂在大腿上的下襬最後才定下來：只有它們（和掛在上面的骨頭）要再算一次位置。
func _cache_limbs() -> void:
	for chain: Array in ARM_CHAINS + LEG_CHAINS:
		if not (_rig.has_bone(chain[0]) and _rig.has_bone(chain[1]) and _rig.has_bone(chain[2])):
			continue
		var limb := Limb.new()
		limb.upper = _rig.bone(chain[0])
		limb.lower = _rig.bone(chain[1])
		limb.tip = _rig.bone(chain[2])
		limb.parent = _rig.parent_of(chain[0])
		limb.length_upper = _rig.rest(chain[1]).length()
		limb.length_lower = _rig.rest(chain[2]).length()
		_limbs[chain[0]] = limb


## 這條手臂或腿（用上段骨頭的名字問）；骨架缺骨頭時是 null。
func limb_of(upper: StringName) -> Limb:
	return _limbs.get(upper)


## 肩或髖接著的那根骨頭現在轉了多少。
func limb_angle(limb: Limb) -> float:
	return _global_angle.get(limb.parent, 0.0)


func _cache_late_links() -> void:
	_late_links.clear()
	var late: Array[StringName] = [ARM_CHAINS[0][0], ARM_CHAINS[1][0]]
	for spring in _springs:
		if spring.has("drape"):
			late.append(_spring_key(spring))
			late.append(StringName(str(spring.get("drape_tip", ""))))
	for i in _chain_names.size():
		if _chain_names[i] in late or _chain_parents[i] in _late_links:
			_late_links.append(i)


func _chain_kinematics(links: PackedInt32Array) -> void:
	for i in links:
		var bone := _chain_bones[i]
		var parent := _chain_parents[i]
		var angle := bone.rotation
		var point := bone.position
		if parent >= 0:
			var above := _chain_angles[parent]
			angle += above
			point = _chain_points[parent] + point.rotated(above)
		_chain_angles[i] = angle
		_chain_points[i] = point
		_global_angle[_chain_names[i]] = angle
		_global_pos[_chain_names[i]] = point


# ---------------------------------------------------------------------------
# 3. 手臂 IK 與武器
# ---------------------------------------------------------------------------

## 下一格直接擺成專屬動作的樣子，頭髮和衣襬也從垂好的位置開始（被扛上肩的那一刻，NE-559）。
func snap_to_action() -> void:
	_snap_action = true


## 立刻放掉還在淡出的專屬動作，手臂馬上歸瞄準管；身體照常平順地回來。
func drop_action() -> void:
	_action_w = 0.0


## A shot can arrive before the next visual tick. Sample the new aim against
## the current body without consuming any pose, spring, or recoil clocks.
## 量的是準星方向的槍口，不含上一發的上揚：子彈從槍口沿準星飛出去，連射時也不會偏。
func refresh_weapon_aim(input: RigInput) -> void:
	if _action_skip_ik and _action_w > 0.001:
		return
	var angle := lerpf(_local_aim_angle(input), readiness.calm_value("aim", float((_motion["relax"] as Dictionary)["aim"])), readiness.lowered())
	_recoil_level = true
	_solve_arms(input, angle)
	_recoil_level = false


## 受擊姿勢還剩多少：有停住時間的先停在最底，再緩緩回正；沒有的照舊一路退。
func _hurt_amount() -> float:
	var left := minf(1.0, _hurt_left / HURT_TIME)
	return smoothstep(0.0, 1.0, left) if _hurt_holds else left


## 槍正被打開、還沒拉回來。
func is_gun_knocked() -> bool:
	if reaction.has_profile():
		return reaction.gun_off()
	return _gun_knocked and _hurt_left > 0.0


## 槍口被打開多少：跟著刀走（往下劈就往下、往上撩就往上，其他的往上彈），比身體晚一點回來。
func _hurt_gun() -> float:
	if reaction.has_profile():
		return reaction.gun()
	if not is_gun_knocked():
		return 0.0
	var back := 1.0 - minf(1.0, _hurt_left / HURT_TIME)
	var way := _hurt_swing if absf(_hurt_swing) > 0.25 else -0.6
	return clampf(HURT_GUN * _hurt_scale * way, -HURT_GUN_MAX, HURT_GUN_MAX) * (1.0 - back * back * back)


func _local_aim_angle(input: RigInput) -> float:
	return clampf(Vector2(input.aim_dir.x * input.facing, input.aim_dir.y).angle(), -MAX_AIM_ANGLE, MAX_AIM_ANGLE)


## 握把到護木、到槍口的距離只在換槍時量一次。
func _measure_weapon(weapon: Dictionary, scale: float) -> void:
	if scale == _measured_scale and is_same(weapon, _measured_weapon):
		return
	_measured_weapon = weapon
	_measured_scale = scale
	var grip := RigLibrary.vec2(weapon.get("grip"))
	_to_foregrip = (RigLibrary.vec2(weapon.get("foregrip")) - grip) * scale
	_to_muzzle = (RigLibrary.vec2(weapon.get("muzzle")) - grip) * scale


var _measured_weapon: Dictionary = {}
var _measured_scale := NAN
var _to_foregrip := Vector2.ZERO
var _to_muzzle := Vector2.ZERO


func _solve_arms(input: RigInput, aim_angle: float) -> void:
	if not _recoil_level:
		aim_angle = clampf(aim_angle + _hurt_gun() - _recoil_rise - _recoil_strain * float((_motion["recoil"] as Dictionary)["strain_rise"]), -MAX_AIM_ANGLE, MAX_AIM_ANGLE)
	var weapon := _rig.weapon_def()
	_measure_weapon(weapon, _rig.weapon_scale())
	var weapon_root := _rig.weapon_root()
	var action_arms := {}
	var action_hand := Vector2.ZERO
	var action_weapon_angle := 0.0
	if _action_skip_ik and _action_w > 0.001:
		# 專屬動作自己決定手臂：武器跟著前手走，不再握槍瞄準。權重還沒滿（進出動作的過渡）時，
		# 手臂在「動作姿勢」與「握槍瞄準」之間依權重混合，才不會瞬間跳位。
		if _rig.has_bone(&"hand_front"):
			weapon_root.visible = not weapon.is_empty()
			action_hand = _global_pos.get(&"hand_front", Vector2.ZERO) + _rig.hand_grip_offset(&"hand_front").rotated(_global_angle.get(&"hand_front", 0.0))
			action_weapon_angle = _global_angle.get(&"hand_front", 0.0) - PI * 0.5 if is_nan(_action_weapon_angle) else _action_weapon_angle
			if _action_w >= 0.999:
				weapon_root.position = action_hand
				weapon_root.rotation = action_weapon_angle
				return
			for arm: Array in ARM_CHAINS:
				for bone_name: StringName in arm:
					if _rig.has_bone(bone_name):
						action_arms[bone_name] = _rig.bone(bone_name).rotation
	var anchor: Array = _rig.weapon_anchor()
	var anchor_bone: StringName = anchor[0]
	var anchor_point: Vector2 = _global_pos.get(anchor_bone, Vector2.ZERO) + (anchor[1] as Vector2).rotated(_global_angle.get(anchor_bone, 0.0))
	var firearm_weight := smoothstep(0.0, 1.0, input.guard_firearm_weight)
	var reach_scale := lerpf(1.0, 0.7, firearm_weight) if input.forearm_brace else (0.7 if input.blocking else 1.0)
	var reach: float = anchor[2] * reach_scale * readiness.reach_scale() + readiness.offset(&"reach") + readiness.stock() - _recoil * float((_motion["recoil"] as Dictionary)["reach"])
	var aim := Vector2.RIGHT.rotated(aim_angle)
	var lift := 0.0
	var room := 0.0
	var floor_limited := false
	if not weapon.is_empty():
		floor_limited = input.on_floor and input.crouching and input.crouched_muzzle_clearance > 0.0 and not _dash_sole.is_empty() and aim.y > 0.0
		var minimum := 0.0
		var maximum := INF
		var folded_elbow_limit := 0.0
		for chain: Array in ARM_CHAINS:
			var hand: StringName = chain[2]
			if hand == &"hand_back" and (not input.two_handed or input.shield_forward):
				continue
			var arm := limb_of(chain[0])
			if arm == null:
				continue
			var fore := _to_foregrip if hand == &"hand_back" else Vector2.ZERO
			var delta_to_shoulder: Vector2 = anchor_point + (fore - _rig.hand_grip_offset(hand)).rotated(aim_angle) - _global_pos[chain[0]]
			var upper_length := arm.length_upper
			var forearm_length := arm.length_lower
			var length := upper_length + forearm_length - 0.01
			var along := delta_to_shoulder.dot(aim)
			var across_squared := delta_to_shoulder.length_squared() - along * along
			var discriminant := length * length - across_squared
			if discriminant < 0.0:
				maximum = -INF
				break
			var span := sqrt(discriminant)
			minimum = maxf(minimum, -along - span)
			maximum = minf(maximum, -along + span)
			if floor_limited:
				var folded := absf(upper_length - forearm_length) + 0.01
				var folded_squared := folded * folded - across_squared
				if folded_squared > 0.0:
					folded_elbow_limit = maxf(folded_elbow_limit, -along + sqrt(folded_squared))
		if minimum <= maximum:
			reach = clampf(reach, minimum, maximum)
			room = maximum - reach
			if floor_limited:
				room = 0.0
				var muzzle_offset := _to_muzzle
				var cleared_max := (_dash_floor - input.crouched_muzzle_clearance - anchor_point.y - muzzle_offset.rotated(aim_angle).y) / aim.y
				# Stay on the original side of the fully folded elbow to keep both grips planted.
				var allowed_min := minf(reach, maxf(minimum, folded_elbow_limit))
				reach = clampf(cleared_max, allowed_min, reach)
				lift = (reach - cleared_max) * aim.y
		else:
			RigLibrary.report_once("grip-reach:%s:%s" % [_rig.skin_id, weapon.get("file", "")], "[HumanoidAnimator] %s weapon %s has no reachable two-hand grip at %.2f radians" % [_rig.skin_id, weapon.get("file", ""), aim_angle])
	var grip := anchor_point + aim * reach + Vector2(-_carry_sway.x * CARRY_SWAY.y, _carry_sway.y * CARRY_SWAY.z)
	if lift > 0.001:
		grip = _lift_crouched_grip(input, weapon, grip, aim_angle, lift)
	if not weapon.is_empty():
		var kick := aim * (_recoil * float((_motion["recoil"] as Dictionary)["reach"]))
		grip = (_elbow_beside(input, grip + kick, aim_angle, room, floor_limited) - kick).lerp(grip, readiness.stand)   # 垂著的槍有自己的位置，舉起來時慢慢交接

	var gun_angle := aim_angle
	var gun_grip := grip
	if weapon.is_empty():
		# 沒有武器：雙手自然下垂、隨步伐輕擺（不是伸出去握著空氣）。
		weapon_root.visible = false
		if input.melee_grip and input.melee_ready.is_finite() and _global_pos.has(&"arm_front_upper"):
			var shoulder: Vector2 = _global_pos[&"arm_front_upper"]
			var sway := sin(_arm_phase()) * _arm_swing(input)
			var offset := Vector2(input.melee_ready.x + sway, input.melee_ready.y).rotated(_global_angle.get(&"chest", 0.0))
			var wrist := shoulder + offset - _rig.hand_grip_offset(&"hand_front").rotated(input.melee_ready.z + input.melee_hand_turn)
			_reach_arm(&"arm_front_upper", wrist, input.melee_ready.z + input.melee_hand_turn)
		else:
			var hang := _arm_hang()
			_set_rotation(&"arm_front_upper", hang[0] + sin(_arm_phase()) * _arm_swing(input))
			_set_rotation(&"arm_front_lower", hang[1] - _arm_run_bend(input))
			_set_rotation(&"hand_front", HAND_FOLLOWS_FOREARM + _squat_hand_droop(4))
	else:
		if firearm_weight > 0.0 and not _guard_firearm_stow.is_empty():
			var pelvis: Vector2 = _global_pos.get(&"hip", anchor_point)
			var stowed := pelvis + RigLibrary.vec2(_guard_firearm_stow["grip"])
			gun_angle = lerp_angle(aim_angle, float(_guard_firearm_stow["angle"]), firearm_weight)
			gun_grip = _fit_guard_grip(grip.lerp(stowed, firearm_weight), gun_angle)
		# 槍拿在哪裡（從前肩算起的握把位置與槍口角度，NE-678）：先收在胸前，動作自己有寫就照動作；兩隻手照樣用 IK 握著槍。
		var tuck := maxf(_tuck_w, input.gun_lower)
		if tuck > 0.0:
			gun_angle = lerp_angle(gun_angle, input.gun_tuck.z + _hurt_gun(), smoothstep(0.0, 1.0, tuck))
			gun_grip = _held_at(gun_grip, input.gun_tuck.x, input.gun_tuck.y, tuck, gun_angle)
		if _action_w > 0.0 and _action_pose.has(&"_gun_x"):
			gun_angle = lerp_angle(gun_angle, float(_action_pose[&"_gun_angle"]) + _hurt_gun(), smoothstep(0.0, 1.0, _action_w))
			gun_grip = _held_at(gun_grip, float(_action_pose[&"_gun_x"]), float(_action_pose[&"_gun_y"]), _action_w, gun_angle)
		if readiness.stand > 0.0:
			var running := smoothstep(0.5, 0.9, absf(input.velocity.x) / maxf(1.0, input.run_speed))
			var hold := readiness.stand_hold() + RUN_CARRY * running
			var swing := sin(_arm_phase()) * _arm_swing(input) * lerpf(LOADED_SWING, RUN_SWING, running)
			var hang := Vector2(hold.x, hold.y).rotated(swing)
			var weight := smoothstep(0.0, 1.0, readiness.stand)
			gun_grip = _held_at(gun_grip, hang.x, hang.y, readiness.stand, lerp_angle(gun_angle, hold.z + swing, weight))
			gun_angle = lerp_angle(gun_angle, minf(hold.z + swing, asin(clampf((-gun_grip.y - STAND_CLEARANCE) / maxf(_to_muzzle.length(), 1.0), 0.0, 1.0))), weight)   # 槍管長的斜一點，不戳到地
		weapon_root.visible = true
		weapon_root.position = gun_grip
		weapon_root.rotation = gun_angle
		_reach_arm(&"arm_front_upper", gun_grip - _rig.hand_grip_offset(&"hand_front").rotated(gun_angle), gun_angle)

	var guard_pose := clampf(input.shield_pose_weight, 0.0, 1.0) if input.shield_forward else 0.0
	if guard_pose < 1.0:
		if input.two_handed and not weapon.is_empty():
			var offset := _to_foregrip
			_reach_arm(&"arm_back_upper", gun_grip + (offset + input.support_hand - (_rig.closed_grip_offset(&"back") if input.back_hand_open else _rig.hand_grip_offset(&"hand_back"))).rotated(gun_angle), gun_angle)
			if readiness.stand > 0.0:   # 單手垂著槍：後手離開護木，垂到身邊
				var on_gun := ARM_CHAINS[1].map(func(bone: StringName) -> float: return _rig.bone(bone).rotation)
				_hang_far_arm(input)
				for i in ARM_CHAINS[1].size():
					_rig.bone(ARM_CHAINS[1][i]).rotation = lerp_angle(on_gun[i], _rig.bone(ARM_CHAINS[1][i]).rotation, smoothstep(0.0, 1.0, readiness.stand))
		elif _second_hand_reaches(input, weapon):
			# 雙手的近戰武器：後手握在桿子上（搆得到才握，不拉長手臂）。
			_reach_arm(&"arm_back_upper",
					input.melee_second_target - _rig.shaft_grip_offset(&"hand_back").rotated(input.melee_second_angle), input.melee_second_angle)
		else:
			_hang_far_arm(input)
	if guard_pose > 0.0 and _rig.has_bone(&"hand_back"):
		var shoulder: Vector2 = _global_pos.get(&"arm_back_upper", anchor_point)
		var guard_wrist := shoulder + aim * 12.7 + Vector2(0, 2)
		if input.forearm_brace:
			# Keep the elbow under the load and carry the longitudinal force along the forearm.
			guard_wrist = shoulder + Vector2(_brace_wrist.x + _brace_aim.x * absf(aim.x), _brace_wrist.y + aim.y * _brace_aim.y)
		if (input.melee_grip or (not input.forearm_brace and not weapon.is_empty())) and not _guard_firearm_stow.is_empty():
			# Keep the plate clear of the equipment carried by the other hand.
			var pelvis: Vector2 = _global_pos.get(&"hip", anchor_point)
			guard_wrist.y = minf(guard_wrist.y, pelvis.y - float(_guard_firearm_stow["brace_height"]))
		var response := _parry_reaction if input.shield_reaction >= 0.0 else _break_reaction
		var impulse := response * absf(input.shield_reaction) + _absorb_reaction * input.shield_absorption
		guard_wrist += Vector2(impulse.x, impulse.y)
		var guard_angle := (aim_angle * _brace_angle_aim + _brace_angle if input.forearm_brace else aim_angle * 0.3) + impulse.z
		if guard_pose < 1.0:
			# Blend from the solved regular wrist, keeping the same two-bone reach limits.
			_forward_kinematics()
			# Moderate the cubic peak while keeping the same raise and fold duration.
			var weight := lerpf(guard_pose, smoothstep(0.0, 1.0, guard_pose), 0.40)
			var regular_wrist: Vector2 = _global_pos[&"hand_back"]
			guard_wrist = regular_wrist.lerp(guard_wrist, weight)
			guard_angle = lerp_angle(_global_angle[&"hand_back"], guard_angle, weight)
		_reach_arm(&"arm_back_upper", guard_wrist, guard_angle)
		if input.forearm_brace:
			var wrist := _rig.bone(&"hand_back")
			wrist.rotation = lerp_angle(wrist.rotation, HAND_FOLLOWS_FOREARM, guard_pose)
	_rig.second_hand_on_weapon = not input.shield_forward and _second_hand_reaches(input, weapon)
	if not action_arms.is_empty():
		var w := smoothstep(0.0, 1.0, _action_w)
		for bone_name: StringName in action_arms.keys():
			_rig.bone(bone_name).rotation = lerp_angle(_rig.bone(bone_name).rotation, float(action_arms[bone_name]), w)
		# 手臂混的是角度，走的是弧線：槍跟著混好的手，不另外走直線，才不會中途離手。
		_forward_kinematics()
		weapon_root.position = _global_pos[&"hand_front"] + _rig.hand_grip_offset(&"hand_front").rotated(_global_angle[&"hand_front"])
		weapon_root.rotation = lerp_angle(weapon_root.rotation, action_weapon_angle, w)


## 空著的後手自然下垂、隨步伐輕擺。
const FREE_AIR_RATE := 7.0  ## 離地、落地時手臂換過去的速度（每秒）
const FREE_AIR_FALL := 260.0  ## 上升、下落到這個速度時手臂抬到底（像素／秒）
var _free_run := Vector3.INF
var _free_air := Vector3.INF
var _free_air_w := 0.0


func _read_free_arm() -> void:
	var free: Dictionary = (_motion["arms"] as Dictionary)["free"]
	for key: String in free:
		var values: Variant = free[key]
		if not (key in ["run", "air"] and values is Array and values.size() == 3 and values.all(func(v: Variant) -> bool: return v is float or v is int)):
			RigLibrary.report_once("free_arm:%s:%s" % [_rig.skin_id, key], "[HumanoidAnimator] %s 的 arms.free.%s 要是三個數字，這隻手照舊垂著。" % [_rig.skin_id, key])
		elif key == "run":
			_free_run = Vector3(values[0], values[1], values[2])
		else:
			_free_air = Vector3(values[0], values[1], values[2])


func _hang_far_arm(input: RigInput) -> void:
	var far_hang := _far_arm_hang()
	var far_swing := sin(_arm_phase() + PI) * _arm_swing(input)
	if far_hang == _far_arm_tuck:  # 藏在身體後面的手，擺動也不探出去（只露出一隻沒有前臂的手，比不擺更糟）
		far_swing = clampf(far_swing, -_far_arm_swing_limit, _far_arm_swing_limit)
		# 跑步時上身前傾、肩膀跟著往前：依現在的肩與髖重算，手才留在髖的正後方
		var far_reach := _rig.rest(&"arm_back_lower").length() + _rig.rest(&"hand_back").length()
		var far_forward := float(_global_pos[&"leg_front_upper"].x) - float(_global_pos[&"arm_back_upper"].x)
		far_hang.x = -asin(clampf(far_forward / far_reach, -0.6, 0.6)) - FAR_ARM_ELBOW * 0.5 - float(_global_angle.get(_rig.parent_of(&"arm_back_upper"), 0.0))
	var upper := far_hang.x + far_swing
	var lower := far_hang.y - _arm_run_bend(input)
	if _free_run.is_finite():
		var run := smoothstep(0.45, 0.85, absf(input.velocity.x) / maxf(1.0, input.run_speed)) * (1.0 - _squat_arm_weight())
		upper = lerpf(upper, _free_run.x + sin(_arm_phase() + PI) * _free_run.z, run)
		lower = lerpf(lower, _free_run.y, run)
	if _free_air.is_finite():
		var air := smoothstep(0.0, 1.0, _free_air_w)
		upper = lerpf(upper, _free_air.x - _free_air.z * clampf(input.velocity.y / FREE_AIR_FALL, -1.0, 1.0), air)
		lower = lerpf(lower, _free_air.y, air)
	_set_rotation(&"arm_back_upper", upper)
	_set_rotation(&"arm_back_lower", lower)
	_set_rotation(&"hand_back", HAND_FOLLOWS_FOREARM + _squat_hand_droop(5) + float((_motion["arms"] as Dictionary)["far_wrist"]))  # 一直拿著東西的那隻手（裁的尺）


## 槍口往下時兩隻手肘都留在身邊：先沿著槍的方向往前伸（最多 room，彈道不變），還不夠才把槍移到身體前面，槍口角度不動。
## 站著時先繞著肩膀往前抬，再往前平移；蹲著時（low）高度不動、只平移，槍口才不會戳到地。
func _elbow_beside(input: RigInput, grip: Vector2, angle: float, room: float, low: bool) -> Vector2:
	if _elbow_excess(input, grip, angle) <= 0.0:
		return grip
	grip = _slide_elbow_in(input, grip, angle, Vector2.RIGHT.rotated(angle), room)
	if not low:
		var pivot: Vector2 = _global_pos[&"arm_front_upper"] + _rig.hand_grip_offset(&"hand_front").rotated(angle)
		grip = pivot + (grip - pivot).rotated(-maxf(0.0, _elbow_excess(input, grip, angle)))
	return _slide_elbow_in(input, grip, angle, Vector2.RIGHT, _forward_room(input, grip, angle))


## 握把往 way 最少要移多少，手肘才回到上限以內；移到 room 還不夠就停在 room。
func _slide_elbow_in(input: RigInput, grip: Vector2, angle: float, way: Vector2, room: float) -> Vector2:
	if _elbow_excess(input, grip, angle) <= 0.0:
		return grip
	var near := 0.0
	var far := maxf(room, 0.0)
	if _elbow_excess(input, grip + way * far, angle) <= 0.0:
		for i in 6:
			var half := (near + far) * 0.5
			if _elbow_excess(input, grip + way * half, angle) > 0.0:
				near = half
			else:
				far = half
	return grip + way * far


## 槍還能往身體前面平移多少，兩隻手都還握得到。
func _forward_room(input: RigInput, grip: Vector2, angle: float) -> float:
	var room := INF
	for chain: Array in ARM_CHAINS:
		var hand: StringName = chain[2]
		var arm := limb_of(chain[0])
		if arm == null or (hand == &"hand_back" and (not input.two_handed or input.shield_forward)):
			continue
		var fore := _to_foregrip if hand == &"hand_back" else Vector2.ZERO
		var wrist: Vector2 = grip + (fore - _rig.hand_grip_offset(hand)).rotated(angle) - _global_pos[chain[0]]
		var length := arm.length_upper + arm.length_lower - 0.01
		room = minf(room, sqrt(maxf(0.0, length * length - wrist.y * wrist.y)) - wrist.x)
	return maxf(room, 0.0)


## 槍握在 grip、朝 angle 時，頂得比較後面的那隻上臂超過上限多少弧度。
func _elbow_excess(input: RigInput, grip: Vector2, angle: float) -> float:
	var worst := -INF
	for chain: Array in ARM_CHAINS:
		var hand: StringName = chain[2]
		var arm := limb_of(chain[0])
		if arm == null or (hand == &"hand_back" and (not input.two_handed or input.shield_forward)):
			continue
		var fore := _to_foregrip + input.support_hand if hand == &"hand_back" else Vector2.ZERO
		var wrist: Vector2 = grip + (fore - _rig.hand_grip_offset(hand)).rotated(angle) - _global_pos[chain[0]]
		var distance := clampf(wrist.length(), 0.01, arm.length_upper + arm.length_lower - 0.01)
		var bend := acos(clampf((arm.length_upper * arm.length_upper + distance * distance - arm.length_lower * arm.length_lower) / (2.0 * arm.length_upper * distance), -1.0, 1.0))
		worst = maxf(worst, wrist.angle() + bend - PI * 0.5 - asin(ELBOW_BEHIND))
	return worst


## 握把從 grip 移到離前肩 (x, y) 的地方，weight 是移了幾成；手搆不到就停在搆得到的地方。
func _held_at(grip: Vector2, x: float, y: float, weight: float, angle: float) -> Vector2:
	var shoulder: Vector2 = _global_pos.get(&"arm_front_upper", grip)
	return _fit_guard_grip(grip.lerp(shoulder + Vector2(x, y), smoothstep(0.0, 1.0, weight)), angle)


## Keep the firearm on the actual palm even when an extreme pose reaches the
## arm's limit. The wrist must lie in the two-bone chain's reachable annulus.
func _fit_guard_grip(grip: Vector2, angle: float) -> Vector2:
	if not (_global_pos.has(&"arm_front_upper") and _rig.has_bone(&"arm_front_lower") and _rig.has_bone(&"hand_front")):
		return grip
	var shoulder: Vector2 = _global_pos[&"arm_front_upper"]
	var palm_offset := _rig.hand_grip_offset(&"hand_front").rotated(angle)
	var wrist_offset := grip - palm_offset - shoulder
	var upper := _rig.rest(&"arm_front_lower").length()
	var lower := _rig.rest(&"hand_front").length()
	var distance := wrist_offset.length()
	var limit := clampf(distance, absf(upper - lower) + 0.01, upper + lower - 0.01)
	var direction := wrist_offset / distance if distance > 0.001 else Vector2.DOWN
	return shoulder + direction * limit + palm_offset


## If retracting along the aim stops at a folded elbow, lift the gun and let the
## hands move sideways around that fold. The barrel keeps its original angle.
func _lift_crouched_grip(input: RigInput, weapon: Dictionary, grip: Vector2, angle: float, lift: float) -> Vector2:
	var min_x := -INF
	var max_x := INF
	for chain: Array in ARM_CHAINS:
		var hand: StringName = chain[2]
		if hand == &"hand_back" and (not input.two_handed or input.shield_forward):
			continue
		if not (_rig.has_bone(chain[0]) and _rig.has_bone(chain[1]) and _rig.has_bone(hand)):
			continue
		var fore := (RigLibrary.vec2(weapon.get("foregrip")) - RigLibrary.vec2(weapon.get("grip"))) * _rig.weapon_scale() if hand == &"hand_back" else Vector2.ZERO
		var wrist: Vector2 = grip + (fore - _rig.hand_grip_offset(hand)).rotated(angle) - _global_pos[chain[0]]
		var upper := _rig.rest(chain[1]).length()
		var lower := _rig.rest(hand).length()
		var lifted_y := wrist.y - lift
		var extended := upper + lower - 0.01
		var range_x_squared := extended * extended - lifted_y * lifted_y
		if range_x_squared < 0.0:
			return grip
		var range_x := sqrt(range_x_squared)
		min_x = maxf(min_x, -range_x - wrist.x)
		max_x = minf(max_x, range_x - wrist.x)
		var folded := absf(upper - lower) + 0.01
		var nearest_y := clampf(0.0, lifted_y, wrist.y)
		var separation_squared := folded * folded - nearest_y * nearest_y
		if separation_squared > 0.0:
			var separation := sqrt(separation_squared)
			if wrist.x >= 0.0:
				min_x = maxf(min_x, separation - wrist.x)
			else:
				max_x = minf(max_x, -separation - wrist.x)
	return grip + Vector2(clampf(0.0, min_x, max_x), -lift) if min_x <= max_x else grip


## 骨盆與肩膀各轉多少（NE-597）：只挪兩側關節的前後位置，手腳的 IK 會接上。
func _turn_body(wanted: Vector2, blend: float) -> void:
	if wanted == Vector2.ZERO and _yaw == Vector2.ZERO:
		return
	_yaw = _yaw.lerp(wanted, blend)
	if _yaw.length_squared() < 0.000001:
		_yaw = Vector2.ZERO
	for level in 2:
		for side in 2:
			var bone := _rig.bone(YAW_JOINTS[level][side])
			if bone != null:
				bone.position = _rig.rest(YAW_JOINTS[level][side]) + Vector2(sin(_yaw[level]) * YAW_DEPTH[level] * (1.0 if side == 0 else -1.0), 0.0)


## 揮刀時頭相對腳下往前衝的速度（上一格的）：頭髮與衣襬靠它甩出去，停下來才盪回來。
func _head_rush(delta: float, input: RigInput) -> float:
	var x: float = (_global_pos.get(&"head", Vector2.ZERO) as Vector2).x
	var rush := (x - _head_x) / maxf(delta, 0.001) * WHIP_HAIR if input.melee_flow and not is_nan(_head_x) else 0.0
	_head_x = x
	return rush


## 近戰招式的身體動作（NE-277）：踏步、壓低、轉身疊加在姿勢上，不是只有手臂在動。
func _apply_melee_body(input: RigInput, target: Dictionary) -> void:
	if input.melee_body == Vector3.ZERO or input.dead:
		return
	target[&"_hip_x"] = float(target.get(&"_hip_x", 0.0)) + input.melee_body.x
	target[&"_hip_y"] = float(target.get(&"_hip_y", 0.0)) + input.melee_body.y
	if _rig.has_bone(&"chest"):
		target[&"chest"] = float(target.get(&"chest", _angles.get(&"chest", 0.0))) + input.melee_body.z


## 近戰招式的武器路徑（NE-277）：前手的掌心去追「肩膀＋路徑方向×距離」那一點，手的角度跟著武器；
## 權重沒滿（進出招式）時和原本的姿勢混合，不會跳位。
func _solve_melee_path(input: RigInput) -> void:
	if input.melee_path_w <= 0.001 or not (_rig.has_bone(&"arm_front_upper") and _rig.has_bone(&"arm_front_lower") and _rig.has_bone(&"hand_front")):
		return
	# 肩膀的位置與上一節的角度在 _solve_arms 之前就算好了（手臂 IK 不會動到軀幹），不用再整副重算；之後 update 會整副重算一次。
	var chain: Array = ARM_CHAINS[0]
	var before: Array[float] = []
	for bone_name: StringName in chain:
		before.append(_rig.bone(bone_name).rotation)
	var weapon := input.melee_path_weapon + input.melee_hand_turn
	var shoulder: Vector2 = _global_pos[&"arm_front_upper"]
	var grip: Vector2 = shoulder + Vector2.from_angle(input.melee_path_angle) * input.melee_path_reach
	var w := smoothstep(0.0, 1.0, input.melee_path_w)
	if input.melee_grip and input.melee_ready.is_finite():
		# 有待機拿法時，進出招式內插的是「手要去的位置與角度」再解一次 IK（NE-488）：
		# 兩個 IK 解的骨頭角度直接內插，手會離開兩條路徑、在收招最後幾格晃一下。
		var ready_grip := shoulder + Vector2(input.melee_ready.x + sin(_phase) * _arm_swing(input), input.melee_ready.y).rotated(_global_angle.get(&"chest", 0.0))
		var hand_angle := lerp_angle(input.melee_ready.z + input.melee_hand_turn, weapon, w)
		var target := ready_grip.lerp(grip, w)
		_reach_arm(&"arm_front_upper", target - _rig.hand_grip_offset(&"hand_front").rotated(hand_angle), hand_angle)
		for bone_name: StringName in chain:
			_rig.bone(bone_name).rotation = wrapf(_rig.bone(bone_name).rotation, -PI, PI)
		return
	_reach_arm(&"arm_front_upper", grip - _rig.hand_grip_offset(&"hand_front").rotated(weapon), weapon)
	for i in chain.size():
		var bone := _rig.bone(chain[i])
		# IK 算出來的是兩個方向角相減，可能超出 ±π（同一個姿勢、轉了一圈）；包回來，插值與關節檢查才不會繞遠路。
		bone.rotation = wrapf(lerp_angle(before[i], bone.rotation, w), -PI, PI)


## 指定一隻手接觸骨架空間的目標；固定骨長，搆不到便保留整條手臂。
## lean_limit > 0 時，差一點搆不到就讓上身往目標傾（最多這個角度），和人伸手去拿桌上東西一樣；還是不夠才回報搆不到。
## 手肘會高過下巴、前臂會橫過臉時，手停在最近的合理位置並回報沒碰到（ArmLimits）；本來就要碰頭的動作傳 over_face。
func place_hand(which: StringName, target: Vector2, hand_angle: float, weight := 1.0, contact_offset: Variant = null, lean_limit := 0.0, over_face := false) -> bool:
	if (which != &"front" and which != &"back") or not target.is_finite() or not is_finite(hand_angle) or not is_finite(weight):
		return false
	if contact_offset != null and (typeof(contact_offset) != TYPE_VECTOR2 or not (contact_offset as Vector2).is_finite()):
		return false
	var chain: Array = ARM_CHAINS[0 if which == &"front" else 1]
	for name: StringName in chain:
		if not _rig.has_bone(name):
			return false
	if not _global_pos.has(chain[0]):
		return false
	var offset: Vector2 = _rig.hand_grip_offset(chain[2]) if contact_offset == null else contact_offset
	var asked := hand_angle
	if which == &"back":
		_slide_far_shoulder(target, offset, asked, clampf(weight, 0.0, 1.0))
	hand_angle = _palm_angle(chain, target, offset, asked)
	var wrist := target - offset.rotated(hand_angle)
	var upper := _rig.rest(chain[1]).length()
	var lower := _rig.rest(chain[2]).length()
	var distance := wrist.distance_to(_global_pos[chain[0]])
	var blend := clampf(weight, 0.0, 1.0)
	var side := 0 if which == &"front" else 1
	var caught := _arm_caught(side, blend)
	var touching := blend > 0.999 and caught >= 1.0
	if distance > upper + lower - 0.01 and lean_limit > 0.0:
		var lean := _lean_to_reach(chain[0], wrist, upper + lower - LEAN_MARGIN, lean_limit)
		_lean_chest(side, lean * blend, lean_limit, touching)
		if lean == 0.0:
			_arm_missed[side] = _time
			_arm_missed_at[side] = blend
			return false
		# 傾到一半時還差一截：手臂先朝目標伸到底，權重滿了剛好碰到。
		var shoulder: Vector2 = _global_pos[chain[0]]
		hand_angle = _palm_angle(chain, target, offset, asked)
		wrist = target - offset.rotated(hand_angle)
		wrist = shoulder + (wrist - shoulder).limit_length(upper + lower - LEAN_MARGIN)
		distance = wrist.distance_to(shoulder)
	elif lean_limit > 0.0:
		var least := absf(upper - lower) + LEAN_MARGIN
		if _lean_chest(side, _lean_for_elbow(chain[0], wrist, lean_limit) * blend, lean_limit, touching and distance < least):
			hand_angle = _palm_angle(chain, target, offset, asked)
			wrist = target - offset.rotated(hand_angle)
			distance = wrist.distance_to(_global_pos[chain[0]])
			if distance > upper + lower - LEAN_MARGIN:  # 上身正在站直，這一格剛好差一點點：手跟著伸到底，不放掉
				wrist = _global_pos[chain[0]] + (wrist - (_global_pos[chain[0]] as Vector2)).limit_length(upper + lower - LEAN_MARGIN)
				distance = upper + lower - LEAN_MARGIN
		# 上身還沒讓夠時手先停在旁邊，不能整條手臂放掉再接回來
		if _lean_shown[side] != 0.0 and distance < least:
			wrist = _global_pos[chain[0]] + (wrist - (_global_pos[chain[0]] as Vector2)).normalized() * least
			distance = least
	# 拒絕 IK 自動夾住而假裝接觸；保持兩段骨長，也避免完全打直的奇異點。
	if distance > upper + lower - 0.01 or distance < absf(upper - lower) + 0.01:
		return false
	var touched := true
	if not over_face and _global_pos.has(&"head"):
		var head: Vector2 = _global_pos[&"head"]
		var up := (head - (_global_pos[&"hip"] as Vector2)).normalized()
		var cleared := ArmLimits.clear_wrist(_global_pos[chain[0]], wrist, upper, lower, head, float(_global_angle.get(&"head", 0.0)), up)
		touched = cleared.distance_to(wrist) <= ArmLimits.MOVED
		wrist = cleared
	var before_upper := _rig.bone(chain[0]).rotation
	var before_lower := _rig.bone(chain[1]).rotation
	var before_hand := _rig.bone(chain[2]).rotation
	_reach_arm(chain[0], wrist, hand_angle)
	if lean_limit > 0.0:
		blend *= smoothstep(0.0, 1.0, caught)
	_rig.bone(chain[0]).rotation = wrapf(lerp_angle(before_upper, _rig.bone(chain[0]).rotation, blend), -PI, PI)
	_rig.bone(chain[1]).rotation = wrapf(lerp_angle(before_lower, _rig.bone(chain[1]).rotation, blend), -PI, PI)
	_rig.bone(chain[2]).rotation = wrapf(lerp_angle(before_hand, _rig.bone(chain[2]).rotation, blend), -PI, PI)
	_forward_chain(chain)
	return touched


const LEAN_SPEED := 4.5  ## 一秒轉幾個 limit
const LEAN_HOLD_SPEED := 3.0  ## 手已經碰著東西時可以轉快幾倍，手才不會脫開
const ARM_CATCH_TIME := 0.15  ## 本來搆不到、忽然搆得到時，手臂多久過去
var _lean_shown: Array[float] = [0.0, 0.0]
var _lean_before: Array[float] = [NAN, NAN]
var _lean_step: Array[float] = [0.0, 0.0]
var _lean_time: Array[float] = [-INF, -INF]
var _arm_missed: Array[float] = [-INF, -INF]  ## 最後一次搆不到是什麼時候
var _arm_missed_at: Array[float] = [0.0, 0.0]  ## 那時候手該伸到幾成


## 搆不到以後又搆得到，手臂接回去多少（0～1）：在該到位的那一刻剛好接上，早就該到位的就花 ARM_CATCH_TIME。
## 同一格裡先試一個搆不到的地方不算。
func _arm_caught(side: int, weight: float) -> float:
	if _arm_missed[side] == _time:
		return 1.0
	var by_time := (_time - _arm_missed[side]) / ARM_CATCH_TIME
	var by_weight := (weight - _arm_missed_at[side]) / maxf(0.001, 1.0 - _arm_missed_at[side])
	return clampf(maxf(by_time, by_weight), 0.0, 1.0)


## 為了一隻手讓上身轉多少：照身體轉得動的速度過去，需要的角度一格之間變了也不跳；同一格再算一次時只補差額，加起來不超過 limit。
## 剛開始伸手（上一格沒伸）直接照需要的角度。回傳這次有沒有真的轉。
func _lean_chest(side: int, more: float, limit: float, touching := false) -> bool:
	var passed := _time - _lean_time[side]
	if passed > 0.0:
		var fresh := passed > 0.1
		_lean_before[side] = NAN if fresh else _lean_shown[side]
		_lean_step[side] = passed * LEAN_SPEED * limit
		if fresh:
			_arm_missed[side] = -INF
		_lean_shown[side] = 0.0
		_lean_time[side] = _time
	var lean := clampf(_lean_shown[side] + more, -limit, limit)
	if is_finite(_lean_before[side]):
		var step := _lean_step[side] * (LEAN_HOLD_SPEED if touching else 1.0)
		lean = clampf(lean, _lean_before[side] - step, _lean_before[side] + step)
	var turn := lean - _lean_shown[side]
	_lean_shown[side] = lean
	if absf(turn) < 0.00001:
		return false
	_rig.bone(&"chest").rotation += turn
	if _rig.has_bone(&"neck"):
		_rig.bone(&"neck").rotation -= turn * LEAN_NECK_SHARE
	_forward_kinematics()
	return true


## 遠側的手放在身體前面時肩膀跟著往前送，手肘才不會從背後露出來；場景人物與過場演員才做（NpcAnimator）。
func _slide_far_shoulder(_target: Vector2, _offset: Vector2, _asked: float, _weight: float) -> void:
	pass


## sink 是膝蓋跟著彎、身體往下多少像素（骨架空間）；腳留在原地。
func bow(chest: float, head: float, sink := 0.0) -> void:
	if sink > 0.0:
		var feet: Array[Vector2] = []
		var turns: Array[float] = []
		for chain: Array in LEG_CHAINS:
			feet.append(_global_pos[chain[2]])
			turns.append(foot_angle(chain[2]))
		_rig.bone(&"hip").position.y += sink
		_forward_kinematics()
		for i in LEG_CHAINS.size():
			reach_leg(LEG_CHAINS[i][0], feet[i], turns[i])
	_rig.bone(&"chest").rotation += chest
	if _rig.has_bone(&"head"):
		_rig.bone(&"head").rotation += head
	_forward_kinematics()


## 手掌朝哪裡：預設照指定的角度。過場與場景人物另外限制手腕彎多少（NpcAnimator）。
func _palm_angle(_chain: Array, _target: Vector2, _offset: Vector2, hand_angle: float) -> float:
	return hand_angle


## 上身繞胸骨底端轉多少，肩膀到手腕的距離才剛好是 reach；超過 limit 或轉了也不夠近就回傳 0（不傾）。
const LEAN_MARGIN := 0.05
const LEAN_NECK_SHARE := 0.5
func _lean_to_reach(shoulder_bone: StringName, wrist: Vector2, reach: float, limit: float) -> float:
	if not _global_pos.has(&"chest") or not _hangs_from(shoulder_bone, &"chest"):
		return 0.0
	var pivot: Vector2 = _global_pos[&"chest"]
	var to_shoulder: Vector2 = _global_pos[shoulder_bone] - pivot
	var to_wrist := wrist - pivot
	var r := to_shoulder.length()
	var d := to_wrist.length()
	if r < 0.01 or d < 0.01:
		return 0.0
	var need := (d * d + r * r - reach * reach) / (2.0 * r * d)
	if need > 1.0:
		return 0.0
	var between := to_shoulder.angle_to(to_wrist)
	var lean := signf(between) * (absf(between) - acos(maxf(need, -1.0)))
	return lean if absf(lean) <= limit else 0.0


## 手要放的地方讓上臂往後折過頭時，上身讓開多少；預設不讓。
func _lean_for_elbow(_shoulder_bone: StringName, _wrist: Vector2, _limit: float) -> float:
	return 0.0


func _hangs_from(bone_name: StringName, ancestor: StringName) -> bool:
	var parent := _rig.parent_of(bone_name)
	while parent != &"" and parent != ancestor:
		parent = _rig.parent_of(parent)
	return parent == ancestor


## 雙手近戰武器的後手握點；保留原本的可達範圍判斷。
func place_second_hand(target: Vector2, hand_angle: float, nearest := SECOND_HAND_MIN) -> bool:
	if not (_rig.has_bone(&"arm_back_upper") and _rig.has_bone(&"arm_back_lower") and _rig.has_bone(&"hand_back")) or not _global_pos.has(&"arm_back_upper"):
		return false
	var reach := _rig.rest(&"arm_back_lower").length() + _rig.rest(&"hand_back").length()
	var distance: float = (target - (_global_pos[&"arm_back_upper"] as Vector2)).length()
	if distance > reach * SECOND_HAND_REACH or distance < reach * nearest:
		return false
	_reach_arm(&"arm_back_upper", target - _rig.shaft_grip_offset(&"hand_back").rotated(hand_angle), hand_angle)
	for bone_name: StringName in ARM_CHAINS[1]:
		_rig.bone(bone_name).rotation = wrapf(_rig.bone(bone_name).rotation, -PI, PI)
	_forward_chain(ARM_CHAINS[1])
	return true


const PULLED_HAND_AHEAD := 9.0  ## 往回收時掌心最少留在肩膀前面多少，再往後手肘會翻到背後

## 前手連著武器往回收（NE-677）：掌心放到 target，手臂伸不到、收不下的距離停在做得到的地方。
func pull_front_hand(target: Vector2, hand_angle: float) -> bool:
	if limb_of(&"arm_front_upper") == null or not _global_pos.has(&"arm_front_upper"):
		return false
	var shoulder: Vector2 = _global_pos[&"arm_front_upper"]
	var reach := _rig.rest(&"arm_front_lower").length() + _rig.rest(&"hand_front").length()
	var palm := _rig.hand_grip_offset(&"hand_front").rotated(hand_angle)
	target.x = maxf(target.x, minf(shoulder.x + PULLED_HAND_AHEAD, (_global_pos[&"hand_front"] as Vector2).x + palm.x))
	var wrist := target - palm - shoulder
	var kept := clampf(wrist.length(), reach * SECOND_HAND_MIN, reach * SECOND_HAND_REACH)
	_reach_arm(&"arm_front_upper", shoulder + wrist.normalized() * kept, hand_angle)
	for bone_name: StringName in ARM_CHAINS[0]:
		_rig.bone(bone_name).rotation = wrapf(_rig.bone(bone_name).rotation, -PI, PI)
	_forward_chain(ARM_CHAINS[0])
	return true


## 只重算一條骨鏈（由根往末端）的位置快取：父骨頭的快取要是新的。比整副重算便宜很多（只有三根骨頭）。
func _forward_chain(chain: Array) -> void:
	for bone_name: StringName in chain:
		var parent := _rig.parent_of(bone_name)
		var parent_angle: float = _global_angle.get(parent, 0.0)
		_global_angle[bone_name] = parent_angle + _rig.bone(bone_name).rotation
		_global_pos[bone_name] = (_global_pos.get(parent, Vector2.ZERO) as Vector2) + _rig.bone(bone_name).position.rotated(parent_angle)


## 後手要不要去握近戰武器的桿子：有要求、手上不是槍、而且那一點在手臂搆得到的範圍裡（留一點彎度，手肘不打直）。
func _second_hand_reaches(input: RigInput, weapon: Dictionary) -> bool:
	if not input.melee_second or not weapon.is_empty() or input.dead:
		return false
	if not (_rig.has_bone(&"arm_back_upper") and _rig.has_bone(&"arm_back_lower") and _rig.has_bone(&"hand_back")):
		return false
	var reach := _rig.rest(&"arm_back_lower").length() + _rig.rest(&"hand_back").length()
	var distance: float = (input.melee_second_target - (_global_pos[&"arm_back_upper"] as Vector2)).length()
	return distance <= reach * SECOND_HAND_REACH and distance >= reach * input.melee_second_near


## 空著垂下的遠側手臂要藏在身體後面：側面看一個站著的人，遠側的手被髖擋住。垂放角度依這副骨架量出來——
## 讓遠側手腕落在髖關節（腿的中心）正後方。固定角度做不到：肩與髖的前後距離每個角色不同，手會從髖的前緣或後緣探出來，
## 只看得到一隻沒有前臂的手，像同一側長了兩隻手。回傳 (上臂, 前臂) 的角度；量不出來時回傳 INF，沿用資料的角度。
var _far_arm_tuck := Vector2.INF
var _far_arm_swing_limit := INF
const FAR_ARM_BODY_SHARE := 0.75
const FAR_ARM_HAND := 1.5
const FAR_ARM_ELBOW := -0.08
func _measure_far_arm_tuck() -> Vector2:
	for bone_name: StringName in [&"arm_back_upper", &"arm_back_lower", &"hand_back", &"leg_front_upper"]:
		if not _global_pos.has(bone_name):
			return Vector2.INF
	var reach := _rig.rest(&"arm_back_lower").length() + _rig.rest(&"hand_back").length()
	if reach < 1.0:
		return Vector2.INF
	var forward := float(_global_pos[&"leg_front_upper"].x) - float(_global_pos[&"arm_back_upper"].x)
	# 擺動時手也要留在身體後面：手腕離髖中心不超過「身體半寬減掉半個手掌」。半寬用肩到髖中心的前後距離估（背在肩的位置）。
	_far_arm_swing_limit = asin(clampf(maxf(absf(forward) * FAR_ARM_BODY_SHARE - FAR_ARM_HAND, 0.0) / reach, 0.0, 0.6))
	return Vector2(-asin(clampf(forward / reach, -0.6, 0.6)) - FAR_ARM_ELBOW * 0.5, FAR_ARM_ELBOW)


## 空手時遠側手臂的垂放角度：動作資料自己寫了 arms.hang 的角色用資料的，其他角色用量出來的藏手角度。
func _far_arm_hang() -> Vector2:
	var hang := _standing_arm_hang()
	var default_hang: Array = (DEFAULT_MOTION["arms"] as Dictionary)["hang"]
	var far := Vector2(float(hang[2]), float(hang[3]))
	if _far_arm_tuck.is_finite() and is_equal_approx(float(hang[2]), float(default_hang[2])) and is_equal_approx(float(hang[3]), float(default_hang[3])):
		far = _far_arm_tuck
	var w := _squat_arm_weight()
	if w > 0.0:
		far = Vector2(lerp_angle(far.x, float(_squat_arms[2]), w), lerp_angle(far.y, float(_squat_arms[3]), w))
	return far


## 空手時四段手臂的垂放角度（動作資料 arms.hang）；資料不是四個數字時用預設值。
func _arm_hang() -> Array:
	var hang := _standing_arm_hang()
	var w := _squat_arm_weight()
	if w <= 0.0:
		return hang
	for i in 4:
		_hang_blend[i] = lerp_angle(float(hang[i]), float(_squat_arms[i]), w)
	return _hang_blend


func _standing_arm_hang() -> Array:
	var hang: Variant = (_motion["arms"] as Dictionary).get("hang")
	if typeof(hang) == TYPE_ARRAY and (hang as Array).size() >= 4:
		return hang
	return (DEFAULT_MOTION["arms"] as Dictionary)["hang"]


## 空手雙腳蹲時手臂往膝上放的程度（0＝照常垂放）。
func _squat_arm_weight() -> float:
	return smoothstep(0.0, 1.0, _squat_support) if _squat_arms.size() >= 4 else 0.0


## 空手蹲時手腕放鬆、手往下垂的角度；4 是前手、5 是後手，沒寫就順著前臂。
func _squat_hand_droop(index: int) -> float:
	return float(_squat_arms[index]) * _squat_arm_weight() if _squat_arms.size() > index else 0.0


static func _finite_or(value: Variant, fallback: Variant) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	return float(fallback)


## crouch.squat.arms：四個或六個有限的角度才採用；格式不對時記錄是哪個角色並沿用原本的垂放。
static func _read_squat_arms(squat: Variant, skin_id: String) -> Array:
	if not squat is Dictionary or not (squat as Dictionary).has("arms"):
		return []
	var arms: Variant = (squat as Dictionary)["arms"]
	var valid: bool = arms is Array and (arms as Array).size() in [4, 6]
	if valid:
		for value: Variant in arms:
			valid = valid and (value is float or value is int) and is_finite(float(value))
	if not valid:
		RigLibrary.report_once("motion.crouch.squat.arms:" + skin_id,
				"[HumanoidAnimator] art/motion/%s.json: crouch.squat.arms 要是四個或六個有限的角度；蹲下時手臂沿用原本的垂放。" % skin_id)
		return []
	return arms


## block.brace：逐項讀取，缺漏或不是有限數字的那一項沿用預設並記錄是哪個角色的哪一項。
func _read_brace(brace: Variant, skin_id: String) -> void:
	var defaults: Dictionary = (DEFAULT_MOTION["block"] as Dictionary)["brace"]
	var source: Dictionary = brace if brace is Dictionary else {}
	_brace_wrist = _brace_pair(source, defaults, "wrist", skin_id)
	_brace_aim = _brace_pair(source, defaults, "aim", skin_id)
	_brace_angle = _brace_number(source, defaults, "angle", skin_id)
	_brace_angle_aim = _brace_number(source, defaults, "angle_aim", skin_id)
	_brace_hip_drop = _brace_number(source, defaults, "hip_drop", skin_id)
	_brace_head = _brace_number(source, defaults, "head", skin_id)


static func _brace_number(source: Dictionary, defaults: Dictionary, key: String, skin_id: String) -> float:
	var value: Variant = source.get(key, defaults[key])
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	RigLibrary.report_once("motion.block.brace.%s:%s" % [key, skin_id], "[HumanoidAnimator] art/motion/%s.json: block.brace.%s 不是有限數字，沿用預設。" % [skin_id, key])
	return float(defaults[key])


static func _brace_pair(source: Dictionary, defaults: Dictionary, key: String, skin_id: String) -> Vector2:
	var value: Variant = source.get(key, defaults[key])
	var valid: bool = value is Array and (value as Array).size() == 2
	if valid:
		for item: Variant in value:
			valid = valid and (item is float or item is int) and is_finite(float(item))
	if valid:
		return Vector2(float(value[0]), float(value[1]))
	RigLibrary.report_once("motion.block.brace.%s:%s" % [key, skin_id], "[HumanoidAnimator] art/motion/%s.json: block.brace.%s 要是兩個有限數字，沿用預設。" % [skin_id, key])
	var fallback: Array = defaults[key]
	return Vector2(float(fallback[0]), float(fallback[1]))


## 空手時上臂的擺幅：跟著水平速度從 0 增加到 arms.swing（半速就擺滿），站著不擺。
func _arm_swing(input: RigInput) -> float:
	return float((_motion["arms"] as Dictionary).get("swing", 0.0)) * clampf(absf(input.velocity.x) / maxf(1.0, input.run_speed) * 2.0, 0.0, 1.0)


## 空手跑步時手肘多彎的角度：半速（走路）以下不彎，接近滿速時到 arms.run_bend。
func _arm_run_bend(input: RigInput) -> float:
	return float((_motion["arms"] as Dictionary)["run_bend"]) * smoothstep(0.5, 0.9, absf(input.velocity.x) / maxf(1.0, input.run_speed))


## 兩段骨頭的 IK：手肘朝下彎，目標超出臂長時手臂伸直指向目標。hand_angle 為手部最終角度（骨架空間）。
func _reach_arm(upper: StringName, target: Vector2, hand_angle: float) -> void:
	var limb := limb_of(upper)
	if limb == null:
		return
	var shoulder: Vector2 = _global_pos[upper]
	var length_upper := limb.length_upper
	var length_lower := limb.length_lower
	var to_target := target - shoulder
	var distance := clampf(to_target.length(), 0.01, length_upper + length_lower - 0.01)
	var base := to_target.angle()
	var cos_alpha := clampf((length_upper * length_upper + distance * distance - length_lower * length_lower) / (2.0 * length_upper * distance), -1.0, 1.0)
	var upper_dir := base + acos(cos_alpha)
	var elbow := shoulder + Vector2.RIGHT.rotated(upper_dir) * length_upper
	var lower_dir := (target - elbow).angle()
	# 骨頭靜止時沿 +Y（角度 PI/2），所以骨頭的累積旋轉 = 方向角 - PI/2。
	var upper_global := upper_dir - PI * 0.5
	var lower_global := lower_dir - PI * 0.5
	limb.upper.rotation = upper_global - limb_angle(limb)
	limb.lower.rotation = lower_global - upper_global
	limb.tip.rotation = hand_angle - lower_global


## 趴在地上的動作（def.lying，NE-604）：腿照寫好的角度拖著，不走步態、不把腳放回地面。
var _action_lying := false


## 正在做趴在地上的動作。
func is_lying() -> bool:
	return _action_lying and _action_w > 0.0



## 空中招（def.air_legs）著地後，寫好的腿姿每秒放掉多少；def.land_kick 是著地那一格給落地吸收彈簧的初速。
const AIR_LEGS_RELEASE := 14.0


## 專屬動作：把目前進度的骨頭角度（keys 之間緩動內插）依權重混進目標姿勢；沒有動作時權重淡出到 0。
func _apply_action(delta: float, input: RigInput, target: Dictionary) -> void:
	if input.dead:
		_action_w = 0.0
		_action_pose.clear()
		_action_skip_ik = false
		_action_droop = {}
		_action_weapon_angle = NAN
		return
	var def: Dictionary = {}
	if input.action != &"":
		var actions: Variant = RigLibrary.load_json(ACTIONS_PATH).get("actions", {})
		if typeof(actions) == TYPE_DICTIONARY and (actions as Dictionary).has(str(input.action)):
			def = (actions as Dictionary)[str(input.action)]
		else:
			RigLibrary.report_once("action:" + str(input.action), "[HumanoidAnimator] %s 沒有專屬動作「%s」" % [ACTIONS_PATH, input.action])
	if def.is_empty():
		_action_plants = false
		if not _action_droop.is_empty():
			_action_droop = {}
		# 近戰被打斷：和招式路徑同一個權重淡出（NE-488）；其他動作照舊每秒 10 淡出。
		_action_w = minf(_action_w, input.melee_clip_weight) if input.melee_clip_weight >= 0.0 else move_toward(_action_w, 0.0, 10.0 * delta)
	else:
		_action_skip_ik = bool(def.get("skip_ik", false))
		_action_droop = def.get("droop", {})
		_action_air_legs = bool(def.get("air_legs", false))
		_action_lying = bool(def.get("lying", false))
		_action_plants = bool(def.get("plant", false))
		_action_land_kick = float(def.get("land_kick", 0.0))
		_action_sharpness = clampf(float(def.get("sharpness", POSE_SHARPNESS)), POSE_SHARPNESS, 120.0)
		_action_weapon_angle = float(def["weapon_angle"]) if def.has("weapon_angle") else NAN
		if input.melee_pull > 0.0:
			_action_sharpness = input.melee_pull
		if input.melee_clip_weight >= 0.0:
			_action_w = input.melee_clip_weight
		else:
			_action_w = 1.0 if _snap_action else move_toward(_action_w, 1.0, float(def.get("blend", 12.0)) * delta)
		_action_pose = _sample_action(def, clampf(input.action_t, 0.0, 1.0), input.action)
		if _action_pose.has(&"_weapon_angle"):  # 武器的角度也寫在 key 裡：撿起來、拔出來時跟著轉
			_action_weapon_angle = _action_pose[&"_weapon_angle"]
	if _action_w <= 0.0:
		return
	# 空中招寫的腿只在離地時算數；著地後約 0.07 秒內還給站姿，屈膝吸收的力道才看得到。
	if input.on_floor and _air_legs_w >= 1.0:
		_land_v += _action_land_kick
	_air_legs_w = move_toward(_air_legs_w, 0.0, AIR_LEGS_RELEASE * delta) if input.on_floor else 1.0
	for key: Variant in _action_pose.keys():
		var bone_name := StringName(str(key))
		var goal: float = _action_pose[key]
		if _action_air_legs and str(key).begins_with("leg_"):
			target[bone_name] = lerp_angle(float(target.get(bone_name, _angles.get(bone_name, 0.0))), goal, _action_w * _air_legs_w)
			continue
		if BODY_KEYS.has(bone_name):
			target[bone_name] = lerpf(float(target.get(bone_name, 0.0)), goal, _action_w)
		else:
			target[bone_name] = lerp_angle(float(target.get(bone_name, _angles.get(bone_name, 0.0))), goal, _action_w)


## 動作在進度 t 的各骨頭角度（含 _hip_x／_hip_y）：每根骨頭只看有寫到它的 key，之間用 smoothstep 內插，前後超出就停在端點。
## 每個動作的 key 整理成「每根骨頭一條軌跡」只做一次（快取在 _action_tracks，動作資料換了新的字典就重整），
## 每格只做內插；角色在出招時不再每格重新配置字典與陣列。
var _action_tracks: Dictionary = {}  # 動作名稱 → [bones, times: Array[PackedFloat64Array], values: Array[PackedFloat64Array], def, cubic: bool, stops: Array[PackedByteArray]]


func _sample_action(def: Dictionary, t: float, name: StringName = &"") -> Dictionary:
	var tracks: Array = _tracks_of(def, name)
	var bones: Array = tracks[0]
	var out: Dictionary = {}
	for i in bones.size():
		var times: PackedFloat64Array = tracks[1][i]
		var values: PackedFloat64Array = tracks[2][i]
		var last := times.size() - 1
		var value: float = values[last]
		if tracks[4]:
			out[bones[i]] = KeyCurve.sample(times, values, tracks[5][i], t)
			continue
		if t <= times[0]:
			value = values[0]
		else:
			for k in last:
				if t <= times[k + 1]:
					var span := maxf(0.0001, times[k + 1] - times[k])
					value = lerpf(values[k], values[k + 1], smoothstep(0.0, 1.0, (t - times[k]) / span))
					break
		out[bones[i]] = value
	return out


func _tracks_of(def: Dictionary, name: StringName) -> Array:
	var cached: Variant = _action_tracks.get(name)
	if cached is Array and is_same((cached as Array)[3], def):
		return cached
	var points: Dictionary = {}  # bone -> [[t, value], ...]（照 key 的順序）
	var order: Array = []
	for key_entry: Variant in def.get("keys", []):
		if typeof(key_entry) != TYPE_DICTIONARY:
			continue
		var k := key_entry as Dictionary
		var kt := float(k.get("t", 0.0))
		var values: Dictionary = (k.get("bones", {}) as Dictionary).duplicate() if typeof(k.get("bones", {})) == TYPE_DICTIONARY else {}
		for i in BODY_FIELDS.size():
			if k.has(BODY_FIELDS[i]):
				values[BODY_KEYS[i]] = k[BODY_FIELDS[i]]
		for bone: Variant in values.keys():
			if not points.has(bone):
				points[bone] = []
				order.append(bone)
			(points[bone] as Array).append([kt, float(values[bone]), 1 if bool(k.get("stop", false)) else 0])
	var bones: Array = []
	var times: Array = []
	var samples: Array = []
	var stops: Array = []
	for bone: Variant in order:
		var bone_name := StringName(str(bone))
		if not BODY_KEYS.has(bone_name) and not _rig.has_bone(bone_name):
			RigLibrary.report_once("action_bone:" + str(bone), "[HumanoidAnimator] %s 的動作用到不存在的骨頭：%s" % [ACTIONS_PATH, bone])
			continue
		var track_t := PackedFloat64Array()
		var track_v := PackedFloat64Array()
		var track_s := PackedByteArray()
		for point: Array in points[bone]:
			track_t.append(float(point[0]))
			track_v.append(float(point[1]))
			track_s.append(int(point[2]))
		bones.append(bone_name)
		times.append(track_t)
		samples.append(track_v)
		stops.append(track_s)
	# interp "cubic"（NE-488）：關鍵點之間速度連續（KeyCurve），只有 stop 的關鍵點與兩端停住；沒寫維持每段各自 smoothstep。
	var result := [bones, times, samples, def, str(def.get("interp", "")) == "cubic", stops]
	_action_tracks[name] = result
	return result


func _set_rotation(bone_name: StringName, value: float) -> void:
	var b := _rig.bone(bone_name)
	if b != null:
		b.rotation = value


# ---------------------------------------------------------------------------
# 4. 次級動態（衣襬、頭髮）
# ---------------------------------------------------------------------------

## 一個擺動的設定，建立時讀好；每格直接用，不再逐項查字典（NE-581）。
class SpringTune:
	var key: StringName
	var trail: float
	var lift: float
	var wind: float
	var own_wind: bool
	var wind_rate: float
	var wind_phase: float
	var wind_gust: float
	var rest: float
	var gain: float
	var droop: float
	var stiffness: float
	var damping: float
	var low: float
	var high: float
	var warps: bool

	func _init(spring_key: StringName, spring: Dictionary) -> void:
		key = spring_key
		trail = float(spring.get("trail", 1.0))
		lift = float(spring.get("lift", 1.0))
		wind = float(spring.get("wind", 1.0))
		own_wind = spring.has("wind_rate") or spring.has("wind_phase") or spring.has("wind_gust")
		wind_rate = float(spring.get("wind_rate", 1.0))
		wind_phase = float(spring.get("wind_phase", 0.0))
		wind_gust = float(spring.get("wind_gust", 0.0))
		rest = float(spring.get("rest", 0.0))
		gain = float(spring.get("gain", 0.5))
		droop = float(spring.get("droop", 0.0))
		stiffness = float(spring.get("stiffness", SPRING_STIFFNESS))
		damping = float(spring.get("damping", SPRING_DAMPING))
		low = float(spring.get("min", SPRING_MIN))
		high = float(spring.get("max", SPRING_MAX))
		warps = spring.has("warp")


func _update_springs(delta: float, v: Vector2, input: RigInput) -> void:
	# 往前跑時向後飄；下落時被氣流往上掀；上升時下垂。
	var trail := clampf(v.x / 220.0, -0.4, 1.0) * 0.9 + input.breeze
	var lift := clampf(v.y / 420.0, -0.3, 1.0) * 0.6
	var wind := sin(_time * WIND_RATE) * WIND_AMOUNT
	var steps := maxi(1, ceili(delta / (1.0 / 120.0)))
	var dt := delta / steps
	var pitch := maxf(0.0, float(_global_angle.get(&"head", 0.0)) - DROOP_FROM) if (posture_active() or not _action_droop.is_empty()) and not input.dead else 0.0
	if _snap_action:  # 骨頭還沒擺，頭朝哪裡先從這一格的角度加出來
		var head := 0.0
		for part: StringName in [&"hip", &"chest", &"neck", &"head"]:
			head += float(_angles.get(part, 0.0))
		pitch = maxf(0.0, head - DROOP_FROM)
	for spring in _spring_tunes:
		var bone_name := spring.key
		var breeze := wind
		if spring.own_wind:
			breeze = sin(_time * WIND_RATE * spring.wind_rate + spring.wind_phase) * WIND_AMOUNT
			breeze += sin(_time * WIND_RATE * spring.wind_rate * WIND_GUST_RATIO + spring.wind_phase * 1.7) * WIND_AMOUNT * spring.wind_gust
		var base := trail * spring.trail + lift * spring.lift + breeze * spring.wind
		if input.dead:
			base = 0.6
		var target := spring.rest + base * spring.gain + float(_spring_push.get(bone_name, 0.0))
		var droop := pitch * (spring.droop if _action_droop.is_empty() else float(_action_droop.get(str(bone_name), 0.0)))
		target -= droop
		var stiffness := spring.stiffness
		var damping := spring.damping
		var low := spring.low - droop
		var high := spring.high
		var velocity: float = 0.0 if _snap_action else _spring_velocity[bone_name]
		var angle: float = clampf(target, low, high) if _snap_action else _spring_angle[bone_name]
		for i in steps:
			velocity += ((target - angle) * stiffness - velocity * damping) * dt
			angle += velocity * dt
			if angle < low or angle > high:  # 撞到上下限就停在那裡，不帶著速度繼續頂（否則放開時會彈一大下）
				angle = clampf(angle, low, high)
				velocity = 0.0
		_spring_velocity[bone_name] = velocity
		_spring_angle[bone_name] = angle
		if spring.warps:
			_rig.set_sway(bone_name, angle)
