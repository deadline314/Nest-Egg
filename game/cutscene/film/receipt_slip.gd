class_name ReceiptSlip
extends Node2D
## 復原收據（ST-89）：字由遊戲寫，跟著語言換。原點在紙的正中央，大小固定 PAPER；要躺在水面上就由外面壓扁。
## 付款人那一欄永遠是空的，只有一條底線。

const PAPER := Vector2(330.0, 560.0)
const MARGIN := 26.0
const GAP := 18.0
const INK := Color(0.16, 0.17, 0.22, 0.92)
const COPY := {
	"zh": {"office": "沉港市復原服務", "title": "收據", "rows": [["復原費", "12"], ["其餘費用", "已付清"], ["次數", "第 4 次"], ["付款人", ""]]},
	"ja": {"office": "沈港市復元サービス", "title": "受領証", "rows": [["復元費", "12"], ["その他の費用", "支払い済み"], ["回数", "4回目"], ["支払人", ""]]},
	"en": {"office": "Sinkport Restoration Service", "title": "Receipt", "rows": [["Restoration fee", "12"], ["Other charges", "Paid in full"], ["Count", "4th"], ["Payer", ""]]},
}

## 只寫字不畫紙：紙已經畫在圖裡的時候用。
var words_only := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var half := PAPER * 0.5
	if not words_only:
		var edge := PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y)])
		for i in 13:   # 撕下來的鋸齒邊
			edge.append(Vector2(half.x - PAPER.x * i / 12.0, half.y - (7.0 if i % 2 == 1 else 0.0)))
		draw_colored_polygon(edge, Color(0.80, 0.80, 0.77))
		draw_polyline(edge + PackedVector2Array([edge[0]]), Color(0.05, 0.06, 0.09, 0.9), 3.0, true)
	var copy: Dictionary = COPY.get(Story.language, COPY["zh"])
	var y := -half.y + 58.0
	_write(copy["office"], y, 32, HORIZONTAL_ALIGNMENT_CENTER)
	y += 54.0
	_write(copy["title"], y, 42, HORIZONTAL_ALIGNMENT_CENTER)
	y += 30.0
	draw_dashed_line(Vector2(-half.x + MARGIN, y), Vector2(half.x - MARGIN, y), INK, 2.5, 9.0)
	var size := _row_size(copy["rows"])
	for row: Array in copy["rows"]:
		y += 76.0
		_write(row[0], y, size, HORIZONTAL_ALIGNMENT_LEFT)
		if str(row[1]).is_empty():
			draw_line(Vector2(0.0, y + 8.0), Vector2(half.x - MARGIN, y + 8.0), INK, 2.5, true)
		else:
			_write(row[1], y, size, HORIZONTAL_ALIGNMENT_RIGHT)


## 每一列左右兩邊的字中間要留空；全部的列用同一個大小。
static func _row_size(rows: Array) -> int:
	var font := UiKit.font()
	var size := 32
	for row: Array in rows:
		while size > 14 and font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + font.get_string_size(row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + GAP > PAPER.x - MARGIN * 2.0:
			size -= 1
	return size


## 太長的字縮小到放得下。
func _write(text: String, y: float, size: int, align: HorizontalAlignment) -> void:
	var font := UiKit.font()
	var room := PAPER.x - MARGIN * 2.0
	while size > 14 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
		size -= 1
	draw_string(font, Vector2(-PAPER.x * 0.5 + MARGIN, y), text, align, room, size, INK)
