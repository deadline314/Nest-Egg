extends FilmShot
## 第一次死掉，鏡 1、2：黑暗裡她舉起自己的鐵手。手背上四顆小燈一顆一顆暗掉，眼前跟著心跳收黑。

const HerEyes := preload("res://game/cutscene/film/her_eyes.gd")
const CORNER := Vector2(160, 220)               ## 手那張圖的左上角（原圖座標，下面都是）
const WRIST := Vector2(480, 1500)
const LIGHTS := [Vector2(458, 741), Vector2(584, 753), Vector2(702, 783), Vector2(790, 824)]
const OUT := [2.7, 4.3, 5.8, 7.75]              ## 每一顆什麼時候暗；wake.py 的「嗒」對著這幾個時間
const BEATS := [0.5, 1.4, 2.4, 3.5, 4.8, 6.3, 8.1]
## 手指一節一節是硬的：彎下去的時候每一節只會變短，滑進下面那一節底下，不會變形。
## 每根手指 [左右邊界, 指尖上緣, 從指尖往下每一條接縫（由左到右），整根彎多少]；接縫中間那一節到下一條接縫為止。
const FINGERS := [
	[[0, 135], 390, [[[0, 588], [26, 584], [40, 565], [116, 543], [135, 552]]], 0.55],
	[[222, 356], 8, [[[222, 150], [249, 148], [256, 134], [318, 133], [331, 147], [356, 149]], [[222, 296], [245, 293], [252, 283], [320, 280], [334, 294], [356, 296]], [[222, 431], [244, 433], [247, 470], [342, 464], [341, 428], [356, 420]]], 0.82],
	[[368, 520], 8, [[[368, 160], [421, 150], [432, 137], [492, 143], [506, 160], [520, 162]], [[368, 300], [400, 290], [408, 282], [480, 283], [497, 302], [520, 304]], [[368, 422], [380, 432], [379, 466], [388, 478], [478, 491], [482, 455], [500, 446]]], 0.94],
	[[521, 652], 66, [[[530, 190], [560, 187], [568, 174], [620, 180], [637, 192], [652, 194]], [[522, 325], [543, 318], [552, 306], [615, 313], [628, 322], [652, 326]], [[504, 446], [513, 470], [518, 500], [590, 524], [598, 500], [604, 482]]], 1.0],
	[[656, 780], 218, [[[660, 340], [684, 335], [692, 327], [742, 326], [752, 341], [780, 343]], [[640, 424], [663, 426], [670, 419], [722, 427], [733, 439], [780, 445]], [[606, 494], [619, 512], [621, 536], [678, 568], [686, 556], [780, 560]]], 0.9],
]
const SHORTER := [0.62, 0.46, 0.26]             ## 全彎的時候，指尖、中間、最下面那一節各短多少
const TEAL := Color(0.30, 1.0, 0.88)

var _hand: Node2D
var _palm: Polygon2D
var _joints: Array[Dictionary] = []          ## {nodes, seams（每一節下緣的中點）, bend}，從指尖往下
var _glow: Node2D


func _build() -> void:
	fade_out = false
	glowing_sketch(self, _paint_rain)
	_hand = Node2D.new()
	add_child(_hand)
	_cut_hand()
	_glow = glowing_sketch(_hand, _paint_lights)
	sketch(self, _paint_dark)


## 把整張手切成手掌和一節一節的手指。下面那一節蓋住上面那一節，手掌蓋住全部；沒彎的時候拼起來就是原圖。
func _cut_hand() -> void:
	var whole := plate(_hand, "wake/hand")
	var palm: Array = [[0, 1316]]
	for finger: Array in FINGERS:
		var sides: Array = finger[0]
		var above: Array = [[sides[0], finger[1]], [sides[1], finger[1]]]
		var joint := {"nodes": [], "seams": [], "bend": finger[3]}
		for seam: Array in finger[2]:
			var below := seam.duplicate()
			below.reverse()
			joint["nodes"].append(_piece(whole, above + below))
			joint["seams"].append((_spot(seam[1]) + _spot(seam[-2])) * 0.5)
			above = seam
		palm.append_array(above)
		_joints.append(joint)
	palm.append([780, 1316])
	_palm = _piece(whole, palm)
	whole.queue_free()


func _piece(whole: Sprite2D, outline: Array) -> Polygon2D:
	var piece := Polygon2D.new()
	piece.texture = whole.texture
	piece.texture_filter = whole.texture_filter
	piece.material = whole.material
	piece.uv = PackedVector2Array(outline.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1])))
	piece.polygon = PackedVector2Array(outline.map(_spot))
	_hand.add_child(piece)
	return piece


static func _spot(at: Array) -> Vector2:
	return Vector2(at[0], at[1]) + CORNER - WRIST


## 每一節沿著手指的方向變短，上面的跟著往下滑。
static func _bend(joint: Dictionary, curl: float) -> void:
	var seams: Array = joint["seams"]
	var down := Vector2.ZERO
	for i in range(seams.size() - 1, -1, -1):
		var root: Vector2 = seams[i]
		var tip: Vector2 = seams[i - 1] if i > 0 else root + (root - (seams[1] if seams.size() > 1 else root + Vector2(20, 90)))
		var turn := Transform2D((tip - root).angle() + PI * 0.5, Vector2.ZERO)
		var short := turn * Transform2D(0.0, Vector2(1.0, 1.0 - SHORTER[i] * curl), 0.0, Vector2.ZERO) * turn.affine_inverse()
		var piece: Polygon2D = joint["nodes"][i]
		piece.transform = Transform2D(0.0, root + down) * short * Transform2D(0.0, -root)
		down += short * (tip - root) - (tip - root)


func _show(t: float) -> void:
	var up := smoothstep(0.1, 1.7, t)
	var sink := smoothstep(5.2, 9.0, t)
	var shake := (1.0 - 0.6 * sink) * up
	_hand.scale = Vector2.ONE * lerpf(0.70, 0.74, up)
	_hand.position = Vector2(900.0 - 26.0 * sink, lerpf(1900.0, 1172.0, up) + 330.0 * sink * sink) + Vector2(2.2 * sin(t * 7.0) + 1.4 * sin(t * 11.7), 2.0 * sin(t * 8.3)) * shake
	_hand.rotation = lerpf(-0.16, 0.02, up) - 0.13 * sink + 0.004 * sin(t * 2.1)
	# 手指從小指開始一根一根鬆掉。
	for i in _joints.size():
		var loose := smoothstep(3.4 + 0.35 * (4 - i), 7.6 + 0.2 * (4 - i), t)
		_bend(_joints[i], _joints[i]["bend"] * (0.05 + 0.95 * loose) + 0.025 * sin(t * 1.7 + i) * (1.0 - loose))
	var lit := 0.0
	for i in LIGHTS.size():
		lit += lamp_on(i, t) / LIGHTS.size()
	tune(_palm, {"tint": Vector3(0.20, 0.25, 0.34) * (0.55 + 0.45 * lit), "lit": Vector4(465, 570, 640, 560), "lit_color": Vector3(0.24, 0.30, 0.38).lerp(Vector3(0.34, 0.62, 0.68), lit) * (0.6 + 0.4 * lit)})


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
