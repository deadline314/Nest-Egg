class_name SoundLabCompareLane
extends Control
## 新舊對照的一列：左邊是版本名稱，右邊是波形；正在播的那一列名牌整塊反白、播過的波形變亮，一眼看得出現在聽的是哪一個。
## 幾列共用同一個時間寬度（span），長短直接比得出來。點一下就播這一列。

signal clicked

const HEIGHT := 58.0
const TAG_WIDTH := 92.0
const CUT := 6.0
const BINS := 180

var title := ""
var note := ""
var role: StringName = &"accent"
## 這一列有幾個變體、現在是第幾個。
var variant := 0
var variant_count := 1
var active := false
var playing := false
## 播到第幾秒；沒在播是 0。
var position_seconds := 0.0
var length_seconds := 0.0
var span := 1.0
var peaks := PackedFloat32Array()
var _hovered := false


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: _set_hovered(true))
	mouse_exited.connect(func() -> void: _set_hovered(false))


func _set_hovered(on: bool) -> void:
	_hovered = on
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		clicked.emit()


func _draw() -> void:
	var tint := UiStyle.color(role)
	var ink := UiStyle.color(&"ink")
	var muted := UiStyle.color(&"muted")
	var dark := UiStyle.color(&"panel")
	var body := PackedVector2Array([Vector2.ZERO, Vector2(size.x - CUT, 0), Vector2(size.x, CUT), size, Vector2(CUT, size.y), Vector2(0, size.y - CUT)])
	draw_colored_polygon(body, Color("15222b") if active else (Color("111b23") if _hovered else Color("0c141a")))
	var tag := PackedVector2Array([Vector2.ZERO, Vector2(TAG_WIDTH, 0), Vector2(TAG_WIDTH, size.y), Vector2(CUT, size.y), Vector2(0, size.y - CUT)])
	if playing:
		draw_colored_polygon(tag, tint)
	draw_rect(Rect2(0, 0, 3, size.y - CUT), tint if active else Color(tint, 0.45))
	var name_font := UiStyle.heavy_font_at(20)
	var small := UiKit.font()
	draw_string(name_font, Vector2(14, 27), title, HORIZONTAL_ALIGNMENT_LEFT, TAG_WIDTH - 16.0, 20, dark if playing else ink)
	draw_string(small, Vector2(14, 47), "%.2f 秒" % length_seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, SoundLabTheme.SMALL, dark if playing else muted)
	var area := Rect2(TAG_WIDTH + 12.0, 6.0, size.x - TAG_WIDTH - 24.0, size.y - 28.0)
	_draw_wave(area, tint, muted)
	var line_y := size.y - 8.0
	var counter := "%d／%d" % [variant + 1, variant_count] if variant_count > 1 else ""
	var counter_width := small.get_string_size(counter, HORIZONTAL_ALIGNMENT_LEFT, -1, SoundLabTheme.SMALL).x
	draw_string(small, Vector2(area.position.x, line_y), _fit(note, small, area.size.x - counter_width - 12.0), HORIZONTAL_ALIGNMENT_LEFT, -1, SoundLabTheme.SMALL, muted)
	draw_string(small, Vector2(area.end.x - counter_width, line_y), counter, HORIZONTAL_ALIGNMENT_LEFT, -1, SoundLabTheme.SMALL, ink if playing else muted)
	if active:
		var edge := body.duplicate()
		edge.append(body[0])
		draw_polyline(edge, Color(tint, 0.8), 1.0)


func _draw_wave(area: Rect2, tint: Color, muted: Color) -> void:
	var mid := area.get_center().y
	var shown := minf(length_seconds, span)  # 環境音與音樂只畫開頭一段
	var width := area.size.x * clampf(shown / maxf(span, 0.01), 0.0, 1.0)
	draw_line(Vector2(area.position.x, mid), Vector2(area.end.x, mid), Color(muted, 0.25), 1.0)
	if peaks.is_empty() or width < 2.0:
		return
	var played := position_seconds / maxf(shown, 0.01) if playing else 0.0
	var bars := clampi(int(width / 3.0), 1, BINS)
	for i in bars:
		var from := i * peaks.size() / bars
		var to := maxi(from + 1, (i + 1) * peaks.size() / bars)
		var peak := 0.0
		for k in range(from, mini(to, peaks.size())):
			peak = maxf(peak, peaks[k])
		var x := area.position.x + (i + 0.5) * width / bars
		# 開根號讓尾音看得見；左右對稱的一條代表這一小段最大的振幅。
		var half := maxf(0.5, sqrt(clampf(peak, 0.0, 1.0)) * area.size.y * 0.5)
		var bright := playing and float(i) / bars <= played
		draw_line(Vector2(x, mid - half), Vector2(x, mid + half), tint if bright else Color(tint if active else muted, 0.6), 2.0)
	if playing and played <= 1.0:
		var head := area.position.x + width * played
		draw_line(Vector2(head, area.position.y), Vector2(head, area.end.y), UiStyle.color(&"ink"), 1.0)


## 寬度放不下時在尾端加省略號；完整的字在 tooltip。
static func _fit(text: String, font: Font, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SoundLabTheme.SMALL).x <= width:
		return text
	var cut := text.length()
	while cut > 0 and font.get_string_size(text.left(cut) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, SoundLabTheme.SMALL).x > width:
		cut -= 1
	return text.left(cut) + "…"
