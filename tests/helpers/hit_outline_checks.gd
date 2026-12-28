extends RefCounted
## 受擊範圍和畫面差多少（NE-599）：把敵人現在看得見的每一片圖照像素畫成一張遮罩，再把打得中的地方畫成另一張，比兩張的面積。
## 遮罩直接讀零件圖的不透明度，和 hit_shapes.json 是分開的來源，資料過期或做錯都看得出來。

const CELL := 0.75  ## 一格幾個世界像素
const LOOSE := 1.5  ## 離身體超過這麼多像素還打得中，就算隔空
const BULLET := 0.8  ## 子彈的粗細（Projectile.THIN_REACH）

static var _images: Dictionary[String, Image] = {}


## {outside: 隔空打中的面積占身體幾成, inside: 身體上打不中的占幾成, box_outside, box_inside: 原本長方形的同樣兩個數字}
static func measure(enemy: Enemy) -> Dictionary:
	var area := enemy.hurtbox.outline.bounds() if enemy.hurtbox.outline != null else enemy.rig.visual_bounds()
	for box: Hurtbox in [enemy.hurtbox] + enemy.hurtbox.parts:
		for corner in box.corners():
			area = area.expand(corner)
	area = area.grow(6.0)
	var body := drawn_mask(enemy, area)
	var whole := body.get_true_bit_count()
	if whole == 0:
		return {}
	var hit := BitMap.new()
	hit.create(body.get_size())
	if enemy.hurtbox.outline != null:
		for shape in enemy.hurtbox.outline.shapes():
			_fill(hit, area, shape)
		hit.grow_mask(roundi(BULLET / CELL), Rect2i(Vector2i.ZERO, hit.get_size()))
	var boxes := BitMap.new()
	boxes.create(body.get_size())
	for box: Hurtbox in [enemy.hurtbox] + enemy.hurtbox.parts:
		if box.enabled:
			_fill(boxes, area, box.corners())
	boxes.grow_mask(roundi(2.0 / CELL), Rect2i(Vector2i.ZERO, boxes.get_size()))
	var near := BitMap.new()
	near.create(body.get_size())
	for y in body.get_size().y:
		for x in body.get_size().x:
			near.set_bit(x, y, body.get_bit(x, y))
	near.grow_mask(roundi(LOOSE / CELL), Rect2i(Vector2i.ZERO, near.get_size()))
	var count := [0, 0, 0, 0]
	for y in body.get_size().y:
		for x in body.get_size().x:
			if body.get_bit(x, y):
				count[1] += 0 if hit.get_bit(x, y) else 1
				count[3] += 0 if boxes.get_bit(x, y) else 1
			elif not near.get_bit(x, y):
				count[0] += 1 if hit.get_bit(x, y) else 0
				count[2] += 1 if boxes.get_bit(x, y) else 0
	return {"outside": count[0] / float(whole), "inside": count[1] / float(whole), "box_outside": count[2] / float(whole), "box_inside": count[3] / float(whole), "area": area, "body": body, "hit": hit}


## 穿過舊的長方形最長、卻碰不到身體的一條彈道：[經過的點, 方向, 在長方形裡的長度]。以前這樣射都算打中。
static func near_miss(enemy: Enemy) -> Array:
	var box := enemy.hurtbox.corners()
	for i in 4:
		box[i].y = minf(box[i].y, enemy.global_position.y)  # 地板底下打不到
	var center := (box[0] + box[2]) * 0.5
	var half := box[0].distance_to(box[2]) * 0.5
	var best := [center, Vector2.RIGHT, 0.0]
	for degrees in range(-80, 81, 10):
		var way := Vector2.RIGHT.rotated(deg_to_rad(degrees))
		for off in range(-int(half), int(half)):
			var at := center + way.orthogonal() * off
			var inside := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([at - way * half, at + way * half]), box)
			if inside.is_empty() or inside[0].size() < 2 or inside[0][0].distance_to(inside[0][1]) <= float(best[2]):
				continue
			if enemy.hurtbox.outline.enter(at - way * 70.0, way * 140.0, BULLET + 1.0) < 0.0:
				best = [at, way, inside[0][0].distance_to(inside[0][1])]
	return best


## 畫面上的身體（照圖的不透明度）。
static func drawn_mask(enemy: Enemy, area: Rect2) -> BitMap:
	var mask := BitMap.new()
	mask.create(Vector2i((area.size / CELL).ceil()))
	if enemy.hurtbox.outline == null:
		return mask
	for part in enemy.hurtbox.outline._parts:
		if part.node == null:  # 程式畫的部位與觸手沒有圖可以比，拿它自己的形狀當畫面
			if part.box == null or part.box.enabled:
				for shape in part.world():
					_fill(mask, area, shape)
		elif part.node.is_visible_in_tree():
			_draw(mask, area, part.node)
	return mask


static func _draw(mask: BitMap, area: Rect2, node: CanvasItem) -> void:
	var texture: Texture2D = node.get(&"texture")
	var image := _image(texture)
	if image == null:
		return
	var xf := node.get_global_transform()
	if node is Sprite2D:
		var inverse := xf.affine_inverse()
		var rect := (node as Sprite2D).get_rect()
		for cell in _cells(mask, area, xf * rect):
			var at := inverse * _center(area, cell) - rect.position
			_stamp(mask, cell, image, at)
		return
	var mesh := node as Polygon2D
	var drawn := RigPartMesh.drawn_points(mesh)
	for triangle: PackedInt32Array in mesh.polygons:
		var a := xf * drawn[triangle[0]]
		var b := xf * drawn[triangle[1]]
		var c := xf * drawn[triangle[2]]
		var whole := (b - a).cross(c - a)
		if is_zero_approx(whole):
			continue
		for cell in _cells(mask, area, Rect2(a, Vector2.ZERO).expand(b).expand(c)):
			var p := _center(area, cell)
			var wa := (b - p).cross(c - p) / whole
			var wb := (c - p).cross(a - p) / whole
			if wa >= 0.0 and wb >= 0.0 and wa + wb <= 1.0:
				_stamp(mask, cell, image, mesh.uv[triangle[0]] * wa + mesh.uv[triangle[1]] * wb + mesh.uv[triangle[2]] * (1.0 - wa - wb))


static func _stamp(mask: BitMap, cell: Vector2i, image: Image, at: Vector2) -> void:
	var pixel := Vector2i(at.floor())
	if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel) and image.get_pixelv(pixel).a >= 0.5:
		mask.set_bitv(cell, true)


static func _fill(mask: BitMap, area: Rect2, shape: PackedVector2Array) -> void:
	var rect := Rect2(shape[0], Vector2.ZERO)
	for point in shape:
		rect = rect.expand(point)
	for cell in _cells(mask, area, rect):
		if Geometry2D.is_point_in_polygon(_center(area, cell), shape):
			mask.set_bitv(cell, true)


static func _cells(mask: BitMap, area: Rect2, rect: Rect2) -> Array[Vector2i]:
	var from := Vector2i(((rect.position - area.position) / CELL).floor()).maxi(0)
	var to := Vector2i(((rect.end - area.position) / CELL).ceil()).min(mask.get_size() - Vector2i.ONE)
	var result: Array[Vector2i] = []
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			if not mask.get_bit(x, y):
				result.append(Vector2i(x, y))
	return result


static func _center(area: Rect2, cell: Vector2i) -> Vector2:
	return area.position + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


static func _image(texture: Texture2D) -> Image:
	var source := (texture as CanvasTexture).diffuse_texture if texture is CanvasTexture else texture
	if source == null:
		return null
	if not _images.has(source.resource_path):
		_images[source.resource_path] = Image.load_from_file(ProjectSettings.globalize_path(source.resource_path))
	return _images[source.resource_path]
