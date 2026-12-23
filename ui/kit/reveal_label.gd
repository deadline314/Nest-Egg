class_name RevealLabel
extends RichTextLabel
## 台詞文字（design/23-dialogue-voice/DESIGN.md §4）：逐字柔邊淡入。字依說話的時鐘（LineSpeech）一個個從透明漸到全亮、
## 從下方微微升到定位；整句的換行一開始就排好，字出現時不跳行。不綁外觀：字體、字級、顏色照主題與覆寫，
## 對話框、通訊框、過場對話框把原本的文字節點換成它就有一樣的出現方式。
## 相容：text 是原句（純文字）；visible_ratio／visible_characters 跟著出現的字數走，設成 1 代表整句出現。

## 字升起的距離（畫面像素；減少介面動態時為 0）。
const RISE := 1.5
## 樣式：一般、喊（柔邊短、偏暖）、低語（偏暗）、雜訊（前緣的字閃一下）。
enum Look { NORMAL, SHOUT, WHISPER, NOISE }

var _fx := RevealEffect.new()
var _size_meta := 0


## 和 UiKit.label 一樣的建法（字級跟著文字大小設定）。
static func make(size := UiKit.BASE_FONT_SIZE, color := UiStyle.color(&"ink")) -> RevealLabel:
	var l := RevealLabel.new()
	l._size_meta = UiKit.snap_size(size)
	l.add_theme_font_size_override(&"normal_font_size", UiKit.scaled_size(l._size_meta))
	l.add_theme_color_override(&"default_color", color)
	return l


func _init() -> void:
	bbcode_enabled = false
	fit_content = true
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func _ready() -> void:
	Settings.display_changed.connect(_on_display_changed)
	_match_label_spacing()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_match_label_spacing()


## 行距和一般 Label 一樣（主題的 Label/line_spacing），換成這個元件後文字區塊的高度不變。
func _match_label_spacing() -> void:
	var spacing := get_theme_constant(&"line_spacing", &"Label")
	if get_theme_constant(&"line_separation") != spacing:
		add_theme_constant_override(&"line_separation", spacing)


func _on_display_changed() -> void:
	if _size_meta > 0:
		add_theme_font_size_override(&"normal_font_size", UiKit.scaled_size(_size_meta))
	_fx.rise = 0.0 if Settings.get_reduce_ui_motion() else RISE


func set_color(color: Color) -> void:
	add_theme_color_override(&"default_color", color)


## 換一句：還沒有任何字出現（visible_ratio = 0）。
func show_line(line: String, look := Look.NORMAL) -> void:
	text = line
	clear()
	_fx.times = PackedFloat32Array()
	_fx.clock = 0.0
	_fx.complete = false
	_fx.look = look
	_fx.rise = 0.0 if Settings.get_reduce_ui_motion() else RISE
	_fx.fade = 0.0 if Settings.get_reduce_ui_motion() else LineSpeech.FADE_TIME * (0.5 if look == Look.SHOUT else 1.0)
	push_customfx(_fx, {})
	var joined := line if line.contains("\n") else UiKit.keep_tail(line)
	_fx.tail = line.length() - UiKit.TAIL_CHARS if joined != line else line.length()
	add_text(joined)
	pop()
	visible_characters = 0


## 依說話的時鐘更新（每格呼叫）。speech 沒有句子時整句出現。
func follow(speech: LineSpeech) -> void:
	if speech == null or speech.delivery == null or speech.delivery.text != text:
		reveal_all()
		return
	if speech.instant_text:
		reveal_all()
		return
	_fx.times = speech.delivery.times
	_fx.clock = speech.clock
	_fx.complete = speech.is_text_complete()
	var count := speech.revealed_count()
	# 句尾每兩個字之間多一個零寬字元，可見字數要一起算進去。
	visible_characters = -1 if _fx.complete else count + maxi(0, count - _fx.tail - 1)
	queue_redraw()


## 整句立刻出現。
func reveal_all() -> void:
	_fx.complete = true
	visible_characters = -1
	queue_redraw()


func is_revealed() -> bool:
	return visible_ratio >= 1.0


## 外面直接把 visible_ratio 設成 1（工具、測試、舊的呼叫）而不是跟著時鐘出完的。
func was_forced() -> bool:
	return visible_characters < 0 and not _fx.complete


class RevealEffect extends RichTextEffect:
	var times := PackedFloat32Array()
	var clock := 0.0
	var fade := LineSpeech.FADE_TIME
	var rise := RevealLabel.RISE
	var complete := false
	## 句尾黏在一起的那幾個字從第幾個字開始（見 UiKit.keep_tail）。
	var tail := 0
	var look := 0

	func _process_custom_fx(fx: CharFXTransform) -> bool:
		if complete:
			return true
		var index := fx.range.x
		if index > tail:
			index = tail + (index - tail) / 2
		if index < 0 or index >= times.size():
			return true
		var age := clock - times[index]
		if fade <= 0.0:
			fx.visible = age >= 0.0
			return true
		var a := clampf(age / fade, 0.0, 1.0)
		if a >= 1.0:
			return true
		var eased := a * a * (3.0 - 2.0 * a)
		fx.color.a *= eased
		fx.offset.y += (1.0 - eased) * rise
		if look == RevealLabel.Look.NOISE and a < 0.6:
			fx.offset.x += (float((index * 7 + int(clock * 30.0)) % 3) - 1.0) * rise
		return true
