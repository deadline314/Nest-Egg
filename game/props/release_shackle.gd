class_name ReleaseShackle
extends Sprite2D
## 橘色扣環（NE-623）：全遊戲「射得斷」的共同記號。吊鏈最弱的一環、綁住電纜的夾子都是它；看到橘色就知道往哪裡打。
## 跟著場景受光，另外疊一層淡淡的反光漆，暗處也找得到。射斷就不見。原點在它扣住的地方。

const ART := "res://art/props/drawn_fixtures/release_shackle.png"
## 圖上每單位的像素；扣住的地方在圖上的位置（弧形開口的中間）。
const DENSITY := 10.0
const GRIP := Vector2(31.5, 50.0)
## 下面掛的鐵牌從第幾列開始；橫著用時不畫牌子。
const TAG_FROM := 94.0
const COLOR := Color("ff8a2a")
## 反光漆平常的亮度，以及 shine() 給滿時再加多少。
const PAINT := 0.4
const SHINE := 0.5

var _paint: Sprite2D


func _init(tagged := true) -> void:
	texture = LitTextures.load_texture(ART, Vector2i(63, 128))
	centered = false
	offset = -GRIP
	scale = Vector2.ONE / DENSITY
	if not tagged:
		region_enabled = true
		region_rect = Rect2(0.0, 0.0, texture.get_width(), TAG_FROM)
	_paint = Sprite2D.new()
	_paint.texture = texture
	_paint.centered = false
	_paint.offset = offset
	_paint.region_enabled = region_enabled
	_paint.region_rect = region_rect
	LightKit.mark_emissive(_paint)
	add_child(_paint)
	shine(0.0)


## 反光漆亮起來的程度（0～1）：卡住時的提示用。
func shine(amount: float) -> void:
	_paint.modulate.a = PAINT + SHINE * clampf(amount, 0.0, 1.0)


## 射斷：迸出幾點橘色火花，扣環不見。
func snap_off() -> void:
	if not visible:
		return
	Fx.sparks(global_position, COLOR, 7, 150.0, 0.35)
	hide()
