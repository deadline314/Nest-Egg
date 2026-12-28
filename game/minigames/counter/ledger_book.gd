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
## 折到下一列的字往右縮多少，看得出是同一筆。
const INDENT := 9.0
## 凜的字比老K的斜，用另一枝筆。
const HER_SLANT := -0.24
const HER_INK := Color("3a2c4e")


## at：書的上緣中央；open：0～1 翻開到哪裡；written(i)：第 i 行寫了多少（0～1）。
## payer 有字就多一欄，標題寫著誰付的；payers 是每一行那一格的字（空字串就空著），最後一行的寫到 paid。第 hers 行起是凜的字。回傳筆尖停在哪裡（下一行還沒寫就是那一行的開頭）。
static func draw(on: CanvasItem, at: Vector2, open: float, heading: String, lines: PackedStringArray, written: Callable, payer := "", payers := PackedStringArray(), paid := 1.0, hers := 99, pen: PenInk = null) -> Vector2:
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
	var cell := room
	if payer != "":
		var wide := hand.get_string_size(payer, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
		on.draw_string(hand, Vector2(room - wide, 0), payer, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, Color(INK, 0.7 * open))
		room -= wide + 12.0
		on.draw_line(Vector2(room + 5.0, -11), Vector2(room + 1.0, size.y * 0.8), Color(INK, 0.24 * open), 1.0)
	# 有一行太長（英文、日文）就接到中間空著的那一格；還是放不下才整頁一起寫小一點，不跑出那一欄。
	var px := 12
	var folded: Array[PackedStringArray] = []
	for line in lines:
		folded.append(PackedStringArray([line]) if hand_width(hand, line, px) <= room else fold(hand, line, px))
	while px > 7 and folded.any(func(rows: PackedStringArray) -> bool: return Array(rows).any(func(row: String) -> bool: return hand_width(hand, row, px) > (room if row == rows[0] else room - INDENT))):
		px -= 1
	var tip := Vector2.ZERO
	for i in lines.size():
		var row := frame * Transform2D(SAG, Vector2(left, first + step * 2.0 * float(i + 1)))
		var ink := INK
		if i >= hers:
			row *= Transform2D(Vector2.RIGHT, Vector2(HER_SLANT, 1.0), Vector2.ZERO)
			ink = HER_INK
		var part: float = written.call(i)
		if part <= 0.0:
			tip = row.origin
			break
		on.draw_set_transform_matrix(row)
		var left_to_write := float("".join(folded[i]).length()) * part
		for j in folded[i].size():
			if left_to_write <= 0.0:
				break
			tip = row * write_to(on, hand, folded[i][j], left_to_write, Vector2(INDENT * float(j), step * float(j)), px, Color(ink, 0.9 * open), i * 97 + j * 41, pen)
			left_to_write -= folded[i][j].length()
		if part >= 1.0 and i < payers.size() and payers[i] != "":
			tip = row * write_to(on, hand, payers[i], payers[i].length() * (paid if i == lines.size() - 1 else 1.0), Vector2(cell - (cell - room) * 0.72, 0), px, Color(ink, 0.9 * open), i * 53, pen)
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return tip


## 在空格的地方折成兩列，兩列差不多長。沒有空格可以折就是原來那一行。
static func fold(font: Font, line: String, px: int) -> PackedStringArray:
	var best := PackedStringArray([line])
	var least := hand_width(font, line, px)
	for i in line.length():
		if line[i] == " " or line[i] == "　":
			var longer := maxf(hand_width(font, line.left(i), px), hand_width(font, line.substr(i + 1), px) + INDENT)
			if longer < least:
				least = longer
				best = PackedStringArray([line.left(i), line.substr(i + 1)])
	return best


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
		on.draw_string(font, Vector2(x, at.y + _lift(jitter + i)), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
		x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.98 + lean
	return x


## 寫到第 count 個字（可以停在一個字的中間）：寫好的整個畫，正在寫的那個只畫筆尖走過的地方。回傳筆尖在哪裡。
static func write_to(on: CanvasItem, font: Font, line: String, count: float, at: Vector2, px: int, color: Color, jitter: int, pen: PenInk) -> Vector2:
	var whole := mini(floori(count + 0.001), line.length())
	var now := line.substr(whole, 1)
	if pen == null or not pen.has(now):
		whole = mini(ceili(count), line.length())
		return Vector2(handwrite(on, font, line.left(whole), at, px, color, jitter), at.y)
	var from := Vector2(handwrite(on, font, line.left(whole), at, px, color, jitter), at.y + _lift(jitter + whole))
	pen.paint(on, now, count - whole, from, px, color)
	var nib := pen.nib(now, count - whole)
	return from + Vector2(nib.x, nib.y) * px + Vector2(0.6, -1.8) * nib.z


static func _lift(i: int) -> float:
	return (hash_of(i, 8.0) - 0.5) * 1.6


## 手寫是一個字一個字擺的，寬度也要一個字一個字加。
static func hand_width(font: Font, line: String, px: int) -> float:
	var x := 0.0
	for letter in line:
		x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.98
	return x


static func hash_of(i: int, salt: float) -> float:
	return fposmod(sin(float(i) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)
