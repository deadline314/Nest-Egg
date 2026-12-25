class_name ContainerBox
extends Node2D
## 站得上去的貨櫃（BG-161）：角柱、上框、下框大小固定，中間的浪板照長短取一段，所以不會被拉長。
## 地圖 JSON 的覆蓋區材質是 container_* 就用它畫；比較窄高的畫成門那一面，其餘是側面、門在其中一頭。
## 只管畫：碰撞、腳步聲、穿牆都照原本的地形。太小、太高或缺圖就維持原本的鐵皮材質。

const PAINT := "res://art/environment/containers/container_paint.png"
const WEAR := "res://art/environment/containers/container_wear.png"
const PX := 8.0
## 圖上的版面（世界像素，和 tools/assets/build_containers.py 相同）。
const SIDE := Vector2(185, 81)
const DOORS := Rect2(188, 0, 96, 81)
const POST := 8.5
## 上面固定取這麼高，其餘從底下往上取：切在鉸鏈之間，浪板上下都一樣所以看不出來。
const TOP := 12.5
const LEAST := Vector2(40, 30)
const LINE := Color(0.05, 0.05, 0.07)
const SHADOW_DEPTH := 9.0
## 貨櫃整塊擋光，自己照不到燈，所以自帶一點亮度（和地面剖面的鐵皮一樣）；越往下越暗。
const LEVEL := 0.72
const FOOT_SHADE := 0.5
## 地面的亮邊從櫃底下連過去，只剩一點亮。
const FLOOR_EDGE := Color(0.15, 0.16, 0.19)
## 漆的顏色（乘在灰階的漆面上）。
const COLORS := {
	&"container_red": Color(0.74, 0.29, 0.26),
	&"container_blue": Color(0.29, 0.47, 0.70),
	&"container_green": Color(0.30, 0.55, 0.43),
	&"container_rust": Color(0.66, 0.43, 0.30),
}

var _size := Vector2.ZERO
var _color := Color.WHITE
var _doors := false
var _flip := false
var _from := 0.0
var _paint: Texture2D
var _wear: Texture2D


## 這塊覆蓋區畫得成一個貨櫃就回傳節點，否則 null。serial 是這張地圖的第幾個，兩個同色的取不同段、門開在不同邊。
static func create(rect: Rect2, material: StringName, serial: int) -> ContainerBox:
	if not COLORS.has(material) or rect.size.x < LEAST.x or rect.size.y < LEAST.y or rect.size.y > SIDE.y or rect.size.x > SIDE.x:
		return null
	if not ResourceLoader.exists(PAINT) or not ResourceLoader.exists(WEAR):
		push_error("[ContainerBox] 缺貨櫃圖（%s、%s），維持原本的鐵皮" % [PAINT, WEAR])
		return null
	var box := ContainerBox.new()
	box.name = "Container%d" % serial
	box.position = rect.position
	box._size = rect.size
	box._doors = rect.size.x <= rect.size.y
	box._flip = serial % 2 == 1
	# 一樣的漆曬了不同年，深淺差一點。
	box._color = Color(COLORS[material]) * LEVEL * (0.9 + 0.1 * float((serial * 2) % 3))
	box._color.a = 1.0
	box.material = LightKit.emissive_material()
	box._from = POST + fposmod(serial * 47.0, SIDE.x - rect.size.x - 1.0) if rect.size.x < SIDE.x - 1.0 else POST
	box._paint = load(PAINT)
	box._wear = load(WEAR)
	return box


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _size), LINE)
	if _flip:
		draw_set_transform(Vector2(_size.x, 0.0), 0.0, Vector2(-1.0, 1.0))
	for layer: Array in [[_paint, _color], [_wear, Color(LEVEL, LEVEL, LEVEL)]]:
		for piece in columns():
			_column(layer[0], piece.x, piece.y, piece.z, layer[1])
	draw_set_transform(Vector2.ZERO)
	var dark := Color(0.0, 0.0, 0.0, FOOT_SHADE)
	draw_polygon([Vector2.ZERO, Vector2(_size.x, 0.0), _size, Vector2(0.0, _size.y)], [Color(dark, 0.0), Color(dark, 0.0), dark, dark])
	_ground_shadow()


## 由左到右每一直條：x 畫在哪裡、y 取圖上哪裡、z 多寬。
func columns() -> Array[Vector3]:
	if _doors:
		# 兩邊的角柱連同鉸鏈，中間以門縫為中心往兩邊取。
		var half := _size.x * 0.5 - POST
		return [Vector3(0.0, DOORS.position.x, POST), Vector3(POST, DOORS.get_center().x - half, half * 2.0),
				Vector3(_size.x - POST, DOORS.end.x - POST, POST)]
	var middle := _size.x - POST * 2.0
	return [Vector3(0.0, 0.0, POST), Vector3(POST, minf(_from, SIDE.x - POST - middle), middle), Vector3(_size.x - POST, SIDE.x - POST, POST)]


func _column(texture: Texture2D, x: float, from: float, width: float, tint: Color) -> void:
	var below := _size.y - TOP
	for part: Vector3 in [Vector3(0.0, 0.0, TOP), Vector3(TOP, SIDE.y - below, below)]:
		draw_texture_rect_region(texture, Rect2(x, part.x, width, part.z), Rect2(Vector2(from, part.y) * PX, Vector2(width, part.z) * PX), tint)


## 櫃底與地面之間：四個角塊著地，中間離地一點點，影子往下淡掉。
func _ground_shadow() -> void:
	draw_rect(Rect2(POST, _size.y - 1.0, _size.x - POST * 2.0, 1.0), LINE)
	draw_rect(Rect2(-5.0, _size.y, _size.x + 10.0, 2.5), FLOOR_EDGE)
	for i in int(SHADOW_DEPTH):
		var fade := 1.0 - i / SHADOW_DEPTH
		draw_rect(Rect2(-3.0 * fade, _size.y + i, _size.x + 6.0 * fade, 1.0), Color(0.0, 0.0, 0.0, 0.62 * fade * fade))
