extends Node2D
## 扛著人涉水走的那兩個人（ST-89 鏡 4）：六片圖，原點在兩腳中間的水線上。姿勢只由「走了幾步」決定。

const SIZE := 0.5
const STRIDE := 108.0         ## 一步走多遠（畫面像素）：扛著一個大人，步子短
const STEP_TIME := 1.02       ## 一步幾秒
const HIP := Vector2(500, 870)
const FEET := Vector2(470, 1345)   ## 原稿裡的水線
const SWING := 0.19           ## 腿往前、往後各擺幾弧度
## 部件：[圖, 左上角在原稿的位置, 轉動中心]，照先畫後畫排。
const PARTS := {
	&"back_leg": ["s4_leg_back", Vector2(257, 992), Vector2(470, 870)],
	&"front_leg": ["s4_leg_front", Vector2(475, 992), Vector2(520, 870)],
	&"body": ["s4_body", Vector2(349, 236), HIP],
	&"courier": ["s4_courier", Vector2(212, 346), Vector2(470, 420)],
	&"lantern": ["s4_lantern", Vector2(711, 550), Vector2(733, 556)],
	&"umbrella": ["s4_umbrella", Vector2(167, 58), Vector2(705, 520)],
}
const BACK_REST := 0.24       ## 原稿裡後腳落在身後多少、前腳在身前多少
const FRONT_REST := -0.06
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
	var bob := Vector2(4.0 * sin(beat * 0.5), 11.0 * cos(beat))      # 兩腳都著地時最低
	var lean := 0.012 * sin(beat + 0.6) * going + 0.006 * sin(t * 0.8)
	var pose := {}
	for leg: Array in [[&"back_leg", 0.0, BACK_REST], [&"front_leg", 1.0, FRONT_REST]]:
		var half := fposmod(walked + leg[1], 2.0)
		var forward: float
		var lift := 0.0
		if half < 1.0:                       # 踩著：身體往前走，腳往後退
			forward = lerpf(SWING, -SWING, half)
		else:                                # 提起來往前跨；水裡提得高才跨得過去
			var swing := half - 1.0
			forward = lerpf(-SWING, SWING, smoothstep(0.0, 1.0, swing))
			lift = sin(PI * swing) * 62.0
		pose[leg[0]] = [Vector2(bob.x * 0.4, bob.y * 0.35 - lift), leg[2] - forward]
	pose[&"body"] = [bob, lean]
	pose[&"courier"] = [bob, lean + 0.034 * sin(beat - 0.9) + 0.01 * sin(t * 1.1)]
	pose[&"lantern"] = [bob + Vector2(733 - HIP.x, 556 - HIP.y).rotated(lean) - Vector2(733 - HIP.x, 556 - HIP.y), 0.13 * sin(beat - 0.7) + 0.03 * sin(t * 1.9)]
	pose[&"umbrella"] = [bob, lean + 0.011 * sin(beat + 0.3) + 0.008 * sin(t * 0.9 + 1.0)]
	return pose


func pose(walked: float, t: float, warm: float) -> void:
	var now := offsets(walked, t)
	for id: StringName in _parts:
		_parts[id].position = PARTS[id][2] - FEET + now[id][0]
		_parts[id].rotation = now[id][1]
		# 經過麵攤時，燈光從左後方照過來。
		FilmShot.tune(_parts[id], {"tint": Vector3(1.0, 1.0, 1.0).lerp(Vector3(1.35, 1.08, 0.82), warm), "clock": t})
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
