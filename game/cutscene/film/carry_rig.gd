extends Node2D
## 扛著人涉水走的那兩個人（ST-89 鏡 4）：身體、傘、燈、送件的人各一片，兩條腿各分小腿和腳，原點在兩腳中間的水線上。姿勢只由「走了幾步」決定。

const SIZE := 0.5
const STRIDE := 108.0         ## 一步走多遠（畫面像素）：扛著一個大人，步子短
const STEP_TIME := 1.02       ## 一步幾秒
const HIP := Vector2(500, 870)
const FEET := Vector2(470, 1345)   ## 原稿裡的水線
const THIGH := 262.0          ## 髖到膝、膝到踝（原稿像素）：加起來比站直長一點，膝蓋永遠彎著
const SHIN := 262.0
const LEG_HIP := Vector2(512, 872)
const ANKLE_Y := 1353.0       ## 腳掌踩平時腳踝的高度
const TOE := Vector2(112, 62) ## 腳踝到腳尖：抬腳跟時繞著它轉
const LIFT := 118.0           ## 腳提出水面多高
const SURGE := 0.07           ## 身體往前送的快慢差（幾步）
const PLANTED := 0.60         ## 一個來回裡踩著的比例；兩腳有一小段同時著地
## 部件：[圖, 左上角在原稿的位置, 轉動中心]，照先畫後畫排。
const PARTS := {
	&"far_foot": ["opening/s4_foot", Vector2(475, 1300), Vector2(541, 1344)],
	&"far_shin": ["opening/s4_shin", Vector2(475, 992), Vector2(541, 1344)],
	&"near_foot": ["opening/s4_foot", Vector2(475, 1300), Vector2(541, 1344)],
	&"near_shin": ["opening/s4_shin", Vector2(475, 992), Vector2(541, 1344)],
	&"body": ["opening/s4_body", Vector2(349, 236), HIP],
	&"courier": ["opening/s4_courier", Vector2(212, 346), Vector2(470, 420)],
	&"lantern": ["opening/s4_lantern", Vector2(711, 550), Vector2(733, 556)],
	&"umbrella": ["opening/s4_umbrella", Vector2(167, 58), Vector2(705, 520)],
}
const HANG := [Vector4(265, 960, 110, 260), Vector4(345, 800, 90, 150), Vector4(410, 960, 90, 220)]   ## 垂著的左手、頭、右手

var shot: FilmShot
var _parts: Dictionary[StringName, Sprite2D] = {}


func _ready() -> void:
	scale = Vector2.ONE * SIZE
	for id: StringName in PARTS:
		var part: Array = PARTS[id]
		var sprite := shot.plate(self, part[0], part[1], part[2])
		sprite.position -= FEET
		_parts[id] = sprite
	var origin: Vector2 = PARTS[&"courier"][1]
	FilmShot.tune(_parts[&"courier"], {"nudge_count": HANG.size(), "nudge_at": HANG.map(func(spot: Vector4) -> Vector4: return spot - Vector4(origin.x, origin.y, 0, 0))})
	origin = PARTS[&"body"][1]
	FilmShot.tune(_parts[&"body"], {"nudge_count": 2, "nudge_at": [Vector4(725 - origin.x, 850 - origin.y, 90, 130), Vector4(390 - origin.x, 1090 - origin.y, 110, 220)]})


## 每個部件這時候的位移與角度。
static func offsets(walked: float, t: float) -> Dictionary:
	var beat := TAU * walked
	var going := 1.0
	var bob := Vector2(5.0 * sin(beat * 0.5), 13.0 * cos(beat - 0.35))      # 腳落地後身體才沉下去：肩上扛著一個人
	var lean := 0.012 * sin(beat + 0.6) * going + 0.006 * sin(t * 0.8)
	var pose := {}
	for leg: Array in [["far", 0.0], ["near", 1.0]]:
		var step := foot_at(walked + leg[1])
		var ankle: Vector2 = step[0] + Vector2(SURGE * STRIDE / SIZE * sin(beat), 0.0)   # 身體忽快忽慢，踩著的腳不能跟著滑
		var hip := LEG_HIP + bob
		var reach := ankle - hip
		var far := clampf(reach.length(), 80.0, THIGH + SHIN - 2.0)
		var knee_bend := acos(clampf((THIGH * THIGH + far * far - SHIN * SHIN) / (2.0 * THIGH * far), -1.0, 1.0))
		var knee := hip + reach.normalized().rotated(-knee_bend) * THIGH   # 膝蓋朝前進的方向彎
		pose[StringName(leg[0] + "_shin")] = [ankle - PARTS[&"near_shin"][2], (ankle - knee).angle() - PI * 0.5]
		pose[StringName(leg[0] + "_foot")] = [ankle - PARTS[&"near_foot"][2], step[1]]
	pose[&"body"] = [bob, lean]
	pose[&"courier"] = [bob, lean + 0.034 * sin(beat - 0.9) + 0.01 * sin(t * 1.1)]
	pose[&"lantern"] = [bob + Vector2(733 - HIP.x, 556 - HIP.y).rotated(lean) - Vector2(733 - HIP.x, 556 - HIP.y), 0.13 * sin(beat - 0.7) + 0.03 * sin(t * 1.9)]
	pose[&"umbrella"] = [bob, lean + 0.011 * sin(beat + 0.3) + 0.008 * sin(t * 0.9 + 1.0)]
	return pose


## 一隻腳現在的腳踝位置和腳掌角度。一個來回是兩步：踩平往後退 → 抬腳跟、腳尖還在地上 → 提起來往前跨 → 放平落下。
static func foot_at(walked: float) -> Array:
	var turn := fposmod(walked, 2.0) / 2.0
	var length := STRIDE / SIZE * 2.0 * PLANTED     # 踩著的時候身體走過多遠，腳就往後退多遠
	var front := FEET.x + 62.0 + length * 0.5
	if turn < PLANTED:
		var along := turn / PLANTED
		var heel := smoothstep(0.62, 1.0, along) * 0.62      # 身體過去之後才抬腳跟
		var flat := Vector2(front - length * along, ANKLE_Y)
		return [flat + TOE - TOE.rotated(heel), heel]
	var over := (turn - PLANTED) / (1.0 - PLANTED)
	var off := Vector2(front - length, ANKLE_Y) + TOE - TOE.rotated(0.62)
	var glide := smoothstep(0.0, 1.0, over)
	var at := off.lerp(Vector2(front, ANKLE_Y), glide) - Vector2(0.0, LIFT * pow(sin(PI * minf(over * 0.94 + 0.03, 1.0)), 1.3) * smoothstep(0.0, 0.12, over) * smoothstep(1.0, 0.88, over))
	return [at, lerpf(0.62, 0.0, smoothstep(0.1, 0.85, over))]


func pose(walked: float, t: float, warm: float) -> void:
	var now := offsets(walked, t)
	for id: StringName in _parts:
		_parts[id].position = PARTS[id][2] - FEET + now[id][0]
		_parts[id].rotation = now[id][1]
		# 經過麵攤時，燈光從左後方照過來。
		var shade := 0.62 if id in [&"far_shin", &"far_foot"] else 1.0
		FilmShot.tune(_parts[id], {"tint": Vector3(1.0, 1.0, 1.0).lerp(Vector3(1.35, 1.08, 0.82), warm) * shade, "clock": t})
	var beat := TAU * walked
	FilmShot.tune(_parts[&"courier"], {"nudge_by": [Vector2(17.0 * sin(beat - 1.7), 3.0 * cos(beat)), Vector2(9.0 * sin(beat - 1.3), 0.0), Vector2(15.0 * sin(beat - 2.0), 3.0 * cos(beat - 0.4))]})
	FilmShot.tune(_parts[&"body"], {"nudge_by": [Vector2(7.0 * sin(beat - 1.2), 5.0 * cos(beat - 0.5)), Vector2(12.0 * sin(beat - 1.5), 2.0 * cos(beat))]})


## 原稿上的一點，現在在哪裡（相對於腳下的水線）。
func place(part: StringName, at: Vector2) -> Vector2:
	var sprite := _parts[part]
	return (sprite.position + (at - (PARTS[part][2] as Vector2)).rotated(sprite.rotation)) * SIZE


func place_at(part: StringName, at: Vector2, walked: float, t: float) -> Vector2:
	var pivot: Vector2 = PARTS[part][2]
	var now: Array = offsets(walked, t)[part]
	return (pivot - FEET + now[0] + (at - pivot).rotated(now[1])) * SIZE
