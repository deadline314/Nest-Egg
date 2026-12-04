extends Node
## 開發用的深度疊圖（NE-553）：在除錯版按 F7 開關（DevMenu 依 tools/dev_tools.json 的 overlays 載入；
## 匯出版沒有 tools/，按了沒反應）。每個東西依它畫在角色的哪一側上色：藍＝整個在角色後面，
## 黃＝和角色同一條走線（過場的 actor_slot 家具），綠＝角色，洋紅＝整個在角色前面。
## 過場另外畫出舞台宣告的不能停留區間（紅）與家具基準線（黃線）。
## 上色是暫時換掉材質（遊戲的光照每格會改 modulate，換材質才蓋得住），關掉時逐一還原。
## 上線前屏蔽清單：design/06-roadmap/RELEASE_GATING.md。

const BEHIND := Color(0.35, 0.6, 1.0)
const WALK := Color(1.0, 0.85, 0.2)
const ACTOR := Color(0.35, 1.0, 0.45)
const FRONT := Color(1.0, 0.25, 0.8)
const BLOCKED := Color(1.0, 0.1, 0.1, 0.55)
const IdPass := preload("res://tools/occlusion/id_pass.gd")
const LevelSweep := preload("res://tools/occlusion/level_sweep.gd")
const TINT_SHADER := """
shader_type canvas_item;
uniform vec4 tint : source_color;
void fragment() {
	COLOR.rgb = mix(COLOR.rgb, tint.rgb, 0.55);
}
"""

var _saved: Array[Array] = []
var _materials := {}
var _marks: Array[Node] = []
var _painted := {}


func _ready() -> void:
	_tint()
	var layer := CanvasLayer.new()
	layer.layer = 119
	add_child(layer)
	var label := Label.new()
	label.position = Vector2(12, 8)
	label.text = "深度檢視（F7 關）　藍：後面　黃：同一條走線　綠：角色　洋紅：前面　紅：不能停留"
	label.add_theme_font_size_override(&"font_size", 13)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 4)
	layer.add_child(label)


func _exit_tree() -> void:
	for i in range(_saved.size() - 1, -1, -1):
		var entry: Array = _saved[i]
		if is_instance_valid(entry[0]):
			(entry[0] as CanvasItem).material = entry[1]
			(entry[0] as CanvasItem).use_parent_material = entry[2]
	_saved.clear()
	for mark in _marks:
		if is_instance_valid(mark):
			mark.free()
	_marks.clear()


func _material(color: Color) -> ShaderMaterial:
	if not _materials.has(color):
		var shader := Shader.new()
		shader.code = TINT_SHADER
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("tint", color)
		_materials[color] = material
	return _materials[color]


## 光暈、光、粒子、雨、霧這類不擋人的東西不上色（換掉材質會讓加亮混合變成一大片實色）。
static func _skip(node: Node) -> bool:
	if not node is CanvasItem or node is Control:
		return true
	var script := node.get_script() as Script
	return IdPass.is_light_only(node as CanvasItem) or (script != null and LevelSweep.IGNORED_CLASSES.has(String(script.get_global_name())))


func _paint(item: CanvasItem, color: Color) -> void:
	for node: Node in [item] + item.find_children("*", "", true, false):
		if not _skip(node) and not _painted.has(node):
			_painted[node] = true
			_saved.append([node, (node as CanvasItem).material, (node as CanvasItem).use_parent_material])
			(node as CanvasItem).use_parent_material = false
			(node as CanvasItem).material = _material(color)


func _tint() -> void:
	var everything := get_tree().root.find_children("*", "", true, false)
	# 過場：舞台圖層依 depth／actor_slot，演員一律綠。
	for player: Node in everything.filter(func(n: Node) -> bool: return n is CutscenePlayer):
		var stage: Node = player.get("_stage")
		if stage == null or not is_instance_valid(stage):
			continue
		for node: Node in stage.find_children("*", "", true, false):
			if not node.has_meta(&"kind") or not node is CanvasItem:
				continue
			if node.has_meta(&"actor_slot"):
				_paint(node as CanvasItem, WALK)
			elif str(node.get_meta(&"depth", "back")) == "front":
				_paint(node as CanvasItem, FRONT)
			else:
				_paint(node as CanvasItem, BEHIND)
		for actor: Node in stage.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is CutsceneActor):
			_paint(actor as CanvasItem, ACTOR)
		var mark := _StageMarks.new()
		mark.definition = StageLibrary.definition(stage.get("stage_id"))
		stage.add_child(mark)
		_marks.append(mark)
	# 關卡：世界底下每一個東西依實際畫的 z 範圍分；角色一律綠。
	for level: Node in everything.filter(func(n: Node) -> bool: return n is Level):
		var world: Node = level.get("_world")
		if world == null:
			continue
		# 先角色、再一件一件的擺設與實體，最後才是其餘的容器：先塗容器的話，裡面的主角會跟著變成容器的顏色。
		var everyone := world.find_children("*", "", true, false)
		for node: Node in everyone:
			if node is CanvasItem and WorldLayers.is_character(node as CanvasItem):
				_paint(node as CanvasItem, ACTOR)
		var entities: Node = level.get("_entities")
		var pieces: Array[Node] = everyone.filter(func(n: Node) -> bool: return n is PropNode)
		pieces.append_array(entities.get_children() if entities != null else [])
		pieces.append_array(world.get_children().filter(func(n: Node) -> bool: return n != entities))
		for node: Node in pieces:
			if not node is CanvasItem or _painted.has(node):
				continue
			var item := node as CanvasItem
			var span := WorldLayers.drawn_z_range(item)
			if span.x > span.y:
				continue
			if span.x > WorldLayers.CHARACTERS_TOP:
				_paint(item, FRONT)
			elif span.y < WorldLayers.CHARACTER_MIN_Z:
				_paint(item, BEHIND)
			else:
				_paint(item, WALK)
		# 世界以外的背景（遠景、視差層）一律在角色後面；介面（Control、HUD）不上色。
		var hud: Node = level.get("hud")
		for node: Node in level.find_children("*", "", true, false):
			if _skip(node) or _painted.has(node) or world.is_ancestor_of(node) or node == world:
				continue
			if hud != null and (hud == node or hud.is_ancestor_of(node)):
				continue
			_saved.append([node, (node as CanvasItem).material, (node as CanvasItem).use_parent_material])
			_painted[node] = true
			(node as CanvasItem).use_parent_material = false
			(node as CanvasItem).material = _material(BEHIND)


## 畫在舞台裡（和演員同一個畫布、舞台座標）：不能停留的區間與家具基準線。
class _StageMarks:
	extends Node2D
	var definition: Dictionary

	func _ready() -> void:
		z_as_relative = false
		z_index = RenderingServer.CANVAS_ITEM_Z_MAX - 1

	func _draw() -> void:
		var floor_default := float(definition.get("floor", 300.0))
		for entry: Variant in definition.get("blocked", []):
			if entry is Dictionary and entry.get("x") is Array and (entry["x"] as Array).size() == 2:
				var x0 := float(entry["x"][0])
				var x1 := float(entry["x"][1])
				var floor_y := float(entry.get("floor", floor_default))
				draw_rect(Rect2(x0, floor_y - 240.0, x1 - x0, 242.0), BLOCKED)
				draw_rect(Rect2(x0, floor_y - 240.0, x1 - x0, 242.0), Color(1.0, 0.1, 0.1), false, 1.0)
		for entry: Variant in definition.get("furniture", []):
			if entry is Dictionary:
				var r := StageLayers.rect_of(entry.get("rect"))
				draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), WALK, 2.0)
