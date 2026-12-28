class_name RigTurn
extends RefCounted
## 轉身（NE-590）：側面骨架轉向時，當成有厚度的身體轉過去，不是一張紙翻面。
##
## 面向與動作在按下的那一格就換好，這裡只改「畫出來的樣子」：
##  - 每個關節有前後厚度（depth）。轉角 a 從 180°（剛翻面，看起來和翻面前一樣）走到 0°，
##    畫面上的 x ＝ 原本的 x × cos a ＋ 厚度 × sin a；近的手從身體前面經過，胸前的手與槍不縮短成一片。
##  - 頭先轉、肩膀與槍跟上、骨盆最後，馬尾與衣襬再晚一點。
##  - 腳留在原地：轉身後的前腳就是原本的後腳，所以兩腳對調就好。支撐腳踩著不動，另一腳先跨過去。
##  - 有正面與斜前方的圖（turn.json 的 art）就在中間那幾格換上；沒有的角色只做厚度位移。
## 順序：骨架動完 → present() 改骨頭 → 畫；下一格動作開始前 restore() 還原，動畫器永遠看不到改過的骨頭。

enum Group { HEAD, CHEST, HIP, HAIR }

const FILE := "turn.json"
const DEFAULTS := {
	## 每一種轉身，骨盆轉完要幾格；頭、肩膀早幾格轉完，頭髮晚幾格。
	"frames": {"stand": 7.0, "run": 7.0, "flick": 5.0, "lying": 18.0},
	"early": {"head": 2.0, "chest": 1.0},
	"hair_late": 4.0,
	## 有髮束的角色（馬尾）：髮尾又比髮根晚幾格。
	"hair_tip": 7.0,
	## 兩隻腳換好位置要幾格。
	"feet": {"stand": 9.0, "run": 18.0, "flick": 8.0, "lying": 0.0},
	## 途中身體最多壓低多少（骨架像素）。
	"drop": {"stand": 0.7, "run": 0.0, "flick": 0.5, "lying": 0.0},
	## 跑步急轉：煞車的腳踩在骨盆的舊方向外側多遠、另一隻腳往新方向跨多遠（骨架像素，從翻面那一刻的位置算）；
	## 撐住時身體壓低、骨盆往新方向挪多少，上身往新方向倒幾弧度。
	"brake": {"plant": 11.0, "stride": 10.0, "drop": 4.0, "shift": 2.5, "lean": 0.3},
	"step_lift": 3.0,
	## 關節離身體中線的厚度（骨架像素）。
	"depth": {"shoulder": 4.1, "elbow": 4.9, "hand": 1.2, "hang": 4.6, "hip": 2.2},
	## 離正側面幾度以上換斜前方的圖、幾度以上換正面的圖。
	"quarter_from": 17.0,
	"front_from": 60.0,
	## 背對鏡頭轉過側面幾度以上換背面的圖；沒有背面圖就用側面圖收窄帶過。
	"back_from": 40.0,
	"foot_min_width": 0.5,
	"weapon_min_length": 0.34,
	## 沒有正面圖的角色：轉到正面時，頭與軀幹收窄到幾成、整個人暗到幾成（只有幾格，換邊那一格才不會跳）。
	"narrow": {"head": 0.8, "trunk": 0.88},
	"shade": 0.8,
}
## 胸前的手臂離身體這麼遠以上（骨架像素）才畫到身體前面。
const FRONT_MARGIN := 2.0
const FAR_HAND_Z := 6
## 轉離正側面這麼多（sin）以上，兩條腿才照斜角排前後。
const LAYER_SWAP_FROM := 0.3
const LEG_REACH := 0.985
const LEGS := 0
const FAR_HAND := 1
const ARMS := 2
## 背對鏡頭時，胸前的手臂與武器往後挪這麼多層，被身體擋住（兩條腿之間還看得到）。
const BEHIND_BODY := 11
const MAX_EXTRA_DROP := 5.0
## 正面的靴筒跟著小腿斜幾成、最多多斜（每高 1 往旁邊多少）。
const BOOT_LEAN := 0.7
const BOOT_LEAN_MAX := 0.7
## 趴著轉到正對鏡頭時，腿在畫面上最少剩幾成長。
const LYING_MIN := 0.25
## 跨步的那隻腳在前面這一段時間走完，支撐腳才起步。
const FIRST_STEP := 0.55
## 急轉的時間表（格）：煞車的腳第幾格踩下、第幾格推離；另一隻腳第幾格起步、第幾格踩下、第幾格交還給跑步動作。
const BRAKE_DOWN := 3.0
const BRAKE_OFF := 9.0
const STRIDE_FROM := 3.0
const STRIDE_DOWN := 8.0
const STRIDE_OFF := 13.0
const LEAN_RATE := 0.22
## 沒拿東西的遠手，一開始轉就收到骨盆後面，轉完再放回去：不然會從兩腿的縫露出一塊膚色。
const TUCK_IN := 0.5
const TUCK_OUT := 0.25
const TUCK_SIDE := Vector2(-1.0, -2.5)
const TUCK_FRONT := Vector2(2.5, -1.0)

var _rig: CharacterRig
var _spec: Dictionary = DEFAULTS
var _bones: Array[Bone2D] = []
var _names: Array[StringName] = []
var _parents := PackedInt32Array()
var _groups := PackedInt32Array()
var _depths := PackedFloat32Array()
## 過中線時平順地換邊（手肘、手），不是一格跳過去。
var _glides := PackedByteArray()
var _saved: Array[Transform2D] = []
var _flat: Array[Transform2D] = []
var _shown: Array[Transform2D] = []
## 這一格每一組轉角的 cos、sin，與每根骨頭因厚度往旁邊移多少。
var _cos := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var _sin := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _shift := PackedFloat32Array()
## 每根骨頭離上一根多遠（長度不會變）；垂著的手比握槍的手多往外多少。
var _spans := PackedFloat32Array()
var _hang := 0.0
var _saved_weapon := Transform2D.IDENTITY
var _applied := false

## 每一組還剩多少角度、從哪裡開始、第幾格、總共幾格。
var _angle := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _from := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _time := 0.0
var _length := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
## 髮尾比髮根晚幾格；0＝沒有髮束，或已經到了。
var _tip := 0.0
var _drop := 0.0
var _upper_ready := false
var _starting := false
## 這一格的骨架直接畫在終點，不和上一格補間：零件左右翻過去時座標變號，補間會算到錯的地方。
var unblended := false
var _was_applied := false

## 腿：[髖, 膝, 踝] 的骨頭編號，前後各一條。
var _legs: Array[PackedInt32Array] = []
var _old_feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _old_feet_angle := PackedFloat32Array([0.0, 0.0])
var _leg_from: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leg_angle_from := PackedFloat32Array([0.0, 0.0])
var _leg_now: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
## 鞋子從原本的角度轉到新的角度走了幾成。
var _foot_turn := PackedFloat32Array([1.0, 1.0])
var _leg_time := 0.0
var _leg_length := 0.0
var _support := 0
## 正面時兩邊的髖各站在自己那隻腳的一側（1 或 -1），腿才不會交叉。
var _hip_side := 1.0
var _planted := false
var _brakes := false
## 急轉時身體往新方向倒了幾成（-1～1，正的朝著現在的面向）。
var _lean := 0.0
var _tuck := 0.0
var _root_x := 0.0
var _begin_root_x := 0.0
var _facing := 0
var _spinning := false
## 上一格畫的是招式自己的轉身。
var _spun := false

## 腿的圖層對調：前半圈，轉身後的前腿還在遠的那一側。[零件, 平常的 z, 對調的 z]
var _leg_layers: Array[Array] = []
var _far_hand_layers: Array[Array] = []
var _arm_layers: Array[Array] = []
## 這幾組圖層現在有沒有對調。
var _moved := PackedByteArray([0, 0, 0])
var _holster: Array[Node2D] = []
var _holster_rest: Array[Transform2D] = []
var _art: Array[Dictionary] = []
## 常用的骨頭編號，每格不必用名字找。
var _hip := -1
var _chest := -1
var _hand_back := -1
## [上臂, 前臂, 手]，前後各一條。
var _arms: Array[PackedInt32Array] = []
var _has_back := false
## 沒有正面圖（或轉到背面卻沒有背面圖）時要收窄的頭與軀幹；圖都有的角色是空的。
var _narrowed: Array[Vector2] = []


## 趴在地上轉（NE-604）：腿跟著身體一起橫過去，不跨步也不找地面。
var _lying := false


func _init(rig: CharacterRig) -> void:
	_rig = rig
	var path := RigLibrary.character_dir(rig.skin_id).path_join(FILE)
	if ResourceLoader.exists(path):
		_spec = DEFAULTS.duplicate(true)
		_merge_numbers(_spec, RigLibrary.load_json(path), path)
	for name in rig.bone_order():
		_names.append(name)
		_bones.append(rig.bone(name))
		_parents.append(_names.find(rig.parent_of(name)))
		_groups.append(_group_of(name))
		_glides.append(0)
		_depths.append(0.0)
		_shift.append(0.0)
		_spans.append(rig.rest(name).length())
		_saved.append(Transform2D.IDENTITY)
		_flat.append(Transform2D.IDENTITY)
		_shown.append(Transform2D.IDENTITY)
	var depth: Dictionary = _spec["depth"]
	for side: String in ["front", "back"]:
		var sign := 1.0 if side == "front" else -1.0
		_set_depth("arm_%s_upper" % side, sign * float(depth["shoulder"]), false)
		_set_depth("arm_%s_lower" % side, sign * float(depth["elbow"]), true)
		_set_depth("hand_%s" % side, sign * float(depth["hand"]), true)
		var arm := PackedInt32Array()
		for part: String in ["arm_%s_upper", "arm_%s_lower", "hand_%s"]:
			arm.append(_names.find(StringName(part % side)))
		if not arm.has(-1):
			_arms.append(arm)
		var leg := PackedInt32Array()
		for part: String in ["leg_%s_upper", "leg_%s_lower", "foot_%s"]:
			leg.append(_names.find(StringName(part % side)))
		if not leg.has(-1):
			_legs.append(leg)
			_depths[leg[0]] = sign * float(depth["hip"])
	_hang = float(depth["hang"]) - float(depth["hand"])
	_hip = _names.find(&"hip")
	_chest = _names.find(&"chest")
	_hand_back = _names.find(&"hand_back")
	_collect_layers()
	_load_art(path)
	_has_back = _art.any(func(entry: Dictionary) -> bool: return (entry["sprites"] as Array).size() > 2 and entry["sprites"][2] != null)
	if not _has_back:
		var narrow: Dictionary = _spec["narrow"]
		for i in _names.size():
			if i == _hip or i == _chest or _groups[i] == Group.HEAD:
				_narrowed.append(Vector2(i, narrow["head"] if _groups[i] == Group.HEAD else narrow["trunk"]))


## 有沒有在轉（畫出來的樣子和動畫器的姿勢不一樣）。
func is_active() -> bool:
	return _tip > 0.0 or body_turning()


## 身體還在轉；馬尾的髮尾晚一點才到，不算在內。
func body_turning() -> bool:
	return _angle[Group.HEAD] != 0.0 or _angle[Group.CHEST] != 0.0 or _angle[Group.HIP] != 0.0 or _angle[Group.HAIR] != 0.0 or _leg_time < _leg_length or _lean != 0.0 or _tuck > 0.0


## 這一格的 present() 會改骨頭。
func will_show() -> bool:
	return _starting or is_active()


## 上半身還在轉，或這一格剛翻面。
func upper_turning() -> bool:
	return _starting or _angle[Group.CHEST] > 0.0


## 上半身的畫面橫向比例（1＝已經朝向新的方向，-1＝還是原本的方向）；手上的近戰武器跟著它轉。
func upper_width() -> float:
	return cos(_angle[Group.CHEST]) if _applied else 1.0


func upper_angle() -> float:
	return _angle[Group.CHEST] if _applied else 0.0


## 正在演招式裡的整圈轉身（present_spin）。
func is_spinning() -> bool:
	return _spinning and _applied


## 招式裡轉到背對鏡頭：看得到背，胸前的手與武器被身體擋住。
func faces_away() -> bool:
	return is_spinning() and _art_index(_angle[Group.CHEST]) == 2


## 上半身往面向傾了幾弧度（急轉）；手上的近戰武器跟著它轉。
func upper_tilt() -> float:
	return _tilt() if _applied else 0.0


## 上半身與槍立刻到位（開火、出招）：子彈一定從畫面上的槍口出去，腿照常收尾。
func snap_upper() -> void:
	restore()
	_upper_ready = true
	_angle[Group.HEAD] = 0.0
	_angle[Group.CHEST] = 0.0
	_drop = 0.0
	_lean = 0.0
	_tuck = 0.0


## 招式裡自己轉身（NE-653）：每一組直接給角度，不照時間走。0＝側面；0→-π 先轉成背對鏡頭再朝後，π→0 從正面轉回來。
## 兩隻腳照動作給的位置踩，不另外跨步。angles＝(骨盆, 胸口, 頭)；頭髮跟著胸口。骨架與武器都動完之後呼叫。
func present_spin(input: RigInput, angles: Vector3) -> void:
	restore()
	if angles.abs().distance_squared_to(Vector3.ONE * TAU) < 0.0001:  # 整圈轉完就是原本的樣子，不再照轉身的畫法畫
		angles = Vector3.ZERO
	_angle[Group.HIP] = angles.x
	_angle[Group.CHEST] = angles.y
	_angle[Group.HEAD] = angles.z
	_angle[Group.HAIR] = angles.y
	_tip = 0.0
	_starting = false
	_leg_time = _leg_length
	_drop = 0.0
	_lean = 0.0
	_tuck = 0.0
	_brakes = false
	_hip_side = 1.0
	_spinning = true
	_spun = true
	if is_active():
		_project(input)
	# 零件左右翻面時座標變號，不能和上一格補間
	_was_applied = true
	unblended = true
	_rig.reset_physics_interpolation()


## 整圈轉身時，遠的那隻手握回桿子上的這一點（世界座標）：武器比胸口多轉的部分，投影時還不知道。present_spin 與武器都畫好之後呼叫。
func hold_far_hand(point: Vector2) -> void:
	if not is_spinning() or _arms.size() != 2 or _arms[1][2] != _hand_back:
		return
	var arm := _arms[1]
	var shoulder := _shown[arm[0]].origin
	var hand := _rig.to_local(point) - _shown[arm[2]].basis_xform(_rig.shaft_grip_offset(&"hand_back"))
	var length := _spans[arm[1]] + _spans[arm[2]]
	hand = shoulder + (hand - shoulder).limit_length(length)
	var bend := sqrt(maxf(0.0, length * length - hand.distance_squared_to(shoulder))) * 0.5
	var hanging := (shoulder + hand) * 0.5 + Vector2(0.0, bend * 0.6)  # 手肘朝下垂，另一部分彎曲朝著鏡頭
	_shown[arm[1]].origin = hanging.lerp(_shown[arm[1]].origin, smoothstep(0.0, 1.0, _cos[Group.CHEST]))  # 越接近側面越接回平常的手肘
	_shown[arm[2]].origin = hand
	_aim_bone(arm[0], _shown[arm[1]].origin, _spans[arm[1]])
	_aim_bone(arm[1], hand, _spans[arm[2]])
	for i in arm:
		_bones[i].transform = _shown[_parents[i]].affine_inverse() * _shown[i]


## 整個到位（衝刺、受傷、死亡、過場接手）。
func finish() -> void:
	_tip = 0.0
	restore()
	_spinning = false
	_starting = false
	_angle.fill(0.0)
	_leg_time = _leg_length
	_drop = 0.0
	_lean = 0.0
	_tuck = 0.0


## 把骨頭、圖層與零件還給動畫器。每一格動作開始前、以及裝甲或姿勢零件要改之前呼叫。
func restore() -> void:
	if not _applied:
		return
	_applied = false
	for i in _bones.size():
		_bones[i].transform = _saved[i]
	_rig.weapon_root().transform = _saved_weapon
	if not _narrowed.is_empty():
		_bones[_hip].modulate = Color.WHITE
	_move_layers(LEGS, false)
	_move_layers(FAR_HAND, false)
	_move_layers(ARMS, false)
	for i in _holster.size():
		_holster[i].transform = _holster_rest[i]
	for entry in _art:
		_show_art(entry, -1)


## 動畫器要開始算這一格之前：記下翻面前畫面上兩隻腳的位置，再把骨頭還回去。
func before_pose(facing: int) -> void:
	if _facing != 0 and facing != _facing:
		if _spun:
			finish()  # 招式已經把她轉過去了，不用再轉一次
		else:
			_begin()
	restore()
	_facing = facing


## 骨架與武器都動完之後：畫出轉到一半的身體。kind 決定用哪一組時間（stand、run、flick）。
## lag＝身體在畫面上比這一格的位置落後多少（世界 x）：支撐腳照畫面上的身體來定，才不會滑。
func present(delta: float, input: RigInput, kind: StringName, lag := 0.0) -> void:
	if _spinning:
		finish()  # 招式裡的轉圈演完了：不留著轉完的角度，不然下一招的後手會照轉圈的擺法放
	_spun = false
	unblended = _starting or _was_applied
	_root_x = _rig.global_position.x - lag
	if _starting:
		_lying = _rig.animator.is_lying()
		_start_clock(input, &"lying" if _lying else kind)
	if input.dead or input.dashing or input.staggered or input.hurt:
		finish()
	if is_active():
		_advance(delta)
		if is_active():
			_project(input)
	_upper_ready = false
	_was_applied = _applied
	if unblended or _applied:
		unblended = true
		_rig.reset_physics_interpolation()


# ---------------------------------------------------------------------------
# 時間
# ---------------------------------------------------------------------------

func _begin() -> void:
	_starting = true
	for i in _legs.size():  # 面向座標跟著翻，x 變號
		var ankle := _in_skeleton(_legs[i][2])
		_old_feet[i] = Vector2(-ankle.origin.x, ankle.origin.y)
		_old_feet_angle[i] = atan2(-ankle.y.x * signf(ankle.determinant()), ankle.y.y)
	for g in _angle.size():
		_from[g] = PI - _angle[g]
	_begin_root_x = _root_x
	_lean = -_lean


func _start_clock(input: RigInput, kind: StringName) -> void:
	_starting = false
	var frames := float((_spec["frames"] as Dictionary).get(kind, 7.0))
	var early: Dictionary = _spec["early"]
	_length[Group.HIP] = frames
	_length[Group.CHEST] = maxf(2.0, frames - float(early["chest"]))
	_length[Group.HEAD] = maxf(2.0, frames - float(early["head"]))
	_length[Group.HAIR] = frames + float(_spec["hair_late"])
	# 轉到一半又轉回來：只剩一段路，時間照比例縮短。
	for g in _angle.size():
		_length[g] = maxf(2.0, _length[g] * _from[g] / PI)
		_angle[g] = _from[g]
	_tip = float(_spec["hair_tip"]) if _rig.hair != null and _from[Group.HAIR] > 0.0 else 0.0
	if _upper_ready:
		_angle[Group.HEAD] = 0.0
		_angle[Group.CHEST] = 0.0
	_time = 0.0
	_drop = 0.0 if _upper_ready else float((_spec["drop"] as Dictionary).get(kind, 0.0))
	_leg_time = 0.0
	_leg_length = float((_spec["feet"] as Dictionary).get(kind, 9.0)) if _legs.size() == 2 else 0.0
	_planted = input.on_floor
	_brakes = kind == &"run" and _planted and _legs.size() == 2
	# 站著轉：轉身後的前腿＝原本的後腿，同一隻腳留在原地，換成另一根骨頭來畫。
	# 急轉不換：兩隻腳都要跨步，而跑步動作的步伐是照原本那根骨頭接下去的，換了就差半步。
	for i in _legs.size():
		var old := i if _brakes or _legs.size() != 2 else 1 - i
		_leg_from[i] = _old_feet[old]
		_leg_angle_from[i] = _old_feet_angle[old]
	_choose_support()
	if _brakes:
		_hip_side = 1.0 if _support == 0 else -1.0
	elif _legs.size() == 2:
		_hip_side = -1.0 if _leg_from[0].x > _leg_from[1].x else 1.0


## 支撐腳：煞車時是已經踩在前面的那一隻，沒有就用還在空中、正要往前跨的那一隻；平常是踩得比較低的那一隻；一樣低就選離新位置近的。
func _choose_support() -> void:
	if _legs.size() != 2:
		return
	if _brakes:
		var ahead := 0 if _leg_from[0].x < _leg_from[1].x else 1  # 原本的前方在新的面向裡是負的
		var lifted := 0 if _leg_from[0].y < _leg_from[1].y else 1
		var planted_ahead := _leg_from[ahead].x < -0.5 * _brake("plant") and ahead != lifted
		_support = ahead if planted_ahead else lifted
		return
	var lower := _leg_from[0].y - _leg_from[1].y
	if absf(lower) > 1.0:
		_support = 0 if lower > 0.0 else 1
		return
	_support = 0 if absf(_leg_from[0].x - _ankle_now(0).x) <= absf(_leg_from[1].x - _ankle_now(1).x) else 1


func _advance(delta: float) -> void:
	var step := delta * 60.0
	_time += step
	_leg_time = minf(_leg_length, _leg_time + step)
	var leaning := _brakes and _leg_time < BRAKE_OFF and not _upper_ready
	_lean = move_toward(_lean, float(leaning), LEAN_RATE * step)
	var tucked := _leg_time < _leg_length and not _upper_ready
	_tuck = move_toward(_tuck, float(tucked), (TUCK_IN if tucked else TUCK_OUT) * step)
	for g in _angle.size():
		if _angle[g] > 0.0:
			var u := clampf(_time / _length[g], 0.0, 1.0)
			_angle[g] = _from[g] * (1.0 - u * u * (3.0 - 2.0 * u)) if u < 1.0 else 0.0
	if _time >= _length[Group.HAIR] + _tip:
		_tip = 0.0


## 馬尾離髮根 along（0～1）的地方轉到哪裡了（轉角的 cos）。
func _hair_width(along: float) -> float:
	var u := clampf(_time / (_length[Group.HAIR] + _tip * along), 0.0, 1.0)
	return cos(_from[Group.HAIR] * (1.0 - u * u * (3.0 - 2.0 * u)))


# ---------------------------------------------------------------------------
# 投影
# ---------------------------------------------------------------------------

func _project(input: RigInput) -> void:
	for g in _angle.size():
		_cos[g] = cos(_angle[g])
		_sin[g] = sin(_angle[g])
	for i in _bones.size():
		var local := _bones[i].transform
		var parent := _parents[i]
		_saved[i] = local
		_flat[i] = local if parent < 0 else _flat[parent] * local
		if _depths[i] != 0.0:
			_shift[i] = _offset(i)
	_saved_weapon = _rig.weapon_root().transform
	_applied = true
	var hip_width := _cos[Group.HIP]
	var origin := Vector2(_flat[_hip].origin.x * hip_width, _flat[_hip].origin.y)
	var u := clampf(_time / _length[Group.HIP], 0.0, 1.0)
	origin.y += _drop * sin(PI * u)
	if _lean != 0.0:
		origin += Vector2(_brake("shift") * _leaned(), _brake("drop") * absf(_leaned()))
	_place_ankles()
	origin.y = _reachable(origin)
	for i in _bones.size():
		var at := origin
		var flat := _flat[i]
		var group := _groups[i]
		var parent := _parents[i]
		if parent >= 0:
			var along := flat.origin - _flat[parent].origin
			at = _shown[parent].origin + Vector2(along.x * _cos[_groups[parent]] - _shift[i] + _shift[parent], along.y)
		if _angle[group] == 0.0:
			_shown[i] = Transform2D(flat.x, flat.y, at)
		else:
			_shown[i] = _shortened(flat, _cos[group], at) if _lying and group == Group.HIP else _turned(flat, _cos[group], at)
	if _tip > 0.0:
		var root := _bones.find(_rig.hair.host())
		_rig.hair.show_turned(_flat[root], _shown[root], _hair_width)
	_stretch_arms(input)
	_tilt_upper(origin)
	_bend_legs()
	_narrow_trunk()
	for i in _bones.size():
		_bones[i].transform = _shown[i] if _parents[i] < 0 else _shown[_parents[i]].affine_inverse() * _shown[i]
	_project_weapon(origin)
	var turned_past := cos(_angle[Group.HIP]) < 0.0 and _legs.size() == 2 and not _brakes
	# 髖換到腳那一側站開時，斜著看，後面那條腿離鏡頭比較近。
	var swapped := turned_past != (_hip_side < 0.0 and not _brakes and sin(_angle[Group.HIP]) > LAYER_SWAP_FROM)
	_move_layers(LEGS, swapped and _legs.size() == 2)
	for i in _holster.size():
		if turned_past:  # 槍套留在原本那條腿上，過了正面才換邊
			_holster[i].transform = _shown[_legs[0][0]].affine_inverse() * _shown[_legs[1][0]] * _holster_rest[i]
		else:
			_holster[i].transform = _holster_rest[i]
	_move_layers(FAR_HAND, _far_arm_in_front(input))
	_move_layers(ARMS, faces_away())
	for entry in _art:
		_show_art(entry, _art_index(_angle[int(entry["group"])]))


## 沒有正面圖的頭與軀幹：越朝鏡頭越窄、越暗。
func _narrow_trunk() -> void:
	if not _art.is_empty() and _sin[Group.CHEST] >= 0.0:
		return
	for entry in _narrowed:
		var i := int(entry.x)
		_shown[i].x *= lerpf(entry.y, 1.0, absf(cos(_angle[_groups[i]])))
	if not _narrowed.is_empty():
		var light := lerpf(1.0, float(_spec["shade"]), absf(sin(_angle[Group.CHEST])))
		_bones[_hip].modulate = Color(light, light, light)


## 這根骨頭因為厚度而往旁邊移多少。前半圈，近的一側在另一邊；手肘與手平順地換過去。
func _offset(i: int) -> float:
	if _depths[i] == 0.0:
		return 0.0
	var group := _groups[i]
	var width := _cos[group]
	if group == Group.HIP:
		return _depths[i] * _sin[group] * _hip_side  # 腿是同一條留在原地，轉過去的途中不換邊
	var side := clampf(width * 3.0, -1.0, 1.0) if _glides[i] else (1.0 if width >= 0.0 else -1.0)
	return _depths[i] * _sin[group] * side


## 轉過去的一塊剛體零件：左右翻面，前後傾斜隨轉角變成直立，寬度不壓扁。
static func _turned(flat: Transform2D, width: float, at: Vector2) -> Transform2D:
	var down := Vector2(flat.y.x * width, flat.y.y)
	var length := down.length()
	down = down / length if length > 0.001 else Vector2.DOWN
	var side := 1.0 if width >= 0.0 else -1.0
	return Transform2D(Vector2(down.y, -down.x) * side, down, at)


## 躺平的一塊朝鏡頭轉：在畫面上變短，不會豎起來。
static func _shortened(flat: Transform2D, width: float, at: Vector2) -> Transform2D:
	var narrow := Vector2(maxf(absf(width), LYING_MIN) * (1.0 if width >= 0.0 else -1.0), 1.0)
	return Transform2D(flat.x * narrow, flat.y * narrow, at)


## 手臂朝鏡頭伸的時候在畫面上變短：長度跟著兩個關節在畫面上的距離。
func _stretch_arms(input: RigInput) -> void:
	if _angle[Group.CHEST] == 0.0 and _tuck <= 0.0:
		return
	var across := _sin[Group.CHEST]
	for arm in _arms:
		var upper := arm[0]
		var lower := arm[1]
		var hand := arm[2]
		var far := hand == _hand_back
		if far and not _holds_with_far_hand(input):
			# 垂在身邊的手留在肩膀下面，不靠到中間來。
			var move := _hang * across * clampf(_cos[Group.CHEST] * 3.0, -1.0, 1.0)
			_shown[hand].origin.x += move
			var behind := _shown[_hip].origin + TUCK_SIDE.lerp(TUCK_FRONT, across)
			_shown[hand].origin = _shown[hand].origin.lerp(behind, smoothstep(0.0, 1.0, _tuck))
		if far:
			# 側面時藏在身體後面的手肘可能抬得比肩膀高；轉過來看得到，就垂到肩與手之間。
			var low := maxf(_shown[lower].origin.y, (_shown[upper].origin.y + _shown[hand].origin.y) * 0.5)
			_shown[lower].origin.y = lerpf(_shown[lower].origin.y, low, sqrt(maxf(0.0, across)))
		_aim_bone(upper, _shown[lower].origin, _spans[lower])
		_aim_bone(lower, _shown[hand].origin, _spans[hand])


func _aim_bone(i: int, to: Vector2, length: float) -> void:
	var down := to - _shown[i].origin
	var distance := down.length()
	if distance < 0.01 or length < 0.01:
		return
	var side := signf(_shown[i].determinant())
	var unit := down / distance
	_shown[i] = Transform2D(Vector2(unit.y, -unit.x) * side, unit * maxf(0.3, distance / length), _shown[i].origin)


## 急轉時上身以骨盆為軸往新的方向倒；頭抬回一半，眼睛看著前面。
func _tilt_upper(pivot: Vector2) -> void:
	var tilt := _tilt()
	if tilt == 0.0:
		return
	var turn := _around(pivot, tilt)
	for i in _bones.size():
		if _groups[i] != Group.HIP:
			_shown[i] = turn * _shown[i]
			if _groups[i] == Group.HEAD:
				_shown[i] = _around(_shown[i].origin, -tilt * 0.5) * _shown[i]


func _leaned() -> float:
	return signf(_lean) * smoothstep(0.0, 1.0, absf(_lean))


func _tilt() -> float:
	return _leaned() * _brake("lean") if _lean != 0.0 else 0.0


func _brake(key: String) -> float:
	return float((_spec["brake"] as Dictionary)[key])


static func _around(pivot: Vector2, angle: float) -> Transform2D:
	return Transform2D(angle, pivot) * Transform2D(0.0, -pivot)


func _project_weapon(pivot: Vector2) -> void:
	var weapon := _rig.weapon_root()
	if (_angle[Group.CHEST] == 0.0 and _lean == 0.0) or not weapon.visible:
		return
	var width := _cos[Group.CHEST]
	var from_chest := _saved_weapon.origin - _flat[_chest].origin
	var least := float(_spec["weapon_min_length"])
	var length := maxf(absf(width), least) * (1.0 if width >= 0.0 else -1.0)
	# 胸口已經跟著上身倒過去了：先退回直立的位置擺好，再整把一起倒。
	var tilt := _tilt()
	var upright := _shown[_chest].origin if tilt == 0.0 else _around(pivot, -tilt) * _shown[_chest].origin
	var turned := Transform2D(Vector2(_saved_weapon.x.x * length, _saved_weapon.x.y),
			Vector2(_saved_weapon.y.x * length, _saved_weapon.y.y), upright + Vector2(from_chest.x * width, from_chest.y))
	weapon.transform = turned if tilt == 0.0 else _around(pivot, tilt) * turned


# ---------------------------------------------------------------------------
# 腿
# ---------------------------------------------------------------------------

func _ankle_now(i: int) -> Vector2:
	return _in_skeleton(_legs[i][2]).origin


func _in_skeleton(i: int) -> Transform2D:
	var at := _bones[i].transform
	var parent := _parents[i]
	while parent >= 0:
		at = _bones[parent].transform * at
		parent = _parents[parent]
	return at


## 兩隻腳踝這一格在哪裡：先是翻面前的位置（踩在世界上不動），輪到它跨步時走到新的位置。
func _place_ankles() -> void:
	if _legs.size() != 2:
		return
	var moved := (_root_x - _begin_root_x) * _facing / maxf(_rig.body_scale(), 0.001) if _planted else 0.0
	var ground := maxf(_flat[_legs[0][2]].origin.y, _flat[_legs[1][2]].origin.y)
	for i in 2:
		var target := _flat[_legs[i][2]].origin
		if _brakes:
			_place_braking(i, _leg_from[i] - Vector2(moved, 0.0), target, moved, ground)
			continue
		var u := _step_progress(i)
		_foot_turn[i] = u
		if u >= 1.0:
			_leg_now[i] = target
			continue
		var from := _leg_from[i] - Vector2(moved, 0.0)
		var eased := u * u * (3.0 - 2.0 * u)
		var at := from.lerp(target, eased)
		if _planted:
			at.y -= float(_spec["step_lift"]) * sin(PI * u) * clampf(absf(target.x - from.x) / 8.0, 0.0, 1.0)
		_leg_now[i] = at


## 急轉：支撐腳踩到骨盆的舊方向外側煞住，撐到身體往回走才推離；另一隻直接跨到新方向，踩成第一步。
## 兩個落點都固定在世界上，最後交還給跑步動作。
func _place_braking(i: int, from: Vector2, target: Vector2, moved: float, ground: float) -> void:
	var brakes := i == _support
	var starts := 0.0 if brakes or from.y < ground - 1.5 else STRIDE_FROM  # 踩在地上的腳等煞車的腳落地才起步
	var down := BRAKE_DOWN if brakes else STRIDE_DOWN
	var off := BRAKE_OFF if brakes else STRIDE_OFF
	var spot := Vector2((minf(-_brake("plant"), _leg_from[i].x) if brakes else _brake("stride")) - moved, ground)
	var u := clampf((_leg_time - starts) / (down - starts), 0.0, 1.0)
	var back := smoothstep(off, _leg_length, _leg_time)
	_foot_turn[i] = back
	if back > 0.0:
		_leg_now[i] = spot.lerp(target, back)
		return
	_leg_now[i] = from.lerp(spot, u * u * (3.0 - 2.0 * u))
	_leg_now[i].y -= float(_spec["step_lift"]) * sin(PI * u) * clampf(absf(spot.x - from.x) / 8.0, 0.0, 1.0)
	if u > 0.0:
		_leg_angle_from[i] = lerp_angle(_leg_angle_from[i], 0.0, u)  # 踩下去時鞋底是平的


## 這隻腳跨步走了幾成：先走的那隻走完，支撐腳才起步；在空中兩隻一起。
func _step_progress(i: int) -> float:
	if _leg_length <= 0.0:
		return 1.0
	var u := clampf(_leg_time / _leg_length, 0.0, 1.0)
	if not _planted:
		return u
	return clampf((u - FIRST_STEP) / (1.0 - FIRST_STEP), 0.0, 1.0) if i == _support else clampf(u / FIRST_STEP, 0.0, 1.0)


## 骨盆要降到兩隻腳都搆得到的高度；降不夠時才讓腳跟著走。
func _reachable(origin: Vector2) -> float:
	var y := origin.y
	for i in _legs.size() if _leg_time < _leg_length and _planted else 0:
		var reach := _leg_span(i) * LEG_REACH
		var across := _leg_now[i].x - (origin.x - _shift[_legs[i][0]])
		var tall := sqrt(maxf(0.0, reach * reach - across * across))
		y = maxf(y, minf(_leg_now[i].y - tall, origin.y + MAX_EXTRA_DROP))
	return y


func _leg_span(i: int) -> float:
	return _spans[_legs[i][1]] + _spans[_legs[i][2]]


func _bend_legs() -> void:
	if _lying or _legs.size() != 2 or (_leg_time >= _leg_length and _angle[Group.HIP] == 0.0 and _lean == 0.0):
		return
	var width := _cos[Group.HIP]
	for i in 2:
		var leg := _legs[i]
		var thigh := _spans[leg[1]]
		var shin := _spans[leg[2]]
		var hip := _shown[leg[0]].origin
		var to := _leg_now[i] - hip
		var distance := clampf(to.length(), 0.01, thigh + shin - 0.01)
		var unit := to.normalized()
		var ankle := hip + unit * distance
		var along := (thigh * thigh + distance * distance - shin * shin) / (2.0 * distance)
		var out := sqrt(maxf(0.0, thigh * thigh - along * along))
		# 膝蓋朝著身體的前方彎；轉到正面時朝鏡頭，畫面上腿是直的。
		var knee := hip + unit * along + Vector2(unit.y, -unit.x) * out * width
		_shown[leg[1]].origin = knee
		_aim_bone(leg[0], knee, thigh)
		_aim_bone(leg[1], ankle, shin)
		var progress := _foot_turn[i]
		var flat := _flat[leg[2]]
		if progress < 1.0:
			flat = Transform2D(lerp_angle(_leg_angle_from[i], flat.get_rotation(), progress), Vector2.ZERO)
		var foot := _turned(flat, width, ankle)
		# 鞋子是長的：朝鏡頭時真的會變短。
		foot.x *= maxf(absf(width), float(_spec["foot_min_width"]))
		_shown[leg[2]] = foot


# ---------------------------------------------------------------------------
# 圖層與換圖
# ---------------------------------------------------------------------------

func _collect_layers() -> void:
	var front_top := -100
	var back_top := -100
	for i in _bones.size():
		var name := String(_names[i])
		if name.begins_with("arm_front") or name == "hand_front":
			for child in _bones[i].get_children():
				if child is Node2D and not child is Bone2D:
					_arm_layers.append([child, child.z_index, child.z_index - BEHIND_BODY])
			continue
		if not (name.begins_with("leg_") or name.begins_with("foot_") or name == "arm_back_lower" or name == "hand_back"):
			continue
		for child in _bones[i].get_children():
			var part := child as Node2D
			if part == null or part is Bone2D:
				continue
			if name.begins_with("arm") or name.begins_with("hand"):
				_far_hand_layers.append([part, part.z_index, FAR_HAND_Z])
				continue
			if name == "leg_front_upper" and not part.name.begins_with("thigh") and not part.name.begins_with("armor") and not part.name.begins_with("leg"):
				_holster.append(part)
				_holster_rest.append(part.transform)
			if name.contains("front") and name.ends_with("lower"):
				front_top = maxi(front_top, part.z_index)
			elif name.contains("back") and name.ends_with("lower"):
				back_top = maxi(back_top, part.z_index)
			_leg_layers.append([part, part.z_index, 0, name.contains("front")])
	var apart := front_top - back_top
	for entry in _leg_layers:
		var part: Node2D = entry[0]
		var stays_near := _holster.has(part)  # 槍套跟著原本的近側腿
		entry[2] = int(entry[1]) + (0 if stays_near else (-apart if entry[3] else apart))


func _move_layers(which: int, moved: bool) -> void:
	if _moved[which] == int(moved):
		return
	_moved[which] = int(moved)
	for entry in ([_leg_layers, _far_hand_layers, _arm_layers] as Array[Array])[which]:
		(entry[0] as Node2D).z_index = int(entry[2] if moved else entry[1])


func _holds_with_far_hand(input: RigInput) -> bool:
	return input.shield_forward or input.blocking or _rig.second_hand_on_weapon or (input.two_handed and not _rig.weapon_def().is_empty())


## 遠的那隻手伸在胸前時，轉到正面會在身體前面。
func _far_arm_in_front(input: RigInput) -> bool:
	var a := _angle[Group.CHEST]
	if sin(a) <= 0.0 or _hand_back < 0 or _chest < 0 or not _holds_with_far_hand(input):
		return false
	var ahead := _flat[_hand_back].origin.x - _flat[_chest].origin.x
	return ahead * sin(a) - absf(cos(a)) * float((_spec["depth"] as Dictionary)["shoulder"]) > FRONT_MARGIN


## -1＝側面原圖、0＝斜前方、1＝正面、2＝背面。
func _art_index(angle: float) -> int:
	var off_side := rad_to_deg(absf(asin(sin(angle))))
	if sin(angle) < 0.0:  # 背對鏡頭（只有招式裡整圈的轉身會到）
		return 2 if off_side >= float(_spec["back_from"]) else -1
	if off_side >= float(_spec["front_from"]):
		return 1
	return 0 if off_side >= float(_spec["quarter_from"]) else -1


func _show_art(entry: Dictionary, index: int) -> void:
	var sprites: Array = entry["sprites"]
	var chosen: Sprite2D = sprites[index] if index >= 0 and index < sprites.size() else null
	if chosen != null and bool(entry["needs_armor"]) and not _rig.wears_everything():
		chosen = null  # 衣服掉了或外套脫了：正面圖上的衣服不對，只用厚度位移
	if chosen == entry["shown"]:
		if chosen != null:
			_match(entry, chosen, index)
		return
	var was: Dictionary = entry["was"]
	if entry["shown"] != null:
		(entry["shown"] as Sprite2D).visible = false
		for part: CanvasItem in was:
			part.visible = was[part]
		was.clear()
	entry["shown"] = chosen
	if chosen == null:
		return
	for part: CanvasItem in entry["hidden"][index]:
		was[part] = part.visible
		part.visible = false
	chosen.visible = true
	_match(entry, chosen, index)


## 亮度與圖層跟著被換掉的零件。斜前方的圖跟著骨頭翻面，正面圖不跟：
## fixed 的（瀏海、拉鍊）在畫面上永遠是同一邊，其他的（鞋尖朝外）跟著它是哪一隻腳。
func _match(entry: Dictionary, sprite: Sprite2D, index: int) -> void:
	var replaced := entry["hides"][0] as CanvasItem
	sprite.self_modulate = replaced.self_modulate
	sprite.z_index = replaced.z_index + (0 if entry["fixed"] else 1)  # 正面的靴筒蓋住小腿
	var bone := _shown[int(entry["bone"])]
	var size := float(entry["scales"][index])
	var side := signf(bone.determinant())  # 圖本身已經畫成轉過去的樣子，只決定左右，不再壓扁
	if index >= 1:
		side = float(_facing) if entry["fixed"] else _hip_side
	if entry["fixed"]:
		sprite.scale.x = size * side * signf(bone.determinant()) / maxf(bone.x.length(), 0.01)
		return
	# 靴筒順著小腿斜，鞋底還是平的。
	var shin := bone.origin - _shown[_parents[int(entry["bone"])]].origin
	var lean := clampf(shin.x / maxf(shin.y, 0.1), -BOOT_LEAN_MAX, BOOT_LEAN_MAX) * BOOT_LEAN
	var to_bone := bone.affine_inverse()
	sprite.transform = Transform2D(to_bone.basis_xform(Vector2(size * side, 0.0)), to_bone.basis_xform(Vector2(lean, 1.0) * absf(size)), sprite.position)


func _load_art(path: String) -> void:
	var definition: Variant = RigLibrary.load_json(path).get("art", []) if ResourceLoader.exists(path) else []
	if typeof(definition) != TYPE_ARRAY:
		push_warning("[RigTurn] %s 的 art 要是清單；只做厚度位移" % path)
		return
	for item: Variant in definition:
		var entry := _rig.make_turn_art(item, path)
		if entry.is_empty():
			continue
		entry["bone"] = _names.find(StringName(str(item["bone"])))
		# 骨盆的圖和軀幹同時換，腰上下才是同一個角度。
		entry["group"] = Group.CHEST if entry["fixed"] and _groups[entry["bone"]] == Group.HIP else _groups[entry["bone"]]
		entry["shown"] = null
		entry["was"] = {}
		_art.append(entry)


func _set_depth(bone: String, depth: float, glide: bool) -> void:
	var i := _names.find(StringName(bone))
	if i >= 0:
		_depths[i] = depth
		_glides[i] = int(glide)


static func _group_of(bone: StringName) -> int:
	var name := String(bone)
	if name == "head" or name == "neck":
		return Group.HEAD
	if name.begins_with("hair") or name.begins_with("coat"):
		return Group.HAIR
	if name == "hip" or name.begins_with("leg_") or name.begins_with("foot_"):
		return Group.HIP
	return Group.CHEST


## 資料裡的數字逐項蓋過預設；不是有限數字的略過並指出位置。
static func _merge_numbers(base: Dictionary, over: Dictionary, where: String) -> void:
	for key: Variant in over:
		if not base.has(key):
			continue  # art、description 等
		if base[key] is Dictionary and over[key] is Dictionary:
			_merge_numbers(base[key], over[key], "%s/%s" % [where, key])
		elif (over[key] is float or over[key] is int) and is_finite(float(over[key])) and float(over[key]) >= 0.0:
			base[key] = float(over[key])
		else:
			push_warning("[RigTurn] %s/%s 要是 0 以上的數字，沿用預設 %s" % [where, key, base[key]])
