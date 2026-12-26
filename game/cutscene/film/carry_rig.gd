extends Node2D
## 扛著人涉水走的那兩個人（ST-89 鏡 4）：身體、傘、燈、送件的人各一片，水淹過外套下襬，腿在水面下不畫。原點在水線上。姿勢只由「走了幾步」決定。

const SIZE := 0.58
const STRIDE := 108.0         ## 一步走多遠（畫面像素）：扛著一個大人又在深水裡，步子短
const STEP_TIME := 1.02       ## 一步幾秒
const HIP := Vector2(500, 870)
const LINE := Vector2(510, 1078)   ## 原稿裡的水線：外套下襬最高的那個角在 1110，身體起伏時也不能露出來
## 部件：[圖, 左上角在原稿的位置, 轉動中心]，照先畫後畫排。
const PARTS := {
	&"body": ["opening/s4_body", Vector2(349, 236), HIP],
	&"courier": ["opening/s4_courier", Vector2(212, 346), Vector2(470, 420)],
	&"lantern": ["opening/s4_lantern", Vector2(711, 550), Vector2(733, 556)],
	&"umbrella": ["opening/s4_umbrella", Vector2(167, 58), Vector2(705, 520)],
}
const HANG := [Vector4(265, 960, 110, 260), Vector4(345, 800, 90, 150), Vector4(410, 960, 90, 220)]   ## 垂著的左手、頭、右手
const SOAKED := Vector4(510, 1120, 330, 190)   ## 靠近水面的外套吸飽了水，比上面暗

var shot: FilmShot
var _parts: Dictionary[StringName, Sprite2D] = {}


func _ready() -> void:
	scale = Vector2.ONE * SIZE
	for id: StringName in PARTS:
		var part: Array = PARTS[id]
		var sprite := shot.plate(self, part[0], part[1], part[2])
		sprite.position -= LINE
		_parts[id] = sprite
	var origin: Vector2 = PARTS[&"courier"][1]
	FilmShot.tune(_parts[&"courier"], {"nudge_count": HANG.size(), "nudge_at": HANG.map(func(spot: Vector4) -> Vector4: return spot - Vector4(origin.x, origin.y, 0, 0))})
	origin = PARTS[&"body"][1]
	FilmShot.tune(_parts[&"body"], {"lit": SOAKED - Vector4(origin.x, origin.y, 0, 0), "nudge_count": 2, "nudge_at": [Vector4(725 - origin.x, 850 - origin.y, 90, 130), Vector4(390 - origin.x, 1090 - origin.y, 110, 220)]})


## 每個部件這時候的位移與角度。
static func offsets(walked: float, t: float) -> Dictionary:
	var beat := TAU * walked
	var bob := Vector2(5.0 * sin(beat * 0.5), 13.0 * cos(beat - 0.35))      # 腳落地後身體才沉下去：肩上扛著一個人
	var lean := 0.012 * sin(beat + 0.6) + 0.006 * sin(t * 0.8)
	var pose := {}
	pose[&"body"] = [bob, lean]
	pose[&"courier"] = [bob, lean + 0.034 * sin(beat - 0.9) + 0.01 * sin(t * 1.1)]
	pose[&"lantern"] = [bob + Vector2(733 - HIP.x, 556 - HIP.y).rotated(lean) - Vector2(733 - HIP.x, 556 - HIP.y), 0.13 * sin(beat - 0.7) + 0.03 * sin(t * 1.9)]
	pose[&"umbrella"] = [bob, lean + 0.011 * sin(beat + 0.3) + 0.008 * sin(t * 0.9 + 1.0)]
	return pose


func pose(walked: float, t: float, warm: float) -> void:
	var now := offsets(walked, t)
	for id: StringName in _parts:
		_parts[id].position = PARTS[id][2] - LINE + now[id][0]
		_parts[id].rotation = now[id][1]
		# 經過麵攤時，燈光從左後方照過來。
		var light := Vector3(1.0, 1.0, 1.0).lerp(Vector3(1.35, 1.08, 0.82), warm)
		FilmShot.tune(_parts[id], {"tint": light, "lit_color": light * 0.6, "clock": t})
	var beat := TAU * walked
	FilmShot.tune(_parts[&"courier"], {"nudge_by": [Vector2(17.0 * sin(beat - 1.7), 3.0 * cos(beat)), Vector2(9.0 * sin(beat - 1.3), 0.0), Vector2(15.0 * sin(beat - 2.0), 3.0 * cos(beat - 0.4))]})
	FilmShot.tune(_parts[&"body"], {"nudge_by": [Vector2(7.0 * sin(beat - 1.2), 5.0 * cos(beat - 0.5)), Vector2(12.0 * sin(beat - 1.5), 2.0 * cos(beat))]})


## 原稿上的一點，現在在哪裡（相對於水線中間）。
func place(part: StringName, at: Vector2) -> Vector2:
	var sprite := _parts[part]
	return (sprite.position + (at - (PARTS[part][2] as Vector2)).rotated(sprite.rotation)) * SIZE


func place_at(part: StringName, at: Vector2, walked: float, t: float) -> Vector2:
	var pivot: Vector2 = PARTS[part][2]
	var now: Array = offsets(walked, t)[part]
	return (pivot - LINE + now[0] + (at - pivot).rotated(now[1])) * SIZE
