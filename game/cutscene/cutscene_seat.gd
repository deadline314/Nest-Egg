class_name CutsceneSeat
extends RefCounted
## 坐姿的接觸量測（NE-530）：演員擺好坐姿以後，臀部（骨盆零件最低的可見點）是否落在舞台登記的座位頂面上、腳底是否踩到地。
## 過場檢查（CutsceneChecker.seat_problems）與總檢工具共用這一套量法，量的是實際擺出來的骨架，不是演員原點。
## 座位是舞台檔 furniture 裡 StageFitAudit 認定的座位種類，rect 的 y 是頂面（坐的那一面）。

## 臀部離座面最多差這麼多（舞台像素）才算坐在上面。
const SURFACE_TOLERANCE := 0.5
## 臀部要落在座面裡、離前後緣至少這麼多（舞台像素）；坐在前緣外的空氣上會被抓到。
const EDGE_INSET := 2.0
## 有椅背的座位（furniture 的 back_x＝椅背前緣的舞台 x）：臀部後緣離椅背最多這麼多（舞台像素），坐在前緣、背離椅背很遠會被抓到。
const BACK_GAP := 3.0
## 腳底離地面最多高這麼多才算踩地；座位比小腿高時（furniture 的 high）腳懸空，但要是彎膝坐姿的腿。
const FOOT_TOLERANCE := 1.5
## 腳的貼圖矩形下緣含透明邊，看起來踩地時矩形會比地面低一點；低於地面超過這麼多才算陷地。
## 透明邊在骨架裡約 1 像素，會跟著演員縮放變大（廚房的凜縮放 3.9 時約 2.1），所以容許取兩者較大的（NE-502）。
const FOOT_SINK_TOLERANCE := 2.0
const FOOT_SINK_RIG_PIXELS := 1.0
## 坐著的大腿至少要往前彎這麼多（弧度，大腿和軀幹的夾角從站直的 0 起算）才算坐姿的腿。
const KNEE_MIN_BEND := 0.9
## 坐著的腿（大腿、小腿、腳的不透明範圍）伸進實心家具（furniture 的 solid：落地的實心前板、櫃身）或另一個人的腿，
## 重疊的寬與高都超過這麼多（舞台像素）就算穿進去（NE-502）。
const LEG_OVERLAP := 3.0
## 這個透明度以上才算看得到。
const VISIBLE_ALPHA := 0.5
static var _opaque_cache: Dictionary = {}
static var _edge_cache: Dictionary = {}


## 擺好坐姿的演員（已在場景樹裡、已經更新過姿勢）在 holder 座標系的量測：
## {ok, contact: Vector2 臀部最低點, sole_y, thigh_bend, scale（演員縮放，腳底容許用）}。量不到（沒有骨架或沒有骨盆零件）時 ok 為 false。
static func measure(actor: CutsceneActor, holder: Node2D) -> Dictionary:
	if actor == null or actor.rig == null:
		return {"ok": false}
	# 骨盆可能有坐姿專用的零件（pelvis_sit）、外加的裝甲（armor_pelvis）或受損版本，取所有看得到、名稱含 pelvis 的零件裡最低的點。
	# 重畫的坐姿把屁股畫在大腿那一片（Pose_sit__leg_*_upper，NE-661）：大腿片在髖關節後面的那一段比骨盆低時，坐在椅子上的就是那一段。
	var hip := actor.rig.bone(&"hip")
	var joint := holder.to_local(hip.global_position) if hip != null else Vector2(NAN, NAN)
	var contact := Vector2(0.0, -INF)
	var seat := Vector2(0.0, -INF)
	var parts: Variant = actor.rig.get("_parts")
	for part: Variant in parts if parts is Array else []:
		if not (part is Node2D and (part as Node2D).is_visible_in_tree()):
			continue
		var name := String((part as Node2D).name)
		if name.contains("pelvis"):
			for point in _visible_points(part as Node2D, holder):
				if point.y > contact.y:
					contact = point
		elif name.begins_with("Pose_") and name.contains("__leg_") and name.ends_with("_upper"):
			for point in _visible_points(part as Node2D, holder):
				if point.y > seat.y and (point.x - joint.x) * actor.facing <= 0.0:
					seat = point
	if seat.y > contact.y:
		contact = seat
	if contact.y == -INF:
		return {"ok": false}
	# 臀部的後緣：骨盆零件在背對那一側最外面的點（有椅背的座位要靠到椅背）。
	var span := Vector2(INF, -INF)
	for part: Variant in parts if parts is Array else []:
		if part is Node2D and (part as Node2D).is_visible_in_tree() and String((part as Node2D).name).contains("pelvis"):
			for point in _points(part as Node2D, holder):
				span = Vector2(minf(span.x, point.x), maxf(span.y, point.x))
	var rear := span.x if actor.facing >= 0 else span.y
	var sole := Vector2(0.0, -INF)
	for part: Variant in parts if parts is Array else []:
		if part is Node2D and (part as Node2D).is_visible_in_tree() and (String((part as Node2D).name).begins_with("foot") or String((part as Node2D).name).contains("__foot")):
			var point := _lowest(part as Node2D, holder)
			if point.is_finite() and point.y > sole.y and not _blank(part as Node2D):
				sole = point
	# 腳和衣服畫成同一張的姿勢（癱坐在地上的浴袍）：量那一張最低的地方
	if sole.y == -INF:
		for part: Variant in parts if parts is Array else []:
			if part is Node2D and (part as Node2D).is_visible_in_tree() and String((part as Node2D).name).begins_with("Pose_") and not _blank(part as Node2D):
				for point in _visible_points(part as Node2D, holder):
					if point.y > sole.y:
						sole = point
	var bend := 0.0
	for bone_name: StringName in [&"leg_front_upper", &"leg_back_upper"]:
		var bone := actor.rig.bone(bone_name)
		if bone != null:
			bend = maxf(bend, absf(bone.rotation))
	return {"ok": true, "contact": contact, "rear_x": rear, "hip_x": joint.x if is_finite(joint.x) else contact.x, "facing": actor.facing, "sole_y": sole.y, "thigh_bend": bend, "scale": absf(actor.scale.y),
		"legs": leg_rects(actor, holder)}


## 這個演員看得到的腿部零件（大腿、小腿、腳）各自的不透明範圍（holder 座標的外框）。
static func leg_rects(actor: CutsceneActor, holder: Node2D) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if actor == null or actor.rig == null:
		return rects
	var parts: Variant = actor.rig.get("_parts")
	for part: Variant in parts if parts is Array else []:
		if not (part is Node2D and (part as Node2D).is_visible_in_tree()):
			continue
		var name := String((part as Node2D).name)
		if not (name.contains("leg_") or name.begins_with("foot") or name.contains("__foot")):
			continue
		var points := _opaque_points(part as Node2D, holder)
		if points.is_empty():
			continue
		var box := Rect2(points[0], Vector2.ZERO)
		for point in points:
			box = box.expand(point)
		rects.append(box)
	return rects


## 零件不透明範圍的四個角（Sprite2D 用貼圖的 used rect；網格零件用變形後的頂點）。
static func _opaque_points(node: Node2D, holder: Node2D) -> PackedVector2Array:
	if not (node is Sprite2D) or (node as Sprite2D).texture == null:
		return _points(node, holder)
	var sprite := node as Sprite2D
	var texture: Texture2D = sprite.texture
	if texture is CanvasTexture:
		texture = (texture as CanvasTexture).diffuse_texture
	var rect := sprite.get_rect()
	if texture == null or sprite.region_enabled:
		return _points(node, holder)
	var key := texture.get_rid()
	if not _opaque_cache.has(key):
		var image := texture.get_image()
		if image != null and image.is_compressed():
			image.decompress()
		_opaque_cache[key] = Rect2(image.get_used_rect()) if image != null else Rect2(Vector2.ZERO, texture.get_size())
	var used: Rect2 = _opaque_cache[key]
	var ratio := rect.size / Vector2(texture.get_size())
	var local := Rect2(rect.position + used.position * ratio, used.size * ratio)
	var to_holder := holder.get_global_transform().affine_inverse() * node.get_global_transform()
	return PackedVector2Array([to_holder * local.position, to_holder * Vector2(local.end.x, local.position.y),
		to_holder * local.end, to_holder * Vector2(local.position.x, local.end.y)])


## 零件真正看得到的外緣（holder 座標）：貼圖每一列最左與最右的不透明像素。臀部用這個量，不用貼圖矩形的角——
## 矩形的角是透明的，拿它當臀部會差好幾個像素，看起來就是浮在座面上、或坐在凳子前緣外面。
static func _visible_points(node: Node2D, holder: Node2D) -> PackedVector2Array:
	var sprite := node as Sprite2D
	var mesh := node as RigPartMesh
	var texture: Texture2D = mesh.texture if mesh != null else (sprite.texture if sprite != null and not sprite.region_enabled else null)
	if texture is CanvasTexture:
		texture = (texture as CanvasTexture).diffuse_texture
	if texture == null:
		return _points(node, holder)
	var key := texture.get_rid()
	if not _edge_cache.has(key):
		var edges := PackedVector2Array()
		var image := texture.get_image()
		if image != null:
			if image.is_compressed():
				image.decompress()
			var size := Vector2(image.get_size())
			var used := image.get_used_rect()
			for y in range(used.position.y, used.end.y):
				for backwards: bool in [false, true]:
					var columns := range(used.end.x - 1, used.position.x - 1, -1) if backwards else range(used.position.x, used.end.x)
					for x: int in columns:
						if image.get_pixel(x, y).a >= VISIBLE_ALPHA:
							edges.append((Vector2(x, y) + Vector2(0.5, 0.5)) / size)
							break
		_edge_cache[key] = edges
	var unit: PackedVector2Array = _edge_cache[key]
	if unit.is_empty():
		return _points(node, holder)
	var to_holder := holder.get_global_transform().affine_inverse() * node.get_global_transform()
	var result := PackedVector2Array()
	for point in unit:
		if mesh != null:
			result.append(to_holder * mesh.deformed_point(point))
			continue
		var rect := sprite.get_rect()
		var at := Vector2(1.0 - point.x if sprite.flip_h else point.x, 1.0 - point.y if sprite.flip_v else point.y)
		result.append(to_holder * (rect.position + at * rect.size))
	return result


## 舞台定義裡、臀部最低點所在 x 的座位；沒有回傳空字典。
static func seat_under(definition: Dictionary, x: float) -> Dictionary:
	var kinds: Array = StageFitAudit.table().get("seat_kinds", [])
	var best: Dictionary = {}
	var best_gap := INF
	for item: Variant in definition.get("furniture", []):
		var rect := StageFitAudit.furniture_rect(item)
		if rect == Rect2() or not kinds.has(str((item as Dictionary).get("kind", ""))):
			continue
		var gap := 0.0 if x >= rect.position.x and x <= rect.end.x else minf(absf(x - rect.position.x), absf(x - rect.end.x))
		if gap < best_gap:
			best_gap = gap
			best = item
	return best


## 這一筆量測的問題（空字串＝坐得好）。floor_y 是腳該踩的地方（舞台地面線或腳踏；NAN＝不檢查腳）。
static func problem(measured: Dictionary, definition: Dictionary, floor_y: float) -> String:
	if not bool(measured.get("ok", false)):
		return "量不到骨盆零件（沒有骨架或零件），無法確認是否坐在座位上"
	var contact: Vector2 = measured["contact"]
	var seat := seat_under(definition, contact.x)
	if seat.is_empty():
		return "臀部在 (%.1f, %.1f)，舞台沒有登記座位" % [contact.x, contact.y]
	var rect := StageFitAudit.furniture_rect(seat)
	# 有椅背的座位：臀部本來就貼著椅背那一側，由下面的椅背距離檢查；沒有椅背的座位要離前後緣都有一點距離。
	if not seat.has("back_x") and (contact.x < rect.position.x + EDGE_INSET or contact.x > rect.end.x - EDGE_INSET) 			or seat.has("back_x") and (contact.x < rect.position.x - EDGE_INSET or contact.x > rect.end.x + EDGE_INSET):
		return "臀部在 x=%.1f，座位「%s」的座面是 x %.1f～%.1f：坐在座面外" % [contact.x, seat.get("id", ""), rect.position.x, rect.end.x]
	if seat.has("back_x"):
		var rear := float(measured.get("rear_x", contact.x))
		var back := float(seat["back_x"])
		if absf(rear - back) > BACK_GAP:
			return "臀部後緣在 x=%.1f，座位「%s」的椅背在 x=%.1f（差 %.1f）：%s" % [rear, seat.get("id", ""), back, absf(rear - back), "坐在座位前段，背離椅背太遠" if absf(rear - back) > 0.0 else ""]
	if absf(contact.y - rect.position.y) > SURFACE_TOLERANCE:
		return "臀部在 y=%.1f，座位「%s」的座面在 y=%.1f（差 %.1f）：%s" % [contact.y, seat.get("id", ""), rect.position.y, contact.y - rect.position.y, "浮在座面上方" if contact.y < rect.position.y else "陷進座位"]
	if float(measured.get("thigh_bend", 0.0)) < KNEE_MIN_BEND:
		return "大腿只往前彎 %.2f 弧度，不是坐姿的腿" % float(measured["thigh_bend"])
	if is_finite(floor_y):
		var gap := floor_y - float(measured["sole_y"])
		if gap < -maxf(FOOT_SINK_TOLERANCE, FOOT_SINK_RIG_PIXELS * float(measured.get("scale", 1.0))):
			return "腳底在地面下 %.1f 像素" % -gap
		if gap > FOOT_TOLERANCE and rect.position.y < floor_y - 1.0 and gap > (floor_y - rect.position.y) * 0.5 and not bool(seat.get("high", false)):
			return "腳離地 %.1f 像素（座位不高，腳應該踩地）" % gap
	var legs: Array = measured.get("legs", [])
	for item: Variant in definition.get("furniture", []):
		if not (item is Dictionary and bool((item as Dictionary).get("solid", false))):
			continue
		var solid := StageFitAudit.furniture_rect(item)
		for leg: Rect2 in legs:
			var cut := leg.intersection(solid)
			if cut.size.x > LEG_OVERLAP and cut.size.y > LEG_OVERLAP:
				return "腿伸進實心家具「%s」（重疊 %.0f×%.0f 像素）" % [(item as Dictionary).get("id", ""), cut.size.x, cut.size.y]
	for other: Variant in measured.get("others", []):
		for leg: Rect2 in legs:
			for theirs: Rect2 in (other as Dictionary).get("legs", []):
				var cut := leg.intersection(theirs)
				if cut.size.x > LEG_OVERLAP and cut.size.y > LEG_OVERLAP:
					return "腿和「%s」的腿重疊（%.0f×%.0f 像素）" % [(other as Dictionary).get("id", ""), cut.size.x, cut.size.y]
	return ""


## 這個姿勢不畫的零件換成一小張全透明的圖。
static func _blank(node: Node2D) -> bool:
	var sprite := node as Sprite2D
	return sprite != null and sprite.texture != null and sprite.texture.get_width() <= 8 and sprite.texture.get_image().is_invisible()


## node 可見部分最低的點（holder 座標）。
static func _lowest(node: Node2D, holder: Node2D) -> Vector2:
	var best := Vector2(0.0, -INF)
	for point in _points(node, holder):
		if point.y > best.y:
			best = point
	return best if best.y > -INF else Vector2.INF


## node 可見外形的點（holder 座標）；網格用變形後的頂點，Sprite 用貼圖矩形。
static func _points(node: Node2D, holder: Node2D) -> PackedVector2Array:
	var result := PackedVector2Array()
	if node == null or not is_instance_valid(node):
		return result
	var to_holder := holder.get_global_transform().affine_inverse() * node.get_global_transform()
	var local := PackedVector2Array()
	if node is RigPartMesh:
		local = (node as RigPartMesh).deformed_vertices()
	elif node is Sprite2D and (node as Sprite2D).texture != null:
		var rect := (node as Sprite2D).get_rect()
		local = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for point in local:
		result.append(to_holder * point)
	return result
