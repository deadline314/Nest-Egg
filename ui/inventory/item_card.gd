class_name ItemCard
extends Control
## 背包清單中的一張卡片（NE-512，UI_SYSTEM.md）：深色斜切底（右上、左下 45 度）、左邊一格編號、圖示、名稱、第二行、右上角的狀態籤。
## 選到時左邊的編號格變成項目顏色的實色塊（反白數字）、外框換成項目顏色，淡淡地鋪亮底色；不傾斜、不呼吸、不掃光。
## 空欄位是很淡的外框與灰字。資料更新時閃一下。動畫只在進行中才逐格重繪，看不到時停止。
## 點擊範圍跟著畫面上的斜切外形。「減少動態」時直接到位。

signal hovered(card: ItemCard)
signal activated(card: ItemCard)

const CARD_SIZE := Vector2(232, 44)
const ICON_CELL := Vector2(68, 36)
const LIFT := 2.0
const SHINE_TIME := 0.45
const FLASH_TIME := 0.3
const FILL := Color(0.05, 0.08, 0.12, 0.94)
const FILL_SELECTED := Color(0.08, 0.15, 0.2, 0.97)
## 外框內縮、斜切大小、左邊編號格的寬度。
const FRAME_INSET := 2.0
const CUT := 6.0
const STUB := 14.0

var entry: InventoryEntry
var index := 0
var selected := false:
	set(value):
		if value == selected:
			return
		selected = value
		_animate_selection()

var _lift := 0.0
var _shine := -1.0
var _flash := 0.0
var _tween: Tween
var _breath_time := 0.0


func _ready() -> void:
	add_to_group(UiKit.TEXT_GROUP)
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(func() -> void: hovered.emit(self))
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)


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
	if Settings.get_reduce_ui_motion():
		_lift = 1.0 if selected else 0.0
		_shine = -1.0
		_flash = 0.0
		_breath_time = 0.0
		set_process(false)
		queue_redraw()
		return
	if not is_visible_in_tree():
		set_process(false)
		return
	var busy := false
	var target_lift := 1.0 if selected else 0.0
	if not is_equal_approx(_lift, target_lift):
		_lift = move_toward(_lift, target_lift, delta / UiStyle.duration("snap"))
		busy = true
	if _shine >= 0.0:
		_shine += delta / SHINE_TIME
		busy = true
		if _shine > 1.0:
			_shine = -1.0
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta / FLASH_TIME)
		busy = busy or _flash > 0.0
	queue_redraw()
	if not busy:
		set_process(false)


func _animate_selection() -> void:
	if Settings.get_reduce_ui_motion():
		_lift = 1.0 if selected else 0.0
		_shine = -1.0
		queue_redraw()
		return
	set_process(true)


func _on_visibility_changed() -> void:
	if is_visible_in_tree() and (selected or not is_equal_approx(_lift, 0.0)):
		set_process(true)


## 舊拼貼版面的傾斜；新語言一律水平。
func current_tilt() -> float:
	return 0.0


## 畫面上卡片外框的形狀（本地座標），繪製與點擊判斷共用。
func frame_points() -> PackedVector2Array:
	var rect := Rect2(Vector2.ZERO, CARD_SIZE).grow(-FRAME_INSET)
	return PackedVector2Array([rect.position, Vector2(rect.end.x - CUT, rect.position.y), Vector2(rect.end.x, rect.position.y + CUT),
		rect.end, Vector2(rect.position.x + CUT, rect.end.y), Vector2(rect.position.x, rect.end.y - CUT)])


func _has_point(point: Vector2) -> bool:
	return CollageShapes.contains(frame_points(), point)


func _draw() -> void:
	if entry == null:
		return
	var accent := entry.accent
	var dim := 0.45 if entry.dimmed else 1.0
	var rect := Rect2(Vector2.ZERO, CARD_SIZE)
	var points := frame_points()
	var panel := UiStyle.color(&"panel")
	# 空欄位（沒有名稱的暗卡）只留很淡的外框與編號，不畫成一個實心的空盒子；選到時才浮出來。
	var placeholder := entry.dimmed and entry.title.is_empty() and entry.icon == null
	var fill_alpha := 0.0 if placeholder else 0.5 if entry.dimmed else float(UiStyle.value("frame", "panel_alpha"))
	var fill := Color(panel, fill_alpha).lerp(Color(accent.darkened(0.7), 0.95), 0.35 * _lift)
	var border := Color(UiStyle.color(&"line"), 0.18 if placeholder else 0.5 if entry.dimmed else 1.0).lerp(accent, _lift)
	CollageShapes.draw_shape(self, points, fill, border, 1.0)
	# 左邊的編號格：選到時變成項目顏色的實色塊、數字反白。
	var column := PackedVector2Array([points[0], points[0] + Vector2(STUB, 0), Vector2(points[0].x + STUB, rect.end.y), Vector2(points[0].x, rect.end.y)])
	var clipped := Geometry2D.intersect_polygons(points, column)
	var stub: PackedVector2Array = clipped[0] if not clipped.is_empty() else column
	if _lift > 0.0:
		draw_colored_polygon(stub, Color(accent, _lift))
	var font := UiKit.font()
	var number := "%02d" % (index + 1)
	var number_size := UiKit.scaled_size(8)
	var number_w := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size).x
	var number_color := (Color(UiStyle.color(&"muted"), 0.7 * dim)).lerp(panel, _lift)
	draw_string(font, Vector2(points[0].x + (STUB - number_w) * 0.5, rect.get_center().y + number_size * 0.35), number, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size, number_color)
	var icon_origin := rect.position + Vector2(STUB + 4.0, 0) + (ICON_CELL - _icon_size()) * 0.5
	if entry.icon != null:
		PixelUi.texture(self, entry.icon, icon_origin.floor(), entry.card_icon_scale, Color(1, 1, 1, dim))
	var text_x := rect.position.x + STUB + 4.0 + ICON_CELL.x + 4.0
	# 標題讓出右上角狀態籤的位置；放不下時用省略號結尾（英文名稱較長，不能壓到狀態籤）。
	var badge_right := CARD_SIZE.x - (26.0 if entry.ammo_icon != null else 10.0)
	var title_right := CARD_SIZE.x - 8.0
	if not entry.badge.is_empty():
		var badge_size := UiKit.scaled_size(9)
		title_right = badge_right - (font.get_string_size(entry.badge, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_size).x + 8.0) - 4.0
	var title_size := UiKit.scaled_size(12)
	draw_string(font, Vector2(text_x, rect.position.y + 19.0), fit_text(font, entry.title, title_right - text_x, title_size), HORIZONTAL_ALIGNMENT_LEFT,
			-1, title_size, Color(UiStyle.color(&"ink"), dim))
	draw_string(font, Vector2(text_x, rect.position.y + 34.0), entry.subtitle, HORIZONTAL_ALIGNMENT_LEFT,
			CARD_SIZE.x - text_x - 8.0, UiKit.scaled_size(10), Color(UiStyle.color(&"muted"), dim))
	if entry.ammo_icon != null:
		var ammo_rect := Rect2(rect.position + Vector2(CARD_SIZE.x - 22.0, CARD_SIZE.y - 26.0), AmmoIcons.CELL * 1.3)
		draw_texture_rect(entry.ammo_icon, ammo_rect, false, Color(1, 1, 1, dim))
	if not entry.badge.is_empty():
		_draw_badge(rect.position + Vector2(badge_right, 6.0), entry.badge, entry.badge_color)
	if _flash > 0.0:
		draw_colored_polygon(points, Color(1, 1, 1, 0.18 * _flash))


## 狀態籤（例如「手上」）：實色小塊、右下斜切、深色字；右上角對齊 right_top。
func _draw_badge(right_top: Vector2, text: String, color: Color) -> void:
	var font := UiKit.font()
	var size_px := UiKit.scaled_size(9)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
	# 中文字形比字型的上下緣算出來的大：標籤高度用字級加內距，字用視覺中心置中，筆畫不貼到下緣。
	var box := Rect2(right_top - Vector2(text_size.x + 8.0, 0.0), Vector2(text_size.x + 8.0, size_px + 6.0))
	var cut := 3.0
	draw_colored_polygon(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), Vector2(box.end.x, box.end.y - cut), Vector2(box.end.x - cut, box.end.y), Vector2(box.position.x, box.end.y)]), color)
	draw_string(font, Vector2(box.position.x + 4.0, box.get_center().y + size_px * 0.38), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, UiStyle.color(&"panel"))


func _icon_size() -> Vector2:
	return Vector2(entry.icon.get_size()) * float(entry.card_icon_scale) if entry.icon != null else Vector2.ZERO


## 文字超過寬度時從尾端截短並加上省略號（只在重畫時算，不每格配置）。
static func fit_text(font: Font, text: String, width: float, font_size: int) -> String:
	if width <= 0.0 or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var keep := text.length()
	while keep > 1 and font.get_string_size(text.left(keep) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		keep -= 1
	return text.left(keep).strip_edges() + "…"

