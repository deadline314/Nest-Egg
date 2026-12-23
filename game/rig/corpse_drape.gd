class_name CorpseDrape
extends RefCounted
## 躺平的身體各部位自己貼到地面（NE-589）：頭、胸、大腿、小腿、腳各有厚度，只看最低的一根骨頭時，
## 厚的地方陷進地裡、薄的地方懸空。厚度來自零件圖的外輪廓（tools/art/build_body_outlines.py），臉朝下與仰躺自然不同，不逐角色手填。

const OUTLINES := "res://art/rigs/body_outlines.json"
## 由骨盆往外依序放下：[要轉的骨頭, 一起算輪廓的骨頭, 懸著時最多往下轉幾弧度]。
## 上臂不放下：手擺在哪是每具屍體自己的差異，前臂再讓手落到地上。
const LIMBS: Array = [
	[&"chest", [&"chest"], 0.6],
	[&"neck", [&"neck", &"head"], 0.9],
	[&"leg_front_upper", [&"leg_front_upper"], 0.65],
	[&"leg_front_lower", [&"leg_front_lower", &"foot_front"], 0.9],
	[&"leg_back_upper", [&"leg_back_upper"], 0.65],
	[&"leg_back_lower", [&"leg_back_lower", &"foot_back"], 0.9],
	[&"arm_front_upper", [&"arm_front_upper"], 0.0],
	[&"arm_front_lower", [&"arm_front_lower", &"hand_front"], 0.4],
	[&"arm_back_upper", [&"arm_back_upper"], 0.0],
	[&"arm_back_lower", [&"arm_back_lower", &"hand_back"], 0.4],
]
## 仰躺時屈起來的膝蓋要還是屈著：整條腿一起放到腳跟碰地。
const WHOLE_LEGS := {&"leg_front_upper": [&"leg_front_upper", &"leg_front_lower", &"foot_front"], &"leg_back_upper": [&"leg_back_upper", &"leg_back_lower", &"foot_back"]}
const SETTLE_DEPTH := 0.7  # 衣服與身體被壓扁一點：最低的地方貼到地面下這麼多像素，旁邊薄的地方才不會留縫
const MIN_LEVER := 0.35  # 離關節不到這一段長度的這個比例，靠轉動抬不起來：硬轉會把胸口整個翹起，改由整個身體墊高
const PRONE_LEGS: Array[StringName] = [&"leg_front_upper", &"leg_front_lower", &"foot_front", &"leg_back_upper", &"leg_back_lower", &"foot_back"]
const PRONE_LEAN := 0.4  # 臉朝下時整個人最多傾斜幾弧度（肚子墊高上身，腳尖在下）
const LEAN_STEPS := 14  # 傾斜的角度對半找幾次：找 8 次的間距是 0.006 弧度，兩具一樣的身體會因為浮點誤差各選一格，躺得不一樣
const FACE_UP_LEAN := 0.15  # 仰躺時最多傾斜幾弧度（背上的氣瓶墊高肩膀，骨盆還是落地）
const CHEST_OPEN := 0.45  # 駝背的人上身最多打直幾弧度
const PRONE_BEND := 0.17  # 臉朝下時大腿與骨盆最多彎幾弧度（10 度），胸口最多再往下放這麼多
const HEAD_REACH := 0.995  # 頭連頸相對胸口最多轉幾弧度（人的脖子大約 55 度）
const KNEES: Array[StringName] = [&"leg_front_lower", &"leg_back_lower"]
const KNEE_BENT := 0.3  # 膝蓋彎超過這麼多弧度就算屈著
const KNEE_STRAIGHT := -0.08  # 膝蓋放下時最多反折這麼多

var turns: Dictionary[StringName, float] = {}  ## 骨頭 → 躺定時比姿勢多轉幾弧度；還沒算過是空的

var _rig: CharacterRig
var _outline: Dictionary[StringName, PackedVector2Array] = {}
var _arms: Array[StringName] = []
var _worn := -1
var _side := 1.0  # 上一次量的那一段往哪邊伸：往下轉是正還是負


func _init(rig: CharacterRig) -> void:
	_rig = rig


## 這個外觀有沒有輪廓資料；沒有的角色沿用以骨頭高度躺平的舊規則。
static func covers(skin_id: String) -> bool:
	return RigLibrary.load_json(OUTLINES).has(skin_id)


## 身體最低到哪裡（骨架空間，往下為正）。手臂不算：壓在身下的手臂不會把人墊高。
func lowest(at: Dictionary, angle: Dictionary) -> float:
	_refresh()
	var low := -INF
	for bone_name in _outline:
		if bone_name not in _arms:
			low = maxf(low, _low(bone_name, at, angle))
	return low


## 照落地的進度（0～1）把算好的角度加到這一格的姿勢上。
func apply(landing: float) -> void:
	for bone_name in turns:
		_rig.bone(bone_name).rotation += turns[bone_name] * landing
	if turns.has(&"neck") and _rig.has_bone(&"head"):
		var head := _rig.bone(&"head").rotation
		_rig.bone(&"neck").rotation = clampf(_rig.bone(&"neck").rotation + head, -HEAD_REACH, HEAD_REACH) - head


static func _is_arm(bone_name: StringName) -> bool:
	return String(bone_name).begins_with("arm_") or String(bone_name).begins_with("hand_")


## 骨架現在擺成躺定的姿勢，算出每根骨頭還要多轉幾弧度。每具身體只算一次（落地前），
## 之後每格照倒下的進度加上去。會改骨頭的角度，forward 重算位置；呼叫的人負責把姿勢擺回來。
## 先傾斜整個人，再放四肢：臉朝下時肚子與腳尖撐住身體，胸、骨盆、大腿接近一直線（肚子厚的人只看各部位有沒有碰地的話，會折成跪趴）；
## 仰躺時胸口（或背上的東西）與骨盆撐住身體。手臂最後放。
func solve(at: Dictionary, angle: Dictionary, forward: Callable) -> void:
	_refresh()
	if not _outline.has(&"hip") or not _outline.has(&"chest"):
		return
	for bone_name: StringName in [&"hip"] + LIMBS.map(func(limb: Array) -> StringName: return limb[0]):
		if _rig.has_bone(bone_name):
			turns[bone_name] = -_rig.bone(bone_name).rotation
	var support: Array = [&"hip", &"chest"]  # 頭垂得比較低時是脖子抬起來，不是整個人墊高
	if float(angle[&"hip"]) < 0.0:
		_lean([&"chest"], [&"hip"], FACE_UP_LEAN, at, angle, forward)
	else:
		_open_chest(at, angle, forward)
		_lay_on(_lowest_of(support, at, angle), false, at, angle, forward)  # 垂著的腿先抬到齊平，剩下的高低差才傾斜整個人
		_lean([&"hip", &"chest"], PRONE_LEGS, PRONE_LEAN, at, angle, forward)
		support += PRONE_LEGS
	_lay_on(_lowest_of(support, at, angle), false, at, angle, forward)
	_lay_on(lowest(at, angle), false, at, angle, forward)
	_lay_on(lowest(at, angle), true, at, angle, forward)
	for bone_name in turns:
		turns[bone_name] += _rig.bone(bone_name).rotation


## 駝背的人臉朝下時把上身打直，胸口與骨盆就能一起貼地。肚子太厚、打直也貼不到的人不動，免得上身往後折。
func _open_chest(at: Dictionary, angle: Dictionary, forward: Callable) -> void:
	var chest := _rig.bone(&"chest")
	var before := chest.rotation
	var turn := _turn_to(_low(&"hip", at, angle), &"chest", [&"chest"], at, angle)
	if turn * _side >= 0.0 or absf(turn) > CHEST_OPEN:
		return
	chest.rotation += turn
	forward.call()
	if _low(&"chest", at, angle) > _low(&"hip", at, angle) + 1.0:
		chest.rotation = before
		forward.call()


## 以骨盆為軸傾斜整個人，直到 front 與 back 兩組骨頭一樣低；最多 limit 弧度。
func _lean(front: Array, back: Array, limit: float, at: Dictionary, angle: Dictionary, forward: Callable) -> void:
	var hip := _rig.bone(&"hip")
	var start := hip.rotation
	var side := signf((at[&"chest"] as Vector2).x - (at[&"hip"] as Vector2).x)  # 身體往哪邊躺：往正轉是頭往下還是往上
	var from := -limit
	var to := limit
	for i in LEAN_STEPS:
		var middle := (from + to) * 0.5
		hip.rotation = start + middle * side
		forward.call()
		if _lowest_of(front, at, angle) < _lowest_of(back, at, angle):
			from = middle
		else:
			to = middle


func _lowest_of(bones: Array, at: Dictionary, angle: Dictionary) -> float:
	var low := -INF
	for bone_name: StringName in bones:
		if _outline.has(bone_name):
			low = maxf(low, _low(bone_name, at, angle))
	return low


func _lay_on(ground: float, arms: bool, at: Dictionary, angle: Dictionary, forward: Callable) -> void:
	var face_up := float(angle[&"hip"]) < 0.0
	for limb: Array in LIMBS:
		var bone := _rig.bone(limb[0])
		if bone == null or _is_arm(limb[0]) != arms:
			continue
		var thigh: bool = limb[0] in WHOLE_LEGS
		var bent: bool = thigh and _rig.bone(WHOLE_LEGS[limb[0]][1]).rotation > KNEE_BENT
		var turn := _turn_to(ground, limb[0], WHOLE_LEGS[limb[0]] if face_up and bent else limb[1], at, angle)
		if turn * _side > 0.0:  # 陷進去的一定抬起來，懸著的只放下關節轉得到的程度
			turn = minf(absf(turn), float(limb[2])) * _side
		if not face_up and thigh:
			turn = clampf(turn, -PRONE_BEND - bone.rotation, PRONE_BEND - bone.rotation)
		if not face_up and limb[0] == &"chest":  # 要不要往上打直已經先決定了，這裡只往下放；打直過的不再放
			var lowered := bone.rotation + float(turns[&"chest"])
			turn = clampf(turn, 0.0, PRONE_BEND - lowered) if lowered >= 0.0 else 0.0
		if limb[0] in KNEES:
			turn = maxf(turn, minf(0.0, KNEE_STRAIGHT - bone.rotation))
		bone.rotation += turn
		forward.call()
		if face_up and limb[0] in KNEES:
			# 膝蓋已經打直、腳跟還陷著：改由整條腿抬起來。
			var upper := StringName(String(limb[0]).replace("_lower", "_upper"))
			turn = _turn_to(ground, upper, WHOLE_LEGS[upper], at, angle)
			if turn * _side < 0.0:
				_rig.bone(upper).rotation += turn
				forward.call()


## 繞著 pivot 轉多少，這幾根骨頭的輪廓才會剛好碰到 ground：陷進去的往上抬、懸著的往下放。
func _turn_to(ground: float, pivot: StringName, bones: Array, at: Dictionary, angle: Dictionary) -> float:
	var center: Vector2 = at[pivot]
	var height := ground - center.y
	var points := PackedVector2Array()
	var reach := Vector2.ZERO
	for bone_name: StringName in bones:
		if not _outline.has(bone_name):
			continue
		var frame := Transform2D(float(angle[bone_name]), (at[bone_name] as Vector2) - center)
		for point in _outline[bone_name]:
			var placed := frame * point
			points.append(placed)
			if absf(placed.x) > absf(reach.x):
				reach = placed
	var side := signf(reach.x)
	_side = side
	var least := INF  # 往下轉的弧度（負＝往上抬），最先碰到地面的那一點決定
	for point in points:
		var length := point.length()
		if point.x * side < absf(reach.x) * MIN_LEVER:
			continue  # 緊貼著關節或在另一側的凸起，轉不開
		least = minf(least, asin(clampf(height / length, -1.0, 1.0)) - asin(point.y / length))
	return 0.0 if least == INF else least * side


func _low(bone_name: StringName, at: Dictionary, angle: Dictionary) -> float:
	var across := sin(float(angle[bone_name]))
	var along := cos(float(angle[bone_name]))
	var low := -INF
	for point in _outline[bone_name]:
		low = maxf(low, point.x * across + point.y * along)
	return (at[bone_name] as Vector2).y + low


## 盔甲碎掉之後身體變薄，外層數目變了就重新整理。頭髮、衣襬的彈簧骨不算：垂在身體下面時會把整個人墊高。
func _refresh() -> void:
	if _worn == _rig.armor_worn():
		return
	_worn = _rig.armor_worn()
	_outline.clear()
	var skin := RigLibrary.character(_rig.skin_id)
	var textures: Dictionary = skin.get("textures", {})
	var outlines: Dictionary = RigLibrary.load_json(OUTLINES).get(_rig.skin_id, {})
	var scale := Vector2.ONE * float(skin.get("texture_scale", 0.25))
	var body: Array[StringName] = [&"hip"]
	for limb: Array in LIMBS:
		body.append_array(limb[1])
	for part: Dictionary in skin.get("parts", []):
		var tex_name := str(part.get("texture", ""))
		var bone_name := StringName(str(part.get("bone", "")))
		var entry: Variant = outlines.get(tex_name)
		if bone_name not in body or not entry is Dictionary or not _rig.has_bone(bone_name) or not _rig.wears_part(str(part.get("name", tex_name))):
			continue
		var pivot := RigLibrary.vec2((textures[tex_name] as Dictionary).get("pivot"))
		var frame := Transform2D(float(part.get("rotation", 0.0)), scale, 0.0, RigLibrary.vec2(part.get("offset")))
		var points: PackedVector2Array = _outline.get(bone_name, PackedVector2Array())
		for point: Array in (entry as Dictionary).get("hull", []):
			points.append(frame * (Vector2(point[0], point[1]) - pivot))
		_outline[bone_name] = Geometry2D.convex_hull(points)
		if _is_arm(bone_name) and bone_name not in _arms:
			_arms.append(bone_name)
