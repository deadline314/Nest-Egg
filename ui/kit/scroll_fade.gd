class_name ScrollFade
extends MarginContainer
## 捲動區塊的上下緣漸隱：下面還有內容時下緣淡出，捲過之後上緣也淡出，字不會被框硬切一半。
## 用法：`ScrollFade.wrap(scroll)`，把 scroll 換成包著它的 ScrollFade（版面與尺寸設定沿用）。
## 做法是 clip_children：這個節點畫一張上下透明的遮罩，子節點只在遮罩不透明處顯示，不用知道背景顏色。

## 漸隱的高度（畫面座標，640×360 設計尺寸）。
const FADE := 16.0

var _scroll: ScrollContainer


static func wrap(scroll: ScrollContainer) -> ScrollFade:
	var fade := ScrollFade.new()
	if scroll == null:
		push_error("[ScrollFade] 沒有指定捲動區塊，漸隱停用")
		return fade
	var parent := scroll.get_parent()
	fade.custom_minimum_size = scroll.custom_minimum_size
	fade.size_flags_horizontal = scroll.size_flags_horizontal
	fade.size_flags_vertical = scroll.size_flags_vertical
	var index := scroll.get_index() if parent != null else 0
	if parent != null:
		parent.remove_child(scroll)
	fade.add_child(scroll)  # 先放進來再進場景樹，_ready 才找得到它
	if parent != null:
		parent.add_child(fade)
		parent.move_child(fade, index)
	return fade


func _init() -> void:
	clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	for child in get_children():
		if child is ScrollContainer:
			_scroll = child
	if _scroll == null:
		push_error("[ScrollFade] %s：底下沒有 ScrollContainer，漸隱停用" % get_path())
		return
	var bar := _scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_value: float) -> void: queue_redraw())
	bar.changed.connect(queue_redraw)
	resized.connect(queue_redraw)


func _draw() -> void:
	var top := 0.0
	var bottom := 0.0
	if _scroll != null:
		var bar := _scroll.get_v_scroll_bar()
		top = FADE if bar.value > 0.5 else 0.0
		bottom = FADE if bar.value < bar.max_value - bar.page - 0.5 else 0.0
	var w := size.x
	var h := size.y
	var clear := Color(1, 1, 1, 0)
	# 三段：上緣淡入、中間不透明、下緣淡出。
	var stops := [[0.0, clear if top > 0.0 else Color.WHITE], [top, Color.WHITE], [h - bottom, Color.WHITE], [h, clear if bottom > 0.0 else Color.WHITE]]
	for i in stops.size() - 1:
		var y0: float = stops[i][0]
		var y1: float = stops[i + 1][0]
		if y1 <= y0:
			continue
		draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]),
			PackedColorArray([stops[i][1], stops[i][1], stops[i + 1][1], stops[i + 1][1]]))
