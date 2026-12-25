extends FilmShot
## 鏡 6 中間：她拿著收據看。付款人那一欄是空的。看完放低，後面露出那道陽光。

const AT := Vector2(470.0, 40.0)           ## 手的圖左上角放在畫面哪裡
const SIZE := 0.86
const PAPER := Vector2(558.0, 482.0)       ## 字的中心，在手的圖裡的位置；大拇指壓在紙的下段，字排在上段
const PAPER_TILT := 0.038                   ## 紙往右歪一點
const PAPER_FIT := 0.95                     ## 字要縮放多少才跟圖裡的紙一樣大

var _street: Sprite2D
var _shaft: Sprite2D
var _hold: Node2D


func _build() -> void:
	fade_in = false
	fade_out = false
	_street = plate(self, "opening/s6_bg")
	_street.scale = Vector2.ONE * 1.35
	_street.position = Vector2(-620, -60)
	tune(_street, {"soft": 5.0})
	_shaft = lamp(self, Vector2(860, 150), Vector2(260, 700), Color(1.0, 0.86, 0.55, 0.2))
	sketch(self, func(canvas: Node2D, t: float) -> void: rain(canvas, t, 200, 0.15, Color(0.55, 0.68, 0.82, 0.26)))
	_hold = Node2D.new()
	add_child(_hold)
	plate(_hold, "opening/s6_slip")
	var words := ReceiptSlip.new()
	words.words_only = true
	words.position = PAPER
	words.rotation = PAPER_TILT
	words.scale = Vector2.ONE * PAPER_FIT
	_hold.add_child(words)
	sketch(self, func(canvas: Node2D, t: float) -> void: rain(canvas, t, 60, 1.0, Color(0.68, 0.80, 0.94, 0.28), 30))


func _show(t: float) -> void:
	tune(_street, {"clock": t})
	var rise := 1.0 - pow(1.0 - clampf(t / 0.7, 0.0, 1.0), 3.0)
	var lower := smoothstep(2.9, 3.8, t)
	_hold.scale = Vector2.ONE * SIZE * (1.0 + 0.02 * t)
	_hold.position = AT + Vector2(3.0 * sin(t * 0.9), lerpf(260.0, 0.0, rise) + 4.0 * sin(t * 1.5) + 620.0 * lower)
	_hold.rotation = 0.03 * (1.0 - rise) + 0.006 * sin(t * 1.2) - 0.08 * lower
	_shaft.modulate.a = 0.02 + 0.05 * lower
