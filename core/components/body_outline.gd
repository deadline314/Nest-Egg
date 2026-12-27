class_name BodyOutline
extends RefCounted
## 敵人身體現在的外形（NE-599）：每一片看得見的圖各有幾個凸多邊形（art/rigs/hit_shapes.json），跟著圖一起動。
## 受擊框的長方形只用來粗篩；子彈、刀、爆炸碰到長方形之後，才用這裡問一次有沒有真的碰到身體。
## 不留每格的狀態：沒有人問就沒有成本，問的時候也只算圓形範圍碰得到的那幾片。

const SHAPES := "res://art/rigs/hit_shapes.json"

const ARMS: PackedStringArray = ["arm", "hand"]

static var _shapes: Dictionary[String, Array] = {}  ## 貼圖路徑 → 凸多邊形（貼圖像素）

## 上一次 enter() 碰到的那一片掛在哪根骨頭或哪個零件（沒有碰到是空的）；碰到的是會自己扣血的部位（觸手）時，hit_box 是那個部位。
var hit_bone: StringName = &""
var hit_box: Hurtbox

const OVERLAP := 1.0  ## 離中彈的點這麼近（世界像素）就算同一處
const LONG_EDGE := 0.15  ## 會彎的圖，邊超過圖高的這個比例就分段

var _parts: Array[Part] = []


## 身上的一片圖。
class Part:
	var node: CanvasItem
	var bone: StringName
	var texture: Texture2D
	var shapes: Array[PackedVector2Array] = []
	var binds: Array[PackedFloat32Array] = []  ## 會彎的圖：每個點是網格上哪一格、格子裡的哪裡
	var center := Vector2.ZERO
	var radius := 0.0
	var box: Hurtbox  ## 有值代表這一片是部位的受擊框（畫面由程式畫的盾、鎖、觸手），不是圖
	var strand: Callable  ## 觸手、蟲身：func(out: PackedVector2Array) -> float，填進中線的點、回傳半徑


	## 現在的凸多邊形（世界座標）。
	func world() -> Array[PackedVector2Array]:
		var result: Array[PackedVector2Array] = []
		if strand.is_valid():
			var line := PackedVector2Array()
			var half: float = strand.call(line)
			for i in range(1, line.size()):
				var along := (line[i] - line[i - 1]).normalized() * half
				var side := along.orthogonal()
				result.append(PackedVector2Array([line[i - 1] + side, line[i - 1] - along * 0.5, line[i - 1] - side, line[i] - side, line[i] + along * 0.5, line[i] + side]))
			return result
		if box != null:
			result.append(box.corners())
			return result
		var xf := node.get_global_transform()
		if binds.is_empty():
			for shape in shapes:
				result.append(xf * shape)
			return result
		var mesh := RigPartMesh.drawn_points(node as Polygon2D)
		for bind in binds:
			var shape := PackedVector2Array()
			for i in range(0, bind.size(), 5):
				shape.append(mesh[int(bind[i])] * bind[i + 3] + mesh[int(bind[i + 1])] * bind[i + 4] + mesh[int(bind[i + 2])] * (1.0 - bind[i + 3] - bind[i + 4]))
			result.append(xf * shape)
		return result


## items：[畫面上的節點, 骨頭名稱] 的清單。回傳有沒有至少一片讀得到外形；一片都沒有時呼叫端退回長方形。
func add_items(items: Array, where: String) -> bool:
	for item: Array in items:
		var part := Part.new()
		part.node = item[0]
		part.bone = item[1]
		if _read(part):
			_parts.append(part)
		else:
			RigLibrary.report_once("hit_shape:" + where + part.node.name, "[BodyOutline] %s 的零件「%s」沒有外形資料（重跑 tools/art/build_hit_shapes.tscn），這一片打不到" % [where, part.node.name])
	return not _parts.is_empty()


## 程式畫的部位（盾、鎖）：開著的時候那個框就是身體的一部分。
func add_box(box: Hurtbox) -> void:
	var part := Part.new()
	part.box = box
	_parts.append(part)


## 觸手、蟲身、武器上的瞄準鏡：一條有粗細的線。box 是它自己的部位（可以沒有）；bone 是打中時回報的名字。
func add_strand(points: Callable, box: Hurtbox = null, bone: StringName = &"") -> void:
	var part := Part.new()
	part.bone = bone
	part.strand = points
	part.box = box
	_parts.append(part)


## 從 from 走 motion，第一次碰到身體時走了幾成（0～1）；沒碰到回傳 -1。reach 是子彈自己的粗細；torso_only 時手臂和手上拿的東西不算。
func enter(from: Vector2, motion: Vector2, reach := 0.0, torso_only := false) -> float:
	hit_bone = &""
	hit_box = null
	var first := INF
	for part in _parts:
		if not _near(part, from, motion, reach) or (torso_only and _is_held_out(part)):
			continue
		for shape in part.world():
			var at := _segment_enters(shape, from, motion, reach)
			if at >= 0.0 and at < first:
				first = at
				hit_bone = part.bone
				hit_box = part.box
	return first if first <= 1.0 else -1.0


## 從 from 走 motion，路上會不會穿過名字以 bones 其中之一開頭的那一片（不管前面有沒有別的擋著）；回傳它的名字，沒有是空的。
func crosses(bones: PackedStringArray, from: Vector2, motion: Vector2) -> StringName:
	for part in _parts:
		if not _starts_with_any(part.bone, bones) or not _near(part, from, motion, 0.0):
			continue
		for shape in part.world():
			if _segment_enters(shape, from, motion, 0.0) >= 0.0:
				return part.bone
	return &""


## 伸在身體前面的：手臂、手，還有手上那把武器打得壞的零件。
static func _is_held_out(part: Part) -> bool:
	return _starts_with_any(part.bone, ARMS) or (part.strand.is_valid() and part.box == null and part.bone != &"")


static func _starts_with_any(bone: StringName, starts: PackedStringArray) -> bool:
	for start in starts:
		if bone.begins_with(start):
			return true
	return false


## 點離身體多遠；在身體裡面是 0。
func distance_to(point: Vector2, within := INF) -> float:
	return point.distance_to(closest_point(point, within))


## 離 point 最近的是哪一根骨頭（刀、爆炸用；子彈看 hit_bone）。
func bone_at(point: Vector2) -> StringName:
	hit_bone = &""
	closest_point(point)
	return hit_bone


## 身體上離 point 最近的點；within 以外的不找，回傳 INF 的點。
func closest_point(point: Vector2, within := INF) -> Vector2:
	var best := Vector2.INF
	var best_distance := within
	for part in _parts:
		if is_finite(best_distance) and not _near(part, point, Vector2.ZERO, best_distance):
			continue
		for shape in part.world():
			if Geometry2D.is_point_in_polygon(point, shape):
				hit_bone = part.bone
				return point
			for i in shape.size():
				var at := Geometry2D.get_closest_point_to_segment(point, shape[i - 1], shape[i])
				var distance := at.distance_to(point)
				if distance < best_distance:
					best_distance = distance
					best = at
					hit_bone = part.bone
	return best


## 現在看得見的每一片圖：{node, bone, layer 畫在第幾層, shapes 世界座標的多邊形, box 外框}，由前往後排；要連問很多點時先拿這份，不用每一點重算。
func faces() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for part in _parts:
		if part.node == null or not part.node.is_visible_in_tree():
			continue
		var shapes := part.world()
		var box := Rect2()
		for shape in shapes:
			for point in shape:
				box = Rect2(point, Vector2.ZERO) if box == Rect2() else box.expand(point)
		result.push_front({"node": part.node, "bone": part.bone, "layer": part.node.z_index, "shapes": shapes, "box": box})
	result.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one["layer"] > other["layer"])
	return result


## 離 point 最近的是哪一片圖、在那張圖上的哪裡：{node, pixel, color, also}（color 是那片圖的平均色，also 是疊在同一處的其他圖）；bone 有寫就只找掛在那根骨頭上的。沒有是空的。
func skin_at(point: Vector2, bone: StringName = &"") -> Dictionary:
	var nearest: Part
	var best := INF
	for part in _parts:
		if part.node == null or bone != &"" and part.bone != bone or not part.node.is_visible_in_tree():
			continue
		for shape in part.world():
			var away := _gap(shape, point)
			if away < best:
				best = away
				nearest = part
	if nearest == null:
		return {}
	# 關節那裡同一條手腳的上下兩段疊在一起，上面那段的邊是半透明的：兩段都要算。
	var limb := _limb_of(nearest.bone)
	var also: Array[CanvasItem] = []
	for part in _parts:
		if part.node != null and part != nearest and _limb_of(part.bone) == limb and part.node.is_visible_in_tree() \
				and part.world().any(func(shape: PackedVector2Array) -> bool: return _gap(shape, point) <= OVERLAP):
			also.append(part.node)
	return {"node": nearest.node, "pixel": pixel_at(nearest.node, point), "color": color_of(source_of(nearest.texture)), "also": also}


static func _limb_of(bone: StringName) -> String:
	return String(bone).trim_suffix("_upper").trim_suffix("_lower")


## 世界座標的一點在這片圖上的哪個像素；會彎的圖跟著網格現在的樣子換算。
static func pixel_at(node: CanvasItem, point: Vector2) -> Vector2:
	var local := node.get_global_transform().affine_inverse() * point
	var mesh := node as Polygon2D
	if mesh == null:
		return local - (node as Sprite2D).offset
	var at := _bind(mesh, PackedVector2Array([local]), RigPartMesh.drawn_points(mesh))
	return mesh.uv[int(at[0])] * at[3] + mesh.uv[int(at[1])] * at[4] + mesh.uv[int(at[2])] * (1.0 - at[3] - at[4])


## 把世界座標的一點黏在這片圖上，之後用 stuck() 問它現在在哪裡：會彎的圖記在網格的哪一格，關節彎了點也跟著彎。
static func stick(node: CanvasItem, point: Vector2) -> Array:
	var local := node.get_global_transform().affine_inverse() * point
	var mesh := node as Polygon2D
	return [node, local if mesh == null else _bind(mesh, PackedVector2Array([local]), RigPartMesh.drawn_points(mesh))]


static func stuck(point: Array) -> Vector2:
	var node := point[0] as CanvasItem
	if point[1] is Vector2:
		return node.get_global_transform() * (point[1] as Vector2)
	var at: PackedFloat32Array = point[1]
	var mesh := RigPartMesh.drawn_points(node as Polygon2D)
	return node.get_global_transform() * (mesh[int(at[0])] * at[3] + mesh[int(at[1])] * at[4] + mesh[int(at[2])] * (1.0 - at[3] - at[4]))


## 一塊凸多邊形（刀刃掃過的三角形、玩家的身體）有沒有碰到身體；回傳碰到的點，沒有就是 INF。
func contact(shape: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for point in shape:
		center += point / shape.size()
	var reach := 0.0
	for point in shape:
		reach = maxf(reach, center.distance_to(point))
	for part in _parts:
		if not _near(part, center, Vector2.ZERO, reach):
			continue
		for body in part.world():
			var shared := Geometry2D.intersect_polygons(shape, body)
			if not shared.is_empty():
				return shared[0][0]
	return Vector2.INF


## 現在看得見的每一塊外形（世界座標；開發檢查與測試用）。
func shapes() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for part in _parts:
		if part.box != null and not part.box.enabled or part.node != null and not part.node.is_visible_in_tree():
			continue
		result.append_array(part.world())
	return result


## 包住整個身體的長方形（寬鬆）。
func bounds() -> Rect2:
	var result := Rect2()
	for part in _parts:
		if part.box != null and not part.box.enabled:
			continue
		var circle := Rect2()
		if part.node == null:
			for shape in part.world():
				for point in shape:
					circle = Rect2(point, Vector2.ZERO) if not circle.has_area() and circle.position == Vector2.ZERO else circle.expand(point)
		elif part.node.is_visible_in_tree():
			var xf := part.node.get_global_transform()
			circle = Rect2(xf * part.center, Vector2.ZERO).grow(part.radius * maxf(xf.x.length(), xf.y.length()))
		if circle.has_area():
			result = circle if not result.has_area() else result.merge(circle)
	return result


## 看得見、而且離這段路夠近的才細算。
func _near(part: Part, from: Vector2, motion: Vector2, reach: float) -> bool:
	if part.box != null and not part.box.enabled:
		return false
	if part.node == null:
		return true
	if not part.node.is_visible_in_tree():
		return false
	if part.node is Sprite2D and (part.node as Sprite2D).texture != part.texture:
		_read(part)  # 張開的手換成握拳的手
	var xf := part.node.get_global_transform()
	var center := xf * part.center
	var room := part.radius * maxf(xf.x.length(), xf.y.length()) + reach
	return Geometry2D.get_closest_point_to_segment(center, from, from + motion).distance_squared_to(center) <= room * room


## 線段射進凸多邊形（往外放寬 reach）的位置（0～1）；沒有碰到是 -1。
static func _segment_enters(shape: PackedVector2Array, from: Vector2, motion: Vector2, reach: float) -> float:
	var enter_at := 0.0
	var leave_at := 1.0
	var turn := 0.0
	for i in shape.size():
		turn += shape[i - 1].cross(shape[i])
	var side := signf(turn)
	for i in shape.size():
		var a := shape[i - 1]
		var out := (shape[i] - a).normalized().orthogonal() * side
		var gap := out.dot(from - a) - reach
		var speed := out.dot(motion)
		if absf(speed) < 0.000001:
			if gap > 0.0:
				return -1.0
			continue
		var at := -gap / speed
		if speed < 0.0:
			enter_at = maxf(enter_at, at)
		else:
			leave_at = minf(leave_at, at)
		if enter_at > leave_at:
			return -1.0
	if reach <= 0.0:
		return enter_at
	# 上面把尖角往外推會推出去好幾倍遠，只能拿來快速排除。真正碰到的是：邊往外推 reach，每個角一個半徑 reach 的圓，取最早的。
	if _gap(shape, from) <= reach:
		return 0.0
	var first := INF
	var length := motion.length_squared()
	for i in shape.size():
		var a := shape[i - 1]
		var b := shape[i]
		var out := (b - a).normalized().orthogonal() * side
		var speed := out.dot(motion)
		if speed < 0.0:
			var at := (reach - out.dot(from - a)) / speed
			var along := (from + motion * at - a).dot(b - a)
			if at >= 0.0 and along >= 0.0 and along <= a.distance_squared_to(b):
				first = minf(first, at)
		var toward := (from - b).dot(motion)
		var inside := toward * toward - length * ((from - b).length_squared() - reach * reach)
		if length > 0.0 and inside >= 0.0 and toward < 0.0:
			first = minf(first, (-toward - sqrt(inside)) / length)
	return first if first <= 1.0 else -1.0


## 點離一塊凸多邊形多遠；在裡面是 0。
static func _gap(shape: PackedVector2Array, point: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(point, shape):
		return 0.0
	var gap := INF
	for i in shape.size():
		gap = minf(gap, Geometry2D.get_closest_point_to_segment(point, shape[i - 1], shape[i]).distance_to(point))
	return gap


func _read(part: Part) -> bool:
	var texture: Texture2D = part.node.get(&"texture")
	var shapes := shapes_of(source_of(texture))
	part.texture = texture
	if shapes.is_empty():
		return not part.shapes.is_empty()
	part.shapes.clear()
	part.binds.clear()
	var mesh := part.node as Polygon2D
	var drawn := RigPartMesh.drawn_points(mesh) if mesh != null else PackedVector2Array()
	var offset := (part.node as Sprite2D).offset if mesh == null else Vector2.ZERO
	var box := Rect2()
	for shape: PackedVector2Array in shapes:
		var placed := Transform2D(0.0, offset) * shape
		if mesh != null:
			var bind := _bind(mesh, _split_long_edges(shape, texture.get_height() * LONG_EDGE))
			part.binds.append(bind)
			placed = PackedVector2Array()
			for i in range(0, bind.size(), 5):
				placed.append(drawn[int(bind[i])] * bind[i + 3] + drawn[int(bind[i + 1])] * bind[i + 4] + drawn[int(bind[i + 2])] * (1.0 - bind[i + 3] - bind[i + 4]))
		part.shapes.append(placed)
		for point in placed:
			box = box.expand(point) if box.has_area() or box.position != Vector2.ZERO else Rect2(point, Vector2(0.001, 0.001))
	part.center = box.get_center()
	part.radius = box.size.length() * (0.5 if mesh == null else 0.62)  # 網格彎起來會比靜止時多伸出一點
	return true


static func source_of(texture: Texture2D) -> String:
	var source := (texture as CanvasTexture).diffuse_texture if texture is CanvasTexture else texture
	return source.resource_path if source != null else ""


## 會彎的圖，邊太長就在中間多放點：膝蓋彎起來往前撐開時，外形才跟得上。
static func _split_long_edges(shape: PackedVector2Array, limit: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in shape.size():
		var from := shape[i]
		var to := shape[(i + 1) % shape.size()]
		var pieces := maxi(1, ceili(from.distance_to(to) / maxf(1.0, limit)))
		for piece in pieces:
			result.append(from.lerp(to, float(piece) / pieces))
	return result


## 外形的每個點落在網格的哪個三角形：[頂點 a, b, c, a 的比重, b 的比重]。之後網格怎麼彎，外形就怎麼彎。
## corners 是用哪一份頂點去找：貼圖座標（預設），或網格現在的頂點。
static func _bind(mesh: Polygon2D, shape: PackedVector2Array, corners := mesh.uv) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for point in shape:
		var best := INF
		var found := [0, 0, 0, 1.0, 0.0]
		for triangle: PackedInt32Array in mesh.polygons:
			var a := corners[triangle[0]]
			var b := corners[triangle[1]]
			var c := corners[triangle[2]]
			var whole := (b - a).cross(c - a)
			if is_zero_approx(whole):
				continue
			var wa := (b - point).cross(c - point) / whole
			var wb := (c - point).cross(a - point) / whole
			var outside := maxf(0.0, -minf(wa, minf(wb, 1.0 - wa - wb)))
			if outside < best:
				best = outside
				found = [triangle[0], triangle[1], triangle[2], wa, wb]
				if outside == 0.0:
					break
		result.append_array(PackedFloat32Array(found))
	return result


## 一張貼圖的平均色；沒有資料是灰的。
static func color_of(path: String) -> Color:
	var entry: Variant = RigLibrary.load_json(SHAPES).get(path.trim_prefix("res://"))
	return Color.from_string(str((entry as Dictionary).get("color", "")), Color.GRAY) if entry is Dictionary else Color.GRAY


## 一張貼圖的外形（貼圖像素）；沒有資料是空的。
static func shapes_of(path: String) -> Array:
	if _shapes.has(path):
		return _shapes[path]
	var shapes: Array[PackedVector2Array] = []
	var entry: Variant = RigLibrary.load_json(SHAPES).get(path.trim_prefix("res://"))
	for flat: Variant in (entry as Dictionary).get("shapes", []) if entry is Dictionary else []:
		var points := PackedVector2Array()
		for i in range(1, (flat as Array).size(), 2):
			points.append(Vector2(flat[i - 1], flat[i]))
		if points.size() > 2:
			shapes.append(points)
	_shapes[path] = shapes
	return shapes
