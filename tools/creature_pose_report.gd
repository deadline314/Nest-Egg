extends Node
## 開發工具：零件式生物（PartCreature）每個狀態的腳掌離地量測（NE-483）。
## 用法：godot --headless --path . res://tools/creature_pose_report.tscn -- --creature=watchdog [--states=idle,dazed]
## 每個狀態從 idle 開始跑 2 秒穩定，再取 1 秒：印出四個腳掌最低的不透明像素離地多少（正的是離地、負的是陷進地面），
## 以及最低那隻腳掌的範圍。地面是生物原點（敵人腳底）那一條線。靜止站著的姿勢四掌都應在 ±1.5 像素內。

const SETTLE_FRAMES := 120
const SAMPLE_FRAMES := 60
const STEP := 1.0 / 60.0

var _creature_id := "watchdog"
var _states: Array[String] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--creature="):
			_creature_id = arg.trim_prefix("--creature=")
		elif arg.begins_with("--states="):
			_states.assign(arg.trim_prefix("--states=").split(",", false))
	var definition := RigLibrary.load_json(PartCreature.PATH % _creature_id)
	if _states.is_empty():
		_states.assign((definition.get("states", {}) as Dictionary).keys())
	for state in _states:
		print(report(self, _creature_id, StringName(state)))
	get_tree().quit()


## 一個狀態的量測：{state, paws: {名稱: [最低, 最高]}, lowest: [最低, 最高]}（離地像素，正＝離地）。
static func measure(host: Node, creature_id: String, state: StringName) -> Dictionary:
	var creature := PartCreature.new()
	host.add_child(creature)
	if not creature.setup(creature_id):
		creature.free()
		return {}
	var paws := _paw_edges(creature)
	for i in SETTLE_FRAMES:
		creature.animate(STEP, &"idle" if i < 30 else state)
	var ranges: Dictionary = {}
	var lowest := Vector2(INF, -INF)
	for i in SAMPLE_FRAMES:
		creature.animate(STEP, state)
		var frame_low := INF
		for sprite: Sprite2D in paws:
			var lift := _lift(creature, sprite, paws[sprite])
			var range: Vector2 = ranges.get(sprite.get_parent().name, Vector2(INF, -INF))
			ranges[sprite.get_parent().name] = Vector2(minf(range.x, lift), maxf(range.y, lift))
			frame_low = minf(frame_low, lift)
		lowest = Vector2(minf(lowest.x, frame_low), maxf(lowest.y, frame_low))
	creature.free()
	return {"state": state, "paws": ranges, "lowest": lowest}


static func report(host: Node, creature_id: String, state: StringName) -> String:
	var result := measure(host, creature_id, state)
	if result.is_empty():
		return "%s: 無法建立 %s" % [state, creature_id]
	var parts := PackedStringArray()
	for name: String in result["paws"]:
		var range: Vector2 = result["paws"][name]
		parts.append("%s %.1f～%.1f" % [name, range.x, range.y])
	var lowest: Vector2 = result["lowest"]
	return "%-14s 最低腳掌 %.1f～%.1f  |  %s" % [state, lowest.x, lowest.y, "、".join(parts)]


## 每個腳掌零件的底緣（每一欄最低的不透明像素，貼圖座標）；suffix 換成空字串就量全部零件。
static func _paw_edges(creature: PartCreature, suffix := "paw") -> Dictionary:
	var edges: Dictionary = {}
	for name in creature.part_names():
		if not name.ends_with(suffix):
			continue
		var joint := creature.joint_of(name)
		var sprite := joint.get_child(0) as Sprite2D if joint != null and joint.get_child_count() > 0 else null
		if sprite == null or sprite.texture == null:
			continue
		var texture := sprite.texture
		if texture is CanvasTexture:
			texture = (texture as CanvasTexture).diffuse_texture
		var image := texture.get_image() if texture != null else null
		if image == null:
			continue
		if image.is_compressed():
			image.decompress()
		var points := PackedVector2Array()
		var wide := image.get_width() / sprite.hframes  # 翻身圖一列有好幾格，只看現在這一格
		for x in wide:
			for y in range(image.get_height() - 1, -1, -1):
				if image.get_pixel(x + wide * sprite.frame, y).a > 0.5:
					points.append(Vector2(x + 0.5, y + 1.0))
					break
		edges[sprite] = points
	return edges


## 腳掌最低點離地多高（生物本地座標，原點是腳底；正＝離地）。
static func _lift(creature: PartCreature, sprite: Sprite2D, points: PackedVector2Array) -> float:
	var to_creature := creature.global_transform.affine_inverse() * sprite.global_transform
	var bottom := -INF
	for point in points:
		bottom = maxf(bottom, (to_creature * (point + sprite.offset)).y)
	return -bottom


## 整隻現在最低的地方離地多高（正＝離地）：躺著、翻身的時候用。
static func lowest_now(creature: PartCreature) -> float:
	var edges := _paw_edges(creature, "")
	var low := INF
	for sprite: Sprite2D in edges:
		if sprite.is_visible_in_tree():
			low = minf(low, _lift(creature, sprite, edges[sprite]))
	return low
