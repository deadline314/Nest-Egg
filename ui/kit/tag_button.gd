class_name TagButton
extends UiButton
## 選單的主要項目（NE-512，UI_SYSTEM.md）：沒選到時不畫外框，只有左緣一條色條與往右淡出的暗底；選到（焦點或滑鼠）時色塊由左往右鋪滿、字反白。
## style 只決定色彩角色：ticket＝主要動作（重點色、字大一級由呼叫端給）、seal＝離開與危險（危險色）、其他＝一般項目。
## 不傾斜、不晃、不呼吸（2026-12-17 樣張定案：動態克制，淡入淡出為主）；tilt_degrees、swing() 保留介面但不再有作用。
## 開啟畫面時由呼叫端 intro() 依序淡入並往右滑一小段；所有動畫 300 毫秒內完成、不擋輸入，連續操作以最後一次為準；
## 「減少動態」時直接到位。點擊範圍跟著畫面上的斜切外形。靜止時不重畫。

const PRESS_DOWN := 0.06
const PRESS_UP := 0.1
const INTRO_SLIDE := 10.0
const SWING_TIME := 0.28
const SWING_DEGREES := 0.0
const BREATH_PERIOD := 2.8
const BREATH_SCALE := 0.0
## 選到時放大多少（新語言不放大）、文字往前多少（像素）。
const ACTIVE_SCALE := 0.0
const ACTIVE_SHIFT := 6.0
## 連字一起斜的選項（主選單）選到時放大多少。
const ACTIVE_GROW := 0.0
const PRESS_SCALE := 0.02
const TEXT_MARGIN := 18.0
const NOTCH := 7.0
const HOLE_INSET := 7.0
## 當票紙與印在上面的字（深藍灰配米白，對比遠高於最低標準）。
const PAPER := Color("e9e2ce")
const INK := Color("17202b")
const SEAL := Color("b51f62")
## 選到時亮一點，但白字對比仍在 4.5 以上（純洋紅只有約 3.4）。
const SEAL_ACTIVE := Color("c7246c")
const STUB := 22.0
## 錯位外文字壓在當票底下的寬度（像素）。
const GHOST_TUCK := 14.0

## 舊拼貼版面的傾斜；新語言不傾斜，保留欄位讓舊的呼叫端不用改。
var tilt_degrees := 0.0
var accent := Palette.CYAN
## 沒選到時的字色（透明＝一般的淺色字）；選到時一律是色塊上的深色字。例如背包分頁平常是灰字、有新東西是洋紅字。
var idle_text_color := Color.TRANSPARENT:
	set(value):
		idle_text_color = value
		_apply_text_color()
## 外形：tag、ticket、folder、sticker、seal。
var style: StringName = &"tag":
	set(value):
		style = value
		_apply_style()
## 整個按鈕連字一起斜（主選單）；false 時只有外框斜（分頁）。
var tilt_text := false:
	set(value):
		tilt_text = value
		_apply_pose()
## 後面錯位的大外文字（主要動作用，例如 DEPLOY）。
var ghost_text := ""
## 吊牌從多高的橫桿垂下來（本地座標的 y，負值在按鈕上方）；NAN 代表沒有橫桿。
var rod_y := NAN
## 吊牌往下多垂幾像素（繩長不同）：外形與文字一起往下，按鈕的高度要多留這麼多。
var hang_drop := 0.0:
	set(value):
		hang_drop = value
		_margin.content_margin_top = 5.0 + value
		_redraw()
## 文字左右的留白（左邊要讓出打孔）；分頁這種窄的吊牌用小一點的值。
var text_margin := TEXT_MARGIN:
	set(value):
		text_margin = value
		_margin.content_margin_left = text_margin + ACTIVE_SHIFT * _active
var text_margin_right := 10.0:
	set(value):
		text_margin_right = value
		_margin.content_margin_right = value
## 不靠焦點也維持轉正（例如目前所在的分頁吊牌）。
var pinned := false:
	set(value):
		if value != pinned:
			pinned = value
			_refresh_active()

## 分頁用：沒選到時只有字，不畫底與色條（一排分頁各自加框會變成一排盒子）。
var text_only := false

var _active := 0.0
var _press := 0.0
var _breath := 0.0
var _intro := 1.0
var _swing := 0.0
var _frame: _Frame
var _margin := StyleBoxEmpty.new()
var _active_tween: Tween
var _press_tween: Tween
var _breath_tween: Tween
var _intro_tween: Tween
var _swing_tween: Tween


func _init() -> void:
	super()
	show_marker = false
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	_margin.content_margin_left = TEXT_MARGIN
	_margin.content_margin_right = 10.0
	_margin.content_margin_top = 5.0
	_margin.content_margin_bottom = 5.0
	for state in [&"normal", &"hover", &"pressed", &"focus", &"disabled", &"hover_pressed"]:
		add_theme_stylebox_override(state, _margin)
	_frame = _Frame.new()
	_frame.button = self
	_frame.show_behind_parent = true
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	focus_entered.connect(_refresh_active)
	focus_exited.connect(_refresh_active)
	mouse_entered.connect(_refresh_active)
	mouse_exited.connect(_refresh_active)
	button_down.connect(_press_feedback)
	visibility_changed.connect(_refresh_breath)
	resized.connect(_apply_pose)


## 選到的程度（0 = 傾斜待機，1 = 轉正往前）。測試與截圖用。
func active_amount() -> float:
	return _active


## 現在畫面上的傾斜（弧度）：新語言一律水平。
func current_tilt() -> float:
	return 0.0


## 進場時間：規範的 move。
static func intro_time() -> float:
	return UiStyle.duration("move")


## 依序彈入：delay 秒後從左邊滑進來並帶一點過衝。「減少動態」時直接到位。
func intro(delay: float) -> void:
	if _intro_tween != null:
		_intro_tween.kill()
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		_set_intro(1.0)
		return
	_set_intro(0.0)
	_intro_tween = create_tween()
	UiStyle.ease_tween(_intro_tween.tween_method(_set_intro, 0.0, 1.0, intro_time()).set_delay(delay), &"out")


## 舊介面：吊牌晃一下。新語言不晃，保留給舊的呼叫端。
func swing(_delay: float, _strength := 1.0) -> void:
	pass


## 畫面上的外形（本地座標），繪製與點擊判斷共用。
func shape_points() -> PackedVector2Array:
	var body := _body_rect()
	var points := _style_polygon(body)
	if tilt_text:
		return points
	var center := body.get_center()
	var scale_factor := 1.0 + ACTIVE_SCALE * _active - PRESS_SCALE * _press + _breath
	var transform := Transform2D(current_tilt(), center) * Transform2D(0.0, Vector2(scale_factor, scale_factor), 0.0, Vector2.ZERO) * Transform2D(0.0, -center)
	for i in points.size():
		points[i] = transform * points[i]
	return points


func _body_rect() -> Rect2:
	var body := Rect2(Vector2(2.0, 2.0 + hang_drop), size - Vector2(4.0, 4.0 + hang_drop))
	if not tilt_text and not text_only:
		body.position.x += -INTRO_SLIDE * (1.0 - _intro) + ACTIVE_SHIFT * 0.5 * _active
	return body


func _style_polygon(body: Rect2) -> PackedVector2Array:
	# 右上與左下 45 度斜切（UiStyle 的框）；高的項目切大一點。
	var cut := clampf(body.size.y * 0.28, 4.0, float(UiStyle.value("frame", "cut")) + 4.0)
	return PackedVector2Array([body.position, Vector2(body.end.x - cut, body.position.y), Vector2(body.end.x, body.position.y + cut),
		body.end, Vector2(body.position.x + cut, body.end.y), Vector2(body.position.x, body.end.y - cut)])


static func _rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := [rect.position + Vector2(radius, radius), Vector2(rect.end.x - radius, rect.position.y + radius), rect.end - Vector2(radius, radius), Vector2(rect.position.x + radius, rect.end.y - radius)]
	for c in 4:
		for k in 4:
			var angle := PI + PI * 0.5 * (c + float(k) / 3.0)
			points.append(corners[c] + Vector2.from_angle(angle) * radius)
	return points


func _has_point(point: Vector2) -> bool:
	return CollageShapes.contains(shape_points(), point)


func _draw() -> void:
	pass  # 外形由 _Frame 畫在文字後面；不畫 UiButton 的方形閃光。


func _apply_style() -> void:
	_apply_text_color()
	_redraw()


## 這個項目的色彩角色：主要動作與一般項目用重點色，離開與危險用危險色。
func role_color() -> Color:
	return UiStyle.color(&"danger") if style == &"seal" else (accent if style == &"tag" or style == &"folder" else UiStyle.color(&"accent"))


## 選到時色塊鋪滿，字換成深色（危險色上也是深色，對比約 5:1）；沒選到是一般的淺色字。
func _apply_text_color() -> void:
	var on := (pinned or has_focus() or is_hovered()) and not disabled
	var idle := idle_text_color if idle_text_color.a > 0.0 else UiStyle.color(&"ink")
	var color := UiStyle.color(&"panel") if on else idle
	for state in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		add_theme_color_override(state, color)


func _refresh_active() -> void:
	_apply_text_color()
	var target := 1.0 if (pinned or has_focus() or is_hovered()) and not disabled else 0.0
	if _active_tween != null:
		_active_tween.kill()
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		_set_active(target)
	else:
		_active_tween = create_tween()
		_active_tween.tween_method(_set_active, _active, target, UiStyle.duration("snap")).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_refresh_breath()


func _press_feedback() -> void:
	if _press_tween != null:
		_press_tween.kill()
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		_set_press(0.0)
		return
	_press_tween = create_tween()
	_press_tween.tween_method(_set_press, _press, 1.0, PRESS_DOWN)
	_press_tween.tween_method(_set_press, 1.0, 0.0, PRESS_UP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh_breath() -> void:
	var breathing := false  # NE-512：新語言不呼吸；保留收尾邏輯讓舊的 tween 一定被收掉。
	if breathing and _breath_tween != null and _breath_tween.is_valid():
		return
	if _breath_tween != null:
		_breath_tween.kill()
		_breath_tween = null
	if not breathing:
		_set_breath(0.0)
		return
	_breath_tween = create_tween().set_loops()
	_breath_tween.tween_method(func(t: float) -> void: _set_breath(sin(t) * BREATH_SCALE), 0.0, TAU, BREATH_PERIOD)


func _set_active(value: float) -> void:
	_active = value
	_margin.content_margin_left = text_margin + (0.0 if tilt_text or text_only else ACTIVE_SHIFT * value)
	_apply_pose()


func _set_press(value: float) -> void:
	_press = value
	_apply_pose()


func _set_breath(value: float) -> void:
	_breath = value
	_apply_pose()


func _set_intro(value: float) -> void:
	_intro = value
	modulate.a = clampf(value * 1.6, 0.0, 1.0)
	_apply_pose()


func _set_swing(value: float) -> void:
	_swing = value
	_apply_pose()


## 連字一起斜的按鈕：轉動、縮放與上下層由按鈕本身處理（以中心為軸）；只有外框斜的由外框自己畫。
func _apply_pose() -> void:
	if tilt_text:
		pivot_offset = size * 0.5
		rotation = current_tilt()
		var scale_factor := 1.0 + ACTIVE_GROW * _active - PRESS_SCALE * _press + _breath
		scale = Vector2(scale_factor, scale_factor)
		position.x = _home.x - INTRO_SLIDE * (1.0 - _intro)
		# 選到的浮到最上面（只改畫的先後，焦點順序不變）。
		z_index = 2 if _active > 0.5 else 0
	_redraw()


## 連字一起斜的按鈕自己擺位置：home 是待機時的左上角。
var _home := Vector2.ZERO


func place(home: Vector2) -> void:
	_home = home
	position = home
	_apply_pose()


func _redraw() -> void:
	if _frame != null:
		_frame.queue_redraw()


## 外形：畫在按鈕的文字後面（show_behind_parent）。投影、形狀、各 style 的細節。
class _Frame:
	extends Control

	var button: TagButton

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var active := button._active
		var points := button.shape_points()
		var role := button.role_color()
		var dim := 0.35 if button.disabled else 1.0
		var body := button._body_rect()
		if not button.text_only:
			# 不畫外框：暗底往右淡出（字後面仍夠暗），左緣一條角色色條。
			var fill := Color(UiStyle.color(&"panel"), float(UiStyle.value("frame", "panel_alpha")))
			var shades := PackedColorArray()
			for point in points:
				shades.append(Color(fill, fill.a * clampf((body.end.x - point.x) / maxf(body.size.x, 1.0), 0.0, 1.0)))
			draw_polygon(points, shades)
			var rail := Rect2(body.position.x, body.position.y + 3.0, 2.0, body.size.y - 6.0)
			draw_rect(rail, Color(role, (0.9 if button.style == &"ticket" else 0.6) * dim))
		if active <= 0.001:
			return
		# 選到：色塊由左往右鋪滿（和斜切外形相交，不超出外框）。
		var reach := body.position.x + body.size.x * active
		var sweep := PackedVector2Array([Vector2(body.position.x - 1.0, body.position.y - 1.0), Vector2(reach, body.position.y - 1.0),
			Vector2(reach, body.end.y + 1.0), Vector2(body.position.x - 1.0, body.end.y + 1.0)])
		for piece in Geometry2D.intersect_polygons(points, sweep):
			draw_colored_polygon(piece, Color(role, dim))
