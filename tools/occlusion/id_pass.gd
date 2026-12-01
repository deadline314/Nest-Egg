extends RefCounted
## 遮擋檢查的識別色渲染（NE-550）：把要量的節點換成單色、不受光、不混色的材質，畫一格後讀回，
## 每個像素就知道「最上面是誰」。不透明度低於 CUT 的像素（玻璃淡色、反光）不算擋住；加亮混合的光暈、雨、塵粒不畫。
## 用法：mark(根節點, 編號, 是否為角色) 登記，hide_rest() 把沒登記的畫面藏起來，render() 讀回，restore() 還原。
## 角色的零件依骨頭分成頭、軀幹、腿、腳四段（REGION_*），寫在綠色色版；藍色色版 255＝角色、128＝物件。

const ID_SHADER := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform vec4 id_color;
uniform float cut = 0.5;
void fragment() {
	if (COLOR.a < cut) {
		discard;
	}
	COLOR = id_color;
}
"""
const DISCARD_SHADER := """
shader_type canvas_item;
render_mode unshaded;
void fragment() {
	discard;
}
"""
const CUT := 0.5
## 半透明檢查用的門檻：玻璃淡色、反光這類幾乎看不見的也算「罩住」。
const VEIL_CUT := 0.02
const REGION_HEAD := 1
const REGION_TORSO := 2
const REGION_LEGS := 3
const REGION_FEET := 4
const REGION_NAMES := ["", "head", "torso", "legs", "feet"]
const ACTOR_MARK := 255
const LAYER_MARK := 128

static var _shader: Shader
static var _discard: ShaderMaterial

var _saved: Array[Array] = []
var _materials: Dictionary[int, ShaderMaterial] = {}
var _layers: Array[CanvasLayer] = []


static func _id_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ID_SHADER
	return _shader


static func _discard_material() -> ShaderMaterial:
	if _discard == null:
		var shader := Shader.new()
		shader.code = DISCARD_SHADER
		_discard = ShaderMaterial.new()
		_discard.shader = shader
	return _discard


func _material(r: int, g: int, b: int) -> ShaderMaterial:
	var key := (r << 16) | (g << 8) | b
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = _id_shader()
		# HDR 2D 會把著色器輸出當成 sRGB 轉成線性存進畫面；先反轉一次，讀回的值才是 n/255。
		var color := Color(minf(r + 0.25, 255.0) / 255.0, minf(g + 0.25, 255.0) / 255.0, minf(b + 0.25, 255.0) / 255.0, 1.0)  # +0.25：轉 8 位元時不論截斷或四捨五入都得到 n
		if ProjectSettings.get_setting("rendering/viewport/hdr_2d", false):
			color = color.linear_to_srgb()
		material.set_shader_parameter("id_color", color)
		material.set_shader_parameter("cut", CUT)
		_materials[key] = material
	return _materials[key]


## 光暈、雨、塵粒這類加亮混合的東西不會擋住人，不畫。
static func is_light_only(item: CanvasItem) -> bool:
	var material := item.material
	if material is CanvasItemMaterial and (material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
		return true
	if material is ShaderMaterial and (material as ShaderMaterial).shader != null and (material as ShaderMaterial).shader.code.contains("blend_add"):
		return true
	return item is CPUParticles2D or item is GPUParticles2D or item is Light2D or item is CanvasModulate


func _save(item: CanvasItem) -> void:
	_saved.append([item, item.material, item.use_parent_material, item.visible])


## 角色零件屬於哪一段：往上找最近的骨頭，依骨頭名稱分段（找不到骨頭的掛件算軀幹）。
static func region_of(item: Node, root: Node) -> int:
	var node := item
	while node != null and node != root:
		if node is Bone2D:
			var bone := String(node.name).to_lower()
			if bone.contains("foot") or bone.contains("toe") or bone.contains("shoe"):
				return REGION_FEET
			if bone.contains("leg") or bone.contains("thigh") or bone.contains("calf") or bone.contains("knee") or bone.contains("shin"):
				return REGION_LEGS
			if bone.contains("head") or bone.contains("hair") or bone.contains("neck") or bone.contains("face"):
				return REGION_HEAD
			return REGION_TORSO
		node = node.get_parent()
	return REGION_TORSO


## 把 root 與底下所有 CanvasItem 畫成編號 id 的單色。actor＝true 時依骨頭分段；子節點自己帶 &"kind" 中繼資料的（另一個舞台圖層）不處理，由呼叫端另外登記。
## stops：另外登記的節點（關卡裡的擺設、角色），遇到就不往下處理。
func mark(root: CanvasItem, id: int, actor: bool, stops := {}) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node != root and (node.has_meta(&"kind") or stops.has(node)):
			continue
		var item := node as CanvasItem
		if item != null:
			_save(item)
			if is_light_only(item):
				item.visible = false
				continue
			item.use_parent_material = false
			if actor and node == root:
				item.material = _discard_material()  # 演員自己畫的接觸陰影不算身體
			else:
				item.material = _material(id, region_of(node, root) if actor else 0, ACTOR_MARK if actor else LAYER_MARK)
		stack.append_array(node.get_children())


## 藏起一個節點（UI、黑邊、沒登記的畫面）。
func hide(item: CanvasItem) -> void:
	if item != null and item.visible:
		_save(item)
		item.visible = false


## 藏起一整個畫布層（HUD、黑邊、其他 UI）。
func hide_layer(layer: CanvasLayer) -> void:
	if layer != null and layer.visible:
		_layers.append(layer)
		layer.visible = false


## 讓某個節點保持可見（solo pass 用：其他登記的節點先藏起來，再單獨顯示這一個）。
func set_visible(item: CanvasItem, value: bool) -> void:
	_save(item)
	item.visible = value


## 換所有識別色材質的不透明度門檻（CUT＝擋住，VEIL_CUT＝罩住）。
func set_cut(value: float) -> void:
	for material: ShaderMaterial in _materials.values():
		material.set_shader_parameter("cut", value)


func restore() -> void:
	for i in range(_saved.size() - 1, -1, -1):
		var entry: Array = _saved[i]
		var item := entry[0] as CanvasItem
		if is_instance_valid(item):
			item.material = entry[1]
			item.use_parent_material = entry[2]
			item.visible = entry[3]
	_saved.clear()
	for layer in _layers:
		if is_instance_valid(layer):
			layer.visible = true
	_layers.clear()


## 畫一格並讀回 RGBA8（識別色是 n/255 的整數，HDR 讀回轉 8 位元後不變）。
static func render(viewport: Viewport) -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	return image


## 一般畫面（給人看的證據圖）：HDR 讀回是線性色，轉成 sRGB。
static func frame(viewport: Viewport) -> Image:
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	if viewport.use_hdr_2d:
		image.linear_to_srgb()
	return image
