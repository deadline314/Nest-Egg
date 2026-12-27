class_name LocationMarker
extends CanvasLayer
## 地點標示：進入一個地點時，左下角的地名淡入、停留、淡出後自行釋放。
## 地名用像素大字，下面一行小字是另一種語言的地名；後面只有一片暗暈，沒有框。回訪時只顯示地名、較小、停留較短。
## 下緣是可走地面以下的地層，角色、敵人、子彈與世界提示都在地面之上。角落版面的右下是武器儀表，所以標示放左下；
## 舊的主角身旁版面左下是武器欄，標示放右下（left_side 決定，其餘左右對稱）。
## 不擋輸入；暫停、背包、通訊與任何蓋住遊戲的畫面（死亡畫面、提示…）出現時凍結並藏起來；「減少動態」時不滑動，只淡入淡出。

signal finished

## 第一次到訪：地名淡入、第二行淡入、停留、淡出。淡入淡出的長度照介面規範（UiStyle.duration）；這裡只有停留的秒數。
const HOLD_FIRST := 2.8
const HOLD_REVISIT := 1.4
## 地名淡入時從外側滑進來的距離（畫面像素）。
const SLIDE := 6.0
## 版面（畫面像素）：外緣和同一側的操作說明對齊（hud.gd 的操作說明離畫面邊 12、上緣離底邊 34），
## 標示下緣固定在操作說明上方 10 像素，兩者看起來是上下兩塊、不是疊在一起。
const MARGIN_SIDE := 12.0
const CONTROLS_TOP := 34.0
const CONTROLS_GAP := 10.0
const MARGIN_BOTTOM := CONTROLS_TOP + CONTROLS_GAP
## 玩家或敵人進到標示的範圍時，標示淡到這個程度（判讀優先）；淡出、恢復的速度（每秒）。
const AVOID_ALPHA := 0.12
const AVOID_SPEED := 5.0
## 判斷角色有沒有進到標示範圍時，角色身體的大約範圍（世界座標，腳底為原點）。
const BODY_RECT := Rect2(-12, -56, 24, 56)
## 畫面普查（ScreenCensus）找標示用的群組。
const GROUP := &"location_marker"
## 地名裡的括號註記（例如「當舖（天亮）」的「天亮」）另外用小字排在地名右邊。
const NOTE_PATTERN := "^(.+?)\\s*[（(]([^）)]+)[）)]\\s*$"

## 主要地名（遊戲語言）、第二行（另一種語言的地名，可空白）。
var place_name := ""
var secondary := ""
var revisit := false
var left_side := HudRules.corner_layout()

var _root: Control
var _shade: Panel
var _slider: Control
var _column: VBoxContainer
var _name_row: HBoxContainer
var _name_label: Label
var _note_label: Label
var _sub_label: Label
var _tween: Tween
var _text_alpha := 0.0
var _sub_alpha := 0.0
var _envelope := 1.0
var _slide := 0.0
var _suspended := false
var _avoid := 1.0
static var _note_regex: RegEx


## 依區域資料建立標示；名稱空白時回傳 null（不顯示）。
static func for_level(level_data: LevelData, language: String, is_revisit: bool) -> LocationMarker:
	if level_data == null:
		return null
	var main := level_data.display_name_for(language).strip_edges()
	if main.is_empty():
		return null
	var marker := LocationMarker.new()
	marker.place_name = main
	marker.revisit = is_revisit
	var other_language := "zh" if language == "en" else "en"
	var other := level_data.display_name_for(other_language).strip_edges()
	if other != main:
		other = split_note(other)[0]
		marker.secondary = other.to_upper() if other_language == "en" else other
	return marker


## 「當舖（天亮）」→ ["當舖", "天亮"]；沒有括號註記時第二項是空字串。
static func split_note(text: String) -> PackedStringArray:
	if _note_regex == null:
		_note_regex = RegEx.create_from_string(NOTE_PATTERN)
	var found := _note_regex.search(text)
	if found == null:
		return PackedStringArray([text, ""])
	return PackedStringArray([found.get_string(1), found.get_string(2)])


func _ready() -> void:
	layer = UiLayers.LOCATION_MARKER
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(UiLayers.PRESENTATION_GROUP)
	add_to_group(GROUP)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiKit.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_shade = Panel.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.add_theme_stylebox_override(&"panel", UiStyle.shade_box())
	_root.add_child(_shade)
	# 滑入只移動這一層（容器會重設子節點位置，不能直接移文字）。
	_slider = Control.new()
	_slider.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_slider)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override(&"separation", 0)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slider.add_child(_column)
	_name_row = HBoxContainer.new()
	_name_row.add_theme_constant_override(&"separation", 6)
	_name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_name_row)
	var parts := split_note(place_name)
	# 地名用畫面標題的字體；回訪的短版小一級。
	_name_label = UiKit.styled(parts[0], &"title")
	if revisit:
		PixelText.bind(_name_label, 18)
	_name_row.add_child(_name_label)
	_note_label = UiKit.styled(parts[1], &"caption", UiStyle.color(&"muted"))
	_note_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_note_label.visible = not parts[1].is_empty()
	_name_row.add_child(_note_label)
	_sub_label = UiKit.styled(secondary, &"label", UiStyle.color(&"muted"))
	_sub_label.visible = not revisit and not secondary.is_empty()
	_column.add_child(_sub_label)
	_take_side()
	PromptLayout.add_obstacle(self, prompt_obstacle_rect)
	_set_text(0.0)
	_set_sub(0.0)
	_start()
	_update_presentation()


## 進場短片演完或被跳過，右下角的儀表回來了：還沒淡出的地名換到左下角。
func go_left() -> void:
	if left_side or not HudRules.corner_layout():
		return
	left_side = true
	if is_instance_valid(_column):
		_take_side()
		_set_text(_text_alpha)


func _take_side() -> void:
	_column.set_anchors_preset(Control.PRESET_BOTTOM_LEFT if left_side else Control.PRESET_BOTTOM_RIGHT)
	_column.grow_horizontal = Control.GROW_DIRECTION_END if left_side else Control.GROW_DIRECTION_BEGIN
	_column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_column.offset_right = MARGIN_SIDE * (1.0 if left_side else -1.0)
	_column.offset_bottom = -MARGIN_BOTTOM
	_column.offset_left = _column.offset_right
	_column.offset_top = _column.offset_bottom
	_name_row.alignment = BoxContainer.ALIGNMENT_BEGIN if left_side else BoxContainer.ALIGNMENT_END
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left_side else HORIZONTAL_ALIGNMENT_RIGHT


func _start() -> void:
	var still := Settings.get_reduce_ui_motion()
	var fade := UiStyle.duration("emphasis")
	var delay := UiStyle.duration("enter")
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_tween.set_parallel(true)
	if still:
		_tween.tween_method(_set_text, 0.0, 1.0, fade)
		if _sub_label.visible:
			_tween.tween_method(_set_sub, 0.0, 1.0, fade)
	else:
		_tween.tween_method(_set_text, 0.0, 1.0, fade).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		if _sub_label.visible:
			_tween.tween_method(_set_sub, 0.0, 1.0, fade).set_delay(delay * 2.0)
	_tween.chain().tween_interval(HOLD_REVISIT if revisit else HOLD_FIRST)
	_tween.chain().tween_method(_set_envelope, 1.0, 0.0, fade).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.chain().tween_callback(_done)


func _set_text(value: float) -> void:
	_text_alpha = value
	_slide = 0.0 if Settings.get_reduce_ui_motion() else (1.0 - value) * (-SLIDE if left_side else SLIDE)
	if is_instance_valid(_name_row):
		_name_row.modulate.a = value
	if is_instance_valid(_slider):
		_slider.position.x = _slide
	if is_instance_valid(_shade):
		_shade.modulate.a = value
		var area := screen_rect()
		_shade.position = area.position
		_shade.size = area.size


func _set_sub(value: float) -> void:
	_sub_alpha = value
	if is_instance_valid(_sub_label):
		_sub_label.modulate.a = value


func _set_envelope(value: float) -> void:
	_envelope = value
	_apply_alpha()


func _apply_alpha() -> void:
	if is_instance_valid(_root):
		_root.modulate.a = _envelope * _avoid


## 從出現到釋放要多久（秒，不含暫停的時間）。
func lifetime() -> float:
	return appear_seconds() + (HOLD_REVISIT if revisit else HOLD_FIRST) + UiStyle.duration("emphasis")


## 從出現到每一行都看得清楚要多久（秒）。
func appear_seconds() -> float:
	var delay := UiStyle.duration("enter")
	return UiStyle.duration("emphasis") + delay * (2.0 if not revisit and not secondary.is_empty() else 1.0)


## 目前可見的程度（工具與測試用）：地名淡入的程度乘上整體淡出。
func presentation_alpha() -> float:
	if not is_instance_valid(_root) or not _root.visible:
		return 0.0
	return _text_alpha * _envelope


func is_showing() -> bool:
	return presentation_alpha() > 0.01


## 整塊標示在畫面上的範圍（畫面像素）。
func screen_rect() -> Rect2:
	return _column.get_rect().grow_individual(0, 2, 6, 2) if is_instance_valid(_column) else Rect2()


func prompt_obstacle_rect() -> Rect2:
	if not is_instance_valid(_root) or not _root.visible or presentation_alpha() <= 0.01:
		return Rect2()
	var canvas := get_viewport().get_canvas_transform()
	if not is_finite(canvas.determinant()) or is_zero_approx(canvas.determinant()):
		return Rect2()
	return canvas.affine_inverse() * screen_rect()


func _process(delta: float) -> void:
	_update_presentation()
	if not _root.visible:
		return
	var target := AVOID_ALPHA if crowded() else 1.0
	if not is_equal_approx(_avoid, target):
		_avoid = move_toward(_avoid, target, delta * AVOID_SPEED)
		_apply_alpha()


## 玩家或敵人在標示的範圍裡（畫面座標）：標示要讓開。只在標示存在的幾秒內檢查。
func crowded() -> bool:
	var area := screen_rect()
	if not area.has_area():
		return false
	var canvas := get_viewport().get_canvas_transform()
	for group: StringName in [&"player", &"enemies"]:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if body != null and body.is_visible_in_tree() and area.intersects(canvas * Rect2(body.global_position + BODY_RECT.position, BODY_RECT.size)):
				return true
	return false


func _update_presentation() -> void:
	var suspended := UiLayers.gameplay_covered(get_tree())
	_root.visible = not suspended
	if suspended == _suspended:
		return
	_suspended = suspended
	if _tween != null and _tween.is_valid():
		if suspended:
			_tween.pause()
		else:
			_tween.play()


func _done() -> void:
	finished.emit()
	queue_free()
