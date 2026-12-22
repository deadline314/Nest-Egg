class_name UiPanel
extends PanelContainer
## 帶標題的面板（NE-511／NE-512 的三層字）。內容請加進 body。三種樣子：
##   panel：一般面板——標題字＋右側外文小標＋分隔線（預設，舊畫面沿用）。
##   nav：整頁選單的導覽欄——沒有方框，只有左緣一條重點邊；外文小標在上、粗的窄體大標題在下，下面一條帶刻度的細線。
##   page：整頁選單的內容區——沒有外框，深色底往右淡出；標題是一小段實色色帶（反白字、右端斜切），長度跟著字。
##   open：放在別的面板或整頁畫面裡的一段內容——沒有底也沒有框，只有標題與分隔線（框裡不再套框）。

const LOOK_PANEL := &"panel"
const LOOK_NAV := &"nav"
const LOOK_PAGE := &"page"
const LOOK_OPEN := &"open"
## nav 的大標題字級（畫面像素）與 page 標題帶的高度。
const NAV_TITLE_SIZE := 26
const BAND_HEIGHT := 20.0
const BAND_WIDTH := 96.0

var body: VBoxContainer
var look: StringName = LOOK_PANEL
var accent := Palette.CYAN
var _title_label: Label
var _kicker := ""


func _init(title: String = "", p_accent: Color = Palette.CYAN, kicker := "", p_look: StringName = LOOK_PANEL) -> void:
	accent = p_accent
	look = p_look
	_kicker = kicker.to_upper()
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	add_child(column)
	match look:
		LOOK_NAV:
			add_theme_stylebox_override(&"panel", _margins(StyleBoxEmpty.new(), 14, 4, 0, 8))
			if not _kicker.is_empty():
				column.add_child(UiKit.styled(_kicker, &"label", UiStyle.color(&"muted")))
			if title != "":
				_title_label = UiKit.label(title, NAV_TITLE_SIZE, UiStyle.color(&"ink"))
				_title_label.add_theme_font_override(&"font", UiStyle.heavy_font())
				column.add_child(_title_label)
			var rule := Control.new()
			rule.custom_minimum_size = Vector2(0, 8)
			rule.draw.connect(_draw_rule.bind(rule))
			column.add_child(rule)
		LOOK_PAGE:
			var box := UiTheme.surface(Color.TRANSPARENT, Color(UiStyle.color(&"panel"), 0.9), 12)
			box.border_width = 0
			box.border = Color.TRANSPARENT
			box.fill_fade = 0.7
			box.margins(14, 8, 14, 12)
			add_theme_stylebox_override(&"panel", box)
			if title != "":
				var band := PanelContainer.new()
				band.add_theme_stylebox_override(&"panel", _band_box())
				band.custom_minimum_size = Vector2(BAND_WIDTH, BAND_HEIGHT)
				band.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				column.add_child(band)
				var row := HBoxContainer.new()
				band.add_child(row)
				_title_label = UiKit.label(title, UiKit.FS_BODY + 3, UiStyle.color(&"panel"))
				_title_label.add_theme_font_override(&"font", UiStyle.heavy_font())
				_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(_title_label)
				if not _kicker.is_empty():
					var tag := UiKit.styled(_kicker, &"label", Color(UiStyle.color(&"panel"), 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
					tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					row.add_child(tag)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 4)
			column.add_child(gap)
		_:
			if look == LOOK_OPEN:
				add_theme_stylebox_override(&"panel", _margins(StyleBoxEmpty.new(), 14, 4, 14, 4))
			else:
				var box := UiTheme.surface(accent)
				box.margins(14, 10, 14, 10)
				add_theme_stylebox_override(&"panel", box)
			if title != "":
				var header := HBoxContainer.new()
				header.add_theme_constant_override(&"separation", 8)
				column.add_child(header)
				_title_label = UiKit.label(title, UiKit.FS_BODY, accent)
				_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				header.add_child(_title_label)
				if not _kicker.is_empty():
					var tag := UiKit.styled(_kicker, &"label", UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
					tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					header.add_child(tag)
				var divider := UiDivider.new()
				divider.color = Color(accent, 0.5)
				column.add_child(divider)
	body = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 6 if look != LOOK_NAV else 2)
	column.add_child(body)


func set_title(title: String) -> void:
	if _title_label != null:
		_title_label.text = title


func _draw() -> void:
	if look == LOOK_NAV:
		# 導覽欄左緣的重點邊：上段亮、往下淡出。
		draw_line(Vector2(0.5, 0), Vector2(0.5, size.y * 0.45), accent, 1.0)
		draw_line(Vector2(0.5, size.y * 0.45), Vector2(0.5, size.y), Color(accent, 0.25), 1.0)
		draw_rect(Rect2(-1.0, 0, 3.0, 14.0), accent)


## 大標題下的細線：一段亮色、其餘暗，帶等距小刻度（像量尺）。
func _draw_rule(rule: Control) -> void:
	var y := rule.size.y * 0.5
	var w := rule.size.x
	rule.draw_line(Vector2(0, y), Vector2(w, y), Color(UiStyle.color(&"line"), 0.9), 1.0)
	rule.draw_line(Vector2(0, y), Vector2(minf(48.0, w), y), accent, 2.0)
	var x := 56.0
	while x < w:
		rule.draw_line(Vector2(x, y - 2.0), Vector2(x, y), Color(UiStyle.color(&"muted"), 0.5), 1.0)
		x += 8.0


func _band_box() -> StyleBox:
	var box := ChamferBox.make(accent, Color.TRANSPARENT, 8, 0)
	box.corners = ChamferBox.Corner.TR
	box.margins(8, 1, 14, 1)
	return box


static func _margins(box: StyleBox, left: float, top: float, right: float, bottom: float) -> StyleBox:
	box.content_margin_left = left
	box.content_margin_top = top
	box.content_margin_right = right
	box.content_margin_bottom = bottom
	return box
