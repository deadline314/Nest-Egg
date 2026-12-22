class_name LampView
extends Node2D
## 移燈找痕跡的近看（NE-586）：架上的小標籤只有幾個像素，燈照到時在旁邊浮出放大的那一張（或柱子上的刻痕）。
## 紙的明暗、壓痕的亮邊與暗邊都照燈真正的方向畫：正面照是平的，從旁邊低低照過來字才浮起來。
## 本地座標是畫面像素（640×360 的畫布），字在螢幕上的大小固定，不受鏡頭倍率影響。

const PAPER := Vector2(126, 78)
const POST := Vector2(72, 96)
const PAPER_COLOR := Color("cdbb93")
const WOOD_COLOR := Color("5b3d2a")
const INK := Color("27457c")
const PRINT := Color("8a6f50")
const STRING := Color("b9a274")
const ROW := 14.0
const FONT_SIZE := 10
const MARGIN := 9.0
## 四行歪一點，才像寫了好幾次疊在一起，不像印的表格。
const TILT: Array[float] = [-0.012, 0.016, -0.02, 0.012]
const SHIFT: Array[float] = [0.0, 5.0, 1.5, 7.0]

var kind := "blank"
var number := ""
var lines := PackedStringArray()
## 小標籤在這個節點座標裡的位置：細繩從那裡連過來。
var tag_from := Vector2.ZERO
## 燈在哪一側（-1 左、1 右）、照得多亮、字浮起來多少、整張顯示多少。
var side := 1.0
var light := 0.0
var relief := 0.0
var shown := 0.0


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.WORLD_PROMPTS - 1
	LightKit.mark_emissive(self)


func size() -> Vector2:
	return POST if kind == "post" else PAPER


func _draw() -> void:
	if shown <= 0.01:
		return
	modulate.a = shown
	var box := size()
	var half := box * 0.5
	if kind != "ledger":
		draw_line(tag_from, Vector2(clampf(tag_from.x, -half.x + 12.0, half.x - 12.0), -half.y + 8.0 if tag_from.y < 0.0 else half.y - 8.0), Color(STRING, 0.55), 1.0, true)
	_draw_sheet(half)
	if kind == "post":
		_draw_heights(half)
	elif kind == "ink":
		_draw_ink(half)
	elif kind == "ledger":
		_draw_ledger(half)
	else:
		_draw_pressed(half)


## 靠燈那一側亮、另一側暗；正面照的時候左右一樣亮。
func _shade(x: float, half: float) -> float:
	return light * lerpf(0.92, clampf(0.74 + 0.36 * side * x / half, 0.3, 1.1), relief)


func _draw_sheet(half: Vector2) -> void:
	var base := WOOD_COLOR if kind == "post" else PAPER_COLOR
	var points := PackedVector2Array([Vector2(-half.x + 9, -half.y), Vector2(half.x - 9, -half.y), Vector2(half.x, -half.y + 8),
		Vector2(half.x - 1.5, half.y - 1), Vector2(half.x * 0.2, half.y), Vector2(-half.x + 1, half.y - 2), Vector2(-half.x, -half.y + 8)])
	if kind == "post":
		points = PackedVector2Array([Vector2(-half.x, -half.y + 3), Vector2(-half.x * 0.3, -half.y), Vector2(half.x, -half.y + 5),
			Vector2(half.x - 2, half.y - 2), Vector2(half.x * 0.1, half.y), Vector2(-half.x + 2, half.y - 5)])
	var colors := PackedColorArray()
	for point in points:
		colors.append(_lit(base, _shade(point.x, half.x)))
	draw_polygon(points, colors)
	if kind == "post":
		for x: float in [-22.0, -9.0, 6.0, 19.0, 29.0]:   # 木紋
			draw_line(Vector2(x, -half.y + 6), Vector2(x + 2.0, half.y - 6), _lit(base.darkened(0.3), _shade(x, half.x)), 1.0, true)
		return
	if kind == "ledger":   # 帳本的內頁：中縫的影子和一條直欄線
		for i in 5:
			draw_line(Vector2(-half.x + 1.0 + i * 1.5, -half.y + 8), Vector2(-half.x + 1.0 + i * 1.5, half.y - 2), Color(0.1, 0.06, 0.03, 0.34 - i * 0.065), 1.5)
		draw_line(Vector2(half.x * 0.22, -half.y + 6), Vector2(half.x * 0.22, half.y - 5), Color(0.6, 0.24, 0.2, 0.4 * light), 1.0)
	else:
		draw_circle(Vector2(0, -half.y + 7), 2.6, Color(0.05, 0.05, 0.07))
	for i in 4:
		var y := -half.y + 28.0 + ROW * i
		draw_line(Vector2(-half.x + MARGIN, y), Vector2(half.x - MARGIN, y), Color(_lit(PRINT, light), 0.4), 1.0)
	draw_string(Typography.font(&"numeral"), Vector2(-half.x + MARGIN, -half.y + 13), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, _lit(PRINT, _shade(-half.x, half.x)))


func _draw_ink(half: Vector2) -> void:
	for i in lines.size():
		_write(lines[i], Vector2(-half.x + MARGIN + 3.0, -half.y + 39.0 + 18.0 * i), 13, half.x * 2.0 - MARGIN * 2.0 - 4.0, _lit(INK, _shade(0.0, half.x)), TILT[i % 4])


## 一行一筆：左邊寫給誰，右邊寫多少；「|」分開兩欄。
func _draw_ledger(half: Vector2) -> void:
	for i in lines.size():
		var y := -half.y + 25.5 + ROW * i
		var color := _lit(INK, _shade(0.0, half.x))
		_write(lines[i].get_slice("|", 0), Vector2(-half.x + MARGIN + 6.0 + SHIFT[i % 4] * 0.3, y), 11, half.x * 1.1, color, TILT[i % 4])
		_write(lines[i].get_slice("|", 1), Vector2(half.x * 0.3, y), 11, half.x * 0.6, color, TILT[(i + 1) % 4])


## 沒有墨，只有筆壓出來的凹痕：朝燈的那一邊是暗的，另一邊接到光。
func _draw_pressed(half: Vector2) -> void:
	if relief <= 0.02:
		return
	for i in lines.size():
		var at := Vector2(-half.x + MARGIN + SHIFT[i % 4], -half.y + 25.5 + ROW * i)
		var room := half.x * 2.0 - MARGIN * 2.0 - SHIFT[i % 4]
		# 上一次的痕跡疊在這一行底下
		if i > 0:
			_groove(lines[i], at + Vector2(3.0, -4.5), room - 3.0, relief * 0.26, TILT[(i + 1) % 4])
		_groove(lines[i], at, room, relief, TILT[i % 4])


func _groove(text: String, at: Vector2, room: float, amount: float, tilt: float) -> void:
	# 浮出來之後陰影再沉一階：字要在暗的店裡一眼讀得到。
	var deep := amount * amount
	_write(text, at + Vector2(side * 1.0, 0.1), FONT_SIZE, room, Color(0.1, 0.06, 0.03, 0.6 * deep), tilt)
	_write(text, at + Vector2(side * 0.6, -0.3), FONT_SIZE, room, Color(0.1, 0.06, 0.03, 0.95 * amount), tilt)
	_write(text, at - Vector2(side * 0.6, -0.4), FONT_SIZE, room, Color(1.0, 0.95, 0.82, 0.6 * amount), tilt)
	_write(text, at, FONT_SIZE, room, Color(_lit(PAPER_COLOR.darkened(lerpf(0.42, 0.72, deep)), light), 0.85 * amount), tilt)


func _draw_heights(half: Vector2) -> void:
	for i in lines.size():
		var y := -half.y + 22.0 + 20.0 * i
		var cut := 0.25 + 0.75 * relief
		draw_line(Vector2(-half.x + 6, y), Vector2(-half.x + 26, y - 0.6), Color(0.08, 0.04, 0.02, cut), 2.0, true)
		draw_line(Vector2(-half.x + 6, y + 1.4), Vector2(-half.x + 26, y + 0.8), Color(1.0, 0.78, 0.52, 0.55 * relief * light), 1.0, true)
		_write(lines[i], Vector2(-half.x + 30, y + 4), FONT_SIZE, half.x * 2.0 - 34.0, Color(0.93, 0.84, 0.68, (0.3 + 0.7 * relief) * light), 0.0)


## 字太長就縮小到放得下，不超出紙邊。
func _write(text: String, at: Vector2, font_size: int, room: float, color: Color, tilt: float) -> void:
	var font := Typography.font(&"body")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fit := minf(1.0, room / maxf(width, 1.0))
	draw_set_transform(at, tilt, Vector2(fit, lerpf(fit, 1.0, 0.4)))
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	draw_set_transform(Vector2.ZERO)


static func _lit(color: Color, amount: float) -> Color:
	return Color(color.r * amount, color.g * amount, color.b * amount, color.a)
