class_name Keycap
extends RefCounted
## 按鍵（NE-592）：所有「按哪個鍵」共用一個畫法——深色底、一圈細框、亮的像素字（NE-639，選單上不留色塊）。
## 手把的四顆主按鈕與十字鍵畫成小圖示：四個圓點排成菱形，要按的那顆放大填滿、裡面寫字母；十字鍵亮起要按的那一邊。
## 鍵鼠顯示目前綁定的按鍵名，手把顯示按鈕名，名稱由 InputBindings.primary_label 決定，切換裝置時跟著換。
## 自繪用 size_of／draw；控制項用 node；一行字開頭的按鍵（「Enter 繼續」）見 KeyLegend.attach_key。

## 手把小圖示的邊長，以及相鄰兩個之間的空隙。
const GLYPH := 22.0
const GLYPH_GAP := 2.0
const DOT := 1.9
const DOT_REACH := 8.6
const PRESSED := 6.3
const PRESSED_REACH := 4.5
const ARM := 6.0
const DIM := 0.45
## 細框比字暗。
const EDGE := 0.6
const KEY_META := &"key"
const SIDES: Dictionary[int, Vector2] = {
	JOY_BUTTON_A: Vector2.DOWN, JOY_BUTTON_B: Vector2.RIGHT, JOY_BUTTON_X: Vector2.LEFT, JOY_BUTTON_Y: Vector2.UP,
	JOY_BUTTON_DPAD_DOWN: Vector2.DOWN, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT, JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_UP: Vector2.UP,
}


static func size_of(label: String, design := 12.0) -> Vector2:
	var count := glyph_count(label)
	if count > 0:
		return Vector2(GLYPH * count + GLYPH_GAP * (count - 1), GLYPH)
	var pad := Vector2(UiStyle.value("keycap", "pad_x"), UiStyle.value("keycap", "pad_y"))
	var height := PixelText.cap_height(design) + 6.0 + pad.y * 2.0  # 上下各三格，p、g 的尾巴才不會掉出去
	return Vector2(maxf(PixelText.width(label, design) + pad.x * 2.0, height), height)


## 在 rect 畫一個按鍵，字置中。
static func draw(canvas: CanvasItem, rect: Rect2, label: String, alpha := 1.0, design := 12.0, fill := UiStyle.color(&"accent")) -> void:
	var count := glyph_count(label)
	if count > 0:
		_draw_glyphs(canvas, rect.get_center() - Vector2((count - 1) * (GLYPH + GLYPH_GAP) * 0.5, 0.0), _buttons(label), Color(fill, alpha), design)
		return
	canvas.draw_rect(rect, Color(UiStyle.color(&"panel"), alpha))
	canvas.draw_rect(rect.grow(-0.5), Color(fill, alpha * EDGE), false, 1.0)
	_draw_text(canvas, rect.get_center(), label, design, Color(fill, alpha))


static func node(label: String) -> Control:
	if glyph_count(label) > 0:
		return _Glyph.new(label)
	var cap := PanelContainer.new()
	cap.set_meta(KEY_META, label)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := UiStyle.block(UiStyle.color(&"panel"), Vector4(UiStyle.value("keycap", "pad_x"), 0, UiStyle.value("keycap", "pad_x"), 0))
	box.set_border_width_all(1)
	box.border_color = Color(UiStyle.color(&"accent"), EDGE)
	cap.add_theme_stylebox_override(&"panel", box)
	cap.add_child(UiKit.pixel(label, 12, UiStyle.color(&"accent")))
	return cap


## 換裝置或改鍵後把原地的一個按鍵換成新名稱（文字塊與小圖示是不同的節點）。
static func renew(cap: Control, label: String) -> Control:
	var fresh := node(label)
	for meta in cap.get_meta_list():
		if meta != KEY_META:
			fresh.set_meta(meta, cap.get_meta(meta))
	cap.add_sibling(fresh)
	cap.get_parent().remove_child(cap)
	cap.queue_free()
	return fresh


## 這個按鍵節點寫的是哪個鍵。
static func text_of(cap: Node) -> String:
	return str(cap.get_meta(KEY_META, ""))


## 這個名稱要畫幾個小圖示；0 代表照一般的按鍵塊寫字。十字鍵的幾個方向（「↑↓」「←/→」）畫在同一個十字上。
static func glyph_count(label: String) -> int:
	var buttons := _buttons(label)
	return 0 if buttons.is_empty() else 1 if _is_direction(buttons[0]) else buttons.size()


## 名稱裡的每一顆按鈕；有任何一顆不是主按鈕或十字鍵、或兩種混在一起，就回傳空的。
static func _buttons(label: String) -> Array[int]:
	var out: Array[int] = []
	if not InputBindings.using_gamepad:
		return out
	for letter in label.replace("/", ""):
		var button := InputBindings.pad_button(letter)
		if button == JOY_BUTTON_INVALID or (not out.is_empty() and _is_direction(button) != _is_direction(out[0])):
			out.clear()
			return out
		out.append(button)
	return out


static func _is_direction(button: int) -> bool:
	return InputBindings.PAD_ARROWS.has(button)


static func _draw_glyphs(canvas: CanvasItem, center: Vector2, buttons: Array[int], tint: Color, design: float) -> void:
	var dim := Color(tint, tint.a * DIM)
	if _is_direction(buttons[0]):
		var half := ARM * 0.5
		canvas.draw_rect(Rect2(center - Vector2(half, half), Vector2(ARM, ARM)), dim)
		for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var lit := buttons.any(func(button: int) -> bool: return SIDES[button] == side)
			canvas.draw_rect(Rect2(center + side * ARM - Vector2(half, half), Vector2(ARM, ARM)), tint if lit else dim)
		return
	for button in buttons:
		for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			if side != SIDES[button]:
				canvas.draw_circle(center + side * DOT_REACH, DOT, dim)
		var at := center + SIDES[button] * PRESSED_REACH
		canvas.draw_circle(at, PRESSED, tint)
		_draw_text(canvas, at, InputBindings.pad_label(button), design, Color(UiStyle.color(&"panel"), tint.a))
		center.x += GLYPH + GLYPH_GAP


static func _draw_text(canvas: CanvasItem, center: Vector2, text: String, design: float, tint: Color) -> void:
	var at := center + Vector2(-PixelText.width(text, design), PixelText.cap_height(design)) * 0.5
	PixelText.draw(canvas, at, text, design, tint)


## 控制項版的小圖示。
class _Glyph extends Control:
	var _label := ""

	func _init(label: String) -> void:
		_label = label
		set_meta(KEY_META, label)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		custom_minimum_size = Keycap.size_of(label)

	func _draw() -> void:
		Keycap.draw(self, Rect2(Vector2.ZERO, size), _label)
