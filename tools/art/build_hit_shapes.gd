extends Node
## 把每種敵人身上每一片圖的外形寫進 art/rigs/hit_shapes.json，子彈與刀用它判斷有沒有真的碰到身體（NE-599）。
## 遊戲裡讀貼圖像素太慢，所以先算好：一片圖拆成幾個凸多邊形，座標是貼圖像素。
## 重切敵人的零件圖或新增敵人之後重跑一次：
##
##     godot --headless --path . res://tools/art/build_hit_shapes.tscn

const OUT := BodyOutline.SHAPES
const SOLID := 0.5  # 不透明度到這裡才算身體，邊緣的柔邊不算
const LOOSE := 0.4  # 外形最多偏離圖案幾個世界像素
const SPECK := 0.8  # 不到這麼多平方世界像素的碎片不算
const HOLLOW := 0.05  # 凸包比圖案多出這個比例以內，直接用凸包（形狀少，算得快）


func _ready() -> void:
	var lines := PackedStringArray()
	var count := 0
	var wanted := textures()
	var paths := wanted.keys()
	paths.sort()
	for path: String in paths:
		var shapes := _shapes(path, float(wanted[path]))
		if shapes.is_empty():
			push_error("[HitShapes] %s 讀不到或整張透明，這一片沒有外形" % path)
			continue
		count += shapes.size()
		var size := Image.load_from_file(ProjectSettings.globalize_path(path)).get_size()
		lines.append("\t%s: {\"size\": [%d, %d], \"shapes\": %s}" % [JSON.stringify(path.trim_prefix("res://")), size.x, size.y, JSON.stringify(shapes)])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string("{\n\t\"description\": \"敵人每一片圖的外形（貼圖像素，凸多邊形），受擊判定用。由 tools/art/build_hit_shapes.gd 產生，不要手改。\",\n%s\n}\n" % ",\n".join(lines))
	print("HIT_SHAPES textures=%d shapes=%d" % [lines.size(), count])
	get_tree().quit()


## 所有敵人用到的零件圖 → 一個貼圖像素是幾個世界像素。
static func textures() -> Dictionary:
	var result := {}
	for file in DirAccess.get_files_at("res://data/enemies"):
		var enemy := load("res://data/enemies/" + file) as EnemyData
		if enemy == null:
			continue
		if not enemy.rig_skin.is_empty():
			var skin := RigLibrary.character(enemy.rig_skin)
			var art: Dictionary = skin.get("textures", {})
			for part: Dictionary in skin.get("parts", []) + (skin.get("broken", {}) as Dictionary).values():
				for key: String in ["texture", "grip_texture", "stump"]:
					var entry: Dictionary = art.get(str(part.get(key, "")), {})
					if not entry.is_empty():
						result[RigLibrary.character_dir(enemy.rig_skin).path_join(str(entry["file"]))] = float(entry.get("texture_scale", skin.get("texture_scale", 0.25)))
		if not enemy.creature_skin.is_empty():
			var creature := RigLibrary.load_json(PartCreature.PATH % enemy.creature_skin)
			var scale := float(creature.get("texture_scale", PartCreature.DEFAULT_TEXTURE_SCALE))
			for part: Dictionary in creature.get("parts", []):
				result[str(creature.get("dir", "res://art/creatures/%s/" % enemy.creature_skin)).path_join(str(part.get("file", "")))] = scale
			for key: String in ["body", "head"]:
				var path := str((creature.get(key, {}) as Dictionary).get("texture", ""))
				if not path.is_empty():
					result[path] = scale
	return result


static func _shapes(path: String, scale: float) -> Array:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		return []
	var mask := BitMap.new()
	mask.create_from_image_alpha(image, SOLID)
	var shapes := []
	for outline in mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, mask.get_size()), LOOSE / scale):
		var area := _area(outline)
		if area * scale * scale < SPECK:
			continue
		var hull := Geometry2D.convex_hull(outline)
		hull.resize(hull.size() - 1)
		var pieces: Array[PackedVector2Array] = [hull]
		if _area(hull) > area * (1.0 + HOLLOW):
			pieces = Geometry2D.decompose_polygon_in_convex(outline)
		for piece in pieces:
			if _area(piece) * scale * scale < SPECK * 0.25:
				continue
			var flat := []
			for point in piece:
				flat.append_array([roundi(point.x), roundi(point.y)])
			shapes.append(flat)
	return shapes


static func _area(points: PackedVector2Array) -> float:
	var sum := 0.0
	for i in points.size():
		sum += points[i - 1].cross(points[i])
	return absf(sum) * 0.5
