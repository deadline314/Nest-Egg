class_name ShopWare
extends CounterWeight
## 櫃台上買賣的一件東西：立著的一支針、一顆護盾電池。影子照自己的輪廓落在桌面上，貼著邊最深，拿起來就離遠變淡。
## 圖是道具的大圖，斜著畫的先轉正。

const SLIDE := 13.0

## 圖轉多少才是正的（弧度）、整張圖畫多大。
var turn := 0.0
var wide := 66.0
## 桌面上該在的位置；沒被拿著時自己滑過去。
var place := Vector2.ZERO
var held := false


func dress(texture: Texture2D, entry: Dictionary) -> void:
	setup(texture, entry)
	turn = deg_to_rad(float(entry["turn"]))
	wide = float(entry["art"])
	_size = Vector2(entry["width"], entry["tall"])
	_base = float(entry["width"]) * float(entry["base"])
	_fit_box()


func _process(delta: float) -> void:
	super(delta)
	if not held:
		position = place if Settings.get_reduce_ui_motion() else position.lerp(place, 1.0 - exp(-SLIDE * delta))


func _draw() -> void:
	if _texture == null:
		return
	var upright := _frame() * Transform2D(turn, Vector2(0.0, _base - _size.y * 0.5))
	var onto := upright.translated(Vector2(0.0, RISE * _up))   # 影子留在桌面上
	var rect := Rect2(Vector2.ONE * -wide * 0.5, Vector2.ONE * wide)
	for tap in MatShadow.taps():
		draw_set_transform_matrix(onto.translated(Vector2(tap.x, tap.y) * (1.0 + 2.2 * _up)))
		draw_texture_rect(_texture, rect, false, MatShadow.ink(tap, 1.0 - 0.5 * _up))
	draw_set_transform_matrix(upright)
	draw_texture_rect(_texture, rect, false, CounterScreen.DIM * (1.12 if near else 1.0))
