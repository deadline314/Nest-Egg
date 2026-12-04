extends Node
## 匯出凜站姿原位（bind pose）時，頭、軀幹、骨盆等零件「貼圖像素 → 世界座標」的轉換與頸、腰關節位置（NE-222 補底層用）。
##   godot --headless --path . res://art_src/characters/rin_neck_waist_underlap/export_rest.tscn -- --out=<json>
const PARTS := ["head", "armor_torso", "torso_dmg", "armor_pelvis", "pelvis_dmg", "armor_jacket", "armor_jacket_far"]

func _ready() -> void:
	var out := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var rig := CharacterRig.new()
	add_child(rig)
	rig.setup("rin", "")
	var result := {"joints": {}, "parts": {}}
	for bone: StringName in [&"neck", &"head", &"chest", &"hip"]:
		var p := rig.bone(bone).global_position
		result["joints"][str(bone)] = [p.x, p.y]
	for part in rig._parts:
		if not str(part.name) in PARTS:
			continue
		var entry := {"class": part.get_class(), "visible": part.visible, "z": part.z_index}
		if part is Polygon2D:
			var poly := part as Polygon2D
			var xf := poly.get_global_transform()
			var world := []
			for v in poly.polygon:
				var w := xf * (v + poly.offset)
				world.append([w.x, w.y])
			var uv := []
			for v in poly.uv:
				uv.append([v.x, v.y])
			entry["world"] = world
			entry["uv"] = uv
		elif part is Sprite2D:
			var s := part as Sprite2D
			var size := s.texture.get_size()
			var origin := s.offset - (size * 0.5 if s.centered else Vector2.ZERO)
			var m := s.get_global_transform() * Transform2D(0.0, origin)
			entry["m"] = [m.x.x, m.x.y, m.y.x, m.y.y, m.origin.x, m.origin.y]
			entry["size"] = [size.x, size.y]
		result["parts"][str(part.name)] = entry
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(result))
	f.close()
	get_tree().quit()
