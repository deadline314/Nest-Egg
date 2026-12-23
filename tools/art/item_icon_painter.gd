class_name ItemIconPainter
extends RefCounted
## 能力圖示（介面符號，32×32、透明背景、逐像素、深色描邊）。物品圖由 tools/art/draw_items.py 產生（NE-617）。
## 正式美術以同尺寸 PNG 覆蓋 art/items/icons/<id>.png 即可（最近鄰放大會保持銳利）。

const SIZE := Vector2i(32, 32)
const OUTLINE := Color("07080d")

## 只出現在選單裡的圖示用介面的綠（data/ui/ui_style.json 的 accent、muted、line、panel）。
const UI_ACCENT := Color("a8ffc8")
const UI_MUTED := Color("94b8a4")
const UI_LINE := Color("5f9477")
const UI_DARK := Color("04140b")


static func ids() -> Array[String]:
	return ["ability_emp", "ability_overclock"]


## 回傳畫好的圖示；未知 id 回傳 null。
static func paint(id: String) -> PixelCanvas:
	var canvas := PixelCanvas.new(SIZE.x, SIZE.y)
	match id:
		"ability_emp": _ability_emp(canvas)
		"ability_overclock": _ability_overclock(canvas)
		_:
			push_warning("[ItemIconPainter] 沒有 %s 的圖示" % id)
			return null
	canvas.outline(OUTLINE)
	return canvas


## 電磁脈衝：中心一顆晶體，向外擴散的同心圓弧與閃電。
static func _ability_emp(c: PixelCanvas) -> void:
	for r in [13.0, 9.0]:
		for deg in range(0, 360, 4):
			var a := deg_to_rad(float(deg))
			var x: float = 16.0 + cos(a) * r
			var y: float = 16.0 + sin(a) * r
			# 弧上留缺口，像在擴散。
			if (deg / 40) % 3 != 0:
				c.px(int(x), int(y), UI_ACCENT if r > 10.0 else UI_MUTED)
	c.circle(16.0, 16.0, 4.5, UI_LINE)
	c.circle(16.0, 16.0, 3.2, UI_ACCENT)
	c.polygon(PackedVector2Array([Vector2(17, 11), Vector2(13, 17), Vector2(16, 17), Vector2(15, 22), Vector2(20, 15), Vector2(17, 15)]), UI_DARK)


## 超頻：齒輪加上向右的速度線。
static func _ability_overclock(c: PixelCanvas) -> void:
	c.circle(15.0, 16.0, 9.5, UI_LINE)
	c.circle(15.0, 16.0, 7.5, UI_ACCENT)
	c.circle(15.0, 16.0, 3.5, UI_DARK)
	for i in 8:
		var a := TAU * i / 8.0
		var tooth := Vector2(15.0, 16.0) + Vector2(cos(a), sin(a)) * 10.5
		c.rect(int(tooth.x) - 1, int(tooth.y) - 1, 3, 3, UI_ACCENT)
	for i in 3:
		c.line(Vector2i(2, 10 + i * 6), Vector2i(8 - i, 10 + i * 6), UI_MUTED)
	c.px(15, 16, UI_ACCENT)
