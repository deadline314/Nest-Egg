class_name CombatReadiness
extends RefCounted
## 進戰、待戰、收戰的動作（NE-584）：只疊加在骨架原本的姿勢上，不佔用時間、不影響任何判定與操作。
##
## 三段：平靜（武器放低）→ 進戰（舉起武器、壓低重心，播一次進戰動作）→ 平靜（先張望，再放下）。
## 內容全在 res://art/rigs/readiness.json：profiles 是一種人的整套動作，skins 指定敵人外觀用哪一套。
##   calm：放低武器時的 aim（槍口朝下的弧度）、reach（手伸多遠的倍率）、chest、head（弧度）、melee（近戰武器 [x, y, 角度]）、
##         scan（巡邏時張望：head 幅度、period 秒）、stand（站定以後單手拿槍垂在腿邊：握把離前肩 [x, y]、槍口角度；沒寫就不垂）。
##   stance：待戰的站姿，加在待機上：chest、head、hip_drop（骨盆下降像素）、feet（前腳、後腳前後各跨多少像素）。
##   brace：瞄準時再壓低多少，前 BRACE_TIME 的時間壓到位（鎖定前就停住，彈道不會在鎖定後移動）：chest、head、hip_drop；
##         sight 是鎖定後臉貼上瞄具的低頭（弧度）；stock 是瞄準時槍往前多伸、鎖定時往回抵緊的像素；press 是鎖定時肩膀壓進槍托的前傾（弧度）。
##   enter／leave：動作清單，每個人依自己的編號固定用其中一個；keys 依時間 t（0～1）排，沒寫的頻道是 0：
##         aim、reach、chest、head、hip_y、wrist（近戰武器的角度）。leave 的 hold 是張望幾秒後才放下武器。
##   sounds：{raise、lower}（可省略），武器真的從低處舉起、真的開始放下時由 cue 通知，誰要出聲誰接。
## 沒有指定 profile 的角色（過場、場景人物）只有原本的「放低武器」，和以前相同。

## 該出聲了：name 是 sounds 裡的音效名稱。開火、出招、換彈接管時不通知，那些動作自己有聲音。
signal cue(name: StringName)

const PATH := "res://art/rigs/readiness.json"
const CHANNELS: Array[StringName] = [&"aim", &"reach", &"chest", &"head", &"hip_y", &"wrist"]
const ARM_CHANNELS := 2  # 前兩個頻道會動到槍口
## 平靜不到這麼久又進戰：直接舉起武器，不重播進戰動作。
const REPLAY_REST := 2.0
## 交戰不到這麼久就結束：直接放下，不張望。
const SEARCH_AFTER := 1.0
const RAISE_SPEED := 7.0
const LOWER_SPEED := 2.6
const YIELD_SPEED := 12.0
const STEP_LIFT := 2.2
## 瞄準的前幾成時間把重心壓到位；開火後多快站回來（每秒）。
const BRACE_TIME := 0.4
const BRACE_RELEASE := 3.0
## 鎖定的姿勢多快到位（每秒）：約 0.07 秒，一頓就看得出來。
const LOCK_SPEED := 14.0
const SPEED_SPREAD := 0.18
## 平靜又站定這麼久，才把槍垂到腿邊；一走動就提回來（旁邊有自己人時走動也垂著）。
const STAND_AFTER := 0.4
const STAND_SPEED := 1.8
## 武器放低到這個程度才算真的放下：放下經過這裡時出聲，也要低過這裡再舉起來才出聲。交戰不到 SEARCH_AFTER 就結束的不出聲。
const CUE_FROM := 0.5

## 放低武器的程度：0＝待戰、1＝平靜。
var calm := 0.0
## 單手垂著槍的程度：0＝平常的拿法、1＝垂在腿邊。
var stand := 0.0

var _profile: Dictionary = {}:
	set(value):
		_profile = value
		_calm_pose = value.get("calm", {})
		_stance_pose = value.get("stance", {})
		_brace_pose = value.get("brace", {})
## 這一套的三段姿勢，換一套時取出來；每格直接查。沒有指定時是空的，查到的都是預設值。
var _calm_pose: Dictionary = {}
var _stance_pose: Dictionary = {}
var _brace_pose: Dictionary = {}
var _profile_id := &""
var _seed := 0
var _pace := 1.0
var _was_relaxed := true
var _stood := 0.0
var _calm_for := INF
var _engaged_for := 0.0
var _lower_wait := 0.0
var _clip: Dictionary = {}
var _clip_t := 0.0
var _body_w := 0.0
var _arm_w := 0.0
var _values := PackedFloat32Array()
var _time := 0.0
var _stand := 1.0  # 身體壓低站開的程度：武器瞬間到位時，身體仍然是一步一步跟上
var _brace := 0.0
var _sight := 0.0
var _set := 0.0
var _step := 1.0  # 兩腳跨開的程度；出招時腳踩在原地，不跟著換站姿


func _init() -> void:
	_values.resize(CHANNELS.size())


## 敵人的外觀用哪一套；沒有登記的外觀回傳空的（沿用原本的放低武器）。
static func profile_for(skin_id: String) -> StringName:
	return StringName(str((RigLibrary.load_json(PATH).get("skins", {}) as Dictionary).get(skin_id, "")))


## 換了一套（換武器、換外觀）才重新讀；讀不到時記錄一次並退回原本的行為。
func use_profile(id: StringName, seed_value := 0) -> void:
	if id == _profile_id and seed_value == _seed:
		return
	_profile_id = id
	_seed = seed_value
	_pace = 1.0 + SPEED_SPREAD * (float(absi(seed_value) % 7) / 3.0 - 1.0)
	_profile = {}
	_clip = {}
	if id == &"":
		return
	var found: Variant = (RigLibrary.load_json(PATH).get("profiles", {}) as Dictionary).get(String(id))
	if found is Dictionary:
		_profile = found
	else:
		RigLibrary.report_once("readiness:%s" % id, "[CombatReadiness] %s 沒有「%s」這一套進戰動作，只放低武器。" % [PATH, id])


func has_profile() -> bool:
	return not _profile.is_empty()


## yields：手被別的事接管（開火、換彈、出招、預警瞄準），立刻讓出；rushed：整個身體都要讓出（衝刺、跳、受擊）。
## planted：腳正踩在原地出招，等招式做完才換站位。
func update(delta: float, relaxed: bool, legacy_speed: float, yields := false, rushed := false, planted := false, still := false) -> void:
	_time += delta
	_stood = _stood + delta if still and relaxed and calm >= 1.0 and not yields and _calm_pose.has("stand") else 0.0
	stand = move_toward(stand, 1.0 if _stood > STAND_AFTER else 0.0, (STAND_SPEED if _stood > 0.0 else RAISE_SPEED) * delta)
	if _profile.is_empty():
		calm = move_toward(calm, 1.0 if relaxed else 0.0, legacy_speed * delta)
		return
	if relaxed:
		if not _was_relaxed:
			_calm_for = 0.0
			_clip = {}
			if _engaged_for >= SEARCH_AFTER:
				_play(&"leave")
			_lower_wait = float(_clip.get("hold", 0.0)) / _pace
		_calm_for += delta
		_lower_wait -= delta
		if _lower_wait <= 0.0:
			var before := calm
			calm = move_toward(calm, 1.0, LOWER_SPEED * delta)
			if before < CUE_FROM and calm >= CUE_FROM and _engaged_for >= SEARCH_AFTER:
				_announce("lower")
	else:
		if _was_relaxed:
			_engaged_for = 0.0
			_clip = {}
			if _calm_for >= REPLAY_REST:
				_play(&"enter")
				if calm > CUE_FROM and not yields and not rushed:
					_announce("raise")
		_engaged_for += delta
		calm = move_toward(calm, 0.0, RAISE_SPEED * delta)
	_was_relaxed = relaxed
	_stand = _follow(_stand, delta)
	if not planted:
		_step = _follow(_step, delta)
	_advance_clip(delta, yields, rushed)


## 瞄準的進度（0～1，0＝沒有在瞄）；不瞄了就慢慢站回來。
func brace(delta: float, progress: float, locked := false) -> void:
	_set = move_toward(_set, 1.0 if locked else 0.0, delta * (LOCK_SPEED if locked else BRACE_RELEASE))
	if progress > 0.0:
		_brace = maxf(_brace, smoothstep(0.0, BRACE_TIME, progress))
		_sight = maxf(_sight, _set)
	else:
		_brace = move_toward(_brace, 0.0, BRACE_RELEASE * delta)
		_sight = move_toward(_sight, 0.0, BRACE_RELEASE * delta)


func _follow(value: float, delta: float) -> float:
	var goal := 1.0 - calm
	return move_toward(value, goal, (RAISE_SPEED if goal > value else LOWER_SPEED) * delta)


## 這一格就要開火或出招：武器立刻到位，不等動作播完。
func snap_ready() -> void:
	calm = 0.0
	stand = 0.0
	_clip = {}
	_arm_w = 0.0
	_values[0] = 0.0
	_values[1] = 0.0


func reset(relaxed: bool, hanging := false) -> void:
	calm = 1.0 if relaxed else 0.0
	stand = 1.0 if relaxed and hanging else 0.0
	_stood = STAND_AFTER + 0.01 if stand > 0.0 else 0.0
	_set = 0.0
	_brace = 0.0
	_sight = 0.0
	_was_relaxed = relaxed
	_stand = 1.0 - calm
	_step = _stand
	_calm_for = INF
	_engaged_for = 0.0
	_clip = {}
	_values.fill(0.0)


## 放低的程度（緩入緩出）；沒有指定一套動作的角色維持原本的直線。
func lowered() -> float:
	return smoothstep(0.0, 1.0, calm) if not _profile.is_empty() else calm


## 垂著的槍：握把離前肩多遠、槍口角度。
func stand_hold() -> Vector3:
	var hold: Array = _calm_pose.get("stand", [0.0, 0.0, 0.0])
	return Vector3(hold[0], hold[1], hold[2])


func is_playing() -> bool:
	return not _clip.is_empty()


func calm_value(key: String, fallback: float) -> float:
	return float(_calm_pose.get(key, fallback))


func offset(channel: StringName) -> float:
	return _values[CHANNELS.find(channel)]


## 瞄著的時候槍離肩膀遠一點，鎖定時往回抵緊；只沿著槍的方向，彈道不變。
func stock() -> float:
	return _braced("stock") * (_brace - 2.0 * _set)


func chest() -> float:
	return lerpf(calm_value("chest", 0.0), _stance("chest"), _eased()) + _braced("chest") * _brace + _braced("press") * _set + _values[2]


func head() -> float:
	return lerpf(calm_value("head", 0.0) + _scan(), _stance("head"), _eased()) + _braced("head") * _brace + _braced("sight") * _sight + _values[3]


func hip_drop() -> float:
	return _stance("hip_drop") * _eased() + _braced("hip_drop") * _brace + _values[4]


func _eased() -> float:
	return smoothstep(0.0, 1.0, _stand)


func reach_scale() -> float:
	return lerpf(1.0, calm_value("reach", 1.0), lowered())


## 待戰站姿兩腳多跨開的距離與抬腳高度（x 前腳、y 前腳抬起、z 後腳、w 後腳抬起）；前腳先跨、後腳後到。
func feet() -> Vector4:
	var spread: Variant = _stance_pose.get("feet")
	if not (spread is Array and (spread as Array).size() >= 2):
		return Vector4.ZERO
	var front := smoothstep(0.0, 0.6, _step)
	var back := smoothstep(0.4, 1.0, _step)
	return Vector4(float(spread[0]) * front, STEP_LIFT * 4.0 * front * (1.0 - front), float(spread[1]) * back, STEP_LIFT * 4.0 * back * (1.0 - back))


## 近戰武器的拿法：平靜時垂在身側，待戰時回到武器自己的架勢。
func melee_ready(ready: Vector3) -> Vector3:
	var low: Variant = _calm_pose.get("melee")
	if not ready.is_finite() or not (low is Array and (low as Array).size() >= 3):
		return ready
	var rest := Vector3(float(low[0]), float(low[1]), float(low[2]))
	return ready.lerp(rest, lowered()) + Vector3(0.0, 0.0, _values[5])


func _stance(key: String) -> float:
	return float(_stance_pose.get(key, 0.0))


func _braced(key: String) -> float:
	return float(_brace_pose.get(key, 0.0))


## 巡邏時張望：兩個不同週期疊起來，每個人的相位不同。
func _scan() -> float:
	var scan: Variant = _calm_pose.get("scan")
	if not scan is Dictionary:
		return 0.0
	var period := maxf(1.0, float((scan as Dictionary).get("period", 5.0))) / _pace
	var phase := _time * TAU / period + float(_seed % 13)
	return float((scan as Dictionary).get("head", 0.0)) * (0.65 * sin(phase) + 0.35 * sin(phase * 0.37 + 1.3))


func _play(kind: StringName) -> void:
	var clips: Variant = _profile.get(String(kind))
	if not (clips is Array and not (clips as Array).is_empty()):
		return
	_clip = (clips as Array)[absi(_seed) % (clips as Array).size()]
	_clip_t = 0.0
	_body_w = 1.0
	_arm_w = 1.0


func _announce(moment: String) -> void:
	var sound := StringName(str((_profile.get("sounds", {}) as Dictionary).get(moment, "")))
	if sound != &"":
		cue.emit(sound)


func _advance_clip(delta: float, yields: bool, rushed: bool) -> void:
	if _clip.is_empty():
		for i in _values.size():
			_values[i] = move_toward(_values[i], 0.0, absf(_values[i]) * minf(1.0, YIELD_SPEED * delta))
		return
	_clip_t += delta * _pace / maxf(0.05, float(_clip.get("time", 0.4)))
	if rushed:
		_body_w = move_toward(_body_w, 0.0, YIELD_SPEED * delta)
	if yields or rushed:
		_arm_w = move_toward(_arm_w, 0.0, YIELD_SPEED * delta)
	for i in _values.size():
		_values[i] = _sample(CHANNELS[i]) * (_arm_w if i < ARM_CHANNELS else _body_w)
	if _clip_t >= 1.0 or _body_w <= 0.0:
		_clip = {}


func _sample(channel: StringName) -> float:
	var keys: Array = _clip.get("keys", [])
	var from_t := 0.0
	var from_v := 0.0
	for key: Dictionary in keys:
		var at := float(key.get("t", 0.0))
		var value := float(key.get(channel, 0.0))
		if _clip_t <= at:
			return lerpf(from_v, value, smoothstep(0.0, 1.0, (_clip_t - from_t) / maxf(0.001, at - from_t)))
		from_t = at
		from_v = value
	return lerpf(from_v, 0.0, smoothstep(from_t, 1.0, _clip_t)) if from_t < 1.0 else 0.0
