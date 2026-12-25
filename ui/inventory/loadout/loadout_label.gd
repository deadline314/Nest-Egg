class_name LoadoutLabel
extends VBoxContainer
## 三層選單裡的一個名字（NE-639）：小字的位置名、名稱與等級刻痕；選到時才多兩句（好處、代價）。沒有底、沒有框。

signal hovered
signal pressed

const NAME_SIZE := 12
const NOTE_WIDTH := 172.0
const GAP := 7.0

var id: StringName = &""
var right := false

var _caption := UiKit.caption("")
var _title := UiKit.label("", NAME_SIZE)
var _ticks := Ticks.new()
var _notes := VBoxContainer.new()
var _good := UiKit.label("", 10)
var _bad := UiKit.label("", 10, UiStyle.color(&"muted"))
var _row := HBoxContainer.new()


## 等級刻痕：總共幾道＝能升到幾級，亮的＝現在幾級。稀有度越高越多道。
class Ticks extends Control:
	const STEP := 3.4
	const TALL := 7.0
	var level := 0
	var most := 0
	var tint := Color.WHITE

	func show_level(p_level: int, p_most: int, p_tint: Color) -> void:
		level = p_level
		most = p_most
		tint = p_tint
		visible = most > 0
		custom_minimum_size = Vector2(most * STEP + 3.0, TALL)
		queue_redraw()

	func _draw() -> void:
		var top := (size.y - TALL) * 0.5
		for i in most:
			var x := 3.0 + i * STEP
			draw_line(Vector2(x, top), Vector2(x - 1.8, top + TALL), tint if i < level else Color(UiStyle.color(&"muted"), 0.45), 1.3, true)


func _init(p_id: StringName = &"", p_right := false) -> void:
	id = p_id
	right = p_right
	add_theme_constant_override(&"separation", -1)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_row.add_theme_constant_override(&"separation", 3)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.add_theme_constant_override(&"separation", -1)
	for text: Label in [_good, _bad]:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = NOTE_WIDTH
		_notes.add_child(text)
	_row.add_child(_title)
	_row.add_child(_ticks)
	add_child(_caption)
	add_child(_row)
	add_child(_notes)
	mouse_entered.connect(func() -> void: hovered.emit())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()


func set_text(caption: String, title: String, empty := false) -> void:
	_caption.text = caption
	_title.text = title
	_title.add_theme_color_override(&"font_color", UiStyle.color(&"muted" if empty else &"ink"))


func set_ticks(level: int, most: int, tint: Color) -> void:
	_ticks.show_level(level, most, tint)


func set_notes(good: String, bad: String) -> void:
	_good.text = good
	_bad.text = bad
	_good.visible = not good.is_empty()
	_bad.visible = not bad.is_empty()


func select(on: bool) -> void:
	_notes.visible = on
	_caption.add_theme_color_override(&"font_color", UiStyle.color(&"accent" if on else &"muted"))
	size = Vector2.ZERO


## 稀有度的顏色只用在刻痕上：一般是字的顏色，孤品是金色。
static func tint_of(part: PartData) -> Color:
	match part.rarity:
		PartData.Rarity.MILITARY:
			return UiStyle.color(&"military")
		PartData.Rarity.UNIQUE:
			return UiStyle.color(&"unique")
	return UiStyle.color(&"ink")


func text_width() -> float:
	return maxf(_caption.get_combined_minimum_size().x, _row.get_combined_minimum_size().x)


## 連線從哪裡出去：名稱那一行的外側。
func port(to_right: bool) -> Vector2:
	var y := _row.position.y + _row.size.y * 0.5
	return position + Vector2(text_width() + GAP if to_right else -GAP, y)
