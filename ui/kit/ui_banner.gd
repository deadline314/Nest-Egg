class_name UiBanner
extends PanelContainer
## 橫幅：從側邊滑入、停留、滑出。取得物品、檢查點、警告共用。
## 再次呼叫 show_text 會直接接手目前的橫幅，不會堆疊。

signal expired
## 還沒停留完就讓給更重要的字（voice 是這一則的種類）；要不要之後再出由 HUD 決定。
signal gave_way(text: String, voice: int)

enum Kind { INFO, ITEM, WARNING }

const SLIDE := 28.0

## >= 0 時，橫幅水平置中於這個 x 座標（HUD 把它設在畫面中央）。
var center_x := -1.0
## 設定右緣時優先使用右對齊，保留同列左側的說明。
var right_x := -1.0
var slide_distance := SLIDE

var _label: Label
var _tween: Tween
var _home_x: float = 0.0
var _travel := SLIDE
var _slide_offset := 0.0
var _text_template := ""
var _kind := Kind.INFO
## 停留結束前（滑入與停留）佔著發言；開始滑出就讓出來，等著的文字可以邊淡入邊接上。
var _speaking := false
## 這一則是公告還是區域挑戰（TextTraffic.Voice）。
var voice: int = TextTraffic.Voice.ANNOUNCE


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = UiKit.styled("", &"body", Palette.UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label.custom_minimum_size = Vector2(120, 0)
	add_child(_label)
	modulate.a = 0.0
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_process(false)
	PromptLayout.add_obstacle(self, prompt_obstacle_rect)
	InputBindings.bindings_changed.connect(_refresh_bound_text)


## Reserve the complete horizontal animation envelope, including its first fade-in frame.
func prompt_obstacle_rect() -> Rect2:
	var moving := _tween != null and _tween.is_valid() and _tween.is_running()
	if not is_visible_in_tree() or (modulate.a <= 0.01 and not moving):
		return Rect2()
	var rect := Rect2(Vector2.ZERO, size)
	if moving:
		rect.position.x = _home_x - _travel - position.x
		rect.size.x += _travel * 2.0
	return (get_viewport().get_canvas_transform().affine_inverse() * get_global_transform_with_canvas()) * rect


func show_text(text: String, kind: Kind = Kind.INFO, hold: float = 2.0, p_voice: int = TextTraffic.Voice.ANNOUNCE) -> void:
	UiCue.fire(&"ui_notify", self)
	var accent := _accent(kind)
	var box := UiTheme.surface(accent, UiTheme.PANEL_BODY, 4)
	box.margins(14, 4, 14, 4)
	add_theme_stylebox_override(&"panel", box)
	_text_template = text
	_kind = kind
	voice = p_voice
	_speaking = _announces()
	if _speaking:
		TextTraffic.claim(self, voice)
	set_process(_speaking)
	_label.text = _display_text()
	_label.add_theme_color_override(&"font_color", Palette.UI_TEXT if kind == Kind.INFO else accent)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not is_inside_tree():
		return
	_home_x = position.x
	_recenter()
	_travel = 0.0 if Settings.get_reduce_ui_motion() else slide_distance
	_set_slide_offset(-_travel)
	modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_method(_set_slide_offset, -_travel, 0.0, UiStyle.duration("enter")).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(self, "modulate:a", 1.0, UiStyle.duration("enter"))
	_tween.chain().tween_interval(hold)
	_tween.chain().tween_callback(_stop_speaking)
	_tween.chain().tween_method(_set_slide_offset, 0.0, _travel, UiStyle.duration("exit")).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "modulate:a", 0.0, UiStyle.duration("exit"))
	_tween.finished.connect(expired.emit)
	PromptLayout.invalidate()


## 公告與警告是在「講話」的文字（TextTraffic）：亮著的時候，世界裡等著講話的文字（例如戰鬥中不能交談的說明）先讓它。
## 取得物品的橫幅不是講話，不佔發言。
func _announces() -> bool:
	return _kind != Kind.ITEM


func _process(_delta: float) -> void:
	if _speaking and (_tween != null and _tween.is_valid() and _tween.is_running()):
		if not TextTraffic.claim(self, voice):
			_give_way()
	else:
		_stop_speaking()


## 更重要的字來了：原地淡掉。
func _give_way() -> void:
	_stop_speaking()
	_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, UiStyle.duration("exit"))
	_tween.finished.connect(expired.emit)
	gave_way.emit(_text_template, voice)


## 還在停留（還沒開始滑出）。
func is_speaking() -> bool:
	return _speaking


func shown_text() -> String:
	return _text_template


## 放在高度 y 時，連同左右滑動會用到的整塊畫面範圍。
func rect_at(y: float) -> Rect2:
	return Rect2(_home_x - _travel, y, size.x + _travel * 2.0, size.y)


func _stop_speaking() -> void:
	_speaking = false
	TextTraffic.release(self)
	set_process(false)


func _exit_tree() -> void:
	TextTraffic.release(self)


func _display_text() -> String:
	return InputBindings.format(_text_template) if _text_template.contains("{") else _text_template


func _refresh_bound_text() -> void:
	if not _text_template.contains("{") or _tween == null or not _tween.is_valid():
		return
	var text := _display_text()
	if _label.text == text:
		return
	_label.text = text
	_recenter()
	_set_slide_offset(_slide_offset)
	PromptLayout.invalidate()


func _recenter() -> void:
	reset_size()
	if right_x >= 0.0:
		_home_x = roundf(right_x - size.x)
	elif center_x >= 0.0:
		_home_x = roundf(center_x - size.x * 0.5)


func _set_slide_offset(offset: float) -> void:
	_slide_offset = offset
	position.x = _home_x + offset


## Compare the original message so a binding change cannot prevent withdrawal.
func dismiss_text(expected_text: String) -> bool:
	if expected_text.is_empty() or _text_template != expected_text:
		return false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	_text_template = ""
	_label.text = ""
	_set_slide_offset(0.0)
	modulate.a = 0.0
	_stop_speaking()
	PromptLayout.invalidate()
	return true


func is_showing() -> bool:
	return modulate.a > 0.01


## 色彩角色（UI_SYSTEM.md）：取得＝金（價值）、警告＝危險、其餘＝青（資訊）。
static func _accent(kind: Kind) -> Color:
	match kind:
		Kind.ITEM:
			return UiStyle.color(&"objective")
		Kind.WARNING:
			return UiStyle.color(&"danger")
	return UiStyle.color(&"accent")
