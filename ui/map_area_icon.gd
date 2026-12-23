class_name MapAreaIcon
extends Control
## 世界地圖區域節點上的小圖示（當舖、屋頂、街道、倉庫、麵攤、電話亭、室內、工廠）。
## 種類由關卡 id（去掉章節前綴，例如 ch1_pawnshop → pawnshop）依序比對 KINDS 的關鍵字，先對到的算；
## 新地點的名稱對不上時在 KINDS 加一行，全都對不上畫成室內。
## 線條畫成 1 像素，顏色跟節點的文字一致。

const SIZE := Vector2(10, 10)
const KINDS := [
	["factory", &"factory"], ["recording", &"building"], ["pawnshop", &"shop"], ["prologue", &"shop"],
	["roof", &"roof"], ["stall", &"noodle"], ["booth", &"phone"], ["phone", &"phone"],
	["warehouse", &"warehouse"], ["vault", &"warehouse"], ["loading", &"warehouse"], ["archive", &"warehouse"],
	["street", &"street"], ["alley", &"street"], ["market", &"street"], ["plaza", &"street"],
	["overpass", &"street"], ["outside", &"street"], ["homefront", &"street"],
]

var kind: StringName = &""
var color := UiStyle.color(&"ink")


static func kind_for(data: LevelData) -> StringName:
	if data == null:
		return &""
	var id := String(data.id)
	for pair: Array in KINDS:
		if id.contains(pair[0]):
			return pair[1]
	return &"building"


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := color
	match kind:
		&"shop":  # 雨棚加櫥窗
			draw_polyline(PackedVector2Array([Vector2(0, 4), Vector2(2, 1), Vector2(8, 1), Vector2(10, 4), Vector2(0, 4)]), c, 1.0)
			draw_rect(Rect2(1.5, 5.5, 7, 4), c, false, 1.0)
		&"roof":  # 屋頂加天線
			draw_polyline(PackedVector2Array([Vector2(0, 6), Vector2(5, 2), Vector2(10, 6)]), c, 1.0)
			draw_line(Vector2(7.5, 3.5), Vector2(7.5, 0), c, 1.0)
			draw_line(Vector2(2, 6), Vector2(2, 10), c, 1.0)
			draw_line(Vector2(8, 6), Vector2(8, 10), c, 1.0)
		&"street":  # 路燈
			draw_line(Vector2(3, 10), Vector2(3, 1), c, 1.0)
			draw_line(Vector2(3, 1), Vector2(8, 1), c, 1.0)
			draw_rect(Rect2(7, 2, 2, 2), c)
			draw_line(Vector2(0, 9.5), Vector2(10, 9.5), c, 1.0)
		&"warehouse":  # 貨箱
			draw_rect(Rect2(0.5, 2.5, 9, 7), c, false, 1.0)
			draw_line(Vector2(0.5, 2.5), Vector2(9.5, 9.5), c, 1.0)
			draw_line(Vector2(9.5, 2.5), Vector2(0.5, 9.5), c, 1.0)
		&"noodle":  # 碗加熱氣
			draw_polyline(PackedVector2Array([Vector2(0, 5), Vector2(10, 5), Vector2(8, 9), Vector2(2, 9), Vector2(0, 5)]), c, 1.0)
			draw_line(Vector2(3.5, 0), Vector2(3.5, 3), c, 1.0)
			draw_line(Vector2(6.5, 0), Vector2(6.5, 3), c, 1.0)
		&"phone":  # 電話亭
			draw_rect(Rect2(2.5, 0.5, 5, 9), c, false, 1.0)
			draw_rect(Rect2(4, 2, 2, 3), c)
		&"building":  # 門
			draw_rect(Rect2(0.5, 0.5, 9, 9), c, false, 1.0)
			draw_rect(Rect2(3.5, 4.5, 3, 5), c, false, 1.0)
		&"factory":  # 鋸齒屋頂
			draw_polyline(PackedVector2Array([Vector2(0, 10), Vector2(0, 4), Vector2(3, 1), Vector2(3, 4), Vector2(6, 1), Vector2(6, 4), Vector2(10, 4), Vector2(10, 10)]), c, 1.0)
		_:
			draw_rect(Rect2(3.5, 3.5, 3, 3), c)
