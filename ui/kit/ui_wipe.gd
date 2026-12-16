class_name UiWipe
extends Control
## 面板進場的掃入（NE-512，UI_SYSTEM.md 的「動態」）：一條亮的掃描邊由左往右走過面板，邊的右側用面板底色蓋住、
## 左側露出內容，所以框先在、內容被掃出來、字最後到。疊在所有面板上面（加在畫面根節點的最後），不擋輸入。
## 「減少介面動態」時不掃，直接顯示。每個目標各自的延遲與長度用規範的 enter／move。

var _targets: Array[Control] = []
var _delays := PackedFloat32Array()
var _lengths := PackedFloat32Array()
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## 開始掃入：targets 依序，每個比前一個晚 stagger 秒。
func play(targets: Array[Control], stagger: float) -> void:
	_targets = targets
	_delays.resize(targets.size())
	_lengths.resize(targets.size())
	for i in targets.size():
		_delays[i] = stagger * i
		_lengths[i] = UiStyle.duration("enter") if i == 0 else UiStyle.duration("move")
	_time = 0.0
	var reduce := Settings.get_reduce_ui_motion()
	visible = not reduce
	set_process(not reduce)
	queue_redraw()


func is_playing() -> bool:
	return is_processing()


func _process(delta: float) -> void:
	_time += delta
	var done := true
	for i in _targets.size():
		if _time < _delays[i] + _lengths[i]:
			done = false
	if done:
		set_process(false)
		visible = false
	queue_redraw()


func _draw() -> void:
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var body := Color(UiStyle.color(&"panel"), 0.97)
	var accent := UiStyle.color(&"accent")
	for i in _targets.size():
		var target := _targets[i]
		if not is_instance_valid(target) or not target.is_visible_in_tree():
			continue
		var t := clampf((_time - _delays[i]) / maxf(0.01, _lengths[i]), 0.0, 1.0)
		if t >= 1.0:
			continue
		t = 1.0 - pow(1.0 - t, 3.0)  # 三次方緩出：一開始快、到位時輕輕停
		var rect := to_local * target.get_global_rect()
		var edge := rect.position.x + rect.size.x * t
		draw_rect(Rect2(Vector2(edge, rect.position.y), Vector2(rect.end.x - edge, rect.size.y)), body)
		draw_line(Vector2(edge, rect.position.y), Vector2(edge, rect.end.y), accent, 2.0)
		# 掃描邊後面一小段淡淡的殘光。
		draw_rect(Rect2(Vector2(edge - 10.0, rect.position.y), Vector2(10.0, rect.size.y)), Color(accent, 0.12))
