class_name DialogueMaterial
extends RefCounted
## 純外觀：不接收 Story 結果、旗標、動作或 callback。實心像素材質共用既有 ChamferBox。

## 閱讀物件時的重點色（舊紙的淺褐）：邊線與名牌同色，不用任何人物的顏色。
const READING := Color("d4ba93")


static func panel(kind: String) -> ChamferBox:
	var reading := kind == "object"
	var body := Color("242429fa") if reading else UiTheme.PANEL_BODY
	var signal_color := READING if reading else Palette.CYAN
	# NE-512：大的斜切角、左緣重點邊整條（rail_drop）、底色往下漸深。
	var box := UiTheme.surface(signal_color, body, 10)
	box.rail_drop = 64.0
	box.margins(10, 6, 10, 6)
	return box


## 頭像框：切角、掃描線質感、四角青色角標。
static func portrait_backing() -> ChamferBox:
	var box := UiTheme.surface(Color.TRANSPARENT, Color("0e1a22"), 6).margins(2, 2, 2, 2)
	box.scanlines = 0.18
	box.bracket = Color(Palette.CYAN, 0.85)
	return box


## 名牌：講者顏色的實色底、深色的粗字、右上斜切（NE-512）。閱讀物件時不用講者顏色，免得像有人在說話（NE-228）。
static func nameplate(kind: String, speaker_color: Color) -> ChamferBox:
	var box := ChamferBox.make(READING if kind == "object" else speaker_color, Color.TRANSPARENT, 6, 0)
	box.corners = ChamferBox.Corner.TR
	box.margins(6, 2, 12, 2)  # 上下留內距：字頂不貼到名牌上緣
	return box


## 名牌只寫講者（閱讀時是物件名稱）；不加「交談／通訊／閱讀」字樣，種類由面板材質與顏色區分。
static func header(_kind: String, speaker: String) -> String:
	return speaker
