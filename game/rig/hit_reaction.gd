class_name HitReaction
extends RefCounted
## 中招的身體反應（NE-598）：只疊加在骨架原本的姿勢上，不佔用時間、不影響判定、硬直與擊退。設計見 design/15-combat-feel/HIT_REACTION.md。
##
## 內容全在 res://art/rigs/hit_reactions.json，時間的單位是格（60 格一秒）：
##   timing：rise 被打的部位幾格到位；late_hip、late_limb 骨盆與手腳晚幾格；limb_rise 手腳幾格到位；shake、shake_time 停頓中抖幾像素、幾格停下。
##   tiers：light／flinch／stagger 各自的 amount 幅度、hold 到位後停幾格、recover 幾格收回、over 收回時略過頭的比例、
##          arms 手脫開的程度（0～1）、steps 用哪一種腳步。
##         另有 cut（blocked 是這一下被裝甲擋下時的幅度，外觀自己有寫就照外觀）：沒把人打斷、但力道到了 feels 的一下（每一刀都算，子彈不算），上半身和槍照樣偏開，手不離開槍、腳不動（NE-676）。
##   steps：每一步是 [哪隻腳（0＝先動的那隻）, 第幾格起步, 走幾格, 落在站姿往受力方向幾像素]；踩著的腳固定在地上，人移動腳不跟著滑。
##   poses：「部位.方向」（head／body／leg、front／back）各兩個，連續挨打輪流用。骨頭是弧度（正＝往前彎），hip_x 沿受力方向、hip_y 往下（像素），
##          gun 槍口打偏的弧度，arm_front／arm_back 手脫開時 [上臂, 前臂] 的角度，gun_down 單手垂著時槍口朝下的弧度，step 指定腳步。
##   profiles：一種人的差異：amount、gun（槍偏多少的比例）、upper_only（只動上半身，不退步）、arms、joints（機械：關節錯位的弧度）；skins 指定外觀用哪一套。
##             重裝另外有：gun_up 槍往上彈時再乘多少（不蓋住臉）、recover 收回慢幾倍、steps 每一級改用哪種腳步、
##             blocked 被裝甲擋下時的幅度（真的打中不會比這個小）、plates 每片裝甲抖幾弧度。
## hit_zone：命中框寫著頭就是頭，不然看命中點在身體的多高。
##   parts：零件拼成的敵人（PartCreature）受擊時各關節錯開幾弧度、幾格停下；living 列出活的，其他都是機械。
## 沒有登記的外觀、資料壞掉時沒有這一層，動畫器退回原本的胸口後仰。

const PATH := "res://art/rigs/hit_reactions.json"
const TIERS: Array[String] = ["light", "flinch", "stagger"]
const CUT := "cut"
const BONES: Array[StringName] = [&"hip", &"chest", &"neck", &"head"]
enum { HIP, CHEST, NECK, HEAD, HIP_X, HIP_Y, GUN, ARM_FRONT, ARM_BACK, CHANNELS }
const KEYS: Array[String] = ["hip", "chest", "neck", "head", "hip_x", "hip_y", "gun"]
const FPS := 60.0
const LEG_TOP := 0.36      ## 命中點低於身高的幾成算腿、高於幾成算頭
const HEAD_FROM := 0.84
const STEP_LIFT := 3.0
const HOME := 1.2          ## 腳離站姿不到這麼多像素就算站回來了
const HOP := 0.22          ## 被刀頂離地不到這麼多秒，腳仍當成踩在地上（只有兩三像素高）
const GUN_BACK := 7.0      ## 挨了一刀還在開槍：槍口偏到底之後幾格轉回來
const CLOSE_GUN := 0.75    ## 被近身砍中時槍口至少往下撥幾弧度
const LET_GO := 4.0        ## 被轟飛時幾格讓給飛行的姿勢
const TIRED := 0.28        ## 硬直久了，姿勢慢慢鬆掉幾成
const TIRED_TIME := 26.0
const SWAY := 0.05         ## 站不穩時身體前後晃幾弧度
const REST_STEP := 7.0     ## 沒有排好的步伐可走、腳還沒回來時，補一步要幾格
const FORGET := 60.0       ## 隔這麼多格沒再挨打，就不管上次用哪個姿勢
const WHIP := 0.3          ## 手到位之後再晃幾弧度
const JOINT_BEAT := 2.0    ## 機械的關節每幾格換一邊
const JOINT_TIME := 16.0
const PLATE_TIME := 26.0   ## 裝甲抖幾格停下、每幾格一個來回、往受力方向移幾像素
const PLATE_BEAT := 7.0
const PLATE_KICK := 1.2

## 停頓中身體的小抖（骨架像素）；只有畫面。
var shake := Vector2.ZERO

var _profile: Dictionary = {}
var _profile_id := &""
var _known := false        ## 有這一套可用（普通人沒有差異要寫，內容是空的也算有）
var _t := INF
var _end := 0.0
var _out := INF            ## 從第幾格開始收回；還在硬直時是 INF
var _hold := 0.0
var _risen := 0.0          ## 到第幾格全身都到位了
var _recover := 12.0
var _over := 0.0
var _tier := 0
var _name := ""            ## 這一下用 tiers 的哪一套
var _variant := 0
var _push := -1.0          ## 骨架空間的受力方向：-1 往後、+1 往前
var _joints := 0.0
var _plates: Array = []    ## [零件, 原本的角度, 原本的位置, 抖幾弧度]
var _plate_t := INF
var _shake_t := INF
var _now := PackedFloat32Array()
var _from := PackedFloat32Array()
var _peak := PackedFloat32Array()
var _late := PackedFloat32Array()
var _rise := PackedFloat32Array()
var _arms: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _gun_down := 0.0
var _gun_free := true      ## 手還沒拿回槍；開火那一刻就是已經拿回來了
var _gun_left := 1.0       ## 挨刀時手沒離開槍，開火之後槍口慢慢轉回來，不是一格跳回去
var _gun_returns := false

var _walks := false        ## 腳由這裡放
var _steps: Array = []
var _foot := PackedFloat32Array([0.0, 0.0])
var _foot_from := PackedFloat32Array([0.0, 0.0])
var _lift := PackedFloat32Array([0.0, 0.0])
var _stepping := PackedInt32Array([-1, -1])
var _rest_from := PackedFloat32Array([-1.0, -1.0])
var _sag := 0.0
var _air := 0.0            ## 腳離地幾秒了


func _init() -> void:
	_now.resize(CHANNELS)
	_from.resize(CHANNELS)
	_peak.resize(CHANNELS)
	_late.resize(CHANNELS)
	_rise.resize(CHANNELS)


static func profile_for(skin_id: String) -> StringName:
	return StringName(str((RigLibrary.load_json(PATH).get("skins", {}) as Dictionary).get(skin_id, "")))


## 打到哪裡。feet_y 是腳底的世界高度，tall 是身高；沒有命中點算胸腹。
static func zone_of(info: DamageInfo, feet_y: float, tall: float) -> StringName:
	if info.part == &"head":
		return &"head"
	if not info.contact_point.is_finite() or tall <= 0.0:
		return &"body"
	var height := (feet_y - info.contact_point.y) / tall
	return &"leg" if height < LEG_TOP else (&"head" if height > HEAD_FROM else &"body")


## 零件拼成的敵人：第 index 個關節在受擊後第 t 格錯開多少弧度。機械是相鄰的關節往相反方向卡一下再卡回來；
## 活的是從前往後縮起來再鬆開。
static func joint_offset(living: bool, index: int, t: float) -> float:
	var parts: Variant = RigLibrary.load_json(PATH).get("parts", {})
	var rules: Variant = (parts as Dictionary).get("living" if living else "machine", {}) if parts is Dictionary else {}
	if not rules is Dictionary or not _is_number(rules.get("angle")) or not _is_number(rules.get("time")):
		return 0.0
	var time := maxf(1.0, float(rules["time"]))
	if living:
		var at := clampf((t - minf(index, 4.0)) / time, 0.0, 1.0)
		return float(rules["angle"]) * sin(PI * sqrt(at)) * (1.0 - at)
	var left := clampf(1.0 - t / time, 0.0, 1.0)
	return float(rules["angle"]) * left * left * (1.0 if (int(t / JOINT_BEAT) + index) % 2 == 0 else -1.0)


static func is_living(creature_id: String) -> bool:
	var living: Variant = RigLibrary.load_json(PATH).get("living", [])
	return living is Array and living.has(creature_id)


## 換外觀才重新讀；資料不完整時記錄一次，退回原本的反應。
func use_profile(id: StringName) -> void:
	if id == _profile_id:
		return
	_profile_id = id
	_profile = {}
	_known = false
	clear()
	if id == &"":
		return
	var data := RigLibrary.load_json(PATH)
	var problem := problem_in(data, id)
	if problem != "":
		RigLibrary.report_once("hit_reaction:%s" % id, "[HitReaction] %s：%s，改用原本的受擊反應。" % [PATH, problem])
		return
	_profile = data["profiles"][String(id)]
	_known = true


## 資料哪裡不對；空字串＝可以用。
static func problem_in(data: Dictionary, id: StringName) -> String:
	for part: String in ["timing", "tiers", "steps", "poses", "profiles"]:
		if not data.get(part) is Dictionary:
			return "缺少 %s" % part
	if not data["profiles"].get(String(id)) is Dictionary:
		return "沒有「%s」這一套" % id
	for key: String in ["rise", "late_hip", "late_limb", "limb_rise", "shake", "shake_time"]:
		if not _is_number(data["timing"].get(key)):
			return "timing.%s 要是數字" % key
	for tier: String in TIERS + [CUT]:
		if not data["tiers"].get(tier) is Dictionary:
			return "tiers 少了 %s" % tier
		for key: String in ["amount", "hold", "recover", "over", "arms"]:
			if not _is_number(data["tiers"][tier].get(key)):
				return "tiers.%s.%s 要是數字" % [tier, key]
	if not _is_number(data["tiers"][CUT].get("feels")):
		return "tiers.cut.feels 要是數字"
	for zone: String in ["head", "body", "leg"]:
		for side: String in ["front", "back"]:
			var list: Variant = data["poses"].get("%s.%s" % [zone, side])
			if not list is Array or list.size() != 2 or not list[0] is Dictionary or not list[1] is Dictionary:
				return "poses.%s.%s 要有兩個姿勢" % [zone, side]
			for pose: Dictionary in list:
				for key: String in KEYS:
					if not _is_number(pose.get(key, 0.0)):
						return "poses.%s.%s 的 %s 要是數字" % [zone, side, key]
				for arm: String in ["arm_front", "arm_back"]:
					if not pose.get(arm) is Array or pose[arm].size() != 2 or not _is_number(pose[arm][0]) or not _is_number(pose[arm][1]):
						return "poses.%s.%s 的 %s 要是兩個角度" % [zone, side, arm]
	for name: String in data["steps"]:
		var steps: Variant = data["steps"][name]
		if not steps is Array or steps.any(func(step: Variant) -> bool: return not step is Array or step.size() != 4 or not step.all(_is_number) or float(step[2]) <= 0.0):
			return "steps.%s 每一步要是 [腳、起步、格數、像素]" % name
	return ""


static func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


## 被裝甲擋下也看得出挨了一下的人。
func feels_blocked(impact: float) -> bool:
	return _known and _blocked_amount(impact) > 0.0


## 被裝甲擋下時的幅度：外觀自己寫的；沒寫的只有夠重的一刀才有感覺，子彈沒有。
func _blocked_amount(impact: float) -> float:
	var rules: Dictionary = RigLibrary.load_json(PATH)["tiers"][CUT]
	return float(_profile.get("blocked", rules["blocked"] if impact >= float(rules["feels"]) else 0.0))


## 裝甲片被打得抖起來，抖完回到原位；掉了的不管。
func shake_plates(rig: CharacterRig, delta: float) -> void:
	if is_inf(_plate_t):
		return
	if _plates.is_empty():
		for name: String in _profile["plates"]:
			var part := rig.contact_surface(StringName(name))
			if part != null:
				_plates.append([part, part.rotation, part.position, float(_profile["plates"][name])])
	_plate_t += delta * FPS
	var left := maxf(0.0, 1.0 - _plate_t / PLATE_TIME)
	left *= left
	for i in _plates.size():
		var plate: Array = _plates[i]
		if is_instance_valid(plate[0]):
			plate[0].rotation = plate[1] + plate[3] * left * sin((_plate_t + i * 1.5) * TAU / PLATE_BEAT)
			plate[0].position = plate[2] + Vector2(0.0, -PLATE_KICK * left * absf(cos(_plate_t * PI / PLATE_BEAT)))
	if left <= 0.0:
		_rest_plates()


func _rest_plates() -> void:
	for plate: Array in _plates:
		if is_instance_valid(plate[0]):
			plate[0].rotation = plate[1]
			plate[0].position = plate[2]
	_plates.clear()
	_plate_t = INF


func has_profile() -> bool:
	return _known


func active() -> bool:
	return _t < _end


## 腳是不是由這裡放在地上（踩著不滑、照排好的步伐走）。
func planted() -> bool:
	return _walks


## 槍口或手還沒回來。
func gun_off() -> bool:
	return active() and _gun_free and (absf(_now[GUN]) > 0.01 or _now[ARM_FRONT] > 0.01)


func gun() -> float:
	return _now[GUN] * _gun_left if _gun_free else 0.0


func sag() -> float:
	return _sag


func foot_x(i: int) -> float:
	return _foot[i]


func feet() -> Vector4:
	return Vector4(_foot[0], _lift[0], _foot[1], _lift[1])


func clear() -> void:
	_t = INF
	_end = 0.0
	_shake_t = INF
	shake = Vector2.ZERO
	_now.fill(0.0)
	drop_feet()
	_foot.fill(0.0)
	_rest_plates()


## 腳交還給步態；剩下的位移跟著淡掉。
func drop_feet() -> void:
	_walks = false
	_steps = []
	_lift.fill(0.0)
	_stepping.fill(-1)
	_rest_from.fill(-1.0)


## 開火、出招：手馬上拿回來；手本來就沒離開槍的，槍口偏到底再轉回來。
func free_hands() -> void:
	if _name == CUT:
		_gun_returns = true
	else:
		_gun_free = false


## 轉身：受力方向與兩腳的前後跟著反過來。
func turn_around() -> void:
	_push = -_push
	_from[HIP_X] = -_from[HIP_X]
	_peak[HIP_X] = -_peak[HIP_X]
	_now[HIP_X] = -_now[HIP_X]
	for i in 2:
		_foot[i] = -_foot[i]
		_foot_from[i] = -_foot_from[i]


## 剛被頂起來一點點：腳還算踩著。
func hopping() -> bool:
	return (_walks or active()) and _air < HOP


## 剛被打中。ankles 是兩腳現在相對站姿的位置（x 前後、y 抬高），sag 是現在的身體下沉量。
func begin(input: RigInput, ankles: Array[Vector2], body_sag: float) -> void:
	if not _known:
		return
	_shake_t = 0.0
	if input.thrown:
		return
	if _profile.has("plates"):
		_plate_t = 0.0
	var tier := clampi(input.hit_tier, 0, TIERS.size() - 1)
	var data := RigLibrary.load_json(PATH)
	var timing: Dictionary = data["timing"]
	var heavy_blow := tier == 0 and input.hit_impact >= float(data["tiers"][CUT]["feels"])
	var cut := heavy_blow and not input.hit_blocked
	if cut:
		tier = 1
	if active() and tier < _tier and is_inf(_out):
		if not cut:
			return  # 還抱著肚子，輕的一下只多抖幾格
		tier = _tier  # 站都站不穩又挨一刀：換另一個姿勢再甩一次
		cut = false
	_name = CUT if cut else TIERS[tier]
	var rules: Dictionary = data["tiers"][_name]
	var list: Array = data["poses"]["%s.%s" % [input.hit_zone, "front" if input.hurt_dir >= 0.0 else "back"]]
	var again := _t < FORGET
	# 往下劈用第二個姿勢、往上撩用第一個；直的一下用標了 straight 的（沒標就第一個）。
	var wanted := int(input.hurt_swing > 0.0) if absf(input.hurt_swing) > 0.25 else int(list[1].get("straight", false))
	_variant = 1 - _variant if again else wanted
	var pose: Dictionary = list[_variant]
	var upper_only: bool = _profile.get("upper_only", false)
	var blocked := float(_profile.get("blocked", 0.0))
	var amount := _blocked_amount(input.hit_impact) if input.hit_blocked else maxf(float(rules["amount"]) * float(_profile.get("amount", 1.0)), blocked)
	var leads := {"head": HEAD, "body": CHEST, "leg": HIP_Y}
	_push = -signf(input.hurt_dir) if input.hurt_dir != 0.0 else -1.0
	for i in KEYS.size():
		_peak[i] = float(pose.get(KEYS[i], 0.0)) * amount
		_late[i] = 0.0 if i == leads[String(input.hit_zone)] else (float(timing["late_hip"]) if i in [HIP, HIP_X, HIP_Y] else 1.0)
		_rise[i] = float(timing["rise"])
	_peak[GUN] *= float(_profile.get("gun", 1.0))  # 重的槍偏得少，也不會抬起來蓋住臉
	if upper_only:
		for i: int in [HIP, HIP_X, HIP_Y]:
			_peak[i] = 0.0
	_peak[HIP_X] *= _push
	if absf(input.hurt_swing) > 0.25:
		_peak[GUN] = absf(_peak[GUN]) * signf(input.hurt_swing)  # 槍口跟著刀走
	if input.hit_close and input.hurt_dir >= 0.0:
		_peak[GUN] = maxf(absf(_peak[GUN]), CLOSE_GUN)
	if _peak[GUN] < 0.0:
		_peak[GUN] *= float(_profile.get("gun_up", 1.0))
	var loose := float(rules["arms"]) * float(_profile.get("arms", 1.0))
	_peak[ARM_BACK] = minf(1.0, loose)
	_peak[ARM_FRONT] = minf(1.0, loose) if tier == TIERS.size() - 1 else 0.0
	for i: int in [GUN, ARM_FRONT, ARM_BACK]:
		_late[i] = float(timing["late_limb"])
		_rise[i] = float(timing["limb_rise"])
	_arms[0] = Vector2(pose["arm_front"][0], pose["arm_front"][1])
	_arms[1] = Vector2(pose["arm_back"][0], pose["arm_back"][1])
	_gun_down = float(pose.get("gun_down", 0.9))
	_gun_free = true
	_gun_left = 1.0
	_gun_returns = false
	_risen = 0.0
	for i in CHANNELS:
		_from[i] = _now[i]
		_risen = maxf(_risen, _late[i] + maxf(1.0, _rise[i]))
	_joints = float(_profile.get("joints", 0.0)) * float(rules["amount"])
	_hold = float(timing["rise"]) + float((data["tiers"][CUT] if heavy_blow else rules)["hold"])  # 擋下的一刀也停在偏開的姿勢幾格
	_recover = maxf(1.0, float(rules["recover"]) * float(_profile.get("recover", 1.0)))
	_over = float(rules["over"])
	_tier = tier
	_t = 0.0
	_out = INF
	_end = INF
	var own: Dictionary = _profile.get("steps", {})
	var step_name := str(own.get(_name, pose.get("step", rules.get("steps", "")) if tier > 0 and not cut else rules.get("steps", "")))
	var steps: Array = data["steps"].get(step_name, [])
	if upper_only or steps.is_empty() or not input.on_floor or input.crouching:
		return
	if not _walks:
		for i in 2:
			_foot[i] = ankles[i].x
			_lift[i] = maxf(0.0, ankles[i].y)
		_sag = maxf(0.0, body_sag)
	_walks = true
	_steps = steps
	_stepping.fill(-1)
	_rest_from.fill(-1.0)


## travel 是這一格身體在自己前方移動了幾像素；frozen 為真時正在停頓（身體抖，人不移動）。
func advance(delta: float, input: RigInput, travel: float, frozen: bool) -> void:
	_t += delta * FPS
	_air = 0.0 if input.grounded else _air + delta
	_advance_shake(delta, input, frozen)
	if active():
		if input.thrown and is_inf(_out):  # 被接著轟飛：疊上去的姿勢讓開
			_out = _t
			_recover = LET_GO
			_end = _t + _recover + _late[HIP] + _late[ARM_BACK]
		if is_inf(_out) and _t >= _hold and input.stagger_left * FPS <= _recover:
			_out = _t
			_end = _t + _recover + maxf(_late[HIP], _late[ARM_BACK])
		_sample()
		if _gun_returns and _t > _risen:
			_gun_left = move_toward(_gun_left, 0.0, delta * FPS / GUN_BACK)
	elif _now[HIP] != 0.0 or _end > 0.0:
		_now.fill(0.0)
		_end = 0.0
	if _walks:
		_advance_feet(delta, travel)
		if not (input.on_floor or hopping()) or input.dead or input.dashing or input.crouching or input.action != &"":
			drop_feet()
		elif not active() and _lift[0] + _lift[1] <= 0.0 and absf(_foot[0]) < HOME and absf(_foot[1]) < HOME:
			drop_feet()
	else:
		for i in 2:
			_foot[i] = move_toward(_foot[i], 0.0, 0.15 * delta * FPS)


## 已經能動了、開始走路：腳交給步態（還在踉蹌時不放）。
func walk_away(input: RigInput) -> void:
	if _walks and input.stagger_left <= 0.0 and not is_inf(_out):
		drop_feet()


func _sample() -> void:
	var tired := 1.0 - TIRED * smoothstep(_hold, _hold + TIRED_TIME, _t)
	var sway := SWAY * float(_tier) * 0.5 * smoothstep(_hold, _hold + 8.0, _t) * sin((_t - _hold) * 0.22)
	var rising := _t < _risen
	var leaving := not is_inf(_out)
	var late := -1.0  # 晚的格數只有兩三種，同樣晚的部位收回多少也一樣
	var left := 1.0
	var past := 0.0
	for i in CHANNELS:
		var value := _peak[i]
		if rising:
			var short := 1.0 - (_t - _late[i]) / maxf(1.0, _rise[i])  # 還差多少到位
			if short > 0.0:
				short = minf(short, 1.0)
				value = lerpf(value, _from[i], short * short * short)
		if i == CHEST:  # 只有上半身會慢慢鬆：腿停著，膝蓋的網格就不必每格重算
			value = value * tired + sway
		elif i == NECK:
			value *= tired
		elif i == HEAD:
			value = value * tired - sway * 1.4
		if leaving and value != 0.0:
			if _late[i] != late:
				late = _late[i]
				var back := clampf((_t - _out - late) / _recover, 0.0, 1.0)
				left = 1.0 - smoothstep(0.0, 0.75, back)
				past = _over * sin(PI * (back - 0.55) / 0.45) if back > 0.55 else 0.0
			value *= left - past if i < ARM_FRONT else left
		_now[i] = value
	if _joints > 0.0:
		var shaking := maxf(0.0, 1.0 - _t / JOINT_TIME)
		for i in BONES.size():
			_now[i] += _joints * shaking * shaking * (1.0 if (int(_t / JOINT_BEAT) + i) % 2 == 0 else -1.0)


func _advance_shake(delta: float, input: RigInput, frozen: bool) -> void:
	shake = Vector2.ZERO
	if is_inf(_shake_t):
		return
	var timing: Dictionary = RigLibrary.load_json(PATH)["timing"]
	var left := 1.0 - _shake_t / maxf(1.0, float(timing["shake_time"]))
	if not frozen or left <= 0.0:
		_shake_t = INF if not frozen else _shake_t
		return
	var side := 1.0 if int(_shake_t) % 2 == 0 else -1.0
	var size := float(timing["shake"]) * (1.0 if _tier > 0 else 0.6) * left * side
	shake = Vector2(size, 0.0) if input.on_floor else Vector2(0.0, size)
	_shake_t += delta * FPS


func _advance_feet(delta: float, travel: float) -> void:
	for i in 2:
		_foot[i] -= travel
		_foot_from[i] -= travel
		if _stepping[i] < 0:
			_lift[i] = move_toward(_lift[i], 0.0, delta * FPS)
	var pending := false
	for k in _steps.size():
		var step: Array = _steps[k]
		var i := int(step[0]) ^ _variant
		var p := (_t - float(step[1])) / float(step[2])
		if p < 0.0:
			pending = true
		elif p < 1.0 or _stepping[i] == k:
			if _stepping[i] != k:
				_stepping[i] = k
				_foot_from[i] = _foot[i]
			_place(i, p, float(step[3]) * _push)
			if p >= 1.0:
				_stepping[i] = -1
			else:
				pending = true
	if pending:
		return
	# 排好的步伐走完了，人還在滑就再補一步，兩隻腳輪流。
	for i in 2:
		if _rest_from[i] < 0.0 and absf(_foot[i]) >= HOME and _rest_from[1 - i] < 0.0:
			_rest_from[i] = _t
			_foot_from[i] = _foot[i]
		if _rest_from[i] >= 0.0:
			var p := (_t - _rest_from[i]) / REST_STEP
			_place(i, p, 0.0)
			if p >= 1.0:
				_rest_from[i] = -1.0


func _place(i: int, p: float, to: float) -> void:
	p = clampf(p, 0.0, 1.0)
	_foot[i] = lerpf(_foot_from[i], to, smoothstep(0.0, 1.0, p))
	_lift[i] = STEP_LIFT * sin(PI * p)


## 骨盆這一格被推離多少（骨架像素），含停頓中的小抖。
func hip_shift() -> Vector2:
	return Vector2(_now[HIP_X], _now[HIP_Y] if _walks else 0.0) + shake


## 這一格這根骨頭要多轉多少。
func turn(bone_name: StringName) -> float:
	var at := BONES.find(bone_name) if active() else -1
	return _now[at] if at >= 0 else 0.0


## 疊在姿勢上，和姿勢一起寫進骨頭。
func write_body(animator: HumanoidAnimator) -> void:
	if not active():
		return
	for i in BONES.size():
		if _now[i] != 0.0:
			animator._turn_more(BONES[i], _now[i])


## 手臂解完之後（呼叫的人接著會重算整副骨架的位置）：脫手的那隻甩出去，單手的槍垂下來。
func write_arms(animator: HumanoidAnimator) -> void:
	if not active() or not _gun_free:
		return
	var rig := animator._rig
	var armed := not rig.weapon_def().is_empty()
	var after := maxf(0.0, _t - _late[ARM_BACK] - _rise[ARM_BACK] * 0.5)
	var swing := WHIP * exp(-after * 0.16) * sin(after * 0.5)
	for i in 2:
		var weight := _now[ARM_FRONT + i]
		if weight <= 0.001:
			continue
		var arm := animator.limb_of(HumanoidAnimator.ARM_CHAINS[i][0])
		if arm == null:
			continue
		var upper := arm.upper
		var lower := arm.lower
		var hand := arm.tip
		upper.rotation = lerp_angle(upper.rotation, _arms[i].x + swing, weight)
		lower.rotation = lerp_angle(lower.rotation, _arms[i].y, weight)  # 手肘不跟著晃：網格不必重算
		if i == 1 or not armed:
			hand.rotation = lerp_angle(hand.rotation, HumanoidAnimator.HAND_FOLLOWS_FOREARM, weight)
			continue
		var root := rig.weapon_root()
		var angle := lerp_angle(root.rotation, _gun_down + swing, weight)
		# 手腕的位置只看上臂與前臂，手轉多少不影響
		var turned := animator.limb_angle(arm) + upper.rotation
		var wrist: Vector2 = animator.bone_pos(HumanoidAnimator.ARM_CHAINS[i][0]) + lower.position.rotated(turned)
		turned += lower.rotation
		wrist += hand.position.rotated(turned)
		hand.rotation = angle - turned
		root.rotation = angle
		root.position = wrist + rig.hand_grip_offset(HumanoidAnimator.ARM_CHAINS[i][2]).rotated(angle)
