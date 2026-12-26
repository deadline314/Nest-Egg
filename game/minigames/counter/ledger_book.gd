class_name LedgerBook
extends RefCounted
## 老K的帳本：攤開的兩頁，右頁一行一行寫上去（早上的櫃台、還當留的決定都用這一本）。

const INK := Color("1d2333")
const ART := preload("res://art/minigames/counter/ledger_open.webp")
## 手寫字用哪一個字型角色；介面線定案手寫字型後改這裡。
const HAND_FONT_ROLE := &"body"
## 整張圖多寬（畫面座標）；書比畫面高，下半本伸到畫面外，像低頭看。
const WIDE := 760.0
const TILT := -0.02
## 印好的橫線在圖上的位置（像素）：第一條、每條隔多少、右頁從哪裡寫到哪裡。
const FIRST_RULE := 134.0
const RULE_STEP := 34.5
const PAGE := Vector2(1062, 1608)
## 橫線往右微微下彎，字跟著斜。
const SAG := 0.022


## at：書的上緣中央；open：0～1 翻開到哪裡；written(i)：第 i 行寫了多少（0～1）。
## payer 有字就多一欄，標題寫著誰付的，格子一直空著。回傳筆尖停在哪裡（下一行還沒寫就是那一行的開頭）。
static func draw(on: CanvasItem, at: Vector2, open: float, heading: String, lines: PackedStringArray, written: Callable, payer := "") -> Vector2:
	var scale := WIDE / ART.get_width()
	var frame := Transform2D(TILT, at + Vector2(0, (1.0 - open) * 30.0))
	var corner := Vector2(-WIDE * 0.5, 0)
	var size := Vector2(ART.get_size()) * scale
	on.draw_set_transform_matrix(frame)
	on.draw_texture_rect(ART, Rect2(corner + Vector2(7, 9), size), false, Color(0, 0, 0, 0.42 * open))
	on.draw_texture_rect(ART, Rect2(corner, size), false, Color(0.9, 0.86, 0.8, open))
	var hand := Typography.font(HAND_FONT_ROLE)
	var left := corner.x + PAGE.x * scale
	var room := (PAGE.y - PAGE.x) * scale
	var first := FIRST_RULE * scale - 2.5
	var step := RULE_STEP * scale
	on.draw_set_transform_matrix(frame * Transform2D(SAG, Vector2(left, first)))
	on.draw_string(hand, Vector2.ZERO, heading, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, Color(INK, 0.7 * open))
	if payer != "":
		var wide := hand.get_string_size(payer, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
		on.draw_string(hand, Vector2(room - wide, 0), payer, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, Color(INK, 0.7 * open))
		room -= wide + 12.0
		on.draw_line(Vector2(room + 5.0, -11), Vector2(room + 1.0, size.y * 0.8), Color(INK, 0.24 * open), 1.0)
	# 有一行太長（英文）就整頁一起寫小一點，不跑出那一欄。
	var px := 12
	while px > 7 and Array(lines).any(func(line: String) -> bool: return hand_width(hand, line, px) > room):
		px -= 1
	var tip := Vector2.ZERO
	for i in lines.size():
		var row := frame * Transform2D(SAG, Vector2(left, first + step * 2.0 * float(i + 1)))
		var part: float = written.call(i)
		if part <= 0.0:
			tip = row.origin
			break
		var line := lines[i]
		on.draw_set_transform_matrix(row)
		tip = row * Vector2(handwrite(on, hand, line.substr(0, ceili(float(line.length()) * part)), Vector2.ZERO, px, Color(INK, 0.9 * open), i * 97), 0)
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return tip


## 書伸到畫面外的那一段暗下來，按鍵列才讀得到。
static func shade(on: CanvasItem, open: float) -> void:
	var dark := Color(0.02, 0.015, 0.02, 0.9 * open)
	on.draw_polygon(PackedVector2Array([Vector2(0, 288), Vector2(640, 288), Vector2(640, 340), Vector2(0, 340)]), PackedColorArray([Color(dark, 0), Color(dark, 0), dark, dark]))
	on.draw_rect(Rect2(0, 340, 640, 20), dark)


## 手寫：每個字稍微歪一點、上下差一點（用雜湊，不配置物件）。回傳寫到哪裡。
static func handwrite(on: CanvasItem, font: Font, line: String, at: Vector2, px: int, color: Color, jitter: int) -> float:
	var x := at.x
	for i in line.length():
		var letter := line.substr(i, 1)
		var lean := (hash_of(jitter + i, 7.0) - 0.5) * 0.16
		var lift := (hash_of(jitter + i, 8.0) - 0.5) * 1.6
		on.draw_string(font, Vector2(x, at.y + lift), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
		x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.98 + lean
	return x


## 手寫是一個字一個字擺的，寬度也要一個字一個字加。
static func hand_width(font: Font, line: String, px: int) -> float:
	var x := 0.0
	for letter in line:
		x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.98
	return x


static func hash_of(i: int, salt: float) -> float:
	return fposmod(sin(float(i) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)
