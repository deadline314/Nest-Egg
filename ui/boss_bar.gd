class_name BossBar
extends Control
## 頭目血條（NE-592）：名字＋一條紅線＋階段刻度。登場時淡入，跨過階段刻度時閃一下。
## 接收比例、名稱與階段刻度，無須持有頭目物件。

const SIZE := Vector2(240, 34)
const FLASH_TIME := 0.35
const NAME_SIZE := 12.0
const BAR_TOP := 17.0
const BAR_HEIGHT := 3.0
const DEFAULT_PHASE_MARKS: PackedFloat64Array = [0.5]
const DEFAULT_HELP := "打到刻度，頭目會變招。"
const HELP: Dictionary[String, String] = {
	"ja": "目盛りまで減らすと、ボスの攻撃が変わります。",
	"en": "Get the boss down to a mark and its attacks will change.",
}

const NO_MARKS_HELP: Dictionary[String, String] = {
	"ja": "今の段階の残りです。",
	"en": "How much is left in this phase.",
}


## 舊頭目用 50% 刻度，資料化頭目在開場時立即提供真正門檻。
var phase_marks := DEFAULT_PHASE_MARKS

var _bar: SegmentBar
## 血條下面的短格與名稱；頭目送出 boss_cells_changed 才出現。
var _cells: SegmentBar
var _cells_label := ""
var _name := ""
var _ratio := 1.0
var _flash := 0.0
var _crossed: Dictionary[int, bool] = {}
var _tween: Tween
var _closing := false


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = DEFAULT_HELP
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	pivot_offset = SIZE * 0.5
	_bar = SegmentBar.new()
	_bar.segments = 1
	_bar.slant = 0
	_bar.color = UiStyle.color(&"danger")
	_bar.position = Vector2(0, BAR_TOP)
	_bar.size = Vector2(SIZE.x, BAR_HEIGHT)
	_bar.custom_minimum_size = _bar.size
	add_child(_bar)
	_cells = SegmentBar.new()
	_cells.color = UiStyle.color(&"ink")
	_cells.segment_gap = 3
	_cells.slant = 0
	_cells.trail_hold = 1.0
	_cells.trail_fade = 0.9
	_cells.position = Vector2(0, BAR_TOP + BAR_HEIGHT + 8.0)
	_cells.visible = false
	add_child(_cells)
	set_process(false)


func _ready() -> void:
	Settings.display_changed.connect(_sync_display)


func _get_tooltip(_at_position: Vector2) -> String:
	if tooltip_text != DEFAULT_HELP:
		return tooltip_text
	if phase_marks.is_empty():
		return StoryLocale.optional_text(NO_MARKS_HELP, Story.language, "這一段還剩多少血。")
	return StoryLocale.optional_text(HELP, Story.language, DEFAULT_HELP)


func is_open() -> bool:
	return visible


func ratio() -> float:
	return _ratio


## 頭目登場：淡入。with_bar 關掉時只有名字與下面的短格（不靠血量決定勝負的頭目）。
func open(display_name: String, start_ratio := 1.0, with_bar := true) -> void:
	_bar.visible = with_bar
	_name = display_name
	_ratio = clampf(start_ratio, 0.0, 1.0)
	_bar.set_ratio(1.0)
	_bar.set_ratio(_ratio, not _quiet_feedback())
	_bar.set_pulse(false)
	_crossed.clear()
	_flash = 0.0
	_cells.visible = false
	set_process(false)
	visible = true
	_closing = false
	_kill_tween()
	if Settings.get_reduce_ui_motion():
		modulate.a = 1.0
	else:
		modulate.a = 0.0
		_tween = create_tween()
		UiStyle.ease_tween(_tween.tween_property(self, "modulate:a", 1.0, UiStyle.duration("emphasis")), &"out")
	queue_redraw()


## 血條下的短格：第一次出現時是滿的，之後少掉的部分先變白再淡掉；left 可以是半格。
func set_cells(left: float, total: int, label: String) -> void:
	_cells_label = label
	_cells.segments = total
	_cells.size = Vector2(total * 17.0, 4.0)
	_cells.position.x = 0.0 if _bar.visible or not label.is_empty() else roundf((SIZE.x - _cells.size.x) * 0.5)
	_cells.set_ratio(left / maxf(1.0, total), _cells.visible and not _quiet_feedback())
	_cells.visible = true
	queue_redraw()


func close() -> void:
	if not visible:
		return
	_closing = true
	_kill_tween()
	if Settings.get_reduce_ui_motion():
		hide()
		return
	_tween = create_tween()
	UiStyle.ease_tween(_tween.tween_property(self, "modulate:a", 0.0, UiStyle.duration("exit")), &"in")
	_tween.tween_callback(func() -> void: visible = false)


## 演出時整條先淡掉，演完再淡回來；頭目還在，所以仍然算開著。
func set_aside(aside: bool) -> void:
	if not visible or _closing:
		return
	_kill_tween()
	var shown := 0.0 if aside else 1.0
	if Settings.get_reduce_ui_motion():
		modulate.a = shown
		return
	_tween = create_tween()
	UiStyle.ease_tween(_tween.tween_property(self, "modulate:a", shown, UiStyle.duration("exit" if aside else "emphasis")), &"in" if aside else &"out")


func set_phase_marks(marks: PackedFloat64Array) -> void:
	if phase_marks == marks:
		return
	phase_marks = marks
	_crossed.clear()
	_flash = 0.0
	set_process(false)
	queue_redraw()


func set_ratio(value: float) -> void:
	var previous := _ratio
	_ratio = clampf(value, 0.0, 1.0)
	var quiet := _quiet_feedback()
	_bar.set_ratio(_ratio, not quiet)
	for i in phase_marks.size():
		if previous > phase_marks[i] and _ratio <= phase_marks[i] and not _crossed.has(i):
			_crossed[i] = true
			if not quiet:
				_flash = 1.0
				set_process(true)
	_bar.set_pulse(not quiet and _ratio <= 0.2 and _ratio > 0.0)
	queue_redraw()


func _quiet_feedback() -> bool:
	return Settings.get_reduce_ui_motion() or Settings.get_reduce_flashes()


func _sync_display() -> void:
	if Settings.get_reduce_ui_motion() and _tween != null and _tween.is_running():
		_tween.custom_step(UiStyle.duration("emphasis") + UiStyle.duration("exit"))
	var quiet := _quiet_feedback()
	_bar.set_pulse(visible and not quiet and _ratio <= 0.2 and _ratio > 0.0)
	if quiet:
		_flash = 0.0
		set_process(false)
		_bar.set_ratio(_ratio, false)
	queue_redraw()


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta / FLASH_TIME)
	if _flash <= 0.0:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	UiStyle.shade(self, Rect2(Vector2.ZERO, Vector2(SIZE.x, SIZE.y if _cells.visible else BAR_TOP + BAR_HEIGHT)))
	PixelText.draw(self, Vector2((SIZE.x - PixelText.width(_name, NAME_SIZE)) * 0.5, BAR_TOP - 5.0), _name, NAME_SIZE, UiStyle.color(&"ink"))
	# 滿血的長度只留一條細線。
	if _bar.visible:
		draw_rect(Rect2(0, BAR_TOP + 1.0, SIZE.x, 1.0), Color(UiStyle.color(&"danger"), 0.6))
	for mark in phase_marks if _bar.visible else PackedFloat64Array():
		draw_rect(Rect2(roundf(SIZE.x * mark), BAR_TOP - 2.0, 1.0, BAR_HEIGHT + 4.0), Color(UiStyle.color(&"ink"), 0.4 if _ratio <= mark else 1.0))
	if _cells.visible:
		PixelText.draw(self, Vector2(_cells.size.x + 7.0, _cells.position.y + 7.0), _cells_label, NAME_SIZE, UiStyle.color(&"ink"))
	if _flash > 0.0:
		draw_rect(Rect2(0, BAR_TOP - 1.0, SIZE.x, BAR_HEIGHT + 2.0), Color(UiStyle.color(&"ink"), 0.55 * _flash))
