class_name Crumbs
## 地上與飛出來的碎屑（NE-662）：木刺、石塊、玻璃、紙皮、鏽片，畫好的圖染成那件東西的顏色（tools/assets/crumbs.py）。

enum Kind {WOOD, STONE, GLASS, CARD, FLAKE}
## 材質（PropImpact 的種類名稱）掉哪一種；沒寫的是石塊。
const BY_MATERIAL := {&"wood": Kind.WOOD, &"glass": Kind.GLASS, &"box": Kind.CARD, &"metal": Kind.FLAKE}
const SHEET := preload("res://art/environment/fixtures/crumbs.png")
const CELL := Vector2(48.0, 32.0)
const SHAPES := 8
## 圖是八個像素一個世界像素；碎屑大小（世界像素）是這麼多時照原尺寸畫。
const NATURAL := 3.0
const DENSITY := 8.0
## 圖上貼著地面的那一列。
const BASE := 29.0
## 圖是灰階，平均大約這麼亮；染色時補回來。
const GAIN := 1.55


static func of(material: StringName) -> Kind:
	return BY_MATERIAL.get(material, Kind.STONE)


## 坐在 at（底邊中央）上；which 挑哪一個形狀，奇偶決定左右翻不翻。
static func draw(canvas: CanvasItem, kind: Kind, which: int, at: Vector2, size: float, color: Color) -> void:
	var scale := size / NATURAL / DENSITY
	var region := Rect2(Vector2(posmod(which, SHAPES), kind) * CELL, CELL)
	var drawn := CELL * scale
	canvas.draw_texture_rect_region(SHEET, Rect2(at - Vector2(drawn.x * 0.5, BASE * scale), Vector2(-drawn.x if (which / SHAPES) % 2 == 1 else drawn.x, drawn.y)), region,
			Color(color.r * GAIN, color.g * GAIN, color.b * GAIN, color.a))
