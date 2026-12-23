class_name KeyLegend
extends HBoxContainer
## 畫面底部的按鍵說明列：每一項是「按鍵＋動詞」，按鍵名稱跟著目前的裝置與改鍵（NE-512 一致的按鍵提示）。
## 範本沿用 InputBindings.format 的寫法，項目之間用全形空白或兩個以上半形空白分開，例如
## "{ui_up}/{ui_down} 選擇　{ui_accept} 確認"；每項第一個空白前是按鍵，後面是動詞。
## 按鍵只有一個動作（例如 {ui_cancel} 返回）的項目可以用滑鼠點，等同按下那個鍵；畫面因此不必再放重複的「返回」按鈕。
## 按鍵前加「~」表示目前不能用（例如錢不夠時的「~{ui_accept} 改裝」）：這一項變暗、不能點，位置不變。

const _ITEM_SPLIT := "　|\\s{2,}"
const _SINGLE_ACTION := "^\\{(\\w+)\\}$"
const DIM_MARK := "~"
const DIM_ALPHA := 0.4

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
static var _single: RegEx


func _init(initial := "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 6)
	custom_minimum_size.y = Keycap.GLYPH  # 鍵盤與手把一樣高，換裝置時畫面不重排
	template = initial


const CHOICES := [
	"{ui_left}/{ui_right} 選擇　{ui_accept} 確認　{ui_cancel} 返回",
	"{ui_left}/{ui_right} 選択　{ui_accept} 決定　{ui_cancel} 戻る",
	"{ui_left}/{ui_right} Move   {ui_accept} Select   {ui_cancel} Back",
]


## 只有兩三個選擇的畫面（倒下、結算、存檔問題）共用的一列：方向鍵選擇、確認，能取消時再加返回。
static func choices(sideways: bool, can_cancel := false) -> KeyLegend:
	var line: String = CHOICES[maxi(0, StoryLocale.LANGUAGES.find(Story.language))]
	if not can_cancel:
		line = line.left(line.find("{ui_cancel}")).strip_edges()
	return KeyLegend.new(line if sideways else line.replace("{ui_left}/{ui_right}", "{ui_up}/{ui_down}"))


func _ready() -> void:
	InputBindings.bindings_changed.connect(_rebuild)
	InputBindings.device_changed.connect(_on_device_changed)
	_rebuild()


func _on_device_changed(_gamepad: bool, _device: int) -> void:
	_rebuild()


## 依範本拆出的「按鍵、動詞」（按鍵已換成目前的名稱）；測試與朗讀用。
func items() -> Array[PackedStringArray]:
	var result: Array[PackedStringArray] = []
	for item in _raw_items():
		result.append(PackedStringArray([_key_text(item[0]), item[1]]))
	return result


## 按鍵塊裡的字。寫法只有一種：兩個箭頭緊接（↑↓、←→），其他兩個鍵用半形斜線隔開（Q/E）。
static func _key_text(raw: String) -> String:
	return InputBindings.format(raw.trim_prefix(DIM_MARK)).replace("／", "/").replace("↑/↓", "↑↓").replace("←/→", "←→")


## 範本原文拆成「按鍵範本、動詞」（按鍵還是 {動作} 寫法）。
func _raw_items() -> Array[PackedStringArray]:
	var result: Array[PackedStringArray] = []
	if _splitter == null:
		_splitter = RegEx.create_from_string(_ITEM_SPLIT)
	for raw in _splitter.sub(template.strip_edges(), "\n", true).split("\n", false):
		var item := raw.strip_edges()
		if item.is_empty():
			continue
		var cut := item.find(" ")
		result.append(PackedStringArray([item.substr(0, cut) if cut > 0 else item, item.substr(cut + 1).strip_edges() if cut > 0 else ""]))
	return result


## 這一項按鍵若是單一動作就回傳動作名稱（可以點），否則空字串。
static func single_action(key_template: String) -> StringName:
	if _single == null:
		_single = RegEx.create_from_string(_SINGLE_ACTION)
	var found := _single.search(key_template)
	return StringName(found.get_string(1)) if found != null else &""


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
	for raw in _raw_items():
		var item := HBoxContainer.new()
		item.add_theme_constant_override(&"separation", get_theme_constant(&"separation"))
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dimmed := raw[0].begins_with(DIM_MARK)
		item.add_child(Keycap.node(_key_text(raw[0])))
		if not raw[1].is_empty():
			var verb := UiKit.label(raw[1], UiKit.FS_CAPTION, UiStyle.color(&"muted"))
			verb.custom_minimum_size.x = 0
			item.add_child(verb)
		var action := single_action(raw[0])
		if dimmed:
			item.modulate.a = DIM_ALPHA
		elif action != &"":
			item.mouse_filter = Control.MOUSE_FILTER_STOP
			item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			item.gui_input.connect(_on_item_input.bind(action))
			item.mouse_entered.connect(func() -> void: item.modulate = Color(1.3, 1.3, 1.3))
			item.mouse_exited.connect(func() -> void: item.modulate = Color.WHITE)
		add_child(item)


func _on_item_input(event: InputEvent, action: StringName) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or click.pressed:
		return
	accept_event()
	press.bind(action).call_deferred()  # 這次點擊處理完再送出按鍵


## 等同按一下這個動作的鍵（按下再放開），交給畫面原本的按鍵處理。
static func press(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)


## 單行提示（例如「Enter 繼續」「Escape 跳過」）：Label 開頭的按鍵畫成反白塊，按鍵與動詞之間的空白加寬，兩者不相黏。
## secondary＝次要動作（跳過、離開），反白塊暗一階。
static func attach_key(label: Label, action: StringName, secondary := false) -> void:
	label.add_theme_font_override(&"font", spaced_font())
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER  # 反白塊以 Label 中線置中，字也要置中
	label.draw.connect(draw_key.bind(label, action, secondary))


## 本文字型加寬空白（按鍵和動詞之間留出間隙）；按鍵會變動的提示自己接 draw 時用這個字型。
static func spaced_font() -> Font:
	if _spaced_font == null:
		_spaced_font = FontVariation.new()
		_spaced_font.base_font = UiKit.font()
		_spaced_font.spacing_space = KEY_GAP
	return _spaced_font


const KEY_GAP := 6
static var _spaced_font: FontVariation


## 把開頭的按鍵蓋成反白塊（接在 Label.draw 上；label 文字要以按鍵名稱開頭）。
static func draw_key(label: Label, action: StringName, secondary := false) -> void:
	var key := InputBindings.primary_label(action)
	if key.is_empty() or not label.text.begins_with(key):
		return
	var font := label.get_theme_font(&"font")
	var font_size := label.get_theme_font_size(&"font_size")
	var x := 0.0
	var total := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	match label.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_RIGHT:
			x = label.size.x - total
		HORIZONTAL_ALIGNMENT_CENTER:
			x = (label.size.x - total) * 0.5
	var right := x + font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var extent := Keycap.size_of(key)
	var fill := UiStyle.color(&"muted") if secondary else UiStyle.color(&"accent")
	if Keycap.glyph_count(key) > 0:
		# 小圖示蓋在底下寫著的鍵名正中央；墊一個深色圓底，字才不會從空隙露出來。
		var center := Vector2((x + right) * 0.5, label.size.y * 0.5)
		label.draw_circle(center, extent.y * 0.5 + 1.0, UiStyle.color(&"panel"))
		Keycap.draw(label, Rect2(center - extent * 0.5, extent), key, 1.0, 12.0, fill)
		return
	extent.x = maxf(extent.x, right - x + 2.0)
	extent.y = maxf(extent.y, font.get_height(font_size))
	var rect := Rect2(Vector2(right - extent.x, (label.size.y - extent.y) * 0.5), extent)
	Keycap.draw(label, rect, key, 1.0, 12.0, fill)
