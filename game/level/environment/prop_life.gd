class_name PropLife
extends Timer
## 擺設平常自己會動的樣子（BG-151）：電弧跳一下、螢幕花一下、吊著的東西被風推一下。
## 整個關卡共用這一個計時器，一次只挑畫面裡的一件，間隔不固定，所以不會每件同時動；畫面裡沒有這種東西就什麼都不做。
## 每一種多久可以再動一次寫在 data/environment/prop_impacts.json 的 idle（最短、最長秒數）。

## 兩件之間隔幾秒。
const GAP := Vector2(0.9, 2.2)
## 畫面外多少像素以內也算看得到（光會照進畫面）。
const MARGIN := 24.0


func _ready() -> void:
	one_shot = true
	timeout.connect(_next)
	start(randf_range(GAP.x, GAP.y))


func _next() -> void:
	start(randf_range(GAP.x, GAP.y))
	if Settings.get_reduce_ui_motion():
		return
	var viewport := get_viewport()
	var view := (viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()).grow(MARGIN)
	var ready: Array[PropImpact] = []
	for node in get_tree().get_nodes_in_group(PropImpact.LIVELY):
		var part := node as PropImpact
		if part != null and part.can_stir(view):
			ready.append(part)
	if not ready.is_empty():
		(ready.pick_random() as PropImpact).stir()
