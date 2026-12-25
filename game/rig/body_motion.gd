class_name BodyMotion
extends RefCounted
## 連續身體的動態（NE-585）：把姿勢資料的「上身前彎多少」分給骨盆、腰椎、胸椎，並算呼吸、肩胛跟著手臂、裙襬跟著腿。
## 只處理角度與位移，不管姿勢從哪裡來；數值全在 art/rigs/body_model.json，角色差異在 art/motion/<角色>.json 的 npc.body。

const STYLE_KEYS: Array[String] = ["rate", "depth", "belly", "ribs", "shoulder", "inhale", "pause"]
const CALM := {"rate": 14.0, "depth": 1.0, "belly": 1.0, "ribs": 0.7, "shoulder": 0.35, "inhale": 0.4, "pause": 0.12}
const SPINE: Array[StringName] = [&"hip", &"chest", SoftBody.UPPER_CHEST]
const LEGS: Array[StringName] = [&"leg_front_upper", &"leg_back_upper"]
const LIMITS := {"hip": [-0.5, 1.3], "chest": [-0.35, 0.65], "upper_chest": [-0.3, 0.5], "neck": [-0.5, 0.6], "head": [-0.5, 0.8]}
## 位移資料以這個腰到頸根的長度為準（骨架像素），高矮不同的人等比例。
const SPINE_LENGTH := 11.5
const STYLE_BLEND := 1.2  ## 換呼吸方式的趨近速度（每秒）
const SHOULDER_SPEED := 10.0
## 手臂往前或往上抬時肩胛跟著滑多遠（骨架像素：前、上）。
const SHOULDER_GLIDE := Vector2(0.9, 0.8)
const SKIRT_STIFFNESS := 130.0
const SKIRT_DAMPING := 13.0
const SKIRT_DRAG := 0.0022  ## 走動時下襬往後飄（弧度，每骨架像素／秒）
const STYLE_SETTLE := 6.0  ## 換呼吸方式後這麼多秒就算換完
const SPINE_AND_HEAD: Array[StringName] = [&"hip", &"chest", SoftBody.UPPER_CHEST, &"neck", &"head"]
const SKIRT_WALK := 0.6  ## 走路時前片跟著大腿往前的比例
const SKIRT_FLAT := 0.45  ## 後片最多壓到原來厚度的幾成
const SKIRT_CLEAR := 1.5  ## 下襬離地至少這麼多（骨架單位），前後片交疊的角落才不會沉進地裡

var breath_in := 0.0  ## 現在吸了多少（0 吐完、1 吸滿），稽核與測試用
var exertion := 0.0

var _rig: CharacterRig
var _size := 1.0
var _small: Array = []
var _large: Array = []
var _postures: Dictionary = {}
var _limits: Dictionary = {}
var _style_data: Dictionary = {}  ## 資料裡的呼吸方式，用到才檢查並放進 _styles
var _auto: Dictionary = {}
var _styles: Dictionary = {}
var _vectors: Array[Vector2] = []
var _exert: Dictionary = {}
var _now: Dictionary = CALM.duplicate()
var _phase := 0.0
var _ribs_now := 0.0
var _style_now := &""
var _style_asked := &""
var _style_posture := &""
var _style_expression := &""
var _style_blending := &""
var _style_left := 0.0
var _spine_from := 0.12
var _spine_to := 0.75
var _ribs_lag := 0.05
var _shoulder_lag := 0.1
var _extend := 0.018
var _head_keep := 0.7
var _belly: Bone2D
var _ribs: Bone2D
var _upper_chest: Bone2D
var _neck: Bone2D
var _head: Bone2D
var _head_rest := Vector2.ZERO
var _skull := Vector2.ZERO  ## 頭骨接脖子的地方，從頭的骨頭量
var _bow_free := 0.2
var _bow_back := 0.5
var _shoulders: Array[Bone2D] = []
var _shoulder_rest: Array[Vector2] = []
var _belly_rest := Vector2.ZERO
var _ribs_rest := Vector2.ZERO
var _boost := 0.0
var _glide: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _twist := 0.0
var _load := Vector2.ZERO
const LOAD_LEAN := 0.05  ## 提重物時上身往後、往另一側讓開一點（弧度）
const LOAD_DROP := 0.9  ## 提重物那側的肩膀往下沉多少（骨架像素）；另一側抬起三成
var _skirt_angle := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _skirt_speed := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _has_skirt := false
var _skirt_length := 1.0
var _skirt_back := 1.0  ## 下襬後緣離大腿中線多遠


func setup(rig: CharacterRig) -> void:
	_rig = rig
	var skin := rig.skin_id
	_size = (rig.rest(SoftBody.UPPER_CHEST) + rig.rest(&"neck")).length() / SPINE_LENGTH
	var spine := SoftBody.tuning("spine", skin)
	_small = _shares(spine, "small", [0.0, 0.55, 0.45])
	_large = _shares(spine, "large", [0.5, 0.28, 0.22])
	var by_posture: Variant = spine.get("posture", {})
	for key: Variant in by_posture if by_posture is Dictionary else {}:
		_postures[StringName(str(key))] = _shares(by_posture, str(key), _large)
	var limits := SoftBody.tuning("limits", skin)
	for key: String in LIMITS:
		var span := SoftBody.numbers(limits, key, LIMITS[key], "limits", skin)
		_limits[StringName(key)] = Vector2(span[0], span[1])
	var breath := SoftBody.tuning("breath", skin)
	_spine_from = _number(spine, "from", 0.12)
	_spine_to = _number(spine, "to", 0.75)
	_ribs_lag = _number(breath, "ribs_lag", 0.05)
	_shoulder_lag = _number(breath, "shoulder_lag", 0.1)
	_extend = _number(breath, "extend", 0.018)
	_head_keep = _number(breath, "head_keep", 0.7)
	_belly = rig.bone(SoftBody.BELLY)
	_ribs = rig.bone(SoftBody.RIBS)
	_upper_chest = rig.bone(SoftBody.UPPER_CHEST)
	_neck = rig.bone(&"neck")
	_head = rig.bone(&"head")
	_head_rest = rig.rest(&"head")
	var bow := SoftBody.tuning("bow", skin)
	_bow_free = _number(bow, "free", 0.2)
	_bow_back = clampf(_number(bow, "back", 0.5), 0.0, 1.0)
	_skull = Vector2(0.0, -_number(bow, "skull", 0.18) * _size * SPINE_LENGTH)
	_belly_rest = rig.rest(SoftBody.BELLY)
	_ribs_rest = rig.rest(SoftBody.RIBS)
	for bone_name in SoftBody.SHOULDERS:
		_shoulders.append(rig.bone(bone_name))
		_shoulder_rest.append(rig.rest(bone_name))
	for pair: Array in [["belly", [0.42, 0.0]], ["ribs", [0.3, -0.22]], ["shoulder", [0.05, -0.3]]]:
		var value := SoftBody.numbers(breath, pair[0], pair[1], "breath", skin)
		_vectors.append(Vector2(value[0], value[1]) * _size)
	_style_data = _table(breath, "styles")
	_auto = _table(breath, "auto")
	_exert = _table(breath, "exert")
	for mesh in rig.body_meshes():
		if mesh.uses(SoftBody.SKIRT_FRONT[0]):
			_has_skirt = true
			for point in mesh.rest_vertices():
				_skirt_length = maxf(_skirt_length, point.y - rig.rest(&"hip").y)
				_skirt_back = maxf(_skirt_back, rig.rest(&"hip").x - point.x)
	_now = _style(&"calm").duplicate()
	_phase = float(absi(hash(skin)) % 1000) / 1000.0


func _shares(source: Dictionary, key: String, fallback: Array) -> Array:
	var value := SoftBody.numbers(source, key, fallback, "spine", _rig.skin_id)
	var total := absf(float(value[0])) + absf(float(value[1])) + absf(float(value[2]))
	return [float(value[0]) / total, float(value[1]) / total, float(value[2]) / total] if total > 0.01 else fallback


## 資料裡有哪些呼吸方式（過場檢查用）。
static func breath_styles() -> PackedStringArray:
	var section: Variant = RigLibrary.load_json(SoftBody.DATA_PATH).get("breath", {})
	var styles: Variant = (section as Dictionary).get("styles", {}) if section is Dictionary else {}
	return PackedStringArray((styles as Dictionary).keys()) if styles is Dictionary else PackedStringArray()


# --- 脊椎 ---------------------------------------------------------------

## 姿勢資料裡的 chest 是「上身相對骨盆彎多少」：分給骨盆、腰椎、胸椎，總角度不變，所以舊資料的手與頭仍在原來的方向。
## 微微前傾只動脊椎；彎腰撿東西這種大角度，骨盆先轉（髖關節折），脊椎只補一段弧。腿往回轉同樣多，腳不跟著骨盆甩。
func split_spine(pose: Dictionary, before: StringName, now: StringName, progress: float) -> void:
	var bend := float(pose.get(&"chest", 0.0))
	if bend == 0.0:
		return
	var w := smoothstep(_spine_from, _spine_to, absf(bend))
	var a: Array = _postures.get(before, _large)
	var b: Array = _postures.get(now, _large)
	var share := PackedFloat32Array([0.0, 0.0, 0.0])
	for i in 3:
		share[i] = lerpf(float(_small[i]), lerpf(float(a[i]), float(b[i]), progress), w)
	var pelvis := bend * share[0]
	pose[&"hip"] = float(pose.get(&"hip", 0.0)) + pelvis
	pose[&"chest"] = bend * share[1]
	pose[SoftBody.UPPER_CHEST] = float(pose.get(SoftBody.UPPER_CHEST, 0.0)) + bend * share[2]
	for leg in LEGS:
		if pose.has(leg):
			pose[leg] = float(pose[leg]) - pelvis


## 頭低得深的時候上背跟著彎，不是只有脖子往前伸：超過 free 的部分有 back 這麼多改由胸椎彎。臉和手臂的方向不變。
func share_bow(pose: Dictionary) -> void:
	var over := float(pose.get(&"neck", 0.0)) + float(pose.get(&"head", 0.0)) - _bow_free
	if over <= 0.0:
		return
	var turn := over * _bow_back
	pose[SoftBody.UPPER_CHEST] = float(pose.get(SoftBody.UPPER_CHEST, 0.0)) + turn
	for bone_name: StringName in [&"head", SoftBody.ARMS[0], SoftBody.ARMS[1]]:
		pose[bone_name] = float(pose.get(bone_name, 0.0)) - turn


## 把脊椎與頭頸夾在人的活動範圍裡；超出的部分交給下一節（腰彎到底換胸椎，胸椎到底換頸）。躺著的骨盆角度是整個人放平，不夾。
func limit_spine(pose: Dictionary, lying: bool) -> void:
	var carry := 0.0
	for bone_name in SPINE_AND_HEAD:
		if lying and bone_name == &"hip":
			continue
		var want := float(pose.get(bone_name, 0.0)) + carry
		var span: Vector2 = _limits[bone_name]
		var held := clampf(want, span.x, span.y)
		pose[bone_name] = held
		carry = want - held
		if bone_name == &"hip" and carry != 0.0:
			for leg in LEGS:
				if pose.has(leg):
					pose[leg] = float(pose[leg]) + carry


# --- 呼吸 ---------------------------------------------------------------

## 這個姿勢、表情、指定的方式各自對應哪一種呼吸；都沒有就平靜。
func style_for(asked: StringName, posture: StringName, expression: StringName) -> StringName:
	if _style_now == &"" or asked != _style_asked or posture != _style_posture or expression != _style_expression:
		_style_asked = asked
		_style_posture = posture
		_style_expression = expression
		_style_now = _find_style(asked, posture, expression)
	return _style_now


func _find_style(asked: StringName, posture: StringName, expression: StringName) -> StringName:
	if asked != &"":
		if _style_data.has(String(asked)):
			return asked
		RigLibrary.report_once("breath:asked:%s" % asked, "[BodyMotion] 沒有「%s」這種呼吸（有：%s），改用平靜的呼吸。" % [asked, ", ".join(breath_styles())])
		return &"calm"
	for pair: Array in [["pose", posture], ["expression", expression]]:
		var found := str(_table(_auto, pair[0]).get(String(pair[1]), ""))
		if _style_data.has(found):
			return StringName(found)
	return &"calm"


## 一種呼吸方式的數字；壞掉的欄位記一次並用平靜的值。
func _style(key: StringName) -> Dictionary:
	if not _styles.has(key):
		var raw: Variant = _style_data.get(String(key), {})
		if not raw is Dictionary:
			RigLibrary.report_once("breath:%s" % key, "[BodyMotion] %s: breath.styles.%s 要是物件，改用 calm。" % [SoftBody.DATA_PATH, key])
			raw = {}
		var style := {}
		for field in STYLE_KEYS:
			style[field] = SoftBody.number(raw, field, CALM[field], "breath.styles.%s" % key, _rig.skin_id)
		_styles[key] = style
	return _styles[key]


static func _table(source: Dictionary, key: String) -> Dictionary:
	var value: Variant = source.get(key, {})
	return value if value is Dictionary else {}


## 走一格呼吸。rate、extra 是這個人自己的快慢與偶爾的深呼吸；boost 是開口說話前多吸的那一口（0~1）；speed 是跑動速度，跑過會喘一陣子。
func breathe(delta: float, style: StringName, rate: float, extra: float, boost: float, speed: float) -> void:
	if speed != 0.0 or exertion > 0.0:
		var running := smoothstep(_number(_exert, "from", 70.0) * 0.8, _number(_exert, "from", 70.0) * 1.4, absf(speed))
		exertion = move_toward(exertion, 1.0, delta * running / maxf(0.1, _number(_exert, "rise", 2.5))) if running > 0.0 else move_toward(exertion, 0.0, delta / maxf(0.1, _number(_exert, "fall", 12.0)))
	# 換到這種呼吸要慢慢變；已經換完又不喘的時候，數字不會再動，不必每格重算
	if style != _style_blending:
		_style_blending = style
		_style_left = STYLE_SETTLE
	if _style_left > 0.0 or exertion > 0.0:
		_style_left = STYLE_SETTLE if exertion > 0.0 else _style_left - delta
		var want := _style(style)
		var winded := _style(&"winded") if exertion > 0.0 else want
		var tired := smoothstep(0.0, 1.0, exertion)
		var blend := 1.0 - exp(-STYLE_BLEND * delta)
		for key in STYLE_KEYS:
			_now[key] = lerpf(float(_now[key]), lerpf(float(want[key]), float(winded[key]), tired), blend)
	_phase = fposmod(_phase + delta * float(_now["rate"]) / 60.0 * rate, 1.0)
	_boost = lerpf(_boost, boost, 1.0 - exp(-14.0 * delta))
	breath_in = _air(_phase)
	_now["now_depth"] = float(_now["depth"]) * (1.0 + extra * 0.5)


## 一次呼吸的形狀（0 吐完、1 吸滿）：吸氣短、吐氣長，吐完停一下再吸。
func _air(phase: float) -> float:
	var p := fposmod(phase, 1.0)
	var inhale := clampf(float(_now["inhale"]), 0.1, 0.8)
	var exhale := maxf(0.1, 1.0 - inhale - clampf(float(_now["pause"]), 0.0, 0.5))
	if p < inhale:
		return 0.5 - 0.5 * cos(PI * p / inhale)
	return 0.5 + 0.5 * cos(PI * pow(minf(1.0, (p - inhale) / exhale), 0.8))


# --- 每次套用到骨頭 -----------------------------------------------------

## 步伐讓骨盆與肩膀往相反方向轉：side 是前腳在前多少（-1~1，走路的相位），amount 是幅度（0 站著）。
func set_twist(value: float) -> void:
	_twist = value


func set_load(value: Vector2) -> void:
	_load = value


func step_shoulders(delta: float, walking: bool) -> void:
	var blend := 1.0 - exp(-SHOULDER_SPEED * delta)
	if not walking:
		_twist = lerpf(_twist, 0.0, blend)  # 停下來肩膀要轉回正面，不留在最後那一步的角度
	for i in 2:
		var arm := wrapf(_rig.bone(SoftBody.ARMS[i]).rotation, -PI, PI)
		var forward := clampf(-sin(arm), -0.6, 1.0)
		var up := smoothstep(0.9, 2.4, absf(arm))
		_glide[i] = _glide[i].lerp(Vector2(forward * SHOULDER_GLIDE.x, -up * SHOULDER_GLIDE.y) * _size, blend)


## 把呼吸與肩胛寫到骨頭上；同一格會被呼叫好幾次（骨盆高度改了就重套），所以每次都從靜止值算起。
## upper 是這一格胸椎的姿勢角度。
func apply(upper: float) -> void:
	var depth := float(_now.get("now_depth", 1.0))
	var ribs := _air(_phase - _ribs_lag) * depth * float(_now["ribs"]) + _boost
	var lift := _air(_phase - _shoulder_lag) * depth * float(_now["shoulder"]) + _boost * 0.5
	_ribs_now = ribs
	for i in 2:
		_shoulders[i].position = _shoulder_rest[i] + _vectors[2] * lift + _glide[i] \
				+ Vector2(_twist * (-0.9 if i == 0 else 0.9), (_load[i] - 0.3 * _load[1 - i]) * LOAD_DROP) * _size
	var extend := _extend * ribs + LOAD_LEAN * maxf(_load.x, _load.y)
	_upper_chest.rotation = upper - extend
	_neck.rotation += extend * _head_keep
	# 低頭是繞著頭骨下緣點下去，不是繞著領口往前甩：下巴往胸口收，後頸露出來的長度不變
	var nod := maxf(0.0, _neck.rotation + _head.rotation)
	_head.position = _head_rest + (_skull - _skull.rotated(nod)).rotated(-_neck.rotation)


## 腹與胸廓只推動網格，不影響別的骨頭，一格寫一次就好。
func apply_breath() -> void:
	_belly.position = _belly_rest + _vectors[0] * breath_in * float(_now.get("now_depth", 1.0)) * float(_now["belly"])
	_ribs.position = _ribs_rest + _vectors[1] * _ribs_now


# --- 裙襬 ---------------------------------------------------------------

## 長外套與圍裙：前片搭在往前的那條大腿上，後片被往後的那條腿頂開，其餘時候垂直往下；過了膝蓋的部分垂著，不跟著大腿伸出去。
func step_skirts(delta: float, angles: Dictionary, speed: float, height: float) -> void:
	if not _has_skirt:
		return
	var hip := float(angles.get(&"hip", 0.0))
	var thighs := [float(angles[LEGS[0]]), float(angles[LEGS[1]])]
	var lead := 0 if thighs[0] < thighs[1] else 1
	var shin := float(angles[&"leg_front_lower" if lead == 0 else &"leg_back_lower"])
	var drag := clampf(speed * SKIRT_DRAG, -0.2, 0.2)
	# 站著走路時外套只有一部分被大腿頂起來，坐下、蹲下才整片搭在大腿上
	var front := minf(thighs[lead], 0.0)
	front *= lerpf(SKIRT_WALK, 1.0, smoothstep(0.55, 1.0, -front))
	var back := maxf(thighs[1 - lead], 0.0) * 1.1
	# 坐下時後片墊在大腿下面，不會垂直穿過椅面
	back = lerpf(back + drag, thighs[1 - lead] * 0.82, smoothstep(0.7, 1.3, -thighs[1 - lead]))
	var front_hem := lerpf(front, clampf(shin, -0.6, 0.35), 0.55) if front > -0.9 else clampf(shin, -0.6, 0.2) * 0.6
	# 跪下、蹲低時骨盆離地比下襬短：後片往後攤在小腿上，前片往前攤，不會沉進地裡
	var tilt := acos(clampf((height - SKIRT_CLEAR) / _skirt_length, 0.0, 1.0))
	back = maxf(back, tilt) if back > -0.6 else back
	front = minf(front, -tilt * 0.9)
	front_hem = minf(front_hem, -tilt)
	var back_hem := maxf(back * 0.7 + drag * 0.5, tilt)
	# 坐在地上時後片墊在腿下往前鋪平，下擺也往前，不會折回來變成往下的尖角
	if back < -0.6:
		var on_floor := 1.0 - smoothstep(0.35, 0.6, height / _skirt_length)
		var spread := -acos(clampf((height - SKIRT_CLEAR) * 0.3 / _skirt_length, 0.0, 1.0))
		back = lerpf(back, minf(back, spread), on_floor)
		back_hem = lerpf(back_hem, spread, on_floor)
	var goals := [front + drag * 0.3, front_hem + drag * 0.6, back, back_hem]
	# 站著不動時下襬已經垂好，不用再算彈簧
	var settled := true
	for i in 4:
		settled = settled and absf(float(goals[i]) - _skirt_angle[i]) < 0.0005 and absf(_skirt_speed[i]) < 0.0005
	var left := 0.0 if settled else delta
	while left > 0.0:
		var h := minf(left, 1.0 / 60.0)
		for i in 4:
			_skirt_speed[i] += ((float(goals[i]) - _skirt_angle[i]) * SKIRT_STIFFNESS - _skirt_speed[i] * SKIRT_DAMPING) * h
			_skirt_angle[i] += _skirt_speed[i] * h
		left -= h
	# 後片躺平時的厚度比骨盆離地還多：布被身體壓著攤平，不穿到地板下
	var flat := lerpf(1.0, clampf((height - SKIRT_CLEAR) / _skirt_back, SKIRT_FLAT, 1.0), absf(sin(_skirt_angle[2])))
	_rig.bone(SoftBody.SKIRT_BACK[0]).scale = Vector2(flat, 1.0)
	for i in 2:
		var pair := SoftBody.SKIRT_FRONT if i == 0 else SoftBody.SKIRT_BACK
		_rig.bone(pair[0]).rotation = _skirt_angle[i * 2] - hip
		_rig.bone(pair[1]).rotation = _skirt_angle[i * 2 + 1] - _skirt_angle[i * 2]


func _number(source: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = source.get(key, fallback)
	return float(value) if (value is float or value is int) and is_finite(float(value)) else fallback
