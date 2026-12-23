class_name RadioCard
extends PanelContainer
## 通訊對話（NE-274、NE-592）：畫面下方置中的一句話——反白的講者名字，右邊是內文，後面一片暗暈，沒有框也沒有頭像。
## 純外觀：不排隊、不計時、不碰劇情；對話層把名字與內文塞進來就好。
## 一出現就是這一句需要的大小（逐字顯示時不會中途長高），長句之後接短句會縮回去。

const GAP := 8.0
const NAME_SIZE := 16
const PADDING := Vector4(8, 5, 8, 5)

var name_label: Label
## 內文與「按哪個鍵繼續」由對話層加在這裡。
var column: VBoxContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", UiStyle.shade_box(0.86, PADDING))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", int(GAP))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	name_label = name_block()
	row.add_child(name_label)
	column = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	minimum_size_changed.connect(_fit.call_deferred)


## 講者的名字：反白塊、深色像素字；所有對話共用。
static func name_block() -> Label:
	var label := UiKit.pixel("", NAME_SIZE, UiStyle.color(&"panel"))
	label.add_theme_stylebox_override(&"normal", UiStyle.block(UiStyle.color(&"accent"), Vector4(4, 0, 4, 0)))
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return label


## 內文以外固定占掉的寬度（對話層用它算內文可以多寬）。
func side_width() -> float:
	return PADDING.x + PADDING.z + GAP + name_label.get_combined_minimum_size().x


## 內文從兩行變回一行時，把面板縮回去（獨立擺放的面板不會自己縮）。
func _fit() -> void:
	size.y = get_combined_minimum_size().y
