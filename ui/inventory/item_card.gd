class_name ItemCard
extends Control
## 背包清單的一列（NE-592）：左邊名稱、右邊數字，列與列之間一條細線。選到時整列反白，立刻到位。

signal hovered(card: ItemCard)
signal activated(card: ItemCard)

const ROW_HEIGHT := 31.0
const PADDING := 8.0
const NAME_SIZE := 15
const BADGE_SIZE := 12
const AMOUNT_SIZE := 24
const AMOUNT_SIDE_SIZE := 12
## 大數字的右緣離這一列右緣多遠（右邊留給小數字）。
const AMOUNT_RIGHT := 58.0
const IDLE_ALPHA := 0.78
const DIM_ALPHA := 0.45
const FLASH_TIME := 0.3

var entry: InventoryEntry
var index := 0
var selected := false:
	set(value):
		if value != selected:
			selected = value
			queue_redraw()

var _flash := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(0, ROW_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	material = UiStyle.scan_material()
	mouse_entered.connect(func() -> void: hovered.emit(self))
	set_process(false)


func _ready() -> void:
	add_to_group(UiKit.TEXT_GROUP)


func setup(p_entry: InventoryEntry, p_index: int) -> void:
	entry = p_entry
	index = p_index
	tooltip_text = entry.hint
	queue_redraw()


## 資料更新後閃一下（例如使用消耗品後數量改變）。
func flash() -> void:
	if Settings.get_reduce_ui_motion() or Settings.get_reduce_flashes():
		return
	_flash = 1.0
	set_process(true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		activated.emit(self)
		accept_event()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta / FLASH_TIME)
	if _flash <= 0.0 or not is_visible_in_tree():
		_flash = 0.0
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if entry == null:
		return
	var tint := UiStyle.color(&"on") if selected else UiStyle.color(&"ink")
	var alpha := 1.0 if selected else DIM_ALPHA if entry.dimmed else IDLE_ALPHA
	if selected:
		if not UiFx.on():  # 有漸層的樣式由 UiSelector 畫底，才能滑過去
			draw_rect(Rect2(Vector2.ZERO, size), UiStyle.color(&"accent").lerp(UiStyle.color(&"ink"), _flash))
	else:
		draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), Color(UiStyle.color(&"line"), 0.5 + 0.5 * _flash), 1.0)
	var ink := Color(tint, alpha)
	var middle := size.y * 0.5
	var font := UiStyle.inverse_font() if selected else UiKit.font()  # 深色字在亮底上要粗一級才清楚
	var right := size.x - PADDING
	if not entry.amount.is_empty():
		var baseline := middle + PixelText.cap_height(AMOUNT_SIZE) * 0.5
		PixelText.draw(self, Vector2(right - AMOUNT_RIGHT + PADDING, baseline), entry.amount, AMOUNT_SIZE, ink, true)
		if not entry.amount_side.is_empty():
			PixelText.draw(self, Vector2(right, baseline), entry.amount_side, AMOUNT_SIDE_SIZE, ink if selected else Color(ink, alpha * 0.8), true)
		right -= AMOUNT_RIGHT + PixelText.width(entry.amount, AMOUNT_SIZE)
	elif not entry.subtitle.is_empty():
		var small := UiKit.scaled_size(UiKit.FS_BODY)
		var width := font.get_string_size(entry.subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		draw_string(font, Vector2(right - width, middle + small * 0.38), entry.subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, small, ink)
		right -= width + PADDING
	if not entry.badge.is_empty():
		right -= PixelText.width(entry.badge, BADGE_SIZE) + PADDING
	var name_size := UiKit.scaled_size(NAME_SIZE)
	var title := fit_text(font, entry.title, right - PADDING, name_size)
	draw_string(font, Vector2(PADDING, middle + name_size * 0.36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, ink)
	if not entry.badge.is_empty():
		var x := PADDING * 2.0 + font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
		PixelText.draw(self, Vector2(x, middle + PixelText.cap_height(BADGE_SIZE) * 0.5), entry.badge, BADGE_SIZE, tint if selected else UiStyle.color(&"accent"))


## 文字超過寬度時從尾端截短並加上省略號（只在重畫時算，不每格配置）。
static func fit_text(font: Font, text: String, width: float, font_size: int) -> String:
	if width <= 0.0 or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var keep := text.length()
	while keep > 1 and font.get_string_size(text.left(keep) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		keep -= 1
	return text.left(keep).strip_edges() + "…"
