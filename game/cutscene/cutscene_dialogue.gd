class_name CutsceneDialogue
extends Control
## 過場的對話框：底部切角面板 + 側邊滑入的頭像框 + 逐字淡入與說話聲（design/23-dialogue-voice）。
## 說話風格：normal、whisper（低語：字偏暗、慢、氣聲）、shout（喊：字出得快、偏暖，不抖）、noise（雜訊：前緣的字閃一下）。
## 文字與說話聲共用 LineSpeech 的時鐘，標點處一起停。

const BOX_RECT := Rect2(28, 268, 584, 76)
## 寬銀幕黑邊開著時，對話框底下留給下黑邊的空間：框頂 = 安全範圍下緣 − SAFE_BOTTOM_GAP（過場構圖檢查也用這個值）。
const SAFE_BOTTOM_GAP := 84.0
const SIDE_MARGIN := BOX_RECT.position.x
## 對話框改到上方時（下方會蓋住演員的上半身，NE-492），框頂離安全範圍上緣的距離。
const TOP_GAP := 8.0
const BOTTOM_MARGIN := SAFE_BOTTOM_GAP - BOX_RECT.size.y
const PORTRAIT_SIZE := 60.0
const PORTRAIT_INSET := Vector2(10.0, 8.0)
const PORTRAIT_SLIDE := 6.0
const STYLES: PackedStringArray = ["normal", "whisper", "shout", "noise"]
const LOOKS := {"normal": RevealLabel.Look.NORMAL, "whisper": RevealLabel.Look.WHISPER, "shout": RevealLabel.Look.SHOUT, "noise": RevealLabel.Look.NOISE}

var _panel: PanelContainer
var _frame: Control
var _portrait: TextureRect
var _name: Label
var _text: RevealLabel
var _speech: LineSpeech
var _continue: Label
var _style := "normal"
var _speaker_key := ""
var _time := 0.0
var _slide_tween: Tween
var _box_rect := BOX_RECT
var _safe_rect := Rect2()
## 對話框在上方（下方會蓋住演員時，NE-492）。
var at_top := false
var _frame_slide := 0.0:
	set(value):
		_frame_slide = value
		_layout_portrait()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.position = BOX_RECT.position
	_panel.size = BOX_RECT.size
	_panel.custom_minimum_size = BOX_RECT.size
	var box := DialogueMaterial.panel("dialogue")
	box.margins(PORTRAIT_SIZE + 22.0, 8, 14, 18)
	_panel.add_theme_stylebox_override(&"panel", box)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 2)
	_panel.add_child(column)
	_name = UiKit.label("", UiKit.FS_BODY, Palette.CYAN)
	column.add_child(_name)
	_text = RevealLabel.make(UiKit.FS_BODY, Palette.UI_TEXT)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_text)
	_speech = LineSpeech.new()
	add_child(_speech)

	_frame = Control.new()
	_frame.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_layout_portrait()
	var frame_back := Panel.new()
	frame_back.size = _frame.size
	frame_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_back.add_theme_stylebox_override(&"panel", DialogueMaterial.portrait_backing())
	_frame.add_child(frame_back)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.position = Vector2(4, 4)
	_portrait.size = _frame.size - Vector2(8, 8)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_portrait)

	_continue = UiKit.label("▼", UiKit.FS_BODY, Palette.CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	_continue.position = Vector2(BOX_RECT.end.x - 28.0, BOX_RECT.end.y - 18.0)
	_continue.size = Vector2(20, 14)
	add_child(_continue)
	_panel.minimum_size_changed.connect(_fit_box.call_deferred)


## 顯示一句。speaker 是 Story.speaker() 的結果（name、color、portrait）；
## voice 是說話聲用的資訊（speaker id、chapter、vo、tone，見 LineSpeech.say），沒有就不出聲。
func show_line(speaker: Dictionary, text: String, style := "normal", voice := {}) -> void:
	_style = style if STYLES.has(style) else "normal"
	var key := str(speaker.get("name", "")) + str(speaker.get("portrait", ""))
	var changed := key != _speaker_key
	_speaker_key = key
	visible = true
	_name.text = str(speaker.get("name", ""))
	_name.add_theme_color_override(&"font_color", Color(str(speaker.get("color", "#35e0ff"))))
	_portrait.texture = RigLibrary.optional_texture(str(speaker.get("portrait", "")))
	_frame.visible = _portrait.texture != null
	_text.language = Story.language
	_text.set_color(_text_color())
	_text.show_line(text, LOOKS[_style])
	# 沒有講者資訊時照樣依節奏出現，只是不出聲。
	var line := voice.duplicate()
	line["text"] = text
	line["style"] = _style
	_speech.say(line, &"dialogue")
	if changed and _frame.visible:
		_slide_frame()


func hide_box() -> void:
	_speech.stop()
	visible = false
	_speaker_key = ""


func is_complete() -> bool:
	return _text.was_forced() or (_speech.is_text_complete() and _text.is_revealed())


## 一次顯示完整句子（說話聲停）。
func complete() -> void:
	_speech.finish()
	_text.reveal_all()


func _slide_frame() -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	if Settings.get_reduce_ui_motion():
		_frame_slide = 0.0
		_frame.modulate.a = 1.0
		return
	_frame_slide = -PORTRAIT_SLIDE
	_frame.modulate.a = 0.0
	_slide_tween = create_tween().set_parallel(true)
	_slide_tween.tween_property(self, "_frame_slide", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_property(_frame, "modulate:a", 1.0, 0.14)


func _text_color() -> Color:
	match _style:
		"whisper":
			return Palette.UI_MUTED
		"shout":
			return Color("ffb0a8")
	return Palette.UI_TEXT


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _text.was_forced():
		_speech.finish()
	elif _speech.delivery != null:
		_speech.tick(delta)
		_text.follow(_speech)
	elif not _text.is_revealed():
		_text.reveal_all()
	_continue.visible = is_complete() and (Settings.get_reduce_ui_motion() or int(_time * 3.0) % 2 == 0)
	_apply_style_motion()


## 喊與雜訊的處理在字上（RevealLabel 的樣式），面板不抖（特效要克制）。
func _apply_style_motion() -> void:
	_panel.position = _box_rect.position


## 對話框可以放的兩個位置（下、上），由播放器挑不蓋住演員的那個。
func box_candidates() -> Array[Rect2]:
	return TextBoxPlacement.dialogue_candidates(_safe_rect, _panel.size, SIDE_MARGIN, BOTTOM_MARGIN + _panel.size.y, TOP_GAP)


func set_at_top(value: bool) -> void:
	if at_top == value:
		return
	at_top = value
	_fit_box()


func layout_safe_rect(rect: Rect2) -> void:
	_safe_rect = rect
	if Settings.get_reduce_ui_motion():
		if _slide_tween != null and _slide_tween.is_valid():
			_slide_tween.kill()
		_frame_slide = 0.0
		_frame.modulate.a = 1.0
	_fit_box()


func _fit_box() -> void:
	if not _safe_rect.has_area():
		return
	var width := maxf(0.0, _safe_rect.size.x - SIDE_MARGIN * 2.0)
	_panel.custom_minimum_size.x = width
	_panel.size = Vector2(width, _panel.get_combined_minimum_size().y)
	var top := _safe_rect.position.y + TOP_GAP if at_top else _safe_rect.end.y - BOTTOM_MARGIN - _panel.size.y
	_box_rect = Rect2(Vector2(_safe_rect.position.x + SIDE_MARGIN, top), _panel.size)
	_layout_portrait()
	_continue.position = _box_rect.end - Vector2(28, 18)
	_apply_style_motion()


func _layout_portrait() -> void:
	if is_instance_valid(_frame):
		_frame.position = _box_rect.position + PORTRAIT_INSET + Vector2(_frame_slide, 0.0)
