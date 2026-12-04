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
## 會擺動的擺設（sway.gdshader：植物、衣繩、燈籠、纜線）：同樣的頂點位移，但正弦固定在 extreme（-1、0、1），
## 量擺到最左、最右時擋到誰（NE-552：取擺動的最大範圍）。
const ID_SWAY_SHADER := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform vec4 id_color;
uniform float cut = 0.5;
uniform float amplitude = 1.5;
uniform bool hang = false;
uniform float extreme = 0.0;
void vertex() {
	float height = clamp(hang ? UV.y : 1.0 - UV.y, 0.0, 1.0);
	float pixels_per_unit = max(length(MODEL_MATRIX[0].xy), 0.0001);
	VERTEX.x += amplitude * extreme / pixels_per_unit * height * height;
}
void fragment() {
	if (COLOR.a < cut) {
		discard;
	}
	COLOR = id_color;
}
"""
## 用同一條擺動算式的著色器（near_silhouette 是近前景）；新增會擺動的著色器要登記在這裡，LayerOrderSuite 會檢查。
const SWAY_SHADERS: PackedStringArray = ["sway.gdshader", "sway_emissive.gdshader", "sway_add.gdshader", "near_silhouette.gdshader"]
## 會動、但只量靜止樣子的著色器：位移發生在貼圖取樣，邊緣最多移動 1～2 個像素（LAYER_ORDER §4.6）。
const REST_SHADERS: PackedStringArray = ["breathe.gdshader", "part_sway.gdshader", "part_sway_emissive.gdshader", "part_sway_add.gdshader"]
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
## 物件的記號從 128 起，每 256 件換一個（藍＝128＋第幾頁、紅＝頁內編號），最多 16383 件：大關卡的擺設加實體超過 255 件。
const LAYER_MARK := 128
const LAYER_PAGES := 64

static var _shader: Shader
static var _sway_shader: Shader
static var _discard: ShaderMaterial

var _saved: Array[Array] = []
var _materials: Dictionary[int, ShaderMaterial] = {}
var _sway_materials: Dictionary[String, ShaderMaterial] = {}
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


## 這個節點實際用的擺動參數（含沿用父節點的材質）：Vector2(amplitude, hang)；不擺動回傳 Vector2(NAN, 0)。
static func sway_of(item: CanvasItem) -> Vector2:
	var node: Node = item
	while node is CanvasItem:
		var material := (node as CanvasItem).material
		if material is ShaderMaterial and (material as ShaderMaterial).shader != null:
			var path := (material as ShaderMaterial).shader.resource_path
			for name in SWAY_SHADERS:
				if path.ends_with("/" + name):
					var shader_material := material as ShaderMaterial
					var amplitude: Variant = shader_material.get_shader_parameter("amplitude")
					var hang: Variant = shader_material.get_shader_parameter("hang")
					var reach := float(amplitude) if amplitude != null else (0.0 if name == "near_silhouette.gdshader" else 1.5)  # 沒設時用著色器的預設
					return Vector2(reach if reach > 0.0 else NAN, 1.0 if hang == true else 0.0)
			return Vector2(NAN, 0.0)
		if material != null or not (node as CanvasItem).use_parent_material:
			return Vector2(NAN, 0.0)
		node = node.get_parent()
	return Vector2(NAN, 0.0)


## 場上有沒有會擺動的已登記節點（有的話要多畫擺到兩端的兩張）。
func has_sway() -> bool:
	return not _sway_materials.is_empty()


## 所有擺動材質擺到 extreme（-1 最左、0 靜止、1 最右）。
func set_extreme(value: float) -> void:
	for material: ShaderMaterial in _sway_materials.values():
		material.set_shader_parameter("extreme", value)


func _sway_material(r: int, g: int, b: int, sway: Vector2) -> ShaderMaterial:
	var key := "%d/%d/%d/%.3f/%d" % [r, g, b, sway.x, int(sway.y)]
	if not _sway_materials.has(key):
		if _sway_shader == null:
			_sway_shader = Shader.new()
			_sway_shader.code = ID_SWAY_SHADER
		# 不用 duplicate()：4.7.2 複製 ShaderMaterial 會把 id_color 清掉（連原本那份一起），擺動的東西就變成「沒有登記的畫面」。
		var material := ShaderMaterial.new()
		material.shader = _sway_shader
		material.set_shader_parameter("id_color", _id_color(r, g, b))
		material.set_shader_parameter("cut", CUT)
		material.set_shader_parameter("amplitude", sway.x)
		material.set_shader_parameter("hang", sway.y > 0.5)
		material.set_shader_parameter("extreme", 0.0)
		_sway_materials[key] = material
	return _sway_materials[key]


## HDR 2D 會把著色器輸出當成 sRGB 轉成線性存進畫面；先反轉一次，讀回的值才是 n/255。
static func _id_color(r: int, g: int, b: int) -> Color:
	var color := Color(minf(r + 0.25, 255.0) / 255.0, minf(g + 0.25, 255.0) / 255.0, minf(b + 0.25, 255.0) / 255.0, 1.0)  # +0.25：轉 8 位元時不論截斷或四捨五入都得到 n
	return color.linear_to_srgb() if ProjectSettings.get_setting("rendering/viewport/hdr_2d", false) else color


func _material(r: int, g: int, b: int) -> ShaderMaterial:
	var key := (r << 16) | (g << 8) | b
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = _id_shader()
		material.set_shader_parameter("id_color", _id_color(r, g, b))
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
	var script := item.get_script() as Script
	if script != null and String(script.get_global_name()) == "SteamWisp":
		return true  # 熱氣（BG-113）：半透明的氣，不擋人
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
			# 頭髮的骨頭（hair_1、hair_2）是凜垂在背後的馬尾，不是臉：被門簾、欄杆擋到髮尾不算擋到頭。
			if bone.contains("head") or bone.contains("neck") or bone.contains("face"):
				return REGION_HEAD
			return REGION_TORSO
		node = node.get_parent()
	return REGION_TORSO


## 這個藍色值是不是物件（不是角色、也不是沒登記的畫面）。
static func is_layer(mark: int) -> bool:
	return mark >= LAYER_MARK and mark < LAYER_MARK + LAYER_PAGES


## 第 index 件物件（從 0 起）在量測結果裡的鍵，與反過來從鍵取回是第幾件（不是物件回傳 -1）。
static func layer_key(index: int) -> int:
	var id := index + 1
	return ((LAYER_MARK + (id >> 8)) << 8) | (id & 255)


static func layer_index(key: int) -> int:
	return (((key >> 8) - LAYER_MARK) << 8 | (key & 255)) - 1 if key > 0 and is_layer(key >> 8) else -1


## 把 root 與底下所有 CanvasItem 畫成編號 id 的單色。actor＝true 時依骨頭分段；子節點自己帶 &"kind" 中繼資料的（另一個舞台圖層）不處理，由呼叫端另外登記。
## stops：另外登記的節點（關卡裡的擺設、角色），遇到就不往下處理。
func mark(root: CanvasItem, id: int, actor: bool, stops := {}) -> void:
	# 先記下每個節點原本的擺動參數（子節點可能沿用父節點的材質，父節點換掉之後就讀不到了）。
	var sways := {}
	if not actor:
		var scan: Array[Node] = [root]
		while not scan.is_empty():
			var node: Node = scan.pop_back()
			if node != root and (node.has_meta(&"kind") or stops.has(node)):
				continue
			if node is CanvasItem:
				var sway := sway_of(node as CanvasItem)
				if not is_nan(sway.x):
					sways[node] = sway
			scan.append_array(node.get_children())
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
			var sway: Vector2 = sways.get(node, Vector2(NAN, 0.0))
			item.use_parent_material = false
			if actor and node == root:
				item.material = _discard_material()  # 演員自己畫的接觸陰影不算身體
			elif not is_nan(sway.x):
				item.material = _sway_material(id & 255, 0, LAYER_MARK + (id >> 8), sway)
			else:
				item.material = _material(id, region_of(node, root), ACTOR_MARK) if actor else _material(id & 255, 0, LAYER_MARK + (id >> 8))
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
	for material: ShaderMaterial in _materials.values() + _sway_materials.values():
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
