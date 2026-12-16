class_name UiButton
extends Button
## 共用按鈕：切角外框（來自主題）+ 選取時向右滑出的小三角 + 確認時閃一下。
## 選取與確認的音效由這個類別負責，呼叫端不需要另外接。

const MARKER_SLIDE := 5.0
const MARKER_TIME := 0.12
const FLASH_TIME := 0.16

## 小按鈕與分頁的左右留白不夠放三角，關掉後焦點改由外框表示（見 FlatStyle）。
var show_marker := true
## 整頁選單的導覽項目（NE-512，make_nav）：左邊一個等寬編號，選到時一條實色反白由左掃過整列、字轉成深色。
var nav_index := ""
var _nav_font: Font
## 選項列（make_choice）：可以換行的長句；左邊編號，選到時整列實色反白、字轉深色。
var choice_index := ""
var _choice_idle: StyleBox
var _choice_active: StyleBox
var _marker: float = 0.0
var _flash: float = 0.0
var _marker_tween: Tween
var _flash_tween: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(180, 0)
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	pressed.connect(_on_pressed)
	focus_entered.connect(_on_selected)
	mouse_entered.connect(_on_hover)
	mouse_exited.connect(_update_marker)
	focus_exited.connect(_update_marker)


## 變成導覽項目：粗的窄體字、編號、選取時整列反白。按鈕原本的字與外框藏起來，改由 _draw 畫（反白在字的下面）。
func make_nav(index: int) -> void:
	nav_index = "%02d" % index
	show_marker = false
	_nav_font = UiStyle.heavy_font()
	add_theme_font_override(&"font", _nav_font)
	UiKit.set_text_role(self, &"heading")
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 30
	empty.content_margin_right = 14
	empty.content_margin_top = 6
	empty.content_margin_bottom = 6
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled", &"hover_pressed"]:
		add_theme_stylebox_override(state, empty)
	for color: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_disabled_color"]:
		add_theme_color_override(color, Color.TRANSPARENT)
	queue_redraw()


## 變成對話選項的一列：左邊等寬編號、左緣一條色條；選到時整列反白（實色底、深色字）。
func make_choice(index: int) -> void:
	choice_index = "%02d" % index
	show_marker = false
	_choice_idle = _choice_box(Color(UiStyle.color(&"panel"), 0.55), UiStyle.color(&"line"))
	_choice_active = _choice_box(UiStyle.color(&"accent"), Color.TRANSPARENT)
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	add_theme_color_override(&"font_color", UiStyle.color(&"ink"))
	for color: StringName in [&"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		add_theme_color_override(color, UiStyle.color(&"panel"))
	_update_marker()


static func _choice_box(fill: Color, line: Color) -> StyleBox:
	var box := ChamferBox.make(fill, line, 6, 1 if line.a > 0.0 else 0)
	box.corners = ChamferBox.Corner.TR | ChamferBox.Corner.BL
	box.margins(30, 4, 10, 4)
	return box


func _on_pressed() -> void:
	UiCue.fire(&"ui_confirm")
	if Settings.get_reduce_flashes() or Settings.get_reduce_ui_motion():
		return
	_tween_property(&"_flash", 1.0, 0.0, FLASH_TIME, true)


func _on_selected() -> void:
	UiCue.fire(&"ui_cursor")
	_update_marker()


func _on_hover() -> void:
	if not disabled and not has_focus():
		UiCue.fire(&"ui_cursor")
	_update_marker()


func _update_marker() -> void:
	var active := (has_focus() or is_hovered()) and not disabled
	if not choice_index.is_empty():
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			add_theme_stylebox_override(state, _choice_active if active else _choice_idle)
	_tween_property(&"_marker", _marker, 1.0 if active else 0.0, MARKER_TIME, false)


func _tween_property(prop: StringName, from: float, to: float, time: float, is_flash: bool) -> void:
	if not is_inside_tree():
		set(prop, to)
		return
	var old: Tween = _flash_tween if is_flash else _marker_tween
	if old != null and old.is_valid():
		old.kill()
	if Settings.get_reduce_ui_motion():
		set(prop, to)
		queue_redraw()
		return
	set(prop, from)
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		set(prop, v)
		queue_redraw(), from, to, time)
	if is_flash:
		_flash_tween = tween
	else:
		_marker_tween = tween


func _draw() -> void:
	if not nav_index.is_empty():
		_draw_nav()
		return
	if not choice_index.is_empty():
		var on := (has_focus() or is_hovered()) and not disabled
		var bar := UiStyle.color(&"panel") if on else UiStyle.color(&"accent")
		draw_rect(Rect2(0, 3, 2, size.y - 6), bar)
		var label_font := Typography.font(&"label")
		var fs := UiKit.role_size(&"label")
		draw_string(label_font, Vector2(9, size.y * 0.5 + fs * 0.35), choice_index, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			UiStyle.color(&"panel") if on else UiStyle.color(&"muted"))
		if _flash > 0.01:
			draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(1, 1, 1, 0.35 * _flash))
		return
	if disabled:
		return
	if show_marker and _marker > 0.01:
		var x := 4.0 + _marker * MARKER_SLIDE
		var cy := size.y * 0.5
		var color := Color(Palette.CYAN, _marker)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, cy - 3.0), Vector2(x + 3.0, cy), Vector2(x, cy + 3.0)]), color)
	if _flash > 0.01:
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(1, 1, 1, 0.35 * _flash))


## 導覽項目：反白色塊由左掃到右（_marker 0→1），字在色塊之上；確認時色塊閃白一下。
func _draw_nav() -> void:
	var accent := UiStyle.color(&"accent")
	var ink := UiStyle.color(&"ink")
	var dark := UiStyle.color(&"panel")
	var active := _marker
	var cut := 7.0
	var w := size.x * active
	if w > cut * 2.0 + 1.0:
		var fill := PackedVector2Array([Vector2.ZERO, Vector2(w - cut, 0), Vector2(w, cut), Vector2(w, size.y), Vector2(cut, size.y), Vector2(0, size.y - cut)])
		draw_colored_polygon(fill, accent.lerp(Color.WHITE, 0.6 * _flash))
	elif w > 0.5:
		draw_rect(Rect2(0, 0, w, size.y), accent)
	else:
		draw_line(Vector2(30, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(UiStyle.color(&"line"), 0.5), 1.0)
	var font_size := get_theme_font_size(&"font_size")
	var font := _nav_font if _nav_font != null else get_theme_font(&"font")
	var baseline := (size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	var on := active > 0.5
	var label_font := Typography.font(&"label")
	draw_string(label_font, Vector2(8, baseline - 1.0), nav_index, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.role_size(&"label"),
		dark if on else (Color(UiStyle.color(&"muted"), 0.5) if disabled else UiStyle.color(&"muted")))
	var text_color := dark if on else (Color(ink, 0.4) if disabled else ink)
	draw_string(font, Vector2(30, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 44.0, font_size, text_color)
	if on:
		# 選到的那一列右端一個小箭頭，告訴你按下去會進到哪裡。
		var cy := size.y * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(size.x - 14, cy - 3), Vector2(size.x - 10, cy), Vector2(size.x - 14, cy + 3)]), dark)

