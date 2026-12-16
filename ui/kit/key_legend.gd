class_name KeyLegend
extends HBoxContainer
## 畫面底部的按鍵說明列：每一項是「按鍵帽＋動詞」，按鍵名稱跟著目前的裝置與改鍵（NE-512 一致的按鍵提示）。
## 範本沿用 InputBindings.format 的寫法，項目之間用全形空白或兩個以上半形空白分開，例如
## "{ui_up}/{ui_down} 選擇　{ui_accept} 確認"；每項第一個空白前是按鍵，後面是動詞。

const _ITEM_SPLIT := "　|\\s{2,}"

## 目前的範本（不含按鍵名稱）；設定後立刻重排。
var template := "":
	set(value):
		if template == value:
			return
		template = value
		_rebuild()

## 整列的純文字（唯讀；和舊的文字提示同樣的寫法，測試與朗讀用）。
var text: String:
	get:
		return plain_text()

static var _splitter: RegEx


func _init(initial := "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 6)
	template = initial


func _ready() -> void:
	InputBindings.bindings_changed.connect(_rebuild)
	InputBindings.device_changed.connect(_on_device_changed)
	_rebuild()


func _on_device_changed(_gamepad: bool, _device: int) -> void:
	_rebuild()


## 依範本拆出的「按鍵、動詞」（按鍵已換成目前的名稱）；測試與朗讀用。
func items() -> Array[PackedStringArray]:
	var result: Array[PackedStringArray] = []
	if _splitter == null:
		_splitter = RegEx.create_from_string(_ITEM_SPLIT)
	for raw in _splitter.sub(template.strip_edges(), "\n", true).split("\n", false):
		var item := raw.strip_edges()
		if item.is_empty():
			continue
		var cut := item.find(" ")
		var key := InputBindings.format(item.substr(0, cut) if cut > 0 else item)
		var verb := item.substr(cut + 1).strip_edges() if cut > 0 else ""
		result.append(PackedStringArray([key, verb]))
	return result


## 整列的純文字（例如「Tab 關閉　Q/E 分頁」）。
func plain_text() -> String:
	var parts := PackedStringArray()
	for item in items():
		parts.append(" ".join(item).strip_edges())
	return "　".join(parts)


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for item in items():
		add_child(keycap(item[0]))
		if not item[1].is_empty():
			var verb := UiKit.label(item[1], UiKit.FS_CAPTION, UiStyle.color(&"muted"))
			verb.custom_minimum_size.x = 0
			add_child(verb)


## 和世界提示同樣的按鍵帽（Keycap 的色彩與切角）。
static func keycap(label: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var box := ChamferBox.make(UiStyle.keycap_color("fill"), UiStyle.keycap_color("edge"), int(UiStyle.value("keycap", "cut")))
	box.corners = ChamferBox.Corner.BR
	box.margins(4, 0, 4, 0)
	cap.add_theme_stylebox_override(&"panel", box)
	cap.add_child(UiKit.label(label, UiKit.FS_CAPTION, UiStyle.color(&"ink")))
	return cap
