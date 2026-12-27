class_name MatShadow
extends RefCounted
## 平放在桌上的東西照自己的輪廓落影（NE-614）：貼著邊的一條最深，往燈的反方向散開變淡。
## 用好幾次淡淡的重畫疊出柔邊，不必另外算模糊的圖。TAPS 每一筆是偏多少（畫面單位）和多深。

const AWAY := Vector2(0.8, 1.25)
## 每一圈：離邊多遠、多寬、疊起來多深、畫幾次。
const RINGS: Array[Array] = [[1.0, 0.5, 0.8, 4], [2.0, 2.4, 0.6, 9], [3.6, 6.0, 0.32, 14]]
const INK := Color(0.05, 0.04, 0.02)

static var _taps: Array[Vector3] = []


static func taps() -> Array[Vector3]:
	if _taps.is_empty():
		for ring: Array in RINGS:
			var count: int = ring[3]
			var each := 1.0 - pow(1.0 - float(ring[2]), 1.0 / count)
			for i in count:
				var at := AWAY * float(ring[0]) + Vector2.from_angle(i * 2.4) * float(ring[1]) * sqrt((i + 0.5) / count)
				_taps.append(Vector3(at.x, at.y, each))
	return _taps


static func ink(tap: Vector3, strength := 1.0) -> Color:
	return Color(INK, tap.z * strength)
