extends "res://game/cutscene/film/names_shot.gd"
## 「天光」（ST-99）那面疊起來的牆：一張長圖（1792×3436，y 往上越高），四扇窗各蓋一張放大重畫的圖。
## 往上走（鏡 3）和光掉下來（鏡 6）是同一面牆，差在鏡頭怎麼走、窗裡的人停在哪一格。
## 窗的位置寫在 PANES：[左上角 x, y, 寬]，圖一律 1792×1024。

const TALL := 3436.0
const TOP := 1300.0                          ## 長圖分兩張（上面這一段、下面剩的），一張太高低階的顯示卡放不下
const PANES := {
	"w1": [1057.0, 2664.0, 735.0], "w2": [200.0, 1783.0, 720.0],
	"w3": [1072.0, 985.0, 720.0], "w4": [330.0, 336.0, 620.0],
}
const NIGHT_AT := Vector2(950, 2540)       ## 第一扇窗關燈以後那張圖的左上角
const RAIN_ENDS := 760.0                     ## 高過這裡就沒有雨
const DRIPS := [[1262.0, 3172.0, 1.3], [1420.0, 3176.0, 1.7], [520.0, 2330.0, 1.5], [395.0, 2325.0, 1.1], [1700.0, 2420.0, 1.9], [1180.0, 1398.0, 1.6]]

## 重畫的姿勢：[哪扇窗, 圖, 左上角在窗的圖裡的位置]。
const CELS := [
	["w3", "w3_shut", Vector2(712, 385)],
	["w4", "w4_shut", Vector2(356, 399)],
	["w1", "w1_rest", Vector2(545, 685)],
	["w1", "w1_pull", Vector2(545, 168)],
	["w2", "w2_ahead", Vector2(984, 380)],
	["w3", "w3_fist", Vector2(823, 692)],
	["w3", "w3_up", Vector2(823, 692)],
	["w4", "w4_on", Vector2(641, 874)],
]

var panes: Dictionary[String, Sprite2D] = {}
var cels: Dictionary[String, Sprite2D] = {}
var walls: Array[Sprite2D] = []
var night: Sprite2D                          ## 第一扇窗關燈以後
var centre := Vector2.ZERO
var _haze: Array[Sprite2D] = []


func _build() -> void:
	walls = [plate(world, "sky/wall_top"), plate(world, "sky/wall_low", Vector2(0, TOP))]
	for id: String in PANES:
		var row: Array = PANES[id]
		var pane := plate(world, "sky/" + id)
		pane.position = Vector2(row[0], row[1])
		pane.scale = Vector2.ONE * (float(row[2]) / SIZE.x)
		panes[id] = pane
	for row: Array in CELS:
		cels[row[1]] = plate(panes[row[0]], "sky/" + row[1], row[2])
		cels[row[1]].visible = false
	for i in 5:
		_haze.append(lamp(world, Vector2(1010.0 + 30.0 * i, 500.0 + 520.0 * i), Vector2(300, 190), Color(0.62, 0.72, 0.84, 0.03)))
	sketch(world, _paint_drips)
	sketch(self, _paint_rain)


## 一扇窗裡推一推（呼吸、窗簾、手），蓋在上面的姿勢跟著一起動。at 是窗的圖裡的 [中心, 半徑]。
func nudge(id: String, at: Array, by: Array) -> void:
	tune(panes[id], {"nudge_count": at.size(), "nudge_at": at, "nudge_by": by})
	for row: Array in CELS:
		if row[0] == id and cels[row[1]].visible:
			var corner := Vector4(row[2].x, row[2].y, 0, 0)
			tune(cels[row[1]], {"nudge_count": at.size(), "nudge_at": at.map(func(spot: Vector4) -> Vector4: return spot - corner), "nudge_by": by})


func look(at: Vector2, zoom: float, shake := Vector2.ZERO) -> void:
	centre = at
	aim(at, zoom, shake, TALL)


## 這個高度還有多少雨。
func wet() -> float:
	return smoothstep(RAIN_ENDS, 2500.0, centre.y)


func drift(t: float) -> void:
	for i in _haze.size():
		_haze[i].position.x = 1010.0 + 46.0 * sin(t * 0.21 + i * 1.7)
		_haze[i].modulate.a = 0.026 + 0.012 * sin(t * 0.33 + i * 2.3)


func _paint_drips(canvas: Node2D, t: float) -> void:
	for i in DRIPS.size():
		var row: Array = DRIPS[i]
		if absf(float(row[1]) - centre.y) < 620.0:
			drip(canvas, t + i * 0.37, Vector2(row[0], row[1]), float(row[1]) + 700.0, row[2], 2.2, Color(0.76, 0.84, 0.94, 0.55 * minf(1.0, wet() * 2.0)), i)


func _paint_rain(canvas: Node2D, t: float) -> void:
	var on := wet()
	if on > 0.01:
		rain(canvas, t, int(90.0 * on), 0.35, Color(0.58, 0.69, 0.84, 0.28 * on), 0)
		near_drops(canvas, t, int(4.0 * on), Color(0.54, 0.64, 0.80, 0.17 * on))
