extends FilmShot
## 鏡 2-3：手抓到對面的屋簷。上面都是水，一根一根滑掉。

const GRAB := 0.16
const LIP := [Vector2(735, 404), Vector2(1900, 482)]   ## 屋簷的邊（s2_edge 的座標）
const HOLD := Vector2(1090, 432)                       ## 手指扣在邊上的哪裡
const SLIP := [[0.0, 0.0], [0.9, 0.0], [1.15, 26.0], [1.7, 30.0], [1.95, 74.0], [2.35, 82.0], [2.75, 420.0], [3.0, 1100.0]]   ## [秒, 往下滑多少]

var _back: Sprite2D
var _hand: Sprite2D


func _build() -> void:
	fade_in = false
	_back = plate(self, "opening/s2_edge")
	_hand = plate(self, "opening/s2_hand", Vector2.ZERO, Vector2(590, 244))   # 四根手指彎過去的地方
	sketch(self, _paint_water)


static func _slide(t: float) -> float:
	for i in SLIP.size() - 1:
		if t <= SLIP[i + 1][0]:
			return lerpf(SLIP[i][1], SLIP[i + 1][1], smoothstep(SLIP[i][0], SLIP[i + 1][0], t))
	return SLIP[-1][1]


func _show(t: float) -> void:
	var push := 1.0 + 0.05 * smoothstep(0.0, seconds, t)
	var jolt := 10.0 * exp(-maxf(t - GRAB, 0.0) * 9.0) * sin(maxf(t - GRAB, 0.0) * 60.0)
	_back.scale = Vector2.ONE * push
	_back.position = (FRAME - FRAME * push) * 0.5 + Vector2(0.0, jolt)
	var reach := smoothstep(0.0, GRAB, t)
	var down := _slide(t)
	_hand.position = HOLD + Vector2(-0.10 * down - 90.0 * (1.0 - reach), down + 330.0 * (1.0 - reach) + jolt)
	_hand.scale = Vector2.ONE * 0.72
	_hand.rotation = 0.05 - 0.0003 * down + 0.012 * sin(t * 23.0) * smoothstep(0.3, 0.9, t)
	tune(_hand, {"tint": Vector3(0.42, 0.52, 0.70)})


func _paint_water(canvas: Node2D, t: float) -> void:
	rain(canvas, t, 150, 0.4, Color(0.62, 0.74, 0.88, 0.30))
	rain(canvas, t, 50, 1.0, Color(0.68, 0.80, 0.94, 0.30), 20)
	splashes(canvas, t, PackedVector2Array(LIP), 40.0, Color(0.80, 0.90, 1.0, 0.75), 20.0)
	near_drops(canvas, t, 4, Color(0.72, 0.82, 0.94, 0.16))
