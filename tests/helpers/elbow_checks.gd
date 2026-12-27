class_name ElbowChecks
extends RefCounted
## 手肘有沒有從背後露出來（NE-695）：手腕在身體前面時，手肘不落在背部輪廓後面；遠側連袖子的邊緣都算。
## 背部輪廓讀軀幹貼圖的不透明範圍，長度單位是腰到頸根。reach_survey（過場）、elbow_survey（人物與敵人）和測試共用。

const IN_FRONT := 0.25    ## 手腕超過肩膀這麼多才算在身前
## 近側手肘的骨頭可以比背部輪廓往後多少（上臂長的比例；那隻袖子本來就蓋在背上）：和主角瞄準同一條界線（NE-700）
const NEAR_LIMIT := HumanoidAnimator.ELBOW_BEHIND * 2.0
const NEAR_SLEEVE := 0.14 ## 再加這麼多：放大看過，近側的袖子還在外套背面的輪廓裡（便條、扶椅背）
const FAR_LIMIT := 0.1    ## 遠側的袖子可以超出多少（約一個骨架像素；放大看過，垂著手的護士和坐著的小薇都看不到袖子露出來）
const AROUND_ELBOW := 0.35  ## 遠側量手肘上下多長一段袖子（上臂長的比例）
const SHOULDER_LIMIT := 0.1   ## 遠側肩膀可以從胸口前面多出多少（放大看過，像把手往前伸的肩膀）
const SOLID := 0.5
const VESTS: Array[String] = ["vig"]  ## 穿背心、袖窿裡墊了袖子布料的人；押運手和夜班工人的背心還沒補背片，補好再加進來。外套整件同色的人不用看
const CLOTH_LIMIT := 0.3  ## 袖窿的布料可以露出幾點（三點以下是手臂外框的鋸齒）
const CLOTH_STEP := 3     ## 每幾個貼圖像素看一點
const SAME_CLOTH := 0.3   ## 三個顏色加起來差這麼多以內算同一塊布
const HAND_SHOWN := 0.3   ## 遠側的手掌露出這麼多才算看得到（NE-530）
const FOREARM_LEAST := 1.0 / 3.0  ## 看得到手掌時，前臂至少要露出這麼多，手才接得回身體
const ARM_STEP := 6       ## 遠側的手和前臂每幾個貼圖像素看一點
const COVERS: Array[StringName] = [&"chest", &"hip", &"coat_1", &"coat_2", &"leg_front_upper"]  ## 會蓋住遠側手臂的部位；近側手臂只是擦過，不算

static var _arms := {}  # 外觀 → {covers: [{bone, image, pivot}], hand/arm: 不透明的點（相對關節）, scale}
static var _shapes := {}  # 外觀 → {rows: 每一像素高的背部邊緣 x（相對腰關節）, top, sleeve: 遠側兩節手臂在手肘附近的邊緣（骨頭 → 相對關節的點）}


## 這隻手肘超出背部輪廓多少（正的＝露出來，已經扣掉容許值）；手不在身前、沒有這些骨頭時是 -INF。
static func excess(rig: CharacterRig, side: StringName) -> float:
	var animator := rig.animator as HumanoidAnimator
	var chain: Array = HumanoidAnimator.ARM_CHAINS[0 if side == &"front" else 1]
	for bone: StringName in [&"chest", &"neck", chain[0], chain[1], chain[2]]:
		if animator == null or not rig.has_bone(bone):
			return -INF
	var shape := _shape(rig.skin_id)
	if (shape["rows"] as PackedFloat32Array).is_empty():
		return -INF
	var chest := animator.bone_pos(&"chest")
	var trunk := animator.bone_pos(&"neck") - chest
	var length: float = shape["length"]
	var frame := Transform2D(trunk.angle() - float(shape["angle"]), chest).affine_inverse()  # 上身轉回貼圖的方向
	var shoulder := frame * animator.bone_pos(chain[0])
	var elbow := frame * animator.bone_pos(chain[1])
	# 肩膀原本的位置：往前送過的肩膀會讓「手在身前」不成立，整個人就沒量到
	var rest := frame * rig.global_transform.affine_inverse() * (rig.bone(chain[0]).get_parent() as Node2D).global_transform * rig.rest(chain[0])
	if (frame * animator.bone_pos(chain[2])).x - minf(rest.x, shoulder.x) < IN_FRONT * length:
		return -INF
	if side == &"front":
		return (minf(_edge(shape, elbow.y), shoulder.x) - elbow.x - NEAR_LIMIT * shoulder.distance_to(elbow)) / length - NEAR_SLEEVE
	var out := -INF
	for bone: StringName in shape["sleeve"]:
		var place := frame * rig.global_transform.affine_inverse() * rig.bone(bone).global_transform
		for point: Vector2 in shape["sleeve"][bone]:
			var at := place * point
			out = maxf(out, _edge(shape, at.y) - at.x)
	return out / length - FAR_LIMIT


## 遠側的肩膀從胸口輪廓前面突出多少（正的＝突出來，已經扣掉容許值）；沒有往前送時是 -INF。
static func shoulder_out(rig: CharacterRig) -> float:
	var animator := rig.animator as HumanoidAnimator
	var arm := rig.bone(&"arm_back_upper")
	if animator == null or arm == null or not rig.has_bone(&"neck") or arm.position.distance_to(rig.rest(&"arm_back_upper")) < 0.01:
		return -INF
	var shape := _shape(rig.skin_id)
	if (shape["rows"] as PackedFloat32Array).is_empty():
		return -INF
	var chest := animator.bone_pos(&"chest")
	var trunk := animator.bone_pos(&"neck") - chest
	var place := Transform2D(trunk.angle() - float(shape["angle"]), chest).affine_inverse() * rig.global_transform.affine_inverse() * arm.global_transform
	var fronts: PackedFloat32Array = shape["fronts"]
	var out := -INF
	for point: Vector2 in shape["cap"]:
		var at := place * point
		out = maxf(out, at.x - fronts[clampi(floori(at.y - float(shape["top"])), 0, fronts.size() - 1)])
	return out / float(shape["length"]) - SHOULDER_LIMIT


## 遠側的手掌和前臂各露出幾成（x 手掌、y 前臂）；沒有這些零件時是 (0, 1)。
static func far_arm_shown(rig: CharacterRig) -> Vector2:
	var art := _arm_art(rig.skin_id)
	if not rig.has_bone(&"hand_back") or art["hand"].is_empty() or art["arm"].is_empty():
		return Vector2(0.0, 1.0)
	return Vector2(_shown(rig, art, &"hand_back", art["hand"]), _shown(rig, art, &"arm_back_lower", art["arm"]))


## 手掌露出來、前臂卻少露多少（正的＝看起來是一隻手飄在外面）；看不到手掌時是 -INF。
static func loose_hand(rig: CharacterRig) -> float:
	var shown := far_arm_shown(rig)
	return FOREARM_LEAST - shown.y if shown.x >= HAND_SHOWN else -INF


static func _shown(rig: CharacterRig, art: Dictionary, bone: StringName, points: PackedVector2Array) -> float:
	var clear := points.size()
	var place := rig.bone(bone).global_transform
	var covers: Array = art["covers"].map(func(cover: Dictionary) -> Transform2D: return rig.bone(cover["bone"]).global_transform.affine_inverse() * place)
	for point in points:
		for i in covers.size():
			var cover: Dictionary = art["covers"][i]
			var image: Image = cover["image"]
			var pixel := Vector2i(((covers[i] as Transform2D) * point / float(art["scale"]) + (cover["pivot"] as Vector2)).floor())
			if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel) and image.get_pixelv(pixel).a >= SOLID:
				clear -= 1
				break
	return float(clear) / points.size()


static func _arm_art(skin_id: String) -> Dictionary:
	if _arms.has(skin_id):
		return _arms[skin_id]
	var skin := RigLibrary.character(skin_id)
	var scale := float(skin["texture_scale"])
	var art := {"covers": [], "hand": PackedVector2Array(), "arm": PackedVector2Array(), "scale": scale}
	_arms[skin_id] = art
	for part: Dictionary in skin["parts"]:
		var bone := StringName(part["bone"])
		var slot := "hand" if bone == &"hand_back" else "arm" if bone == &"arm_back_lower" else ""
		var texture: Dictionary = skin["textures"].get(part["texture"], {})
		if texture.is_empty() or (slot == "" and bone not in COVERS) or (slot != "" and not art[slot].is_empty()):
			continue
		var image := Image.load_from_file(ProjectSettings.globalize_path(RigLibrary.character_dir(skin_id).path_join(str(texture["file"]))))
		if image == null:
			continue
		var pivot := RigLibrary.vec2(texture["pivot"])
		if slot == "":
			art["covers"].append({"bone": bone, "image": image, "pivot": pivot})
			continue
		var points := PackedVector2Array()
		for y in range(0, image.get_height(), ARM_STEP):
			for x in range(0, image.get_width(), ARM_STEP):
				if image.get_pixel(x, y).a >= SOLID:
					points.append((Vector2(x, y) - pivot) * scale)
		art[slot] = points
	return art


## 軀幹上補袖窿用的袖子布料，有多少露在近側手臂的後面（每十點一點，正的＝露出來，已經扣掉容許值）；沒有這塊布料時是 -INF。
static func cloth_out(rig: CharacterRig) -> float:
	var chest := rig.bone(&"chest")
	var arm := rig.bone(&"arm_front_upper")
	var shape := _shape(rig.skin_id)
	if chest == null or arm == null or not shape.has("cloth"):
		return -INF
	var place := arm.global_transform.affine_inverse() * chest.global_transform
	var image: Image = shape["arm"]
	var shown := 0
	for point: Vector2 in shape["cloth"]:
		var at: Vector2 = place * point / float(shape["scale"])
		var pixel := Vector2i(at + shape["arm_pivot"])
		var covered := Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel) and image.get_pixelv(pixel).a > 0.0
		shown += int(at.x < 0.0 and not covered)
	return shown * 0.1 - CLOTH_LIMIT


## 軀幹貼圖裡、上臂那麼高的範圍內，顏色和袖子一樣的點。
static func _find_cloth(shape: Dictionary, torso: Image, torso_pivot: Vector2, arm: Image, arm_pivot: Vector2, shoulder: Vector2, reach: float, scale: float) -> void:
	var sleeve := arm.get_pixelv(Vector2i(Vector2(arm.get_size()) * Vector2(0.5, 0.45)))
	var cloth := PackedVector2Array()
	for y in range(0, torso.get_height(), CLOTH_STEP):
		for x in range(0, torso.get_width(), CLOTH_STEP):
			var color := torso.get_pixel(x, y)
			if color.a < SOLID:
				continue
			if absf(color.r - sleeve.r) + absf(color.g - sleeve.g) + absf(color.b - sleeve.b) > SAME_CLOTH:
				continue
			var at := (Vector2(x, y) - torso_pivot) * scale
			if at.distance_to(shoulder) < reach:
				cloth.append(at)
	if not cloth.is_empty():
		shape.merge({"cloth": cloth, "arm": arm, "arm_pivot": arm_pivot, "scale": scale})


static func _edge(shape: Dictionary, y: float) -> float:
	var rows: PackedFloat32Array = shape["rows"]
	return rows[clampi(floori(y - float(shape["top"])), 0, rows.size() - 1)]


static func _shape(skin_id: String) -> Dictionary:
	if _shapes.has(skin_id):
		return _shapes[skin_id]
	var skin := RigLibrary.character(skin_id)
	var at := {&"": Vector2.ZERO}
	for bone: Dictionary in RigLibrary.load_json(str(skin.get("rig", ""))).get("bones", []):
		at[StringName(bone["name"])] = RigLibrary.vec2(bone["pos"]) + (at.get(StringName(bone.get("parent", "")), Vector2.ZERO) as Vector2)
	var shape := {"rows": PackedFloat32Array(), "top": 0.0, "sleeve": {}, "fronts": PackedFloat32Array(), "cap": PackedVector2Array(), "length": 1.0, "angle": 0.0}
	_shapes[skin_id] = shape
	if not (at.has(&"chest") and at.has(&"neck") and at.has(&"arm_back_upper") and at.has(&"arm_back_lower")):
		return shape
	var waist: Vector2 = at[&"chest"]
	var trunk: Vector2 = at[&"neck"] - waist
	shape["length"] = trunk.length()
	shape["angle"] = trunk.angle()
	var upper_length := (at[&"arm_back_lower"] - at[&"arm_back_upper"] as Vector2).length()
	var top := floorf(trunk.y)
	var rows := PackedFloat32Array()
	rows.resize(ceili(-top) + 4)
	rows.fill(INF)
	var fronts := PackedFloat32Array()
	fronts.resize(rows.size())
	fronts.fill(-INF)
	var scale := float(skin["texture_scale"])
	var torso: Image
	var torso_pivot := Vector2.ZERO
	var near: Image
	var near_pivot := Vector2.ZERO
	for part: Dictionary in skin["parts"]:
		var texture: Dictionary = skin["textures"].get(part["texture"], {})
		var body: bool = part["bone"] == "chest" or part["bone"] == "hip"
		if part["bone"] == "arm_front_upper" and near == null and not texture.is_empty():
			near = Image.load_from_file(ProjectSettings.globalize_path(RigLibrary.character_dir(skin_id).path_join(str(texture["file"]))))
			near_pivot = RigLibrary.vec2(texture["pivot"])
		if texture.is_empty() or not (body or part["bone"] == "arm_back_upper" or part["bone"] == "arm_back_lower"):
			continue
		var image := Image.load_from_file(ProjectSettings.globalize_path(RigLibrary.character_dir(skin_id).path_join(str(texture["file"]))))
		if image == null:
			continue
		var pivot := RigLibrary.vec2(texture["pivot"])
		var root: Vector2 = at[StringName(part["bone"])] - waist
		if part["bone"] == "chest" and torso == null:
			torso = image
			torso_pivot = pivot
		if not body:
			var elbow_row := pivot.y + (upper_length / scale if part["bone"] == "arm_back_upper" else 0.0)
			var reach := upper_length * AROUND_ELBOW / scale
			var points: PackedVector2Array = shape["sleeve"].get(StringName(part["bone"]), PackedVector2Array())
			for y in range(maxi(0, int(elbow_row - reach)), mini(image.get_height(), int(elbow_row + reach)), 2):
				var left := _first_solid(image, y)
				if left >= 0:
					points.append((Vector2(left, y) - pivot) * scale)
			shape["sleeve"][StringName(part["bone"])] = points
			if part["bone"] == "arm_back_upper":
				var cap := PackedVector2Array()
				for y in range(0, mini(image.get_height(), int(pivot.y + reach)), 2):
					var right := _last_solid(image, y)
					if right >= 0:
						cap.append((Vector2(right, y) - pivot) * scale)
				shape["cap"] = cap
			continue
		for i in rows.size():
			var row := roundi((top + i + 0.5 - root.y) / scale + pivot.y)
			var left := _first_solid(image, row) if row >= 0 and row < image.get_height() else -1
			if left >= 0:
				rows[i] = minf(rows[i], (left - pivot.x) * scale + root.x)
				fronts[i] = maxf(fronts[i], (_last_solid(image, row) - pivot.x) * scale + root.x)
	if skin_id in VESTS and torso != null and near != null and at.has(&"arm_front_upper"):
		_find_cloth(shape, torso, torso_pivot, near, near_pivot, at[&"arm_front_upper"] - waist, upper_length, scale)
	for i in rows.size():  # 貼圖沒蓋到的高度（頸根、腰以下）用最近的一排
		if rows[i] == INF and i > 0:
			rows[i] = rows[i - 1]
			fronts[i] = fronts[i - 1]
	for i in range(rows.size() - 2, -1, -1):
		if rows[i] == INF:
			rows[i] = rows[i + 1]
			fronts[i] = fronts[i + 1]
	shape["top"] = top
	shape["fronts"] = fronts
	shape["rows"] = rows if rows[0] < INF else PackedFloat32Array()
	return shape


static func _first_solid(image: Image, row: int) -> int:
	for x in image.get_width():
		if image.get_pixel(x, row).a >= SOLID:
			return x
	return -1


static func _last_solid(image: Image, row: int) -> int:
	for x in range(image.get_width() - 1, -1, -1):
		if image.get_pixel(x, row).a >= SOLID:
			return x
	return -1
