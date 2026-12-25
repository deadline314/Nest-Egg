extends FilmShot
## 第一次死掉，鏡 1、2：黑暗裡她舉起自己的鐵手。手背上四顆小燈一顆一顆暗掉，眼前跟著心跳收黑。

const HerEyes := preload("res://game/cutscene/film/her_eyes.gd")
const CORNER := Vector2(160, 220)               ## 手那張圖的左上角（原圖座標，下面都是）
const WRIST := Vector2(480, 1500)
const LIGHTS := [Vector2(458, 741), Vector2(584, 753), Vector2(702, 783), Vector2(790, 824)]
const OUT := [2.7, 4.3, 5.8, 7.75]              ## 每一顆什麼時候暗；wake.py 的「嗒」對著這幾個時間
const BEATS := [0.5, 1.4, 2.4, 3.5, 4.8, 6.3, 8.1]
const FINGERS := [Vector4(202, 640, 120, 330), Vector4(455, 250, 78, 440), Vector4(628, 255, 78, 460), Vector4(758, 310, 76, 420), Vector4(883, 460, 76, 330)]
const CURL := [Vector2(46, 34), Vector2(14, 150), Vector2(2, 176), Vector2(-14, 158), Vector2(-42, 110)]
const TEAL := Color(0.30, 1.0, 0.88)

var _hand: Sprite2D
var _glow: Node2D


func _build() -> void:
	fade_out = false
	glowing_sketch(self, _paint_rain)
	_hand = plate(self, "wake/hand", CORNER, WRIST)
	var at := []
	for finger: Vector4 in FINGERS:
		at.append(finger - Vector4(CORNER.x, CORNER.y, 0.0, 0.0))
	at.append(Vector4())
	tune(_hand, {"nudge_count": 5, "nudge_at": at})
	_glow = glowing_sketch(_hand, _paint_lights)
	sketch(self, _paint_dark)


func _show(t: float) -> void:
	var up := smoothstep(0.1, 1.7, t)
	var sink := smoothstep(5.2, 9.0, t)
	var shake := (1.0 - 0.6 * sink) * up
	_hand.scale = Vector2.ONE * lerpf(0.70, 0.74, up)
	_hand.position = Vector2(900.0 - 26.0 * sink, lerpf(1900.0, 1172.0, up) + 330.0 * sink * sink) + Vector2(2.2 * sin(t * 7.0) + 1.4 * sin(t * 11.7), 2.0 * sin(t * 8.3)) * shake
	_hand.rotation = lerpf(-0.16, 0.02, up) - 0.13 * sink + 0.004 * sin(t * 2.1)
	# 手指從小指開始一根一根鬆掉。
	var by := []
	for i in CURL.size():
		var loose := smoothstep(3.4 + 0.35 * (4 - i), 7.6 + 0.2 * (4 - i), t)
		by.append(CURL[i] * (0.08 + 0.92 * loose) + Vector2(0.0, 5.0 * sin(t * 1.7 + i)) * (1.0 - loose))
	by.append(Vector2.ZERO)
	var lit := 0.0
	for i in LIGHTS.size():
		lit += lamp_on(i, t) / LIGHTS.size()
	tune(_hand, {"nudge_by": by, "tint": Vector3(0.20, 0.25, 0.34) * (0.55 + 0.45 * lit), "lit": Vector4(465, 570, 640, 560), "lit_color": Vector3(0.24, 0.30, 0.38).lerp(Vector3(0.34, 0.62, 0.68), lit) * (0.6 + 0.4 * lit)})


## 第 i 顆燈有多亮。最後一顆閃兩下才滅。
static func lamp_on(i: int, t: float) -> float:
	var out: float = OUT[i]
	if i == LIGHTS.size() - 1:
		for gap: float in [out - 0.75, out - 0.36]:
			if t > gap and t < gap + 0.17:
				return 0.06
	return smoothstep(out + 0.10, out, t) * (0.92 + 0.08 * sin(t * 5.0 + i * 1.9))


func _paint_lights(canvas: Node2D, t: float) -> void:
	for i in LIGHTS.size():
		var at: Vector2 = LIGHTS[i] - WRIST
		var on := lamp_on(i, t)
		var ember := 0.25 * smoothstep(0.9, 0.0, t - OUT[i]) if t > OUT[i] else 0.0      # 滅了以後還留一點餘溫
		canvas.draw_circle(at, 15.0, Color(TEAL, 0.55 * on + 0.10 * ember), true, -1.0, true)
		canvas.draw_circle(at + Vector2(-3, -4), 7.0, Color(0.85, 1.0, 0.97, 0.5 * on), true, -1.0, true)
		glow(canvas, at, 95.0, Color(TEAL, 0.20 * on))
		glow(canvas, at, 260.0, Color(TEAL, 0.035 * on))


func _paint_rain(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 70, 0.35, Color(0.55, 0.72, 0.90, 0.10 * smoothstep(6.0, 1.0, t)), 3)


func _paint_dark(canvas: Node2D, t: float) -> void:
	var open := lerpf(1.35, 0.52, smoothstep(0.0, 7.4, t)) * smoothstep(8.9, 7.7, t)
	for beat: float in BEATS:
		if t > beat:
			open -= 0.10 * exp(-(t - beat) * 5.0) * smoothstep(0.0, 0.08, t - beat)
	HerEyes.veil(canvas, Vector2(960, 560), Vector2(1080, 760) * maxf(open, 0.0), 0.85 if open > 0.0 else 0.0)
