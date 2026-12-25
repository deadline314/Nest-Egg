class_name UiPanel
extends PanelContainer
## 一段有標題的內容（NE-592）：像素大字標題，下面是內容；沒有框、沒有底板。內容請加進 body。
##   panel：疊在別的畫面上的對話框——後面一片暗暈。
##   open：整頁選單或別的面板裡的一段內容——什麼底都沒有，標題只有一行小字。

const LOOK_PANEL := &"panel"
const LOOK_OPEN := &"open"
const TITLE_SIZE := 24
const PADDING := Vector4(14, 10, 14, 10)
## 疊在別的文字與發亮的招牌上，暗暈中間要完全不透。
const SHADE := 1.0

var body: VBoxContainer
var look: StringName = LOOK_PANEL
var _title_label: Label


func _init(title := "", tint := Color.TRANSPARENT, p_look: StringName = LOOK_PANEL) -> void:
	look = p_look
	add_theme_stylebox_override(&"panel", _box())
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	add_child(column)
	if title != "":
		var small := look == LOOK_OPEN and tint.a <= 0.0
		_title_label = UiKit.page_name(title) if small else UiKit.pixel(title, TITLE_SIZE, UiStyle.color(&"accent") if tint.a <= 0.0 else tint)
		if tint.a <= 0.0 and not small:
			_title_label.material = UiStyle.title_material()
		column.add_child(_title_label)
	body = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 6)
	column.add_child(body)


## 會動的樣式整頁已經有不透的背景，對話框不再加一塊暗底（看起來就是一個方框）。
func _box() -> StyleBox:
	if look == LOOK_OPEN:
		return UiStyle.empty_box()
	return UiStyle.empty_box(PADDING) if UiFx.on() else UiStyle.shade_box(SHADE, PADDING)


func set_title(title: String) -> void:
	if _title_label != null:
		_title_label.text = title
