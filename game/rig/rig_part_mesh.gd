class_name RigPartMesh
extends Polygon2D
## 可彎曲的肢體零件（NE-204）：一張連續的貼圖鋪在一個小網格上，靠近關節的頂點同時跟著兩根骨頭走，
## 膝與肘彎起來時外側被拉開、內側被壓攏，輪廓是連續的曲線而不是兩塊剛體的直線切口。
##
## 做法（骨架動畫的標準線性混合蒙皮，加上限長修正）：
##  - 零件本來掛在骨頭 A 上；關節另一側的骨頭 P（A 的子骨頭＝膝、肘的下半，或 A 的父骨頭＝上半）叫夥伴骨頭。
##  - 關節附近一段（zone）的頂點依離關節的距離得到權重 w（關節正中 0.5），位置在「跟著 A」與「跟著 P」之間混合。
##  - 混合會讓關節處變窄（骨頭夾角越大越窄），所以把頂點到肢體軸線的距離修正回原本長度（保持肢體粗細）。
##  - 上下兩塊零件用同一套權重曲線，重疊的地方互相遮住，接縫看不到。
## 只有靠近關節的頂點每格重算，其餘頂點固定；骨頭沒動就整個跳過。發光層（glow）共用同一份頂點。
## 畫的方式：Polygon2D 只要頂點變了就會重新切三角形、重建整份網格（一次 80～236 微秒）。這裡的三角形不會變，
## 所以自己留一份網格，彎的時候只換頂點位置，不重畫（NE-581）。`polygon` 因此停在靜止姿勢，要現在的形狀用 drawn_points()。

## 欄數（寬度方向的格線：左緣、骨頭軸線、右緣）；肢體很窄，三條就夠。
const COLUMNS := 3
## 關節附近每半段再切幾列（越多越圓，也越耗）。圓不圓主要看列的位置：取在每兩列轉過的角度一樣大的地方，外側才是平均的圓弧。
const ZONE_ROWS := 3
## 三角形索引 → [索引, 引擎要的多邊形清單]。同樣格數的零件內容都一樣，全部角色共用一份。
static var _split: Dictionary[PackedInt32Array, Array] = {}
## 跟上次畫的比，關節附近的頂點移動不到約 0.01 像素就不重算（呼吸的微動大多在這以下，NE-581）。
## 每次都和「上次真正畫出來的」比，慢慢累積的移動不會漏掉。
const STILL_PIXELS := 0.01
const STILL_TURN := 0.001
## 上段零件的根部（髖、肩）在這個範圍內平均地轉過去（混合半徑的倍數，關節上方到下方）。太短的話腿往前抬時前側會擠到翻面，留下一條橫的切口。
const ROOT_FROM := -0.4
const ROOT_TO := 1.4
## 大腿根切幾段：坐下、跪下時整條腿抬起 90 度，切四段臀部才是圓的（三段會剩一個尖角）；手臂細，用 ZONE_ROWS 就夠。
const THIGH_ROOT_ROWS := 4
## 臀下摺線到大腿之間切幾段。
const SEAT_ROWS := 4
const WIDTH_EPSILON := 0.0001
## 可能畫到的範圍比靜止時往外多留多少（圖的對角線的倍數）；引擎靠它判斷在不在畫面裡、照到哪些光。
const DRAW_MARGIN := 0.6
## 關節折過這個角度後（弧度，約 20° 到 50°），外側改成一列一列平均轉過去，是圓弧；直接混合會在正中間一次翻過去，留下尖角。
const FAN_FROM := 0.35
const FAN_FULL := 0.9
## 膝蓋彎超過這個角度（弧度，約 60° 到 140°）後，前側往外撐開這個比例：大腿骨的前端把膝頭撐寬、撐鈍，不然腿往膝蓋收窄，摺到底會剩一個尖角。
const KNEE_FROM := 1.0
const KNEE_FULL := 2.45
const KNEE_WIDEN := 0.35
## 算內側折點時夾角的上限（弧度），避免接近對折時正切爆掉。
const MAX_CREASE := 2.9
## 折點的表從 0 到 MAX_CREASE 切幾格（每格約 7 度，中間內插）。
const FOLD_STEPS := 24
## joint_edges 量在哪些高度（離關節多遠，混合半徑的倍數）；和 fit_joints.py 的 EDGE_ROWS 一致，就是關節附近那幾列的位置。
const EDGE_ROWS: Array[float] = [-1.0, -0.4735, -0.2261, 0.0, 0.2261, 0.4735, 1.0]
## 網格的邊比輪廓多留這麼多（世界像素），描邊的柔邊才不會被切掉。
const EDGE_MARGIN := 0.07
## 內側的折點離關節最遠多少（混合半徑的倍數）；彎得更深時兩段的肉互相擠住，輪廓略往內收。
const CREASE_REACH := 1.4
## 兩張圖在關節重疊不到這麼多（世界像素）就不淡入，淡入只會留下半透明的邊。
const MIN_OVERLAP := 0.6
## 淡入到完全不透明的那一列，至少要進到底下那塊裡面這麼多（世界像素）。
const SEAL := 0.2

## 重算過幾次頂點（測試用：骨頭沒動時不該增加）。
var deform_count := 0
## 彎起來時在內側的那條輪廓（膝後、肘前；上段加下段的整條輪廓）離骨頭軸線多遠（世界像素，在左邊是負的），高度照 EDGE_ROWS；由 tools/assets/fit_joints.py 量好寫在外觀資料裡，setup 前設好。
## 沒有這份資料就不收折點，內側照舊直接混合。
var joint_edges := PackedFloat32Array()
## 坐、蹲另外畫了大腿（pose_parts）的角色，原本的大腿不會折到 90 度，用 ZONE_ROWS 就夠；setup 前設好。
var root_rows := THIGH_ROOT_ROWS
## 臀畫在大腿圖上的角色：背後那一側在這兩個高度之間（髖關節往下，世界像素）才從骨盆交給大腿，以上整塊跟著骨盆。
## 兩條腿共用同一張圖，臀因此永遠疊在一起，走路時不會分成兩塊。沒有這份資料就和前側一樣從關節開始轉；setup 前設好。
var seat := Vector2.ZERO
## 同一副骨架的網格共用（骨頭 → BoneWatch）；setup 前設好，沒設就自己一份。
var watches: Dictionary[Bone2D, BoneWatch] = {}
var pivot_offset := Vector2.ZERO  ## 對應 Sprite2D 的 offset（－支點，貼圖像素）

var _self_bone: Bone2D
var _partner: Bone2D
var _partner_is_child := true
var _partner_direction := 1
var _self_rest := Vector2.ZERO
var _partner_rest := Vector2.ZERO
var _axis_x := 0.0
var _joint_y := 0.0
var _joint_local_y := 0.0
var _zone := 0.0
var _is_knee := false
var _rest_local := PackedVector2Array()
var _triangles := PackedInt32Array()
var _zone_rows := PackedInt32Array()
# 每一列的資料都換算成貼圖座標先存好，每格只做混合。
var _zone_axis := PackedVector2Array()  ## 每一列的軸線
var _zone_weights := PackedFloat32Array()
var _zone_edges := PackedVector2Array()  ## 每一列左、右兩個頂點離軸線多遠
var _zone_heights := PackedFloat32Array()  ## 每一列離關節多遠
var _zone_outline := PackedVector2Array()  ## 每一列內側輪廓上的點
var _zone_margin := PackedFloat32Array()  ## 內側頂點離軸線是輪廓的幾倍（網格比輪廓多留一點邊）
var _own_folds := PackedVector2Array()  ## 內側折點依夾角的表（FOLD_STEPS 格）：自己這段輪廓上的點
var _partner_folds := PackedVector2Array()  ## 同一張表，夥伴那段輪廓上的點
var _middle_offset := 0.0
var _to_local := Transform2D.IDENTITY
var _to_bone := Transform2D.IDENTITY
var _last := Transform2D.IDENTITY
var _joint: BoneWatch  ## 決定關節附近形狀的那根骨頭（下段）
var _joint_seen := -1
var _root: BoneWatch
var _root_seen := -1
var _root_moves := false
var _root_partner: Bone2D
var _root_origin := Vector2.ZERO
var _root_rows := PackedInt32Array()
var _root_axis := PackedVector2Array()
var _root_weights := PackedVector3Array()  ## 每一列的背後、軸線、前側各跟著父骨多少
var _last_root := Transform2D.IDENTITY
var _glow: Polygon2D
var _mesh: ArrayMesh
var _glow_mesh: ArrayMesh
var _beneath: Array[RigPartMesh] = []  ## 關節另一側、畫在這一塊底下的零件（一般的與各姿勢專用的，同時只有一塊看得到）
var _blend_end := 0.0
var _blend := PackedColorArray()
var _blended := false
var _blend_due := false  ## 底下的零件出現或不見了，下次更新要重看一次
var _deformed := PackedVector2Array()
var _min_width_ratio := 1.0
var _width_stale := false
var _folds := 0
var _folds_stale := false  ## 折疊數只在有人問（測試、稽核）時才算，每格動畫不付這個成本


## 一根骨頭上次「看得出有動」是什麼樣子。同一個關節上的好幾塊網格共用一份，每格只查一次（NE-598）。
class BoneWatch extends RefCounted:
	var version := 0
	var _bone: Bone2D
	var _seen := Transform2D(0.0, Vector2.INF)

	func _init(bone: Bone2D) -> void:
		_bone = bone

	func check() -> void:
		var now := _bone.transform
		if absf(now.x.x - _seen.x.x) < STILL_TURN and absf(now.x.y - _seen.x.y) < STILL_TURN \
				and absf(now.y.x - _seen.y.x) < STILL_TURN and absf(now.y.y - _seen.y.y) < STILL_TURN \
				and absf(now.origin.x - _seen.origin.x) < STILL_PIXELS and absf(now.origin.y - _seen.origin.y) < STILL_PIXELS:
			return
		_seen = now
		version += 1


## 這個零件在骨頭 A 的空間裡佔的垂直範圍（上緣、下緣）；node_transform 是零件節點對骨頭的變換（位置、縮放，沒有旋轉）。
static func vertical_span(size: Vector2, pivot: Vector2, node_transform: Transform2D) -> Vector2:
	var top: float = (node_transform * Vector2(0.0, -pivot.y)).y
	var bottom: float = (node_transform * Vector2(0.0, size.y - pivot.y)).y
	return Vector2(top, bottom)


## 這個零件要不要做成網格：它得碰到關節附近（zone）才有意義，旋轉過的零件維持剛體。
## partner_is_child：關節在零件下緣（離骨頭原點 joint_y 處）；否則關節在骨頭原點（零件上緣）。
static func reaches_joint(span: Vector2, joint_y: float, zone: float, partner_is_child: bool) -> bool:
	if partner_is_child:
		return span.y >= joint_y - zone * 0.5
	return span.x <= joint_y + zone * 0.5


## 建立網格。回傳 false 代表資料不合理（沒有東西可建），呼叫端改用一般的 Sprite2D。
## node_transform：零件節點的位置與縮放（已設到節點上）；joint_y：關節離骨頭原點的距離（骨頭 A 空間的 y）；zone：混合半徑（世界像素）。
func setup(p_texture: Texture2D, size: Vector2, pivot: Vector2, self_bone: Bone2D, partner: Bone2D, partner_is_child: bool, self_rest: Vector2, partner_rest: Vector2, zone: float, direction := 0, root_partner: Bone2D = null, root_radius := 0.0, root_origin := Vector2.ZERO) -> bool:
	if p_texture == null or size.x < 2.0 or size.y < 2.0 or zone <= 0.0 or self_bone == null or partner == null:
		return false
	if root_partner != null and (root_radius <= 0.0 or self_bone.get_parent() != root_partner):
		return false
	texture = p_texture
	pivot_offset = -pivot
	_self_bone = self_bone
	_partner = partner
	_partner_is_child = partner_is_child
	_partner_direction = direction if direction != 0 else (1 if partner_is_child else -1)
	_root_partner = root_partner
	_root_origin = root_origin
	_is_knee = String(self_bone.name).begins_with("leg_") and String(partner.name).begins_with("leg_")
	_self_rest = self_rest
	_partner_rest = partner_rest
	_joint = _watch(partner if partner_is_child else self_bone)
	_joint_seen = -1
	_root = _watch(self_bone) if root_partner != null else null
	_root_seen = -1
	_axis_x = partner_rest.x if partner_is_child else 0.0
	var node_transform := Transform2D(0.0, scale, 0.0, position)
	_to_bone = node_transform
	_to_local = node_transform.affine_inverse()
	var joint_y := partner_rest.y if partner_is_child else 0.0
	_joint_y = joint_y
	_joint_local_y = (_to_local * Vector2(0.0, joint_y)).y
	_zone = zone
	# 列：上下緣加上關節附近的幾列（本地貼圖座標的 v，由上到下）。
	var span := vertical_span(size, pivot, node_transform)
	var rows: Array[float] = [0.0, size.y]
	# Only the knee needs all rows: a waist bends little, an arm is only a few pixels wide.
	var zone_rows := ZONE_ROWS if _is_knee else 2
	for i in range(-zone_rows, zone_rows + 1):
		var y := joint_y + zone * _spread(float(i) / float(zone_rows))
		if y <= span.x + 0.001 or y >= span.y - 0.001:
			continue
		rows.append(((y - position.y) / scale.y) + pivot.y)
	var root_from := clampf(span.x, root_radius * ROOT_FROM, 0.0)  # 圖就從關節開始的（袖子、衣襬），上緣整個固定在父骨上
	var root_to := root_radius * ROOT_TO
	var seat_to := minf(seat.y, joint_y - zone)  # 膝蓋的彎曲區不歸這裡管
	if _root_partner != null:
		if seat_to > seat.x:
			for i in SEAT_ROWS + 1:
				var y := lerpf(seat.x, seat_to, float(i) / SEAT_ROWS)
				if y < span.y - 0.001:
					rows.append(((y - position.y) / scale.y) + pivot.y)
			root_to = maxf(root_to, seat_to)
		var steps := root_rows if _is_knee else ZONE_ROWS
		for i in range(0, steps + 1):
			var y := lerpf(root_from, root_radius * ROOT_TO, float(i) / float(steps))
			if y > span.x + 0.001 and y < span.y - 0.001:
				rows.append(((y - position.y) / scale.y) + pivot.y)
	rows.sort()
	# 中間那一欄放在骨頭軸線上：膝蓋往外撐寬時，上下兩塊（寬度不同的圖）撐開的量才一樣，疊在一起的邊才對得上。
	var middle := clampf((_axis_x - position.x) / scale.x + pivot.x, size.x * 0.1, size.x * 0.9)
	var uv := PackedVector2Array()
	_rest_local = PackedVector2Array()
	_zone_rows = PackedInt32Array()
	_zone_edges = PackedVector2Array()
	_zone_outline = PackedVector2Array()
	_zone_margin = PackedFloat32Array()
	_zone_axis = PackedVector2Array()
	_zone_weights = PackedFloat32Array()
	_zone_heights = PackedFloat32Array()
	var axis_u := (_axis_x - position.x) / scale.x + pivot.x
	_middle_offset = middle - axis_u
	if joint_edges.size() != EDGE_ROWS.size() or is_zero_approx(joint_edges[3]):
		joint_edges = PackedFloat32Array()
	_root_rows = PackedInt32Array()
	_root_axis = PackedVector2Array()
	_root_weights = PackedVector3Array()
	var previous_row := -INF
	for row in rows:
		if is_equal_approx(row, previous_row):
			continue
		previous_row = row
		# A row has one Y value because the mesh setup transform has no rotation or shear.
		var row_y := (node_transform * (Vector2(0.0, row) - pivot)).y
		var weight := _weight_at(row_y, joint_y, zone, _partner_direction > 0)
		var bends := weight > 0.0 or absf(row_y - joint_y) <= zone * 1.001
		if bends:
			_zone_rows.append(_rest_local.size())
			_zone_axis.append(_to_local * Vector2(_axis_x, row_y))
			_zone_weights.append(weight)
			_zone_heights.append((row_y - joint_y) / scale.y)
		var columns := PackedFloat32Array([0.0, middle, size.x])
		if bends:
			var outline := _outline_at((row_y - joint_y) / zone)
			if outline != 0.0 and absf(row_y - joint_y) < zone * 0.999:  # 彎曲區裡網格的內側邊貼著輪廓走，收折點時才不會把留白一起擠進來
				columns[0 if outline < 0.0 else COLUMNS - 1] = clampf((_axis_x + outline + signf(outline) * EDGE_MARGIN - position.x) / scale.x + pivot.x, 0.0, size.x)
			var edges := Vector2(columns[0] - axis_u, columns[COLUMNS - 1] - axis_u)
			_zone_edges.append(edges)
			_zone_outline.append(_to_local * Vector2(_axis_x + outline, row_y))
			_zone_margin.append((edges.x if outline < 0.0 else edges.y) * scale.x / outline if outline != 0.0 else 1.0)
		if _root_partner != null and row_y < root_to:
			_root_rows.append(_rest_local.size())
			_root_axis.append(_to_local * Vector2(0.0, row_y))
			var front := clampf(inverse_lerp(root_radius * ROOT_TO, root_from, row_y), 0.0, 1.0)
			var back := clampf(inverse_lerp(seat_to, seat.x, row_y), 0.0, 1.0) if seat_to > seat.x else front
			_root_weights.append(Vector3(back, (back + front) * 0.5, front))
		for u in columns:
			uv.append(Vector2(u, row))
			_rest_local.append(Vector2(u, row) - pivot)
	_build_folds()
	_triangles = PackedInt32Array()
	# 越過關節的尾端先畫：折到底時它疊在自己的上段後面，不會露出直線切口。固定在父骨的根部也先畫：抬腿時大腿蓋在腰帶與衣襬前面。
	var spans := range(_rest_local.size() / COLUMNS - 1)
	if partner_is_child:
		var middle_span := clampi(_root_rows[-1] / COLUMNS, 0, spans.size() - 1) if not _root_rows.is_empty() else 0
		var tail := spans.slice(middle_span)
		tail.reverse()
		spans = spans.slice(0, middle_span) + tail
	for r: int in spans:
		for c in COLUMNS - 1:
			var i0 := r * COLUMNS + c
			var i1 := i0 + 1
			var i2 := i0 + COLUMNS
			var i3 := i2 + 1
			_triangles.append_array([i0, i1, i3, i0, i3, i2])
	self.uv = uv
	polygon = _rest_local
	_share_triangles()
	_deformed = _rest_local.duplicate()
	_last = Transform2D.IDENTITY
	_last_root = Transform2D.IDENTITY
	_min_width_ratio = 1.0
	_width_stale = false
	if not draw.is_connected(_draw_shape):
		draw.connect(_draw_shape)
	return true


## 引擎要這個節點重畫時（剛出現、換貼圖、換頂點顏色）才會走到：丟掉 Polygon2D 自己畫的，換成留著的那份網格。
func _draw_shape() -> void:
	_mesh = _replace_shape(self, _mesh)


func _draw_glow() -> void:
	_glow_mesh = _replace_shape(_glow, _glow_mesh)


func _replace_shape(on: Polygon2D, mesh: ArrayMesh) -> ArrayMesh:
	if on.texture == null or _triangles.is_empty():
		return mesh
	if mesh == null:
		mesh = ArrayMesh.new()
	else:
		mesh.clear_surfaces()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _deformed
	arrays[Mesh.ARRAY_TEX_UV] = Transform2D.IDENTITY.scaled(Vector2.ONE / on.texture.get_size()) * on.uv
	var colors := on.vertex_colors
	if colors.size() != _deformed.size():
		colors = PackedColorArray()
		colors.resize(_deformed.size())
		colors.fill(on.color)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _triangles
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var area := draw_area()
	mesh.custom_aabb = AABB(Vector3(area.position.x, area.position.y, 0.0), Vector3(area.size.x, area.size.y, 0.0))
	RenderingServer.canvas_item_clear(on.get_canvas_item())
	on.draw_mesh(mesh, on.texture)
	return mesh


## 不管怎麼彎都不會超出的範圍（這個節點的座標）。
func draw_area() -> Rect2:
	var area := Rect2(_rest_local[0], Vector2.ZERO)
	for point in _rest_local:
		area = area.expand(point)
	# 護膝這種離關節有一段距離的小零件，彎到底時是繞著關節整塊轉過去；膝蓋還會撐寬
	var joint := _to_local * Vector2(_axis_x, _joint_y)
	var reach := 0.0
	for row in _zone_rows:
		for i in COLUMNS:
			reach = maxf(reach, joint.distance_to(_rest_local[row + i]))
	return area.grow(area.size.length() * DRAW_MARGIN).merge(Rect2(joint, Vector2.ZERO).grow(reach * (1.0 + KNEE_WIDEN)))


## 現在畫出來的頂點（節點座標）。骨架蒙皮的網格由引擎變形，拿到的是靜止時的頂點。
static func drawn_points(node: Polygon2D) -> PackedVector2Array:
	return (node as RigPartMesh)._deformed if node is RigPartMesh and node.skeleton.is_empty() else node.polygon


## 發光層：同樣的網格與貼圖座標，加法混合；呼叫端提供材質。
func set_glow(glow_texture: Texture2D, glow_material: Material, intensity: Color) -> void:
	if glow_texture == null:
		return
	_glow = Polygon2D.new()
	_glow.name = "Glow"
	_glow.texture = glow_texture
	_glow.uv = uv
	_glow.polygon = _rest_local
	_glow.polygons = polygons
	_glow.light_mask = 0
	_glow.material = glow_material
	_glow.self_modulate = intensity
	add_child(_glow)
	if draw.is_connected(_draw_shape):  # 骨架蒙皮的網格照引擎的畫法
		_glow.draw.connect(_draw_glow)


## 這一塊疊在關節另一側的零件上：重疊的那一段從自己的邊緣漸漸淡入，兩張圖的顏色接在一起，看不到一條切口。
## 兩張圖在重疊的那一段輪廓要一樣寬（tools/assets/fit_joints.py），不然多出來的邊會半透明。
## 底下沒有零件看得到時（護甲掉了、腿被打斷）恢復成不透明。可以登記好幾塊，淡入的範圍取重疊最短的。
func blend_over(beneath: RigPartMesh) -> void:
	var own := _joint_span()
	var other := beneath._joint_span()
	var start := own.y if _partner_is_child else own.x
	var end := other.x if _partner_is_child else other.y
	if not _beneath.is_empty():
		end = maxf(end, _blend_end) if _partner_is_child else minf(end, _blend_end)
	if (start - end if _partner_is_child else end - start) < MIN_OVERLAP:
		return
	_beneath.append(beneath)
	beneath.visibility_changed.connect(_on_beneath_changed)
	_blend_due = true
	_blend_end = end
	_blend.resize(_rest_local.size())
	# 透明度只存在各列上、中間是內插的：淡到不透明的那一列要在底下那塊的裡面，不然兩列之間沒有東西墊著，背景會透出一條縫。
	var joint_y := _partner_rest.y if _partner_is_child else 0.0
	var opaque := start
	for i in range(0, _rest_local.size(), COLUMNS):
		var height := position.y + _rest_local[i].y * scale.y - joint_y
		if minf(absf(height - end), absf(height - start)) >= SEAL and (height - end) * (height - start) < 0.0 and absf(height - end) < absf(opaque - end):
			opaque = height
	for i in _rest_local.size():
		var height := position.y + _rest_local[i].y * scale.y - joint_y
		_blend[i] = Color(1.0, 1.0, 1.0, 1.0 if opaque == start else smoothstep(start, opaque, height))


func _on_beneath_changed() -> void:
	_blend_due = true


func _covers_something() -> bool:
	for part in _beneath:
		if part.visible:
			return true
	return false


## 圖的上下緣離關節多遠（往下為正，世界像素）。
func _joint_span() -> Vector2:
	var joint_y := _partner_rest.y if _partner_is_child else 0.0
	return Vector2(position.y + _rest_local[0].y * scale.y, position.y + _rest_local[_rest_local.size() - 1].y * scale.y) - Vector2.ONE * joint_y


## 依兩根骨頭現在的相對姿勢重算關節附近的頂點。骨頭沒動就不做事；零件看不到時也不做（顯示時自然補算）。
## root_moves：轉身途中肩、髖有前後厚度，根部跟著接點走，不留在側面時的位置。
func refresh(root_moves := false) -> void:
	if _joint == null:
		return
	_joint.check()
	if _root != null:
		_root.check()
	follow_bones(root_moves)


## 同上，但骨頭已經查過了（整副骨架一起更新時，由骨架先把每根骨頭各查一次）。
func follow_bones(root_moves: bool) -> void:
	if not visible:
		return
	if _blend_due:
		_blend_due = false
		if _covers_something() != _blended:
			_blended = not _blended
			vertex_colors = _blend if _blended else PackedColorArray()
	if _joint.version == _joint_seen and (_root == null or _root.version == _root_seen and root_moves == _root_moves):
		return
	_joint_seen = _joint.version
	var follow := _follow_transform()
	var root_follow := Transform2D.IDENTITY
	if _root != null:
		_root_seen = _root.version
		_root_moves = root_moves
		root_follow = _self_bone.transform.affine_inverse() * Transform2D(0.0, _self_bone.position if root_moves else _root_origin)
	if follow == _last and root_follow == _last_root:
		return
	_last = follow
	_last_root = root_follow
	_deform(follow, root_follow)
	_send_shape()


## 把現在的頂點交給畫面。
func _send_shape() -> void:
	if _mesh != null:  # 還沒畫過的話，第一次畫就會用現在的頂點
		var bytes := _deformed.to_byte_array()
		_mesh.surface_update_vertex_region(0, 0, bytes)
		if _glow_mesh != null:
			_glow_mesh.surface_update_vertex_region(0, 0, bytes)


func _watch(bone: Bone2D) -> BoneWatch:
	if not watches.has(bone):
		watches[bone] = BoneWatch.new(bone)
	return watches[bone]


func _follow_transform() -> Transform2D:
	if _partner_is_child:
		return _partner.transform * Transform2D(0.0, -_partner_rest)
	return _self_bone.transform.affine_inverse() * Transform2D(0.0, _self_rest)


func _deform(follow: Transform2D, root_follow: Transform2D) -> void:
	deform_count += 1
	var out := _rest_local.duplicate()
	_width_stale = true
	_folds_stale = true
	var along_x := follow.x
	var turn := along_x.angle()
	var bend := absf(turn)
	var fan := smoothstep(FAN_FROM, FAN_FULL, bend)
	var widen := KNEE_WIDEN * 4.0 * smoothstep(KNEE_FROM, KNEE_FULL, bend) if _is_knee else 0.0
	var outside := signf(turn if _partner_is_child else -turn)
	var moved := _to_local * follow * _to_bone
	var creased := fan > 0.0 and not joint_edges.is_empty() and joint_edges[3] * outside < 0.0
	var own_side := -1.0 if _partner_is_child else 1.0
	var own_reach := 0.0
	var partner_reach := 0.0
	var crease := Vector2.ZERO
	if creased:
		var step := minf(bend / MAX_CREASE, 0.9999) * FOLD_STEPS
		var entry := int(step)
		var own_fold := _own_folds[entry].lerp(_own_folds[entry + 1], step - entry)
		var partner_fold := _partner_folds[entry].lerp(_partner_folds[entry + 1], step - entry)
		own_reach = absf(own_fold.y - _joint_local_y)
		partner_reach = absf(partner_fold.y - _joint_local_y)
		crease = own_fold.lerp(moved * partner_fold, 0.5)
	var moved_axis := moved * _zone_axis
	var rest_axis := _zone_axis
	var weights := _zone_weights
	var all_edges := _zone_edges
	var middle := _middle_offset
	var row := -1
	for index in _zone_rows:
		row += 1
		var w := weights[row]
		if w == 0.0 and absf(_zone_heights[row]) >= own_reach:
			continue  # 彎曲區的邊界：留在原位
		var axis := rest_axis[row].lerp(moved_axis[row], w)
		var direction: Vector2
		if fan >= 1.0:
			direction = Vector2.from_angle(turn * w)
		else:
			direction = Vector2.RIGHT.lerp(along_x, w).normalized()  # 正規化：關節維持原本粗細
			if fan > 0.0:
				direction = Vector2.from_angle(lerp_angle(direction.angle(), turn * w, fan))
		var edges := all_edges[row]
		if widen > 0.0:
			var knee := 1.0 + widen * w * (1.0 - w)
			if outside < 0.0:
				edges.x *= knee
			else:
				edges.y *= knee
		out[index] = axis + direction * edges.x
		out[index + 1] = axis + direction * middle
		out[index + 2] = axis + direction * edges.y
		if creased:
			var height := _zone_heights[row]
			var outline := crease
			if height * own_side >= 0.0:
				if absf(height) >= own_reach:
					outline = _zone_outline[row]
			elif absf(height) >= partner_reach:
				outline = moved * _zone_outline[row]
			var inner := index + 2 if outside < 0.0 else index
			out[inner] = out[inner].lerp(axis + (outline - axis) * _zone_margin[row], fan)
	if not _root_rows.is_empty():
		_deform_root(out, root_follow)
	_deformed = out


## 大腿根：最上面的列完全跟著父骨，往下漸漸交給大腿。packed 陣列傳進來改的是同一份。
func _deform_root(out: PackedVector2Array, root_follow: Transform2D) -> void:
	# The root edge follows its rigid parent completely; fade to the limb below it.
	# Rotate the row width instead of averaging opposing vectors at large hip angles.
	var angle := root_follow.get_rotation()
	var root_moved := _to_local * root_follow * _to_bone
	for row in _root_rows.size():
		var weights := _root_weights[row]
		var from := _root_axis[row]
		var moved := root_moved * from
		var index := _root_rows[row]
		for column in COLUMNS:
			var w := weights[column]
			out[index + column] = from.lerp(moved, w) + Vector2.from_angle(angle * w) * (_rest_local[index + column].x - from.x)


func _build_folds() -> void:
	_own_folds = PackedVector2Array()
	_partner_folds = PackedVector2Array()
	if joint_edges.is_empty():
		return
	var own_side := -1.0 if _partner_is_child else 1.0
	var joint := Vector2(_axis_x, _joint_y)
	for i in FOLD_STEPS + 1:
		var slope := tan(MAX_CREASE * float(i) / float(FOLD_STEPS) * 0.5)
		_own_folds.append(_to_local * (joint + _fold_point(own_side, slope)))
		_partner_folds.append(_to_local * (joint + _fold_point(-own_side, slope)))


## 彎起來的內側：兩段的輪廓各自維持原樣，交在一個折點上，折點以內的列都收到折點。各列互相越過去會把邊緣翻出來，膝後與肘內側就多出一撮刺。
## 回傳這一側（side：-1 關節上方、1 下方）的輪廓碰到夾角平分線的地方（離關節多遠）；slope：半個夾角的正切。
func _fold_point(side: float, slope: float) -> Vector2:
	var middle := EDGE_ROWS.size() / 2
	var step := int(side)
	for i in middle:
		var near := middle + i * step
		var far := near + step
		var before := absf(joint_edges[near]) * slope - absf(EDGE_ROWS[near]) * _zone
		var after := absf(joint_edges[far]) * slope - absf(EDGE_ROWS[far]) * _zone
		if after <= 0.0:
			var share := before / maxf(before - after, 0.0001)
			return Vector2(lerpf(joint_edges[near], joint_edges[far], share), lerpf(EDGE_ROWS[near], EDGE_ROWS[far], share) * _zone)
	var edge := joint_edges[middle + middle * step]
	var reach := absf(edge) * slope
	var limit := _zone * CREASE_REACH  # 彎得更深時兩段的肉互相擠住，折點不再往外走
	return Vector2(edge * minf(1.0, limit / maxf(reach, 0.0001)), side * minf(reach, limit))


func _outline_at(height: float) -> float:
	if joint_edges.is_empty():
		return 0.0
	for i in range(1, EDGE_ROWS.size()):
		if height <= EDGE_ROWS[i]:
			return lerpf(joint_edges[i - 1], joint_edges[i], clampf(inverse_lerp(EDGE_ROWS[i - 1], EDGE_ROWS[i], height), 0.0, 1.0))
	return joint_edges[EDGE_ROWS.size() - 1]


## 目前的網格有幾個三角形被翻面（折疊）。彎到 90° 以上時內側一定會有幾個（關節的內側被壓攏，貼圖重疊在一起像皺褶）。
func fold_count() -> int:
	if _folds_stale:
		_folds = _count_folds()
		_folds_stale = false
	return _folds


## 折疊的三角形佔全部的比例；稽核用它判斷網格有沒有爛掉（格擋與蹲到底時最多約 35%）。
func fold_fraction() -> float:
	return float(fold_count()) / maxf(1.0, float(triangle_count()))


## 關節附近最窄處相對靜止寬度的比例（混合後、修正前）；越接近 1 越沒有縮腰。
func width_ratio() -> float:
	if _width_stale:
		_width_stale = false
		_min_width_ratio = 1.0
		var along_x := _last.x
		for row in _zone_weights.size():
			for x: float in [_zone_edges[row].x, _zone_edges[row].y]:
				if absf(x) > WIDTH_EPSILON:
					_min_width_ratio = minf(_min_width_ratio, Vector2(x, 0.0).lerp(along_x * x, _zone_weights[row]).length() / absf(x))
	return _min_width_ratio


func triangle_count() -> int:
	return _triangles.size() / 3


func vertex_count() -> int:
	return _rest_local.size()


## 目前的頂點（本地貼圖座標）；測試與稽核用。
func deformed_vertices() -> PackedVector2Array:
	return _deformed


## 貼圖上的一點（0..1）現在變形到哪裡（這個節點的座標）；量測看得到的外形用。
func deformed_point(unit: Vector2) -> Vector2:
	if uv.size() < COLUMNS * 2 or _deformed.size() != uv.size():
		return Vector2.ZERO
	var at := unit * uv[uv.size() - 1]
	var row := 0
	while row < uv.size() / COLUMNS - 2 and at.y > uv[(row + 1) * COLUMNS].y:
		row += 1
	var column := 0
	while column < COLUMNS - 2 and at.x > uv[column + 1].x:
		column += 1
	var i := row * COLUMNS + column
	var across := inverse_lerp(uv[i].x, uv[i + 1].x, at.x)
	return _deformed[i].lerp(_deformed[i + 1], across).lerp(_deformed[i + COLUMNS].lerp(_deformed[i + COLUMNS + 1], across), inverse_lerp(uv[i].y, uv[i + COLUMNS].y, at.y))


## 靜止姿勢的頂點。
func rest_vertices() -> PackedVector2Array:
	return _rest_local


func _count_folds() -> int:
	var folds := 0
	for t in range(0, _triangles.size(), 3):
		var a := _deformed[_triangles[t]]
		var b := _deformed[_triangles[t + 1]]
		var c := _deformed[_triangles[t + 2]]
		var rest_a := _rest_local[_triangles[t]]
		var rest_b := _rest_local[_triangles[t + 1]]
		var rest_c := _rest_local[_triangles[t + 2]]
		var now := (b - a).cross(c - a)
		var before := (rest_b - rest_a).cross(rest_c - rest_a)
		if now * before < 0.0:
			folds += 1
	return folds


## 第幾列（-1 到 1）放在離關節多遠（混合半徑的 -1 到 1），讓每一列分到一樣多的轉角：_weight_at 那條曲線的反函數。
static func _spread(share: float) -> float:
	return 2.0 * sin(asin(clampf(share, -1.0, 1.0)) / 3.0)


static func _weight_at(y: float, joint_y: float, zone: float, partner_is_child: bool) -> float:
	var t := clampf((y - (joint_y - zone)) / (2.0 * zone), 0.0, 1.0)
	var s := t * t * (3.0 - 2.0 * t)
	var w := s if partner_is_child else 1.0 - s
	# 關節遠端的頂點完全不動（不需要每格重算）。
	return w if w > 0.001 else 0.0



func _share_triangles() -> void:
	if not _split.has(_triangles):
		var result: Array = []
		for t in range(0, _triangles.size(), 3):
			result.append(PackedInt32Array([_triangles[t], _triangles[t + 1], _triangles[t + 2]]))
		_split[_triangles] = [_triangles, result]
	var shared: Array = _split[_triangles]
	_triangles = shared[0]
	polygons = shared[1]
