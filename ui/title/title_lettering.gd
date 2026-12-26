class_name TitleLettering
extends Control
## 主選單的片名（NE-674）：手繪的字，中日英共用。進場先看到那扇小窗，再由上往下被天光照亮；窗偶爾閃一下。

const WORDS := "res://art/title/name.png"  ## 跟開場動畫同一份
const WINDOW := "res://art/title/name_window.png"
const REVEAL := preload("res://ui/title/title_reveal.gdshader")
const REVEAL_SECONDS := 1.2
const WIDTH := 200.0

var _material := ShaderMaterial.new()
var _window := TextureRect.new()
var _words := TextureRect.new()
var _blink := 7.0
## 閃的時候一亮一暗的時間點（秒）；大於這裡的就是亮著。
const BLINK := [0.07, 0.13, 0.19, 0.42]
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not ResourceLoader.exists(WORDS) or not ResourceLoader.exists(WINDOW):
		push_error("[TitleLettering] 找不到片名的圖 %s，改用文字" % WORDS)
		add_child(UiKit.label("NEST EGG", 40))
		set_process(false)
		return
	_words.texture = load(WORDS)
	_window.texture = load(WINDOW)
	var ratio := _words.texture.get_size()
	size = Vector2(WIDTH, WIDTH * ratio.y / ratio.x)
	custom_minimum_size = size
	for picture: TextureRect in [_words, _window]:
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(picture)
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


func _process(delta: float) -> void:
	if Settings.get_reduce_ui_motion():
		_window.modulate.a = 1.0
		return
	_blink -= delta
	if _blink <= 0.0:
		_blink = randf_range(8.0, 21.0)
		_time = 0.0
	_time += delta
	_window.modulate.a = 1.0 if _time < BLINK[0] or (_time > BLINK[1] and _time < BLINK[2]) or _time > BLINK[3] else 0.12
