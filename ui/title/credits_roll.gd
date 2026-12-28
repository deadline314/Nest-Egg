class_name CreditsRoll
extends Control
## 製作名單（ST-99）：在主選單的天光右邊往上跑，跑完或跳過就發出 finished。內容在 data/ui/credits.json。
## 名字分兩欄；上下兩端淡掉，不壓到屋頂。people 空著（還沒有製作人名字）就沒有那一段。

signal finished

const PATH := "res://data/ui/credits.json"
const AREA := Rect2(420, 24, 212, 254)
const SPEED := 52.0            ## 每秒幾個畫面像素
const EDGE := 34.0             ## 上下兩端多寬慢慢看不見
const GAP := 22
const LEAVE := 0.6

var _column := VBoxContainer.new()
var _rows: Array[Control] = []
var _over := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = AREA.position
	size = AREA.size
	clip_contents = true
	_column.custom_minimum_size.x = AREA.size.x
	_column.add_theme_constant_override(&"separation", 3)
	add_child(_column)
	var data := read()
	for group: Dictionary in data.get("people", []) + data.get("groups", []):
		_add_group(group)
	_column.position.y = AREA.size.y
	_fade_edges()


static func read() -> Dictionary:
	var file := load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if file != null and file.data is Dictionary:
		return file.data
	push_error("[CreditsRoll] 讀不到名單 %s，直接到選單" % PATH)
	return {}


func seconds() -> float:
	return (AREA.size.y + _column.get_combined_minimum_size().y) / SPEED


func _add_group(group: Dictionary) -> void:
	if _column.get_child_count() > 0:
		var space := Control.new()
		space.custom_minimum_size.y = GAP
		_column.add_child(space)
	_add_row([_words(group["role"])], UiKit.FS_BODY, UiStyle.color(&"muted"))
	var names: Array = group["names"]
	var wide := names.size() < 6
	for i in range(0, names.size(), 1 if wide else 2):
		_add_row(names.slice(i, i + (1 if wide else 2)), UiKit.FS_CAPTION, UiStyle.color(&"ink"))
	if group.has("after"):
		_add_row([_words(group["after"])], UiKit.FS_CAPTION, UiStyle.color(&"muted"))


func _add_row(texts: Array, font_size: int, color: Color) -> void:
	var row := HBoxContainer.new()
	for text: String in texts:
		var label := UiKit.label(text, font_size, color)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size.x = AREA.size.x / 2.0 - 2.0 if texts.size() > 1 else AREA.size.x
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(label)
	_column.add_child(row)
	_rows.append(row)


static func _words(text: Dictionary) -> String:
	return str(text.get(Story.language, text["zh"]))


func _process(delta: float) -> void:
	if _over:
		return
	_column.position.y -= SPEED * delta
	_fade_edges()
	if _column.position.y + _column.size.y < 0.0:
		_end(0.0)


func _fade_edges() -> void:
	for row in _rows:
		var middle := _column.position.y + row.position.y + row.size.y * 0.5
		row.modulate.a = smoothstep(0.0, EDGE, middle) * smoothstep(AREA.size.y, AREA.size.y - EDGE, middle)


func skip() -> void:
	_end(LEAVE)


func _end(fade: float) -> void:
	if _over:
		return
	_over = true
	if fade > 0.0:
		var out := create_tween()
		out.tween_property(self, ^"modulate:a", 0.0, fade)
		await out.finished
	finished.emit()
	queue_free()
