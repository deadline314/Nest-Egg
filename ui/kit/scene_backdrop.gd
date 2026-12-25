class_name SceneBackdrop
extends ColorRect
## 選單的底（NE-592）：把暫停當下的遊戲畫面模糊、去飽和並壓暗，加上舊螢幕的掃描線。沒有格線也沒有邊框。
## 開著的時候 HUD 收起來，後面只剩場景。
## 模糊由 GPU 取畫面的縮圖層，不配置圖片。沒有畫面可讀（無頭測試）時就是深色底。

const GROUP := &"scene_backdrop"

static var _shared: ShaderMaterial


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = UiStyle.color(&"panel").darkened(0.5)
	material = UiFx.backdrop(true) if UiFx.on() else _backdrop_material()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_to_group(GROUP)
	visibility_changed.connect(_yield_hud)
	_yield_hud()


func _exit_tree() -> void:
	remove_from_group(GROUP)
	_yield_hud()


func _yield_hud() -> void:
	get_tree().set_group(Hud.GROUP, &"visible", not is_open(get_tree()))


## 現在有沒有用它當底的選單開著。
static func is_open(tree: SceneTree) -> bool:
	for page: Node in tree.get_nodes_in_group(GROUP):
		if (page as CanvasItem).is_visible_in_tree():
			return true
	return false


static func forget() -> void:
	_shared = null


static func _backdrop_material() -> ShaderMaterial:
	if _shared != null:
		return _shared
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float blur_lod = 2.0;
uniform float dim = 0.92;
uniform float line_dark = 0.16;

// 縮圖層再取一圈鄰近樣本平均，避免單取高層縮圖出現方塊狀色斑。
vec3 soft(vec2 uv, vec2 texel) {
	vec3 sum = vec3(0.0);
	float weight = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			float w = exp(-float(x * x + y * y) / 4.0);
			sum += min(textureLod(screen_tex, uv + vec2(float(x), float(y)) * texel, blur_lod).rgb, vec3(1.2)) * w;
			weight += w;
		}
	}
	return sum / weight;
}

void fragment() {
	vec3 scene = soft(SCREEN_UV, SCREEN_PIXEL_SIZE * 6.0);
	scene = mix(vec3(dot(scene, vec3(0.299, 0.587, 0.114))), scene, 0.35);
	float period = max(2.0, floor(1.0 / SCREEN_PIXEL_SIZE.y / 270.0));
	float line = step(period * 0.5, mod(FRAGCOORD.y, period));
	COLOR.rgb = mix(scene, COLOR.rgb, dim) * (1.0 - line_dark * line);
}
"""
	_shared = ShaderMaterial.new()
	_shared.shader = shader
	_shared.set_shader_parameter(&"dim", UiStyle.value("shade", "menu"))
	_shared.set_shader_parameter(&"line_dark", UiStyle.value("scan", "dark"))
	return _shared
