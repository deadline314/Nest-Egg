class_name SlipHandover
extends RecorderHandover
## 把單子遞給人，或只是舉給他看（NE-614）：和還錄音機同一套手勢，手上換成一張紙。

const PAPER := preload("res://art/items/icons/doc_paid_slip_hd.png")
## 紙在世界裡多高（像素）；手指捏著下緣。
const TALL := 13.0
const PINCH := 4.5
const RAISE_SECONDS := 0.35


func _init() -> void:
	apart = 28.0
	handle_end = 3.0


func _make_body() -> Node2D:
	var sheet := Sprite2D.new()
	sheet.texture = PAPER
	sheet.scale = Vector2.ONE * TALL / PAPER.get_height()
	return sheet


func _hung(palm: Vector2) -> Vector2:
	return palm + Vector2(0.0, -PINCH)


## 舉起來讓他看清楚，再收回去；東西還是她的。
func show_only(seconds: float) -> void:
	raise()
	get_tree().create_timer(RAISE_SECONDS + seconds).timeout.connect(lower)


func raise() -> void:
	_hold_still()
	out_amount = 0.0
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(self, ^"out_amount", 1.0, RAISE_SECONDS)


func lower() -> void:
	var hand := create_tween().set_trans(Tween.TRANS_SINE)
	hand.tween_property(self, ^"out_amount", 0.0, RAISE_SECONDS)
	hand.tween_callback(func() -> void:
		_let_go()
		queue_free())
