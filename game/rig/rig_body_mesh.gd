class_name RigBodyMesh
extends RigPartMesh
## 連續的身體零件（NE-585）：軀幹、骨盆、外套、下襬各自一張貼圖，鋪成格子，每個頂點依 SoftBody 的權重跟著幾根骨頭走。
## 變形交給引擎的骨架蒙皮（GPU），每格不重算頂點；過場的接觸點、坐位檢查要知道現在的形狀時才用 CPU 算同一個公式。
## 節點掛在骨架底下、頂點用骨架靜止座標；原本的骨頭與位置記在 host／frame，讓姿勢專用零件與掉落的碎片對得到位置。

const MAX_COLUMNS := 10
const MAX_ROWS := 16

var host: Bone2D  ## 這個零件在資料裡掛的骨頭
var frame := Transform2D.IDENTITY  ## 貼圖像素（扣掉支點）→ 那根骨頭的座標

var _bones: Array[Bone2D] = []
var _bind: Array[Transform2D] = []  ## 各骨頭靜止時（骨架座標）的反矩陣
var _weights: Array[PackedFloat32Array] = []
var _columns := 2


## at：骨頭名稱 → 靜止位置（骨架座標）；bones：骨頭名稱 → 節點。回傳 false 代表貼圖太小，呼叫端改用圖片。
func setup_body(p_texture: Texture2D, size: Vector2, pivot: Vector2, p_host: Bone2D, p_frame: Transform2D, field: SoftBody, at: Dictionary, bones: Dictionary, skirt: StringName) -> bool:
	if p_texture == null or size.x < 2.0 or size.y < 2.0 or p_host == null:
		return false
	texture = p_texture
	pivot_offset = -pivot
	host = p_host
	frame = p_frame
	var to_skeleton := Transform2D(0.0, at[StringName(p_host.name)]) * p_frame
	var span := size * p_frame.get_scale().abs()
	_columns = clampi(ceili(span.x / field.grid) + 1, 3, MAX_COLUMNS)
	var rows := clampi(ceili(span.y / field.grid) + 1, 3, MAX_ROWS)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for r in rows:
		for c in _columns:
			var at_pixel := size * Vector2(float(c) / (_columns - 1), float(r) / (rows - 1))
			uvs.append(at_pixel)
			points.append(to_skeleton * (at_pixel - pivot))
	var extent := Vector2(INF, -INF)
	for point in points:
		extent = Vector2(minf(extent.x, point.x), maxf(extent.y, point.x))
	var table: Array[PackedFloat32Array] = []
	for bone_name in SoftBody.BONES:
		var column := PackedFloat32Array()
		column.resize(points.size())
		table.append(column)
	for i in points.size():
		var w := field.weights_at(points[i], skirt, extent)
		for j in w.size():
			table[j][i] = w[j]
	for j in table.size():
		var bone: Bone2D = bones[SoftBody.BONES[j]]
		var used := false
		for value in table[j]:
			used = used or value > 0.0
		if used:
			_bones.append(bone)
			_bind.append(Transform2D(0.0, at[SoftBody.BONES[j]]).affine_inverse())
			_weights.append(table[j])
	for r in rows - 1:
		for c in _columns - 1:
			var i := r * _columns + c
			_triangles.append_array([i, i + 1, i + _columns + 1, i, i + _columns + 1, i + _columns])
	_rest_local = points
	uv = uvs
	polygon = points
	polygons = _split_triangles(_triangles)
	return true


## 掛進骨架之後接上蒙皮（引擎用節點路徑找骨頭，所以要先進節點樹的同一棵子樹）。
func bind(skeleton: Skeleton2D) -> void:
	for target: Polygon2D in [self, _glow] if _glow != null else [self]:
		target.skeleton = target.get_path_to(skeleton)
		for i in _bones.size():
			target.add_bone(skeleton.get_path_to(_bones[i]), _weights[i])


## 這個零件有沒有跟著某根骨頭。
func uses(bone_name: StringName) -> bool:
	for bone in _bones:
		if bone.name == bone_name:
			return true
	return false


## 蒙皮由引擎做，每格沒有要重算的東西。
func refresh() -> void:
	pass


## 現在的頂點（骨架座標），和畫面上的蒙皮同一個公式。
func deformed_vertices() -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(_rest_local.size())
	for j in _bones.size():
		var move := _in_skeleton(_bones[j]) * _bind[j]
		var weights := _weights[j]
		for i in result.size():
			if weights[i] > 0.0:
				result[i] += (move * _rest_local[i]) * weights[i]
	return result


func fold_count() -> int:
	_deformed = deformed_vertices()
	return _count_folds()


func width_ratio() -> float:
	return 1.0


func deformed_point(unit: Vector2) -> Vector2:
	var points := deformed_vertices()
	var rows := points.size() / _columns
	var grid_at := Vector2(clampf(unit.x, 0.0, 1.0) * (_columns - 1), clampf(unit.y, 0.0, 1.0) * (rows - 1))
	var c := mini(int(grid_at.x), _columns - 2)
	var r := mini(int(grid_at.y), rows - 2)
	var i := r * _columns + c
	var across := grid_at.x - c
	return points[i].lerp(points[i + 1], across).lerp(points[i + _columns].lerp(points[i + _columns + 1], across), grid_at.y - r)


## 這個零件原本（剛體圖片）會在的位置：碎片、濺灑從這裡出來。
func anchor_transform() -> Transform2D:
	return host.global_transform * frame


static func _in_skeleton(bone: Bone2D) -> Transform2D:
	var result := bone.transform
	var parent := bone.get_parent()
	while parent is Bone2D:
		result = (parent as Bone2D).transform * result
		parent = parent.get_parent()
	return result
