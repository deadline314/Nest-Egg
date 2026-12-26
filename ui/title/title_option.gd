class_name TitleOption
extends UiButton
## 主選單的一個選項（NE-674）：和手繪片名搭的粗字。沒有底色塊，選到時字變亮，底下掃過一筆手繪的線。

const FACE := preload("res://art/fonts/NestEggMenu-Black.ttf")
const IDLE := Color(0.56, 0.61, 0.605)
const CHOSEN := Color(0.96, 0.925, 0.8)
const STROKE_SECONDS := 0.2
const PAD := Vector2(3.0, 1.0)

var _stroke := 0.0
var _swipe: Tween
var _shape := PackedVector2Array()


func _init(design := 17) -> void:
	super()
	custom_minimum_size = Vector2.ZERO
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var face := FontVariation.new()
	face.base_font = FACE
	face.fallbacks = [UiStyle.strong_font()]
	add_theme_font_override(&"font", face)
	add_theme_font_size_override(&"font_size", design)
	for state: StringName in [&"font_color", &"font_disabled_color"]:
		add_theme_color_override(state, IDLE)
	for state: StringName in [&"font_focus_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		add_theme_color_override(state, CHOSEN)
	var blank := StyleBoxEmpty.new()
	blank.content_margin_left = PAD.x
	blank.content_margin_right = PAD.x + 6.0
	blank.content_margin_top = PAD.y
	blank.content_margin_bottom = PAD.y + 1.5
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		add_theme_stylebox_override(state, blank)
	focus_entered.connect(_swipe_to.bind(1.0))
	focus_exited.connect(_swipe_to.bind(0.0))
	resized.connect(_make_stroke)


func _swipe_to(to: float) -> void:
	if _swipe != null:
		_swipe.kill()
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		_set_stroke(to)
		return
	_swipe = create_tween()
	_swipe.tween_method(_set_stroke, _stroke, to, STROKE_SECONDS if to > 0.0 else STROKE_SECONDS * 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_stroke(at: float) -> void:
	_stroke = at
	queue_redraw()


## 一筆：起筆重、收筆尖，上下緣各自起伏。每個選項的筆跡不同，但同一個選項每次一樣。
func _make_stroke() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text)
	var top: Array[Vector2] = []
	var bottom: Array[Vector2] = []
	var from := PAD.x - 1.0
	var length := maxf(12.0, size.x - PAD.x - 3.0)
	var y := size.y - 1.6
	for i in 15:
		var u := i / 14.0
		var heavy := (0.95 - 0.7 * u) * smoothstep(-0.05, 0.06, u)
		var at := Vector2(from + length * u, y - 0.9 * sin(u * 2.6) + rng.randf_range(-0.12, 0.12))
		top.append(at - Vector2(0.0, heavy * rng.randf_range(0.55, 1.0)))
		bottom.append(at + Vector2(0.0, heavy * rng.randf_range(0.45, 0.9) + 0.06))
	bottom.reverse()
	_shape = PackedVector2Array(top + bottom)
	queue_redraw()


func _draw() -> void:
	if _stroke <= 0.01 or _shape.is_empty():
		return
	var points := _shape.duplicate()
	var from := points[0].x
	for i in points.size():
		points[i].x = from + (points[i].x - from) * _stroke
	var ink := Color(CHOSEN, 0.92 * minf(1.0, _stroke * 2.0))
	draw_colored_polygon(points, ink)
	points.append(points[0])
	draw_polyline(points, ink, 0.4, true)  # 邊緣柔一點，不是鋸齒
