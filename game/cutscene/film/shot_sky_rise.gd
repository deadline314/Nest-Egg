extends "res://game/cutscene/film/sky_wall.gd"
## 天光，鏡 3：從屋頂一直往上，每一層都有人在陪一個人。鏡頭不停，到窗前放慢。
## 1 洗碗的女人收工關燈。2 棘讓母親靠著睡，只有眼睛低下去。3 棠對著空椅子敲三下、等、再敲三下。4 林小姐幫母親穿拖鞋，母親看著窗外。

## [第幾秒, 看哪裡 x, y, 放大, 這一刻往上走多快]；中間照速度接成一條順的線。
const PATH := [
	[0.0, 1330.0, 3180.0, 1.45, -190.0],
	[1.4, 1440.0, 2890.0, 1.95, -34.0], [4.3, 1440.0, 2838.0, 1.98, -60.0],
	[6.0, 565.0, 2030.0, 1.95, -44.0], [8.8, 565.0, 1968.0, 1.98, -60.0],
	[10.3, 1430.0, 1222.0, 1.95, -34.0], [13.7, 1430.0, 1176.0, 1.98, -60.0],
	[15.1, 640.0, 560.0, 2.0, -36.0], [17.3, 640.0, 505.0, 2.02, -80.0],
	[18.0, 700.0, 300.0, 1.8, -420.0],
]
const BOWL_DOWN := 2.05          ## 洗碗的女人：碗放下、手抬起來、燈關掉
const REACHES := 2.75
const LIGHT_OFF := 3.25
const LOOKS_DOWN := 7.35         ## 棘的眼睛低下去
const KNOCKS := [10.9, 11.25, 11.6, 12.75, 13.1, 13.45]
const KNOCK := 0.13              ## 手抬起來多久
const SLIPPER_ON := 16.1


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	super()
	night = plate(world, "sky/w1_night", NIGHT_AT)


func _show(t: float) -> void:
	var at := path(t)
	look(Vector2(at.x, at.y), at.z, Vector2(1.6 * sin(t * 0.7), 0.0))
	drift(t)
	var breath := sin(t * 1.5)
	# 1 洗碗、放下、伸手、關燈
	cels["w1_rest"].visible = t >= BOWL_DOWN and t < REACHES
	cels["w1_pull"].visible = t >= REACHES and t < LIGHT_OFF
	night.visible = t >= LIGHT_OFF
	var scrub := Vector2(13.0 * cos(t * 6.4), 6.0 * sin(t * 6.4)) * smoothstep(BOWL_DOWN - 0.25, BOWL_DOWN - 0.5, t)
	var pull := Vector2(0, 14.0) * smoothstep(LIGHT_OFF - 0.16, LIGHT_OFF, t)
	nudge("w1", [Vector4(1190, 860, 130, 90), Vector4(1000, 800, 300, 150), Vector4(690, 420, 90, 150)], [scrub, Vector2(-14.0, 18.0) * smoothstep(BOWL_DOWN - 0.4, BOWL_DOWN, t) * float(t < BOWL_DOWN), pull])
	# 2 母親睡著，兩個人各自呼吸
	cels["w2_ahead"].visible = t < LOOKS_DOWN
	nudge("w2", [Vector4(780, 720, 220, 260), Vector4(1160, 700, 300, 300), Vector4(400, 520, 90, 400)], [Vector2(-1.5, -5.0) * breath, Vector2(0.5, -4.0) * sin(t * 1.2 - 0.5), Vector2(5.0 * sin(t * 0.8), 0.0)])
	# 3 敲三下，等，再敲三下
	var up := KNOCKS.any(func(k: float) -> bool: return t >= k - KNOCK and t < k)
	cels["w3_up"].visible = up
	cels["w3_fist"].visible = not up
	cels["w3_shut"].visible = blinks(t, [12.2])
	nudge("w3", [Vector4(660, 600, 190, 240), Vector4(1540, 640, 110, 380)], [Vector2(-1.0, -3.0) * breath, Vector2(6.0 * sin(t * 0.7), 0.0)])
	# 4 拖鞋套進去；母親看著窗外，眨眼
	cels["w4_on"].visible = t >= SLIPPER_ON
	cels["w4_shut"].visible = blinks(t, [15.6, 17.0])
	nudge("w4", [Vector4(740, 900, 110, 80), Vector4(400, 640, 130, 190), Vector4(1290, 620, 100, 380)], [Vector2(-9.0, -5.0) * smoothstep(SLIPPER_ON - 0.7, SLIPPER_ON, t) * float(t < SLIPPER_ON), Vector2(-0.6, -3.0) * breath, Vector2(7.0 * sin(t * 0.9), 0.0)])


static func blinks(t: float, at: Array) -> bool:
	return at.any(func(b: float) -> bool: return t >= b and t < b + 0.12)


## 照 PATH 的位置和速度接成的線：x、放大在兩點之間慢進慢出。
static func path(t: float) -> Vector3:
	var i := 0
	while i < PATH.size() - 2 and t >= PATH[i + 1][0]:
		i += 1
	var a: Array = PATH[i]
	var b: Array = PATH[i + 1]
	var span: float = b[0] - a[0]
	var u := clampf((t - a[0]) / span, 0.0, 1.0)
	var y: float = (2.0 * u * u * u - 3.0 * u * u + 1.0) * a[2] + (u * u * u - 2.0 * u * u + u) * span * a[4] + (3.0 * u * u - 2.0 * u * u * u) * b[2] + (u * u * u - u * u) * span * b[4]
	var ease_in := u * u * (3.0 - 2.0 * u)
	# 兩扇窗中間拉遠一點，看得到疊起來的房子
	return Vector3(lerpf(a[1], b[1], ease_in), y, lerpf(a[3], b[3], ease_in) - (0.42 * sin(PI * u) if absf(a[1] - b[1]) > 200.0 else 0.0))
