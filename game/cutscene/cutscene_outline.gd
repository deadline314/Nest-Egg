class_name CutsceneOutline
extends RefCounted
## 演員畫出來的輪廓（NE-501）：每一片可見零件貼圖的不透明邊緣，照零件實際的變形（網格零件照網格、貼圖零件照骨頭）換到舞台座標。
## 量「躺在床墊上有沒有浮起來」「跪著膝蓋與靴子有沒有著地」用的是這個，不是骨頭或接點的位置。

## 貼圖路徑 → 不透明區域外框上的點（每 1 像素一點）。
static var _edge_cache: Dictionary = {}


## 每一欄（舞台 x 取整）輪廓最低點的 y：{x: y}。skip(零件名) 回傳 true 的零件不算（例如手臂）。
## per_part 有給的話，另外收每一片零件自己的最低點 {零件名: y}。
static func lowest_by_column(actor: CutsceneActor, holder: Node2D, skip: Callable = Callable(), per_part: Dictionary = {}) -> Dictionary:
	var columns := {}
	if actor == null or actor.rig == null:
		return columns
	var parts: Variant = actor.rig.get("_parts")
	for node: Variant in parts if parts is Array else []:
		if not (node is CanvasItem and (node as CanvasItem).is_visible_in_tree()):
			continue
		var part_name := String((node as Node).name)
		if skip.is_valid() and bool(skip.call(part_name)):
			continue
		for src in edge_pixels((node as Node).get("texture")):
			var point := Vector2.INF
			if node is RigPartMesh:
				point = StagePropBinding.mesh_part(node as RigPartMesh, src).stage_point(holder)
			elif node is Sprite2D:
				var local := CharacterRig.part_source_point(node as Sprite2D, src)
				if local.is_finite():
					point = holder.to_local((node as Sprite2D).to_global(local))
			if not point.is_finite():
				continue
			var column := int(floor(point.x))
			columns[column] = maxf(float(columns.get(column, -INF)), point.y)
			per_part[part_name] = maxf(float(per_part.get(part_name, -INF)), point.y)
	return columns


## 身體（手臂、袖子、手、發光層以外）的零件：躺著時貼床墊的是背、臀、腿。
static func is_limb_or_glow(part_name: String) -> bool:
	return part_name.begins_with("arm_") or part_name.contains("sleeve") or part_name.contains("hand") or part_name.contains("glow")


static func edge_pixels(texture: Variant) -> PackedVector2Array:
	var tex: Texture2D = texture as Texture2D
	if tex is CanvasTexture:
		tex = (tex as CanvasTexture).diffuse_texture
	if tex == null:
		return PackedVector2Array()
	var key := tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_rid().get_id())
	if _edge_cache.has(key):
		return _edge_cache[key]
	var edge := PackedVector2Array()
	var image := tex.get_image()
	if image != null:
		if image.is_compressed():
			image.decompress()
		# 不透明區域的外框（引擎內建，快）；沿每一條邊每 1 像素取一點，欄位才不會漏
		var bits := BitMap.new()
		bits.create_from_image_alpha(image, 0.5)
		for polygon: PackedVector2Array in bits.opaque_to_polygons(Rect2i(Vector2i.ZERO, image.get_size()), 0.5):
			for i in polygon.size():
				var from := polygon[i]
				var to := polygon[(i + 1) % polygon.size()]
				var steps := maxi(1, int(ceil(from.distance_to(to))))
				for k in steps:
					edge.append(from.lerp(to, float(k) / steps))
	_edge_cache[key] = edge
	return edge
