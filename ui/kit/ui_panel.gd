class_name UiPanel
extends PanelContainer
## 帶標題帶的面板：頂端一條標題（標題字＋右側的外文小標＋分隔線），下方是內容區（NE-511 的三層字）。
## 內容請加進 body。外文小標是儀表的刻字，可省略。

var body: VBoxContainer
var _title_label: Label


func _init(title: String = "", accent: Color = Palette.CYAN, kicker := "") -> void:
	var box := UiTheme.surface(accent)
	box.margins(14, 10, 14, 10)
	add_theme_stylebox_override(&"panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	add_child(column)
	if title != "":
		var header := HBoxContainer.new()
		header.add_theme_constant_override(&"separation", 8)
		column.add_child(header)
		_title_label = UiKit.label(title, UiKit.FS_BODY, accent)
		_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(_title_label)
		if not kicker.is_empty():
			var tag := UiKit.styled(kicker.to_upper(), &"label", UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			header.add_child(tag)
		var divider := UiDivider.new()
		divider.color = Color(accent, 0.5)
		column.add_child(divider)
	body = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 6)
	column.add_child(body)


func set_title(title: String) -> void:
	if _title_label != null:
		_title_label.text = title
