class_name TitleLettering
extends Control
## 主選單的片名（NE-674）：噴在模板上的字，中日英共用。進場由上往下被天光照亮。

const WORDS := "res://art/title/name.png"  ## 跟開場動畫同一份
const REVEAL := preload("res://ui/title/title_reveal.gdshader")
const REVEAL_SECONDS := 1.2
const WIDTH := 200.0

var _material := ShaderMaterial.new()
var _words := TextureRect.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not ResourceLoader.exists(WORDS):
		push_error("[TitleLettering] 找不到片名的圖 %s，改用文字" % WORDS)
		add_child(UiKit.label("NEST EGG", 40))
		return
	_words.texture = load(WORDS)
	var ratio := _words.texture.get_size()
	size = Vector2(WIDTH, WIDTH * ratio.y / ratio.x)
	custom_minimum_size = size
	_words.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_words.set_anchors_preset(Control.PRESET_FULL_RECT)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_words)
	_material.shader = REVEAL
	_words.material = _material
	_material.set_shader_parameter(&"shown", 1.0)
	if Settings.get_reduce_ui_motion():
		return
	_material.set_shader_parameter(&"shown", 0.0)
	var light := create_tween()
	light.tween_interval(0.5)
	light.tween_method(func(at: float) -> void: _material.set_shader_parameter(&"shown", at), 0.0, 1.0, REVEAL_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 天光變暗時字也跟著暗一點，和景在同一個光裡。
func follow(day: float) -> void:
	_words.modulate = Color(0.62, 0.7, 0.73).lerp(Color.WHITE, clampf(day * 1.05, 0.0, 1.0))

