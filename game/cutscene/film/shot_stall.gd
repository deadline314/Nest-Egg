extends FilmShot
## 鏡 6 開頭：幾分鐘後，同一個人在麵攤笑著講剛才摔下去的事。

const BULB := Vector2(434, 412)
const STEAM := Vector4(318, 490, 125, 185)   ## 湯鍋的蒸汽：中心與半徑
## 會動的地方（各自那張圖的座標）：中心 xy、半徑 xy。說故事的人：頭、拿筷子的手、比劃的手。
## 吃麵的人（在前面，鏡頭從他肩膀後面拍）：下巴、頭、拿筷子的手。
const GUEST_PARTS := [Vector4(810, 570, 95, 70), Vector4(660, 380, 290, 260), Vector4(1075, 660, 180, 170)]
const TALKER_PARTS := [Vector4(640, 130, 240, 270), Vector4(200, 420, 270, 270), Vector4(450, 655, 180, 130)]
## 誰在講話：[開始, 結束]（秒，對著 opening.json 的字幕）。
const TALKER_SPEAKS := [[0.7, 4.1], [7.0, 8.9]]
const GUEST_SPEAKS := [[4.7, 6.4]]

var _camera: Node2D
var _back: Sprite2D
var _talker: Sprite2D
var _guest: Sprite2D
var _glow: Sprite2D
var _open: Texture2D
var _shut: Texture2D


func _build() -> void:
	_camera = Node2D.new()
	add_child(_camera)
	_back = plate(_camera, "opening/s6_stall")
	_talker = plate(_camera, "opening/s6_shut", Vector2.ZERO, Vector2(640, 880))
	_shut = _talker.texture
	_open = load_art("opening/s6_talk")
	tune(_talker, {"nudge_count": TALKER_PARTS.size(), "nudge_at": TALKER_PARTS, "tint": Vector3(0.92, 0.84, 0.74)})
	_guest = plate(self, "opening/s6_guest", Vector2.ZERO, Vector2(700, 960))
	tune(_guest, {"nudge_count": GUEST_PARTS.size(), "nudge_at": GUEST_PARTS, "tint": Vector3(0.80, 0.74, 0.68)})
	_glow = lamp(_camera, BULB, Vector2(900, 620), Color(1.0, 0.62, 0.28))
	sketch(_camera, func(canvas: Node2D, t: float) -> void:
		rain(canvas, t, 70, 0.9, Color(0.86, 0.78, 0.66, 0.22), 20, [[BULB, 500.0, Color(1.0, 0.78, 0.48)]]))


## 這一刻嘴巴開多大（0～1）：有人在講話時，一個字開一次，快慢不一樣。
static func mouth(t: float, speaks: Array) -> float:
	for span: Array in speaks:
		if t >= span[0] and t <= span[1]:
			return absf(sin(t * 17.0 + 2.0 * sin(t * 5.3)))
	return 0.0


## 講到激動的地方身體往前、手跟著比，講完自己先笑。
func _show(t: float) -> void:
	var zoom := lerpf(1.03, 1.12, smoothstep(0.0, seconds, t))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - Vector2(900, 590) * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	tune(_back, {"clock": t, "steam": STEAM})
	_glow.modulate.a = 0.045 * (1.0 + 0.05 * sin(t * 11.0) * sin(t * 3.1))
	var talking := smoothstep(0.2, 0.7, t) * smoothstep(4.6, 4.1, t) + smoothstep(6.7, 7.0, t)
	var laugh := smoothstep(4.0, 4.2, t) * smoothstep(5.0, 4.6, t) + smoothstep(8.7, 8.9, t)
	_talker.texture = _open if maxf(mouth(t, TALKER_SPEAKS), laugh) > 0.5 else _shut
	_talker.position = Vector2(1340.0 - 14.0 * talking + 8.0 * sin(t * 1.3), 1035.0 + 4.0 * absf(sin(t * 15.0)) * laugh)
	_talker.scale = Vector2.ONE * 0.85
	_talker.rotation = 0.012 * sin(t * 2.1) * talking
	var beat := sin(t * 5.2) * sin(t * 1.7 + 0.6)
	tune(_talker, {"nudge_by": [
		Vector2(-6.0 * talking + 5.0 * sin(t * 1.9), 5.0 * beat * talking - 7.0 * laugh),
		Vector2(8.0 * sin(t * 2.6), -26.0 * beat) * talking,
		Vector2(-30.0 * smoothstep(0.8, 1.6, t) * smoothstep(3.6, 2.8, t) + 10.0 * beat * talking, 6.0 * sin(t * 3.7) * talking)]})
	# 鏡頭慢慢推近，前面的人移得比後面多一點
	_guest.position = Vector2(338.0 - 26.0 * zoom + 5.0 * sin(t * 0.8), 1160.0 + 40.0 * (zoom - 1.03) + 4.0 * absf(sin(t * 15.0)) * laugh)
	_guest.scale = Vector2.ONE * 0.9 * zoom
	_guest.rotation = 0.006 * sin(t * 1.4)
	var says := mouth(t, GUEST_SPEAKS)
	var nod := smoothstep(4.5, 4.8, t) * smoothstep(6.8, 6.4, t)
	tune(_guest, {"nudge_by": [
		Vector2(-2.0, 9.0) * says + Vector2(0.0, 3.0 * maxf(0.0, sin(t * 6.4))) * (1.0 - nod),   # 沒說話的時候在嚼
		Vector2(8.0 * nod, -6.0 * nod + 3.0 * sin(t * 1.1)),
		Vector2(2.0 * sin(t * 1.7), 5.0 * sin(t * 2.3))]})
