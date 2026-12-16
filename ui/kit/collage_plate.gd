class_name CollagePlate
extends Control
## 畫面大標題的底（NE-512，UI_SYSTEM.md 的三層字）：不放底板，只在標題左邊一條重點色的粗邊、下面一條細線，
## 細線左端一段重點色。開啟畫面時淡入並往右滑一小段（intro）；之後完全靜態、不重畫。「減少動態」時直接到位。
## tilt_degrees、skew、cut、fill 是舊拼貼版面的欄位，保留讓呼叫端不用改，但不再有作用。

const INTRO_TIME := 0.22
const INTRO_SLIDE := 12.0

## 傾斜（度）、斜切量與右上角切角（像素）。
var tilt_degrees := 0.0
var skew := 18.0
var cut := 12.0
var fill := Color(0.035, 0.06, 0.085, 0.94)
var neon := Palette.CYAN

var _intro := 1.0
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


## 從左邊斜切進來。
func intro(delay := 0.0) -> void:
	if _tween != null:
		_tween.kill()
	if Settings.get_reduce_ui_motion() or not is_inside_tree():
		_set_intro(1.0)
		return
	_set_intro(0.0)
	_tween = create_tween()
	UiStyle.ease_tween(_tween.tween_method(_set_intro, 0.0, 1.0, INTRO_TIME).set_delay(delay), &"out")


func intro_amount() -> float:
	return _intro


func _set_intro(value: float) -> void:
	_intro = value
	modulate.a = clampf(value * 1.5, 0.0, 1.0)
	queue_redraw()


func plate_points() -> PackedVector2Array:
	var rect := Rect2(Vector2(-INTRO_SLIDE * (1.0 - _intro), 0.0), size)
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _draw() -> void:
	var x := -INTRO_SLIDE * (1.0 - _intro)
	draw_rect(Rect2(x, 4.0, 3.0, size.y - 10.0), neon)
	draw_line(Vector2(x, size.y - 1.0), Vector2(x + size.x, size.y - 1.0), Color(UiStyle.color(&"line"), 0.9), 1.0)
	draw_rect(Rect2(x, size.y - 2.0, minf(36.0, size.x), 2.0), neon)
