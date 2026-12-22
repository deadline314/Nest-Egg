class_name BodyMass
extends RefCounted
## 全身重心（NE-585）：各肢段佔體重的比例與肢段重心的位置，取自 Winter《Biomechanics and Motor Control of Human Movement》
## 的人體測量表（近端起算的比例）。過場的重心配平、檢查圖與測試共用同一份，角色不同只差骨架的長度。

## [近端骨頭, 遠端骨頭, 佔體重比例, 肢段重心離近端的比例]；頭沒有遠端骨頭，用 HEAD_UP。
const SEGMENTS: Array = [
	[&"hip", &"neck", 0.497, 0.5],
	[&"arm_front_upper", &"arm_front_lower", 0.028, 0.436], [&"arm_back_upper", &"arm_back_lower", 0.028, 0.436],
	[&"arm_front_lower", &"hand_front", 0.022, 0.682], [&"arm_back_lower", &"hand_back", 0.022, 0.682],
	[&"leg_front_upper", &"leg_front_lower", 0.1, 0.433], [&"leg_back_upper", &"leg_back_lower", 0.1, 0.433],
	[&"leg_front_lower", &"foot_front", 0.0465, 0.433], [&"leg_back_lower", &"foot_back", 0.0465, 0.433],
	[&"foot_front", &"", 0.0145, 0.0], [&"foot_back", &"", 0.0145, 0.0],
	[&"head", &"", 0.081, 0.0],
]
## 頭的重心比頸根高多少（大腿長的比例）。
const HEAD_UP := 0.32
## 腳掌從腳踝往後、往前伸多少（小腿長的比例）：支撐範圍用。
const HEEL := 0.25
const TOE := 0.6


## points：骨頭名稱 → 位置（同一個座標系，y 向下）。缺的骨頭略過，比例重新正規化。
static func center(points: Dictionary) -> Vector2:
	var sum := Vector2.ZERO
	var mass := 0.0
	for segment: Array in SEGMENTS:
		if not points.has(segment[0]):
			continue
		var at: Vector2 = points[segment[0]]
		if points.has(segment[1]):
			at = at.lerp(points[segment[1]], float(segment[3]))
		elif segment[0] == &"head" and points.has(&"leg_front_upper") and points.has(&"leg_front_lower"):
			at.y -= (points[&"leg_front_upper"] as Vector2).distance_to(points[&"leg_front_lower"]) * HEAD_UP
		sum += at * float(segment[2])
		mass += float(segment[2])
	return sum / mass if mass > 0.0 else Vector2.ZERO


## 兩腳的支撐範圍（x 最小、x 最大），角色面向右；鏡像時由呼叫端先換回來。
static func support(points: Dictionary) -> Vector2:
	var shank := (points[&"leg_front_lower"] as Vector2).distance_to(points[&"foot_front"])
	var a: float = (points[&"foot_front"] as Vector2).x
	var b: float = (points[&"foot_back"] as Vector2).x
	return Vector2(minf(a, b) - HEEL * shank, maxf(a, b) + TOE * shank)
