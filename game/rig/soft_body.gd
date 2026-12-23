class_name SoftBody
extends RefCounted
## 連續的身體（NE-585）：替人形骨架補上胸椎、肩胛、腹部、胸廓與裙襬骨頭，並決定身體每一點跟著哪幾根骨頭走。
##
## 舊骨架的軀幹只有「骨盆、胸」兩塊板子，彎腰全折在腰上那一條線、肩膀釘死、呼吸只能整個人上下移。
## 這裡在讀進來的骨架定義上加骨頭（同一份 art/rigs/*.json，不另存一套骨架）；所有新骨頭在靜止時不轉不移，
## 靜止的畫面和舊骨架完全一樣，舊的姿勢資料也能直接用。
##
## 權重只看「這一點在靜止時的位置」，不看它屬於哪個零件：外套、襯衫、骨盆疊在同一處就跟著同樣的骨頭，彎下去不會裂開或穿出來。

const DATA_PATH := "res://art/rigs/body_model.json"
const UPPER_CHEST := &"upper_chest"
const BELLY := &"belly"
const RIBS := &"ribs"
const SHOULDERS: Array[StringName] = [&"clavicle_front", &"clavicle_back"]
const ARMS: Array[StringName] = [&"arm_front_upper", &"arm_back_upper"]
const SKIRT_FRONT: Array[StringName] = [&"skirt_front", &"skirt_front_hem"]
const SKIRT_BACK: Array[StringName] = [&"skirt_back", &"skirt_back_hem"]
## 權重表每一欄對應的骨頭（weights_at 的順序）。
const BONES: Array[StringName] = [&"hip", &"chest", UPPER_CHEST, &"clavicle_front", &"clavicle_back", BELLY, RIBS, &"skirt_front", &"skirt_front_hem", &"skirt_back", &"skirt_back_hem"]
const BODY_BONES := 7  ## BONES 前面這幾根是身體，後面是裙襬
const NONE := &""
const COAT := &"coat"
const APRON := &"apron"

const DEFAULTS := {"upper_chest": 0.45, "lumbar_zone": 0.33, "thoracic_zone": 0.3, "shoulder_reach": 0.42, "shoulder_weight": 0.7, "far_shoulder": 0.0, "grid": 1.5}
## 腹部、胸廓：中心相對關節的位置（腰到頸根的比例）、半徑、最大權重。
const BUMPS := {"belly": [0.24, -0.06, 0.42, 0.9], "ribs": [0.26, 0.02, 0.44, 0.9]}

var grid := 1.5

var _hip := Vector2.ZERO
var _waist := Vector2.ZERO
var _upper := Vector2.ZERO
var _thigh := 1.0
var _lumbar := 1.0
var _thoracic := 1.0
var _shoulders: Array[Vector2] = []
var _shoulder_reach := 1.0
var _shoulder_weight := 0.0
var _bump_at: Array[Vector2] = []
var _bump_radius: Array[float] = []
var _bump_weight: Array[float] = []


## 這份骨架能不能補成連續的身體：要有骨盆、腰、頸與兩條掛在胸上的手臂。四足、機器等其他生物維持原樣。
static func suits(definition: Dictionary) -> bool:
	var parents := {}
	var entries: Variant = definition.get("bones", [])
	for entry: Variant in entries if entries is Array else []:
		if entry is Dictionary:
			parents[StringName(str(entry.get("name", "")))] = StringName(str(entry.get("parent", "")))
	return parents.get(&"hip") == &"" and parents.get(&"chest") == &"hip" and parents.get(&"neck") == &"chest" \
			and parents.get(ARMS[0]) == &"chest" and parents.get(ARMS[1]) == &"chest" \
			and parents.get(&"leg_front_upper") == &"hip" and parents.get(&"leg_front_lower") == &"leg_front_upper" and not parents.has(UPPER_CHEST)


## 只推動網格表面、沒有零件或別的骨頭掛在上面的骨頭。
static func is_surface(bone_name: StringName) -> bool:
	return bone_name == BELLY or bone_name == RIBS or SKIRT_FRONT.has(bone_name) or SKIRT_BACK.has(bone_name)


## 這個外觀有沒有裙襬零件；沒有的人不必多帶四根骨頭。
static func has_skirt(skin: Dictionary) -> bool:
	var parts: Variant = skin.get("parts", [])
	for entry: Variant in parts if parts is Array else []:
		if entry is Dictionary and skirt_of(str(entry.get("name", entry.get("texture", "")))) != NONE:
			return true
	return false


## 補上骨頭的骨架定義（不改傳進來的那一份，它是共用快取）。
static func extend(definition: Dictionary, skin_id: String, skirted: bool) -> Dictionary:
	var at := {&"": Vector2.ZERO}
	for entry: Dictionary in definition["bones"]:
		at[StringName(str(entry["name"]))] = RigLibrary.vec2(entry.get("pos")) + (at.get(StringName(str(entry.get("parent", ""))), Vector2.ZERO) as Vector2)
	var tune := tuning("skeleton", skin_id)
	var waist: Vector2 = at[&"chest"]
	var length := waist.distance_to(at[&"neck"])
	var upper := waist.lerp(at[&"neck"], clampf(number(tune, "upper_chest", DEFAULTS["upper_chest"], "skeleton", skin_id), 0.2, 0.8))
	var far_shoulder := Vector2(number(tune, "far_shoulder", DEFAULTS["far_shoulder"], "skeleton", skin_id) * length, 0.0)
	var belly := numbers(tune, "belly", BUMPS["belly"], "skeleton", skin_id)
	var ribs := numbers(tune, "ribs", BUMPS["ribs"], "skeleton", skin_id)
	var knee: Vector2 = (at[&"leg_front_lower"] as Vector2) - (at[&"leg_front_upper"] as Vector2)
	var list: Array = []
	for entry: Dictionary in definition["bones"]:
		var bone_name := StringName(str(entry["name"]))
		var side := ARMS.find(bone_name)
		if side >= 0:
			list.append(_bone(SHOULDERS[side], UPPER_CHEST, (at[bone_name] as Vector2) - upper + (far_shoulder if side == 1 else Vector2.ZERO)))
			list.append(_bone(bone_name, SHOULDERS[side], Vector2.ZERO))
		elif bone_name == &"neck":
			list.append(_bone(bone_name, UPPER_CHEST, (at[bone_name] as Vector2) - upper))
		else:
			list.append(entry)
		if bone_name == &"chest":
			list.append(_bone(UPPER_CHEST, &"chest", upper - waist))
			list.append(_bone(BELLY, &"chest", Vector2(belly[0], belly[1]) * length))
			list.append(_bone(RIBS, UPPER_CHEST, Vector2(ribs[0], ribs[1]) * length))
			for skirt: Array[StringName] in [SKIRT_FRONT, SKIRT_BACK] if skirted else []:
				list.append(_bone(skirt[0], &"hip", Vector2.ZERO))
				list.append(_bone(skirt[1], skirt[0], knee))
	var result := definition.duplicate()
	result["bones"] = list
	return result


static func _bone(bone_name: StringName, parent: StringName, pos: Vector2) -> Dictionary:
	return {"name": String(bone_name), "parent": String(parent), "pos": [pos.x, pos.y]}


## 用建好的骨架靜止位置（骨頭名稱 → 骨架座標）設定權重場。
func setup(at: Dictionary, skin_id: String) -> void:
	var tune := tuning("skeleton", skin_id)
	_hip = at[&"hip"]
	_waist = at[&"chest"]
	_upper = at[UPPER_CHEST]
	var length := maxf(1.0, _waist.distance_to(at[&"neck"]))
	_thigh = maxf(1.0, (at[&"leg_front_upper"] as Vector2).distance_to(at[&"leg_front_lower"]))
	# 腰的彎曲不越過髖關節：骨盆本身是硬的
	_lumbar = minf(number(tune, "lumbar_zone", DEFAULTS["lumbar_zone"], "skeleton", skin_id) * length, maxf(1.0, _hip.y - _waist.y))
	_thoracic = maxf(0.5, number(tune, "thoracic_zone", DEFAULTS["thoracic_zone"], "skeleton", skin_id) * length)
	_shoulder_reach = maxf(0.5, number(tune, "shoulder_reach", DEFAULTS["shoulder_reach"], "skeleton", skin_id) * length)
	_shoulder_weight = clampf(number(tune, "shoulder_weight", DEFAULTS["shoulder_weight"], "skeleton", skin_id), 0.0, 1.0)
	grid = clampf(number(tune, "grid", DEFAULTS["grid"], "skeleton", skin_id), 0.75, 4.0)
	_shoulders = [at[SHOULDERS[0]], at[SHOULDERS[1]]]
	for pair: Array in [["belly", BELLY], ["ribs", RIBS]]:
		var bump := numbers(tune, pair[0], BUMPS[pair[0]], "skeleton", skin_id)
		_bump_at.append(at[pair[1]])
		_bump_radius.append(maxf(0.5, float(bump[2]) * length))
		_bump_weight.append(clampf(float(bump[3]), 0.0, 1.0))


## 靜止位置 p 的權重（順序同 BONES，總和 1）。skirt 是裙襬種類；extent 是那個零件的前後範圍（x 後緣、y 前緣），分前片與後片用。
func weights_at(p: Vector2, skirt: StringName = NONE, extent := Vector2.ZERO) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(BONES.size())
	var lumbar := 1.0 - smoothstep(_waist.y - _lumbar, _waist.y + _lumbar, p.y)
	var thoracic := 1.0 - smoothstep(_upper.y - _thoracic, _upper.y + _thoracic, p.y)
	w[0] = 1.0 - lumbar
	w[1] = lumbar * (1.0 - thoracic)
	w[2] = lumbar * thoracic
	for i in _bump_at.size():
		var bump := _bump_weight[i] * (1.0 - smoothstep(0.1, 1.0, _bump_at[i].distance_to(p) / _bump_radius[i]))
		for j in BODY_BONES:
			w[j] *= 1.0 - bump
		w[5 + i] += bump
	# 肩膀附近的衣料跟著肩胛走，手臂根部才不會和身體錯開；兩肩重疊的地方各分一半
	var front := _shoulder_weight * (1.0 - smoothstep(0.2, 1.0, _shoulders[0].distance_to(p) / _shoulder_reach))
	var back := _shoulder_weight * (1.0 - smoothstep(0.2, 1.0, _shoulders[1].distance_to(p) / _shoulder_reach))
	if front + back > 0.0:
		var most := maxf(front, back)
		for j in BODY_BONES:
			w[j] *= 1.0 - most
		w[3] += most * front / (front + back)
		w[4] += most * back / (front + back)
	if skirt != NONE:
		var hang := smoothstep(_hip.y - 0.12 * _thigh, _hip.y + 0.5 * _thigh, p.y)
		var fore := 1.0 if skirt == APRON else smoothstep(extent.x, extent.y, p.x)
		var hem := smoothstep(_hip.y + _thigh * 0.72, _hip.y + _thigh * 1.16, p.y)
		for j in BODY_BONES:
			w[j] *= 1.0 - hang
		w[7] = hang * fore * (1.0 - hem)
		w[8] = hang * fore * hem
		w[9] = hang * (1.0 - fore) * (1.0 - hem)
		w[10] = hang * (1.0 - fore) * hem
	return w


## 哪些零件是裙襬；沒登記的回傳空。
static func skirt_of(part_name: String) -> StringName:
	var table: Variant = RigLibrary.load_json(DATA_PATH).get("skirts", {})
	var kind := StringName(str((table as Dictionary).get(part_name, ""))) if table is Dictionary else NONE
	if kind in [NONE, COAT, APRON]:
		return kind
	RigLibrary.report_once("body.skirt:" + part_name, "[SoftBody] %s: skirts.%s 只能是 coat 或 apron（現在是 %s），當成一般零件。" % [DATA_PATH, part_name, kind])
	return NONE


## 一個區段的設定：共用資料加上這個角色自己的 npc.body.<區段>。
static func tuning(section: String, skin_id: String) -> Dictionary:
	var base: Variant = RigLibrary.load_json(DATA_PATH).get(section, {})
	var result: Dictionary = (base as Dictionary).duplicate() if base is Dictionary else {}
	if not base is Dictionary:
		RigLibrary.report_once("body:" + section, "[SoftBody] %s: %s 要是物件，全部用預設值。" % [DATA_PATH, section])
	var npc: Variant = RigLibrary.load_json(HumanoidAnimator.MOTION_PATH % skin_id).get("npc", {})
	var body: Variant = (npc as Dictionary).get("body", {}) if npc is Dictionary else {}
	var mine: Variant = (body as Dictionary).get(section, {}) if body is Dictionary else {}
	if mine is Dictionary:
		result.merge(mine, true)
	else:
		RigLibrary.report_once("body:%s:%s" % [skin_id, section], "[SoftBody] art/motion/%s.json: npc.body.%s 要是物件，用共用資料。" % [skin_id, section])
	return result


## 讀一個數字；不是有限數字就記一次是哪一筆，改用 fallback。
static func number(source: Dictionary, key: String, fallback: float, where: String, skin_id: String) -> float:
	var value: Variant = source.get(key, fallback)
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	RigLibrary.report_once("body:%s:%s:%s" % [skin_id, where, key], "[SoftBody] %s（或 art/motion/%s.json 的 npc.body）: %s.%s 不是有限數字，改用 %s。" % [DATA_PATH, skin_id, where, key, fallback])
	return fallback


## 讀一組數字（長度要和 fallback 一樣）；壞掉就整組用 fallback。
static func numbers(source: Dictionary, key: String, fallback: Array, where: String, skin_id: String) -> Array:
	var value: Variant = source.get(key, fallback)
	var valid: bool = value is Array and (value as Array).size() == fallback.size()
	if valid:
		for item: Variant in value:
			valid = valid and (item is float or item is int) and is_finite(float(item))
	if valid:
		return value
	RigLibrary.report_once("body:%s:%s:%s" % [skin_id, where, key], "[SoftBody] %s（或 art/motion/%s.json 的 npc.body）: %s.%s 要是 %d 個有限數字，改用 %s。" % [DATA_PATH, skin_id, where, key, fallback.size(), fallback])
	return fallback
